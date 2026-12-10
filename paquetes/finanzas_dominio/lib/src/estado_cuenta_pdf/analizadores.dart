/// Analizadores estrictos del lector de estados de cuenta (Fase 8, R10).
///
/// Todos **rechazan** (lanzan [ErrorEstadoCuenta]) lo ambiguo en lugar de
/// adivinar. Ninguno usa `double`: los importes son enteros en centavos y los
/// porcentajes, enteros en puntos base (100 puntos base = 1 %).
library;

import '../fecha.dart';
import 'errores.dart';
import 'normalizar_texto.dart';

// Un importe: miles con coma (grupos de 3) o sin ellos, punto decimal y
// exactamente dos decimales. El `$` es opcional; el signo, uno solo, antes del
// importe, entre el `$` y el importe, o después.
final RegExp _importe = RegExp(
  r'^(?<s1>[-−])?\s*(?<d>\$)?\s*(?<s2>[-−])?\s*'
  r'(?<n>(?:\d{1,3}(?:,\d{3})+|\d+)\.\d{2})\s*(?<s3>[-−])?$',
);

/// Convierte un importe impreso (`1,234.56`, `$0.00`, `-1,234.56`,
/// `1,234.56-`) a **centavos**.
///
/// Rechaza (`importe_invalido`): formato europeo (`1.234,56`), dos signos,
/// símbolos raros, un solo decimal o más de dos, más de 13 cifras enteras y
/// cualquier texto de más.
int analizarImporte(String texto) {
  final limpio = _blancosColapsados(texto);
  final m = _importe.firstMatch(limpio);
  if (m == null) {
    throw const ErrorEstadoCuenta(CodigosEstadoCuenta.importeInvalido);
  }
  final signos = [
    m.namedGroup('s1'),
    m.namedGroup('s2'),
    m.namedGroup('s3'),
  ].where((s) => s != null).length;
  if (signos > 1) {
    throw const ErrorEstadoCuenta(CodigosEstadoCuenta.importeInvalido);
  }
  final numero = m.namedGroup('n')!;
  final enteros = numero.substring(0, numero.length - 3).replaceAll(',', '');
  if (enteros.length > 13) {
    throw const ErrorEstadoCuenta(CodigosEstadoCuenta.importeInvalido);
  }
  final centavos = int.parse(enteros) * 100 + int.parse(numero.substring(numero.length - 2));
  return signos == 1 ? -centavos : centavos;
}

final RegExp _porcentaje = RegExp(r'^(\d{1,4})(?:\.(\d{1,2}))?\s*%?$');

/// Convierte un porcentaje impreso (`78.4 %`, `52.00%`, `5`) a **puntos base**
/// (`7840`, `5200`, `500`). Admite hasta dos decimales y no admite signo ni
/// coma decimal (`porcentaje_invalido`).
int analizarPorcentaje(String texto) {
  final m = _porcentaje.firstMatch(_blancosColapsados(texto));
  if (m == null) {
    throw const ErrorEstadoCuenta(CodigosEstadoCuenta.porcentajeInvalido);
  }
  final enteros = int.parse(m.group(1)!);
  final decimales = (m.group(2) ?? '').padRight(2, '0');
  return enteros * 100 + int.parse(decimales.isEmpty ? '0' : decimales);
}

final RegExp _meses = RegExp(r'^(\d{1,4})(?:\s*(?:meses|mes))?$');

/// Un número entero de meses (`38`, `38 meses`).
int analizarMeses(String texto) {
  final m = _meses.firstMatch(normalizarTexto(texto));
  if (m == null) {
    throw const ErrorEstadoCuenta(CodigosEstadoCuenta.valorInvalido);
  }
  return int.parse(m.group(1)!);
}

final RegExp _diaMes = RegExp(r'^(\d{1,2})/(\d{1,2})$');

/// Lee una fecha `dd/mm` de la lista de movimientos (sin año).
///
/// **El año sale del corte:** el del corte, salvo que el mes sea posterior al
/// del corte (el periodo cruza el fin de año), que usa el año anterior. Con el
/// corte del 14/01/2027, `20/12` es 2026 y `05/01` es 2027.
///
/// Si se da [desde], la fecha debe caer entre [desde] y [corte]; si no,
/// `fecha_fuera_de_periodo`. Una fecha que no existe (`31/02`) o con otro
/// formato es `fecha_invalida`.
Fecha analizarFechaDiaMes(String texto, {required Fecha corte, Fecha? desde}) {
  final m = _diaMes.firstMatch(_blancosColapsados(texto));
  if (m == null) {
    throw const ErrorEstadoCuenta(CodigosEstadoCuenta.fechaInvalida);
  }
  final dia = int.parse(m.group(1)!);
  final mes = int.parse(m.group(2)!);
  final anio = mes > corte.mes ? corte.anio - 1 : corte.anio;
  final fecha = _fechaOInvalida(anio, mes, dia);
  if (desde != null && (fecha.antesDe(desde) || fecha.despuesDe(corte))) {
    throw const ErrorEstadoCuenta(CodigosEstadoCuenta.fechaFueraDePeriodo);
  }
  return fecha;
}

const Map<String, int> _mesesEnEspanol = {
  'ene': 1, 'enero': 1, //
  'feb': 2, 'febrero': 2,
  'mar': 3, 'marzo': 3,
  'abr': 4, 'abril': 4,
  'may': 5, 'mayo': 5,
  'jun': 6, 'junio': 6,
  'jul': 7, 'julio': 7,
  'ago': 8, 'agosto': 8,
  'sep': 9, 'sept': 9, 'set': 9, 'septiembre': 9, 'setiembre': 9,
  'oct': 10, 'octubre': 10,
  'nov': 11, 'noviembre': 11,
  'dic': 12, 'diciembre': 12,
};

final RegExp _fechaConMes = RegExp(
  r'^(\d{1,2})[-/ ]([a-z]+)\.?[-/ ](\d{4})$',
);

/// Lee una fecha completa `dd-MMM-aaaa` con el mes en español (`14-ENE-2027`,
/// `3-feb-2027`, `03 Sept 2026`): sin importar mayúsculas ni acentos y con
/// abreviatura de tres letras, `sept` o el nombre completo. Separadores: `-`,
/// `/` o espacio. El año debe traer cuatro cifras (`fecha_invalida`).
Fecha analizarFechaConMes(String texto) {
  final m = _fechaConMes.firstMatch(normalizarTexto(texto));
  final mes = m == null ? null : _mesesEnEspanol[m.group(2)];
  if (m == null || mes == null) {
    throw const ErrorEstadoCuenta(CodigosEstadoCuenta.fechaInvalida);
  }
  return _fechaOInvalida(int.parse(m.group(3)!), mes, int.parse(m.group(1)!));
}

/// Del texto de un número de cuenta conserva **solo la terminación**: los
/// últimos 4 dígitos (R5). Si el texto trae menos de 4 dígitos devuelve los
/// que haya (la validación V3 lo rechaza después) y si no trae ninguno o trae
/// más de 19, devuelve `null`. El número completo no sale de esta función.
String? terminacionDeCuenta(String texto) {
  final digitos = texto.replaceAll(RegExp(r'[^0-9]'), '');
  if (digitos.isEmpty || digitos.length > 19) return null;
  return digitos.length <= 4
      ? digitos
      : digitos.substring(digitos.length - 4);
}

Fecha _fechaOInvalida(int anio, int mes, int dia) {
  try {
    return Fecha(anio, mes, dia);
  } on ArgumentError {
    throw const ErrorEstadoCuenta(CodigosEstadoCuenta.fechaInvalida);
  }
}

final RegExp _varios = RegExp(r'[\s   ]+');

String _blancosColapsados(String texto) =>
    texto.replaceAll(_varios, ' ').trim();
