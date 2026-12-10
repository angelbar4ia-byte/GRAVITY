/// Dinero en centavos y cantidades en milésimas, con la regla de redondeo R1
/// de Finanzas (al centavo más cercano; los medios se alejan de cero).
///
/// Convención de GRAVITY (fase-0, sección 4): el dinero se guarda como
/// **enteros en centavos** (`int`), nunca `double`. Moneda MXN. Las cantidades
/// de un producto van en **milésimas** (1 unidad = 1000) por la misma razón.
///
/// Este archivo repite la regla de `finanzas_dominio` a propósito: los
/// paquetes de dominio no dependen unos de otros.
library;

/// Milésimas que tiene una unidad entera.
const int milesimasPorUnidad = 1000;

/// Precio unitario máximo de un producto: $100,000.00.
const int maxPrecioUnitarioCentavos = 10000000;

/// Cantidad máxima de un producto: 9,999.999.
const int maxCantidadMilesimas = 9999999;

/// Divide [numerador] entre [denominador] con la regla R1 (al entero más
/// cercano; los medios se alejan de cero).
int dividirRedondeando(int numerador, int denominador) {
  if (denominador == 0) {
    throw ArgumentError.value(denominador, 'denominador', 'no puede ser cero');
  }
  var n = numerador;
  var d = denominador;
  if (d < 0) {
    n = -n;
    d = -d;
  }
  final cociente = n ~/ d; // trunca hacia cero
  final resto = n.remainder(d); // mismo signo que n
  if (resto.abs() * 2 >= d) {
    return n >= 0 ? cociente + 1 : cociente - 1;
  }
  return cociente;
}

/// Total de un renglón: `precio unitario × cantidad`, redondeado una sola vez
/// al centavo (R1).
///
/// `totalDeRenglon(3200, 750)` = 0.750 × $32.00 = 2400.
/// `totalDeRenglon(8990, 1250)` = 1.250 × $89.90 = 11237.5, que sube a 11238.
int totalDeRenglon(int precioUnitarioCentavos, int cantidadMilesimas) =>
    dividirRedondeando(
      precioUnitarioCentavos * cantidadMilesimas,
      milesimasPorUnidad,
    );

/// Cantidad en texto sin ceros de sobra: 2000 → «2», 750 → «0.75»,
/// 1250 → «1.25», 1 → «0.001». Para leer en pantalla o en voz (la cantidad no
/// es dinero).
String cantidadATexto(int milesimas) {
  final signo = milesimas < 0 ? '-' : '';
  final m = milesimas.abs();
  final entero = m ~/ milesimasPorUnidad;
  final frac = (m % milesimasPorUnidad).toString().padLeft(3, '0');
  final fracRecortada = frac.replaceFirst(RegExp(r'0+$'), '');
  return fracRecortada.isEmpty
      ? '$signo$entero'
      : '$signo$entero.$fracRecortada';
}
