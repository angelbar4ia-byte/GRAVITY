/// Segmentador: una frase con varios movimientos → un segmento por monto
/// (spec fase-8 registro por voz, 4.5).
///
/// - La «y» dentro de un número («cuarenta y cinco») no corta: el normalizador
///   ya consumió el monto entero.
/// - Cada monto abre un segmento; su **concepto** viene después del monto
///   («cien de gasolina») o antes («leche cuarenta y cinco»), según la
///   **primera pareja**.
/// - Los separadores («y», «luego», «después», «también», «más», una coma) solo
///   cuentan donde lo que sigue tiene otro monto.
/// - Un atributo (cuenta, fecha, quién pagó) dicho **una vez** antes del primer
///   monto o al final se comparte con todos los segmentos que no traen el suyo.
/// - «súper: …» o «en X …» con varios montos es un **ticket**: las
///   líneas comparten `grupoId`.
/// - Hasta 8 movimientos por frase.
library;

import 'lexico.dart';
import 'numeros_hablados.dart';
import 'tokens_voz.dart';

/// Un movimiento dentro de la frase.
class Segmento {
  const Segmento({
    required this.indice,
    required this.monto,
    required this.concepto,
    required this.conceptoDeLadoOpuesto,
  });

  final int indice;
  final ResultadoNumero monto;

  /// Índices de las palabras del concepto (sin separadores, verbos ni
  /// relleno).
  final List<int> concepto;

  /// `true` si el concepto no venía en el orden de la primera pareja (4.5).
  final bool conceptoDeLadoOpuesto;

  @override
  String toString() => 'Segmento';
}

/// El resultado de partir la frase.
class Segmentacion {
  const Segmentacion({
    required this.segmentos,
    required this.esTicket,
    required this.conceptoAntes,
    required this.encabezado,
    required this.inicios,
    required this.fines,
  });

  final List<Segmento> segmentos;

  /// Varias líneas de un mismo ticket.
  final bool esTicket;

  /// Orden «concepto + monto» (de la primera pareja).
  final bool conceptoAntes;

  /// Palabras del encabezado de un ticket («súper», «en Soriana»).
  final List<int> encabezado;
  final List<int> inicios;
  final List<int> fines;

  /// A qué segmento pertenece lo que está en la posición [p] de la frase;
  /// `null` si es compartido (antes del primer monto o al final) o si la frase
  /// es un ticket.
  int? duenoDe(int p) {
    if (esTicket || segmentos.isEmpty) return null;
    if (p < inicios.first) return null;
    if (conceptoAntes) {
      if (p >= fines.last) return null;
      for (var i = 0; i < segmentos.length; i++) {
        if (p < fines[i]) return i;
      }
      return null;
    }
    if (p >= inicios.last) return null;
    for (var i = segmentos.length - 1; i >= 0; i--) {
      if (p >= inicios[i]) return i;
    }
    return null;
  }

  @override
  String toString() => 'Segmentacion(${segmentos.length})';
}

bool _cuenta(String n) =>
    !separadores.contains(n) &&
    !palabrasDeRelleno.contains(n) &&
    !verbosDeGasto.contains(n) &&
    !verbosDeIngreso.contains(n) &&
    !esPalabraDeNumero(n);

/// Parte la frase en segmentos. [consumidos] son las palabras que ya son
/// cuenta, fecha o persona. [esEncabezado] dice si unas palabras son un
/// comercio o una tienda genérica (abre un ticket).
Segmentacion segmentar(
  List<TokenVoz> tokens,
  List<ResultadoNumero> montos,
  Set<int> consumidos, {
  required bool Function(List<String> palabras) esEncabezado,
}) {
  final t = normalizadosDe(tokens);
  final enMonto = <int>{
    for (final m in montos)
      for (var i = m.rango.inicio; i < m.rango.fin; i++) i,
  };
  List<int> contenido(int desde, int hasta) => [
    for (var i = desde; i < hasta; i++)
      if (!consumidos.contains(i) && !enMonto.contains(i) && _cuenta(t[i])) i,
  ];
  final inicios = [for (final m in montos) m.rango.inicio];
  final fines = [for (final m in montos) m.rango.fin];
  if (montos.isEmpty) {
    return Segmentacion(
      segmentos: const [],
      esTicket: false,
      conceptoAntes: false,
      encabezado: const [],
      inicios: inicios,
      fines: fines,
    );
  }
  final preambulo = contenido(0, inicios.first);

  // ¿Es un ticket? Dos o más montos y un encabezado: «súper: …» o «en X …».
  var esTicket = false;
  var encabezado = <int>[];
  if (montos.length >= 2) {
    final dosPuntos = [
      for (var i = 0; i < inicios.first; i++)
        if (t[i] == ':') i,
    ];
    if (dosPuntos.isNotEmpty) {
      encabezado = contenido(0, dosPuntos.first);
      esTicket = true;
    } else {
      final en = [
        for (var i = 0; i < inicios.first; i++)
          if (t[i] == 'en' && !consumidos.contains(i)) i,
      ];
      if (en.isNotEmpty) {
        final cand = contenido(en.first + 1, inicios.first);
        if (cand.isNotEmpty && esEncabezado([for (final i in cand) t[i]])) {
          encabezado = cand;
          esTicket = true;
        }
      }
    }
  }
  final conceptoAntes = !esTicket && preambulo.isNotEmpty;

  final segmentos = <Segmento>[];
  for (var i = 0; i < montos.length; i++) {
    List<int> principal;
    List<int> opuesto;
    if (conceptoAntes) {
      principal = i == 0 ? preambulo : contenido(fines[i - 1], inicios[i]);
      opuesto = contenido(
        fines[i],
        i + 1 < montos.length ? inicios[i + 1] : t.length,
      );
      if (i == montos.length - 1) opuesto = const [];
    } else {
      principal = contenido(
        fines[i],
        i + 1 < montos.length ? inicios[i + 1] : t.length,
      );
      opuesto = const [];
    }
    segmentos.add(
      Segmento(
        indice: i,
        monto: montos[i],
        concepto: principal,
        conceptoDeLadoOpuesto: principal.isEmpty && opuesto.isNotEmpty,
      ),
    );
  }
  return Segmentacion(
    segmentos: segmentos,
    esTicket: esTicket,
    conceptoAntes: conceptoAntes,
    encabezado: encabezado,
    inicios: inicios,
    fines: fines,
  );
}
