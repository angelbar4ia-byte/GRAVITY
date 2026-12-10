/// Lectura de lo que se escribe en la hoja de captura del presupuesto de comida:
/// pesos a centavos y cantidades a milésimas, sin `double` (convención de
/// GRAVITY, fase-0 sección 4). Las reglas de rango son las del dominio; aquí
/// solo se entiende el texto.
library;

import 'package:alimentacion_dominio/alimentacion_dominio.dart' as dom;

/// Pesos escritos a mano a centavos: «28.5», «28,50», «$1,250.00», «1250».
/// `null` si no se entiende (vacío incluido). Hasta dos decimales y siete
/// dígitos de pesos; el cero se entiende como 0 (el dominio decide si vale).
int? pesosACentavos(String texto) {
  var t = texto.replaceAll(RegExp(r'[\s$]'), '');
  if (t.isEmpty) return null;
  // «1,250.50»: la coma separa miles. «28,50»: la coma es el punto decimal.
  if (RegExp(r'^\d{1,3}(,\d{3})+(\.\d{1,2})?$').hasMatch(t)) {
    t = t.replaceAll(',', '');
  } else if (RegExp(r'^\d+,\d{1,2}$').hasMatch(t)) {
    t = t.replaceAll(',', '.');
  }
  final m = RegExp(r'^(\d{1,7})(?:\.(\d{1,2}))?$').firstMatch(t);
  if (m == null) return null;
  final fraccion = m.group(2);
  return int.parse(m.group(1)!) * 100 +
      (fraccion == null ? 0 : int.parse(fraccion.padRight(2, '0')));
}

/// Cantidad escrita a mano a milésimas: «2», «0.75», «1,250». `null` si no se
/// entiende. Hasta tres decimales y cuatro dígitos enteros.
int? cantidadAMilesimas(String texto) {
  final t = texto.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.');
  final m = RegExp(r'^(\d{1,4})(?:\.(\d{1,3}))?$').firstMatch(t);
  if (m == null) return null;
  final fraccion = m.group(2);
  return int.parse(m.group(1)!) * dom.milesimasPorUnidad +
      (fraccion == null ? 0 : int.parse(fraccion.padRight(3, '0')));
}

/// El precio opcional del producto: vacío = sin precio (`null`); lo escrito
/// debe entenderse y valer de $0.01 a $100,000.00.
int? precioOpcional(String texto) {
  if (texto.trim().isEmpty) return null;
  final c = pesosACentavos(texto);
  if (c == null) {
    throw const dom.ErrorPresupuestoSimple(
      'Escribe el precio en pesos, con hasta dos decimales. Sin precio, '
      'déjalo vacío.',
    );
  }
  if (c < 1 || c > dom.maxPrecioUnitarioCentavos) {
    throw const dom.ErrorPresupuestoSimple(
      'El precio va de \$0.01 a \$100,000.00. Sin precio, déjalo vacío.',
    );
  }
  return c;
}

/// La cantidad: debe entenderse y valer de 0.001 a 9,999.999.
int cantidadObligatoria(String texto) {
  final c = cantidadAMilesimas(texto);
  if (c == null) {
    throw const dom.ErrorPresupuestoSimple(
      'Escribe la cantidad con hasta tres decimales, por ejemplo 2 o 0.75.',
    );
  }
  if (c < 1 || c > dom.maxCantidadMilesimas) {
    throw const dom.ErrorPresupuestoSimple(
      'La cantidad va de 0.001 a 9,999.999.',
    );
  }
  return c;
}

/// El monto semanal: obligatorio, mayor que cero y de hasta $1,000,000.00.
int montoObligatorio(String texto) {
  final c = pesosACentavos(texto);
  if (c == null) {
    throw const dom.ErrorPresupuestoSimple(
      'Escribe el monto en pesos, con hasta dos decimales.',
    );
  }
  if (c < 1 || c > dom.maxMontoSemanalCentavos) {
    throw const dom.ErrorPresupuestoSimple(
      'El monto semanal va de \$0.01 a \$1,000,000.00.',
    );
  }
  return c;
}

/// Centavos como texto editable, sin signo ni separador de miles: 2850 → «28.50».
String centavosAEditable(int centavos) {
  final pesos = centavos ~/ 100;
  final resto = (centavos % 100).toString().padLeft(2, '0');
  return '$pesos.$resto';
}

/// El umbral de «Ya casi» escrito como porcentaje del monto: «10», «7.5»,
/// «12,25 %». Vacío = `null` (no se manda: el servidor hereda el del monto
/// anterior, o 10 % la primera vez). Va de 0 % a 50 %, con hasta dos decimales,
/// y se entiende en **puntos base** (10 % = 1000), sin `double`.
int? umbralOpcional(String texto) {
  final t = texto.replaceAll(RegExp(r'[\s%]'), '').replaceAll(',', '.');
  if (t.isEmpty) return null;
  final m = RegExp(r'^(\d{1,2})(?:\.(\d{1,2}))?$').firstMatch(t);
  final fraccion = m?.group(2);
  final pb = m == null
      ? null
      : int.parse(m.group(1)!) * 100 +
            (fraccion == null ? 0 : int.parse(fraccion.padRight(2, '0')));
  if (pb == null || pb > dom.maxUmbralCercaPuntosBase) {
    throw const dom.ErrorPresupuestoSimple(
      'El umbral de «Ya casi» va de 0 % a 50 % del monto, por ejemplo 10 o '
      '7.5. Vacío deja el de siempre.',
    );
  }
  return pb;
}

/// Puntos base como porcentaje editable, sin ceros de sobra: 1000 → «10»,
/// 750 → «7.5», 1225 → «12.25».
String puntosBaseAPorcentaje(int puntosBase) {
  final enteros = puntosBase ~/ 100;
  final resto = puntosBase % 100;
  if (resto == 0) return '$enteros';
  final dec = resto.toString().padLeft(2, '0').replaceAll(RegExp(r'0+$'), '');
  return '$enteros.$dec';
}
