// Guardias de código de la música (CA-M-09, CA-M-16, CA-M-23 y CA-M-25):
//
// - sin historial: ninguna clase, campo, tabla ni columna `SesionMusica`,
//   `ultima_vez`, `veces` ni `escuchado`; abrir una lista no llama al
//   repositorio;
// - sin paquetes ni permisos nuevos (ni Bluetooth, ni acceso a notificaciones, ni
//   servicio en primer plano, ni «compartir»);
// - sin IA y sin bocinas: nada de la música importa el cliente del asistente ni
//   el puente de casa;
// - neutral: el contrato no importa Hábitos ni la bicicleta.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Directory _dir(String relativa) => [
  Directory(relativa),
  Directory('app/$relativa'),
].firstWhere((d) => d.existsSync());

File _archivo(String relativa) => [
  File(relativa),
  File('app/$relativa'),
  File('../$relativa'),
].firstWhere((f) => f.existsSync());

/// El código de [f] sin comentarios (`//`, `///` y `/* */`).
String _codigo(File f) => f
    .readAsStringSync()
    .replaceAll(RegExp(r'/\*.*?\*/', dotAll: true), '')
    .split('\n')
    .map((l) => l.replaceFirst(RegExp(r'//.*$'), ''))
    .join('\n');

List<File> _fuentes(String relativa) => [
  for (final e in _dir(relativa).listSync(recursive: true))
    if (e is File && e.path.endsWith('.dart')) e,
];

void main() {
  final carpetas = ['lib/nucleo/musica', 'lib/app/musica'];
  final archivos = [for (final c in carpetas) ..._fuentes(c)];

  test('hay código que revisar', () {
    expect(archivos.length, greaterThan(8));
  });

  group('sin historial (CA-M-09)', () {
    // Los identificadores que SÍ llevan la palabra porque son el guardia.
    final permitido = RegExp(
      r'claveHablaDeHistorialMusica|raicesDeHistorialMusica',
    );
    final prohibido = RegExp(
      r'SesionMusica|ultimaVez|ultima_vez|ultimoUso|escuchad|reproducid|'
      r'vecesAbiert|veces\b|historial|abiertaEn|abiertoEn',
      caseSensitive: false,
    );

    for (final f in archivos) {
      test(f.path.split('lib/').last, () {
        final c = _codigo(f).replaceAll(permitido, '');
        expect(
          prohibido.allMatches(c).map((m) => m.group(0)).toList(),
          isEmpty,
          reason: 'historial de escucha en ${f.path}',
        );
      });
    }

    test('el repositorio no tiene ninguna operación de «abrió» ni de «escuchó»', () {
      final repo = _codigo(_archivo('lib/nucleo/musica/repositorio_musica.dart'));
      final metodos = RegExp(r'Future<[^>]*>\s+(\w+)\(')
          .allMatches(repo)
          .map((m) => m.group(1)!)
          .toSet();
      expect(
        metodos.where((m) => RegExp('abri|escuch|reprodu|marcar|registrar|contar', caseSensitive: false).hasMatch(m)),
        isEmpty,
        reason: '$metodos',
      );
    });

    test('el abridor no recibe ni nombra ningún repositorio ni cola ni base', () {
      final c = _codigo(_archivo('lib/nucleo/musica/abridor_musica.dart'));
      expect(c, isNot(contains('Repositorio')));
      expect(c, isNot(contains('ColaSinConexion')));
      expect(c, isNot(contains('BaseLocal')));
      expect(c, isNot(contains('base_local')));
      expect(c, isNot(contains('cola_sin_conexion')));
    });
  });

  group('sin IA, sin bocinas y neutral (CA-M-23, CA-M-25, C-M7)', () {
    for (final f in archivos) {
      test('${f.path.split('lib/').last} no importa el asistente, las bocinas, Hábitos ni la bici', () {
        final c = _codigo(f);
        final imports = RegExp(r'''(?:import|export)\s+['"]([^'"]+)['"]''')
            .allMatches(c)
            .map((m) => m.group(1)!)
            .toList();
        for (final i in imports) {
          expect(i, isNot(contains('puente_casa')), reason: '$i en ${f.path}');
          expect(i, isNot(contains('cliente_asistente')), reason: '$i en ${f.path}');
          expect(i, isNot(contains('gravity/conversacion')), reason: '$i en ${f.path}');
          expect(i, isNot(contains('modulos/habitos')), reason: '$i en ${f.path}');
          expect(i, isNot(contains('modulos/casa')), reason: '$i en ${f.path}');
        }
        // La carpeta de núcleo no depende de la bici ni de las pantallas de la app.
        if (f.path.contains('nucleo/musica')) {
          for (final i in imports) {
            expect(i, isNot(contains('/bici/')), reason: '$i en ${f.path}');
            expect(i, isNot(contains('/app/')), reason: '$i en ${f.path}');
          }
        }
        expect(c, isNot(contains('gravity-asistente')));
        expect(c, isNot(contains('UsoVoz')));
      });
    }

    test('el contrato neutral que usan los demás módulos solo importa de núcleo y del dominio', () {
      final c = _codigo(_archivo('lib/nucleo/musica/contrato_musica.dart'));
      final imports = RegExp(r'''import\s+['"]([^'"]+)['"]''')
          .allMatches(c)
          .map((m) => m.group(1)!)
          .toList();
      expect(imports, [
        'package:flutter/foundation.dart',
        'actividades_musica.dart',
        'enlaces_musica.dart',
      ]);
    });
  });

  group('sin paquetes ni permisos nuevos (CA-M-16)', () {
    test('el pubspec no trae foco de audio, servicio de audio, Spotify, Bluetooth ni medios', () {
      final pubspec = _archivo('pubspec.yaml').readAsStringSync();
      for (final p in [
        'audio_session',
        'audio_service',
        'just_audio',
        'spotify_sdk',
        'spotify',
        'flutter_blue_plus',
        'flutter_reactive_ble',
        'bluetooth',
        'media_kit',
        'cast',
        'receive_sharing_intent',
        'share_handler',
        'notification_listener_service',
      ]) {
        expect(
          RegExp('^\\s+$p\\s*:', multiLine: true).hasMatch(pubspec),
          isFalse,
          reason: p,
        );
      }
      // Lo que SÍ usa: url_launcher, ya aprobado.
      expect(pubspec, contains('url_launcher'));
    });

    test('el manifiesto no agrega permisos de Bluetooth, notificaciones, primer plano ni medios, ni filtro de compartir', () {
      final m = _archivo('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      for (final p in [
        'BLUETOOTH',
        'BIND_NOTIFICATION_LISTENER_SERVICE',
        'FOREGROUND_SERVICE',
        'READ_MEDIA_',
        'MEDIA_CONTENT_CONTROL',
        'READ_EXTERNAL_STORAGE',
        'ACCESS_FINE_LOCATION',
      ]) {
        expect(m, isNot(contains(p)), reason: p);
      }
      expect(m, isNot(contains('android.intent.action.SEND"')));
      expect(m, isNot(contains('android.intent.action.SEND_MULTIPLE')));
    });

    test('lo único que abre enlaces en la música es url_launcher, y solo en el abridor neutral', () {
      for (final f in archivos) {
        final c = _codigo(f);
        if (f.path.endsWith('abridor_de_enlaces.dart')) {
          expect(c, contains('package:url_launcher/url_launcher.dart'));
        } else {
          expect(c, isNot(contains('url_launcher')), reason: f.path);
        }
      }
    });
  });
}
