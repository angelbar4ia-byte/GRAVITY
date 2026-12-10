/// Topes del archivo y errores del lector: sin PDF ni librería.
library;

import 'dart:convert';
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

    test('elementos activos: JavaScript, lanzar, incrustados, XFA, multimedia',
        () {
      for (final marca in marcasDeElementosActivos) {
        _lanza(
          _b('%PDF-1.4\n1 0 obj\n<< /S $marca >>\nendobj\n'),
          CodigosPdf.conElementosActivos,
        );
      }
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
