// La cola conoce el servidor del modo pareja o equipo de la bicicleta
// (lib/nucleo/cola/contrato_pareja_bici.dart) y esta prueba lo compara con la
// migración supabase/migrations/20261157000000_habitos_bici_pareja.sql, para que
// un cambio del servidor obligue a actualizar la app:
//
// - columnas que la app manda = las del `grant insert` (solo cuatro);
// - columnas que pone el servidor = las demás de la tabla;
// - `on_conflict` = la llave primaria (persona_id, fecha); `fecha` solo da 42P10;
// - orden de subida: después de la salida local; los borrados, al final;
// - ninguna columna ni tipo habla de ruta, lugar, distancia, bicicleta ni contacto;
// - el consentimiento solo se escribe con funciones.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/nucleo/cola/cola_sin_conexion.dart';
import 'package:gravity/nucleo/cola/contrato_bici.dart';
import 'package:gravity/nucleo/cola/contrato_gimnasio.dart';
import 'package:gravity/nucleo/cola/contrato_habitos.dart'
    show nivelesDeSubidaHabitos;
import 'package:gravity/nucleo/cola/contrato_rastro_bici.dart'
    show nivelesDeSubidaRastroBici;
import 'package:gravity/nucleo/cola/contrato_pareja_bici.dart';

String _migracion() {
  final f = [
    File('../supabase/migrations/20261157000000_habitos_bici_pareja.sql'),
    File('supabase/migrations/20261157000000_habitos_bici_pareja.sql'),
  ].firstWhere((f) => f.existsSync());
  return f.readAsStringSync().replaceAll(RegExp(r'--[^\n]*'), '');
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

void main() {
  final sql = _migracion();
  final cuerpo = RegExp(
    r'create table public\.hab_bici_salida_compartida\s*\((.*?)\n\);',
    dotAll: true,
  ).firstMatch(sql)![1]!;
  final columnas = _columnasDeTabla(cuerpo);
  final grant = {
    for (final c in RegExp(
      r'grant insert \(([^)]*)\)[^;]*?on public\.hab_bici_salida_compartida to authenticated',
      dotAll: true,
    ).firstMatch(sql)![1]!.split(','))
      c.trim(),
  };

  group('la tabla', () {
    test('la migración trae las siete columnas exactas', () {
      expect(columnas.toSet(), {
        'persona_id',
        'hogar_id',
        'fecha',
        'inicio',
        'duracion_prevista_min',
        'pareja_persona_id',
        'modificado_en',
        'actualizado_en',
      });
    });

    test('lo que se manda = el grant insert (cuatro columnas)', () {
      expect(columnasQueSeMandanPareja[tablaSalidaCompartida], grant);
      expect(grant, {
        'fecha',
        'inicio',
        'duracion_prevista_min',
        'modificado_en',
      });
    });

    test('lo que pone el servidor = las demás columnas', () {
      expect(
        columnasQuePoneElServidorPareja[tablaSalidaCompartida],
        columnas.toSet().difference(grant),
      );
      expect(columnasQuePoneElServidorPareja[tablaSalidaCompartida], {
        'persona_id',
        'hogar_id',
        'pareja_persona_id',
        'actualizado_en',
      });
    });

    test('lo que se manda y lo que pone el servidor no se mezclan', () {
      expect(
        columnasQueSeMandanPareja[tablaSalidaCompartida]!.intersection(
          columnasQuePoneElServidorPareja[tablaSalidaCompartida]!,
        ),
        isEmpty,
      );
    });

    test('el on_conflict es la llave primaria (persona_id, fecha)', () {
      expect(sql, contains('primary key (persona_id, fecha)'));
      expect(
        destinosUpsertPareja[TipoColaPareja.salidaCompartida]!.onConflict,
        'persona_id,fecha',
      );
      expect(
        destinosUpsertPareja[TipoColaPareja.salidaCompartida]!.tabla,
        tablaSalidaCompartida,
      );
      expect(
        destinosUpsertPareja[TipoColaPareja.salidaCompartida]!.llevaId,
        isFalse,
        reason: 'la tabla no tiene id: la llave es persona y día',
      );
    });

    test(
      'la duración es de 30 a 720 y el servidor pone la pareja con un trigger',
      () {
        expect(sql, contains('duracion_prevista_min between 30 and 720'));
        expect(sql, contains("errcode = '55000'"));
      },
    );

    test(
      'ninguna columna habla de ruta, lugar, distancia, bicicleta ni contacto',
      () {
        for (final c in columnas) {
          expect(claveHablaDeUbicacion(c), isFalse, reason: c);
          expect(claveProhibidaEnSalidaCompartida(c), isFalse, reason: c);
        }
        expect(
          sql.contains(
            RegExp(r'references public\.hab_bici_(salidas|bicicletas)'),
          ),
          isFalse,
          reason: 'sin llave a las salidas hechas ni a las bicicletas',
        );
      },
    );

    test('el consentimiento solo se escribe con funciones (sin grant de escritura)', () {
      expect(
        sql,
        contains(
          'grant select on public.hab_pareja_consentimientos to authenticated',
        ),
      );
      expect(
        RegExp(r'grant (insert|update|delete)[^;]*hab_pareja_consentimientos')
            .hasMatch(sql),
        isFalse,
      );
      expect(
        sql,
        contains(
          "permiso        text not null check (permiso in ('bici_salida'))",
        ),
      );
      expect(permisoBiciSalida, 'bici_salida');
    });

    test('los parámetros de las funciones son los que la app manda', () {
      expect(
        sql,
        contains('hab_pareja_conceder(p_permiso text, p_con_persona uuid)'),
      );
      expect(sql, contains('hab_pareja_revocar(p_permiso text)'));
      expect(
        sql,
        contains('hab_pareja_rechazar(p_permiso text, p_de_persona uuid)'),
      );
      expect(
        sql,
        contains("hab_pareja_estado(p_permiso text default 'bici_salida')"),
      );
      expect(sql, contains('hab_pareja_candidatas()'));
      expect(cargaDeRevocar, {'p_permiso': 'bici_salida'});
      expect(funcionesPareja[TipoColaPareja.revocar], 'hab_pareja_revocar');
    });
  });

  group('tipos y orden', () {
    test('los tres tipos son personales y llevan el prefijo habitos.', () {
      for (final t in TipoColaPareja.todos) {
        expect(t, startsWith('habitos.'));
        expect(esTipoPersonal(t), isTrue, reason: t);
      }
      expect(TipoColaPareja.salidaCompartida, 'habitos.bici_salida_compartida');
    });

    test('cada tipo tiene su destino', () {
      expect(destinosUpsertPareja.keys.toSet(), TipoColaPareja.altas);
      expect(borradosPareja.keys.toSet(), TipoColaPareja.borrados);
      expect(funcionesPareja.keys.toSet(), TipoColaPareja.funciones);
      expect(TipoColaPareja.todos, hasLength(3));
    });

    test('la salida compartida sube después de la salida local', () {
      expect(
        nivelesDeSubidaPareja[tablaSalidaCompartida],
        greaterThan(nivelesDeSubidaBici['hab_bici_salidas']!),
      );
    });

    test('los borrados suben al final: después de las altas, los de la bici y el rastro', () {
      final borrado = nivelesDeSubidaPareja['$tablaSalidaCompartida#borrar']!;
      expect(
        borrado,
        greaterThan(nivelesDeSubidaPareja[tablaSalidaCompartida]!),
      );
      for (final e in [
        ...nivelesDeSubidaBici.entries,
        ...nivelesDeSubidaRastroBici.entries,
        ...nivelesDeSubidaGimnasio.entries,
        ...nivelesDeSubidaHabitos.entries,
      ]) {
        expect(borrado, greaterThan(e.value), reason: e.key);
      }
    });

    test('los mapas de la app suman los del modo pareja', () {
      expect(
        destinosUpsertDeLaApp[TipoColaPareja.salidaCompartida],
        same(destinosUpsertPareja[TipoColaPareja.salidaCompartida]),
      );
      expect(
        borradosDeLaApp[TipoColaPareja.salidaCompartidaBorrar],
        tablaSalidaCompartida,
      );
      expect(
        columnasQuePoneElServidorDeLaApp[tablaSalidaCompartida],
        columnasQuePoneElServidorPareja[tablaSalidaCompartida],
      );
      expect(nivelesDeSubidaDeLaApp[tablaSalidaCompartida], isNotNull);
    });

    test('el nombre del tipo no habla de ubicación', () {
      for (final t in TipoColaPareja.todos) {
        expect(claveHablaDeUbicacion(t.split('.').last), isFalse, reason: t);
      }
    });
  });

  group('claveProhibidaEnSalidaCompartida', () {
    test('detecta ruta, lugar, distancia, desnivel, bicicleta y contacto', () {
      for (final c in [
        'ruta',
        'ruta_id',
        'lat',
        'lon',
        'latitud',
        'traza',
        'lugar',
        'punto_de_encuentro',
        'distancia_m',
        'desnivel_m',
        'bicicleta_id',
        'odometro_m',
        'contacto',
        'telefono',
        'domicilio',
        'bloque_id',
        'salida_id',
      ]) {
        expect(claveProhibidaEnSalidaCompartida(c), isTrue, reason: c);
      }
    });

    test('deja pasar las cuatro columnas de la salida', () {
      for (final c in columnasQueSeMandanPareja[tablaSalidaCompartida]!) {
        expect(claveProhibidaEnSalidaCompartida(c), isFalse, reason: c);
      }
    });
  });
}
