/// Números hablados en español de México a centavos (spec fase-8 registro por
/// voz, 4.2; casos N1 a N17).
///
/// Todo en **centavos** (`int`): sin `double`. Acepta números en palabras, en
/// cifras (`150`, `1,500`, `$1,250.50`) y mezclados (`2 mil`). Lo ambiguo
/// («dos cincuenta», `1.500`) **no se adivina**: se devuelve `dudosa` con las
/// lecturas posibles y la conversación pregunta.
library;

import 'modelos_voz.dart';
import 'tokens_voz.dart';

/// Desde este monto en centavos (\$1,000,000) no se registra por voz.
const int topeDeMontoCentavos = 100000000;

/// Desde este monto en centavos (\$100,000) se pide la segunda confirmación.
const int montoParaSegundaConfirmacionCentavos = 10000000;

/// Por qué se rechazó un monto.
enum MotivoDeRechazo {
  montoNoValido,
  montoSobreTope,

  /// Cifra de más de [maxDigitosDeMonto] dígitos o magnitud que no se puede
  /// leer con certeza («mil millones»): error controlado, nunca una excepción
  /// ni un entero que dé la vuelta (V-M1, V-M2).
  montoFueraDeRango,
}

/// Más dígitos enteros (sin ceros a la izquierda) que esto: «fuera de rango».
/// Con 9 dígitos, `pesos * 100` cabe de sobra en 64 bits y el tope exclusivo
/// de \$1,000,000 sigue mandando.
const int maxDigitosDeMonto = 9;

/// Un monto leído de la frase.
class ResultadoNumero {
  const ResultadoNumero({
    this.centavos,
    this.confianza = Confianza.segura,
    this.alternativas = const [],
    this.rechazo,
    required this.rango,
  });

  /// Centavos; `null` si es ambiguo (sin adivinar) o fue rechazado.
  final int? centavos;
  final Confianza confianza;

  /// Otras lecturas posibles, en centavos.
  final List<int> alternativas;
  final MotivoDeRechazo? rechazo;
  final RangoTokens rango;

  bool get rechazado => rechazo != null;

  @override
  String toString() => 'ResultadoNumero(${confianza.name})';
}

const Map<String, int> _unidades = {
  'un': 1, 'uno': 1, 'una': 1, 'dos': 2, 'tres': 3, 'cuatro': 4,
  'cinco': 5, 'seis': 6, 'siete': 7, 'ocho': 8, 'nueve': 9, //
};
const Map<String, int> _especiales = {
  'diez': 10, 'once': 11, 'doce': 12, 'trece': 13, 'catorce': 14,
  'quince': 15, 'dieciseis': 16, 'diecisiete': 17, 'dieciocho': 18,
  'diecinueve': 19, 'veinte': 20, 'veintiun': 21, 'veintiuno': 21,
  'veintiuna': 21, 'veintidos': 22, 'veintitres': 23, 'veinticuatro': 24,
  'veinticinco': 25, 'veintiseis': 26, 'veintisiete': 27, 'veintiocho': 28,
  'veintinueve': 29, //
};
const Map<String, int> _decenas = {
  'treinta': 30, 'cuarenta': 40, 'cincuenta': 50, 'sesenta': 60,
  'setenta': 70, 'ochenta': 80, 'noventa': 90, //
};
const Map<String, int> _centenas = {
  'cien': 100, 'ciento': 100, 'doscientos': 200, 'doscientas': 200,
  'trescientos': 300, 'trescientas': 300, 'cuatrocientos': 400,
  'cuatrocientas': 400, 'quinientos': 500, 'quinientas': 500,
  'seiscientos': 600, 'seiscientas': 600, 'setecientos': 700,
  'setecientas': 700, 'ochocientos': 800, 'ochocientas': 800,
  'novecientos': 900, 'novecientas': 900, //
};
const Set<String> _monedas = {
  'peso', 'pesos', 'pesito', 'pesitos', 'varo', 'varos', //
};
const Set<String> _centavosPalabra = {'centavo', 'centavos'};
const Set<String> _mil = {'mil', 'luca', 'lucas'};
const Set<String> _millon = {'millon', 'millones'};

/// `true` si [w] es una palabra de número, de moneda o de cantidad: sirve a
/// quien decide qué palabras de la frase **no** son un concepto.
bool esPalabraDeNumero(String w) =>
    _unidades.containsKey(w) ||
    _especiales.containsKey(w) ||
    _decenas.containsKey(w) ||
    _centenas.containsKey(w) ||
    _monedas.contains(w) ||
    _centavosPalabra.contains(w) ||
    _mil.contains(w) ||
    _millon.contains(w) ||
    w == 'cero' ||
    w == 'medio' ||
    w == 'media' ||
    RegExp(r'^-?\d').hasMatch(w);

enum _Ultimo { ninguno, mil, millon, centena, otro }

class _Entero {
  const _Entero(this.pesos, this.fin, this.ultimo, this.conMagnitud);
  final int pesos;
  final int fin;
  final _Ultimo ultimo;
  final bool conMagnitud;
}

final RegExp _digitos1a3 = RegExp(r'^\d{1,3}$');

_Entero? _leerEntero(List<String> t, int i) {
  var total = 0;
  var c = 0;
  var d = 0;
  var u = 0;
  var dg = 0;
  var hizoMil = false;
  var hizoMillon = false;
  var algo = false;
  var conMagnitud = false;
  var ultimo = _Ultimo.ninguno;
  var j = i;
  bool vacio() => c == 0 && d == 0 && u == 0 && dg == 0;
  while (j < t.length) {
    final w = t[j];
    if (_centenas.containsKey(w)) {
      if (!vacio()) break;
      c = _centenas[w]!;
      ultimo = _Ultimo.centena;
    } else if (_especiales.containsKey(w)) {
      if (d != 0 || u != 0 || dg != 0) break;
      d = _especiales[w]!;
      ultimo = _Ultimo.otro;
    } else if (_decenas.containsKey(w)) {
      if (d != 0 || u != 0 || dg != 0) break;
      d = _decenas[w]!;
      ultimo = _Ultimo.otro;
    } else if (_unidades.containsKey(w)) {
      if (u != 0 || d != 0 || dg != 0) break;
      u = _unidades[w]!;
      ultimo = _Ultimo.otro;
    } else if (w == 'cero') {
      if (algo) break;
      ultimo = _Ultimo.otro;
    } else if (w == 'y') {
      // «treinta y cinco», «veinte y cinco»: la «y» dentro de un número.
      if (j + 1 < t.length &&
          _unidades.containsKey(t[j + 1]) &&
          d >= 20 &&
          d % 10 == 0 &&
          u == 0 &&
          dg == 0) {
        u = _unidades[t[j + 1]]!;
        ultimo = _Ultimo.otro;
        algo = true;
        j += 2;
        continue;
      }
      break;
    } else if (_digitos1a3.hasMatch(w) &&
        int.parse(w) >= 1 &&
        vacio() &&
        j + 1 < t.length &&
        (_mil.contains(t[j + 1]) || _millon.contains(t[j + 1]))) {
      dg = int.parse(w);
    } else if (_mil.contains(w)) {
      var g = c + d + u + dg;
      if (hizoMil) break;
      if (g == 0) g = 1;
      total += g * 1000;
      hizoMil = true;
      c = d = u = dg = 0;
      ultimo = _Ultimo.mil;
      conMagnitud = true;
    } else if (_millon.contains(w)) {
      var g = c + d + u + dg;
      if (hizoMillon || hizoMil || total > 0) break;
      if (g == 0) g = 1;
      total += g * 1000000;
      hizoMillon = true;
      c = d = u = dg = 0;
      ultimo = _Ultimo.millon;
      conMagnitud = true;
      algo = true;
      j++;
      // «un millón de pesos»
      if (j + 1 < t.length && t[j] == 'de' && _monedas.contains(t[j + 1])) j++;
      continue;
    } else {
      break;
    }
    algo = true;
    j++;
  }
  if (!algo) return null;
  return _Entero(total + c + d + u + dg, j, ultimo, conMagnitud);
}

/// Lee un entero hablado (en palabras, o una cifra de 1 a 3 dígitos seguida de
/// «mil» o «millón») desde [i]: su valor en unidades y el índice donde termina.
/// Sirve a las fechas habladas («hace tres días»).
({int valor, int fin})? leerEnteroPalabras(List<String> t, int i) {
  final e = _leerEntero(t, i);
  return e == null ? null : (valor: e.pesos, fin: e.fin);
}

class _Cifra {
  const _Cifra({
    this.centavos,
    required this.fin,
    this.alternativas = const [],
    this.rechazo,
  });
  final int? centavos;
  final int fin;
  final List<int> alternativas;
  final MotivoDeRechazo? rechazo;
}

final RegExp _conComas = RegExp(r'^\d{1,3}(,\d{3})+(\.\d{1,2})?$');
final RegExp _simple = RegExp(r'^\d+(\.\d{1,2})?$');
final RegExp _tresDecimales = RegExp(r'^\d{1,3}\.\d{3}$');
final RegExp _grupoDeMil = RegExp(r'^\d{3}$');

int _aCentavos(String s) {
  final limpio = s.replaceAll(',', '');
  final partes = limpio.split('.');
  final pesos = int.parse(partes[0]);
  var cents = 0;
  if (partes.length == 2) {
    cents = int.parse(partes[1].padRight(2, '0'));
  }
  return pesos * 100 + cents;
}

_Cifra? _leerCifra(List<String> t, int i) {
  final w = t[i];
  final enteras = RegExp(r'^(\d[\d,]*)').firstMatch(w)?.group(1);
  if (enteras != null) {
    final sinCeros = enteras
        .replaceAll(',', '')
        .replaceFirst(RegExp(r'^0+'), '');
    if (sinCeros.length > maxDigitosDeMonto) {
      return _Cifra(fin: i + 1, rechazo: MotivoDeRechazo.montoFueraDeRango);
    }
  }
  if (RegExp(r'^-\d').hasMatch(w)) {
    return _Cifra(fin: i + 1, rechazo: MotivoDeRechazo.montoNoValido);
  }
  if (_tresDecimales.hasMatch(w)) {
    final partes = w.split('.');
    final comoMiles = int.parse(partes[0] + partes[1]) * 100;
    final comoDecimal = _aCentavos(w.substring(0, w.length - 1));
    return _Cifra(fin: i + 1, alternativas: [comoMiles, comoDecimal]);
  }
  if (_conComas.hasMatch(w)) {
    return _Cifra(centavos: _aCentavos(w), fin: i + 1);
  }
  if (_digitos1a3.hasMatch(w) &&
      i + 1 < t.length &&
      _grupoDeMil.hasMatch(t[i + 1])) {
    // «1 500» = 1,500
    return _Cifra(
      centavos: (int.parse(w) * 1000 + int.parse(t[i + 1])) * 100,
      fin: i + 2,
    );
  }
  if (_simple.hasMatch(w)) {
    return _Cifra(centavos: _aCentavos(w), fin: i + 1);
  }
  return null;
}

ResultadoNumero _rechazo(MotivoDeRechazo m, int i, int fin) =>
    ResultadoNumero(rechazo: m, rango: RangoTokens(i, fin));

ResultadoNumero _validar(
  int centavos,
  Confianza conf,
  List<int> alts,
  int i,
  int fin,
) {
  if (centavos <= 0) {
    return _rechazo(MotivoDeRechazo.montoNoValido, i, fin);
  }
  if (centavos >= topeDeMontoCentavos) {
    return _rechazo(MotivoDeRechazo.montoSobreTope, i, fin);
  }
  return ResultadoNumero(
    centavos: centavos,
    confianza: conf,
    alternativas: alts,
    rango: RangoTokens(i, fin),
  );
}

ResultadoNumero? _leerMontoEn(List<String> t, int i) {
  var pesos = 0;
  var cents = 0;
  var j = i;
  var ultimo = _Ultimo.otro;
  var esPalabra = false;
  var conMagnitud = false;

  final e = _leerEntero(t, i);
  if (e != null) {
    pesos = e.pesos;
    j = e.fin;
    ultimo = e.ultimo;
    conMagnitud = e.conMagnitud;
    esPalabra = true;
    // «mil millones», «cien mil millones»: la magnitud no se lee con certeza
    // (antes se tomaba solo «mil» y salía \$1,000). Se rechaza con error claro.
    if (j < t.length && _millon.contains(t[j]) && e.ultimo != _Ultimo.millon) {
      return _rechazo(MotivoDeRechazo.montoFueraDeRango, i, j + 1);
    }
    // «un», «una» sueltos no son un monto («una pizza»); sí «un peso».
    if (pesos == 1 &&
        j == i + 1 &&
        _unidades.containsKey(t[i]) &&
        !(j < t.length &&
            (_monedas.contains(t[j]) || _centavosPalabra.contains(t[j])))) {
      return null;
    }
    // «dos cincuenta»: dos números pegados sin «y» (N13): se pregunta.
    if (!conMagnitud && pesos >= 1 && pesos <= 9 && j < t.length) {
      final e2 = _leerEntero(t, j);
      if (e2 != null && !e2.conMagnitud && e2.pesos >= 10 && e2.pesos <= 99) {
        final cents1 = pesos * 100 + e2.pesos;
        return ResultadoNumero(
          confianza: Confianza.dudosa,
          alternativas: [cents1, cents1 * 100],
          rango: RangoTokens(i, e2.fin),
        );
      }
    }
  } else {
    final cifra = _leerCifra(t, i);
    if (cifra == null) return null;
    if (cifra.rechazo != null) return _rechazo(cifra.rechazo!, i, cifra.fin);
    if (cifra.centavos == null) {
      // `1.500`: ¿mil quinientos o uno punto cinco? (N15)
      return ResultadoNumero(
        confianza: Confianza.dudosa,
        alternativas: cifra.alternativas,
        rango: RangoTokens(i, cifra.fin),
      );
    }
    pesos = cifra.centavos! ~/ 100;
    cents = cifra.centavos! % 100;
    j = cifra.fin;
  }

  var confianza = Confianza.segura;
  final alternativas = <int>[];
  var conMoneda = false;
  if (j < t.length && _monedas.contains(t[j])) {
    conMoneda = true;
    j++;
  }

  if (!conMoneda &&
      j < t.length &&
      _centavosPalabra.contains(t[j]) &&
      pesos <= 99 &&
      cents == 0) {
    // «cincuenta centavos»
    cents = pesos;
    pesos = 0;
    j++;
  } else if (j + 1 < t.length && t[j] == 'con') {
    // «con cincuenta», «pesos con veinticinco»
    final c = _centavosDespues(t, j + 1);
    if (c != null) {
      cents += c.valor;
      j = c.fin;
    }
  } else if (j + 1 < t.length &&
      t[j] == 'y' &&
      (t[j + 1] == 'medio' || t[j + 1] == 'media')) {
    // «y medio»: la mitad de la última unidad.
    j += 2;
    final base = pesos * 100 + cents;
    if (conMoneda) {
      cents += 50;
      confianza = Confianza.probable;
    } else if (ultimo == _Ultimo.mil) {
      pesos += 500;
      confianza = Confianza.probable;
    } else if (ultimo == _Ultimo.millon) {
      pesos += 500000;
      confianza = Confianza.probable;
    } else if (ultimo == _Ultimo.centena && esPalabra && pesos % 100 == 0) {
      // «doscientos y medio»: 250, o 200.50 (dudosa).
      pesos += 50;
      confianza = Confianza.dudosa;
      alternativas.add(base + 50);
    } else {
      cents += 50;
      confianza = Confianza.probable;
    }
  } else if (j + 1 < t.length && t[j] == 'y') {
    // «y cincuenta centavos»
    final c = _centavosDespues(t, j + 1, exigirPalabra: true);
    if (c != null) {
      cents += c.valor;
      j = c.fin;
    }
  }
  return _validar(pesos * 100 + cents, confianza, alternativas, i, j);
}

/// Centavos a partir de [i]: un número de 1 a 99 (en palabras o cifras),
/// seguido (o no) de «centavos». Con [exigirPalabra], «centavos» es obligatorio.
({int valor, int fin})? _centavosDespues(
  List<String> t,
  int i, {
  bool exigirPalabra = false,
}) {
  int? valor;
  var fin = i;
  if (RegExp(r'^\d{1,2}$').hasMatch(t[i])) {
    valor = int.parse(t[i]);
    fin = i + 1;
  } else {
    final e = _leerEntero(t, i);
    if (e != null && !e.conMagnitud) {
      valor = e.pesos;
      fin = e.fin;
    }
  }
  if (valor == null || valor < 1 || valor > 99) return null;
  final conPalabra = fin < t.length && _centavosPalabra.contains(t[fin]);
  if (exigirPalabra && !conPalabra) return null;
  // «con una pizza»: un solo «un» no son centavos sin la palabra.
  if (valor == 1 && !conPalabra) return null;
  return (valor: valor, fin: conPalabra ? fin + 1 : fin);
}

/// Todos los montos de [t] (palabras normalizadas), en orden. Los índices de
/// [reservados] (cuenta, fecha, personas) no se leen como monto. Un monto
/// precedido de «menos» se rechaza (N16).
List<ResultadoNumero> encontrarMontos(
  List<String> t, {
  Set<int> reservados = const {},
}) {
  final montos = <ResultadoNumero>[];
  var i = 0;
  while (i < t.length) {
    if (reservados.contains(i)) {
      i++;
      continue;
    }
    var r = _leerMontoEn(t, i);
    if (r == null) {
      i++;
      continue;
    }
    if (i > 0 && t[i - 1] == 'menos' && !r.rechazado) {
      r = _rechazo(MotivoDeRechazo.montoNoValido, i - 1, r.rango.fin);
    }
    montos.add(r);
    i = r.rango.fin;
  }
  return montos;
}

/// El primer monto de una frase hablada; `null` si no hay ninguno.
ResultadoNumero? interpretarMontoHablado(String texto) {
  final montos = encontrarMontos(normalizadosDe(tokenizarVoz(texto)));
  return montos.isEmpty ? null : montos.first;
}
