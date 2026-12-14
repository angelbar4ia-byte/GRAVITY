// Tienda y unidad opcionales de la lista simple y su comparación (especificación,
// sección 19; migración 20261175). Datos inventados.
import 'package:alimentacion_dominio/alimentacion_dominio.dart';
import 'package:test/test.dart';

const _ana = 'persona-ana';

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

ItemLista _pendiente(String id, {String? tienda, UnidadCompra? unidad}) =>
    ItemLista(
      id: id,
      nombre: 'Arroz',
      cantidadMilesimas: 1000,
      agregadoPorId: _ana,
      agregadoEn: DateTime(2026, 12, 7, 9),
      comercio: tienda,
      unidad: unidad,
    );

void main() {
  group('tienda', () {
    test('se recorta y junta espacios; nula se queda nula', () {
      expect(validarComercio('  Súper   Norte '), 'Súper Norte');
      expect(validarComercio('Mercado\tdel\nbarrio'), 'Mercado del barrio');
      expect(validarComercio(null), isNull);
    });

    test('60 caracteres sí; 61 no; vacía y solo espacios no son nulas', () {
      expect(validarComercio('a' * 60), 'a' * 60);
      expect(
        () => validarComercio('a' * 61),
        throwsA(
          isA<ErrorPresupuestoSimple>().having(
            (e) => e.mensaje,
            'mensaje',
            'La tienda es de hasta 60 caracteres.',
          ),
        ),
      );
      expect(() => validarComercio(''), throwsA(isA<ErrorPresupuestoSimple>()));
      expect(
        () => validarComercio('   '),
        throwsA(isA<ErrorPresupuestoSimple>()),
      );
    });

    test(
      'sin control ni invisibles (campana, ESC, cero de ancho, marca RTL)',
      () {
        for (final malo in [
          'Bo\u0007dega',
          'Bo\u001Bdega',
          'Bo\u007Fdega',
          'Bo\u200Bdega',
          'Bo\u202Edega',
          '\uFEFFBodega',
          'Bo\u200Edega',
        ]) {
          expect(
            () => validarComercio(malo),
            throwsA(
              isA<ErrorPresupuestoSimple>().having(
                (e) => e.mensaje,
                'mensaje',
                'La tienda no lleva caracteres de control ni invisibles.',
              ),
            ),
            reason: malo.runes.map((r) => r.toRadixString(16)).join(' '),
          );
        }
      },
    );

    test('tiendaOpcional: vacío es null (la app nunca manda texto vacío)', () {
      expect(tiendaOpcional(null), isNull);
      expect(tiendaOpcional(''), isNull);
      expect(tiendaOpcional('   '), isNull);
      expect(tiendaOpcional(' Bodega '), 'Bodega');
    });

    test('la clave ignora mayúsculas, acentos y espacios de sobra', () {
      expect(claveDeTienda('Bodega'), claveDeTienda(' bodega '));
      expect(claveDeTienda('Súper Ñandú'), claveDeTienda('super  nandu'));
      expect(claveDeTienda('Bodega'), isNot(claveDeTienda('Bodega Sur')));
    });

    test('tiendaCanonica reutiliza la escritura ya usada', () {
      expect(tiendaCanonica('bodega', ['Bodega', 'Mercado']), 'Bodega');
      expect(tiendaCanonica(' MERCADO ', ['Bodega', 'Mercado']), 'Mercado');
      expect(tiendaCanonica('Tienda nueva', ['Bodega']), 'Tienda nueva');
      expect(tiendaCanonica('  Tienda   nueva ', const []), 'Tienda nueva');
    });

    test(
      'tiendasUsadas: sin repetir, la más reciente primero, con su escritura',
      () {
        final usadas = tiendasUsadas([
          _comprado(
            '1',
            'Leche',
            precio: 2800,
            cuando: DateTime(2026, 12, 2),
            tienda: 'bodega',
          ),
          _comprado(
            '2',
            'Pan',
            precio: 1500,
            cuando: DateTime(2026, 12, 9),
            tienda: 'Mercado',
          ),
          _comprado(
            '3',
            'Arroz',
            precio: 3000,
            cuando: DateTime(2026, 12, 5),
            tienda: 'Bodega',
          ),
          _pendiente('4'),
        ]);
        expect(usadas, ['Mercado', 'Bodega']);
      },
    );

    test('un pendiente con tienda también cuenta como usada', () {
      expect(tiendasUsadas([_pendiente('1', tienda: 'Súper Norte')]), [
        'Súper Norte',
      ]);
    });
  });

  group('unidad', () {
    test('son trece, con el código que acepta el servidor', () {
      expect(UnidadCompra.values.map((u) => u.codigo), [
        'kg',
        'g',
        'l',
        'ml',
        'pieza',
        'paquete',
        'caja',
        'botella',
        'lata',
        'docena',
        'manojo',
        'bolsa',
        'rollo',
      ]);
      expect(UnidadCompra.values, hasLength(13));
    });

    test('deCodigo: minúsculas y recortada; lo desconocido es nulo', () {
      expect(UnidadCompra.deCodigo(' KG '), UnidadCompra.kg);
      expect(UnidadCompra.deCodigo('pieza'), UnidadCompra.pieza);
      expect(UnidadCompra.deCodigo('libra'), isNull);
      expect(UnidadCompra.deCodigo(''), isNull);
      expect(UnidadCompra.deCodigo(null), isNull);
    });

    test('solo kg-g y l-ml se convierten', () {
      expect(
        UnidadCompra.values.where((u) => u.seConvierte).map((u) => u.codigo),
        ['kg', 'g', 'l', 'ml'],
      );
    });

    test('etiqueta de cantidad con singular y plural', () {
      expect(UnidadCompra.kg.etiquetaCantidad(2500), '2.5 kg');
      expect(UnidadCompra.pieza.etiquetaCantidad(1000), '1 pieza');
      expect(UnidadCompra.pieza.etiquetaCantidad(3000), '3 piezas');
    });
  });

  group('renglón', () {
    test('tienda y unidad son opcionales y se limpian', () {
      final i = _pendiente(
        '1',
        tienda: '  Súper  Norte ',
        unidad: UnidadCompra.kg,
      );
      expect(i.comercio, 'Súper Norte');
      expect(i.unidad, UnidadCompra.kg);
      expect(_pendiente('2').comercio, isNull);
      expect(_pendiente('2').unidad, isNull);
    });

    test('editar: null conserva; poner cambia; quitar vacía', () {
      final i = _pendiente('1', tienda: 'Bodega', unidad: UnidadCompra.kg);
      expect(i.editar(nombre: 'Arroz largo').comercio, 'Bodega');
      expect(i.editar(nombre: 'Arroz largo').unidad, UnidadCompra.kg);
      expect(i.editar(comercio: 'Mercado').comercio, 'Mercado');
      expect(i.editar(unidad: UnidadCompra.g).unidad, UnidadCompra.g);
      expect(i.editar(quitarComercio: true).comercio, isNull);
      expect(i.editar(quitarUnidad: true).unidad, isNull);
      expect(i.editar(quitarComercio: true).unidad, UnidadCompra.kg);
    });

    test('poner y quitar lo mismo a la vez se rechaza (como el servidor)', () {
      final i = _pendiente('1', tienda: 'Bodega');
      expect(
        () => i.editar(comercio: 'Otra', quitarComercio: true),
        throwsA(
          isA<ErrorPresupuestoSimple>().having(
            (e) => e.mensaje,
            'mensaje',
            'Indica la tienda o la unidad, o quítalas; no las dos cosas.',
          ),
        ),
      );
      expect(
        () => i.editar(unidad: UnidadCompra.l, quitarUnidad: true),
        throwsA(isA<ErrorPresupuestoSimple>()),
      );
      expect(
        () => i.marcarComprado(
          porId: _ana,
          en: DateTime(2026, 12, 8),
          comercio: 'Otra',
          quitarComercio: true,
        ),
        throwsA(isA<ErrorPresupuestoSimple>()),
      );
    });

    test('marcar comprado guarda la tienda y la unidad del ticket', () {
      final c = _pendiente('1').marcarComprado(
        porId: _ana,
        en: DateTime(2026, 12, 8, 12),
        precioUnitarioCentavos: 3800,
        comercio: 'Bodega',
        unidad: UnidadCompra.kg,
      );
      expect(c.comercio, 'Bodega');
      expect(c.unidad, UnidadCompra.kg);
    });

    test('marcar comprado sin decir nada conserva lo planeado', () {
      final c = _pendiente(
        '1',
        tienda: 'Bodega',
        unidad: UnidadCompra.kg,
      ).marcarComprado(porId: _ana, en: DateTime(2026, 12, 8, 12));
      expect(c.comercio, 'Bodega');
      expect(c.unidad, UnidadCompra.kg);
    });

    test('un comprado no cambia de tienda ni de unidad (ni se edita)', () {
      final c = _pendiente(
        '1',
        tienda: 'Bodega',
        unidad: UnidadCompra.kg,
      ).marcarComprado(porId: _ana, en: DateTime(2026, 12, 8, 12));
      expect(
        () => c.editar(comercio: 'Mercado'),
        throwsA(isA<ErrorPresupuestoSimple>()),
      );
      expect(
        () => c.marcarComprado(
          porId: _ana,
          en: DateTime(2026, 12, 9),
          comercio: 'Mercado',
        ),
        throwsA(isA<ErrorPresupuestoSimple>()),
      );
    });

    test('regresar a pendiente conserva tienda y unidad', () {
      final c = _pendiente('1').marcarComprado(
        porId: _ana,
        en: DateTime(2026, 12, 8, 12),
        comercio: 'Bodega',
        unidad: UnidadCompra.l,
      );
      final p = c.regresarAPendiente();
      expect(p.comercio, 'Bodega');
      expect(p.unidad, UnidadCompra.l);
    });

    test('tienda y unidad no cambian los totales ni el resumen', () {
      final con = _pendiente(
        '1',
        tienda: 'Bodega',
        unidad: UnidadCompra.kg,
      ).editar(precioUnitarioCentavos: 3800, cantidadMilesimas: 2500);
      final sin = _pendiente('1')
          .editar(precioUnitarioCentavos: 3800, cantidadMilesimas: 2500);
      expect(con.totalCentavos, sin.totalCentavos);
      expect(con.totalCentavos, 9500);
    });

    test('la voz no recibe tienda ni unidad', () {
      final i = _pendiente(
        '1',
        tienda: 'Bodega Secreta',
        unidad: UnidadCompra.kg,
      );
      final texto = pendientesSinDinero([i]).map((r) => r.lectura).join('. ');
      expect(texto.toLowerCase(), isNot(contains('bodega')));
      expect(texto, isNot(contains('kg')));
    });
  });

  group('comparación por tienda y por unidad', () {
    test('sin tienda ni unidad: un solo grupo «sin unidad», sin tiendas', () {
      final h = historialPorProducto([
        _comprado('1', 'Leche', precio: 2800, cuando: DateTime(2026, 12, 2)),
        _comprado('2', 'Leche', precio: 3000, cuando: DateTime(2026, 12, 9)),
      ]).single;
      expect(h.tieneTiendaOUnidad, isFalse);
      expect(h.grupos, hasLength(1));
      final g = h.grupos.single;
      expect(g.base, BaseDeComparacion.sinUnidad);
      expect(g.tiendas, isEmpty);
      expect(g.tiendaMasBarata, isNull);
      expect(g.sinTienda, 2);
      // Lo de siempre no cambia.
      expect(h.ultimoCentavos, 3000);
      expect(h.cambioCentavos, 200);
      expect(h.minimoCentavos, 2800);
    });

    test('«por kilo»: kg y g se convierten (1 kg = 1000 g)', () {
      final h = historialPorProducto([
        _comprado(
          '1',
          'Frijol',
          precio: 4200,
          cuando: DateTime(2026, 12, 2),
          tienda: 'Bodega',
          unidad: UnidadCompra.kg,
        ),
        // 4 centavos el gramo = \$40.00 el kilo.
        _comprado(
          '2',
          'Frijol',
          precio: 4,
          cuando: DateTime(2026, 12, 9),
          tienda: 'Mercado',
          unidad: UnidadCompra.g,
          milesimas: 500000,
        ),
      ]).single;
      expect(h.grupos, hasLength(1));
      final g = h.grupos.single;
      expect(g.base, BaseDeComparacion.porKilo);
      expect(g.compras.map((c) => c.precioComparableCentavos), [4000, 4200]);
      expect(g.ultimoCentavos, 4000);
      expect(g.cambioCentavos, -200);
      expect(g.minimoCentavos, 4000);
      expect(g.maximoCentavos, 4200);
      expect(g.promedioCentavos, 4100);
      expect(g.tiendas.map((t) => t.nombre), ['Mercado', 'Bodega']);
      expect(g.tiendaMasBarata!.nombre, 'Mercado');
      expect(g.diferenciaEntreTiendasCentavos, 200);
    });

    test('«por litro»: l y ml se convierten; kg y l no se mezclan', () {
      final h = historialPorProducto([
        _comprado(
          '1',
          'Aceite',
          precio: 5200,
          cuando: DateTime(2026, 12, 2),
          tienda: 'Bodega',
          unidad: UnidadCompra.l,
        ),
        _comprado(
          '2',
          'Aceite',
          precio: 5,
          cuando: DateTime(2026, 12, 9),
          tienda: 'Bodega',
          unidad: UnidadCompra.ml,
        ),
        _comprado(
          '3',
          'Aceite',
          precio: 9000,
          cuando: DateTime(2026, 12, 8),
          tienda: 'Bodega',
          unidad: UnidadCompra.kg,
        ),
      ]).single;
      expect(h.grupos.map((g) => g.base), [
        BaseDeComparacion.porLitro,
        BaseDeComparacion.porKilo,
      ]);
      final litro = h.grupos.first;
      expect(litro.compras.map((c) => c.precioComparableCentavos), [
        5000,
        5200,
      ]);
      expect(litro.promedioCentavos, 5100);
      // El kilo no se mezcla con el litro.
      expect(h.grupos.last.compras.single.precioComparableCentavos, 9000);
    });

    test('las demás unidades no se convierten: cada una es su grupo', () {
      final h = historialPorProducto([
        _comprado(
          '1',
          'Huevo',
          precio: 300,
          cuando: DateTime(2026, 12, 2),
          unidad: UnidadCompra.pieza,
        ),
        _comprado(
          '2',
          'Huevo',
          precio: 4200,
          cuando: DateTime(2026, 12, 3),
          unidad: UnidadCompra.docena,
        ),
        _comprado(
          '3',
          'Huevo',
          precio: 3500,
          cuando: DateTime(2026, 12, 4),
          unidad: UnidadCompra.docena,
        ),
      ]).single;
      expect(h.grupos, hasLength(2));
      final docena = h.grupos.first;
      expect(docena.base, BaseDeComparacion.mismaUnidad);
      expect(docena.unidad, UnidadCompra.docena);
      expect(docena.compras.map((c) => c.precioComparableCentavos), [
        3500,
        4200,
      ]);
      final pieza = h.grupos.last;
      expect(pieza.unidad, UnidadCompra.pieza);
      expect(pieza.compras, hasLength(1));
      // Nunca se divide una docena entre 12.
      expect(pieza.maximoCentavos, 300);
    });

    test('compras sin unidad no se mezclan con las que sí la tienen', () {
      final h = historialPorProducto([
        _comprado('1', 'Arroz', precio: 3000, cuando: DateTime(2026, 12, 2)),
        _comprado(
          '2',
          'Arroz',
          precio: 2900,
          cuando: DateTime(2026, 12, 3),
          unidad: UnidadCompra.kg,
        ),
      ]).single;
      expect(h.tieneTiendaOUnidad, isTrue);
      expect(h.grupos.map((g) => g.base), [
        BaseDeComparacion.porKilo,
        BaseDeComparacion.sinUnidad,
      ]);
    });

    test('tiendas: mínimo, máximo y promedio por tienda y la más barata', () {
      final h = historialPorProducto([
        _comprado(
          '1',
          'Leche',
          precio: 2800,
          cuando: DateTime(2026, 12, 1),
          tienda: 'Bodega',
          unidad: UnidadCompra.l,
        ),
        _comprado(
          '2',
          'Leche',
          precio: 3000,
          cuando: DateTime(2026, 12, 8),
          tienda: 'bodega',
          unidad: UnidadCompra.l,
        ),
        _comprado(
          '3',
          'Leche',
          precio: 2900,
          cuando: DateTime(2026, 12, 5),
          tienda: 'Mercado',
          unidad: UnidadCompra.l,
        ),
      ]).single;
      final g = h.grupos.single;
      // «Bodega» y «bodega» son la misma tienda al comparar.
      expect(g.tiendas, hasLength(2));
      final bodega = g.tiendas.firstWhere((t) => t.clave == 'bodega');
      expect(bodega.compras, hasLength(2));
      expect(bodega.nombre, 'bodega'); // la escritura más reciente
      expect(bodega.minimoCentavos, 2800);
      expect(bodega.maximoCentavos, 3000);
      expect(bodega.promedioCentavos, 2900);
      expect(bodega.ultimoCentavos, 3000);
      final mercado = g.tiendas.firstWhere((t) => t.clave == 'mercado');
      expect(mercado.promedioCentavos, 2900);
      // Se ordena por ÚLTIMO precio: Mercado $29.00 antes que bodega $30.00,
      // aunque ambas promedien lo mismo.
      expect(g.tiendas.map((t) => t.clave), ['mercado', 'bodega']);
      expect(g.tiendas.first.ultimaFecha, DateTime(2026, 12, 5));
      expect(g.tiendaMasBarata!.nombre, 'Mercado');
      expect(g.diferenciaEntreTiendasCentavos, 100);
    });

    test('la más barata es por ÚLTIMO precio, no por promedio', () {
      final g = historialPorProducto([
        // Sol: 50.00 y luego 30.00 (promedio 40.00, último 30.00).
        _comprado(
          '1',
          'Arroz',
          precio: 5000,
          cuando: DateTime(2026, 12, 1),
          tienda: 'Sol',
          unidad: UnidadCompra.kg,
        ),
        _comprado(
          '2',
          'Arroz',
          precio: 3000,
          cuando: DateTime(2026, 12, 8),
          tienda: 'Sol',
          unidad: UnidadCompra.kg,
        ),
        // Luna: 35.00 una vez (promedio 35.00, último 35.00).
        _comprado(
          '3',
          'Arroz',
          precio: 3500,
          cuando: DateTime(2026, 12, 5),
          tienda: 'Luna',
          unidad: UnidadCompra.kg,
        ),
      ]).single.grupos.single;
      expect(g.tiendaMasBarata!.nombre, 'Sol');
      expect(g.tiendas.map((t) => t.nombre), ['Sol', 'Luna']);
      final sol = g.tiendas.first;
      expect(sol.ultimoCentavos, 3000);
      expect(sol.promedioCentavos, 4000);
      expect(sol.minimoCentavos, 3000);
      expect(sol.maximoCentavos, 5000);
      expect(g.diferenciaEntreTiendasCentavos, 500);
    });

    test('una oferta vieja no corona: lo último que costó manda', () {
      final g = historialPorProducto([
        _comprado(
          '1',
          'Atún',
          precio: 1800,
          cuando: DateTime(2026, 11, 1),
          tienda: 'Sol',
        ),
        _comprado(
          '2',
          'Atún',
          precio: 2600,
          cuando: DateTime(2026, 12, 8),
          tienda: 'Sol',
        ),
        _comprado(
          '3',
          'Atún',
          precio: 2200,
          cuando: DateTime(2026, 12, 2),
          tienda: 'Luna',
        ),
      ]).single.grupos.single;
      expect(g.tiendaMasBarata!.nombre, 'Luna');
      final sol = g.tiendas.last;
      expect(sol.minimoCentavos, 1800);
      expect(sol.maximoCentavos, 2600);
    });

    test('varias tiendas, de menor a mayor último precio; empate: sin única '
        'más barata', () {
      final g = historialPorProducto([
        _comprado(
          '1',
          'Pan',
          precio: 2000,
          cuando: DateTime(2026, 12, 1),
          tienda: 'C',
        ),
        _comprado(
          '2',
          'Pan',
          precio: 1500,
          cuando: DateTime(2026, 12, 2),
          tienda: 'A',
        ),
        _comprado(
          '3',
          'Pan',
          precio: 1800,
          cuando: DateTime(2026, 12, 3),
          tienda: 'B',
        ),
        _comprado(
          '4',
          'Pan',
          precio: 1500,
          cuando: DateTime(2026, 12, 4),
          tienda: 'D',
        ),
      ]).single.grupos.single;
      expect(g.tiendas.map((t) => t.nombre), ['A', 'D', 'B', 'C']);
      expect(g.tiendaMasBarata, isNull, reason: 'A y D empatan');
      final h2 = historialPorProducto([
        _comprado(
          '1',
          'Pan',
          precio: 1500,
          cuando: DateTime(2026, 12, 1),
          tienda: 'A',
        ),
        _comprado(
          '2',
          'Pan',
          precio: 1500,
          cuando: DateTime(2026, 12, 2),
          tienda: 'B',
        ),
      ]).single.grupos.single;
      expect(h2.tiendaMasBarata, isNull);
      expect(h2.diferenciaEntreTiendasCentavos, isNull);
    });

    test(
      'manojo, bolsa y rollo no se convierten entre sí ni a otra unidad',
      () {
        final h = historialPorProducto([
          _comprado(
            '1',
            'Cilantro',
            precio: 500,
            cuando: DateTime(2026, 12, 1),
            unidad: UnidadCompra.manojo,
          ),
          _comprado(
            '2',
            'Cilantro',
            precio: 900,
            cuando: DateTime(2026, 12, 2),
            unidad: UnidadCompra.bolsa,
          ),
          _comprado(
            '3',
            'Cilantro',
            precio: 700,
            cuando: DateTime(2026, 12, 3),
            unidad: UnidadCompra.rollo,
          ),
          _comprado(
            '4',
            'Cilantro',
            precio: 400,
            cuando: DateTime(2026, 12, 4),
            unidad: UnidadCompra.pieza,
          ),
        ]).single;
        expect(h.grupos, hasLength(4));
        expect(h.grupos.map((g) => g.unidad), [
          UnidadCompra.pieza,
          UnidadCompra.rollo,
          UnidadCompra.bolsa,
          UnidadCompra.manojo,
        ]);
        expect(
          h.grupos.every((g) => g.base == BaseDeComparacion.mismaUnidad),
          isTrue,
        );
        expect(h.grupos.map((g) => g.compras.single.precioComparableCentavos), [
          400,
          700,
          900,
          500,
        ]);
        for (final u in [
          UnidadCompra.manojo,
          UnidadCompra.bolsa,
          UnidadCompra.rollo,
        ]) {
          expect(u.seConvierte, isFalse);
          expect(u.factorABase, 1);
          expect(u.familia, FamiliaUnidad.otra);
        }
        expect(UnidadCompra.manojo.etiquetaCantidad(2500), '2.5 manojos');
        expect(UnidadCompra.bolsa.etiquetaCantidad(1000), '1 bolsa');
        expect(UnidadCompra.deCodigo(' ROLLO '), UnidadCompra.rollo);
        expect(UnidadCompra.deCodigo('manojos'), isNull);
      },
    );

    test('una sola tienda no es «la más barata»', () {
      final g = historialPorProducto([
        _comprado(
          '1',
          'Pan',
          precio: 1500,
          cuando: DateTime(2026, 12, 1),
          tienda: 'Panadería Sol',
        ),
      ]).single.grupos.single;
      expect(g.tiendas, hasLength(1));
      expect(g.tiendaMasBarata, isNull);
    });

    test('compras sin tienda no entran a la comparación pero se cuentan', () {
      final g = historialPorProducto([
        _comprado(
          '1',
          'Pan',
          precio: 1500,
          cuando: DateTime(2026, 12, 1),
          tienda: 'Sol',
        ),
        _comprado(
          '2',
          'Pan',
          precio: 1200,
          cuando: DateTime(2026, 12, 2),
          tienda: 'Luna',
        ),
        _comprado('3', 'Pan', precio: 100, cuando: DateTime(2026, 12, 3)),
      ]).single.grupos.single;
      expect(g.conTienda, 2);
      expect(g.sinTienda, 1);
      expect(g.tiendas.map((t) => t.nombre), ['Luna', 'Sol']);
      expect(g.tiendaMasBarata!.nombre, 'Luna');
    });

    test('promedio por tienda redondea medios lejos de cero (R1)', () {
      final g = historialPorProducto([
        _comprado(
          '1',
          'Sal',
          precio: 101,
          cuando: DateTime(2026, 12, 1),
          tienda: 'A',
        ),
        _comprado(
          '2',
          'Sal',
          precio: 100,
          cuando: DateTime(2026, 12, 2),
          tienda: 'A',
        ),
      ]).single.grupos.single;
      expect(g.tiendas.single.promedioCentavos, 101);
    });

    test('lo comprado sin precio sigue sin entrar (no se inventa)', () {
      final i = ItemLista(
        id: 'x',
        nombre: 'Sal',
        cantidadMilesimas: 1000,
        agregadoPorId: _ana,
        agregadoEn: DateTime(2026, 12, 1),
        comprado: true,
        compradoEn: DateTime(2026, 12, 2),
        compradoPorId: _ana,
        comercio: 'Sol',
        unidad: UnidadCompra.kg,
      );
      expect(historialPorProducto([i]), isEmpty);
    });
  });
}
