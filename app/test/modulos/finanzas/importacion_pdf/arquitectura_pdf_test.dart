/// Reglas de arquitectura del lector de PDF (Fase 8, R3, R4, R6): se vigilan
/// con el código fuente, para que un cambio futuro no las rompa sin avisar.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _modulo = 'lib/modulos/finanzas/importacion_pdf';

List<File> _fuentes(String carpeta) => [
  for (final f in Directory(carpeta).listSync(recursive: true))
    if (f is File && f.path.endsWith('.dart')) f,
];

/// El código sin comentarios de línea ni de documentación.
String _sinComentarios(String fuente) => fuente
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

void main() {
  test('solo extractor_pdfrx.dart importa la librería de PDF', () {
    final importan = <String>[];
    for (final carpeta in ['lib', 'test']) {
      for (final f in _fuentes(carpeta)) {
        final texto = f.readAsStringSync();
        if (RegExp(
          r'''^\s*(import|export)\s+['"]package:pdfrx''',
          multiLine: true,
        ).hasMatch(texto)) {
          importan.add(f.path.split('/').last);
        }
      }
    }
    expect(importan, ['extractor_pdfrx.dart']);
  });

  test('el módulo no escribe archivos, no abre red ni imprime (R3, R4, R6)',
      () {
    final prohibidos = <String, RegExp>{
      'dart:io': RegExp(r'''['"]dart:io['"]'''),
      'dart:html': RegExp(r'''['"]dart:html['"]'''),
      'http': RegExp(r'''['"]package:(http|dio)/'''),
      'path_provider': RegExp(r'''['"]package:path_provider'''),
      'print': RegExp(r'\bprint\('),
      'debugPrint': RegExp(r'\bdebugPrint\('),
      'developer.log': RegExp(r'\blog\('),
      'escritura': RegExp(r'writeAs(Bytes|String)|openWrite|\.copy\('),
      'almacenamiento': RegExp(
        r'SharedPreferences|SecureStorage|shared_preferences',
      ),
      'proceso': RegExp(r'Process\.(run|start)|Isolate\.(spawn|run)'),
    };
    final fallas = <String>[];
    for (final f in _fuentes(_modulo)) {
      final codigo = _sinComentarios(f.readAsStringSync());
      for (final e in prohibidos.entries) {
        if (e.value.hasMatch(codigo)) {
          fallas.add('${f.path.split('/').last}: ${e.key}');
        }
      }
    }
    expect(fallas, isEmpty);
  });

  test('solo el proveedor usa el selector de archivos y solo lee', () {
    final usan = [
      for (final f in _fuentes(_modulo))
        if (f.readAsStringSync().contains("package:file_picker"))
          f.path.split('/').last,
    ];
    expect(usan, ['proveedores_importacion_pdf.dart']);
    final codigo = _sinComentarios(
      File('$_modulo/proveedores_importacion_pdf.dart').readAsStringSync(),
    );
    // Devuelve solo los bytes: ni el nombre ni la ruta del archivo.
    expect(codigo, isNot(contains('.name')));
    expect(codigo, isNot(contains('.path')));
    expect(codigo, isNot(contains('.identifier')));
  });

  test('el adaptador no pasa el nombre ni la ruta a la librería', () {
    final codigo = _sinComentarios(
      File('$_modulo/extractor_pdfrx.dart').readAsStringSync(),
    );
    expect(codigo, contains("sourceName: 'memoria'"));
    expect(codigo, isNot(contains('openFile')));
    expect(codigo, isNot(contains('openUri')));
    expect(codigo, isNot(contains('openAsset')));
  });

  test('no hay PDF versionados en el repositorio (cero datos reales)', () {
    final raiz = Directory.current.parent;
    final hallados = <String>[];
    void recorrer(Directory d) {
      for (final e in d.listSync(followLinks: false)) {
        final nombre = e.path.split('/').last;
        if (e is Directory) {
          if (const {
            '.git',
            '.dart_tool',
            'build',
            'node_modules',
            '.gradle',
            '.idea',
          }.contains(nombre)) {
            continue;
          }
          recorrer(e);
        } else if (nombre.toLowerCase().endsWith('.pdf')) {
          hallados.add(e.path);
        }
      }
    }

    recorrer(raiz);
    expect(hallados, isEmpty);
  });

  test('pubspec: pdfrx_engine fijada a una versión exacta', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(
      RegExp(r'^\s*pdfrx_engine:\s*\d+\.\d+\.\d+\s*$', multiLine: true)
          .hasMatch(pubspec),
      isTrue,
      reason: 'la librería se fija sin ^ ni rangos (cadena de suministro)',
    );
  });
}
