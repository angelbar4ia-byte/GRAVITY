// Sobres de pagos grandes (5.6 ter; sección 4.2 y 4.3 y pruebas P1 a P6 de la
// sección 10 de la especificación de la sección «Presupuesto»).
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

import 'ayuda_presupuesto_seccion.dart';
import 'ejemplo_ana_alex.dart';

List<int> totales(List<SemanaProyectada> s) => [for (final x in s) x.total];

void main() {
  final gastos = cuatroPagosGrandes();
  final sobres = sobresDeLosCuatro();

  group('P1: cuatro gastos, semana 1, nada apartado', () {
    final proy = proyectarAportaciones(
      desde: semana1Previsibles,
      semanas: 110,
      gastos: gastos,
      sobresAbiertos: sobres,
    );

    test('aportación total \$500.50 en las semanas 1 a 8, por gasto', () {
      for (var w = 0; w < 8; w++) {
        expect(proy[w].total, 50050, reason: 'semana ${w + 1}');
        expect(proy[w].porGasto, {
          'predial': 13000, // \$130.00 (156,000 ÷ 12)
          'agua': 9750, // \$97.50 (78,000 ÷ 8)
          'refrendo': 6500, // \$65.00 (130,000 ÷ 20)
          'seguro': 20800, // \$208.00 (624,000 ÷ 30)
        });
      }
    });

    test('P1b: la tabla completa de 5.6 ter', () {
      final t = totales(proy);
      expect(t.sublist(8, 12), everyElement(41800)); // 9 a 12: \$418.00
      expect(t.sublist(12, 20), everyElement(31800)); // 13 a 20: \$318.00
      expect(t.sublist(20, 30), everyElement(27800)); // 21 a 30: \$278.00
    });

    test('P3: régimen estable de \$190.00 por semana y \$9,880 al año', () {
      final t = totales(proy);
      // Del 31 en adelante los cuatro están en ciclos de 52 semanas.
      expect(t.sublist(30), everyElement(19000)); // \$190.00
      final unAnio = t.sublist(30, 30 + 52).fold<int>(0, (a, b) => a + b);
      expect(unAnio, 988000); // \$9,880.00 = Σ de montos
      expect(
        156000 + 78000 + 130000 + 624000,
        unAnio,
        reason: 'Σ de montos = lo apartado en un año',
      );
    });
  });

  group('P2: se paga el agua en la semana 8', () {
    final agua = gastos.firstWhere((g) => g.id == 'agua');
    final sobreAgua = sobres.firstWhere((s) => s.gastoId == 'agua');

    test('el sobre pagado da paso al ciclo 2 con 78,000 ÷ 52', () {
      // Semana 8: se aparta lo de la semana (97.50) y se paga el objetivo.
      final efecto = efectoDelPagoDeSobre(
        asignadoSemanal: 9750,
        saldoAlInicioDeSemana: 7 * 9750,
        montoPagado: 78000,
      );
      expect(efecto.apartadoAlPagar, 78000);
      final sig = sobreSiguiente(
        gasto: agua,
        pagado: sobreAgua,
        apartadoAlPagar: efecto.apartadoAlPagar,
        montoPagado: 78000,
        nuevoId: 's-agua-2',
      );
      expect(sig.alRemanente, 0);
      final nuevo = sig.sobre!;
      expect(nuevo.ciclo, 2);
      expect(nuevo.objetivo, 78000);
      expect(nuevo.apartadoInicial, 0);
      expect(nuevo.estado, EstadoDelSobre.apartando);
      expect(nuevo.vencimiento, Fecha(2028, 2, 22));
      nuevo.validar();
      // Semana 9 (lunes 1/mar/2027): 78,000 ÷ 52 = \$15.00.
      final ev = evaluarSobre(
        gasto: agua,
        sobre: nuevo,
        hoy: lunesDeLaSemana(9),
        aportaciones: const [],
      );
      expect(ev.semanasRestantes, 52);
      expect(ev.aportacionNecesaria, 1500);
    });

    test('desde la semana 9 el total baja a \$418.00', () {
      final restantes = [
        for (final s in sobres)
          if (s.gastoId != 'agua')
            s.copiar(
              apartadoInicial:
                  8 *
                  switch (s.gastoId) {
                    'predial' => 13000,
                    'refrendo' => 6500,
                    _ => 20800,
                  },
            ),
      ];
      final nuevaAgua = sobreDe(agua, id: 's-agua-2', ciclo: 2);
      final proy = proyectarAportaciones(
        desde: semana1Previsibles.mas(8),
        semanas: 4,
        gastos: gastos,
        sobresAbiertos: [...restantes, nuevaAgua],
      );
      expect(totales(proy), everyElement(41800));
      expect(proy.first.porGasto['agua'], 1500);
    });
  });

  group('P3b: ciclos de 52 y de 53 semanas', () {
    test(
      '52 semanas: cada semana es monto ÷ 52 y el ciclo suma el objetivo',
      () {
        final g = gastoPrevisible('g', 'Gasto', 156000, lunesDeLaSemana(52));
        final proy = proyectarAportaciones(
          desde: semana1Previsibles,
          semanas: 52,
          gastos: [g],
          sobresAbiertos: [sobreDe(g)],
        );
        expect(totales(proy), everyElement(3000));
        expect(totales(proy).fold<int>(0, (a, b) => a + b), 156000);
      },
    );

    test('53 semanas: entre monto ÷ 53 y monto ÷ 52, suma exacta', () {
      // Vence el domingo 10/ene/2027 (semana del lunes 4) y su siguiente ciclo
      // el lunes 10/ene/2028: desde la semana 2 son 53 semanas.
      final g = gastoPrevisible('g', 'Gasto', 156000, Fecha(2027, 1, 10));
      final c2 = sobreDe(g, ciclo: 2);
      expect(c2.vencimiento, Fecha(2028, 1, 10));
      final desde = semana1Previsibles.mas(1);
      expect(semanasRestantes(desde.inicio, c2.vencimiento), 53);
      final proy = proyectarAportaciones(
        desde: desde,
        semanas: 53,
        gastos: [g],
        sobresAbiertos: [c2],
      );
      final t = totales(proy);
      expect(t.fold<int>(0, (a, b) => a + b), 156000, reason: 'exacto');
      for (final a in t) {
        expect(a, inInclusiveRange(156000 ~/ 53, 3000)); // 2,943 y 3,000
      }
      expect(t.first, 2944); // techo de 156,000 ÷ 53
      // La última semana cierra el residuo: nunca más que la anterior.
      expect(t.last, lessThanOrEqualTo(t[t.length - 2]));
      expect(t.last, greaterThan(0));
    });
  });

  group('P4: pagar desde el sobre sin restar dos veces', () {
    test('si se pagó lo apartado, el gasto devengado es lo asignado', () {
      final e = efectoDelPagoDeSobre(
        asignadoSemanal: 13000,
        saldoAlInicioDeSemana: 143000,
        montoPagado: 156000,
      );
      expect(e.gastoDevengado, 13000);
      expect(e.sobregasto, 0);
      expect(e.sobrante, 0);
    });

    test('un pago mayor deja la diferencia como sobregasto', () {
      final e = efectoDelPagoDeSobre(
        asignadoSemanal: 13000,
        saldoAlInicioDeSemana: 143000,
        montoPagado: 161000,
      );
      expect(e.gastoDevengado, 18000); // asignado + (pagado − apartado)
      expect(e.sobregasto, 5000);
      expect(e.gastoParaElCierre, 18000);
    });

    test('un pago menor: el sobrante sigue su destino', () {
      final siguiente = efectoDelPagoDeSobre(
        asignadoSemanal: 13000,
        saldoAlInicioDeSemana: 143000,
        montoPagado: 150000,
      );
      expect(siguiente.sobrante, 6000);
      // Al ciclo siguiente: no se libera al remanente al cerrar la semana.
      expect(siguiente.gastoParaElCierre, 13000);
      final alRemanente = efectoDelPagoDeSobre(
        asignadoSemanal: 13000,
        saldoAlInicioDeSemana: 143000,
        montoPagado: 150000,
        sobranteA: DestinoDelSobrante.remanente,
      );
      expect(alRemanente.gastoParaElCierre, 7000);
      expect(alRemanente.gastoDevengado, 7000);
    });

    test('el sobrante pasa al ciclo siguiente, topado por su objetivo', () {
      final g = gastos.firstWhere((x) => x.id == 'predial');
      final s = sobres.firstWhere((x) => x.gastoId == 'predial');
      final sig = sobreSiguiente(
        gasto: g,
        pagado: s,
        apartadoAlPagar: 156000,
        montoPagado: 150000,
        nuevoId: 'n',
      );
      expect(sig.sobre!.apartadoInicial, 6000);
      expect(sig.alRemanente, 0);
      // Si el sobrante supera el nuevo objetivo, el exceso va al remanente.
      final grande = sobreSiguiente(
        gasto: g,
        pagado: s,
        apartadoAlPagar: 500000,
        montoPagado: 100000,
        nuevoId: 'n',
      );
      expect(grande.sobre!.apartadoInicial, 156000);
      expect(grande.alRemanente, 400000 - 156000);
      // Con destino remanente el ciclo siguiente nace en cero.
      final aRem = sobreSiguiente(
        gasto: gastoPrevisible(
          'predial',
          'Predial',
          156000,
          lunesDeLaSemana(12),
          sobranteA: DestinoDelSobrante.remanente,
        ),
        pagado: s,
        apartadoAlPagar: 156000,
        montoPagado: 150000,
        nuevoId: 'n',
      );
      expect(aRem.sobre!.apartadoInicial, 0);
      expect(aRem.alRemanente, 6000);
    });

    test('pago único o gasto dado de baja: no nace otro ciclo', () {
      final unico = gastoPrevisible(
        'u',
        'Trámite',
        50000,
        lunesDeLaSemana(3),
        ciclo: null,
      );
      final s = sobreDe(unico);
      expect(
        sobreSiguiente(
          gasto: unico,
          pagado: s,
          apartadoAlPagar: 50000,
          montoPagado: 50000,
          nuevoId: 'n',
        ).sobre,
        isNull,
      );
      final baja = gastoPrevisible(
        'b',
        'Baja',
        50000,
        lunesDeLaSemana(3),
        activo: false,
      );
      expect(
        sobreSiguiente(
          gasto: baja,
          pagado: sobreDe(baja),
          apartadoAlPagar: 50000,
          montoPagado: 50000,
          nuevoId: 'n',
        ).sobre,
        isNull,
      );
    });

    test(
      'con el motor: el sobregasto lo absorbe el remanente, no lo protegido',
      () {
        // 5.6 bis sin la reserva de \$30.00 y con el predial como sobre.
        final partidas = [
          for (final p in partidasEjemplo)
            if (p.id != 'placas-predial') p,
          gastos.first.partida('s-predial', 13000),
        ];
        final plan = planEjemplo(partidas: partidas);
        final cierre = cerrarSemana(
          plan,
          ingresoReal: plan.ingreso,
          gastadoPorPartida: gastoSegunPlan(plan, {'s-predial': 5000}),
        );
        expect(cierre.remanenteReal, plan.remanente - 5000);
        expect(cierre.abonoDiferido, 0);
        expect(cierre.partidasPasadas.single.partida.id, 's-predial');
        // Ningún gasto protegido se reduce ni se pasa.
        for (final p in cierre.partidas.where((p) => p.partida.protegida)) {
          expect(p.sobregasto, 0);
          expect(p.gastado, p.asignado);
        }
      },
    );

    test('la vista de flujo muestra el pago completo en su semana', () {
      final ev = eventoDeFlujoDelPago(gastos.first, Fecha(2027, 3, 22), 156000);
      expect(ev.monto, -156000);
      final f = flujoPorSemana(
        [ev],
        desde: Fecha(2027, 3, 22),
        hasta: Fecha(2027, 3, 28),
      );
      expect(f.single.salidas, 156000);
    });
  });

  group('P5: vencimiento en día inhábil', () {
    final predial = gastoPrevisible(
      'predial',
      'Predial',
      156000,
      Fecha(2027, 3, 27), // sábado
    );
    final sobre = sobreDe(predial);

    test('el sábado 27/mar/2027 pasa al lunes 29 (semana 13): \$120.00', () {
      expect(Fecha(2027, 3, 27).diaSemana, DateTime.saturday);
      final ev = evaluarSobre(
        gasto: predial,
        sobre: sobre,
        hoy: Fecha(2027, 1, 4),
        aportaciones: const [],
      );
      expect(ev.vencimientoAjustado, Fecha(2027, 3, 29));
      expect(ev.seMovio, isTrue);
      expect(ev.semanasRestantes, 13);
      expect(ev.aportacionNecesaria, 12000); // 156,000 ÷ 13
    });

    test(
      'con un día inhábil agregado al calendario pasa al siguiente hábil',
      () {
        final cal = CalendarioFijo([Fecha(2027, 3, 29)]);
        final ev = evaluarSobre(
          gasto: predial,
          sobre: sobre,
          hoy: Fecha(2027, 1, 4),
          aportaciones: const [],
          calendario: cal,
        );
        expect(ev.vencimientoAjustado, Fecha(2027, 3, 30));
      },
    );

    test(
      'un inhábil cambia la semana de pago y la aportación sube de semana',
      () {
        final viernes = gastoPrevisible(
          'v',
          'Viernes',
          156000,
          Fecha(2027, 4, 2), // viernes de la semana 13
        );
        final cal = CalendarioFijo([Fecha(2027, 4, 2)]);
        final sin = evaluarSobre(
          gasto: viernes,
          sobre: sobreDe(viernes),
          hoy: Fecha(2027, 1, 4),
          aportaciones: const [],
        );
        final con = evaluarSobre(
          gasto: viernes,
          sobre: sobreDe(viernes),
          hoy: Fecha(2027, 1, 4),
          aportaciones: const [],
          calendario: cal,
        );
        expect(sin.semanasRestantes, 13);
        expect(con.vencimientoAjustado, Fecha(2027, 4, 5));
        expect(con.semanasRestantes, 14);
        expect(con.aportacionNecesaria, 11143); // techo de 156,000 ÷ 14
      },
    );

    test('la regla «sin cambio» no mueve el vencimiento', () {
      final g = gastoPrevisible(
        'g',
        'Gasto',
        156000,
        Fecha(2027, 3, 27),
        regla: ReglaDiaInhabil.sinCambio,
      );
      expect(
        vencimientoAjustado(g, sobreDe(g), CalendarioFijo.vacio),
        Fecha(2027, 3, 27),
      );
    });
  });

  group('P6: el sobre no alcanza', () {
    final seguro = gastoPrevisible(
      'seguro',
      'Seguro',
      684000, // subió \$600
      lunesDeLaSemana(30),
    );
    final aportaciones = [
      for (var k = 1; k <= 20; k++)
        AportacionDeSemana(
          sobreId: 's-seguro',
          semana: semana1Previsibles.mas(k - 1),
          asignado: 20800,
          cerrada: true,
        ),
    ];

    test(
      'a 10 semanas, apartado de 20 × \$208.00: pide \$268.00 (+\$60.00)',
      () {
        final ev = evaluarSobre(
          gasto: seguro,
          sobre: sobreDe(seguro, id: 's-seguro'),
          hoy: lunesDeLaSemana(21),
          aportaciones: aportaciones,
          asignadoEstaSemana: 20800,
        );
        expect(ev.saldoApartado, 416000);
        expect(ev.semanasRestantes, 10);
        expect(ev.estado, EstadoDerivadoDelSobre.noAlcanza);
        final aviso = ev.aviso!;
        expect(aviso.aportacionNecesaria, 26800); // (6,840 − 4,160) ÷ 10
        expect(aviso.aportacionActual, 20800);
        expect(aviso.diferencia, 6000);
        expect(aviso.opciones, hasLength(4));
        for (final o in aviso.opciones) {
          expect(o.texto, isNotEmpty);
        }
      },
    );

    test('la semana no activada se calcula fresca y no queda corta', () {
      final ev = evaluarSobre(
        gasto: seguro,
        sobre: sobreDe(seguro, id: 's-seguro'),
        hoy: lunesDeLaSemana(21),
        aportaciones: aportaciones,
      );
      expect(ev.estado, EstadoDerivadoDelSobre.apartando);
      expect(ev.aportacionNecesaria, 26800);
      expect(ev.aviso, isNull);
    });
  });

  group('estados derivados y saldo apartado', () {
    final g = gastoPrevisible('g', 'Gasto', 120000, lunesDeLaSemana(10));
    final s = sobreDe(g);

    EvaluacionDeSobre ev(
      Fecha hoy, {
      List<AportacionDeSemana> aportaciones = const [],
      int? asignado,
      SobrePrevision? sobre,
    }) => evaluarSobre(
      gasto: g,
      sobre: sobre ?? s,
      hoy: hoy,
      aportaciones: aportaciones,
      asignadoEstaSemana: asignado,
    );

    test('el saldo cuenta solo semanas cerradas y solo de ese sobre', () {
      final a = [
        AportacionDeSemana(
          sobreId: s.id,
          semana: semana1Previsibles,
          asignado: 12000,
          cerrada: true,
        ),
        AportacionDeSemana(
          sobreId: s.id,
          semana: semana1Previsibles.mas(1),
          asignado: 12000,
          cerrada: false, // la semana en curso suma al cerrarse
        ),
        AportacionDeSemana(
          sobreId: 'otro',
          semana: semana1Previsibles,
          asignado: 999,
          cerrada: true,
        ),
      ];
      expect(saldoApartado(s, a), 12000);
      expect(saldoApartado(s.copiar(apartadoInicial: 5000), a), 17000);
    });

    test('cubierto, apartando, no alcanza y vencido', () {
      expect(
        ev(lunesDeLaSemana(1), asignado: 12000).estado,
        EstadoDerivadoDelSobre.apartando,
      );
      expect(
        ev(lunesDeLaSemana(1), asignado: 11999).estado,
        EstadoDerivadoDelSobre.noAlcanza,
      );
      expect(
        ev(lunesDeLaSemana(1), sobre: s.copiar(apartadoInicial: 120000)).estado,
        EstadoDerivadoDelSobre.cubierto,
      );
      // El día del pago y falta: no alcanza.
      expect(ev(lunesDeLaSemana(10)).estado, EstadoDerivadoDelSobre.noAlcanza);
      // Ya pasó el día: vencido sin pagar (aun si estuviera cubierto).
      expect(
        ev(lunesDeLaSemana(10).sumarDias(1)).estado,
        EstadoDerivadoDelSobre.vencidoSinPagar,
      );
      expect(
        ev(
          lunesDeLaSemana(11),
          sobre: s.copiar(apartadoInicial: 120000),
        ).estado,
        EstadoDerivadoDelSobre.vencidoSinPagar,
      );
    });

    test('pagado y cancelado no se evalúan', () {
      final pagado = s.copiar(
        estado: EstadoDelSobre.pagado,
        pagoMovimientoId: 'm',
        pagadoEl: Fecha(2027, 3, 8),
      );
      expect(
        ev(lunesDeLaSemana(12), sobre: pagado).estado,
        EstadoDerivadoDelSobre.pagado,
      );
      expect(
        ev(
          lunesDeLaSemana(12),
          sobre: s.copiar(estado: EstadoDelSobre.cancelado),
        ).estado,
        EstadoDerivadoDelSobre.cancelado,
      );
    });

    test('«vence en X semanas» y lo que falta', () {
      final e = ev(lunesDeLaSemana(1));
      expect(e.semanasRestantes, 10);
      expect(e.venceEnSemanas, 9);
      expect(e.falta, 120000);
    });
  });

  group('semanas restantes: lunes, domingo y medianoche', () {
    test('contando la semana de hoy y la del vencimiento; mínimo 1', () {
      final venceLunes = Fecha(2027, 1, 11);
      expect(semanasRestantes(Fecha(2027, 1, 4), venceLunes), 2);
      // Hoy domingo: sigue siendo la misma semana que el lunes anterior.
      expect(semanasRestantes(Fecha(2027, 1, 10), venceLunes), 2);
      // A la medianoche del domingo al lunes, pasa a la semana del pago.
      expect(semanasRestantes(Fecha(2027, 1, 11), venceLunes), 1);
      expect(semanasRestantes(Fecha(2027, 1, 10), Fecha(2027, 1, 10)), 2 - 1);
      // Vencimiento en el pasado: mínimo 1.
      expect(semanasRestantes(Fecha(2027, 2, 1), Fecha(2027, 1, 4)), 1);
    });
  });

  group('bordes', () {
    test('techo de la división y aportaciones', () {
      expect(techoDeDivision(10, 3), 4);
      expect(techoDeDivision(9, 3), 3);
      expect(techoDeDivision(0, 3), 0);
      expect(techoDeDivision(-5, 3), 0);
      expect(() => techoDeDivision(5, 0), throwsArgumentError);
      expect(
        aportacionSemanal(objetivo: 1000, apartado: 0, semanasRestantes: 1),
        1000,
        reason: 'n = 1: lo que falta',
      );
      expect(
        aportacionSemanal(objetivo: 1000, apartado: 1500, semanasRestantes: 4),
        0,
        reason: 'apartado mayor que el objetivo: cubierto',
      );
      expect(
        aportacionSemanal(objetivo: 1000, apartado: 1000, semanasRestantes: 4),
        0,
      );
      expect(
        aportacionSemanal(objetivo: 1000, apartado: 990, semanasRestantes: 1),
        10,
        reason: 'la última semana nunca pide más de lo que falta',
      );
    });

    test('el máximo de bigint no desborda ni redondea de más', () {
      const maximo = maximoMontoPrevisible;
      final a = aportacionSemanal(
        objetivo: maximo,
        apartado: 0,
        semanasRestantes: 52,
      );
      expect(a, (maximo + 51) ~/ 52);
      expect(a * 52, greaterThanOrEqualTo(maximo));
      expect(a * 52 - maximo, lessThan(52));
    });

    test('validaciones: monto, ciclo, objetivo y apartado', () {
      GastoPrevisible g({int monto = 100, int? ciclo = 12, String n = 'x'}) =>
          GastoPrevisible(
            id: 'g',
            libroId: libroCasa,
            nombre: n,
            cuentaGastoId: 'c',
            montoEstimado: monto,
            cicloMeses: ciclo,
            primerVencimiento: Fecha(2027, 1, 1),
          );
      g().validar();
      g(ciclo: null).validar();
      expect(() => g(monto: 0).validar(), throwsArgumentError);
      expect(() => g(monto: -5).validar(), throwsArgumentError);
      expect(
        () => g(monto: maximoMontoPrevisible + 1).validar(),
        throwsArgumentError,
      );
      g(monto: maximoMontoPrevisible).validar();
      for (final c in [1, 4, 5, 13, 24]) {
        expect(() => g(ciclo: c).validar(), throwsArgumentError, reason: '$c');
      }
      for (final c in [2, 3, 6, 12]) {
        g(ciclo: c).validar();
      }
      expect(() => g(n: '   ').validar(), throwsArgumentError);
      expect(() => g(n: 'x' * 81).validar(), throwsArgumentError);

      SobrePrevision s({int objetivo = 1000, int inicial = 0}) =>
          SobrePrevision(
            id: 's',
            gastoId: 'g',
            vencimiento: Fecha(2027, 1, 1),
            objetivo: objetivo,
            apartadoInicial: inicial,
          );
      s().validar();
      s(inicial: 1000).validar();
      expect(() => s(inicial: 1001).validar(), throwsArgumentError);
      expect(() => s(inicial: -1).validar(), throwsArgumentError);
      expect(() => s(objetivo: 0).validar(), throwsArgumentError);
      // Un sobre pagado lleva movimiento y fecha; los demás, ninguno.
      expect(
        () => s().copiar(estado: EstadoDelSobre.pagado).validar(),
        throwsArgumentError,
      );
      expect(
        () => s().copiar(pagoMovimientoId: 'm').validar(),
        throwsArgumentError,
      );
      // Los mensajes de error no llevan cifras de dinero ajenas al caso.
      try {
        s(inicial: 1001).validar();
      } on ArgumentError catch (e) {
        expect(RegExp(r'[0-9$]').hasMatch('${e.message}'), isFalse);
      }
    });

    test('vencimiento 29/feb: año bisiesto y anclaje', () {
      final g = gastoPrevisible('g', 'Bisiesto', 100000, Fecha(2028, 2, 29));
      expect(g.vencimientoDelCiclo(1), Fecha(2028, 2, 29));
      expect(g.vencimientoDelCiclo(2), Fecha(2029, 2, 28));
      expect(g.vencimientoDelCiclo(3), Fecha(2030, 2, 28));
      expect(g.vencimientoDelCiclo(5), Fecha(2032, 2, 29)); // sin acumular
      final sem = gastoPrevisible(
        's',
        'Semestral',
        100000,
        Fecha(2027, 8, 31),
        ciclo: 6,
      );
      expect(sem.vencimientoDelCiclo(2), Fecha(2028, 2, 29));
      expect(sem.vencimientoDelCiclo(3), Fecha(2028, 8, 31));
      final unico = gastoPrevisible(
        'u',
        'Único',
        1000,
        Fecha(2027, 1, 1),
        ciclo: null,
      );
      expect(unico.vencimientoDelCiclo(1), Fecha(2027, 1, 1));
      expect(() => unico.vencimientoDelCiclo(2), throwsArgumentError);
      expect(() => g.vencimientoDelCiclo(0), throwsArgumentError);
    });

    test('un sobre ya vencido paga lo que falta la primera semana', () {
      final g = gastoPrevisible('g', 'Vencido', 50000, Fecha(2027, 1, 4));
      final proy = proyectarAportaciones(
        desde: Semana.de(Fecha(2027, 3, 1)),
        semanas: 3,
        gastos: [g],
        sobresAbiertos: [sobreDe(g)],
      );
      expect(proy.first.total, 50000);
    });

    test('pago único: aporta hasta pagar y se acaba', () {
      final g = gastoPrevisible(
        'u',
        'Trámite',
        30000,
        lunesDeLaSemana(3),
        ciclo: null,
      );
      final proy = proyectarAportaciones(
        desde: semana1Previsibles,
        semanas: 6,
        gastos: [g],
        sobresAbiertos: [sobreDe(g)],
      );
      expect(totales(proy), [10000, 10000, 10000, 0, 0, 0]);
    });

    test('gasto dado de baja no aporta; el horizonte se acota', () {
      final g = gastoPrevisible(
        'g',
        'Baja',
        30000,
        lunesDeLaSemana(3),
        activo: false,
      );
      expect(
        totales(
          proyectarAportaciones(
            desde: semana1Previsibles,
            semanas: 3,
            gastos: [g],
            sobresAbiertos: [sobreDe(g)],
          ),
        ),
        [0, 0, 0],
      );
      expect(
        () => proyectarAportaciones(
          desde: semana1Previsibles,
          semanas: 5000,
          gastos: const [],
          sobresAbiertos: const [],
        ),
        throwsArgumentError,
      );
    });

    test('con apartado inicial el sobre pide menos', () {
      final g = gastoPrevisible('g', 'Con ahorro', 120000, lunesDeLaSemana(4));
      final s = sobreDe(g, apartadoInicial: 60000);
      final proy = proyectarAportaciones(
        desde: semana1Previsibles,
        semanas: 4,
        gastos: [g],
        sobresAbiertos: [s],
      );
      expect(totales(proy), [15000, 15000, 15000, 15000]);
    });

    test('disponible real = saldo − apartado', () {
      final d = disponibleRealDeCuenta(500000, [150000, 20000]);
      expect(d.apartado, 170000);
      expect(d.disponible, 330000);
    });

    test(
      'la partida del sobre entra al plan como reserva con su aportación',
      () {
        final p = gastos.first.partida('s-predial', 13000);
        expect(p.tipo, TipoPartida.reserva);
        expect(p.equivalente.semanal, 13000);
      },
    );
  });
}
