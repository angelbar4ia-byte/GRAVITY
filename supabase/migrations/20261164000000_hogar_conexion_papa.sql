-- =============================================================================
-- GRAVITY · Hogar · Papá desconectado en el SERVIDOR: la bandera «conexión de Papá» por hogar
-- (D32 «Papá y Cuidados desconectados de la app»; D36 «Servidor de la conciliación»: «El servidor no genera avisos del libro de Papá
--  mientras Papá esté desconectado»; D3, D5, D6, D19)
-- =============================================================================
-- Contexto. D32 dejó el módulo de Papá y Cuidados desconectado con un interruptor LOCAL de la app (`modo_papa.dart`): el servidor no
-- lo conocía y seguía generando avisos del libro de Papá aunque nadie los quisiera (el dueño decidió que no). Esta migración le da al
-- servidor la misma bandera, la MÍNIMA:
--
-- 1. `hogar_conexion_papa` (una fila por hogar, como mucho): `conectado boolean` (APAGADA por omisión: sin fila = desconectado),
--    quién la cambió y cuándo. No se borra nada: ni datos, ni tablas, ni permisos de Papá; solo se deja de GENERAR avisos.
-- 2. RLS por hogar:
--      leer     cualquier miembro vigente del hogar (la app de cada equipo la lee para sincronizar su interruptor local; no es un dato
--               sensible: dice si el módulo está conectado, nada más). anon y otros hogares no leen nada.
--      agregar  SOLO el dueño del hogar (`rol_en_hogar = 'dueno'`), y solo las columnas hogar_id y conectado.
--      editar   SOLO el dueño, y solo la columna `conectado` (privilegio por columna: ni hogar_id, ni quién ni cuándo).
--      borrar   nadie (sin privilegio de DELETE): se «borra» apagándola.
--    No usa `puede(hogar, 'ajustes', 'administrar')` a propósito: la decisión es del dueño y de nadie más (coadministrador, familiar,
--    cuidador, Casa y la cuenta maestra no la cambian).
-- 3. Bitácora (`registrar_cambio_en_bitacora`): cada cambio queda con quién y cuándo; es el historial de la bandera (la tabla solo
--    guarda el valor vigente). Un UPDATE que no cambia el valor no hace nada ni deja rastro.
-- 4. Al APAGARLA (o crearla apagada), el propio cambio CANCELA al instante los avisos de la conciliación del libro de Papá que todavía
--    no salieron (`movimiento_fuera_de_estado` y `linea_sin_capturar` de los libros representados del hogar, en estado pendiente,
--    agrupado o pospuesto): no esperan a la siguiente corrida horaria del generador. Los ya enviados o leídos no se tocan y no se borra
--    ninguna fila. Al ENCENDERLA no se rehace nada: el generador (migración 20261166) vuelve a crear lo que siga abierto en su
--    siguiente corrida (cada hora, minuto 10).
--
-- Qué debe sincronizar la app (petición para plataforma; no se tocó app/): ver supabase/README.md, «Papá desconectado en el servidor».
-- Sin secretos ni datos reales.
-- =============================================================================

create table public.hogar_conexion_papa (
  hogar_id     uuid primary key references public.hogares (id),
  conectado    boolean not null default false,
  cambiado_por uuid references public.personas (id),
  cambiado_en  timestamptz not null default now()
);
comment on table public.hogar_conexion_papa is
  'Bandera por hogar: ¿el módulo de Papá y Cuidados está conectado? (D32). Sin fila o conectado = false: desconectado, y el servidor NO '
  'genera avisos del libro de Papá (D36). Solo el dueño del hogar la cambia; la leen los miembros. No se borra: se apaga. El historial '
  'de cambios está en la bitácora.';
comment on column public.hogar_conexion_papa.conectado is
  'false (por omisión) = Papá desconectado. true = el dueño lo reconectó. Es la bandera que la app debe sincronizar con su interruptor local.';
comment on column public.hogar_conexion_papa.cambiado_por is 'Quién la cambió por última vez. Lo pone el servidor (persona_actual()); nulo si fue el sistema.';
comment on column public.hogar_conexion_papa.cambiado_en is 'Cuándo se cambió por última vez. Lo pone el servidor.';

-- Quién y cuándo lo pone el servidor; un UPDATE sin cambio de valor no cambia nada.
create function public.hogar_conexion_papa_estampar()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' and new.conectado = old.conectado then
    return old;
  end if;
  new.cambiado_por := public.persona_actual();
  new.cambiado_en  := now();
  return new;
end
$$;
comment on function public.hogar_conexion_papa_estampar() is
  'Antes de guardar la bandera de Papá: pone quién y cuándo (el cliente no lo elige); un UPDATE sin cambio de valor se ignora. Interna.';

-- Al apagarla se cancelan los avisos de la conciliación del libro de Papá que todavía no salieron (no se borra nada).
create function public.hogar_conexion_papa_cancelar_avisos()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
begin
  if new.conectado then
    return null;
  end if;
  update public.avisos a
     set estado = 'cancelada'
   where a.hogar_id = new.hogar_id
     and a.tipo in ('movimiento_fuera_de_estado', 'linea_sin_capturar')
     and a.estado in ('pendiente', 'agrupada', 'pospuesta')
     and a.libro_id in (select l.id from public.fin_libros l where l.hogar_id = new.hogar_id and l.tipo = 'representado');
  return null;
end
$$;
comment on function public.hogar_conexion_papa_cancelar_avisos() is
  'Después de apagar la bandera de Papá: cancela los avisos de la conciliación de los libros representados del hogar que aún no salieron '
  '(pendiente, agrupada, pospuesta). No borra nada y no toca los ya enviados. Interna.';

create trigger a_estampar before insert or update on public.hogar_conexion_papa
  for each row execute function public.hogar_conexion_papa_estampar();
create trigger z_bitacora after insert or update on public.hogar_conexion_papa
  for each row execute function public.registrar_cambio_en_bitacora('hogar_id');
create trigger z_cancelar_avisos after insert or update of conectado on public.hogar_conexion_papa
  for each row execute function public.hogar_conexion_papa_cancelar_avisos();

-- Reglas por registro (RLS).
alter table public.hogar_conexion_papa enable row level security;
create policy hogar_conexion_papa_leer on public.hogar_conexion_papa for select to authenticated
  using (public.rol_en_hogar(hogar_id) is not null);
create policy hogar_conexion_papa_agregar on public.hogar_conexion_papa for insert to authenticated
  with check (public.rol_en_hogar(hogar_id) = 'dueno');
create policy hogar_conexion_papa_editar on public.hogar_conexion_papa for update to authenticated
  using (public.rol_en_hogar(hogar_id) = 'dueno')
  with check (public.rol_en_hogar(hogar_id) = 'dueno');

-- Privilegios por columna (convención 12). Sin DELETE ni TRUNCATE para nadie.
revoke all on table public.hogar_conexion_papa from public, anon, authenticated, service_role;
grant select on public.hogar_conexion_papa to authenticated, service_role;
grant insert (hogar_id, conectado) on public.hogar_conexion_papa to authenticated;
grant update (conectado) on public.hogar_conexion_papa to authenticated;

revoke execute on function public.hogar_conexion_papa_estampar(), public.hogar_conexion_papa_cancelar_avisos()
  from public, anon, authenticated, service_role;
