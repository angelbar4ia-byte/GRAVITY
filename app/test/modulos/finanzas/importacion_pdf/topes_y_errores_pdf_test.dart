/// Topes del archivo y errores del lector: sin PDF ni librería.
library;

import 'dart:convert';
import 'dart:math' show Random;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/finanzas/importacion_pdf/errores_pdf.dart';
import 'package:gravity/modulos/finanzas/importacion_pdf/topes_pdf.dart';

Uint8List _b(String s) => Uint8List.fromList(latin1.encode(s));

void _lanza(Uint8List bytes, String codigo) => expect(
  () => validarBytesDePdf(bytes),
  throwsA(isA<ErrorLecturaPdf>().having((e) => e.codigo, 'codigo', codigo)),
);

void main() {
  group('validarBytesDePdf', () {
    test('un archivo vacío se rechaza', () {
      _lanza(Uint8List(0), CodigosPdf.archivoVacio);
    });

    test('más de 5 MiB se rechaza antes de abrirlo', () {
      final grande = Uint8List(TopesDePdf.bytes + 1)
        ..setAll(0, _b('%PDF-1.4\n'));
      _lanza(grande, CodigosPdf.archivoDemasiadoGrande);
      // Justo en el tope pasa la revisión de tamaño.
      final justo = Uint8List(TopesDePdf.bytes)..setAll(0, _b('%PDF-1.4\n'));
      expect(() => validarBytesDePdf(justo), returnsNormally);
    });

    test('sin %PDF- en la cabecera no es un PDF', () {
      _lanza(_b('PK\x03\x04 esto es un zip'), CodigosPdf.noEsPdf);
      // La cabecera más allá de los primeros 1024 bytes no cuenta.
      _lanza(
        Uint8List.fromList([...List.filled(1100, 0x20), ..._b('%PDF-1.4')]),
        CodigosPdf.noEsPdf,
      );
      // Con basura corta antes (permitida por la especificación) sí.
      expect(
        () => validarBytesDePdf(_b('\n\n%PDF-1.4\n1 0 obj\n<<>>\nendobj\n')),
        returnsNormally,
      );
    });

    test('elementos activos: JavaScript, lanzar, XFA, multimedia', () {
      for (final marca in marcasDeElementosActivos) {
        if (marca == marcaDeArchivoAdjunto) continue;
        _lanza(
          _b('%PDF-1.4\n1 0 obj\n<< /S $marca >>\nendobj\n'),
          CodigosPdf.conElementosActivos,
        );
      }
    });

    test('un archivo adjunto tiene su propio código y se puede aceptar', () {
      final adjunto = _b(
        '%PDF-1.4\n1 0 obj\n<< /Type /EmbeddedFile /Length 3 >>\nendobj\n',
      );
      // Por omisión se rechaza (sección 5), pero se sabe que fue un adjunto.
      expect(TopesDePdf.aceptarArchivosAdjuntos, isFalse);
      _lanza(adjunto, CodigosPdf.conArchivoAdjunto);
      expect(traeElementosActivos(adjunto), isTrue);
      // Con la constante en verdadero, el adjunto solo pasa...
      expect(
        () => validarBytesDePdf(adjunto, aceptarAdjuntos: true),
        returnsNormally,
      );
      expect(traeElementosActivos(adjunto, aceptarAdjuntos: true), isFalse);
      // ...pero un programa activo sigue rechazado, con o sin adjunto.
      final mixto = _b('%PDF-1.4 /Type /EmbeddedFile /S /Launch');
      expect(
        () => validarBytesDePdf(mixto, aceptarAdjuntos: true),
        throwsA(
          isA<ErrorLecturaPdf>().having(
            (e) => e.codigo,
            'codigo',
            CodigosPdf.conElementosActivos,
          ),
        ),
      );
      // El árbol de nombres del catálogo (/EmbeddedFiles) no es un adjunto.
      expect(
        traeElementosActivos(_b('%PDF-1.4 /Names << /EmbeddedFiles 3 0 R >>')),
        isFalse,
      );
    });

    test('los nombres escritos con #xx también se ven', () {
      // /J#53 es /JS y /Java#53cript es /JavaScript: ya no se esconden.
      expect(traeElementosActivos(_b('%PDF-1.4 /J#53 (x)')), isTrue);
      expect(traeElementosActivos(_b('%PDF-1.4 /Java#53cript')), isTrue);
      expect(traeElementosActivos(_b('%PDF-1.4 /#4Aava#53cript')), isTrue);
      expect(traeElementosActivos(_b('%PDF-1.4 /La#75nch>>')), isTrue);
      // Un # mal escrito no es un escape: es otro nombre.
      expect(traeElementosActivos(_b('%PDF-1.4 /J#5 /JS#')), isFalse);
      expect(traeElementosActivos(_b('%PDF-1.4 /JS#zz')), isFalse);
    });

    test('compacto, sin espacios: /S/JavaScript/JS(…) se ve', () {
      expect(
        traeElementosActivos(_b('%PDF-1.4 <</S/JavaScript/JS(app.x)>>')),
        isTrue,
      );
      expect(traeElementosActivos(_b('%PDF-1.4 <</S/Ok/JS[1]>>')), isTrue);
      expect(traeElementosActivos(_b('%PDF-1.4 <</S/Ok/JS<4A>>>')), isTrue);
      expect(traeElementosActivos(_b('%PDF-1.4 <</JS>>')), isTrue);
    });

    test('el final del nombre es el de PDF: un byte alto sigue el nombre', () {
      // En PDF todo byte que no es blanco ni delimitador es parte del
      // nombre: /JS\xE9 no es /JS. Un flujo comprimido lo trae por azar.
      expect(
        traeElementosActivos(
          Uint8List.fromList([...latin1.encode('%PDF-1.4 /JS'), 0xE9, 0x41]),
        ),
        isFalse,
      );
      expect(
        traeElementosActivos(
          Uint8List.fromList([...latin1.encode('%PDF-1.4 /JS'), 0x00]),
        ),
        isTrue,
      );
      // Un nombre larguísimo con la marca al inicio no es la marca.
      expect(
        traeElementosActivos(_b('%PDF-1.4 /JS${'x' * 500}')),
        isFalse,
      );
    });

    test('bytes aleatorios de un flujo comprimido casi nunca se rechazan', () {
      // 40 archivos de 600 KB de bytes pseudoaleatorios (generador fijo, el
      // resultado no cambia entre corridas): el azar casi nunca arma un nombre
      // /JS completo (cae en uno de cada ~440 archivos de 600 KB).
      final azar = Random(20261211);
      var rechazados = 0;
      for (var k = 0; k < 40; k++) {
        final cuerpo = Uint8List.fromList([
          for (var i = 0; i < 600 * 1024; i++) azar.nextInt(256),
        ]);
        final bytes = Uint8List.fromList([
          ...latin1.encode('%PDF-1.4\n'),
          ...cuerpo,
        ]);
        if (traeElementosActivos(bytes)) rechazados++;
      }
      expect(rechazados, lessThanOrEqualTo(1));
    });

    test('recorre 5 MiB sin tardar (tiempo lineal)', () {
      final bytes = Uint8List(TopesDePdf.bytes)..setAll(0, _b('%PDF-1.4\n'));
      // El peor caso: todo barras y nombres que casi coinciden.
      for (var i = 9; i < bytes.length; i++) {
        bytes[i] = i % 3 == 0 ? 0x2F : 0x4A;
      }
      final reloj = Stopwatch()..start();
      expect(traeElementosActivos(bytes), isFalse);
      expect(reloj.elapsed, lessThan(const Duration(seconds: 2)));
    });

    test('un nombre que solo empieza igual no es un elemento activo', () {
      // /JSON y /JavaScriptX no son /JS ni /JavaScript.
      expect(
        () => validarBytesDePdf(
          _b('%PDF-1.4\n1 0 obj\n<< /JSON 1 /Launcher 2 >>\nendobj\n'),
        ),
        returnsNormally,
      );
      expect(traeElementosActivos(_b('%PDF-1.4 /JavaScriptX')), isFalse);
      expect(traeElementosActivos(_b('%PDF-1.4 /JS')), isTrue);
      expect(traeElementosActivos(_b('%PDF-1.4 /JS ')), isTrue);
    });
  });

  group('errores', () {
    test('todos los códigos tienen un mensaje fijo en español, sin datos', () {
      const codigos = [
        CodigosPdf.archivoDemasiadoGrande,
        CodigosPdf.archivoVacio,
        CodigosPdf.noEsPdf,
        CodigosPdf.conElementosActivos,
        CodigosPdf.conArchivoAdjunto,
        CodigosPdf.conContrasena,
        CodigosPdf.cifrado,
        CodigosPdf.paginasGiradas,
        CodigosPdf.danado,
        CodigosPdf.demasiadoTiempo,
        CodigosPdf.cancelado,
        CodigosPdf.sinLector,
        CodigosPdf.noSePudoAbrir,
      ];
      for (final c in codigos) {
        final e = ErrorLecturaPdf(c);
        expect(e.mensaje, isNotEmpty);
        expect(e.mensaje, isNot(contains(RegExp(r'\d{3}'))), reason: c);
        expect(e.toString(), 'ErrorLecturaPdf($c)');
        expect(e.mensaje, isNot(contains('No pude leer este archivo')),
            reason: 'falta el mensaje de $c');
      }
      expect(const ErrorLecturaPdf(CodigosPdf.cancelado).fueCancelado, isTrue);
      expect(
        const ErrorLecturaPdf(CodigosPdf.danado).fueCancelado,
        isFalse,
      );
    });

    test('contraseña y cifrado se explican en español', () {
      expect(
        const ErrorLecturaPdf(CodigosPdf.conContrasena).mensaje,
        contains('contraseña'),
      );
      expect(
        const ErrorLecturaPdf(CodigosPdf.cifrado).mensaje,
        contains('cifrado'),
      );
    });
  });
}
