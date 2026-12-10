import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

import 'ayuda_estado_cuenta.dart';

void main() {
  final registro = RegistroDeLectores.predeterminado();

  /// El reporte no puede traer ningún renglón del PDF ni nada con forma de
  /// dinero (EC36).
  void sinDatos(DocumentoDeTexto doc, String texto) {
    for (final linea in doc.lineas) {
      for (final fr in linea.fragmentos) {
        if (fr.texto.length >= 4 && RegExp(r'\d').hasMatch(fr.texto)) {
          expect(texto, isNot(contains(fr.texto)), reason: fr.texto);
        }
      }
    }
    for (final secreto in [
      titularInventado,
      domicilioInventado,
      rfcInventado,
      '1234 5678',
    ]) {
      expect(texto, isNot(contains(secreto)));
    }
    expect(RegExp(r'\d[\d,]*\.\d{2}').hasMatch(texto), isFalse);
    expect(RegExp(r'\d,\d{3}').hasMatch(texto), isFalse);
  }

  test('un caso fallido lista anclas, líneas por bloque y cuadres (EC36)', () {
    final doc = armarEstadoFicticio(importes: {'iva': 9000});
    final a = registro.analizar(doc);
    final texto = a.reporte.aTexto();

    expect(a.reporte.plantilla, 'banco_ejemplo/tarjeta@1');
    expect(a.reporte.paginas, 2);
    expect(a.reporte.lineasPorBloque['b2'], 13);
    expect(
      a.reporte.fallas,
      containsAll(['no_cuadra:C1', 'no_cuadra:C2', 'no_cuadra:C7']),
    );
    expect(texto, contains('plantilla=banco_ejemplo/tarjeta@1'));
    expect(texto, contains('lector banco_ejemplo/tarjeta@1:'));
    expect(texto, contains('emisor=si'));
    expect(texto, contains('lineas_por_bloque:'));
    expect(texto, contains('b2=13'));
    expect(texto, contains('no_cuadra:C1'));
    sinDatos(doc, texto);
  });

  test('una plantilla no reconocida dice qué frases faltaron', () {
    final doc = armarEstadoFicticio(renombres: {'h_b2': 'Resumen del mes'});
    final a = registro.analizar(doc);
    final texto = a.reporte.aTexto();
    expect(a.reporte.plantilla, isNull);
    expect(texto, contains('plantilla=ninguna'));
    expect(texto, contains('b2=no'));
    expect(texto, contains('b1=si'));
    expect(texto, contains('emisor=si'));
    expect(texto, contains('fallas: plantilla_no_reconocida'));
    sinDatos(doc, texto);
  });

  test('un caso que cuadra dice «ninguna» falla', () {
    final doc = armarEstadoFicticio();
    final texto = registro.analizar(doc).reporte.aTexto();
    expect(texto, contains('fallas: ninguna'));
    // Lo opcional que este PDF no trae se informa aparte y no es falla.
    expect(texto, contains('no_vienen: pagos_diferidos base_de_intereses'));
    sinDatos(doc, texto);
  });

  test('campos no encontrados y validaciones salen como tokens', () {
    final doc = armarEstadoFicticio(
      sinFila: {'saldo_anterior'},
      textos: {'cuenta': '000'},
    );
    final a = registro.analizar(doc);
    expect(
      a.reporte.fallas,
      containsAll([
        'campo_no_encontrado:saldo_anterior',
        'forma_invalida:V3:terminacion',
        'cuadre_no_evaluable:C3',
      ]),
    );
    sinDatos(doc, a.reporte.aTexto());
  });

  test('dos cuentas y otra moneda: solo el código', () {
    for (final doc in [
      armarEstadoFicticio(cuentaPaginaDos: '4321 8765 1098 7777'),
      armarEstadoFicticio(monedaTexto: 'Dólares americanos'),
    ]) {
      final texto = registro.analizar(doc).reporte.aTexto();
      sinDatos(doc, texto);
      expect(
        texto,
        anyOf(contains('varias_cuentas'), contains('moneda_no_admitida')),
      );
      expect(texto, isNot(contains('Dólares')));
    }
  });
}
