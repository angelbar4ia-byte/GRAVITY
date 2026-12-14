/// Tokenizador de la frase dictada (spec fase-8 registro por voz, 4.1 etapa 2).
///
/// Convierte el texto en palabras con su forma normalizada (sin acentos ni
/// mayúsculas, como [normalizarTexto]) y su forma original. La frase **no se
/// conserva**: las posiciones que devuelve el intérprete son índices de esta
/// lista, no subcadenas.
library;

import '../estado_cuenta_pdf/normalizar_texto.dart';

/// Una palabra: [n] normalizada y [o] como se dictó (para el nombre de un
/// comercio que la persona confirmó). Su `toString` no dice nada del texto.
class TokenVoz {
  const TokenVoz(this.n, this.o);

  final String n;
  final String o;

  @override
  String toString() => 'TokenVoz';
}

bool _esDigito(String? c) =>
    c != null &&
    c.length == 1 &&
    c.codeUnitAt(0) >= 48 &&
    c.codeUnitAt(0) <= 57;

/// Parte [texto] en palabras. Las comas, puntos y punto y coma que no están
/// entre dígitos se vuelven el separador `,`; los dos puntos, el token `:`;
/// `\$`, signos de pregunta y comillas desaparecen.
List<TokenVoz> tokenizarVoz(String texto) {
  final s = texto.split('');
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    final antes = i > 0 ? s[i - 1] : null;
    final despues = i + 1 < s.length ? s[i + 1] : null;
    switch (c) {
      case r'$' || '¿' || '?' || '¡' || '!' || '"' || "'" || '«' || '»':
      case '(' || ')' || '…':
        b.write(' ');
      case ',' || '.':
        if (_esDigito(antes) && _esDigito(despues)) {
          b.write(c);
        } else {
          b.write(' , ');
        }
      case ';':
        b.write(' , ');
      case ':':
        b.write(' : ');
      case '-':
        if (_esDigito(despues) && (antes == null || antes.trim().isEmpty)) {
          b.write('-');
        } else {
          b.write(' ');
        }
      default:
        b.write(c);
    }
  }
  final salida = <TokenVoz>[];
  for (final pieza in b.toString().split(RegExp(r'\s+'))) {
    if (pieza.isEmpty) continue;
    final n = normalizarTexto(pieza).replaceAll(' ', '');
    if (n.isEmpty) continue;
    salida.add(TokenVoz(n, pieza));
  }
  return salida;
}

/// Solo las formas normalizadas.
List<String> normalizadosDe(List<TokenVoz> tokens) => [
  for (final t in tokens) t.n,
];
