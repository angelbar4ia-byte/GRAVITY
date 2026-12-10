import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/diseno/diseno.dart';
import 'package:gravity/modulos/gravity/pantalla/hoy_telefono.dart';
import 'package:gravity/modulos/gravity/pantalla/pantalla_principal.dart';

import 'ayuda_estilos.dart';
import 'ayuda_pruebas.dart';

/// Los cuatro estilos (Futurista, Glass, Bento y Sport) en los tres tamaños de
/// dispositivo, de día y de noche, con letra normal y al doble: sin desbordes y
/// con las guías de accesibilidad de Flutter. La guía de zona táctil de 48 dp
/// se revisa **también en la laptop** (las pestañas de módulos de la pantalla
/// principal subieron de 40 a 48 dp el 9/dic/2026).
void main() {
  final dispositivos = <(String, Size, Densidad)>[
    ('teléfono', const Size(360, 800), Densidad.comoda),
    ('tablet', const Size(800, 1000), Densidad.grande),
    ('laptop', const Size(1280, 800), Densidad.compacta),
  ];

  Widget pantallaPara(Size tamano) => tamano.width >= 1000
      ? const PantallaPrincipalGravity()
      : const PantallaHoyTelefono();

  test('son los cuatro estilos que se esperan', () {
    expect(estilosIncluidos.map((e) => e.id), [
      'futurista',
      'glass',
      'bento',
      'sport',
    ]);
  });

  for (final estilo in estilosIncluidos) {
    for (final (nombre, tamano, densidad) in dispositivos) {
      for (final brillo in Brightness.values) {
        final etiqueta = '${estilo.nombre} ${brillo.name} · $nombre';

        for (final letra in const [1.0, 2.0]) {
          testWidgets('$etiqueta · letra $letra · sin desbordes', (
            tester,
          ) async {
            fijarVentana(tester, tamano);
            fijarEscalaDeLetra(tester, letra);
            final desbordes = await recolectarDesbordes(() async {
              await montarConEstilo(
                tester,
                pantallaPara(tamano),
                estilo: estilo,
                brillo: brillo,
                densidad: densidad,
              );
              await tester.pump(const Duration(milliseconds: 300));
            });
            expect(desbordes, isEmpty);
            expect(tester.takeException(), isNull);
            final v = ValoresDiseno.de(
              tester.element(find.byType(Scaffold).first),
            );
            expect(v.densidad, densidad);
            // Bento y Sport no esmerilan en ningún equipo.
            if (estilo.id == 'bento' || estilo.id == 'sport') {
              expect(find.byType(BackdropFilter), findsNothing);
              expect(v.esmerilado, 0);
            }
          });
        }

        testWidgets('$etiqueta · guías de accesibilidad (48 dp, etiquetas y '
            'contraste)', (tester) async {
          fijarVentana(tester, tamano);
          final handle = tester.ensureSemantics();
          await montarConEstilo(
            tester,
            pantallaPara(tamano),
            estilo: estilo,
            brillo: brillo,
            densidad: densidad,
          );
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          handle.dispose();
        });
      }
    }
  }

  for (final densidad in Densidad.values) {
    testWidgets('las pestañas de módulos de la laptop miden 48 dp de alto con '
        'densidad ${densidad.name}', (tester) async {
      fijarVentana(tester, const Size(1280, 800));
      await montarConEstilo(
        tester,
        const PantallaPrincipalGravity(),
        estilo: estiloSport,
        brillo: Brightness.dark,
        densidad: densidad,
      );
      final pestanas = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('modulo-'),
      );
      expect(pestanas, findsWidgets);
      for (final pestana in pestanas.evaluate()) {
        expect(
          pestana.size!.height,
          greaterThanOrEqualTo(48),
          reason: '${pestana.widget.key}',
        );
      }
    });
  }
}
