// CA-M-01: las diez actividades son exactamente las del servidor (migración
// 20261158), las cinco de antes conservan su id y los valores malos se rechazan.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/nucleo/musica/actividades_musica.dart';

String _migracion(String nombre) {
  for (final dir in ['../supabase/migrations', '../../supabase/migrations']) {
    final f = File('$dir/$nombre');
    if (f.existsSync()) return f.readAsStringSync();
  }
  fail('No encuentro la migración $nombre');
}

void main() {
  const diez = [
    'bicicleta',
    'fuerza',
    'regenerativo',
    'traslado',
    'devocional',
    'cocinar',
    'leer',
    'trabajar',
    'descansar',
    'otra',
  ];

  group('las diez', () {
    test('son exactamente diez ids, en ese orden, cada una con su texto', () {
      expect(ActividadDeMusica.ids, diez);
      for (final a in ActividadDeMusica.values) {
        expect(a.texto, isNotEmpty);
        expect(ActividadDeMusica.porId(a.id), a);
      }
    });

    test('las cinco de antes conservan su id; «orar» sigue siendo devocional', () {
      for (final id in [
        'bicicleta',
        'fuerza',
        'regenerativo',
        'traslado',
        'devocional',
      ]) {
        expect(ActividadDeMusica.porId(id), isNotNull, reason: id);
      }
      expect(ActividadDeMusica.devocional.texto, contains('Orar'));
    });

    test('son los mismos ids que acepta el servidor (migración 20261158)', () {
      final sql = _migracion('20261158000000_habitos_musica_actividades.sql');
      // El check de `actividad` y el de `actividades <@ array[...]`.
      final bloques = RegExp(
        r"(?:actividad in|<@ array)\s*\[?\(?\s*((?:'[a-z]+',?\s*)+)",
      ).allMatches(sql).toList();
      expect(bloques, isNotEmpty);
      for (final b in bloques) {
        final ids = RegExp(r"'([a-z]+)'")
            .allMatches(b.group(1)!)
            .map((m) => m.group(1)!)
            .toList();
        expect(ids, diez);
      }
    });

    test('caso malo: spotify, vacío, mayúscula y espacios no son actividades', () {
      for (final malo in ['spotify', '', 'Cocinar', 'COCINAR', ' cocinar', 'otras']) {
        expect(ActividadDeMusica.porId(malo), isNull, reason: '"$malo"');
      }
      expect(ActividadDeMusica.porId(null), isNull);
    });
  });

  group('las actividades de una fila', () {
    test('se codifican y se leen como arreglo JSON, en orden', () {
      final json = codificarActividades([
        ActividadDeMusica.leer,
        ActividadDeMusica.cocinar,
      ]);
      expect(json, '["leer","cocinar"]');
      expect(decodificarActividades(json), [
        ActividadDeMusica.leer,
        ActividadDeMusica.cocinar,
      ]);
    });

    test('una fila de antes (columna vacía) se deriva solo de `actividad`', () {
      expect(actividadesDeFila('', 'bicicleta'), [ActividadDeMusica.bicicleta]);
      expect(actividadesDeFila(null, 'fuerza'), [ActividadDeMusica.fuerza]);
    });

    test('caso malo: lo ilegible, repetido o fuera de las diez no inventa otra actividad', () {
      for (final roto in [
        'no es json',
        '{"a":1}',
        '["cocinar","cocinar"]',
        '["cocinar","spotify"]',
        '[1]',
        '[]',
        // la primera no es la `actividad` de la fila
        '["leer","cocinar"]',
      ]) {
        expect(
          actividadesDeFila(roto, 'cocinar'),
          [ActividadDeMusica.cocinar],
          reason: roto,
        );
      }
      // Y si ni `actividad` es válida, no hay ninguna.
      expect(actividadesDeFila('["leer"]', 'musica'), isEmpty);
    });
  });
}
