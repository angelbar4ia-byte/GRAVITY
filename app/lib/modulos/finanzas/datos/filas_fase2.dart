/// Filas de las tablas de la Fase 2 (`fin_msi`, `fin_estados_cuenta`,
/// `fin_bolsas_ahorro`, `fin_aportaciones_ahorro`, `fin_retiros_ahorro`).
/// Las columnas que pone el servidor (`recibido_en`, `registrado_por`,
/// `pendiente_centavos`, `confirmada_por`, `confirmada_en`) no se envían.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart';

import 'filas.dart';

Map<String, Object?> filaMsi(Msi m, {required String hogarId}) => {
  'id': m.id,
  'hogar_id': hogarId,
  'libro_id': m.libroId,
  'deuda_id': m.deudaId,
  'tarjeta_deuda_id': m.tarjetaDeudaId,
  'cuenta_pasivo_id': m.cuentaPasivoId,
  'comercio': m.comercio,
  'descripcion': m.descripcion,
  'fecha_compra': fechaIso(m.fechaCompra),
  'monto_total_centavos': m.montoTotal,
  'mensualidades': m.mensualidades,
  'activo': m.activo,
  // Migración 20261163 (D36): sin estas dos, el servidor toma `manual` y 0
  // pagadas (lo más estricto) y rechaza con FN001 toda ficha que no quepa en el
  // límite de su tarjeta, también la de un MSI en curso o importado.
  'via': m.via.clave,
  'pagadas_al_crear': m.pagadasAlCrear,
};

Msi msiDeFila(Map<String, dynamic> f) => Msi(
  id: '${f['id']}',
  libroId: '${f['libro_id']}',
  deudaId: '${f['deuda_id']}',
  tarjetaDeudaId: texto(f['tarjeta_deuda_id']),
  cuentaPasivoId: '${f['cuenta_pasivo_id']}',
  comercio: texto(f['comercio']),
  descripcion: texto(f['descripcion']),
  fechaCompra: fechaReq(f['fecha_compra']),
  montoTotal: entero(f['monto_total_centavos']),
  mensualidades: entero(f['mensualidades']),
  activo: booleano(f['activo'], true),
  // Sin las columnas (servidor anterior a 20261163) se lee lo más estricto.
  via: ViaMsi.deClave(f['via']),
  pagadasAlCrear: entero(f['pagadas_al_crear']),
);

Map<String, Object?> filaEstadoDeCuenta(
  EstadoDeCuenta e, {
  required String hogarId,
}) => {
  'id': e.id,
  'hogar_id': hogarId,
  'libro_id': e.libroId,
  'deuda_id': e.deudaId,
  'fecha_corte': fechaIso(e.fechaCorte),
  'fecha_limite_pago': fechaIso(e.fechaLimitePago),
  'saldo_al_corte_centavos': e.saldoAlCorte,
  'pago_minimo_centavos': e.pagoMinimo,
  'pago_sin_intereses_centavos': e.pagoSinIntereses,
  'intereses_centavos': e.intereses,
  'cargos_centavos': e.cargos,
  'tasa_declarada_pb': e.tasaDeclaradaPb,
  'cat_pb': e.catPb,
  'via': e.via.clave,
  'registrado_en': horaIso(e.registradoEn),
  // Solo cuando hay límite disponible: un estado sin él se guarda igual que
  // antes (`limite_disponible_centavos` es de la migración 20261159; `..._origen`
  // y `rectifica_a`, de la 20261160).
  if (e.limiteDisponible != null) ...{
    'limite_disponible_centavos': e.limiteDisponible,
    'limite_disponible_origen': e.limiteDisponibleOrigen?.clave,
  },
  if (e.rectificaA != null) 'rectifica_a': e.rectificaA,
  // Migración 20261160: el límite de crédito que trae el lector de PDF (o que
  // una rectificación copia del vigente). Pago mínimo con mensualidades, IVA y
  // plantilla esperan al lector de PDF (E4): el dominio aún no los tiene.
  if (e.limiteCredito != null) 'limite_credito_centavos': e.limiteCredito,
};

EstadoDeCuenta estadoDeCuentaDeFila(Map<String, dynamic> f) => EstadoDeCuenta(
  id: '${f['id']}',
  libroId: '${f['libro_id']}',
  deudaId: '${f['deuda_id']}',
  fechaCorte: fechaReq(f['fecha_corte']),
  fechaLimitePago: fechaReq(f['fecha_limite_pago']),
  saldoAlCorte: entero(f['saldo_al_corte_centavos']),
  pagoMinimo: entero(f['pago_minimo_centavos']),
  pagoSinIntereses: entero(f['pago_sin_intereses_centavos']),
  intereses: entero(f['intereses_centavos']),
  cargos: entero(f['cargos_centavos']),
  tasaDeclaradaPb: enteroONulo(f['tasa_declarada_pb']),
  catPb: enteroONulo(f['cat_pb']),
  limiteDisponible: enteroONulo(f['limite_disponible_centavos']),
  // Sin la columna de origen (aún no existe en el servidor) se lee como
  // `manual`: es lo que escribe la app.
  limiteDisponibleOrigen: f['limite_disponible_centavos'] == null
      ? null
      : (OrigenLimiteDisponible.deClave(f['limite_disponible_origen']) ??
            OrigenLimiteDisponible.manual),
  rectificaA: texto(f['rectifica_a']),
  via: ViaEstadoCuenta.deClave(f['via']),
  limiteCredito: enteroONulo(f['limite_credito_centavos']),
  registradoEn:
      horaDe(f['registrado_en']) ?? DateTime.fromMillisecondsSinceEpoch(0),
);

/// Un vínculo del libro con un corte (`fin_vinculos_estado_cuenta`, migración
/// 20261161). **Sin** importes, comercios, texto ni nombre de archivo
/// (R19 del lector): solo ids, fecha del corte y resultado. `registrado_por` y
/// `recibido_en` los pone el servidor.
///
/// Un vínculo es **de un movimiento o de una compra a meses (MSI), nunca de
/// los dos** (migración 20261165, check `fin_vinculos_ec_objeto`): la fila lleva
/// `movimiento_id` o `msi_id`, y solo uno. `como = 'difiere'` solo con un MSI y
/// `resultado = 'conciliado'` (check `fin_vinculos_ec_difiere`); la fila que no
/// lo cumple no se arma.
Map<String, Object?> filaVinculoEstadoCuenta(
  VinculoEstadoCuenta v, {
  required String hogarId,
}) {
  if (v.como == ComoVinculo.difiere &&
      !(v.esDeMsi && v.resultado == ResultadoVinculo.conciliado)) {
    throw ArgumentError(
      '«Otro saldo restante» solo vale para una compra a meses conciliada.',
    );
  }
  return {
    'id': v.id,
    'hogar_id': hogarId,
    'libro_id': v.libroId,
    'deuda_id': v.deudaId,
    'fecha_corte': fechaIso(v.fechaCorte),
    if (v.esDeMsi) 'msi_id': v.movimientoId else 'movimiento_id': v.movimientoId,
    'resultado': v.resultado.clave,
    'como': v.como.clave,
    'nota': v.nota,
    'registrado_en': horaIso(v.registradoEn),
  };
}

VinculoEstadoCuenta vinculoEstadoCuentaDeFila(Map<String, dynamic> f) =>
    VinculoEstadoCuenta(
      id: '${f['id']}',
      libroId: '${f['libro_id']}',
      deudaId: '${f['deuda_id']}',
      fechaCorte: fechaReq(f['fecha_corte']),
      // Un vínculo es de un movimiento o de una compra a meses (msi_id).
      movimientoId: '${f['msi_id'] ?? f['movimiento_id']}',
      esDeMsi: f['msi_id'] != null,
      resultado:
          ResultadoVinculo.deClave(f['resultado']) ?? ResultadoVinculo.enEspera,
      como: ComoVinculo.deClave(f['como']) ?? ComoVinculo.manual,
      nota: texto(f['nota']),
      registradoPor: '${f['registrado_por'] ?? ''}',
      registradoEn:
          horaDe(f['registrado_en']) ?? DateTime.fromMillisecondsSinceEpoch(0),
    );

/// El resumen sin cifras de la conciliación de un corte (`fin_cortes_
/// conciliados`, migración 20261161).
Map<String, Object?> filaCorteConciliado(
  CorteConciliado c, {
  required String hogarId,
}) => {
  'id': c.id,
  'hogar_id': hogarId,
  'libro_id': c.libroId,
  'deuda_id': c.deudaId,
  'fecha_corte': fechaIso(c.fechaCorte),
  'via': c.via.clave,
  'comparables': c.comparables,
  'lineas_sin_capturar': c.lineasSinCapturar,
  'registrado_en': horaIso(c.registradoEn),
};

CorteConciliado corteConciliadoDeFila(Map<String, dynamic> f) =>
    CorteConciliado(
      id: '${f['id']}',
      libroId: '${f['libro_id']}',
      deudaId: '${f['deuda_id']}',
      fechaCorte: fechaReq(f['fecha_corte']),
      via: ViaConciliacion.deClave(f['via']),
      comparables: entero(f['comparables']),
      lineasSinCapturar: entero(f['lineas_sin_capturar']),
      registradoPor: '${f['registrado_por'] ?? ''}',
      registradoEn:
          horaDe(f['registrado_en']) ?? DateTime.fromMillisecondsSinceEpoch(0),
    );

Map<String, Object?> filaBolsa(BolsaAhorro b, {required String hogarId}) => {
  'id': b.id,
  'hogar_id': hogarId,
  'libro_id': b.libroId,
  'nombre': b.nombre,
  'tipo': b.tipo.clave,
  'cuenta_id': b.cuentaId,
  'meta_centavos': b.meta,
  'monto_anual_centavos': b.montoAnual,
  'fecha_meta': b.fechaMeta == null ? null : fechaIso(b.fechaMeta!),
  'nivel_meta': b.nivelMeta,
  'aporte_fijo_centavos': b.aporteFijo,
  'aporte_pb': b.aportePb,
  'metodos': [for (final m in b.metodos) m.clave],
  'redondeo_multiplo_centavos': b.redondeoMultiplo,
  'reto_base_centavos': b.retoBase,
  'prioridad': b.prioridad,
  'activa': b.activa,
};

BolsaAhorro bolsaDeFila(Map<String, dynamic> f) => BolsaAhorro(
  id: '${f['id']}',
  libroId: '${f['libro_id']}',
  nombre: '${f['nombre']}',
  tipo: TipoBolsaAhorro.deClave('${f['tipo']}'),
  cuentaId: '${f['cuenta_id']}',
  meta: enteroONulo(f['meta_centavos']),
  montoAnual: enteroONulo(f['monto_anual_centavos']),
  fechaMeta: fechaDe(f['fecha_meta']),
  nivelMeta: enteroONulo(f['nivel_meta']),
  aporteFijo: enteroONulo(f['aporte_fijo_centavos']),
  aportePb: enteroONulo(f['aporte_pb']),
  metodos: [
    for (final m in (f['metodos'] as List? ?? const []))
      ?MetodoAhorro.deClave('$m'),
  ],
  redondeoMultiplo: entero(f['redondeo_multiplo_centavos'], 1000),
  retoBase: enteroONulo(f['reto_base_centavos']),
  prioridad: entero(f['prioridad'], 1),
  activa: booleano(f['activa'], true),
);

Map<String, Object?> filaAportacion(
  AportacionAhorro a, {
  required String hogarId,
}) => {
  'id': a.id,
  'hogar_id': hogarId,
  'libro_id': a.libroId,
  'semana_id': a.semanaId,
  'bolsa_id': a.bolsaId,
  'sugerido_centavos': a.sugerido,
  'aportado_centavos': a.aportado,
  'estado': a.estado.name,
  'movimiento_id': a.movimientoId,
};

AportacionAhorro aportacionDeFila(Map<String, dynamic> f) => AportacionAhorro(
  id: '${f['id']}',
  libroId: '${f['libro_id']}',
  semanaId: '${f['semana_id']}',
  bolsaId: '${f['bolsa_id']}',
  sugerido: entero(f['sugerido_centavos']),
  aportado: entero(f['aportado_centavos']),
  estado: EstadoAportacion.deClave('${f['estado']}'),
  movimientoId: texto(f['movimiento_id']),
);

Map<String, Object?> filaRetiro(RetiroAhorro r, {required String hogarId}) => {
  'id': r.id,
  'hogar_id': hogarId,
  'libro_id': r.libroId,
  'bolsa_id': r.bolsaId,
  'movimiento_id': r.movimientoId,
  'tipo': nombreEnum(r.tipo),
  'motivo': r.motivo,
  'bolsa_destino_id': r.bolsaDestinoId,
  'registrado_en': horaIso(r.registradoEn),
};

RetiroAhorro retiroDeFila(Map<String, dynamic> f) => RetiroAhorro(
  id: '${f['id']}',
  libroId: '${f['libro_id']}',
  bolsaId: '${f['bolsa_id']}',
  movimientoId: '${f['movimiento_id']}',
  tipo: enumDe(TipoRetiro.values, f['tipo']),
  motivo: texto(f['motivo']),
  bolsaDestinoId: texto(f['bolsa_destino_id']),
  registradoEn:
      horaDe(f['registrado_en']) ?? DateTime.fromMillisecondsSinceEpoch(0),
);
