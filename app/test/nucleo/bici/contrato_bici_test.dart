// La cola conoce el servidor de la bicicleta y de la música (lib/nucleo/cola/
// contrato_bici.dart) y esta prueba lo compara con las migraciones
// supabase/migrations/20261153…, 20261154… y 20261155…, para que un cambio del
// servidor obligue a actualizar la app:
//
// - columnas que la app puede mandar = las del `grant insert` de cada tabla;
// - columnas que pone el servidor = las que no están en ese grant;
// - `on_conflict` = una llave única VIGENTE de la tabla (la primaria por
//   persona de 20261154 y 20261155 reemplaza a `id`);
// - orden de subida: cada tabla sube después de aquellas a las que apunta una
//   llave foránea (incluidas las que recrearon 20261154 y 20261155);
// - ninguna columna habla de ubicación, rutas ni contacto (CA-B-18).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/nucleo/cola/cola_sin_conexion.dart';
import 'package:gravity/nucleo/cola/contrato_bici.dart';
import 'package:gravity/nucleo/cola/contrato_gimnasio.dart';
import 'package:gravity/nucleo/sensibles/llaves_habitos.dart';

String _leer(String nombre) {
  final f = [
    File('../supabase/migrations/$nombre'),
    File('supabase/migrations/$nombre'),
  ].firstWhere((f) => f.existsSync());
  // Sin comentarios de línea (llevan texto con comas y paréntesis).
  return f.readAsStringSync().replaceAll(RegExp(r'--[^\n]*'), '');
}

const _tablas = {
  'hab_bici_perfil',
  'hab_bici_bicicletas',
  'hab_bici_mantenimientos',
  'hab_bici_salidas',
  'hab_musica_listas',
};

Map<String, String> _cuerposDeTablas(String sql) => {
  for (final m in RegExp(
    r'create table public\.(hab_bici_\w+|hab_musica_listas)\s*\((.*?)\n\);',
    dotAll: true,
  ).allMatches(sql))
    m[1]!: m[2]!,
};

Set<String> _columnasDelGrant(String sql, String tabla) {
  final m = RegExp(
    'grant insert \\(([^)]*)\\)[^;]*?on public\\.$tabla to authenticated',
    dotAll: true,
  ).firstMatch(sql);
  expect(m, isNotNull, reason: 'no hay grant insert para $tabla');
  return {for (final c in m!.group(1)!.split(',')) c.trim()};
}

List<String> _columnasDeTabla(String cuerpo) {
  final definiciones = <String>[];
  var profundidad = 0;
  final actual = StringBuffer();
  for (final c in cuerpo.split('')) {
    if (c == '(') profundidad++;
    if (c == ')') profundidad--;
    if (c == ',' && profundidad == 0) {
      definiciones.add(actual.toString());
      actual.clear();
    } else {
      actual.write(c);
    }
  }
  definiciones.add(actual.toString());
  const noEsColumna = {'constraint', 'primary', 'unique', 'check', 'foreign'};
  return [
    for (final d in definiciones)
      if (d.trim().isNotEmpty &&
          !noEsColumna.contains(d.trim().split(RegExp(r'\s+')).first))
        d.trim().split(RegExp(r'\s+')).first,
  ];
}

/// La llave primaria vigente de cada tabla: la original o, si una migración
/// posterior la cambió, la nueva.
Map<String, String> _llavesPrimarias(
  Map<String, String> cuerpos,
  String sqlLlaves,
) {
  final r = <String, String>{};
  for (final e in cuerpos.entries) {
    final m = RegExp(r'(\w+)\s+uuid primary key').firstMatch(e.value);
    if (m != null) r[e.key] = m[1]!;
  }
  for (final m in RegExp(
    r'alter table public\.(\w+)\s+(?:drop constraint \w+,\s*)*add primary key\s*\(([^)]*)\)',
    dotAll: true,
  ).allMatches(sqlLlaves)) {
    r[m[1]!] = m[2]!.split(',').map((c) => c.trim()).join(',');
  }
  return r;
}

void main() {
  final sql = _leer('20261153000000_habitos_bicicleta.sql');
  final sqlLlaves =
      _leer('20261154000000_habitos_llaves_por_persona.sql') +
      _leer('20261155000000_habitos_musica_aparte_y_llaves_por_persona_2.sql');
  final tablas = _cuerposDeTablas(sql);

  test('la migración trae las cinco tablas y la app las conoce todas', () {
    expect(tablas.keys.toSet(), _tablas);
    expect({
      for (final d in destinosUpsertBici.values) d.tabla,
    }, _tablas);
    expect(columnasQueSeMandanBici.keys.toSet(), _tablas);
    expect(columnasQuePoneElServidorBici.keys.toSet(), _tablas);
  });

  group('columnas', () {
    for (final tabla in _tablas) {
      test('$tabla: lo que se manda = el grant insert', () {
        expect(columnasQueSeMandanBici[tabla], _columnasDelGrant(sql, tabla));
      });

      test('$tabla: lo que pone el servidor = lo que no está en el grant', () {
        final todas = _columnasDeTabla(tablas[tabla]!).toSet();
        final grant = _columnasDelGrant(sql, tabla);
        expect(todas.difference(grant), columnasQuePoneElServidorBici[tabla]);
        expect(
          columnasQueSeMandanBici[tabla]!.intersection(
            columnasQuePoneElServidorBici[tabla]!,
          ),
          isEmpty,
        );
      });

      test('$tabla: ninguna columna habla de ubicación, rutas ni contacto', () {
        for (final c in _columnasDeTabla(tablas[tabla]!)) {
          expect(
            claveHablaDeUbicacion(c),
            isFalse,
            reason: 'la columna $c de $tabla habla de ubicación',
          );
        }
      });
    }

    test('la salida no se enlaza con ninguna ruta (PB-04)', () {
      expect(
        columnasQueSeMandanBici['hab_bici_salidas'],
        isNot(contains('ruta_id')),
      );
      // Ni «ruta» como columna (el tipo de bicicleta `ruta` es otra cosa: un
      // valor de lista, no una columna).
      for (final e in tablas.entries) {
        expect(
          _columnasDeTabla(e.value).where((c) => c.contains('ruta')),
          isEmpty,
          reason: e.key,
        );
      }
    });
  });

  group('on_conflict', () {
    final primarias = _llavesPrimarias(tablas, sqlLlaves);

    test('las llaves primarias vigentes son por persona', () {
      expect(primarias['hab_bici_perfil'], 'persona_id');
      for (final t in [
        'hab_bici_bicicletas',
        'hab_bici_mantenimientos',
        'hab_bici_salidas',
        'hab_musica_listas',
      ]) {
        expect(primarias[t], 'persona_id,id', reason: t);
      }
    });

    for (final d in destinosUpsertBici.entries) {
      test('${d.key} resuelve por la llave primaria vigente de ${d.value.tabla}',
          () {
        expect(d.value.onConflict, primarias[d.value.tabla]);
      });
    }

    test('ninguna resuelve por `id` solo (42P10)', () {
      for (final d in destinosUpsertBici.values) {
        expect(d.onConflict, isNot('id'), reason: d.tabla);
      }
    });

    test('llevaId solo en las tablas cuya llave lleva id', () {
      for (final d in destinosUpsertBici.values) {
        expect(d.llevaId, d.onConflict.split(',').contains('id'));
      }
    });

    test('la llave de las bicicletas y la música es la misma del gimnasio', () {
      expect(llavePorPersonaConId, 'persona_id,id');
    });
  });

  group('orden de subida', () {
    final apunta = <String, Set<String>>{
      for (final e in tablas.entries)
        e.key: {
          for (final m in RegExp(
            r'references public\.(hab_bici_\w+|hab_musica_listas)',
          ).allMatches(e.value))
            m[1]!,
          // Las llaves foráneas que recrearon las migraciones 20261154 y
          // 20261155 apuntan a las mismas tablas.
        },
    };

    test('cada tabla sube después de aquellas a las que apunta', () {
      expect(apunta['hab_bici_mantenimientos'], contains('hab_bici_bicicletas'));
      expect(apunta['hab_bici_salidas'], contains('hab_bici_bicicletas'));
      expect(apunta['hab_bici_perfil'], contains('hab_bici_bicicletas'));
      for (final e in apunta.entries) {
        for (final destino in e.value) {
          expect(
            nivelesDeSubidaBici[e.key]!,
            greaterThan(nivelesDeSubidaBici[destino]!),
            reason: '${e.key} apunta a $destino y debe subir después',
          );
        }
      }
    });

    test('la salida apunta también a hab_bloques (lo escribe Hábitos)', () {
      expect(sql, contains('hab_bici_salidas_bloque_fk'));
      // El bloque no es de la cola: si falta, 23503 y se reintenta.
      expect(nivelesDeSubidaBici.containsKey('hab_bloques'), isFalse);
    });

    test('bicicletas → perfil → mantenimientos → salidas; música en cualquier '
        'punto', () {
      final n = nivelesDeSubidaBici;
      expect(n['hab_bici_bicicletas'], 0);
      expect(n['hab_bici_perfil'], greaterThan(n['hab_bici_bicicletas']!));
      expect(
        n['hab_bici_mantenimientos'],
        greaterThan(n['hab_bici_bicicletas']!),
      );
      expect(n['hab_bici_salidas'], greaterThan(n['hab_bici_mantenimientos']!));
      expect(n['hab_musica_listas'], 0);
    });

    test('los borrados suben después de las altas', () {
      final maximoAltas = [
        for (final d in destinosUpsertBici.values)
          nivelesDeSubidaBici[d.tabla]!,
      ].reduce((a, b) => a > b ? a : b);
      for (final tabla in borradosBici.values) {
        expect(
          nivelesDeSubidaBici[claveDeBorrado(tabla)],
          greaterThan(maximoAltas),
        );
      }
    });

    test('los niveles de la app suman los de Finanzas, gimnasio y bicicleta', () {
      for (final e in nivelesDeSubidaBici.entries) {
        expect(nivelesDeSubidaDeLaApp[e.key], e.value, reason: e.key);
      }
      expect(nivelesDeSubidaDeLaApp['hab_ent_sesiones'], isNotNull);
    });
  });

  group('tipos', () {
    test('todos llevan el prefijo habitos. y son personales', () {
      for (final tipo in TipoColaBici.todos) {
        expect(tipo, startsWith('habitos.'));
        expect(esTipoPersonal(tipo), isTrue);
      }
      for (final tipo in TipoColaBici.altas.difference({TipoColaBici.musica})) {
        expect(tipo, startsWith(TipoColaBici.prefijoBici));
      }
      expect(TipoColaBici.musica, startsWith(TipoColaBici.prefijoMusica));
    });

    test('el prefijo de la bicicleta no atrapa la música (borrado aparte)', () {
      expect(TipoColaBici.musica.startsWith(TipoColaBici.prefijoBici), isFalse);
      expect(
        TipoColaBici.musicaBorrar.startsWith(TipoColaBici.prefijoBici),
        isFalse,
      );
    });

    test('cada tipo tiene destino: cinco altas y cuatro borrados', () {
      expect(destinosUpsertBici.keys.toSet(), TipoColaBici.altas);
      expect(borradosBici.keys.toSet(), TipoColaBici.borrados);
      expect(TipoColaBici.altas, hasLength(5));
    });

    test('los tipos son los que pide la especificación', () {
      expect(TipoColaBici.altas, {
        'habitos.bici_perfil',
        'habitos.bici_bicicleta',
        'habitos.bici_mantenimiento',
        'habitos.bici_salida',
        'habitos.musica_lista',
      });
    });

    test('ningún tipo habla de ubicación', () {
      for (final tipo in TipoColaBici.todos) {
        expect(claveHablaDeUbicacion(tipo.split('.').last), isFalse);
      }
    });

    test('los mapas de la app suman los de la bicicleta', () {
      for (final e in destinosUpsertBici.entries) {
        expect(destinosUpsertDeLaApp[e.key], same(e.value));
      }
      for (final e in borradosBici.entries) {
        expect(borradosDeLaApp[e.key], e.value);
      }
      for (final e in columnasQuePoneElServidorBici.entries) {
        expect(columnasQuePoneElServidorDeLaApp[e.key], e.value);
      }
    });
  });

  group('claveHablaDeUbicacion', () {
    test('detecta lo que no debe ir al servidor', () {
      for (final c in [
        'lat',
        'lon',
        'latitud',
        'longitud',
        'ruta',
        'ruta_id',
        'mi_ruta',
        'traza',
        'trazo_gps',
        'contacto',
        'contacto_nombre',
        'telefono',
        'domicilio',
        'coordenadas',
      ]) {
        expect(claveHablaDeUbicacion(c), isTrue, reason: c);
      }
    });

    test('no confunde las columnas de la bicicleta', () {
      for (final c in columnasQueSeMandanBici.values.expand((x) => x)) {
        expect(claveHablaDeUbicacion(c), isFalse, reason: c);
      }
    });
  });

  group('sobres que solo viven en el equipo', () {
    test('coinciden con los tipos solo locales del enum', () {
      expect(tiposDeSobreSoloLocales, {
        for (final t in TipoSensible.soloEnEquipo) t.valor,
      });
      expect(tiposDeSobreSoloLocales, {'salud_local', 'ubicacion_local'});
    });

    test('ubicacion_local se reconoce en una carga de sobres', () {
      expect(
        cargaLlevaSobreSoloLocal({
          'p_sobres': [
            {'tipo': 'habitos_sensibles'},
            {'tipo': 'ubicacion_local'},
          ],
        }),
        isTrue,
      );
    });
  });
}
