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

    test('disponible cero: toda compra se bloquea y dice \$0.00', () {
      final d = datos(saldo: 3000000);
      expect(excesoDeCompra(d, cuentaId: tarjeta, monto: 1), isNotNull);
      final e = excesoDeCompra(d, cuentaId: tarjeta, monto: 100)!;
      expect(e.disponible, 0);
      expect(
        e.mensaje,
        'Esta compra supera lo disponible de la tarjeta (disponible '
        '\$0.00). Registra un abono primero.',
      );
    });

    test('disponible negativo: nunca se muestra una cifra negativa', () {
      final d = datos(saldo: 3100000);
      final disp = disponibleDeTarjeta(d, tarjeta)!;
      expect(disp.disponibleExacto, -100000);
      expect(disp.disponible, 0);
      final e = excesoDeCompra(d, cuentaId: tarjeta, monto: 1)!;
      expect(e.disponible, 0);
      expect(e.mensaje, contains('(disponible \$0.00)'));
    });

    test('el mensaje es el de la decisión del dueño, con la cifra a la vista '
        'o con otra cifra (montos ocultos)', () {
      final e = excesoDeCompra(
        datos(saldo: 2998000),
        cuentaId: tarjeta,
        monto: 5000,
      )!;
      expect(
        e.mensaje,
        'Esta compra supera lo disponible de la tarjeta (disponible '
        '\$20.00). Registra un abono primero.',
      );
      expect(
        ExcesoDeLimite.textoCon('••••'),
        'Esta compra supera lo disponible de la tarjeta (disponible ••••). '
        'Registra un abono primero.',
      );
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
}
