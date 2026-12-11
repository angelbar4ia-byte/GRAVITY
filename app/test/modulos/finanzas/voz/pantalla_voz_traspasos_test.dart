// Registro por voz de traspasos (fase 8 voz total, 7): depósito, retiro,
// transferencia, pago de tarjeta y propuesta a otra persona. Reconocedor
// falso; nada de esto prueba el micrófono real.
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/app_gravity.dart';
import 'package:gravity/diseno/diseno.dart' as dis;
import 'package:gravity/modulos/finanzas/datos/repositorio_memoria.dart';
import 'package:gravity/modulos/finanzas/estado/proveedores.dart';
import 'package:gravity/modulos/finanzas/voz/estado/proveedores_voz.dart';
import 'package:gravity/modulos/finanzas/voz/estado/sesion_voz.dart';
import 'package:gravity/modulos/finanzas/voz/reconocedor/reconocedor_falso.dart';
import 'package:gravity/modulos/finanzas/voz/reconocedor/reconocedor_voz.dart';
import 'package:gravity/nucleo/conectividad/conectividad.dart'
    show FuenteConectividadFalsa, fuenteConectividadProvider, hayRedProvider;
import 'package:gravity/nucleo/contratos/dispositivo.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/sesion/servicio_sesion_demostracion.dart';

import '../../../app/ayuda_plataforma.dart';
import '../../../revision_calidad/ayuda_calidad.dart';
import '../ayuda_finanzas.dart';

ProviderContainer _c(WidgetTester t) =>
    ProviderScope.containerOf(t.element(find.byType(AppGravity)));

Future<RepositorioFinanzasEnMemoria> _montar(
  WidgetTester tester, {
  Rol rol = Rol.dueno,
  bool montosVisibles = true,
  FuenteConectividadFalsa? fuente,
}) async {
  final s = sesionDe(rol);
  final r = repositorioDe(s);
  addTearDown(r.cerrar);
  await montarApp(
    tester,
    dispositivo: TipoDispositivo.telefono,
    sesion: ServicioSesionDemostracion(inicial: s),
    extras: [
      repositorioFinanzasProvider.overrideWithValue(r),
      if (fuente != null) fuenteConectividadProvider.overrideWithValue(fuente),
      reconocedorVozProvider.overrideWith(
        (ref) => ReconocedorFalso(
          puertaInicial: const ResultadoPuerta(PuertaVoz.noDisponibleAqui),
        ),
      ),
    ],
  );
  tester.view.physicalSize = const Size(411, 850);
  _c(tester).read(dis.montosVisiblesProvider.notifier).fijar(montosVisibles);
  await tester.pump();
  await abrirRegistroDelTelefono(tester, 'Registrar por voz');
  await tester.pump(const Duration(milliseconds: 600));
  return r;
}

Future<void> _decir(WidgetTester tester, String frase) async {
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

Future<void> _tocar(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
}

Iterable<Movimiento> _porVoz(RepositorioFinanzasEnMemoria r) =>
    r.datos.movimientos.where((m) => m.via == ViaCaptura.voz);

final _confirmar = find.byWidgetPredicate(
  (w) =>
      w.key is ValueKey &&
      '${(w.key as ValueKey).value}'.startsWith('traspaso-confirmar-'),
);

void main() {
  group('traspasos por voz', () {
    testWidgets('«retiré» arma la tarjeta; solo el toque en Confirmar guarda '
        'con vía voz; decir «confirmar» no lo hace', (tester) async {
      final repo = await _montar(tester);
      await _decir(tester, 'retiré quinientos de mi banco a mi efectivo');
      expect(find.textContaining('Quinientos pesos'), findsWidgets);
      expect(find.text('Retiro'), findsWidgets);
      expect(_porVoz(repo), isEmpty, reason: 'no guarda solo');
      await _decir(tester, 'confirmar');
      await _decir(tester, 'guardar');
      expect(
        _porVoz(repo).where((m) => m.tipo == TipoMovimiento.transferencia),
        isEmpty,
        reason: 'la voz nunca confirma un traspaso (D8)',
      );
      await _tocar(tester, _confirmar.first);
      final t = _porVoz(repo)
          .where((m) => m.tipo == TipoMovimiento.transferencia)
          .toList();
      expect(t, hasLength(1));
      expect(t.first.monto, 50000);
      expect(t.first.via, ViaCaptura.voz);
      expect(find.textContaining('Deshacer'), findsWidgets);
    });

    testWidgets('«depósito» sin sujeto pregunta; «me lo depositaron» pasa a '
        'ingreso extra y no mueve efectivo', (tester) async {
      final repo = await _montar(tester);
      await _decir(tester, 'depósito de mil pesos en mi banco');
      expect(find.textContaining('Lo depositaste tú'), findsWidgets);
      expect(
        tester
            .widget<FilledButton>(_confirmar.first)
            .onPressed,
        isNull,
        reason: 'con la pregunta pendiente no se confirma',
      );
      await _tocar(
        tester,
        find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey &&
              '${(w.key as ValueKey).value}'.endsWith('-$respuestaMeLoDepositaron') &&
              '${(w.key as ValueKey).value}'.startsWith('traspaso-op-'),
        ),
      );
      expect(_confirmar, findsNothing);
      expect(
        _porVoz(repo).where((m) => m.tipo == TipoMovimiento.transferencia),
        isEmpty,
      );
    });

    testWidgets('retirar de una tarjeta de crédito se rechaza con un aviso',
        (tester) async {
      final repo = await _montar(tester);
      await _decir(tester, 'saqué mil pesos de la tarjeta de crédito');
      expect(_confirmar, findsNothing);
      expect(find.textContaining('No se puede sacar efectivo'), findsOneWidget);
      expect(_porVoz(repo), isEmpty);
    });

    testWidgets('«papá» no existe: no hay ruta ni tarjeta', (tester) async {
      final repo = await _montar(tester);
      await _decir(tester, 'le mandé mil pesos a papá');
      expect(_confirmar, findsNothing);
      expect(find.textContaining('Esa transferencia no existe'), findsOneWidget);
      expect(_porVoz(repo), isEmpty);
    });

    testWidgets('aporte a la casa: solo propone, pide la subcuenta y con '
        'señal envía la propuesta sin mover dinero', (tester) async {
      final repo = await _montar(tester);
      await _decir(tester, 'aporté mil pesos a la casa');
      expect(find.text('Proponer una transferencia'), findsWidgets);
      expect(find.textContaining('el dinero no se mueve'), findsWidgets);
      expect(find.textContaining('subcuenta de la casa'), findsWidgets);
      final subs = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey &&
            '${(w.key as ValueKey).value}'.startsWith('traspaso-subcuenta-'),
      );
      expect(subs, findsWidgets);
      await _tocar(tester, subs.first);
      await _tocar(tester, _confirmar.first);
      expect(
        _c(tester).read(sesionVozProvider).items.whereType<ItemPropuestaEnviada>(),
        hasLength(1),
      );
      expect(_porVoz(repo), isEmpty, reason: 'una propuesta no mueve dinero');
    });

    testWidgets('proponer sin señal no envía nada ni se encola',
        (tester) async {
      final fuente = FuenteConectividadFalsa();
      addTearDown(fuente.cerrar);
      await _montar(tester, fuente: fuente);
      await _decir(tester, 'aporté mil pesos a la casa');
      // En la app el proveedor de red ya está vivo desde el arranque.
      _c(tester).listen(hayRedProvider, (_, _) {});
      await tester.pump();
      fuente.poner(false);
      await tester.pump();
      final subs = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey &&
            '${(w.key as ValueKey).value}'.startsWith('traspaso-subcuenta-'),
      );
      await _tocar(tester, subs.first);
      await _tocar(tester, _confirmar.first);
      final e = _c(tester).read(sesionVozProvider);
      expect(e.items.whereType<ItemPropuestaEnviada>(), isEmpty);
      expect(e.error, isNotNull);
      expect(e.conversacion!.traspasos, hasLength(1), reason: 'sigue ahí');
    });

    testWidgets('con los montos ocultos la tarjeta no pinta el monto',
        (tester) async {
      await _montar(tester, montosVisibles: false);
      await _decir(tester, 'retiré quinientos de mi banco a mi efectivo');
      expect(find.textContaining('Quinientos pesos'), findsNothing);
      expect(find.text('Retiro'), findsWidgets);
    });
  });
}
