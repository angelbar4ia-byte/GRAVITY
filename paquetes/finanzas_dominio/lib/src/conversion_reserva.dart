/// Conversión de una reserva existente en un sobre de pagos grandes
/// (decisión del dueño, 12/dic/2026: **una por una, con confirmación**).
///
/// El dominio **solo propone**: [proponerConversion] arma la propuesta y dice
/// qué datos faltan; no crea ni da de baja nada. Quien ejecuta (el cliente)
/// crea el gasto previsible y luego da de baja la reserva con
/// [reservaAlConvertir], con compensación si algo falla.
///
/// Mientras coexistan la reserva y su sobre el plan **cuenta doble**: la
/// pantalla avisa ([posiblesDobleConteo]).
library;

import 'calendario.dart';
import 'configuracion.dart';
import 'edicion_presupuesto.dart';
import 'fecha.dart';
import 'frecuencia.dart';
import 'prevision.dart';

/// Datos que la reserva no trae y que la persona debe confirmar.
enum DatoFaltante { monto, ciclo, vencimiento }

/// La propuesta de convertir [reserva] en un gasto previsible.
class ConversionDeReserva {
  final Compromiso reserva;

  /// Lo que la reserva aparta hoy por semana (lo que dejaría de apartar).
  final int aportacionSemanalActual;

  /// Lo que la reserva aparta al año (exacto): una **pista**, no un dato
  /// (no se sabe si el pago es anual).
  final int apartadoAnual;

  /// Monto de cada pago, si la reserva lo dice (frecuencia bimestral,
  /// trimestral, semestral o anual); nulo si no se sabe.
  final int? montoEstimado;

  /// Ciclo en meses (2, 3, 6 o 12), si la frecuencia de la reserva lo dice.
  final int? cicloMeses;

  /// Próximo vencimiento nominal, si la reserva tiene calendario «cada N
  /// meses».
  final Fecha? primerVencimiento;

  /// Lo que la persona tiene que completar.
  final List<DatoFaltante> faltan;

  const ConversionDeReserva({
    required this.reserva,
    required this.aportacionSemanalActual,
    required this.apartadoAnual,
    required this.montoEstimado,
    required this.cicloMeses,
    required this.primerVencimiento,
    required this.faltan,
  });

  /// Todo está dicho: solo falta que la persona confirme.
  bool get listaParaConfirmar => faltan.isEmpty;

  /// El gasto previsible propuesto. Con datos faltantes hay que pasar lo que
  /// la persona completó ([monto], [ciclo], [vencimiento]); nunca se inventan.
  GastoPrevisible gastoPropuesto(
    String id, {
    int? monto,
    int? ciclo,
    Fecha? vencimiento,
    ReglaDiaInhabil regla = ReglaDiaInhabil.siguienteDiaHabil,
  }) {
    final m = monto ?? montoEstimado;
    final v = vencimiento ?? primerVencimiento;
    if (m == null || v == null) {
      throw StateError('Faltan el monto o el vencimiento: la persona los dice');
    }
    final g = GastoPrevisible(
      id: id,
      libroId: reserva.libroId,
      nombre: reserva.nombre,
      cuentaGastoId: reserva.cuentaGastoId,
      categoriaId: reserva.categoriaId,
      montoEstimado: m,
      cicloMeses: ciclo ?? cicloMeses,
      primerVencimiento: v,
      regla: regla,
      prioridad: reserva.prioridad,
      protegida: reserva.protegida,
    )..validar();
    return g;
  }

  /// La reserva dada de baja desde [ultimoDia] (ver [ultimoDiaDeBaja]): se
  /// cierra su vigencia, no se borra.
  Compromiso reservaAlConvertir(Fecha ultimoDia) =>
      compromisoDadoDeBaja(reserva, ultimoDia);
}

/// Meses de ciclo de una frecuencia que cabe en un previsible, o nulo.
int? cicloDeFrecuencia(Frecuencia f) => switch (f) {
  Frecuencia.bimestral => 2,
  Frecuencia.trimestral => 3,
  Frecuencia.semestral => 6,
  Frecuencia.anual => 12,
  _ => null,
};

/// Propone convertir la [reserva] en un sobre de pagos grandes. Lanza
/// [ArgumentError] si el compromiso no es de tipo reserva.
///
/// Si la frecuencia es bimestral, trimestral, semestral o anual, el monto y
/// el ciclo salen de la reserva; si además tiene calendario «cada N meses», el
/// próximo vencimiento sale de él. Todo lo demás queda en [faltan] y lo dice
/// la persona.
ConversionDeReserva proponerConversion(
  Compromiso reserva, {
  required Fecha hoy,
  CalendarioDiasInhabiles? calendario,
}) {
  if (reserva.tipo != TipoCompromiso.reserva) {
    throw ArgumentError('Solo una reserva se convierte en sobre');
  }
  final ciclo = cicloDeFrecuencia(reserva.frecuencia);
  final monto = ciclo == null ? null : reserva.monto;
  Fecha? vence;
  final cal = reserva.calendario;
  if (ciclo != null && cal != null && cal.forma == FormaPago.cadaMeses) {
    final proximos = reserva.pagosEntre(
      hoy,
      hoy.sumarDias(366 * 2),
      calendario ?? CalendarioFijo.vacio,
    );
    if (proximos.isNotEmpty) vence = proximos.first.programada;
  }
  return ConversionDeReserva(
    reserva: reserva,
    aportacionSemanalActual: reserva.partida.equivalente.semanal,
    apartadoAnual: reserva.partida.equivalente.anualCentavos,
    montoEstimado: monto,
    cicloMeses: ciclo,
    primerVencimiento: vence,
    faltan: [
      if (monto == null) DatoFaltante.monto,
      if (ciclo == null) DatoFaltante.ciclo,
      if (vence == null) DatoFaltante.vencimiento,
    ],
  );
}

/// Las reservas activas que podrían contarse **doble** con un gasto previsible
/// activo: comparten categoría (cuando ambas la tienen) o el mismo nombre sin
/// distinguir mayúsculas.
List<Compromiso> posiblesDobleConteo(
  Iterable<Compromiso> reservas,
  Iterable<GastoPrevisible> gastos,
) {
  final activos = gastos.where((g) => g.activo).toList();
  return [
    for (final r in reservas)
      if (r.activo &&
          r.tipo == TipoCompromiso.reserva &&
          activos.any(
            (g) =>
                (g.categoriaId != null && g.categoriaId == r.categoriaId) ||
                g.nombre.trim().toLowerCase() == r.nombre.trim().toLowerCase(),
          ))
        r,
  ];
}
