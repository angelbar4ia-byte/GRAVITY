// Revisión de calidad · tienda y unidad opcionales (migración 20261175) ·
// docs/revisiones/fase-8-registro-voz-alimentacion-ci.md
//
// Ataques al dominio: comparación «por kilo» y «por litro» sin mezclar
// unidades, orden de las compras, tiendas escritas distinto, caracteres
// invisibles, que la tienda no salga por voz ni por `toString`, e
// inmutabilidad de lo comprado. Datos inventados.
//
// Los hallazgos A-B1 y A-B2 ya están corregidos: sus pruebas son de corrección.
import 'dart:math';

import 'package:alimentacion_dominio/alimentacion_dominio.dart';
import 'package:test/test.dart';

const _ana = 'persona-ana';
const centinelaTienda = 'TiendaCentinelaSecreta';

ItemLista _comprado(
  String id,
  String nombre, {
  required int precio,
  required DateTime cuando,
  String? tienda,
  UnidadCompra? unidad,
  int milesimas = 1000,
}) => ItemLista(
  id: id,
  nombre: nombre,
  cantidadMilesimas: milesimas,
  precioUnitarioCentavos: precio,
  agregadoPorId: _ana,
  agregadoEn: DateTime(2026, 12, 1, 9),
  semana: DateTime.utc(2026, 11, 30),
  comprado: true,
  compradoEn: cuando,
  compradoPorId: _ana,
  comercio: tienda,
  unidad: unidad,
);

DateTime _dia(int n) => DateTime(2026, 12, 1 + n, 10);

GrupoDePrecios _unico(List<ItemLista> items) {
  final h = historialPorProducto(items);
  expect(h, hasLength(1));
  return h.single.grupos.single;
}

void main() {
  group('comparación por kilo y por litro', () {
    test(
      'kg y g son el mismo grupo y el precio comparable es por kilo, exacto',
      () {
        final g = _unico([
          _comprado(
            'a',
            'Arroz',
            precio: 3200,
            cuando: _dia(1),
            tienda: 'Norte',
            unidad: UnidadCompra.kg,
          ),
          _comprado(
            'b',
            'Arroz',
            precio: 3,
            cuando: _dia(2),
            tienda: 'Sur',
            unidad: UnidadCompra.g,
          ),
        ]);
        expect(g.base, BaseDeComparacion.porKilo);
        // 3 centavos el gramo = 3000 centavos el kilo.
        expect(g.compras.map((c) => c.precioComparableCentavos).toSet(), {
          3200,
          3000,
        });
        expect(g.tiendaMasBarata?.nombre, 'Sur');
        expect(g.diferenciaEntreTiendasCentavos, 200);
      },
    );

    test('l y ml: 1 ml = 1/1000 l', () {
      final g = _unico([
        _comprado(
          'a',
          'Leche',
          precio: 2800,
          cuando: _dia(1),
          unidad: UnidadCompra.l,
        ),
        _comprado(
          'b',
          'Leche',
          precio: 3,
          cuando: _dia(2),
          unidad: UnidadCompra.ml,
        ),
      ]);
      expect(g.base, BaseDeComparacion.porLitro);
      expect(g.compras.map((c) => c.precioComparableCentavos).toSet(), {
        2800,
        3000,
      });
    });

    test(
      'nunca se mezclan: kg con l, pieza con docena, y «sin unidad» aparte',
      () {
        final h = historialPorProducto([
          _comprado(
            'a',
            'Agua',
            precio: 1000,
            cuando: _dia(1),
            unidad: UnidadCompra.kg,
          ),
          _comprado(
            'b',
            'Agua',
            precio: 1000,
            cuando: _dia(2),
            unidad: UnidadCompra.l,
          ),
          _comprado(
            'c',
            'Agua',
            precio: 1000,
            cuando: _dia(3),
            unidad: UnidadCompra.pieza,
          ),
          _comprado(
            'd',
            'Agua',
            precio: 1000,
            cuando: _dia(4),
            unidad: UnidadCompra.docena,
          ),
          _comprado('e', 'Agua', precio: 1000, cuando: _dia(5)),
        ]).single;
        expect(h.grupos.map((g) => g.base).toSet(), {
          BaseDeComparacion.porKilo,
          BaseDeComparacion.porLitro,
          BaseDeComparacion.mismaUnidad,
          BaseDeComparacion.sinUnidad,
        });
        expect(h.grupos, hasLength(5));
        for (final g in h.grupos) {
          expect(g.compras, hasLength(1));
        }
      },
    );

    test('las unidades nuevas (manojo, bolsa, rollo) no se convierten ni se mezclan con pieza', () {
      final h = historialPorProducto([
        for (final (i, u) in [
          UnidadCompra.pieza,
          UnidadCompra.manojo,
          UnidadCompra.bolsa,
          UnidadCompra.rollo,
        ].indexed)
          _comprado(
            'x$i',
            'Cilantro',
            precio: 500,
            cuando: _dia(i + 1),
            unidad: u,
          ),
      ]).single;
      expect(h.grupos, hasLength(4));
      for (final u in [
        UnidadCompra.manojo,
        UnidadCompra.bolsa,
        UnidadCompra.rollo,
      ]) {
        expect(u.seConvierte, isFalse);
      }
    });

    test('propiedad: el precio comparable de kg/g/l/ml es siempre entero y consistente (precio·1000/factor)', () {
      final azar = Random(11);
      for (var i = 0; i < 500; i++) {
        final p =
            1 +
            azar.nextInt(10000000); // tope del servidor: 10,000,000 centavos
        for (final u in UnidadCompra.values.where((x) => x.seConvierte)) {
          final c = CompraDeProducto(
            itemId: 'i',
            fecha: _dia(1),
            precioUnitarioCentavos: p,
            cantidadMilesimas: 1000,
            compradoPorId: 'a',
            comercio: null,
            unidad: u,
          );
          expect(c.precioComparableCentavos, p * 1000 ~/ u.factorABase);
          expect(c.precioComparableCentavos, greaterThan(0));
        }
      }
    });

    test('el orden en que llegan las compras no cambia el resultado', () {
      final base = [
        _comprado(
          '1',
          'Frijol',
          precio: 3500,
          cuando: _dia(1),
          tienda: 'Norte',
          unidad: UnidadCompra.kg,
        ),
        _comprado(
          '2',
          'Frijol',
          precio: 3,
          cuando: _dia(2),
          tienda: 'Sur',
          unidad: UnidadCompra.g,
        ),
        _comprado(
          '3',
          'Frijol',
          precio: 3300,
          cuando: _dia(3),
          tienda: 'norte',
          unidad: UnidadCompra.kg,
        ),
        _comprado(
          '4',
          'Frijol',
          precio: 4000,
          cuando: _dia(4),
          tienda: 'Centro',
          unidad: UnidadCompra.kg,
        ),
      ];
      String huella(List<ItemLista> items) {
        final g = historialPorProducto(items).single.grupos.single;
        return [
          for (final t in g.tiendas)
            '${t.clave}:${t.ultimoCentavos}:${t.promedioCentavos}',
          g.tiendaMasBarata?.clave,
        ].join('|');
      }

      final esperado = huella(base);
      final azar = Random(5);
      for (var i = 0; i < 50; i++) {
        final mezclada = [...base]..shuffle(azar);
        expect(huella(mezclada), esperado);
      }
    });

    test('una sola tienda, o un empate, no inventa «la más barata»', () {
      final una = _unico([
        _comprado(
          'a',
          'Pan',
          precio: 2000,
          cuando: _dia(1),
          tienda: 'Norte',
          unidad: UnidadCompra.pieza,
        ),
        _comprado(
          'b',
          'Pan',
          precio: 1500,
          cuando: _dia(2),
          tienda: 'norte',
          unidad: UnidadCompra.pieza,
        ),
      ]);
      expect(una.tiendaMasBarata, isNull);
      final empate = _unico([
        _comprado(
          'a',
          'Pan',
          precio: 2000,
          cuando: _dia(1),
          tienda: 'Norte',
          unidad: UnidadCompra.pieza,
        ),
        _comprado(
          'b',
          'Pan',
          precio: 2000,
          cuando: _dia(2),
          tienda: 'Sur',
          unidad: UnidadCompra.pieza,
        ),
      ]);
      expect(empate.tiendaMasBarata, isNull);
    });

    test(
      'sin tienda no hay comparación y esas compras no entran a las filas',
      () {
        final g = _unico([
          _comprado(
            'a',
            'Pan',
            precio: 2000,
            cuando: _dia(1),
            unidad: UnidadCompra.pieza,
          ),
          _comprado(
            'b',
            'Pan',
            precio: 1000,
            cuando: _dia(2),
            tienda: 'Sur',
            unidad: UnidadCompra.pieza,
          ),
        ]);
        expect(g.tiendas, hasLength(1));
        expect(g.sinTienda, 1);
        expect(g.tiendaMasBarata, isNull);
      },
    );

    test('límite: precio máximo del servidor por gramo no desborda', () {
      final g = _unico([
        _comprado(
          'a',
          'Azafrán',
          precio: 10000000,
          cuando: _dia(1),
          tienda: 'Norte',
          unidad: UnidadCompra.g,
        ),
      ]);
      expect(g.ultimoCentavos, 10000000 * 1000);
    });
  });

  group('tienda: escritura, invisibles y privacidad', () {
    test('«Bodega», «bodega » y «BODEGÁ» son la misma tienda', () {
      expect(claveDeTienda('Bodega'), claveDeTienda(' bodega  '));
      expect(claveDeTienda('Bodega'), claveDeTienda('BODEGÁ'));
      expect(tiendaCanonica('BODEGA', const ['Bodega']), 'Bodega');
    });

    test('las marcas invisibles que el servidor rechaza también las rechaza el dominio', () {
      for (final c in [
        '\u200B',
        '\u200E',
        '\u202E',
        '\u2060',
        '\uFEFF',
        '\u0007',
        '\u007F',
      ]) {
        expect(
          () => validarComercio('Tien${c}da'),
          throwsA(isA<ErrorPresupuestoSimple>()),
          reason: 'U+${c.runes.first.toRadixString(16)}',
        );
      }
    });

    test('A-B1 · aislamientos de dirección, guion blando, rellenos hangul, U+180E y selector de variante se rechazan (igual que la migración 20261178)', () {
      // Se escriben con escapes: son invisibles y el analizador los marca.
      // Justificación: un nombre con estos caracteres se ve igual que otro sin
      // ellos y partiría una tienda en dos claves o dejaría un nombre «vacío».
      for (final c in [
        '\u2066',
        '\u2067',
        '\u2068',
        '\u2069',
        '\u00AD',
        '\u3164',
        '\u115F',
        '\u180E',
        '\uFE0F',
      ]) {
        expect(
          () => validarComercio('Tienda$c'),
          throwsA(isA<ErrorPresupuestoSimple>()),
          reason: 'U+${c.runes.first.toRadixString(16)}',
        );
        expect(
          () => tiendaOpcional('Tien${c}da'),
          throwsA(isA<ErrorPresupuestoSimple>()),
        );
      }
      // Una «tienda» compuesta solo de invisibles o de espacios no vale.
      expect(
        () => validarComercio('\u3164'),
        throwsA(isA<ErrorPresupuestoSimple>()),
      );
      expect(
        () => validarComercio('\u3164\u115F \u00AD'),
        throwsA(isA<ErrorPresupuestoSimple>()),
      );
      expect(
        () => validarComercio('   '),
        throwsA(isA<ErrorPresupuestoSimple>()),
      );
      expect(validarComercio('  Bodega   Norte '), 'Bodega Norte');
    });

    test('A-B1 · el nombre del producto solo exige un carácter visible (invisibles en medio valen; A-B3)', () {
      for (final c in [
        '\u2066',
        '\u00AD',
        '\u3164',
        '\u115F',
        '\u180E',
        '\uFE0F',
        '\u200B',
      ]) {
        expect(
          ItemLista(
            id: 'p',
            nombre: 'Le${c}che',
            cantidadMilesimas: 1000,
            agregadoPorId: _ana,
            agregadoEn: DateTime(2026, 12, 7, 9),
          ).nombre,
          'Le${c}che',
          reason: 'U+${c.runes.first.toRadixString(16)}',
        );
      }
      expect(
        () => ItemLista(
          id: 'p',
          nombre: '\u3164\u3164',
          cantidadMilesimas: 1000,
          agregadoPorId: _ana,
          agregadoEn: DateTime(2026, 12, 7, 9),
        ),
        throwsA(isA<ErrorPresupuestoSimple>()),
      );
    });

    test('A-B2 · «café» en NFC y en NFD (e + U+0301) dan la misma clave; también ñ y ü', () {
      expect(claveDeNombre('caf\u00E9'), claveDeNombre('cafe\u0301'));
      expect(claveDeNombre('Caf\u00C9'), claveDeNombre('CAFE\u0301'));
      expect(claveDeNombre('ni\u00F1o'), claveDeNombre('nin\u0303o'));
      expect(claveDeNombre('ping\u00FCino'), claveDeNombre('pingu\u0308ino'));
      expect(claveDeTienda('Bodeg\u00E1'), claveDeTienda('Bodega\u0301'));
      expect(
        tiendaCanonica('Bodega\u0301', const ['Bodeg\u00E1']),
        'Bodeg\u00E1',
      );
    });

    test(
      'la tienda no sale en `pendientesSinDinero` ni en toString de nada',
      () {
        final i = ItemLista(
          id: 'p1',
          nombre: 'Leche',
          cantidadMilesimas: 2000,
          precioUnitarioCentavos: 2850,
          agregadoPorId: _ana,
          agregadoEn: DateTime(2026, 12, 7, 9),
          comercio: centinelaTienda,
          unidad: UnidadCompra.l,
        );
        final lectura = pendientesSinDinero([i])
            .map((r) => r.lectura)
            .join('. ');
        expect(lectura, isNot(contains(centinelaTienda)));
        expect(lectura, isNot(contains('2850')));
        expect(i.toString(), isNot(contains(centinelaTienda)));
        final comprada = _comprado(
          'c',
          'Leche',
          precio: 2850,
          cuando: _dia(1),
          tienda: centinelaTienda,
          unidad: UnidadCompra.l,
        );
        for (final h in historialPorProducto([comprada])) {
          expect(h.toString(), isNot(contains(centinelaTienda)));
          for (final g in h.grupos) {
            expect(g.toString(), isNot(contains(centinelaTienda)));
          }
        }
      },
    );
  });

  group('un comprado no cambia (inmutabilidad)', () {
    test('un comprado no se edita ni cambia de tienda o unidad', () {
      final c = _comprado(
        'a',
        'Arroz',
        precio: 3200,
        cuando: _dia(1),
        tienda: 'Norte',
        unidad: UnidadCompra.kg,
      );
      expect(
        () => c.editar(comercio: 'Sur'),
        throwsA(isA<ErrorPresupuestoSimple>()),
      );
      expect(
        () => c.editar(unidad: UnidadCompra.g),
        throwsA(isA<ErrorPresupuestoSimple>()),
      );
      expect(
        () => c.editar(quitarComercio: true),
        throwsA(isA<ErrorPresupuestoSimple>()),
      );
    });

    test('poner y quitar lo mismo a la vez se rechaza', () {
      final p = ItemLista(
        id: 'p',
        nombre: 'Arroz',
        cantidadMilesimas: 1000,
        agregadoPorId: _ana,
        agregadoEn: DateTime(2026, 12, 7, 9),
      );
      expect(
        () => p.editar(comercio: 'Norte', quitarComercio: true),
        throwsA(isA<ErrorPresupuestoSimple>()),
      );
      expect(
        () => p.editar(unidad: UnidadCompra.kg, quitarUnidad: true),
        throwsA(isA<ErrorPresupuestoSimple>()),
      );
    });

    test('«ya comprado» no se vuelve a marcar con otra tienda', () {
      final c = _comprado(
        'a',
        'Arroz',
        precio: 3200,
        cuando: _dia(1),
        tienda: 'Norte',
        unidad: UnidadCompra.kg,
      );
      expect(
        () => c.marcarComprado(porId: _ana, en: _dia(2), comercio: 'Sur'),
        throwsA(isA<ErrorPresupuestoSimple>()),
      );
    });
  });

  group('UnidadCompra.deCodigo', () {
    test('acepta mayúsculas y espacios; nada fuera del conjunto cerrado', () {
      expect(UnidadCompra.deCodigo(' KG '), UnidadCompra.kg);
      expect(UnidadCompra.deCodigo('Rollo'), UnidadCompra.rollo);
      for (final x in ['kilo', 'kg.', 'manojos', 'litros', '', ' ', 'k g']) {
        expect(UnidadCompra.deCodigo(x), isNull, reason: x);
      }
      expect(UnidadCompra.deCodigo(null), isNull);
    });
  });
}
