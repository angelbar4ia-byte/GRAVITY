// Emparejar el libro con el estado de cuenta (E3; criterios CE7 a CE11, CE12 y
// CE21 de docs/specs/fase-8-finanzas-conciliacion-estado-cuenta.md). Cifras
// inventadas: nunca las de un estado de cuenta real.
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

import 'ayuda_conciliacion.dart';

MovimientoComparable _c(
  String id,
  Fecha f,
  int monto, {
  TipoComparable tipo = TipoComparable.compra,
  String? comercio,
}) => MovimientoComparable(
  id: id,
  fecha: f,
  tipo: tipo,
  monto: monto,
  comercio: comercio,
  registradoEn: DateTime.utc(2027, 1, 1),
);

LineaEstado _l(String id, Fecha f, int importe, {String? texto}) =>
    LineaEstado(id: id, fecha: f, importe: importe, texto: texto);

ResultadoEmparejamiento _em(
  List<MovimientoComparable> m,
  List<LineaEstado> l,
) => emparejarEstadoDeCuenta(
  corte: corte,
  desde: corteAnterior,
  movimientos: m,
  lineas: l,
);

void main() {
  group('CE7 · el escenario de referencia', () {
    final movs = comparablesDelEscenario();
    final lineas = lineasDelEscenario();
    final r = _em(movs, lineas);

    test('L1, L2 y L3 exactos; L5 con tolerancia de 2 días', () {
      expect(r.parejaDe('L1')!.como, ComoVinculo.exacto);
      expect(r.parejaDe('L2')!.como, ComoVinculo.exacto);
      expect(r.parejaDe('L3')!.como, ComoVinculo.exacto);
      final l5 = r.parejaDe('L5')!;
      expect(l5.como, ComoVinculo.tolerancia);
      expect(l5.lineaId, 'x4');
    });

    test('L6 con 575.00 es «posible con diferencia» (15 %) y no alerta', () {
      expect(r.parejaDe('L6'), isNull);
      final p = r.posibles.single;
      expect(p.movimientoId, 'L6');
      expect(p.lineaId, 'x5');
      expect(p.diferencia, -7500);
      final s = r.sinParejaDe('L6')!;
      expect(s.conPosible, isTrue);
      expect(s.resultado, ResultadoVinculo.enEspera);
    });

    test('L4 queda fuera; L7 en espera (12/ene = C − 2); la línea 130.00 falta en la app', () {
      expect(r.sinParejaDe('L4')!.resultado, ResultadoVinculo.fuera);
      expect(r.sinParejaDe('L7')!.resultado, ResultadoVinculo.enEspera);
      expect(r.lineasFaltantes, ['x6']);
      expect([for (final s in r.fuera) s.movimientoId], ['L4']);
    });

    test('es uno a uno: ninguna línea ni movimiento se usa dos veces', () {
      final ms = [for (final p in r.parejas) p.movimientoId];
      final ls = [for (final p in r.parejas) p.lineaId];
      expect(ms.toSet().length, ms.length);
      expect(ls.toSet().length, ls.length);
    });

    test('el resultado no depende del orden de las listas', () {
      final otro = _em(movs.reversed.toList(), lineas.reversed.toList());
      expect(
        [
          for (final p in otro.parejas)
            '${p.movimientoId}:${p.lineaId}:${p.como.clave}',
        ]..sort(),
        [
          for (final p in r.parejas)
            '${p.movimientoId}:${p.lineaId}:${p.como.clave}',
        ]..sort(),
      );
      expect(otro.lineasFaltantes, r.lineasFaltantes);
    });

    test('la persona confirma la posible → pareja manual; la rechaza → fuera/espera y línea que falta', () {
      final si = r.confirmarPosible('L6');
      expect(si.parejaDe('L6')!.como, ComoVinculo.manual);
      expect(si.parejaDe('L6')!.diferencia, -7500);
      expect(si.posibles, isEmpty);
      expect(si.sinParejaDe('L6'), isNull);
      final no = r.rechazarPosible(
        'L6',
        fechaDelMovimiento: Fecha(2027, 1, 7),
        corte: corte,
      );
      expect(no.posibles, isEmpty);
      expect(no.sinParejaDe('L6')!.resultado, ResultadoVinculo.fuera);
      expect(no.lineasFaltantes.toSet(), {'x5', 'x6'});
    });
  });

  group('CE8 · la diferencia explicada', () {
    test('Δ = 650,000 − 610,501 = 39,499 y se explica exacto', () {
      final movs = comparablesDelEscenario();
      final lineas = lineasDelEscenario();
      final r = _em(movs, lineas);
      final e = explicarDiferencia(
        limiteDisponibleDelEstado: 650000,
        disponibleDelLibroAlCorte: 610501,
        corte: corte,
        movimientos: movs,
        lineas: lineas,
        resultado: r,
      );
      expect(e.delta, 39499);
      expect(e.libroNoSale, 59999); // L4 40,000 + L7 19,999
      expect(e.estadoNoEsta, 13000);
      expect(e.diferenciasDeImporte, -7500);
      expect(e.explicado, 39499);
      expect(e.residuo, 0);
      // Confirmar la posible no cambia la explicación.
      final c = explicarDiferencia(
        limiteDisponibleDelEstado: 650000,
        disponibleDelLibroAlCorte: 610501,
        corte: corte,
        movimientos: movs,
        lineas: lineas,
        resultado: r.confirmarPosible('L6'),
      );
      expect(c.residuo, 0);
      // Rechazarla tampoco (el movimiento y la línea pasan a sus grupos).
      final no = explicarDiferencia(
        limiteDisponibleDelEstado: 650000,
        disponibleDelLibroAlCorte: 610501,
        corte: corte,
        movimientos: movs,
        lineas: lineas,
        resultado: r.rechazarPosible(
          'L6',
          fechaDelMovimiento: Fecha(2027, 1, 7),
          corte: corte,
        ),
      );
      expect(no.residuo, 0);
    });

    test('lo que no cuadra queda como residuo y no se inventa una causa', () {
      final movs = comparablesDelEscenario();
      final lineas = lineasDelEscenario();
      final e = explicarDiferencia(
        limiteDisponibleDelEstado: 650000,
        disponibleDelLibroAlCorte: 600000,
        corte: corte,
        movimientos: movs,
        lineas: lineas,
        resultado: _em(movs, lineas),
      );
      expect(e.delta, 50000);
      expect(e.residuo, 50000 - 39499);
    });

    test('el disponible del libro al corte sale de la fórmula de D35 mirada en esa fecha', () {
      final d = datos(
        extra: [
          mov(
            TipoMovimiento.apertura,
            tarjeta,
            apertura,
            500000,
            fecha: Fecha(2026, 11, 2),
            id: 'ap-t',
          ),
          ...comprasDelEscenario(),
          compra(30000, Fecha(2027, 1, 20), id: 'despues'),
        ],
      );
      // Límite 2,000,000 − (500,000 + L1..L7 = 362,549) = 1,137,451; lo de
      // después del corte no cuenta.
      expect(disponibleDelLibroAlCorte(d, deudaId, corte), 1137451);
    });
  });

  group('CE9 · fronteras de fecha', () {
    test('11/ene (C − 3) sin pareja es fuera; 12/ene es en espera', () {
      final r = _em([
        _c('a', Fecha(2027, 1, 11), 10000),
        _c('b', Fecha(2027, 1, 12), 10000),
      ], const []);
      expect(r.sinParejaDe('a')!.resultado, ResultadoVinculo.fuera);
      expect(r.sinParejaDe('b')!.resultado, ResultadoVinculo.enEspera);
    });

    test('con 3 días de diferencia empareja; con 4 (importe exacto) es débil y no alerta', () {
      final tres = _em(
        [_c('a', Fecha(2027, 1, 5), 10000)],
        [_l('x', Fecha(2027, 1, 8), 10000)],
      );
      expect(tres.parejaDe('a')!.como, ComoVinculo.tolerancia);
      final cuatro = _em(
        [_c('a', Fecha(2027, 1, 5), 10000)],
        [_l('x', Fecha(2027, 1, 9), 10000)],
      );
      expect(cuatro.parejaDe('a')!.como, ComoVinculo.debil);
      expect(cuatro.fuera, isEmpty);
      expect(cuatro.lineasFaltantes, isEmpty);
    });

    test('un pago empareja con 5 días; con 6 es débil', () {
      final cinco = _em(
        [_c('p', Fecha(2027, 1, 5), 50000, tipo: TipoComparable.pago)],
        [_l('x', Fecha(2027, 1, 10), -50000)],
      );
      expect(cinco.parejaDe('p')!.como, ComoVinculo.tolerancia);
      final seis = _em(
        [_c('p', Fecha(2027, 1, 5), 50000, tipo: TipoComparable.pago)],
        [_l('x', Fecha(2027, 1, 11), -50000)],
      );
      expect(seis.parejaDe('p')!.como, ComoVinculo.debil);
    });

    test('la dirección importa: un pago no empareja con un cargo del mismo importe', () {
      final r = _em(
        [_c('p', Fecha(2027, 1, 5), 50000, tipo: TipoComparable.pago)],
        [_l('x', Fecha(2027, 1, 5), 50000)],
      );
      expect(r.parejas, isEmpty);
      expect(r.lineasFaltantes, ['x']);
      expect(r.sinParejaDe('p')!.resultado, ResultadoVinculo.fuera);
    });

    test('un reembolso empareja con la línea de signo contrario y la tolerancia de una compra', () {
      final r = _em(
        [_c('r', Fecha(2027, 1, 5), 3000, tipo: TipoComparable.reembolso)],
        [_l('x', Fecha(2027, 1, 8), -3000)],
      );
      expect(r.parejaDe('r')!.como, ComoVinculo.tolerancia);
    });

    test('el débil solo toma líneas del periodo', () {
      final r = _em(
        [_c('a', Fecha(2026, 12, 1), 10000)],
        [_l('x', Fecha(2027, 1, 10), 10000)],
      );
      expect(r.parejaDe('a')!.como, ComoVinculo.debil);
      final fuera = emparejarEstadoDeCuenta(
        corte: corte,
        desde: Fecha(2027, 1, 10),
        movimientos: [_c('a', Fecha(2026, 12, 1), 10000)],
        lineas: [_l('x', Fecha(2027, 1, 10), 10000)],
      );
      // La línea del 10/ene no está en (10/ene, 14/ene]: no es débil.
      expect(fuera.parejaDe('a'), isNull);
    });

    test(
      'caso 14: en espera marcado que el estado trae con 4 días de diferencia',
      () {
        final r = _em(
          [_c('a', Fecha(2027, 1, 12), 10000)],
          [_l('x', Fecha(2027, 1, 14), 10000), _l('y', Fecha(2027, 1, 14), 99)],
        );
        expect(r.parejaDe('a')!.como, ComoVinculo.tolerancia);
      },
    );
  });

  group('CE10 · uno a uno y posible duplicado', () {
    test('dos compras de 100.00 el 05/ene y una línea: una conciliada y la otra fuera con la pista', () {
      final r = _em(
        [_c('a', Fecha(2027, 1, 5), 10000), _c('b', Fecha(2027, 1, 5), 10000)],
        [_l('x', Fecha(2027, 1, 5), 10000)],
      );
      expect(r.parejas, hasLength(1));
      expect(r.parejas.single.movimientoId, 'a'); // menor id
      final s = r.sinParejaDe('b')!;
      expect(s.resultado, ResultadoVinculo.fuera);
      expect(s.posibleDuplicado, isTrue);
    });

    test('dos compras iguales y ninguna línea no son duplicados entre sí', () {
      final r = _em([
        _c('a', Fecha(2027, 1, 5), 10000),
        _c('b', Fecha(2027, 1, 5), 10000),
      ], const []);
      expect(r.sinParejaDe('a')!.posibleDuplicado, isFalse);
      expect(r.sinParejaDe('b')!.posibleDuplicado, isFalse);
    });

    test(
      'dos líneas y un movimiento: una empareja y la otra falta en la app',
      () {
        final r = _em(
          [_c('a', Fecha(2027, 1, 5), 10000)],
          [
            _l('x', Fecha(2027, 1, 5), 10000),
            _l('y', Fecha(2027, 1, 5), 10000),
          ],
        );
        expect(r.parejas, hasLength(1));
        expect(r.lineasFaltantes, hasLength(1));
        expect(r.fuera, isEmpty);
      },
    );
  });

  group('CE11 · desempate', () {
    test('gana la fecha más cercana', () {
      final r = _em(
        [
          _c('lejos', Fecha(2027, 1, 3), 10000),
          _c('cerca', Fecha(2027, 1, 5), 10000),
        ],
        [_l('x', Fecha(2027, 1, 6), 10000)],
      );
      expect(r.parejaDe('cerca')!.lineaId, 'x');
      expect(r.parejaDe('lejos'), isNull);
    });

    test('con empate de fecha gana el comercio más parecido', () {
      final r = _em(
        [
          _c('a', Fecha(2027, 1, 5), 10000, comercio: 'Papelería Ejemplo'),
          _c('b', Fecha(2027, 1, 5), 10000, comercio: 'Fonda Ejemplo'),
        ],
        [_l('x', Fecha(2027, 1, 5), 10000, texto: 'FONDA EJEMPLO 0000 CDMX')],
      );
      expect(r.parejaDe('b'), isNotNull);
      expect(r.parejaDe('a'), isNull);
    });

    test('con todo empatado gana el menor id, y siempre el mismo', () {
      for (final orden in [
        ['a', 'b'],
        ['b', 'a'],
      ]) {
        final r = _em(
          [for (final id in orden) _c(id, Fecha(2027, 1, 5), 10000)],
          [_l('x', Fecha(2027, 1, 5), 10000)],
        );
        expect(r.parejas.single.movimientoId, 'a');
      }
    });

    test('el comercio nunca es obligatorio en la pasada exacta', () {
      final r = _em(
        [_c('a', Fecha(2027, 1, 5), 10000, comercio: 'Tienda Ejemplo')],
        [_l('x', Fecha(2027, 1, 5), 10000, texto: 'CARGO 0000 REF 99')],
      );
      expect(r.parejaDe('a')!.como, ComoVinculo.exacto);
    });
  });

  group('Pasada 3 · posible con diferencia', () {
    test('más de 20 % no se propone', () {
      final r = _em(
        [_c('a', Fecha(2027, 1, 5), 10000, comercio: 'Fonda Ejemplo')],
        [_l('x', Fecha(2027, 1, 5), 12001, texto: 'FONDA EJEMPLO')],
      );
      expect(r.posibles, isEmpty);
    });

    test('exactamente 20 % sí; sin comercio parecido no', () {
      final si = _em(
        [_c('a', Fecha(2027, 1, 5), 10000, comercio: 'Fonda Ejemplo')],
        [_l('x', Fecha(2027, 1, 5), 12000, texto: 'FONDA EJEMPLO')],
      );
      expect(si.posibles, hasLength(1));
      final no = _em(
        [_c('a', Fecha(2027, 1, 5), 10000, comercio: 'Fonda Ejemplo')],
        [_l('x', Fecha(2027, 1, 5), 11000, texto: 'OTRO COMERCIO')],
      );
      expect(no.posibles, isEmpty);
      expect(no.sinParejaDe('a')!.resultado, ResultadoVinculo.fuera);
    });

    test('mientras no se decida el movimiento queda en espera, no fuera', () {
      final r = _em(
        [_c('a', Fecha(2027, 1, 5), 10000, comercio: 'Fonda Ejemplo')],
        [_l('x', Fecha(2027, 1, 5), 11500, texto: 'FONDA EJEMPLO')],
      );
      expect(r.sinParejaDe('a')!.resultado, ResultadoVinculo.enEspera);
      expect(r.fuera, isEmpty);
    });
  });

  group('CE21 · falsos positivos', () {
    test('seis comparables y cuatro fuera: no parece confiable y no avisa', () {
      final c = ConfiabilidadDeCorte(
        comparables: 6,
        fuera: 4,
        parametros: parametrosDeConciliacion,
      );
      expect(c.confiable, isFalse);
      expect(
        avisosDeConciliacion(
          deudaId: deudaId,
          corte: corte,
          limitePago: limitePago,
          hoy: Fecha(2027, 1, 17),
          conciliadoEl: Fecha(2027, 1, 16),
          fueraSinResolver: 4,
          lineasSinCapturar: 0,
          confiable: c.confiable,
        ),
        isEmpty,
      );
    });

    test('la mitad exacta o menos de seis comparables sí es confiable', () {
      expect(
        ConfiabilidadDeCorte(
          comparables: 6,
          fuera: 3,
          parametros: parametrosDeConciliacion,
        ).confiable,
        isTrue,
      );
      expect(
        ConfiabilidadDeCorte(
          comparables: 5,
          fuera: 5,
          parametros: parametrosDeConciliacion,
        ).confiable,
        isTrue,
      );
    });

    test('la confiabilidad sale de los vínculos del corte (y no cambia al resolver)', () {
      VinculoEstadoCuenta v(
        String m,
        ResultadoVinculo r, {
        ComoVinculo c = ComoVinculo.marcadoPorPersona,
      }) => VinculoEstadoCuenta(
        id: 'v-$m-${r.clave}',
        libroId: libroId,
        deudaId: deudaId,
        fechaCorte: corte,
        movimientoId: m,
        resultado: r,
        como: c,
        registradoPor: 'ana',
        registradoEn: DateTime.utc(2027, 1, 16),
      );
      final d = datos(
        vinculos: [
          for (final m in ['1', '2', '3', '4']) v(m, ResultadoVinculo.fuera),
          v('5', ResultadoVinculo.conciliado, c: ComoVinculo.manual),
          v('6', ResultadoVinculo.conciliado, c: ComoVinculo.manual),
          // Se resolvió uno después.
          v('1', ResultadoVinculo.resuelto, c: ComoVinculo.revisadoOk),
        ],
      );
      final c = confiabilidadDelCorte(d, deudaId, corte);
      expect(c.comparables, 6);
      expect(c.fuera, 4);
      expect(c.confiable, isFalse);
    });
  });
}
