import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

import 'ayuda_estado_cuenta.dart';

final registro = RegistroDeLectores.predeterminado();

/// El estado ficticio de la sección 10.1 armado directo, con cambios.
EstadoCuentaLeido ficticio([
  Map<CampoEstadoCuenta, Object?> cambios = const {},
]) {
  final valores = <CampoEstadoCuenta, Object?>{
    CampoEstadoCuenta.terminacion: '0000',
    CampoEstadoCuenta.periodoDesde: Fecha(2026, 12, 15),
    CampoEstadoCuenta.fechaCorte: Fecha(2027, 1, 14),
    CampoEstadoCuenta.fechaLimitePago: Fecha(2027, 2, 3),
    CampoEstadoCuenta.totalAPagar: 898000,
    CampoEstadoCuenta.pagoMinimo: 45000,
    CampoEstadoCuenta.pagoMinimoConMsi: 145000,
    CampoEstadoCuenta.limiteCredito: 3000000,
    CampoEstadoCuenta.comprasAMesesSaldo: 660000,
    CampoEstadoCuenta.interesesComisionesIvaB1: 58000,
    CampoEstadoCuenta.saldoUtilizado: 1558000,
    CampoEstadoCuenta.limiteDisponible: 1442000,
    CampoEstadoCuenta.saldoAnterior: 800000,
    CampoEstadoCuenta.pagos: 300000,
    CampoEstadoCuenta.ajustes: 10000,
    CampoEstadoCuenta.compras: 250000,
    CampoEstadoCuenta.retiros: 0,
    CampoEstadoCuenta.mensualidades: 100000,
    CampoEstadoCuenta.subtotal: 840000,
    CampoEstadoCuenta.comisiones: 30000,
    CampoEstadoCuenta.interesesOrdinarios: 20000,
    CampoEstadoCuenta.iva: 8000,
    CampoEstadoCuenta.saldoTotal: 898000,
    CampoEstadoCuenta.catPb: 7840,
    CampoEstadoCuenta.tasaOrdinariaPb: 5200,
    ...cambios,
  }..removeWhere((_, v) => v == null);
  return EstadoCuentaLeido.desdeValores(
    plantilla: 'banco_ejemplo/tarjeta@1',
    emisor: 'banco_ejemplo',
    valores: {for (final e in valores.entries) e.key: e.value!},
  );
}

Set<String> fallidos(EvaluacionDeCuadres ev) =>
    ev.fallidos.map((c) => c.id.codigo).toSet();

void main() {
  group('Cuadres del ficticio (EC4)', () {
    test('C1, C2, C3, C7 y C8 cumplen', () {
      final ev = cuadrarEstadoCuenta(ficticio());
      expect(ev.cuadres.map((c) => c.id), cuadresDeFase1);
      expect(ev.cumpleTodos, isTrue);
      expect(ev.fallidos, isEmpty);
      expect(ev.noEvaluables, isEmpty);
      expect(ev.bloqueos, isEmpty);
    });

    test('cada cuadre compara las dos cifras que dice la especificación', () {
      final ev = cuadrarEstadoCuenta(ficticio());
      // C1: tot = sub + int + cms + iva = 8400 + 200 + 300 + 80.
      expect(ev.cuadre(IdCuadre.c1)!.impreso, 898000);
      expect(ev.cuadre(IdCuadre.c1)!.calculado, 898000);
      // C3: sub = ant − pag − aju + com + ret + mens.
      expect(ev.cuadre(IdCuadre.c3)!.impreso, 840000);
      expect(ev.cuadre(IdCuadre.c3)!.calculado, 840000);
      // C7: util = sub + rest + cargos = 8400 + 6600 + 580.
      expect(ev.cuadre(IdCuadre.c7)!.calculado, 1558000);
      // C8: disp = lim − util = 30000 − 15580.
      expect(ev.cuadre(IdCuadre.c8)!.calculado, 1442000);
    });

    test('sin tolerancia: un centavo de diferencia no cuadra', () {
      final ev = cuadrarEstadoCuenta(
        ficticio({CampoEstadoCuenta.totalAPagar: 898001}),
      );
      expect(fallidos(ev), {'C1'});
      expect(ev.cuadre(IdCuadre.c1)!.impreso, 898001);
      expect(ev.cuadre(IdCuadre.c1)!.calculado, 898000);
    });

    test('C4, C5 y C6 existen pero no se evalúan en la Fase 1', () {
      final ev = cuadrarEstadoCuenta(
        ficticio(),
        ids: [IdCuadre.c4, IdCuadre.c5, IdCuadre.c6],
      );
      expect(
        ev.cuadres.every((c) => c.estado == EstadoDeCuadre.noEvaluable),
        isTrue,
      );
      expect(IdCuadre.values.where((c) => c.enFase1).toList(), cuadresDeFase1);
    });

    test('cada cuadre trae su nombre en palabras', () {
      for (final id in IdCuadre.values) {
        expect(id.descripcion, isNotEmpty);
        expect(id.codigo, matches(RegExp(r'^C[1-8]$')));
      }
      expect(IdCuadre.c1.descripcion, contains('total a pagar'));
    });

    test('la forma de la plantilla decide el «saldo del periodo» de C7', () {
      // Una plantilla cuyo saldo del periodo fuera saldo total − cargos.
      final otraForma = FormaDeCuadre(
        (e) => e.saldoTotal! - e.interesesOrdinarios! - e.comisiones! - e.iva!,
      );
      expect(
        cuadrarEstadoCuenta(ficticio(), forma: otraForma).cumpleTodos,
        isTrue,
      );
      final rota = FormaDeCuadre((e) => 1);
      expect(fallidos(cuadrarEstadoCuenta(ficticio(), forma: rota)), {'C7'});
    });
  });

  group('Variantes del ficticio: rompen exactamente lo que dice (EC4)', () {
    /// Analiza el PDF ficticio con un cambio y devuelve los cuadres rotos.
    Set<String> rotos(Map<String, int> importes) {
      final a = registro.analizar(armarEstadoFicticio(importes: importes));
      expect(a.error, isNull);
      expect(a.puedeGuardar, isFalse, reason: 'debe bloquear $importes');
      for (final id in fallidos(a.cuadres!)) {
        expect(
          a.bloqueos.map((e) => e.codigoCompleto),
          contains('no_cuadra:$id'),
        );
      }
      return fallidos(a.cuadres!);
    }

    test('IVA distinto: C1 y C2 (y C7, que también suma el IVA)', () {
      // La especificación dice «rompe C1 y C2 a la vez»; como C7 define
      // cargos = int + cms + iva con los datos de B2, el IVA también lo rompe.
      expect(rotos({'iva': 9000}), {'C1', 'C2', 'C7'});
    });

    test('comisiones distintas: C1, C2 y C7', () {
      expect(rotos({'comisiones': 31000}), {'C1', 'C2', 'C7'});
    });

    test('límite disponible con otro importe: solo C8', () {
      expect(rotos({'disp': 1442100}), {'C8'});
    });

    test('total a pagar distinto: solo C1', () {
      expect(rotos({'total_a_pagar': 897000}), {'C1'});
    });

    test('saldo total distinto: solo C2', () {
      expect(rotos({'saldo_total': 899000}), {'C2'});
    });

    test('saldo anterior o pagos distintos: solo C3', () {
      expect(rotos({'saldo_anterior': 800100}), {'C3'});
      expect(rotos({'pagos': 301000}), {'C3'});
      expect(rotos({'ajustes': 0}), {'C3'});
      expect(rotos({'compras': 251000}), {'C3'});
      expect(rotos({'mensualidades': 90000}), {'C3'});
    });

    test('subtotal distinto: C1, C2, C3 y C7', () {
      expect(rotos({'subtotal': 840001}), {'C1', 'C2', 'C3', 'C7'});
    });

    test('compras a meses por pagar distintas: solo C7', () {
      expect(rotos({'rest': 650000}), {'C7'});
    });

    test('saldo utilizado distinto: C7 y C8', () {
      expect(rotos({'util': 1559000}), {'C7', 'C8'});
    });

    test('límite de crédito distinto: solo C8', () {
      expect(rotos({'limite_credito': 3100000}), {'C8'});
    });

    test('disponible negativo consistente: cuadra y se guarda (EC6)', () {
      final a = registro.analizar(
        armarEstadoFicticio(
          importes: {'limite_credito': 1000000, 'disp': -558000},
        ),
      );
      expect(a.cuadres!.cumpleTodos, isTrue);
      expect(a.puedeGuardar, isTrue);
    });
  });

  group('Un cuadre no evaluable bloquea (EC5, R9)', () {
    test('sin saldo anterior, C3 no cuenta como cumplido', () {
      final ev = cuadrarEstadoCuenta(
        ficticio({CampoEstadoCuenta.saldoAnterior: null}),
      );
      expect(ev.cuadre(IdCuadre.c3)!.estado, EstadoDeCuadre.noEvaluable);
      expect(ev.cuadre(IdCuadre.c3)!.cumple, isFalse);
      expect(ev.cumpleTodos, isFalse);
      expect(ev.bloqueos, [
        const ErrorEstadoCuenta('cuadre_no_evaluable', 'C3'),
      ]);
      // Los demás siguen evaluándose.
      expect(ev.cuadre(IdCuadre.c1)!.cumple, isTrue);
    });

    test('sin saldo anterior en el PDF: no se guarda', () {
      final a = registro.analizar(
        armarEstadoFicticio(sinFila: {'saldo_anterior'}),
      );
      expect(a.puedeGuardar, isFalse);
      final codigos = a.bloqueos.map((e) => e.codigoCompleto);
      expect(codigos, contains('cuadre_no_evaluable:C3'));
      expect(codigos, contains('campo_no_encontrado:saldo_anterior'));
    });

    test('sin ningún dato: todos no evaluables, ninguno cumple', () {
      const vacio = EstadoCuentaLeido(plantilla: 'p', emisor: 'e');
      final ev = cuadrarEstadoCuenta(vacio);
      expect(ev.noEvaluables, hasLength(5));
      expect(ev.cumpleTodos, isFalse);
    });

    test(
      'sin el límite de crédito no se evalúa C8 (el disponible no se inventa)',
      () {
        final ev = cuadrarEstadoCuenta(
          ficticio({CampoEstadoCuenta.limiteCredito: null}),
        );
        expect(ev.cuadre(IdCuadre.c8)!.estado, EstadoDeCuadre.noEvaluable);
      },
    );
  });

  group('Disponible negativo (EC6)', () {
    test('C8 cuadra con signo: disp = lim − util < 0', () {
      final e = ficticio({
        CampoEstadoCuenta.limiteCredito: 1000000,
        CampoEstadoCuenta.limiteDisponible: -558000,
      });
      final ev = cuadrarEstadoCuenta(e);
      expect(ev.cuadre(IdCuadre.c8)!.cumple, isTrue);
      expect(ev.cuadre(IdCuadre.c8)!.impreso, -558000);
      expect(e.limiteDisponible, -558000);
    });

    test('disponible negativo sin cuadrar con un cero no cuadra', () {
      final e = ficticio({
        CampoEstadoCuenta.limiteCredito: 1000000,
        CampoEstadoCuenta.limiteDisponible: 0,
      });
      expect(cuadrarEstadoCuenta(e).cuadre(IdCuadre.c8)!.cumple, isFalse);
    });
  });

  group('Validaciones de forma V1 a V3', () {
    test('el ficticio las cumple', () {
      expect(validarFormaEstadoCuenta(ficticio()), isEmpty);
    });

    test('V1: orden de fechas y fechas que faltan', () {
      expect(
        validarFormaEstadoCuenta(
          ficticio({CampoEstadoCuenta.fechaLimitePago: Fecha(2027, 1, 14)}),
        ),
        [const FallaDeValidacion('V1')],
        reason: 'la fecha límite debe ser posterior al corte',
      );
      expect(
        validarFormaEstadoCuenta(
          ficticio({CampoEstadoCuenta.periodoDesde: Fecha(2027, 1, 15)}),
        ),
        [const FallaDeValidacion('V1')],
        reason: 'el periodo no puede empezar después del corte',
      );
      expect(
        validarFormaEstadoCuenta(
          ficticio({CampoEstadoCuenta.periodoDesde: Fecha(2027, 1, 14)}),
        ),
        isEmpty,
        reason: 'un periodo de un solo día es válido',
      );
      expect(
        validarFormaEstadoCuenta(
          ficticio({CampoEstadoCuenta.fechaCorte: null}),
        ),
        [const FallaDeValidacion('V1')],
      );
    });

    test('V2: importes sin signo no pueden ser negativos', () {
      final fallas = validarFormaEstadoCuenta(
        ficticio({
          CampoEstadoCuenta.compras: -1,
          CampoEstadoCuenta.pagoMinimo: -45000,
          CampoEstadoCuenta.iva: -1,
        }),
      );
      expect(fallas.toSet(), {
        const FallaDeValidacion('V2', 'compras'),
        const FallaDeValidacion('V2', 'pago_minimo'),
        const FallaDeValidacion('V2', 'iva'),
      });
    });

    test('V2: el límite disponible, el saldo anterior y los ajustes sí admiten signo', () {
      final fallas = validarFormaEstadoCuenta(
        ficticio({
          CampoEstadoCuenta.limiteDisponible: -1,
          CampoEstadoCuenta.saldoAnterior: -1,
          CampoEstadoCuenta.ajustes: -1,
        }),
      );
      expect(fallas, isEmpty);
    });

    test('V3: la terminación son exactamente 4 dígitos', () {
      for (final mala in ['000', '00000', 'abcd', '']) {
        expect(
          validarFormaEstadoCuenta(
            ficticio({CampoEstadoCuenta.terminacion: mala}),
          ),
          [const FallaDeValidacion('V3', 'terminacion')],
          reason: '«$mala»',
        );
      }
      expect(
        validarFormaEstadoCuenta(
          ficticio({CampoEstadoCuenta.terminacion: null}),
        ),
        [const FallaDeValidacion('V3', 'terminacion')],
      );
    });

    test('el bloqueo de una validación es un código corto', () {
      expect(
        const FallaDeValidacion('V2', 'iva').bloqueo.codigoCompleto,
        'forma_invalida:V2:iva',
      );
      expect(
        const FallaDeValidacion('V1').bloqueo.codigoCompleto,
        'forma_invalida:V1',
      );
    });
  });

  group('Advertencias (no bloquean)', () {
    List<AdvertenciaEstadoCuenta> avisos(EstadoCuentaLeido e) =>
        advertenciasDeEstadoCuenta(e, cuadres: cuadrarEstadoCuenta(e));

    test('el ficticio solo avisa que los MSI ocupan límite (EC31)', () {
      expect(avisos(ficticio()), [AdvertenciaEstadoCuenta.msiOcupanLimite]);
    });

    test('sin saldo restante de meses no hay evidencia de MSI', () {
      final e = ficticio({
        CampoEstadoCuenta.comprasAMesesSaldo: 0,
        CampoEstadoCuenta.saldoUtilizado: 898000,
      });
      expect(
        avisos(e),
        isNot(contains(AdvertenciaEstadoCuenta.msiOcupanLimite)),
      );
    });

    test('si C7 no cuadra no se afirma que los MSI ocupan límite', () {
      final e = ficticio({CampoEstadoCuenta.saldoUtilizado: 1559000});
      expect(
        avisos(e),
        isNot(contains(AdvertenciaEstadoCuenta.msiOcupanLimite)),
      );
    });

    test('sobregiro', () {
      final e = ficticio({
        CampoEstadoCuenta.limiteCredito: 1000000,
        CampoEstadoCuenta.limiteDisponible: -558000,
      });
      expect(avisos(e), contains(AdvertenciaEstadoCuenta.sobregiro));
    });

    test('plausibilidad: mínimo, tasa, CAT, fecha límite lejana', () {
      final e = ficticio({
        CampoEstadoCuenta.pagoMinimo: 900000,
        CampoEstadoCuenta.tasaOrdinariaPb: 25000,
        CampoEstadoCuenta.catPb: 50000,
        CampoEstadoCuenta.fechaLimitePago: Fecha(2027, 4, 1),
      });
      expect(
        avisos(e),
        containsAll([
          AdvertenciaEstadoCuenta.minimoMayorQueTotal,
          AdvertenciaEstadoCuenta.tasaFueraDeRango,
          AdvertenciaEstadoCuenta.catFueraDeRango,
          AdvertenciaEstadoCuenta.fechaLimiteLejana,
        ]),
      );
      expect(
        avisos(ficticio()),
        isNot(contains(AdvertenciaEstadoCuenta.tasaFueraDeRango)),
      );
    });

    test('los umbrales de plausibilidad se pueden cambiar', () {
      final e = ficticio();
      final estricto = advertenciasDeEstadoCuenta(
        e,
        parametros: const ParametrosDePlausibilidad(
          tasaMaximaPb: 5000,
          catMaximoPb: 7000,
          diasMaximosHastaFechaLimite: 10,
        ),
      );
      expect(
        estricto,
        containsAll([
          AdvertenciaEstadoCuenta.tasaFueraDeRango,
          AdvertenciaEstadoCuenta.catFueraDeRango,
          AdvertenciaEstadoCuenta.fechaLimiteLejana,
        ]),
      );
    });

    test('los cargos de B1 distintos de los de B2', () {
      final e = ficticio({CampoEstadoCuenta.interesesComisionesIvaB1: 57000});
      expect(avisos(e), contains(AdvertenciaEstadoCuenta.cargosB1Distintos));
    });

    test('ninguna advertencia bloquea el guardado', () {
      final a = registro.analizar(
        armarEstadoFicticio(importes: {'pago_minimo': 900000}),
      );
      expect(
        a.advertencias,
        contains(AdvertenciaEstadoCuenta.minimoMayorQueTotal),
      );
      expect(a.puedeGuardar, isTrue);
    });

    test('cada advertencia trae una frase fija sin cifras', () {
      for (final a in AdvertenciaEstadoCuenta.values) {
        expect(a.mensaje, isNotEmpty);
        expect(a.mensaje, isNot(matches(RegExp(r'\d'))));
      }
    });
  });
}
