// Revisión de calidad del registro por voz (V1, dominio) · docs/revisiones/fase-8-registro-voz-alimentacion-ci.md
//
// Ataques al intérprete: tope de $1,000,000 (exclusivo), números ambiguos que
// nunca se adivinan, cifras enormes (desborde de enteros), «mil millones»,
// Papá (D32) y cuentas de otros libros. Datos inventados (hogar de Ana y Alex).
//
// Convención de este archivo: los CONTROLES (lo que debe ser cierto) prueban la
// regla; las pruebas «HALLAZGO …» FIJAN el comportamiento defectuoso de hoy,
// con la razón. Cuando el hallazgo se corrija, la prueba fallará y hay que
// invertirla (pasar de «fija el defecto» a «exige la regla»). Este paquete no
// tiene `dart_test.yaml` con la etiqueta `hallazgo`, por eso no se usa.
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

import 'voz/hogar_voz.dart';

int? centavos(String frase) => interpretarMontoHablado(frase)?.centavos;
MotivoDeRechazo? rechazo(String frase) =>
    interpretarMontoHablado(frase)?.rechazo;

void main() {
  group('CONTROL · el tope de \$1,000,000 es exclusivo y lo ambiguo no se adivina', () {
    test('999,999.99 entra; 1,000,000 y «un millón» se rechazan', () {
      expect(centavos('999999.99'), 99999999);
      expect(
        centavos('novecientos noventa y nueve mil novecientos noventa y nueve'),
        99999900,
      );
      for (final f in [
        '1000000',
        '1000000.00',
        '1,000,000',
        'un millón',
        'un millon de pesos',
      ]) {
        final r = interpretarMontoHablado(f);
        expect(r?.centavos, isNull, reason: f);
        expect(r?.rechazo, MotivoDeRechazo.montoSobreTope, reason: f);
      }
    });

    test('«dos cincuenta», «cuatro cincuenta», «tres veinte» y «1.500» no dan un monto', () {
      for (final f in ['dos cincuenta', 'cuatro cincuenta', 'tres veinte', '1.500']) {
        final r = interpretarMontoHablado(f)!;
        expect(r.centavos, isNull, reason: '$f no se adivina');
        expect(r.alternativas.length, greaterThanOrEqualTo(2), reason: f);
      }
    });

    test('con «dos cincuenta» la tarjeta queda sin monto y NO se puede guardar', () {
      final t = Conversacion.nueva(
        contextoDeAna(),
      ).decir('dos cincuenta de gasolina con efectivo');
      expect(t.estado.borradores.single.monto.valor, isNull);
      expect(t.estado.puedeGuardar, isFalse);
      expect(t.estado.preguntas.first.tipo, TipoPreguntaVoz.monto);
    });

    test('con «doscientos y medio» el monto es dudoso: no se puede guardar sin responder', () {
      final t = Conversacion.nueva(
        contextoDeAna(),
      ).decir('doscientos y medio de gasolina con efectivo');
      expect(t.estado.borradores.single.monto.confianza, Confianza.dudosa);
      expect(t.estado.puedeGuardar, isFalse);
    });

    test('para toda cifra de hasta 15 dígitos el resultado es nulo o está en (0, tope)', () {
      final casos = <String>[
        for (var d = 1; d <= 15; d++) '9' * d,
        for (var d = 1; d <= 13; d++) '1${'0' * d}',
        for (var d = 1; d <= 13; d++) '${'9' * d}.99',
        for (var d = 1; d <= 13; d++) '${'9' * d},999',
      ];
      for (final f in casos) {
        final r = interpretarMontoHablado(f);
        if (r?.centavos != null) {
          expect(r!.centavos, inExclusiveRange(0, topeDeMontoCentavos), reason: f);
        }
      }
    });
  });

  group('HALLAZGO V-M1 · cifras enormes: excepción y desborde de enteros (fija el defecto)', () {
    test('20 dígitos: el intérprete LANZA FormatException y el mensaje lleva los dígitos', () {
      const frase = '99999999999999999999';
      expect(() => interpretarMontoHablado(frase), throwsFormatException);
      Object? error;
      try {
        Conversacion.nueva(
          contextoDeAna(),
        ).decir('$frase de gasolina con efectivo');
      } catch (e) {
        error = e;
      }
      expect(error, isA<FormatException>());
      // S2 (spec 7.1): ningún error lleva lo dictado. Este sí lleva la cifra.
      expect(error.toString(), contains(frase));
    });

    test('18 y 19 dígitos: el entero da la vuelta y sale un monto «seguro» chico (rompe el tope)', () {
      // 184467440737095516 pesos * 100 da la vuelta en 64 bits y queda en 84 centavos.
      expect(centavos('184467440737095516'), 84);
      // 4611686018427387909 pesos * 100 da la vuelta y queda en 500 centavos = $5.00.
      final r = interpretarMontoHablado('4611686018427387909')!;
      expect(r.centavos, 500);
      expect(r.confianza, Confianza.segura);
      expect(r.rechazo, isNull);
    });
  });

  group('HALLAZGO V-M2 · «mil millones» se lee como «mil» (fija el defecto)', () {
    test('«mil millones» = \$1,000 segura; «cien mil millones» = \$100,000', () {
      // Lo dicho es 1,000,000,000 (sobre el tope). La tarjeta muestra $1,000
      // y se puede guardar; solo sale un aviso aparte de «monto sobre el tope».
      expect(centavos('mil millones'), 100000);
      expect(centavos('cien mil millones'), 10000000);
      expect(centavos('dos mil millones'), 200000);
      final t = Conversacion.nueva(
        contextoDeAna(),
      ).decir('mil millones de gasolina con efectivo');
      expect(t.estado.borradores.single.monto.valor, 100000);
      expect(
        t.estado.puedeGuardar,
        isTrue,
        reason: 'se puede guardar \$1,000 aunque se dijo mil millones',
      );
    });

    test('CONTROL: «dos millones» y «tres millones quinientos mil» sí se rechazan', () {
      expect(rechazo('dos millones'), MotivoDeRechazo.montoSobreTope);
      expect(
        rechazo('tres millones quinientos mil'),
        MotivoDeRechazo.montoSobreTope,
      );
    });
  });

  group('D32 · Papá no existe para la voz', () {
    // Contexto de las pruebas (trae a Papá marcado como desconectado) y
    // contexto como lo arma la app (sin su persona).
    final contextos = {
      'con Papá desconectado en personas': contextoDeAna(),
      'como lo arma la app (sin Papá)': contextoDeAna(
        personas: [
          for (final p in personasVoz)
            if (p.id != 'papa') p,
        ],
      ),
    };
    final frases = [
      'cien de gasolina con efectivo para papá',
      'cien de gasolina con efectivo para mi papá',
      'cien de gasolina con efectivo para PAPÁ',
      'cien de gasolina con efectivo para papa',
      'cien de gasolina con la cuenta papá',
      'cien de gasolina con cuenta papa en el libro de papá',
      'pagó papá cien de gasolina con efectivo',
      'cien de medicinas en el libro de papá',
      'cien de medicinas en el libro de mi papá con efectivo',
      'papá pagó doscientos de luz',
    ];

    contextos.forEach((nombre, ctx) {
      test('ninguna tarjeta toca a Papá ($nombre)', () {
        for (final f in frases) {
          final t = Conversacion.nueva(ctx).decir(f);
          for (final b in t.estado.borradores) {
            final campos = [
              b.libro.valor,
              b.cuenta.valor,
              b.paraQuien.valor,
              b.realizadoPor.valor,
            ];
            expect(campos, isNot(contains('papa')), reason: f);
            expect(campos, isNot(contains(ctaPapa)), reason: f);
            expect(campos, isNot(contains(libroPapa)), reason: f);
          }
          // Ni como botón de respuesta.
          for (final p in t.estado.preguntas) {
            for (final o in p.opciones) {
              expect(
                o.etiqueta.toLowerCase(),
                isNot(contains('papá')),
                reason: f,
              );
              expect(
                o.etiqueta.toLowerCase(),
                isNot(contains('papa')),
                reason: f,
              );
            }
          }
        }
      });
    });

    test('«en el libro de papá» no dispara «¿Quieres crear ese libro?» (no revela nada)', () {
      final t = Conversacion.nueva(
        contextoDeAna(),
      ).decir('cien de medicinas en el libro de papá con efectivo');
      expect(t.libroInexistente, isFalse);
    });
  });

  group('D5 · lo que no puedes escribir no se nombra', () {
    test('«con la cuenta de Alex» (libro de Alex, sin permiso) no da la cuenta ni la ofrece', () {
      final t = Conversacion.nueva(
        contextoDeAna(),
      ).decir('cien de gasolina con la cuenta de alex');
      for (final b in t.estado.borradores) {
        expect(b.cuenta.valor, isNot(ctaAlex));
        expect(b.libro.valor, isNot(libroAlex));
        expect(b.cuenta.alternativas, isNot(contains(ctaAlex)));
      }
      for (final p in t.estado.preguntas) {
        for (final o in p.opciones) {
          expect(
            o.etiqueta,
            isNot(contains('Alex')),
            reason: 'revelaría una cuenta ajena',
          );
        }
      }
    });

    test('«en el libro de Alex» tampoco se resuelve (no es de Ana)', () {
      final t = Conversacion.nueva(
        contextoDeAna(),
      ).decir('cien de gasolina con efectivo en el libro de alex');
      for (final b in t.estado.borradores) {
        expect(b.libro.valor, isNot(libroAlex));
      }
    });
  });

  group('CONTROL · «libro nuevo»: el nombre dicho no sale del dominio', () {
    test('la frase con un nombre inventado no deja rastro en toString ni en tarjetas', () {
      final t = Conversacion.nueva(
        contextoDeAna(),
      ).decir('cien de gasolina con efectivo en el libro de zorrocentinela');
      expect(t.libroInexistente, isTrue);
      expect(t.toString().toLowerCase(), isNot(contains('zorro')));
      expect(t.estado.toString().toLowerCase(), isNot(contains('zorro')));
      for (final b in t.estado.borradores) {
        expect(b.toString().toLowerCase(), isNot(contains('zorro')));
      }
    });
  });
}
