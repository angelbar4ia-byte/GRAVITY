// Matriz de Música: las doce maquetas en cada estilo del catálogo (Futurista,
// Glass y Bento en pausa), de día y de noche, sin desbordes con letra al doble
// en 360 dp (teléfono) y en 900 dp (laptop), y con las guías de accesibilidad
// de Flutter: zona táctil de 48 dp, etiquetas y contraste del texto.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/diseno/diseno.dart';

import '../ayuda_estilos.dart';
import '../ayuda_pruebas.dart';
import 'ayuda_musica.dart';

Future<void> _montarMaqueta(
  WidgetTester tester,
  PantallaMaquetaMusica pantalla, {
  required Estilo estilo,
  required Brightness brillo,
  bool altoContraste = false,
  Densidad? densidad,
}) async {
  await montarConEstilo(
    tester,
    Scaffold(body: MaquetaMusica(pantalla: pantalla)),
    estilo: estilo,
    brillo: brillo,
    altoContraste: altoContraste,
    densidad: densidad,
  );
}

void main() {
  test('hay una maqueta por cada pantalla y estado', () {
    expect(PantallaMaquetaMusica.values, hasLength(12));
    expect(
      PantallaMaquetaMusica.values.map((p) => p.titulo).toSet(),
      hasLength(12),
    );
    // Solo el botón grande (bici y gimnasio, en movimiento) va en Sport.
    expect(PantallaMaquetaMusica.values.where((p) => p.sport), [
      PantallaMaquetaMusica.m5Grande,
    ]);
  });

  for (final estilo in todosLosEstilos) {
    for (final brillo in Brightness.values) {
      for (final pantalla in PantallaMaquetaMusica.values) {
        final nombre = '${estilo.id} ${brillo.name} · ${pantalla.titulo}';
        for (final (tamano, etiqueta) in const [
          (Size(360, 800), '360 dp'),
          (Size(900, 900), '900 dp'),
        ]) {
          testWidgets('$nombre · letra 2.0 en $etiqueta sin desbordes', (
            tester,
          ) async {
            fijarVentana(tester, tamano);
            fijarEscalaDeLetra(tester, 2.0);
            final desbordes = await recolectarDesbordes(() async {
              await _montarMaqueta(
                tester,
                pantalla,
                estilo: estilo,
                brillo: brillo,
                densidad: tamano.width >= 900
                    ? Densidad.compacta
                    : Densidad.comoda,
              );
              await tester.pump(const Duration(milliseconds: 300));
            });
            expect(desbordes, isEmpty);
            expect(tester.takeException(), isNull);
            await desmontar(tester);
          });
        }

        testWidgets('$nombre · guías de accesibilidad', (tester) async {
          fijarVentana(tester, const Size(412, 4200));
          final handle = tester.ensureSemantics();
          await _montarMaqueta(
            tester,
            pantalla,
            estilo: estilo,
            brillo: brillo,
          );
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          handle.dispose();
          await desmontar(tester);
        });
      }

      testWidgets('${estilo.id} ${brillo.name} · alto contraste global, letra '
          '1.5, sin desbordes y legible', (tester) async {
        fijarVentana(tester, const Size(412, 4200));
        fijarEscalaDeLetra(tester, 1.5);
        final handle = tester.ensureSemantics();
        final desbordes = await recolectarDesbordes(() async {
          await _montarMaqueta(
            tester,
            PantallaMaquetaMusica.m1Musica,
            estilo: estilo,
            brillo: brillo,
            altoContraste: true,
          );
        });
        expect(desbordes, isEmpty);
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        handle.dispose();
        await desmontar(tester);
      });
    }
  }

  testWidgets('el estilo cambia sin reiniciar y la maqueta lo sigue', (
    tester,
  ) async {
    fijarVentana(tester, const Size(412, 4200));
    final fondos = <Color>[];
    for (final estilo in todosLosEstilos) {
      await _montarMaqueta(
        tester,
        PantallaMaquetaMusica.m1Musica,
        estilo: estilo,
        brillo: Brightness.dark,
      );
      final ctx = tester.element(find.byType(MaquetaMusica));
      fondos.add(ValoresDiseno.de(ctx).acento);
      expect(find.text('Rodada larga'), findsWidgets);
    }
    expect(fondos.toSet().length, greaterThan(1));
    await desmontar(tester);
  });
}
