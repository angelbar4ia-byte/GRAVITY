import 'dart:io';

import 'package:test/test.dart';

/// Pruebas de arquitectura del lector de estados de cuenta (Fase 8, EC15,
/// EC37): el dominio no toca red, disco ni librerías de PDF, y el dinero no
/// pasa por `double`.
void main() {
  final carpeta = Directory('lib/src/estado_cuenta_pdf');
  final archivos = carpeta
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList();

  test('hay archivos que revisar', () {
    expect(archivos.length, greaterThanOrEqualTo(10));
  });

  test('solo importa archivos del propio paquete (sin red, disco ni PDF)', () {
    final importa = RegExp(
      r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''',
      multiLine: true,
    );
    for (final f in archivos) {
      for (final m in importa.allMatches(f.readAsStringSync())) {
        final ruta = m.group(1)!;
        expect(
          ruta.startsWith('../') || !ruta.contains(':') && !ruta.contains('/'),
          isTrue,
          reason: '${f.path} importa «$ruta»',
        );
      }
    }
  });

  test('no imprime ni registra nada (R6)', () {
    for (final f in archivos) {
      final texto = f.readAsStringSync();
      expect(
        RegExp(r'\bprint\(|debugPrint|stdout|stderr|log\(').hasMatch(texto),
        isFalse,
        reason: f.path,
      );
    }
  });

  test('el dinero y las tasas no usan double', () {
    for (final nombre in [
      'analizadores.dart',
      'cuadre_estado_cuenta.dart',
      'estado_cuenta_leido.dart',
      'validaciones_estado_cuenta.dart',
      'lector_banco_ejemplo.dart',
    ]) {
      final codigo = File('${carpeta.path}/$nombre')
          .readAsLinesSync()
          .where((l) => !l.trimLeft().startsWith('//'))
          .join('\n');
      expect(
        RegExp(r'\bdouble\b|\bnum\b').hasMatch(codigo),
        isFalse,
        reason: nombre,
      );
    }
  });

  test('ningún PDF versionado en el paquete', () {
    final pdfs = Directory('.')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.toLowerCase().endsWith('.pdf'));
    expect(pdfs, isEmpty);
  });
}
