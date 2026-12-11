// V2: letra 2.0 a 360 dp, cuatro estilos de día y de noche, objetivos de
// 48 dp, semántica y movimiento reducido. Sin desbordes (secciones 3.7 y 9).
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/app_gravity.dart';
import 'package:gravity/diseno/diseno.dart';
import 'package:gravity/modulos/finanzas/estado/proveedores.dart';
import 'package:gravity/modulos/finanzas/voz/estado/proveedores_voz.dart';
import 'package:gravity/modulos/finanzas/voz/reconocedor/reconocedor_falso.dart';
import 'package:gravity/modulos/finanzas/voz/reconocedor/reconocedor_voz.dart';
import 'package:gravity/nucleo/contratos/dispositivo.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/sesion/servicio_sesion_demostracion.dart';

import '../../../app/ayuda_plataforma.dart';
import '../../../revision_calidad/ayuda_calidad.dart';
import '../ayuda_finanzas.dart';

Future<ProviderContainer> _montar(
  WidgetTester tester,
  ReconocedorFalso f,
  double escala,
) async {
  final s = sesionDe(Rol.dueno);
  final repo = repositorioDe(s);
  addTearDown(repo.cerrar);
  tester.platformDispatcher.textScaleFactorTestValue = escala;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await montarApp(
    tester,
    dispositivo: TipoDispositivo.telefono,
    sesion: ServicioSesionDemostracion(inicial: s),
    extras: [
      repositorioFinanzasProvider.overrideWithValue(repo),
      reconocedorVozProvider.overrideWith((ref) => f),
    ],
  );
  tester.view.physicalSize = const Size(360, 800);
  await tester.pump();
  final c = ProviderScope.containerOf(tester.element(find.byType(AppGravity)));
  c.read(montosVisiblesProvider.notifier).fijar(true);
  return c;
}

Future<void> _frase(WidgetTester tester, String frase) async {
  final campo = find.byKey(const ValueKey('voz-campo-escribir'));
  if (campo.evaluate().isEmpty) {
    await tester.tap(find.byKey(const ValueKey('voz-alternar-escribir')));
    await avanzar(tester);
  }
  await tester.enterText(campo, frase);
  await tester.tap(find.byKey(const ValueKey('voz-enviar')));
  await avanzar(tester);
}

void main() {
  for (final estilo in [
    estiloFuturista,
    estiloGlass,
    estiloBento,
    estiloSport,
  ]) {
    for (final brillo in Brightness.values) {
      testWidgets('${estilo.id} ${brillo.name} · letra 2.0 a 360 dp: sin '
          'desbordes en tarjetas, pregunta y avisos', (tester) async {
        final f = ReconocedorFalso(
          puertaInicial: const ResultadoPuerta(PuertaVoz.noDisponibleAqui),
        );
        final c = await _montar(tester, f, 2.0);
        c.read(estiloProvider.notifier).elegir(estilo);
        c
            .read(preferenciaClaroOscuroProvider.notifier)
            .cambiarModo(
              brillo == Brightness.dark
                  ? ModoClaroOscuro.oscuro
                  : ModoClaroOscuro.claro,
            );
        await avanzar(tester);
        final r = await recolectar(() async {
          await abrirRegistroDelTelefono(tester, 'Registrar por voz');
          await avanzar(tester);
          await _frase(
            tester,
            'cien de gasolina y cincuenta de tacos con mi efectivo',
          );
          await _frase(tester, 'doscientos mil de gasolina');
          await _frase(tester, 'cien');
        });
        expect(r.desbordes, isEmpty);
        expect(
          find.byKey(const ValueKey('voz-guardar-todo')),
          findsOneWidget,
          reason: 'hay tarjetas que revisar',
        );
      });
    }
  }

  testWidgets('sin modelo y sin permiso con letra 2.0: sin desbordes', (
    tester,
  ) async {
    for (final p in [
      const ResultadoPuerta(PuertaVoz.sinModeloLocal, MotivoSinModelo.androidViejo),
      const ResultadoPuerta(PuertaVoz.sinPermiso),
      const ResultadoPuerta(PuertaVoz.apagadoPorPrueba),
    ]) {
      final c = await _montar(tester, ReconocedorFalso(puertaInicial: p), 2.0);
      expect(c, isNotNull);
      final r = await recolectar(() async {
        await abrirRegistroDelTelefono(tester, 'Registrar por voz');
        await avanzar(tester);
      });
      expect(r.desbordes, isEmpty, reason: '${p.puerta}');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('objetivos táctiles de al menos 48 dp y micrófono de 72 dp', (
    tester,
  ) async {
    final f = ReconocedorFalso();
    await _montar(tester, f, 1.0);
    await abrirRegistroDelTelefono(tester, 'Registrar por voz');
    await avanzar(tester);
    final mic = tester.getSize(find.byKey(const ValueKey('voz-microfono')));
    expect(mic.width, greaterThanOrEqualTo(72));
    expect(mic.height, greaterThanOrEqualTo(72));
    await tester.tap(find.byKey(const ValueKey('voz-alternar-escribir')));
    await avanzar(tester);
    await _frase(tester, 'cien de gasolina con mi efectivo');
    for (final clave in ['voz-guardar-todo', 'voz-enviar']) {
      final t = tester.getSize(find.byKey(ValueKey(clave)));
      expect(t.height, greaterThanOrEqualTo(48), reason: clave);
      expect(t.width, greaterThanOrEqualTo(48), reason: clave);
    }
    final campos = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('campo-'),
    );
    expect(campos, findsWidgets);
    for (final e in campos.evaluate()) {
      final s = tester.getSize(find.byWidget(e.widget));
      expect(s.height, greaterThanOrEqualTo(48), reason: '${e.widget.key}');
    }
  });

  testWidgets('la tarjeta lee el movimiento completo para el lector de '
      'pantalla', (tester) async {
    final h = tester.ensureSemantics();
    final f = ReconocedorFalso(
      puertaInicial: const ResultadoPuerta(PuertaVoz.noDisponibleAqui),
    );
    await _montar(tester, f, 1.0);
    await abrirRegistroDelTelefono(tester, 'Registrar por voz');
    await avanzar(tester);
    await _frase(tester, 'cien de gasolina con mi efectivo');
    final etiquetas = <String>[];
    void recorrer(SemanticsNode n) {
      etiquetas.add(n.label);
      n.visitChildren((x) {
        recorrer(x);
        return true;
      });
    }

    recorrer(tester.getSemantics(find.byType(Scaffold).first));
    expect(
      etiquetas.any((e) => e.contains('Cien pesos') && e.contains('Gasto')),
      isTrue,
      reason: etiquetas.where((e) => e.isNotEmpty).join(' | '),
    );
    h.dispose();
  });
}
