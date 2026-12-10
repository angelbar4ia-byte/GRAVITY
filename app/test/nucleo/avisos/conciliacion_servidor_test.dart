// Los títulos y las frases fijas de los avisos de la conciliación con el estado
// de cuenta (D36) de la app son los de la migración 20261162
// (`fin_conciliacion_aviso_titulo` y `fin_conciliacion_aviso_frase`).
import 'dart:io';

import 'package:finanzas_dominio/finanzas_dominio.dart' as dom;
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/nucleo/avisos/catalogo_avisos.dart';

String _migracion() {
  final dir = [
    Directory('../supabase/migrations'),
    Directory('supabase/migrations'),
  ].firstWhere((d) => d.existsSync());
  return dir
      .listSync()
      .whereType<File>()
      .firstWhere((f) => f.path.endsWith('_finanzas_conciliacion_avisos.sql'))
      .readAsStringSync()
      .replaceAll(RegExp(r'--[^\n]*'), '');
}

/// `when '<tipo>' then '<texto>'` de una de las dos funciones del servidor.
Map<String, String> _textos(String sql, String funcion) {
  final cuerpo = RegExp(
    'function public\\.$funcion\\(p_tipo text\\)(.*?)\\\$\\\$;',
    dotAll: true,
  ).allMatches(sql).map((m) => m[1]!).join('\n');
  return {
    for (final m in RegExp(
      r"when '(\w+)'\s+then\s+'([^']*)'",
      dotAll: true,
    ).allMatches(cuerpo))
      m[1]!: m[2]!,
  };
}

void main() {
  final sql = _migracion();
  const tipos = ['movimiento_fuera_de_estado', 'linea_sin_capturar'];

  test('los títulos del catálogo son los del servidor', () {
    final servidor = _textos(sql, 'fin_conciliacion_aviso_titulo');
    expect(servidor.keys, unorderedEquals(tipos));
    for (final t in tipos) {
      expect(titulosDeAviso[t], servidor[t], reason: t);
      // Discretos: hasta 40 caracteres, sin dígitos ni «\$».
      expect(servidor[t]!.length, lessThanOrEqualTo(40));
      expect(servidor[t], isNot(matches(RegExp(r'[0-9$]'))));
    }
    expect(servidor['movimiento_fuera_de_estado'], 'Revisa tu tarjeta');
    expect(servidor['linea_sin_capturar'], 'Revisa los cobros de tu tarjeta');
  });

  test('las frases fijas del dominio son las del servidor', () {
    final servidor = _textos(sql, 'fin_conciliacion_aviso_frase');
    expect(
      servidor['movimiento_fuera_de_estado'],
      dom.fraseAvisoMovimientoFuera,
    );
    expect(servidor['linea_sin_capturar'], dom.fraseAvisoLineaSinCapturar);
  });

  test('severidad importante en la app (no crítica), como en el servidor', () {
    for (final t in tipos) {
      expect(severidadDeAviso[t], SeveridadAviso.importante, reason: t);
    }
    expect(sql, contains("'movimiento_fuera_de_estado'"));
  });
}
