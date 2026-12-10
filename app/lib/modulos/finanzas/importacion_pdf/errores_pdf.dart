/// Errores del lector de PDF de la app (Fase 8, R6): **códigos cortos y
/// mensajes fijos en español**. Nunca llevan texto del PDF, importes, el nombre
/// del archivo ni una ruta. Los errores del contenido (plantilla no
/// reconocida, cuadre, texto de más…) son de `finanzas_dominio`
/// (`ErrorEstadoCuenta`); aquí están los del **archivo** y de la **librería**.
library;

/// Códigos fijos de los errores del archivo (token que se puede registrar).
abstract final class CodigosPdf {
  static const archivoDemasiadoGrande = 'archivo_demasiado_grande';
  static const archivoVacio = 'archivo_vacio';
  static const noEsPdf = 'no_es_pdf';
  static const conElementosActivos = 'con_elementos_activos';
  static const conArchivoAdjunto = 'con_archivo_adjunto';
  static const conContrasena = 'con_contrasena';
  static const cifrado = 'cifrado';
  static const paginasGiradas = 'paginas_giradas';
  static const danado = 'pdf_danado';
  static const demasiadoTiempo = 'demasiado_tiempo';
  static const cancelado = 'cancelado';
  static const sinLector = 'sin_lector';
  static const noSePudoAbrir = 'no_se_pudo_abrir';
}

const Map<String, String> _mensajes = {
  CodigosPdf.archivoDemasiadoGrande:
      'Este archivo pesa más de 5 MB: no parece un estado de cuenta.',
  CodigosPdf.archivoVacio: 'El archivo está vacío.',
  CodigosPdf.noEsPdf: 'Este archivo no es un PDF.',
  CodigosPdf.conElementosActivos:
      'Este PDF trae elementos activos y no se abre.',
  CodigosPdf.conArchivoAdjunto:
      'Este PDF trae un archivo adjunto y no se abre. Descarga el estado de '
      'cuenta sin adjuntos desde tu banca en línea o captúralo a mano.',
  CodigosPdf.conContrasena:
      'Este PDF está protegido con contraseña y no lo abro. Descarga el '
      'estado de cuenta sin contraseña desde tu banca en línea o captúralo a '
      'mano.',
  CodigosPdf.cifrado:
      'Este PDF está cifrado y no lo abro. Descarga el estado de cuenta sin '
      'protección desde tu banca en línea o captúralo a mano.',
  CodigosPdf.paginasGiradas: 'Este PDF tiene páginas giradas y no lo puedo leer.',
  CodigosPdf.danado: 'Este PDF está dañado o incompleto y no lo puedo leer.',
  CodigosPdf.demasiadoTiempo:
      'Leer este PDF tomó demasiado tiempo y se canceló.',
  CodigosPdf.cancelado: 'Se canceló la lectura.',
  CodigosPdf.sinLector:
      'El lector de PDF no está disponible en este equipo. Captura el estado '
      'a mano.',
  CodigosPdf.noSePudoAbrir: 'No pude abrir este PDF.',
};

/// Un error del archivo o de la librería de PDF. Se compara por código.
class ErrorLecturaPdf implements Exception {
  const ErrorLecturaPdf(this.codigo);

  final String codigo;

  /// Mensaje fijo en español para la persona (sin datos del PDF).
  String get mensaje =>
      _mensajes[codigo] ?? 'No pude leer este archivo como estado de cuenta.';

  /// `true` si la persona lo cancelló (no es un fallo que explicar).
  bool get fueCancelado => codigo == CodigosPdf.cancelado;

  @override
  bool operator ==(Object other) =>
      other is ErrorLecturaPdf && other.codigo == codigo;

  @override
  int get hashCode => codigo.hashCode;

  /// Nunca imprime texto del PDF (R6).
  @override
  String toString() => 'ErrorLecturaPdf($codigo)';
}
