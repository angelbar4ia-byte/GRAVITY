/// Datos guardados de la Fase 2: compras a meses (MSI), estados de cuenta,
/// bolsas de ahorro, aportaciones semanales y retiros. Sin dinero inventado:
/// todo lo captura la persona. El saldo de una bolsa o de una deuda sale del
/// libro (cuenta de ahorro o pasivo), nunca se guarda.
library;

import 'ahorro.dart';
import 'fecha.dart';

/// Compra a meses sin intereses de un libro (`fin_msi`).
class Msi {
  final String id;
  final String libroId;
  final String deudaId;
  final String? tarjetaDeudaId;
  final String cuentaPasivoId;
  final String? comercio;
  final String? descripcion;
  final Fecha fechaCompra;
  final int montoTotal;
  final int mensualidades;
  final bool activo;

  /// De dónde viene la ficha (`fin_msi.via`, migración 20261163, D36): una compra
  /// **nueva** que registró una persona o historia importada. Solo la primera se
  /// revisa contra el límite de su tarjeta en el servidor.
  final ViaMsi via;

  /// Mensualidades que ya estaban pagadas al registrar la compra
  /// (`fin_msi.pagadas_al_crear`). 0 = compra nueva; una o más = compra en curso
  /// (historia: el servidor no la revisa contra el límite).
  final int pagadasAlCrear;

  const Msi({
    required this.id,
    required this.libroId,
    required this.deudaId,
    this.tarjetaDeudaId,
    required this.cuentaPasivoId,
    this.comercio,
    this.descripcion,
    required this.fechaCompra,
    required this.montoTotal,
    required this.mensualidades,
    this.activo = true,
    this.via = ViaMsi.manual,
    this.pagadasAlCrear = 0,
  });

  /// La misma ficha con [activo] cambiado (lo usa «Dar de baja el MSI»).
  Msi copiar({bool? activo}) => Msi(
    id: id,
    libroId: libroId,
    deudaId: deudaId,
    tarjetaDeudaId: tarjetaDeudaId,
    cuentaPasivoId: cuentaPasivoId,
    comercio: comercio,
    descripcion: descripcion,
    fechaCompra: fechaCompra,
    montoTotal: montoTotal,
    mensualidades: mensualidades,
    activo: activo ?? this.activo,
    via: via,
    pagadasAlCrear: pagadasAlCrear,
  );
}

/// Cómo nació la ficha de una compra a meses (`fin_msi.via`): `manual` es una
/// compra nueva registrada por una persona (el servidor la revisa contra el
/// límite de su tarjeta, D36); `importacion` viene de la ficha importada
/// (historia: no se revisa). Lo más estricto es `manual`.
enum ViaMsi {
  manual('manual'),
  importacion('importacion');

  const ViaMsi(this.clave);
  final String clave;

  static ViaMsi deClave(Object? clave) =>
      clave == 'importacion' ? importacion : manual;
}

/// De dónde salió el límite disponible de un estado de cuenta
/// (`fin_estados_cuenta.limite_disponible_origen`): lo escribió la persona o lo
/// leyó el lector de PDF. Rectificar a mano siempre deja `manual`.
enum OrigenLimiteDisponible {
  manual('manual'),
  pdf('pdf');

  const OrigenLimiteDisponible(this.clave);
  final String clave;

  static OrigenLimiteDisponible? deClave(Object? clave) {
    for (final o in values) {
      if (o.clave == clave) return o;
    }
    return null;
  }
}

/// Cómo se capturó el estado de cuenta (`fin_estados_cuenta.via`).
enum ViaEstadoCuenta {
  manual('manual'),
  pdf('pdf');

  const ViaEstadoCuenta(this.clave);
  final String clave;

  static ViaEstadoCuenta deClave(Object? clave) =>
      clave == 'pdf' ? pdf : manual;
}

/// Estado de cuenta capturado a mano o leído de un PDF (`fin_estados_cuenta`,
/// solo agregar: para un mismo corte vale el registro más reciente; rectificar
/// es agregar otro registro que apunta al anterior con [rectificaA]).
class EstadoDeCuenta {
  final String id;
  final String libroId;
  final String deudaId;
  final Fecha fechaCorte;
  final Fecha fechaLimitePago;
  final int saldoAlCorte;
  final int pagoMinimo;
  final int pagoSinIntereses;
  final int intereses;
  final int cargos;
  final int? tasaDeclaradaPb;
  final int? catPb;

  /// El límite disponible que el emisor imprime en el estado de cuenta, solo
  /// como **referencia** junto al cálculo del libro (nunca lo sustituye). Puede
  /// ser negativo (sobregiro). `null` si no se capturó.
  final int? limiteDisponible;

  /// De dónde salió [limiteDisponible] (nulo si no hay límite disponible).
  final OrigenLimiteDisponible? limiteDisponibleOrigen;

  /// El registro del mismo corte que este **rectifica** (nulo si no rectifica
  /// nada).
  final String? rectificaA;

  /// Cómo se capturó el estado.
  final ViaEstadoCuenta via;

  /// Límite de crédito que dice el estado (solo cuando lo trae el lector de
  /// PDF; hoy nulo). Referencia para el aviso de cuadre al rectificar.
  final int? limiteCredito;

  /// Uso de la línea de crédito que dice el estado (solo con el lector de PDF;
  /// hoy nulo, no se guarda en el servidor): con [limiteCredito] sirve para el
  /// aviso de cuadre `límite − uso` al rectificar.
  final int? usoDeLaLinea;

  final DateTime registradoEn;

  const EstadoDeCuenta({
    required this.id,
    required this.libroId,
    required this.deudaId,
    required this.fechaCorte,
    required this.fechaLimitePago,
    required this.saldoAlCorte,
    required this.pagoMinimo,
    required this.pagoSinIntereses,
    this.intereses = 0,
    this.cargos = 0,
    this.tasaDeclaradaPb,
    this.catPb,
    this.limiteDisponible,
    this.limiteDisponibleOrigen,
    this.rectificaA,
    this.via = ViaEstadoCuenta.manual,
    this.limiteCredito,
    this.usoDeLaLinea,
    required this.registradoEn,
  });

  /// El mismo estado de cuenta con otro límite disponible: un registro **nuevo**
  /// ([id], [registradoEn]) que rectifica a este.
  EstadoDeCuenta rectificado({
    required String id,
    required int limiteDisponible,
    required DateTime registradoEn,
  }) => EstadoDeCuenta(
    id: id,
    libroId: libroId,
    deudaId: deudaId,
    fechaCorte: fechaCorte,
    fechaLimitePago: fechaLimitePago,
    saldoAlCorte: saldoAlCorte,
    pagoMinimo: pagoMinimo,
    pagoSinIntereses: pagoSinIntereses,
    intereses: intereses,
    cargos: cargos,
    tasaDeclaradaPb: tasaDeclaradaPb,
    catPb: catPb,
    limiteDisponible: limiteDisponible,
    limiteDisponibleOrigen: OrigenLimiteDisponible.manual,
    rectificaA: this.id,
    via: via,
    limiteCredito: limiteCredito,
    usoDeLaLinea: usoDeLaLinea,
    registradoEn: registradoEn,
  );
}

/// Tipo de bolsa (`fin_bolsas_ahorro.tipo`).
enum TipoBolsaAhorro {
  fondoEmergencia('fondo_emergencia'),
  reserva('reserva'),
  metaFecha('meta_fecha'),
  metaLibre('meta_libre');

  const TipoBolsaAhorro(this.clave);
  final String clave;

  static TipoBolsaAhorro deClave(String c) =>
      values.firstWhere((t) => t.clave == c);
}

/// Bolsa de ahorro: una cuenta de tipo ahorro con su configuración.
class BolsaAhorro {
  final String id;
  final String libroId;
  final String nombre;
  final TipoBolsaAhorro tipo;
  final String cuentaId;
  final int? meta;
  final int? montoAnual;
  final Fecha? fechaMeta;
  final int? nivelMeta;
  final int? aporteFijo;
  final int? aportePb;
  final List<MetodoAhorro> metodos;
  final int redondeoMultiplo;
  final int? retoBase;
  final int prioridad;
  final bool activa;

  const BolsaAhorro({
    required this.id,
    required this.libroId,
    required this.nombre,
    required this.tipo,
    required this.cuentaId,
    this.meta,
    this.montoAnual,
    this.fechaMeta,
    this.nivelMeta,
    this.aporteFijo,
    this.aportePb,
    this.metodos = const [],
    this.redondeoMultiplo = 1000,
    this.retoBase,
    this.prioridad = 1,
    this.activa = true,
  });

  BolsaAhorro copiar({bool? activa, int? meta, int? nivelMeta}) => BolsaAhorro(
    id: id,
    libroId: libroId,
    nombre: nombre,
    tipo: tipo,
    cuentaId: cuentaId,
    meta: meta ?? this.meta,
    montoAnual: montoAnual,
    fechaMeta: fechaMeta,
    nivelMeta: nivelMeta ?? this.nivelMeta,
    aporteFijo: aporteFijo,
    aportePb: aportePb,
    metodos: metodos,
    redondeoMultiplo: redondeoMultiplo,
    retoBase: retoBase,
    prioridad: prioridad,
    activa: activa ?? this.activa,
  );
}

/// Estado de una aportación semanal (`fin_aportaciones_ahorro.estado`).
enum EstadoAportacion {
  propuesta,
  confirmada,
  pospuesta,
  omitida;

  static EstadoAportacion deClave(String c) =>
      values.firstWhere((e) => e.name == c);
}

/// Reparto semanal por bolsa. Lo no aportado queda pendiente sin castigo.
class AportacionAhorro {
  final String id;
  final String libroId;
  final String semanaId;
  final String bolsaId;
  final int sugerido;
  final int aportado;
  final EstadoAportacion estado;
  final String? movimientoId;

  const AportacionAhorro({
    required this.id,
    required this.libroId,
    required this.semanaId,
    required this.bolsaId,
    required this.sugerido,
    this.aportado = 0,
    this.estado = EstadoAportacion.propuesta,
    this.movimientoId,
  });

  int get pendiente => sugerido > aportado ? sugerido - aportado : 0;
}

/// Retiro de una bolsa (solo agregar).
class RetiroAhorro {
  final String id;
  final String libroId;
  final String bolsaId;
  final String movimientoId;
  final TipoRetiro tipo;
  final String? motivo;
  final String? bolsaDestinoId;
  final DateTime registradoEn;

  const RetiroAhorro({
    required this.id,
    required this.libroId,
    required this.bolsaId,
    required this.movimientoId,
    required this.tipo,
    this.motivo,
    this.bolsaDestinoId,
    required this.registradoEn,
  });
}
