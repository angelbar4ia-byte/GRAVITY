// Fechas habladas (pruebas 4, 5 y 6 de la sección 9). «Hoy» se inyecta: viernes
// 11/dic/2026; la semana empieza el lunes.
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

import 'hogar_voz.dart';

void main() {
  CampoVoz<Fecha> f(String texto, [Fecha? dia]) =>
      interpretarFechaHablada(texto, dia ?? hoy);

  group('prueba 4: tabla de 4.4 con hoy = vie 11/dic/2026', () {
    void caso(String texto, Fecha esperada, Confianza conf) {
      test('«$texto» → $esperada', () {
        final r = f(texto);
        expect(r.valor, esperada);
        expect(r.confianza, conf);
      });
    }

    caso('cien de gasolina', Fecha(2026, 12, 11), Confianza.segura);
    caso('hoy', Fecha(2026, 12, 11), Confianza.segura);
    caso('ayer', Fecha(2026, 12, 10), Confianza.segura);
    caso('antier', Fecha(2026, 12, 9), Confianza.segura);
    caso('anteayer', Fecha(2026, 12, 9), Confianza.segura);
    caso('el lunes', Fecha(2026, 12, 7), Confianza.segura);
    caso('hace tres días', Fecha(2026, 12, 8), Confianza.segura);
    caso('el 5', Fecha(2026, 12, 5), Confianza.segura);
    caso('el cinco de diciembre', Fecha(2026, 12, 5), Confianza.segura);
    caso('el 20', Fecha(2026, 11, 20), Confianza.probable);
    caso('el domingo', Fecha(2026, 12, 6), Confianza.segura);

    test(
      '«el viernes» (hoy es viernes) da el pasado en ámbar y ofrece hoy',
      () {
        final r = f('el viernes');
        expect(r.valor, Fecha(2026, 12, 4));
        expect(r.confianza, Confianza.probable);
        expect(r.alternativas, [hoy]);
      },
    );
    test('«el viernes pasado» no tiene duda', () {
      final r = f('el viernes pasado');
      expect(r.valor, Fecha(2026, 12, 4));
      expect(r.confianza, Confianza.segura);
    });
    for (final futura in [
      'mañana',
      'pasado mañana',
      'el sábado que viene',
      'el próximo lunes',
    ]) {
      test('«$futura» no se propone: se pregunta', () {
        final r = f(futura);
        expect(r.valor, isNull);
        expect(r.confianza, Confianza.dudosa);
      });
    }
    test('«por la mañana» no es una fecha futura', () {
      expect(f('cien de gasolina por la mañana').valor, hoy);
    });
    test('un día que no existe se pregunta («el 31 de febrero»)', () {
      expect(f('el 31 de febrero').valor, isNull);
    });
    test('con mes pero sin año, lo que aún no llega es del año pasado', () {
      final r = f('el 15 de enero');
      expect(r.valor, Fecha(2026, 1, 15));
      final futuro = f('el 20 de diciembre');
      expect(futuro.valor, Fecha(2025, 12, 20));
      expect(futuro.confianza, Confianza.probable);
    });
    test('«hace dos semanas»', () {
      expect(f('hace dos semanas').valor, Fecha(2026, 11, 27));
    });
  });

  group('prueba 5: cambio de mes y de año (hoy = 2/ene/2027)', () {
    final enero = Fecha(2027, 1, 2);
    test('«el 30» es el 30 de diciembre de 2026', () {
      final r = f('el 30', enero);
      expect(r.valor, Fecha(2026, 12, 30));
      expect(r.confianza, Confianza.probable);
    });
    test('«ayer» es el 1 de enero de 2027', () {
      expect(f('ayer', enero).valor, Fecha(2027, 1, 1));
    });
    test('«el 31» salta un mes sin día 31 (hoy = 5/dic/2026)', () {
      // noviembre tiene 30: el más reciente con día 31 es el 31 de octubre.
      expect(f('el 31', Fecha(2026, 12, 5)).valor, Fecha(2026, 10, 31));
    });
  });

  group('prueba 6: la semana empieza el lunes', () {
    test(
      '«el lunes» nunca devuelve un domingo (cualquier «hoy» de un año)',
      () {
        var dia = Fecha(2026, 1, 1);
        for (var i = 0; i < 366; i++) {
          final r = f('el lunes', dia).valor!;
          expect(r.diaSemana, 1, reason: 'hoy = $dia');
          expect(r.antesDe(dia) || r == dia, isTrue);
          expect(r.diasHasta(dia), lessThanOrEqualTo(7));
          dia = dia.sumarDias(1);
        }
      },
    );
    test('un lunes, «el lunes» es hoy mismo menos 7 (en ámbar)', () {
      final lunes = Fecha(2026, 12, 7);
      final r = f('el lunes', lunes);
      expect(r.valor, Fecha(2026, 11, 30));
      expect(r.confianza, Confianza.probable);
    });
    test('un domingo, «el domingo» no cae en día futuro', () {
      expect(f('el domingo', Fecha(2026, 12, 13)).valor, Fecha(2026, 12, 6));
    });
  });

  test('no usa el reloj: el mismo texto con otro «hoy» da otra fecha', () {
    expect(f('ayer', Fecha(2030, 3, 1)).valor, Fecha(2030, 2, 28));
  });
}
