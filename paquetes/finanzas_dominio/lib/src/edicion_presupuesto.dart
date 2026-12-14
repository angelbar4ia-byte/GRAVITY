/// Editar, pausar y dar de baja lo que arma el presupuesto (compromisos fijos,
/// ingresos y sobres semanales) y **aplicar los recortes propuestos**. Dart
/// puro; dinero en centavos; semana de lunes a domingo.
///
/// Reglas (5.6 bis, punto 8, y libro solo-agregar):
///
/// - **La baja cierra la vigencia, no borra.** Un compromiso o un ingreso
///   dado de baja conserva su fila y su historial; solo deja de entrar al plan
///   **después** de su último día ([ultimoDiaDeBaja]).
/// - Lo ya gastado no se reescribe y la semana ya activada no cambia (su plan
///   sale de la foto): la baja rige desde la semana siguiente. Si la semana
///   aún no está activada, la baja rige desde esta.
/// - Nada de esto toca el libro de movimientos: un pago registrado por error
///   se corrige con anulación y contraasiento, como siempre.
/// - Los recortes se aplican **solo a sobres** (partidas variables), nunca a
///   lo protegido ni a gastos fijos, y nunca por debajo del piso mínimo.
library;

import 'configuracion.dart';
import 'fecha.dart';
import 'presupuesto.dart';
import 'semana.dart';

/// En qué situación está un compromiso o un ingreso.
enum EstadoDeConfiguracion {
  /// Entra al plan.
  vigente,

  /// Ya tiene fecha de fin, pero hoy todavía cuenta.
  terminaPronto,

  /// Detenido: no entra al plan hasta que se reanude.
  pausado,

  /// Su vigencia terminó: queda en el historial.
  deBaja,
}

/// Último día en que algo dado de baja todavía cuenta.
///
/// Con la semana de hoy **activada**, su plan ya es una foto y no cambia: la
/// baja rige desde la siguiente y el último día es el domingo de esta. Sin
/// activar, el plan de esta semana sale de la configuración, así que el
/// último día es el domingo anterior.
Fecha ultimoDiaDeBaja(Semana semanaDeHoy, {required bool semanaActivada}) =>
    semanaActivada ? semanaDeHoy.fin : semanaDeHoy.inicio.sumarDias(-1);

/// Estado de un [Compromiso] a [hoy].
EstadoDeConfiguracion estadoDeCompromiso(Compromiso c, Fecha hoy) {
  final hasta = c.hasta;
  if (!c.activo) {
    return hasta == null
        ? EstadoDeConfiguracion.pausado
        : EstadoDeConfiguracion.deBaja;
  }
  if (hasta == null) return EstadoDeConfiguracion.vigente;
  return hasta.antesDe(hoy)
      ? EstadoDeConfiguracion.deBaja
      : EstadoDeConfiguracion.terminaPronto;
}

/// Estado de un [Ingreso] a [hoy].
EstadoDeConfiguracion estadoDeIngreso(Ingreso i, Fecha hoy) {
  final abierta = i.vigenciaActual;
  if (!i.activo) {
    return abierta != null
        ? EstadoDeConfiguracion.pausado
        : EstadoDeConfiguracion.deBaja;
  }
  if (abierta != null) return EstadoDeConfiguracion.vigente;
  final cubreHoy = i.vigencias.any((v) => v.vigenteEn(hoy));
  return cubreHoy
      ? EstadoDeConfiguracion.terminaPronto
      : EstadoDeConfiguracion.deBaja;
}

/// Pausa un compromiso (reversible): no entra al plan hasta reanudarlo.
Compromiso compromisoPausado(Compromiso c) => c.copiar(activo: false);

/// Lo vuelve a poner en el plan y le quita la fecha de fin, si tenía.
Compromiso compromisoReanudado(Compromiso c) =>
    c.copiar(activo: true, sinHasta: true);

/// Da de baja un compromiso: su vigencia termina en [ultimoDia] (inclusive).
/// El servidor exige `hasta >= desde`: si el compromiso nunca llegó a regir
/// (empezaba después de [ultimoDia]), se cierra en su `desde` y queda inactivo.
Compromiso compromisoDadoDeBaja(Compromiso c, Fecha ultimoDia) {
  final desde = c.desde;
  if (desde != null && ultimoDia.antesDe(desde)) {
    return c.copiar(hasta: desde, activo: false);
  }
  return c.copiar(hasta: ultimoDia);
}

/// Un recorte propuesto que sí se puede aplicar: baja el monto semanal de un
/// sobre.
class CambioDeSobre {
  /// El sobre como está hoy (sirve para deshacer).
  final Sobre antes;

  /// Cuánto se le quita en la semana, ya respetando el piso mínimo.
  final int recorte;

  const CambioDeSobre(this.antes, this.recorte);

  int get montoNuevo => antes.montoSemanal - recorte;

  Sobre get despues => antes.copiar(montoSemanal: montoNuevo);
}

/// Lo que de una [PropuestaRecortes] se puede aplicar solo y lo que no.
class RecortesAplicables {
  /// Sobres a los que se les baja el monto.
  final List<CambioDeSobre> cambios;

  /// Recortes de partidas que no son sobres (gastos fijos y reservas) o que
  /// ya no existen: la persona decide a mano.
  final List<Recorte> aMano;

  const RecortesAplicables(this.cambios, this.aMano);

  int get total => cambios.fold(0, (t, c) => t + c.recorte);

  bool get hayQueAplicar => cambios.isNotEmpty;
}

/// Separa los recortes de [propuesta] entre los que se aplican a un sobre
/// activo de [sobres] y los que quedan a mano (el sobre de **Imprevistos**
/// nunca se recorta solo: es el colchón). Un recorte nunca deja el sobre
/// por debajo de su piso mínimo ni en negativo; si no quita nada, no se
/// aplica.
RecortesAplicables recortesAplicables(
  PropuestaRecortes propuesta,
  Iterable<Sobre> sobres,
) {
  final porId = {for (final s in sobres) s.id: s};
  final cambios = <CambioDeSobre>[];
  final aMano = <Recorte>[];
  for (final r in propuesta.recortes) {
    final s = porId[r.partida.id];
    if (s == null || !s.activo || s.protegida || s.esImprevistos) {
      aMano.add(r);
      continue;
    }
    final piso = s.pisoMinimo < 0 ? 0 : s.pisoMinimo;
    final tope = s.montoSemanal - piso;
    final quita = r.monto < tope ? r.monto : tope;
    if (quita <= 0) {
      aMano.add(r);
      continue;
    }
    cambios.add(CambioDeSobre(s, quita));
  }
  return RecortesAplicables(
    List.unmodifiable(cambios),
    List.unmodifiable(aMano),
  );
}
