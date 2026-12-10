/// Estado del lector de estados de cuenta en PDF: la librería, el selector de
/// archivos y los casos de uso. Las pruebas reemplazan el extractor y el
/// selector (sin PDFium y sin diálogos del sistema).
library;

import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:finanzas_dominio/finanzas_dominio.dart'
    show RegistroDeLectores;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/dispositivo.dart' show tipoDispositivoProvider;
import '../../../nucleo/conectividad/conectividad.dart' show hayRedProvider;
import '../../../nucleo/contratos/dispositivo.dart';
import '../estado/proveedores.dart';
import 'errores_pdf.dart';
import 'extractor_pdfrx.dart';
import 'extractor_texto_pdf.dart';
import 'lector_de_pdf.dart';
import 'servicio_estado_cuenta_pdf.dart';
import 'topes_pdf.dart';

/// La función existe **solo en la laptop** (D4, R1): en el teléfono y la tablet
/// no se registra la ruta ni se muestra el botón.
final importacionPdfDisponibleProvider = Provider<bool>(
  (ref) => ref.watch(tipoDispositivoProvider) == TipoDispositivo.laptop,
);

/// El extractor de texto (la librería de PDF). Las pruebas lo reemplazan.
final extractorPdfProvider = Provider<ExtractorDeTextoPdf>(
  (ref) => const ExtractorPdfrx(),
);

/// Los lectores que conoce la app (uno por emisor y versión de plantilla).
final registroDeLectoresProvider = Provider<RegistroDeLectores>(
  (ref) => RegistroDeLectores.predeterminado(),
);

/// Del archivo al análisis.
final lectorDePdfProvider = Provider<LectorDeEstadoCuentaPdf>(
  (ref) => LectorDeEstadoCuentaPdf(
    extractor: ref.watch(extractorPdfProvider),
    registro: ref.watch(registroDeLectoresProvider),
  ),
);

/// Guardar el corte y los cargos del banco.
final servicioEstadoCuentaPdfProvider = Provider<ServicioEstadoCuentaPdf>(
  (ref) => ServicioEstadoCuentaPdf(
    ref.watch(servicioFinanzasProvider),
    hayRed: () => ref.read(hayRedProvider),
  ),
);

/// Abre el selector de archivos del sistema (solo `.pdf`). Devuelve **solo los
/// bytes**: no el nombre ni la ruta (R4). `null` si la persona cancela.
typedef SelectorDePdf = Future<Uint8List?> Function();

Future<Uint8List?> elegirPdfDelSistema() async {
  final archivo = await FilePicker.pickFile(
    dialogTitle: 'Elegir el PDF del estado de cuenta',
    type: FileType.custom,
    allowedExtensions: const ['pdf'],
  );
  if (archivo == null) return null;
  // El archivo es NO confiable: se mira su tamaño ANTES de leerlo, para no
  // cargar en memoria uno de varios GB.
  final tamano = archivo.lengthSync() ?? await archivo.length();
  if (tamano != null && tamano > TopesDePdf.bytes) {
    throw const ErrorLecturaPdf(CodigosPdf.archivoDemasiadoGrande);
  }
  // Y se lee por pedazos con el mismo tope, por si el tamaño no se supo o
  // mintió.
  final bytes = BytesBuilder(copy: false);
  await for (final pedazo in archivo.readAsByteStream()) {
    bytes.add(pedazo);
    if (bytes.length > TopesDePdf.bytes) {
      throw const ErrorLecturaPdf(CodigosPdf.archivoDemasiadoGrande);
    }
  }
  return bytes.takeBytes();
}

/// El selector de la app; las pruebas lo reemplazan.
final selectorDePdfProvider = Provider<SelectorDePdf>(
  (ref) => elegirPdfDelSistema,
);
