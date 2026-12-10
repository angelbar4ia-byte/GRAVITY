-- =============================================================================
-- GRAVITY · Fase 8 · Hábitos · Listas de música: el enlace solo puede ser de un servicio de música (B7-M5)
-- =============================================================================
-- Hallazgo B7-M5 de docs/revisiones/fase-8-bicicleta.md y decisión del dueño (7/dic/2026): las listas de música
-- solo aceptan servicios de música. Hasta ahora `hab_musica_listas.enlace` aceptaba cualquier `https://...` de 10 a 300
-- caracteres, y un enlace de ruta o de mapa (Strava, Komoot, Google Maps, OpenStreetMap, Wikiloc, AllTrails, Waze...)
-- pasaba como si fuera música y subía a Supabase en claro: una ubicación en la nube, contra la letra de la decisión D-B.
-- La app ya no puede cerrar sola esa puerta (la regla del dominio solo reconoce un par «lat,lon»), y el servidor sí.
--
-- QUÉ HACE (solo hacia adelante: NO edita 20261153000000_habitos_bicicleta.sql ni ninguna otra):
-- agrega la restricción `hab_musica_listas_enlace_servicio`, que toma el ANFITRIÓN del enlace (lo que hay entre
-- `https://` y la primera `/`, `?` o `#`) y exige que sea EXACTAMENTE uno de estos servicios (se compara sin distinguir
-- mayúsculas, porque un anfitrión es el mismo en cualquier caso; el esquema `https://` sí va en minúsculas, como ya
-- exigía la restricción original, que se conserva entera):
--
--   Spotify       open.spotify.com, spotify.link
--   Amazon Music  music.amazon.<tienda>, con <tienda> una de: com, com.mx, com.br, com.au, co.uk, co.jp, ca, de, es,
--                 fr, it, in, nl   (lista explícita y no `music.amazon.*`: un comodín dejaría pasar `music.amazon.xyz`
--                 o cualquier dominio de nivel superior que Amazon no controla)
--   YouTube       music.youtube.com, youtube.com, www.youtube.com, youtu.be
--   Apple Music   music.apple.com
--   Deezer        deezer.com, www.deezer.com, dzr.page.link
--   SoundCloud    soundcloud.com, on.soundcloud.com
--   Tidal         tidal.com, listen.tidal.com
--
-- Como el anfitrión es el texto completo entre `https://` y la primera `/`, `?` o `#`, quedan rechazados sin reglas
-- aparte: un usuario o contraseña (`usuario@host`, contiene @), un puerto (`host:443`, contiene :), un subdominio falso
-- (`open.spotify.com.evil.com`), un dominio parecido (`evilspotify.com`), un punto final (`youtu.be.`), la barra
-- invertida que algunos navegadores leen como `/` (`open.spotify.com\@evil.com`) y un anfitrión vacío (`https:///x`).
-- Se conservan TODAS las reglas anteriores (la restricción original `hab_musica_listas_enlace_check`: 10 a 300
-- caracteres, `https://` exacto, sin espacios ni caracteres de control).
--
-- La comprobación va escrita dentro de la propia restricción y no en una función aparte: así no hay una función nueva
-- que `authenticated` deba poder ejecutar (la base revoca por omisión el EXECUTE de todas las funciones) ni un segundo
-- sitio donde la lista pueda quedar desactualizada. La lista debe ser la misma que la del dominio de la app
-- (paquetes/habitos_dominio/lib/src/bici/enlaces.dart): quien cambie una cambia la otra, con otra migración.
--
-- FILAS YA GUARDADAS. La restricción se crea NOT VALID (se aplica a toda fila nueva y a toda actualización, sin
-- revisar las que ya hay) y enseguida se intenta VALIDAR. Si alguna fila vieja tiene otro anfitrión, la validación
-- falla, la migración NO se cae (queda un aviso) y la restricción sigue NOT VALID: la fila vieja se queda donde está,
-- pero ya no se puede actualizar (ni reenviar desde la app) sin cambiar el enlace por uno de música. Para encontrarlas:
--   select persona_id, id, enlace from public.hab_musica_listas
--   where not (coalesce(lower(substring(enlace from '^https://([^/?#]*)')) ~ '<la misma expresión>', false));
-- y, ya corregidas, `alter table public.hab_musica_listas validate constraint hab_musica_listas_enlace_servicio;`.
-- La tabla es nueva (20261153) y se espera vacía en la nube.
-- =============================================================================

alter table public.hab_musica_listas
  add constraint hab_musica_listas_enlace_servicio check (
    coalesce(
      lower(substring(enlace from '^https://([^/?#]*)')) ~ (
        '^('
        || 'open\.spotify\.com|spotify\.link'
        || '|music\.amazon\.(com|com\.mx|com\.br|com\.au|co\.uk|co\.jp|ca|de|es|fr|it|in|nl)'
        || '|music\.youtube\.com|youtube\.com|www\.youtube\.com|youtu\.be'
        || '|music\.apple\.com'
        || '|deezer\.com|www\.deezer\.com|dzr\.page\.link'
        || '|soundcloud\.com|on\.soundcloud\.com'
        || '|tidal\.com|listen\.tidal\.com'
        || ')$'
      ),
      false
    )
  ) not valid;

do $$
begin
  alter table public.hab_musica_listas validate constraint hab_musica_listas_enlace_servicio;
exception when check_violation then
  raise notice 'hab_musica_listas: hay enlaces guardados de un servicio que no es de música; la restricción hab_musica_listas_enlace_servicio queda NOT VALID (rige para lo nuevo). Corrígelos y valídala a mano.';
end $$;

comment on constraint hab_musica_listas_enlace_servicio on public.hab_musica_listas is
  'B7-M5: el anfitrión del enlace debe ser un servicio de música permitido (Spotify, Amazon Music, YouTube, Apple Music, '
  'Deezer, SoundCloud, Tidal). Un enlace de ruta o de mapa no entra: una ubicación no sube a la nube.';

comment on column public.hab_musica_listas.enlace is
  'Enlace https a una lista de un servicio de música permitido (restricciones hab_musica_listas_enlace_check: 10 a 300 '
  'caracteres, https:// exacto, sin espacios ni control; y hab_musica_listas_enlace_servicio: el anfitrión debe ser de la '
  'lista cerrada de servicios). Sin usuario, sin puerto, sin otros anfitriones.';
