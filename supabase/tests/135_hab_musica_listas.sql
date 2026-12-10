-- Bicicleta (Fase 8, B2, CA-B-23, PB-14): enlaces de música. Solo https, de 10 a 300 caracteres y, desde 20261156 (B7-M5), solo
-- de un servicio de música permitido (el detalle está en 138_hab_musica_servicios.sql). La tabla es compartida: el gimnasio y la bicicleta leen la misma lista (no tiene
-- columna de módulo, solo de actividad). Cada persona ve solo las suyas. Borrado (decisión del dueño del 25/nov/2026, la
-- música será un módulo propio): el alcance «bicicleta» NO borra las listas; «entrenamiento» tampoco; solo «todo».
begin;

select pruebas.como('ana@ejemplo.test');

-- ---------------------------------------------------------------- enlace: solo https
select pruebas.igual(pruebas.afecta($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'Spotify (ejemplo)', 'bicicleta', 'spotify', 'https://open.spotify.com/playlist/abc123', 1, now()),
         (gen_random_uuid(), 'Amazon Music (ejemplo)', 'fuerza', 'amazon_music', 'https://music.amazon.com/playlists/xyz', 2, now()),
         (gen_random_uuid(), 'Otra app (ejemplo)', 'traslado', 'otra', 'https://music.youtube.com/playlist?list=7&x=y#parte', 3, now())$$), 3,
  'Enlaces https de varios servicios de música entran (el anfitrión debe ser de la lista de 138)');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', 'bicicleta', 'otra', 'http://open.spotify.com/lista/1', 4, now())$$, 'http sin cifrar se rechaza', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', 'bicicleta', 'otra', 'HTTPS://open.spotify.com/lista/1', 4, now())$$, 'El esquema va en minúsculas: HTTPS:// se rechaza', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', 'bicicleta', 'otra', 'javascript:alert(1)//https://x.example', 4, now())$$, 'javascript: se rechaza', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', 'bicicleta', 'otra', 'intent://open.spotify.com/lista#Intent;scheme=https;end', 4, now())$$, 'intent: se rechaza', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', 'bicicleta', 'otra', 'file:///sdcard/Download/lista.m3u', 4, now())$$, 'file: se rechaza', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', 'bicicleta', 'otra', 'content://media/external/audio/lista', 4, now())$$, 'content: se rechaza', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', 'bicicleta', 'otra', 'tel:+525555555555', 4, now())$$, 'tel: se rechaza (no es un enlace de música)', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', 'bicicleta', 'otra', 'sms:+525555555555?body=hola', 4, now())$$, 'sms: se rechaza', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', 'bicicleta', 'otra', 'geo:19.4326,-99.1332', 4, now())$$, 'geo: se rechaza (eso es una ruta, va en el dispositivo)', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', 'bicicleta', 'otra', 'open.spotify.com/lista/1', 4, now())$$, 'Sin esquema se rechaza', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', 'bicicleta', 'otra', 'https://open.spotify.com/mi lista', 4, now())$$, 'Un enlace con espacios se rechaza', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', 'bicicleta', 'otra', E'https://open.spotify.com/lista\n', 4, now())$$, '… ni con salto de línea', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', 'bicicleta', 'otra', null, 4, now())$$, 'El enlace es obligatorio', '23502');

-- ---------------------------------------------------------------- enlace: de 10 a 300 caracteres
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', 'bicicleta', 'otra', 'https://', 4, now())$$, 'Solo el esquema (8 caracteres) se rechaza', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', 'bicicleta', 'otra', 'https://a', 4, now())$$, '9 caracteres se rechaza', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', 'bicicleta', 'otra', 'https://ab', 4, now())$$, '10 caracteres con un anfitrión que no es de música se rechaza (desde B7-M5 el mínimo útil es el de https://youtu.be)', '23514');
select pruebas.igual(pruebas.afecta($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'Corto', 'bicicleta', 'otra', 'https://youtu.be', 4, now())$$), 1, 'El enlace permitido más corto (16 caracteres) entra');
select pruebas.igual(pruebas.afecta($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'Largo', 'bicicleta', 'otra', 'https://open.spotify.com/' || repeat('a', 275), 5, now())$$), 1, '300 caracteres entra');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', 'bicicleta', 'otra', 'https://open.spotify.com/' || repeat('a', 276), 6, now())$$, '301 caracteres se rechaza', '23514');

-- ---------------------------------------------------------------- las demás columnas
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), '   ', 'bicicleta', 'otra', 'https://open.spotify.com/x', 6, now())$$, 'nombre vacío', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), repeat('n', 61), 'bicicleta', 'otra', 'https://open.spotify.com/x', 6, now())$$, 'nombre de 61 caracteres', '23514');
select pruebas.igual(pruebas.afecta($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), repeat('n', 60), 'bicicleta', 'otra', 'https://open.spotify.com/x', 6, now())$$), 1, 'nombre de 60 caracteres entra');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', 'yoga', 'otra', 'https://open.spotify.com/x', 7, now())$$, 'actividad fuera de la lista', '23514');
select pruebas.igual(pruebas.afecta($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  select gen_random_uuid(), 'A ' || a, a, 'otra', 'https://open.spotify.com/' || a, 7, now()
  from unnest(array['bicicleta', 'fuerza', 'regenerativo', 'traslado', 'devocional',
                    'cocinar', 'leer', 'trabajar', 'descansar', 'otra']) a$$), 10,
  'Las diez actividades entran por la columna actividad (las cinco de antes y, desde 20261158, cocinar, leer, trabajar, descansar y otra)');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', 'Cocinar', 'otra', 'https://open.spotify.com/x', 7, now())$$, 'actividad con mayúscula', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', 'spotify', 'otra', 'https://open.spotify.com/x', 7, now())$$, 'actividad que es un servicio', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', '', 'otra', 'https://open.spotify.com/x', 7, now())$$, 'actividad vacía', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', 'bicicleta', 'youtube', 'https://open.spotify.com/x', 8, now())$$, 'app fuera de spotify, amazon_music y otra', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', 'bicicleta', 'otra', 'https://open.spotify.com/x', 0, now())$$, 'orden 0', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', 'bicicleta', 'otra', 'https://open.spotify.com/x', 21, now())$$, 'orden 21', '23514');
select pruebas.igual(pruebas.afecta($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'Orden 20', 'bicicleta', 'otra', 'https://open.spotify.com/x', 20, now())$$), 1, 'orden 20 entra');
select pruebas.falla($$update public.hab_musica_listas set enlace = 'http://open.spotify.com/x' where nombre = 'Corto'$$, 'Cambiar el enlace a http también se rechaza', '23514');
select pruebas.igual(pruebas.afecta($$update public.hab_musica_listas set enlace = 'https://soundcloud.com/nueva' where nombre = 'Corto'$$), 1, '… y a otro https entra');

-- ---------------------------------------------------------------- compartida entre el gimnasio y la bicicleta
select pruebas.ok((select count(*) = 0 from information_schema.columns
  where table_schema = 'public' and table_name = 'hab_musica_listas' and column_name ~* '(modulo|gimnasio|bici)'),
  'La tabla no tiene columna de módulo: una lista de «fuerza» y una de «bicicleta» son del mismo lugar');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_musica_listas where actividad = 'fuerza'$$), 2,
  'La consulta que haría el gimnasio (actividad fuerza) ve sus listas…');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_musica_listas where actividad = 'bicicleta'$$), 6,
  '… la que haría la bicicleta (actividad bicicleta) ve las suyas…');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_musica_listas$$), 17, '… y cualquiera de las dos puede leer todas (17 en total)');

-- ---------------------------------------------------------------- cada persona ve solo las suyas
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_musica_listas$$), 0, 'La pareja no ve las listas de Ana');
select pruebas.igual(pruebas.afecta($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'La de Alex', 'fuerza', 'amazon_music', 'https://music.amazon.com/alex', 1, now())$$), 1, 'Alex guarda la suya');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_musica_listas$$), 1, '… y solo ve esa');
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_musica_listas where nombre = 'La de Alex'$$), 0, 'Ana tampoco ve la de Alex');
select pruebas.como('marta@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_musica_listas$$), 0, 'La cuenta maestra no ve ninguna');
select pruebas.como('diana@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_musica_listas$$), 0, 'ni la cuidadora');
select pruebas.como('casa@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_musica_listas$$), 0, 'ni la cuenta Hogar');
select pruebas.como_anon();
select pruebas.falla($$select * from public.hab_musica_listas$$, 'ni anon', '42501');

-- ---------------------------------------------------------------- borrado: la música no se va con la bicicleta (25/nov/2026)
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_musica_listas$$), 1, 'Alex tiene su lista (para comprobar que nadie la toca)');
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_musica_listas$$), 17, 'Ana parte de sus 17 listas');
select public.hab_borrar_mis_datos('bicicleta');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_musica_listas$$), 17,
  'hab_borrar_mis_datos(bicicleta) NO borra las listas de música (el módulo de música es aparte)');
select public.hab_borrar_mis_datos('entrenamiento');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_musica_listas$$), 17, '… ni entrenamiento');
select public.hab_borrar_mis_datos('sensibles');
select public.hab_borrar_mis_datos('diario');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_musica_listas$$), 17, '… ni sensibles ni diario');
select public.hab_borrar_mis_datos('todo');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_musica_listas$$), 0, 'hab_borrar_mis_datos(todo) SÍ las borra');
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_musica_listas$$), 1, '… y no toca la lista de Alex');

rollback;
