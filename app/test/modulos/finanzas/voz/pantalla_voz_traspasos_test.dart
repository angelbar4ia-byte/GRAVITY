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
import 'package:gravity/modulos/finanzas/datos/transferencias.dart'
    show
        PropuestaRechazada,
        PropuestaTransferencia,
        RepositorioTransferenciasEnMemoria,
        ResultadoPropuesta;
import 'package:gravity/nucleo/cola/contrato_transferencias.dart'
    show motivoTransferenciaSinPermiso;
import 'package:gravity/modulos/finanzas/estado/proveedores_transferencias.dart'
    show repositorioTransferenciasProvider;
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
  RepositorioTransferenciasEnMemoria? transferencias,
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
      if (transferencias != null)
        repositorioTransferenciasProvider.overrideWithValue(transferencias),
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

/// Responde las dos preguntas de una propuesta a la casa con un toque cada
/// una: de qué cuenta sale (la primera) y la subcuenta.
Future<void> _elegirCuentaYSubcuenta(WidgetTester tester) async {
  final ops = find.byWidgetPredicate(
    (w) =>
        w.key is ValueKey &&
        '${(w.key as ValueKey).value}'.startsWith('traspaso-op-'),
  );
  if (ops.evaluate().isNotEmpty) await _tocar(tester, ops.first);
  final subs = find.byWidgetPredicate(
    (w) =>
        w.key is ValueKey &&
        '${(w.key as ValueKey).value}'.startsWith('traspaso-subcuenta-'),
  );
  await _tocar(tester, subs.first);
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

    testWidgets('aporte a la casa: solo propone, pide la cuenta y la subcuenta '
        'y con señal envía la propuesta sin mover dinero', (tester) async {
      final repo = await _montar(tester);
      await _decir(tester, 'aporté mil pesos a la casa');
      expect(find.text('Proponer una transferencia'), findsWidgets);
      expect(find.textContaining('el dinero no se mueve'), findsWidgets);
      expect(find.textContaining('De qué cuenta sale'), findsWidgets);
      await _elegirCuentaYSubcuenta(tester);
      await _tocar(tester, _confirmar.first);
      expect(
        _c(tester).read(sesionVozProvider).items.whereType<ItemPropuestaEnviada>(),
        hasLength(1),
      );
      expect(_porVoz(repo), isEmpty, reason: 'una propuesta no mueve dinero');
    });

    testWidgets('proponer sin señal se guarda en la cola y dice «Se enviará '
        'cuando haya señal»; al volver la red se envía una sola vez; un doble '
        'toque no la duplica', (tester) async {
      final fuente = FuenteConectividadFalsa();
      addTearDown(fuente.cerrar);
      await _montar(tester, fuente: fuente);
      final transf = _c(tester).read(repositorioTransferenciasProvider)
          as RepositorioTransferenciasEnMemoria;
      await _decir(tester, 'aporté mil pesos a la casa');
      // En la app el proveedor de red ya está vivo desde el arranque.
      _c(tester).listen(hayRedProvider, (_, _) {});
      await tester.pump();
      fuente.poner(false);
      await tester.pump();
      await _elegirCuentaYSubcuenta(tester);
      expect(find.textContaining('Se enviará cuando haya señal'), findsWidgets);
      final confirmar = _confirmar.first;
      await tester.ensureVisible(confirmar);
      // Doble toque: el segundo llega con la tarjeta ya confirmada.
      await tester.tap(confirmar);
      await tester.tap(confirmar, warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      final e = _c(tester).read(sesionVozProvider);
      expect(e.error, isNull);
      expect(e.items.whereType<ItemPropuestaEnCola>(), hasLength(1));
      expect(e.items.whereType<ItemPropuestaEnviada>(), isEmpty);
      expect(e.conversacion!.traspasos, isEmpty, reason: 'la tarjeta se fue');
      expect(find.text('Se enviará cuando haya señal.'), findsOneWidget);
      expect(transf.propuestasEnCola, 1);
      expect(await transf.listar(), isEmpty, reason: 'aún no sale');
      fuente.poner(true);
      await transf.alVolverLaRed();
      await transf.alVolverLaRed();
      expect(await transf.listar(), hasLength(1), reason: 'una sola vez');
    });

    testWidgets('rechazo definitivo del servidor: la tarjeta sale, se avisa y la '
        'frase dictada no aparece en el error, el estado ni el registro',
        (tester) async {
      final transf = _RepoQueRechaza();
      await _montar(tester, transferencias: transf);
      final impresos = <String>[];
      final anterior = debugPrint;
      debugPrint = (String? m, {int? wrapWidth}) => impresos.add(m ?? '');
      try {
        await _decir(tester, 'aporté mil pesos a la casa centinela soriana');
        await _elegirCuentaYSubcuenta(tester);
        await _tocar(tester, _confirmar.first);
      } finally {
        debugPrint = anterior;
      }
      final e = _c(tester).read(sesionVozProvider);
      expect(e.error, isA<PropuestaRechazada>());
      expect((e.error as PropuestaRechazada).mensaje, motivoTransferenciaSinPermiso);
      expect(e.conversacion!.traspasos, isEmpty, reason: 'ya salió de la cola');
      expect(e.items.whereType<ItemPropuestaEnCola>(), isEmpty);
      expect(e.items.whereType<ItemPropuestaEnviada>(), isEmpty);
      expect('$e', isNot(contains('centinela')));
      expect('${e.error}', isNot(contains('centinela')));
      expect(
        '${(e.error as PropuestaRechazada).mensaje} ${transf.vistas}',
        isNot(contains('centinela')),
      );
      expect(impresos.where((l) => l.contains('centinela')), isEmpty);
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

/// Un repositorio cuyo servidor rechaza toda propuesta (42501).
class _RepoQueRechaza extends RepositorioTransferenciasEnMemoria {
  _RepoQueRechaza()
    : super(personaId: 'x', duenoId: 'x', parejaId: 'y');

  final List<String> vistas = [];

  @override
  Future<ResultadoPropuesta> enviarPropuesta(
    PropuestaTransferencia propuesta, {
    bool intentarYa = true,
  }) async {
    vistas.add('${propuesta.id} ${propuesta.cuentaOrigenId}');
    throw const PropuestaRechazada(motivoTransferenciaSinPermiso);
  }
}
