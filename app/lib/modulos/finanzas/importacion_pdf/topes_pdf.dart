/// El PDF es **entrada hostil** (Fase 8, sección 5): un PDF puede venir de un
/// correo o una descarga. Aquí están los topes del **archivo** (los del texto
/// extraído son de `TopesDeTexto`, en el dominio) y la revisión de los bytes
/// que se hace **antes** de dárselos a la librería.
///
/// Son los valores propuestos; la prueba de piso (F0) con el estado real del
/// dueño los confirma. Cambiarlos es cambiar una constante de este archivo.
library;

import 'dart:typed_data';

import 'errores_pdf.dart';

abstract final class TopesDePdf {
  /// Tamaño máximo del archivo: 5 MiB.
  static const int bytes = 5 * 1024 * 1024;

  /// Dónde debe aparecer `%PDF-`: en los primeros 1024 bytes.
  static const int bytesDeCabecera = 1024;

  /// Tiempo máximo de la extracción (apertura + texto de todas las páginas).
  static const Duration tiempoDeExtraccion = Duration(seconds: 20);

  /// Tiempo máximo de la lectura y el cuadre (en el dominio, sobre el texto ya
  /// extraído; es sincrónico y tarda milisegundos: el tope es solo de
  /// referencia y lo vigila una prueba).
  static const Duration tiempoDeLectura = Duration(seconds: 5);
}

/// Marcas de **elementos activos** que se buscan en los bytes sin comprimir
/// (sección 5): JavaScript, lanzar programas, archivos incrustados, formularios
/// XFA y contenido multimedia. Es una **red de seguridad limitada**: no ve
/// dentro de objetos comprimidos ni nombres escritos con `#xx`. La defensa de
/// fondo es no ejecutar nada: solo se usa la API de texto de la librería.
const List<String> marcasDeElementosActivos = [
  '/JavaScript',
  '/JS',
  '/Launch',
  '/EmbeddedFile',
  '/XFA',
  '/RichMedia',
];

final List<List<int>> _marcas = [
  for (final m in marcasDeElementosActivos) m.codeUnits,
];

const int _barra = 0x2F; // '/'

/// Un carácter que **puede seguir** dentro de un nombre de PDF (letras y
/// dígitos): si va pegado a una marca, el nombre es otro (`/JSON` no es `/JS`).
bool _continuaElNombre(int b) =>
    (b >= 0x30 && b <= 0x39) ||
    (b >= 0x41 && b <= 0x5A) ||
    (b >= 0x61 && b <= 0x7A) ||
    b == 0x5F ||
    b == 0x2D ||
    b == 0x2E ||
    b == 0x23;

/// `true` si [bytes] trae alguna de las [marcasDeElementosActivos].
bool traeElementosActivos(Uint8List bytes) {
  final n = bytes.length;
  for (var i = 0; i < n; i++) {
    if (bytes[i] != _barra) continue;
    for (final marca in _marcas) {
      final fin = i + marca.length;
      if (fin > n) continue;
      var igual = true;
      for (var k = 1; k < marca.length; k++) {
        if (bytes[i + k] != marca[k]) {
          igual = false;
          break;
        }
      }
      if (!igual) continue;
      if (fin < n && _continuaElNombre(bytes[fin])) continue;
      return true;
    }
  }
  return false;
}

/// `true` si `%PDF-` aparece en los primeros [TopesDePdf.bytesDeCabecera].
bool tieneCabeceraPdf(Uint8List bytes) {
  const marca = [0x25, 0x50, 0x44, 0x46, 0x2D]; // %PDF-
  final limite = bytes.length < TopesDePdf.bytesDeCabecera
      ? bytes.length
      : TopesDePdf.bytesDeCabecera;
  for (var i = 0; i + marca.length <= limite; i++) {
    var igual = true;
    for (var k = 0; k < marca.length; k++) {
      if (bytes[i + k] != marca[k]) {
        igual = false;
        break;
      }
    }
    if (igual) return true;
  }
  return false;
}

/// Revisa el archivo **antes** de dárselo a la librería: tamaño, vacío,
/// cabecera y elementos activos. Lanza [ErrorLecturaPdf] con un código corto.
///
/// El tamaño que entrega el selector se mira antes de leer ([tamano]); aquí se
/// vuelve a mirar sobre los bytes, por si el selector no lo supo o mintió.
void validarBytesDePdf(Uint8List bytes) {
  if (bytes.isEmpty) throw const ErrorLecturaPdf(CodigosPdf.archivoVacio);
  if (bytes.length > TopesDePdf.bytes) {
    throw const ErrorLecturaPdf(CodigosPdf.archivoDemasiadoGrande);
  }
  if (!tieneCabeceraPdf(bytes)) {
    throw const ErrorLecturaPdf(CodigosPdf.noEsPdf);
  }
  if (traeElementosActivos(bytes)) {
    throw const ErrorLecturaPdf(CodigosPdf.conElementosActivos);
  }
}
