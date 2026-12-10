/// Validaciones de forma (V1 a V3, también puerta) y advertencias (no
/// bloquean) del estado de cuenta leído (Fase 8, secciones 6.3 y 7).
library;

import 'cuadre_estado_cuenta.dart';
import 'errores.dart';
import 'estado_cuenta_leido.dart';

/// Una validación de forma que falló: `V1`, `V2` o `V3` y, en V2, el campo.
class FallaDeValidacion {
  /// `V1`, `V2` o `V3`.
  final String codigo;

  /// Token fijo del campo (solo V2) o de lo que falló.
  final String? campo;

  const FallaDeValidacion(this.codigo, [this.campo]);

  ErrorEstadoCuenta get bloqueo => ErrorEstadoCuenta(
    CodigosEstadoCuenta.formaInvalida,
    campo == null ? codigo : '$codigo:$campo',
  );

  @override
  bool operator ==(Object other) =>
      other is FallaDeValidacion &&
      other.codigo == codigo &&
      other.campo == campo;

  @override
  int get hashCode => Object.hash(codigo, campo);

  @override
  String toString() => 'FallaDeValidacion(${campo == null ? codigo : '$codigo:$campo'})';
}

final RegExp _cuatroDigitos = RegExp(r'^[0-9]{4}$');

/// V1 a V3 (sección 7).
///
/// - **V1:** las tres fechas existen y `periodo desde ≤ corte < fecha límite`.
/// - **V2:** los importes que no admiten signo (compras, pagos, retiros,
///   mensualidades, comisiones, intereses, IVA, mínimos, total a pagar,
///   límite de crédito y saldo restante de meses) no son negativos. Los
///   importes son enteros por construcción (centavos).
/// - **V3:** la terminación son exactamente 4 dígitos. («Una sola cuenta y una
///   sola moneda» se comprueba al leer: `varias_cuentas`, `moneda_no_admitida`.)
///
/// Un dato ausente no es falla de V2: lo reporta el lector como campo no
/// encontrado y el cuadre que lo necesita no se evalúa.
List<FallaDeValidacion> validarFormaEstadoCuenta(EstadoCuentaLeido e) {
  final fallas = <FallaDeValidacion>[];

  final desde = e.periodoDesde;
  final corte = e.fechaCorte;
  final limite = e.fechaLimitePago;
  if (desde == null ||
      corte == null ||
      limite == null ||
      desde.despuesDe(corte) ||
      !corte.antesDe(limite)) {
    fallas.add(const FallaDeValidacion('V1'));
  }

  final sinSigno = <CampoEstadoCuenta, int?>{
    CampoEstadoCuenta.compras: e.compras,
    CampoEstadoCuenta.pagos: e.pagos,
    CampoEstadoCuenta.retiros: e.retiros,
    CampoEstadoCuenta.mensualidades: e.mensualidades,
    CampoEstadoCuenta.comisiones: e.comisiones,
    CampoEstadoCuenta.interesesOrdinarios: e.interesesOrdinarios,
    CampoEstadoCuenta.iva: e.iva,
    CampoEstadoCuenta.pagoMinimo: e.pagoMinimo,
    CampoEstadoCuenta.pagoMinimoConMsi: e.pagoMinimoConMsi,
    CampoEstadoCuenta.totalAPagar: e.totalAPagar,
    CampoEstadoCuenta.limiteCredito: e.limiteCredito,
    CampoEstadoCuenta.comprasAMesesSaldo: e.comprasAMesesSaldo,
  };
  for (final entrada in sinSigno.entries) {
    final v = entrada.value;
    if (v != null && v < 0) {
      fallas.add(FallaDeValidacion('V2', entrada.key.codigo));
    }
  }

  final t = e.terminacion;
  if (t == null || !_cuatroDigitos.hasMatch(t)) {
    fallas.add(const FallaDeValidacion('V3', 'terminacion'));
  }
  return fallas;
}

/// Qué tan lejos es «razonable» (advertencia, **no** puerta). Son propuestas
/// del agente; el dueño las ajusta.
class ParametrosDePlausibilidad {
  /// Tasa ordinaria por encima de esto (puntos base) se avisa. 20,000 = 200 %.
  final int tasaMaximaPb;

  /// CAT por encima de esto (puntos base). 40,000 = 400 %.
  final int catMaximoPb;

  /// Días máximos de corte a fecha límite antes de avisar.
  final int diasMaximosHastaFechaLimite;

  const ParametrosDePlausibilidad({
    this.tasaMaximaPb = 20000,
    this.catMaximoPb = 40000,
    this.diasMaximosHastaFechaLimite = 60,
  });
}

/// Avisos que no bloquean. Cada uno trae su frase fija (sin cifras).
enum AdvertenciaEstadoCuenta {
  /// Límite disponible < 0: se muestra con signo como referencia.
  sobregiro('sobregiro', 'El límite disponible es negativo (sobregiro).'),

  /// C7 y C8 cuadran con las compras a meses dentro de lo utilizado:
  /// evidencia para P8 (no cambia la bandera de la tarjeta).
  msiOcupanLimite(
    'msi_ocupan_limite',
    'En este emisor, los MSI ocupan límite (se ve en tu estado de cuenta).',
  ),
  minimoMayorQueTotal(
    'minimo_mayor_que_total',
    'El pago mínimo es mayor que el total a pagar.',
  ),
  tasaFueraDeRango(
    'tasa_fuera_de_rango',
    'La tasa ordinaria se ve fuera de lo razonable.',
  ),
  catFueraDeRango(
    'cat_fuera_de_rango',
    'El CAT se ve fuera de lo razonable.',
  ),
  fechaLimiteLejana(
    'fecha_limite_lejana',
    'La fecha límite de pago queda muy lejos del corte.',
  ),
  cargosB1Distintos(
    'cargos_b1_distintos',
    'Los intereses, comisiones e IVA del resumen de pago no coinciden con los del resumen de movimientos.',
  ),
  monedaNoDeclarada(
    'moneda_no_declarada',
    'El PDF no dice en qué moneda está; se asume pesos mexicanos.',
  );

  final String codigo;
  final String mensaje;
  const AdvertenciaEstadoCuenta(this.codigo, this.mensaje);
}

/// Advertencias del estado leído. [cuadres] sirve para la evidencia de MSI y
/// [monedaDeclarada] viene del lector.
List<AdvertenciaEstadoCuenta> advertenciasDeEstadoCuenta(
  EstadoCuentaLeido e, {
  EvaluacionDeCuadres? cuadres,
  bool monedaDeclarada = true,
  ParametrosDePlausibilidad parametros = const ParametrosDePlausibilidad(),
}) {
  final lista = <AdvertenciaEstadoCuenta>[];

  final disp = e.limiteDisponible;
  if (disp != null && disp < 0) lista.add(AdvertenciaEstadoCuenta.sobregiro);

  final rest = e.comprasAMesesSaldo;
  if (cuadres != null &&
      rest != null &&
      rest > 0 &&
      (cuadres.cuadre(IdCuadre.c7)?.cumple ?? false) &&
      (cuadres.cuadre(IdCuadre.c8)?.cumple ?? false)) {
    lista.add(AdvertenciaEstadoCuenta.msiOcupanLimite);
  }

  final minimo = e.pagoMinimo;
  final total = e.totalAPagar;
  if (minimo != null && total != null && minimo > total) {
    lista.add(AdvertenciaEstadoCuenta.minimoMayorQueTotal);
  }

  final tasa = e.tasaOrdinariaPb;
  if (tasa != null && tasa > parametros.tasaMaximaPb) {
    lista.add(AdvertenciaEstadoCuenta.tasaFueraDeRango);
  }
  final cat = e.catPb;
  if (cat != null && cat > parametros.catMaximoPb) {
    lista.add(AdvertenciaEstadoCuenta.catFueraDeRango);
  }

  final corte = e.fechaCorte;
  final limite = e.fechaLimitePago;
  if (corte != null &&
      limite != null &&
      corte.diasHasta(limite) > parametros.diasMaximosHastaFechaLimite) {
    lista.add(AdvertenciaEstadoCuenta.fechaLimiteLejana);
  }

  final b1 = e.interesesComisionesIvaB1;
  final b2 = (e.interesesOrdinarios == null ||
          e.comisiones == null ||
          e.iva == null)
      ? null
      : e.interesesOrdinarios! + e.comisiones! + e.iva!;
  if (b1 != null && b2 != null && b1 != b2) {
    lista.add(AdvertenciaEstadoCuenta.cargosB1Distintos);
  }

  if (!monedaDeclarada) lista.add(AdvertenciaEstadoCuenta.monedaNoDeclarada);
  return lista;
}
