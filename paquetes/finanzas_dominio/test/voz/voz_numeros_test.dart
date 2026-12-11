// Números hablados (prueba 1, 2 y 3 de la sección 9 de
// docs/specs/fase-8-finanzas-registro-por-voz.md; casos N1 a N17). Frases
// inventadas.
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

void main() {
  group('N1 a N17 (4.2)', () {
    void caso(
      String id,
      String frase,
      int? centavos,
      Confianza conf, {
      List<int> alternativas = const [],
    }) {
      test('$id «$frase»', () {
        final r = interpretarMontoHablado(frase);
        expect(r, isNotNull);
        expect(r!.centavos, centavos);
        expect(r.confianza, conf);
        expect(r.alternativas, alternativas);
        expect(r.rechazado, isFalse);
      });
    }

    caso('N1', 'ciento cincuenta pesos', 15000, Confianza.segura);
    caso('N2', 'mil quinientos', 150000, Confianza.segura);
    caso(
      'N3',
      'dos mil trescientos cuarenta y cinco con cincuenta',
      234550,
      Confianza.segura,
    );
    caso('N4', 'cuarenta y cinco', 4500, Confianza.segura);
    caso(
      'N5',
      'doscientos y medio',
      25000,
      Confianza.dudosa,
      alternativas: [20050],
    );
    caso('N6', 'mil y medio', 150000, Confianza.probable);
    caso('N7', 'dos lucas', 200000, Confianza.segura);
    caso('N8', 'luca y media', 150000, Confianza.probable);
    caso('N9', 'cien varos', 10000, Confianza.segura);
    caso('N10', 'veintiún pesos', 2100, Confianza.segura);
    caso('N11', 'ochenta pesos con veinticinco', 8025, Confianza.segura);
    caso('N12', 'veinte pesos y medio', 2050, Confianza.probable);
    caso(
      'N13',
      'dos cincuenta',
      null,
      Confianza.dudosa,
      alternativas: [250, 25000],
    );
    caso('N14', r'$1,250.50', 125050, Confianza.segura);
    caso('N15', '1.500', null, Confianza.dudosa, alternativas: [150000, 150]);

    for (final frase in ['cero pesos', 'menos cien']) {
      test('N16 «$frase» se rechaza como monto no válido', () {
        final r = interpretarMontoHablado(frase)!;
        expect(r.rechazo, MotivoDeRechazo.montoNoValido);
        expect(r.centavos, isNull);
      });
    }
    test('N17 «un millón de pesos» se rechaza por el tope', () {
      final r = interpretarMontoHablado('un millón de pesos')!;
      expect(r.rechazo, MotivoDeRechazo.montoSobreTope);
    });
    test('el tope es exclusivo: novecientos noventa y nueve mil sí', () {
      expect(
        interpretarMontoHablado('novecientos noventa y nueve mil')!.centavos,
        99900000,
      );
    });
  });

  group('más formas habladas', () {
    test('mezclados y cifras: «2 mil», «1 500», «1,500», «150»', () {
      expect(interpretarMontoHablado('2 mil')!.centavos, 200000);
      expect(interpretarMontoHablado('1 500')!.centavos, 150000);
      expect(interpretarMontoHablado('1,500')!.centavos, 150000);
      expect(interpretarMontoHablado('150')!.centavos, 15000);
      expect(interpretarMontoHablado('1500')!.centavos, 150000);
    });
    test('apócope y femenino: «treinta y un pesos», «quinientas»', () {
      expect(interpretarMontoHablado('treinta y un pesos')!.centavos, 3100);
      expect(interpretarMontoHablado('quinientas')!.centavos, 50000);
      expect(interpretarMontoHablado('un peso')!.centavos, 100);
    });
    test('«una pizza» no es un peso', () {
      expect(interpretarMontoHablado('una pizza'), isNull);
    });
    test('centavos: «cincuenta centavos», «y cincuenta centavos»', () {
      expect(interpretarMontoHablado('cincuenta centavos')!.centavos, 50);
      expect(
        interpretarMontoHablado('tres pesos y cincuenta centavos')!.centavos,
        350,
      );
    });
    test('«dos lucas y media» = 2,500', () {
      final r = interpretarMontoHablado('dos lucas y media')!;
      expect(r.centavos, 250000);
      expect(r.confianza, Confianza.probable);
    });
    test('«tres veinte» también es ambiguo', () {
      final r = interpretarMontoHablado('tres veinte')!;
      expect(r.centavos, isNull);
      expect(r.alternativas, [320, 32000]);
    });
    test('«cuarenta y cinco» no es ambiguo (la «y» no corta)', () {
      final montos = encontrarMontos(['cuarenta', 'y', 'cinco']);
      expect(montos.length, 1);
      expect(montos.single.centavos, 4500);
    });
    test('«cuarenta y cinco y ochenta» son dos montos (prueba 8)', () {
      final montos = encontrarMontos(
        normalizadosDe(tokenizarVoz('cuarenta y cinco y ochenta')),
      );
      expect([for (final m in montos) m.centavos], [4500, 8000]);
    });
  });

  group('prueba 3: pares que se confunden', () {
    test('quince y cincuenta no se mezclan', () {
      expect(interpretarMontoHablado('quince')!.centavos, 1500);
      expect(interpretarMontoHablado('cincuenta')!.centavos, 5000);
      expect(interpretarMontoHablado('sesenta')!.centavos, 6000);
      expect(interpretarMontoHablado('setenta')!.centavos, 7000);
      expect(interpretarMontoHablado('trece')!.centavos, 1300);
      expect(interpretarMontoHablado('treinta')!.centavos, 3000);
    });
  });

  group('prueba 2: de ida y vuelta de 1 a 100,000 pesos', () {
    const unidades = [
      '',
      'un',
      'dos',
      'tres',
      'cuatro',
      'cinco',
      'seis',
      'siete',
      'ocho',
      'nueve',
    ];
    const especiales = {
      10: 'diez',
      11: 'once',
      12: 'doce',
      13: 'trece',
      14: 'catorce',
      15: 'quince',
      16: 'dieciséis',
      17: 'diecisiete',
      18: 'dieciocho',
      19: 'diecinueve',
      20: 'veinte',
      21: 'veintiún',
      22: 'veintidós',
      23: 'veintitrés',
      24: 'veinticuatro',
      25: 'veinticinco',
      26: 'veintiséis',
      27: 'veintisiete',
      28: 'veintiocho',
      29: 'veintinueve',
    };
    const decenas = {
      3: 'treinta',
      4: 'cuarenta',
      5: 'cincuenta',
      6: 'sesenta',
      7: 'setenta',
      8: 'ochenta',
      9: 'noventa',
    };
    const centenas = {
      1: 'ciento',
      2: 'doscientos',
      3: 'trescientos',
      4: 'cuatrocientos',
      5: 'quinientos',
      6: 'seiscientos',
      7: 'setecientos',
      8: 'ochocientos',
      9: 'novecientos',
    };

    String hasta999(int n) {
      if (n == 100) return 'cien';
      final partes = <String>[];
      if (n >= 100) partes.add(centenas[n ~/ 100]!);
      final r = n % 100;
      if (r >= 10 && r < 30) {
        partes.add(especiales[r]!);
      } else if (r >= 30) {
        partes.add(decenas[r ~/ 10]!);
        if (r % 10 != 0) {
          partes
            ..add('y')
            ..add(unidades[r % 10]);
        }
      } else if (r > 0) {
        partes.add(unidades[r]);
      }
      return partes.join(' ');
    }

    String hablado(int n) {
      if (n == 100000) return 'cien mil';
      final miles = n ~/ 1000;
      final resto = n % 1000;
      final partes = <String>[];
      if (miles > 0) {
        partes.add(miles == 1 ? 'mil' : '${hasta999(miles)} mil');
      }
      if (resto > 0) partes.add(hasta999(resto));
      return partes.join(' ');
    }

    test('todos los enteros de 1 a 100,000 pesos vuelven iguales', () {
      final errores = <int>[];
      for (var n = 1; n <= 100000; n++) {
        final r = interpretarMontoHablado('${hablado(n)} pesos');
        if (r == null ||
            r.centavos != n * 100 ||
            r.confianza != Confianza.segura) {
          errores.add(n);
          if (errores.length > 5) break;
        }
      }
      expect(errores, isEmpty);
    });
  });
}
