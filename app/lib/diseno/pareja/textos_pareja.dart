/// Textos fijos de la interfaz del modo pareja (decisión D31, 8/dic/2026).
///
/// Son palabras de la **interfaz** (interruptor, fases, avisos, confirmación),
/// dichas con honestidad y sin culpa: qué se compartiría, qué **nunca** se
/// comparte y cómo se deja de compartir. Los nombres de las personas llegan
/// como datos y se insertan con [FrasesPareja].
///
/// Tono: sin signos de exclamación y sin las palabras que culpan (*fallaste,
/// fracaso, perdiste, culpa, castigo, vergüenza*); sin la palabra «racha».
library;

/// Los textos fijos; las pruebas los recorren para revisar el tono.
abstract final class TextosPareja {
  // --- El interruptor y sus fases ------------------------------------------
  static const tituloTarjeta = 'Modo pareja';
  static const interruptor = 'Salgo con mi pareja';
  static const estadoApagado = 'Apagado: tu salida se queda para ti';
  static const estadoEsperando = 'Esperando a que acepte';
  static const apagadoIntro =
      'Si sales con tu pareja, puedes compartir solo tu salida planeada. Si '
      'sales solo, se queda para ti.';

  // --- Qué se comparte y qué nunca ------------------------------------------
  static const seCompartiria =
      'Se compartiría: el día, la hora y la duración prevista de tu salida.';
  static const seComparte =
      'Se comparte: el día, la hora y la duración prevista de tu salida.';
  static const nuncaSeComparte =
      'Nunca se comparte: la ruta, la ubicación, la distancia, tu bicicleta '
      'ni tu contacto.';
  static const dosAceptan =
      'Para compartir, las dos personas tienen que aceptar. Puedes dejar de '
      'compartir cuando quieras.';

  // --- Apagado: quién puede activarlo ---------------------------------------
  static const elegirParejaEtiqueta = 'CON QUIÉN';
  static const elegirParejaAyuda = 'Elige a tu pareja para poder activarlo.';
  static const sinCandidatas =
      'Para activarlo hace falta otra persona de tu hogar que use Hábitos.';
  static const soloVerDesdeLaptop =
      'Desde la laptop puedes ver y dejar de compartir. Para activarlo, usa '
      'tu teléfono.';

  // --- Esperando ------------------------------------------------------------
  static const esperandoDetalle =
      'Todavía no se comparte nada. Cuando acepte, se compartirá solo la '
      'salida planeada.';
  static const retirarOferta = 'Retirar mi oferta';

  // --- Con oferta -----------------------------------------------------------
  static const ofertaDetalle =
      'Si aceptas, las dos personas verán la salida planeada de la otra: día, '
      'hora y duración prevista.';
  static const aceptar = 'Aceptar';
  static const rechazar = 'Rechazar';
  static const aunNoSeComparteNada = 'Todavía no se comparte nada.';
  static const necesitasElTelefono = 'Para aceptar, usa tu teléfono.';

  // --- Activo ---------------------------------------------------------------
  static const activoDetalle =
      'Tu pareja ve el día, la hora y la duración prevista de tu salida, y tú '
      'la de ella.';
  static const dejarDeCompartir = 'Dejar de compartir';

  // --- Confirmación de dejar de compartir -----------------------------------
  static const confirmaTitulo = '¿Dejar de compartir?';
  static const confirmaCuerpoActivo =
      'Se cierra para las dos y se borra lo que se compartió: tu salida '
      'planeada y la de tu pareja. Para volver a compartir, las dos tienen '
      'que aceptar otra vez.';
  static const confirmaCuerpoEsperando =
      'Se retira tu oferta. Todavía no se compartió nada.';
  static const confirmaSeguir = 'Seguir compartiendo';
  static const confirmaMantener = 'Mantener mi oferta';

  // --- Filas de salida (solo lectura y mía) ----------------------------------
  static const sinSalidaDeLaPareja =
      'Tu pareja todavía no comparte una salida planeada.';
  static const porCompartir = 'Por compartir';
  static const porCompartirDetalle =
      'Sin señal: se enviará a tu pareja cuando haya conexión.';
  static const soloLectura = 'Solo lectura';

  // --- Aviso del caso 55000 --------------------------------------------------
  static const avisoActivaTitulo = 'Activa el modo pareja';
  static const avisoActivaCuerpo =
      'Para compartir tu salida, tu pareja y tú tienen que aceptar. Mientras '
      'tanto, tu salida planeada solo la ves tú.';
  static const irAlModo = 'Ir al modo pareja';
  static const avisoActivaLaptop = 'Actívalo desde tu teléfono.';

  // --- Estados de cada componente (vacío, cargando, sin conexión, error) ----
  static const cargando = 'Cargando el modo pareja…';
  static const sinConexion =
      'Sin conexión. No se pudo ver el estado del modo pareja; no se cambió '
      'nada.';
  static const errorGenerico =
      'No se pudo cargar el modo pareja. Puedes intentarlo otra vez.';
  static const reintentar = 'Reintentar';
}

/// Frases con nombres de personas. Reciben el nombre ya armado: **solo** el de
/// la pareja vigente (`nombreDeLaPareja`) o el de quien ofrece o recibe una
/// oferta.
abstract final class FrasesPareja {
  /// «Compartiendo con Ana»; sin nombre, «Compartiendo con tu pareja».
  static String compartiendoCon(String? nombre) =>
      'Compartiendo con ${_o(nombre)}';

  /// «Se lo ofreciste a Ana.»
  static String seLoOfreciste(String nombre) => 'Se lo ofreciste a $nombre.';

  /// «Ana te ofrece compartir su salida planeada.»
  static String ofertaDe(String nombre) =>
      '$nombre te ofrece compartir su salida planeada.';

  static String aceptarOfertaDe(String nombre) =>
      'Aceptar la oferta de $nombre';

  static String rechazarOfertaDe(String nombre) =>
      'Rechazar la oferta de $nombre';

  static String elegirA(String nombre) => 'Elegir a $nombre como mi pareja';

  /// «¿Dejar de compartir con Ana?»
  static String confirmaTituloCon(String? nombre) =>
      nombre == null || nombre.isEmpty
      ? TextosPareja.confirmaTitulo
      : '¿Dejar de compartir con $nombre?';

  /// «Mi pareja sale el sábado a las 8:00, unas 4 h».
  static String miParejaSale(String cuando, String hora, String duracion) =>
      'Mi pareja sale $cuando a las $hora, $duracion';

  /// «Tu pareja ve tu salida: el sábado a las 8:00, unas 4 h».
  static String tuSalida(String cuando, String hora, String duracion) =>
      'Tu pareja ve tu salida: $cuando a las $hora, $duracion';

  /// «Tu salida, por compartir: el sábado a las 8:00, unas 4 h».
  static String tuSalidaPorCompartir(
    String cuando,
    String hora,
    String duracion,
  ) => 'Tu salida, por compartir: $cuando a las $hora, $duracion';

  /// «Lo comparte Ana».
  static String loComparte(String nombre) => 'Lo comparte $nombre';

  static String _o(String? nombre) =>
      nombre == null || nombre.trim().isEmpty ? 'tu pareja' : nombre;
}
