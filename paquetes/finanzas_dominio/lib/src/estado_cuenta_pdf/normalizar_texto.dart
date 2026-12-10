/// Normalizador de texto del lector de estados de cuenta (Fase 8, 4.2).
///
/// Para comparar frases fijas y etiquetas: minúsculas, sin acentos ni
/// diéresis (la eñe también se vuelve `n`), espacios, tabuladores y espacios
/// de no separación colapsados a uno solo, sin caracteres de ancho cero.
library;

final RegExp _anchoCero = RegExp(r'[​-‍⁠﻿­]');
final RegExp _marcasCombinadas = RegExp(r'[̀-ͯ]');
final RegExp _blancos = RegExp(
  r'[\s   -     　]+',
);

const Map<String, String> _sinAcento = {
  'á': 'a', 'à': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', 'å': 'a', //
  'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
  'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i',
  'ó': 'o', 'ò': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o',
  'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u',
  'ñ': 'n', 'ç': 'c',
};

/// Texto normalizado para comparar: minúsculas, sin acentos, con los
/// espacios colapsados y recortado.
String normalizarTexto(String texto) {
  final sinCeros = texto.replaceAll(_anchoCero, '').replaceAll(
    _marcasCombinadas,
    '',
  );
  final minusculas = sinCeros.toLowerCase();
  final salida = StringBuffer();
  for (final caracter in minusculas.split('')) {
    salida.write(_sinAcento[caracter] ?? caracter);
  }
  return salida.toString().replaceAll(_blancos, ' ').trim();
}

/// Como [normalizarTexto] y sin los dos puntos finales: las etiquetas de un
/// estado de cuenta suelen imprimirse como `Total a pagar:`.
String normalizarEtiqueta(String texto) {
  var n = normalizarTexto(texto);
  while (n.endsWith(':')) {
    n = n.substring(0, n.length - 1).trimRight();
  }
  return n;
}
