/// El lector de la plantilla **ficticia** «Banco Ejemplo, tarjeta, plantilla
/// @1» (Fase 8, sección 10.1). Sirve para probar todo el motor sin un estado
/// de cuenta real. Las frases fijas son inventadas; la ficha no trae cifras.
///
/// El lector del banco real del dueño se agrega como otra ficha
/// ([FichaDePlantilla]) en su propia tanda, después de que el dueño pruebe
/// con su estado y reporte (por el [ReporteDeForma]) qué no se reconoce.
library;

import 'cuadre_estado_cuenta.dart';
import 'estado_cuenta_leido.dart';
import 'lector.dart';

const _b1 = 'b1';
const _b2 = 'b2';
const _b5 = 'b5';

/// Ficha de `banco_ejemplo/tarjeta@1`.
///
/// Geometría de la plantilla: una sola columna de bloques apilados (B1, B2,
/// B3, B4, B5 de arriba abajo, cada uno con su encabezado en su propia línea,
/// aunque pasen a otra página). Las etiquetas de la cabecera y de B2, B5 van a
/// la izquierda con su importe a la derecha en la misma línea. En B1 las
/// fechas van en una rejilla: **etiqueta arriba y valor justo debajo** en la
/// misma columna.
const FichaDePlantilla fichaBancoEjemploTarjeta1 = FichaDePlantilla(
  emisor: 'banco_ejemplo',
  producto: 'tarjeta',
  version: 1,
  anclas: [
    FraseAncla('emisor', 'Banco Ejemplo'),
    FraseAncla('producto', 'Estado de cuenta de tarjeta de crédito'),
  ],
  bloques: [
    EncabezadoDeBloque(_b1, 'Resumen de pago y línea de crédito'),
    EncabezadoDeBloque(_b2, 'Resumen de movimientos'),
    // B3 y B4 se leen en F3 y F2; aquí solo cuentan sus líneas.
    EncabezadoDeBloque('b3', 'Movimientos del periodo', obligatorio: false),
    EncabezadoDeBloque('b4', 'Detalle de compras a meses', obligatorio: false),
    EncabezadoDeBloque(_b5, 'Información general'),
  ],
  etiquetasDeCuenta: ['Número de cuenta'],
  etiquetasDeMoneda: ['Moneda'],
  monedasAdmitidas: ['Pesos mexicanos', 'Pesos', 'MXN', 'Moneda nacional'],
  campos: [
    CampoDeFicha(
      CampoEstadoCuenta.terminacion,
      etiquetas: ['Número de cuenta'],
      tipo: TipoDeValor.terminacion,
    ),
    // B1
    CampoDeFicha(
      CampoEstadoCuenta.periodoDesde,
      bloque: _b1,
      etiquetas: ['Periodo'],
      tipo: TipoDeValor.inicioDePeriodo,
    ),
    CampoDeFicha(
      CampoEstadoCuenta.fechaCorte,
      bloque: _b1,
      etiquetas: ['Fecha de corte'],
      tipo: TipoDeValor.fecha,
    ),
    CampoDeFicha(
      CampoEstadoCuenta.fechaLimitePago,
      bloque: _b1,
      etiquetas: ['Fecha límite de pago'],
      tipo: TipoDeValor.fecha,
    ),
    CampoDeFicha(
      CampoEstadoCuenta.totalAPagar,
      bloque: _b1,
      etiquetas: ['Total a pagar'],
      tipo: TipoDeValor.importe,
    ),
    CampoDeFicha(
      CampoEstadoCuenta.pagoMinimo,
      bloque: _b1,
      etiquetas: ['Pago mínimo'],
      tipo: TipoDeValor.importe,
    ),
    CampoDeFicha(
      CampoEstadoCuenta.pagoMinimoConMsi,
      bloque: _b1,
      etiquetas: ['Pago mínimo más mensualidades sin intereses'],
      tipo: TipoDeValor.importe,
      obligatorio: false,
    ),
    CampoDeFicha(
      CampoEstadoCuenta.limiteCredito,
      bloque: _b1,
      etiquetas: ['Límite de crédito'],
      tipo: TipoDeValor.importe,
    ),
    CampoDeFicha(
      CampoEstadoCuenta.comprasAMesesSaldo,
      bloque: _b1,
      etiquetas: ['Saldo restante de compras a meses'],
      tipo: TipoDeValor.importe,
    ),
    CampoDeFicha(
      CampoEstadoCuenta.pagosDiferidos,
      bloque: _b1,
      etiquetas: ['Pagos diferidos'],
      tipo: TipoDeValor.importe,
      obligatorio: false,
    ),
    CampoDeFicha(
      CampoEstadoCuenta.interesesComisionesIvaB1,
      bloque: _b1,
      etiquetas: ['Intereses, comisiones e IVA'],
      tipo: TipoDeValor.importe,
      obligatorio: false,
    ),
    CampoDeFicha(
      CampoEstadoCuenta.saldoUtilizado,
      bloque: _b1,
      etiquetas: ['Saldo utilizado'],
      tipo: TipoDeValor.importe,
    ),
    CampoDeFicha(
      CampoEstadoCuenta.limiteDisponible,
      bloque: _b1,
      etiquetas: ['Límite disponible'],
      tipo: TipoDeValor.importe,
    ),
    // B2
    CampoDeFicha(
      CampoEstadoCuenta.saldoAnterior,
      bloque: _b2,
      etiquetas: ['Saldo anterior'],
      tipo: TipoDeValor.importe,
    ),
    CampoDeFicha(
      CampoEstadoCuenta.pagos,
      bloque: _b2,
      etiquetas: ['Pagos'],
      tipo: TipoDeValor.importe,
    ),
    CampoDeFicha(
      CampoEstadoCuenta.ajustes,
      bloque: _b2,
      etiquetas: ['Ajustes'],
      tipo: TipoDeValor.importe,
    ),
    CampoDeFicha(
      CampoEstadoCuenta.compras,
      bloque: _b2,
      etiquetas: ['Compras'],
      tipo: TipoDeValor.importe,
    ),
    CampoDeFicha(
      CampoEstadoCuenta.retiros,
      bloque: _b2,
      etiquetas: ['Retiros'],
      tipo: TipoDeValor.importe,
    ),
    CampoDeFicha(
      CampoEstadoCuenta.mensualidades,
      bloque: _b2,
      etiquetas: ['Mensualidades de compras a meses'],
      tipo: TipoDeValor.importe,
    ),
    CampoDeFicha(
      CampoEstadoCuenta.subtotal,
      bloque: _b2,
      etiquetas: ['Subtotal'],
      tipo: TipoDeValor.importe,
    ),
    CampoDeFicha(
      CampoEstadoCuenta.comisiones,
      bloque: _b2,
      etiquetas: ['Comisiones'],
      tipo: TipoDeValor.importe,
    ),
    CampoDeFicha(
      CampoEstadoCuenta.interesesOrdinarios,
      bloque: _b2,
      etiquetas: ['Intereses ordinarios'],
      tipo: TipoDeValor.importe,
    ),
    CampoDeFicha(
      CampoEstadoCuenta.iva,
      bloque: _b2,
      etiquetas: ['IVA'],
      tipo: TipoDeValor.importe,
    ),
    CampoDeFicha(
      CampoEstadoCuenta.saldoTotal,
      bloque: _b2,
      etiquetas: ['Saldo total'],
      tipo: TipoDeValor.importe,
    ),
    // B5 (todo opcional: el estado se importa aunque no los traiga)
    CampoDeFicha(
      CampoEstadoCuenta.catPb,
      bloque: _b5,
      etiquetas: ['CAT'],
      tipo: TipoDeValor.porcentaje,
      obligatorio: false,
    ),
    CampoDeFicha(
      CampoEstadoCuenta.tasaOrdinariaPb,
      bloque: _b5,
      etiquetas: ['Tasa de interés ordinaria'],
      tipo: TipoDeValor.porcentaje,
      obligatorio: false,
    ),
    CampoDeFicha(
      CampoEstadoCuenta.tasaMoratoriaPb,
      bloque: _b5,
      etiquetas: ['Tasa de interés moratoria'],
      tipo: TipoDeValor.porcentaje,
      obligatorio: false,
    ),
    CampoDeFicha(
      CampoEstadoCuenta.saldoPromedioDiario,
      bloque: _b5,
      etiquetas: ['Saldo promedio diario'],
      tipo: TipoDeValor.importe,
      obligatorio: false,
    ),
    CampoDeFicha(
      CampoEstadoCuenta.baseDeIntereses,
      bloque: _b5,
      etiquetas: ['Base para el cálculo de intereses'],
      tipo: TipoDeValor.importe,
      obligatorio: false,
    ),
    CampoDeFicha(
      CampoEstadoCuenta.pagoParaSaldarEn12Meses,
      bloque: _b5,
      etiquetas: ['Pago para saldar en 12 meses'],
      tipo: TipoDeValor.importe,
      obligatorio: false,
    ),
    CampoDeFicha(
      CampoEstadoCuenta.mesesPagandoSoloElMinimo,
      bloque: _b5,
      etiquetas: ['Meses para saldar pagando solo el mínimo'],
      tipo: TipoDeValor.meses,
      obligatorio: false,
    ),
  ],
  // El saldo del periodo de C7 es el subtotal de B2.
  forma: FormaDeCuadre.subtotal(),
);

/// El lector de «Banco Ejemplo, tarjeta, plantilla @1».
const LectorEstadoCuenta lectorBancoEjemploTarjeta1 = LectorPorFicha(
  fichaBancoEjemploTarjeta1,
);
