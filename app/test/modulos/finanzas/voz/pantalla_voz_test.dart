// V2: pantalla «Registrar por voz» (fase 8, secciones 3, 9 y 10). Todo con el
// reconocedor falso; nada de esto prueba el micrófono real.
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/app_gravity.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_memoria.dart';
import 'package:gravity/modulos/finanzas/estado/proveedores.dart';
import 'package:gravity/modulos/finanzas/voz/estado/proveedores_voz.dart';
import 'package:gravity/modulos/finanzas/voz/estado/sesion_voz.dart';
import 'package:gravity/modulos/finanzas/voz/pantallas/pantalla_registrar_por_voz.dart';
import 'package:gravity/modulos/finanzas/voz/reconocedor/reconocedor_falso.dart';
import 'package:gravity/modulos/finanzas/voz/reconocedor/reconocedor_voz.dart';
import 'package:gravity/diseno/diseno.dart' as dis;
import 'package:gravity/nucleo/contratos/dispositivo.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/sesion/servicio_sesion_demostracion.dart';
import 'package:gravity/nucleo/sesion/sesion.dart';

import '../../../app/ayuda_plataforma.dart';
import '../../../revision_calidad/ayuda_calidad.dart';
import '../ayuda_finanzas.dart';

const centinela = 'centinela quinientos pesos soriana';

ProviderContainer _c(WidgetTester t) =>
    ProviderScope.containerOf(t.element(find.byType(AppGravity)));

Future<RepositorioFinanzasEnMemoria> _montar(
  WidgetTester tester, {
  Sesion? sesion,
  ReconocedorFalso? falso,
  RepositorioFinanzasEnMemoria? repo,
}) async {
  final s = sesion ?? sesionDe(Rol.dueno);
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
  _c(tester).read(dis.montosVisiblesProvider.notifier).fijar(true);
  await tester.pump();
  return r;
}

Future<void> _abrir(WidgetTester tester) async {
  await abrirRegistroDelTelefono(tester, 'Registrar por voz');
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> _escribir(WidgetTester tester, String frase) async {
  final campo = find.byKey(const ValueKey('voz-campo-escribir'));
  if (campo.evaluate().isEmpty) {
    await tester.tap(find.byKey(const ValueKey('voz-alternar-escribir')));
    await tester.pump(const Duration(milliseconds: 300));
  }
  await tester.enterText(campo, frase);
  await tester.tap(find.byKey(const ValueKey('voz-enviar')));
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
}

int _gastosVoz(RepositorioFinanzasEnMemoria r) => r.datos.movimientos
    .where((m) => m.via == ViaCaptura.voz && m.tipo == TipoMovimiento.gasto)
    .length;

void main() {
  group('abrir y escribir una frase', () {
    testWidgets('«Registrar por voz» es la primera opción del (+) y las hojas '
        'manuales siguen', (tester) async {
      await _montar(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Registrar'),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Registrar por voz'), findsOneWidget);
      expect(find.text('Gasto'), findsWidgets);
      final yVoz = tester.getTopLeft(find.text('Registrar por voz')).dy;
      final yGasto = tester.getTopLeft(find.text('Gasto').first).dy;
      expect(yVoz, lessThan(yGasto));
    });

    testWidgets('sin micrófono (Windows o fuera de Android): solo «Escribir '
        'una frase», sin botón de micrófono', (tester) async {
      await _montar(tester);
      await _abrir(tester);
      expect(find.byType(PantallaRegistrarPorVoz), findsOneWidget);
      expect(find.byKey(const ValueKey('voz-microfono')), findsNothing);
      expect(find.byKey(const ValueKey('voz-campo-escribir')), findsOneWidget);
    });

    testWidgets('una frase: tarjeta, monto en letra, un toque guarda con vía '
        'voz y Deshacer anula con contraasiento', (tester) async {
      final repo = await _montar(tester);
      await _abrir(tester);
      final antes = repo.datos.movimientos.length;
      await _escribir(tester, 'cien de gasolina con mi efectivo');
      expect(find.textContaining('Cien pesos'), findsWidgets);
      expect(repo.datos.movimientos.length, antes, reason: 'no guarda solo');
      await tester.tap(find.byKey(const ValueKey('voz-guardar-todo')));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(_gastosVoz(repo), 1);
      final g = repo.datos.movimientos.firstWhere(
        (m) => m.via == ViaCaptura.voz && m.tipo == TipoMovimiento.gasto,
      );
      expect(g.monto, 10000);
      expect(find.textContaining('Deshacer'), findsWidgets);
      await tester.tap(find.textContaining('Deshacer').first);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        repo.datos.movimientos.where((m) => m.anulaA == g.id).length,
        1,
        reason: 'un contraasiento',
      );
    });

    // DECISIÓN DEL DUEÑO (11/dic/2026): decir «guardar», «guarda», «guardar
    // todo» o «listo» NO guarda: lleva el foco al botón y avisa; el guardado
    // exige el toque. (Antes la voz guardaba directo.)
    testWidgets('decir «guardar» (o «listo») no guarda: el foco va al botón y '
        'solo el toque guarda', (tester) async {
      final repo = await _montar(tester);
      await _abrir(tester);
      final antes = repo.datos.movimientos.length;
      await _escribir(tester, 'cien de gasolina con mi efectivo');
      for (final palabra in ['guardar', 'guarda todo', 'listo']) {
        await _escribir(tester, palabra);
        expect(repo.datos.movimientos.length, antes, reason: palabra);
        expect(_gastosVoz(repo), 0, reason: palabra);
      }
      expect(find.textContaining('toca «Guardar todo»'), findsWidgets);
      final boton = tester.widget<FilledButton>(
        find.byKey(const ValueKey('voz-guardar-todo')),
      );
      expect(boton.focusNode?.hasFocus, isTrue, reason: 'el foco va al botón');
      await tester.tap(find.byKey(const ValueKey('voz-guardar-todo')));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(_gastosVoz(repo), 1, reason: 'solo el toque guarda');
    });

    testWidgets('doble toque en Guardar no duplica', (tester) async {
      final repo = await _montar(tester);
      await _abrir(tester);
      await _escribir(tester, 'cien de gasolina con mi efectivo');
      final b = find.byKey(const ValueKey('voz-guardar-todo'));
      await tester.tap(b);
      await tester.tap(b, warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(_gastosVoz(repo), 1);
    });

    testWidgets('varios movimientos en una frase: una tarjeta cada uno y se '
        'guardan juntos', (tester) async {
      final repo = await _montar(tester);
      await _abrir(tester);
      await _escribir(
        tester,
        'cien de gasolina y cincuenta de tacos con mi efectivo',
      );
      expect(find.byKey(const ValueKey('voz-guardar-todo')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('voz-guardar-todo')));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(_gastosVoz(repo), greaterThanOrEqualTo(2));
    });
  });

  group('privacidad: la frase centinela', () {
    testWidgets('no sale del campo de la pantalla: ni registro, ni nota, ni '
        'comercio, ni bitácora', (tester) async {
      final repo = await _montar(tester);
      final impresos = <String>[];
      final anterior = debugPrint;
      debugPrint = (String? m, {int? wrapWidth}) => impresos.add(m ?? '');
      try {
        await _abrir(tester);
        await _escribir(tester, centinela);
      } finally {
        debugPrint = anterior;
      }
      for (final m in repo.datos.movimientos) {
        expect('${m.nota} ${m.comercio}'.contains('centinela'), isFalse);
      }
      expect(impresos.where((l) => l.contains('centinela')), isEmpty);
      final estado = _c(tester).read(sesionVozProvider);
      expect(estado.toString().contains('centinela'), isFalse);
    });
  });
}
