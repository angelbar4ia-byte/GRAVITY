/// Lo que decide la sección «Presupuesto» sobre los pagos grandes, la
/// conversión de reservas, Imprevistos y el Calendario (Fase 8, etapa 5;
/// `docs/specs/fase-8-finanzas-presupuesto-seccion.md`, secciones 4.2, 4.4 y
/// 4.7). Dart puro: no toca la pantalla ni el reloj (recibe `hoy`), el dinero
/// va en centavos y **nada se inventa**: lo que no se sabe se pregunta.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart'
    hide Semaforo, formatearCentavos, TipoLibro, puntosBaseEnCien;

import '../datos/repositorio_prevision.dart';

/// Los pagos grandes de un libro: gastos activos, todos sus sobres y el saldo
/// apartado que dio el servidor (solo en memoria).
class PrevisionDelLibro {
  const PrevisionDelLibro({
    this.gastos = const [],
    this.sobres = const [],
    this.apartados = const {},
  });

  static const vacia = PrevisionDelLibro();

  final List<GastoPrevisible> gastos;
  final List<SobrePrevision> sobres;
  final Map<String, int> apartados;

  factory PrevisionDelLibro.de(DatosPrevision d, String libroId) {
    final gastos = d.gastosDe(libroId);
    final ids = {for (final g in gastos) g.id};
    return PrevisionDelLibro(
      gastos: gastos,
      sobres: [
        for (final s in d.sobres)
          if (ids.contains(s.gastoId)) s,
      ],
      apartados: d.apartados,
    );
  }

  /// Sobres abiertos con su gasto activo.
  List<PrevisionDeHoy> get previsiones => [
    for (final g in gastos)
      for (final s in sobres)
        if (s.gastoId == g.id && s.abierto) (gasto: g, sobre: s),
  ];

  bool get hayAbiertos => previsiones.isNotEmpty;
}

/// Lo asignado a [sobreId] por las semanas guardadas del libro (partidas
/// `prevision`), para el saldo apartado y la partida de la semana en curso.
List<AportacionDeSemana> aportacionesDeSobre(
  DatosFinanzas d,
  String libroId,
  String sobreId,
) => [
  for (final w in d.semanas)
    if (w.libroId == libroId)
      for (final p in w.partidas)
        if (p.origen == OrigenPartida.prevision && p.origenId == sobreId)
          AportacionDeSemana(
            sobreId: sobreId,
            semana: w.semana,
            asignado: p.asignado,
            cerrada: w.estado == EstadoSemana.cerrada,
          ),
];

/// Evalúa cada sobre abierto a [hoy] (estado, aportación, «vence en X
/// semanas», aviso «no alcanza»). Con el saldo apartado del servidor
/// ([PrevisionDelLibro.apartados]) usa ese; si falta, lo calcula el dominio con
/// las semanas cerradas (la misma suma). Orden: el que vence antes, primero.
List<EvaluacionDeSobre> evaluarPrevision(
  DatosFinanzas d,
  PrevisionDelLibro p,
  String libroId,
  Fecha hoy,
) {
  final lunes = Semana.de(hoy);
  final guardada = d.semanaGuardada(libroId, lunes);
  final r = <EvaluacionDeSobre>[];
  for (final (:gasto, :sobre) in p.previsiones) {
    var aportaciones = aportacionesDeSobre(d, libroId, sobre.id);
    final servidor = p.apartados[sobre.id];
    if (servidor != null) {
      final extra = servidor - sobre.apartadoInicial;
      aportaciones = [
        AportacionDeSemana(
          sobreId: sobre.id,
          semana: lunes.anterior,
          asignado: extra < 0 ? 0 : extra,
          cerrada: true,
        ),
      ];
    }
    int? asignada;
    if (guardada != null) {
      for (final x in guardada.partidas) {
        if (x.origen == OrigenPartida.prevision && x.origenId == sobre.id) {
          asignada = x.asignado;
        }
      }
    }
    r.add(
      evaluarSobre(
        gasto: gasto,
        sobre: sobre,
        hoy: hoy,
        aportaciones: aportaciones,
        calendario: d.calendario,
        asignadoEstaSemana: asignada,
      ),
    );
  }
  r.sort((a, b) {
    final c = a.vencimientoAjustado.compareTo(b.vencimientoAjustado);
    return c != 0 ? c : a.gasto.nombre.compareTo(b.gasto.nombre);
  });
  return List.unmodifiable(r);
}

/// Lo que se ve en el paso 3 de Armar.
class ResumenDePrevision {
  const ResumenDePrevision({
    required this.evaluaciones,
    required this.aportacionSemanal,
    required this.aportacionEnRegimen,
    required this.alAnio,
  });

  static const vacio = ResumenDePrevision(
    evaluaciones: [],
    aportacionSemanal: 0,
    aportacionEnRegimen: 0,
    alAnio: 0,
  );

  final List<EvaluacionDeSobre> evaluaciones;

  /// Lo que se aparta esta semana entre todos los sobres que aún piden.
  final int aportacionSemanal;

  /// Lo que se aparta por semana cuando todos están en su ciclo estable
  /// (`monto al año ÷ 52`).
  final int aportacionEnRegimen;

  /// Lo que suman los pagos de un año de los gastos que se repiten.
  final int alAnio;

  bool get hay => evaluaciones.isNotEmpty;

  bool get hayNoAlcanza => evaluaciones.any(
    (e) => e.estado == EstadoDerivadoDelSobre.noAlcanza,
  );

  bool get hayVencidos => evaluaciones.any(
    (e) => e.estado == EstadoDerivadoDelSobre.vencidoSinPagar,
  );

  /// Algún sobre vence a [semanas] semanas o menos y aún no está cubierto.
  bool hayCercanos({int semanas = 4}) => evaluaciones.any(
    (e) =>
        e.estado != EstadoDerivadoDelSobre.cubierto &&
        e.estado != EstadoDerivadoDelSobre.vencidoSinPagar &&
        e.venceEnSemanas <= semanas,
  );
}

/// Pagos de un año de un gasto que se repite: `12 ÷ ciclo`.
int pagosAlAnio(GastoPrevisible g) =>
    g.cicloMeses == null ? 0 : 12 ~/ g.cicloMeses!;

ResumenDePrevision resumenDePrevision(
  DatosFinanzas d,
  PrevisionDelLibro p,
  String libroId,
  Fecha hoy,
) {
  final ev = evaluarPrevision(d, p, libroId, hoy);
  final pide = ev
      .where(
        (e) =>
            e.estado == EstadoDerivadoDelSobre.apartando ||
            e.estado == EstadoDerivadoDelSobre.noAlcanza,
      )
      .fold(0, (t, e) => t + e.aportacionNecesaria);
  final anual = p.gastos.fold(
    0,
    (t, g) => t + g.montoEstimado * pagosAlAnio(g),
  );
  return ResumenDePrevision(
    evaluaciones: ev,
    aportacionSemanal: pide,
    aportacionEnRegimen: dividirRedondeando(anual, 52),
    alAnio: anual,
  );
}

/// La cascada con lo que se aparta para los pagos grandes.
///
/// El [plan] **ya incluye** la aportación de cada sobre como una partida más
/// (`OrigenPartida.prevision`; ver `armarPlanDelLibro`), así que el
/// presupuesto, el remanente y el techo salen de él tal cual. [aportacion] es
/// solo el desglose para mostrar «de ello, pagos grandes»: no se suma otra vez
/// (antes se sumaba aparte y la cascada contaba dos veces).
class CascadaConPrevision {
  const CascadaConPrevision(this.plan, this.aportacion);

  final PlanSemanal plan;

  /// Lo que el plan aparta esta semana para los pagos grandes (ya está en
  /// [presupuesto]).
  final int aportacion;

  int get presupuesto => plan.presupuesto;
  int get remanente => plan.remanente;

  /// Lo que se pasa del techo (0 si cabe).
  int get exceso {
    final e = presupuesto - plan.techo;
    return e > 0 ? e : 0;
  }

  bool get pasaDelTecho => plan.ingreso > 0 && exceso > 0;
}

/// Lo que las partidas `prevision` de [plan] suman en la semana.
int aportacionDePrevisionEnPlan(PlanDelLibro plan) => plan.plan.partidas
    .where((r) => plan.info(r.origen.id).origen == OrigenPartida.prevision)
    .fold(0, (t, r) => t + r.semanal);

/// [d] con los pagos grandes de [p] si todavía no los trae (el contexto de la
/// app ya los une; esto cubre a quien arma con datos sueltos). Idempotente.
DatosFinanzas conPrevisionDelLibro(DatosFinanzas d, PrevisionDelLibro p) =>
    d.gastosPrevisibles.isEmpty && p.gastos.isNotEmpty
    ? d.copiar(gastosPrevisibles: p.gastos, sobresPrevision: p.sobres)
    : d;

/// Lo que se aparta por semana, de [desde] en adelante: para el mes real (las
/// semanas anteriores a hoy no aportan).
Map<Fecha, int> previsionPorSemana(
  PrevisionDelLibro p,
  DatosFinanzas d,
  String libroId,
  Fecha hoy, {
  int semanas = 60,
}) {
  if (!p.hayAbiertos) return const {};
  final desde = Semana.de(hoy);
  final apartados = <String, int>{
    for (final e in evaluarPrevision(d, p, libroId, hoy))
      e.sobre.id: e.saldoApartado,
  };
  final filas = proyectarAportaciones(
    desde: desde,
    semanas: semanas,
    gastos: p.gastos,
    sobresAbiertos: [for (final x in p.previsiones) x.sobre],
    apartadoPorSobre: apartados,
    calendario: d.calendario,
  );
  return {
    for (final f in filas)
      if (f.total > 0) f.semana.inicio: f.total,
  };
}

// ------------------------------------------------------ convertir reservas

/// Las reservas vigentes del libro que se pueden convertir en sobre, cada una
/// con su propuesta (una por una, con confirmación de la persona).
List<ConversionDeReserva> conversionesPosibles(
  DatosFinanzas d,
  String libroId,
  Fecha hoy,
) => [
  for (final c in d.compromisosDe(libroId))
    // Una reserva ya dada de baja (por ejemplo, recién convertida) no se
    // vuelve a ofrecer: evita convertirla dos veces.
    if (c.tipo == TipoCompromiso.reserva &&
        c.activo &&
        c.hasta == null &&
        (estadoDeCompromiso(c, hoy) == EstadoDeConfiguracion.vigente ||
            estadoDeCompromiso(c, hoy) == EstadoDeConfiguracion.terminaPronto))
      proponerConversion(c, hoy: hoy, calendario: d.calendario),
];

/// Reservas que ya cuentan **doble** con un pago grande activo del libro.
List<Compromiso> reservasDobles(
  DatosFinanzas d,
  PrevisionDelLibro p,
  String libroId,
  Fecha hoy,
) => posiblesDobleConteo([
  for (final c in d.compromisosDe(libroId))
    if (c.tipo == TipoCompromiso.reserva &&
        c.hasta == null &&
        (estadoDeCompromiso(c, hoy) == EstadoDeConfiguracion.vigente ||
            estadoDeCompromiso(c, hoy) == EstadoDeConfiguracion.terminaPronto))
      c,
], p.gastos);

// ------------------------------------------------------------- Imprevistos

/// El sobre de Imprevistos activo del libro, si existe.
Sobre? sobreImprevistos(DatosFinanzas d, String libroId) {
  for (final s in d.sobresDe(libroId)) {
    if (s.esImprevistos && s.activo) return s;
  }
  return null;
}

/// La categoría «Imprevistos» (nivel 1) si ya existe en el hogar.
Categoria? categoriaImprevistos(DatosFinanzas d) =>
    d.arbol.buscar('Imprevistos');

/// Lo que se gastó en Imprevistos cada una de las últimas semanas con foto
/// (de la más antigua a la más reciente), para proponer el promedio real.
List<int> gastoSemanalDeImprevistos(
  DatosFinanzas d,
  String libroId,
  Sobre sobre,
  Fecha hoy,
) {
  final semanas = [
    for (final w in d.semanas)
      if (w.libroId == libroId &&
          w.semana.fin.antesDe(hoy) &&
          w.partidas.any((x) => x.origenId == sobre.id))
        w.semana,
  ]..sort((a, b) => a.inicio.compareTo(b.inicio));
  final r = <int>[];
  for (final s in semanas) {
    final v = vistaSemana(d, libroId, s, hoy: hoy);
    for (final p in v.real.partidas) {
      if (p.partida.id == sobre.id) r.add(p.gastado);
    }
  }
  return r;
}

/// Gastos de la categoría Imprevistos de la semana de [hoy] que son «grandes»
/// (P8): cada uno con lo que propone la evaluación.
List<({Movimiento movimiento, EvaluacionDeImprevisto evaluacion})>
imprevistosGrandesDeLaSemana(
  DatosFinanzas d,
  String libroId,
  Sobre sobre,
  Fecha hoy, {
  required bool hayDeudaConCosto,
  required int saldoDelFondo,
  int multiplo = multiploDeImprevistoGrande,
}) {
  final semana = Semana.de(hoy);
  final vista = d.vista(libroId);
  final r = <({Movimiento movimiento, EvaluacionDeImprevisto evaluacion})>[];
  for (final m in vista.movimientos) {
    if (m.tipo != TipoMovimiento.gasto || !semana.contiene(m.fecha)) continue;
    if (m.cuentaDestinoId != sobre.cuentaGastoId) continue;
    if (vista.estadoDe(m.id) != EstadoMovimiento.confirmado) continue;
    if (d.movimientos.any((x) => x.anulaA == m.id)) continue;
    final e = evaluarImprevisto(
      monto: m.monto,
      partidaDeImprevistos: sobre.montoSemanal,
      hayDeudaConCosto: hayDeudaConCosto,
      saldoDelFondo: saldoDelFondo,
      multiplo: multiplo,
    );
    if (e.propuesta != PropuestaDeImprevisto.ninguna) {
      r.add((movimiento: m, evaluacion: e));
    }
  }
  return r;
}

// --------------------------------------------------------- pagar un sobre

/// Los gastos ya registrados que se pueden vincular como pago de [gasto]:
/// confirmados, sin anular, de su categoría (o hijas) y que no pagan otro
/// sobre. Los más recientes primero, hasta [limite].
List<Movimiento> gastosParaVincular(
  DatosFinanzas d,
  PrevisionDelLibro p,
  GastoPrevisible gasto, {
  int limite = 40,
}) {
  final vista = d.vista(gasto.libroId);
  final usados = {
    for (final s in p.sobres)
      if (s.pagoMovimientoId != null) s.pagoMovimientoId!,
  };
  final familia = gasto.categoriaId == null
      ? null
      : d.arbol.conDescendientes(gasto.categoriaId!);
  final r = [
    for (final m in vista.movimientos)
      if (m.tipo == TipoMovimiento.gasto &&
          m.anulaA == null &&
          !usados.contains(m.id) &&
          vista.estadoDe(m.id) == EstadoMovimiento.confirmado &&
          !d.movimientos.any((x) => x.anulaA == m.id) &&
          (familia == null ||
              (m.categoriaId != null && familia.contains(m.categoriaId))))
        m,
  ]..sort((a, b) => b.fecha.compareTo(a.fecha));
  return r.length > limite ? r.sublist(0, limite) : r;
}

/// Un sobre pagado cuyo gasto se anuló: «Lo que falta» lo avisa (riesgo 6).
List<SobrePrevision> pagosAnulados(
  DatosFinanzas d,
  PrevisionDelLibro p,
) => [
  for (final s in p.sobres)
    if (s.estado == EstadoDelSobre.pagado &&
        s.pagoMovimientoId != null &&
        d.movimientos.any((x) => x.anulaA == s.pagoMovimientoId))
      s,
];

// ------------------------------------------------------ P7: se repitió

/// Gastos que se repitieron en el mismo mes del año siguiente, sin plan que los
/// cubra, para sugerir convertirlos en pago grande (P7).
List<SugerenciaDePrevisible> sugerenciasDePrevisible(
  DatosFinanzas d,
  PrevisionDelLibro p,
  String libroId,
  Fecha hoy,
) {
  final vista = d.vista(libroId);
  final cuentasPlaneadas = <String>{
    for (final c in d.compromisosDe(libroId))
      if (c.activo) c.cuentaGastoId,
    for (final s in d.sobresDe(libroId))
      if (s.activo) s.cuentaGastoId,
    for (final g in p.gastos) g.cuentaGastoId,
  };
  final categoriasPrevisibles = <String>{
    for (final g in p.gastos)
      if (g.categoriaId != null) ...d.arbol.conDescendientes(g.categoriaId!),
  };
  final gastos = <GastoRegistrado>[];
  for (final m in vista.movimientos) {
    if (m.tipo != TipoMovimiento.gasto || m.anulaA != null) continue;
    final cat = m.categoriaId;
    if (cat == null) continue;
    if (vista.estadoDe(m.id) != EstadoMovimiento.confirmado) continue;
    if (d.movimientos.any((x) => x.anulaA == m.id)) continue;
    gastos.add(
      GastoRegistrado(
        movimientoId: m.id,
        fecha: m.fecha,
        categoriaId: cat,
        monto: m.monto,
        programado: cuentasPlaneadas.contains(m.cuentaDestinoId),
      ),
    );
  }
  return sugerirPrevisibles(
    gastos,
    hoy: hoy,
    categoriasConPrevisible: categoriasPrevisibles,
  );
}

// ---------------------------------------------------------------- calendario

/// Las 13 semanas del Calendario del libro.
List<FilaDeCalendario> calendarioDelLibro(
  DatosFinanzas d,
  PrevisionDelLibro p,
  String libroId,
  Fecha hoy,
) => calendarioDeSemanas(
  hoy: hoy,
  ingresos: [
    for (final i in d.ingresosDe(libroId))
      if (i.activo) i,
  ],
  compromisos: compromisosDelCalendario(d, libroId),
  deudas: [
    for (final x in d.deudasDe(libroId))
      if (x.activa) x,
  ],
  previsiones: p.previsiones,
  calendario: d.calendario,
);

/// Los compromisos con calendario (los demás no tienen fecha y no se
/// inventa una).
List<Compromiso> compromisosDelCalendario(DatosFinanzas d, String libroId) => [
  for (final c in d.compromisosDe(libroId))
    if (c.activo) c,
];
