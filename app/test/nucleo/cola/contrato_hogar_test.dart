// El contrato de la bandera «Papá conectado» (lib/nucleo/cola/contrato_hogar.dart)
// coincide con la migración 20261164000000_hogar_conexion_papa.sql: columnas con
// permiso de INSERT, columna con permiso de UPDATE y columnas que pone el
// servidor; y está en los mapas que usa la app.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/nucleo/cola/contrato_gimnasio.dart';
import 'package:gravity/nucleo/cola/contrato_hogar.dart';

String _migracion() {
  final dir = [
    Directory('../supabase/migrations'),
    Directory('supabase/migrations'),
  ].firstWhere((d) => d.existsSync());
  final archivo = dir.listSync().whereType<File>().firstWhere(
    (f) => f.path.endsWith('20261164000000_hogar_conexion_papa.sql'),
  );
  return archivo.readAsStringSync().replaceAll(RegExp(r'--[^\n]*'), '');
}

Set<String> _columnasDeLaTabla(String sql) {
  final cuerpo = RegExp(
    r'create table public\.hogar_conexion_papa\s*\((.*?)\n\);',
    dotAll: true,
  ).firstMatch(sql)![1]!;
  return {
    for (final linea in cuerpo.split('\n'))
      if (linea.trim().isNotEmpty) linea.trim().split(RegExp(r'\s+')).first,
  };
}

Set<String> _grant(String sql, String verbo) {
  final m = RegExp(
    'grant $verbo \\(([^)]*)\\) on public\\.hogar_conexion_papa',
  ).firstMatch(sql)!;
  return {for (final c in m[1]!.split(',')) c.trim()};
}

void main() {
  final sql = _migracion();

  test('las columnas que manda la app son las del GRANT INSERT', () {
    expect(columnasQueSeMandanBanderas[tablaConexionPapa], _grant(sql, 'insert'));
  });

  test('la columna que cambia es la del GRANT UPDATE', () {
    expect(_grant(sql, 'update'), {columnaDeLaBandera});
  });

  test('lo que pone el servidor es lo que no tiene GRANT INSERT', () {
    final sinPermiso = _columnasDeLaTabla(sql).difference(_grant(sql, 'insert'));
    expect(columnasQuePoneElServidorHogar[tablaConexionPapa], sinPermiso);
  });

  test('la tabla no admite DELETE ni se sube con otro nivel que 0', () {
    expect(sql, isNot(contains(RegExp(r'grant[^;]*delete[^;]*hogar_conexion_papa'))));
    expect(nivelesDeSubidaHogar[tablaConexionPapa], 0);
  });

  test('está en los mapas de toda la app', () {
    expect(nivelesDeSubidaDeLaApp[tablaConexionPapa], 0);
    expect(
      columnasQuePoneElServidorDeLaApp[tablaConexionPapa],
      {'cambiado_por', 'cambiado_en'},
    );
    expect(banderasPorHogar[TipoColaHogar.conexionPapa], tablaConexionPapa);
  });
}
