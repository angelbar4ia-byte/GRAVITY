/// Lo que el lector entrega de un estado de cuenta: **solo la lista blanca**
/// de la sección 6.1 (Fase 8, R5).
///
/// El modelo **no tiene dónde guardar** el nombre del titular, el domicilio,
/// el número de cuenta completo, el RFC ni la CLABE: de la cuenta solo existe
/// la terminación de 4 dígitos. Los únicos campos de texto son la plantilla,
/// el emisor y la terminación. Una prueba de reflexión lo vigila.
///
/// Importes en **centavos** (`int`); tasas en **puntos base**; fechas como
/// [Fecha]. Todo campo es `null` si el PDF no lo trae («No viene en este
/// estado»): nunca se rellena con un cálculo propio (R10). El límite
/// disponible conserva su **signo** (negativo = sobregiro) y no se recorta.
library;

import '../fecha.dart';

/// Los campos de la lista blanca y su nombre fijo (para códigos, reportes y
/// la huella). Agregar uno aquí es una decisión de privacidad, no un descuido.
enum CampoEstadoCuenta {
  terminacion('terminacion'),
  periodoDesde('periodo_desde'),
  fechaCorte('fecha_corte'),
  fechaLimitePago('fecha_limite_pago'),
  totalAPagar('total_a_pagar'),
  pagoMinimo('pago_minimo'),
  pagoMinimoConMsi('pago_minimo_con_msi'),
  limiteCredito('limite_credito'),
  comprasAMesesSaldo('saldo_compras_a_meses'),
  pagosDiferidos('pagos_diferidos'),
  interesesComisionesIvaB1('intereses_comisiones_iva_b1'),
  saldoUtilizado('saldo_utilizado'),
  limiteDisponible('limite_disponible'),
  saldoAnterior('saldo_anterior'),
  pagos('pagos'),
  ajustes('ajustes'),
  compras('compras'),
  retiros('retiros'),
  mensualidades('mensualidades'),
  subtotal('subtotal'),
  comisiones('comisiones'),
  interesesOrdinarios('intereses_ordinarios'),
  iva('iva'),
  saldoTotal('saldo_total'),
  catPb('cat_pb'),
  tasaOrdinariaPb('tasa_ordinaria_pb'),
  tasaMoratoriaPb('tasa_moratoria_pb'),
  saldoPromedioDiario('saldo_promedio_diario'),
  baseDeIntereses('base_de_intereses'),
  pagoParaSaldarEn12Meses('pago_saldar_12_meses'),
  mesesPagandoSoloElMinimo('meses_pagando_solo_minimo');

  /// Nombre fijo (token): se usa en códigos de problema y en reportes.
  final String codigo;
  const CampoEstadoCuenta(this.codigo);
}

class EstadoCuentaLeido {
  /// Id de la plantilla con que se leyó: `emisor/tarjeta@N`.
  final String plantilla;

  /// Id del emisor (`banco_ejemplo`), no su nombre comercial.
  final String emisor;

  /// Los **últimos 4 dígitos** de la cuenta (o menos si el PDF trae menos; la
  /// validación V3 lo rechaza).
  final String? terminacion;

  // B1: resumen de pago y línea de crédito.
  final Fecha? periodoDesde;
  final Fecha? fechaCorte;
  final Fecha? fechaLimitePago;

  /// Total a pagar (= pago para no generar intereses).
  final int? totalAPagar;

  /// Pago mínimo del banco **sin** mensualidades.
  final int? pagoMinimo;
  final int? pagoMinimoConMsi;
  final int? limiteCredito;

  /// Suma de saldos restantes de compras a meses (B1).
  final int? comprasAMesesSaldo;
  final int? pagosDiferidos;

  /// «Intereses + comisiones + IVA» tal como los imprime B1.
  final int? interesesComisionesIvaB1;
  final int? saldoUtilizado;

  /// Límite disponible **con signo** (negativo: sobregiro).
  final int? limiteDisponible;

  // B2: resumen de movimientos.
  final int? saldoAnterior;
  final int? pagos;
  final int? ajustes;
  final int? compras;
  final int? retiros;
  final int? mensualidades;
  final int? subtotal;
  final int? comisiones;
  final int? interesesOrdinarios;
  final int? iva;
  final int? saldoTotal;

  // B5: información general (tasas en puntos base).
  final int? catPb;
  final int? tasaOrdinariaPb;
  final int? tasaMoratoriaPb;
  final int? saldoPromedioDiario;
  final int? baseDeIntereses;
  final int? pagoParaSaldarEn12Meses;
  final int? mesesPagandoSoloElMinimo;

  const EstadoCuentaLeido({
    required this.plantilla,
    required this.emisor,
    this.terminacion,
    this.periodoDesde,
    this.fechaCorte,
    this.fechaLimitePago,
    this.totalAPagar,
    this.pagoMinimo,
    this.pagoMinimoConMsi,
    this.limiteCredito,
    this.comprasAMesesSaldo,
    this.pagosDiferidos,
    this.interesesComisionesIvaB1,
    this.saldoUtilizado,
    this.limiteDisponible,
    this.saldoAnterior,
    this.pagos,
    this.ajustes,
    this.compras,
    this.retiros,
    this.mensualidades,
    this.subtotal,
    this.comisiones,
    this.interesesOrdinarios,
    this.iva,
    this.saldoTotal,
    this.catPb,
    this.tasaOrdinariaPb,
    this.tasaMoratoriaPb,
    this.saldoPromedioDiario,
    this.baseDeIntereses,
    this.pagoParaSaldarEn12Meses,
    this.mesesPagandoSoloElMinimo,
  });

  /// Arma el estado desde los valores leídos por campo (lo usa el lector).
  factory EstadoCuentaLeido.desdeValores({
    required String plantilla,
    required String emisor,
    required Map<CampoEstadoCuenta, Object> valores,
  }) {
    int? i(CampoEstadoCuenta c) => valores[c] as int?;
    Fecha? f(CampoEstadoCuenta c) => valores[c] as Fecha?;
    return EstadoCuentaLeido(
      plantilla: plantilla,
      emisor: emisor,
      terminacion: valores[CampoEstadoCuenta.terminacion] as String?,
      periodoDesde: f(CampoEstadoCuenta.periodoDesde),
      fechaCorte: f(CampoEstadoCuenta.fechaCorte),
      fechaLimitePago: f(CampoEstadoCuenta.fechaLimitePago),
      totalAPagar: i(CampoEstadoCuenta.totalAPagar),
      pagoMinimo: i(CampoEstadoCuenta.pagoMinimo),
      pagoMinimoConMsi: i(CampoEstadoCuenta.pagoMinimoConMsi),
      limiteCredito: i(CampoEstadoCuenta.limiteCredito),
      comprasAMesesSaldo: i(CampoEstadoCuenta.comprasAMesesSaldo),
      pagosDiferidos: i(CampoEstadoCuenta.pagosDiferidos),
      interesesComisionesIvaB1: i(CampoEstadoCuenta.interesesComisionesIvaB1),
      saldoUtilizado: i(CampoEstadoCuenta.saldoUtilizado),
      limiteDisponible: i(CampoEstadoCuenta.limiteDisponible),
      saldoAnterior: i(CampoEstadoCuenta.saldoAnterior),
      pagos: i(CampoEstadoCuenta.pagos),
      ajustes: i(CampoEstadoCuenta.ajustes),
      compras: i(CampoEstadoCuenta.compras),
      retiros: i(CampoEstadoCuenta.retiros),
      mensualidades: i(CampoEstadoCuenta.mensualidades),
      subtotal: i(CampoEstadoCuenta.subtotal),
      comisiones: i(CampoEstadoCuenta.comisiones),
      interesesOrdinarios: i(CampoEstadoCuenta.interesesOrdinarios),
      iva: i(CampoEstadoCuenta.iva),
      saldoTotal: i(CampoEstadoCuenta.saldoTotal),
      catPb: i(CampoEstadoCuenta.catPb),
      tasaOrdinariaPb: i(CampoEstadoCuenta.tasaOrdinariaPb),
      tasaMoratoriaPb: i(CampoEstadoCuenta.tasaMoratoriaPb),
      saldoPromedioDiario: i(CampoEstadoCuenta.saldoPromedioDiario),
      baseDeIntereses: i(CampoEstadoCuenta.baseDeIntereses),
      pagoParaSaldarEn12Meses: i(CampoEstadoCuenta.pagoParaSaldarEn12Meses),
      mesesPagandoSoloElMinimo: i(CampoEstadoCuenta.mesesPagandoSoloElMinimo),
    );
  }

  // Lo que se guarda en `fin_estados_cuenta` (sección 6.1).

  /// `cargos_centavos` = comisiones + IVA (los intereses van aparte).
  int? get cargosParaGuardar =>
      comisiones == null || iva == null ? null : comisiones! + iva!;

  /// `intereses_centavos` = intereses ordinarios.
  int? get interesesParaGuardar => interesesOrdinarios;

  /// `saldo_al_corte_centavos` = saldo total.
  int? get saldoAlCorteParaGuardar => saldoTotal;

  /// `pago_sin_intereses_centavos` = total a pagar.
  int? get pagoSinInteresesParaGuardar => totalAPagar;

  /// `tasa_declarada_pb` = tasa ordinaria.
  int? get tasaDeclaradaParaGuardar => tasaOrdinariaPb;

  /// Todos los campos por su nombre fijo (fechas en ISO). Solo para pruebas,
  /// la vista previa y la [huellaCanonica]; no lleva texto del PDF.
  Map<String, Object?> toMapa() => {
    CampoEstadoCuenta.terminacion.codigo: terminacion,
    CampoEstadoCuenta.periodoDesde.codigo: periodoDesde?.toString(),
    CampoEstadoCuenta.fechaCorte.codigo: fechaCorte?.toString(),
    CampoEstadoCuenta.fechaLimitePago.codigo: fechaLimitePago?.toString(),
    CampoEstadoCuenta.totalAPagar.codigo: totalAPagar,
    CampoEstadoCuenta.pagoMinimo.codigo: pagoMinimo,
    CampoEstadoCuenta.pagoMinimoConMsi.codigo: pagoMinimoConMsi,
    CampoEstadoCuenta.limiteCredito.codigo: limiteCredito,
    CampoEstadoCuenta.comprasAMesesSaldo.codigo: comprasAMesesSaldo,
    CampoEstadoCuenta.pagosDiferidos.codigo: pagosDiferidos,
    CampoEstadoCuenta.interesesComisionesIvaB1.codigo:
        interesesComisionesIvaB1,
    CampoEstadoCuenta.saldoUtilizado.codigo: saldoUtilizado,
    CampoEstadoCuenta.limiteDisponible.codigo: limiteDisponible,
    CampoEstadoCuenta.saldoAnterior.codigo: saldoAnterior,
    CampoEstadoCuenta.pagos.codigo: pagos,
    CampoEstadoCuenta.ajustes.codigo: ajustes,
    CampoEstadoCuenta.compras.codigo: compras,
    CampoEstadoCuenta.retiros.codigo: retiros,
    CampoEstadoCuenta.mensualidades.codigo: mensualidades,
    CampoEstadoCuenta.subtotal.codigo: subtotal,
    CampoEstadoCuenta.comisiones.codigo: comisiones,
    CampoEstadoCuenta.interesesOrdinarios.codigo: interesesOrdinarios,
    CampoEstadoCuenta.iva.codigo: iva,
    CampoEstadoCuenta.saldoTotal.codigo: saldoTotal,
    CampoEstadoCuenta.catPb.codigo: catPb,
    CampoEstadoCuenta.tasaOrdinariaPb.codigo: tasaOrdinariaPb,
    CampoEstadoCuenta.tasaMoratoriaPb.codigo: tasaMoratoriaPb,
    CampoEstadoCuenta.saldoPromedioDiario.codigo: saldoPromedioDiario,
    CampoEstadoCuenta.baseDeIntereses.codigo: baseDeIntereses,
    CampoEstadoCuenta.pagoParaSaldarEn12Meses.codigo: pagoParaSaldarEn12Meses,
    CampoEstadoCuenta.mesesPagandoSoloElMinimo.codigo:
        mesesPagandoSoloElMinimo,
  };

  /// Texto canónico de los **campos aceptados** (R11): mismos valores, mismo
  /// texto, sin importar el PDF de donde salieron. La app lo convierte en un
  /// resumen y lo mete en la clave del UUID v5. No incluye la terminación (la
  /// deuda ya identifica la tarjeta), la plantilla ni el emisor.
  String get huellaCanonica {
    final claves = toMapa().keys.where(
      (k) => k != CampoEstadoCuenta.terminacion.codigo,
    );
    final mapa = toMapa();
    return [for (final k in claves) '$k=${mapa[k] ?? ''}'].join(';');
  }

  /// Nunca imprime cifras ni la terminación (R6).
  @override
  String toString() => 'EstadoCuentaLeido($plantilla)';
}
