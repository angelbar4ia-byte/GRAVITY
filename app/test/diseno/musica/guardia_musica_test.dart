// Guardias de Música: sin colores fijos, sin dependencias de dominio, de red,
// de enlaces ni de sonido, sin Timer, tono sin culpa, sin «racha» y sin
// contenido clínico, sin nada que guarde lo que se escucha, y contraste de las
// superficies propias de los componentes (también con la personalidad Sport).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/diseno/diseno.dart';

import 'ayuda_musica.dart';

List<File> _fuentes() =>
    Directory('lib/diseno/musica')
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
    expect(_fuentes().length, greaterThanOrEqualTo(9));
    final barril = File('lib/diseno/diseno.dart').readAsStringSync();
    expect(barril, contains("export 'musica/musica.dart';"));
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

  test('los componentes no importan el dominio, los módulos, la red, los '
      'enlaces, el portapapeles ni el sonido', () {
    final prohibido = RegExp(
      r"^import '(package:(habitos_dominio|finanzas_dominio|http|dio|"
      r"supabase_flutter|audioplayers|just_audio|audio_session|audio_service|"
      r"flutter_tts|share_plus|url_launcher|connectivity_plus|spotify_sdk|"
      r"flutter_blue_plus)/|dart:io|"
      r"[./]*/?(modulos|nucleo/(sesion|cola|herramientas|sensibles|avisos|"
      r"seguridad|bici|musica|asistente)))",
      multiLine: true,
    );
    for (final f in _fuentes()) {
      expect(prohibido.hasMatch(f.readAsStringSync()), isFalse, reason: f.path);
    }
  });

  test('sin Timer, sin sonidos, sin red y sin abrir enlaces ni tocar el '
      'portapapeles', () {
    for (final f in _fuentes()) {
      final codigo = _sinComentarios(f);
      for (final p in [
        'Timer',
        'SystemSound',
        'HttpClient',
        'launchUrl',
        'Clipboard',
        'SharedPreferences',
      ]) {
        expect(codigo.contains(p), isFalse, reason: '${f.path}: $p');
      }
    }
  });

  test(
    'ningún tipo guarda lo que se escucha: sin historial, cuenta ni token',
    () {
      final codigo = _sinComentarios(
        File('lib/diseno/musica/tipos_musica.dart'),
      );
      final campos = RegExp(
        r'^\s*(?:final|const)\s+[\w<>?, ]+\s+(\w+);',
        multiLine: true,
      ).allMatches(codigo).map((m) => m.group(1)!.toLowerCase()).toList();
      expect(campos, containsAll(['id', 'nombre', 'actividades']));
      for (final c in campos) {
        for (final p in [
          'ultima',
          'veces',
          'escuch',
          'cuenta',
          'usuario',
          'token',
          'sesion',
          'reproduc',
          'cancion',
          'artista',
        ]) {
          expect(c.contains(p), isFalse, reason: 'campo «$c» contiene «$p»');
        }
      }
    },
  );

  test('ningún texto escrito lleva exclamación, culpa, «racha» ni contenido '
      'clínico', () {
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
          expect(patronClinico.hasMatch(texto), isFalse, reason: texto);
        }
      }
    }
  });

  group('textos fijos', () {
    final textos = _constantes('lib/diseno/musica/textos_musica.dart');

    test('hay textos que revisar', () {
      expect(textos.length, greaterThanOrEqualTo(45));
    });

    test('la línea honesta y los mensajes pedidos están tal cual', () {
      expect(
        TextosMusica.introduccion,
        'Abre tus listas en tu app de música. GRAVITY no reproduce ni guarda lo '
        'que escuchas.',
      );
      expect(
        TextosMusica.soloListasDeMusica,
        'Pega aquí solo listas de música: Spotify, Amazon Music, YouTube Music, '
        'YouTube, Apple Music, Deezer, SoundCloud o Tidal.',
      );
      expect(
        TextosMusica.noSePudoAbrir,
        'No se pudo abrir. Abre tu app de música y busca tu lista.',
      );
      expect(TextosMusica.agregaUnaLista, 'Agrega una lista');
      expect(
        FrasesMusica.aunNoTienesMusica('para cocinar'),
        'Aún no tienes música para cocinar.',
      );
      expect(FrasesMusica.musicaPara('para cocinar'), 'Música para cocinar');
    });

    test('los errores del formulario no culpan', () {
      for (final k in [
        'errorNombreVacio',
        'errorEnlaceVacio',
        'errorActividades',
        'soloListasDeMusica',
      ]) {
        expect(textos[k], isNotNull, reason: k);
        expect(textos[k]!.toLowerCase(), isNot(contains('error')));
        expect(textos[k]!.toLowerCase(), isNot(contains('inválid')));
      }
    });

    test('contenido en revisión no aplica: no hay textos clínicos', () {
      for (final MapEntry(key: n, value: t) in textos.entries) {
        expect(patronClinico.hasMatch(t), isFalse, reason: '$n: $t');
        expect(t.toLowerCase(), isNot(contains('en revisión')), reason: n);
      }
    });
  });

  group('contraste de las superficies de los componentes', () {
    for (final estilo in todosLosEstilos) {
      for (final brillo in Brightness.values) {
        for (final p in [
          PersonalidadModulo.igualAlEstilo,
          PersonalidadModulo.sport,
        ]) {
          test('${estilo.id} ${brillo.name} · ${p.id}', () {
            final v = valoresPara(
              estilo: estilo,
              brillo: p.brilloEfectivo(brillo),
              personalidad: p,
            );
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
    }
  });
}
