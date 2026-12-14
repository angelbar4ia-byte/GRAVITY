// Apodos del hogar (pruebas 41 a 45 de la sección 9): qué se aprende y qué
// nunca. Frases inventadas.
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

import 'hogar_voz.dart';

void main() {
  group(
    'prueba 41: corregir la categoría de «pan» ofrece recordar el apodo',
    () {
      test('la posición apunta al concepto y el apodo sale de ella', () {
        const frase = 'cien de pan';
        final b = InterpreteDeVoz(
          contextoDeAna(diccionario: const DiccionarioDelHogar.vacio()),
        ).interpretar(frase).borradores.single;
        // «pan» ya es sinónimo base; usamos una palabra que no lo es.
        final nuevo = InterpreteDeVoz(contextoDeAna())
            .interpretar('cien de chilaquiles')
            .borradores
            .single;
        expect(nuevo.categoria.confianza, Confianza.faltante);
        final pos = nuevo.categoria.posicion;
        expect(
          pos,
          const RangoTokens(2, 3),
          reason: 'rango de palabras, no subcadena',
        );
        expect(derivarAlias('cien de chilaquiles', pos), 'chilaquiles');
        expect(b.categoria.posicion, const RangoTokens(2, 3));
        expect(
          aliasPorCorreccion(
            'cien de chilaquiles',
            campo: CampoCorregido.categoria,
            posicion: pos,
          ),
          'chilaquiles',
        );
      });

      test(
        'guarda solo alias, tipo, destino y libro; luego se resuelve solo',
        () {
          var d = const DiccionarioDelHogar.vacio();
          d = d.aprender(
            aliasNormalizado: 'chilaquiles',
            tipo: TipoApodo.categoria,
            destinoId: 'c-fuera',
            libroId: libroAna,
          );
          expect(d.apodos.length, 1);
          expect(d.apodos.single.alias, 'chilaquiles');
          expect(d.apodos.single.destinoId, 'c-fuera');
          final b = InterpreteDeVoz(contextoDeAna(diccionario: d))
              .interpretar('cien de chilaquiles')
              .borradores
              .single;
          expect(b.categoria.valor, 'c-fuera');
          // Aprender de nuevo suma una vez.
          d = d.aprender(
            aliasNormalizado: 'chilaquiles',
            tipo: TipoApodo.categoria,
            destinoId: 'c-fuera',
            libroId: libroAna,
          );
          expect(d.apodos.single.veces, 2);
        },
      );
    },
  );

  group('prueba 42: corregir monto o fecha no enseña nada', () {
    test('', () {
      const pos = RangoTokens(0, 1);
      expect(
        aliasPorCorreccion('pan', campo: CampoCorregido.monto, posicion: pos),
        isNull,
      );
      expect(
        aliasPorCorreccion('pan', campo: CampoCorregido.fecha, posicion: pos),
        isNull,
      );
      expect(
        aliasPorCorreccion(
          'pan',
          campo: CampoCorregido.categoria,
          posicion: pos,
        ),
        'pan',
      );
      expect(
        aliasPorCorreccion('pan', campo: CampoCorregido.cuenta, posicion: null),
        isNull,
      );
    });
  });

  group('prueba 43: las ocho expresiones', () {
    String? alias(String texto) =>
        derivarAlias(texto, RangoTokens(0, tokenizarVoz(texto).length));

    test('con un dígito → no se guarda', () {
      expect(alias('tienda 24 horas'), isNull);
      expect(alias('pan2'), isNull, reason: 'dígito pegado a la palabra');
      expect(alias('tienda24 horas'), isNull);
      expect(esApodoAprendible('a1'), isFalse);
      expect(esApodoAprendible('pan'), isTrue);
    });
    test(
      'de cinco palabras → no',
      () => expect(alias('la tienda de la esquina'), isNull),
    );
    test('de 41 caracteres → no', () {
      const larga = 'aaaaaaaaaa aaaaaaaaaa aaaaaaaaaa aaaaaaaa';
      expect(larga.length, 41);
      expect(alias(larga), isNull);
      // Con 40 sí.
      expect(alias('aaaaaaaaaa aaaaaaaaaa aaaaaaaaaa aaaaaaa'), isNotNull);
    });
    test('vacía → no', () {
      expect(derivarAlias('', const RangoTokens(0, 0)), isNull);
      expect(derivarAlias('pan', null), isNull);
      expect(derivarAlias('pan', const RangoTokens(0, 5)), isNull);
    });
    test(
      'con monto («cien de gasolina») → no',
      () => expect(alias('cien de gasolina'), isNull),
    );
    test('con fecha → no', () {
      expect(alias('gasolina ayer'), isNull);
      expect(alias('el lunes'), isNull);
    });
    test('frase completa → no', () {
      expect(alias('gasté cien pesos en gasolina ayer'), isNull);
      expect(alias('compré pan'), isNull);
    });
    test(
      'con nombre de comercio y monto → no',
      () => expect(alias('soriana ochenta'), isNull),
    );

    test('las que cumplen (≤ 4 palabras, sin dígitos) sí', () {
      expect(alias('pan'), 'pan');
      expect(alias('la azul'), 'la azul');
      expect(alias('los niños'), 'los ninos');
      expect(alias('el súper de siempre'), 'el super de siempre');
      expect(
        derivarAlias('cien de pan', const RangoTokens(1, 3)),
        'pan',
        reason: 'se quita la preposición inicial',
      );
    });

    test('el diccionario tampoco guarda lo que no cumple', () {
      var d = const DiccionarioDelHogar.vacio();
      for (final mala in [
        'tienda 24 horas',
        'la tienda de la esquina',
        'cien de gasolina',
        '',
        'pan!',
      ]) {
        d = d.aprender(
          aliasNormalizado: mala,
          tipo: TipoApodo.categoria,
          destinoId: 'c-fuera',
          libroId: libroAna,
        );
      }
      expect(d.apodos, isEmpty);
    });
  });

  group('prueba 44: borrar un apodo y borrar todo lo aprendido', () {
    final base = const DiccionarioDelHogar.vacio()
        .aprender(
          aliasNormalizado: 'pan',
          tipo: TipoApodo.categoria,
          destinoId: 'c-panaderia',
          libroId: libroAna,
        )
        .aprender(
          aliasNormalizado: 'la roja',
          tipo: TipoApodo.cuenta,
          destinoId: efectivo,
          libroId: libroAna,
        );

    test('borrar un apodo es definitivo', () {
      final sin = base.olvidar(
        aliasNormalizado: 'pan',
        tipo: TipoApodo.categoria,
        libroId: libroAna,
      );
      expect(sin.apodos.map((a) => a.alias), ['la roja']);
      expect(base.apodos.length, 2, reason: 'el original no cambia');
    });

    test('«Borrar todo lo aprendido»', () {
      expect(base.borrarTodo().apodos, isEmpty);
    });
  });

  group(
    'prueba 45: los apodos de un libro privado no se ven en otro (D19)',
    () {
      final d = const DiccionarioDelHogar.vacio().aprender(
        aliasNormalizado: 'la roja',
        tipo: TipoApodo.cuenta,
        destinoId: ctaAlex,
        libroId: libroAlex,
      );
      test('de(): solo los libros visibles', () {
        expect(d.de(TipoApodo.cuenta, {libroAna, libroCasa}), isEmpty);
        expect(d.de(TipoApodo.cuenta, {libroAlex}).length, 1);
      });
    },
  );

  test('«Para: Mateo» va en la nota, hasta 40 caracteres y sin dígitos', () {
    expect(notaParaQuien('Mateo'), 'Para: Mateo');
    expect(notaParaQuien('Mateo 2'), isNull);
    expect(notaParaQuien('  '), isNull);
    expect(notaParaQuien('A' * 80)!.length, lessThanOrEqualTo(40));
  });
}
