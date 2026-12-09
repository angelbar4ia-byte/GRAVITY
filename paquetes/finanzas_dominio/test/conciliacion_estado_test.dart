// Movimientos pendientes de aparecer y lista manual (E2; criterios CE6, CE12,
// CE14, CE15 y CE16 de docs/specs/fase-8-finanzas-conciliacion-estado-cuenta.md).
// Cifras inventadas.
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

import 'ayuda_conciliacion.dart';

SituacionDeMovimiento _sit(DatosFinanzas d, String id, {required Fecha hoy}) =>
    situacionesDeLaTarjeta(
      d,
      deudaId,
      hoy: hoy,
    ).firstWhere((s) => s.movimientoId == id);

VinculoEstadoCuenta _v(
  String mov,
  Fecha c,
  ResultadoVinculo r,
  ComoVinculo como, {
  required DateTime en,
  String? previo,
}) => VinculoEstadoCuenta(
  id: idVinculoDePrueba(mov, c, r, como, previo),
  libroId: libroId,
  deudaId: deudaId,
  fechaCorte: c,
  movimientoId: mov,
  resultado: r,
  como: como,
  registradoPor: 'ana',
  registradoEn: en,
);

void main() {
  final hoyTras = Fecha(2027, 1, 20);
  final estadoCorte = estadoDe('ec-1', corte, limite: limitePago, lde: 650000);

  group('CE12 · lo que no se compara', () {
    test('apertura, anulación y su original, cargos del banco, importación, MSI y pendientes', () {
      final original = compra(11100, Fecha(2027, 1, 3), id: 'anulada');
      final extra = [
        compra(10000, Fecha(2027, 1, 4), id: 'compra-normal'),
        original,
        mov(
          TipoMovimiento.anulacion,
          despensa,
          tarjeta,
          11100,
          fecha: Fecha(2027, 1, 3),
          id: 'contra',
          anulaA: 'anulada',
          motivo: 'Registrado de más',
        ),
        mov(
          TipoMovimiento.apertura,
          tarjeta,
          apertura,
          500000,
          fecha: Fecha(2026, 11, 2),
          id: 'ap-tarjeta',
        ),
        mov(
          TipoMovimiento.gasto,
          tarjeta,
          intereses,
          8000,
          fecha: Fecha(2027, 1, 14),
          id: 'interes',
        ),
        mov(
          TipoMovimiento.gasto,
          tarjeta,
          despensa,
          9000,
          fecha: Fecha(2027, 1, 5),
          id: 'importada',
          via: ViaCaptura.importacion,
        ),
        mov(
          TipoMovimiento.gasto,
          msiCuenta,
          despensa,
          7000,
          fecha: Fecha(2027, 1, 6),
          id: 'msi',
        ),
        mov(
          TipoMovimiento.gasto,
          tarjeta,
          despensa,
          6000,
          fecha: Fecha(2027, 1, 7),
          id: 'pendiente',
          estado: EstadoMovimiento.pendiente,
        ),
        pago(20000, Fecha(2027, 1, 8), id: 'pago-ok'),
        mov(
          TipoMovimiento.reembolso,
          despensa,
          tarjeta,
          3000,
          fecha: Fecha(2027, 1, 9),
          id: 'reembolso-ok',
        ),
      ];
      final ids = [
        for (final c in movimientosComparables(datos(extra: extra), deudaId))
          c.id,
      ];
      expect(ids.toSet(), {'compra-normal', 'pago-ok', 'reembolso-ok'});
    });

    test(
      'el efecto lleva el signo del estado: compra +, pago y reembolso −',
      () {
        final d = datos(
          extra: [
            compra(10000, Fecha(2027, 1, 4), id: 'c'),
            pago(20000, Fecha(2027, 1, 8), id: 'p'),
            mov(
              TipoMovimiento.reembolso,
              despensa,
              tarjeta,
              3000,
              fecha: Fecha(2027, 1, 9),
              id: 'r',
            ),
          ],
        );
        final por = {
          for (final c in movimientosComparables(d, deudaId)) c.id: c,
        };
        expect(por['c']!.efecto, 10000);
        expect(por['p']!.efecto, -20000);
        expect(por['r']!.efecto, -3000);
        expect(por['c']!.tipo, TipoComparable.compra);
        expect(por['p']!.tipo, TipoComparable.pago);
        expect(por['r']!.tipo, TipoComparable.reembolso);
      },
    );

    test('una anulación pendiente de confirmar aún no saca al original', () {
      final d = datos(
        extra: [
          compra(11100, Fecha(2027, 1, 3), id: 'x'),
          mov(
            TipoMovimiento.anulacion,
            despensa,
            tarjeta,
            11100,
            fecha: Fecha(2027, 1, 3),
            id: 'c-x',
            anulaA: 'x',
            motivo: 'Registrado de más',
            estado: EstadoMovimiento.pendiente,
          ),
        ],
      );
      expect(movimientosComparables(d, deudaId).map((m) => m.id), ['x']);
    });
  });

  group('CE14 · camino normal: pendiente de aparecer sin marcar nada', () {
    test(
      'una compra posterior al corte es en espera, derivada y sin vínculo',
      () {
        final d = datos(
          extra: [compra(40000, Fecha(2027, 1, 16), id: 'c1')],
          estados: [estadoCorte],
        );
        final s = _sit(d, 'c1', hoy: hoyTras);
        expect(s.estado, EstadoConciliacion.enEspera);
        expect(s.vinculo, isNull);
        expect(s.alerta, isFalse);
        expect(s.estado.etiqueta, 'Pendiente de aparecer');
        expect(d.vinculosEstadoCuenta, isEmpty);
      },
    );

    test('sin estado de cuenta no hay con qué comparar', () {
      final d = datos(
        extra: [compra(40000, Fecha(2027, 1, 16), id: 'c1')],
        conCorteAnterior: false,
      );
      expect(
        _sit(d, 'c1', hoy: hoyTras).estado,
        EstadoConciliacion.sinComparar,
      );
    });

    test(
      'primer estado sin corte anterior: periodo desconocido, no se concilia',
      () {
        final d = datos(
          extra: [compra(40000, Fecha(2027, 1, 5), id: 'c1')],
          conCorteAnterior: false,
          estados: [estadoCorte],
        );
        expect(
          _sit(d, 'c1', hoy: hoyTras).estado,
          EstadoConciliacion.sinComparar,
        );
        expect(periodoDesdeDelCorte(d, deudaId, corte), isNull);
        expect(
          periodoDesdeDelCorte(
            d,
            deudaId,
            corte,
            desdeManual: Fecha(2026, 12, 15),
          ),
          Fecha(2026, 12, 15),
        );
        // Sin «desde» no hay lista; con el «desde» que la persona pone, sí.
        expect(listaManualDeCorte(d, deudaId, corte, hoy: hoyTras), isEmpty);
        expect(
          listaManualDeCorte(
            d,
            deudaId,
            corte,
            hoy: hoyTras,
            desdeManual: Fecha(2026, 12, 15),
          ).map((s) => s.movimientoId),
          ['c1'],
        );
      },
    );
  });

  group('CE15 · fin de la espera', () {
    final base = [compra(40000, Fecha(2027, 1, 16), id: 'c1')];

    test('aparece en el siguiente estado → conciliado y deja de restarse aparte (CE6)', () {
      final corte2 = Fecha(2027, 2, 14);
      final estado2 = estadoDe(
        'ec-2',
        corte2,
        limite: Fecha(2027, 3, 5),
        lde: 700000,
      );
      final sinVinculo = datos(extra: base, estados: [estadoCorte, estado2]);
      // Llegó el estado siguiente y aún no se concilia: espera su revisión.
      expect(
        _sit(sinVinculo, 'c1', hoy: Fecha(2027, 2, 20)).estado,
        EstadoConciliacion.sinRevisar,
      );
      final conc = datos(
        extra: base,
        estados: [estadoCorte, estado2],
        vinculos: [
          _v(
            'c1',
            corte2,
            ResultadoVinculo.conciliado,
            ComoVinculo.manual,
            en: DateTime.utc(2027, 2, 16),
          ),
        ],
      );
      expect(
        _sit(conc, 'c1', hoy: Fecha(2027, 2, 20)).estado,
        EstadoConciliacion.conciliado,
      );
      // CE6: con el estado de febrero, la compra ya está dentro del LDE nuevo.
      final aj = disponibleAjustadoPorEstado(conc, deudaId)!;
      expect(aj.valor, 700000);
      expect(aj.movimientoIds, isEmpty);
      // Con el estado de enero, en cambio, se resta aparte.
      final enero = datos(extra: base, estados: [estadoCorte]);
      expect(disponibleAjustadoPorEstado(enero, deudaId)!.valor, 610000);
    });

    test('llega el estado siguiente y no la trae → fuera (alerta)', () {
      final corte2 = Fecha(2027, 2, 14);
      final d = datos(
        extra: base,
        estados: [
          estadoCorte,
          estadoDe('ec-2', corte2, limite: Fecha(2027, 3, 5)),
        ],
        vinculos: [
          _v(
            'c1',
            corte,
            ResultadoVinculo.enEspera,
            ComoVinculo.marcadoPorPersona,
            en: DateTime.utc(2027, 1, 16),
          ),
          _v(
            'c1',
            corte2,
            ResultadoVinculo.fuera,
            ComoVinculo.marcadoPorPersona,
            en: DateTime.utc(2027, 2, 16),
          ),
        ],
      );
      final s = _sit(d, 'c1', hoy: Fecha(2027, 2, 20));
      expect(s.estado, EstadoConciliacion.fuera);
      expect(s.alerta, isTrue);
      expect(s.corte, corte2);
    });

    test(
      'sin siguiente estado, a los 45 días pasa a por revisar, sin alerta',
      () {
        final d = datos(extra: base, estados: [estadoCorte]);
        expect(
          _sit(d, 'c1', hoy: Fecha(2027, 1, 16).sumarDias(44)).estado,
          EstadoConciliacion.enEspera,
        );
        final s = _sit(d, 'c1', hoy: Fecha(2027, 1, 16).sumarDias(45));
        expect(s.estado, EstadoConciliacion.porRevisar);
        expect(s.alerta, isFalse);
        expect(s.porRevisar, isTrue);
        // Tampoco genera aviso al teléfono.
        expect(
          avisosPendientesDeLaTarjeta(
            d,
            deudaId,
            hoy: Fecha(2027, 1, 16).sumarDias(45),
          ),
          isEmpty,
        );
      },
    );

    test('un movimiento en espera marcado a mano pasa por el mismo plazo', () {
      final d = datos(
        extra: [compra(40000, Fecha(2027, 1, 12), id: 'c1')],
        estados: [estadoCorte],
        vinculos: [
          _v(
            'c1',
            corte,
            ResultadoVinculo.enEspera,
            ComoVinculo.marcadoPorPersona,
            en: DateTime.utc(2027, 1, 16),
          ),
        ],
      );
      expect(
        _sit(d, 'c1', hoy: Fecha(2027, 1, 12).sumarDias(44)).estado,
        EstadoConciliacion.enEspera,
      );
      expect(
        _sit(d, 'c1', hoy: Fecha(2027, 1, 12).sumarDias(45)).estado,
        EstadoConciliacion.porRevisar,
      );
    });

    test('anulada → sale de lo comparable y nunca alerta', () {
      final d = datos(
        extra: [
          compra(40000, Fecha(2027, 1, 5), id: 'c1'),
          mov(
            TipoMovimiento.anulacion,
            despensa,
            tarjeta,
            40000,
            fecha: Fecha(2027, 1, 5),
            id: 'contra',
            anulaA: 'c1',
            motivo: 'Registrado de más',
          ),
        ],
        estados: [estadoCorte],
        vinculos: [
          _v(
            'c1',
            corte,
            ResultadoVinculo.fuera,
            ComoVinculo.marcadoPorPersona,
            en: DateTime.utc(2027, 1, 16),
          ),
        ],
      );
      expect(situacionesDeLaTarjeta(d, deudaId, hoy: hoyTras), isEmpty);
      expect(panoramaDeConciliacion(d, deudaId, hoy: hoyTras).porRevisar, 0);
    });
  });

  group('CE16 · lista manual y «Todo lo demás sí sale»', () {
    final extra = [
      compra(35000, Fecha(2026, 12, 20), id: 'a'),
      compra(40000, Fecha(2027, 1, 5), id: 'b'),
      compra(19999, Fecha(2027, 1, 12), id: 'c'),
      compra(5000, Fecha(2026, 12, 12), id: 'previa'),
    ];

    test('la lista trae lo del periodo y lo que venía en espera de la gracia anterior', () {
      final d = datos(extra: extra, estados: [estadoCorte]);
      final lista = listaManualDeCorte(d, deudaId, corte, hoy: hoyTras);
      // 'previa' es del 12/dic: ya la cubre el corte anterior (14/dic) y sale de
      // la gracia (> 11/dic): entra solo si venía en espera.
      expect(lista.map((s) => s.movimientoId).toSet(), {
        'a',
        'b',
        'c',
        'previa',
      });
      final sin = datos(
        extra: [
          ...extra,
          compra(1000, Fecha(2026, 12, 1), id: 'vieja'),
        ],
        estados: [estadoCorte],
      );
      expect(
        listaManualDeCorte(
          sin,
          deudaId,
          corte,
          hoy: hoyTras,
        ).map((s) => s.movimientoId),
        isNot(contains('vieja')),
      );
    });

    test('lo marcado → fuera o en_espera por la gracia; lo demás → conciliado manual', () {
      final d = datos(extra: extra, estados: [estadoCorte]);
      final lista = listaManualDeCorte(
        d,
        deudaId,
        corte,
        hoy: hoyTras,
      ).where((s) => s.movimientoId != 'previa').toList();
      final r = conciliarListaManual(
        lista: lista,
        noSalen: {'b', 'c'},
        libroId: libroId,
        deudaId: deudaId,
        corte: corte,
        registradoPor: 'ana',
        registradoEn: DateTime.utc(2027, 1, 16, 10),
        idVinculo: idVinculoDePrueba,
        idCorte: 'corte-1',
      );
      final por = {for (final v in r.vinculos) v.movimientoId: v};
      expect(por['a']!.resultado, ResultadoVinculo.conciliado);
      expect(por['a']!.como, ComoVinculo.manual);
      expect(por['b']!.resultado, ResultadoVinculo.fuera); // 05/ene < C − 3
      expect(por['b']!.como, ComoVinculo.marcadoPorPersona);
      expect(
        por['c']!.resultado,
        ResultadoVinculo.enEspera,
      ); // 12/ene en gracia
      expect(r.corte.comparables, 3);
      expect(r.corte.lineasSinCapturar, 0);
      expect(r.corte.via, ViaConciliacion.manual);
      // Frente al libro quedan los estados esperados y solo b alerta.
      final despues = d.copiar(
        vinculosEstadoCuenta: r.vinculos,
        cortesConciliados: [r.corte],
      );
      expect(
        _sit(despues, 'a', hoy: hoyTras).estado,
        EstadoConciliacion.conciliado,
      );
      expect(_sit(despues, 'b', hoy: hoyTras).estado, EstadoConciliacion.fuera);
      expect(
        _sit(despues, 'c', hoy: hoyTras).estado,
        EstadoConciliacion.enEspera,
      );
    });

    test('repetir la misma conciliación no agrega vínculos nuevos', () {
      final d = datos(extra: extra, estados: [estadoCorte]);
      final lista = listaManualDeCorte(d, deudaId, corte, hoy: hoyTras);
      final r = conciliarListaManual(
        lista: lista,
        noSalen: {'c'},
        libroId: libroId,
        deudaId: deudaId,
        corte: corte,
        registradoPor: 'ana',
        registradoEn: DateTime.utc(2027, 1, 16, 10),
        idVinculo: idVinculoDePrueba,
        idCorte: 'corte-1',
      );
      final despues = d.copiar(
        vinculosEstadoCuenta: r.vinculos,
        cortesConciliados: [r.corte],
      );
      final otra = listaManualDeCorte(despues, deudaId, corte, hoy: hoyTras);
      final r2 = conciliarListaManual(
        lista: otra,
        noSalen: {'c'},
        libroId: libroId,
        deudaId: deudaId,
        corte: corte,
        registradoPor: 'ana',
        registradoEn: DateTime.utc(2027, 1, 16, 11),
        idVinculo: idVinculoDePrueba,
        idCorte: 'corte-2',
      );
      expect(r2.vinculos, isEmpty);
    });

    test(
      '«Todo lo demás sí sale» sin marcar nada concilia todo y no alerta',
      () {
        final d = datos(extra: extra, estados: [estadoCorte]);
        final lista = listaManualDeCorte(d, deudaId, corte, hoy: hoyTras);
        final r = conciliarListaManual(
          lista: lista,
          noSalen: const {},
          libroId: libroId,
          deudaId: deudaId,
          corte: corte,
          registradoPor: 'ana',
          registradoEn: DateTime.utc(2027, 1, 16, 10),
          idVinculo: idVinculoDePrueba,
          idCorte: 'corte-1',
        );
        expect(
          r.vinculos.every((v) => v.resultado == ResultadoVinculo.conciliado),
          isTrue,
        );
        final despues = d.copiar(
          vinculosEstadoCuenta: r.vinculos,
          cortesConciliados: [r.corte],
        );
        expect(
          panoramaDeConciliacion(despues, deudaId, hoy: hoyTras).porRevisar,
          0,
        );
      },
    );

    test('una captura a mano sin lista nunca produce alertas por sí sola', () {
      final d = datos(extra: extra, estados: [estadoCorte]);
      expect(
        panoramaDeConciliacion(
          d,
          deudaId,
          hoy: hoyTras,
        ).situaciones.where((s) => s.alerta),
        isEmpty,
      );
      expect(avisosPendientesDeLaTarjeta(d, deudaId, hoy: hoyTras), isEmpty);
    });

    test('marcar algo fuera de la lista se rechaza', () {
      final d = datos(extra: extra, estados: [estadoCorte]);
      final lista = listaManualDeCorte(d, deudaId, corte, hoy: hoyTras);
      expect(
        () => conciliarListaManual(
          lista: lista,
          noSalen: {'no-existe'},
          libroId: libroId,
          deudaId: deudaId,
          corte: corte,
          registradoPor: 'ana',
          registradoEn: DateTime.utc(2027, 1, 16),
          idVinculo: idVinculoDePrueba,
          idCorte: 'k',
        ),
        throwsA(isA<ErrorConciliacion>()),
      );
    });

    test(
      'registrado después de conciliar no alerta y ofrece volver a conciliar',
      () {
        final antes = datos(extra: extra, estados: [estadoCorte]);
        final lista = listaManualDeCorte(antes, deudaId, corte, hoy: hoyTras);
        final conciliacionEn = DateTime.utc(2027, 1, 16, 10);
        final r = conciliarListaManual(
          lista: lista,
          noSalen: const {},
          libroId: libroId,
          deudaId: deudaId,
          corte: corte,
          registradoPor: 'ana',
          registradoEn: conciliacionEn,
          idVinculo: idVinculoDePrueba,
          idCorte: 'corte-1',
        );
        final retro = compra(
          9900,
          Fecha(2027, 1, 3),
          id: 'tarde',
          registradoEn: DateTime.utc(2027, 1, 18),
        );
        final d = datos(
          extra: [...extra, retro],
          estados: [estadoCorte],
          vinculos: r.vinculos,
          cortes: [r.corte],
        );
        final s = _sit(d, 'tarde', hoy: hoyTras);
        expect(s.estado, EstadoConciliacion.registradoDespues);
        expect(s.alerta, isFalse);
        expect(s.porRevisar, isFalse);
        // «Volver a conciliar ese corte»: la lista trae solo lo nuevo.
        final nueva = listaManualDeCorte(d, deudaId, corte, hoy: hoyTras);
        expect(nueva.map((x) => x.movimientoId), ['tarde']);
      },
    );
  });

  group('Agregar un movimiento que aún no sale (desde la conciliación)', () {
    test('es un vínculo en_espera marcado por la persona, con id estable', () {
      final v = vinculoDePendiente(
        movimientoId: 'c1',
        libroId: libroId,
        deudaId: deudaId,
        corte: corte,
        registradoPor: 'ana',
        registradoEn: DateTime.utc(2027, 1, 16),
        idVinculo: idVinculoDePrueba,
      );
      expect(v.resultado, ResultadoVinculo.enEspera);
      expect(v.como, ComoVinculo.marcadoPorPersona);
      final d = datos(
        extra: [compra(29900, Fecha(2027, 1, 12), id: 'c1')],
        estados: [estadoCorte],
        vinculos: [v],
      );
      final s = _sit(d, 'c1', hoy: hoyTras);
      expect(s.estado, EstadoConciliacion.enEspera);
      expect(s.vinculo!.id, v.id);
      // Cuenta aparte en el LDE_aj aunque su fecha sea anterior al corte.
      expect(disponibleAjustadoPorEstado(d, deudaId)!.compras, 29900);
    });
  });
}
