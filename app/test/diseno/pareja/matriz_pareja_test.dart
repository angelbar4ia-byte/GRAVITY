// Matriz del modo pareja: las once maquetas en cada estilo del catálogo
// (Futurista, Glass y Bento en pausa), de día y de noche, sin desbordes con
// letra al doble en 360 dp (teléfono) y en 900 dp (laptop), y con las guías
// de accesibilidad de Flutter: zona táctil de 48 dp, etiquetas y contraste.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/diseno/diseno.dart';

import '../ayuda_estilos.dart';
import '../ayuda_pruebas.dart';
import 'ayuda_pareja.dart';

Future<void> _montarMaqueta(
  WidgetTester tester,
  PantallaMaquetaPareja pantalla, {
  required Estilo estilo,
  required Brightness brillo,
  bool altoContraste = false,
  Densidad? densidad,
}) async {
  await montarConEstilo(
    tester,
    Scaffold(body: MaquetaPareja(pantalla: pantalla)),
    estilo: estilo,
    brillo: brillo,
    altoContraste: altoContraste,
    densidad: densidad,
  );
}

void main() {
  test('hay una maqueta por cada pantalla y estado', () {
    expect(PantallaMaquetaPareja.values, hasLength(11));
    expect(
      PantallaMaquetaPareja.values.map((p) => p.titulo).toSet(),
      hasLength(11),
    );
  });

  for (final estilo in todosLosEstilos) {
    for (final brillo in Brightness.values) {
      for (final pantalla in PantallaMaquetaPareja.values) {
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
          fijarVentana(tester, const Size(412, 3600));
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
        fijarVentana(tester, const Size(412, 3600));
        fijarEscalaDeLetra(tester, 1.5);
        final handle = tester.ensureSemantics();
        final desbordes = await recolectarDesbordes(() async {
          await _montarMaqueta(
            tester,
            PantallaMaquetaPareja.p4Activo,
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

  testWidgets('la maqueta de la fase no disponible no dibuja la tarjeta', (
    tester,
  ) async {
    fijarVentana(tester, const Size(412, 900));
    await _montarMaqueta(
      tester,
      PantallaMaquetaPareja.p8NoDisponible,
      estilo: estiloPorDefecto,
      brillo: Brightness.dark,
    );
    expect(find.byType(TarjetaModoPareja), findsOneWidget);
    expect(find.byType(TarjetaModulo), findsNothing);
    expect(find.byType(Switch), findsNothing);
    await desmontar(tester);
  });

  testWidgets('la maqueta del modo activo muestra la fila de mi pareja con '
      'la frase exacta', (tester) async {
    fijarVentana(tester, const Size(412, 2600));
    await _montarMaqueta(
      tester,
      PantallaMaquetaPareja.p4Activo,
      estilo: estiloPorDefecto,
      brillo: Brightness.dark,
    );
    expect(
      textosVisibles(tester),
      contains('Mi pareja sale el sábado a las 8:00, unas 4 h'),
    );
    await desmontar(tester);
  });
}
