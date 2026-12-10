/// Estilo Sport (D33, fase 8): negro o blanco puro, bordes marcados y sin
/// adornos, para leer de reojo. Lleva a toda la app lo que ya hacen la bici y el
/// entrenamiento, pero como estilo que se puede elegir (global o por módulo).
///
/// - **Noche:** fondo negro y **neón** `#C6FF00` como acento; el neón puede ser
///   texto o relleno sobre negro (17.7:1), y el texto sobre el relleno es negro.
/// - **Día:** fondo blanco. El neón **nunca** es texto sobre claro (1.19:1): el
///   acento de día es el **verde oscuro** `#356000` (7.4:1 sobre blanco), con
///   texto blanco encima. Nada de neón de día porque el sistema tiene un solo
///   acento y debe poder usarse como texto (ver la sección 5.1 de la
///   especificación `docs/specs/fase-8-estilo-sport.md`).
/// - **Letra:** Chakra Petch (ya incluida) en títulos y cifras, e Inter en
///   lectura. Ninguna fuente nueva. Los tamaños de las cifras grandes los fijan
///   las pantallas y escalan con la letra del sistema.
/// - **Formas:** bordes de 2 dp, esquinas poco redondeadas, sin marcas de
///   esquina, sin cuadrícula, sin vidrio ni sombras: nada que gaste batería.
///
/// El borde de día no es el más oscuro posible a propósito: la pista de las
/// barras (`pista`) sale de mezclarlo con el panel y debe quedar a 3:1 de los
/// acentos de todas las personalidades (verificado en `sport_test.dart`).
library;

import 'package:flutter/material.dart';

import '../estilo.dart';
import '../valores_diseno.dart';

/// Familias de Sport: las que ya están en `assets/fonts/` (licencia OFL).
abstract final class FuentesSport {
  /// Chakra Petch: títulos y cifras.
  static const titulos = FuentesGravity.titulos;

  /// Inter: lectura y etiquetas.
  static const lectura = 'Inter';
}

const sportNoche = ValoresDiseno(
  brillo: Brightness.dark,
  fondo: Color(0xFF000000),
  panel: Color(0xFF0B0B0B),
  borde: Color(0xFF8A8A8A),
  texto: Color(0xFFF2F2F2),
  textoFuerte: Color(0xFFFFFFFF),
  textoTenue: Color(0xFFBDBDBD),
  etiqueta: Color(0xFFD6D6D6),
  acento: Color(0xFFC6FF00),
  sobreAcento: Color(0xFF000000),
  exito: Color(0xFF3DDC97),
  alerta: Color(0xFFFFB300),
  peligro: Color(0xFFFF6B5E),
  fuenteTitulos: FuentesSport.titulos,
  fuenteNumeros: FuentesSport.titulos,
  fuenteLectura: FuentesSport.lectura,
  radioChico: 6,
  radioMediano: 8,
  radioGrande: 14,
  duracionAnimacion: Duration(milliseconds: 150),
  grosorBorde: 2,
  marcasEsquina: false,
);

/// Versión de día: blanco puro y verde oscuro (nunca neón como letra).
const sportDia = ValoresDiseno(
  brillo: Brightness.light,
  fondo: Color(0xFFFFFFFF),
  panel: Color(0xFFFFFFFF),
  borde: Color(0xFF6B6B6B),
  texto: Color(0xFF111111),
  textoFuerte: Color(0xFF000000),
  textoTenue: Color(0xFF3D3D3D),
  etiqueta: Color(0xFF2B2B2B),
  acento: Color(0xFF356000),
  sobreAcento: Color(0xFFFFFFFF),
  exito: Color(0xFF0B6B3A),
  alerta: Color(0xFF7A5200),
  peligro: Color(0xFFB3261E),
  fuenteTitulos: FuentesSport.titulos,
  fuenteNumeros: FuentesSport.titulos,
  fuenteLectura: FuentesSport.lectura,
  radioChico: 6,
  radioMediano: 8,
  radioGrande: 14,
  duracionAnimacion: Duration(milliseconds: 150),
  grosorBorde: 2,
  marcasEsquina: false,
);

const estiloSport = Estilo(
  id: 'sport',
  nombre: 'Sport',
  descripcion:
      'Negro o blanco puro, bordes marcados, números grandes y neón de noche.',
  dia: sportDia,
  noche: sportNoche,
);
