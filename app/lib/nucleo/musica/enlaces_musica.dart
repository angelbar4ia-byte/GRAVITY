/// Reglas puras del **enlace** de una lista de música (spec `fase-8-musica.md`
/// 4.5, 4.6 y 5.3; PM-05 y PM-07; CA-M-02 a CA-M-04):
///
/// - [limpiarEnlaceDeMusica]: quita los parámetros de seguimiento (`si` y los
///   `utm_*`) que trae un enlace copiado con «Compartir», **sin tocar** el
///   anfitrión, la ruta ni los parámetros que identifican la lista (`list`, `v`,
///   `t`, `p`, `context`…). Es idempotente y nunca agrega nada.
/// - [servicioDeEnlace]: el servicio (Spotify, Amazon Music…) **derivado del
///   anfitrión**; solo se muestra y rellena la columna `app`. GRAVITY no inicia
///   sesión en ningún servicio (RM3).
///
/// La lista de anfitriones permitidos es **la del dominio**
/// (`anfitrionesDeMusicaPermitidos`, la misma, palabra por palabra, que la
/// restricción del servidor, migración `20261156…`): aquí no se duplica.
library;

import 'package:habitos_dominio/habitos_dominio.dart'
    show anfitrionCrudoDeEnlace, esAnfitrionDeMusica;

/// Nombres de parámetros de seguimiento que se quitan al guardar (en
/// minúsculas). Lista corta y editable (RM8).
const Set<String> parametrosDeSeguimientoExactos = {'si'};

/// Prefijos de parámetros de seguimiento que se quitan al guardar.
const List<String> prefijosDeSeguimiento = ['utm_'];

bool _esDeSeguimiento(String parametro) {
  final cruda = parametro.contains('=')
      ? parametro.substring(0, parametro.indexOf('='))
      : parametro;
  String nombre;
  try {
    nombre = Uri.decodeQueryComponent(cruda);
  } catch (_) {
    nombre = cruda;
  }
  nombre = nombre.toLowerCase();
  return parametrosDeSeguimientoExactos.contains(nombre) ||
      prefijosDeSeguimiento.any(nombre.startsWith);
}

/// El enlace sin los parámetros de seguimiento. Solo reescribe la consulta
/// cuando quita algo: un enlace sin esos parámetros se devuelve igual (sin
/// espacios a los lados). Conserva el orden de los demás parámetros y el
/// fragmento (`#…`).
String limpiarEnlaceDeMusica(String enlace) {
  final t = enlace.trim();
  final almohadilla = t.indexOf('#');
  final sinFragmento = almohadilla < 0 ? t : t.substring(0, almohadilla);
  final fragmento = almohadilla < 0 ? '' : t.substring(almohadilla);
  final interrogacion = sinFragmento.indexOf('?');
  if (interrogacion < 0) return t;
  final base = sinFragmento.substring(0, interrogacion);
  final partes = sinFragmento.substring(interrogacion + 1).split('&');
  if (!partes.any(_esDeSeguimiento)) return t;
  final conservadas = [
    for (final p in partes)
      if (p.isNotEmpty && !_esDeSeguimiento(p)) p,
  ];
  return conservadas.isEmpty
      ? '$base$fragmento'
      : '$base?${conservadas.join('&')}$fragmento';
}

/// El servicio de música de un enlace, por su anfitrión.
enum ServicioDeMusica {
  spotify('Spotify', 'spotify'),
  amazonMusic('Amazon Music', 'amazon_music'),
  youtubeMusic('YouTube Music', 'otra'),
  youtube('YouTube', 'otra'),
  appleMusic('Apple Music', 'otra'),
  deezer('Deezer', 'otra'),
  soundcloud('SoundCloud', 'otra'),
  tidal('Tidal', 'otra');

  const ServicioDeMusica(this.nombre, this.app);

  /// Cómo se muestra («Amazon Music»).
  final String nombre;

  /// El valor de la columna `app` del servidor: `spotify`, `amazon_music` u
  /// `otra` (no se amplía su restricción, PM-05).
  final String app;
}

/// El servicio de [enlace], o `null` si no es un `https` de un anfitrión
/// permitido. Compara el anfitrión **tal como está escrito** (como el
/// servidor): `m.youtube.com` o `music.amazon.xyz` no dan servicio.
ServicioDeMusica? servicioDeEnlace(String enlace) {
  final h = anfitrionCrudoDeEnlace(enlace)?.toLowerCase();
  if (h == null || !esAnfitrionDeMusica(h)) return null;
  if (h == 'open.spotify.com' || h == 'spotify.link') {
    return ServicioDeMusica.spotify;
  }
  if (h.startsWith('music.amazon.')) return ServicioDeMusica.amazonMusic;
  if (h == 'music.youtube.com') return ServicioDeMusica.youtubeMusic;
  if (h == 'youtube.com' || h == 'www.youtube.com' || h == 'youtu.be') {
    return ServicioDeMusica.youtube;
  }
  if (h == 'music.apple.com') return ServicioDeMusica.appleMusic;
  if (h == 'deezer.com' || h == 'www.deezer.com' || h == 'dzr.page.link') {
    return ServicioDeMusica.deezer;
  }
  if (h == 'soundcloud.com' || h == 'on.soundcloud.com') {
    return ServicioDeMusica.soundcloud;
  }
  if (h == 'tidal.com' || h == 'listen.tidal.com') return ServicioDeMusica.tidal;
  return null;
}
