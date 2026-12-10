import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

import 'ayuda_estado_cuenta.dart';

final registro = RegistroDeLectores.predeterminado();

AnalisisDeEstadoCuenta analizar(DocumentoDeTexto doc) => registro.analizar(doc);

FragmentoDeTexto f(String t, double x, double y, {double? ancho}) =>
    FragmentoDeTexto(t, x: x, y: y, ancho: ancho);

/// Una plantilla mínima para probar solo la geometría.
const fichaMini = FichaDePlantilla(
  emisor: 'mini',
  producto: 'tarjeta',
  version: 1,
  anclas: [FraseAncla('emisor', 'Banco Mini')],
  bloques: [
    EncabezadoDeBloque('b1', 'Resumen'),
    EncabezadoDeBloque('b2', 'Detalle', obligatorio: false),
  ],
  etiquetasDeCuenta: [],
  campos: [
    CampoDeFicha(
      CampoEstadoCuenta.totalAPagar,
      bloque: 'b1',
      etiquetas: ['Total a pagar'],
      tipo: TipoDeValor.importe,
      obligatorio: false,
    ),
    CampoDeFicha(
      CampoEstadoCuenta.pagoMinimo,
      bloque: 'b1',
      etiquetas: ['Pago mínimo'],
      tipo: TipoDeValor.importe,
      obligatorio: false,
    ),
  ],
);

EstadoCuentaLeido leerMini(List<FragmentoDeTexto> fragmentos) {
  final doc = DocumentoDeTexto.desdeFragmentos([
    [f('Banco Mini', 40, 10), f('Resumen', 40, 30), ...fragmentos],
  ]);
  return const LectorPorFicha(fichaMini).leer(doc).estado;
}

void main() {
  group('Estado ficticio completo (EC3)', () {
    final analisis = analizar(armarEstadoFicticio());
    final e = analisis.estado!;

    test('se reconoce la plantilla y se puede guardar', () {
      expect(analisis.error, isNull);
      expect(e.plantilla, 'banco_ejemplo/tarjeta@1');
      expect(e.emisor, 'banco_ejemplo');
      expect(analisis.bloqueos, isEmpty);
      expect(analisis.puedeGuardar, isTrue);
    });

    test('produce exactamente las cifras de la sección 10.1 (EC3)', () {
      expect(e.fechaCorte, Fecha(2027, 1, 14));
      expect(e.periodoDesde, Fecha(2026, 12, 15));
      expect(e.fechaLimitePago, Fecha(2027, 2, 3));
      expect(e.terminacion, '0000');
      expect(e.totalAPagar, 898000);
      expect(e.pagoMinimo, 45000);
      expect(e.pagoMinimoConMsi, 145000);
      expect(e.saldoTotal, 898000);
      expect(e.interesesOrdinarios, 20000);
      expect(e.cargosParaGuardar, 38000); // comisiones + IVA
      expect(e.iva, 8000);
      expect(e.limiteCredito, 3000000);
      expect(e.limiteDisponible, 1442000);
      expect(e.catPb, 7840);
      expect(e.tasaOrdinariaPb, 5200);
    });

    test('lee el resto de B1, B2 y B5', () {
      expect(e.comprasAMesesSaldo, 660000);
      expect(e.interesesComisionesIvaB1, 58000);
      expect(e.saldoUtilizado, 1558000);
      expect(e.saldoAnterior, 800000);
      expect(e.pagos, 300000);
      expect(e.ajustes, 10000);
      expect(e.compras, 250000);
      expect(e.retiros, 0);
      expect(e.mensualidades, 100000);
      expect(e.subtotal, 840000);
      expect(e.comisiones, 30000);
      expect(e.tasaMoratoriaPb, 7800);
      expect(e.saldoPromedioDiario, 790000);
      expect(e.pagoParaSaldarEn12Meses, 85000);
      expect(e.mesesPagandoSoloElMinimo, 38);
    });

    test('lo que el PDF no trae queda nulo y no bloquea (R10)', () {
      expect(e.pagosDiferidos, isNull);
      expect(e.baseDeIntereses, isNull);
      final faltantes = analisis.lectura!.problemas.map((p) => p.campo).toSet();
      expect(faltantes, {
        CampoEstadoCuenta.pagosDiferidos,
        CampoEstadoCuenta.baseDeIntereses,
      });
      expect(analisis.lectura!.bloqueantes, isEmpty);
    });

    test('un opcional presente sí se lee', () {
      final conExtras = analizar(
        armarEstadoFicticio(
          importes: {'pagos_diferidos': 50000, 'base_intereses': 785000},
        ),
      );
      expect(conExtras.estado!.pagosDiferidos, 50000);
      expect(conExtras.estado!.baseDeIntereses, 785000);
      expect(conExtras.lectura!.problemas, isEmpty);
    });

    test(
      'los bloques se parten por sus encabezados, también entre páginas',
      () {
        expect(analisis.lectura!.lineasPorBloque, {
          'cabecera': 7,
          'b1': 10,
          'b2': 13, // 11 renglones + el encabezado repetido de la página 2
          'b3': 7,
          'b4': 3,
          'b5': 6,
        });
      },
    );

    test('el estado no es un cálculo: el mínimo con MSI no se inventa', () {
      final sinMsi = analizar(
        armarEstadoFicticio(sinFila: {'pago_minimo_msi'}),
      );
      expect(sinMsi.estado!.pagoMinimoConMsi, isNull);
      expect(sinMsi.puedeGuardar, isTrue);
    });
  });

  group('Lectura por geometría (EC11)', () {
    final esperado = analizar(armarEstadoFicticio()).estado!.toMapa();

    test('otro orden de lectura de los fragmentos lee lo mismo', () {
      final a = analizar(armarEstadoFicticio(barajar: true));
      expect(a.puedeGuardar, isTrue);
      expect(a.estado!.toMapa(), esperado);
    });

    test('espacios, NBSP, mayúsculas y tildes distintas leen lo mismo', () {
      final a = analizar(armarEstadoFicticio(tipografiaRara: true));
      expect(a.error, isNull);
      expect(a.estado!.toMapa(), esperado);
    });

    test('ambas cosas a la vez', () {
      final a = analizar(
        armarEstadoFicticio(barajar: true, tipografiaRara: true),
      );
      expect(a.puedeGuardar, isTrue);
      expect(a.estado!.toMapa(), esperado);
    });

    test('el valor a la derecha de la etiqueta', () {
      final e = leerMini([f('Total a pagar', 40, 60), f('1,000.00', 300, 60)]);
      expect(e.totalAPagar, 100000);
    });

    test('la etiqueta partida en varios fragmentos y con dos puntos', () {
      final e = leerMini([
        f('Total', 40, 60),
        f('a', 75, 60),
        f('pagar:', 85, 60),
        f(r'$', 300, 60),
        f('1,000.00', 312, 60),
      ]);
      expect(e.totalAPagar, 100000);
    });

    test('el valor en la línea de abajo, en la misma columna', () {
      final alineadoIzquierda = leerMini([
        f('Total a pagar', 40, 60),
        f('1,000.00', 42, 74),
      ]);
      expect(alineadoIzquierda.totalAPagar, 100000);
      // Importe alineado a la derecha, apenas debajo del final de la etiqueta.
      final alineadoDerecha = leerMini([
        f('Total a pagar', 40, 60, ancho: 65),
        f('1,000.00', 80, 74, ancho: 40),
      ]);
      expect(alineadoDerecha.totalAPagar, 100000);
    });

    test('abajo pero en otra columna: campo no encontrado, no se adivina', () {
      final e = leerMini([
        f('Total a pagar', 40, 60, ancho: 65),
        f('1,000.00', 300, 74),
      ]);
      expect(e.totalAPagar, isNull);
    });

    test('demasiado abajo: campo no encontrado', () {
      final e = leerMini([f('Total a pagar', 40, 60), f('1,000.00', 40, 130)]);
      expect(e.totalAPagar, isNull);
    });

    test('no toma el renglón de la etiqueta de abajo', () {
      final e = leerMini([
        f('Pago mínimo', 40, 60),
        f('Total a pagar', 40, 74),
        f('1,000.00', 300, 74),
      ]);
      expect(e.pagoMinimo, isNull);
      expect(e.totalAPagar, 100000);
    });

    test('dos columnas en la misma línea', () {
      final e = leerMini([
        f('Total a pagar', 40, 60),
        f('1,000.00', 150, 60),
        f('Pago mínimo', 300, 60),
        f('50.00', 400, 60),
      ]);
      expect(e.totalAPagar, 100000);
      expect(e.pagoMinimo, 5000);
    });

    test('una etiqueta repetida: usa la que sí tiene un valor legible', () {
      final e = leerMini([
        f('Total a pagar', 40, 60),
        f('(ver anexo)', 300, 60),
        f('Total a pagar', 40, 90),
        f('2,000.00', 300, 90),
      ]);
      expect(e.totalAPagar, 200000);
    });

    test('la etiqueta solo vale dentro de su bloque', () {
      final doc = DocumentoDeTexto.desdeFragmentos([
        [
          f('Banco Mini', 40, 10),
          f('Resumen', 40, 30),
          f('Detalle', 40, 100),
          f('Total a pagar', 40, 120),
          f('9,999.00', 300, 120),
        ],
      ]);
      final e = const LectorPorFicha(fichaMini).leer(doc).estado;
      expect(e.totalAPagar, isNull);
    });

    test('un importe mal formado no se lee (EC7)', () {
      final e = leerMini([f('Total a pagar', 40, 60), f('1.000,00', 300, 60)]);
      expect(e.totalAPagar, isNull);
    });
  });

  group('Disponible negativo, sobregiro (EC6)', () {
    final sobregiro = armarEstadoFicticio(
      importes: {'limite_credito': 1000000, 'disp': -558000},
    );

    test('se lee con signo, C8 cuadra y se puede guardar', () {
      final a = analizar(sobregiro);
      expect(a.estado!.limiteDisponible, -558000);
      expect(a.cuadres!.cuadre(IdCuadre.c8)!.cumple, isTrue);
      expect(a.puedeGuardar, isTrue);
      expect(a.advertencias, contains(AdvertenciaEstadoCuenta.sobregiro));
    });

    test(
      'el signo al final también se lee negativo y no se recorta a cero',
      () {
        final a = analizar(
          armarEstadoFicticio(
            importes: {'limite_credito': 1000000},
            textos: {'disp': '5,580.00-'},
          ),
        );
        expect(a.estado!.limiteDisponible, -558000);
        expect(a.estado!.limiteDisponible, isNot(0));
        expect(a.puedeGuardar, isTrue);
      },
    );
  });

  group('Una cuenta, una moneda (EC12)', () {
    test('dos cuentas en el mismo PDF no se importan', () {
      final a = analizar(
        armarEstadoFicticio(cuentaPaginaDos: '4321 8765 1098 7777'),
      );
      expect(a.error, const ErrorEstadoCuenta('varias_cuentas'));
      expect(a.estado, isNull);
      expect(a.puedeGuardar, isFalse);
      expect(a.error!.mensaje, contains('más de una cuenta'));
    });

    test('la misma cuenta repetida en cada página es una sola', () {
      final a = analizar(armarEstadoFicticio());
      expect(a.error, isNull);
    });

    test('otra moneda no se importa', () {
      for (final otra in ['Dólares americanos', 'USD', 'Euros']) {
        final a = analizar(armarEstadoFicticio(monedaTexto: otra));
        expect(
          a.error,
          const ErrorEstadoCuenta('moneda_no_admitida'),
          reason: otra,
        );
        expect(a.puedeGuardar, isFalse);
      }
    });

    test('pesos en cualquier forma admitida', () {
      for (final pesos in [
        'PESOS MEXICANOS',
        'MXN',
        'Moneda nacional',
        'pesos',
      ]) {
        expect(
          analizar(armarEstadoFicticio(monedaTexto: pesos)).puedeGuardar,
          isTrue,
          reason: pesos,
        );
      }
    });

    test(
      'si el PDF no declara la moneda se asume pesos con una advertencia',
      () {
        final a = analizar(armarEstadoFicticio(sinMoneda: true));
        expect(a.puedeGuardar, isTrue);
        expect(
          a.advertencias,
          contains(AdvertenciaEstadoCuenta.monedaNoDeclarada),
        );
      },
    );
  });

  group('Campos obligatorios y forma', () {
    test('sin el total a pagar: no se guarda', () {
      final a = analizar(armarEstadoFicticio(sinFila: {'total_a_pagar'}));
      expect(a.puedeGuardar, isFalse);
      expect(
        a.bloqueos.map((e) => e.codigoCompleto),
        contains('campo_no_encontrado:total_a_pagar'),
      );
      expect(
        a.cuadres!.cuadre(IdCuadre.c1)!.estado,
        EstadoDeCuadre.noEvaluable,
      );
    });

    test('un importe ilegible en un obligatorio bloquea', () {
      final a = analizar(armarEstadoFicticio(textos: {'pagos': '3.000,00'}));
      expect(a.puedeGuardar, isFalse);
      expect(
        a.bloqueos.map((e) => e.codigoCompleto),
        contains('campo_no_encontrado:pagos'),
      );
    });

    test('terminación de 3 dígitos rompe V3', () {
      final a = analizar(armarEstadoFicticio(textos: {'cuenta': '000'}));
      expect(a.estado!.terminacion, '000');
      expect(a.validaciones, [const FallaDeValidacion('V3', 'terminacion')]);
      expect(a.puedeGuardar, isFalse);
    });

    test('fecha límite anterior al corte rompe V1', () {
      final a = analizar(
        armarEstadoFicticio(textos: {'fecha_limite': '10-ENE-2027'}),
      );
      expect(a.validaciones, [const FallaDeValidacion('V1')]);
      expect(a.puedeGuardar, isFalse);
    });

    test('una fecha ilegible no se adivina', () {
      final a = analizar(
        armarEstadoFicticio(textos: {'fecha_corte': '14/01/2027'}),
      );
      expect(a.estado!.fechaCorte, isNull);
      expect(a.puedeGuardar, isFalse);
    });
  });

  group('Lista blanca y errores sin datos (R5, R6, EC13, EC21)', () {
    /// Todo el texto que sale del análisis hacia la pantalla, el servidor o la
    /// bitácora.
    String todoLoQueSale(AnalisisDeEstadoCuenta a) => [
      a.toString(),
      a.reporte.aTexto(),
      a.reporte.toString(),
      a.error?.toString() ?? '',
      a.error?.mensaje ?? '',
      for (final b in a.bloqueos) ...[
        b.toString(),
        b.mensaje,
        b.codigoCompleto,
      ],
      for (final adv in a.advertencias) ...[adv.codigo, adv.mensaje],
      for (final c in a.cuadres?.cuadres ?? <CuadreEstadoCuenta>[]) ...[
        c.toString(),
        c.id.descripcion,
      ],
      for (final v in a.validaciones) v.toString(),
      a.estado?.toString() ?? '',
      a.lectura?.toString() ?? '',
      for (final p in a.lectura?.problemas ?? <ProblemaDeLectura>[])
        p.toString(),
      if (a.estado != null) ...[
        a.estado!.huellaCanonica,
        a.estado!.toMapa().entries.map((e) => '${e.key}=${e.value}').join(';'),
      ],
    ].join('\n');

    final casos = <String, DocumentoDeTexto>{
      'ficticio': armarEstadoFicticio(),
      'iva distinto': armarEstadoFicticio(importes: {'iva': 9000}),
      'importe ilegible': armarEstadoFicticio(textos: {'pagos': '3.000,00'}),
      'dos cuentas': armarEstadoFicticio(
        cuentaPaginaDos: '4321 8765 1098 7777',
      ),
      'dólares': armarEstadoFicticio(monedaTexto: 'Dólares americanos'),
      'ancla renombrada': armarEstadoFicticio(
        renombres: {'a_emisor': 'BANCO MUESTRA'},
      ),
      'sin fecha': armarEstadoFicticio(sinFila: {'fecha_corte'}),
    };

    for (final entrada in casos.entries) {
      test(
        'no aparece nada personal ni ningún texto del PDF: ${entrada.key}',
        () {
          final salida = todoLoQueSale(analizar(entrada.value));
          for (final secreto in [
            titularInventado,
            domicilioInventado,
            rfcInventado,
            cuentaCompletaInventada,
            '1234 5678',
            '9012',
            'Calle Inventada',
          ]) {
            expect(salida, isNot(contains(secreto)), reason: secreto);
          }
          // Tampoco ningún renglón del PDF que traiga cifras.
          for (final linea in entrada.value.lineas) {
            for (final fr in linea.fragmentos) {
              if (fr.texto.length >= 6 && RegExp(r'\d').hasMatch(fr.texto)) {
                expect(salida, isNot(contains(fr.texto)), reason: fr.texto);
              }
            }
          }
          // Ni un solo importe con formato de dinero.
          expect(RegExp(r'\d,\d{3}\.\d{2}').hasMatch(salida), isFalse);
        },
      );
    }

    test(
      'la terminación de 4 dígitos es lo único de la cuenta que sobrevive',
      () {
        final e = analizar(armarEstadoFicticio()).estado!;
        expect(e.terminacion, '0000');
        expect(e.terminacion!.length, 4);
        final valores = e.toMapa().values.map((v) => '$v').join('|');
        expect(valores, isNot(contains('1234')));
      },
    );
  });
}
