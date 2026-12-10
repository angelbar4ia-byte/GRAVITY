/// La puerta entre un PDF y el dominio (Fase 8, 4.2): [ExtractorDeTextoPdf]
/// recibe los **bytes** de un PDF y entrega un `DocumentoDeTexto` con
/// posiciones. Nada más: no interpreta el estado de cuenta ni guarda nada.
///
/// La implementación real está en `extractor_pdfrx.dart`, el **único** archivo
/// de la app que importa la librería de PDF; cambiarla (plan B) no toca nada
/// más. Las pruebas usan un extractor falso que entrega un documento armado a
/// mano.
library;

import 'dart:typed_data';

import 'package:finanzas_dominio/finanzas_dominio.dart' show DocumentoDeTexto;

/// Para que la persona **cancele** una lectura larga: el extractor lo revisa
/// entre páginas y la pantalla descarta el resultado si ya se canceló.
class Cancelacion {
  bool _cancelada = false;

  bool get cancelada => _cancelada;

  void cancelar() => _cancelada = true;
}

abstract interface class ExtractorDeTextoPdf {
  /// Extrae el texto de [bytes].
  ///
  /// Lanza `ErrorLecturaPdf` (el archivo o la librería) o `ErrorEstadoCuenta`
  /// (los topes de texto del dominio) con un código corto: **jamás** con texto
  /// del PDF. Respeta los topes de `TopesDePdf` y `TopesDeTexto`.
  Future<DocumentoDeTexto> extraer(Uint8List bytes, {Cancelacion? cancelacion});
}
