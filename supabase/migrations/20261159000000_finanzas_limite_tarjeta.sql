-- =============================================================================
-- GRAVITY · Finanzas · Fase 8: tarjeta al límite en el servidor y «límite disponible» del estado de cuenta
-- (docs/specs/fase-8-finanzas-limite-y-totales.md, sección 2.5 y 2.8; D35, D36 P-L5 y P-L7; D3, D5, D6, D19)
-- =============================================================================
-- Qué hace (hacia adelante; no edita ninguna migración anterior):
--
-- 1. DISPARADOR `fin_d_limite_tarjeta` (BEFORE INSERT en fin_movimientos): una COMPRA con tarjeta de crédito que exceda lo
--    DISPONIBLE no se registra. Se rechaza con SQLSTATE `FN001` y el mensaje `limite_tarjeta_excedido`, SIN cifras (los registros
--    del servidor no llevan dinero); la app recalcula el disponible con su copia local.
--
--    Misma fórmula y mismas excepciones que el dominio (paquetes/finanzas_dominio/lib/src/limite_tarjeta.dart):
--      disponible = límite − saldo adeudado (solo confirmado) − compras pendientes − saldo restante de los MSI activos ligados
--      · saldo adeudado   : movimientos CONFIRMADOS que salen de la tarjeta menos los que entran (el saldo de un pasivo). Los
--                           cargos del banco (intereses, comisiones, anualidad, IVA) son gasto sobre la tarjeta: ya van dentro.
--      · compras pendientes: movimientos PENDIENTES que salen de la tarjeta (ocupan; un abono pendiente no libera nada).
--      · MSI              : suma, de los fin_msi ACTIVOS cuya tarjeta_deuda_id es la deuda de esa tarjeta, del saldo restante
--                           (lo que falta por pagar, NO la mensualidad) de su cuenta pasivo, solo si es positivo.
--      Pasa si monto <= disponible (un centavo más, no). El disponible puede ser negativo (sobregiro): toda compra se bloquea.
--    Cuándo actúa: tipo = 'gasto', origen = cuenta de tipo `tarjeta` con límite (> 0). Sin límite capturado NO bloquea.
--    Pasan sin tocarse (excepciones del dominio, `esCompraConTarjeta`): apertura o saldo inicial, anulaciones y contraasientos,
--    reembolsos, pagos de deuda (abonos), transferencias, ajustes, reclasificaciones, los cargos del banco (destino en una cuenta
--    de gasto financiero, o categoría —o alguna ancestra— llamada comisión, interés, cargos financieros o anualidad, mismo criterio
--    por nombre que `esCategoriaDeCargoDelBanco`) y lo importado de un estado de cuenta (`via = 'importacion'`).
--    · SIN RELOJ DEL CLIENTE: el cálculo usa solo lo que hay en la base en ese instante (orden de llegada). No mira `fecha` ni
--      `registrado_en`: un cliente alterado no puede saltarse la regla con una fecha vieja.
--    · IDEMPOTENCIA: el reenvío de una compra que ya subió (mismo id) no se reevalúa contra sí misma. Lo resuelve primero
--      `fin_a_validar` (mismo contenido: no inserta nada; otro contenido: 23505); este disparador, por si acaso, también deja pasar
--      un id que ya existe. Corre DESPUÉS de los demás (fin_a_, fin_b_, fin_c_): permiso del libro, reglas del libro y por último límite.
--    · SERIALIZA POR TARJETA con pg_advisory_xact_lock: dos compras simultáneas de dos dispositivos no pasan las dos.
--    · SECURITY DEFINER con search_path vacío: calcula igual para cualquier miembro del libro, sin que la RLS de quien escribe
--      limite lo que suma. Solo agrega lo que no revela: el error no lleva cifras.
--    · Aplica a todo camino de escritura (también `service_role` y el dueño de la tabla). Con `session_replication_role = replica`
--      (la restauración de respaldos, herramientas/respaldo) no dispara, como los demás disparadores.
--
-- 2. COLUMNA `fin_estados_cuenta.limite_disponible_centavos bigint null`, SIN check (P-L7): el «límite disponible» que dice el
--    estado de cuenta; puede ser NEGATIVO (sobregiro del emisor). Solo es una referencia: nunca decide un bloqueo. La tabla sigue
--    siendo solo-agregar: se rectifica agregando otro estado del mismo corte (vale el más reciente). No hacen falta políticas RLS
--    nuevas (las de la tabla son por fila, por libro, y cubren la columna); sí el privilegio de INSERT por columna, que repite la
--    lista completa (convención 12). La vista de vigentes la expone (al final) y conserva intacta la regla de «pagos al corte»
--    de 20261150 (el corte congelado se toma de la propia vista).
--
-- Dinero en bigint de centavos. Sin secretos ni datos reales: todo lo de prueba es inventado.
-- =============================================================================

-- 1. Disparador -----------------------------------------------------------------------------------------------------------

-- ¿La categoría (o alguna de sus ancestras) se llama comisión, interés, cargos financieros o anualidad? Mismo criterio que el
-- dominio: nombre sin acentos, en minúsculas y con un solo espacio entre palabras. Interna: la API no la ejecuta.
create function public.fin_categoria_es_cargo_del_banco(p_hogar uuid, p_categoria uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $$
  with recursive ruta as (
    select c.id, c.padre_id, c.nombre, 1 as profundidad
    from public.fin_categorias c
    where c.hogar_id = p_hogar and c.id = p_categoria
    union all
    select p.id, p.padre_id, p.nombre, r.profundidad + 1
    from ruta r
    join public.fin_categorias p on p.hogar_id = p_hogar and p.id = r.padre_id
    where r.profundidad < 10
  )
  select coalesce(bool_or(
    regexp_replace(
      lower(translate(btrim(r.nombre),
        'áàäâéèëêíìïîóòöôúùüûñÁÀÄÂÉÈËÊÍÌÏÎÓÒÖÔÚÙÜÛÑ',
        'aaaaeeeeiiiioooouuuunAAAAEEEEIIIIOOOOUUUUN')),
      '\s+', ' ', 'g') ~ 'comision|interes|cargos financieros|anualidad'), false)
  from ruta r
$$;
comment on function public.fin_categoria_es_cargo_del_banco(uuid, uuid) is
  'Verdadero si la categoría o alguna ancestra se llama comisión, interés, cargos financieros o anualidad (el criterio por nombre '
  'de esCategoriaDeCargoDelBanco, en el dominio). Interna del disparador del límite de tarjeta.';

create function public.fin_limite_tarjeta_validar()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
declare
  v_tarjeta    public.fin_cuentas%rowtype;
  v_destino    public.fin_cuentas%rowtype;
  v_saldo      bigint;
  v_pendientes bigint;
  v_msi        bigint;
  v_disponible bigint;
begin
  -- 1. Solo es compra con tarjeta un GASTO sin anulación que no viene de una importación. Todo lo demás pasa sin tocarse.
  if new.tipo <> 'gasto' or new.anula_a is not null or new.via = 'importacion' then
    return new;
  end if;

  -- 2. De una tarjeta con límite capturado (sin límite no se bloquea). Las cuentas ya las validó fin_a_validar.
  select * into v_tarjeta from public.fin_cuentas c where c.hogar_id = new.hogar_id and c.id = new.cuenta_origen_id;
  if not found or v_tarjeta.tipo <> 'tarjeta' or coalesce(v_tarjeta.limite_centavos, 0) <= 0 then
    return new;
  end if;

  -- 3. Los cargos del banco (intereses, comisiones, anualidad, IVA) no son compras: destino en una cuenta de gasto financiero,
  --    o categoría (la del movimiento o, si no trae, la de la cuenta de destino) del tipo comisión, interés o anualidad.
  select * into v_destino from public.fin_cuentas c where c.hogar_id = new.hogar_id and c.id = new.cuenta_destino_id;
  if not found then
    return new;
  end if;
  if v_destino.tipo = 'gasto_financiero'
     or public.fin_categoria_es_cargo_del_banco(new.hogar_id, coalesce(new.categoria_id, v_destino.categoria_id)) then
    return new;
  end if;

  -- 4. Un id que ya existe no se reevalúa contra sí mismo (reenvío de la cola); lo descarta ON CONFLICT o la llave.
  if exists (select 1 from public.fin_movimientos m where m.id = new.id) then
    return new;
  end if;

  -- 5. Serializar por tarjeta: dos compras simultáneas no pasan las dos (cada una espera a que la otra termine y la ve).
  perform pg_advisory_xact_lock(hashtextextended('fin_limite_tarjeta:' || v_tarjeta.id::text, 0));
  select c.limite_centavos into v_tarjeta.limite_centavos from public.fin_cuentas c where c.id = v_tarjeta.id;
  if coalesce(v_tarjeta.limite_centavos, 0) <= 0 then
    return new;
  end if;

  -- 6. Lo ocupado con lo que hay en la base en este instante: saldo adeudado (confirmado) y compras pendientes.
  select coalesce(sum(case when m.cuenta_origen_id = v_tarjeta.id then m.monto_centavos else -m.monto_centavos end)
                    filter (where m.estado_inicial = 'confirmado'), 0),
         coalesce(sum(m.monto_centavos)
                    filter (where m.cuenta_origen_id = v_tarjeta.id and m.estado_inicial = 'pendiente'), 0)
    into v_saldo, v_pendientes
  from public.fin_movimientos m
  where m.cuenta_origen_id = v_tarjeta.id or m.cuenta_destino_id = v_tarjeta.id;

  -- 7. Saldo restante (confirmado, solo si es positivo) de los MSI activos ligados a la deuda de esta tarjeta.
  select coalesce(sum(greatest(x.saldo, 0)), 0)
    into v_msi
  from (
    select (select coalesce(sum(case when m.cuenta_origen_id = s.cuenta_pasivo_id then m.monto_centavos
                                     else -m.monto_centavos end), 0)
              from public.fin_movimientos m
             where (m.cuenta_origen_id = s.cuenta_pasivo_id or m.cuenta_destino_id = s.cuenta_pasivo_id)
               and m.estado_inicial = 'confirmado') as saldo
    from public.fin_msi s
    where s.activo
      and s.tarjeta_deuda_id in (select d.id from public.fin_deudas d where d.cuenta_pasivo_id = v_tarjeta.id)
  ) x;

  -- 8. Lo disponible puede ser negativo (sobregiro): entonces toda compra se bloquea. Un monto igual al disponible cabe.
  v_disponible := v_tarjeta.limite_centavos - v_saldo - v_pendientes - v_msi;
  if new.monto_centavos > v_disponible then
    raise exception using
      errcode = 'FN001',
      message = 'limite_tarjeta_excedido',
      hint    = 'Esta compra supera lo disponible de la tarjeta. Registra un abono primero.';
  end if;
  return new;
end
$$;
comment on function public.fin_limite_tarjeta_validar() is
  'Tarjeta al límite en el servidor (D35, D36 P-L5): rechaza con FN001 una compra con tarjeta que excede lo disponible '
  '(límite − saldo − pendientes − saldo restante de los MSI). Sin cifras en el error. Ver la cabecera de 20261159.';

create trigger fin_d_limite_tarjeta before insert on public.fin_movimientos
  for each row execute function public.fin_limite_tarjeta_validar();

revoke execute on function public.fin_limite_tarjeta_validar(), public.fin_categoria_es_cargo_del_banco(uuid, uuid)
  from public, anon, authenticated, service_role;

-- 2. «Límite disponible» del estado de cuenta (P-L7) ---------------------------------------------------------------------

alter table public.fin_estados_cuenta add column limite_disponible_centavos bigint;
comment on column public.fin_estados_cuenta.limite_disponible_centavos is
  'Opcional. El «límite disponible» que dice el estado de cuenta; PUEDE SER NEGATIVO (sobregiro del emisor), por eso no tiene check. '
  'Solo es una referencia que la ficha enseña al lado: nunca sustituye el cálculo del libro ni decide un bloqueo (D35). Se captura a mano '
  'o lo llena el lector de PDF; para rectificarlo se agrega otro estado del mismo corte (esta tabla es solo agregar).';

-- Convención 12: el grant repite la lista completa de columnas (los permisos por columna se suman).
grant insert (id, hogar_id, libro_id, deuda_id, fecha_corte, fecha_limite_pago, saldo_al_corte_centavos,
              pago_minimo_centavos, pago_sin_intereses_centavos, intereses_centavos, cargos_centavos,
              tasa_declarada_pb, cat_pb, via, registrado_por, registrado_en, pagos_al_corte_centavos,
              limite_disponible_centavos)
  on public.fin_estados_cuenta to authenticated;

-- La vista de vigentes la expone (al final: create or replace solo agrega columnas al final) y conserva la regla de «pagos al
-- corte» de 20261150: el instante congelado en esa migración se lee de la propia vista (único literal de fecha de su definición).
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
