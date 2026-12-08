// La cola conoce el servidor de la música (lib/nucleo/cola/contrato_musica.dart);
// esta prueba lo compara con las migraciones 20261153… y 20261158…, para que un
// cambio del servidor obligue a actualizar la app (CA-M-13, CA-M-15):
//
// - columnas que la app puede mandar = las del `grant insert` (más `actividades`);
// - mismos tipos de la cola que la bicicleta (el contrato neutral no inventa
//   otros);
// - upsert por `persona_id,id`; borrado por `id`; tipos personales (D14);
// - ninguna columna habla de historial, cuenta ni token (PM-04, RM3).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/nucleo/cola/cola_sin_conexion.dart';
import 'package:gravity/nucleo/cola/contrato_bici.dart';
import 'package:gravity/nucleo/cola/contrato_gimnasio.dart';
import 'package:gravity/nucleo/cola/contrato_musica.dart';

String _leer(String nombre) {
  final f = [
    File('../supabase/migrations/$nombre'),
    File('supabase/migrations/$nombre'),
  ].firstWhere((f) => f.existsSync());
  return f.readAsStringSync().replaceAll(RegExp(r'--[^\n]*'), '');
}

void main() {
  final sql53 = _leer('20261153000000_habitos_bicicleta.sql');
  final sql58 = _leer('20261158000000_habitos_musica_actividades.sql');

  test('los tipos de la cola son los mismos que ya conocía la bicicleta', () {
    expect(TipoColaMusica.lista, TipoColaBici.musica);
    expect(TipoColaMusica.listaBorrar, TipoColaBici.musicaBorrar);
    expect(TipoColaMusica.prefijo, TipoColaBici.prefijoMusica);
    expect(TipoColaMusica.todos, {TipoColaBici.musica, TipoColaBici.musicaBorrar});
    expect(tablaListasDeMusica, 'hab_musica_listas');
  });

  test('upsert por persona_id,id y borrado por id', () {
    final d = destinosUpsertDeLaApp[TipoColaMusica.lista]!;
    expect(d.tabla, tablaListasDeMusica);
    expect(d.onConflict, 'persona_id,id');
    expect(d.onConflict, onConflictListasDeMusica);
    expect(d.llevaId, isTrue);
    expect(borradosDeLaApp[TipoColaMusica.listaBorrar], tablaListasDeMusica);
    expect(nivelesDeSubidaDeLaApp[tablaListasDeMusica], 0);
    expect(nivelesDeSubidaDeLaApp['$tablaListasDeMusica#borrar'], 3);
  });

  test('columnas que la app manda = las del grant insert (20261153) + actividades (20261158)', () {
    final grant53 = RegExp(
      r'grant insert \(([^)]*)\)[^;]*?on public\.hab_musica_listas to authenticated',
      dotAll: true,
    ).firstMatch(sql53)!;
    final columnas = {
      for (final c in grant53.group(1)!.split(',')) c.trim(),
    };
    // 20261158: la app nueva también escribe `actividades`.
    expect(
      RegExp(
        r'grant insert \(actividades\), update \(actividades\) on public\.hab_musica_listas to authenticated',
      ).hasMatch(sql58),
      isTrue,
    );
    columnas.add('actividades');
    expect(columnasQueSeMandanMusica, columnas);
  });

  test('lo que pone el servidor no se manda y es lo mismo que sabe la bici', () {
    expect(
      columnasQueSeMandanMusica.intersection(columnasQuePoneElServidorMusica),
      isEmpty,
    );
    expect(
      columnasQuePoneElServidorMusica,
      columnasQuePoneElServidorBici[tablaListasDeMusica],
    );
  });

  test('la restricción de las diez actividades y la de varias actividades existen en el servidor', () {
    expect(sql58, contains('hab_musica_listas_actividad_check'));
    expect(sql58, contains('hab_musica_listas_actividades_forma'));
    expect(sql58, contains('hab_musica_listas_actividades_cantidad'));
    expect(sql58, contains('hab_musica_listas_actividades_validas'));
    expect(sql58, contains('hab_musica_listas_actividades_sin_repetir'));
    expect(sql58, contains('hab_musica_listas_actividad_principal'));
    expect(sql58, contains("'musica'"));
    expect(sql58, contains('between 1 and 10'));
  });

  test('los topes de la app son los del servidor (100 listas, orden 1 a 20, 1 a 10 actividades)', () {
    expect(maximoListasDeMusica, 100);
    expect(maximoListasPorActividad, 20);
    expect(ordenMinimoDeMusica, 1);
    expect(ordenMaximoDeMusica, 20);
    expect(maximoActividadesPorLista, 10);
    expect(_leer('20261153000000_habitos_bicicleta.sql'), contains('between 1 and 20'));
  });

  test('caso malo: ninguna columna ni raíz de historial, cuenta o token se cuela en el contrato', () {
    for (final c in [...columnasQueSeMandanMusica, ...columnasQuePoneElServidorMusica]) {
      expect(claveHablaDeHistorialMusica(c), isFalse, reason: c);
    }
    for (final malo in [
      'ultima_vez',
      'ultimaVez',
      'veces',
      'escuchado',
      'reproducida',
      'sesion_id',
      'token',
      'cuenta',
      'usuario',
      'abierta_en',
      'historial',
      'cancion',
      'artista',
    ]) {
      expect(claveHablaDeHistorialMusica(malo), isTrue, reason: malo);
    }
  });

  test('los tipos de música son personales: la tablet de la casa no los sube solo con el nombre', () {
    for (final t in TipoColaMusica.todos) {
      expect(esTipoPersonal(t), isTrue, reason: t);
    }
  });

  test('las tablas del servidor de la música no tienen columnas de historial (la migración)', () {
    // Ninguna columna nueva de la migración 20261158 es de historial: solo `actividades`.
    final nuevas = RegExp(r'add column public\.hab_musica_listas\s+(\w+)|add column (\w+)')
        .allMatches(sql58)
        .map((m) => m.group(1) ?? m.group(2))
        .toList();
    expect(nuevas, ['actividades']);
  });
}
