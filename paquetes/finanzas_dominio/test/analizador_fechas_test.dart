import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

void main() {
  final corte = Fecha(2027, 1, 14);
  final desde = Fecha(2026, 12, 15);

  group('analizarFechaDiaMes (EC8)', () {
    test('toma el año del corte y, si cruza el fin de año, el anterior', () {
      expect(analizarFechaDiaMes('20/12', corte: corte), Fecha(2026, 12, 20));
      expect(analizarFechaDiaMes('05/01', corte: corte), Fecha(2027, 1, 5));
      expect(analizarFechaDiaMes('5/1', corte: corte), Fecha(2027, 1, 5));
      expect(analizarFechaDiaMes('14/01', corte: corte), Fecha(2027, 1, 14));
      expect(analizarFechaDiaMes('15/12', corte: corte), Fecha(2026, 12, 15));
    });

    test('sin cruce de año usa el año del corte', () {
      final mitad = Fecha(2026, 6, 20);
      expect(analizarFechaDiaMes('25/05', corte: mitad), Fecha(2026, 5, 25));
      expect(analizarFechaDiaMes('10/06', corte: mitad), Fecha(2026, 6, 10));
    });

    test('fuera del periodo se rechaza', () {
      for (final fuera in ['14/12', '15/01', '20/01', '01/12']) {
        expect(
          () => analizarFechaDiaMes(fuera, corte: corte, desde: desde),
          throwsA(
            isA<ErrorEstadoCuenta>().having(
              (e) => e.codigo,
              'codigo',
              CodigosEstadoCuenta.fechaFueraDePeriodo,
            ),
          ),
          reason: fuera,
        );
      }
      expect(
        analizarFechaDiaMes('15/12', corte: corte, desde: desde),
        Fecha(2026, 12, 15),
      );
      expect(
        analizarFechaDiaMes('14/01', corte: corte, desde: desde),
        Fecha(2027, 1, 14),
      );
    });

    test('una fecha que no existe o con otro formato es inválida', () {
      for (final mala in [
        '31/02',
        '32/01',
        '00/01',
        '10/13',
        '10/00',
        '1-1',
        'ab/cd',
        '',
      ]) {
        expect(
          () => analizarFechaDiaMes(mala, corte: corte),
          throwsA(
            isA<ErrorEstadoCuenta>().having(
              (e) => e.codigo,
              'codigo',
              CodigosEstadoCuenta.fechaInvalida,
            ),
          ),
          reason: mala,
        );
      }
    });

    test('29/02 solo existe en año bisiesto', () {
      expect(
        analizarFechaDiaMes('29/02', corte: Fecha(2028, 3, 10)),
        Fecha(2028, 2, 29),
      );
      expect(
        () => analizarFechaDiaMes('29/02', corte: Fecha(2027, 3, 10)),
        throwsA(isA<ErrorEstadoCuenta>()),
      );
    });
  });

  group('analizarFechaConMes (EC8)', () {
    test('meses en español, mayúsculas y acentos distintos se leen igual', () {
      expect(analizarFechaConMes('14-ENE-2027'), Fecha(2027, 1, 14));
      expect(analizarFechaConMes('14-ene-2027'), Fecha(2027, 1, 14));
      expect(analizarFechaConMes('14-Ene-2027'), Fecha(2027, 1, 14));
      expect(analizarFechaConMes('3-feb-2027'), Fecha(2027, 2, 3));
      expect(analizarFechaConMes('03 Sept 2026'), Fecha(2026, 9, 3));
      expect(analizarFechaConMes('03/sep/2026'), Fecha(2026, 9, 3));
      expect(analizarFechaConMes('15-DIC-2026'), Fecha(2026, 12, 15));
      expect(analizarFechaConMes('1-Enero-2027'), Fecha(2027, 1, 1));
      expect(analizarFechaConMes('1 Setiembre 2027'), Fecha(2027, 9, 1));
      expect(analizarFechaConMes('7 AGO. 2026'), Fecha(2026, 8, 7));
    });

    test('los doce meses', () {
      const abreviaturas = [
        'ene', 'feb', 'mar', 'abr', 'may', 'jun',
        'jul', 'ago', 'sep', 'oct', 'nov', 'dic', //
      ];
      for (var m = 1; m <= 12; m++) {
        expect(
          analizarFechaConMes('10-${abreviaturas[m - 1]}-2026'),
          Fecha(2026, m, 10),
        );
      }
    });

    test('rechaza mes desconocido, año corto, día que no existe y basura', () {
      for (final mala in [
        '14-XYZ-2027',
        '14-ENE-27',
        '31-FEB-2027',
        '14-2027',
        '14/01/2027',
        '',
        'ENE-14-2027',
      ]) {
        expect(
          () => analizarFechaConMes(mala),
          throwsA(
            isA<ErrorEstadoCuenta>().having(
              (e) => e.codigo,
              'codigo',
              CodigosEstadoCuenta.fechaInvalida,
            ),
          ),
          reason: mala,
        );
      }
    });
  });
}
