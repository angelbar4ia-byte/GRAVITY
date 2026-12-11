/// Códigos de error de la función de voz (spec fase-8 registro por voz, 7.3).
///
/// Los errores de voz **son códigos**: nunca llevan texto dictado, montos ni
/// comercios. La pantalla muestra el mensaje fijo de cada código.
library;

/// Conjunto cerrado de errores del reconocimiento y de la interpretación.
enum CodigoErrorVoz {
  sinPermiso,
  sinModeloLocal,
  sinReconocedor,
  ocupado,
  sinAudio,
  noEntendi,
  tiempo,
  desconocido,
}

/// Error de voz: solo lleva su [codigo]. Su `toString` es constante.
class ErrorVoz implements Exception {
  const ErrorVoz(this.codigo);

  final CodigoErrorVoz codigo;

  @override
  String toString() => 'ErrorVoz(${codigo.name})';
}

/// Convierte la clave de error que da el reconocedor del sistema en un
/// [CodigoErrorVoz] y **descarta el texto crudo** (7.3).
///
/// `error_network` y `error_server` con el reconocimiento exigido local
/// significan que algo salió del modo local: se tratan como
/// [CodigoErrorVoz.sinModeloLocal] y nunca se reintenta con red.
CodigoErrorVoz codigoDeErrorDelReconocedor(String clave) {
  switch (clave.trim().toLowerCase()) {
    case 'error_permission':
    case 'error_insufficient_permissions':
      return CodigoErrorVoz.sinPermiso;
    case 'error_network':
    case 'error_network_timeout':
    case 'error_server':
    case 'error_language_unavailable':
    case 'error_language_not_supported':
      return CodigoErrorVoz.sinModeloLocal;
    case 'error_recognizer_busy':
    case 'error_busy':
      return CodigoErrorVoz.ocupado;
    case 'error_audio_error':
    case 'error_audio':
      return CodigoErrorVoz.sinAudio;
    case 'error_no_match':
    case 'error_speech_timeout':
      return CodigoErrorVoz.noEntendi;
    case 'error_timeout':
      return CodigoErrorVoz.tiempo;
    case 'error_client':
    case 'error_unavailable':
      return CodigoErrorVoz.sinReconocedor;
    default:
      return CodigoErrorVoz.desconocido;
  }
}
