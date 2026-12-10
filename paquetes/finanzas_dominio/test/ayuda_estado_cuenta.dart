/// Ayuda de las pruebas del lector de estados de cuenta en PDF (Fase 8, F0 y
/// F1). Arma a mano el [DocumentoDeTexto] del estado ficticio «Banco Ejemplo,
/// tarjeta, plantilla @1» (sección 10.1) con posiciones x/y, **sin PDF y sin
/// librería**.
///
/// Todo es **inventado**: «Banco Ejemplo», cuenta terminación 0000, un titular,
/// un domicilio y un RFC de mentira. Ninguna cifra sale de un estado real.
library;

import 'dart:math';

import 'package:finanzas_dominio/finanzas_dominio.dart';

/// Datos personales INVENTADOS que el PDF ficticio imprime y que **no deben**
/// aparecer en nada que el lector entregue (R5).
const titularInventado = 'Persona Ejemplo Prueba';
const domicilioInventado = 'Calle Inventada 123, Colonia Ficticia';
const rfcInventado = 'EJEM000101AAA';
const cuentaCompletaInventada = '1234 5678 9012 0000';

/// Importes del estado ficticio, en centavos (sección 10.1).
const Map<String, int> importesDelFicticio = {
  'saldo_anterior': 800000,
  'pagos': 300000,
  'ajustes': 10000,
  'compras': 250000,
  'retiros': 0,
  'mensualidades': 100000,
  'subtotal': 840000,
  'comisiones': 30000,
  'intereses': 20000,
  'iva': 8000,
  'saldo_total': 898000,
  'total_a_pagar': 898000,
  'pago_minimo': 45000,
  'pago_minimo_msi': 145000,
  'limite_credito': 3000000,
  'rest': 660000,
  'cargos_b1': 58000,
  'util': 1558000,
  'disp': 1442000,
  'saldo_promedio': 790000,
  'pago_12': 85000,
};

/// Textos del estado ficticio que no son importes.
const Map<String, String> textosDelFicticio = {
  'periodo': '15-DIC-2026 al 14-ENE-2027',
  'fecha_corte': '14-ENE-2027',
  'fecha_limite': '03-FEB-2027',
  'cat': '78.4 %',
  'tasa_ordinaria': '52.00 %',
  'tasa_moratoria': '78.00 %',
  'meses_minimo': '38 meses',
  'cuenta': cuentaCompletaInventada,
  'moneda': 'Pesos mexicanos',
};

/// `1,234.56`, `-1,234.56`.
String formatoImporte(int centavos) {
  final abs = centavos.abs();
  final enteros = (abs ~/ 100).toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (m) => ',',
  );
  final decimales = (abs % 100).toString().padLeft(2, '0');
  return '${centavos < 0 ? '-' : ''}$enteros.$decimales';
}

double _ancho(String t) => t.length * 5.0;

/// Arma el estado ficticio.
///
/// - [importes]: sustituye importes (en centavos) por clave. Las claves
///   `pagos_diferidos` y `base_intereses` agregan una fila que el ficticio no
///   trae.
/// - [textos]: sustituye el texto impreso de un valor por clave (para
///   importes mal formados, fechas distintas…).
/// - [sinFila]: quita la fila completa (etiqueta y valor) de esas claves.
/// - [renombres]: cambia el texto de una etiqueta o frase ancla por clave
///   (`a_emisor`, `a_producto`, `h_b1`…`h_b5`, o la clave de la fila).
/// - [barajar]: entrega los fragmentos de cada página en otro orden de lectura.
/// - [tipografiaRara]: mayúsculas, sin tildes, NBSP y espacios dobles en las
///   etiquetas.
/// - [paginaDosConOtraCuenta]: la segunda página trae otro número de cuenta.
DocumentoDeTexto armarEstadoFicticio({
  Map<String, int> importes = const {},
  Map<String, String> textos = const {},
  Set<String> sinFila = const {},
  Map<String, String> renombres = const {},
  bool barajar = false,
  bool tipografiaRara = false,
  String? cuentaPaginaDos,
  String? monedaTexto,
  bool sinMoneda = false,
}) {
  final valores = <String, String>{
    for (final e in importesDelFicticio.entries) e.key: formatoImporte(e.value),
    ...textosDelFicticio,
    for (final e in importes.entries) e.key: formatoImporte(e.value),
    ...textos,
  };
  if (monedaTexto != null) valores['moneda'] = monedaTexto;

  var contador = 0;
  String etiqueta(String clave, String original) {
    final t = renombres[clave] ?? original;
    if (!tipografiaRara) return t;
    contador++;
    return switch (contador % 3) {
      0 => t.toUpperCase().replaceAll(' ', ' '),
      1 =>
        t
            .replaceAll('í', 'i')
            .replaceAll('é', 'e')
            .replaceAll('ó', 'o')
            .replaceAll('á', 'a')
            .replaceAll(' ', '  '),
      _ => t.toLowerCase(),
    };
  }

  final p1 = <FragmentoDeTexto>[];
  final p2 = <FragmentoDeTexto>[];
  var y = 40.0;
  var pagina = p1;

  void linea(List<FragmentoDeTexto> fr) {
    pagina.addAll(fr);
    y += 16;
  }

  FragmentoDeTexto frag(String t, double x, [double? dy]) =>
      FragmentoDeTexto(t, x: x, y: y + (dy ?? 0), ancho: _ancho(t));

  /// Etiqueta a la izquierda y valor pegado a la derecha (con o sin `$`).
  void fila(String clave, String texto, {bool pesos = false}) {
    if (sinFila.contains(clave) || !valores.containsKey(clave)) return;
    final valor = valores[clave]!;
    final fr = [frag(etiqueta(clave, texto), 40)];
    final fin = 560.0;
    if (pesos) {
      fr.add(frag(valor, fin - _ancho(valor)));
      fr.add(frag(r'$', fin - _ancho(valor) - 12));
    } else {
      fr.add(frag(valor, fin - _ancho(valor)));
    }
    linea(fr);
  }

  void ancla(String clave, String texto, {double x = 40}) {
    if (sinFila.contains(clave)) return;
    linea([frag(etiqueta(clave, texto), x)]);
  }

  // Cabecera (con datos personales inventados que NO deben salir).
  linea([
    if (!sinFila.contains('a_emisor'))
      frag(etiqueta('a_emisor', 'BANCO EJEMPLO'), 40),
    frag('Página 1 de 2', 480),
  ]);
  ancla('a_producto', 'Estado de cuenta de tarjeta de crédito');
  linea([frag('Titular', 40), frag(titularInventado, 140)]);
  linea([frag('Domicilio', 40), frag(domicilioInventado, 140)]);
  linea([frag('RFC', 40), frag(rfcInventado, 140)]);
  if (!sinFila.contains('cuenta')) {
    linea([
      frag(etiqueta('cuenta', 'Número de cuenta'), 40),
      frag(valores['cuenta']!, 140),
    ]);
  }
  if (!sinMoneda && !sinFila.contains('moneda')) {
    linea([
      frag(etiqueta('moneda', 'Moneda'), 40),
      frag(valores['moneda']!, 140),
    ]);
  }
  y += 14;

  // B1
  ancla('h_b1', 'Resumen de pago y línea de crédito');
  // Rejilla: etiqueta arriba y valor justo debajo, en la misma columna.
  void rejilla(String clave, String texto, double x) {
    if (sinFila.contains(clave)) return;
    pagina.add(frag(etiqueta(clave, texto), x));
    pagina.add(frag(valores[clave]!, x, 14));
  }

  rejilla('periodo', 'Periodo', 40);
  rejilla('fecha_corte', 'Fecha de corte', 250);
  rejilla('fecha_limite', 'Fecha límite de pago', 400);
  y += 36;
  fila('total_a_pagar', 'Total a pagar', pesos: true);
  fila('pago_minimo', 'Pago mínimo', pesos: true);
  fila(
    'pago_minimo_msi',
    'Pago mínimo más mensualidades sin intereses',
    pesos: true,
  );
  fila('limite_credito', 'Límite de crédito', pesos: true);
  fila('rest', 'Saldo restante de compras a meses', pesos: true);
  fila('pagos_diferidos', 'Pagos diferidos', pesos: true);
  fila('cargos_b1', 'Intereses, comisiones e IVA', pesos: true);
  fila('util', 'Saldo utilizado', pesos: true);
  fila('disp', 'Límite disponible', pesos: true);
  y += 14;

  // B2
  ancla('h_b2', 'Resumen de movimientos');
  fila('saldo_anterior', 'Saldo anterior');
  fila('pagos', 'Pagos');
  fila('ajustes', 'Ajustes');
  fila('compras', 'Compras');
  fila('retiros', 'Retiros');
  fila('mensualidades', 'Mensualidades de compras a meses');
  fila('subtotal', 'Subtotal');
  fila('comisiones', 'Comisiones');
  fila('intereses', 'Intereses ordinarios');
  fila('iva', 'IVA');
  fila('saldo_total', 'Saldo total');

  // Página 2: encabezado repetido, B3, B4 y B5.
  pagina = p2;
  y = 40;
  if (!sinFila.contains('a_emisor')) {
    linea([
      frag(renombres['a_emisor'] ?? 'BANCO EJEMPLO', 40),
      frag('Página 2 de 2', 480),
    ]);
  }
  linea([
    frag('Número de cuenta', 40),
    frag(cuentaPaginaDos ?? valores['cuenta']!, 140),
  ]);
  y += 14;
  ancla('h_b3', 'Movimientos del periodo');
  void movimiento(String fecha, String descripcion, String importe) {
    linea([
      frag(fecha, 40),
      frag(descripcion, 100),
      frag(importe, 560 - _ancho(importe)),
    ]);
  }

  movimiento('20/12', 'Pago recibido', '-3,000.00');
  movimiento('22/12', 'Bonificación', '-100.00');
  movimiento('28/12', 'Compra ficticia 1', '1,200.50');
  movimiento('02/01', 'Compra ficticia 2', '900.00');
  movimiento('05/01', 'Compra ficticia 3', '399.50');
  movimiento('', 'Mensualidad 3 de 12', '600.00');
  movimiento('', 'Mensualidad 2 de 5', '400.00');
  y += 14;
  ancla('h_b4', 'Detalle de compras a meses');
  linea([
    frag('Movimiento', 40),
    frag('Monto total', 200),
    frag('Mes', 330),
    frag('Mensual', 400),
    frag('Saldo restante', 480),
  ]);
  linea([
    frag('Compra ficticia A', 40),
    frag('7,200.00', 200),
    frag('3 de 12', 330),
    frag('600.00', 400),
    frag('5,400.00', 480),
  ]);
  linea([
    frag('Compra ficticia B', 40),
    frag('2,000.00', 200),
    frag('2 de 5', 330),
    frag('400.00', 400),
    frag('1,200.00', 480),
  ]);
  y += 14;
  ancla('h_b5', 'Información general');
  fila('cat', 'CAT');
  fila('tasa_ordinaria', 'Tasa de interés ordinaria');
  fila('tasa_moratoria', 'Tasa de interés moratoria');
  fila('saldo_promedio', 'Saldo promedio diario');
  fila('base_intereses', 'Base para el cálculo de intereses');
  fila('pago_12', 'Pago para saldar en 12 meses');
  fila('meses_minimo', 'Meses para saldar pagando solo el mínimo');

  var paginas = [p1, p2];
  if (barajar) {
    final azar = Random(7);
    paginas = [
      for (final p in paginas) ([...p]..shuffle(azar)),
    ];
  }
  return DocumentoDeTexto.desdeFragmentos(paginas);
}

/// La frase del producto en la plantilla «@2» ficticia.
const frase2DeProducto = 'Tarjeta de crédito Banco Ejemplo, versión nueva';

/// Un lector «@2» del mismo emisor con otra frase del producto (para probar
/// que `@1` y `@2` conviven, EC10).
LectorEstadoCuenta lectorBancoEjemploTarjeta2() => LectorPorFicha(
  FichaDePlantilla(
    emisor: fichaBancoEjemploTarjeta1.emisor,
    producto: fichaBancoEjemploTarjeta1.producto,
    version: 2,
    // Misma institución, otra frase del producto: el diseño de la plantilla
    // nueva (`renombres: {'a_producto': frase2DeProducto}`).
    anclas: [
      fichaBancoEjemploTarjeta1.anclas.first,
      const FraseAncla('producto', frase2DeProducto),
    ],
    bloques: fichaBancoEjemploTarjeta1.bloques,
    campos: fichaBancoEjemploTarjeta1.campos,
    etiquetasDeCuenta: fichaBancoEjemploTarjeta1.etiquetasDeCuenta,
    etiquetasDeMoneda: fichaBancoEjemploTarjeta1.etiquetasDeMoneda,
    monedasAdmitidas: fichaBancoEjemploTarjeta1.monedasAdmitidas,
    forma: fichaBancoEjemploTarjeta1.forma,
  ),
);
