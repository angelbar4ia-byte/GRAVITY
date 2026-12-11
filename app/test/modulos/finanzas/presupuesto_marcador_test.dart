// Fase 8, etapa 3: la entrada Presupuesto del menú, su ruta, la redirección de
// /finanzas/arranque y el marcador (48 dp, 360 dp con letra 2.0, cuatro
// estilos). La pantalla real llega en la etapa 4.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/app_gravity.dart';
import 'package:gravity/diseno/diseno.dart';
import 'package:gravity/modulos/finanzas/finanzas.dart';
import 'package:gravity/nucleo/contratos/dispositivo.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/contratos/rutas.dart';
import 'package:gravity/nucleo/herramientas/navegacion.dart'
    show RutasDeHerramientas;

import '../../revision_calidad/ayuda_calidad.dart';

String _ruta(WidgetTester tester) =>
    routerDe(tester).routerDelegate.currentConfiguration.uri.toString();

String _camino(WidgetTester tester) =>
    routerDe(tester).routerDelegate.currentConfiguration.uri.path;

void main() {
  test('la entrada va justo después de Semana y arranque sale del menú', () {
    final valores = SeccionFinanzas.values;
    expect(
      valores.indexOf(SeccionFinanzas.presupuesto),
      valores.indexOf(SeccionFinanzas.semana) + 1,
    );
    expect(SeccionFinanzas.presupuesto.ruta, '/finanzas/presupuesto');
    expect(
      RutasDeHerramientas.presupuestoFinanzas,
      SeccionFinanzas.presupuesto.ruta,
    );
    expect(
      RutasDeHerramientas.primeraVezFinanzas,
      '/finanzas/presupuesto?pestana=primera-vez',
    );
  });

  testWidgets('menú lateral: Presupuesto sigue a Semana, mide 48 dp y abre', (
    tester,
  ) async {
    await montarFinanzasConTamano(
      tester,
      dispositivo: TipoDispositivo.laptop,
      tamano: const Size(1440, 900),
    );
    await irA(tester, Rutas.finanzas);
    final semana = find.byKey(const ValueKey('finanzas-seccion-semana'));
    final presupuesto = find.byKey(
      const ValueKey('finanzas-seccion-presupuesto'),
    );
    expect(presupuesto, findsOneWidget);
    expect(
      tester.getTopLeft(presupuesto).dy,
      greaterThan(tester.getTopLeft(semana).dy),
    );
    expect(tester.getSize(presupuesto).height, greaterThanOrEqualTo(48));
    // Nada entre las dos.
    expect(
      tester.getTopLeft(presupuesto).dy - tester.getTopLeft(semana).dy,
      tester.getSize(semana).height,
    );
    expect(
      find.byKey(const ValueKey('finanzas-seccion-arranque')),
      findsNothing,
    );
    await tester.tap(presupuesto);
    await avanzar(tester);
    expect(_camino(tester), '/finanzas/presupuesto');
    expect(find.text('Presupuesto: en construcción'), findsOneWidget);
  });

  testWidgets('/finanzas/arranque redirige a Presupuesto › Primera vez', (
    tester,
  ) async {
    await montarFinanzasConTamano(
      tester,
      dispositivo: TipoDispositivo.laptop,
      tamano: const Size(1440, 900),
    );
    await irA(tester, '/finanzas/arranque');
    expect(_ruta(tester), RutasDeHerramientas.primeraVezFinanzas);
    expect(find.text('Presupuesto: en construcción'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('presupuesto-primera-vez')),
      findsOneWidget,
    );
    // Sin la pestaña, no aparece «Primera vez».
    await irA(tester, '/finanzas/presupuesto');
    expect(
      find.byKey(const ValueKey('presupuesto-primera-vez')),
      findsNothing,
    );
  });

  testWidgets('en el teléfono no hay Presupuesto ni arranque: vuelve al '
      'inicio de Finanzas (ruta lista para la etapa 4)', (tester) async {
    await montarFinanzasConTamano(
      tester,
      dispositivo: TipoDispositivo.telefono,
      tamano: const Size(360, 800),
    );
    for (final ruta in [
      '/finanzas/presupuesto',
      '/finanzas/arranque',
      RutasDeHerramientas.asistenteActualFinanzas,
    ]) {
      await irA(tester, ruta);
      expect(_camino(tester), Rutas.finanzas, reason: ruta);
    }
  });

  testWidgets('la tablet de la casa no ve Presupuesto', (tester) async {
    await montarFinanzasConTamano(
      tester,
      dispositivo: TipoDispositivo.tablet,
      tamano: const Size(1000, 700),
    );
    await irA(tester, '/finanzas/presupuesto');
    expect(_camino(tester), isNot('/finanzas/presupuesto'));
    expect(find.text('Presupuesto: en construcción'), findsNothing);
  });

  testWidgets('la cuidadora no ve Presupuesto', (tester) async {
    await montarFinanzasConTamano(
      tester,
      dispositivo: TipoDispositivo.telefono,
      tamano: const Size(360, 800),
      rol: Rol.cuidador,
    );
    await irA(tester, '/finanzas/presupuesto');
    expect(_camino(tester), isNot('/finanzas/presupuesto'));
    expect(find.text('Presupuesto: en construcción'), findsNothing);
  });

  for (final estilo in estilosIncluidos) {
    testWidgets('marcador a 360 dp con letra 2.0 sin desbordes · '
        '${estilo.id}', (tester) async {
      await montarFinanzasConTamano(
        tester,
        dispositivo: TipoDispositivo.laptop,
        tamano: const Size(360, 800),
        escalaDeLetra: 2.0,
      );
      ProviderScope.containerOf(tester.element(find.byType(AppGravity)))
          .read(estiloProvider.notifier)
          .elegir(estilo);
      await avanzar(tester);
      for (final ruta in [
        '/finanzas/presupuesto',
        RutasDeHerramientas.primeraVezFinanzas,
      ]) {
        final r = await recolectar(() => irA(tester, ruta));
        expect(r.desbordes, isEmpty, reason: '${estilo.id} $ruta');
        expect(find.text('Presupuesto: en construcción'), findsOneWidget);
      }
    });
  }
}
