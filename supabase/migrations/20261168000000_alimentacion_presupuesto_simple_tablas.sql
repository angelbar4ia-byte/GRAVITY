-- =============================================================================
-- GRAVITY · Alimentación · Presupuesto de comida simple (1.ª parte: tablas, reglas por rol y guardias)
-- =============================================================================
-- docs/specs/fase-8-alimentacion-presupuesto-simple.md (secciones 3, 5 y 8), D3, D5, D6, D19, D28, D32, D35 y D36 (respuestas del
-- dueño del 10/dic/2026). Sin receta y sin menú se puede llevar un presupuesto de comida:
--
--   ali_presupuesto_semanal  El MONTO semanal. persona_id nulo = monto del HOGAR; persona_id = monto de UNA persona (dueño o pareja:
--                            «por persona o del hogar»). Se hereda: la semana usa el último monto fijado en esa semana o antes. Lleva el
--                            umbral de «Ya casi» (10 % por omisión, editable: se hereda con el monto).
--   ali_lista_simple         La LISTA de compras simple: producto, cantidad (milésimas), precio unitario (centavos, opcional), quién lo agregó
--                            (solo atribución: el gasto es del hogar) y su estado de compra.
--
-- Qué se decidió aquí (todo explicado también en supabase/README.md):
--   * El monto va en SU PROPIA tabla para que RLS pueda ocultárselo al familiar sin ocultar la lista (RLS no oculta columnas). El familiar
--     (solo si Papá está conectado, D32) lee la lista con precios, nunca el monto; para saber si «cabe» usa ali_estado_presupuesto_simple
--     (2.ª parte), que devuelve solo 'sin_monto' | 'dentro' | 'cerca' | 'pasado'.
--   * Cuenta maestra: lee ambas tablas, solo lectura (D19). Cuidadora, Casa (la tablet pública) y quien ya no es del hogar: nada.
--   * NADIE escribe directo: ni INSERT, ni UPDATE, ni DELETE, ni TRUNCATE para authenticated, anon ni service_role. Todo va por RPC
--     (2.ª parte), que pone quién y cuándo con persona_actual() (el cliente nunca elige agregado_por).
--   * Los permisos NO salen de permisos_rol ni se mete en ali_puede7: ali_puede_simple() es nueva y propia (no cambia nada de lo que ya
--     funciona). El familiar depende de la bandera del servidor hogar_conexion_papa (20261164): desconectado = el familiar no ve ni agrega.
--   * Personas (D17): quien sale del hogar conserva sus renglones con su agregado_por; nadie hereda el gasto. Sin «Borrar mis datos»: el
--     esquema de Alimentación no tiene ese patrón (es de Hábitos, datos personales sensibles) y esto es gasto del HOGAR, no de la persona.
--     La retención es la cuota de filas (20 000 renglones y 600 montos por hogar), como las demás tablas ali_*.
--   * Sin bitácora (D20: nada de dinero en avisos ni en la bitácora de la app) y sin Realtime (opcional; no hace falta en esta tanda).
--
-- Convenciones: dinero en centavos (bigint), cantidades en milésimas (integer), semana en lunes, UUID, sin secretos. Convención 12: los
-- grant repiten la lista completa. Migración nueva, hacia adelante: no edita ninguna anterior.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Ayudantes de permisos (security definer, search_path vacío)
-- -----------------------------------------------------------------------------
-- ¿Papá está conectado en este hogar? Misma bandera que usa el generador de avisos (20261164); sin fila = desconectado.
create function public.ali_papa_conectado(p_hogar_id uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select coalesce((select h.conectado from public.hogar_conexion_papa h where h.hogar_id = p_hogar_id), false)
$$;
comment on function public.ali_papa_conectado(uuid) is
  'Verdadero si el dueño reconectó el módulo de Papá y Cuidados en el hogar (hogar_conexion_papa.conectado). Sin fila = falso (D32). '
  'De ello depende que el familiar vea y agregue en el presupuesto simple. Interna.';

-- Cuenta de Alimentación de UNA persona (no de quien consulta): dueno | pareja, o nulo (maestra, familiar, cuidadora, Casa, baja, otro hogar).
create function public.ali_cuenta_de_persona(p_hogar_id uuid, p_persona_id uuid)
returns text
language sql stable security definer
set search_path = ''
as $$
  select case when m.rol = 'dueno' then 'dueno'
              when m.rol = 'coadministrador' and not m.es_maestra then 'pareja'
              else null end
    from public.membresias m
   where m.hogar_id = p_hogar_id and m.persona_id = p_persona_id
     and m.activa and m.desde <= now() and (m.hasta is null or m.hasta > now())
   limit 1
$$;
comment on function public.ali_cuenta_de_persona(uuid, uuid) is
  'dueno o pareja si esa persona lo es HOY en el hogar; nulo en cualquier otro caso (cuenta maestra, familiar, cuidadora, Casa, dada de baja). '
  'Sirve para el monto por persona y para la lista de menú de esa persona. Interna.';

-- accion: ver_lista | ver_indicador | ver_cifras | fijar_monto | agregar | marcar.
-- La tabla de la especificación (sección 5), celda por celda:
--   dueño y pareja: todo;  maestra: ve lista, indicador y cifras (solo lectura);  familiar (solo con Papá conectado): ve la lista con
--   precios y el indicador, agrega y edita lo suyo, NO ve cifras ni fija monto ni marca;  cuidadora y Casa: nada.
create function public.ali_puede_simple(p_hogar_id uuid, p_accion text)
returns boolean
language plpgsql stable security definer
set search_path = ''
as $$
declare
  v_q   text := public.ali_cuenta_de(p_hogar_id);
  v_fam boolean;
begin
  if v_q is null or p_accion is null then
    return false;
  end if;
  v_fam := v_q = 'familiar' and public.ali_papa_conectado(p_hogar_id);
  return case p_accion
    when 'ver_lista'      then v_q in ('dueno', 'pareja', 'maestra') or v_fam
    when 'ver_indicador'  then v_q in ('dueno', 'pareja', 'maestra') or v_fam
    when 'ver_cifras'     then v_q in ('dueno', 'pareja', 'maestra')
    when 'fijar_monto'    then v_q in ('dueno', 'pareja')
    when 'agregar'        then v_q in ('dueno', 'pareja') or v_fam
    when 'marcar'         then v_q in ('dueno', 'pareja')
    else false end;
end
$$;
comment on function public.ali_puede_simple(uuid, text) is
  'Quién hace qué en el presupuesto de comida simple (spec fase-8-alimentacion-presupuesto-simple, sección 5). Acciones: ver_lista, ver_indicador, '
  'ver_cifras, fijar_monto, agregar, marcar. Familiar solo con la bandera de Papá conectada (D32); maestra solo lee; cuidadora y Casa nunca.';

-- -----------------------------------------------------------------------------
-- 2. Monto semanal (del hogar o de una persona)
-- -----------------------------------------------------------------------------
create table public.ali_presupuesto_semanal (
  id              uuid primary key default gen_random_uuid(),
  hogar_id        uuid not null references public.hogares (id),
  persona_id      uuid references public.personas (id),
  semana          date not null check (extract(isodow from semana) = 1),
  monto_centavos  bigint not null check (monto_centavos between 1 and 100000000),
  umbral_cerca_pb integer not null default 1000 check (umbral_cerca_pb between 0 and 5000),
  actualizado_por uuid references public.personas (id),
  actualizado_en  timestamptz not null default now()
);
create unique index ali_presupuesto_semanal_hogar_una on public.ali_presupuesto_semanal (hogar_id, semana) where persona_id is null;
create unique index ali_presupuesto_semanal_persona_una on public.ali_presupuesto_semanal (hogar_id, persona_id, semana) where persona_id is not null;
comment on table public.ali_presupuesto_semanal is
  'Monto semanal de comida, en centavos. persona_id nulo = del hogar; persona_id = de una persona (dueño o pareja). Desde la semana semana (lunes) '
  'vale monto_centavos hasta que se fije otro (se hereda). Solo cambia por ali_fijar_monto_semanal(). Lo leen dueño, pareja y maestra; el '
  'monto de una persona solo esa persona y la maestra. El familiar NO lo lee (ve el indicador). Dinero: nunca a la IA ni a las bocinas (D3, D6).';
comment on column public.ali_presupuesto_semanal.persona_id is 'Nulo = monto del hogar. Si no, la persona (dueño o pareja) cuyo monto es; solo ella lo fija.';
comment on column public.ali_presupuesto_semanal.monto_centavos is 'De 1 centavo a $1,000,000.00 (igual que alimentacion_dominio).';
comment on column public.ali_presupuesto_semanal.umbral_cerca_pb is
  'Puntos base del monto bajo los cuales el estado es «cerca» («Ya casi»): 1000 = 10 %. Editable de 0 a 5000; se hereda con el monto.';

-- La semana y la persona de un monto no cambian; una persona con monto propio es dueño o pareja del hogar.
create function public.ali8s_monto_guardia()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' and (new.id is distinct from old.id or new.semana is distinct from old.semana
       or new.persona_id is distinct from old.persona_id) then
    raise exception using errcode = '42501', message = 'La semana y la persona de un monto no cambian: fija otro monto.';
  end if;
  if tg_op = 'INSERT' and new.persona_id is not null
     and coalesce(public.ali_cuenta_de_persona(new.hogar_id, new.persona_id), '') not in ('dueno', 'pareja') then
    raise exception using errcode = '22023', message = 'Solo el dueño o la pareja del hogar tienen monto propio.';
  end if;
  return new;
end
$$;
comment on function public.ali8s_monto_guardia() is 'Trigger de ali_presupuesto_semanal: semana y persona fijas; monto propio solo de dueño o pareja. Interna.';

-- -----------------------------------------------------------------------------
-- 3. Lista de compras simple
-- -----------------------------------------------------------------------------
create table public.ali_lista_simple (
  id                       uuid primary key,
  hogar_id                 uuid not null references public.hogares (id),
  semana                   date not null check (extract(isodow from semana) = 1),
  nombre                   text not null check (char_length(nombre) between 1 and 80 and nombre = btrim(nombre) and nombre !~ '[[:cntrl:]]'),
  cantidad_milesimas       integer not null check (cantidad_milesimas between 1 and 9999999),
  precio_unitario_centavos bigint check (precio_unitario_centavos is null or precio_unitario_centavos between 1 and 10000000),
  total_centavos           bigint generated always as (
    case when precio_unitario_centavos is null then null
         else round(precio_unitario_centavos::numeric * cantidad_milesimas / 1000)::bigint end) stored,
  agregado_por             uuid not null default public.persona_actual() references public.personas (id),
  agregado_en              timestamptz not null default now(),
  comprado                 boolean not null default false,
  comprado_en              timestamptz,
  comprado_por             uuid references public.personas (id),
  movimiento_id            uuid,
  actualizado_por          uuid references public.personas (id),
  actualizado_en           timestamptz not null default now(),
  constraint ali_lista_simple_hogar_id_key unique (hogar_id, id),
  constraint ali_lista_simple_mov_fk foreign key (hogar_id, movimiento_id) references public.fin_movimientos (hogar_id, id),
  constraint ali_lista_simple_comprada_coherente check (comprado = (comprado_en is not null and comprado_por is not null)
                                                         and (comprado_en is null) = (comprado_por is null)),
  constraint ali_lista_simple_mov_solo_comprado check (movimiento_id is null or comprado)
);
create index ali_lista_simple_semana_idx on public.ali_lista_simple (hogar_id, semana);
create index ali_lista_simple_comprado_idx on public.ali_lista_simple (hogar_id, comprado, comprado_en);
create index ali_lista_simple_persona_idx on public.ali_lista_simple (agregado_por);
comment on table public.ali_lista_simple is
  'Lista de compras simple del hogar (presupuesto de comida sin receta). Cada renglón: nombre (1 a 80), cantidad en milésimas, precio unitario en '
  'centavos o nulo (sin precio no suma), quién lo agregó (solo atribución: el gasto es del hogar) y su compra. total_centavos = R1(precio × cantidad / 1000), '
  'medios lejos de cero. Solo cambia por las RPC ali_*_item_simple y ali_vincular_lote_simple. Un comprado ya vinculado a un movimiento de Finanzas no cambia más '
  '(libro solo-agregar: se corrige allá con anulación). Dinero: nunca a la IA ni a las bocinas (D3, D6).';
comment on column public.ali_lista_simple.semana is 'Lunes de la semana en que se agregó (o la futura elegida). Lo pendiente de una semana anterior se conserva en la de hoy; lo calcula el cálculo, no la columna.';
comment on column public.ali_lista_simple.agregado_por is 'Quién lo agregó: solo atribución. Lo pone el servidor (persona_actual()); no da propiedad del gasto.';
comment on column public.ali_lista_simple.comprado_en is 'Cuándo se compró (lo manda el dispositivo para la cola sin conexión; la semana la decide su fecha local de México).';
comment on column public.ali_lista_simple.movimiento_id is 'Movimiento de Finanzas (libro de la casa) que registró esta compra. Solo lo pone ali_vincular_lote_simple().';

-- Guardia de transiciones (defensa en profundidad: también para quien salte las RPC).
--   nace pendiente y sin movimiento; id, hogar, quien agregó, cuándo y semana no cambian;
--   pendiente: se edita (nombre, cantidad, precio) y se marca; comprado: no se edita, se regresa a pendiente si NO tiene movimiento, o recibe su movimiento;
--   con movimiento: nada cambia; solo se borra un pendiente.
create function public.ali8s_lista_guardia()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    if new.comprado or new.movimiento_id is not null then
      raise exception using errcode = '42501', message = 'Un producto nuevo entra como pendiente.';
    end if;
    return new;
  end if;
  if tg_op = 'DELETE' then
    if old.comprado then
      raise exception using errcode = '42501', message = 'Un producto comprado no se borra: se regresa a pendiente o se corrige en Finanzas con una anulación.';
    end if;
    return old;
  end if;
  if new.id is distinct from old.id or new.hogar_id is distinct from old.hogar_id or new.agregado_por is distinct from old.agregado_por
     or new.agregado_en is distinct from old.agregado_en or new.semana is distinct from old.semana then
    raise exception using errcode = '42501', message = 'Quién agregó el producto, cuándo y su semana no cambian.';
  end if;
  if old.movimiento_id is not null then
    raise exception using errcode = '42501', message = 'Esta compra ya está en Finanzas: se corrige allá con una anulación.';
  end if;
  if old.comprado then
    if new.comprado then
      -- Solo puede recibir su movimiento; nada más cambia.
      if new.nombre is distinct from old.nombre or new.cantidad_milesimas is distinct from old.cantidad_milesimas
         or new.precio_unitario_centavos is distinct from old.precio_unitario_centavos
         or new.comprado_en is distinct from old.comprado_en or new.comprado_por is distinct from old.comprado_por then
        raise exception using errcode = '42501', message = 'Un producto comprado no se edita: regrésalo a pendiente primero.';
      end if;
    elsif new.movimiento_id is not null then
      raise exception using errcode = '42501', message = 'Un pendiente no lleva movimiento.';
    end if;
  elsif new.movimiento_id is not null then
    raise exception using errcode = '42501', message = 'Un pendiente no lleva movimiento.';
  end if;
  return new;
end
$$;
comment on function public.ali8s_lista_guardia() is 'Trigger de ali_lista_simple: transiciones permitidas (ver la tabla). Interna.';

-- -----------------------------------------------------------------------------
-- 4. Cuota de filas y lo que pone el servidor
-- -----------------------------------------------------------------------------
create function public.ali8s_cuota_filas()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
declare
  v_hogar uuid;
  v_tope  integer := case tg_table_name when 'ali_lista_simple' then 20000 when 'ali_presupuesto_semanal' then 600 end;
  v_n     bigint;
begin
  for v_hogar in select distinct n.hogar_id from nuevas n loop
    execute format('select count(*) from public.%I where hogar_id = $1', tg_table_name) into v_n using v_hogar;
    if v_n > v_tope then
      raise exception using errcode = '54000',
        message = format('Se llegó al tope de %s filas en %s.', v_tope, tg_table_name), hint = 'Borra lo que ya no uses.';
    end if;
  end loop;
  return null;
end
$$;
comment on function public.ali8s_cuota_filas() is 'Cuota de filas por hogar: 20 000 renglones de lista y 600 montos. Interna.';

alter table public.ali_presupuesto_semanal enable row level security;
alter table public.ali_lista_simple enable row level security;

-- ali7_propio (20261126) pone actualizado_por y actualizado_en y impide cambiar el hogar.
create trigger ali7_a_propio before insert or update on public.ali_presupuesto_semanal
  for each row execute function public.ali7_propio();
create trigger ali7_a_propio before insert or update on public.ali_lista_simple
  for each row execute function public.ali7_propio();
create trigger ali8s_b_guardia before insert or update on public.ali_presupuesto_semanal
  for each row execute function public.ali8s_monto_guardia();
create trigger ali8s_b_guardia before insert or update or delete on public.ali_lista_simple
  for each row execute function public.ali8s_lista_guardia();
create trigger ali8s_z_cuota after insert on public.ali_presupuesto_semanal referencing new table as nuevas
  for each statement execute function public.ali8s_cuota_filas();
create trigger ali8s_z_cuota after insert on public.ali_lista_simple referencing new table as nuevas
  for each statement execute function public.ali8s_cuota_filas();

-- -----------------------------------------------------------------------------
-- 5. Reglas por registro (RLS): solo lectura; la escritura es por RPC
-- -----------------------------------------------------------------------------
-- El monto del hogar: dueño, pareja y maestra. El monto de una persona: esa persona (si sigue siendo dueño o pareja) y la maestra.
create policy ali_presupuesto_semanal_leer on public.ali_presupuesto_semanal for select to authenticated
  using ((persona_id is null and public.ali_puede_simple(hogar_id, 'ver_cifras'))
         or (persona_id is not null and (public.ali_cuenta_de(hogar_id) = 'maestra'
              or (persona_id = public.persona_actual() and public.ali_cuenta_de(hogar_id) in ('dueno', 'pareja')))));
-- La lista (con precios): dueño, pareja, maestra y el familiar con Papá conectado. Cuidadora y Casa: nada.
create policy ali_lista_simple_leer on public.ali_lista_simple for select to authenticated
  using (public.ali_puede_simple(hogar_id, 'ver_lista'));

-- -----------------------------------------------------------------------------
-- 6. Privilegios: solo SELECT; nada de escritura directa para nadie de la API
-- -----------------------------------------------------------------------------
revoke all on table public.ali_presupuesto_semanal, public.ali_lista_simple from public, anon, authenticated, service_role;
grant select on public.ali_presupuesto_semanal, public.ali_lista_simple to authenticated, service_role;

revoke execute on function public.ali_papa_conectado(uuid), public.ali_cuenta_de_persona(uuid, uuid), public.ali_puede_simple(uuid, text),
  public.ali8s_monto_guardia(), public.ali8s_lista_guardia(), public.ali8s_cuota_filas() from public, anon, authenticated, service_role;
-- Las reglas de RLS se evalúan con los privilegios de quien consulta: ali_puede_simple debe poder ejecutarla (devuelve falso para un hogar
-- ajeno). ali_papa_conectado NO se concede: solo la llama ali_puede_simple (security definer), y así nadie pregunta por la bandera de otro hogar.
grant execute on function public.ali_puede_simple(uuid, text) to authenticated;
