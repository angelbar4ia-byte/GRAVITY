-- Música (Fase 8, M-backend, CA-M-11 y CA-M-12; migración 20261158): diez actividades y UNA lista para varias actividades.
-- `actividades text[]` (de 1 a 10 ids, sin repetir, de los diez permitidos, la primera es la principal) y `actividad`
-- (la principal, para la app que solo conoce una) nunca se contradicen: lo garantiza el trigger hab_b_actividades y la
-- restricción hab_musica_listas_actividad_principal. Filas viejas migradas. RLS «solo tú» reconfirmada con la columna nueva.
-- Cubre: ids válidos e inválidos, vacía, repetida, más de 10, nulos, varias dimensiones; coherencia en alta y en cambio (app
-- actual y app nueva); upsert idempotente con on_conflict=persona_id,id; último gana; orden (1 a 20, por fila, sin
-- unicidad); la consulta de la sugerida; cuota de 100 con listas de varias actividades; privilegios.
begin;

-- Todas las filas de Ana con sus actividades, sin RLS (se corre como postgres).
create function pruebas.mus(p_correo text, p_nombre text) returns text
language sql stable
as $$
  select actividad || ' / ' || array_to_string(actividades, ',') from public.hab_musica_listas
  where persona_id = pruebas.id_persona(p_correo) and nombre = p_nombre
$$;
grant execute on function pruebas.mus(text, text) to authenticated;

-- ---------------------------------------------------------------- la estructura
select pruebas.como_postgres();
select pruebas.ok((select count(*) = 1 from information_schema.columns
  where table_schema = 'public' and table_name = 'hab_musica_listas' and column_name = 'actividades'
    and data_type = 'ARRAY' and udt_name = '_text' and is_nullable = 'NO'),
  'actividades existe: text[] y obligatoria');
select pruebas.ok((select count(*) = 1 from information_schema.columns
  where table_schema = 'public' and table_name = 'hab_musica_listas' and column_name = 'actividad' and is_nullable = 'NO'
    and is_generated = 'NEVER'),
  'actividad se conserva (obligatoria y NO generada: la app actual puede seguir escribiéndola)');
select pruebas.igual(
  (select string_agg(conname || ':' || convalidated, ', ' order by conname collate "C") from pg_constraint
    where conrelid = 'public.hab_musica_listas'::regclass and contype = 'c' and conname like 'hab\_musica\_listas\_actividad%'),
  'hab_musica_listas_actividad_check:true, hab_musica_listas_actividad_principal:true, hab_musica_listas_actividades_cantidad:true, hab_musica_listas_actividades_forma:true, hab_musica_listas_actividades_sin_repetir:true, hab_musica_listas_actividades_validas:true',
  'Las restricciones de actividad y actividades existen y están validadas');
select pruebas.ok((select count(*) = 1 from pg_trigger where tgrelid = 'public.hab_musica_listas'::regclass and tgname = 'hab_b_actividades' and not tgisinternal),
  'Existe el trigger hab_b_actividades');
select pruebas.ok((select count(*) = 1 from pg_trigger where tgrelid = 'public.hab_musica_listas'::regclass and tgname = 'hab_a_propio' and not tgisinternal)
  and 'hab_a_propio' < 'hab_b_actividades' collate "C",
  'hab_a_propio (persona, hogar y último gana) corre antes que hab_b_actividades');
select pruebas.ok((select count(*) = 0 from information_schema.table_constraints
  where table_schema = 'public' and table_name = 'hab_musica_listas' and constraint_type = 'UNIQUE' and constraint_name <> 'hab_musica_listas_persona_id_key'),
  'orden no tiene restricción de unicidad: dos listas pueden tener el mismo orden');
select pruebas.ok(not has_function_privilege('authenticated', 'public.hab_musica_actividades()', 'execute')
  and not has_function_privilege('anon', 'public.hab_musica_actividades()', 'execute'),
  'El trigger no se puede ejecutar como RPC');

-- ---------------------------------------------------------------- las diez actividades, una por una, por `actividades`
select pruebas.como('ana@ejemplo.test');
do $$
declare
  v_a text;
  v_n int := 0;
begin
  foreach v_a in array array['bicicleta', 'fuerza', 'regenerativo', 'traslado', 'devocional', 'cocinar', 'leer', 'trabajar', 'descansar', 'otra'] loop
    perform pruebas.igual(pruebas.afecta(format($q$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
      values (gen_random_uuid(), %L, array[%L], 'otra', 'https://open.spotify.com/playlist/x', 1, now())$q$, 'Una ' || v_a, v_a)), 1, 'Entra por actividades: ' || v_a);
    perform pruebas.igual(pruebas.cuenta(format($q$select * from public.hab_musica_listas where nombre = %L and actividad = %L and actividades = array[%L]$q$,
      'Una ' || v_a, v_a, v_a)), 1, '… y actividad queda igual (' || v_a || ')');
    v_n := v_n + 1;
  end loop;
  perform pruebas.igual(v_n, 10, 'Se probaron las diez actividades');
end $$;
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', array['orar'], 'otra', 'https://open.spotify.com/x', 1, now())$$,
  '«orar» no es un id: el id de orar es devocional', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', array['Cocinar'], 'otra', 'https://open.spotify.com/x', 1, now())$$, 'Con mayúscula se rechaza', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', array['cocinar '], 'otra', 'https://open.spotify.com/x', 1, now())$$, 'Con espacio se rechaza', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', array['spotify'], 'otra', 'https://open.spotify.com/x', 1, now())$$, 'Un servicio no es una actividad', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', array[''], 'otra', 'https://open.spotify.com/x', 1, now())$$, 'Una cadena vacía se rechaza', '23514');

-- ---------------------------------------------------------------- varias actividades en una sola fila
select pruebas.igual(pruebas.afecta($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values ('f8800000-0000-4000-8000-0000000000b1', 'Tranquila', array['cocinar', 'leer', 'descansar'], 'otra', 'https://open.spotify.com/playlist/tranquila', 2, now())$$), 1,
  'Una lista para cocinar, leer y descansar es UNA fila');
select pruebas.igual((select actividad from public.hab_musica_listas where nombre = 'Tranquila'), 'cocinar', 'La principal (actividad) es la primera: cocinar');
select pruebas.igual((select actividades from public.hab_musica_listas where nombre = 'Tranquila'), array['cocinar', 'leer', 'descansar'], 'El orden de actividades se conserva');
select pruebas.igual(pruebas.afecta($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'Todas', array['bicicleta', 'fuerza', 'regenerativo', 'traslado', 'devocional', 'cocinar', 'leer', 'trabajar', 'descansar', 'otra'],
          'otra', 'https://open.spotify.com/playlist/todas', 3, now())$$), 1, 'Las diez actividades en una sola lista (el máximo) entran');
select pruebas.igual((select actividad from public.hab_musica_listas where nombre = 'Todas'), 'bicicleta', '… y la principal es la primera');
-- Casos malos
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', array[]::text[], 'otra', 'https://open.spotify.com/x', 1, now())$$, 'Vacía (sin actividad): 23514, no un NOT NULL engañoso', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', 'cocinar', array[]::text[], 'otra', 'https://open.spotify.com/x', 1, now())$$, 'Vacía aunque mande actividad', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', array['cocinar', 'cocinar'], 'otra', 'https://open.spotify.com/x', 1, now())$$, 'Repetida', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', array['cocinar', 'leer', 'cocinar'], 'otra', 'https://open.spotify.com/x', 1, now())$$, 'Repetida no contigua', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', array['bicicleta', 'fuerza', 'regenerativo', 'traslado', 'devocional', 'cocinar', 'leer', 'trabajar', 'descansar', 'otra', 'otra'],
          'otra', 'https://open.spotify.com/x', 1, now())$$, 'Once elementos (más de 10)', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', array['bicicleta', 'fuerza', 'regenerativo', 'traslado', 'devocional', 'cocinar', 'leer', 'trabajar', 'descansar', 'otra', 'yoga'],
          'otra', 'https://open.spotify.com/x', 1, now())$$, 'Once elementos con uno inválido', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', array['cocinar', 'yoga'], 'otra', 'https://open.spotify.com/x', 1, now())$$, 'Un id inválido junto a uno válido', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', array['yoga', 'cocinar'], 'otra', 'https://open.spotify.com/x', 1, now())$$, 'Un id inválido como primero', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', array['cocinar', null], 'otra', 'https://open.spotify.com/x', 1, now())$$, 'Un elemento nulo', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', array[null]::text[], 'otra', 'https://open.spotify.com/x', 1, now())$$, 'Solo un nulo', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', '{{cocinar},{leer}}'::text[], 'otra', 'https://open.spotify.com/x', 1, now())$$, 'Dos dimensiones', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', '[0:1]={cocinar,leer}'::text[], 'otra', 'https://open.spotify.com/x', 1, now())$$, 'Un índice inicial distinto de 1', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', null, 'otra', 'https://open.spotify.com/x', 1, now())$$, 'Sin actividad ni actividades: obligatoria', '23502');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', 'otra', 'https://open.spotify.com/x', 1, now())$$, 'Sin ninguna de las dos', '23502');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_musica_listas where nombre = 'X'$$), 0, 'Ningún caso malo dejó una fila');

-- ---------------------------------------------------------------- actividad y actividades coherentes en el alta
-- App actual: solo manda `actividad`.
select pruebas.igual(pruebas.afecta($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values ('f8800000-0000-4000-8000-0000000000b2', 'Vieja', 'regenerativo', 'otra', 'https://open.spotify.com/playlist/vieja', 1, now())$$), 1,
  'La app actual (solo actividad) sigue entrando');
select pruebas.igual((select actividades from public.hab_musica_listas where nombre = 'Vieja'), array['regenerativo'], '… y actividades queda {actividad}');
-- App nueva: solo manda `actividades`.
select pruebas.igual(pruebas.afecta($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values ('f8800000-0000-4000-8000-0000000000b3', 'Nueva', array['trabajar', 'leer'], 'otra', 'https://open.spotify.com/playlist/nueva', 1, now())$$), 1,
  'La app nueva (solo actividades) entra');
select pruebas.igual((select actividad from public.hab_musica_listas where nombre = 'Nueva'), 'trabajar', '… y actividad queda igual a la primera');
-- Las dos, coherentes.
select pruebas.igual(pruebas.afecta($$insert into public.hab_musica_listas (id, nombre, actividad, actividades, app, enlace, orden, modificado_en)
  values ('f8800000-0000-4000-8000-0000000000b4', 'Ambas', 'leer', array['leer', 'devocional'], 'otra', 'https://open.spotify.com/playlist/ambas', 1, now())$$), 1,
  'Las dos columnas coherentes entran');
-- Las dos, contradictorias.
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', 'cocinar', array['leer', 'cocinar'], 'otra', 'https://open.spotify.com/x', 1, now())$$,
  'actividad distinta de la primera de actividades: contradicción', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', 'cocinar', array['leer'], 'otra', 'https://open.spotify.com/x', 1, now())$$, 'actividad que no está en actividades', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', 'yoga', array['yoga'], 'otra', 'https://open.spotify.com/x', 1, now())$$, 'Las dos iguales pero inválidas', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', 'yoga', null, 'otra', 'https://open.spotify.com/x', 1, now())$$, 'Solo actividad inválida', '23514');

-- ---------------------------------------------------------------- actividad y actividades coherentes al cambiar
select pruebas.igual(pruebas.afecta($$update public.hab_musica_listas set actividades = array['descansar', 'cocinar'] where nombre = 'Tranquila'$$), 1, 'Cambiar actividades…');
select pruebas.igual(pruebas.mus('ana@ejemplo.test', 'Tranquila'), 'descansar / descansar,cocinar', '… mueve la principal a la nueva primera');
select pruebas.igual(pruebas.afecta($$update public.hab_musica_listas set actividades = array['leer'], actividad = 'leer' where nombre = 'Tranquila'$$), 1, 'Cambiar las dos coherentes…');
select pruebas.igual(pruebas.mus('ana@ejemplo.test', 'Tranquila'), 'leer / leer', '… queda igual');
select pruebas.falla($$update public.hab_musica_listas set actividades = array['cocinar', 'leer'], actividad = 'trabajar' where nombre = 'Tranquila'$$,
  'Cambiar las dos y contradecirse', '23514');
select pruebas.falla($$update public.hab_musica_listas set actividades = array['cocinar', 'cocinar'] where nombre = 'Tranquila'$$, 'Cambiar a repetidas', '23514');
select pruebas.falla($$update public.hab_musica_listas set actividades = array[]::text[] where nombre = 'Tranquila'$$, 'Cambiar a vacía', '23514');
select pruebas.falla($$update public.hab_musica_listas set actividades = null where nombre = 'Tranquila'$$, 'Cambiar a nula', '23502');
select pruebas.falla($$update public.hab_musica_listas set actividades = array['yoga'] where nombre = 'Tranquila'$$, 'Cambiar a un id inválido', '23514');
select pruebas.falla($$update public.hab_musica_listas set actividad = 'yoga' where nombre = 'Tranquila'$$, 'Cambiar actividad a un id inválido', '23514');
select pruebas.falla($$update public.hab_musica_listas set actividad = null where nombre = 'Tranquila'$$, 'Cambiar actividad a nula', '23502');
select pruebas.igual(pruebas.mus('ana@ejemplo.test', 'Tranquila'), 'leer / leer', 'Los intentos malos no cambiaron nada');
-- La app actual cambia solo `actividad`: la lista pasa a ser de esa única actividad.
select pruebas.igual(pruebas.afecta($$update public.hab_musica_listas set actividades = array['cocinar', 'leer', 'descansar'] where nombre = 'Tranquila'$$), 1, 'Se vuelve a varias…');
select pruebas.igual(pruebas.afecta($$update public.hab_musica_listas set actividad = 'trabajar' where nombre = 'Tranquila'$$), 1, 'La app actual cambia solo actividad…');
select pruebas.igual(pruebas.mus('ana@ejemplo.test', 'Tranquila'), 'trabajar / trabajar', '… y actividades pasa a {actividad}');
select pruebas.igual(pruebas.afecta($$update public.hab_musica_listas set nombre = 'Tranquila', actividad = 'trabajar' where nombre = 'Tranquila'$$), 1,
  'La app actual que reenvía la misma actividad…');
select pruebas.igual(pruebas.afecta($$update public.hab_musica_listas set actividades = array['trabajar', 'cocinar', 'leer'] where nombre = 'Tranquila'$$), 1, 'Se vuelve a varias (otra vez)…');
select pruebas.igual(pruebas.afecta($$update public.hab_musica_listas set nombre = 'Tranquila', actividad = 'trabajar' where nombre = 'Tranquila'$$), 1, 'La app actual reenvía la MISMA actividad principal…');
select pruebas.igual(pruebas.mus('ana@ejemplo.test', 'Tranquila'), 'trabajar / trabajar,cocinar,leer', '… y NO se pierden las demás actividades');

-- ---------------------------------------------------------------- upsert idempotente (on_conflict = persona_id,id) y último gana
-- App nueva: sube actividades; el mismo id no duplica.
select pruebas.igual(pruebas.afecta($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values ('f8800000-0000-4000-8000-0000000000c1', 'Sube', array['cocinar', 'leer'], 'otra', 'https://open.spotify.com/playlist/sube', 1, now() - interval '3 hours')
  on conflict (persona_id, id) do update set nombre = excluded.nombre, actividades = excluded.actividades, enlace = excluded.enlace,
    orden = excluded.orden, modificado_en = excluded.modificado_en$$), 1, 'La app nueva sube una lista');
select pruebas.igual(pruebas.afecta($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values ('f8800000-0000-4000-8000-0000000000c1', 'Sube', array['cocinar', 'leer'], 'otra', 'https://open.spotify.com/playlist/sube', 1, now() - interval '3 hours')
  on conflict (persona_id, id) do update set nombre = excluded.nombre, actividades = excluded.actividades, enlace = excluded.enlace,
    orden = excluded.orden, modificado_en = excluded.modificado_en$$), 1, 'Reenviar lo mismo no duplica');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_musica_listas where nombre = 'Sube'$$), 1, 'Sigue siendo una sola fila');
-- Más nuevo gana.
select pruebas.afecta($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values ('f8800000-0000-4000-8000-0000000000c1', 'Sube', array['leer', 'devocional'], 'otra', 'https://open.spotify.com/playlist/sube', 1, now() - interval '2 hours')
  on conflict (persona_id, id) do update set nombre = excluded.nombre, actividades = excluded.actividades, enlace = excluded.enlace,
    orden = excluded.orden, modificado_en = excluded.modificado_en$$);
select pruebas.igual(pruebas.mus('ana@ejemplo.test', 'Sube'), 'leer / leer,devocional', 'El cambio más nuevo gana (actividad sigue a la primera)');
-- Más viejo se ignora (el último cambio gana).
select pruebas.afecta($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values ('f8800000-0000-4000-8000-0000000000c1', 'Sube', array['trabajar'], 'otra', 'https://open.spotify.com/playlist/sube', 1, now() - interval '4 hours')
  on conflict (persona_id, id) do update set nombre = excluded.nombre, actividades = excluded.actividades, enlace = excluded.enlace,
    orden = excluded.orden, modificado_en = excluded.modificado_en$$);
select pruebas.igual(pruebas.mus('ana@ejemplo.test', 'Sube'), 'leer / leer,devocional', 'Un cambio más viejo se ignora');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_musica_listas where nombre = 'Sube'$$), 1, '… sin duplicar');
-- Un id válido pero un cambio inválido en el upsert se rechaza.
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values ('f8800000-0000-4000-8000-0000000000c1', 'Sube', array['leer', 'leer'], 'otra', 'https://open.spotify.com/playlist/sube', 1, now() - interval '1 hour')
  on conflict (persona_id, id) do update set actividades = excluded.actividades, modificado_en = excluded.modificado_en$$,
  'El upsert que cambia a repetidas se rechaza', '23514');
-- App actual: sube actividad y no conoce actividades.
select pruebas.igual(pruebas.afecta($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values ('f8800000-0000-4000-8000-0000000000c2', 'Sube vieja', 'fuerza', 'otra', 'https://open.spotify.com/playlist/v', 1, now() - interval '3 hours')
  on conflict (persona_id, id) do update set nombre = excluded.nombre, actividad = excluded.actividad, app = excluded.app, enlace = excluded.enlace,
    orden = excluded.orden, modificado_en = excluded.modificado_en$$), 1, 'La app actual sube una lista (on_conflict persona_id,id)');
select pruebas.afecta($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values ('f8800000-0000-4000-8000-0000000000c2', 'Sube vieja', 'fuerza', 'otra', 'https://open.spotify.com/playlist/v', 1, now() - interval '3 hours')
  on conflict (persona_id, id) do update set nombre = excluded.nombre, actividad = excluded.actividad, app = excluded.app, enlace = excluded.enlace,
    orden = excluded.orden, modificado_en = excluded.modificado_en$$);
select pruebas.igual(pruebas.cuenta($$select * from public.hab_musica_listas where nombre = 'Sube vieja'$$), 1, '… y reenviar no duplica');
select pruebas.igual(pruebas.mus('ana@ejemplo.test', 'Sube vieja'), 'fuerza / fuerza', 'actividades = {actividad}');
select pruebas.afecta($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values ('f8800000-0000-4000-8000-0000000000c2', 'Sube vieja', 'cocinar', 'otra', 'https://open.spotify.com/playlist/v', 1, now() - interval '2 hours')
  on conflict (persona_id, id) do update set nombre = excluded.nombre, actividad = excluded.actividad, app = excluded.app, enlace = excluded.enlace,
    orden = excluded.orden, modificado_en = excluded.modificado_en$$);
select pruebas.igual(pruebas.mus('ana@ejemplo.test', 'Sube vieja'), 'cocinar / cocinar', 'La app actual cambia la actividad por upsert: las dos siguen iguales');
select pruebas.afecta($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values ('f8800000-0000-4000-8000-0000000000c2', 'Sube vieja', 'bicicleta', 'otra', 'https://open.spotify.com/playlist/v', 1, now() - interval '5 hours')
  on conflict (persona_id, id) do update set nombre = excluded.nombre, actividad = excluded.actividad, app = excluded.app, enlace = excluded.enlace,
    orden = excluded.orden, modificado_en = excluded.modificado_en$$);
select pruebas.igual(pruebas.mus('ana@ejemplo.test', 'Sube vieja'), 'cocinar / cocinar', 'Un cambio más viejo de la app actual también se ignora');
-- on_conflict=id solo ya no tiene respaldo (llave por persona).
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values ('f8800000-0000-4000-8000-0000000000c1', 'Sube', array['leer'], 'otra', 'https://open.spotify.com/playlist/sube', 1, now())
  on conflict (id) do nothing$$, 'on_conflict=id solo ya no sirve (la llave es persona_id,id)', '42P10');

-- ---------------------------------------------------------------- orden: sigue de 1 a 20, un valor por fila, sin unicidad
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', array['cocinar'], 'otra', 'https://open.spotify.com/x', 0, now())$$, 'orden 0', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', array['cocinar'], 'otra', 'https://open.spotify.com/x', 21, now())$$, 'orden 21', '23514');
select pruebas.igual(pruebas.afecta($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'Orden 20 a', array['cocinar'], 'otra', 'https://open.spotify.com/x', 20, now()),
         (gen_random_uuid(), 'Orden 20 b', array['cocinar'], 'otra', 'https://open.spotify.com/y', 20, now()),
         (gen_random_uuid(), 'Orden 20 c', array['leer'], 'otra', 'https://open.spotify.com/z', 20, now())$$), 3,
  'El mismo orden en la misma actividad y en actividades distintas no choca (el tope de 20 por actividad lo vigila la app)');

-- ---------------------------------------------------------------- la consulta de la sugerida (lo que hace la app, con las filas de arriba)
select pruebas.como_postgres();
delete from public.hab_musica_listas where persona_id = pruebas.id_persona('ana@ejemplo.test');
select pruebas.como('ana@ejemplo.test');
insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en) values
  (gen_random_uuid(), 'B domingo', array['cocinar'], 'otra', 'https://open.spotify.com/b', 2, now()),
  (gen_random_uuid(), 'A tranquila', array['leer', 'cocinar'], 'otra', 'https://open.spotify.com/a', 2, now()),
  (gen_random_uuid(), 'Primera cocina', array['cocinar', 'descansar'], 'otra', 'https://open.spotify.com/p', 1, now()),
  (gen_random_uuid(), 'Pesas', array['fuerza'], 'otra', 'https://open.spotify.com/f', 1, now());
select pruebas.igual((select string_agg(nombre, ' > ' order by orden, nombre) from public.hab_musica_listas where actividades @> array['cocinar']),
  'Primera cocina > A tranquila > B domingo',
  'Las listas de cocinar (también las que sirven a otras) en orden; la sugerida es la primera; el empate lo decide el nombre');
select pruebas.igual((select string_agg(nombre, ' > ' order by orden, nombre) from public.hab_musica_listas where actividades @> array['descansar']),
  'Primera cocina', 'Una lista también sirve en su actividad secundaria (descansar)');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_musica_listas where actividades @> array['trabajar']$$), 0,
  'Sin listas de una actividad no hay sugerida, y no se cae en otra');

-- ---------------------------------------------------------------- filas viejas: la migración las deja con actividades = {actividad}
-- Se reproduce el estado anterior a la migración (la columna sin llenar) y se corre la misma instrucción de relleno.
select pruebas.como_postgres();
delete from public.hab_musica_listas where persona_id = pruebas.id_persona('ana@ejemplo.test');
alter table public.hab_musica_listas disable trigger hab_b_actividades;
alter table public.hab_musica_listas alter column actividades drop not null;
insert into public.hab_musica_listas (id, persona_id, hogar_id, nombre, actividad, actividades, app, enlace, orden, modificado_en)
select ('f8800000-0000-4000-8000-' || lpad(i::text, 12, '0'))::uuid, pruebas.id_persona('ana@ejemplo.test'), 'b0000000-0000-4000-8000-000000000001',
       'Vieja ' || a, a, null, 'otra', 'https://open.spotify.com/viejas/' || a, 1 + i, now()
from unnest(array['bicicleta', 'fuerza', 'regenerativo', 'traslado', 'devocional']) with ordinality as t(a, i);
select pruebas.igual((select count(*)::int from public.hab_musica_listas where actividades is null), 5, 'Cinco filas viejas sin actividades (estado previo a la migración)');
update public.hab_musica_listas set actividades = array[actividad] where actividades is null;      -- el relleno de la migración
alter table public.hab_musica_listas alter column actividades set not null;
alter table public.hab_musica_listas enable trigger hab_b_actividades;
select pruebas.igual((select string_agg(actividad || '=' || array_to_string(actividades, ','), ' ' order by actividad collate "C") from public.hab_musica_listas
  where persona_id = pruebas.id_persona('ana@ejemplo.test')),
  'bicicleta=bicicleta devocional=devocional fuerza=fuerza regenerativo=regenerativo traslado=traslado',
  'Las filas viejas quedan con actividades = {actividad} y el trigger y las restricciones las aceptan');
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.hab_musica_listas set nombre = 'Vieja renombrada' where nombre = 'Vieja bicicleta'$$), 1, 'Una fila migrada se puede seguir editando');

-- ---------------------------------------------------------------- RLS «solo tú» con la columna nueva
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select actividades from public.hab_musica_listas$$), 0, 'La pareja no ve las listas (ni sus actividades) de Ana');
select pruebas.igual(pruebas.afecta($$update public.hab_musica_listas set actividades = array['otra']$$), 0, 'Alex no puede cambiar las actividades de Ana (0 filas)');
select pruebas.igual(pruebas.afecta($$delete from public.hab_musica_listas$$), 0, '… ni borrarlas');
select pruebas.igual(pruebas.afecta($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'La de Alex', array['trabajar', 'descansar'], 'amazon_music', 'https://music.amazon.com/alex', 1, now())$$), 1, 'Alex guarda la suya con varias actividades');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_musica_listas$$), 1, '… y solo ve esa');
-- El mismo id que uno de Ana no choca ni se mezcla (llave por persona).
select pruebas.igual(pruebas.afecta($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values ('f8800000-0000-4000-8000-000000000001', 'Mismo id que Ana', array['leer'], 'otra', 'https://open.spotify.com/m', 1, now())
  on conflict (persona_id, id) do update set actividades = excluded.actividades$$), 1, 'Alex sube el mismo id que una lista de Ana: crea la suya, no toca la de Ana');
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_musica_listas where nombre in ('La de Alex', 'Mismo id que Ana')$$), 0, 'Ana no ve las de Alex');
select pruebas.igual((select actividad || '/' || array_to_string(actividades, ',') from public.hab_musica_listas where id = 'f8800000-0000-4000-8000-000000000001'),
  'bicicleta/bicicleta', 'La lista de Ana con ese mismo id sigue como estaba (no se mezcló con la de Alex)');
select pruebas.como('carla@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_musica_listas$$), 0, 'La familiar no ve las de nadie');
select pruebas.como('marta@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_musica_listas$$), 0, 'La cuenta maestra no ve ninguna');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', array['cocinar'], 'otra', 'https://open.spotify.com/x', 1, now())$$, 'La cuenta maestra no escribe', '42501');
select pruebas.como('diana@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_musica_listas$$), 0, 'La cuidadora no ve ninguna');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', array['cocinar'], 'otra', 'https://open.spotify.com/x', 1, now())$$, 'La cuidadora no escribe', '42501');
select pruebas.como('casa@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_musica_listas$$), 0, 'La cuenta Hogar no ve ninguna');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', array['cocinar'], 'otra', 'https://open.spotify.com/x', 1, now())$$, 'La cuenta Hogar no escribe', '42501');
select pruebas.como_anon();
select pruebas.falla($$select actividades from public.hab_musica_listas$$, 'anon no lee', '42501');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', array['cocinar'], 'otra', 'https://open.spotify.com/x', 1, now())$$, 'anon no escribe', '42501');

-- ---------------------------------------------------------------- privilegios: lo que pone el servidor no se manda
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$insert into public.hab_musica_listas (id, persona_id, nombre, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), pruebas.id_persona('alex@ejemplo.test'), 'X', array['cocinar'], 'otra', 'https://open.spotify.com/x', 1, now())$$,
  'persona_id no se manda', '42501');
select pruebas.falla($$select public.hab_musica_actividades()$$, 'El trigger no se llama como RPC', '42501');
select pruebas.como_servicio();
select pruebas.igual(pruebas.cuenta($$select actividades from public.hab_musica_listas$$) >= 0, true, 'service_role solo lee');
select pruebas.falla($$update public.hab_musica_listas set actividades = array['otra']$$, 'service_role no escribe actividades', '42501');

-- ---------------------------------------------------------------- cuota de 100 listas: intacta, y una lista ya no se copia por actividad
select pruebas.como('carla@ejemplo.test');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  select gen_random_uuid(), 'l' || g, array['cocinar', 'leer', 'descansar'], 'otra', 'https://open.spotify.com/' || g, 1 + g % 20, now() from generate_series(1, 101) g$$,
  '101 listas (aunque sirvan a varias actividades) superan el tope de 100 por persona', '54000');
select pruebas.igual(pruebas.afecta($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  select gen_random_uuid(), 'l' || g, array['cocinar', 'leer', 'descansar'], 'otra', 'https://open.spotify.com/' || g, 1 + g % 20, now() from generate_series(1, 100) g$$), 100,
  'Hasta 100 listas con varias actividades entran');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'una más', array['otra'], 'otra', 'https://open.spotify.com/mas', 1, now())$$, 'La 101 se rechaza', '54000');
select pruebas.igual(pruebas.afecta($$update public.hab_musica_listas set actividades = array['trabajar', 'otra'] where nombre = 'l1'$$), 1, 'Cambiar las actividades de una lista en el tope no choca con la cuota');

rollback;
