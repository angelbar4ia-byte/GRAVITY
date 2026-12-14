/// Calendario de 13 semanas (sección 4.7 de
/// `docs/specs/fase-8-finanzas-presupuesto-seccion.md`). Dart puro; centavos;
/// semana en lunes; `hoy` inyectado.
///
/// Una fila por semana, desde la de hoy: **entra** (ingresos seguros y
/// probables), **sale** (compromisos con calendario, abonos y **pagos de los
/// sobres de pagos grandes** en su semana) y **neto**. Las fechas salen de las
/// **definiciones** (calendario de pago de cada ingreso, compromiso, deuda y
/// vencimiento del sobre); el total por semana reutiliza [flujoPorSemana].
/// Lo que no tiene calendario no tiene fecha y no se inventa una.
library;

import 'calendario.dart';
import 'configuracion.dart';
import 'fecha.dart';
import 'flujo.dart';
import 'prevision.dart';
import 'presupuesto.dart';
import 'presupuesto_mes.dart';
import 'semana.dart';

/// Cuántas semanas muestra el calendario.
const int semanasDelCalendario = 13;

/// Qué es un renglón del calendario (se muestra con texto e icono, no solo con
/// color).
enum TipoDeRenglon { ingreso, compromiso, reserva, abono, vencimientoDeSobre }

/// Un renglón con fecha de una semana del calendario.
class RenglonDeCalendario {
  final TipoDeRenglon tipo;
  final String origenId;
  final String nombre;

  /// Positivo; si [entra] es falso, es lo que sale.
  final int monto;

  /// Fecha ajustada (la que cuenta) y programada (la nominal).
  final Fecha fecha;
  final Fecha programada;

  /// «Vence en X semanas» (solo en [TipoDeRenglon.vencimientoDeSobre]); el
  /// mismo número que [semanasRestantes] menos la semana de hoy.
  final int? venceEnSemanas;

  const RenglonDeCalendario({
    required this.tipo,
    required this.origenId,
    required this.nombre,
    required this.monto,
    required this.fecha,
    required this.programada,
    this.venceEnSemanas,
  });

  bool get entra => tipo == TipoDeRenglon.ingreso;

  /// El pago se movió por la regla de fin de semana o festivo: «del sáb 31/oct
  /// al lun 2/nov».
  bool get seMovio => programada != fecha;
}

/// Una semana del calendario.
class FilaDeCalendario {
  final Semana semana;

  /// Es la semana de hoy (se resalta).
  final bool esLaDeHoy;
  final int entra;
  final int sale;

  /// Saldo proyectado al cierre de la semana, si se pasó [saldoInicial].
  final int? saldoProyectado;
  final List<RenglonDeCalendario> renglones;

  /// Nota si la semana cruza de mes.
  final CruceDeMes? cruce;

  const FilaDeCalendario({
    required this.semana,
    required this.esLaDeHoy,
    required this.entra,
    required this.sale,
    required this.saldoProyectado,
    required this.renglones,
    required this.cruce,
  });

  int get neto => entra - sale;
}

/// Arma las [semanas] filas del calendario desde la semana de [hoy].
///
/// - Ingresos inciertos no entran (son «potencial»).
/// - Los compromisos y las deudas **sin calendario** no aparecen: no se sabe
///   cuándo caen.
/// - [saldoInicial] (el saldo al empezar la semana de hoy) agrega el saldo
///   proyectado al cierre de cada semana (acumulado de netos; el peor caso por
///   día es de `proyectarFlujo`).
List<FilaDeCalendario> calendarioDeSemanas({
  required Fecha hoy,
  int semanas = semanasDelCalendario,
  List<Ingreso> ingresos = const [],
  List<Compromiso> compromisos = const [],
  List<Deuda> deudas = const [],
  List<PrevisionDeHoy> previsiones = const [],
  CalendarioDiasInhabiles? calendario,
  int? saldoInicial,
}) {
  if (semanas < 1 || semanas > 104) {
    throw ArgumentError.value(semanas, 'semanas', 'debe ir de 1 a 104');
  }
  final inhabiles = calendario ?? CalendarioFijo.vacio;
  final primera = Semana.de(hoy);
  final desde = primera.inicio;
  final hasta = primera.mas(semanas - 1).fin;

  final renglones = <RenglonDeCalendario>[];
  for (final i in ingresos) {
    if (i.certeza == Certeza.incierta) continue;
    for (final (p, monto) in i.pagosEntre(desde, hasta, inhabiles)) {
      renglones.add(
        RenglonDeCalendario(
          tipo: TipoDeRenglon.ingreso,
          origenId: i.id,
          nombre: i.nombre,
          monto: monto,
          fecha: p.ajustada,
          programada: p.programada,
        ),
      );
    }
  }
  for (final c in compromisos) {
    for (final p in c.pagosEntre(desde, hasta, inhabiles)) {
      renglones.add(
        RenglonDeCalendario(
          tipo: c.tipo == TipoCompromiso.reserva
              ? TipoDeRenglon.reserva
              : TipoDeRenglon.compromiso,
          origenId: c.id,
          nombre: c.nombre,
          monto: c.monto,
          fecha: p.ajustada,
          programada: p.programada,
        ),
      );
    }
  }
  for (final d in deudas) {
    for (final p in d.pagosEntre(desde, hasta, inhabiles)) {
      renglones.add(
        RenglonDeCalendario(
          tipo: TipoDeRenglon.abono,
          origenId: d.id,
          nombre: d.nombre,
          monto: d.abono,
          fecha: p.ajustada,
          programada: p.programada,
        ),
      );
    }
  }
  for (final p in previsiones) {
    if (!p.sobre.abierto || !p.gasto.activo) continue;
    final ajustada = vencimientoAjustado(p.gasto, p.sobre, inhabiles);
    if (ajustada.antesDe(desde) || ajustada.despuesDe(hasta)) continue;
    renglones.add(
      RenglonDeCalendario(
        tipo: TipoDeRenglon.vencimientoDeSobre,
        origenId: p.sobre.id,
        nombre: p.gasto.nombre,
        monto: p.sobre.objetivo,
        fecha: ajustada,
        programada: p.sobre.vencimiento,
        venceEnSemanas: semanasRestantes(hoy, ajustada) - 1,
      ),
    );
  }
  renglones.removeWhere((r) => r.monto == 0);
  renglones.sort((a, b) {
    final f = a.fecha.compareTo(b.fecha);
    if (f != 0) return f;
    final t = a.tipo.index.compareTo(b.tipo.index);
    return t != 0 ? t : a.nombre.compareTo(b.nombre);
  });

  final flujo = flujoPorSemana(
    [
      for (final r in renglones)
        EventoFlujo(r.fecha, r.entra ? r.monto : -r.monto, r.nombre),
    ],
    desde: desde,
    hasta: hasta,
  );

  var saldo = saldoInicial;
  final filas = <FilaDeCalendario>[];
  for (var k = 0; k < semanas; k++) {
    final semana = primera.mas(k);
    final f = flujo[k];
    if (saldo != null) saldo += f.neto;
    filas.add(
      FilaDeCalendario(
        semana: semana,
        esLaDeHoy: k == 0,
        entra: f.entradas,
        sale: f.salidas,
        saldoProyectado: saldo,
        renglones: List.unmodifiable(
          renglones.where((r) => semana.contiene(r.fecha)),
        ),
        cruce: cruceDeMes(semana),
      ),
    );
  }
  return List.unmodifiable(filas);
}
