/// Grupos de compromisos (sección «Presupuesto», 3.1 y 4.1 de
/// `docs/specs/fase-8-finanzas-presupuesto-seccion.md`). Dart puro; dinero en
/// centavos.
///
/// Son **cinco** grupos por decisión del dueño (12/dic/2026): vivienda,
/// servicios, suscripciones, seguros y otro ([GrupoCompromiso]). Los
/// compromisos que ya existían quedan en «otro»; el dominio **no adivina** el
/// grupo.
///
/// La agrupación **no cambia ningún total**: la suma de los grupos es igual al
/// total de compromisos del plan (prueba).
///
/// ## Las tres cifras de cada grupo
///
/// - **Cada semana**: Σ de los equivalentes semanales de sus compromisos. Si se
///   pasa [semanalPorId] (lo que el plan ya repartió con la regla R2), se usa
///   tal cual, así el grupo cuadra con la cascada; si no, se reparte con el
///   mayor resto entre los compromisos recibidos.
/// - **Al mes (promedio)**: Σ del equivalente mensual de **cada compromiso**
///   (`monto × pagos al año ÷ 12`, redondeado por compromiso, regla R1), del
///   monto original y no de «semanal × 52 ÷ 12».
/// - **En el mes**: lo que cae de verdad en el mes calendario (ocurrencias con
///   su día y su regla de fin de semana). Un bimestral da $0.00 un mes y el
///   doble el otro. Los compromisos sin calendario no tienen fechas: no suman
///   aquí y se listan en [TotalDeGrupo.sinFecha] (no se inventan fechas).
library;

import 'calendario.dart';
import 'configuracion.dart';
import 'fecha.dart';
import 'frecuencia.dart';
import 'semana.dart';

/// Equivalente mensual de un compromiso: `monto × pagos al año ÷ 12`
/// redondeado una sola vez (R1).
///
/// Ejemplo: $199.00 mensual → $199.00; $900.00 bimestral → $450.00.
int equivalenteMensual(Compromiso c) =>
    c.partida.equivalente.enPeriodo(TipoPeriodo.mes);

/// Lo que cae en el mes calendario de [anio] y [mes] de un compromiso: monto
/// por cada pago con fecha ajustada dentro del mes. Nulo si el compromiso no
/// tiene calendario (no se sabe cuándo cae).
int? montoQueCaeEnElMes(
  Compromiso c,
  int anio,
  int mes,
  CalendarioDiasInhabiles inhabiles,
) {
  if (c.calendario == null) return null;
  final primero = Fecha(anio, mes, 1);
  final pagos = c.pagosEntre(primero, primero.ultimoDiaDelMes, inhabiles);
  return pagos.length * c.monto;
}

/// Totales de un grupo de compromisos.
class TotalDeGrupo {
  final GrupoCompromiso grupo;
  final List<Compromiso> compromisos;

  /// Cada semana (equivalentes semanales ya repartidos).
  final int semanal;

  /// Al mes, promedio: Σ del equivalente mensual de cada compromiso.
  final int mensualPromedio;

  /// Lo que cae en el mes pedido; nulo si no se pidió un mes.
  final int? enElMes;

  /// Compromisos sin calendario: no se sabe cuándo caen, no suman en
  /// [enElMes].
  final List<Compromiso> sinFecha;

  const TotalDeGrupo({
    required this.grupo,
    required this.compromisos,
    required this.semanal,
    required this.mensualPromedio,
    required this.enElMes,
    required this.sinFecha,
  });

  @override
  String toString() =>
      'TotalDeGrupo(${grupo.clave}, semanal: $semanal, mes: $mensualPromedio)';
}

/// Totales por grupo, en el orden de [GrupoCompromiso] (vivienda, servicios,
/// suscripciones, seguros, otro). Un grupo sin compromisos **no se dibuja**
/// (no aparece en la lista).
///
/// Solo cuentan los compromisos activos. [semanalPorId] es el monto semanal
/// que el plan ya asignó a cada compromiso; sin él se reparte aquí con el
/// mayor resto (R2). Con [mes] se calcula también [TotalDeGrupo.enElMes].
List<TotalDeGrupo> totalesPorGrupo(
  Iterable<Compromiso> compromisos, {
  Map<String, int>? semanalPorId,
  ({int anio, int mes})? mes,
  CalendarioDiasInhabiles? inhabiles,
}) {
  final calendario = inhabiles ?? CalendarioFijo.vacio;
  final activos = compromisos.where((c) => c.activo).toList();
  final repartido = semanalesQueSuman([
    for (final c in activos) c.partida.equivalente,
  ]);
  final semanales =
      semanalPorId ??
      {for (var i = 0; i < activos.length; i++) activos[i].id: repartido[i]};
  final totales = <TotalDeGrupo>[];
  for (final g in GrupoCompromiso.values) {
    final delGrupo = activos.where((c) => c.grupo == g).toList();
    if (delGrupo.isEmpty) continue;
    var enElMes = mes == null ? null : 0;
    final sinFecha = <Compromiso>[];
    if (mes != null) {
      for (final c in delGrupo) {
        final cae = montoQueCaeEnElMes(c, mes.anio, mes.mes, calendario);
        if (cae == null) {
          sinFecha.add(c);
        } else {
          enElMes = enElMes! + cae;
        }
      }
    }
    totales.add(
      TotalDeGrupo(
        grupo: g,
        compromisos: List.unmodifiable(delGrupo),
        semanal: delGrupo.fold(0, (t, c) => t + (semanales[c.id] ?? 0)),
        mensualPromedio: delGrupo.fold(0, (t, c) => t + equivalenteMensual(c)),
        enElMes: enElMes,
        sinFecha: List.unmodifiable(sinFecha),
      ),
    );
  }
  return List.unmodifiable(totales);
}

/// Cuántos compromisos activos siguen en [GrupoCompromiso.otro]: el aviso en
/// pantalla «Revisa N compromisos en Otro».
int compromisosEnOtro(Iterable<Compromiso> compromisos) => compromisos
    .where((c) => c.activo && c.grupo == GrupoCompromiso.otro)
    .length;
