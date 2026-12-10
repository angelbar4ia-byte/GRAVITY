/// Ayuda de las pruebas de la conciliación con el estado de cuenta (Fase 8).
/// Todo es **inventado** («Banco Ejemplo», terminación 0000): ninguna cifra sale
/// de un estado de cuenta real.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart';

const libroId = 'libro-casa';
const banco = 'cta-banco';
const tarjeta = 'cta-tarjeta';
const apertura = 'cta-apertura';
const despensa = 'cta-despensa';
const intereses = 'cta-intereses';
const msiCuenta = 'cta-msi';
const deudaId = 'deuda-tarjeta';

/// El corte del escenario de referencia: periodo 15/dic/2026 a 14/ene/2027.
final corte = Fecha(2027, 1, 14);
final corteAnterior = Fecha(2026, 12, 14);
final limitePago = Fecha(2027, 2, 3);

var _n = 0;
DateTime _t() => DateTime.utc(2026, 12, 1, 8).add(Duration(minutes: _n++));

String idVinculoDePrueba(
  String movimientoId,
  Fecha corte,
  ResultadoVinculo resultado,
  ComoVinculo como,
  String? previoId,
) =>
    'v:$movimientoId:$corte:${resultado.clave}:${como.clave}:${previoId ?? '-'}';

Movimiento mov(
  TipoMovimiento tipo,
  String origen,
  String destino,
  int monto, {
  required Fecha fecha,
  String? id,
  String? comercio,
  ViaCaptura via = ViaCaptura.manual,
  EstadoMovimiento estado = EstadoMovimiento.confirmado,
  String? anulaA,
  String? motivo,
  DateTime? registradoEn,
}) => Movimiento(
  id: id ?? 'm${++_n}',
  tipo: tipo,
  fecha: fecha,
  registradoEn: registradoEn ?? _t(),
  cuentaOrigenId: origen,
  cuentaDestinoId: destino,
  monto: monto,
  realizadoPor: 'ana',
  via: via,
  estadoInicial: estado,
  anulaA: anulaA,
  motivo: motivo,
  comercio: comercio,
);

Movimiento compra(
  int monto,
  Fecha fecha, {
  String? id,
  String? comercio,
  DateTime? registradoEn,
}) => mov(
  TipoMovimiento.gasto,
  tarjeta,
  despensa,
  monto,
  fecha: fecha,
  id: id,
  comercio: comercio,
  registradoEn: registradoEn,
);

Movimiento pago(int monto, Fecha fecha, {String? id}) =>
    mov(TipoMovimiento.pagoDeuda, banco, tarjeta, monto, fecha: fecha, id: id);

EstadoDeCuenta estadoDe(
  String id,
  Fecha fechaCorte, {
  Fecha? limite,
  int? lde,
  OrigenLimiteDisponible? origen,
  String? rectificaA,
  DateTime? registradoEn,
  int? limiteCredito,
  int? uso,
}) => EstadoDeCuenta(
  id: id,
  libroId: libroId,
  deudaId: deudaId,
  fechaCorte: fechaCorte,
  fechaLimitePago: limite ?? fechaCorte.sumarDias(20),
  saldoAlCorte: 1350000,
  pagoMinimo: 50000,
  pagoSinIntereses: 400000,
  limiteDisponible: lde,
  limiteDisponibleOrigen: lde == null
      ? null
      : (origen ?? OrigenLimiteDisponible.manual),
  rectificaA: rectificaA,
  limiteCredito: limiteCredito,
  usoDeLaLinea: uso,
  registradoEn: registradoEn ?? DateTime.utc(2027, 1, 16, 9),
);

/// Una tarjeta de $20,000.00 con sus cuentas, la deuda ligada y lo que se
/// agregue. Siempre trae el estado del corte anterior (14/dic/2026) para que el
/// periodo del corte 14/ene/2027 sea conocido.
DatosFinanzas datos({
  int? limite = 2000000,
  List<Movimiento> extra = const [],
  List<EstadoDeCuenta> estados = const [],
  bool conCorteAnterior = true,
  List<VinculoEstadoCuenta> vinculos = const [],
  List<CorteConciliado> cortes = const [],
}) => DatosFinanzas(
  libros: [
    Libro(id: libroId, nombre: 'Gastos de la casa', tipo: TipoLibro.compartido),
  ],
  cuentas: [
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
    const Cuenta(
      id: msiCuenta,
      nombre: 'MSI de ejemplo',
      tipo: TipoCuenta.prestamo,
      libroId: libroId,
    ),
  ],
  movimientos: [
    mov(
      TipoMovimiento.apertura,
      apertura,
      banco,
      50000000,
      fecha: Fecha(2026, 11, 1),
      id: 'ap-banco',
    ),
    ...extra,
  ],
  deudas: [
    Deuda(
      id: deudaId,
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
  estadosDeCuenta: [
    if (conCorteAnterior)
      estadoDe('ec-0', corteAnterior, limite: Fecha(2027, 1, 3)),
    ...estados,
  ],
  vinculosEstadoCuenta: vinculos,
  cortesConciliados: cortes,
);

/// El escenario de referencia de la sección 9: compras L1 a L7 del libro.
List<Movimiento> comprasDelEscenario() => [
  compra(35000, Fecha(2026, 12, 20), id: 'L1'),
  compra(120050, Fecha(2026, 12, 28), id: 'L2'),
  compra(90000, Fecha(2027, 1, 2), id: 'L3'),
  compra(40000, Fecha(2027, 1, 5), id: 'L4'),
  compra(7500, Fecha(2027, 1, 6), id: 'L5'),
  compra(50000, Fecha(2027, 1, 7), id: 'L6', comercio: 'Fonda Ejemplo'),
  compra(19999, Fecha(2027, 1, 12), id: 'L7'),
];

/// Las líneas del estado del escenario de referencia.
List<LineaEstado> lineasDelEscenario() => [
  LineaEstado(id: 'x1', fecha: Fecha(2026, 12, 20), importe: 35000),
  LineaEstado(id: 'x2', fecha: Fecha(2026, 12, 28), importe: 120050),
  LineaEstado(id: 'x3', fecha: Fecha(2027, 1, 2), importe: 90000),
  LineaEstado(id: 'x4', fecha: Fecha(2027, 1, 8), importe: 7500),
  LineaEstado(
    id: 'x5',
    fecha: Fecha(2027, 1, 7),
    importe: 57500,
    texto: 'FONDA EJEMPLO 0000',
  ),
  LineaEstado(id: 'x6', fecha: Fecha(2027, 1, 10), importe: 13000),
];

/// Los movimientos del escenario como comparables.
List<MovimientoComparable> comparablesDelEscenario() {
  final d = datos(extra: comprasDelEscenario());
  return movimientosComparables(d, deudaId);
}
