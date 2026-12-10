import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

void main() {
  group('normalizarTexto', () {
    test('minúsculas, sin acentos ni eñe, espacios colapsados', () {
      expect(normalizarTexto('  Número   de CUENTA\t'), 'numero de cuenta');
      expect(normalizarTexto('Límite  Crédito'), 'limite credito');
      expect(normalizarTexto('AÑO Pingüino'), 'ano pinguino');
    });

    test('espacios de no separación y de ancho cero', () {
      expect(normalizarTexto('Total a  pagar'), 'total a pagar');
      expect(normalizarTexto('Total a pagar'), 'total a pagar');
      expect(normalizarTexto('To​tal a pagar﻿'), 'total a pagar');
    });

    test('acentos combinados (NFD) se quitan', () {
      expect(normalizarTexto('Lí́mite'), 'limite');
      expect(normalizarTexto('Mínimo'), 'minimo');
    });

    test('una cadena vacía o en blanco queda vacía', () {
      expect(normalizarTexto(''), '');
      expect(normalizarTexto('  \t'), '');
    });

    test('la etiqueta pierde los dos puntos finales', () {
      expect(normalizarEtiqueta('Total a pagar:'), 'total a pagar');
      expect(normalizarEtiqueta('Total a pagar : '), 'total a pagar');
      expect(normalizarEtiqueta('Hora 12:30'), 'hora 12:30');
    });
  });
}
