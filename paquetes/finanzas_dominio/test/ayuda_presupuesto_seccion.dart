// Datos de la sección «Presupuesto» (Fase 8): el hogar de Ana y Alex de 5.6
// bis con calendarios y los cuatro pagos grandes de 5.6 ter. Montos
// ilustrativos del diseño, fechas inventadas, nunca datos reales.
import 'package:finanzas_dominio/finanzas_dominio.dart';

const libroCasa = 'libro-casa';

Ingreso ingresoAna() => Ingreso(
  id: 'ana',
  libroId: libroCasa,
  nombre: 'Sueldo de Ana',
  cuentaOrigenId: 'sueldo-ana',
  cuentaDestinoId: 'banco',
  vigencias: [
    VigenciaIngreso(
      id: 'v-ana',
      ingresoId: 'ana',
      montoNeto: 900000,
      calendario: const CalendarioConfig.quincenal(),
      desde: Fecha(2026, 1, 1),
    ),
  ],
);

Ingreso ingresoAlex() => Ingreso(
  id: 'alex',
  libroId: libroCasa,
  nombre: 'Sueldo de Alex',
  cuentaOrigenId: 'sueldo-alex',
  cuentaDestinoId: 'banco',
  vigencias: [
    VigenciaIngreso(
      id: 'v-alex',
      ingresoId: 'alex',
      montoNeto: 1400000,
      calendario: const CalendarioConfig.mensual([0]),
      desde: Fecha(2026, 1, 1),
    ),
  ],
);

Compromiso _c(
  String id,
  String nombre,
  int monto,
  Frecuencia f,
  CalendarioConfig? cal, {
  GrupoCompromiso grupo = GrupoCompromiso.otro,
  TipoCompromiso tipo = TipoCompromiso.fija,
  bool protegida = false,
}) => Compromiso(
  id: id,
  libroId: libroCasa,
  nombre: nombre,
  tipo: tipo,
  cuentaGastoId: 'g-vivienda',
  monto: monto,
  frecuencia: f,
  calendario: cal,
  grupo: grupo,
  protegida: protegida,
);

/// Los compromisos del ejemplo, con día de pago y grupo.
List<Compromiso> compromisosEjemplo() => [
  _c(
    'renta',
    'Renta',
    800000,
    Frecuencia.mensual,
    const CalendarioConfig.mensual([1]),
    grupo: GrupoCompromiso.vivienda,
    protegida: true,
  ),
  _c(
    'luz',
    'Luz',
    90000,
    Frecuencia.bimestral,
    CalendarioConfig.cadaMeses(Fecha(2026, 10, 15), 2),
    grupo: GrupoCompromiso.servicios,
    protegida: true,
  ),
  _c(
    'agua',
    'Agua',
    30000,
    Frecuencia.mensual,
    const CalendarioConfig.mensual([10]),
    grupo: GrupoCompromiso.servicios,
    protegida: true,
  ),
  _c(
    'internet',
    'Internet',
    40000,
    Frecuencia.mensual,
    const CalendarioConfig.mensual([12]),
    grupo: GrupoCompromiso.servicios,
    protegida: true,
  ),
  _c(
    'celular',
    'Celular',
    35000,
    Frecuencia.mensual,
    const CalendarioConfig.mensual([20]),
    grupo: GrupoCompromiso.servicios,
  ),
  _c(
    'placas-predial',
    'Reserva: placas y predial',
    156000,
    Frecuencia.anual,
    null,
    tipo: TipoCompromiso.reserva,
  ),
];

Sobre _s(
  String id,
  String nombre,
  int monto, {
  Prioridad prioridad = Prioridad.deseable,
}) => Sobre(
  id: id,
  libroId: libroCasa,
  cuentaGastoId: 'g-$id',
  nombre: nombre,
  montoSemanal: monto,
  prioridad: prioridad,
);

/// Los siete sobres semanales del ejemplo ($3,250.00 en total).
List<Sobre> sobresEjemplo() => [
  _s('alimentacion', 'Alimentación', 150000, prioridad: Prioridad.necesario),
  _s('transporte', 'Transporte', 70000, prioridad: Prioridad.necesario),
  _s('salud', 'Salud', 30000),
  _s('limpieza', 'Limpieza', 15000),
  _s('cuidado-personal', 'Cuidado personal', 15000),
  _s(
    'entretenimiento',
    'Entretenimiento',
    25000,
    prioridad: Prioridad.discrecional,
  ),
  _s('vestimenta', 'Vestimenta', 20000, prioridad: Prioridad.discrecional),
];

List<Deuda> deudasEjemplo() => [
  const Deuda(
    id: 'tarjeta',
    libroId: libroCasa,
    nombre: 'Tarjeta',
    tipo: TipoDeuda.conCosto,
    abono: 120000,
    frecuencia: Frecuencia.mensual,
    calendario: CalendarioConfig.mensual([20]),
    tasaAnualPuntosBase: 4800,
  ),
  const Deuda(
    id: 'familiar',
    libroId: libroCasa,
    nombre: 'Préstamo familiar',
    tipo: TipoDeuda.familiar,
    abono: 50000,
    frecuencia: Frecuencia.mensual,
    calendario: CalendarioConfig.mensual([25]),
  ),
];

/// Lunes de la semana 1 de los pagos grandes del diseño (5.6 ter).
final semana1Previsibles = Semana.de(Fecha(2027, 1, 4));

/// El lunes de la semana [k] (1 = la primera) de los pagos grandes.
Fecha lunesDeLaSemana(int k) => semana1Previsibles.mas(k - 1).inicio;

GastoPrevisible gastoPrevisible(
  String id,
  String nombre,
  int monto,
  Fecha vence, {
  int? ciclo = 12,
  ReglaDiaInhabil regla = ReglaDiaInhabil.siguienteDiaHabil,
  DestinoDelSobrante sobranteA = DestinoDelSobrante.siguienteCiclo,
  bool activo = true,
}) => GastoPrevisible(
  id: id,
  libroId: libroCasa,
  nombre: nombre,
  cuentaGastoId: 'g-vivienda',
  montoEstimado: monto,
  cicloMeses: ciclo,
  primerVencimiento: vence,
  regla: regla,
  sobranteA: sobranteA,
  activo: activo,
);

SobrePrevision sobreDe(
  GastoPrevisible g, {
  String? id,
  int ciclo = 1,
  int apartadoInicial = 0,
  int? objetivo,
}) => SobrePrevision(
  id: id ?? 's-${g.id}',
  gastoId: g.id,
  ciclo: ciclo,
  vencimiento: g.vencimientoDelCiclo(ciclo),
  objetivo: objetivo ?? g.montoEstimado,
  apartadoInicial: apartadoInicial,
);

/// Los cuatro pagos grandes del diseño: predial $1,560 (semana 12), agua
/// potable $780 (8), refrendo $1,300 (20) y seguro $6,240 (30), cada uno con
/// su vencimiento un lunes (así `n` es exactamente la semana).
List<GastoPrevisible> cuatroPagosGrandes() => [
  gastoPrevisible('predial', 'Predial', 156000, lunesDeLaSemana(12)),
  gastoPrevisible('agua', 'Agua potable', 78000, lunesDeLaSemana(8)),
  gastoPrevisible('refrendo', 'Refrendo', 130000, lunesDeLaSemana(20)),
  gastoPrevisible('seguro', 'Seguro', 624000, lunesDeLaSemana(30)),
];

List<SobrePrevision> sobresDeLosCuatro() => [
  for (final g in cuatroPagosGrandes()) sobreDe(g),
];
