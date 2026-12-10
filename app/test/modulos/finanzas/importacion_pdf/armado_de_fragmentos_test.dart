/// El armado de fragmentos es Dart puro: se prueba sin PDF ni librería.
/// Cajas inventadas (letras de 6 pt de ancho y 8 pt de alto).
library;

import 'package:finanzas_dominio/finanzas_dominio.dart'
    show CodigosEstadoCuenta, ErrorEstadoCuenta;
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/finanzas/importacion_pdf/armado_de_fragmentos.dart';

const _alturaPagina = 800.0;

/// Cajas de [texto] con la base en `yPdf` (hacia arriba), desde `x0`.
({String texto, List<CajaDeCaracter> cajas}) _linea(
  String texto, {
  required double x0,
  required double yPdf,
}) {
  final cajas = <CajaDeCaracter>[];
  var x = x0;
  for (final _ in texto.runes) {
    cajas.add(CajaDeCaracter(x, yPdf + 8, x + 6, yPdf));
    x += 6;
  }
  return (texto: texto, cajas: cajas);
}

({String texto, List<CajaDeCaracter> cajas}) _juntar(
  List<({String texto, List<CajaDeCaracter> cajas})> partes, {
  String separador = '',
}) {
  final texto = StringBuffer();
  final cajas = <CajaDeCaracter>[];
  for (var i = 0; i < partes.length; i++) {
    if (i > 0) {
      texto.write(separador);
      for (final _ in separador.runes) {
        cajas.add(const CajaDeCaracter(0, 0, 0, 0)); // sin geometría
      }
    }
    texto.write(partes[i].texto);
    cajas.addAll(partes[i].cajas);
  }
  return (texto: texto.toString(), cajas: cajas);
}

void main() {
  test('una frase con espacios es un solo fragmento con posición', () {
    final l = _linea('Total a pagar', x0: 50, yPdf: 700);
    final f = armarFragmentos(
      texto: l.texto,
      cajas: l.cajas,
      alturaDePagina: _alturaPagina,
    );
    expect(f, hasLength(1));
    expect(f.single.texto, 'Total a pagar');
    expect(f.single.x, 50);
    expect(f.single.ancho, closeTo(13 * 6, 0.001));
  });

  test('la y se convierte de hacia arriba a hacia abajo', () {
    final l = _linea('Hola', x0: 10, yPdf: 700); // centro y = 704
    final f = armarFragmentos(
      texto: l.texto,
      cajas: l.cajas,
      alturaDePagina: _alturaPagina,
    ).single;
    expect(f.y, closeTo(_alturaPagina - 704, 0.001));
    // Más arriba en el PDF = menor y para el dominio.
    final mas = _linea('Hola', x0: 10, yPdf: 750);
    final g = armarFragmentos(
      texto: mas.texto,
      cajas: mas.cajas,
      alturaDePagina: _alturaPagina,
    ).single;
    expect(g.y, lessThan(f.y));
  });

  test('un hueco grande separa columnas; el valor de la derecha es otro '
      'fragmento', () {
    final etiqueta = _linea('Pago minimo', x0: 50, yPdf: 600);
    final importe = _linea('450.00', x0: 400, yPdf: 600);
    final j = _juntar([etiqueta, importe], separador: '   ');
    final f = armarFragmentos(
      texto: j.texto,
      cajas: j.cajas,
      alturaDePagina: _alturaPagina,
    );
    expect(f.map((x) => x.texto), ['Pago minimo', '450.00']);
    expect(f[1].x, 400);
    expect(f[0].y, closeTo(f[1].y, 0.001));
  });

  test('un salto de línea o un cambio de altura empieza otro fragmento', () {
    final a = _linea('Primera', x0: 50, yPdf: 600);
    final b = _linea('Segunda', x0: 50, yPdf: 580);
    final j = _juntar([a, b], separador: '\n');
    final f = armarFragmentos(
      texto: j.texto,
      cajas: j.cajas,
      alturaDePagina: _alturaPagina,
    );
    expect(f.map((x) => x.texto), ['Primera', 'Segunda']);
    expect(f[1].y, greaterThan(f[0].y)); // más abajo en la página
    // Sin carácter de salto, pero a otra altura: también es otra línea.
    final k = _juntar([a, b]);
    expect(
      armarFragmentos(
        texto: k.texto,
        cajas: k.cajas,
        alturaDePagina: _alturaPagina,
      ).map((x) => x.texto),
      ['Primera', 'Segunda'],
    );
  });

  test('letras pegadas con un hueco chico entre palabras llevan un espacio', () {
    // «Total» y «pagar» sin carácter de espacio, separadas 3 pt (>0.4 de 8).
    final a = _linea('Total', x0: 50, yPdf: 600);
    final b = _linea('pagar', x0: 50 + 5 * 6 + 3.5, yPdf: 600);
    final j = _juntar([a, b]);
    final f = armarFragmentos(
      texto: j.texto,
      cajas: j.cajas,
      alturaDePagina: _alturaPagina,
    );
    expect(f.single.texto, 'Total pagar');
  });

  test('sin ancho en la caja el dominio estima el ancho del fragmento', () {
    final f = armarFragmentos(
      texto: 'A',
      cajas: const [CajaDeCaracter(10, 108, 10, 100)],
      alturaDePagina: _alturaPagina,
    );
    // El dominio estima 5 pt por carácter cuando el fragmento no trae ancho.
    expect(f.single.ancho, closeTo(5, 0.001));
  });

  test('si el texto y las cajas no cuadran en número, falla con código fijo',
      () {
    expect(
      () => armarFragmentos(
        texto: 'ABC',
        cajas: const [CajaDeCaracter(0, 8, 6, 0)],
        alturaDePagina: _alturaPagina,
      ),
      throwsA(
        isA<ErrorEstadoCuenta>().having(
          (e) => e.codigo,
          'codigo',
          CodigosEstadoCuenta.textoInvalido,
        ),
      ),
    );
  });

  test('una página sin texto da cero fragmentos', () {
    expect(
      armarFragmentos(texto: '', cajas: const [], alturaDePagina: 800),
      isEmpty,
    );
  });

  test('los caracteres de control y los que la librería inventa se saltan',
      () {
    final l = _linea('ABCD', x0: 10, yPdf: 500);
    final cajas = [
      ...l.cajas.take(2),
      const CajaDeCaracter(0, 0, 0, 0), // el carácter de control
      ...l.cajas.skip(2),
    ];
    final f = armarFragmentos(
      texto: 'AB\u0000CD',
      cajas: cajas,
      alturaDePagina: _alturaPagina,
    );
    expect(f.single.texto, 'ABCD');
  });
}
