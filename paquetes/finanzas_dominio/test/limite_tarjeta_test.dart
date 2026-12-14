// Tarjeta al límite (criterios A1 a A13 de
// docs/specs/fase-8-finanzas-limite-y-totales.md). Datos inventados.
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

const libroId = 'libro-casa';
const banco = 'cta-banco';
const tarjeta = 'cta-tarjeta';
const apertura = 'cta-apertura';
const despensa = 'cta-despensa';
const intereses = 'cta-intereses';
const msiCuenta = 'cta-msi';

var _n = 0;
DateTime _t() => DateTime.utc(2026, 12, 1, 8).add(Duration(minutes: _n++));

Movimiento mov(
  TipoMovimiento tipo,
  String origen,
  String destino,
  int monto, {
  ViaCaptura via = ViaCaptura.manual,
  EstadoMovimiento estado = EstadoMovimiento.confirmado,
  String? categoriaId,
  String? anulaA,
  String? motivo,
}) => Movimiento(
  id: 'm${++_n}',
  tipo: tipo,
  fecha: Fecha(2026, 12, 9),
  registradoEn: _t(),
  cuentaOrigenId: origen,
  cuentaDestinoId: destino,
  monto: monto,
  realizadoPor: 'ana',
  via: via,
  estadoInicial: estado,
  categoriaId: categoriaId,
  anulaA: anulaA,
  motivo: motivo,
);

/// Una tarjeta con [limite] y [saldo], un MSI opcional ligado y lo que se
/// quiera agregar.
DatosFinanzas datos({
  int? limite = 3000000,
  int saldo = 0,
  int? msiPendiente,
  bool msiActivo = true,
  bool msiLigado = true,
  List<Movimiento> extra = const [],
  List<Categoria> categorias = const [],
}) {
  final cuentas = [
    const Cuenta(
      id: apertura,
      nombre: 'Apertura',
      tipo: TipoCuenta.apertura,
      libroId: libroId,
    ),
    const Cuenta(
      id: banco,
      nombre: 'Banco',
      tipo: TipoCuenta.banco,
      libroId: libroId,
    ),
    Cuenta(
      id: tarjeta,
      nombre: 'Tarjeta de ejemplo',
      tipo: TipoCuenta.tarjeta,
      libroId: libroId,
      limiteCentavos: limite,
    ),
    const Cuenta(id: despensa, nombre: 'Despensa', tipo: TipoCuenta.deGasto),
    const Cuenta(
      id: intereses,
      nombre: 'Intereses y cargos',
      tipo: TipoCuenta.gastoFinanciero,
    ),
    if (msiPendiente != null)
      const Cuenta(
        id: msiCuenta,
        nombre: 'MSI de ejemplo',
        tipo: TipoCuenta.prestamo,
        libroId: libroId,
      ),
  ];
  final movimientos = [
    mov(TipoMovimiento.apertura, apertura, banco, 50000000),
    if (saldo > 0) mov(TipoMovimiento.apertura, tarjeta, apertura, saldo),
    if (msiPendiente != null && msiPendiente > 0)
      mov(TipoMovimiento.apertura, msiCuenta, apertura, msiPendiente),
    ...extra,
  ];
  return DatosFinanzas(
    libros: [
      Libro(
        id: libroId,
        nombre: 'Gastos de la casa',
        tipo: TipoLibro.compartido,
      ),
    ],
    cuentas: cuentas,
    categorias: categorias,
    movimientos: movimientos,
    deudas: [
      Deuda(
        id: 'deuda-tarjeta',
        libroId: libroId,
        nombre: 'Tarjeta de ejemplo',
        tipo: TipoDeuda.conCosto,
        clase: ClaseDeuda.tarjeta,
        cuentaPasivoId: tarjeta,
        abono: 100000,
        frecuencia: Frecuencia.mensual,
        tasaAnualPuntosBase: 4500,
      ),
    ],
    msi: [
      if (msiPendiente != null)
        Msi(
          id: 'msi-1',
          libroId: libroId,
          deudaId: 'deuda-msi',
          tarjetaDeudaId: msiLigado ? 'deuda-tarjeta' : null,
          cuentaPasivoId: msiCuenta,
          fechaCompra: Fecha(2026, 11, 1),
          montoTotal: 1200000,
          mensualidades: 12,
          activo: msiActivo,
        ),
    ],
  );
}

Movimiento compra(int monto, {String? categoriaId}) => mov(
  TipoMovimiento.gasto,
  tarjeta,
  despensa,
  monto,
  categoriaId: categoriaId,
);

void main() {
  group('Disponible (A1)', () {
    test('límite − saldo − MSI pendiente, exacto en centavos', () {
      // Límite $30,000.00, saldo $12,500.75, MSI pendiente $5,000.25.
      final d = datos(saldo: 1250075, msiPendiente: 500025);
      final disp = disponibleDeTarjeta(d, tarjeta)!;
      expect(disp.limite, 3000000);
      expect(disp.saldo, 1250075);
      expect(disp.msiPendiente, 500025);
      expect(disp.usado, 1750100);
      expect(disp.disponible, 1249900);
      expect(disp.disponibleExacto, 1249900);
      expect(disp.deudaId, 'deuda-tarjeta');
    });

    test('lo que no es tarjeta no tiene disponible', () {
      final d = datos();
      expect(disponibleDeTarjeta(d, banco), isNull);
      expect(disponibleDeTarjeta(d, 'no-existe'), isNull);
    });
  });

  group('Compra contra lo disponible (A2, A3)', () {
    test('igual al disponible pasa; un centavo más se bloquea', () {
      final d = datos(saldo: 1250075, msiPendiente: 500025);
      expect(excesoDeCompra(d, cuentaId: tarjeta, monto: 1249900), isNull);
      final e = excesoDeCompra(d, cuentaId: tarjeta, monto: 1249901)!;
      expect(e.disponible, 1249900);
      expect(e.solicitado, 1249901);
      expect(e.limite, 3000000);
      expect(e.nombreTarjeta, 'Tarjeta de ejemplo');
      expect(e.deudaId, 'deuda-tarjeta');
      // El lote de movimientos lo ve igual.
      expect(excesoDeCompras(d, [compra(1249900)]), isNull);
      expect(excesoDeCompras(d, [compra(1249901)]), isNotNull);
    });

    String pesos(int c) => '\$${formatearCentavos(c)}';

    test('disponible cero: toda compra se bloquea y la cifra dice \$0.00', () {
      final d = datos(saldo: 3000000);
      expect(excesoDeCompra(d, cuentaId: tarjeta, monto: 1), isNotNull);
      final e = excesoDeCompra(d, cuentaId: tarjeta, monto: 100)!;
      expect(e.disponible, 0);
      expect(e.sobreLimite, 0);
      expect(e.cifras(pesos), ['Disponible: \$0.00.']);
    });

    test('sobregiro: el disponible es negativo, se muestra 0 y se avisa cuánto '
        'se rebasó (sin cifra negativa)', () {
      final d = datos(saldo: 3100000); // $1,000.00 sobre el límite
      final disp = disponibleDeTarjeta(d, tarjeta)!;
      expect(disp.disponibleExacto, -100000);
      expect(disp.disponible, 0);
      expect(disp.sobreLimite, 100000);
      expect(disp.estaSobreElLimite, isTrue);
      // Toda compra se bloquea, hasta de un centavo.
      final e = excesoDeCompra(d, cuentaId: tarjeta, monto: 1)!;
      expect(e.disponible, 0);
      expect(e.sobreLimite, 100000);
      expect(e.cifras(pesos), [
        'Disponible: \$0.00.',
        'Tu tarjeta está \$1,000.00 sobre el límite.',
      ]);
      // Un abono que apenas la regresa al límite: disponible cero, sin sobregiro.
      final alLimite = datos(
        saldo: 3100000,
        extra: [mov(TipoMovimiento.pagoDeuda, banco, tarjeta, 100000)],
      );
      expect(disponibleDeTarjeta(alLimite, tarjeta)!.sobreLimite, 0);
      expect(excesoDeCompra(alLimite, cuentaId: tarjeta, monto: 1), isNotNull);
      // Con $1,000.01 de abono hay un centavo disponible: pasa uno, no dos.
      final sobra = datos(
        saldo: 3100000,
        extra: [mov(TipoMovimiento.pagoDeuda, banco, tarjeta, 100001)],
      );
      expect(disponibleDeTarjeta(sobra, tarjeta)!.disponible, 1);
      expect(excesoDeCompra(sobra, cuentaId: tarjeta, monto: 1), isNull);
      expect(excesoDeCompra(sobra, cuentaId: tarjeta, monto: 2), isNotNull);
    });

    test('un lote con un abono lleva la tarjeta de sobregiro a disponible '
        'positivo', () {
      final d = datos(saldo: 3100000);
      final abono = mov(TipoMovimiento.pagoDeuda, banco, tarjeta, 150000);
      // Disponible tras el abono: $500.00.
      expect(excesoDeCompras(d, [abono, compra(50000)]), isNull);
      final e = excesoDeCompras(d, [abono, compra(50001)])!;
      expect(e.disponible, 50000);
      expect(e.sobreLimite, 0);
    });

    test('el mensaje es el de la decisión del dueño y no lleva cifras; las '
        'cifras van aparte y se pueden ocultar', () {
      final e = excesoDeCompra(
        datos(saldo: 2998000),
        cuentaId: tarjeta,
        monto: 5000,
      )!;
      expect(
        e.mensaje,
        'Esta compra supera lo disponible de la tarjeta. '
        'Registra un abono primero.',
      );
      expect(e.mensaje, isNot(contains('\$')));
      expect(e.cifras(pesos), ['Disponible: \$20.00.']);
      expect(e.cifras((_) => '••••'), ['Disponible: ••••.']);
    });

    test('un abono sube el disponible y entonces sí se puede comprar', () {
      var d = datos(saldo: 2990000); // disponible $100.00
      expect(excesoDeCompra(d, cuentaId: tarjeta, monto: 15000), isNotNull);
      d = datos(
        saldo: 2990000,
        extra: [mov(TipoMovimiento.pagoDeuda, banco, tarjeta, 6000)],
      ); // disponible $160.00
      expect(disponibleDeTarjeta(d, tarjeta)!.disponible, 16000);
      expect(excesoDeCompra(d, cuentaId: tarjeta, monto: 15000), isNull);
    });
  });

  group('Sin límite (A8)', () {
    test('no se bloquea y no hay disponible', () {
      for (final limite in [null, 0]) {
        final d = datos(limite: limite, saldo: 99999999);
        final disp = disponibleDeTarjeta(d, tarjeta)!;
        expect(disp.sinLimite, isTrue);
        expect(disp.disponible, isNull);
        expect(excesoDeCompra(d, cuentaId: tarjeta, monto: 999999999), isNull);
        expect(excesoDeCompras(d, [compra(999999999)]), isNull);
      }
    });
  });

  group('MSI que ocupa límite (A6)', () {
    test('resta; una mensualidad pagada lo libera', () {
      var d = datos(msiPendiente: 1000000);
      expect(disponibleDeTarjeta(d, tarjeta)!.disponible, 2000000);
      d = datos(
        msiPendiente: 1000000,
        extra: [mov(TipoMovimiento.pagoDeuda, banco, msiCuenta, 100000)],
      );
      expect(disponibleDeTarjeta(d, tarjeta)!.msiPendiente, 900000);
      expect(disponibleDeTarjeta(d, tarjeta)!.disponible, 2100000);
    });

    test('sin tarjeta ligada, inactivo o con la bandera apagada no resta', () {
      expect(
        disponibleDeTarjeta(
          datos(msiPendiente: 1000000, msiLigado: false),
          tarjeta,
        )!.disponible,
        3000000,
      );
      expect(
        disponibleDeTarjeta(
          datos(msiPendiente: 1000000, msiActivo: false),
          tarjeta,
        )!.disponible,
        3000000,
      );
      expect(
        disponibleDeTarjeta(
          datos(msiPendiente: 1000000),
          tarjeta,
          msiOcupanLimite: false,
        )!.disponible,
        3000000,
      );
    });

    test('un MSI liquidado (saldo cero) no resta', () {
      expect(
        disponibleDeTarjeta(datos(msiPendiente: 0), tarjeta)!.disponible,
        3000000,
      );
    });

    test('una compra a MSI nueva debe caber en lo disponible', () {
      final d = datos(saldo: 2000000, msiPendiente: 500000); // disp $5,000.00
      expect(
        excesoDeMsiNuevo(d, tarjetaDeudaId: 'deuda-tarjeta', pendiente: 500000),
        isNull,
      );
      final e = excesoDeMsiNuevo(
        d,
        tarjetaDeudaId: 'deuda-tarjeta',
        pendiente: 500001,
      )!;
      expect(e.disponible, 500000);
      // Sin tarjeta ligada, o con MSI que no ocupan límite, no se revisa.
      expect(
        excesoDeMsiNuevo(d, tarjetaDeudaId: null, pendiente: 99999999),
        isNull,
      );
      expect(
        excesoDeMsiNuevo(
          d,
          tarjetaDeudaId: 'deuda-tarjeta',
          pendiente: 99999999,
          msiOcupanLimite: false,
        ),
        isNull,
      );
      expect(
        excesoDeMsiNuevo(d, tarjetaDeudaId: 'otra', pendiente: 99999999),
        isNull,
      );
    });
  });

  group('Retiros y transferencias que salen de una tarjeta (D35, 11/dic/2026)', () {
    Movimiento retiro(int monto, {ViaCaptura via = ViaCaptura.manual,
        String? categoriaId}) =>
        mov(TipoMovimiento.transferencia, tarjeta, banco, monto,
            via: via, categoriaId: categoriaId);

    test('esDisposicionConTarjeta: solo la transferencia con ORIGEN en tarjeta', () {
      final d = datos(saldo: 3000000);
      expect(esDisposicionConTarjeta(d, retiro(1000)), isTrue);
      expect(esCompraConTarjeta(d, retiro(1000)), isTrue);
      // El destino en una tarjeta no gasta límite.
      expect(
        esDisposicionConTarjeta(
          d,
          mov(TipoMovimiento.transferencia, banco, tarjeta, 1000),
        ),
        isFalse,
      );
      // Un pago de deuda sigue sin revisarse.
      expect(
        esDisposicionConTarjeta(
          d,
          mov(TipoMovimiento.pagoDeuda, tarjeta, banco, 1000),
        ),
        isFalse,
      );
    });

    test('igual al disponible cabe; un centavo más se bloquea (mismo mensaje que el gasto)', () {
      final d = datos(saldo: 2990000); // disponible \$100.00
      expect(excesoDeCompras(d, [retiro(10000)]), isNull);
      final e = excesoDeCompras(d, [retiro(10001)])!;
      expect(e.disponible, 10000);
      expect(e.solicitado, 10001);
      expect(e.mensaje, ExcesoDeLimite.texto);
      expect(e.mensaje, isNot(contains(RegExp(r'[\d\$]'))));
      expect(excesoDeCompras(d, [compra(10001)])!.mensaje, e.mensaje);
    });

    test('sobregiro: todo retiro se bloquea', () {
      final d = datos(saldo: 3100000);
      expect(excesoDeCompras(d, [retiro(1)])!.sobreLimite, 100000);
    });

    test('sin límite capturado no se bloquea', () {
      final d = datos(limite: null, saldo: 3000000);
      expect(excesoDeCompras(d, [retiro(900000)]), isNull);
    });

    test('un retiro y una compra del mismo lote suman contra la misma tarjeta', () {
      final d = datos(saldo: 2990000); // disponible \$100.00
      expect(excesoDeCompras(d, [retiro(6000), compra(4000)]), isNull);
      expect(excesoDeCompras(d, [retiro(6000), compra(4001)]), isNotNull);
    });

    test('un abono del mismo lote suma a favor del retiro', () {
      final d = datos(saldo: 2990000);
      final abono = mov(TipoMovimiento.pagoDeuda, banco, tarjeta, 5000);
      expect(excesoDeCompras(d, [abono, retiro(15000)]), isNull);
      expect(excesoDeCompras(d, [abono, retiro(15001)]), isNotNull);
    });

    test('NO hereda las excepciones del gasto: categoría de comisión o vía importación', () {
      final d = datos(
        saldo: 2990000,
        categorias: [
          Categoria(id: 'cat-comision', nivel: 1, nombre: 'Comisiones'),
        ],
      );
      expect(
        excesoDeCompras(d, [retiro(20000, categoriaId: 'cat-comision')]),
        isNotNull,
      );
      expect(
        excesoDeCompras(d, [retiro(20000, via: ViaCaptura.importacion)]),
        isNotNull,
      );
    });

    test('una anulación del retiro no se revisa y libera lo disponible', () {
      final r = retiro(10000);
      final d = datos(saldo: 2990000, extra: [r]);
      final anul = mov(
        TipoMovimiento.anulacion,
        banco,
        tarjeta,
        10000,
        anulaA: r.id,
        motivo: 'Se deshizo',
      );
      expect(excesoDeCompras(d, [anul]), isNull);
    });

    test('un retiro pendiente de confirmar ya ocupa límite', () {
      final d = datos(
        saldo: 2990000,
        extra: [
          mov(TipoMovimiento.transferencia, tarjeta, banco, 8000,
              estado: EstadoMovimiento.pendiente),
        ],
      );
      expect(excesoDeCompras(d, [retiro(2001)]), isNotNull);
      expect(excesoDeCompras(d, [retiro(2000)]), isNull);
    });
  });

  group('Qué no es compra (A9)', () {
    test(
      'apertura, pago, transferencia, reembolso y anulación no son compra',
      () {
        final d = datos(saldo: 3000000);
        final original = mov(TipoMovimiento.gasto, tarjeta, despensa, 1000);
        for (final m in [
          mov(TipoMovimiento.apertura, tarjeta, apertura, 1000),
          mov(TipoMovimiento.pagoDeuda, banco, tarjeta, 1000),
          mov(TipoMovimiento.reembolso, despensa, tarjeta, 1000),
          mov(
            TipoMovimiento.anulacion,
            despensa,
            tarjeta,
            1000,
            anulaA: original.id,
            motivo: 'Se deshizo',
          ),
        ]) {
          expect(esCompraConTarjeta(d, m), isFalse, reason: '${m.tipo}');
          expect(excesoDeCompras(d, [m]), isNull, reason: '${m.tipo}');
        }
        // Un gasto desde el banco (no tarjeta) tampoco.
        expect(
          esCompraConTarjeta(d, mov(TipoMovimiento.gasto, banco, despensa, 1)),
          isFalse,
        );
      },
    );

    test('lo importado de un estado de cuenta es historia', () {
      final d = datos(saldo: 3000000);
      final m = mov(
        TipoMovimiento.gasto,
        tarjeta,
        despensa,
        500000,
        via: ViaCaptura.importacion,
      );
      expect(esCompraConTarjeta(d, m), isFalse);
      expect(excesoDeCompras(d, [m]), isNull);
      // La misma captura a mano sí es compra.
      expect(esCompraConTarjeta(d, compra(500000)), isTrue);
    });

    test('un cargo del banco no se bloquea: gasto financiero o categoría de '
        'comisiones, intereses o anualidad', () {
      final categorias = [
        Categoria(id: 'cat-fin', nivel: 1, nombre: 'Cargos financieros'),
        Categoria(
          id: 'cat-comision',
          padreId: 'cat-fin',
          nivel: 2,
          nombre: 'Comisiones',
        ),
        Categoria(id: 'cat-anual', nivel: 1, nombre: 'Anualidad de tarjeta'),
        Categoria(id: 'cat-desp', nivel: 1, nombre: 'Despensa'),
      ];
      final d = datos(saldo: 3000000, categorias: categorias);
      final alIntereses = mov(TipoMovimiento.gasto, tarjeta, intereses, 90000);
      final porCategoria = compra(90000, categoriaId: 'cat-comision');
      final anualidad = compra(90000, categoriaId: 'cat-anual');
      final deAlimentos = compra(90000, categoriaId: 'cat-desp');
      for (final m in [alIntereses, porCategoria, anualidad]) {
        expect(esCargoDelBanco(d, m), isTrue);
        expect(esCompraConTarjeta(d, m), isFalse);
        expect(excesoDeCompras(d, [m]), isNull);
      }
      expect(esCargoDelBanco(d, deAlimentos), isFalse);
      expect(excesoDeCompras(d, [deAlimentos]), isNotNull);
    });
  });

  group('Ticket de varias líneas (todo o nada)', () {
    test('se evalúa la suma de las líneas', () {
      final d = datos(saldo: 2990000); // disponible $100.00
      expect(excesoDeCompras(d, [compra(6000), compra(4000)]), isNull);
      final e = excesoDeCompras(d, [compra(6000), compra(4001)])!;
      expect(e.solicitado, 10001);
      expect(e.disponible, 10000);
    });

    test('un abono del mismo lote suma a favor; un cargo del banco resta', () {
      final d = datos(saldo: 2990000); // disponible $100.00
      final abono = mov(TipoMovimiento.pagoDeuda, banco, tarjeta, 5000);
      expect(excesoDeCompras(d, [abono, compra(15000)]), isNull);
      expect(excesoDeCompras(d, [abono, compra(15001)]), isNotNull);
      final cargo = mov(TipoMovimiento.gasto, tarjeta, intereses, 4000);
      expect(excesoDeCompras(d, [cargo, compra(6000)]), isNull);
      expect(excesoDeCompras(d, [cargo, compra(6001)]), isNotNull);
    });
  });

  group('Pendientes de confirmar (A12)', () {
    test(
      'una compra pendiente ya ocupa límite; un abono pendiente no libera',
      () {
        final d = datos(
          saldo: 2900000, // disponible $1,000.00
          extra: [
            mov(
              TipoMovimiento.gasto,
              tarjeta,
              despensa,
              30000,
              estado: EstadoMovimiento.pendiente,
            ),
            mov(
              TipoMovimiento.pagoDeuda,
              banco,
              tarjeta,
              50000,
              estado: EstadoMovimiento.pendiente,
            ),
          ],
        );
        final disp = disponibleDeTarjeta(d, tarjeta)!;
        expect(disp.comprasPendientes, 30000);
        expect(disp.saldo, 2900000);
        expect(disp.disponible, 70000);
      },
    );
  });

  group('Anular y reembolsar (A10)', () {
    test('deshacer una compra libera; anular un abono baja el disponible', () {
      final compraOriginal = mov(
        TipoMovimiento.gasto,
        tarjeta,
        despensa,
        20000,
      );
      final abono = mov(TipoMovimiento.pagoDeuda, banco, tarjeta, 30000);
      // Compra y abono: saldo 2,990,000 + 20,000 − 30,000.
      var d = datos(saldo: 2990000, extra: [compraOriginal, abono]);
      expect(disponibleDeTarjeta(d, tarjeta)!.disponible, 20000);
      // Deshacer la compra.
      d = datos(
        saldo: 2990000,
        extra: [
          compraOriginal,
          abono,
          mov(
            TipoMovimiento.anulacion,
            despensa,
            tarjeta,
            20000,
            anulaA: compraOriginal.id,
            motivo: 'Se deshizo',
          ),
        ],
      );
      expect(disponibleDeTarjeta(d, tarjeta)!.disponible, 40000);
      // Anular el abono: el disponible baja y la anulación no se bloquea.
      final anulaAbono = mov(
        TipoMovimiento.anulacion,
        tarjeta,
        banco,
        30000,
        anulaA: abono.id,
        motivo: 'Fue un error',
      );
      expect(excesoDeCompras(d, [anulaAbono]), isNull);
      d = datos(saldo: 2990000, extra: [compraOriginal, abono, anulaAbono]);
      expect(disponibleDeTarjeta(d, tarjeta)!.disponibleExacto, -10000);
      expect(disponibleDeTarjeta(d, tarjeta)!.disponible, 0);
    });

    test('un reembolso sube el disponible', () {
      final d = datos(
        saldo: 3000000,
        extra: [mov(TipoMovimiento.reembolso, despensa, tarjeta, 25000)],
      );
      expect(disponibleDeTarjeta(d, tarjeta)!.disponible, 25000);
      expect(excesoDeCompra(d, cuentaId: tarjeta, monto: 25000), isNull);
      expect(excesoDeCompra(d, cuentaId: tarjeta, monto: 25001), isNotNull);
    });
  });

  // Lo que enseñó un estado de cuenta real de un emisor mexicano (D35). Todas
  // las cifras de aquí son inventadas.
  group('Uso del límite como lo cuenta el emisor', () {
    test('un MSI ocupa su saldo restante, no su mensualidad', () {
      // MSI de $12,000.00 a 12 meses: mensualidad $1,000.00; quedan 9 por
      // pagar, o sea $9,000.00 que siguen ocupando el límite.
      final d = datos(saldo: 500000, msiPendiente: 900000);
      final disp = disponibleDeTarjeta(d, tarjeta)!;
      expect(disp.msiPendiente, 900000);
      expect(disp.usado, 1400000);
      expect(disp.disponible, 1600000);
      expect(excesoDeCompra(d, cuentaId: tarjeta, monto: 1600000), isNull);
      expect(excesoDeCompra(d, cuentaId: tarjeta, monto: 1600001), isNotNull);
    });

    test('saldo + saldo restante de los MSI + intereses, comisiones e IVA '
        'cobrados', () {
      // Saldo $10,000.00; el banco cobró intereses $450.00, comisión $200.00
      // e IVA $104.00 (cargos del banco: se registran aunque rebasen); un MSI
      // con $6,000.00 por pagar.
      final cargos = [
        mov(TipoMovimiento.gasto, tarjeta, intereses, 45000),
        mov(TipoMovimiento.gasto, tarjeta, intereses, 20000),
        mov(TipoMovimiento.gasto, tarjeta, intereses, 10400),
      ];
      final d = datos(saldo: 1000000, msiPendiente: 600000, extra: cargos);
      final disp = disponibleDeTarjeta(d, tarjeta)!;
      expect(disp.saldo, 1075400);
      expect(disp.usado, 1675400);
      expect(disp.disponible, 1324600);
      expect(excesoDeCompra(d, cuentaId: tarjeta, monto: 1324600), isNull);
      expect(excesoDeCompra(d, cuentaId: tarjeta, monto: 1324601), isNotNull);
    });

    test('los cargos del banco se registran aunque rebasen el límite y dejan '
        'la tarjeta en sobregiro hasta que los abonos la levanten', () {
      var d = datos(
        saldo: 2990000,
        extra: [mov(TipoMovimiento.gasto, tarjeta, intereses, 50000)],
      );
      // Los cargos no pasan por la regla de compra...
      expect(
        excesoDeCompras(datos(saldo: 2990000), [
          mov(TipoMovimiento.gasto, tarjeta, intereses, 50000),
        ]),
        isNull,
      );
      // ...pero dejan $400.00 sobre el límite: nada de comprar.
      var disp = disponibleDeTarjeta(d, tarjeta)!;
      expect(disp.disponible, 0);
      expect(disp.sobreLimite, 40000);
      expect(excesoDeCompra(d, cuentaId: tarjeta, monto: 1), isNotNull);
      // Un abono de $300.00 no alcanza; sigue en sobregiro por $100.00.
      d = datos(
        saldo: 2990000,
        extra: [
          mov(TipoMovimiento.gasto, tarjeta, intereses, 50000),
          mov(TipoMovimiento.pagoDeuda, banco, tarjeta, 30000),
        ],
      );
      disp = disponibleDeTarjeta(d, tarjeta)!;
      expect(disp.sobreLimite, 10000);
      expect(excesoDeCompra(d, cuentaId: tarjeta, monto: 1), isNotNull);
      // Un abono de $900.00 la levanta y sobran $500.00.
      d = datos(
        saldo: 2990000,
        extra: [
          mov(TipoMovimiento.gasto, tarjeta, intereses, 50000),
          mov(TipoMovimiento.pagoDeuda, banco, tarjeta, 90000),
        ],
      );
      disp = disponibleDeTarjeta(d, tarjeta)!;
      expect(disp.sobreLimite, 0);
      expect(disp.disponible, 50000);
      expect(excesoDeCompra(d, cuentaId: tarjeta, monto: 50000), isNull);
      expect(excesoDeCompra(d, cuentaId: tarjeta, monto: 50001), isNotNull);
    });

    test('un MSI nuevo cuyo saldo restante no cabe se bloquea; con el mismo '
        'importe exacto, no', () {
      final d = datos(saldo: 1000000, msiPendiente: 600000); // disp $14,000.00
      expect(
        excesoDeMsiNuevo(
          d,
          tarjetaDeudaId: 'deuda-tarjeta',
          pendiente: 1400000,
        ),
        isNull,
      );
      final e = excesoDeMsiNuevo(
        d,
        tarjetaDeudaId: 'deuda-tarjeta',
        pendiente: 1400001,
      )!;
      expect(e.disponible, 1400000);
    });

    test('el límite disponible del estado de cuenta es solo una referencia: '
        'no cambia el cálculo del libro', () {
      final base = datos(saldo: 1000000, msiPendiente: 600000);
      expect(
        disponibleDeTarjeta(base, tarjeta)!.limiteDisponibleDelEstado,
        isNull,
      );
      final estado = EstadoDeCuenta(
        id: 'e1',
        libroId: libroId,
        deudaId: 'deuda-tarjeta',
        fechaCorte: Fecha(2026, 11, 28),
        fechaLimitePago: Fecha(2026, 12, 18),
        saldoAlCorte: 1000000,
        pagoMinimo: 50000,
        pagoSinIntereses: 400000,
        limiteDisponible: 1234500,
        registradoEn: DateTime.utc(2026, 12, 1),
      );
      final d = base.copiar(estadosDeCuenta: [estado]);
      final disp = disponibleDeTarjeta(d, tarjeta)!;
      expect(disp.limiteDisponibleDelEstado, 1234500);
      expect(disp.corteDelEstado, Fecha(2026, 11, 28));
      // El libro manda: 30,000 − 10,000 − 6,000.
      expect(disp.disponible, 1400000);
      expect(excesoDeCompra(d, cuentaId: tarjeta, monto: 1400000), isNull);
      expect(excesoDeCompra(d, cuentaId: tarjeta, monto: 1400001), isNotNull);
      // Un estado sin ese dato no pone referencia.
      final sin = base.copiar(
        estadosDeCuenta: [
          EstadoDeCuenta(
            id: 'e2',
            libroId: libroId,
            deudaId: 'deuda-tarjeta',
            fechaCorte: Fecha(2026, 11, 28),
            fechaLimitePago: Fecha(2026, 12, 18),
            saldoAlCorte: 1000000,
            pagoMinimo: 50000,
            pagoSinIntereses: 400000,
            registradoEn: DateTime.utc(2026, 12, 1),
          ),
        ],
      );
      expect(
        disponibleDeTarjeta(sin, tarjeta)!.limiteDisponibleDelEstado,
        isNull,
      );
      expect(disponibleDeTarjeta(sin, tarjeta)!.corteDelEstado, isNull);
    });

    test('la referencia puede ser negativa (sobregiro del emisor)', () {
      final estado = EstadoDeCuenta(
        id: 'e1',
        libroId: libroId,
        deudaId: 'deuda-tarjeta',
        fechaCorte: Fecha(2026, 11, 28),
        fechaLimitePago: Fecha(2026, 12, 18),
        saldoAlCorte: 3100000,
        pagoMinimo: 50000,
        pagoSinIntereses: 400000,
        limiteDisponible: -100000,
        registradoEn: DateTime.utc(2026, 12, 1),
      );
      final d = datos(saldo: 3100000).copiar(estadosDeCuenta: [estado]);
      expect(
        disponibleDeTarjeta(d, tarjeta)!.limiteDisponibleDelEstado,
        -100000,
      );
      expect(disponibleDeTarjeta(d, tarjeta)!.disponible, 0);
    });
  });

  group('Lo que la pantalla pregunta antes de guardar (excesoDeGasto)', () {
    final categorias = [
      Categoria(id: 'cat-fin', nivel: 1, nombre: 'Cargos financieros'),
      Categoria(id: 'cat-desp', nivel: 1, nombre: 'Despensa'),
    ];

    test('suma las líneas; igual cabe, un centavo más no', () {
      final d = datos(saldo: 2990000, categorias: categorias); // disp $100.00
      expect(
        excesoDeGasto(
          d,
          cuentaId: tarjeta,
          lineas: [
            (monto: 6000, categoriaId: 'cat-desp'),
            (monto: 4000, categoriaId: null),
          ],
        ),
        isNull,
      );
      final e = excesoDeGasto(
        d,
        cuentaId: tarjeta,
        lineas: [
          (monto: 6000, categoriaId: 'cat-desp'),
          (monto: 4001, categoriaId: null),
        ],
      )!;
      expect(e.solicitado, 10001);
      expect(e.disponible, 10000);
    });

    test('una línea de cargos del banco no es compra', () {
      final d = datos(saldo: 3000000, categorias: categorias);
      expect(
        excesoDeGasto(
          d,
          cuentaId: tarjeta,
          lineas: [(monto: 90000, categoriaId: 'cat-fin')],
        ),
        isNull,
      );
      expect(esCategoriaDeCargoDelBanco(d, 'cat-fin'), isTrue);
      expect(esCategoriaDeCargoDelBanco(d, 'cat-desp'), isFalse);
      expect(esCategoriaDeCargoDelBanco(d, null), isFalse);
    });

    test('lo que no es tarjeta, no tiene límite o es monto cero no se '
        'revisa', () {
      final d = datos(saldo: 3000000, categorias: categorias);
      expect(
        excesoDeGasto(
          d,
          cuentaId: banco,
          lineas: [(monto: 99999999, categoriaId: null)],
        ),
        isNull,
      );
      expect(
        excesoDeGasto(
          datos(limite: null, saldo: 3000000),
          cuentaId: tarjeta,
          lineas: [(monto: 99999999, categoriaId: null)],
        ),
        isNull,
      );
      expect(
        excesoDeGasto(
          d,
          cuentaId: tarjeta,
          lineas: [(monto: 0, categoriaId: null)],
        ),
        isNull,
      );
    });
  });
}
