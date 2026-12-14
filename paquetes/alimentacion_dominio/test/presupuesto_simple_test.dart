import 'package:alimentacion_dominio/alimentacion_dominio.dart';
import 'package:test/test.dart';

import 'ejemplo.dart';

ResumenSemana resumen1({
  List<ItemLista>? items,
  List<MontoSemanal>? montos,
  DateTime? hoy,
}) => resumenDeSemana(
  items: items ?? listaEjemplo(),
  montos: montos ?? montoEjemplo,
  semana: semana1,
  hoy: hoy ?? hoySemana1,
);

void main() {
  group('restante (criterios 2 y 3)', () {
    test('lista de ejemplo: comprometido 28088, restante 121912', () {
      final r = resumen1();
      expect(r.montoCentavos, 150000);
      expect(r.gastadoCentavos, 0);
      expect(r.porComprarCentavos, 28088);
      expect(r.comprometidoCentavos, 28088);
      expect(r.restanteCentavos, 121912);
      expect(r.sobregiroCentavos, 0);
      expect(r.sinPrecio, 1);
      expect(r.productos, 6);
      expect(r.comprados, 0);
      expect(r.pendientes, 6);
      expect(r.estado, EstadoPresupuesto.dentro);
    });

    test('leche comprada a \$30.00: gastado 6000, por comprar 22388', () {
      final items = listaEjemplo();
      items[0] = items[0].marcarComprado(
        porId: ana,
        en: DateTime(2026, 12, 9, 18),
        precioUnitarioCentavos: 3000,
      );
      final r = resumen1(items: items);
      expect(items[0].totalCentavos, 6000);
      expect(r.gastadoCentavos, 6000);
      expect(r.porComprarCentavos, 22388);
      expect(r.comprometidoCentavos, 28388);
      expect(r.restanteCentavos, 121612);
      expect(r.comprados, 1);
      expect(r.pendientes, 5);
    });

    test('un renglón sin precio no suma ni se inventa un precio', () {
      final r = resumen1(items: [listaEjemplo().last]);
      expect(r.comprometidoCentavos, 0);
      expect(r.restanteCentavos, 150000);
      expect(r.sinPrecio, 1);
    });

    test('lista vacía: restante = monto', () {
      final r = resumen1(items: []);
      expect(r.restanteCentavos, 150000);
      expect(r.productos, 0);
    });
  });

  group('sobregiro y estado (criterios 4 y 5)', () {
    test('monto 20000: restante -8088, sobregiro 8088, pasado', () {
      final r = resumen1(
        montos: [MontoSemanal(semana: semana1, centavos: 20000)],
      );
      expect(r.restanteCentavos, -8088);
      expect(r.sobregiroCentavos, 8088);
      expect(r.estado, EstadoPresupuesto.pasado);
    });

    test('umbrales exactos con monto 150000', () {
      EstadoPresupuesto e(int restante) =>
          estadoDe(montoCentavos: 150000, restanteCentavos: restante);
      expect(e(15000), EstadoPresupuesto.cerca);
      expect(e(15001), EstadoPresupuesto.dentro);
      expect(e(0), EstadoPresupuesto.cerca);
      expect(e(-1), EstadoPresupuesto.pasado);
    });

    test('el umbral es configurable y exacto (sin decimales)', () {
      // 5 % de 150000 = 7500.
      EstadoPresupuesto e(int r) => estadoDe(
        montoCentavos: 150000,
        restanteCentavos: r,
        umbralCercaPuntosBase: 500,
      );
      expect(e(7500), EstadoPresupuesto.cerca);
      expect(e(7501), EstadoPresupuesto.dentro);
    });

    test('con monto 1 centavo no se rompe', () {
      expect(
        estadoDe(montoCentavos: 1, restanteCentavos: 0),
        EstadoPresupuesto.cerca,
      );
    });
  });

  group('sin monto (criterio 6)', () {
    test('totales sí, restante y sobregiro no', () {
      final r = resumen1(montos: const []);
      expect(r.montoCentavos, isNull);
      expect(r.restanteCentavos, isNull);
      expect(r.sobregiroCentavos, 0);
      expect(r.estado, EstadoPresupuesto.sinMonto);
      expect(r.comprometidoCentavos, 28088);
    });
  });

  group('monto heredado (criterio 7)', () {
    final montos = [
      MontoSemanal(semana: semana1, centavos: 150000),
      MontoSemanal(semana: semana2, centavos: 160000),
    ];
    test('cada semana usa el último fijado en ella o antes', () {
      expect(montoVigente(montos, DateTime(2026, 12, 7)), 150000);
      expect(montoVigente(montos, DateTime(2026, 12, 13)), 150000);
      expect(montoVigente(montos, DateTime(2026, 12, 14)), 160000);
      expect(montoVigente(montos, DateTime(2026, 12, 28)), 160000);
    });
    test('antes de toda fijación no hay monto', () {
      expect(montoVigente(montos, DateTime(2026, 11, 30)), isNull);
      expect(montoVigente(const [], DateTime(2026, 12, 7)), isNull);
    });
    test('no importa el orden de la lista', () {
      expect(montoVigente(montos.reversed, DateTime(2026, 12, 8)), 150000);
      expect(montoVigente(montos.reversed, DateTime(2026, 12, 15)), 160000);
    });
    test('dos montos en la misma semana: gana el último de la lista', () {
      final dos = [
        MontoSemanal(semana: semana1, centavos: 100000),
        MontoSemanal(semana: semana1, centavos: 120000),
      ];
      expect(montoVigente(dos, semana1), 120000);
    });
  });

  group('arrastre y semana de cada renglón (criterios 8 a 10)', () {
    final hoySemana2 = DateTime(2026, 12, 15, 9);

    test('un pendiente de la semana 1 aparece en la 2 como arrastrado', () {
      final l = listaDeSemana(listaEjemplo(), semana: semana2, hoy: hoySemana2);
      expect(l.length, 6);
      expect(l.every((e) => e.arrastrado), isTrue);
      final r = resumenDeSemana(
        items: listaEjemplo(),
        montos: montoEjemplo,
        semana: semana2,
        hoy: hoySemana2,
      );
      expect(r.porComprarCentavos, 28088);
      expect(r.montoCentavos, 150000); // heredado
    });

    test('...y ya no cuenta en la semana 1 (solo ahí, una vez)', () {
      final r = resumenDeSemana(
        items: listaEjemplo(),
        montos: montoEjemplo,
        semana: semana1,
        hoy: hoySemana2,
      );
      expect(r.productos, 0);
      expect(r.comprometidoCentavos, 0);
      expect(r.restanteCentavos, 150000);
    });

    test(
      'compra tardía: agregada el 9/dic, comprada el 14/dic cuenta el 14',
      () {
        final items = listaEjemplo();
        items[0] = items[0].marcarComprado(
          porId: ana,
          en: DateTime(2026, 12, 14, 8),
        );
        final r1 = resumenDeSemana(
          items: items,
          montos: montoEjemplo,
          semana: semana1,
          hoy: hoySemana2,
        );
        final r2 = resumenDeSemana(
          items: items,
          montos: montoEjemplo,
          semana: semana2,
          hoy: hoySemana2,
        );
        expect(r1.gastadoCentavos, 0);
        expect(r2.gastadoCentavos, 5700);
        expect(r2.comprados, 1);
        // la leche comprada no se marca como arrastrada
        final leche = listaDeSemana(
          items,
          semana: semana2,
          hoy: hoySemana2,
        ).firstWhere((e) => e.item.id == 'i1');
        expect(leche.arrastrado, isFalse);
      },
    );

    test('frontera: domingo 23:59 es de la semana 1, lunes 00:00 de la 2', () {
      final base = listaEjemplo()[0];
      final domingo = base.marcarComprado(
        porId: ana,
        en: DateTime(2026, 12, 13, 23, 59),
      );
      final lunes = base.marcarComprado(porId: ana, en: DateTime(2026, 12, 14));
      expect(semanaEfectiva(domingo, DateTime(2026, 12, 20)), semana1);
      expect(semanaEfectiva(lunes, DateTime(2026, 12, 20)), semana2);
    });

    test('una semana pasada solo muestra lo comprado en ella', () {
      final items = listaEjemplo();
      items[1] = items[1].marcarComprado(
        porId: beto,
        en: DateTime(2026, 12, 10),
      );
      final l = listaDeSemana(items, semana: semana1, hoy: hoySemana2);
      expect(l.map((e) => e.item.id), ['i2']);
    });

    test('un pendiente planeado para una semana futura no se adelanta', () {
      final futuro = ItemLista(
        id: 'f1',
        nombre: 'Pastel',
        cantidadMilesimas: 1000,
        precioUnitarioCentavos: 25000,
        agregadoPorId: ana,
        agregadoEn: DateTime(2026, 12, 9),
        semana: DateTime(2026, 12, 21),
      );
      expect(semanaEfectiva(futuro, hoySemana1), DateTime.utc(2026, 12, 21));
      final actual = listaDeSemana([futuro], semana: semana1, hoy: hoySemana1);
      expect(actual, isEmpty);
      final s3 = listaDeSemana(
        [futuro],
        semana: DateTime(2026, 12, 21),
        hoy: hoySemana1,
      );
      expect(s3.single.arrastrado, isFalse);
    });

    test(
      'pendientes primero, comprados abajo, cada grupo por orden de alta',
      () {
        final items = listaEjemplo();
        items[0] = items[0].marcarComprado(
          porId: ana,
          en: DateTime(2026, 12, 9, 15),
        );
        final l = listaDeSemana(items, semana: semana1, hoy: hoySemana1);
        expect(l.map((e) => e.item.id), ['i2', 'i3', 'i4', 'i5', 'i6', 'i1']);
      },
    );
  });

  group('resumen por semanas (criterio 18)', () {
    test('cada semana por separado; lo gastado suma todas las compras', () {
      final items = listaEjemplo();
      items[0] = items[0].marcarComprado(
        porId: ana,
        en: DateTime(2026, 12, 10, 10),
      );
      items[2] = items[2].marcarComprado(
        porId: ana,
        en: DateTime(2026, 12, 15, 10),
      );
      final rs = resumenesPorSemana(
        items: items,
        montos: montoEjemplo,
        desde: DateTime(2026, 12, 7),
        hasta: DateTime(2026, 12, 14),
        hoy: DateTime(2026, 12, 16),
      );
      expect(rs.length, 2);
      expect(rs[0].semana, semana1);
      expect(rs[1].semana, semana2);
      expect(rs[0].gastadoCentavos, 5700);
      expect(rs[1].gastadoCentavos, 11238);
      expect(rs[0].gastadoCentavos + rs[1].gastadoCentavos, 5700 + 11238);
      // Pendientes: i2, i4, i5 (+ pan sin precio) arrastrados a la semana 2.
      expect(rs[0].porComprarCentavos, 0);
      expect(rs[1].porComprarCentavos, 2400 + 2400 + 6350);
      expect(rs[1].restanteCentavos, 150000 - 11238 - (2400 + 2400 + 6350));
    });
  });

  group('quién agregó (criterio 11)', () {
    test('suma lo mismo que el comprometido y no reparte deudas', () {
      final items = listaEjemplo();
      final aportes = aportesPorPersona(items);
      expect(aportes.map((a) => a.personaId), [ana, beto]);
      final a = aportes[0];
      final b = aportes[1];
      expect(a.productos, 3);
      expect(a.porComprarCentavos, 5700 + 11238 + 6350);
      expect(b.productos, 3);
      expect(b.sinPrecio, 1);
      expect(b.comprometidoCentavos, 2400 + 2400);
      expect(
        aportes.fold<int>(0, (s, x) => s + x.comprometidoCentavos),
        resumen1().comprometidoCentavos,
      );
      expect(aportes.fold<int>(0, (s, x) => s + x.productos), 6);
    });

    test(
      'separa lo gastado de lo pendiente por quien agregó, no por quien compró',
      () {
        final items = listaEjemplo();
        items[0] = items[0].marcarComprado(
          porId: beto,
          en: DateTime(2026, 12, 9, 17),
        );
        final a = aportesPorPersona(items)
            .firstWhere((x) => x.personaId == ana);
        expect(a.gastadoCentavos, 5700);
        expect(a.porComprarCentavos, 11238 + 6350);
      },
    );
  });

  group('aviso al agregar (criterio 12)', () {
    ItemLista nuevo(int precio, {int cantidad = 1000}) => ItemLista(
      id: 'n',
      nombre: 'Algo',
      cantidadMilesimas: cantidad,
      precioUnitarioCentavos: precio,
      agregadoPorId: ana,
      agregadoEn: DateTime(2026, 12, 9),
    );

    test('130000 con restante 121912 deja -8088 y avisa que pasa', () {
      final s = simularAgregar(resumen1(), nuevo(130000));
      expect(s.costoCentavos, 130000);
      expect(s.restanteDespuesCentavos, -8088);
      expect(s.pasaDelMonto, isTrue);
      expect(s.yaEstabaPasado, isFalse);
      expect(s.sobregiroDespuesCentavos, 8088);
      expect(s.estadoDespues, EstadoPresupuesto.pasado);
    });

    test('ya pasado: 5700 más deja un sobregiro de 13788', () {
      final pasado = resumen1(
        montos: [MontoSemanal(semana: semana1, centavos: 20000)],
      );
      final s = simularAgregar(pasado, nuevo(2850, cantidad: 2000));
      expect(s.yaEstabaPasado, isTrue);
      expect(s.sobregiroAntesCentavos, 8088);
      expect(s.sobregiroDespuesCentavos, 13788);
      expect(s.pasaDelMonto, isTrue);
    });

    test('cabe: no avisa y el estado sigue dentro', () {
      final s = simularAgregar(resumen1(), nuevo(1000));
      expect(s.pasaDelMonto, isFalse);
      expect(s.restanteDespuesCentavos, 120912);
      expect(s.estadoDespues, EstadoPresupuesto.dentro);
    });

    test('sin precio: no suma y lo dice', () {
      final sinPrecio = ItemLista(
        id: 'n2',
        nombre: 'Sal',
        cantidadMilesimas: 1000,
        agregadoPorId: ana,
        agregadoEn: DateTime(2026, 12, 9),
      );
      final s = simularAgregar(resumen1(), sinPrecio);
      expect(s.sinPrecio, isTrue);
      expect(s.costoCentavos, 0);
      expect(s.restanteDespuesCentavos, 121912);
    });

    test('sin monto: no hay aviso de sobregiro', () {
      final s = simularAgregar(resumen1(montos: const []), nuevo(130000));
      expect(s.restanteDespuesCentavos, isNull);
      expect(s.pasaDelMonto, isFalse);
      expect(s.estadoDespues, EstadoPresupuesto.sinMonto);
    });
  });

  group('validación (criterio 13)', () {
    ItemLista crear({
      String id = 'x',
      String nombre = 'Leche',
      int cantidad = 1000,
      int? precio = 100,
      DateTime? semana,
    }) => ItemLista(
      id: id,
      nombre: nombre,
      cantidadMilesimas: cantidad,
      precioUnitarioCentavos: precio,
      agregadoPorId: ana,
      agregadoEn: DateTime(2026, 12, 9),
      semana: semana,
    );
    Matcher rechaza() => throwsA(isA<ErrorPresupuestoSimple>());

    test('nombre vacío o solo espacios', () {
      expect(() => crear(nombre: ''), rechaza());
      expect(() => crear(nombre: '   '), rechaza());
    });
    test('nombre de más de 80 caracteres', () {
      expect(() => crear(nombre: 'a' * 81), rechaza());
      expect(crear(nombre: 'a' * 80).nombre.length, 80);
    });
    test('el nombre se limpia', () {
      expect(crear(nombre: '  Leche   entera ').nombre, 'Leche entera');
    });
    test('cantidad 0, negativa o mayor que 9,999.999', () {
      expect(() => crear(cantidad: 0), rechaza());
      expect(() => crear(cantidad: -5), rechaza());
      expect(() => crear(cantidad: 10000000), rechaza());
      expect(crear(cantidad: 1).cantidadMilesimas, 1);
      expect(crear(cantidad: 9999999).cantidadMilesimas, 9999999);
    });
    test('precio 0, negativo o mayor que \$100,000.00; nulo sí', () {
      expect(() => crear(precio: 0), rechaza());
      expect(() => crear(precio: -1), rechaza());
      expect(() => crear(precio: 10000001), rechaza());
      expect(crear(precio: 10000000).precioUnitarioCentavos, 10000000);
      expect(crear(precio: null).tienePrecio, isFalse);
      expect(crear(precio: null).totalCentavos, isNull);
    });
    test('la semana debe ser lunes', () {
      expect(() => crear(semana: DateTime(2026, 12, 9)), rechaza());
      expect(crear(semana: DateTime(2026, 12, 7)).semana, semana1);
    });
    test('por omisión la semana es la del alta', () {
      expect(crear().semana, semana1);
    });
    test('id vacío y compra incompleta', () {
      expect(() => crear(id: ' '), rechaza());
      expect(
        () => ItemLista(
          id: 'x',
          nombre: 'a',
          cantidadMilesimas: 1000,
          agregadoPorId: ana,
          agregadoEn: DateTime(2026, 12, 9),
          comprado: true,
        ),
        rechaza(),
      );
      expect(
        () => ItemLista(
          id: 'x',
          nombre: 'a',
          cantidadMilesimas: 1000,
          agregadoPorId: ana,
          agregadoEn: DateTime(2026, 12, 9),
          compradoEn: DateTime(2026, 12, 9),
          compradoPorId: ana,
        ),
        rechaza(),
      );
    });
    test(
      'monto semanal: mayor que cero, de hasta \$1,000,000.00 y en lunes',
      () {
        expect(() => MontoSemanal(semana: semana1, centavos: 0), rechaza());
        expect(() => MontoSemanal(semana: semana1, centavos: -1), rechaza());
        expect(
          () => MontoSemanal(semana: semana1, centavos: 100000001),
          rechaza(),
        );
        expect(
          () => MontoSemanal(semana: DateTime(2026, 12, 9), centavos: 100),
          rechaza(),
        );
        expect(MontoSemanal(semana: semana1, centavos: 1).centavos, 1);
      },
    );
    test('el mensaje va en español', () {
      try {
        crear(nombre: '');
        fail('debía lanzar');
      } on ErrorPresupuestoSimple catch (e) {
        expect(e.mensaje, contains('nombre'));
      }
    });
  });

  group('editar, comprar y regresar (criterio 14)', () {
    final base = listaEjemplo()[0];

    test('editar un pendiente cambia lo pedido y conserva lo demás', () {
      final e = base.editar(
        nombre: 'Leche light',
        precioUnitarioCentavos: 3000,
      );
      expect(e.nombre, 'Leche light');
      expect(e.precioUnitarioCentavos, 3000);
      expect(e.cantidadMilesimas, 2000);
      expect(e.agregadoPorId, ana);
      expect(e.id, base.id);
      expect(base.precioUnitarioCentavos, 2850); // inmutable
    });
    test('quitarPrecio lo deja sin precio', () {
      expect(base.editar(quitarPrecio: true).tienePrecio, isFalse);
    });
    test('un comprado no se edita ni se compra otra vez', () {
      final c = base.marcarComprado(porId: beto, en: DateTime(2026, 12, 9, 17));
      expect(
        () => c.editar(nombre: 'x'),
        throwsA(isA<ErrorPresupuestoSimple>()),
      );
      expect(
        () => c.marcarComprado(porId: beto, en: DateTime(2026, 12, 9, 18)),
        throwsA(isA<ErrorPresupuestoSimple>()),
      );
    });
    test('comprar guarda quién y cuándo y deja corregir cantidad y precio', () {
      final c = base.marcarComprado(
        porId: beto,
        en: DateTime(2026, 12, 9, 17),
        cantidadMilesimas: 3000,
        precioUnitarioCentavos: 2900,
      );
      expect(c.comprado, isTrue);
      expect(c.compradoPorId, beto);
      expect(c.agregadoPorId, ana); // el que agregó no cambia
      expect(c.totalCentavos, 8700);
    });
    test(
      'un producto sin precio se puede comprar poniéndole el precio real',
      () {
        final pan = listaEjemplo().last;
        final c = pan.marcarComprado(
          porId: ana,
          en: DateTime(2026, 12, 9, 17),
          precioUnitarioCentavos: 4500,
        );
        expect(c.totalCentavos, 4500);
      },
    );
    test('regresar: vuelve a pendiente y su costo regresa a por comprar', () {
      final c = base.marcarComprado(porId: beto, en: DateTime(2026, 12, 9, 17));
      final items = listaEjemplo()..[0] = c;
      expect(resumen1(items: items).gastadoCentavos, 5700);
      items[0] = c.regresarAPendiente();
      final r = resumen1(items: items);
      expect(items[0].comprado, isFalse);
      expect(items[0].compradoEn, isNull);
      expect(items[0].compradoPorId, isNull);
      expect(r.gastadoCentavos, 0);
      expect(r.porComprarCentavos, 28088);
    });
    test('regresar uno pendiente se rechaza', () {
      expect(
        () => base.regresarAPendiente(),
        throwsA(isA<ErrorPresupuestoSimple>()),
      );
    });
    test('con movimiento en Finanzas ya no se regresa', () {
      final c = base
          .marcarComprado(porId: beto, en: DateTime(2026, 12, 9, 17))
          .conMovimiento('mov-1');
      expect(c.movimientoId, 'mov-1');
      expect(
        () => c.regresarAPendiente(),
        throwsA(isA<ErrorPresupuestoSimple>()),
      );
    });
    test('solo una compra marcada recibe movimiento', () {
      expect(
        () => base.conMovimiento('mov-1'),
        throwsA(isA<ErrorPresupuestoSimple>()),
      );
    });
  });

  group('lote por registrar en Finanzas, inactivo (criterio 17)', () {
    test('leche 6000 + tortillas 2400 = 8400; sin precio aparte', () {
      final items = listaEjemplo();
      items[0] = items[0].marcarComprado(
        porId: ana,
        en: DateTime(2026, 12, 9, 17),
        precioUnitarioCentavos: 3000,
      );
      items[3] = items[3].marcarComprado(
        porId: ana,
        en: DateTime(2026, 12, 9, 17),
      );
      items[5] = items[5].marcarComprado(
        porId: ana,
        en: DateTime(2026, 12, 9, 17),
      );
      final lote = lotePorRegistrar(items);
      expect(lote.ids, ['i1', 'i4']);
      expect(lote.productos, 2);
      expect(lote.totalCentavos, 8400);
      expect(lote.sinPrecio, 1);
    });
    test('lo ya registrado no entra de nuevo', () {
      final items = listaEjemplo();
      items[0] = items[0]
          .marcarComprado(porId: ana, en: DateTime(2026, 12, 9, 17))
          .conMovimiento('mov-1');
      expect(lotePorRegistrar(items).totalCentavos, 0);
      expect(lotePorRegistrar(items).ids, isEmpty);
    });
    test('los pendientes no entran', () {
      expect(lotePorRegistrar(listaEjemplo()).totalCentavos, 0);
    });
  });

  group('producto repetido', () {
    test('sin mayúsculas, acentos ni espacios de sobra', () {
      expect(claveDeNombre('  LÉCHE  entera '), 'leche entera');
      expect(claveDeNombre('Jalapeño'), 'jalapeno');
      expect(hayPendienteRepetido(listaEjemplo(), 'leche '), isTrue);
      expect(hayPendienteRepetido(listaEjemplo(), 'Queso'), isFalse);
    });
    test('un comprado no cuenta como repetido', () {
      final items = listaEjemplo();
      items[0] = items[0].marcarComprado(
        porId: ana,
        en: DateTime(2026, 12, 9, 17),
      );
      expect(hayPendienteRepetido(items, 'Leche'), isFalse);
    });
  });

  group('monto por persona y umbral editable (decisión del 11/dic/2026)', () {
    // Ana agregó leche (5700), pollo (11238) y arroz (6350) = 23288; Beto
    // agregó jitomate (2400), tortillas (2400) y pan sin precio = 4800.
    final montoHogar = MontoSemanal(semana: semana1, centavos: 150000);
    final montoAna = MontoSemanal(
      semana: semana1,
      centavos: 30000,
      personaId: ana,
    );
    final montoBeto = MontoSemanal(
      semana: semana1,
      centavos: 10000,
      personaId: beto,
    );

    ResumenSemana de(String? persona, List<MontoSemanal> montos) =>
        resumenDeSemana(
          items: listaEjemplo(),
          montos: montos,
          semana: semana1,
          hoy: hoySemana1,
          personaId: persona,
        );

    test('el monto de una persona solo resta lo que ella agregó', () {
      final r = de(ana, [montoHogar, montoAna, montoBeto]);
      expect(r.montoCentavos, 30000);
      expect(r.porComprarCentavos, 5700 + 11238 + 6350);
      expect(r.productos, 3);
      expect(r.restanteCentavos, 30000 - 23288);
      final b = de(beto, [montoHogar, montoAna, montoBeto]);
      expect(b.montoCentavos, 10000);
      expect(b.porComprarCentavos, 4800);
      expect(b.sinPrecio, 1);
      expect(b.restanteCentavos, 5200);
    });

    test('el monto del hogar sigue contando toda la lista', () {
      final r = de(null, [montoHogar, montoAna, montoBeto]);
      expect(r.montoCentavos, 150000);
      expect(r.comprometidoCentavos, 28088);
      expect(r.restanteCentavos, 121912);
    });

    test('un monto de otra persona no se mezcla con el del hogar', () {
      // Sin monto del hogar, aunque haya montos de personas.
      final r = de(null, [montoAna, montoBeto]);
      expect(r.montoCentavos, isNull);
      expect(r.estado, EstadoPresupuesto.sinMonto);
      // Una persona sin monto propio no hereda el del hogar.
      final c = de('persona-cruz', [montoHogar, montoAna]);
      expect(c.montoCentavos, isNull);
      expect(c.estado, EstadoPresupuesto.sinMonto);
    });

    test('cada persona hereda su propio monto semana a semana', () {
      final montos = [
        montoAna,
        MontoSemanal(semana: semana2, centavos: 35000, personaId: ana),
        montoHogar,
      ];
      expect(
        montoVigente(montos, DateTime(2026, 12, 9), personaId: ana),
        30000,
      );
      expect(
        montoVigente(montos, DateTime(2026, 12, 15), personaId: ana),
        35000,
      );
      expect(montoVigente(montos, DateTime(2026, 12, 15)), 150000);
      expect(
        montoVigente(montos, DateTime(2026, 12, 15), personaId: beto),
        isNull,
      );
    });

    test('una persona pasada del monto: pasado, con su sobregiro', () {
      final chico = MontoSemanal(
        semana: semana1,
        centavos: 20000,
        personaId: ana,
      );
      final r = de(ana, [chico]);
      expect(r.restanteCentavos, 20000 - 23288);
      expect(r.sobregiroCentavos, 3288);
      expect(r.estado, EstadoPresupuesto.pasado);
    });

    test('el umbral por omisión sigue siendo 10 %', () {
      expect(umbralCercaPorOmision, 1000);
      expect(
        MontoSemanal(semana: semana1, centavos: 100).umbralCercaPuntosBase,
        1000,
      );
      expect(umbralVigente(const [], semana1), 1000);
      expect(resumen1().umbralCercaPuntosBase, 1000);
    });

    test('el umbral se hereda con el monto y manda en el estado', () {
      final montos = [
        MontoSemanal(
          semana: semana1,
          centavos: 150000,
          umbralCercaPuntosBase: 2000,
        ),
        MontoSemanal(semana: semana2, centavos: 150000),
      ];
      expect(umbralVigente(montos, DateTime(2026, 12, 9)), 2000);
      expect(umbralVigente(montos, DateTime(2026, 12, 16)), 1000);
      // 20 % de 150000 = 30000: con 28088 comprometido quedan 121912, dentro.
      // Con un monto más chico, el mismo restante cae en «cerca».
      final r = resumenDeSemana(
        items: listaEjemplo(),
        montos: [
          MontoSemanal(
            semana: semana1,
            centavos: 40000,
            umbralCercaPuntosBase: 4000,
          ),
        ],
        semana: semana1,
        hoy: hoySemana1,
      );
      // restante 11912 <= 40 % de 40000 (16000).
      expect(r.restanteCentavos, 11912);
      expect(r.umbralCercaPuntosBase, 4000);
      expect(r.estado, EstadoPresupuesto.cerca);
      // Con el 10 % por omisión (4000) el mismo restante es «dentro».
      final omision = resumenDeSemana(
        items: listaEjemplo(),
        montos: [MontoSemanal(semana: semana1, centavos: 40000)],
        semana: semana1,
        hoy: hoySemana1,
      );
      expect(omision.estado, EstadoPresupuesto.dentro);
    });

    test('un umbral dado explícitamente gana al del monto', () {
      final r = resumenDeSemana(
        items: listaEjemplo(),
        montos: [MontoSemanal(semana: semana1, centavos: 40000)],
        semana: semana1,
        hoy: hoySemana1,
        umbralCercaPuntosBase: 5000,
      );
      expect(r.estado, EstadoPresupuesto.cerca);
    });

    test('umbral cero: «ya casi» solo cuando no queda nada', () {
      EstadoPresupuesto e(int restante) => estadoDe(
        montoCentavos: 150000,
        restanteCentavos: restante,
        umbralCercaPuntosBase: 0,
      );
      expect(e(0), EstadoPresupuesto.cerca);
      expect(e(1), EstadoPresupuesto.dentro);
      expect(e(-1), EstadoPresupuesto.pasado);
    });

    test('el umbral va de 0 % a 50 %: fuera de eso se rechaza en español', () {
      expect(
        MontoSemanal(
          semana: semana1,
          centavos: 100,
          umbralCercaPuntosBase: 5000,
        ).umbralCercaPuntosBase,
        5000,
      );
      expect(
        MontoSemanal(
          semana: semana1,
          centavos: 100,
          umbralCercaPuntosBase: 0,
        ).umbralCercaPuntosBase,
        0,
      );
      for (final malo in [-1, 5001, 10000]) {
        expect(
          () => MontoSemanal(
            semana: semana1,
            centavos: 100,
            umbralCercaPuntosBase: malo,
          ),
          throwsA(
            isA<ErrorPresupuestoSimple>().having(
              (e) => e.mensaje,
              'mensaje',
              contains('Ya casi'),
            ),
          ),
        );
      }
    });

    test('un monto de persona necesita saber de quién es', () {
      expect(
        () => MontoSemanal(semana: semana1, centavos: 100, personaId: ' '),
        throwsA(isA<ErrorPresupuestoSimple>()),
      );
    });

    test('la simulación de agregar usa el umbral del resumen', () {
      final r = resumenDeSemana(
        items: listaEjemplo(),
        montos: [
          MontoSemanal(
            semana: semana1,
            centavos: 40000,
            umbralCercaPuntosBase: 5000,
          ),
        ],
        semana: semana1,
        hoy: hoySemana1,
      );
      final nuevo = ItemLista(
        id: 'n',
        nombre: 'Queso',
        cantidadMilesimas: 1000,
        precioUnitarioCentavos: 1000,
        agregadoPorId: ana,
        agregadoEn: hoySemana1,
      );
      final s = simularAgregar(
        r,
        nuevo,
        umbralCercaPuntosBase: r.umbralCercaPuntosBase,
      );
      expect(s.restanteDespuesCentavos, 10912);
      expect(s.estadoDespues, EstadoPresupuesto.cerca);
    });
  });
}
