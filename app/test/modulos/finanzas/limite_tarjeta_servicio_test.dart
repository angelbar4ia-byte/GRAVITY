// Tarjeta al límite (decisión del dueño, 10/dic/2026;
// docs/specs/fase-8-finanzas-limite-y-totales.md): la compra con tarjeta que
// supera lo disponible NO se registra; un abono la habilita; el límite solo se
// cambia en la ficha. Datos de ejemplo inventados (nunca cifras reales).
import 'dart:io';

import 'package:finanzas_dominio/finanzas_dominio.dart'
    hide Semaforo, formatearCentavos, TipoLibro, puntosBaseEnCien;
import 'package:finanzas_dominio/finanzas_dominio.dart'
    as dom
    show formatearCentavos;
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/finanzas/casos_uso/servicio_fase2.dart';
import 'package:gravity/modulos/finanzas/casos_uso/servicio_finanzas.dart';
import 'package:gravity/modulos/finanzas/datos/demostracion.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_memoria.dart';
import 'package:gravity/nucleo/contratos/roles.dart';

import 'ayuda_finanzas.dart';

void main() {
  const libro = IdsDemostracion.libroDueno;
  final dueno = sesionDe(Rol.dueno);

  late RepositorioFinanzasEnMemoria repo;
  late ServicioFinanzas base;
  late ServicioDeudasAhorro svc;

  setUp(() {
    repo = repositorioDe(dueno);
    base = servicioDe(repo, dueno);
    svc = ServicioDeudasAhorro(base);
  });
  tearDown(() => repo.cerrar());

  /// Una tarjeta con [limite] (nulo = sin límite) y [saldo] ya adeudado.
  Future<Deuda> tarjeta({int? limite = 100000, int saldo = 0}) async {
    final cuenta = await base.crearCuenta(
      libroId: libro,
      nombre: 'Tarjeta de ejemplo',
      tipo: TipoCuenta.tarjeta,
      saldoInicial: saldo,
      limiteCentavos: limite,
    );
    final d = Deuda(
      id: base.nuevoId(),
      libroId: libro,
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
    await base.guardarDeuda(d);
    return d;
  }

  Future<ResultadoRegistro> comprar(Deuda t, int monto) => base.registrarGasto(
    libroId: libro,
    cuentaOrigenId: t.cuentaPasivoId!,
    lineas: [LineaGasto(monto: monto)],
  );

  Future<void> abonar(Deuda t, int monto) async {
    await base.registrarMovimiento(
      tipo: TipoMovimiento.pagoDeuda,
      cuentaOrigenId: repo.cuentaDe(libro, 'Mi banco').id,
      cuentaDestinoId: t.cuentaPasivoId!,
      monto: monto,
    );
  }

  int? disponible(Deuda t) =>
      disponibleDeTarjeta(repo.datos, t.cuentaPasivoId!)?.disponible;

  group('Retiro o transferencia desde una tarjeta (D35, 11/dic/2026)', () {
    // Hoy el libro rechaza una transferencia de pasivo a activo antes de llegar
    // al límite (como `fin_a_validar` en el servidor: 22023). El límite es la
    // segunda capa: se prueba la regla que ambos repositorios llaman
    // (`exigirLimiteDeTarjeta`) con el movimiento ya armado.
    Movimiento retiro(Deuda t, int monto, {String id = 'retiro'}) => Movimiento(
      id: id,
      tipo: TipoMovimiento.transferencia,
      fecha: hoyDePrueba,
      registradoEn: DateTime.utc(2026, 12, 11, 12),
      cuentaOrigenId: t.cuentaPasivoId!,
      cuentaDestinoId: repo.cuentaDe(libro, 'Mi banco').id,
      monto: monto,
      realizadoPor: dueno.persona.id,
    );

    test('lo que excede lo disponible se bloquea; igual cabe', () async {
      final t = await tarjeta(limite: 100000, saldo: 30000);
      expect(
        () => exigirLimiteDeTarjeta(repo.datos, [retiro(t, 70001)]),
        throwsA(
          isA<ErrorLimiteTarjeta>()
              .having((e) => e.exceso.disponible, 'disponible', 70000)
              .having((e) => e.mensaje, 'mensaje', ExcesoDeLimite.texto),
        ),
      );
      exigirLimiteDeTarjeta(repo.datos, [retiro(t, 70000)]);
    });

    test('un abono del mismo lote lo habilita', () async {
      final t = await tarjeta(limite: 100000, saldo: 100000);
      expect(
        () => exigirLimiteDeTarjeta(repo.datos, [retiro(t, 1)]),
        throwsA(isA<ErrorLimiteTarjeta>()),
      );
      final abono = Movimiento(
        id: 'abono',
        tipo: TipoMovimiento.pagoDeuda,
        fecha: hoyDePrueba,
        registradoEn: DateTime.utc(2026, 12, 11, 12),
        cuentaOrigenId: repo.cuentaDe(libro, 'Mi banco').id,
        cuentaDestinoId: t.cuentaPasivoId!,
        monto: 5000,
        realizadoPor: dueno.persona.id,
      );
      exigirLimiteDeTarjeta(repo.datos, [abono, retiro(t, 5000)]);
      expect(
        () => exigirLimiteDeTarjeta(repo.datos, [abono, retiro(t, 5001)]),
        throwsA(isA<ErrorLimiteTarjeta>()),
      );
    });

    test('el mensaje es el mismo que el hint de FN001 en el servidor', () {
      // Coordinado con la migración 20261177 (retiros y transferencias) y con
      // 20261159 (gastos): una sola frase, sin cifras.
      final dirs = [
        Directory('../supabase/migrations'),
        Directory('supabase/migrations'),
      ];
      final dir = dirs.firstWhere((d) => d.existsSync());
      final sql = [
        for (final f in dir.listSync().whereType<File>())
          if (f.path.contains('20261159') || f.path.contains('20261177'))
            f.readAsStringSync(),
      ];
      expect(sql, isNotEmpty);
      for (final t in sql) {
        expect(t, contains(ExcesoDeLimite.texto));
        expect(t, contains('FN001'));
      }
    });
  });

  group('Compra contra lo disponible', () {
    test('A1 el disponible sale exacto en centavos (límite − saldo)', () async {
      final t = await tarjeta(limite: 100000, saldo: 30050);
      expect(disponible(t), 69950);
    });

    test(
      'A2 una compra igual al disponible pasa; un centavo más, no',
      () async {
        final t = await tarjeta(limite: 100000, saldo: 30000);
        final antes = repo.datos.movimientos.length;

        await expectLater(
          comprar(t, 70001),
          throwsA(
            isA<ErrorLimiteTarjeta>()
                .having((e) => e.exceso.disponible, 'disponible', 70000)
                .having((e) => e.exceso.solicitado, 'solicitado', 70001),
          ),
        );
        // Bloqueada sin excepciones: no quedó nada en el libro.
        expect(repo.datos.movimientos, hasLength(antes));

        await comprar(t, 70000);
        expect(repo.datos.movimientos, hasLength(antes + 1));
        expect(disponible(t), 0);
      },
    );

    test(
      'A3 el mensaje es el de la decisión y las cifras van aparte',
      () async {
        final t = await tarjeta(limite: 100000, saldo: 99000);
        try {
          await comprar(t, 5000);
          fail('Debió bloquearse');
        } on ErrorLimiteTarjeta catch (e) {
          expect(
            e.mensaje,
            'Esta compra supera lo disponible de la tarjeta. '
            'Registra un abono primero.',
          );
          expect(e.exceso.cifras((c) => r'$' + dom.formatearCentavos(c)), [
            r'Disponible: $10.00.',
          ]);
        }
      },
    );

    test('A3b sobregiro: la tarjeta pasó el límite por un cargo del banco; '
        'toda compra espera a los abonos', () async {
      final t = await tarjeta(limite: 100000, saldo: 99000);
      // El banco cobró $30.00 de intereses: no es compra, se registra.
      await base.registrarMovimiento(
        tipo: TipoMovimiento.gasto,
        cuentaOrigenId: t.cuentaPasivoId!,
        cuentaDestinoId: repo.datos.cuentas
            .firstWhere((c) => c.tipo == TipoCuenta.gastoFinanciero)
            .id,
        monto: 3000,
      );
      final disp = disponibleDeTarjeta(repo.datos, t.cuentaPasivoId!)!;
      expect(disp.disponible, 0);
      expect(disp.sobreLimite, 2000);
      try {
        await comprar(t, 1);
        fail('Debió bloquearse');
      } on ErrorLimiteTarjeta catch (e) {
        expect(e.exceso.sobreLimite, 2000);
        expect(e.exceso.cifras((c) => r'$' + dom.formatearCentavos(c)), [
          r'Disponible: $0.00.',
          r'Tu tarjeta está $20.00 sobre el límite.',
        ]);
      }
      // Un abono de $20.00 apenas la lleva al límite: sigue sin disponible.
      await abonar(t, 2000);
      await expectLater(comprar(t, 1), throwsA(isA<ErrorLimiteTarjeta>()));
      // Otro de $5.00 y entonces sí: pasa $5.00, no un centavo más.
      await abonar(t, 500);
      await expectLater(comprar(t, 501), throwsA(isA<ErrorLimiteTarjeta>()));
      await comprar(t, 500);
    });

    test('A3c reintentar el mismo movimiento (misma id) no se rechaza aunque '
        'ya no quede disponible', () async {
      final t = await tarjeta(limite: 100000, saldo: 30000);
      final r = await comprar(t, 70000);
      expect(disponible(t), 0);
      // La misma compra otra vez (un reintento de la cola o un doble envío):
      // ya está en el libro, es idempotente y no se reevalúa contra sí misma.
      final resultado = await repo.agregarMovimientos(r.movimientos);
      expect(resultado, ResultadoEscritura.guardado);
      expect(
        repo.datos.movimientos.where((m) => m.id == r.movimientos.single.id),
        hasLength(1),
      );
    });

    test(
      'A4 un abono sube lo disponible y entonces sí se puede comprar',
      () async {
        final t = await tarjeta(limite: 100000, saldo: 100000);
        await expectLater(
          comprar(t, 20000),
          throwsA(isA<ErrorLimiteTarjeta>()),
        );
        await abonar(t, 25000);
        expect(disponible(t), 25000);
        await comprar(t, 20000);
        expect(disponible(t), 5000);
      },
    );

    test('A5 la tarjeta sin límite no se bloquea', () async {
      final t = await tarjeta(limite: null);
      await comprar(t, 99999999);
      final d = disponibleDeTarjeta(repo.datos, t.cuentaPasivoId!)!;
      expect(d.sinLimite, isTrue);
      expect(d.disponible, isNull);
    });

    test('A6 el ticket con varias líneas suma y es todo o nada', () async {
      final t = await tarjeta(limite: 100000, saldo: 50000);
      final antes = repo.datos.movimientos.length;
      await expectLater(
        base.registrarGasto(
          libroId: libro,
          cuentaOrigenId: t.cuentaPasivoId!,
          lineas: [LineaGasto(monto: 30000), LineaGasto(monto: 20001)],
        ),
        throwsA(isA<ErrorLimiteTarjeta>()),
      );
      expect(repo.datos.movimientos, hasLength(antes));
      await base.registrarGasto(
        libroId: libro,
        cuentaOrigenId: t.cuentaPasivoId!,
        lineas: [LineaGasto(monto: 30000), LineaGasto(monto: 20000)],
      );
      expect(repo.datos.movimientos, hasLength(antes + 2));
    });

    test(
      'A7 un cargo del banco (intereses) no es compra y no se bloquea',
      () async {
        final t = await tarjeta(limite: 100000, saldo: 100000);
        final intereses = repo.datos.cuentas.firstWhere(
          (c) => c.tipo == TipoCuenta.gastoFinanciero,
        );
        // Ya no hay disponible, pero el banco cobra intereses igual.
        await base.registrarMovimiento(
          tipo: TipoMovimiento.gasto,
          cuentaOrigenId: t.cuentaPasivoId!,
          cuentaDestinoId: intereses.id,
          monto: 4500,
          nota: 'Intereses del mes',
        );
        expect(
          disponibleDeTarjeta(repo.datos, t.cuentaPasivoId!)!.disponibleExacto,
          -4500,
        );
        expect(disponible(t), 0);
      },
    );

    test('A8 deshacer una compra devuelve lo disponible (anulación)', () async {
      final t = await tarjeta(limite: 100000, saldo: 0);
      final r = await comprar(t, 40000);
      expect(disponible(t), 60000);
      await base.deshacer(r);
      expect(disponible(t), 100000);
    });
  });

  group('Límite y compras a meses (MSI)', () {
    test('A9 una compra a meses nueva ocupa límite y debe caber', () async {
      final t = await tarjeta(limite: 100000, saldo: 0);
      await expectLater(
        svc.crearMsi(
          libroId: libro,
          comercio: 'Tienda de ejemplo',
          total: 120000,
          meses: 12,
          fechaCompra: hoyDePrueba,
          diaPago: 10,
          tarjetaDeudaId: t.id,
        ),
        throwsA(isA<ErrorLimiteTarjeta>()),
      );
      expect(repo.datos.msi, isEmpty);

      await svc.crearMsi(
        libroId: libro,
        comercio: 'Tienda de ejemplo',
        total: 60000,
        meses: 6,
        fechaCompra: hoyDePrueba,
        diaPago: 10,
        tarjetaDeudaId: t.id,
      );
      // Lo pendiente del MSI ya no está disponible para otras compras.
      expect(disponible(t), 40000);
      await expectLater(comprar(t, 40001), throwsA(isA<ErrorLimiteTarjeta>()));
      await comprar(t, 40000);
    });

    test(
      'A10 un MSI en curso (con mensualidades pagadas) no se revisa',
      () async {
        final t = await tarjeta(limite: 10000, saldo: 0);
        await svc.crearMsi(
          libroId: libro,
          comercio: 'Compra anterior',
          total: 600000,
          meses: 12,
          fechaCompra: hoyDePrueba,
          diaPago: 10,
          tarjetaDeudaId: t.id,
          pagadas: 3,
        );
        expect(repo.datos.msi, hasLength(1));
      },
    );
  });

  group('El límite solo se edita en la ficha', () {
    test('A11 cambiarLimite vale de ahí en adelante', () async {
      final t = await tarjeta(limite: 100000, saldo: 100000);
      await expectLater(comprar(t, 1000), throwsA(isA<ErrorLimiteTarjeta>()));
      await svc.cambiarLimite(t.id, 150000);
      expect(disponible(t), 50000);
      await comprar(t, 1000);
    });

    test('A12 quien no administra el libro no cambia el límite', () async {
      final t = await tarjeta();
      final pareja = sesionDe(Rol.coadministrador);
      final repoPareja = repositorioDe(pareja);
      addTearDown(repoPareja.cerrar);
      final otro = ServicioDeudasAhorro(servicioDe(repoPareja, pareja));
      await expectLater(
        otro.cambiarLimite(t.id, 1),
        throwsA(isA<ErrorFinanzas>()),
      );
    });

    test(
      'A13 el límite debe ser mayor que cero y solo vale en tarjetas',
      () async {
        final t = await tarjeta();
        await expectLater(
          svc.cambiarLimite(t.id, 0),
          throwsA(isA<ErrorFinanzas>()),
        );
        final banco = Deuda(
          id: base.nuevoId(),
          libroId: libro,
          nombre: 'Préstamo de ejemplo',
          tipo: TipoDeuda.familiar,
          cuentaPasivoId: (await base.crearCuenta(
            libroId: libro,
            nombre: 'Préstamo de ejemplo',
            tipo: TipoCuenta.prestamo,
          )).id,
          abono: 1000,
          frecuencia: Frecuencia.mensual,
          calendario: const CalendarioConfig.mensual([
            25,
          ], regla: ReglaDiaInhabil.sinCambio),
        );
        await base.guardarDeuda(banco);
        await expectLater(
          svc.cambiarLimite(banco.id, 5000),
          throwsA(isA<ErrorFinanzas>()),
        );
      },
    );

    test(
      'A14 el resumen de la deuda trae lo disponible de la tarjeta',
      () async {
        final t = await tarjeta(limite: 100000, saldo: 25000);
        final r = svc.deudas(libro).firstWhere((x) => x.deuda.id == t.id);
        expect(r.tarjeta, isNotNull);
        expect(r.tarjeta!.disponible, 75000);
        final prestamo = svc
            .deudas(libro)
            .where((x) => x.deuda.id != t.id && x.tarjeta != null);
        expect(prestamo, isEmpty);
      },
    );
  });

  group('Compra en un libro compartido', () {
    test(
      'A15 la tarjeta de la casa sin límite (demostración) no se bloquea',
      () async {
        final casa = repo.datos
            .cuentasDe(IdsDemostracion.libroCasa)
            .firstWhere((c) => c.tipo == TipoCuenta.tarjeta);
        expect(disponibleDeTarjeta(repo.datos, casa.id)!.sinLimite, isTrue);
        await base.registrarGasto(
          libroId: IdsDemostracion.libroCasa,
          cuentaOrigenId: casa.id,
          lineas: [LineaGasto(monto: 1000000)],
        );
      },
    );

    test('A16 con límite definido, la compra que no cabe se bloquea', () async {
      final casa = repo.datos
          .cuentasDe(IdsDemostracion.libroCasa)
          .firstWhere((c) => c.tipo == TipoCuenta.tarjeta);
      // La tarjeta de la demostración ya debe algo: el límite se pone sobre eso.
      final usado = disponibleDeTarjeta(repo.datos, casa.id)!.usado;
      await repo.guardarCuentas([casa.copiar(limiteCentavos: usado + 50000)]);
      final libre = disponibleDeTarjeta(repo.datos, casa.id)!.disponibleExacto!;
      expect(libre, 50000);
      await expectLater(
        base.registrarGasto(
          libroId: IdsDemostracion.libroCasa,
          cuentaOrigenId: casa.id,
          lineas: [LineaGasto(monto: libre + 1)],
        ),
        throwsA(isA<ErrorLimiteTarjeta>()),
      );
      await base.registrarGasto(
        libroId: IdsDemostracion.libroCasa,
        cuentaOrigenId: casa.id,
        lineas: [LineaGasto(monto: libre)],
      );
    });
  });

  group('Lo importado no se bloquea', () {
    test('A17 la ficha importa MSI sin revisar el límite (historia)', () async {
      final t = await tarjeta(limite: 1000, saldo: 0);
      await svc.crearMsi(
        libroId: libro,
        comercio: 'Historia importada',
        total: 900000,
        meses: 12,
        fechaCompra: hoyDePrueba,
        diaPago: 10,
        tarjetaDeudaId: t.id,
        revisarLimite: false,
      );
      expect(repo.datos.msi, hasLength(1));
    });
  });
}
