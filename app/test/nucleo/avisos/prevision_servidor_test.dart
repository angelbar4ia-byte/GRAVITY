// Los títulos y las frases fijas de los avisos de pagos grandes (sobres de
// previsión) de la app son los de la migración 20261185
// (`fin_prevision_aviso_titulo` y `fin_prevision_aviso_frase`).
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
      .firstWhere((f) => f.path.contains('20261185'))
      .readAsStringSync()
      .replaceAll(RegExp(r'--[^\n]*'), '');
}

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
  const tipos = ['sobre_vence', 'sobre_no_alcanza'];

  test('los títulos del catálogo son los del servidor y discretos', () {
    final servidor = _textos(sql, 'fin_prevision_aviso_titulo');
    expect(servidor.keys, unorderedEquals(tipos));
    for (final t in tipos) {
      expect(titulosDeAviso[t], servidor[t], reason: t);
      expect(textoDeAvisoEsDiscreto(servidor[t]!), isTrue, reason: t);
    }
    expect(servidor['sobre_vence'], 'Se acerca un pago grande');
    expect(servidor['sobre_no_alcanza'], 'Revisa tus pagos grandes');
    expect(dom.TipoAlerta.sobreVence.titulo, servidor['sobre_vence']);
    expect(dom.TipoAlerta.sobreNoAlcanza.titulo, servidor['sobre_no_alcanza']);
  });

  test('las frases fijas del dominio son las del servidor', () {
    final servidor = _textos(sql, 'fin_prevision_aviso_frase');
    expect(servidor.keys, unorderedEquals(tipos));
    expect(servidor['sobre_vence'], dom.fraseAvisoSobreVence);
    expect(servidor['sobre_no_alcanza'], dom.fraseAvisoSobreNoAlcanza);
  });

  test('importantes (no críticos), canal avisos, no son de Papá', () {
    for (final t in tipos) {
      expect(severidadDe(t), SeveridadAviso.importante, reason: t);
      expect(canalDe(t), CanalAviso.avisos, reason: t);
      expect(avisosDePapa, isNot(contains(t)));
    }
  });

  test('el origen «prevision» del servidor se lee sin error', () {
    expect(dom.OrigenPartida.values.map((o) => o.name), contains('prevision'));
    expect(
      dom.OrigenOcurrencia.values.map((o) => o.name),
      contains('prevision'),
    );
  });
}
