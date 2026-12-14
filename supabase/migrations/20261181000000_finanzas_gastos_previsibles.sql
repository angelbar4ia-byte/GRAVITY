-- =============================================================================
-- GRAVITY · Finanzas · Sección «Presupuesto» (etapa 2, servidor A): GASTOS PREVISIBLES y su SOBRE de cada ciclo
-- (docs/specs/fase-8-finanzas-presupuesto-seccion.md, 3.2, 3.3, 6 y 8.2; diseño 5.6 ter punto 8; D3, D5, D19)
-- =============================================================================
-- Qué hace (hacia adelante; no edita ninguna migración anterior):
--   1. `fin_gastos_previsibles`: la DEFINICIÓN del gasto que llega (predial, seguro, refrendo…): qué es, cada cuánto vuelve y de
--      dónde sale. Configuración, no libro de movimientos. Sin DELETE: se da de baja (`fin_prevision_dar_de_baja`, 20261183).
--   2. `fin_sobres_prevision`: el apartado virtual de UN ciclo de un gasto. Al pagarse se cierra y nace el del ciclo siguiente.
--      NO guarda el saldo apartado ni la aportación semanal (decisión del dueño, 12/dic/2026): se CALCULAN del libro y de las
--      semanas cerradas (`fin_prevision_apartado`, 20261183). El sobre solo guarda objetivo, apartado inicial declarado y estado.
--   3. RLS igual que `fin_compromisos` (leer = fin_puede(libro, 'leer'); agregar y editar = 'administrar'; SIN política DELETE).
--   4. Privilegios por columna MÁS estrictos que los de la especificación (decisión de backend, a revisar):
--        · NADIE inserta directo en ninguna de las dos tablas: el gasto y su sobre del ciclo 1 nacen juntos en `fin_prevision_crear`
--          y los sobres siguientes nacen al pagar (`fin_prevision_vincular_pago`). Así nunca hay un gasto sin su sobre ni un ciclo
--          con huecos, y la cola sin conexión se reenvía por un id del cliente.
--        · UPDATE directo del gasto: nombre, cuenta de gasto, categoría, monto estimado, regla de día inhábil, prioridad, protegida,
--          a dónde va el sobrante y bien. NO cambian por UPDATE: `ciclo_meses` y `primer_vencimiento` (ancla del calendario),
--          `activo` (solo `fin_prevision_dar_de_baja`), `creado_por` y `creado_en`.
--        · UPDATE directo del sobre: objetivo, vencimiento, apartado inicial y cuenta destino. NUNCA `estado`, `pago_movimiento_id`
--          ni `pagado_el`: solo las RPC (security definer con permiso comprobado) los ponen.
--   5. Bitácora SIN cifras (D3; mismo criterio que `fin_bienes`): no copia `monto_estimado_centavos`, `objetivo_centavos` ni
--      `apartado_inicial_centavos`. Consecuencia conocida: un UPDATE que cambia SOLO un monto no deja renglón en la bitácora
--      (el antes y el después quedan iguales sin la columna omitida); el cambio de nombre, fecha, estado o cuenta sí.
--   6. Realtime sin datos (misma pareja de triggers que las demás tablas del libro).
--
-- Dispositivo: nada de esto distingue teléfono, laptop o tablet; lo decide el rol y `fin_puede` (D4 cambió el 12/dic/2026).
-- Ningún texto de error trae cifras. Sin secretos ni datos reales.
-- =============================================================================

-- 1. Validación de textos: sin control ni invisibles (misma lista que la tienda de la lista de compras, 20261178) --------
-- Control C0 y C1, guion suave, rellenos hangul, separador mongol, ancho cero y marcas de dirección, aislamientos, selector de
-- variación y BOM. Y un nombre compuesto solo de espacios (incluidos U+00A0, U+3000…) cuenta como vacío.
create function public.fin_prevision_texto_valido(p_texto text, p_maximo integer default 80)
returns boolean
language sql immutable parallel safe
set search_path = ''
as $$
  select p_texto is not null
     and p_texto = btrim(p_texto)
     and char_length(p_texto) between 1 and p_maximo
     and p_texto !~ '[\u0001-\u001F\u007F-\u009F\u00AD\u115F\u180E\u200B-\u200F\u2028-\u202E\u2060-\u2064\u2066-\u2069\u3164\uFE0F\uFEFF]'
     and p_texto !~ '^[\u0020\u00A0\u1680\u2000-\u200A\u202F\u205F\u3000]+$'
$$;
comment on function public.fin_prevision_texto_valido(text, integer) is
  'El texto va recortado, de 1 a p_maximo caracteres, sin control ni invisibles y no solo de espacios (U+00A0, U+3000…). '
  'Mismo criterio que la tienda de la lista de compras (20261178).';

-- 2. fin_gastos_previsibles ---------------------------------------------------------------------------------------------
create table public.fin_gastos_previsibles (
  id                      uuid primary key default gen_random_uuid(),
  hogar_id                uuid not null references public.hogares (id),
  libro_id                uuid not null,
  nombre                  text not null,
  cuenta_gasto_id         uuid not null,
  categoria_id            uuid,
  monto_estimado_centavos bigint not null,
  ciclo_meses             smallint,
  primer_vencimiento      date not null,
  regla_inhabil           public.fin_regla_inhabil not null default 'siguiente_dia_habil',
  prioridad               public.fin_prioridad not null default 'necesario',
  protegida               boolean not null default false,
  sobrante_a              text not null default 'siguiente_ciclo',
  bien_id                 uuid,
  activo                  boolean not null default true,
  creado_por              uuid not null default public.persona_actual() references public.personas (id),
  creado_en               timestamptz not null default now(),
  constraint fin_gastos_previsibles_libro_id_key unique (libro_id, id),
  constraint fin_gastos_previsibles_libro_fk foreign key (hogar_id, libro_id) references public.fin_libros (hogar_id, id),
  constraint fin_gastos_previsibles_cuenta_fk foreign key (hogar_id, cuenta_gasto_id) references public.fin_cuentas (hogar_id, id),
  constraint fin_gastos_previsibles_categoria_fk foreign key (hogar_id, categoria_id) references public.fin_categorias (hogar_id, id),
  constraint fin_gastos_previsibles_bien_fk foreign key (libro_id, bien_id) references public.fin_bienes (libro_id, id),
  constraint fin_gastos_previsibles_nombre check (public.fin_prevision_texto_valido(nombre, 80)),
  constraint fin_gastos_previsibles_monto check (monto_estimado_centavos between 1 and 99999999999),
  constraint fin_gastos_previsibles_ciclo check (ciclo_meses is null or ciclo_meses in (2, 3, 6, 12)),
  constraint fin_gastos_previsibles_fecha check (primer_vencimiento between date '2000-01-01' and date '2100-12-31'),
  constraint fin_gastos_previsibles_sobrante check (sobrante_a in ('siguiente_ciclo', 'remanente'))
);
create index fin_gastos_previsibles_libro_idx on public.fin_gastos_previsibles (libro_id) where activo;
create unique index fin_gastos_previsibles_nombre_unico
  on public.fin_gastos_previsibles (libro_id, lower(btrim(nombre))) where activo;
create index fin_gastos_previsibles_bien_idx on public.fin_gastos_previsibles (libro_id, bien_id) where bien_id is not null;
comment on table public.fin_gastos_previsibles is
  'Definición de un gasto previsible (predial, seguro, refrendo…): cada cuánto vuelve, de dónde sale y cuánto se estima. '
  'Configuración del libro: sin DELETE. Nace en fin_prevision_crear y se da de baja con fin_prevision_dar_de_baja.';
comment on column public.fin_gastos_previsibles.ciclo_meses is
  'Nulo = pago único; si no, 2 (bimestral), 3, 6 o 12. Lo mensual es un compromiso, no un previsible. No cambia.';
comment on column public.fin_gastos_previsibles.primer_vencimiento is
  'Ancla calendario del primer ciclo: el vencimiento del ciclo k es primer_vencimiento + (k − 1) × ciclo_meses meses, sin '
  'acumular el corrimiento de febrero. No cambia.';
comment on column public.fin_gastos_previsibles.sobrante_a is
  'Qué hace el servidor con lo apartado de más al pagar: siguiente_ciclo (por omisión, decisión del dueño) lo deja como apartado '
  'inicial del ciclo siguiente; remanente no lo arrastra (queda 0).';

-- 3. fin_sobres_prevision -----------------------------------------------------------------------------------------------
create table public.fin_sobres_prevision (
  id                        uuid primary key default gen_random_uuid(),
  hogar_id                  uuid not null references public.hogares (id),
  libro_id                  uuid not null,
  gasto_id                  uuid not null,
  ciclo                     smallint not null,
  vencimiento               date not null,
  objetivo_centavos         bigint not null,
  apartado_inicial_centavos bigint not null default 0,
  cuenta_destino_id         uuid,
  estado                    text not null default 'apartando',
  pago_movimiento_id        uuid,
  pagado_el                 date,
  creado_en                 timestamptz not null default now(),
  constraint fin_sobres_prevision_libro_id_key unique (libro_id, id),
  constraint fin_sobres_prevision_ciclo_unico unique (gasto_id, ciclo),
  constraint fin_sobres_prevision_pago_unico unique (pago_movimiento_id),
  constraint fin_sobres_prevision_libro_fk foreign key (hogar_id, libro_id) references public.fin_libros (hogar_id, id),
  constraint fin_sobres_prevision_gasto_fk foreign key (libro_id, gasto_id) references public.fin_gastos_previsibles (libro_id, id),
  constraint fin_sobres_prevision_cuenta_fk foreign key (hogar_id, cuenta_destino_id) references public.fin_cuentas (hogar_id, id),
  constraint fin_sobres_prevision_pago_fk foreign key (hogar_id, pago_movimiento_id) references public.fin_movimientos (hogar_id, id),
  constraint fin_sobres_prevision_ciclo_ck check (ciclo >= 1),
  constraint fin_sobres_prevision_fecha check (vencimiento between date '2000-01-01' and date '2100-12-31'),
  constraint fin_sobres_prevision_objetivo check (objetivo_centavos between 1 and 99999999999),
  constraint fin_sobres_prevision_apartado check (apartado_inicial_centavos >= 0 and apartado_inicial_centavos <= objetivo_centavos),
  constraint fin_sobres_prevision_estado check (estado in ('apartando', 'pagado', 'cancelado')),
  constraint fin_sobres_prevision_pago_ck check ((estado = 'pagado') = (pago_movimiento_id is not null)),
  constraint fin_sobres_prevision_pagado_el check ((estado = 'pagado') = (pagado_el is not null))
);
create unique index fin_sobres_prevision_un_abierto on public.fin_sobres_prevision (gasto_id) where estado = 'apartando';
create index fin_sobres_prevision_libro_idx on public.fin_sobres_prevision (libro_id, vencimiento) where estado = 'apartando';
comment on table public.fin_sobres_prevision is
  'El apartado virtual de UN ciclo de un gasto previsible. No guarda el saldo apartado ni la aportación semanal: se calculan del '
  'libro y de las semanas cerradas (fin_prevision_apartado). Un solo sobre abierto (apartando) por gasto.';
comment on column public.fin_sobres_prevision.vencimiento is
  'Fecha NOMINAL del ciclo. La fecha ajustada a día hábil se calcula (el calendario de días inhábiles cambia).';
comment on column public.fin_sobres_prevision.apartado_inicial_centavos is
  'Lo que la persona declara que ya tiene al crear el sobre, o lo que sobró del ciclo anterior (decisión del dueño: pasa al ciclo siguiente).';
comment on column public.fin_sobres_prevision.estado is
  'apartando, pagado o cancelado. Cubierto y No alcanza NO se guardan: son cálculos. Solo las RPC lo cambian.';

-- 4. Validaciones -------------------------------------------------------------------------------------------------------
create function public.fin_prevision_gasto_validar()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' and new.activo is not true then
    raise exception using errcode = '22023', message = 'Un gasto previsible nace activo.';
  end if;
  if tg_op = 'UPDATE' and old.activo is not true and new.activo is true then
    raise exception using errcode = '55000', message = 'Un gasto dado de baja no se reactiva: crea uno nuevo.';
  end if;
  if tg_op = 'UPDATE' and old.activo is not true and to_jsonb(new) <> to_jsonb(old) then
    raise exception using errcode = '55000', message = 'Un gasto dado de baja ya no cambia.';
  end if;
  return new;
end
$$;
comment on function public.fin_prevision_gasto_validar() is
  'Un gasto previsible nace activo, no se reactiva y, dado de baja, ya no cambia. Interna.';

create function public.fin_prevision_sobre_validar()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
declare
  v_cuenta public.fin_cuentas%rowtype;
begin
  if tg_op = 'INSERT' then
    if new.estado <> 'apartando' then
      raise exception using errcode = '22023', message = 'Un sobre de previsión nace apartando.';
    end if;
    -- Los ciclos van seguidos: el 1 o el siguiente de uno que ya existe.
    if new.ciclo <> 1 and not exists (
        select 1 from public.fin_sobres_prevision s where s.gasto_id = new.gasto_id and s.ciclo = new.ciclo - 1) then
      raise exception using errcode = '22023', message = 'Los ciclos de un gasto van seguidos.';
    end if;
  else
    -- Máquina de estados. Pagado y cancelado no cambian; la excepción son las dos reaperturas que hacen las RPC
    -- (deshacer un pago; reabrir el ciclo siguiente cancelado al volver a vincular), que solo cambian el estado.
    if old.estado = 'cancelado' and new.estado = 'apartando' then
      null;
    elsif old.estado = 'pagado' and new.estado = 'apartando' then
      if (to_jsonb(new) - array['estado', 'pago_movimiento_id', 'pagado_el'])
         <> (to_jsonb(old) - array['estado', 'pago_movimiento_id', 'pagado_el']) then
        raise exception using errcode = '55000', message = 'Al reabrir un sobre pagado solo cambia su estado.';
      end if;
    elsif old.estado <> 'apartando' and to_jsonb(new) <> to_jsonb(old) then
      raise exception using errcode = '55000', message = 'Un sobre pagado o cancelado ya no cambia.';
    end if;
  end if;
  if new.cuenta_destino_id is not null
     and (tg_op = 'INSERT' or new.cuenta_destino_id is distinct from old.cuenta_destino_id) then
    select * into v_cuenta from public.fin_cuentas c where c.hogar_id = new.hogar_id and c.id = new.cuenta_destino_id;
    if found and (v_cuenta.libro_id is distinct from new.libro_id or v_cuenta.clase <> 'activo' or v_cuenta.estado <> 'activa') then
      raise exception using errcode = '22023', message = 'La cuenta donde se aparta es una cuenta de dinero activa de este libro.';
    end if;
  end if;
  return new;
end
$$;
comment on function public.fin_prevision_sobre_validar() is
  'Máquina de estados del sobre (apartando → pagado o cancelado; las reaperturas solo las hacen las RPC), ciclos seguidos y '
  'cuenta de destino de dinero y del mismo libro. Interna.';

create trigger fin_a_columnas_fijas before update on public.fin_gastos_previsibles
  for each row execute function public.fin_columnas_fijas('id', 'hogar_id', 'libro_id', 'ciclo_meses', 'primer_vencimiento',
                                                          'creado_por', 'creado_en');
create trigger fin_b_validar before insert or update on public.fin_gastos_previsibles
  for each row execute function public.fin_cuenta_de_gasto_validar();
create trigger fin_b_validar_gasto before insert or update on public.fin_gastos_previsibles
  for each row execute function public.fin_prevision_gasto_validar();
create trigger fin_a_columnas_fijas before update on public.fin_sobres_prevision
  for each row execute function public.fin_columnas_fijas('id', 'hogar_id', 'libro_id', 'gasto_id', 'ciclo', 'creado_en');
create trigger fin_b_validar before insert or update on public.fin_sobres_prevision
  for each row execute function public.fin_prevision_sobre_validar();

-- Bitácora sin montos (D3): ver la nota 5 de arriba.
create trigger fin_z_bitacora after insert or update or delete on public.fin_gastos_previsibles
  for each row execute function public.registrar_cambio_en_bitacora('hogar_id', 'monto_estimado_centavos');
create trigger fin_z_bitacora after insert or update or delete on public.fin_sobres_prevision
  for each row execute function public.registrar_cambio_en_bitacora('hogar_id', 'objetivo_centavos', 'apartado_inicial_centavos');

-- Realtime sin datos (la pareja de triggers de 20261148; tolerante a que no exista el esquema realtime).
do $$
declare
  v_tabla text;
begin
  foreach v_tabla in array array['fin_gastos_previsibles', 'fin_sobres_prevision'] loop
    execute format(
      'create trigger fin_realtime_ins after insert on public.%I referencing new table as nuevas '
      'for each statement execute function public.fin_realtime_avisar(''libro_id'')', v_tabla);
    execute format(
      'create trigger fin_realtime_upd after update on public.%I referencing old table as viejas new table as nuevas '
      'for each statement execute function public.fin_realtime_avisar(''libro_id'')', v_tabla);
    execute format(
      'create trigger fin_realtime_del after delete on public.%I referencing old table as viejas '
      'for each statement execute function public.fin_realtime_avisar(''libro_id'')', v_tabla);
  end loop;
end
$$;

-- 5. RLS y privilegios --------------------------------------------------------------------------------------------------
alter table public.fin_gastos_previsibles enable row level security;
alter table public.fin_sobres_prevision enable row level security;

do $$
declare
  v_tabla text;
begin
  foreach v_tabla in array array['fin_gastos_previsibles', 'fin_sobres_prevision'] loop
    execute format($f$create policy %1$s_leer on public.%1$I for select to authenticated
                        using (public.fin_puede(libro_id, 'leer'))$f$, v_tabla);
    execute format($f$create policy %1$s_agregar on public.%1$I for insert to authenticated
                        with check (public.fin_puede(libro_id, 'administrar'))$f$, v_tabla);
    execute format($f$create policy %1$s_editar on public.%1$I for update to authenticated
                        using (public.fin_puede(libro_id, 'administrar'))
                        with check (public.fin_puede(libro_id, 'administrar'))$f$, v_tabla);
  end loop;
end
$$;
-- (Sin política DELETE. La política de agregar queda por defensa en profundidad: hoy nadie tiene privilegio de INSERT.)

revoke all on table public.fin_gastos_previsibles, public.fin_sobres_prevision
  from public, anon, authenticated, service_role;
grant select on public.fin_gastos_previsibles, public.fin_sobres_prevision to authenticated, service_role;
grant update (nombre, cuenta_gasto_id, categoria_id, monto_estimado_centavos, regla_inhabil, prioridad, protegida,
              sobrante_a, bien_id)
  on public.fin_gastos_previsibles to authenticated;
grant update (objetivo_centavos, vencimiento, apartado_inicial_centavos, cuenta_destino_id)
  on public.fin_sobres_prevision to authenticated;

revoke execute on function
  public.fin_prevision_gasto_validar(), public.fin_prevision_sobre_validar()
  from public, anon, authenticated, service_role;
grant execute on function public.fin_prevision_texto_valido(text, integer) to authenticated, service_role;
