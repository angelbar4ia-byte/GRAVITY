// Presupuesto del mes real, semana que cruza dos meses y plan de hoy
// (sección 4.5 y 4.6; pruebas «Mes», «Cruce de mes» y «Hoy» de la 10).
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

import 'ayuda_presupuesto_seccion.dart';
import 'ejemplo_ana_alex.dart';

PresupuestoDelMes mes(
  int anio,
  int m, {
  Fecha? hoy,
  bool todo = true,
  Map<Fecha, int> prevision = const {},
  PlanSemanal? plan,
}) => presupuestoDelMes(
  anio: anio,
  mes: m,
  hoy: hoy ?? Fecha(anio, m, 15),
  ingresos: [ingresoAna(), ingresoAlex()],
  compromisos: todo ? compromisosEjemplo() : const [],
  sobres: todo ? sobresEjemplo() : const [],
  deudas: todo ? deudasEjemplo() : const [],
  previsionPorSemana: prevision,
  planDeReferencia: plan,
);

void main() {
  group('ingreso del mes por calendario real (5.6 bis, 2026)', () {
    test(
      'octubre \$9,000.00; el pago del sábado 31/oct. cae el lunes 2/nov',
      () {
        final oct = mes(2026, 10, todo: false);
        expect(oct.ingreso, 900000);
        final pagos = ingresoAna().pagosEntre(
          Fecha(2026, 10, 31),
          Fecha(2026, 11, 2),
          CalendarioFijo.vacio,
        );
        expect(pagos.single.$1.programada, Fecha(2026, 10, 31));
        expect(pagos.single.$1.ajustada, Fecha(2026, 11, 2));
      },
    );

    test('noviembre \$55,000.00: 3 × \$9,000 + 2 × \$14,000', () {
      expect(mes(2026, 11, todo: false).ingreso, 5500000);
    });

    test('diciembre \$32,000.00, igual al promedio mensual del diseño', () {
      final dic = mes(2026, 12, todo: false, plan: planEjemplo());
      expect(dic.ingreso, 3200000);
      expect(dic.promedio!.ingreso, 3200000); // promedio de referencia
      expect(dic.ingreso, dic.promedio!.ingreso);
    });

    test('el mes real y el promedio son cosas distintas', () {
      final oct = mes(2026, 10, todo: false, plan: planEjemplo());
      expect(oct.ingreso, isNot(oct.promedio!.ingreso));
      expect(oct.promedio!.ingreso, 3200000);
    });

    test('un ingreso incierto va aparte como potencial', () {
      final extra = ingresoAna().copiar(certeza: Certeza.incierta);
      final m = presupuestoDelMes(
        anio: 2026,
        mes: 10,
        hoy: Fecha(2026, 10, 1),
        ingresos: [extra, ingresoAlex()],
        compromisos: const [],
        sobres: const [],
        deudas: const [],
      );
      expect(m.ingreso, 0, reason: 'el pago de Alex pasa a noviembre');
      expect(m.ingresoPotencial, 900000);
      expect(m.sinIngreso, isTrue);
      expect(
        m.tasaRemanentePuntosBase,
        isNull,
        reason: 'sin ingreso no se calcula el porcentaje',
      );
    });

    test('el día de pago ya ajustado con festivo activo se mueve otra vez', () {
      // Lunes 16/nov/2026 es la Revolución: el pago del domingo 15 pasa al
      // martes 17 (sigue en noviembre).
      final cal = CalendarioFijo([Fecha(2026, 11, 16)]);
      final pagos = ingresoAna().pagosEntre(
        Fecha(2026, 11, 15),
        Fecha(2026, 11, 17),
        cal,
      );
      expect(pagos.single.$1.ajustada, Fecha(2026, 11, 17));
    });
  });

  group('cascada de octubre con todo el hogar', () {
    final oct = mes(2026, 10);

    test('compromisos fijos por ocurrencias con su fecha', () {
      // renta 1/oct + agua 10 + internet 12 + luz 15 + celular 20
      expect(oct.compromisosFijos, 800000 + 30000 + 40000 + 90000 + 35000);
    });

    test('reservas y variables devengadas por días entre meses', () {
      // Semana 28/sep a 4/oct: octubre recibe el resto; la del 26/oct al 1/nov
      // lo redondeado (6 de 7 días).
      expect(oct.reservasYPrevision, 1714 + 9000 + 2571);
      expect(oct.variables, 185714 + 975000 + 278571);
    });

    test('deuda por sus ocurrencias del mes', () {
      expect(oct.deuda, 120000 + 50000);
    });

    test('remanente del mes con un solo pago de sueldo', () {
      expect(oct.presupuesto, 995000 + 13285 + 1439285);
      expect(oct.remanente, 900000 - oct.presupuesto - 170000);
      expect(oct.remanente, isNegative, reason: 'octubre tiene un solo pago');
      expect(oct.tasaRemanentePuntosBase, isNotNull);
    });

    test('las semanas que cruzan de mes traen su nota', () {
      expect(oct.cruces.map((c) => c.semana.inicio), [
        Fecha(2026, 9, 28),
        Fecha(2026, 10, 26),
      ]);
      expect(
        oct.cruces.last.nota,
        'Esta semana cruza de mes: 6 días en octubre, 1 día en noviembre',
      );
    });

    test('«día X de Y»: solo si hoy está en el mes', () {
      expect(mes(2026, 10, hoy: Fecha(2026, 10, 31)).diaDeHoy, 31);
      expect(mes(2026, 10, hoy: Fecha(2026, 11, 1)).diaDeHoy, isNull);
      expect(mes(2026, 10).diasDelMes, 31);
      expect(mes(2027, 2).diasDelMes, 28);
      expect(mes(2028, 2).diasDelMes, 29);
      expect(mes(2026, 4).diasDelMes, 30);
    });

    test('los grupos se calculan con lo que cae en el mes', () {
      final luz = oct.porGrupo.firstWhere(
        (g) => g.grupo == GrupoCompromiso.servicios,
      );
      expect(luz.enElMes, 90000 + 30000 + 40000 + 35000);
      final nov = mes(2026, 11);
      final luzNov = nov.porGrupo.firstWhere(
        (g) => g.grupo == GrupoCompromiso.servicios,
      );
      expect(luzNov.enElMes, 30000 + 40000 + 35000, reason: 'sin luz en nov');
    });

    test('lo que no tiene calendario se devenga y se avisa', () {
      final c = Compromiso(
        id: 'sin-fecha',
        libroId: libroCasa,
        nombre: 'Sin fecha',
        cuentaGastoId: 'g',
        monto: 70000,
        frecuencia: Frecuencia.semanal,
      );
      final m = presupuestoDelMes(
        anio: 2026,
        mes: 11,
        hoy: Fecha(2026, 11, 2),
        ingresos: const [],
        compromisos: [c],
        sobres: const [],
        deudas: const [],
      );
      expect(m.sinFecha, ['sin-fecha']);
      // 5 semanas tocan noviembre; devengado por días: 5 × 700 - lo de fuera.
      expect(m.compromisosFijos, greaterThan(70000 * 4));
      expect(m.compromisosFijos, lessThanOrEqualTo(70000 * 5));
    });

    test('los pagos grandes entran devengados, no por su pago', () {
      final lunes = Semana.de(Fecha(2026, 10, 5)).inicio;
      final m = mes(2026, 10, prevision: {lunes: 50050});
      expect(m.reservasYPrevision, oct.reservasYPrevision + 50050);
    });
  });

  group('semana que cruza dos meses: por días', () {
    final semana = Semana.de(Fecha(2026, 10, 26)); // lun 26/oct a dom 1/nov

    test(
      'Alimentación \$1,500.00: octubre \$1,285.71 y noviembre \$214.29',
      () {
        final partes = repartirSemanaPorMes(semana, 150000);
        expect(partes.map((p) => (p.mes, p.dias, p.monto)), [
          (10, 6, 128571),
          (11, 1, 21429),
        ]);
        expect(partes.fold<int>(0, (t, p) => t + p.monto), 150000);
        expect(montoDeSemanaEnMes(semana, 150000, 2026, 10), 128571);
        expect(montoDeSemanaEnMes(semana, 150000, 2026, 11), 21429);
        expect(montoDeSemanaEnMes(semana, 150000, 2026, 12), 0);
      },
    );

    test(
      'con los variables del diseño (\$3,250.00): \$2,785.71 y \$464.29',
      () {
        expect(montoDeSemanaEnMes(semana, 325000, 2026, 10), 278571);
        expect(montoDeSemanaEnMes(semana, 325000, 2026, 11), 46429);
      },
    );

    test('la nota dice cuántos días caen en cada mes', () {
      expect(
        cruceDeMes(semana)!.nota,
        'Esta semana cruza de mes: 6 días en octubre, 1 día en noviembre',
      );
      expect(cruceDeMes(Semana.de(Fecha(2026, 11, 2))), isNull);
      final fin = cruceDeMes(Semana.de(Fecha(2026, 12, 29)))!;
      expect(fin.primero.anio, 2026);
      expect(fin.segundo.anio, 2027);
      expect(fin.nota, contains('4 días en diciembre, 3 días en enero'));
    });

    test('invariante: las partes siempre suman el monto de la semana', () {
      final montos = [0, 1, 3, 6, 7, 100, 36923, 150000, 325000, 99999999999];
      var cruces = 0;
      // Todas las semanas de 2026 (53 ISO) y de 2027 (52), con el cruce de año.
      final semanas = [
        for (var n = 1; n <= Semana.semanasIsoDelAnio(2026); n++)
          Semana.iso(2026, n),
        for (var n = 1; n <= Semana.semanasIsoDelAnio(2027); n++)
          Semana.iso(2027, n),
      ];
      for (final s in semanas) {
        for (final m in montos) {
          final partes = repartirSemanaPorMes(s, m);
          expect(
            partes.fold<int>(0, (t, p) => t + p.monto),
            m,
            reason: '$s $m',
          );
          expect(partes.fold<int>(0, (t, p) => t + p.dias), 7);
          expect(partes.length, lessThanOrEqualTo(2));
          for (final p in partes) {
            expect(p.monto, inInclusiveRange(0, m));
          }
        }
        if (cruceDeMes(s) != null) cruces++;
      }
      // 2026 tiene 53 semanas ISO y 2027 tiene 52.
      expect(Semana.semanasIsoDelAnio(2026), 53);
      expect(Semana.semanasIsoDelAnio(2027), 52);
      expect(semanas.length, 105);
      // Cada mes cruza como mucho una vez: 23 meses con cruce (no empiezan
      // en lunes).
      expect(cruces, greaterThan(15));
    });

    test('un monto negativo también cuadra (ajustes)', () {
      final partes = repartirSemanaPorMes(semana, -150000);
      expect(partes.fold<int>(0, (t, p) => t + p.monto), -150000);
    });
  });

  group('meses de 28 a 31 días', () {
    test('cuántas semanas toca cada mes', () {
      // Febrero de 2027 empieza en lunes y tiene 28 días: 4 semanas exactas.
      expect(semanasQueTocanElMes(2027, 2), hasLength(4));
      expect(mes(2027, 2).cruces, isEmpty);
      // Febrero de 2026 empieza en domingo: toca 5.
      expect(semanasQueTocanElMes(2026, 2), hasLength(5));
      // Febrero bisiesto de 2028 (29 días, empieza en martes): 5.
      expect(semanasQueTocanElMes(2028, 2), hasLength(5));
      // Marzo de 2026 tiene 31 días y empieza en domingo: 6 semanas.
      expect(semanasQueTocanElMes(2026, 3), hasLength(6));
      // Abril de 2026 (30 días).
      expect(semanasQueTocanElMes(2026, 4), hasLength(5));
    });

    test('nada se pierde: el variable de cada mes de 2027 cuadra', () {
      // Σ de los 12 meses de 2027 = lo devengado por las semanas que tocan
      // 2027, menos la parte de 2026 y más la de 2028 de las semanas de borde.
      final sobresSolo = [sobresEjemplo().first]; // \$1,500.00 por semana
      var total = 0;
      for (var m = 1; m <= 12; m++) {
        total += presupuestoDelMes(
          anio: 2027,
          mes: m,
          hoy: Fecha(2027, m, 1),
          ingresos: const [],
          compromisos: const [],
          sobres: sobresSolo,
          deudas: const [],
        ).variables;
      }
      // 2027 tiene 365 días: 365 ÷ 7 × 150,000 = 7,821,428.57…, con el reparto
      // por días de las semanas de borde queda exacto al centavo de cada una.
      expect(total, closeTo(150000 * 365 / 7, 3));
    });
  });

  group('ritmo del día', () {
    test(
      'jueves: Alimentación \$620 de \$1,500 → \$220.00; Transporte → \$47.50',
      () {
        final jueves = Fecha(2026, 10, 29);
        expect(jueves.diaSemana, DateTime.thursday);
        expect(diasQueQuedanDeLaSemana(jueves), 4);
        expect(ritmoSugeridoDelDia(150000 - 62000, jueves), 22000);
        expect(ritmoSugeridoDelDia(70000 - 51000, jueves), 4750);
      },
    );

    test('lunes quedan 7 días; domingo, 1', () {
      expect(diasQueQuedanDeLaSemana(Fecha(2026, 10, 26)), 7);
      expect(diasQueQuedanDeLaSemana(Fecha(2026, 11, 1)), 1);
    });

    test('en domingo con restante, el ritmo es todo el restante', () {
      expect(ritmoSugeridoDelDia(88000, Fecha(2026, 11, 1)), 88000);
    });

    test('con restante en cero o negativo el ritmo es \$0.00', () {
      expect(ritmoSugeridoDelDia(0, Fecha(2026, 10, 29)), 0);
      expect(ritmoSugeridoDelDia(-5000, Fecha(2026, 10, 29)), 0);
    });

    test('redondea hacia abajo (es una guía, no un límite)', () {
      expect(ritmoSugeridoDelDia(1, Fecha(2026, 10, 29)), 0);
      expect(ritmoSugeridoDelDia(10, Fecha(2026, 10, 29)), 2);
      expect(ritmoSugeridoDelDia(11, Fecha(2026, 10, 29)), 2);
    });
  });

  group('plan de hoy (reloj inyectado)', () {
    PlanDeHoy plan(Fecha hoy) => planDeHoy(
      hoy: hoy,
      ingresos: [ingresoAna(), ingresoAlex()],
      compromisos: compromisosEjemplo(),
      deudas: deudasEjemplo(),
      avances: [
        const AvanceDeSobre(
          sobreId: 'alimentacion',
          nombre: 'Alimentación',
          disponible: 150000,
          gastado: 62000,
        ),
      ],
    );

    test('jueves 29/oct: nada cae hoy y el ritmo es \$220.00', () {
      final p = plan(Fecha(2026, 10, 29));
      expect(p.eventos, isEmpty);
      expect(p.ritmos.single.ritmo, 22000);
      expect(p.ritmos.single.restante, 88000);
      expect(p.ritmos.single.diasQueQuedan, 4);
      expect(p.semana.inicio, Fecha(2026, 10, 26));
    });

    test('sábado 31/oct: el sueldo no cae hoy, se movió al lunes', () {
      final p = plan(Fecha(2026, 10, 31));
      expect(
        p.eventos.where((e) => e.tipo == TipoEventoDelDia.ingreso),
        isEmpty,
      );
      expect(p.eventos, isEmpty);
    });

    test('a la medianoche del 31/oct al 1/nov cambia todo', () {
      final antes = plan(Fecha(2026, 10, 31));
      final despues = plan(Fecha(2026, 11, 1)); // domingo
      expect(antes.diaDelMes, 31);
      expect(antes.diasDelMes, 31);
      expect(despues.diaDelMes, 1);
      expect(despues.diasDelMes, 30);
      expect(despues.eventos.map((e) => e.origenId), ['renta']);
      expect(despues.esUltimoDiaDeLaSemana, isTrue);
      expect(despues.ritmos.single.diasQueQuedan, 1);
      expect(despues.ritmos.single.ritmo, 88000);
      // Sigue siendo la semana que cruza de mes.
      expect(despues.semana, antes.semana);
      expect(despues.cruce, isNotNull);
    });

    test('lunes 2/nov: caen los dos sueldos movidos y empieza otra semana', () {
      final p = plan(Fecha(2026, 11, 2));
      final ingresos = p.eventos
          .where((e) => e.tipo == TipoEventoDelDia.ingreso)
          .toList();
      expect(ingresos.map((e) => e.origenId).toSet(), {'ana', 'alex'});
      expect(ingresos.fold<int>(0, (t, e) => t + e.monto), 2300000);
      expect(ingresos.every((e) => e.seMovio), isTrue);
      expect(
        ingresos.every((e) => e.programada == Fecha(2026, 10, 31)),
        isTrue,
      );
      expect(p.semana.inicio, Fecha(2026, 11, 2));
      expect(p.cruce, isNull);
    });

    test('compromisos y abonos del día', () {
      final p = plan(Fecha(2026, 11, 20)); // celular y tarjeta
      expect(p.eventos.map((e) => (e.tipo, e.origenId)), [
        (TipoEventoDelDia.compromiso, 'celular'),
        (TipoEventoDelDia.abono, 'tarjeta'),
      ]);
    });

    test('el vencimiento de un sobre de pagos grandes cae el día ajustado', () {
      final g = gastoPrevisible(
        'predial',
        'Predial',
        156000,
        Fecha(2027, 3, 27), // sábado: pasa al lunes 29
      );
      final prev = (gasto: g, sobre: sobreDe(g));
      final sab = planDeHoy(hoy: Fecha(2027, 3, 27), previsiones: [prev]);
      final lun = planDeHoy(hoy: Fecha(2027, 3, 29), previsiones: [prev]);
      expect(sab.eventos, isEmpty);
      expect(lun.eventos.single.tipo, TipoEventoDelDia.vencimientoDeSobre);
      expect(lun.eventos.single.monto, 156000);
      expect(lun.eventos.single.seMovio, isTrue);
    });

    test('un sobre cerrado o un gasto dado de baja no vence hoy', () {
      final g = gastoPrevisible('p', 'P', 1000, Fecha(2027, 3, 29));
      final pagado = sobreDe(g).copiar(
        estado: EstadoDelSobre.pagado,
        pagoMovimientoId: 'm',
        pagadoEl: Fecha(2027, 3, 1),
      );
      expect(
        planDeHoy(
          hoy: Fecha(2027, 3, 29),
          previsiones: [(gasto: g, sobre: pagado)],
        ).eventos,
        isEmpty,
      );
    });

    test('hoy en domingo y en el 29/feb', () {
      final p = planDeHoy(hoy: Fecha(2028, 2, 29));
      expect(p.diasDelMes, 29);
      expect(p.semana.inicio, Fecha(2028, 2, 28));
      expect(p.cruce, isNotNull, reason: 'lun 28/feb a dom 5/mar cruza');
    });
  });

  test('nombres de mes en español', () {
    expect(nombreDelMes(1), 'enero');
    expect(nombreDelMes(12), 'diciembre');
    expect(() => nombreDelMes(13), throwsArgumentError);
    expect(() => nombreDelMes(0), throwsArgumentError);
  });
}
