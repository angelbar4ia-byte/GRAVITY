/// Arma los **fragmentos con posición** (`FragmentoDeTexto`) a partir del texto
/// de una página y la caja de cada carácter, como las entrega una librería de
/// PDF. Es Dart puro y **no importa ninguna librería de PDF**: el adaptador le
/// pasa sus cajas ya convertidas a [CajaDeCaracter], y aquí se prueba sin
/// PDF (Fase 8, 4.2).
///
/// **Orientación.** El PDF mide `y` **hacia arriba** desde el borde de abajo de
/// la página; el dominio (`DocumentoDeTexto`) espera `y` **hacia abajo** desde
/// el borde de arriba. La conversión es `y = alturaDePagina − yDelPdf` y vive
/// aquí.
///
/// **Qué es un fragmento.** Un trozo de texto de **una sola línea** sin huecos
/// grandes: «Total a pagar» es un fragmento; el importe de la derecha, otro.
/// Se corta en un salto de línea, en un cambio de altura o en un hueco
/// horizontal mayor que [separacionMaxima] (una columna distinta). Los espacios
/// de dentro de una frase se conservan como un espacio.
///
/// **`y` de un fragmento** es la **mediana** del centro vertical de sus
/// letras y dígitos (no la línea base, y sin contar la puntuación): las cajas
/// de las letras con rabito (g, y, p) llegan más abajo que las demás y la
/// mediana evita que una palabra con rabito quede «más abajo» que su vecina. El dominio compara líneas con una
/// tolerancia de 3 pt.
///
/// **Ancho.** Si la caja del fragmento no tiene ancho, se entrega `null` y el
/// dominio lo estima (5 pt por carácter).
///
/// Los umbrales **no están calibrados con un estado real** (F0 del dueño en su
/// laptop): salen de la altura de los propios caracteres.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart'
    show CodigosEstadoCuenta, ErrorEstadoCuenta, FragmentoDeTexto;

/// La caja de un carácter en coordenadas del PDF: `y` crece hacia **arriba**,
/// [arriba] ≥ [abajo], [derecha] ≥ [izquierda]. Puntos.
class CajaDeCaracter {
  const CajaDeCaracter(this.izquierda, this.arriba, this.derecha, this.abajo);

  final double izquierda;
  final double arriba;
  final double derecha;
  final double abajo;

  double get ancho => derecha - izquierda;
  double get alto => arriba - abajo;
  double get centroY => (arriba + abajo) / 2;

  /// Una caja sin tamaño ni posición útil (carácter generado por la librería).
  bool get sinGeometria =>
      !izquierda.isFinite ||
      !arriba.isFinite ||
      !derecha.isFinite ||
      !abajo.isFinite ||
      (ancho <= 0 && alto <= 0);
}

/// Todos los umbrales son múltiplos de la **altura de referencia** de la página
/// (el percentil 85 de la altura de las cajas de letras y dígitos, que es la de
/// las mayúsculas y los números: unos 0.72 del tamaño de la letra). Se mide
/// con la propia página porque PDFium entrega la caja **ajustada al dibujo de
/// cada letra** (una «a» mide menos que una «T», un punto casi nada): la
/// altura de cada letra por separado no sirve para decidir nada.
///
/// Un hueco mayor que esto empieza otra columna (una frase normal solo tiene
/// espacios de ~0.35 de la altura de referencia).
const double separacionEnAlturas = 1.2;

/// Un hueco mayor que esto sin un espacio escrito entre las letras es un
/// espacio (las letras vecinas se separan menos de 0.15 por el diseño de la
/// letra).
const double espacioEnAlturas = 0.4;

/// Un cambio de altura mayor que esto es otra línea.
const double saltoDeLineaEnAlturas = 1.0;

/// Altura de referencia cuando la página no tiene letras que medir.
const double alturaPorOmision = 7;

bool _esBlanco(int c) =>
    c == 0x20 ||
    c == 0x09 ||
    c == 0xA0 ||
    (c >= 0x2000 && c <= 0x200A) ||
    c == 0x202F ||
    c == 0x3000;

bool _esSaltoDeLinea(int c) =>
    c == 0x0A ||
    c == 0x0D ||
    c == 0x0B ||
    c == 0x0C ||
    c == 0x2028 ||
    c == 0x2029 ||
    c == 0x85;

/// Caracteres que la librería inventa o que no se ven (se saltan).
bool _esInvisible(int c) =>
    c == 0xFFFE ||
    c == 0xFFFF ||
    c == 0x200B ||
    c == 0x200C ||
    c == 0x200D ||
    c == 0xFEFF ||
    (c < 0x20) ||
    (c >= 0x7F && c < 0xA0);

/// Letras y dígitos (también acentuados): los que miden la altura de una línea.
bool _esAlfanumerico(int c) =>
    (c >= 0x30 && c <= 0x39) ||
    (c >= 0x41 && c <= 0x5A) ||
    (c >= 0x61 && c <= 0x7A) ||
    (c >= 0xC0 && c <= 0x24F && c != 0xD7 && c != 0xF7);

/// La altura de referencia de la página: percentil 85 de la altura de las
/// cajas de letras y dígitos con altura útil.
double alturaDeReferencia(List<int> codigos, List<CajaDeCaracter> cajas) {
  final altos = <double>[];
  for (var i = 0; i < codigos.length; i++) {
    if (!_esAlfanumerico(codigos[i])) continue;
    final a = cajas[i].alto;
    if (a.isFinite && a > 0.5) altos.add(a);
  }
  if (altos.isEmpty) return alturaPorOmision;
  altos.sort();
  return altos[((altos.length - 1) * 0.85).floor()];
}

class _Acumulado {
  final StringBuffer texto = StringBuffer();
  final List<double> centros = [];
  final List<double> centrosDePuntuacion = [];
  double izquierda = double.infinity;
  double derecha = -double.infinity;
  int caracteres = 0;
}

/// Arma los fragmentos de una página.
///
/// [texto] y [cajas] van en paralelo **por carácter Unicode** (un punto de
/// código por caja). Si no cuadran en número, lanza `texto_invalido`.
/// [alturaDePagina] es la altura de la página en puntos (la que se resta).
List<FragmentoDeTexto> armarFragmentos({
  required String texto,
  required List<CajaDeCaracter> cajas,
  required double alturaDePagina,
}) {
  final codigos = texto.runes.toList(growable: false);
  if (codigos.length != cajas.length || !alturaDePagina.isFinite) {
    throw const ErrorEstadoCuenta(CodigosEstadoCuenta.textoInvalido);
  }
  final h = alturaDeReferencia(codigos, cajas);

  final fragmentos = <FragmentoDeTexto>[];
  _Acumulado? actual;
  var previoBlanco = false;
  double derechaPrevia = 0;
  double centroPrevio = 0;

  void cerrar() {
    final a = actual;
    actual = null;
    previoBlanco = false;
    if (a == null || a.caracteres == 0) return;
    // La `y` sale de las letras y dígitos; solo si no hay, de la puntuación.
    final centros = [...(a.centros.isEmpty ? a.centrosDePuntuacion : a.centros)]
      ..sort();
    if (centros.isEmpty) return;
    final mediana = centros[centros.length ~/ 2];
    final ancho = a.derecha - a.izquierda;
    fragmentos.add(
      FragmentoDeTexto(
        a.texto.toString(),
        x: a.izquierda,
        y: alturaDePagina - mediana,
        ancho: ancho > 0 ? ancho : null,
      ),
    );
  }

  for (var i = 0; i < codigos.length; i++) {
    final c = codigos[i];
    if (_esSaltoDeLinea(c)) {
      cerrar();
      continue;
    }
    if (_esBlanco(c)) {
      previoBlanco = true;
      continue;
    }
    if (_esInvisible(c)) continue;

    final caja = cajas[i];
    if (caja.sinGeometria) {
      // Sin posición no se puede ubicar: se pega al fragmento en curso (si lo
      // hay) y no mueve su geometría; si no hay fragmento, se descarta.
      final a = actual;
      if (a != null) {
        if (previoBlanco) a.texto.write(' ');
        a.texto.writeCharCode(c);
        a.caracteres++;
        previoBlanco = false;
      }
      continue;
    }

    var nuevo = actual == null;
    if (!nuevo) {
      final saltoVertical =
          (caja.centroY - centroPrevio).abs() > h * saltoDeLineaEnAlturas;
      final hueco = caja.izquierda - derechaPrevia;
      if (saltoVertical || hueco > h * separacionEnAlturas || hueco < -h) {
        nuevo = true;
      }
    }

    if (nuevo) {
      cerrar();
      actual = _Acumulado();
    } else if (previoBlanco ||
        (caja.izquierda - derechaPrevia) > h * espacioEnAlturas) {
      actual!.texto.write(' ');
    }

    final a = actual!;
    a.texto.writeCharCode(c);
    a.caracteres++;
    (_esAlfanumerico(c) ? a.centros : a.centrosDePuntuacion).add(caja.centroY);
    if (caja.izquierda < a.izquierda) a.izquierda = caja.izquierda;
    if (caja.derecha > a.derecha) a.derecha = caja.derecha;
    previoBlanco = false;
    derechaPrevia = caja.derecha;
    // El centro de la línea (no el del último carácter, que puede ser un punto
    // o una letra con rabito): el de las letras y dígitos, si ya hay.
    centroPrevio = _esAlfanumerico(c)
        ? caja.centroY
        : (a.centros.isEmpty ? caja.centroY : a.centros.last);
  }
  cerrar();
  return fragmentos;
}
