/// Semana de lunes a domingo (convención de GRAVITY, fase-0, sección 4).
///
/// Las fechas son `DateTime` en UTC a las 00:00: solo cuenta el día. Una hora
/// del dispositivo se pasa por [soloDia], que toma año, mes y día **tal como
/// vienen** (la fecha local del teléfono); si llega un `timestamptz` del
/// servidor, la app lo convierte con `toLocal()` antes.
library;

/// El día de [f], sin hora y en UTC.
DateTime soloDia(DateTime f) => DateTime.utc(f.year, f.month, f.day);

/// Suma (o resta) días enteros.
DateTime sumarDias(DateTime f, int dias) =>
    DateTime.utc(f.year, f.month, f.day + dias);

/// Lunes de la semana de [f].
DateTime lunesDe(DateTime f) {
  final d = soloDia(f);
  return sumarDias(d, -(d.weekday - DateTime.monday));
}

/// Domingo de la semana cuyo lunes es [lunes].
DateTime domingoDe(DateTime lunes) => sumarDias(lunes, 6);

/// `true` si [f] cae en lunes.
bool esLunes(DateTime f) => f.weekday == DateTime.monday;

/// Lunes de cada semana desde [desde] hasta [hasta], ambas incluidas (cada
/// una se lleva a su lunes). Vacío si [hasta] es de una semana anterior.
List<DateTime> semanasEntre(DateTime desde, DateTime hasta) {
  final fin = lunesDe(hasta);
  final r = <DateTime>[];
  for (var s = lunesDe(desde); !s.isAfter(fin); s = sumarDias(s, 7)) {
    r.add(s);
  }
  return r;
}
