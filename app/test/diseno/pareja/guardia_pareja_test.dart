// Guardias del modo pareja: sin colores fijos, sin dependencias de dominio,
// de plataforma, de red ni de sonido, sin Timer.periodic, tono sin culpa y sin
// «racha», nada de ruta, ubicación, distancia, bicicleta ni contacto en los
// tipos, y contraste de las superficies propias de los componentes.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/diseno/diseno.dart';
import 'package:gravity/nucleo/contratos/roles.dart';

import 'ayuda_pareja.dart';

List<File> _fuentes() =>
    Directory('lib/diseno/pareja')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();

String _sinComentarios(File f) =>
    f.readAsLinesSync().where((l) => !l.trimLeft().startsWith('//')).join('\n');

Map<String, String> _constantes(String archivo) {
  final fuente = File(archivo).readAsStringSync();
  final constantes = RegExp(
    r"static const (\w+) =\s*((?:'[^']*'\s*)+);",
    multiLine: true,
  ).allMatches(fuente);
  return {
    for (final m in constantes)
      m.group(1)!: RegExp(r"'([^']*)'")
          .allMatches(m.group(2)!)
          .map((x) => x.group(1)!)
          .join(),
  };
}

void main() {
  test('hay componentes que revisar y están exportados', () {
    expect(_fuentes().length, greaterThanOrEqualTo(7));
    final barril = File('lib/diseno/diseno.dart').readAsStringSync();
    expect(barril, contains("export 'pareja/pareja.dart';"));
  });

  test('ningún componente usa Color(0x…) ni Colors.*: todo sale del tema', () {
    final patron = RegExp(r'Color\(0x|Colors\.(?!transparent)[a-zA-Z]');
    final fallas = <String>[];
    for (final f in _fuentes()) {
      final lineas = f.readAsLinesSync();
      for (var i = 0; i < lineas.length; i++) {
        final l = lineas[i].trimLeft();
        if (l.startsWith('//')) continue;
        if (patron.hasMatch(l)) fallas.add('${f.path}:${i + 1}: $l');
      }
    }
    expect(fallas, isEmpty, reason: fallas.join('\n'));
  });

  test('los componentes no importan el dominio, la plataforma, los módulos, '
      'la red, la ubicación ni el sonido', () {
    final prohibido = RegExp(
      r"^import '(package:(habitos_dominio|finanzas_dominio|http|dio|"
      r"supabase_flutter|audioplayers|just_audio|flutter_tts|share_plus|"
      r"url_launcher|connectivity_plus|geolocator|health)/|dart:io|"
      r"[./]*/?(modulos|nucleo/(sesion|cola|herramientas|sensibles|avisos|"
      r"seguridad|bici)))",
      multiLine: true,
    );
    for (final f in _fuentes()) {
      expect(prohibido.hasMatch(f.readAsStringSync()), isFalse, reason: f.path);
    }
  });

  test('sin Timer, sin sonidos y sin llamadas a la red', () {
    for (final f in _fuentes()) {
      final codigo = _sinComentarios(f);
      expect(codigo.contains('Timer'), isFalse, reason: f.path);
      expect(codigo.contains('SystemSound'), isFalse, reason: f.path);
      expect(codigo.contains('HttpClient'), isFalse, reason: f.path);
      expect(codigo.contains('launchUrl'), isFalse, reason: f.path);
    }
  });

  test('ningún texto escrito lleva signos de exclamación, palabras que '
      'culpan ni «racha»', () {
    final cadenas = RegExp(r"'([^'\n]*)'");
    for (final f in _fuentes()) {
      for (final linea in _sinComentarios(f).split('\n')) {
        for (final m in cadenas.allMatches(linea)) {
          final texto = m.group(1)!;
          expect(
            texto.contains('!') && !texto.contains('!='),
            isFalse,
            reason: '${f.path}: $texto',
          );
          for (final p in palabrasProhibidas) {
            expect(
              texto.toLowerCase().contains(p),
              isFalse,
              reason: '${f.path}: $texto',
            );
          }
          expect(
            RegExp('racha', caseSensitive: false).hasMatch(texto),
            isFalse,
            reason: '${f.path}: $texto',
          );
        }
      }
    }
  });

  test('los tipos no tienen campos de ruta, ubicación, distancia, bicicleta '
      'ni contacto', () {
    final codigo = _sinComentarios(File('lib/diseno/pareja/tipos_pareja.dart'));
    final campos = RegExp(
      r'^\s*(?:final|const)\s+[\w<>?, ]+\s+(\w+);',
      multiLine: true,
    ).allMatches(codigo).map((m) => m.group(1)!.toLowerCase()).toList();
    expect(campos, containsAll(['id', 'nombre', 'fecha', 'iniciomin']));
    for (final c in campos) {
      for (final p in [
        'ruta',
        'lat',
        'lon',
        'ubicacion',
        'lugar',
        'distancia',
        'bicicleta',
        'bici',
        'contacto',
        'telefono',
        'odometro',
      ]) {
        expect(c.contains(p), isFalse, reason: 'campo «$c» contiene «$p»');
      }
    }
  });

  group('textos fijos', () {
    final textos = _constantes('lib/diseno/pareja/textos_pareja.dart');

    test('hay textos que revisar', () {
      expect(textos.length, greaterThanOrEqualTo(45));
    });

    test('«nunca se comparte» nombra todo lo que no se comparte', () {
      for (final p in loQueNuncaSeComparte) {
        expect(textos['nuncaSeComparte'], contains(p));
      }
      expect(textos['nuncaSeComparte'], startsWith('Nunca se comparte'));
    });

    test('«se comparte» solo nombra día, hora y duración prevista', () {
      for (final t in [textos['seCompartiria']!, textos['seComparte']!]) {
        expect(t, contains('día'));
        expect(t, contains('hora'));
        expect(t, contains('duración prevista'));
        for (final p in loQueNuncaSeComparte) {
          expect(t.toLowerCase(), isNot(contains(p)));
        }
      }
    });

    test('la confirmación explica que se cierra para las dos y se borra', () {
      expect(textos['confirmaCuerpoActivo'], contains('Se cierra para las dos'));
      expect(textos['confirmaCuerpoActivo'], contains('se borra'));
      expect(TextosPareja.confirmaCuerpoActivo, textos['confirmaCuerpoActivo']);
    });

    test('las frases con nombre dicen lo pedido', () {
      expect(
        FrasesPareja.miParejaSale('el sábado', '8:00', 'unas 4 h'),
        'Mi pareja sale el sábado a las 8:00, unas 4 h',
      );
      expect(FrasesPareja.compartiendoCon('Ana'), 'Compartiendo con Ana');
      expect(
        FrasesPareja.compartiendoCon(null),
        'Compartiendo con tu pareja',
      );
      expect(FrasesPareja.compartiendoCon('  '), 'Compartiendo con tu pareja');
    });

    test('el aviso 55000 se llama «Activa el modo pareja»', () {
      expect(TextosPareja.avisoActivaTitulo, 'Activa el modo pareja');
    });
  });

  group('contraste de las superficies de los componentes', () {
    for (final estilo in todosLosEstilos) {
      for (final brillo in Brightness.values) {
        test('${estilo.id} ${brillo.name}', () {
          final v = valoresPara(
            estilo: estilo,
            brillo: brillo,
            personalidad: PersonalidadModulo.igualAlEstilo,
          );
          // Superficies teñidas que usan los componentes (avisos, ofertas,
          // marcas con relleno).
          final tintes = <String, Color>{
            'panel': v.panel,
            'chipSeleccionado': v.chipSeleccionado,
            for (final (nombre, color) in [
              ('alerta', v.alerta),
              ('exito', v.exito),
              ('acento', v.acento),
            ])
              for (final a in [0.08, 0.12])
                '$nombre $a': Color.alphaBlend(
                  color.withValues(alpha: a),
                  v.panel,
                ),
          };
          for (final MapEntry(key: nombre, value: fondo) in tintes.entries) {
            for (final (n, texto) in [
              ('textoFuerte', v.textoFuerte),
              ('texto', v.texto),
            ]) {
              expect(
                razonContraste(texto, fondo),
                greaterThanOrEqualTo(contrasteMinimoTexto),
                reason: '$n sobre $nombre',
              );
            }
          }
          for (final fondo in [v.fondo, v.panel, v.chipSeleccionado]) {
            expect(
              razonContraste(v.textoTenue, fondo),
              greaterThanOrEqualTo(contrasteMinimoTexto),
              reason: 'textoTenue',
            );
          }
          for (final (nombre, color) in [
            ('acento', v.acento),
            ('exito', v.exito),
            ('alerta', v.alerta),
            ('textoTenue', v.textoTenue),
          ]) {
            expect(
              razonContraste(color, v.panel),
              greaterThanOrEqualTo(contrasteMinimoGrande),
              reason: '$nombre sobre el panel',
            );
          }
          expect(
            razonContraste(v.sobreAcento, v.acento),
            greaterThanOrEqualTo(contrasteMinimoTexto),
            reason: 'texto de los botones llenos sobre el acento',
          );
        });
      }
    }
  });
}
