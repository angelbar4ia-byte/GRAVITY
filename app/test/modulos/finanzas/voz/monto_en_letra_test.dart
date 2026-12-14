// El monto «en letra» de cada tarjeta de voz (spec fase-8 registro por voz,
// 3.3). Ida y vuelta con el lector de números hablados del dominio.
import 'package:finanzas_dominio/finanzas_dominio.dart'
    show encontrarMontos, normalizadosDe, tokenizarVoz, topeDeMontoCentavos;
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/finanzas/voz/monto_en_letra.dart';

int? leer(String texto) {
  final t = normalizadosDe(tokenizarVoz(texto));
  final m = encontrarMontos(t);
  return m.length == 1 && !m.single.rechazado ? m.single.centavos : null;
}

void main() {
  test('casos de la especificación', () {
    expect(montoEnLetra(15000), 'Ciento cincuenta pesos');
    expect(montoEnLetra(100), 'Un peso');
    expect(montoEnLetra(10000), 'Cien pesos');
    expect(montoEnLetra(2100), 'Veintiún pesos');
    expect(montoEnLetra(10100), 'Ciento un pesos');
    expect(montoEnLetra(150000), 'Mil quinientos pesos');
    expect(
      montoEnLetra(234550),
      'Dos mil trescientos cuarenta y cinco pesos con cincuenta centavos',
    );
    expect(montoEnLetra(2100000), 'Veintiún mil pesos');
    expect(montoEnLetra(50), 'Cincuenta centavos');
    expect(montoEnLetra(101), 'Un peso con un centavo');
    expect(montoEnLetra(100000000), 'Un millón de pesos');
    expect(montoEnLetra(0), 'Monto no válido');
    expect(montoEnLetra(-5), 'Monto no válido');
  });

  test('quince y cincuenta no se confunden (prueba 3)', () {
    expect(montoEnLetra(1500), 'Quince pesos');
    expect(montoEnLetra(5000), 'Cincuenta pesos');
  });

  test('ida y vuelta: todo peso de 1 a 3,000 y una muestra hasta 999,999', () {
    for (var pesos = 1; pesos <= 3000; pesos++) {
      final letra = montoEnLetra(pesos * 100);
      expect(leer(letra), pesos * 100, reason: '$pesos → $letra');
    }
    for (var pesos = 3001; pesos < 1000000; pesos += 977) {
      final letra = montoEnLetra(pesos * 100);
      expect(leer(letra), pesos * 100, reason: '$pesos → $letra');
    }
    for (final centavos in [1, 5, 25, 99, 10050, 234550]) {
      expect(leer(montoEnLetra(centavos)), centavos);
    }
    expect(montoEnLetra(topeDeMontoCentavos - 1), isNotEmpty);
  });
}
