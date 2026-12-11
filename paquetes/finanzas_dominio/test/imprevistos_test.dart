// Imprevistos al 5 % (decisión del dueño, 12/dic/2026: la especificación decía
// 2 %), P7, P8 y P9. Los números con imprevistos se **derivan** de los del
// diseño (5.6 bis) con el 5 %; los del motor sin imprevistos son los del
// diseño.
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

import 'ejemplo_ana_alex.dart';

/// El sobre de Imprevistos al 5 % de \$7,384.62 = \$369.23 (derivado).
const imprevistos = PartidaPlan.variable(
  id: 'imprevistos',
  nombre: 'Imprevistos',
  montoSemanal: 36923,
  arrastre: ModoArrastre.alRemanente,
  esImprevistos: true,
);

PlanSemanal planConImprevistos() =>
    planEjemplo(partidas: [imprevistos, ...partidasEjemplo]);

void main() {
  group('monto inicial: 5 % del ingreso semanal', () {
    test('por omisión son 500 puntos base, no 200', () {
      expect(imprevistosPorOmisionPuntosBase, 500);
    });

    test('5 % de \$7,384.62 = \$369.23 (derivado)', () {
      expect(montoInicialDeImprevistos(738462), 36923);
      expect(planEjemplo().ingreso, 738462, reason: 'regresión del motor');
    });

    test('se puede cambiar el porcentaje y sin ingreso no hay partida', () {
      expect(montoInicialDeImprevistos(738462, puntosBase: 200), 14769);
      expect(montoInicialDeImprevistos(0), 0);
      expect(montoInicialDeImprevistos(-5), 0);
      // Medio centavo: R1 se aleja de cero.
      expect(montoInicialDeImprevistos(10, puntosBase: 500), 1);
    });

    test('a las 8 semanas con datos propone el promedio real, no antes', () {
      expect(promedioRealDeImprevistos(List.filled(7, 10000)), isNull);
      expect(promedioRealDeImprevistos([]), isNull);
      expect(promedioRealDeImprevistos(List.filled(8, 10000)), 10000);
      // Solo cuentan las últimas 8.
      expect(
        promedioRealDeImprevistos([999999, ...List.filled(8, 1000)]),
        1000,
      );
      expect(promedioRealDeImprevistos([1, 0, 0, 0, 0, 0, 0, 0]), 0);
      expect(promedioRealDeImprevistos([1, 1, 0, 0, 0, 0, 0, 0]), 0);
      expect(
        promedioRealDeImprevistos([1, 1, 1, 1, 0, 0, 0, 0]),
        1,
        reason: '0.5 se redondea hacia arriba',
      );
    });
  });

  group('techo y remanente con Imprevistos (derivado, 5 %)', () {
    final plan = planConImprevistos();

    test('presupuesto \$5,841.54: pasa del techo por \$326.15', () {
      expect(plan.presupuesto, 547231 + 36923); // \$5,841.54
      expect(plan.techo, 551539); // el del diseño: \$5,515.39
      expect(plan.dentroDelTecho, isFalse);
      expect(plan.presupuesto - plan.techo, 32615); // \$326.15
    });

    test('remanente planeado \$1,150.77 (15.58 %)', () {
      expect(plan.remanente, 115077);
      expect(plan.tasaRemanentePuntosBase, 1558);
    });

    test('el diseño intacto (regresión del motor)', () {
      final base = planEjemplo();
      expect(base.ingreso, 738462);
      expect(base.presupuesto, 547231);
      expect(base.deudaPlaneada, 39231);
      expect(base.remanente, 152000);
      expect(base.techo, 551539);
    });
  });

  group('P9: lo no gastado vuelve al remanente', () {
    final plan = planConImprevistos();

    test('sin gastar Imprevistos el remanente real es \$1,520.00', () {
      final c = cerrarSemana(
        plan,
        ingresoReal: plan.ingreso,
        gastadoPorPartida: gastoSegunPlan(plan, {'imprevistos': -36923}),
      );
      expect(c.remanenteReal, 152000); // el del diseño
      expect(c.tasaRemanentePuntosBase, 2058); // 20.58 %
      final imp = c.partidas.firstWhere((p) => p.partida.id == 'imprevistos');
      expect(imp.gastado, 0);
      expect(imp.alRemanente, 36923);
      expect(imp.arrastreSiguiente, 0, reason: 'no se arrastra');
    });

    test('con deuda, el remanente se propone como abono extra', () {
      final c = cerrarSemana(
        plan,
        ingresoReal: plan.ingreso,
        gastadoPorPartida: gastoSegunPlan(plan, {'imprevistos': -36923}),
      );
      expect(c.destino.totalAbonoExtra, 152000);
      expect(c.destino.abonosExtra.single.deuda.id, 'tarjeta');
    });

    test('un gasto de otra partida lo absorbe Imprevistos antes de tocar '
        'el remanente planeado ni el abono', () {
      // Alimentación se pasa \$200; Imprevistos queda sin gastar.
      final c = cerrarSemana(
        plan,
        ingresoReal: plan.ingreso,
        gastadoPorPartida: gastoSegunPlan(plan, {
          'alimentacion': 20000,
          'imprevistos': -36923,
        }),
      );
      expect(c.remanenteReal, 132000);
      expect(c.remanenteReal, greaterThan(plan.remanente));
      expect(c.abonoDiferido, 0);
      expect(c.deficit, 0);
    });

    test('si se gasta todo Imprevistos, el remanente real es el planeado', () {
      final c = cerrarSemana(
        plan,
        ingresoReal: plan.ingreso,
        gastadoPorPartida: gastoSegunPlan(plan),
      );
      expect(c.remanenteReal, plan.remanente);
    });
  });

  group('P8: imprevisto grande', () {
    test('4 veces la partida: \$1,476.92 no es grande, \$1,476.93 sí', () {
      expect(multiploDeImprevistoGrande, 4);
      expect(esImprevistoGrande(147692, 36923), isFalse);
      expect(esImprevistoGrande(147693, 36923), isTrue);
      expect(esImprevistoGrande(0, 36923), isFalse);
      expect(esImprevistoGrande(1, 0), isTrue);
      expect(esImprevistoGrande(0, 0), isFalse);
      // Otro múltiplo desde los ajustes.
      expect(esImprevistoGrande(73846, 36923, multiplo: 2), isFalse);
      expect(esImprevistoGrande(73847, 36923, multiplo: 2), isTrue);
    });

    test('sin deuda propone tomarlo del fondo y calcula la reposición', () {
      final e = evaluarImprevisto(
        monto: 147693,
        partidaDeImprevistos: 36923,
        hayDeudaConCosto: false,
        saldoDelFondo: 500000,
      );
      expect(e.propuesta, PropuestaDeImprevisto.tomarDelFondo);
      expect(e.reposicion, 147693);
      expect(
        e.reposicion,
        reposicionTrasRetiro(saldoAntes: 500000, saldoAhora: 500000 - 147693),
      );
    });

    test('si el fondo no alcanza, solo propone lo que hay', () {
      final e = evaluarImprevisto(
        monto: 147693,
        partidaDeImprevistos: 36923,
        hayDeudaConCosto: false,
        saldoDelFondo: 100000,
      );
      expect(e.propuesta, PropuestaDeImprevisto.tomarDelFondo);
      expect(e.reposicion, 100000);
    });

    test('con deuda no hay propuesta de fondo: lo absorbe la cascada', () {
      final e = evaluarImprevisto(
        monto: 147693,
        partidaDeImprevistos: 36923,
        hayDeudaConCosto: true,
        saldoDelFondo: 500000,
      );
      expect(e.propuesta, PropuestaDeImprevisto.absorberPorLaCascada);
      expect(e.reposicion, 0);
    });

    test('uno que no es grande no propone nada', () {
      final e = evaluarImprevisto(
        monto: 147692,
        partidaDeImprevistos: 36923,
        hayDeudaConCosto: false,
        saldoDelFondo: 500000,
      );
      expect(e.propuesta, PropuestaDeImprevisto.ninguna);
      expect(e.reposicion, 0);
    });
  });

  group('P7: gasto no programado que se repite', () {
    final hoy = Fecha(2027, 12, 1);

    GastoRegistrado g(
      String id,
      Fecha f,
      int monto, {
      String cat = 'c1',
      bool programado = false,
    }) => GastoRegistrado(
      movimientoId: id,
      fecha: f,
      categoriaId: cat,
      monto: monto,
      programado: programado,
    );

    test('mismo mes del año siguiente, misma categoría y monto parecido', () {
      final s = sugerirPrevisibles([
        g('a', Fecha(2026, 3, 10), 120000),
        g('b', Fecha(2027, 3, 14), 130000),
      ], hoy: hoy);
      expect(s, hasLength(1));
      expect(s.single.categoriaId, 'c1');
      expect(s.single.mes, 3);
      expect(s.single.montoSugerido, 130000);
      expect(s.single.ultimaFecha, Fecha(2027, 3, 14));
      expect(s.single.movimientoIds, ['a', 'b']);
    });

    test('sin repetición no sugiere', () {
      expect(
        sugerirPrevisibles([g('a', Fecha(2026, 3, 10), 120000)], hoy: hoy),
        isEmpty,
      );
      // Mismo año, otro mes, otro año distinto, otra categoría.
      expect(
        sugerirPrevisibles([
          g('a', Fecha(2026, 3, 10), 120000),
          g('b', Fecha(2026, 4, 10), 120000),
          g('c', Fecha(2027, 5, 10), 120000),
          g('d', Fecha(2027, 3, 10), 120000, cat: 'c2'),
          g('e', Fecha(2028, 3, 10), 120000),
        ], hoy: Fecha(2028, 12, 1)),
        isEmpty,
      );
    });

    test('con un compromiso o sobre ya ligado no sugiere', () {
      expect(
        sugerirPrevisibles([
          g('a', Fecha(2026, 3, 10), 120000, programado: true),
          g('b', Fecha(2027, 3, 14), 130000),
        ], hoy: hoy),
        isEmpty,
      );
      expect(
        sugerirPrevisibles([
          g('a', Fecha(2026, 3, 10), 120000),
          g('b', Fecha(2027, 3, 14), 130000, programado: true),
        ], hoy: hoy),
        isEmpty,
      );
    });

    test('±20 % inclusive, contra el monto anterior', () {
      bool sugiere(int a, int b) => sugerirPrevisibles([
        g('a', Fecha(2026, 3, 10), a),
        g('b', Fecha(2027, 3, 10), b),
      ], hoy: hoy).isNotEmpty;
      expect(sugiere(100000, 120000), isTrue);
      expect(sugiere(100000, 120001), isFalse);
      expect(sugiere(100000, 80000), isTrue);
      expect(sugiere(100000, 79999), isFalse);
      expect(montoParecido(0, 100), isFalse);
      expect(toleranciaDeMontoParecidoPuntosBase, 2000);
    });

    test('lo que aún no ocurre y lo que ya tiene previsible no cuentan', () {
      final datos = [
        g('a', Fecha(2026, 3, 10), 120000),
        g('b', Fecha(2027, 3, 14), 130000),
      ];
      expect(sugerirPrevisibles(datos, hoy: Fecha(2027, 3, 13)), isEmpty);
      expect(
        sugerirPrevisibles(datos, hoy: hoy, categoriasConPrevisible: {'c1'}),
        isEmpty,
      );
    });

    test('una sola sugerencia por categoría y mes, con la más reciente', () {
      final s = sugerirPrevisibles([
        g('a', Fecha(2025, 3, 1), 100000),
        g('b', Fecha(2026, 3, 2), 100000),
        g('c', Fecha(2027, 3, 3), 105000),
      ], hoy: hoy);
      expect(s, hasLength(1));
      expect(s.single.movimientoIds, ['b', 'c']);
      expect(s.single.montoSugerido, 105000);
    });
  });
}
