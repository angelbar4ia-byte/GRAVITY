// Los sobres de pagos grandes entran al plan semanal, a la foto y al cierre
// (5.6 ter; spec de la sección «Presupuesto», 4.2, 4.3 y P1, P3, P4, P6, P9).
// Montos del diseño; datos inventados.
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

import 'ayuda_presupuesto_seccion.dart' as pg;
import 'hogar_ejemplo.dart';

void main() {
  final semana = Semana.de(Fecha(2026, 10, 26));
  var n = 0;
  String generarId() => 'gen-${n++}';

  // Predial de $1,560 que vence en 12 semanas contando esta (lunes 11/ene/2027).
  GastoPrevisible predial({
    DestinoDelSobrante sobranteA = DestinoDelSobrante.siguienteCiclo,
  }) => GastoPrevisible(
    id: 'predial',
    libroId: casa,
    nombre: 'Predial',
    cuentaGastoId: 'g-tramites',
    montoEstimado: 156000,
    cicloMeses: 12,
    primerVencimiento: Fecha(2027, 1, 11),
    sobranteA: sobranteA,
  );

  DatosFinanzas conPrevision({
    List<GastoPrevisible>? gastos,
    List<SobrePrevision>? sobres,
    List<Movimiento> movimientos = const [],
  }) {
    final g = gastos ?? [predial()];
    final base = hogarEjemplo(movimientos: movimientos);
    return base.copiar(
      gastosPrevisibles: g,
      sobresPrevision:
          sobres ??
          [
            for (final x in g)
              SobrePrevision(
                id: 's-${x.id}',
                gastoId: x.id,
                vencimiento: x.primerVencimiento,
                objetivo: x.montoEstimado,
              ),
          ],
    );
  }

  SemanaGuardada activar(DatosFinanzas d, Semana s, String id) => fotoDelPlan(
    armarPlanDelLibro(d, casa, s),
    id: id,
    libroId: casa,
    arrastrePorOrigen: const {},
    activadaPor: ana,
    activadaEn: DateTime(2026, 10, 26, 8),
    generarId: generarId,
  );

  group('El plan trae las aportaciones de los pagos grandes', () {
    test('P1: la aportación del predial es 156,000 ÷ 12 = \$130.00', () {
      final d = conPrevision();
      final p = armarPlanDelLibro(d, casa, semana);
      final partida = p.plan.partidas.firstWhere(
        (r) => p.info(r.origen.id).origen == OrigenPartida.prevision,
      );
      expect(partida.semanal, 13000);
      expect(partida.origen.tipo, TipoPartida.reserva);
      expect(p.info('s-predial').nombre, 'Predial');
      expect(p.info('s-predial').origenId, 's-predial');
    });

    test('la cascada cuenta la aportación una sola vez', () {
      final sin = armarPlanDelLibro(hogarEjemplo(), casa, semana).plan;
      final con = armarPlanDelLibro(conPrevision(), casa, semana).plan;
      expect(con.presupuesto, sin.presupuesto + 13000);
      expect(con.remanente, sin.remanente - 13000);
      expect(con.techo, sin.techo);
      expect(con.ingreso, sin.ingreso);
    });

    test('P1 y P3: los cuatro gastos suman \$500.50 en la semana 1', () {
      final gastos = pg.cuatroPagosGrandes();
      final d = conPrevision(gastos: gastos, sobres: pg.sobresDeLosCuatro());
      final sem1 = pg.semana1Previsibles;
      final sin = armarPlanDelLibro(hogarEjemplo(), casa, sem1).plan;
      final con = armarPlanDelLibro(d, casa, sem1);
      expect(con.plan.presupuesto - sin.presupuesto, 50050);
      for (final (id, esperado) in [
        ('s-predial', 13000),
        ('s-agua', 9750),
        ('s-refrendo', 6500),
        ('s-seguro', 20800),
      ]) {
        expect(con.plan.asignadoA(id), esperado, reason: id);
      }
    });

    test(
      'un sobre cubierto, pagado, cancelado o de un gasto de baja no entra',
      () {
        final g = predial();
        SobrePrevision sobre({
          int inicial = 0,
          EstadoDelSobre estado = EstadoDelSobre.apartando,
        }) => SobrePrevision(
          id: 's-predial',
          gastoId: g.id,
          vencimiento: g.primerVencimiento,
          objetivo: g.montoEstimado,
          apartadoInicial: inicial,
          estado: estado,
          pagoMovimientoId: estado == EstadoDelSobre.pagado ? 'm' : null,
          pagadoEl: estado == EstadoDelSobre.pagado ? Fecha(2026, 10, 1) : null,
        );
        bool entra(DatosFinanzas d) => armarPlanDelLibro(
          d,
          casa,
          semana,
        ).partidas.values.any((i) => i.origen == OrigenPartida.prevision);

        expect(entra(conPrevision(sobres: [sobre()])), isTrue);
        expect(entra(conPrevision(sobres: [sobre(inicial: 156000)])), isFalse);
        expect(
          entra(conPrevision(sobres: [sobre(estado: EstadoDelSobre.pagado)])),
          isFalse,
        );
        expect(
          entra(
            conPrevision(sobres: [sobre(estado: EstadoDelSobre.cancelado)]),
          ),
          isFalse,
        );
        expect(
          entra(
            conPrevision(
              gastos: [
                GastoPrevisible(
                  id: g.id,
                  libroId: casa,
                  nombre: g.nombre,
                  cuentaGastoId: g.cuentaGastoId,
                  montoEstimado: g.montoEstimado,
                  cicloMeses: 12,
                  primerVencimiento: g.primerVencimiento,
                  activo: false,
                ),
              ],
              sobres: [sobre()],
            ),
          ),
          isFalse,
        );
      },
    );

    test('el sobre de otro libro no entra al plan de este', () {
      final d = conPrevision();
      expect(
        armarPlanDelLibro(
          d,
          libroAna,
          semana,
        ).partidas.values.where((i) => i.origen == OrigenPartida.prevision),
        isEmpty,
      );
    });

    test('P6: el seguro sube \$600 a 10 semanas, de \$208.00 a \$268.00', () {
      final seguro = pg.gastoPrevisible(
        'seguro',
        'Seguro',
        624000,
        pg.lunesDeLaSemana(30),
      );
      final sobre = pg.sobreDe(
        seguro,
        objetivo: 684000,
        apartadoInicial: 416000, // 20 × 208.00 ya apartados
      );
      // Semana 21: faltan 10 semanas hasta la 30.
      final s21 = pg.semana1Previsibles.mas(20);
      final d = conPrevision(gastos: [seguro], sobres: [sobre]);
      expect(armarPlanDelLibro(d, casa, s21).plan.asignadoA('s-seguro'), 26800);
    });

    test('el apartado sale de las semanas cerradas anteriores, no de la actual', () {
      final d0 = conPrevision();
      final foto1 = activar(d0, semana, 'sem-1');
      // Abierta (activa): no suma; la aportación de la semana 2 sigue igual de
      // lo que falta ÷ las semanas que quedan.
      final abierta = d0.copiar(semanas: [foto1]);
      expect(
        armarPlanDelLibro(
          abierta,
          casa,
          semana.siguiente,
        ).plan.asignadoA('s-predial'),
        techoDeDivision(156000, 11),
      );
      // Cerrada: suma 13000 y la aportación se recalcula: 143000 ÷ 11.
      final cerrada = d0.copiar(
        semanas: [foto1.conEstado(EstadoSemana.cerrada)],
      );
      expect(
        armarPlanDelLibro(
          cerrada,
          casa,
          semana.siguiente,
        ).plan.asignadoA('s-predial'),
        13000,
      );
      // La misma semana cerrada no se cuenta a sí misma al rearmarse.
      expect(
        armarPlanDelLibro(cerrada, casa, semana).plan.asignadoA('s-predial'),
        13000,
      );
    });

    test('el total del ciclo es exactamente el objetivo', () {
      var d = conPrevision();
      var suma = 0;
      var s = semana;
      for (var i = 0; i < 12; i++) {
        final foto = activar(d, s, 'sem-$i').conEstado(EstadoSemana.cerrada);
        suma += foto.partidas
            .firstWhere((p) => p.origen == OrigenPartida.prevision)
            .asignado;
        d = d.copiar(semanas: [...d.semanas, foto]);
        s = s.siguiente;
      }
      expect(suma, 156000);
    });
  });

  group('La foto de la semana', () {
    test('guarda la partida prevision y la vuelve a armar con su nombre', () {
      final d0 = conPrevision();
      final foto = activar(d0, semana, 'sem-1');
      final p = foto.partidas.singleWhere(
        (x) => x.origen == OrigenPartida.prevision,
      );
      expect(p.origenId, 's-predial');
      expect(p.tipo, TipoPartida.reserva);
      expect(p.asignado, 13000);
      expect(p.cuentaGastoId, 'g-tramites');
      expect(foto.presupuesto, 547231 + 13000);

      final d = d0.copiar(semanas: [foto]);
      final plan = planDesdeFoto(d, foto);
      final info = plan.info(p.id);
      expect(info.nombre, 'Predial');
      expect(info.origen, OrigenPartida.prevision);
      expect(info.origenId, 's-predial');
      expect(plan.plan.presupuesto, foto.presupuesto);
    });
  });

  group('Lo gastado y el cierre', () {
    // Semana activada con el predial y, en ella, un pago desde el sobre. Con
    // `apartadoInicial` S el objetivo es S + 156,000, así la aportación sigue en
    // $130.00 (12 semanas) y lo apartado al pagar es S + 130.00.
    DatosFinanzas conPago(
      int monto, {
      DestinoDelSobrante sobranteA = DestinoDelSobrante.siguienteCiclo,
      int apartadoInicial = 0,
    }) {
      final g = predial(sobranteA: sobranteA);
      final pago = gasto(
        'pago-predial',
        Fecha(2026, 10, 28),
        monto,
        'g-tramites',
      );
      final sobre = SobrePrevision(
        id: 's-predial',
        gastoId: g.id,
        vencimiento: g.primerVencimiento,
        objetivo: g.montoEstimado + apartadoInicial,
        apartadoInicial: apartadoInicial,
      );
      // La foto se arma con el sobre abierto, y luego se vincula el pago.
      final abierto = conPrevision(gastos: [g], sobres: [sobre]);
      final foto = activar(abierto, semana, 'sem-1');
      return abierto.copiar(
        movimientos: [...abierto.movimientos, pago],
        semanas: [foto],
        sobresPrevision: [
          sobre.copiar(
            estado: EstadoDelSobre.pagado,
            pagoMovimientoId: pago.id,
            pagadoEl: pago.fecha,
          ),
        ],
      );
    }

    VistaSemana vista(DatosFinanzas d) =>
        vistaSemana(d, casa, semana, hoy: Fecha(2026, 11, 2));

    test('sin pago, lo apartado se da por gastado y no sobra al remanente', () {
      final d0 = conPrevision();
      final d = d0.copiar(semanas: [activar(d0, semana, 'sem-1')]);
      final v = vista(d);
      final id = v.plan.plan.partidas
          .firstWhere(
            (r) => v.plan.info(r.origen.id).origen == OrigenPartida.prevision,
          )
          .origen
          .id;
      expect(v.gasto.porPartida[id], 13000);
      final c = v.real.partidas.firstWhere((x) => x.partida.id == id);
      expect(c.alRemanente, 0);
      expect(c.arrastreSiguiente, 0);
      expect(c.gastado, 13000);
    });

    test('el cierre ya no libera la aportación al remanente', () {
      final sin = hogarEjemplo();
      final fotoSin = activar(sin, semana, 'sem-0');
      final remanenteSin = vista(sin.copiar(semanas: [fotoSin]))
          .real
          .remanenteReal;

      final d0 = conPrevision();
      final d = d0.copiar(semanas: [activar(d0, semana, 'sem-1')]);
      final v = vista(d);
      // Sin gastos reales, el remanente real es el plan sin el sobre menos lo
      // apartado: la aportación sale del remanente y no vuelve.
      expect(v.real.remanenteReal, remanenteSin - 13000);
      final cierre = cierreDeLaVista(
        v,
        d,
        id: 'c1',
        accion: AccionCierre.sinAplicar,
        cerradoPor: ana,
        cerradoEn: DateTime(2026, 11, 2),
      );
      final renglon = cierre.partidas.firstWhere(
        (p) => v.plan.info(p.partidaId).origen == OrigenPartida.prevision,
      );
      expect(renglon.gastado, 13000);
      expect(renglon.alRemanente, 0);
      expect(renglon.arrastreSiguiente, 0);
    });

    test('P4: pagar justo lo apartado no se resta dos veces', () {
      // 13000 asignados + 143000 ya apartados = 156000 = lo que se paga.
      final d = conPago(156000, apartadoInicial: 143000);
      final v = vista(d);
      final id = v.guardada!.partidas
          .firstWhere((p) => p.origen == OrigenPartida.prevision)
          .id;
      expect(v.gasto.porPartida[id], 13000);
      expect(v.gasto.pagadoPorPartida[id], 156000);
      expect(v.gasto.sinPartida, 0, reason: 'el pago no cae suelto');
      expect(
        v.real.partidas.firstWhere((x) => x.partida.id == id).alRemanente,
        0,
      );
    });

    test('P4: pagar de más deja la diferencia como sobregasto', () {
      final d = conPago(166000, apartadoInicial: 143000);
      final v = vista(d);
      final id = v.guardada!.partidas
          .firstWhere((p) => p.origen == OrigenPartida.prevision)
          .id;
      expect(v.gasto.porPartida[id], 13000 + 10000);
      expect(v.gasto.sinPartida, 0);
      final sinPago = vista(conPago(156000, apartadoInicial: 143000))
          .real
          .remanenteReal;
      expect(v.real.remanenteReal, sinPago - 10000);
    });

    test(
      'pagar de menos: el sobrante pasa al ciclo siguiente, no al remanente',
      () {
        final d = conPago(150000, apartadoInicial: 143000);
        final v = vista(d);
        final id = v.guardada!.partidas
            .firstWhere((p) => p.origen == OrigenPartida.prevision)
            .id;
        // Apartado 156,000, pagado 150,000: sobran 6,000 que siguen apartados.
        expect(v.gasto.porPartida[id], 13000);
        expect(
          v.real.partidas.firstWhere((x) => x.partida.id == id).alRemanente,
          0,
        );
      },
    );

    test(
      'pagar de menos con destino remanente: lo que sobró vuelve al remanente',
      () {
        final d = conPago(
          150000,
          apartadoInicial: 143000,
          sobranteA: DestinoDelSobrante.remanente,
        );
        final v = vista(d);
        final id = v.guardada!.partidas
            .firstWhere((p) => p.origen == OrigenPartida.prevision)
            .id;
        expect(v.gasto.porPartida[id], 13000 - 6000);
        expect(
          v.real.partidas.firstWhere((x) => x.partida.id == id).alRemanente,
          6000,
        );
      },
    );

    test('un pago de otra semana no toca la partida de esta', () {
      final d0 = conPago(156000, apartadoInicial: 143000);
      final fuera = d0.movimientos
          .where((m) => m.id != 'pago-predial')
          .toList();
      final d = d0.copiar(
        movimientos: [
          ...fuera,
          gasto('pago-predial', Fecha(2026, 11, 3), 156000, 'g-tramites'),
        ],
      );
      final v = vista(d);
      final id = v.guardada!.partidas
          .firstWhere((p) => p.origen == OrigenPartida.prevision)
          .id;
      expect(v.gasto.porPartida[id], 13000);
      expect(v.gasto.pagadoPorPartida[id], 0);
    });
  });
}
