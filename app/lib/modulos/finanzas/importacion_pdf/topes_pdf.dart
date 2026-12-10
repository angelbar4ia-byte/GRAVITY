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

  /// ¿Se acepta un PDF con un **archivo adjunto** (`/EmbeddedFile`)? Por
  /// omisión **no** (sección 5). El adjunto no se ejecuta ni se abre nunca
  /// (solo se usa la API de texto), así que aceptarlo no abre una puerta; se
  /// deja como una sola constante por si el estado real del dueño trae uno
  /// (por ejemplo, el XML de una factura). Decisión D-5 de la sección 16.6.
  static const bool aceptarArchivosAdjuntos = false;
}

/// Marcas de **elementos activos** que se buscan en los bytes sin comprimir
/// (sección 5): JavaScript, lanzar programas, formularios XFA y contenido
/// multimedia. Es una **red de seguridad limitada**: no ve dentro de objetos
/// comprimidos. La defensa de fondo es no ejecutar nada: solo se usa la API de
/// texto de la librería.
const List<String> marcasDeElementosActivos = [
  '/JavaScript',
  '/JS',
  '/Launch',
  '/EmbeddedFile',
  '/XFA',
  '/RichMedia',
];

/// La marca de un **archivo adjunto** (`/Type /EmbeddedFile`). No ejecuta nada
/// y este lector nunca abre adjuntos, pero se rechaza por omisión (decisión de
/// la sección 5); tiene su propio código para poder distinguirlo de un
/// programa. Cambiarlo es una sola constante: [TopesDePdf.aceptarArchivosAdjuntos].
const String marcaDeArchivoAdjunto = '/EmbeddedFile';

/// Los nombres (sin la barra) de las marcas que **ejecutan** algo.
final Set<String> _nombresDeCodigo = {
  for (final m in marcasDeElementosActivos)
    if (m != marcaDeArchivoAdjunto) m.substring(1),
};
final String _nombreAdjunto = marcaDeArchivoAdjunto.substring(1);

/// Largo del nombre más largo que se busca: más allá no hay nada que comparar.
final int _largoMaximoDeNombre = marcasDeElementosActivos
    .map((m) => m.length - 1)
    .reduce((a, b) => a > b ? a : b);

const int _barra = 0x2F; // '/'
const int _numeral = 0x23; // '#'

/// Espacio en blanco de PDF (ISO 32000-1, 7.2.2): NUL, tab, LF, FF, CR, espacio.
bool _esBlanco(int b) =>
    b == 0x00 || b == 0x09 || b == 0x0A || b == 0x0C || b == 0x0D || b == 0x20;

/// Delimitadores de PDF: `( ) < > [ ] { } / %`.
bool _esDelimitador(int b) =>
    b == 0x28 ||
    b == 0x29 ||
    b == 0x3C ||
    b == 0x3E ||
    b == 0x5B ||
    b == 0x5D ||
    b == 0x7B ||
    b == 0x7D ||
    b == _barra ||
    b == 0x25;

int? _hex(int b) {
  if (b >= 0x30 && b <= 0x39) return b - 0x30;
  if (b >= 0x41 && b <= 0x46) return b - 0x41 + 10;
  if (b >= 0x61 && b <= 0x66) return b - 0x61 + 10;
  return null;
}

/// Qué elementos activos trae un PDF, mirando los bytes sin comprimir.
class ElementosActivosEncontrados {
  const ElementosActivosEncontrados({
    this.codigoEjecutable = false,
    this.archivoAdjunto = false,
  });

  /// `/JavaScript`, `/JS`, `/Launch`, `/XFA` o `/RichMedia`.
  final bool codigoEjecutable;

  /// `/EmbeddedFile`.
  final bool archivoAdjunto;
}

/// Revisa [bytes] **nombre por nombre**, como lo hace PDF (ISO 32000-1, 7.3.5):
/// un nombre empieza en `/` y sigue hasta un espacio en blanco o un delimitador;
/// cualquier otro byte (también los mayores de 127) forma parte del nombre, y
/// `#xx` es un byte escrito en hexadecimal (`/J#53` es `/JS`). Se compara el
/// nombre **completo**: `/JSON`, `/Launcher` o `/EmbeddedFiles` (el árbol de
/// nombres del catálogo) no cuentan. Una sola pasada, de tiempo lineal.
///
/// Los bytes de un flujo comprimido parecen aleatorios: con la regla anterior
/// (el nombre terminaba en cualquier byte que no fuera letra o dígito) un
/// archivo con imágenes tenía una probabilidad pequeña pero real de traer
/// `/JS` por azar (del orden de 1 % por cada 200 KB de datos comprimidos) y se
/// rechazaba por error; con el final de nombre exacto es unas doce veces menor.
ElementosActivosEncontrados buscarElementosActivos(Uint8List bytes) {
  final n = bytes.length;
  var codigo = false;
  var adjunto = false;
  final nombre = List<int>.filled(_largoMaximoDeNombre + 1, 0);
  var i = 0;
  while (i < n) {
    if (bytes[i] != _barra) {
      i++;
      continue;
    }
    // Un nombre: se lee entero (decodificando #xx), pero solo se guarda lo
    // que cabe en el nombre más largo que se busca.
    i++;
    var largo = 0;
    while (i < n && !_esBlanco(bytes[i]) && !_esDelimitador(bytes[i])) {
      var b = bytes[i];
      if (b == _numeral && i + 2 < n) {
        final alto = _hex(bytes[i + 1]);
        final bajo = _hex(bytes[i + 2]);
        if (alto != null && bajo != null) {
          b = alto * 16 + bajo;
          i += 2;
        }
      }
      if (largo <= _largoMaximoDeNombre) nombre[largo] = b;
      largo++;
      i++;
    }
    if (largo == 0 || largo > _largoMaximoDeNombre) continue;
    final texto = String.fromCharCodes(nombre, 0, largo);
    if (_nombresDeCodigo.contains(texto)) codigo = true;
    if (texto == _nombreAdjunto) adjunto = true;
    if (codigo && adjunto) break;
  }
  return ElementosActivosEncontrados(
    codigoEjecutable: codigo,
    archivoAdjunto: adjunto,
  );
}

/// `true` si [bytes] trae alguna de las [marcasDeElementosActivos]. Con
/// [aceptarAdjuntos], un archivo adjunto solo no cuenta.
bool traeElementosActivos(
  Uint8List bytes, {
  bool aceptarAdjuntos = TopesDePdf.aceptarArchivosAdjuntos,
}) {
  final r = buscarElementosActivos(bytes);
  return r.codigoEjecutable || (r.archivoAdjunto && !aceptarAdjuntos);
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
/// cabecera y elementos activos. Lanza [ErrorLecturaPdf] con un código corto
/// (un programa activo y un archivo adjunto tienen códigos distintos, para
/// saber cuál fue sin ver el archivo).
///
/// El tamaño que entrega el selector se mira antes de leer ([tamano]); aquí se
/// vuelve a mirar sobre los bytes, por si el selector no lo supo o mintió.
void validarBytesDePdf(
  Uint8List bytes, {
  bool aceptarAdjuntos = TopesDePdf.aceptarArchivosAdjuntos,
}) {
  if (bytes.isEmpty) throw const ErrorLecturaPdf(CodigosPdf.archivoVacio);
  if (bytes.length > TopesDePdf.bytes) {
    throw const ErrorLecturaPdf(CodigosPdf.archivoDemasiadoGrande);
  }
  if (!tieneCabeceraPdf(bytes)) {
    throw const ErrorLecturaPdf(CodigosPdf.noEsPdf);
  }
  final activos = buscarElementosActivos(bytes);
  if (activos.codigoEjecutable) {
    throw const ErrorLecturaPdf(CodigosPdf.conElementosActivos);
  }
  if (activos.archivoAdjunto && !aceptarAdjuntos) {
    throw const ErrorLecturaPdf(CodigosPdf.conArchivoAdjunto);
  }
}
