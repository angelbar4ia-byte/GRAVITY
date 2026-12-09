// Tarjeta al límite en pantalla (decisión del dueño, 10/dic/2026;
// docs/specs/fase-8-finanzas-limite-y-totales.md): la hoja de gasto del
// teléfono y el diálogo de movimiento de la laptop bloquean la compra que
// supera lo disponible con el mensaje sin culpa y el botón «Registrar pago»;
// un abono la habilita; el límite solo se cambia en la ficha de la tarjeta.
// Datos de ejemplo inventados (nunca cifras reales).
import 'package:finanzas_dominio/finanzas_dominio.dart'
    show
        CalendarioConfig,
        ClaseDeuda,
        Deuda,
        EstadoDeCuenta,
        Fecha,
        Frecuencia,
        ReglaDiaInhabil,
        TipoCuenta,
        TipoDeuda,
        TipoMovimiento;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/app_gravity.dart';
import 'package:gravity/diseno/diseno.dart' show montosVisiblesProvider;
import 'package:gravity/modulos/finanzas/datos/demostracion.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_memoria.dart';
import 'package:gravity/modulos/finanzas/finanzas.dart' show SeccionFinanzas;
import 'package:gravity/nucleo/contratos/dispositivo.dart';
import 'package:gravity/nucleo/contratos/roles.dart';

import '../../revision_calidad/ayuda_calidad.dart';
import 'ayuda_finanzas.dart';

const _libro = IdsDemostracion.libroDueno;
const _telefono = Size(400, 840);
const _laptop = Size(1440, 900);

const _mensaje =
    'Esta compra supera lo disponible de la tarjeta. '
    'Registra un abono primero.';

/// Una tarjeta del libro del dueño con [limite] (nulo = sin límite) y [saldo].
Future<Deuda> _tarjeta(
  RepositorioFinanzasEnMemoria repo, {
  int? limite = 100000,
  int saldo = 95000,
}) async {
  final base = servicioDe(repo, sesionDe(Rol.dueno));
  final cuenta = await base.crearCuenta(
    libroId: _libro,
    nombre: 'Tarjeta de ejemplo',
    tipo: TipoCuenta.tarjeta,
    saldoInicial: saldo,
    limiteCentavos: limite,
  );
  final deuda = Deuda(
    id: base.nuevoId(),
    libroId: _libro,
    nombre: 'Tarjeta de ejemplo',
    tipo: TipoDeuda.conCosto,
    clase: ClaseDeuda.tarjeta,
    cuentaPasivoId: cuenta.id,
    abono: 50000,
    minimo: 15000,
    frecuencia: Frecuencia.mensual,
    calendario: const CalendarioConfig.mensual([
      25,
    ], regla: ReglaDiaInhabil.sinCambio),
    tasaAnualPuntosBase: 4500,
  );
  await base.guardarDeuda(deuda);
  return deuda;
}

ProviderContainer _contenedor(WidgetTester t) =>
    ProviderScope.containerOf(t.element(find.byType(AppGravity)));

Future<void> _verMontos(WidgetTester t) async {
  _contenedor(t).read(montosVisiblesProvider.notifier).fijar(true);
  await t.pump();
}

Future<void> _teclear(WidgetTester tester, String digitos) async {
  for (final d in digitos.split('')) {
    await tester.tap(
      find.descendant(
        of: find.byWidgetPredicate((w) => '${w.runtimeType}' == 'TecladoMonto'),
        matching: find.text(d),
      ),
    );
  }
  await tester.pump();
}

/// Abre la hoja de gasto del teléfono, elige el libro del dueño y la tarjeta.
Future<void> _abrirHoja(WidgetTester tester, Deuda tarjeta) async {
  await abrirRegistroDelTelefono(tester, 'Gasto');
  final chipLibro = find.byKey(const ValueKey('gasto-libro-$_libro'));
  if (chipLibro.evaluate().isNotEmpty) {
    await tester.tap(chipLibro);
    await tester.pump();
  }
}

Future<void> _elegirCuenta(WidgetTester tester, Deuda tarjeta) async {
  final chip = find.byKey(ValueKey('gasto-cuenta-${tarjeta.cuentaPasivoId}'));
  await tester.ensureVisible(chip);
  await tester.pumpAndSettle();
  await tester.tap(chip);
  await tester.pump();
}

bool _guardaHabilitado(WidgetTester tester) =>
    tester
        .widget<FilledButton>(find.byKey(const ValueKey('gasto-guardar')))
        .onPressed !=
    null;

void main() {
  group('Hoja de gasto del teléfono', () {
    testWidgets('una compra que supera lo disponible se bloquea con el aviso y '
        '«Registrar pago»; un abono la habilita', (tester) async {
      final repo = await montarFinanzasConTamano(
        tester,
        dispositivo: TipoDispositivo.telefono,
        tamano: _telefono,
      );
      final tarjeta = await _tarjeta(repo); // disponible $50.00
      await _verMontos(tester);
      await _abrirHoja(tester, tarjeta);
      await _teclear(tester, '51'); // $51.00, un peso más
      await _elegirCuenta(tester, tarjeta);

      // El mensaje de la decisión, las cifras aparte, sin culpa.
      expect(
        find.byKey(const ValueKey('aviso-limite-tarjeta')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('aviso-limite-texto')))
            .data,
        _mensaje,
      );
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('aviso-limite-cifras')))
            .data,
        r'Disponible: $50.00.',
      );
      // Sin «registrar de todos modos» y sin tocar el límite desde aquí.
      expect(find.textContaining('de todos modos'), findsNothing);
      expect(find.textContaining('límite de crédito'), findsNothing);
      expect(find.text('Registrar pago'), findsOneWidget);
      expect(_guardaHabilitado(tester), isFalse);
      final antes = repo.datos.movimientos.length;

      // «Registrar pago» abre la hoja de pago de esa tarjeta.
      final boton = find.byKey(const ValueKey('limite-registrar-pago'));
      await tester.ensureVisible(boton);
      await tester.pumpAndSettle();
      await tester.tap(boton);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('pago-guardar')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('pago-sug-15000')));
      await tester.pump();
      final banco = repo.cuentaDe(_libro, 'Mi banco');
      await tester.tap(find.byKey(ValueKey('pago-cuenta-${banco.id}')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('pago-guardar')));
      await tester.pumpAndSettle();
      expect(repo.datos.movimientos, hasLength(antes + 1));
      expect(repo.datos.movimientos.last.tipo, TipoMovimiento.pagoDeuda);

      // Con el abono ($150.00 más) ya hay disponible: el aviso se va y se
      // puede guardar.
      expect(find.byKey(const ValueKey('aviso-limite-tarjeta')), findsNothing);
      expect(_guardaHabilitado(tester), isTrue);
      final guardar = find.byKey(const ValueKey('gasto-guardar'));
      await tester.ensureVisible(guardar);
      await tester.pumpAndSettle();
      await tester.tap(guardar);
      await tester.pumpAndSettle();
      final compra = repo.datos.movimientos.last;
      expect(compra.tipo, TipoMovimiento.gasto);
      expect(compra.monto, 5100);
      expect(compra.cuentaOrigenId, tarjeta.cuentaPasivoId);
      expect(tester.takeException(), isNull);
    });

    testWidgets('una compra igual a lo disponible pasa', (tester) async {
      final repo = await montarFinanzasConTamano(
        tester,
        dispositivo: TipoDispositivo.telefono,
        tamano: _telefono,
      );
      final tarjeta = await _tarjeta(repo); // disponible $50.00
      await _verMontos(tester);
      await _abrirHoja(tester, tarjeta);
      await _teclear(tester, '50');
      await _elegirCuenta(tester, tarjeta);
      expect(find.byKey(const ValueKey('aviso-limite-tarjeta')), findsNothing);
      expect(_guardaHabilitado(tester), isTrue);
      final antes = repo.datos.movimientos.length;
      final guardar = find.byKey(const ValueKey('gasto-guardar'));
      await tester.ensureVisible(guardar);
      await tester.pumpAndSettle();
      await tester.tap(guardar);
      await tester.pumpAndSettle();
      expect(repo.datos.movimientos, hasLength(antes + 1));
      expect(repo.datos.movimientos.last.monto, 5000);
    });

    testWidgets('sobregiro: el aviso dice cuánto se rebasó y toda compra '
        'espera', (tester) async {
      final repo = await montarFinanzasConTamano(
        tester,
        dispositivo: TipoDispositivo.telefono,
        tamano: _telefono,
      );
      final tarjeta = await _tarjeta(repo, saldo: 103000); // $30.00 sobre
      await _verMontos(tester);
      await _abrirHoja(tester, tarjeta);
      await _teclear(tester, '1');
      await _elegirCuenta(tester, tarjeta);
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('aviso-limite-cifras')))
            .data,
        r'Disponible: $0.00. Tu tarjeta está $30.00 sobre el límite.',
      );
      expect(find.textContaining('-\$'), findsNothing);
      expect(_guardaHabilitado(tester), isFalse);
    });

    testWidgets('con los montos ocultos, las cifras del aviso se ocultan', (
      tester,
    ) async {
      final repo = await montarFinanzasConTamano(
        tester,
        dispositivo: TipoDispositivo.telefono,
        tamano: _telefono,
      );
      final tarjeta = await _tarjeta(repo);
      await _abrirHoja(tester, tarjeta); // los montos empiezan ocultos
      await _teclear(tester, '99');
      await _elegirCuenta(tester, tarjeta);
      final cifras = tester
          .widget<Text>(find.byKey(const ValueKey('aviso-limite-cifras')))
          .data!;
      expect(cifras, isNot(contains(r'$')));
      expect(cifras, contains('••••'));
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('aviso-limite-texto')))
            .data,
        _mensaje,
      );
    });

    testWidgets('una tarjeta sin límite no se bloquea y la hoja lo dice', (
      tester,
    ) async {
      final repo = await montarFinanzasConTamano(
        tester,
        dispositivo: TipoDispositivo.telefono,
        tamano: _telefono,
      );
      final tarjeta = await _tarjeta(repo, limite: null, saldo: 99999999);
      await _verMontos(tester);
      await _abrirHoja(tester, tarjeta);
      await _teclear(tester, '99');
      await _elegirCuenta(tester, tarjeta);
      expect(find.byKey(const ValueKey('aviso-limite-tarjeta')), findsNothing);
      expect(
        find.byKey(const ValueKey('gasto-tarjeta-sin-limite')),
        findsOneWidget,
      );
      expect(_guardaHabilitado(tester), isTrue);
      // Y no hay forma de definir el límite desde la compra.
      expect(find.textContaining('Definir límite'), findsNothing);
    });
  });

  group('Diálogo de movimiento de la laptop', () {
    testWidgets('el gasto que supera lo disponible no se guarda y ofrece '
        '«Registrar pago»', (tester) async {
      final repo = await montarFinanzasConTamano(
        tester,
        dispositivo: TipoDispositivo.laptop,
        tamano: _laptop,
      );
      final tarjeta = await _tarjeta(repo); // disponible $50.00
      await _verMontos(tester);
      await irA(tester, SeccionFinanzas.tablero.ruta);
      await tester.tap(
        find.byKey(const ValueKey('finanzas-registrar-movimiento')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('movimiento-origen')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tarjeta de ejemplo').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('movimiento-linea-0-monto')),
        '50.01',
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('aviso-limite-tarjeta')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('aviso-limite-texto')))
            .data,
        _mensaje,
      );
      final guardar = tester.widget<FilledButton>(
        find.byKey(const ValueKey('movimiento-guardar'), skipOffstage: false),
      );
      expect(guardar.onPressed, isNull);

      // Exactamente lo disponible pasa.
      await tester.enterText(
        find.byKey(const ValueKey('movimiento-linea-0-monto')),
        '50.00',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('aviso-limite-tarjeta')), findsNothing);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(
                const ValueKey('movimiento-guardar'),
                skipOffstage: false,
              ),
            )
            .onPressed,
        isNotNull,
      );

      // Otra vez de más: «Registrar pago» abre la hoja de pago.
      await tester.enterText(
        find.byKey(const ValueKey('movimiento-linea-0-monto')),
        '60',
      );
      await tester.pumpAndSettle();
      final pagar = find.byKey(const ValueKey('limite-registrar-pago'));
      await tester.ensureVisible(pagar);
      await tester.pumpAndSettle();
      await tester.tap(pagar);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('pago-guardar')), findsOneWidget);
      expect(
        repo.datos.movimientos.where(
          (m) =>
              m.tipo == TipoMovimiento.gasto &&
              m.cuentaOrigenId == tarjeta.cuentaPasivoId,
        ),
        isEmpty,
        reason: 'la compra bloqueada no quedó en el libro',
      );
    });
  });

  group('Ficha de la tarjeta en Deudas (laptop)', () {
    testWidgets('muestra lo disponible; el límite se cambia solo aquí', (
      tester,
    ) async {
      final repo = await montarFinanzasConTamano(
        tester,
        dispositivo: TipoDispositivo.laptop,
        tamano: _laptop,
      );
      final tarjeta = await _tarjeta(repo);
      await _verMontos(tester);
      await irA(tester, SeccionFinanzas.deudas.ruta);
      final disponible = find.byKey(ValueKey('disponible-${tarjeta.id}'));
      await tester.ensureVisible(disponible);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: disponible, matching: find.text(r'$50.00')),
        findsOneWidget,
      );
      final cambiar = find.byKey(ValueKey('limite-editar-${tarjeta.id}'));
      await tester.ensureVisible(cambiar);
      await tester.pumpAndSettle();
      expect(find.text('Cambiar límite'), findsOneWidget);
      await tester.tap(cambiar);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('limite-campo')),
          matching: find.byType(TextFormField),
        ),
        '2000',
      );
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      final cuenta = repo.datos.cuenta(tarjeta.cuentaPasivoId!)!;
      expect(cuenta.limiteCentavos, 200000);
    });

    testWidgets('sin límite: «Definir límite» y el aviso de que no se '
        'revisa', (tester) async {
      final repo = await montarFinanzasConTamano(
        tester,
        dispositivo: TipoDispositivo.laptop,
        tamano: _laptop,
      );
      final tarjeta = await _tarjeta(repo, limite: null);
      await irA(tester, SeccionFinanzas.deudas.ruta);
      final disponible = find.byKey(ValueKey('disponible-${tarjeta.id}'));
      await tester.ensureVisible(disponible);
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(disponible).data,
        contains('Sin límite definido'),
      );
      expect(find.text('Definir límite'), findsOneWidget);
    });

    testWidgets('sobregiro: se ve 0 disponible y «Tu tarjeta está N sobre el '
        'límite»; el estado de cuenta es solo una referencia', (tester) async {
      final repo = await montarFinanzasConTamano(
        tester,
        dispositivo: TipoDispositivo.laptop,
        tamano: _laptop,
      );
      final tarjeta = await _tarjeta(repo, saldo: 103000);
      await repo.agregarEstadoDeCuenta(
        EstadoDeCuenta(
          id: 'estado-de-ejemplo',
          libroId: _libro,
          deudaId: tarjeta.id,
          fechaCorte: Fecha(2026, 10, 15),
          fechaLimitePago: Fecha(2026, 11, 4),
          saldoAlCorte: 103000,
          pagoMinimo: 15000,
          pagoSinIntereses: 90000,
          limiteDisponible: -3000,
          registradoEn: DateTime(2026, 10, 16),
        ),
      );
      await _verMontos(tester);
      await irA(tester, SeccionFinanzas.deudas.ruta);
      final disponible = find.byKey(ValueKey('disponible-${tarjeta.id}'));
      await tester.ensureVisible(disponible);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: disponible, matching: find.text(r'$0.00')),
        findsOneWidget,
      );
      final sobre = find.byKey(ValueKey('sobre-limite-${tarjeta.id}'));
      expect(sobre, findsOneWidget);
      expect(
        find.descendant(of: sobre, matching: find.text(r'$30.00')),
        findsOneWidget,
      );
      expect(find.textContaining('sobre el límite'), findsOneWidget);
      expect(
        find.byKey(ValueKey('referencia-estado-${tarjeta.id}')),
        findsOneWidget,
      );
    });

    testWidgets('teléfono: lo disponible se ve y el límite no se edita', (
      tester,
    ) async {
      final repo = await montarFinanzasConTamano(
        tester,
        dispositivo: TipoDispositivo.telefono,
        tamano: _telefono,
      );
      final tarjeta = await _tarjeta(repo);
      await irA(tester, SeccionFinanzas.deudas.ruta);
      final disponible = find.byKey(ValueKey('disponible-${tarjeta.id}'));
      await tester.scrollUntilVisible(
        disponible,
        200,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('deudas-lista')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(disponible, findsOneWidget);
      expect(find.byKey(ValueKey('limite-editar-${tarjeta.id}')), findsNothing);
    });
  });
}
