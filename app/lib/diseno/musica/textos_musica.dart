/// Textos fijos de la interfaz del módulo Música (fase 8).
///
/// Son palabras de la **interfaz** (botones, estados, avisos y mensajes de
/// error del formulario). Los nombres de las listas, los servicios y los
/// mensajes del catálogo llegan ya armados como datos.
///
/// Tono: sin signos de exclamación y sin las palabras que culpan (*fallaste,
/// fracaso, perdiste, culpa, castigo, vergüenza*); sin «racha»; sin contenido
/// clínico. Honestidad: GRAVITY no reproduce música ni guarda lo que escuchas;
/// la música se abre en la app de música de la persona.
library;

/// Los textos fijos del módulo; las pruebas los recorren para revisar el tono.
abstract final class TextosMusica {
  // --- Pantalla Música ------------------------------------------------------
  static const titulo = 'Música';
  static const introduccion =
      'Abre tus listas en tu app de música. GRAVITY no reproduce ni guarda lo '
      'que escuchas.';
  static const agregarUnaLista = 'Agregar una lista';
  static const abrir = 'Abrir';
  static const seAbreEnOtraApp = 'Se abre en otra app';
  static const sugerida = 'Sugerida';
  static const principal = 'principal';
  static const sinListasEnLaActividad = 'Aún no tienes música';
  static const posicion = 'Posición';

  // --- Acciones de una lista ------------------------------------------------
  static const masAcciones = 'Más acciones';
  static const editar = 'Editar';
  static const ponerPrimero = 'Poner primero';
  static const quitar = 'Quitar';

  // --- Abrir y no poder abrir (4.7) ----------------------------------------
  static const noSePudoAbrir =
      'No se pudo abrir. Abre tu app de música y busca tu lista.';
  static const copiarElEnlace = 'Copiar el enlace';

  // --- Botón compartido «Música» (6.3) --------------------------------------
  static const botonMusica = 'Música';
  static const agregaUnaLista = 'Agrega una lista';
  static const elegirOtraLista = 'Elegir otra lista';
  static const cargandoBoton = 'Buscando tu lista…';
  static const errorBoton = 'No se pudo buscar tu lista.';

  // --- Hoja «Música para…» --------------------------------------------------
  static const cerrar = 'Cerrar';

  // --- Formulario de una lista (M2) -----------------------------------------
  static const agregarTitulo = 'Agregar una lista';
  static const editarTitulo = 'Editar la lista';
  static const campoNombre = 'Nombre de la lista';
  static const campoEnlace = 'Enlace de la lista';
  static const ayudaNombre =
      'Evita poner nombres de personas en el nombre de la lista.';
  static const ayudaEnlace =
      'Copia el enlace de la lista desde tu app de música (Compartir › '
      'Copiar enlace) y pégalo aquí. Solo se guarda el enlace.';
  static const soloListasDeMusica =
      'Pega aquí solo listas de música: Spotify, Amazon Music, YouTube Music, '
      'YouTube, Apple Music, Deezer, SoundCloud o Tidal.';
  static const errorNombreVacio = 'Ponle un nombre a la lista.';
  static const errorEnlaceVacio = 'Pega el enlace de tu lista.';
  static const errorActividades = 'Elige al menos una actividad.';
  static const actividadesEtiqueta = 'PARA QUÉ LA USAS';
  static const ayudaActividades =
      'Puedes elegir varias. La primera que elijas es la principal.';
  static const elegidasEtiqueta = 'ELEGIDAS, EN ORDEN';
  static const hacerPrincipal = 'Hacer principal';
  static const servicioDetectado = 'Servicio';
  static const guardar = 'Guardar';
  static const guardando = 'Guardando…';
  static const cancelar = 'Cancelar';
  static const guardadoSinConexion =
      'Sin conexión: se guarda en este equipo y se sube cuando haya señal.';

  // --- Estados de cada componente (vacío, cargando, sin conexión, error) ----
  static const vacio = 'Todavía no tienes listas de música.';
  static const vacioDetalle =
      'Agrega una lista y ábrela con un toque desde la bici, el gimnasio, la '
      'cocina y más.';
  static const cargando = 'Cargando tus listas…';
  static const sinConexionGenerico =
      'Sin conexión. Se muestra lo guardado en este equipo.';
  static const errorGenerico =
      'No se pudieron cargar tus listas. Puedes intentarlo otra vez.';
  static const reintentar = 'Reintentar';
}

/// Frases con datos (nombres de listas y actividades).
abstract final class FrasesMusica {
  /// «Música · Cocina tranquila».
  static String botonConLista(String? nombre) =>
      nombre == null || nombre.isEmpty
      ? TextosMusica.botonMusica
      : '${TextosMusica.botonMusica} · $nombre';

  /// Lo que lee el lector de pantalla en el botón con lista sugerida.
  static String botonConListaAccesible(String? nombre, String? servicio) {
    final partes = [
      'Abrir música',
      if (nombre != null && nombre.isNotEmpty) nombre,
      if (servicio != null && servicio.isNotEmpty) 'de $servicio',
      'Se abre en otra app',
    ];
    return partes.join(', ');
  }

  /// «Agrega una lista de música para cocinar».
  static String botonSinListaAccesible(String paraTexto) =>
      'Agrega una lista de música $paraTexto';

  /// «Elegir otra lista de música para cocinar».
  static String elegirOtraAccesible(String paraTexto) =>
      'Elegir otra lista de música $paraTexto';

  /// «Música para cocinar».
  static String musicaPara(String paraTexto) =>
      '${TextosMusica.botonMusica} $paraTexto';

  /// «Aún no tienes música para cocinar.»
  static String aunNoTienesMusica(String paraTexto) =>
      '${TextosMusica.sinListasEnLaActividad} $paraTexto.';

  /// «Lista Cocina tranquila, de Amazon Music, para Cocinar y Leer. ...»
  static String filaAccesible({
    required String nombre,
    required String servicio,
    required String actividades,
    required String principal,
    required int posicion,
    required int total,
    String? sugeridaPara,
  }) {
    final partes = [
      'Lista $nombre',
      'de $servicio',
      'para $actividades',
      if (actividades != principal) 'principal: $principal',
      if (total > 1) 'posición $posicion de $total',
      if (sugeridaPara != null) 'sugerida para $sugeridaPara',
    ];
    return partes.join(', ');
  }

  static String abrirLista(String nombre, String servicio) =>
      'Abrir lista $nombre, de $servicio. ${TextosMusica.seAbreEnOtraApp}';

  static String masAccionesDe(String nombre) =>
      '${TextosMusica.masAcciones} de $nombre';

  static String hacerPrincipalA(String actividad) =>
      '${TextosMusica.hacerPrincipal}: $actividad';

  static String servicio(String texto) =>
      '${TextosMusica.servicioDetectado}: $texto';
}
