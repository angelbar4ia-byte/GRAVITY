/// Fechas habladas («ayer», «el lunes», «hace tres días»…) a [Fecha], dada una
/// fecha «hoy» **inyectada** (nunca se lee el reloj aquí) y con la semana que
/// empieza el lunes (spec fase-8 registro por voz, 4.4).
///
/// Una fecha futura («mañana», «el sábado que viene») **no se propone**: se
/// devuelve sin valor y `dudosa`, y la conversación pregunta.
library;

import '../fecha.dart';
import 'modelos_voz.dart';
import 'numeros_hablados.dart';
import 'tokens_voz.dart';

const Map<String, int> _diasDeSemana = {
  'lunes': 1, 'martes': 2, 'miercoles': 3, 'jueves': 4, 'viernes': 5,
  'sabado': 6, 'domingo': 7, //
};
const Map<String, int> _meses = {
  'enero': 1, 'febrero': 2, 'marzo': 3, 'abril': 4, 'mayo': 5, 'junio': 6,
  'julio': 7, 'agosto': 8, 'septiembre': 9, 'setiembre': 9, 'octubre': 10,
  'noviembre': 11, 'diciembre': 12, //
};

/// `true` si [w] es una palabra de fecha (para no tomarla como concepto).
bool esPalabraDeFecha(String w) =>
    _diasDeSemana.containsKey(w) ||
    _meses.containsKey(w) ||
    const {
      'hoy', 'ayer', 'antier', 'anteayer', 'manana', 'hace', 'dia', 'dias',
      'semana', 'semanas', 'pasado', 'proximo', 'siguiente', //
    }.contains(w);

/// Una expresión de fecha hallada en la frase.
class FechaEncontrada {
  const FechaEncontrada({
    required this.campo,
    required this.rango,
    this.diaSuelto = false,
    this.futura = false,
  });

  /// La fecha (sin valor y `dudosa` si es futura o inválida).
  final CampoVoz<Fecha> campo;
  final RangoTokens rango;

  /// «el 5» sin mes: solo es fecha si en la frase hay otro monto.
  final bool diaSuelto;
  final bool futura;

  @override
  String toString() => 'FechaEncontrada(${campo.confianza.name})';
}

CampoVoz<Fecha> _campo(
  Fecha f,
  Confianza c,
  RangoTokens r, [
  List<Fecha> alts = const [],
]) => CampoVoz<Fecha>(valor: f, confianza: c, alternativas: alts, posicion: r);

CampoVoz<Fecha> _futura(RangoTokens r) =>
    CampoVoz<Fecha>(confianza: Confianza.dudosa, posicion: r);

FechaEncontrada _hallada(
  CampoVoz<Fecha> c,
  RangoTokens r, {
  bool futura = false,
}) => FechaEncontrada(campo: c, rango: r, futura: futura);

int? _diaDelMes(List<String> t, int i) {
  if (i >= t.length) return null;
  if (RegExp(r'^\d{1,2}$').hasMatch(t[i])) {
    final n = int.parse(t[i]);
    return n >= 1 && n <= 31 ? n : null;
  }
  final e = leerEnteroPalabras(t, i);
  if (e == null || e.valor < 1 || e.valor > 31) return null;
  return e.valor;
}

int _finDelDia(List<String> t, int i) {
  if (RegExp(r'^\d{1,2}$').hasMatch(t[i])) return i + 1;
  return leerEnteroPalabras(t, i)!.fin;
}

/// Busca la primera expresión de fecha de [t] (palabras normalizadas).
FechaEncontrada? buscarFecha(
  List<String> t,
  Fecha hoy, {
  Set<int> reservados = const {},
}) {
  for (var i = 0; i < t.length; i++) {
    if (reservados.contains(i)) continue;
    final w = t[i];
    String? en(int k) => i + k < t.length ? t[i + k] : null;

    if (w == 'hoy') {
      final r = RangoTokens(i, i + 1);
      return _hallada(_campo(hoy, Confianza.segura, r), r);
    }
    if (w == 'ayer') {
      final r = RangoTokens(i, i + 1);
      return _hallada(_campo(hoy.sumarDias(-1), Confianza.segura, r), r);
    }
    if (w == 'antier' || w == 'anteayer') {
      final r = RangoTokens(i, i + 1);
      return _hallada(_campo(hoy.sumarDias(-2), Confianza.segura, r), r);
    }
    if (w == 'antes' && en(1) == 'de' && en(2) == 'ayer') {
      final r = RangoTokens(i, i + 3);
      return _hallada(_campo(hoy.sumarDias(-2), Confianza.segura, r), r);
    }
    if (w == 'pasado' && en(1) == 'manana') {
      final r = RangoTokens(i, i + 2);
      return _hallada(_futura(r), r, futura: true);
    }
    if (w == 'manana' && !(i > 0 && (t[i - 1] == 'la' || t[i - 1] == 'de'))) {
      final r = RangoTokens(i, i + 1);
      return _hallada(_futura(r), r, futura: true);
    }

    // «el lunes», «este viernes», «el próximo lunes», «el lunes pasado»…
    var dia = i;
    var proximo = false;
    var inicio = i;
    if ((w == 'el' || w == 'este' || w == 'del') && i + 1 < t.length) {
      dia = i + 1;
      if ((t[dia] == 'proximo' || t[dia] == 'siguiente') &&
          dia + 1 < t.length) {
        proximo = true;
        dia++;
      }
    }
    if (_diasDeSemana.containsKey(t[dia]) && !reservados.contains(dia)) {
      final wd = _diasDeSemana[t[dia]]!;
      var fin = dia + 1;
      var pasado = false;
      if (fin < t.length && t[fin] == 'pasado') {
        pasado = true;
        fin++;
      } else if (fin + 1 < t.length &&
          t[fin] == 'que' &&
          t[fin + 1] == 'viene') {
        proximo = true;
        fin += 2;
      } else if (fin < t.length &&
          (t[fin] == 'proximo' || t[fin] == 'siguiente')) {
        proximo = true;
        fin++;
      }
      inicio = i;
      final r = RangoTokens(inicio, fin);
      if (proximo) return _hallada(_futura(r), r, futura: true);
      final atras = (hoy.diaSemana - wd + 7) % 7;
      if (atras == 0) {
        final f = hoy.sumarDias(-7);
        return _hallada(
          pasado
              ? _campo(f, Confianza.segura, r)
              : _campo(f, Confianza.probable, r, [hoy]),
          r,
        );
      }
      return _hallada(_campo(hoy.sumarDias(-atras), Confianza.segura, r), r);
    }

    // «hace tres días», «hace una semana»
    if (w == 'hace') {
      int? n;
      var fin = i + 1;
      if (i + 1 < t.length && RegExp(r'^\d{1,2}$').hasMatch(t[i + 1])) {
        n = int.parse(t[i + 1]);
        fin = i + 2;
      } else if (i + 1 < t.length) {
        final e = leerEnteroPalabras(t, i + 1);
        if (e != null) {
          n = e.valor;
          fin = e.fin;
        }
      }
      if (n != null && fin < t.length) {
        final u = t[fin];
        final r = RangoTokens(i, fin + 1);
        if (u == 'dia' || u == 'dias') {
          return _hallada(_campo(hoy.sumarDias(-n), Confianza.segura, r), r);
        }
        if (u == 'semana' || u == 'semanas') {
          return _hallada(
            _campo(hoy.sumarDias(-7 * n), Confianza.segura, r),
            r,
          );
        }
      }
    }

    // «el 5», «el cinco de diciembre», «5 de diciembre»
    int? diaMes;
    var ini = i;
    var fin = i;
    if (w == 'el' && i + 1 < t.length) {
      diaMes = _diaDelMes(t, i + 1);
      if (diaMes != null) fin = _finDelDia(t, i + 1);
    } else if (RegExp(r'^\d{1,2}$').hasMatch(w) &&
        i + 2 < t.length &&
        t[i + 1] == 'de' &&
        _meses.containsKey(t[i + 2])) {
      diaMes = _diaDelMes(t, i);
      fin = i + 1;
    }
    if (diaMes != null) {
      ini = i;
      if (fin + 1 < t.length &&
          t[fin] == 'de' &&
          _meses.containsKey(t[fin + 1])) {
        final mes = _meses[t[fin + 1]]!;
        final r = RangoTokens(ini, fin + 2);
        if (diaMes > Fecha.diasDelMes(hoy.anio, mes)) {
          return _hallada(_futura(r), r);
        }
        var f = Fecha(hoy.anio, mes, diaMes);
        var conf = Confianza.segura;
        if (f.despuesDe(hoy)) {
          final anio = hoy.anio - 1;
          if (diaMes > Fecha.diasDelMes(anio, mes)) {
            return _hallada(_futura(r), r);
          }
          f = Fecha(anio, mes, diaMes);
          conf = Confianza.probable;
        }
        return _hallada(_campo(f, conf, r), r);
      }
      final r = RangoTokens(ini, fin);
      // El día más reciente (de hoy hacia atrás) que tenga ese número.
      for (var k = 0; k < 3; k++) {
        final base = DateTime.utc(hoy.anio, hoy.mes - k, 1);
        if (diaMes > Fecha.diasDelMes(base.year, base.month)) continue;
        final f = Fecha(base.year, base.month, diaMes);
        if (f.despuesDe(hoy)) continue;
        return FechaEncontrada(
          campo: _campo(f, k == 0 ? Confianza.segura : Confianza.probable, r),
          rango: r,
          diaSuelto: true,
        );
      }
      return FechaEncontrada(campo: _futura(r), rango: r, diaSuelto: true);
    }
  }
  return null;
}

/// La fecha de una frase: la hallada, o **hoy** (segura) si no se dijo ninguna.
CampoVoz<Fecha> interpretarFechaHablada(String texto, Fecha hoy) {
  final h = buscarFecha(normalizadosDe(tokenizarVoz(texto)), hoy);
  return h?.campo ?? CampoVoz<Fecha>(valor: hoy, confianza: Confianza.segura);
}
