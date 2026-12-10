/// El texto de un PDF con posiciones (Fase 8, 4.2): páginas, líneas y
/// fragmentos con coordenadas. Es lo único que el dominio sabe de un PDF: el
/// extractor de la librería (en la app) entrega un [DocumentoDeTexto] y aquí
/// termina su trabajo. Se prueba con textos armados a mano, sin PDF.
///
/// **Coordenadas:** `x` crece hacia la derecha y `y` hacia **abajo** (la parte
/// de arriba de la página es `y = 0`), en puntos. El extractor convierte desde
/// el sistema del PDF (donde `y` crece hacia arriba) antes de entregar.
library;

import 'errores.dart';
import 'normalizar_texto.dart';

/// Topes del texto extraído (sección 5 de la especificación). Son los valores
/// propuestos; la prueba de piso (F0) con el PDF real los confirma.
abstract final class TopesDeTexto {
  static const int paginas = 30;
  static const int caracteresPorPagina = 60000;
  static const int caracteresTotales = 400000;
  static const int fragmentosPorPagina = 20000;
  static const int lineasTotales = 6000;
  static const int caracteresPorFragmento = 1000;

  /// Menos caracteres que esto en total: el PDF es una imagen (sección 8.3).
  static const int minimoParaTenerTexto = 200;
}

/// Un pedazo de texto con su posición: `x`, `y` (esquina izquierda de la línea
/// base) y `ancho`, todos en puntos. Si el extractor no sabe el ancho, se
/// estima en 5 puntos por carácter.
class FragmentoDeTexto {
  final String texto;
  final double x;
  final double y;
  final double ancho;

  FragmentoDeTexto(
    this.texto, {
    required this.x,
    required this.y,
    double? ancho,
  }) : ancho = ancho ?? texto.length * 5.0;

  /// Derecha del fragmento.
  double get xFinal => x + ancho;

  /// Texto normalizado ([normalizarTexto]).
  late final String normalizado = normalizarTexto(texto);

  /// Para comparar etiquetas: normalizado y sin los dos puntos finales.
  late final String paraEtiqueta = normalizarEtiqueta(texto);

  @override
  String toString() => 'FragmentoDeTexto(${texto.length} caracteres)';
}

/// Una línea de una página: fragmentos de la misma altura (con tolerancia),
/// ordenados de izquierda a derecha.
class LineaDeTexto {
  final int pagina;

  /// Posición de la línea dentro de su página (0 = la de arriba).
  final int indice;
  final double y;
  final List<FragmentoDeTexto> fragmentos;

  LineaDeTexto({
    required this.pagina,
    required this.indice,
    required this.y,
    required List<FragmentoDeTexto> fragmentos,
  }) : fragmentos = List.unmodifiable(fragmentos);

  /// Los fragmentos unidos con un espacio.
  late final String texto = fragmentos.map((f) => f.texto).join(' ');

  late final String normalizado = normalizarTexto(texto);

  @override
  String toString() =>
      'LineaDeTexto(pagina $pagina, ${fragmentos.length} fragmentos)';
}

class PaginaDeTexto {
  final int indice;
  final List<LineaDeTexto> lineas;
  final int caracteres;
  final int fragmentos;

  PaginaDeTexto({
    required this.indice,
    required List<LineaDeTexto> lineas,
    required this.caracteres,
    required this.fragmentos,
  }) : lineas = List.unmodifiable(lineas);
}

/// El texto de todo el PDF, ya partido en páginas y líneas.
class DocumentoDeTexto {
  final List<PaginaDeTexto> paginas;

  DocumentoDeTexto._(List<PaginaDeTexto> paginas)
    : paginas = List.unmodifiable(paginas);

  /// Todas las líneas, página por página, de arriba abajo.
  late final List<LineaDeTexto> lineas = List.unmodifiable([
    for (final p in paginas) ...p.lineas,
  ]);

  int get totalCaracteres => paginas.fold(0, (s, p) => s + p.caracteres);

  /// `true` si el texto es casi nulo (< 200 caracteres): un PDF imagen.
  bool get parecePdfImagen =>
      totalCaracteres < TopesDeTexto.minimoParaTenerTexto;

  /// Arma el documento desde los fragmentos de cada página, **en cualquier
  /// orden de lectura**: las líneas se arman por la coordenada vertical, con
  /// [toleranciaVertical] puntos, y dentro de cada línea por la horizontal.
  ///
  /// Aplica los topes de [TopesDeTexto]: demasiadas páginas
  /// (`demasiadas_paginas`), demasiado texto o fragmentos (`texto_demasiado_grande`)
  /// y coordenadas no finitas (`texto_invalido`). Los fragmentos en blanco se
  /// descartan.
  factory DocumentoDeTexto.desdeFragmentos(
    List<List<FragmentoDeTexto>> fragmentosPorPagina, {
    double toleranciaVertical = 3,
  }) {
    if (fragmentosPorPagina.length > TopesDeTexto.paginas) {
      throw const ErrorEstadoCuenta(CodigosEstadoCuenta.demasiadasPaginas);
    }
    final paginas = <PaginaDeTexto>[];
    var totalCaracteres = 0;
    var totalLineas = 0;
    for (var p = 0; p < fragmentosPorPagina.length; p++) {
      final entrada = fragmentosPorPagina[p];
      if (entrada.length > TopesDeTexto.fragmentosPorPagina) {
        throw const ErrorEstadoCuenta(CodigosEstadoCuenta.textoDemasiadoGrande);
      }
      var caracteres = 0;
      final utiles = <FragmentoDeTexto>[];
      for (final f in entrada) {
        if (!f.x.isFinite ||
            !f.y.isFinite ||
            !f.ancho.isFinite ||
            f.ancho < 0) {
          throw const ErrorEstadoCuenta(CodigosEstadoCuenta.textoInvalido);
        }
        if (f.texto.length > TopesDeTexto.caracteresPorFragmento) {
          throw const ErrorEstadoCuenta(
            CodigosEstadoCuenta.textoDemasiadoGrande,
          );
        }
        if (f.texto.trim().isEmpty) continue;
        caracteres += f.texto.length;
        if (caracteres > TopesDeTexto.caracteresPorPagina) {
          throw const ErrorEstadoCuenta(
            CodigosEstadoCuenta.textoDemasiadoGrande,
          );
        }
        utiles.add(f);
      }
      totalCaracteres += caracteres;
      if (totalCaracteres > TopesDeTexto.caracteresTotales) {
        throw const ErrorEstadoCuenta(CodigosEstadoCuenta.textoDemasiadoGrande);
      }
      final lineas = _armarLineas(utiles, p, toleranciaVertical);
      totalLineas += lineas.length;
      if (totalLineas > TopesDeTexto.lineasTotales) {
        throw const ErrorEstadoCuenta(CodigosEstadoCuenta.textoDemasiadoGrande);
      }
      paginas.add(
        PaginaDeTexto(
          indice: p,
          lineas: lineas,
          caracteres: caracteres,
          fragmentos: utiles.length,
        ),
      );
    }
    return DocumentoDeTexto._(paginas);
  }

  @override
  String toString() =>
      'DocumentoDeTexto(${paginas.length} páginas, ${lineas.length} líneas)';
}

List<LineaDeTexto> _armarLineas(
  List<FragmentoDeTexto> fragmentos,
  int pagina,
  double tolerancia,
) {
  final porAltura = [...fragmentos]
    ..sort((a, b) {
      final c = a.y.compareTo(b.y);
      return c != 0 ? c : a.x.compareTo(b.x);
    });
  final grupos = <List<FragmentoDeTexto>>[];
  var sumaY = 0.0;
  for (final f in porAltura) {
    if (grupos.isNotEmpty &&
        (f.y - sumaY / grupos.last.length).abs() <= tolerancia) {
      grupos.last.add(f);
      sumaY += f.y;
    } else {
      grupos.add([f]);
      sumaY = f.y;
    }
  }
  return [
    for (var i = 0; i < grupos.length; i++)
      LineaDeTexto(
        pagina: pagina,
        indice: i,
        y: grupos[i].fold(0.0, (s, f) => s + f.y) / grupos[i].length,
        fragmentos: [...grupos[i]]..sort((a, b) => a.x.compareTo(b.x)),
      ),
  ];
}
