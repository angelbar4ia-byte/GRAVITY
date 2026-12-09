import 'package:alimentacion_dominio/alimentacion_dominio.dart';
import 'package:test/test.dart';

void main() {
  group('totalDeRenglon (criterio 1)', () {
    test('2 x \$28.50 = 5700', () => expect(totalDeRenglon(2850, 2000), 5700));
    test(
      '0.750 x \$32.00 = 2400',
      () => expect(totalDeRenglon(3200, 750), 2400),
    );
    test('1.250 x \$89.90 = 11237.5 sube a 11238', () {
      expect(totalDeRenglon(8990, 1250), 11238);
    });
    test('0.333 x \$10.00 = 333', () => expect(totalDeRenglon(1000, 333), 333));
    test('0.001 x \$0.01 = 0.00001 baja a 0', () {
      expect(totalDeRenglon(1, 1), 0);
    });
    test('el medio centavo exacto sube (0.5 x \$0.01)', () {
      expect(totalDeRenglon(1, 500), 1);
    });
    test('el máximo no se desborda: 9,999.999 x \$100,000.00', () {
      expect(
        totalDeRenglon(maxPrecioUnitarioCentavos, maxCantidadMilesimas),
        99999990000,
      );
    });
  });

  group('dividirRedondeando (R1)', () {
    test('medios se alejan de cero', () {
      expect(dividirRedondeando(1, 2), 1);
      expect(dividirRedondeando(3, 2), 2);
      expect(dividirRedondeando(-1, 2), -1);
      expect(dividirRedondeando(-3, 2), -2);
    });
    test('no redondea lo exacto ni lo menor que medio', () {
      expect(dividirRedondeando(4, 2), 2);
      expect(dividirRedondeando(4, 3), 1);
    });
    test('denominador cero lanza ArgumentError', () {
      expect(() => dividirRedondeando(1, 0), throwsArgumentError);
    });
  });

  group('cantidadATexto', () {
    test('sin ceros de sobra', () {
      expect(cantidadATexto(2000), '2');
      expect(cantidadATexto(750), '0.75');
      expect(cantidadATexto(1250), '1.25');
      expect(cantidadATexto(1), '0.001');
      expect(cantidadATexto(9999999), '9999.999');
      expect(cantidadATexto(1500), '1.5');
    });
  });

  group('semana en lunes', () {
    test('lunesDe lleva cualquier día a su lunes', () {
      for (var d = 7; d <= 13; d++) {
        expect(
          lunesDe(DateTime(2026, 12, d, 23, 59)),
          DateTime.utc(2026, 12, 7),
        );
      }
      expect(lunesDe(DateTime(2026, 12, 14)), DateTime.utc(2026, 12, 14));
    });
    test('cruza el cambio de año', () {
      expect(lunesDe(DateTime(2027, 1, 1)), DateTime.utc(2026, 12, 28));
    });
    test('semanasEntre incluye ambas puntas y va de 7 en 7', () {
      final s = semanasEntre(DateTime(2026, 12, 9), DateTime(2026, 12, 22));
      expect(s, [
        DateTime.utc(2026, 12, 7),
        DateTime.utc(2026, 12, 14),
        DateTime.utc(2026, 12, 21),
      ]);
      expect(
        semanasEntre(DateTime(2026, 12, 21), DateTime(2026, 12, 7)),
        isEmpty,
      );
    });
  });
}
