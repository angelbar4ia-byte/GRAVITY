-- Música (Fase 8, M-backend, CA-M-14, PM-08; migración 20261158): alcance de borrado «musica».
-- hab_borrar_mis_datos('musica') borra SOLO hab_musica_listas de esa persona: no toca sobres, modos, llave, época de la nube,
-- bicicleta, gimnasio (entrenamiento), consentimiento ni lo compartido con la pareja, ni nada de otra persona. `bicicleta` y
-- `entrenamiento` siguen sin tocar la música; `todo` y la baja a los 90 días sí. Idempotente. Mensaje del alcance. 132 y 141 intactas.
begin;

-- Huella de TODO lo de una persona en hab_* salvo la música (conteos por tabla, época de la nube y modos): sin RLS, como postgres.
-- Una tabla hab_* futura entra sola en la huella.
create function pruebas.huella(p_correo text) returns text
language plpgsql stable
as $$
declare
  v_id uuid := pruebas.id_persona(p_correo);
  v_t text;
  v_n bigint;
  v_r text := '';
begin
  for v_t in
    select c.relname from pg_class c
    where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and c.relname like 'hab\_%' and c.relname <> 'hab_musica_listas'
      and exists (select 1 from pg_attribute a where a.attrelid = c.oid and a.attname = 'persona_id' and not a.attisdropped)
    order by c.relname
  loop
    execute format('select count(*) from public.%I where persona_id = $1', v_t) into v_n using v_id;
    v_r := v_r || v_t || '=' || v_n || ' ';
  end loop;
  v_r := v_r || 'epoca=' || coalesce((select epoca_nube::text from public.hab_ajustes where persona_id = v_id), 'sin') || ' ';
  v_r := v_r || 'modos=' || coalesce((select string_agg(tipo || ':' || modo, ',' order by tipo) from public.hab_modos where persona_id = v_id), 'sin');
  return v_r;
end
$$;
create function pruebas.mu(p_correo text) returns integer
language sql stable
as $$ select count(*)::int from public.hab_musica_listas where persona_id = pruebas.id_persona(p_correo) $$;
create function pruebas.msg(p_sql text) returns text
language plpgsql
as $$
begin
  execute p_sql;
  return 'sin error';
exception when others then
  return sqlstate || ': ' || sqlerrm;
end
$$;
grant execute on function pruebas.msg(text) to authenticated;

-- Ana y Alex como pareja vigente, con una salida compartida cada uno; Ana con bicicleta, entrenamiento y música; Alex y Carla con música.
select pruebas.como('ana@ejemplo.test');
select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('alex@ejemplo.test'));
select pruebas.como('alex@ejemplo.test');
select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('ana@ejemplo.test'));
select pruebas.como('ana@ejemplo.test');
insert into public.hab_bici_salida_compartida (fecha, inicio, duracion_prevista_min, modificado_en) values ('2099-12-12', '08:00', 240, now());
insert into public.hab_bici_bicicletas (id, nombre, modificado_en) values ('f8500000-0000-4000-8000-000000000001', 'Mi bici (ejemplo)', now());
insert into public.hab_ent_perfil (modificado_en) values (now());
insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en) values
  ('f8800000-0000-4000-8000-000000000001', 'Rodada', array['bicicleta', 'traslado'], 'otra', 'https://open.spotify.com/playlist/rodada', 1, now()),
  ('f8800000-0000-4000-8000-000000000002', 'Tranquila', array['cocinar', 'leer', 'descansar'], 'otra', 'https://open.spotify.com/playlist/tranquila', 1, now());
select pruebas.como('alex@ejemplo.test');
insert into public.hab_bici_salida_compartida (fecha, inicio, duracion_prevista_min, modificado_en) values ('2099-12-12', '07:30', 180, now());
insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values ('f8800000-0000-4000-8000-000000000001', 'La de Alex', array['fuerza'], 'amazon_music', 'https://music.amazon.com/alex', 1, now());
select pruebas.como('carla@ejemplo.test');
insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values ('f8800000-0000-4000-8000-000000000001', 'La de Carla', array['otra'], 'otra', 'https://youtu.be/carla', 1, now());
select pruebas.como_postgres();
create temp table huellas as
  select pruebas.huella('ana@ejemplo.test') as ana, pruebas.huella('alex@ejemplo.test') as alex, pruebas.huella('carla@ejemplo.test') as carla;
grant select on huellas to authenticated;
select pruebas.igual(pruebas.mu('ana@ejemplo.test'), 2, 'Ana tiene dos listas (con varias actividades)');
select pruebas.ok((select ana like '%hab_bici_bicicletas=1%' and ana like '%hab_ent_perfil=1%' and ana like '%hab_bici_salida_compartida=1%' and ana like '%hab_pareja_consentimientos=1%' from huellas),
  'La huella de Ana incluye bicicleta, entrenamiento, salida compartida y consentimiento');
select pruebas.ok((select ana like '%hab_sobres=%' and ana not like '%hab_sobres=0%' and ana not like '%modos=sin' from huellas),
  'y sus sobres y modos de la semilla (para comprobar que nadie los toca)');

-- ---------------------------------------------------------------- alcance musica: solo las listas de música
select pruebas.como('ana@ejemplo.test');
select public.hab_borrar_mis_datos('musica');
select pruebas.como_postgres();
select pruebas.igual(pruebas.mu('ana@ejemplo.test'), 0, 'hab_borrar_mis_datos(musica) borra las listas de música de Ana (las dos, con todas sus actividades)');
select pruebas.igual(pruebas.huella('ana@ejemplo.test'), (select ana from huellas),
  '… y NO toca nada más de Ana: ni bicicleta, ni entrenamiento, ni sobres, ni modos, ni la época de la nube, ni lo de la pareja, ni lo demás de Hábitos');
select pruebas.igual(pruebas.mu('alex@ejemplo.test'), 1, '… ni la música de Alex (su pareja, con el mismo id de lista)');
select pruebas.igual(pruebas.mu('carla@ejemplo.test'), 1, '… ni la de la familiar');
select pruebas.igual(pruebas.huella('alex@ejemplo.test'), (select alex from huellas), '… ni nada de Alex');
select pruebas.igual(pruebas.huella('carla@ejemplo.test'), (select carla from huellas), '… ni nada de Carla');
select pruebas.igual((select count(*)::int from public.hab_pareja_consentimientos where revocado_en is null), 2, 'Los consentimientos de pareja siguen vigentes');
select pruebas.igual((select count(*)::int from public.hab_bici_salida_compartida), 2, '… y lo compartido con la pareja (las dos salidas)');
select pruebas.igual((select count(*)::int from public.bitacora where accion = 'habitos.borrar_datos' and persona_id = pruebas.id_persona('ana@ejemplo.test')), 1,
  'Deja una constancia sin contenido…');
select pruebas.igual((select detalle::text || '/' || coalesce(tabla, 'sin tabla') from public.bitacora
  where accion = 'habitos.borrar_datos' and persona_id = pruebas.id_persona('ana@ejemplo.test')), '{}/sin tabla', '… sin tabla ni detalle (no dice qué música tenía)');

-- Idempotente: repetirlo no falla ni toca nada más
select pruebas.como('ana@ejemplo.test');
select public.hab_borrar_mis_datos('musica');
select public.hab_borrar_mis_datos('musica');
select pruebas.como_postgres();
select pruebas.igual(pruebas.mu('ana@ejemplo.test'), 0, 'Borrar música otra vez (sin listas) no falla');
select pruebas.igual(pruebas.huella('ana@ejemplo.test'), (select ana from huellas), '… y sigue sin tocar nada más');
-- Se puede volver a empezar con los mismos ids
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.afecta($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values ('f8800000-0000-4000-8000-000000000001', 'Rodada', array['bicicleta'], 'otra', 'https://open.spotify.com/playlist/rodada', 1, now())$$), 1,
  'Después de borrar, Ana puede volver a guardar una lista con el mismo id');

-- ---------------------------------------------------------------- los demás alcances no tocan la música (lo de 132, con listas de varias actividades)
select pruebas.afecta($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values ('f8800000-0000-4000-8000-000000000002', 'Tranquila', array['cocinar', 'leer', 'descansar'], 'otra', 'https://open.spotify.com/playlist/tranquila', 1, now())$$);
select public.hab_borrar_mis_datos('bicicleta');
select public.hab_borrar_mis_datos('entrenamiento');
select public.hab_borrar_mis_datos('sensibles');
select public.hab_borrar_mis_datos('diario');
select pruebas.como_postgres();
select pruebas.igual(pruebas.mu('ana@ejemplo.test'), 2, 'bicicleta, entrenamiento, sensibles y diario NO borran la música');
select pruebas.igual((select actividades from public.hab_musica_listas where nombre = 'Tranquila' and persona_id = pruebas.id_persona('ana@ejemplo.test')),
  array['cocinar', 'leer', 'descansar'], '… ni cambian sus actividades');
select pruebas.igual((select count(*)::int from public.hab_bici_bicicletas where persona_id = pruebas.id_persona('ana@ejemplo.test')), 0, 'bicicleta sí borró lo suyo (control)');
select pruebas.igual((select count(*)::int from public.hab_ent_perfil where persona_id = pruebas.id_persona('ana@ejemplo.test')), 0, 'entrenamiento sí borró lo suyo (control)');
-- y musica no toca los sobres (control con los sobres que dejó 'sensibles' y 'diario')
select pruebas.como('ana@ejemplo.test');
select public.hab_borrar_mis_datos('todo');
select pruebas.como_postgres();
select pruebas.igual(pruebas.mu('ana@ejemplo.test'), 0, 'todo SÍ borra la música');
select pruebas.igual(pruebas.mu('alex@ejemplo.test') + pruebas.mu('carla@ejemplo.test'), 2, '… y no la de los demás');

-- ---------------------------------------------------------------- mensaje y alcances desconocidos
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.msg($$select public.hab_borrar_mis_datos('molestias')$$), '22023: El alcance es sensibles, diario, entrenamiento, bicicleta, musica o todo.',
  'El mensaje de un alcance desconocido nombra los seis alcances (22023)');
select pruebas.falla($$select public.hab_borrar_mis_datos('Musica')$$, 'Con mayúscula no vale', '22023');
select pruebas.falla($$select public.hab_borrar_mis_datos('música')$$, 'Con acento no vale', '22023');
select pruebas.falla($$select public.hab_borrar_mis_datos('musica ')$$, 'Con espacio no vale', '22023');
select pruebas.falla($$select public.hab_borrar_mis_datos('')$$, 'Vacío no vale', '22023');
select pruebas.falla($$select public.hab_borrar_mis_datos('musica,todo')$$, 'Dos alcances en uno no valen', '22023');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_musica_listas$$), 1, 'Los intentos malos no borraron la lista de Alex');

-- ---------------------------------------------------------------- quien no tiene Hábitos no borra; nadie llama la función interna por otro
select pruebas.como('marta@ejemplo.test');
select pruebas.falla($$select public.hab_borrar_mis_datos('musica')$$, 'La cuenta maestra no borra música', '42501');
select pruebas.como('diana@ejemplo.test');
select pruebas.falla($$select public.hab_borrar_mis_datos('musica')$$, 'La cuidadora no borra música', '42501');
select pruebas.como('casa@ejemplo.test');
select pruebas.falla($$select public.hab_borrar_mis_datos('musica')$$, 'La cuenta Hogar no borra música', '42501');
select pruebas.como_anon();
select pruebas.falla($$select public.hab_borrar_mis_datos('musica')$$, 'anon no borra música', '42501');
select pruebas.como('alex@ejemplo.test');
select pruebas.falla($$select public.hab_borrar_datos_de(pruebas.id_persona('carla@ejemplo.test'), 'musica')$$, 'Nadie llama la función interna con la persona de otro', '42501');
select pruebas.como_postgres();
select pruebas.igual(pruebas.mu('carla@ejemplo.test'), 1, 'La música de Carla sigue (nadie pudo borrarla)');

-- ---------------------------------------------------------------- la baja: se borra a los 90 días con todo lo demás (la música incluida)
update public.membresias set activa = false, hasta = now() where persona_id = pruebas.id_persona('carla@ejemplo.test');
select pruebas.igual(pruebas.mu('carla@ejemplo.test'), 1, 'Quien se da de baja conserva su música sin acceso…');
select pruebas.igual(public.hab_limpiar(now() + interval '89 days'), 0, 'A los 89 días no se limpia nada');
select pruebas.igual(pruebas.mu('carla@ejemplo.test'), 1, '… sigue ahí');
select pruebas.ok(public.hab_limpiar(now() + interval '91 days') >= 1, 'A los 91 días se limpia a Carla');
select pruebas.igual(pruebas.mu('carla@ejemplo.test'), 0, '… y su música se borra con lo demás');
select pruebas.igual(pruebas.mu('alex@ejemplo.test'), 1, '… sin tocar la de quien sigue en el hogar');

-- ---------------------------------------------------------------- guardias (como en 132 y 141): el bloque `musica` solo borra la música
select pruebas.como_postgres();
select pruebas.ok(pg_get_functiondef('public.hab_borrar_datos_de(uuid, text)'::regprocedure) like '%''musica''%'
  and pg_get_functiondef('public.hab_borrar_mis_datos(text)'::regprocedure) like '%''musica''%',
  'El alcance musica existe en las dos funciones');
select pruebas.igual(
  (select (length(b) - length(replace(b, 'delete from', ''))) / length('delete from') || '/' || (position('delete from public.hab_musica_listas where persona_id = p_persona_id' in b) > 0)::text
     from (select substr(f.def, position('p_alcance = ''musica''' in f.def),
                        position('if p_alcance in (''bicicleta'', ''todo'')' in f.def) - position('p_alcance = ''musica''' in f.def)) as b
             from (select pg_get_functiondef('public.hab_borrar_datos_de(uuid, text)'::regprocedure) as def) f) x),
  '1/true', 'El bloque del alcance musica tiene un solo DELETE y es el de hab_musica_listas');
select pruebas.ok(pg_get_functiondef('public.hab_borrar_datos_de(uuid, text)'::regprocedure) like '%not in (''entrenamiento'', ''bicicleta'', ''musica'')%',
  'musica no sube la época de la nube (como entrenamiento y bicicleta)');
select pruebas.ok(pg_get_functiondef('public.hab_borrar_mis_datos(text)'::regprocedure) like '%El alcance es sensibles, diario, entrenamiento, bicicleta, musica o todo.%',
  'El texto del error de alcance está actualizado');
select pruebas.ok(pg_get_functiondef('public.hab_borrar_datos_de(uuid, text)'::regprocedure) like '%hab_pareja_consentimientos%'
  and pg_get_functiondef('public.hab_borrar_datos_de(uuid, text)'::regprocedure) like '%hab_bici_salida_compartida%'
  and pg_get_functiondef('public.hab_borrar_datos_de(uuid, text)'::regprocedure) like '%hab_ent_perfil%'
  and pg_get_functiondef('public.hab_borrar_datos_de(uuid, text)'::regprocedure) like '%''diario_oracion''%'
  and pg_get_functiondef('public.hab_borrar_datos_de(uuid, text)'::regprocedure) like '%hab_llaves%',
  'Los borrados anteriores (pareja, bicicleta, gimnasio, sobres, llave) siguen en la función');
select pruebas.igual(
  (select coalesce(string_agg(c.relname, ', ' order by c.relname), '')
     from pg_class c
    where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and c.relname like 'hab\_%'
      and position('public.' || c.relname in pg_get_functiondef('public.hab_borrar_datos_de(uuid, text)'::regprocedure)) = 0),
  '', 'Toda tabla hab_* (también las futuras) aparece en hab_borrar_datos_de');
select pruebas.ok(has_function_privilege('authenticated', 'public.hab_borrar_mis_datos(text)', 'execute')
  and not has_function_privilege('authenticated', 'public.hab_borrar_datos_de(uuid, text)', 'execute')
  and not has_function_privilege('anon', 'public.hab_borrar_datos_de(uuid, text)', 'execute'),
  'Los privilegios de las dos funciones siguen igual (la interna no se llama desde la API)');

rollback;
