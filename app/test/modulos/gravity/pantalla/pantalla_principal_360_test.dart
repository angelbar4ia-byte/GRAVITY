/// La pantalla principal montada a 360 dp de ancho con la letra al 200 % en
/// los cuatro estilos, de día y de noche: sin desbordes ni errores.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/diseno/diseno.dart';
import 'package:gravity/modulos/gravity/pantalla/pantalla_principal.dart';

import '../../../diseno/ayuda_estilos.dart';
import '../../../diseno/ayuda_pruebas.dart';

void main() {
  for (final estilo in estilosIncluidos) {
    for (final brillo in Brightness.values) {
      testWidgets(
        '${estilo.id} ${brillo.name} · pantalla principal · 360 dp, letra 2.0',
        (tester) async {
          fijarVentana(tester, const Size(360, 800));
          fijarEscalaDeLetra(tester, 2.0);
          final desbordes = await recolectarDesbordes(() async {
            await montarConEstilo(
              tester,
              const PantallaPrincipalGravity(),
              estilo: estilo,
              brillo: brillo,
            );
            await tester.pump(const Duration(seconds: 1));
          });
          expect(desbordes, isEmpty, reason: desbordes.join('\n'));
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
