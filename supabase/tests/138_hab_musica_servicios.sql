-- B7-M5 (revisión de la bicicleta, fase 8) y decisión del dueño del 7/dic/2026: las listas de música solo aceptan un
-- enlace https de un servicio de música permitido. Un enlace de ruta o de mapa (Strava, Komoot, Google Maps,
-- OpenStreetMap, Wikiloc, AllTrails, Waze, geo:, .gpx...) no sube a Supabase como «lista de música».
-- Migración: 20261156000000_habitos_musica_servicios_permitidos.sql. 135_hab_musica_listas.sql cubre el resto del enlace.
begin;

-- ---------------------------------------------------------------- la restricción existe, validada, y las anteriores siguen
select pruebas.ok((select count(*) = 1 from pg_constraint
  where conrelid = 'public.hab_musica_listas'::regclass and conname = 'hab_musica_listas_enlace_servicio' and contype = 'c'),
  'Existe la restricción hab_musica_listas_enlace_servicio');
select pruebas.ok((select convalidated from pg_constraint
  where conrelid = 'public.hab_musica_listas'::regclass and conname = 'hab_musica_listas_enlace_servicio'),
  '… y está validada (no había filas viejas con otro anfitrión)');
select pruebas.ok((select count(*) = 1 from pg_constraint
  where conrelid = 'public.hab_musica_listas'::regclass and conname = 'hab_musica_listas_enlace_check' and contype = 'c'),
  'La restricción original (10 a 300, https://, sin espacios) sigue');

select pruebas.como('ana@ejemplo.test');

-- ---------------------------------------------------------------- cada servicio permitido entra
do $$
declare
  v_enlace text;
  v_n int := 0;
begin
  foreach v_enlace in array array[
    'https://open.spotify.com/playlist/37i9dQZF1DXcBWIGoYBM5M',
    'https://spotify.link/AbCdEf123',
    'https://music.amazon.com/playlists/B01234ABCD',
    'https://music.amazon.com.mx/playlists/B01234ABCD',
    'https://music.amazon.com.br/playlists/B01234ABCD',
    'https://music.amazon.com.au/playlists/B01234ABCD',
    'https://music.amazon.co.uk/playlists/B01234ABCD',
    'https://music.amazon.co.jp/playlists/B01234ABCD',
    'https://music.amazon.ca/playlists/B01234ABCD',
    'https://music.amazon.de/playlists/B01234ABCD',
    'https://music.amazon.es/playlists/B01234ABCD',
    'https://music.amazon.fr/playlists/B01234ABCD',
    'https://music.amazon.it/playlists/B01234ABCD',
    'https://music.amazon.in/playlists/B01234ABCD',
    'https://music.amazon.nl/playlists/B01234ABCD',
    'https://music.youtube.com/playlist?list=PLabc123',
    'https://youtube.com/playlist?list=PLabc123',
    'https://www.youtube.com/playlist?list=PLabc123',
    'https://youtu.be/abc123XYZ',
    'https://music.apple.com/mx/playlist/mi-lista/pl.u-abc',
    'https://deezer.com/playlist/123456',
    'https://www.deezer.com/mx/playlist/123456',
    'https://dzr.page.link/AbCd',
    'https://soundcloud.com/usuario/sets/lista',
    'https://on.soundcloud.com/AbCd',
    'https://tidal.com/browse/playlist/abc-123',
    'https://listen.tidal.com/playlist/abc-123'
  ] loop
    perform pruebas.igual(pruebas.afecta(format($q$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
      values (gen_random_uuid(), 'Permitida', 'bicicleta', 'otra', %L, 1, now())$q$, v_enlace)), 1, 'Entra: ' || v_enlace);
    v_n := v_n + 1;
  end loop;
  perform pruebas.igual(v_n, 27, 'Se probaron los 27 anfitriones/enlaces permitidos');
end $$;

-- ---------------------------------------------------------------- mayúsculas y minúsculas del anfitrión
-- Un anfitrión es el mismo en cualquier caso (el DNS no distingue); el esquema, no: HTTPS:// se rechaza (135).
select pruebas.igual(pruebas.afecta($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'Mayús 1', 'bicicleta', 'spotify', 'https://OPEN.SPOTIFY.COM/playlist/abc', 1, now())$$), 1, 'Anfitrión en mayúsculas entra');
select pruebas.igual(pruebas.afecta($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'Mayús 2', 'bicicleta', 'spotify', 'https://Open.Spotify.Com/playlist/abc', 1, now())$$), 1, 'Anfitrión en mayúsculas y minúsculas mezcladas entra');
select pruebas.igual(pruebas.afecta($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'Mayús 3', 'bicicleta', 'amazon_music', 'https://Music.Amazon.COM.MX/playlists/abc', 1, now())$$), 1, 'Amazon Music con mayúsculas entra');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', 'bicicleta', 'spotify', 'HTTPS://open.spotify.com/playlist/abc', 1, now())$$, 'El esquema HTTPS:// sigue rechazado', '23514');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'X', 'bicicleta', 'spotify', 'Https://open.spotify.com/playlist/abc', 1, now())$$, 'El esquema Https:// también', '23514');

-- ---------------------------------------------------------------- anfitriones falsos, con usuario, con puerto, http
do $$
declare
  v_caso text[];
begin
  foreach v_caso slice 1 in array array[
    ['https://open.spotify.com.evil.com/playlist/abc',            'subdominio falso: open.spotify.com.evil.com'],
    ['https://evilspotify.com/playlist/abc',                      'dominio parecido: evilspotify.com'],
    ['https://evil-open.spotify.com/playlist/abc',                'prefijo pegado: evil-open.spotify.com'],
    ['https://xopen.spotify.com/playlist/abc',                    'prefijo sin punto: xopen.spotify.com'],
    ['https://spotify.com/playlist/abc',                          'spotify.com sin open.'],
    ['https://www.spotify.com/playlist/abc',                      'www.spotify.com (no está en la lista)'],
    ['https://open.spotify.com.mx/playlist/abc',                  'open.spotify.com.mx'],
    ['https://open.spotify.com./playlist/abc',                    'punto final: open.spotify.com.'],
    ['https://open-spotify.com/playlist/abc',                     'guion en lugar de punto'],
    ['https://openXspotify.com/playlist/abc',                     'una letra en lugar del punto'],
    ['https://usuario@open.spotify.com/playlist/abc',             'usuario@host'],
    ['https://usuario:clave@open.spotify.com/playlist/abc',       'usuario:clave@host'],
    ['https://open.spotify.com@evil.com/playlist/abc',            'host@evil.com (el host real es evil.com)'],
    ['https://evil.com@open.spotify.com/playlist/abc',            'evil.com@host (con usuario)'],
    ['https://open.spotify.com:443/playlist/abc',                 'con puerto 443'],
    ['https://open.spotify.com:8080/playlist/abc',                'con puerto 8080'],
    ['https://open.spotify.com:/playlist/abc',                    'con dos puntos y sin puerto'],
    ['https://open.spotify.com\@evil.com/playlist/abc',           'barra invertida antes de la arroba'],
    ['https://evil.com\.open.spotify.com/playlist/abc',           'barra invertida dentro del anfitrión'],
    ['https://open.spotify.com%2eevil.com/playlist/abc',          'punto codificado %2e'],
    ['https://open.spotify.com%00.evil.com/playlist/abc',         'byte nulo codificado %00'],
    ['https:///open.spotify.com/playlist/abc',                    'anfitrión vacío y el servicio en la ruta'],
    ['https://evil.com/open.spotify.com/playlist',                'el servicio solo aparece en la ruta'],
    ['https://evil.com?open.spotify.com/playlist',                'el servicio solo aparece en la consulta'],
    ['https://evil.com#open.spotify.com/playlist',                'el servicio solo aparece en el fragmento'],
    ['https://music.amazon.xyz/playlists/abc',                    'music.amazon con un dominio de nivel superior que no es de la lista'],
    ['https://music.amazon.com.evil.com/playlists/abc',           'music.amazon.com.evil.com'],
    ['https://music.amazon/playlists/abc',                        'music.amazon sin tienda'],
    ['https://amazon.com/music/playlists/abc',                    'amazon.com (no es music.amazon)'],
    ['https://m.youtube.com/playlist?list=abc',                   'm.youtube.com (no está en la lista)'],
    ['https://youtube.com.evil.com/playlist?list=abc',            'youtube.com.evil.com'],
    ['https://evilyoutu.be/abc',                                  'evilyoutu.be'],
    ['https://youtu.be.evil.com/abc',                             'youtu.be.evil.com'],
    ['https://open.deezer.com/playlist/1',                        'open.deezer.com (no está en la lista)'],
    ['https://api.soundcloud.com/playlists/1',                    'api.soundcloud.com (no está en la lista)'],
    ['https://tidal.com.evil.com/playlist/1',                     'tidal.com.evil.com'],
    ['http://open.spotify.com/playlist/abc',                      'http en lugar de https'],
    ['http://music.youtube.com/playlist?list=abc',                'http con YouTube Music'],
    ['//open.spotify.com/playlist/abc',                           'sin esquema (//host)'],
    ['open.spotify.com/playlist/abc',                             'sin esquema'],
    ['https://open.spotify.com /playlist/abc',                    'espacio dentro del anfitrión'],
    ['https:// open.spotify.com/playlist/abc',                    'espacio después del esquema'],
    ['https://open.spotify.com/playlist/a bc',                    'espacio en la ruta'],
    [E'https://open.spotify.com/playlist/abc\n',                  'salto de línea al final'],
    [E'https://open.spotify.com\n.evil.com/playlist/abc',         'salto de línea dentro del anfitrión'],
    [E'https://open.spotify.com\t/playlist/abc',                  'tabulador']
  ] loop
    perform pruebas.falla(format($q$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
      values (gen_random_uuid(), 'Falsa', 'bicicleta', 'otra', %L, 1, now())$q$, v_caso[1]), 'Se rechaza: ' || v_caso[2], '23514');
  end loop;
end $$;

-- ---------------------------------------------------------------- los enlaces de ruta del informe B7 se rechazan
do $$
declare
  v_caso text[];
begin
  foreach v_caso slice 1 in array array[
    ['https://www.google.com/maps/place/Casa/@19.4326,-99.1332,17z',                          'Google Maps con @lat,lon (lo aceptaba la sonda B7-6)'],
    ['https://www.google.com/maps/place/Parque/data=!3d19.432608!4d-99.133208',               'Google Maps con !3d…!4d…'],
    ['https://maps.app.goo.gl/AbCdEfGh12345',                                                  'enlace corto maps.app.goo.gl'],
    ['https://goo.gl/maps/AbCdEfGh12345',                                                      'enlace corto goo.gl/maps'],
    ['https://maps.google.com/?q=19.4326,-99.1332',                                            'maps.google.com con q=lat,lon'],
    ['https://www.openstreetmap.org/#map=16/19.4326/-99.1332',                                 'OpenStreetMap con #map=16/lat/lon'],
    ['https://www.openstreetmap.org/?lat=19.4326&lon=-99.1332&zoom=16',                        'OpenStreetMap con ?lat=…&lon=…'],
    ['https://www.strava.com/routes/3456789012',                                               'Strava (ruta)'],
    ['https://strava.app.link/AbCdEf',                                                         'Strava (enlace corto)'],
    ['https://www.komoot.com/tour/123456789',                                                  'Komoot'],
    ['https://www.komoot.com/es-es/tour/123456789?share_token=abc',                            'Komoot con token'],
    ['https://www.wikiloc.com/cycling-trails/ruta-123456',                                     'Wikiloc'],
    ['https://www.alltrails.com/trail/mexico/ciudad-de-mexico/ruta',                           'AllTrails'],
    ['https://ridewithgps.com/routes/12345678',                                                'RideWithGPS'],
    ['https://connect.garmin.com/modern/course/123456789',                                     'Garmin Connect'],
    ['https://waze.com/ul?ll=19.4326,-99.1332&navigate=yes',                                   'Waze'],
    ['https://www.waze.com/live-map/directions?to=ll.19.4326%2C-99.1332',                      'Waze (directions)'],
    ['https://musica.ejemplo.test/ruta/sabado.gpx',                                            'archivo .gpx en un anfitrión cualquiera'],
    ['https://open.spotify.com.evil.com/ruta.gpx',                                             '.gpx con anfitrión parecido'],
    ['geo:19.4326,-99.1332',                                                                   'geo: con coordenadas'],
    ['geo:0,0?q=19.4326,-99.1332(Casa)',                                                       'geo: con consulta'],
    ['https://musica.ejemplo.test/lista/1',                                                    'un anfitrión cualquiera que no es de música'],
    ['https://www.google.com/',                                                                'google.com'],
    ['https://example.com/playlist/abc',                                                       'example.com']
  ] loop
    perform pruebas.falla(format($q$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
      values (gen_random_uuid(), 'Ruta', 'bicicleta', 'otra', %L, 1, now())$q$, v_caso[1]), 'Se rechaza: ' || v_caso[2], '23514');
  end loop;
end $$;

-- ---------------------------------------------------------------- la regla rige también al cambiar el enlace
select pruebas.falla($$update public.hab_musica_listas set enlace = 'https://www.strava.com/routes/3456789012' where nombre = 'Permitida' and enlace like '%spotify.com/playlist/37i9%'$$,
  'Cambiar un enlace de música por uno de Strava se rechaza', '23514');
select pruebas.falla($$update public.hab_musica_listas set enlace = 'https://open.spotify.com.evil.com/x' where nombre = 'Mayús 1'$$,
  'Cambiar el enlace por un subdominio falso se rechaza', '23514');
select pruebas.igual(pruebas.afecta($$update public.hab_musica_listas set enlace = 'https://music.apple.com/mx/playlist/otra/pl.u-xyz' where nombre = 'Mayús 1'$$), 1,
  'Cambiar el enlace por otro servicio de música sí entra');
select pruebas.igual(pruebas.afecta($$update public.hab_musica_listas set nombre = 'Otro nombre' where nombre = 'Mayús 2'$$), 1,
  'Cambiar solo el nombre de una lista con un enlace permitido entra');

-- ---------------------------------------------------------------- también por el camino del upsert que usa la app
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values ('f8800000-0000-4000-8000-0000000000a1', 'Ruta', 'bicicleta', 'otra', 'https://www.komoot.com/tour/123456789', 1, now())
  on conflict (persona_id, id) do update set enlace = excluded.enlace$$, 'El upsert con una ruta de Komoot se rechaza', '23514');
select pruebas.igual(pruebas.afecta($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values ('f8800000-0000-4000-8000-0000000000a2', 'Lista', 'bicicleta', 'spotify', 'https://open.spotify.com/playlist/uno', 1, now())
  on conflict (persona_id, id) do update set enlace = excluded.enlace$$), 1, 'El upsert de una lista de Spotify entra');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values ('f8800000-0000-4000-8000-0000000000a2', 'Lista', 'bicicleta', 'spotify', 'https://www.strava.com/routes/3456789012', 1, now())
  on conflict (persona_id, id) do update set enlace = excluded.enlace$$, 'El upsert que cambia la lista a una ruta de Strava se rechaza', '23514');

-- ---------------------------------------------------------------- se conservan las reglas de longitud (10 a 300) con un anfitrión permitido
select pruebas.igual(pruebas.afecta(format($q$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'Larga', 'bicicleta', 'spotify', %L, 1, now())$q$, 'https://open.spotify.com/' || repeat('a', 275))), 1, '300 caracteres con un anfitrión permitido entra');
select pruebas.falla(format($q$insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'Larga', 'bicicleta', 'spotify', %L, 1, now())$q$, 'https://open.spotify.com/' || repeat('a', 276)), '301 caracteres con un anfitrión permitido se rechaza', '23514');

-- ---------------------------------------------------------------- con la columna actividades (20261158) la regla del enlace sigue igual
select pruebas.igual(pruebas.afecta($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'Varias', array['cocinar', 'leer'], 'spotify', 'https://open.spotify.com/playlist/varias', 1, now())$$), 1,
  'Una lista de Spotify para varias actividades entra');
select pruebas.falla($$insert into public.hab_musica_listas (id, nombre, actividades, app, enlace, orden, modificado_en)
  values (gen_random_uuid(), 'Varias', array['cocinar', 'leer'], 'otra', 'https://www.strava.com/routes/3456789012', 1, now())$$,
  'Una ruta de Strava para varias actividades se rechaza (la restricción de los 27 anfitriones sigue)', '23514');
select pruebas.ok((select convalidated from pg_constraint
  where conrelid = 'public.hab_musica_listas'::regclass and conname = 'hab_musica_listas_enlace_servicio'),
  'La restricción de los 27 anfitriones sigue validada tras 20261158');

rollback;
