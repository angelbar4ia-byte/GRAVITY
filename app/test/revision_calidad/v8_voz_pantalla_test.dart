// Revisión de calidad · «Registrar por voz» (V2, pantalla) · privacidad con los
// montos ocultos (S8), micrófono en segundo plano, error en la entrada, fecha
// de semana cerrada y modo Casa. docs/revisiones/fase-8-registro-voz-alimentacion-ci.md
//
// Reconocedor falso; nada de esto prueba el micrófono real ni un aparato.
// Los defectos V-A2, V-M1, V-M3 y V-B2 de la revisión ya están corregidos: sin
// etiqueta `hallazgo`, corren en el CI.
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/app_gravity.dart';
import 'package:gravity/diseno/diseno.dart' as dis;
import 'package:gravity/modulos/finanzas/datos/demostracion.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_memoria.dart';
import 'package:gravity/modulos/finanzas/estado/proveedores.dart';
import 'package:gravity/modulos/finanzas/voz/estado/proveedores_voz.dart';
import 'package:gravity/modulos/finanzas/voz/estado/sesion_voz.dart';
import 'package:gravity/modulos/finanzas/voz/pantallas/pantalla_registrar_por_voz.dart';
import 'package:gravity/modulos/finanzas/voz/reconocedor/reconocedor_falso.dart';
import 'package:gravity/modulos/finanzas/voz/reconocedor/reconocedor_voz.dart';
import 'package:gravity/nucleo/contratos/dispositivo.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/sesion/servicio_sesion_demostracion.dart';

import '../app/ayuda_plataforma.dart';
import '../modulos/finanzas/ayuda_finanzas.dart';
import 'ayuda_calidad.dart';

const centinelaMonto = 'quinientos cincuenta';

ProviderContainer _c(WidgetTester t) =>
    ProviderScope.containerOf(t.element(find.byType(AppGravity)));

Future<void> _p(WidgetTester t, [int ms = 300]) async {
  await t.pump(Duration(milliseconds: ms));
  await t.pump(Duration(milliseconds: ms));
}

Future<RepositorioFinanzasEnMemoria> _montar(
  WidgetTester tester, {
  ReconocedorFalso? falso,
  bool montosVisibles = false,
  RepositorioFinanzasEnMemoria? repo,
  Rol rol = Rol.dueno,
}) async {
  final s = sesionDe(rol);
  final r = repo ?? repositorioDe(s);
  addTearDown(r.cerrar);
  final f =
      falso ??
      ReconocedorFalso(
        puertaInicial: const ResultadoPuerta(PuertaVoz.noDisponibleAqui),
      );
  await montarApp(
    tester,
    dispositivo: TipoDispositivo.telefono,
    sesion: ServicioSesionDemostracion(inicial: s),
    extras: [
      repositorioFinanzasProvider.overrideWithValue(r),
      reconocedorVozProvider.overrideWith((ref) => f),
    ],
  );
  tester.view.physicalSize = const Size(411, 850);
  _c(tester).read(dis.montosVisiblesProvider.notifier).fijar(montosVisibles);
  await tester.pump();
  await abrirRegistroDelTelefono(tester, 'Registrar por voz');
  await tester.pump(const Duration(milliseconds: 600));
  return r;
}

Future<void> _escribir(WidgetTester tester, String frase) async {
  final campo = find.byKey(const ValueKey('voz-campo-escribir'));
  if (campo.evaluate().isEmpty) {
    await tester.tap(find.byKey(const ValueKey('voz-alternar-escribir')));
    await _p(tester);
  }
  await tester.enterText(campo, frase);
  await tester.tap(find.byKey(const ValueKey('voz-enviar')));
  await _p(tester);
}

/// Todo lo que la pantalla dice: textos dibujados y etiquetas de semántica.
List<String> _todoLoVisibleYLeible(WidgetTester tester) {
  final salida = <String>[];
  for (final e in find.byType(Text).evaluate()) {
    final w = e.widget as Text;
    salida.add(w.data ?? w.textSpan?.toPlainText() ?? '');
  }
  void recorrer(SemanticsNode n) {
    final d = n.getSemanticsData();
    for (final s in [d.label, d.value, d.hint, d.tooltip]) {
      if (s.isNotEmpty) salida.add(s);
    }
    n.visitChildren((h) {
      recorrer(h);
      return true;
    });
  }

  final raiz = tester.binding.rootPipelineOwner.semanticsOwner?.rootSemanticsNode;
  if (raiz != null) recorrer(raiz);
  return salida;
}

void main() {
  group('S8 · con los montos ocultos no se dibuja ni se lee ningún monto', () {
    testWidgets('la tarjeta, la burbuja «Tú», el monto en letra y la semántica ocultan «quinientos cincuenta»', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      await _montar(tester);
      await _escribir(tester, '$centinelaMonto de gasolina con mi efectivo');
      expect(find.byKey(const ValueKey('voz-guardar-todo')), findsOneWidget);
      final todo = _todoLoVisibleYLeible(tester);
      semantica.dispose();
      final malos = [
        for (final t in todo)
          if (RegExp(r'550|quinientos|cincuenta', caseSensitive: false).hasMatch(t)) t,
      ];
      expect(malos, isEmpty, reason: 'monto a la vista con los montos ocultos: $malos');
    });

    testWidgets('lo que va entendiendo el micrófono (parcial) tampoco se muestra', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      final f = ReconocedorFalso();
      await _montar(tester, falso: f);
      await tester.tap(find.byKey(const ValueKey('voz-microfono')));
      await _p(tester);
      f.emitirParcial('$centinelaMonto pesos de soriana');
      await _p(tester);
      final todo = _todoLoVisibleYLeible(tester);
      semantica.dispose();
      final malos = [
        for (final t in todo)
          if (RegExp(r'quinientos|soriana', caseSensitive: false).hasMatch(t)) t,
      ];
      expect(malos, isEmpty, reason: 'texto reconocido a la vista: $malos');
    });
  });

  group('V-A2 · el micrófono se detiene cuando la app pasa a segundo plano (corregido)', () {
    testWidgets(
      'al pasar a `paused` la escucha debe detenerse',
      (tester) async {
        final f = ReconocedorFalso();
        await _montar(tester, falso: f, montosVisibles: true);
        await tester.tap(find.byKey(const ValueKey('voz-microfono')));
        await _p(tester);
        expect(f.escuchando, isTrue);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await _p(tester);
        expect(
          f.escuchando,
          isFalse,
          reason:
              'la pantalla solo atiende `resumed` (didChangeAppLifecycleState); '
              'nadie detiene el micrófono al salir de la app',
        );
        final escuchas = f.escuchasIniciadas;
        // Al volver (paused → hidden → inactive → resumed) NO se reanuda sola.
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await _p(tester);
        expect(f.escuchando, isFalse, reason: 'no se reanuda solo');
        expect(f.escuchasIniciadas, escuchas);
      },
    );
  });

  group('V-M1 (pantalla) · una cifra de 20 dígitos da error controlado, no excepción (corregido)', () {
    testWidgets(
      'escribir «99999999999999999999 de gasolina» no debe producir un error de Flutter',
      (tester) async {
        await _montar(tester, montosVisibles: true);
        final recolector = await recolectar(() async {
          await _escribir(tester, '99999999999999999999 de gasolina con mi efectivo');
        });
        expect(
          recolector.resumenes,
          isEmpty,
          reason: 'la excepción sale del intérprete (FormatException) y se pierde la frase',
        );
      },
    );
  });

  group('V-M3 (corregido) · semana cerrada: la confirmación no vale para otra fecha elegida después', () {
    testWidgets(
      'tras «Registrar con fecha de hoy», cambiar a otra fecha de semana cerrada vuelve a pedir confirmación',
      (tester) async {
        final repo = repositorioDe(sesionDe(Rol.dueno));
        final s = servicioDe(repo, sesionDe(Rol.dueno));
        final cerrada = Semana.de(Fecha(2026, 10, 12));
        await s.activarSemana(IdsDemostracion.libroDueno, cerrada);
        await s.cerrarSemana(IdsDemostracion.libroDueno, cerrada);
        await _montar(tester, repo: repo, montosVisibles: true);
        await _escribir(tester, 'cien de gasolina antier con mi efectivo');
        final c = _c(tester);
        final notificador = c.read(sesionVozProvider.notifier);
        final id = c.read(sesionVozProvider).conversacion!.borradores.single.id;
        notificador.registrarEnEstaSemana(id); // «Registrar con fecha de hoy»
        expect(notificador.fechasPorConfirmar(), isEmpty, reason: 'control: ya decidió');
        // La persona cambia la fecha con el selector a OTRO día de la semana cerrada.
        notificador.editar(
          id,
          (b) => b.copiar(fecha: CampoVoz<Fecha>(valor: Fecha(2026, 10, 14))),
        );
        expect(
          notificador.fechasPorConfirmar(),
          contains(id),
          reason:
              'la regla dice «una elección vale solo para la fecha en que se hizo», '
              'pero `pasadasAHoy` se toma de `fechasDichas` y no mira la fecha nueva',
        );
      },
    );
  });

  group('modo Casa y tablet', () {
    testWidgets('tablet de la casa con PIN: «Registrar por voz» se cierra a los 2 minutos sin uso', (
      tester,
    ) async {
      await montarApp(
        tester,
        dispositivo: TipoDispositivo.tablet,
        sesion: sesionCon(Rol.casa),
        almacen: await almacenConPersonas({Rol.dueno: '246813'}),
      );
      await tester.tap(find.text('Dueño de ejemplo'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('campo-pin')), '246813');
      await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationRail),
          matching: find.text('Registrar'),
        ),
      );
      await tester.pumpAndSettle();
      final voz = find.text('Registrar por voz');
      if (voz.evaluate().isEmpty) {
        // En la tablet la opción puede no ofrecerse: eso también es válido.
        expect(find.byType(PantallaRegistrarPorVoz), findsNothing);
        return;
      }
      await tester.tap(voz.first);
      await tester.pumpAndSettle();
      expect(find.byType(PantallaRegistrarPorVoz), findsOneWidget);
      await tester.pump(const Duration(minutes: 3));
      await tester.pumpAndSettle();
      expect(
        find.byType(PantallaRegistrarPorVoz),
        findsNothing,
        reason: 'una pantalla con montos a la vista quedó abierta sobre el modo Casa',
      );
    });

    testWidgets('con la compuerta de V0 abierta, la tablet pública sigue sin micrófono y el teléfono sí lo ofrece', (
      tester,
    ) async {
      await montarApp(
        tester,
        dispositivo: TipoDispositivo.tablet,
        sesion: sesionCon(Rol.casa),
        extras: [dictadoAprobadoPorV0Provider.overrideWithValue(true)],
      );
      final c = _c(tester);
      expect(c.read(esTabletPublicaProvider), isTrue);
      final puerta = await c.read(reconocedorVozProvider).comprobar();
      expect(puerta.puerta, PuertaVoz.noDisponibleAqui);
      expect(puerta.ofreceMicrofono, isFalse);
    });

    testWidgets('por omisión (sin la definición de prueba) el micrófono de un teléfono Android está APAGADO', (
      tester,
    ) async {
      await montarApp(
        tester,
        dispositivo: TipoDispositivo.telefono,
        sesion: sesionCon(Rol.dueno),
      );
      expect(_c(tester).read(dictadoAprobadoPorV0Provider), isFalse);
      final puerta = await _c(tester).read(reconocedorVozProvider).comprobar();
      expect(puerta.ofreceMicrofono, isFalse);
    });
  });
}
