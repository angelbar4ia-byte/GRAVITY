-- B7 · Sonda del servidor con ojos de atacante: bicicleta (hab_bici_*, hab_musica_listas) y borrado.
-- NO es una prueba del repositorio de supabase/: es una sonda de calidad. Cómo correrla (sin tocar supabase/):
--   bash app/test/revision_calidad/correr_sonda_servidor.sh
-- Cada afirmación imprime «ok - …»; una afirmación que falla lanza «HALLAZGO B7-…» y detiene la sonda.
-- Los ayudantes (pruebas.como, pruebas.falla, pruebas.igual…) son los de supabase/tests/01_utilidades.sql.
begin;

-- Ayudantes de la sonda.
create function pruebas.id_b(p_n integer) returns uuid language sql immutable
  as $$ select ('b7500000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid $$;
grant execute on function pruebas.id_b(integer) to authenticated, anon, service_role;

-- Ana y Alex (pareja, mismo hogar) siembran EL MISMO id de bicicleta, de mantenimiento y de salida.
select pruebas.como('ana@ejemplo.test');
insert into public.hab_bici_bicicletas (id, nombre, modificado_en) values (pruebas.id_b(1), 'Bici de Ana', now());
insert into public.hab_bici_salidas (id, fecha, n, estado, duracion_min, modificado_en)
  values (pruebas.id_b(2), '2026-11-28', 1, 'hecha', 240, now());
insert into public.hab_bici_mantenimientos (id, bicicleta_id, tarea, fecha, modificado_en)
  values (pruebas.id_b(3), pruebas.id_b(1), 'lubricar_cadena', '2026-11-28', now());

select pruebas.como('alex@ejemplo.test');
-- 1. Llaves por persona: el mismo id en otra persona NO choca ni revela nada (antes daba 23505).
select pruebas.ok((select count(*) = 0 from public.hab_bici_salidas), 'B7-1 Alex no ve la salida de Ana');
insert into public.hab_bici_salidas (id, fecha, n, estado, duracion_min, modificado_en)
  values (pruebas.id_b(2), '2026-11-28', 1, 'hecha', 60, now());
select pruebas.igual((select duracion_min::int from public.hab_bici_salidas where id = pruebas.id_b(2)), 60,
  'B7-1 Alex crea SU fila con el mismo id y la ve con sus datos');
-- 2. Alex no puede modificar ni borrar lo de Ana por id (RLS: 0 filas) ni cambiar de dueño.
select pruebas.igual(pruebas.afecta($$update public.hab_bici_bicicletas set nombre = 'robada' where id = pruebas.id_b(1)$$), 0,
  'B7-2 un UPDATE por id ajeno no toca nada');
select pruebas.falla($$insert into public.hab_bici_salidas (id, persona_id, fecha, estado, modificado_en)
  values (pruebas.id_b(20), (select persona_id from public.hab_bici_bicicletas limit 1), '2026-11-29', 'hecha', now())$$,
  'B7-2 mandar persona_id propio o ajeno se rechaza (columna que pone el servidor)', '42501');
-- 3. Una salida de Alex NO puede apuntar a la bicicleta ni al bloque de Ana (llave foránea compuesta).
select pruebas.falla($$insert into public.hab_bici_salidas (id, fecha, n, estado, bicicleta_id, modificado_en)
  values (pruebas.id_b(21), '2026-12-05', 1, 'hecha', pruebas.id_b(1), now())$$,
  'B7-3 una salida de Alex no puede usar la bicicleta de Ana', '23503');
select pruebas.falla($$insert into public.hab_bici_mantenimientos (id, bicicleta_id, tarea, fecha, modificado_en)
  values (pruebas.id_b(22), pruebas.id_b(1), 'lubricar_cadena', '2026-12-05', now())$$,
  'B7-3 un mantenimiento de Alex no puede colgar de la bicicleta de Ana', '23503');
select pruebas.falla($$insert into public.hab_bici_salidas (id, fecha, n, estado, bloque_id, modificado_en)
  values (pruebas.id_b(23), '2026-12-12', 1, 'hecha', 'f5100000-0000-4000-8000-000000000001', now())$$,
  'B7-3 ni usar un bloque de agenda de otra persona', '23503');
-- 4. El perfil de Alex no puede activar la bicicleta de Ana.
insert into public.hab_bici_perfil (preparacion, modificado_en) values ('[]', now());
select pruebas.falla($$update public.hab_bici_perfil set bicicleta_activa_id = pruebas.id_b(1)$$,
  'B7-4 la bicicleta activa debe ser propia', '23503');

-- 5. jsonb: lo que el servidor deja pasar y lo que no.
select pruebas.falla($$update public.hab_bici_perfil set preparacion = '[{"id":"casco_puesto","activo":true,"lat":19.4}]'$$,
  'B7-5 una clave extra en un punto del catálogo se rechaza', '23514');
select pruebas.falla($$update public.hab_bici_perfil set preparacion = '{"catalogo":[],"propios":[]}'$$,
  'B7-5 la forma de mapa del dominio (no lista) se rechaza', '23514');
select pruebas.falla($$update public.hab_bici_perfil set preparacion = (select jsonb_agg(jsonb_build_object('texto', 'p' || g)) from generate_series(1, 11) g)$$,
  'B7-5 once puntos propios se rechazan', '23514');
select pruebas.falla($$update public.hab_bici_perfil set preparacion = jsonb_build_array(jsonb_build_object('texto', E'linea\nnueva'))$$,
  'B7-5 caracteres de control en un punto propio se rechazan', '23514');
insert into public.hab_bici_bicicletas (id, nombre, modificado_en) values (pruebas.id_b(30), 'Bici de Alex', now());
select pruebas.falla($$update public.hab_bici_bicicletas set intervalos = '{"lubricar_cadena":{"km":150,"semanas":4,"lat":1}}' where id = pruebas.id_b(30)$$,
  'B7-5 una clave extra en un intervalo se rechaza', '23514');
select pruebas.falla($$update public.hab_bici_bicicletas set intervalos = '{"casa_de_mi_madre":{"km":1}}' where id = pruebas.id_b(30)$$,
  'B7-5 una tarea fuera del catálogo se rechaza', '23514');
select pruebas.falla($$update public.hab_bici_bicicletas set intervalos = '{"lubricar_cadena":{"km":0}}' where id = pruebas.id_b(30)$$,
  'B7-5 un intervalo de 0 km se rechaza', '23514');
select pruebas.falla($$update public.hab_bici_bicicletas set intervalos = '[1,2]' where id = pruebas.id_b(30)$$,
  'B7-5 un arreglo como intervalos se rechaza', '23514');

-- 6. Enlaces de mapa como «música»: desde 20261156 el servidor los rechaza (B7-M5); texto libre sigue sin poder vigilarse.
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (pruebas.id_b(40), 'Lista', 'bicicleta', 'otra', 'https://www.google.com/maps/place/Casa/@19.4326,-99.1332,17z', 1, now())$$,
  'B7-6 el servidor RECHAZA un enlace de Google Maps como «lista de música» (migración 20261156)', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (pruebas.id_b(41), 'Lista 2', 'bicicleta', 'otra', 'https://www.strava.com/routes/3456789012', 2, now())$$,
  'B7-6 y un enlace de ruta de Strava', '23514');
insert into public.hab_bici_mantenimientos (id, bicicleta_id, tarea, fecha, nota, modificado_en)
  values (pruebas.id_b(42), pruebas.id_b(30), 'otra', '2026-12-01', 'Taller de Don Beto en Calle Reforma 123, Col. Centro', now());
select pruebas.ok(true, 'B7-6 y una nota de mantenimiento con un domicilio de taller');

-- 7. Último gana: un cambio más viejo no pisa lo nuevo (idempotencia de la cola).
insert into public.hab_bici_salidas (id, fecha, n, estado, duracion_min, modificado_en)
  values (pruebas.id_b(2), '2026-11-28', 1, 'hecha', 999, now() - interval '1 hour')
  on conflict (persona_id, id) do update set duracion_min = excluded.duracion_min, modificado_en = excluded.modificado_en;
select pruebas.igual((select duracion_min::int from public.hab_bici_salidas where id = pruebas.id_b(2)), 60,
  'B7-7 un upsert más viejo no pisa lo nuevo');
-- on_conflict=id solo ya no existe (42P10), como avisa la migración.
select pruebas.falla($$insert into public.hab_bici_salidas (id, fecha, n, estado, modificado_en)
  values (pruebas.id_b(2), '2026-11-28', 1, 'hecha', now()) on conflict (id) do nothing$$,
  'B7-7 on_conflict=id solo da 42P10', '42P10');

-- 8. El borrado directo de otra persona: hab_borrar_datos_de no es una RPC para usuarios.
select pruebas.ok(not has_function_privilege('authenticated', 'public.hab_borrar_datos_de(uuid, text)', 'execute'),
  'B7-8 authenticated NO puede ejecutar hab_borrar_datos_de(uuid, text) (borraría datos ajenos)');
select pruebas.ok(not has_function_privilege('anon', 'public.hab_borrar_datos_de(uuid, text)', 'execute'),
  'B7-8 anon tampoco');
select pruebas.ok(not has_function_privilege('authenticated', 'public.hab_cuota_filas()', 'execute'),
  'B7-8 ni la función de cuotas');
select pruebas.ok(not has_function_privilege('authenticated', 'public.hab_bici_validar_perfil()', 'execute')
  and not has_function_privilege('authenticated', 'public.hab_bici_validar_bicicleta()', 'execute'),
  'B7-8 ni los validadores');

-- 9. Alcance «bicicleta» y «todo»: lo que queda y lo que no.
select pruebas.como('ana@ejemplo.test');
insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (pruebas.id_b(50), 'Lista de Ana', 'bicicleta', 'otra', 'https://open.spotify.com/playlist/x', 1, now());
-- El objetivo «Bicicleta» y su registro del día (lo que escribe la app al registrar una salida).
insert into public.hab_objetivos (id, titulo, area, tipo, fecha_inicio, unidad, meta_valor, frecuencia, modificado_en)
  values (pruebas.id_b(60), 'Bicicleta', 'salud', 'meta', '2026-11-01', 'salidas del mes', 3, 'total', now());
insert into public.hab_registros (id, objetivo_id, fecha, estado, valor, modificado_en)
  values (pruebas.id_b(61), pruebas.id_b(60), '2026-11-28', 'hecho', 1, now()),
         (pruebas.id_b(62), pruebas.id_b(60), '2026-12-05', 'omitido', null, now());
select public.hab_borrar_mis_datos('bicicleta');
select pruebas.como_postgres();
select pruebas.igual((select count(*)::int from public.hab_bici_salidas where persona_id = pruebas.id_persona('ana@ejemplo.test')), 0,
  'B7-9 «bicicleta» borra las salidas');
select pruebas.igual((select count(*)::int from public.hab_musica_listas where persona_id = pruebas.id_persona('ana@ejemplo.test')), 1,
  'B7-9 «bicicleta» NO borra la música');
select pruebas.igual((select count(*)::int from public.hab_registros where persona_id = pruebas.id_persona('ana@ejemplo.test')
                       and objetivo_id = pruebas.id_b(60)), 2,
  'B7-9 (hallazgo B7-M6) «bicicleta» DEJA el objetivo «Bicicleta» y sus registros por fecha (el patrón de salidas)');
select pruebas.como('ana@ejemplo.test');
select public.hab_borrar_mis_datos('todo');
select pruebas.como_postgres();
select pruebas.igual((select count(*)::int from public.hab_musica_listas where persona_id = pruebas.id_persona('ana@ejemplo.test')), 0,
  'B7-9 «todo» sí borra la música');
select pruebas.igual((select count(*)::int from public.hab_registros where persona_id = pruebas.id_persona('ana@ejemplo.test')), 0,
  'B7-9 «todo» borra también los registros');

-- 10. Roles que no deben ver nada de la bicicleta (re-sonda de 128).
select pruebas.como('alex@ejemplo.test');
select pruebas.como_postgres();
do $$
declare
  v_correo text;
  v_n integer;
begin
  foreach v_correo in array array['diana@ejemplo.test', 'casa@ejemplo.test', 'marta@ejemplo.test', 'elena@ejemplo.test'] loop
    perform pruebas.como(v_correo);
    select (select count(*) from public.hab_bici_bicicletas) + (select count(*) from public.hab_bici_salidas)
         + (select count(*) from public.hab_bici_mantenimientos) + (select count(*) from public.hab_bici_perfil)
         + (select count(*) from public.hab_musica_listas) into v_n;
    perform pruebas.igual(v_n, 0, 'B7-10 ' || v_correo || ' no ve nada de la bicicleta ni de la música');
    -- Elena es dueña de OTRO hogar con su propio Hábitos: escribe lo suyo, pero no ve lo de Ana (cuenta 0 arriba).
    if v_correo <> 'elena@ejemplo.test' then
      perform pruebas.falla($f$insert into public.hab_bici_salidas (id, fecha, estado, modificado_en)
        values (gen_random_uuid(), '2026-12-05', 'hecha', now())$f$, 'B7-10 ' || v_correo || ' no escribe una salida');
    end if;
  end loop;
  perform pruebas.como_anon();
  perform pruebas.falla($f$select count(*) from public.hab_bici_salidas$f$, 'B7-10 anon no lee la bicicleta', '42501');
  perform pruebas.como_servicio();
  perform pruebas.falla($f$insert into public.hab_bici_salidas (id, persona_id, hogar_id, fecha, estado, modificado_en)
    values (gen_random_uuid(), gen_random_uuid(), gen_random_uuid(), '2026-12-05', 'hecha', now())$f$,
    'B7-10 la llave de servicio solo lee', '42501');
end
$$;

rollback;
