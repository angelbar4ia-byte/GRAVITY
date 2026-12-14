/// Presupuesto del **mes real** y plan de **hoy** (sección 4.5 y 4.6 de
/// `docs/specs/fase-8-finanzas-presupuesto-seccion.md`). Dart puro; centavos;
/// semana en lunes; **sin reloj propio**: todo recibe `hoy`.
///
/// El mes es el **mes calendario**. La semana sigue siendo la unidad del plan
/// (D1); el mes **suma** lo que cae dentro de él:
///
/// - **Ingreso**: ocurrencias seguras y probables con fecha **ajustada** dentro
///   del mes (los inciertos van aparte, como «potencial»).
/// - **Compromisos fijos** y **deuda**: ocurrencias con fecha ajustada dentro
///   del mes. Los que no tienen calendario no tienen fechas: se devengan por
///   días como las reservas y se listan en [PresupuestoDelMes.sinFecha] (no se
///   inventan fechas).
/// - **Reservas, sobres de pagos grandes y variables**: devengado por semana
///   (su aportación, o su equivalente semanal si la semana no está activada),
///   repartido **por días** ([repartirSemanaPorMes]).
///
/// ## Semana que cruza dos meses (decisión del dueño: por días)
///
/// La parte del mes anterior es `redondear(monto × días ÷ 7)` y el mes
/// siguiente recibe **el resto**: las dos partes suman **exactamente** el monto
/// de la semana (nunca se pierde ni se inventa un centavo). La Semana en sí no
/// se parte.
library;

import 'calendario.dart';
import 'configuracion.dart';
import 'dinero.dart';
import 'fecha.dart';
import 'grupos_compromiso.dart';
import 'prevision.dart';
import 'presupuesto.dart';
import 'semana.dart';

/// Nombres de los meses en español, de enero (índice 0) a diciembre.
const List<String> nombresDeMes = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

/// Nombre en español del [mes] (1 a 12).
String nombreDelMes(int mes) {
  if (mes < 1 || mes > 12) {
    throw ArgumentError.value(mes, 'mes', 'debe ir de 1 a 12');
  }
  return nombresDeMes[mes - 1];
}

// --------------------------------------------------------------- cruce de mes

/// Los días de una semana que caen en un mes.
class DiasEnMes {
  final int anio;
  final int mes;
  final int dias;

  const DiasEnMes(this.anio, this.mes, this.dias);
}

/// Los días que una [semana] pasa en cada mes: uno solo si cae completa en un
/// mes, o dos si lo cruza, en orden cronológico.
List<DiasEnMes> diasPorMes(Semana semana) {
  final lista = <DiasEnMes>[];
  for (final d in semana.dias) {
    if (lista.isNotEmpty &&
        lista.last.anio == d.anio &&
        lista.last.mes == d.mes) {
      final u = lista.removeLast();
      lista.add(DiasEnMes(u.anio, u.mes, u.dias + 1));
    } else {
      lista.add(DiasEnMes(d.anio, d.mes, 1));
    }
  }
  return lista;
}

/// Parte de una semana que cae en un mes, con su monto.
class ParteDeSemana {
  final int anio;
  final int mes;
  final int dias;
  final int monto;

  const ParteDeSemana(this.anio, this.mes, this.dias, this.monto);
}

/// Reparte [monto] (el de una semana) entre los meses que toca: el mes
/// anterior recibe `redondear(monto × días ÷ 7)` y el siguiente **el resto**,
/// así las partes suman exactamente [monto]. Una semana dentro de un solo mes
/// no se parte.
List<ParteDeSemana> repartirSemanaPorMes(Semana semana, int monto) {
  final dias = diasPorMes(semana);
  if (dias.length == 1) {
    final d = dias.single;
    return [ParteDeSemana(d.anio, d.mes, d.dias, monto)];
  }
  final primera = dividirRedondeando(monto * dias[0].dias, 7);
  return [
    ParteDeSemana(dias[0].anio, dias[0].mes, dias[0].dias, primera),
    ParteDeSemana(dias[1].anio, dias[1].mes, dias[1].dias, monto - primera),
  ];
}

/// Lo que de [monto] (el de una semana) cae en [mes] de [anio]; cero si la
/// semana no toca ese mes.
int montoDeSemanaEnMes(Semana semana, int monto, int anio, int mes) {
  for (final p in repartirSemanaPorMes(semana, monto)) {
    if (p.anio == anio && p.mes == mes) return p.monto;
  }
  return 0;
}

/// Una semana que cruza de un mes a otro, con su nota en español.
class CruceDeMes {
  final Semana semana;
  final DiasEnMes primero;
  final DiasEnMes segundo;

  const CruceDeMes(this.semana, this.primero, this.segundo);

  /// «Esta semana cruza de mes: 6 días en octubre, 1 en noviembre».
  String get nota =>
      'Esta semana cruza de mes: ${_dias(primero)} en '
      '${nombreDelMes(primero.mes)}, ${_dias(segundo)} en '
      '${nombreDelMes(segundo.mes)}';

  static String _dias(DiasEnMes d) =>
      '${d.dias} ${d.dias == 1 ? 'día' : 'días'}';
}

/// El cruce de [semana], o nulo si cae completa en un mes.
CruceDeMes? cruceDeMes(Semana semana) {
  final d = diasPorMes(semana);
  return d.length == 2 ? CruceDeMes(semana, d[0], d[1]) : null;
}

/// Las semanas (de lunes a domingo) que tocan el mes, de la que contiene el
/// día 1 a la que contiene el último día. Un mes de 28 días puede tocar 4 o 5
/// semanas; uno de 31, hasta 6.
List<Semana> semanasQueTocanElMes(int anio, int mes) {
  final primero = Fecha(anio, mes, 1);
  final ultimo = primero.ultimoDiaDelMes;
  final semanas = <Semana>[];
  for (
    var s = Semana.de(primero);
    !s.inicio.despuesDe(ultimo);
    s = s.siguiente
  ) {
    semanas.add(s);
  }
  return semanas;
}

// ---------------------------------------------------------- presupuesto del mes

/// El presupuesto de un mes calendario (4.5).
class PresupuestoDelMes {
  final int anio;
  final int mes;
  final int diasDelMes;

  /// Día del mes de «hoy» (para la barra «día X de Y»); nulo si [hoy] no está
  /// en este mes.
  final int? diaDeHoy;

  /// Ingreso del mes: ocurrencias seguras y probables con fecha ajustada
  /// dentro del mes.
  final int ingreso;

  /// Ingreso incierto del mes, aparte («potencial»).
  final int ingresoPotencial;

  /// Compromisos fijos: ocurrencias con fecha ajustada en el mes.
  final int compromisosFijos;

  /// Reservas y sobres de pagos grandes: devengado por días. El pago del
  /// vencimiento no se cuenta aquí (ya salió del sobre).
  final int reservasYPrevision;

  /// Variables (sobres semanales): devengado por días.
  final int variables;

  /// Deuda: abonos con fecha ajustada en el mes.
  final int deuda;

  /// Compromisos y deudas sin calendario, devengados por días en el mes.
  final List<String> sinFecha;

  /// Totales del mes por grupo de compromiso.
  final List<TotalDeGrupo> porGrupo;

  /// Semanas del mes que cruzan a otro mes (para la nota en pantalla).
  final List<CruceDeMes> cruces;

  /// «Promedio mensual (referencia)» = el plan semanal × 52 ÷ 12; nulo si no
  /// se pasó un plan de referencia. **No** es lo mismo que el mes real.
  final ResumenPeriodo? promedio;

  const PresupuestoDelMes({
    required this.anio,
    required this.mes,
    required this.diasDelMes,
    required this.diaDeHoy,
    required this.ingreso,
    required this.ingresoPotencial,
    required this.compromisosFijos,
    required this.reservasYPrevision,
    required this.variables,
    required this.deuda,
    required this.sinFecha,
    required this.porGrupo,
    required this.cruces,
    required this.promedio,
  });

  /// PRESUPUESTO del mes (egreso tipo 1).
  int get presupuesto => compromisosFijos + reservasYPrevision + variables;

  /// REMANENTE del mes = ingreso − presupuesto − deuda.
  int get remanente => ingreso - presupuesto - deuda;

  /// Porcentaje del remanente sobre el ingreso **del mes**, en puntos base.
  /// Nulo sin ingreso en el mes («sin ingreso en este mes»).
  int? get tasaRemanentePuntosBase =>
      ingreso <= 0 ? null : proporcionEnPuntosBase(remanente, ingreso);

  bool get sinIngreso => ingreso <= 0;
}

/// Calcula el presupuesto de [mes] de [anio].
///
/// - [previsionPorSemana]: lo que los sobres de pagos grandes piden (o tienen
///   asignado) por semana, con el lunes como llave
///   (`proyectarAportaciones`).
/// - [asignadoPorSemana]: la foto de las semanas **activadas** (lunes → id de
///   partida → asignado). Las semanas sin foto usan el equivalente semanal del
///   plan que se armaría hoy.
/// - [planDeReferencia]: el plan semanal con que se calcula el «promedio
///   mensual».
PresupuestoDelMes presupuestoDelMes({
  required int anio,
  required int mes,
  required Fecha hoy,
  required List<Ingreso> ingresos,
  required List<Compromiso> compromisos,
  required List<Sobre> sobres,
  required List<Deuda> deudas,
  Map<Fecha, int> previsionPorSemana = const {},
  Map<Fecha, Map<String, int>> asignadoPorSemana = const {},
  CalendarioDiasInhabiles? calendario,
  ParametrosPlan parametros = const ParametrosPlan(),
  PlanSemanal? planDeReferencia,
}) {
  final inhabiles = calendario ?? CalendarioFijo.vacio;
  final primero = Fecha(anio, mes, 1);
  final ultimo = primero.ultimoDiaDelMes;
  final semanas = semanasQueTocanElMes(anio, mes);

  // Ocurrencias: ingreso y deuda y compromisos fijos con calendario.
  var ingreso = 0;
  var potencial = 0;
  for (final i in ingresos) {
    final total = i
        .pagosEntre(primero, ultimo, inhabiles)
        .fold<int>(0, (t, p) => t + p.$2);
    if (i.certeza == Certeza.incierta) {
      potencial += total;
    } else {
      ingreso += total;
    }
  }
  final sinFecha = <String>[];
  var fijos = 0;
  var deuda = 0;
  for (final c in compromisos.where(
    (c) => c.activo && c.tipo == TipoCompromiso.fija,
  )) {
    if (c.calendario == null) {
      sinFecha.add(c.id);
    } else {
      fijos += c.pagosEntre(primero, ultimo, inhabiles).length * c.monto;
    }
  }
  for (final d in deudas.where((d) => d.activa)) {
    if (d.calendario == null) {
      sinFecha.add(d.id);
    } else {
      deuda += d.pagosEntre(primero, ultimo, inhabiles).length * d.abono;
    }
  }

  // Devengado por semana, repartido por días.
  var reservas = 0;
  var variables = 0;
  for (final semana in semanas) {
    final lunes = semana.inicio;
    final foto = asignadoPorSemana[lunes] ?? const <String, int>{};
    final previsto = previsionPorSemana[lunes] ?? 0;
    final deLaSemana = [
      for (final c in compromisos)
        if (c.activo && c.vigenteEn(semana)) c,
    ];
    final sobresActivos = sobres.where((s) => s.activo).toList();
    final partidas = [
      for (final c in deLaSemana) c.partida,
      for (final s in sobresActivos) s.partida,
    ];
    final plan = armarPlanSemanal(
      semana: semana,
      ingresos: [for (final i in ingresos) ?i.planEn(semana)],
      partidas: partidas,
      deudas: [
        for (final d in deudas)
          if (d.activa) d.plan(),
      ],
      parametros: parametros,
    );
    int asignado(String id) => foto[id] ?? plan.asignadoA(id);
    for (final c in deLaSemana) {
      final devenga =
          c.tipo == TipoCompromiso.reserva ||
          (c.tipo == TipoCompromiso.fija && c.calendario == null);
      if (!devenga) continue;
      final parte = montoDeSemanaEnMes(semana, asignado(c.id), anio, mes);
      if (c.tipo == TipoCompromiso.reserva) {
        reservas += parte;
      } else {
        fijos += parte;
      }
    }
    for (final s in sobresActivos) {
      variables += montoDeSemanaEnMes(semana, asignado(s.id), anio, mes);
    }
    reservas += montoDeSemanaEnMes(semana, previsto, anio, mes);
    for (final d in deudas.where((d) => d.activa && d.calendario == null)) {
      deuda += montoDeSemanaEnMes(semana, plan.abonoPlaneadoA(d.id), anio, mes);
    }
  }

  return PresupuestoDelMes(
    anio: anio,
    mes: mes,
    diasDelMes: ultimo.dia,
    diaDeHoy: hoy.anio == anio && hoy.mes == mes ? hoy.dia : null,
    ingreso: ingreso,
    ingresoPotencial: potencial,
    compromisosFijos: fijos,
    reservasYPrevision: reservas,
    variables: variables,
    deuda: deuda,
    sinFecha: List.unmodifiable(sinFecha),
    porGrupo: totalesPorGrupo(
      compromisos,
      mes: (anio: anio, mes: mes),
      inhabiles: inhabiles,
    ),
    cruces: List.unmodifiable([for (final s in semanas) ?cruceDeMes(s)]),
    promedio: planDeReferencia?.enPeriodo(TipoPeriodo.mes),
  );
}

// -------------------------------------------------------------------- hoy

/// Cuántos días quedan de la semana **contando hoy** (lunes 7 … domingo 1).
int diasQueQuedanDeLaSemana(Fecha hoy) => 8 - hoy.diaSemana;

/// Ritmo sugerido de un sobre variable: `restante ÷ días que quedan de la
/// semana contando hoy`, **redondeado hacia abajo** al centavo. Es una guía,
/// **no un límite**: el diseño no asigna presupuesto por día. Con el restante
/// en cero o negativo es 0.
///
/// Ejemplo (5.6 bis, punto 10): Alimentación $620 de $1,500 → restante $880;
/// un jueves quedan 4 días → **$220.00**.
int ritmoSugeridoDelDia(int restante, Fecha hoy) {
  if (restante <= 0) return 0;
  return restante ~/ diasQueQuedanDeLaSemana(hoy);
}

/// Qué cae hoy.
enum TipoEventoDelDia { ingreso, compromiso, abono, vencimientoDeSobre }

/// Algo que cae hoy: un pago de ingreso, un compromiso, un abono o el
/// vencimiento de un sobre de pagos grandes.
class EventoDelDia {
  final TipoEventoDelDia tipo;
  final String origenId;
  final String nombre;
  final int monto;

  /// Fecha programada y fecha ajustada (la regla de fin de semana o festivo
  /// pudo moverla).
  final Fecha programada;
  final Fecha ajustada;

  const EventoDelDia({
    required this.tipo,
    required this.origenId,
    required this.nombre,
    required this.monto,
    required this.programada,
    required this.ajustada,
  });

  bool get seMovio => programada != ajustada;
}

/// El ritmo sugerido de un sobre variable hoy.
class RitmoDeSobre {
  final String sobreId;
  final String nombre;
  final int restante;
  final int diasQueQuedan;

  /// `restante ÷ días que quedan`, hacia abajo; 0 con restante ≤ 0.
  final int ritmo;

  const RitmoDeSobre({
    required this.sobreId,
    required this.nombre,
    required this.restante,
    required this.diasQueQuedan,
    required this.ritmo,
  });
}

/// Lo que un sobre variable tiene disponible y ha gastado en la semana
/// (asignado más arrastre, y gastado).
class AvanceDeSobre {
  final String sobreId;
  final String nombre;
  final int disponible;
  final int gastado;

  const AvanceDeSobre({
    required this.sobreId,
    required this.nombre,
    required this.disponible,
    required this.gastado,
  });
}

/// Un sobre de pagos grandes con su gasto, para ver si vence hoy.
typedef PrevisionDeHoy = ({GastoPrevisible gasto, SobrePrevision sobre});

/// El plan de **hoy**: día, semana y mes (4.6).
class PlanDeHoy {
  final Fecha hoy;
  final Semana semana;

  /// Lo que cae hoy, ordenado por tipo y nombre.
  final List<EventoDelDia> eventos;

  /// Ritmo sugerido por sobre variable.
  final List<RitmoDeSobre> ritmos;

  /// Si la semana de hoy cruza de mes: la nota «6 días en octubre, 1 en
  /// noviembre».
  final CruceDeMes? cruce;

  /// «día X de Y» del mes de hoy.
  final int diaDelMes;
  final int diasDelMes;

  const PlanDeHoy({
    required this.hoy,
    required this.semana,
    required this.eventos,
    required this.ritmos,
    required this.cruce,
    required this.diaDelMes,
    required this.diasDelMes,
  });

  /// Hoy es domingo: el último día de la semana.
  bool get esUltimoDiaDeLaSemana => hoy.diaSemana == DateTime.sunday;
}

/// Arma el plan de [hoy]. El reloj es **solo** el [hoy] que se pasa: la semana
/// de hoy es la del lunes anterior o igual a hoy y, a la medianoche, todo
/// cambia con la fecha.
PlanDeHoy planDeHoy({
  required Fecha hoy,
  List<Ingreso> ingresos = const [],
  List<Compromiso> compromisos = const [],
  List<Deuda> deudas = const [],
  List<PrevisionDeHoy> previsiones = const [],
  List<AvanceDeSobre> avances = const [],
  CalendarioDiasInhabiles? calendario,
}) {
  final inhabiles = calendario ?? CalendarioFijo.vacio;
  final semana = Semana.de(hoy);
  final eventos = <EventoDelDia>[];
  for (final i in ingresos) {
    if (i.certeza == Certeza.incierta) continue;
    for (final (p, monto) in i.pagosEntre(hoy, hoy, inhabiles)) {
      eventos.add(
        EventoDelDia(
          tipo: TipoEventoDelDia.ingreso,
          origenId: i.id,
          nombre: i.nombre,
          monto: monto,
          programada: p.programada,
          ajustada: p.ajustada,
        ),
      );
    }
  }
  for (final c in compromisos) {
    for (final p in c.pagosEntre(hoy, hoy, inhabiles)) {
      eventos.add(
        EventoDelDia(
          tipo: TipoEventoDelDia.compromiso,
          origenId: c.id,
          nombre: c.nombre,
          monto: c.monto,
          programada: p.programada,
          ajustada: p.ajustada,
        ),
      );
    }
  }
  for (final d in deudas) {
    for (final p in d.pagosEntre(hoy, hoy, inhabiles)) {
      eventos.add(
        EventoDelDia(
          tipo: TipoEventoDelDia.abono,
          origenId: d.id,
          nombre: d.nombre,
          monto: d.abono,
          programada: p.programada,
          ajustada: p.ajustada,
        ),
      );
    }
  }
  for (final p in previsiones) {
    if (!p.sobre.abierto || !p.gasto.activo) continue;
    final ajustada = vencimientoAjustado(p.gasto, p.sobre, inhabiles);
    if (ajustada != hoy) continue;
    eventos.add(
      EventoDelDia(
        tipo: TipoEventoDelDia.vencimientoDeSobre,
        origenId: p.sobre.id,
        nombre: p.gasto.nombre,
        monto: p.sobre.objetivo,
        programada: p.sobre.vencimiento,
        ajustada: ajustada,
      ),
    );
  }
  eventos.sort((a, b) {
    final t = a.tipo.index.compareTo(b.tipo.index);
    return t != 0 ? t : a.nombre.compareTo(b.nombre);
  });
  final quedan = diasQueQuedanDeLaSemana(hoy);
  return PlanDeHoy(
    hoy: hoy,
    semana: semana,
    eventos: List.unmodifiable(eventos),
    ritmos: List.unmodifiable([
      for (final a in avances)
        RitmoDeSobre(
          sobreId: a.sobreId,
          nombre: a.nombre,
          restante: a.disponible - a.gastado,
          diasQueQuedan: quedan,
          ritmo: ritmoSugeridoDelDia(a.disponible - a.gastado, hoy),
        ),
    ]),
    cruce: cruceDeMes(semana),
    diaDelMes: hoy.dia,
    diasDelMes: Fecha.diasDelMes(hoy.anio, hoy.mes),
  );
}
