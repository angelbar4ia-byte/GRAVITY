/// El monto «en letra» de cada tarjeta de voz (spec fase-8 registro por voz,
/// 3.3): el error más caro es una cifra mal entendida («quince» contra
/// «cincuenta»), y el texto en letra sirve también al lector de pantalla.
///
/// Dart puro: de centavos a «Ciento cincuenta pesos». La prueba lo cierra con
/// el lector de números hablados del dominio (ida y vuelta).
library;

const _unidades = [
  'cero', 'un', 'dos', 'tres', 'cuatro', 'cinco', 'seis', 'siete', 'ocho', //
  'nueve', 'diez', 'once', 'doce', 'trece', 'catorce', 'quince',
  'dieciséis', 'diecisiete', 'dieciocho', 'diecinueve', 'veinte',
  'veintiún', 'veintidós', 'veintitrés', 'veinticuatro', 'veinticinco',
  'veintiséis', 'veintisiete', 'veintiocho', 'veintinueve',
];
const _decenas = {
  3: 'treinta',
  4: 'cuarenta',
  5: 'cincuenta',
  6: 'sesenta',
  7: 'setenta',
  8: 'ochenta',
  9: 'noventa',
};
const _centenas = {
  2: 'doscientos',
  3: 'trescientos',
  4: 'cuatrocientos',
  5: 'quinientos',
  6: 'seiscientos',
  7: 'setecientos',
  8: 'ochocientos',
  9: 'novecientos',
};

String _hasta99(int n) {
  if (n < 30) return _unidades[n];
  final d = n ~/ 10;
  final u = n % 10;
  return u == 0 ? _decenas[d]! : '${_decenas[d]} y ${_unidades[u]}';
}

String _hasta999(int n) {
  if (n == 100) return 'cien';
  if (n < 100) return _hasta99(n);
  final c = n ~/ 100;
  final r = n % 100;
  final centena = c == 1 ? 'ciento' : _centenas[c]!;
  return r == 0 ? centena : '$centena ${_hasta99(r)}';
}

String _enteroEnLetras(int n) {
  if (n == 0) return 'cero';
  final partes = <String>[];
  final millones = n ~/ 1000000;
  final miles = (n % 1000000) ~/ 1000;
  final resto = n % 1000;
  if (millones > 0) {
    partes.add(
      millones == 1 ? 'un millón' : '${_enteroEnLetras(millones)} millones',
    );
  }
  if (miles > 0) partes.add(miles == 1 ? 'mil' : '${_hasta999(miles)} mil');
  if (resto > 0) partes.add(_hasta999(resto));
  return partes.join(' ');
}

String _primeraMayuscula(String t) =>
    t.isEmpty ? t : t[0].toUpperCase() + t.substring(1);

/// `15000` → «Ciento cincuenta pesos»; `100` → «Un peso»; `2550` →
/// «Veinticinco pesos con cincuenta centavos»; `50` → «Cincuenta centavos».
/// Solo para montos positivos (la voz no registra otra cosa).
String montoEnLetra(int centavos) {
  if (centavos <= 0) return 'Monto no válido';
  final pesos = centavos ~/ 100;
  final cents = centavos % 100;
  final partes = StringBuffer();
  if (pesos > 0) {
    final letras = _enteroEnLetras(pesos);
    final redondoEnMillones = pesos % 1000000 == 0;
    partes.write(
      pesos == 1
          ? 'un peso'
          : redondoEnMillones
          ? '$letras de pesos'
          : '$letras pesos',
    );
  }
  if (cents > 0) {
    final c = cents == 1 ? 'un centavo' : '${_hasta99(cents)} centavos';
    partes.write(pesos > 0 ? ' con $c' : c);
  }
  return _primeraMayuscula(partes.toString());
}
