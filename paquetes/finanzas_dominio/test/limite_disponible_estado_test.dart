// Límite disponible del estado de cuenta, rectificable a mano (E1; criterios
// CE1, CE2 y CE5 de docs/specs/fase-8-finanzas-conciliacion-estado-cuenta.md).
// Cifras inventadas.
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

import 'ayuda_conciliacion.dart';

void main() {
  group('CE1 · el importe con signo', () {
    test('acepta signo, paréntesis, miles y símbolo de pesos', () {
      expect(importeConSigno('6500'), 650000);
      expect(importeConSigno('6,500.00'), 650000);
      expect(importeConSigno(r'$ 6,050.50'), 605050);
      expect(importeConSigno('-120.00'), -12000);
      expect(importeConSigno('(120.00)'), -12000);
      expect(importeConSigno('-120'), -12000);
      expect(importeConSigno('0.5'), 50);
      expect(importeConSigno('.75'), 75);
      expect(importeConSigno('0'), 0);
      expect(importeConSigno('1,234,567.89'), 123456789);
    });

    test('rechaza texto basura, dos signos y el formato 1.234,56', () {
      for (final malo in [
        '',
        '   ',
        'abc',
        '12abc',
        '--5',
        '-(5)',
        '(-5)',
        '+-5',
        '5-',
        '(5',
        '1.234,56',
        '1234,56',
        '12.345',
        '1,23',
        '12,34,56',
        '1..5',
        '.',
        '-',
        '1e5',
      ]) {
        expect(importeConSigno(malo), isNull, reason: '"$malo"');
      }
    });

    test('mayor que el límite de crédito solo advierte', () {
      expect(limiteDisponibleExcedeElLimite(2000001, 2000000), isTrue);
      expect(limiteDisponibleExcedeElLimite(2000000, 2000000), isFalse);
      expect(limiteDisponibleExcedeElLimite(2500000, null), isFalse);
      expect(limiteDisponibleExcedeElLimite(-12000, 2000000), isFalse);
    });
  });

  group('CE2 · rectificar solo agrega', () {
    final leido = estadoDe(
      'ec-1',
      corte,
      limite: limitePago,
      lde: 650000,
      origen: OrigenLimiteDisponible.pdf,
    );

    test(
      'de 650,000 (PDF) a 605,000 (manual): registro nuevo con rectifica_a',
      () {
        final nuevo = rectificarLimiteDisponible(
          leido,
          limiteDisponible: 605000,
          id: 'ec-2',
          registradoEn: DateTime.utc(2027, 1, 17),
        );
        expect(nuevo.id, 'ec-2');
        expect(nuevo.rectificaA, 'ec-1');
        expect(nuevo.limiteDisponible, 605000);
        expect(nuevo.limiteDisponibleOrigen, OrigenLimiteDisponible.manual);
        // Todo lo demás se copia del vigente.
        expect(nuevo.fechaCorte, leido.fechaCorte);
        expect(nuevo.fechaLimitePago, leido.fechaLimitePago);
        expect(nuevo.saldoAlCorte, leido.saldoAlCorte);
        expect(nuevo.pagoMinimo, leido.pagoMinimo);
        expect(nuevo.pagoSinIntereses, leido.pagoSinIntereses);
        // El anterior no se toca.
        expect(leido.limiteDisponible, 650000);
        expect(leido.limiteDisponibleOrigen, OrigenLimiteDisponible.pdf);
        expect(leido.rectificaA, isNull);
      },
    );

    test('quedan dos registros del corte y el nuevo es el vigente', () {
      final nuevo = rectificarLimiteDisponible(
        leido,
        limiteDisponible: 605000,
        id: 'ec-2',
        registradoEn: DateTime.utc(2027, 1, 17),
      );
      final d = datos(estados: [leido, nuevo]);
      expect(
        d.estadosDeCuenta.where((e) => e.fechaCorte == corte),
        hasLength(2),
      );
      expect(
        estadoVigenteDelCorte(d.estadosDeCuenta, deudaId, corte)!.id,
        'ec-2',
      );
      expect(d.ultimoEstadoDeCuenta(deudaId)!.limiteDisponible, 605000);
      final historial = historialDeLimiteDisponible(
        d.estadosDeCuenta,
        deudaId,
        corte,
      );
      expect(
        [for (final e in historial) e.limiteDisponibleOrigen],
        [OrigenLimiteDisponible.pdf, OrigenLimiteDisponible.manual],
      );
    });

    test('repetir el mismo valor no crea otro registro', () {
      final nuevo = rectificarLimiteDisponible(
        leido,
        limiteDisponible: 605000,
        id: 'ec-2',
        registradoEn: DateTime.utc(2027, 1, 17),
      );
      final otra = rectificarLimiteDisponible(
        nuevo,
        limiteDisponible: 605000,
        id: 'ec-3',
        registradoEn: DateTime.utc(2027, 1, 18),
      );
      expect(identical(otra, nuevo), isTrue);
      expect(otra.id, 'ec-2');
    });

    test('un valor negativo (sobregiro) es legítimo', () {
      final n = rectificarLimiteDisponible(
        leido,
        limiteDisponible: -12000,
        id: 'ec-2',
        registradoEn: DateTime.utc(2027, 1, 17),
      );
      expect(n.limiteDisponible, -12000);
    });

    test('a igual registradoEn gana el id mayor (determinista)', () {
      final a = estadoDe(
        'ec-a',
        corte,
        lde: 1,
        registradoEn: DateTime.utc(2027, 1, 20),
      );
      final b = estadoDe(
        'ec-b',
        corte,
        lde: 2,
        registradoEn: DateTime.utc(2027, 1, 20),
      );
      expect(estadoVigenteDelCorte([a, b], deudaId, corte)!.id, 'ec-b');
      expect(estadoVigenteDelCorte([b, a], deudaId, corte)!.id, 'ec-b');
    });
  });

  group('CE4 · aviso de cuadre (no puerta)', () {
    test(
      'con datos del PDF que no cuadran pide confirmar; con confirmación pasa',
      () {
        final e = estadoDe(
          'ec-1',
          corte,
          lde: 650000,
          origen: OrigenLimiteDisponible.pdf,
          limiteCredito: 2000000,
          uso: 1350000,
        );
        final c = cuadreDeLimiteDisponible(e, 605000)!;
        expect(c.segunElEstado, 650000);
        expect(c.escrito, 605000);
        expect(c.difiere, isTrue);
        expect(
          () => rectificarLimiteDisponible(
            e,
            limiteDisponible: 605000,
            id: 'ec-2',
            registradoEn: DateTime.utc(2027, 1, 17),
          ),
          throwsA(isA<ErrorConciliacion>()),
        );
        final ok = rectificarLimiteDisponible(
          e,
          limiteDisponible: 605000,
          id: 'ec-2',
          registradoEn: DateTime.utc(2027, 1, 17),
          confirmoCuadre: true,
        );
        expect(ok.limiteDisponible, 605000);
      },
    );

    test('si cuadra, o no hay datos del PDF, no pide nada', () {
      final cuadra = estadoDe(
        'ec-1',
        corte,
        lde: 1,
        limiteCredito: 2000000,
        uso: 1395000,
      );
      expect(cuadreDeLimiteDisponible(cuadra, 605000)!.difiere, isFalse);
      expect(
        rectificarLimiteDisponible(
          cuadra,
          limiteDisponible: 605000,
          id: 'x',
          registradoEn: DateTime.utc(2027, 1, 17),
        ).limiteDisponible,
        605000,
      );
      final sinPdf = estadoDe('ec-1', corte, lde: 650000);
      expect(cuadreDeLimiteDisponible(sinPdf, 605000), isNull);
      expect(
        rectificarLimiteDisponible(
          sinPdf,
          limiteDisponible: 605000,
          id: 'x',
          registradoEn: DateTime.utc(2027, 1, 17),
        ).limiteDisponible,
        605000,
      );
    });
  });

  group('CE5 · LDE_aj (referencia)', () {
    List<Movimiento> despues() => [
      compra(40000, Fecha(2027, 1, 16), id: 'c1'),
      compra(25050, Fecha(2027, 1, 18), id: 'c2'),
      pago(100000, Fecha(2027, 1, 17), id: 'p1'),
    ];

    test('650,000 − 40,000 − 25,050 + 100,000 = 684,950', () {
      final d = datos(
        extra: despues(),
        estados: [estadoDe('ec-1', corte, limite: limitePago, lde: 650000)],
      );
      final aj = disponibleAjustadoPorEstado(d, deudaId)!;
      expect(aj.valor, 684950);
      expect(aj.compras, 65050);
      expect(aj.abonos, 100000);
      expect(aj.corte, corte);
      expect(aj.movimientoIds.toSet(), {'c1', 'c2', 'p1'});
    });

    test('con el LDE rectificado a 605,000 → 639,950', () {
      final leido = estadoDe('ec-1', corte, limite: limitePago, lde: 650000);
      final rect = leido.rectificado(
        id: 'ec-2',
        limiteDisponible: 605000,
        registradoEn: DateTime.utc(2027, 1, 17),
      );
      final d = datos(extra: despues(), estados: [leido, rect]);
      expect(disponibleAjustadoPorEstado(d, deudaId)!.valor, 639950);
    });

    test('LDE −12,000 y una compra posterior de 40,000 → −52,000', () {
      final d = datos(
        extra: [compra(40000, Fecha(2027, 1, 16), id: 'c1')],
        estados: [estadoDe('ec-1', corte, limite: limitePago, lde: -12000)],
      );
      final aj = disponibleAjustadoPorEstado(d, deudaId)!;
      expect(aj.valor, -52000);
      expect(aj.sobreElLimite, 52000);
      // D35 sigue mostrando máximo(0, disponible) y no depende de la referencia.
      final disp = disponibleDeTarjeta(d, tarjeta)!;
      expect(disp.disponible, isNotNull);
      expect(disp.limiteDisponibleDelEstado, -12000);
    });

    test('no mueve el disponible de D35 ni un bloqueo', () {
      final sin = datos(extra: despues());
      final con = datos(
        extra: despues(),
        estados: [estadoDe('ec-1', corte, limite: limitePago, lde: 650000)],
      );
      final a = disponibleDeTarjeta(sin, tarjeta)!;
      final b = disponibleDeTarjeta(con, tarjeta)!;
      expect(b.disponibleExacto, a.disponibleExacto);
      expect(
        excesoDeCompra(con, cuentaId: tarjeta, monto: a.disponibleExacto!),
        isNull,
      );
      expect(
        excesoDeCompra(con, cuentaId: tarjeta, monto: a.disponibleExacto! + 1),
        isNotNull,
      );
    });

    test('sin LDE en el último estado no hay referencia', () {
      final d = datos(
        extra: despues(),
        estados: [estadoDe('ec-1', corte, limite: limitePago)],
      );
      expect(disponibleAjustadoPorEstado(d, deudaId), isNull);
    });
  });
}
