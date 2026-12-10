/// El adaptador de la librería de PDF: **el único archivo de la app que importa
/// `pdfrx_engine`** (Fase 8, 4.2 y EC37). Cambiar de librería (plan B,
/// `syncfusion_flutter_pdf`) es reescribir **este archivo**: la interfaz
/// [ExtractorDeTextoPdf], los topes, el armado de fragmentos y todo lo demás
/// quedan igual. Una prueba de arquitectura vigila que ningún otro archivo de
/// `lib/` importe la librería.
///
/// Qué hace con un PDF (todo **en memoria**: no escribe PDF, texto, imagen ni
/// nombre de archivo a disco ni a bitácoras):
///
/// 1. Revisa los bytes ([validarBytesDePdf]: tamaño, cabecera, elementos
///    activos).
/// 2. Lo abre desde memoria. **Sin contraseña**: si la pide, o si está cifrado
///    (aunque abra con clave vacía), se rechaza con un mensaje en español.
/// 3. Rechaza más de [TopesDeTexto.paginas] páginas **antes** de extraer.
/// 4. Solo usa la **API de texto** (`loadText`): no dibuja páginas, no sigue
///    enlaces ni anotaciones ni formularios y no ejecuta JavaScript.
/// 5. Convierte cada carácter a un fragmento con posición con
///    [armarFragmentos] (que pasa `y` a «hacia abajo» y estima el ancho) y deja
///    que `DocumentoDeTexto.desdeFragmentos` aplique los topes de texto.
/// 6. Todo bajo un tiempo máximo ([TopesDePdf.tiempoDeExtraccion]) y revisando
///    entre páginas si la persona canceló.
///
/// **Límite conocido (R-3):** PDFium es código nativo. El tiempo máximo y la
/// cancelación protegen a la **pantalla** (no se congela y puede cancelar),
/// pero no detienen un cálculo nativo atorado dentro de la librería. PDFium
/// corre en su propio hilo de trabajo (isolate) que mantiene la librería.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:finanzas_dominio/finanzas_dominio.dart'
    show
        CodigosEstadoCuenta,
        DocumentoDeTexto,
        ErrorEstadoCuenta,
        FragmentoDeTexto,
        TopesDeTexto;
import 'package:pdfrx_engine/pdfrx_engine.dart';

import 'armado_de_fragmentos.dart';
import 'errores_pdf.dart';
import 'extractor_texto_pdf.dart';
import 'topes_pdf.dart';

/// Lo que este adaptador decide por su cuenta (y se puede mover aquí si el
/// dueño cambia de opinión).
class ConfiguracionDelExtractor {
  const ConfiguracionDelExtractor({
    this.aceptarCifradoConClaveVacia = false,
    this.tiempoMaximo = TopesDePdf.tiempoDeExtraccion,
  });

  /// Algunos bancos cifran el PDF con la clave vacía: abre sin pedir nada pero
  /// `isEncrypted` es verdadero. **Por omisión se rechaza** (decisión del
  /// encargo: «PDF con contraseña, cifrado o elementos activos se rechaza»).
  /// Si el estado real del dueño viene así, es **una sola constante** para
  /// aceptarlo (pregunta al dueño en el reporte).
  final bool aceptarCifradoConClaveVacia;

  final Duration tiempoMaximo;
}

class ExtractorPdfrx implements ExtractorDeTextoPdf {
  const ExtractorPdfrx({
    this.configuracion = const ConfiguracionDelExtractor(),
  });

  final ConfiguracionDelExtractor configuracion;

  @override
  Future<DocumentoDeTexto> extraer(
    Uint8List bytes, {
    Cancelacion? cancelacion,
  }) async {
    validarBytesDePdf(bytes);
    final cancelar = cancelacion ?? Cancelacion();
    try {
      return await _extraer(bytes, cancelar).timeout(
        configuracion.tiempoMaximo,
        onTimeout: () {
          cancelar.cancelar();
          throw const ErrorLecturaPdf(CodigosPdf.demasiadoTiempo);
        },
      );
    } on ErrorLecturaPdf {
      rethrow;
    } on ErrorEstadoCuenta {
      rethrow;
    } on PdfPasswordException {
      throw const ErrorLecturaPdf(CodigosPdf.conContrasena);
    } on PdfException {
      // Sin el mensaje de la librería: podría traer rutas o texto.
      throw const ErrorLecturaPdf(CodigosPdf.danado);
    } on UnsupportedError {
      throw const ErrorLecturaPdf(CodigosPdf.sinLector);
    } on ArgumentError {
      throw const ErrorLecturaPdf(CodigosPdf.noSePudoAbrir);
    } on StateError {
      throw const ErrorLecturaPdf(CodigosPdf.noSePudoAbrir);
    } on Error {
      // Un fallo de FFI o de la librería nativa que no es de lo anterior.
      throw const ErrorLecturaPdf(CodigosPdf.noSePudoAbrir);
    }
  }

  Future<DocumentoDeTexto> _extraer(
    Uint8List bytes,
    Cancelacion cancelacion,
  ) async {
    await pdfrxInitialize();
    _revisar(cancelacion);
    final PdfDocument documento;
    try {
      documento = await PdfDocument.openData(
        bytes,
        // Sin contraseña: devolver null hace que la librería se rinda con una
        // `PdfPasswordException` en lugar de pedirla.
        passwordProvider: () => null,
        // Nombre fijo: la librería, por omisión, calcula un hash del PDF para
        // nombrarlo (R4: ni hash ni nombre).
        sourceName: 'memoria',
      );
    } on PdfPasswordException {
      throw const ErrorLecturaPdf(CodigosPdf.conContrasena);
    }
    try {
      _revisar(cancelacion);
      if (documento.isEncrypted && !configuracion.aceptarCifradoConClaveVacia) {
        throw const ErrorLecturaPdf(CodigosPdf.cifrado);
      }
      final paginas = documento.pages;
      if (paginas.length > TopesDeTexto.paginas) {
        throw const ErrorEstadoCuenta(CodigosEstadoCuenta.demasiadasPaginas);
      }
      final porPagina = <List<FragmentoDeTexto>>[];
      var caracteresTotales = 0;
      for (final pagina in paginas) {
        _revisar(cancelacion);
        if (pagina.rotation != PdfPageRotation.none) {
          throw const ErrorLecturaPdf(CodigosPdf.paginasGiradas);
        }
        final crudo = await pagina.loadText();
        _revisar(cancelacion);
        if (crudo == null) {
          // Página sin cargar: no hay texto que leer.
          porPagina.add(const []);
          continue;
        }
        if (crudo.fullText.length > TopesDeTexto.caracteresPorPagina) {
          throw const ErrorEstadoCuenta(
            CodigosEstadoCuenta.textoDemasiadoGrande,
          );
        }
        caracteresTotales += crudo.fullText.length;
        if (caracteresTotales > TopesDeTexto.caracteresTotales) {
          throw const ErrorEstadoCuenta(
            CodigosEstadoCuenta.textoDemasiadoGrande,
          );
        }
        porPagina.add(
          armarFragmentos(
            texto: crudo.fullText,
            cajas: [
              for (final r in crudo.charRects)
                CajaDeCaracter(r.left, r.top, r.right, r.bottom),
            ],
            alturaDePagina: pagina.height,
          ),
        );
      }
      return DocumentoDeTexto.desdeFragmentos(porPagina);
    } finally {
      // Se suelta sin esperar: si la librería se atoró, no atora a la pantalla.
      unawaited(documento.dispose().then<void>((_) {}, onError: (_) {}));
    }
  }

  void _revisar(Cancelacion c) {
    if (c.cancelada) throw const ErrorLecturaPdf(CodigosPdf.cancelado);
  }
}
