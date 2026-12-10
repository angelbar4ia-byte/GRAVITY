import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

void main() {
  group('analizarImporte (EC7)', () {
    test('lee centavos enteros', () {
      expect(analizarImporte('1,234.56'), 123456);
      expect(analizarImporte('234.56'), 23456);
      expect(analizarImporte('1234.56'), 123456);
      expect(analizarImporte('0.05'), 5);
      expect(analizarImporte(r'$0.00'), 0);
      expect(analizarImporte(r'$ 8,980.00'), 898000);
      expect(analizarImporte('  1,234,567.89  '), 123456789);
      expect(analizarImporte('1,234.56 '), 123456);
    });

    test('negativo con signo antes, entre el \$ y el importe, o después', () {
      expect(analizarImporte('-1,234.56'), -123456);
      expect(analizarImporte('1,234.56-'), -123456);
      expect(analizarImporte(r'-$1,234.56'), -123456);
      expect(analizarImporte(r'$-1,234.56'), -123456);
      expect(analizarImporte('−1,234.56'), -123456);
      expect(analizarImporte('-0.00'), 0);
    });

    test('rechaza formato europeo, dos signos, texto basura', () {
      for (final malo in [
        '1.234,56',
        '1.234',
        '1,234',
        '1234',
        '1,234.5',
        '1,234.567',
        '--1,234.56',
        '-1,234.56-',
        r'-$-1,234.56',
        '+1,234.56',
        '(1,234.56)',
        '12,34.56',
        '1,2345.67',
        ',234.56',
        '.56',
        'abc',
        '',
        '   ',
        r'$',
        '1,234.56 MXN',
        '1 234.56',
        '１,２３４.５６',
        '1e3.00',
        '1,234.56%',
      ]) {
        expect(
          () => analizarImporte(malo),
          throwsA(
            isA<ErrorEstadoCuenta>().having(
              (e) => e.codigo,
              'codigo',
              CodigosEstadoCuenta.importeInvalido,
            ),
          ),
          reason: 'debía rechazar «$malo»',
        );
      }
    });

    test('rechaza más de 13 cifras enteras (sin desbordar)', () {
      expect(analizarImporte('9999999999999.99'), 999999999999999);
      expect(
        () => analizarImporte('99999999999999.99'),
        throwsA(isA<ErrorEstadoCuenta>()),
      );
    });

    test('el mensaje del error no lleva el texto rechazado (R6)', () {
      try {
        analizarImporte('1.234,56');
        fail('debía lanzar');
      } on ErrorEstadoCuenta catch (e) {
        expect(e.toString(), isNot(contains('1.234')));
        expect(e.mensaje, isNot(contains('234')));
        expect(e.codigoCompleto, 'importe_invalido');
      }
    });
  });

  group('analizarPorcentaje', () {
    test('puntos base', () {
      expect(analizarPorcentaje('78.4 %'), 7840);
      expect(analizarPorcentaje('52.00%'), 5200);
      expect(analizarPorcentaje('78'), 7800);
      expect(analizarPorcentaje('0.5 %'), 50);
      expect(analizarPorcentaje('7.25'), 725);
      expect(analizarPorcentaje('100 %'), 10000);
      expect(analizarPorcentaje('0.00'), 0);
    });

    test('rechaza coma decimal, signo, más de dos decimales y basura', () {
      for (final malo in [
        '78,4 %',
        '-5 %',
        '5.123 %',
        '',
        'abc',
        '5 %%',
        '%',
      ]) {
        expect(
          () => analizarPorcentaje(malo),
          throwsA(isA<ErrorEstadoCuenta>()),
          reason: '«$malo»',
        );
      }
    });
  });

  group('analizarMeses', () {
    test('entero con o sin la palabra meses', () {
      expect(analizarMeses('38'), 38);
      expect(analizarMeses('38 meses'), 38);
      expect(analizarMeses('1 Mes'), 1);
      expect(() => analizarMeses('3.5'), throwsA(isA<ErrorEstadoCuenta>()));
      expect(() => analizarMeses('-3'), throwsA(isA<ErrorEstadoCuenta>()));
    });
  });

  group('terminacionDeCuenta (R5)', () {
    test('solo los últimos 4 dígitos', () {
      expect(terminacionDeCuenta('1234 5678 9012 0000'), '0000');
      expect(terminacionDeCuenta('XXXX XXXX XXXX 4321'), '4321');
      expect(terminacionDeCuenta('1234-5678-9012-0007'), '0007');
    });

    test('menos de 4 dígitos se devuelven tal cual; sin dígitos, nulo', () {
      expect(terminacionDeCuenta('000'), '000');
      expect(terminacionDeCuenta('Persona Ejemplo'), isNull);
      expect(terminacionDeCuenta('1' * 20), isNull);
    });
  });
}
