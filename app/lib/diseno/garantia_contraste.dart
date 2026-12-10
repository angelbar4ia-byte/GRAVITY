/// Garantía de contraste de los valores de diseño (DISENO_UX_UI, sección 20:
/// «Ningún estilo puede bajar el contraste mínimo: si un estilo no lo cumple en
/// un módulo, ese módulo usa su variante de alto contraste»).
///
/// Es la misma regla que revisan las pruebas de contraste de Futurista, Glass
/// y Bento, hecha función para que la app la aplique en vivo: el tema
/// (`valoresPara`) la usa como red de seguridad y Ajustes › Apariencia solo
/// ofrece a cada módulo los estilos que la cumplen de día y de noche.
library;

import 'package:flutter/painting.dart';

import 'contraste.dart';
import 'estilo.dart';
import 'superficies.dart';
import 'valores_diseno.dart';

String _hex(Color c) =>
    '#${c.toARGB32().toRadixString(16).padLeft(8, '0').substring(2)}';

/// Lo que no llega al contraste mínimo en [v], en frases cortas; vacío si todo
/// cumple.
///
/// - Texto (`texto`, `textoFuerte`, `textoTenue`, `etiqueta`): 4.5:1 sobre el
///   fondo, el panel y, en los estilos de vidrio, sobre cada fondo extremo y
///   el panel de vidrio encima de él.
/// - Semáforo: 4.5:1 sobre todas las superficies que lo llevan.
/// - Acento: 4.5:1 sobre el panel y 3:1 sobre el fondo (ahí solo adorna).
/// - Texto sobre el acento: 4.5:1.
///
/// En alto contraste (`ValoresDiseno.altoContraste`) el texto y el semáforo
/// piden 7:1 sobre el fondo y el panel (como Cuidados y la bici); sobre las
/// superficies intermedias que se derivan de ellos (filas resaltadas y
/// seleccionadas, encabezados) sigue siendo 4.5:1. El acento de una
/// personalidad (rosa de Cuidados, neón de la bici) puede quedarse en 4.5:1, y
/// el modo alto **global** lo lleva a 7:1 aparte (`alto_contraste_global_test`).
Iterable<String> fallosDeContraste(ValoresDiseno v) sync* {
  final minimo = v.altoContraste ? contrasteMinimoAlto : contrasteMinimoTexto;
  final minimoAcento = v.altoContraste
      ? contrasteMinimoTexto
      : contrasteMinimoGrande;

  String? revisar(String que, Color color, Color fondo, double minimo) {
    final razon = razonContraste(color, fondo);
    if (razon >= minimo) return null;
    return '$que ${_hex(color)} sobre ${_hex(fondo)} da '
        '${razon.toStringAsFixed(2)}:1 (mínimo $minimo:1)';
  }

  final textos = {
    'texto': v.texto,
    'textoFuerte': v.textoFuerte,
    'textoTenue': v.textoTenue,
    'etiqueta': v.etiqueta,
  };
  final semaforo = {'exito': v.exito, 'alerta': v.alerta, 'peligro': v.peligro};

  // Fondos y paneles de vidrio en el peor caso.
  final fondos = <String, Color>{
    'fondo': v.fondo,
    if (v.fondoFin != null)
      for (final extremo in v.fondosExtremos.skip(1))
        'fondo extremo ${_hex(extremo)}': extremo,
  };
  final paneles = <String, Color>{
    'panel': v.panel,
    if (v.panelTranslucido != null)
      for (final extremo in v.fondosExtremos)
        'vidrio sobre ${_hex(extremo)}': v.panelSobre(extremo),
  };

  for (final MapEntry(key: donde, value: superficie) in {
    ...fondos,
    ...paneles,
  }.entries) {
    for (final MapEntry(key: que, value: color) in textos.entries) {
      final f = revisar('$que/$donde', color, superficie, minimo);
      if (f != null) yield f;
    }
  }
  for (final MapEntry(key: donde, value: superficie)
      in v.superficiesConSemaforo.entries) {
    // El 7:1 del alto contraste es sobre fondo y panel; las filas y el
    // encabezado se derivan de ellos y piden 4.5:1.
    final minimoAqui = donde == 'fondo' || donde == 'panel'
        ? minimo
        : contrasteMinimoTexto;
    for (final MapEntry(key: que, value: color) in semaforo.entries) {
      final f = revisar('$que/$donde', color, superficie, minimoAqui);
      if (f != null) yield f;
    }
  }
  for (final MapEntry(key: donde, value: panel) in paneles.entries) {
    final f = revisar('acento/$donde', v.acento, panel, contrasteMinimoTexto);
    if (f != null) yield f;
  }
  for (final MapEntry(key: donde, value: fondo) in fondos.entries) {
    final f = revisar('acento/$donde', v.acento, fondo, minimoAcento);
    if (f != null) yield f;
  }
  final f = revisar(
    'sobreAcento/acento',
    v.sobreAcento,
    v.acento,
    contrasteMinimoTexto,
  );
  if (f != null) yield f;
}

/// Si [v] llega a todos los mínimos de contraste ([fallosDeContraste]).
bool cumpleContrasteMinimo(ValoresDiseno v) => fallosDeContraste(v).isEmpty;

/// Si el [estilo] cumple el contraste mínimo de día y de noche. Solo estos
/// estilos se ofrecen a un módulo en «Elegir otro estilo».
bool estiloCumpleContraste(Estilo estilo) =>
    cumpleContrasteMinimo(estilo.dia) && cumpleContrasteMinimo(estilo.noche);
