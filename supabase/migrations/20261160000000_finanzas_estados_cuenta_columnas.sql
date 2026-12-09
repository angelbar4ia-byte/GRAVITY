-- =============================================================================
-- GRAVITY · Finanzas · Fase 8: columnas del estado de cuenta (conciliación y lector de PDF) y terminación de la tarjeta
-- (docs/specs/fase-8-finanzas-conciliacion-estado-cuenta.md, 3.2 y 5.1; docs/specs/fase-8-finanzas-importar-estado-cuenta.md,
--  6.1 y 12; D36 P-L7, P10 y «Servidor del límite»; D3, D5, D6, D19)
-- =============================================================================
-- Qué hace (hacia adelante; no edita ninguna migración anterior):
--
-- 1. `fin_estados_cuenta` (solo agregar) gana columnas, TODAS nulas por omisión, para que la app de hoy (que no las manda) siga
--    guardando estados exactamente como antes:
--      limite_disponible_origen         'manual' | 'pdf': de dónde salió `limite_disponible_centavos` (la columna que YA creó
--                                       20261159; aquí NO se vuelve a crear). Solo con un límite disponible puesto.
--      rectifica_a                      el registro del MISMO corte que este rectifica (rectificar = agregar otro registro, 3.2).
--      limite_credito_centavos          el límite de crédito que dice el estado (referencia, informativa).
--      pago_minimo_con_msi_centavos     el pago mínimo MÁS las mensualidades (informativa; `pago_minimo_centavos` sigue siendo el
--                                       del banco sin mensualidades, porque en la app cada MSI es su propia deuda).
--      iva_centavos                     el IVA del periodo (informativa; el IVA ya va dentro de `cargos_centavos`).
--      plantilla                        `emisor/tarjeta@N`: con qué plantilla del lector se leyó (R7). No es un dato personal.
--    Todas son referencia: nada de esto decide un bloqueo (D35: manda el disponible del libro).
-- 2. `via` admite también 'pdf' (D36: el lector de PDF marca así sus estados). Un registro con `limite_disponible_origen = 'pdf'`
--    o con `plantilla` debe ser `via = 'pdf'`; una rectificación a mano conserva la `via` del registro que copia.
-- 3. Rectificar es solo agregar y SOLO del límite disponible, a mano: `rectifica_a` exige un límite disponible con origen 'manual',
--    no puede apuntarse a sí mismo y debe apuntar a un estado de la MISMA tarjeta y el MISMO corte (disparador fin_c_rectifica,
--    security definer: no deja leer nada del libro ajeno; un id que no existe lo rechaza la llave foránea con 23503, y la cola
--    ya sabe reintentar eso). El mismo disparador exige que un origen del límite disponible vaya con un límite disponible. (Esas dos
--    reglas viven en el disparador y no en un CHECK: el límite disponible puede ser negativo y la tabla no debe tener ningún check
--    sobre esa columna, como afirma la prueba 145.) La tabla no cambia de reglas: sigue sin UPDATE ni DELETE para nadie.
-- 4. `fin_deudas.terminacion` (4 dígitos, nula): la terminación de la tarjeta en su ficha, solo para una deuda de clase `tarjeta`
--    (R5: del número de cuenta solo se conserva la terminación). Se puede poner al crear la deuda o después («Recordar la
--    terminación en la ficha»), como el resto de la ficha. La bitácora no la copia.
-- 5. La vista de vigentes expone todo lo nuevo (al final) y conserva intacta la regla de «pagos al corte» de 20261150 (el instante
--    congelado en esa migración se lee de la propia vista, como hizo 20261159).
--
-- RLS: no hace falta ninguna política nueva (las de la tabla son por fila, por libro, y cubren las columnas). Sí el privilegio de
-- INSERT por columna, que repite la lista completa (convención 12). Dinero en bigint de centavos. Sin datos reales.
-- =============================================================================

-- 1. Columnas del estado de cuenta ---------------------------------------------------------------------------------------
alter table public.fin_estados_cuenta
  add column limite_disponible_origen    text,
  add column rectifica_a                 uuid,
  add column limite_credito_centavos     bigint,
  add column pago_minimo_con_msi_centavos bigint,
  add column iva_centavos                bigint,
  add column plantilla                   text;

alter table public.fin_estados_cuenta
  add constraint fin_estados_cuenta_ldo_origen check (limite_disponible_origen is null or limite_disponible_origen in ('manual', 'pdf')),
  add constraint fin_estados_cuenta_ldo_pdf_via check (limite_disponible_origen is distinct from 'pdf' or via = 'pdf'),
  add constraint fin_estados_cuenta_limite_credito check (limite_credito_centavos is null or limite_credito_centavos >= 0),
  add constraint fin_estados_cuenta_minimo_msi check (pago_minimo_con_msi_centavos is null or pago_minimo_con_msi_centavos >= 0),
  add constraint fin_estados_cuenta_iva check (iva_centavos is null or iva_centavos >= 0),
  add constraint fin_estados_cuenta_plantilla check (
    plantilla is null or (plantilla ~ '^[a-z0-9_]{1,40}/[a-z0-9_]{1,40}@[0-9]{1,3}$' and via = 'pdf')),
  add constraint fin_estados_cuenta_rectifica_otro check (rectifica_a is null or rectifica_a <> id),
  add constraint fin_estados_cuenta_rectifica_fk foreign key (rectifica_a) references public.fin_estados_cuenta (id);
create index fin_estados_cuenta_rectifica_idx on public.fin_estados_cuenta (rectifica_a) where rectifica_a is not null;

comment on column public.fin_estados_cuenta.limite_disponible_origen is
  'De dónde salió limite_disponible_centavos: manual (capturado o rectificado por una persona) o pdf (lo leyó el lector). Solo con '
  'un límite disponible puesto. Nulo en los estados anteriores y en los que no traen el dato. Es referencia: nunca decide un bloqueo.';
comment on column public.fin_estados_cuenta.rectifica_a is
  'Rectificar es agregar otro registro del mismo corte (esta tabla es solo agregar): apunta al registro que corrige. Solo rectifica '
  'el límite disponible a mano (origen manual). El vigente de un corte sigue siendo el más reciente; el anterior queda en el historial.';
comment on column public.fin_estados_cuenta.limite_credito_centavos is
  'Opcional e informativa: el límite de crédito que dice el estado de cuenta (el lector de PDF la rellena). No sustituye el límite '
  'de la ficha de la tarjeta, que es el único que cuenta para el bloqueo (D35).';
comment on column public.fin_estados_cuenta.pago_minimo_con_msi_centavos is
  'Opcional e informativa: pago mínimo MÁS mensualidades. pago_minimo_centavos es el del banco sin mensualidades.';
comment on column public.fin_estados_cuenta.iva_centavos is
  'Opcional e informativa: el IVA del periodo. Ya va dentro de cargos_centavos; aquí solo se conserva el desglose.';
comment on column public.fin_estados_cuenta.plantilla is
  'Opcional: plantilla del lector de PDF con la que se leyó (emisor/tarjeta@N). Solo con via = pdf. No es un dato personal.';

-- 2. `via` admite 'pdf' --------------------------------------------------------------------------------------------------
alter table public.fin_estados_cuenta drop constraint fin_estados_cuenta_via_check;
alter table public.fin_estados_cuenta
  add constraint fin_estados_cuenta_via_check check (via in ('manual', 'pdf'));

-- 3. Rectificar: del mismo corte y de la misma tarjeta -------------------------------------------------------------------
create function public.fin_estados_cuenta_rectifica_validar()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
declare
  v_destino public.fin_estados_cuenta%rowtype;
begin
  -- El origen del límite disponible solo tiene sentido con un límite disponible puesto. (Va aquí y no en un CHECK: el límite disponible
  -- puede ser negativo y la tabla no debe tener ningún check sobre esa columna.)
  if new.limite_disponible_origen is not null and new.limite_disponible_centavos is null then
    raise exception using errcode = '23514', message = 'El origen del límite disponible solo va con un límite disponible.';
  end if;
  if new.rectifica_a is null then
    return new;
  end if;
  -- Rectificar es del límite disponible y a mano.
  if new.limite_disponible_centavos is null or new.limite_disponible_origen is distinct from 'manual' then
    raise exception using errcode = '23514', message = 'Una rectificación lleva el límite disponible, con origen manual.';
  end if;
  -- Este disparador corre ANTES de la RLS: quien no escribe en el libro recibe lo mismo que daría la política (sin pistas de si el
  -- estado existe ni de qué corte es). Sin sesión de persona (servicio, migraciones) pasa.
  if public.persona_actual() is not null and not public.fin_puede(new.libro_id, 'escribir') then
    raise exception using errcode = '42501',
      message = 'new row violates row-level security policy for table "fin_estados_cuenta"';
  end if;
  select * into v_destino from public.fin_estados_cuenta e where e.id = new.rectifica_a;
  -- Un id que no existe lo rechaza la llave foránea (23503: la cola lo reintenta). Aquí no se dice nada del libro ajeno.
  if not found then
    return new;
  end if;
  if v_destino.libro_id is distinct from new.libro_id or v_destino.deuda_id is distinct from new.deuda_id
     or v_destino.fecha_corte is distinct from new.fecha_corte then
    raise exception using errcode = '23514',
      message = 'Una rectificación es del mismo corte y de la misma tarjeta que el estado que corrige.';
  end if;
  return new;
end
$$;
comment on function public.fin_estados_cuenta_rectifica_validar() is
  'Rectificar el límite disponible es agregar otro estado del MISMO corte y la MISMA tarjeta (conciliación, 3.2). Interna del disparador.';
-- Corre después de fin_a_una_vez (idempotencia) y fin_b_validar (clase tarjeta).
create trigger fin_c_rectifica before insert on public.fin_estados_cuenta
  for each row execute function public.fin_estados_cuenta_rectifica_validar();

-- 4. Privilegio de INSERT por columna (convención 12: la lista completa) -------------------------------------------------
grant insert (id, hogar_id, libro_id, deuda_id, fecha_corte, fecha_limite_pago, saldo_al_corte_centavos,
              pago_minimo_centavos, pago_sin_intereses_centavos, intereses_centavos, cargos_centavos,
              tasa_declarada_pb, cat_pb, via, registrado_por, registrado_en, pagos_al_corte_centavos,
              limite_disponible_centavos,
              limite_disponible_origen, rectifica_a, limite_credito_centavos, pago_minimo_con_msi_centavos,
              iva_centavos, plantilla)
  on public.fin_estados_cuenta to authenticated;

-- 5. La terminación de la tarjeta en su ficha ----------------------------------------------------------------------------
alter table public.fin_deudas add column terminacion text;
alter table public.fin_deudas
  add constraint fin_deudas_terminacion check (terminacion is null or (terminacion ~ '^[0-9]{4}$' and clase = 'tarjeta'));
comment on column public.fin_deudas.terminacion is
  'Opcional: los últimos 4 dígitos de la tarjeta (solo deudas de clase tarjeta). Es lo ÚNICO del número de cuenta que se conserva '
  '(R5 del lector de estados de cuenta); la app la usa para proponer la tarjeta al leer un estado. La bitácora no la copia.';

-- Convención 12: el grant repite la lista completa de columnas (la de 20261134 más la nueva).
grant insert (id, hogar_id, libro_id, nombre, tipo, cuenta_pasivo_id, abono_centavos, frecuencia, forma,
              dia_semana, dias_mes, fecha_ancla, intervalo_meses, regla_inhabil, minimo_centavos,
              tasa_anual_pb, prioridad_manual, grupo_prioritario, orden_grupo, activa,
              clase, acreedor, monto_original_centavos, cat_pb, corte_dia, permite_pago_anticipado, extra_reduce,
              fecha_limite, dato_verificado, tasa_pendiente, terminacion),
      update (id, hogar_id, libro_id, nombre, tipo, cuenta_pasivo_id, abono_centavos, frecuencia, forma,
              dia_semana, dias_mes, fecha_ancla, intervalo_meses, regla_inhabil, minimo_centavos,
              tasa_anual_pb, prioridad_manual, grupo_prioritario, orden_grupo, activa,
              clase, acreedor, monto_original_centavos, cat_pb, corte_dia, permite_pago_anticipado, extra_reduce,
              fecha_limite, dato_verificado, tasa_pendiente, terminacion)
  on public.fin_deudas to authenticated;

-- La bitácora de fin_deudas no copia la terminación (misma lista que 20261134 más la columna nueva).
drop trigger fin_z_bitacora on public.fin_deudas;
create trigger fin_z_bitacora after insert or update or delete on public.fin_deudas
  for each row execute function public.registrar_cambio_en_bitacora(
    'hogar_id', 'tasa_anual_pb', 'minimo_centavos', 'abono_centavos', 'cat_pb', 'monto_original_centavos',
    'fecha_limite', 'terminacion');

-- 6. La vista de vigentes expone lo nuevo (al final) y conserva la regla de «pagos al corte» de 20261150 -----------------
do $$
declare
  v_def   text := pg_get_viewdef('public.fin_v_estados_cuenta_vigentes'::regclass);
  v_corte text := substring(v_def from $re$'([^']+)'::timestamp with time zone$re$);
  v_cols  text;
begin
  if v_corte is null then
    raise exception 'No encontré el corte de pagos_al_corte_centavos en fin_v_estados_cuenta_vigentes: no se toca la vista.';
  end if;
  select string_agg(
           case when a.attname = 'pagos_al_corte_centavos'
                then format('case when e.registrado_en < %L::timestamptz and e.pagos_al_corte_centavos = 0 then null '
                            'else e.pagos_al_corte_centavos end::bigint as pagos_al_corte_centavos', v_corte)
                else format('e.%I', a.attname) end,
           ', ' order by a.attnum)
    into v_cols
  from pg_attribute a
  where a.attrelid = 'public.fin_estados_cuenta'::regclass and a.attnum > 0 and not a.attisdropped;

  execute 'create or replace view public.fin_v_estados_cuenta_vigentes with (security_invoker = true) as '
          'select distinct on (e.deuda_id, e.fecha_corte) ' || v_cols ||
          ' from public.fin_estados_cuenta e order by e.deuda_id, e.fecha_corte, e.registrado_en desc, e.id desc';
end $$;

revoke execute on function public.fin_estados_cuenta_rectifica_validar() from public, anon, authenticated, service_role;
