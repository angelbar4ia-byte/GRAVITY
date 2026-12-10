/// Del archivo al análisis (Fase 8, 4.1): revisa los bytes, extrae el texto con
/// el [ExtractorDeTextoPdf], y se lo da al `RegistroDeLectores` del dominio.
/// **No guarda nada** y no escribe nada a disco (R3, R4): todo en memoria.
library;

import 'dart:typed_data';

import 'package:finanzas_dominio/finanzas_dominio.dart';

import 'errores_pdf.dart';
import 'extractor_texto_pdf.dart';
import 'topes_pdf.dart';

/// Qué pasó al leer un PDF.
enum ResultadoDeLectura {
  /// Se leyó y se puede mostrar la vista previa (aunque algún cuadre falle).
  leido,

  /// Ninguna plantilla reconoce el documento (`plantilla_no_reconocida`).
  noReconocido,

  /// Casi no trae texto: parece una imagen (`sin_texto`, 8.3).
  imagen,

  /// El archivo o su estructura no se pudieron leer (tamaño, contraseña,
  /// elementos activos, dañado, demasiado texto…).
  fallido,

  /// La persona canceló.
  cancelado,
}

/// Lo que devuelve [LectorDeEstadoCuentaPdf.leer].
class LecturaDePdf {
  const LecturaDePdf._(this.resultado, {this.analisis, this.mensaje, this.codigo});

  final ResultadoDeLectura resultado;

  /// El análisis del dominio (`null` si el archivo ni se pudo leer).
  final AnalisisDeEstadoCuenta? analisis;

  /// Frase fija en español para la persona (sin datos del PDF).
  final String? mensaje;

  /// Código corto (token fijo) para soporte.
  final String? codigo;

  /// Cuando se leyó una plantilla (aunque no cuadre): hay vista previa.
  bool get hayVistaPrevia =>
      resultado == ResultadoDeLectura.leido && analisis?.lectura != null;

  /// El reporte de forma (solo tokens y conteos; se lee en pantalla).
  ReporteDeForma? get reporte => analisis?.reporte;

  @override
  String toString() => 'LecturaDePdf(${resultado.name})';
}

class LectorDeEstadoCuentaPdf {
  LectorDeEstadoCuentaPdf({
    required this.extractor,
    RegistroDeLectores? registro,
  }) : registro = registro ?? RegistroDeLectores.predeterminado();

  final ExtractorDeTextoPdf extractor;
  final RegistroDeLectores registro;

  /// Lee [bytes]. Nunca lanza por un PDF raro: el resultado trae el motivo.
  Future<LecturaDePdf> leer(
    Uint8List bytes, {
    Cancelacion? cancelacion,
  }) async {
    final DocumentoDeTexto doc;
    try {
      validarBytesDePdf(bytes);
      doc = await extractor.extraer(bytes, cancelacion: cancelacion);
    } on ErrorLecturaPdf catch (e) {
      return LecturaDePdf._(
        e.fueCancelado
            ? ResultadoDeLectura.cancelado
            : ResultadoDeLectura.fallido,
        mensaje: e.mensaje,
        codigo: e.codigo,
      );
    } on ErrorEstadoCuenta catch (e) {
      return LecturaDePdf._(
        ResultadoDeLectura.fallido,
        mensaje: e.mensaje,
        codigo: e.codigoCompleto,
      );
    } catch (_) {
      // Nada de la excepción (podría traer rutas o texto): código fijo.
      const e = ErrorLecturaPdf(CodigosPdf.noSePudoAbrir);
      return LecturaDePdf._(
        ResultadoDeLectura.fallido,
        mensaje: e.mensaje,
        codigo: e.codigo,
      );
    }
    if (cancelacion?.cancelada ?? false) {
      return const LecturaDePdf._(
        ResultadoDeLectura.cancelado,
        codigo: CodigosPdf.cancelado,
      );
    }
    final analisis = registro.analizar(doc);
    final error = analisis.error;
    if (error == null) {
      return LecturaDePdf._(ResultadoDeLectura.leido, analisis: analisis);
    }
    final resultado = switch (error.codigo) {
      CodigosEstadoCuenta.sinTexto => ResultadoDeLectura.imagen,
      CodigosEstadoCuenta.plantillaNoReconocida =>
        ResultadoDeLectura.noReconocido,
      _ => ResultadoDeLectura.fallido,
    };
    return LecturaDePdf._(
      resultado,
      analisis: analisis,
      mensaje: error.mensaje,
      codigo: error.codigoCompleto,
    );
  }
}

/// El mensaje de «parece una imagen» completo (8.3).
const String mensajeDePdfImagen =
    'Este PDF parece una imagen, no trae texto. Descarga el PDF original desde '
    'la banca en línea (no una foto ni un escaneo) o captura el estado a mano.';

/// El mensaje de «no reconozco este formato». El reporte de forma se **lee en
/// pantalla** (no se copia: Finanzas no usa el portapapeles ni texto
/// seleccionable, D3), así que el mensaje no pide copiarlo.
const String mensajeDeFormatoNoReconocido =
    'No reconozco este formato de estado de cuenta. Captura el estado a mano; '
    'si quieres que lo aprenda, léelo en pantalla en el «Reporte de forma» de '
    'abajo (no lleva cifras ni texto de tu estado).';
