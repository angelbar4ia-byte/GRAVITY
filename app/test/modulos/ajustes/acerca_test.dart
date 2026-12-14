/// Ajustes › Acerca de: la sección existe para todos los roles que tienen
/// Ajustes y su botón «Licencias» abre la lista de licencias, accesible, a
/// 360 dp con letra 2.0, en los cuatro estilos, de día y de noche.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/app_gravity.dart';
import 'package:gravity/app/router.dart';
import 'package:gravity/diseno/diseno.dart';
import 'package:gravity/modulos/ajustes/acerca/pantalla_acerca.dart';
import 'package:gravity/modulos/ajustes/secciones_ajustes.dart';
import 'package:gravity/nucleo/contratos/dispositivo.dart';
import 'package:gravity/nucleo/contratos/roles.dart';

import '../../app/ayuda_plataforma.dart';
import '../../diseno/ayuda_pruebas.dart' show recolectarDesbordes;

ProviderContainer _contenedor(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(AppGravity)));

Future<void> _estilizar(
  WidgetTester tester,
  Estilo estilo,
  Brightness brillo,
) async {
  final c = _contenedor(tester);
  c.read(estiloProvider.notifier).elegir(estilo);
  c
      .read(preferenciaClaroOscuroProvider.notifier)
      .cambiarModo(
        brillo == Brightness.dark
            ? ModoClaroOscuro.oscuro
            : ModoClaroOscuro.claro,
      );
  await tester.pump();
  await tester.pump(duracionCambioTema);
  await tester.pump(const Duration(seconds: 1));
}

/// Espera a que la lista de licencias (que se carga de los recursos) aparezca.
Future<void> _esperarLicencias(WidgetTester tester) async {
  for (var i = 0; i < 100; i++) {
    if (find.byType(LicensePage).evaluate().isNotEmpty &&
        find.byType(CircularProgressIndicator).evaluate().isEmpty) {
      break;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  setUpAll(registrarLicenciasFuentes);

  group('la sección Acerca de', () {
    test('la ven todos los roles que tienen Ajustes, en todo dispositivo', () {
      for (final rol in [
        Rol.dueno,
        Rol.coadministrador,
        Rol.familiar,
        Rol.cuidador,
      ]) {
        for (final d in TipoDispositivo.values) {
          expect(
            seccionesVisibles(rol, d),
            contains(SeccionAjustes.acerca),
            reason: '$rol en $d',
          );
        }
      }
      // La cuenta maestra (solo lectura) también puede ver las licencias.
      expect(
        seccionesVisibles(
          Rol.coadministrador,
          TipoDispositivo.laptop,
          esMaestra: true,
        ),
        contains(SeccionAjustes.acerca),
      );
      // Casa no tiene Ajustes.
      expect(seccionesVisibles(Rol.casa, TipoDispositivo.tablet), isEmpty);
      expect(rutaSeccion(SeccionAjustes.acerca), '/ajustes/acerca');
      expect(seccionDeRuta('/ajustes/acerca'), SeccionAjustes.acerca);
    });

    testWidgets('aparece en la lista de Ajustes y lleva a su pantalla', (
      tester,
    ) async {
      await montarApp(
        tester,
        dispositivo: TipoDispositivo.laptop,
        sesion: sesionCon(Rol.dueno),
      );
      _contenedor(tester).read(routerProvider).go('/ajustes');
      await tester.pumpAndSettle();
      final fila = find.text('Acerca de');
      await tester.scrollUntilVisible(fila, 200);
      await tester.tap(fila);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('acerca-licencias')), findsOneWidget);
    });
  });

  for (final estilo in estilosIncluidos) {
    for (final brillo in Brightness.values) {
      testWidgets(
        '${estilo.id} ${brillo.name} · botón Licencias · 360 dp, letra 2.0',
        (tester) async {
          final handle = tester.ensureSemantics();
          tester.platformDispatcher.textScaleFactorTestValue = 2.0;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final desbordes = await recolectarDesbordes(() async {
            await montarApp(
              tester,
              dispositivo: TipoDispositivo.telefono,
              tamano: const Size(360, 800),
              sesion: sesionCon(Rol.dueno),
            );
            await _estilizar(tester, estilo, brillo);
            _contenedor(tester).read(routerProvider).go('/ajustes/acerca');
            await tester.pumpAndSettle();
          });
          expect(desbordes, isEmpty, reason: desbordes.join('\n'));

          final boton = find.byKey(const ValueKey('acerca-licencias'));
          expect(boton, findsOneWidget);
          final tam = tester.getSize(boton);
          expect(tam.height, greaterThanOrEqualTo(48));
          expect(tam.width, greaterThanOrEqualTo(48));
          expect(
            tester.getRect(boton).right,
            lessThanOrEqualTo(360),
            reason: 'cabe en 360 dp',
          );
          // Lector de pantalla: botón con etiqueta propia.
          expect(find.bySemanticsLabel(etiquetaBotonLicencias), findsOneWidget);
          expect(
            tester.getSemantics(find.bySemanticsLabel(etiquetaBotonLicencias)),
            matchesSemantics(
              label: etiquetaBotonLicencias,
              isButton: true,
              hasTapAction: true,
              hasEnabledState: false,
              isEnabled: false,
            ),
          );
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

          // Al tocarlo abre la lista de licencias con las fuentes y PDFium.
          final desbordesLista = await recolectarDesbordes(() async {
            await tester.tap(boton);
            await tester.pump();
            await _esperarLicencias(tester);
          });
          expect(desbordesLista, isEmpty, reason: desbordesLista.join('\n'));
          expect(find.byType(LicensePage), findsOneWidget);
          expect(find.text('GRAVITY'), findsWidgets);
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          expect(tester.takeException(), isNull);
          handle.dispose();
        },
      );
    }
  }
}
