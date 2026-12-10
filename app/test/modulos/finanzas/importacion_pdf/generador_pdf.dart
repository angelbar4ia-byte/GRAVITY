/// Generador de PDFs **inventados** para las pruebas del lector (Fase 8,
/// sección 10): escribe en memoria un PDF 1.4 mínimo, con fuente Helvetica
/// estándar y un flujo de contenido por página (`BT /F1 9 Tf x y Td (texto) Tj
/// ET` por fragmento). **Sin paquetes**: solo `dart:io` (`ZLibEncoder`) y
/// `crypto` (para el cifrado de las variantes protegidas).
///
/// Las variantes (sin texto, truncado, cabecera falsa, bomba de descompresión,
/// muchas páginas, árbol circular, elementos activos, contraseña y clave vacía)
/// se arman cambiando un solo dato. **Nunca se escribe a disco** ni se versiona
/// ningún PDF; ninguna cifra ni texto sale de un documento real.
library;

import 'dart:convert';
import 'dart:io' show ZLibEncoder;
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show md5;

/// Un texto colocado en una página: [x] desde la izquierda y [y] **desde
/// arriba** (como lo entiende el dominio; el generador lo pasa al sistema del
/// PDF, donde `y` crece hacia arriba).
class TextoColocado {
  const TextoColocado(this.texto, this.x, this.y, {this.tamano = 9});

  final String texto;
  final double x;
  final double y;
  final double tamano;
}

class PaginaDePrueba {
  const PaginaDePrueba(
    this.textos, {
    this.ancho = 612,
    this.alto = 792,
    this.giro = 0,
  });

  final List<TextoColocado> textos;
  final double ancho;
  final double alto;

  /// Giro de la página en grados (0, 90, 180, 270).
  final int giro;
}

/// Los 32 bytes de relleno del manejador de seguridad estándar de PDF.
const _relleno = <int>[
  0x28, 0xBF, 0x4E, 0x5E, 0x4E, 0x75, 0x8A, 0x41, 0x64, 0x00, 0x4E, 0x56, //
  0xFF, 0xFA, 0x01, 0x08, 0x2E, 0x2E, 0x00, 0xB6, 0xD0, 0x68, 0x3E, 0x80,
  0x2F, 0x0C, 0xA9, 0xFE, 0x64, 0x53, 0x69, 0x7A,
];

Uint8List _rc4(List<int> clave, List<int> datos) {
  final s = List<int>.generate(256, (i) => i);
  var j = 0;
  for (var i = 0; i < 256; i++) {
    j = (j + s[i] + clave[i % clave.length]) & 0xFF;
    final t = s[i];
    s[i] = s[j];
    s[j] = t;
  }
  final salida = Uint8List(datos.length);
  var a = 0;
  var b = 0;
  for (var k = 0; k < datos.length; k++) {
    a = (a + 1) & 0xFF;
    b = (b + s[a]) & 0xFF;
    final t = s[a];
    s[a] = s[b];
    s[b] = t;
    salida[k] = datos[k] ^ s[(s[a] + s[b]) & 0xFF];
  }
  return salida;
}

List<int> _rellenar(String contrasena) {
  final b = latin1.encode(contrasena);
  return [...b, ..._relleno].sublist(0, 32);
}

String _hex(List<int> b) =>
    b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

/// Cifrado RC4 de 40 bits (manejador estándar, V1/R2).
class _Cifrado {
  _Cifrado(String contrasenaUsuario) {
    final id = md5.convert(latin1.encode('id-inventado')).bytes;
    idDelDocumento = id;
    final claveO = md5
        .convert(_rellenar(contrasenaUsuario)) // sin dueño aparte: igual
        .bytes
        .sublist(0, 5);
    o = _rc4(claveO, _rellenar(contrasenaUsuario));
    const permisos = -4;
    final p = ByteData(4)..setInt32(0, permisos, Endian.little);
    clave = md5
        .convert([
          ..._rellenar(contrasenaUsuario),
          ...o,
          ...p.buffer.asUint8List(),
          ...id,
        ])
        .bytes
        .sublist(0, 5);
    u = _rc4(clave, _relleno);
  }

  late final List<int> idDelDocumento;
  late final Uint8List o;
  late final Uint8List u;
  late final List<int> clave;

  Uint8List cifrar(int numero, List<int> datos) {
    final k = md5.convert([
      ...clave,
      numero & 0xFF,
      (numero >> 8) & 0xFF,
      (numero >> 16) & 0xFF,
      0,
      0,
    ]).bytes.sublist(0, 10);
    return _rc4(k, datos);
  }
}

String _escapar(String s) => s
    .replaceAll(r'\', r'\\')
    .replaceAll('(', r'\(')
    .replaceAll(')', r'\)');

/// Codifica en WinAnsi (Latin-1 alcanza para tildes y eñes) cada carácter.
List<int> _winAnsi(String s) => [
  for (final c in s.runes) c < 256 ? c : 0x3F,
];

Uint8List _flujoDePagina(PaginaDePrueba p) {
  final b = BytesBuilder();
  for (final t in p.textos) {
    final y = p.alto - t.y;
    b.add(
      latin1.encode(
        'BT /F1 ${t.tamano} Tf ${t.x.toStringAsFixed(2)} '
        '${y.toStringAsFixed(2)} Td (',
      ),
    );
    b.add(_winAnsi(_escapar(t.texto)));
    b.add(latin1.encode(') Tj ET\n'));
  }
  return b.toBytes();
}

/// Arma un PDF.
///
/// - [comprimido]: flujos con Flate (`ZLibEncoder`).
/// - [contrasena]: lo cifra con esa contraseña de usuario (RC4 de 40 bits);
///   `''` lo cifra con la **clave vacía** (abre sin pedir nada).
/// - [conJavaScript] / [conLanzar] / [conArchivoIncrustado]: agregan acciones o
///   archivos activos en el catálogo.
/// - [arbolCircular]: el nodo de páginas se tiene a sí mismo como hijo.
/// - [bombaDeMegas]: agrega un flujo comprimido diminuto que se expande a esa
///   cantidad de MiB de espacios (una «bomba» de descompresión).
/// - [sinTexto]: cada página solo dibuja un rectángulo (un PDF «imagen»).
Uint8List generarPdf(
  List<PaginaDePrueba> paginas, {
  bool comprimido = false,
  String? contrasena,
  bool conJavaScript = false,
  bool conLanzar = false,
  bool conArchivoIncrustado = false,
  bool arbolCircular = false,
  int bombaDeMegas = 0,
  bool sinTexto = false,
}) {
  final cifrado = contrasena == null ? null : _Cifrado(contrasena);
  final objetos = <int, List<int>>{}; // numero → cuerpo sin "n 0 obj"
  var siguiente = 1;
  int nuevo() => siguiente++;

  final catalogo = nuevo();
  final arbol = nuevo();
  final fuente = nuevo();
  final idsPagina = <int>[];
  final idsContenido = <int>[];
  for (var i = 0; i < paginas.length; i++) {
    idsPagina.add(nuevo());
    idsContenido.add(nuevo());
  }
  int? idBomba;
  if (bombaDeMegas > 0) idBomba = nuevo();
  int? idCifrado;
  if (cifrado != null) idCifrado = nuevo();

  List<int> cuerpo(String s) => latin1.encode(s);

  var extras = '';
  if (conJavaScript) {
    extras += ' /OpenAction << /S /JavaScript /JS (app.alert\\(1\\)) >>';
  }
  if (conLanzar) {
    extras += ' /AA << /O << /S /Launch /F (calc.exe) >> >>';
  }
  if (conArchivoIncrustado) {
    extras +=
        ' /Names << /EmbeddedFiles << /Names [(a.txt) << /Type /Filespec '
        '/EF << /F << /Type /EmbeddedFile >> >> >>] >> >>';
  }
  objetos[catalogo] = cuerpo('<< /Type /Catalog /Pages $arbol 0 R$extras >>');
  final hijos = [
    for (final id in idsPagina) '$id 0 R',
    if (arbolCircular) '$arbol 0 R',
  ].join(' ');
  objetos[arbol] = cuerpo(
    '<< /Type /Pages /Kids [$hijos] /Count ${paginas.length} >>',
  );
  objetos[fuente] = cuerpo(
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica '
    '/Encoding /WinAnsiEncoding >>',
  );

  Uint8List flujo(int numero, Uint8List datos) {
    var d = datos;
    final filtro = comprimido ? ' /Filter /FlateDecode' : '';
    if (comprimido) d = Uint8List.fromList(ZLibEncoder().convert(d));
    if (cifrado != null) d = cifrado.cifrar(numero, d);
    final cabeza = cuerpo('<< /Length ${d.length}$filtro >>\nstream\n');
    final cola = cuerpo('\nendstream');
    return Uint8List.fromList([...cabeza, ...d, ...cola]);
  }

  for (var i = 0; i < paginas.length; i++) {
    final p = paginas[i];
    final giro = p.giro == 0 ? '' : ' /Rotate ${p.giro}';
    objetos[idsPagina[i]] = cuerpo(
      '<< /Type /Page /Parent $arbol 0 R /MediaBox [0 0 ${p.ancho} ${p.alto}]'
      '$giro /Resources << /Font << /F1 $fuente 0 R >> >> '
      '/Contents ${i == 0 && idBomba != null ? '[${idsContenido[i]} 0 R $idBomba 0 R]' : '${idsContenido[i]} 0 R'} >>',
    );
    final contenido = sinTexto
        ? Uint8List.fromList(cuerpo('0.5 g 100 100 200 100 re f\n'))
        : _flujoDePagina(p);
    objetos[idsContenido[i]] = flujo(idsContenido[i], contenido);
  }
  if (idBomba != null) {
    // Un flujo que se expande a MiB de espacios: se comprime siempre.
    final enorme = Uint8List(bombaDeMegas * 1024 * 1024)
      ..fillRange(0, bombaDeMegas * 1024 * 1024, 0x20);
    var d = Uint8List.fromList(ZLibEncoder().convert(enorme));
    if (cifrado != null) d = cifrado.cifrar(idBomba, d);
    objetos[idBomba] = Uint8List.fromList([
      ...cuerpo('<< /Length ${d.length} /Filter /FlateDecode >>\nstream\n'),
      ...d,
      ...cuerpo('\nendstream'),
    ]);
  }
  if (idCifrado != null && cifrado != null) {
    objetos[idCifrado] = cuerpo(
      '<< /Filter /Standard /V 1 /R 2 /P -4 /O <${_hex(cifrado.o)}> '
      '/U <${_hex(cifrado.u)}> >>',
    );
  }

  final salida = BytesBuilder();
  salida.add(cuerpo('%PDF-1.4\n%âãÏÓ\n'));
  final desplazamientos = <int, int>{};
  for (var n = 1; n < siguiente; n++) {
    desplazamientos[n] = salida.length;
    salida.add(cuerpo('$n 0 obj\n'));
    salida.add(objetos[n]!);
    salida.add(cuerpo('\nendobj\n'));
  }
  final xref = salida.length;
  salida.add(cuerpo('xref\n0 $siguiente\n0000000000 65535 f \n'));
  for (var n = 1; n < siguiente; n++) {
    salida.add(
      cuerpo('${desplazamientos[n]!.toString().padLeft(10, '0')} 00000 n \n'),
    );
  }
  final encrypt = idCifrado == null ? '' : ' /Encrypt $idCifrado 0 R';
  final id = cifrado == null
      ? ''
      : ' /ID [<${_hex(cifrado.idDelDocumento)}> <${_hex(cifrado.idDelDocumento)}>]';
  salida.add(
    cuerpo(
      'trailer\n<< /Size $siguiente /Root $catalogo 0 R$encrypt$id >>\n'
      'startxref\n$xref\n%%EOF\n',
    ),
  );
  return salida.toBytes();
}

/// Los bytes de [pdf] cortados a la mitad (un PDF truncado).
Uint8List truncado(Uint8List pdf) => pdf.sublist(0, pdf.length ~/ 2);

/// Los bytes de [pdf] sin su cabecera `%PDF-`.
Uint8List conCabeceraFalsa(Uint8List pdf) =>
    Uint8List.fromList([...latin1.encode('HOLA-NO-SOY-PDF\n'), ...pdf.sublist(8)]);
