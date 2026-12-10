-- Música (Fase 8, M-backend, CA-M-13, PM-04 y RM3): el servidor no guarda historial de escucha, cuenta del servicio ni token.
-- hab_musica_listas lleva solo la lista (nombre, enlace, actividad, actividades, app, orden) y lo que pone el servidor; no existe
-- ninguna otra tabla hab_musica_*; ninguna función ni vista lleva «sesión de música». Caso malo: agregar una columna de uso o de
-- cuenta hace fallar la guardia. Migración: 20261158000000_habitos_musica_actividades.sql.
begin;

-- Columnas cuyo nombre sugiere historial, uso, cuenta, token o lo que suena (la guardia que debe seguir vacía).
create function pruebas.columnas_de_historial() returns text
language sql stable
as $$
  select coalesce(string_agg(table_name || '.' || column_name, ', ' order by table_name, column_name collate "C"), '')
  from information_schema.columns
  where table_schema = 'public' and table_name like 'hab\_musica\_%'
    and column_name ~* '(ultima|ultimo|veces|vez|escuch|cuenta|usuario|token|sesion|reproduc|cancion|artista|letra|duracion|inicio|fin|abierta|abrio|conteo|contador|historial|perfil_servicio|correo|email|clave|secret)'
$$;

create function pruebas.tablas_de_musica() returns text
language sql stable
as $$
  select coalesce(string_agg(c.relname, ',' order by c.relname), '') from pg_class c
  where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'v', 'm', 'f', 'p') and c.relname like '%musica%'
$$;

select pruebas.como_postgres();
select pruebas.igual(pruebas.columnas_de_historial(), '', 'Ninguna columna de historial, uso, cuenta ni token en las tablas hab_musica_*');
select pruebas.igual((select string_agg(column_name, ',' order by column_name collate "C") from information_schema.columns
  where table_schema = 'public' and table_name = 'hab_musica_listas'),
  'actividad,actividades,actualizado_en,app,enlace,hogar_id,id,modificado_en,nombre,orden,persona_id',
  'hab_musica_listas: solo la lista, las actividades y lo que pone el servidor (sin historial, cuenta ni token)');
select pruebas.igual(pruebas.tablas_de_musica(), 'hab_musica_listas', 'No existe ninguna otra tabla, vista ni vista materializada de música (ni SesionMusica)');
select pruebas.igual((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace and (p.proname like '%musica%' or p.proname like '%escuch%')),
  1, 'La única función de música es el trigger hab_musica_actividades');
select pruebas.ok((select count(*) = 0 from pg_attribute a join pg_class c on c.oid = a.attrelid
  where c.relnamespace = 'public'::regnamespace and c.relname = 'hab_musica_listas' and a.attnum > 0 and not a.attisdropped
    and a.atttypid in ('jsonb'::regtype, 'json'::regtype, 'bytea'::regtype)),
  'Ninguna columna json ni binaria donde esconder un historial o un token');
select pruebas.ok((select count(*) = 0 from pg_trigger t where t.tgrelid = 'public.hab_musica_listas'::regclass and not t.tgisinternal
  and t.tgname not in ('hab_a_propio', 'hab_b_actividades', 'hab_z_cuota')),
  'Los únicos triggers son hab_a_propio, hab_b_actividades y hab_z_cuota (ninguno escribe en otra parte)');
select pruebas.ok((select count(*) = 0 from pg_depend d join pg_rewrite r on r.oid = d.objid
  where d.refobjid = 'public.hab_musica_listas'::regclass and d.classid = 'pg_rewrite'::regclass and r.ev_class <> d.refobjid),
  'Ninguna vista depende de hab_musica_listas');

-- Caso malo: la guardia detecta una columna de uso, de cuenta o de token (se deshace con el rollback).
savepoint caso_malo;
alter table public.hab_musica_listas add column token text;
select pruebas.igual(pruebas.columnas_de_historial(), 'hab_musica_listas.token', 'Caso malo: agregar una columna token hace fallar la guardia');
rollback to savepoint caso_malo;
alter table public.hab_musica_listas add column ultima_vez timestamptz;
select pruebas.igual(pruebas.columnas_de_historial(), 'hab_musica_listas.ultima_vez', 'Caso malo: agregar ultima_vez hace fallar la guardia');
rollback to savepoint caso_malo;
create table public.hab_musica_sesiones (id uuid primary key);
select pruebas.igual(pruebas.tablas_de_musica(), 'hab_musica_listas,hab_musica_sesiones', 'Caso malo: agregar una tabla de sesiones de música hace fallar la guardia');
rollback to savepoint caso_malo;
select pruebas.igual(pruebas.columnas_de_historial(), '', 'Tras deshacer, la guardia vuelve a estar limpia');

-- Privilegios: nada de lo que pone el servidor se manda.
select pruebas.igual((select string_agg(column_name, ',' order by column_name collate "C")
  from information_schema.column_privileges
  where table_schema = 'public' and table_name = 'hab_musica_listas' and grantee = 'authenticated' and privilege_type = 'INSERT'),
  'actividad,actividades,app,enlace,id,modificado_en,nombre,orden',
  'authenticated solo inserta nombre, enlace, actividad, actividades, app, orden, id y modificado_en');
select pruebas.igual((select string_agg(column_name, ',' order by column_name collate "C")
  from information_schema.column_privileges
  where table_schema = 'public' and table_name = 'hab_musica_listas' and grantee = 'authenticated' and privilege_type = 'UPDATE'),
  'actividad,actividades,app,enlace,id,modificado_en,nombre,orden',
  'authenticated solo actualiza esas mismas columnas (no persona_id, hogar_id ni actualizado_en)');

rollback;
