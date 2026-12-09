// Conciliación con el estado de cuenta en pantalla (Fase 8, E1 a E3): la ficha
// de la tarjeta, rectificar el límite disponible, la lista «sin revisar» y la
// vista del teléfono (solo lectura). Datos de ejemplo inventados.
import 'package:finanzas_dominio/finanzas_dominio.dart'
    show
        CalendarioConfig,
        ClaseDeuda,
        Deuda,
        EstadoDeCuenta,
        Fecha,
        Frecuencia,
        ReglaDiaInhabil,
        ResultadoVinculo,
        TipoAvisoConciliacion,
        TipoCuenta,
        TipoDeuda;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/app_gravity.dart';
import 'package:gravity/diseno/diseno.dart' show montosVisiblesProvider;
import 'package:gravity/modulos/finanzas/casos_uso/servicio_finanzas.dart';
import 'package:gravity/modulos/finanzas/datos/demostracion.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_memoria.dart';
import 'package:gravity/modulos/finanzas/finanzas.dart' show SeccionFinanzas;
import 'package:gravity/modulos/finanzas/pantallas/detalle_aviso.dart';
import 'package:gravity/nucleo/avisos/aviso.dart';
import 'package:gravity/nucleo/contratos/dispositivo.dart';
import 'package:gravity/nucleo/contratos/roles.dart';

import '../../revision_calidad/ayuda_calidad.dart';
import 'ayuda_finanzas.dart';

const _libro = IdsDemostracion.libroDueno;

/// Tarjeta con límite $1,000.00, saldo $950.00 y un estado de cuenta del
/// 15/oct/2026 que dice límite disponible $60.00.
Future<Deuda> _tarjeta(
  RepositorioFinanzasEnMemoria repo, {
  bool conPrevio = false,
}) async {
  final base = servicioDe(repo, sesionDe(Rol.dueno));
  final cuenta = await base.crearCuenta(
    libroId: _libro,
    nombre: 'Tarjeta de ejemplo',
    tipo: TipoCuenta.tarjeta,
    saldoInicial: 95000,
    limiteCentavos: 100000,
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
  if (conPrevio) {
    await repo.agregarEstadoDeCuenta(
      EstadoDeCuenta(
        id: 'estado-previo',
        libroId: _libro,
        deudaId: deuda.id,
        fechaCorte: Fecha(2026, 9, 15),
        fechaLimitePago: Fecha(2026, 10, 5),
        saldoAlCorte: 90000,
        pagoMinimo: 15000,
        pagoSinIntereses: 85000,
        registradoEn: DateTime(2026, 9, 16),
      ),
    );
  }
  await repo.agregarEstadoDeCuenta(
    EstadoDeCuenta(
      id: 'estado-de-ejemplo',
      libroId: _libro,
      deudaId: deuda.id,
      fechaCorte: Fecha(2026, 10, 15),
      fechaLimitePago: Fecha(2026, 11, 4),
      saldoAlCorte: 95000,
      pagoMinimo: 15000,
      pagoSinIntereses: 90000,
      limiteDisponible: 6000,
      registradoEn: DateTime(2026, 10, 16),
    ),
  );
  return deuda;
}

Future<void> _verMontos(WidgetTester t) async {
  ProviderScope.containerOf(t.element(find.byType(AppGravity)))
      .read(montosVisiblesProvider.notifier)
      .fijar(true);
  await t.pump();
}

Future<void> _verFicha(
  WidgetTester t,
  Deuda d, {
  required bool telefono,
}) async {
  await irA(t, SeccionFinanzas.deudas.ruta);
  final lista = find.byKey(const ValueKey('deudas-lista'));
  final scrollable = lista.evaluate().isNotEmpty
      ? find.descendant(of: lista, matching: find.byType(Scrollable)).first
      : find.byType(Scrollable).first;
  await t.scrollUntilVisible(
    find.byKey(ValueKey('conciliacion-${d.id}')),
    200,
    scrollable: scrollable,
  );
  await t.pumpAndSettle();
}

void main() {
  group('Laptop', () {
    for (final escala in [1.0, 1.5]) {
      testWidgets(
        'la ficha muestra lo ajustado y rectificar no mueve lo disponible '
        '(letra ${(escala * 100).round()} %)',
        (tester) async {
          final repo = await montarFinanzasConTamano(
            tester,
            dispositivo: TipoDispositivo.laptop,
            tamano: const Size(900, 900),
            escalaDeLetra: escala,
          );
          final d = await _tarjeta(repo);
          await _verMontos(tester);
          await _verFicha(tester, d, telefono: false);

          final aj = find.byKey(ValueKey('lde-aj-${d.id}'));
          expect(aj, findsOneWidget);
          expect(
            find.descendant(of: aj, matching: find.text(r'+$60.00')),
            findsOneWidget,
          );
          final disponible = find.byKey(ValueKey('disponible-${d.id}'));
          expect(
            find.descendant(of: disponible, matching: find.text(r'$50.00')),
            findsOneWidget,
          );

          final rect = find.byKey(ValueKey('rectificar-${d.id}'));
          await tester.ensureVisible(rect);
          await tester.pumpAndSettle();
          await tester.tap(rect);
          await tester.pumpAndSettle();
          expect(find.byKey(const ValueKey('rect-referencia')), findsOneWidget);
          await tester.enterText(
            find.descendant(
              of: find.byKey(const ValueKey('rect-importe')),
              matching: find.byType(TextFormField),
            ),
            '-30.00',
          );
          await tester.pump();
          await tester.tap(find.byKey(const ValueKey('dialogo-guardar')));
          await tester.pumpAndSettle();

          final estados = repo.datos.estadosDeCuenta
              .where((e) => e.deudaId == d.id)
              .toList();
          expect(estados, hasLength(2));
          expect(
            repo.datos.ultimoEstadoDeCuenta(d.id)!.limiteDisponible,
            -3000,
          );
          expect(
            repo.datos.ultimoEstadoDeCuenta(d.id)!.rectificaA,
            'estado-de-ejemplo',
          );
          // Referencia: lo disponible para comprar sigue igual.
          await _verFicha(tester, d, telefono: false);
          expect(
            find.descendant(
              of: find.byKey(ValueKey('disponible-${d.id}')),
              matching: find.text(r'$50.00'),
            ),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('la lista «sin revisar» y «Todo lo demás sí sale»', (
      tester,
    ) async {
      final repo = await montarFinanzasConTamano(
        tester,
        dispositivo: TipoDispositivo.laptop,
        tamano: const Size(900, 900),
        escalaDeLetra: 1.5,
      );
      final d = await _tarjeta(repo, conPrevio: true);
      final base = servicioDe(repo, sesionDe(Rol.dueno));
      final a = await base.registrarGasto(
        libroId: _libro,
        cuentaOrigenId: d.cuentaPasivoId!,
        lineas: [LineaGasto(monto: 1000)],
        fecha: Fecha(2026, 10, 10),
        comercio: 'Tienda uno',
      );
      final b = await base.registrarGasto(
        libroId: _libro,
        cuentaOrigenId: d.cuentaPasivoId!,
        lineas: [LineaGasto(monto: 500)],
        fecha: Fecha(2026, 10, 14),
        comercio: 'Tienda dos',
      );
      await _verMontos(tester);
      await _verFicha(tester, d, telefono: false);
      await tester.tap(find.byKey(ValueKey('conciliar-${d.id}')));
      await tester.pumpAndSettle();

      // Con el periodo ya se ve la lista.
      final idA = a.movimientos.single.id;
      final idB = b.movimientos.single.id;
      final casillaA = find.byKey(ValueKey('nosale-$idA'));
      final casillaB = find.byKey(ValueKey('nosale-$idB'));
      await tester.ensureVisible(casillaB);
      expect(casillaA, findsOneWidget);
      await tester.tap(casillaB);
      await tester.pump();
      final todo = find.byKey(const ValueKey('conc-todo-lo-demas'));
      await tester.ensureVisible(todo);
      await tester.tap(todo);
      await tester.pumpAndSettle();

      final v = repo.datos.vinculosEstadoCuenta;
      expect(
        v.firstWhere((x) => x.movimientoId == idA).resultado,
        ResultadoVinculo.conciliado,
      );
      expect(
        v.firstWhere((x) => x.movimientoId == idB).resultado,
        ResultadoVinculo.enEspera,
      );
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('el primer estado de la tarjeta pide desde cuándo empieza el '
      'periodo y no deja conciliar sin eso', (tester) async {
    final repo = await montarFinanzasConTamano(
      tester,
      dispositivo: TipoDispositivo.laptop,
      tamano: const Size(900, 900),
    );
    final d = await _tarjeta(repo);
    await _verFicha(tester, d, telefono: false);
    await tester.tap(find.byKey(ValueKey('conciliar-${d.id}')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('conc-desde'), skipOffstage: false),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('conc-todo-lo-demas')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  group('Aviso en el teléfono (P-C3)', () {
    for (final t in TipoAvisoConciliacion.values) {
      testWidgets('${t.tipoDeAlerta}: frase fija, sin cifras ni nombres', (
        tester,
      ) async {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: DetalleAvisoFinanzas(
                  aviso: Aviso(
                    id: 'a1',
                    tipo: t.tipoDeAlerta,
                    clave: '${t.prefijoDeClave}:d:2026-10-15:1',
                    estado: EstadoAviso.pendiente,
                    creadoEn: DateTime(2026, 10, 20),
                    objetoId: 'd',
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text(t.frase), findsOneWidget);
        expect(t.frase, isNot(matches(RegExp(r'[0-9\$]'))));
        expect(
          find.byKey(const ValueKey('detalle-aviso-abrir')),
          findsOneWidget,
        );
      });
    }
  });

  group('Teléfono', () {
    testWidgets('solo lectura: ver lo que no sale, sin rectificar ni '
        'conciliar (letra 200 %)', (tester) async {
      final repo = await montarFinanzasConTamano(
        tester,
        dispositivo: TipoDispositivo.telefono,
        tamano: const Size(360, 800),
        escalaDeLetra: 2.0,
      );
      final d = await _tarjeta(repo);
      await _verMontos(tester);
      await _verFicha(tester, d, telefono: true);
      expect(find.byKey(ValueKey('rectificar-${d.id}')), findsNothing);
      expect(find.byKey(ValueKey('conciliar-${d.id}')), findsNothing);
      final ver = find.byKey(ValueKey('ver-conciliacion-${d.id}'));
      await tester.ensureVisible(ver);
      await tester.pumpAndSettle();
      await tester.tap(ver);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('conc-en-espera'), skipOffstage: false),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('conc-todo-lo-demas')), findsNothing);
      expect(
        find.byKey(const ValueKey('conc-agregar-pendiente')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
