// V2: lo que dice el código de Finanzas por voz (secciones 5.1 y 8): nada de
// impresiones, red, archivos ni la voz de GRAVITY; el texto dictado no se
// escribe en bitácoras.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/finanzas/voz/estado/sesion_voz.dart';

void main() {
  test('toString de la línea y del estado no lleva la frase dictada', () {
    const frase = 'centinela quinientos pesos soriana';
    expect(const ItemTu(frase).toString().contains('centinela'), isFalse);
    expect(const EstadoSesionVoz().toString().contains('centinela'), isFalse);
  });

  final archivos = Directory('lib/modulos/finanzas/voz')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList();

  test('hay archivos que revisar', () => expect(archivos.length, greaterThan(10)));

  for (final prohibido in [
    RegExp(r'\bprint\('),
    RegExp(r'\bdebugPrint\('),
    RegExp(r'dart:io'),
    RegExp(r'package:http'),
    RegExp(r'vozEntradaProvider'),
    RegExp(r'modulos/gravity/'),
    RegExp(r'\bdeveloper\.log\('),
  ]) {
    test('ningún archivo usa ${prohibido.pattern}', () {
      final malos = [
        for (final f in archivos)
          if (prohibido.hasMatch(f.readAsStringSync())) f.path,
      ];
      expect(malos, isEmpty);
    });
  }

  test('el diccionario y el texto dictado no entran en los errores', () {
    final malos = [
      for (final f in archivos)
        if (RegExp(r'''(throw|Exception|StateError|ArgumentError)\([^)]*\$\{?(texto|frase|parcial)''')
            .hasMatch(f.readAsStringSync()))
          f.path,
    ];
    expect(malos, isEmpty);
  });
}
