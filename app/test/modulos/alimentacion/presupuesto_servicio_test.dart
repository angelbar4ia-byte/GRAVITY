// Presupuesto de comida simple (Fase 8): servicio, repositorio en memoria y
// permisos. Criterios de aceptación 1 a 18 y 20 de
// `docs/specs/fase-8-alimentacion-presupuesto-simple.md`, sección 10.
// Datos inventados.
import 'dart:io';

import 'package:alimentacion_dominio/alimentacion_dominio.dart' as dom;
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/alimentacion/casos_uso/captura_presupuesto.dart';
import 'package:gravity/modulos/alimentacion/casos_uso/lista_compras.dart';
import 'package:gravity/modulos/alimentacion/casos_uso/menu_en_presupuesto.dart';
import 'package:gravity/modulos/alimentacion/casos_uso/servicio_alimentacion.dart'
    show PermisoDenegado;
import 'package:gravity/modulos/alimentacion/casos_uso/servicio_presupuesto_simple.dart';
import 'package:gravity/modulos/alimentacion/datos/modelos.dart'
    show MenuId, lunesDe;
import 'package:gravity/modulos/alimentacion/datos/presupuesto_simple.dart';
import 'package:gravity/modulos/alimentacion/datos/repositorio.dart'
    show RepositorioAlimentacionEnMemoria;
import 'package:gravity/nucleo/contratos/roles.dart';

import 'presupuesto_ayuda.dart';

class _MenuFijo implements FuenteMenuPresupuesto {
  const _MenuFijo(this.menu);
  final MenuEnPresupuesto menu;
  @override
  Future<MenuEnPresupuesto> deSemana(DateTime lunes) async => menu;
}

/// Lo que hace la hoja de confirmación: toma el lote que ve la persona y lo
/// cierra con él.
Future<ResultadoRegistroLote> cerrarCompra(
  ServicioPresupuestoSimple s, {
  required String cuenta,
}) async => s.registrarCompraEnFinanzas(
  semana: lunes7,
  cuentaPagoId: cuenta,
  confirmado: (await s.vista(lunes7)).lote,
);

Matcher _errorDe(String parte) => throwsA(
  isA<dom.ErrorPresupuestoSimple>().having(
    (e) => e.mensaje,
    'mensaje',
    contains(parte),
  ),
);

void main() {
  group('criterios 2 a 6: lo que queda y el indicador', () {
    test('2. la lista de ejemplo suma 28088 y deja 121912; «dentro»', () async {
      final e = EntornoPresupuesto();
      final s = e.servicio();
      await e.sembrar(s);
      final r = (await s.vista(lunes7)).resumen!;
      expect(r.comprometidoCentavos, 28088);
      expect(r.restanteCentavos, 121912);
      expect(r.sinPrecio, 1);
      expect(r.estado, dom.EstadoPresupuesto.dentro);
    });

    test('3. comprar la leche a \$30.00 mueve el costo de «por comprar» a '
        '«gastado»', () async {
      final e = EntornoPresupuesto();
      final s = e.servicio();
      final ids = await e.sembrar(s);
      await s.marcarComprado(ids['Leche']!, precioUnitarioCentavos: 3000);
      final r = (await s.vista(lunes7)).resumen!;
      expect(r.gastadoCentavos, 6000);
      expect(r.porComprarCentavos, 22388);
      expect(r.comprometidoCentavos, 28388);
      expect(r.restanteCentavos, 121612);
    });

    test('4. con monto 20000 la lista pasa 8088 y agregar y comprar siguen '
        'permitidos', () async {
      final e = EntornoPresupuesto();
      final s = e.servicio();
      final ids = await e.sembrar(s, conMonto: false);
      await s.fijarMonto(lunes7, 20000);
      var r = (await s.vista(lunes7)).resumen!;
      expect(r.restanteCentavos, -8088);
      expect(r.sobregiroCentavos, 8088);
      expect(r.estado, dom.EstadoPresupuesto.pasado);
      // Nunca se bloquea.
      await s.agregar(nombre: 'Aceite', cantidadMilesimas: 1000);
      await s.marcarComprado(ids['Pollo']!);
      r = (await s.vista(lunes7)).resumen!;
      expect(r.sobregiroCentavos, 8088);
    });

    test('5. umbrales: restante 15000 de 150000 es «cerca», 15001 «dentro», '
        '0 «cerca» y -1 «pasado»', () async {
      final e = EntornoPresupuesto();
      final s = e.servicio();
      await s.fijarMonto(lunes7, 150000);
      final i = await s.agregar(nombre: 'Despensa', cantidadMilesimas: 1000);
      Future<dom.EstadoPresupuesto> conComprometido(int centavos) async {
        await s.editar(i.id, precioUnitarioCentavos: centavos);
        return (await s.vista(lunes7)).estado;
      }

      expect(await conComprometido(135000), dom.EstadoPresupuesto.cerca);
      expect(await conComprometido(134999), dom.EstadoPresupuesto.dentro);
      expect(await conComprometido(150000), dom.EstadoPresupuesto.cerca);
      expect(await conComprometido(150001), dom.EstadoPresupuesto.pasado);
    });

    test('6. sin monto: no hay restante, el estado es «sin monto» y la lista '
        'suma igual', () async {
      final e = EntornoPresupuesto();
      final s = e.servicio();
      await e.sembrar(s, conMonto: false);
      final r = (await s.vista(lunes7)).resumen!;
      expect(r.montoCentavos, isNull);
      expect(r.restanteCentavos, isNull);
      expect(r.estado, dom.EstadoPresupuesto.sinMonto);
      expect(r.comprometidoCentavos, 28088);
    });
  });

  group('criterio 7: el monto se hereda, se reemplaza y se quita', () {
    test('hereda, no cambia las semanas anteriores y una anterior a toda '
        'fijación no tiene monto', () async {
      final e = EntornoPresupuesto(hoy: DateTime(2026, 12, 9, 10));
      final s = e.servicio();
      await s.fijarMonto(lunes7, 150000);
      expect((await s.vista(lunes14)).resumen!.montoCentavos, 150000);
      await s.fijarMonto(lunes14, 160000);
      expect((await s.vista(lunes7)).resumen!.montoCentavos, 150000);
      expect((await s.vista(lunes28)).resumen!.montoCentavos, 160000);
      expect(
        (await s.vista(dom.sumarDias(lunes7, -7))).resumen!.montoCentavos,
        isNull,
      );
    });

    test('se puede reemplazar en la misma semana', () async {
      final e = EntornoPresupuesto();
      final s = e.servicio();
      await s.fijarMonto(lunes7, 150000);
      await s.fijarMonto(lunes7, 170000);
      expect((await s.vista(lunes7)).resumen!.montoCentavos, 170000);
      expect(await e.repo.montos(), hasLength(1));
    });

    test('se puede quitar: la semana hereda el anterior o queda sin monto',
        () async {
      final e = EntornoPresupuesto();
      final s = e.servicio();
      await s.fijarMonto(lunes7, 150000);
      await s.fijarMonto(lunes14, 160000);
      expect((await s.vista(lunes14)).puedeQuitarMonto, isTrue);
      expect(await s.quitarMonto(lunes14), isTrue);
      expect((await s.vista(lunes14)).resumen!.montoCentavos, 150000);
      expect(await s.quitarMonto(lunes7), isTrue);
      final v = await s.vista(lunes7);
      expect(v.estado, dom.EstadoPresupuesto.sinMonto);
      // Quitar lo que no hay no falla.
      expect(await s.quitarMonto(lunes7), isFalse);
    });

    test('una semana pasada no se quita (se corrige fijando otro monto)',
        () async {
      final e = EntornoPresupuesto(hoy: DateTime(2026, 12, 15, 10));
      final s = e.servicio();
      await s.fijarMonto(lunes7, 150000);
      expect((await s.vista(lunes7)).puedeQuitarMonto, isFalse);
      await expectLater(s.quitarMonto(lunes7), _errorDe('semana pasada'));
      await s.fijarMonto(lunes7, 140000);
      expect((await s.vista(lunes7)).resumen!.montoCentavos, 140000);
    });

    test('el monto va de \$0.01 a \$1,000,000.00', () async {
      final s = EntornoPresupuesto().servicio();
      await expectLater(s.fijarMonto(lunes7, 0), _errorDe('monto semanal'));
      await expectLater(
        s.fijarMonto(lunes7, 100000001),
        _errorDe('monto semanal'),
      );
      expect(() => montoObligatorio('abc'), throwsA(isA<dom.ErrorPresupuestoSimple>()));
      expect(montoObligatorio('1,500'), 150000);
    });
  });

  group('semana nueva (criterios 8 a 10)', () {
    test('8. un pendiente agregado el 9/dic aparece el 14/dic como «de la '
        'semana pasada» y no se cuenta dos veces', () async {
      final e = EntornoPresupuesto();
      final s = e.servicio();
      await s.fijarMonto(lunes7, 150000);
      await s.agregar(
        nombre: 'Leche',
        cantidadMilesimas: 2000,
        precioUnitarioCentavos: 2850,
      );
      e.ahora = DateTime(2026, 12, 15, 9);
      final nueva = await s.vista(lunes14);
      expect(nueva.pendientes.single.arrastrado, isTrue);
      expect(nueva.resumen!.porComprarCentavos, 5700);
      final vieja = await s.vista(lunes7);
      expect(vieja.lista, isEmpty);
      expect(vieja.resumen!.porComprarCentavos, 0);
    });

    test('9. comprado el 14/dic cuenta como gastado el 14/dic y no el 7/dic',
        () async {
      final e = EntornoPresupuesto();
      final s = e.servicio();
      await s.fijarMonto(lunes7, 150000);
      final i = await s.agregar(
        nombre: 'Leche',
        cantidadMilesimas: 2000,
        precioUnitarioCentavos: 2850,
      );
      e.ahora = DateTime(2026, 12, 14, 8);
      await s.marcarComprado(i.id);
      expect((await s.vista(lunes14)).resumen!.gastadoCentavos, 5700);
      expect((await s.vista(lunes7)).resumen!.gastadoCentavos, 0);
    });

    test('10. frontera: domingo 23:59 cuenta en la semana del 7; lunes 00:00 '
        'en la del 14', () async {
      final e = EntornoPresupuesto();
      final s = e.servicio();
      final a = await s.agregar(
        nombre: 'Leche',
        cantidadMilesimas: 1000,
        precioUnitarioCentavos: 1000,
      );
      final b = await s.agregar(
        nombre: 'Pan',
        cantidadMilesimas: 1000,
        precioUnitarioCentavos: 2000,
      );
      e.ahora = DateTime(2026, 12, 13, 23, 59);
      await s.marcarComprado(a.id);
      e.ahora = DateTime(2026, 12, 14, 0, 0);
      await s.marcarComprado(b.id);
      expect((await s.vista(lunes7)).resumen!.gastadoCentavos, 1000);
      expect((await s.vista(lunes14)).resumen!.gastadoCentavos, 2000);
    });

    test('regresar un comprado devuelve su costo a «por comprar»; con '
        'movimiento en Finanzas se rechaza (criterio 14)', () async {
      final e = EntornoPresupuesto();
      final s = e.servicio();
      final ids = await e.sembrar(s);
      await s.marcarComprado(ids['Leche']!);
      await s.regresar(ids['Leche']!);
      var r = (await s.vista(lunes7)).resumen!;
      expect(r.gastadoCentavos, 0);
      expect(r.porComprarCentavos, 28088);
      // Ahora sí, con movimiento.
      await s.marcarComprado(ids['Leche']!);
      await cerrarCompra(s, cuenta: 'cuenta-efectivo');
      await expectLater(s.regresar(ids['Leche']!), _errorDe('Finanzas'));
      r = (await s.vista(lunes7)).resumen!;
      expect(r.gastadoCentavos, 5700);
    });
  });

  group('criterio 11 y 12: quién agregó y el aviso al agregar', () {
    test('11. por persona suma lo mismo que el comprometido y nadie debe '
        'nada', () async {
      final e = EntornoPresupuesto();
      final ana = e.servicio();
      await ana.fijarMonto(lunes7, 150000);
      await ana.agregar(
        nombre: 'Leche',
        cantidadMilesimas: 2000,
        precioUnitarioCentavos: 2850,
      );
      final luis = e.servicio(rol: Rol.coadministrador, persona: personaLuis);
      await luis.agregar(
        nombre: 'Pollo',
        cantidadMilesimas: 1250,
        precioUnitarioCentavos: 8990,
      );
      await luis.agregar(nombre: 'Pan', cantidadMilesimas: 1000);
      final v = await ana.vista(lunes7);
      expect(
        v.aportes.fold<int>(0, (a, x) => a + x.comprometidoCentavos),
        v.resumen!.comprometidoCentavos,
      );
      final deLuis = v.aportes.firstWhere((a) => a.personaId == personaLuis);
      expect(deLuis.productos, 2);
      expect(deLuis.sinPrecio, 1);
      expect(v.nombreDe(personaLuis), 'Luis');
    });

    test('12. el aviso dice cuánto pasa y nunca impide agregar', () async {
      final e = EntornoPresupuesto();
      final s = e.servicio();
      await e.sembrar(s);
      var v = await s.vista(lunes7);
      var aviso = s.avisoAlAgregar(
        v,
        nombre: 'Salmón',
        cantidadMilesimas: 1000,
        precioUnitarioCentavos: 130000,
      );
      expect(aviso.simulacion!.restanteDespuesCentavos, -8088);
      expect(aviso.pasaDelMonto, isTrue);
      expect(aviso.simulacion!.yaEstabaPasado, isFalse);
      // Y agregarlo no se bloquea.
      await s.agregar(
        nombre: 'Salmón',
        cantidadMilesimas: 1000,
        precioUnitarioCentavos: 130000,
      );
      v = await s.vista(lunes7);
      expect(v.resumen!.restanteCentavos, -8088);
      aviso = s.avisoAlAgregar(
        v,
        nombre: 'Leche',
        cantidadMilesimas: 2000,
        precioUnitarioCentavos: 2850,
      );
      expect(aviso.simulacion!.yaEstabaPasado, isTrue);
      expect(aviso.simulacion!.sobregiroDespuesCentavos, 13788);
      await s.agregar(
        nombre: 'Leche',
        cantidadMilesimas: 2000,
        precioUnitarioCentavos: 2850,
      );
    });

    test('avisa si el producto ya está en la lista, sin impedir repetirlo',
        () async {
      final e = EntornoPresupuesto();
      final s = e.servicio();
      await e.sembrar(s);
      final v = await s.vista(lunes7);
      final aviso = s.avisoAlAgregar(
        v,
        nombre: ' LÉCHE ',
        cantidadMilesimas: 1000,
        precioUnitarioCentavos: null,
      );
      // Sin mayúsculas, acentos ni espacios de sobra es el mismo producto.
      expect(aviso.yaEnLista, isTrue);
      expect(
        s
            .avisoAlAgregar(
              v,
              nombre: 'lechE',
              cantidadMilesimas: 1000,
              precioUnitarioCentavos: null,
            )
            .yaEnLista,
        isTrue,
      );
    });
  });

  group('criterio 13: validación en español', () {
    test('nombre, cantidad, precio y semana fuera de reglas se rechazan',
        () async {
      final s = EntornoPresupuesto().servicio();
      Future<void> agregar(String n, int c, [int? p]) => s.agregar(
        nombre: n,
        cantidadMilesimas: c,
        precioUnitarioCentavos: p,
      );
      await expectLater(agregar('   ', 1000), _errorDe('nombre del producto'));
      await expectLater(agregar('x' * 81, 1000), _errorDe('hasta 80'));
      await expectLater(agregar('Leche', 0), _errorDe('cantidad'));
      await expectLater(agregar('Leche', 10000000), _errorDe('cantidad'));
      await expectLater(agregar('Leche', 1000, 0), _errorDe('precio'));
      await expectLater(agregar('Leche', 1000, 10000001), _errorDe('precio'));
      expect(await EntornoPresupuesto().repo.items(), isEmpty);
    });

    test('lo que escribe la persona se entiende sin double', () {
      expect(pesosACentavos('28.5'), 2850);
      expect(pesosACentavos('28,50'), 2850);
      expect(pesosACentavos(r'$1,250.00'), 125000);
      expect(pesosACentavos('1250'), 125000);
      expect(pesosACentavos('28.555'), isNull);
      expect(pesosACentavos(''), isNull);
      expect(pesosACentavos('abc'), isNull);
      expect(cantidadAMilesimas('2'), 2000);
      expect(cantidadAMilesimas('0.75'), 750);
      expect(cantidadAMilesimas('1,25'), 1250);
      expect(cantidadAMilesimas('0.0005'), isNull);
      expect(cantidadAMilesimas('10000'), isNull);
      expect(precioOpcional('  '), isNull);
      expect(precioOpcional('32'), 3200);
      expect(() => precioOpcional('0'), throwsA(isA<dom.ErrorPresupuestoSimple>()));
      expect(() => precioOpcional('100000.01'), throwsA(isA<dom.ErrorPresupuestoSimple>()));
      expect(() => cantidadObligatoria('0'), throwsA(isA<dom.ErrorPresupuestoSimple>()));
      expect(centavosAEditable(2850), '28.50');
      expect(centavosAEditable(5), '0.05');
    });

    test('agregar con el mismo id no duplica (cola sin conexión)', () async {
      final e = EntornoPresupuesto();
      for (var k = 0; k < 2; k++) {
        await e.repo.agregar(
          id: 'mismo-id',
          nombre: 'Leche',
          cantidadMilesimas: 1000,
          semana: lunes7,
          agregadoEn: e.ahora,
        );
      }
      expect(await e.repo.items(), hasLength(1));
      e.personaActual = personaLuis;
      await expectLater(
        e.repo.agregar(
          id: 'mismo-id',
          nombre: 'Otra',
          cantidadMilesimas: 1000,
          semana: lunes7,
          agregadoEn: e.ahora,
        ),
        throwsA(isA<dom.ErrorPresupuestoSimple>()),
      );
    });
  });

  group('el menú por ingrediente también resta (D36)', () {
    test('resta del monto sin contarse dos veces y avisa si falta precio',
        () async {
      final e = EntornoPresupuesto(
        menu: const _MenuFijo(
          MenuEnPresupuesto(
            gastadoCentavos: 3000,
            porComprarCentavos: 5000,
            sinPrecio: 2,
            conPrecioSupuesto: 1,
            nombres: ['Aguacate', 'Huevo'],
          ),
        ),
      );
      final s = e.servicio();
      await e.sembrar(s);
      final v = await s.vista(lunes7);
      final r = v.resumen!;
      expect(r.comprometidoCentavos, 28088 + 8000);
      expect(r.restanteCentavos, 150000 - 28088 - 8000);
      expect(r.menu.sinPrecio, 2);
      // «Ya está en el menú»: comparación sin mayúsculas ni acentos.
      expect(
        s
            .avisoAlAgregar(
              v,
              nombre: 'AGUACATE',
              cantidadMilesimas: 1000,
              precioUnitarioCentavos: null,
            )
            .yaEnMenu,
        isTrue,
      );
      // Y el aviso al agregar cuenta el menú también.
      final aviso = s.avisoAlAgregar(
        v,
        nombre: 'Salmón',
        cantidadMilesimas: 1000,
        precioUnitarioCentavos: 120000,
      );
      expect(aviso.simulacion!.restanteDespuesCentavos, 150000 - 36088 - 120000);
    });

    test('solo entra el menú de la casa, del dueño y de la pareja: el de Papá '
        'nunca, esté o no conectado', () async {
      final lunes = lunesDe(DateTime(2026, 12, 9));
      final alimentacion = RepositorioAlimentacionEnMemoria(
        semanaEjemplo: lunes,
      );
      expect(FuenteMenuDesdeAlimentacion.menusQueRestan, [MenuId.pareja]);
      final menu = await FuenteMenuDesdeAlimentacion(
        alimentacion,
      ).deSemana(lunes);

      Future<int> costoDe(MenuId m) async {
        final items = generarListaCompras(
          menu: await alimentacion.menu(m, lunes),
          platillos: await alimentacion.platillos(),
          precios: await alimentacion.precios(),
        );
        return items.fold<int>(0, (a, i) => a + (i.costoCentavos ?? 0));
      }

      final pareja = await costoDe(MenuId.pareja);
      final papa = await costoDe(MenuId.papa);
      expect(pareja, greaterThan(0));
      expect(papa, greaterThan(0), reason: 'el menú de Papá sí tiene costo');
      expect(menu.totalCentavos, pareja, reason: 'solo cuenta el de la pareja');
      expect(menu.porComprarCentavos, pareja);
    });

    test('una compra del menú pasa de «por comprar» a «gastado» sin sumarse '
        'dos veces (misma fuente)', () async {
      final lunes = lunesDe(DateTime(2026, 12, 9));
      final alimentacion = RepositorioAlimentacionEnMemoria(
        semanaEjemplo: lunes,
      );
      final antes = await FuenteMenuDesdeAlimentacion(
        alimentacion,
      ).deSemana(lunes);
      final platillos = await alimentacion.platillos();
      final menu = await alimentacion.menu(MenuId.pareja, lunes);
      final items = generarListaCompras(
        menu: menu,
        platillos: platillos,
        precios: await alimentacion.precios(),
      ).where((i) => i.costoCentavos != null).first;
      await alimentacion.marcar(MenuId.pareja, lunes, items.clave, true);
      final despues = await FuenteMenuDesdeAlimentacion(
        alimentacion,
      ).deSemana(lunes);
      expect(despues.totalCentavos, antes.totalCentavos);
      expect(despues.gastadoCentavos, items.costoCentavos);
    });
  });

  group('permisos (criterio 15): la tabla de la sección 5, celda por celda', () {
    Future<void> prohibido(Future<void> Function() accion) =>
        expectLater(accion(), throwsA(isA<PermisoDenegado>()));

    test('dueño y pareja: todo', () async {
      final e = EntornoPresupuesto();
      for (final rol in [Rol.dueno, Rol.coadministrador]) {
        final s = e.servicio(rol: rol);
        expect(s.puedeVer && s.puedeAgregar && s.puedeFijarMonto, isTrue);
        expect(s.puedeMarcarComprado, isTrue);
        final i = await s.agregar(nombre: 'Leche', cantidadMilesimas: 1000);
        await s.editar(i.id, nombre: 'Leche entera');
        await s.marcarComprado(i.id);
        await s.regresar(i.id);
        expect(await s.borrar(i.id), isTrue);
      }
    });

    test('la cuenta maestra lee con cifras y no escribe', () async {
      final e = EntornoPresupuesto();
      final due = e.servicio();
      final ids = await e.sembrar(due);
      final m = e.servicio(rol: Rol.coadministrador, maestra: true);
      final v = await m.vista(lunes7);
      expect(v.resumen!.restanteCentavos, 121912);
      expect(v.lote.productos, 0, reason: 'no registra en Finanzas');
      expect(m.puedeAgregar || m.puedeFijarMonto || m.puedeMarcarComprado, isFalse);
      await prohibido(() => m.agregar(nombre: 'x', cantidadMilesimas: 1000));
      await prohibido(() => m.fijarMonto(lunes7, 1000));
      await prohibido(() => m.quitarMonto(lunes7));
      await prohibido(() => m.editar(ids['Leche']!, nombre: 'Otra'));
      await prohibido(() => m.borrar(ids['Leche']!));
      await prohibido(() => m.marcarComprado(ids['Leche']!));
      await prohibido(() => m.regresar(ids['Leche']!));
      await prohibido(() => m.opcionesDeCierre());
    });

    test('el familiar (con el módulo de Papá conectado) agrega, edita solo lo '
        'suyo y ve solo el indicador', () async {
      final e = EntornoPresupuesto();
      final due = e.servicio();
      final ids = await e.sembrar(due);
      final f = e.servicio(
        rol: Rol.familiar,
        papaConectado: true,
        persona: personaLuis,
      );
      final v = await f.vista(lunes7);
      // Sin cifras: ni monto ni restante, ni por persona, ni lote.
      expect(v.resumen, isNull);
      expect(v.hayCifras, isFalse);
      expect(v.aportes, isEmpty);
      expect(v.lote.productos, 0);
      expect(v.estado, dom.EstadoPresupuesto.dentro);
      // Los precios de los renglones sí.
      expect(v.lista.map((x) => x.item.totalCentavos), contains(5700));
      // Agrega, sin aviso en cifras.
      final mio = await f.agregar(nombre: 'Café', cantidadMilesimas: 1000);
      expect(
        f
            .avisoAlAgregar(
              v,
              nombre: 'Café',
              cantidadMilesimas: 1000,
              precioUnitarioCentavos: 999999,
            )
            .simulacion,
        isNull,
      );
      // Edita y borra solo lo suyo pendiente.
      await f.editar(mio.id, nombre: 'Café molido');
      await prohibido(() => f.editar(ids['Leche']!, nombre: 'Otra'));
      await prohibido(() => f.borrar(ids['Leche']!));
      expect(await f.borrar(mio.id), isTrue);
      // No fija monto ni marca comprado ni registra.
      await prohibido(() => f.fijarMonto(lunes7, 1000));
      await prohibido(() => f.quitarMonto(lunes7));
      await prohibido(() => f.marcarComprado(ids['Leche']!));
      await prohibido(() => f.regresar(ids['Leche']!));
      await prohibido(() => f.opcionesDeCierre());
      await prohibido(
        () => f.registrarCompraEnFinanzas(
          semana: lunes7,
          cuentaPagoId: 'cuenta-efectivo',
          confirmado: const dom.LotePorRegistrar(
            ids: ['x'],
            totalCentavos: 100,
            sinPrecio: 0,
          ),
        ),
      );
    });

    test('el familiar con el módulo de Papá desconectado no ve nada', () async {
      final e = EntornoPresupuesto();
      await e.sembrar(e.servicio());
      final f = e.servicio(rol: Rol.familiar, persona: personaLuis);
      expect(f.puedeVer || f.puedeAgregar, isFalse);
      await prohibido(() => f.vista(lunes7));
      await prohibido(() => f.agregar(nombre: 'x', cantidadMilesimas: 1000));
    });

    test('la cuidadora y la cuenta Casa nunca ven ni agregan', () async {
      final e = EntornoPresupuesto();
      final ids = await e.sembrar(e.servicio());
      for (final rol in [Rol.cuidador, Rol.casa]) {
        for (final papa in [false, true]) {
          final s = e.servicio(rol: rol, papaConectado: papa);
          expect(s.puedeVer || s.puedeAgregar || s.puedeFijarMonto, isFalse);
          await prohibido(() => s.vista(lunes7));
          await prohibido(() => s.agregar(nombre: 'x', cantidadMilesimas: 1000));
          await prohibido(() => s.fijarMonto(lunes7, 1000));
          await prohibido(() => s.marcarComprado(ids['Leche']!));
        }
      }
    });

    test('el mapa de roles a cuentas', () {
      expect(cuentaAlimentacionDe(Rol.dueno), dom.CuentaAlimentacion.dueno);
      expect(
        cuentaAlimentacionDe(Rol.coadministrador),
        dom.CuentaAlimentacion.pareja,
      );
      expect(
        cuentaAlimentacionDe(Rol.coadministrador, esMaestra: true),
        dom.CuentaAlimentacion.maestra,
      );
      expect(cuentaAlimentacionDe(Rol.familiar), dom.CuentaAlimentacion.familiar);
      expect(cuentaAlimentacionDe(Rol.cuidador), dom.CuentaAlimentacion.cuidador);
      expect(cuentaAlimentacionDe(Rol.casa), dom.CuentaAlimentacion.casa);
    });
  });

  group('cierre de la compra: se ofrece y se confirma, nunca es automático',
      () {
    test('marcar comprado no escribe ningún movimiento', () async {
      final e = EntornoPresupuesto();
      final s = e.servicio();
      final ids = await e.sembrar(s);
      await s.marcarComprado(ids['Leche']!);
      await s.marcarComprado(ids['Tortillas']!);
      expect(e.repo.movimientos, isEmpty);
      final v = await s.vista(lunes7);
      expect(v.lote.productos, 2);
      expect(v.lote.totalCentavos, 5700 + 2400);
    });

    test('registrar escribe UN solo gasto con la suma y liga los productos '
        '(criterio 17)', () async {
      final e = EntornoPresupuesto();
      final s = e.servicio();
      final ids = await e.sembrar(s);
      await s.marcarComprado(ids['Leche']!, precioUnitarioCentavos: 3000);
      await s.marcarComprado(ids['Tortillas']!);
      await s.marcarComprado(ids['Pan']!); // sin precio: no entra
      final antes = await s.vista(lunes7);
      expect(antes.lote.totalCentavos, 6000 + 2400);
      expect(antes.lote.productos, 2);
      expect(antes.lote.sinPrecio, 1);

      final r = await cerrarCompra(s, cuenta: 'cuenta-tarjeta');
      expect(e.repo.movimientos, hasLength(1));
      final mov = e.repo.movimientos.single;
      expect(mov.centavos, 8400);
      expect(mov.cuentaPagoId, 'cuenta-tarjeta');
      expect(mov.nota, 'Compra de la lista (2 productos)');
      expect(r.movimientoId, mov.id);
      expect(r.productos, 2);
      final items = await e.repo.items();
      expect(
        items.where((i) => i.movimientoId == mov.id).map((i) => i.id).toSet(),
        {ids['Leche'], ids['Tortillas']},
      );
      // Ya no se vuelve a ofrecer lo registrado.
      final despues = await s.vista(lunes7);
      expect(despues.lote.productos, 0);
      await expectLater(
        cerrarCompra(s, cuenta: 'cuenta-efectivo'),
        _errorDe('No hay compras'),
      );
      expect(e.repo.movimientos, hasLength(1));
    });

    test('sin libro de la casa avisa y no hace nada', () async {
      final e = EntornoPresupuesto(libro: null);
      final s = e.servicio();
      final ids = await e.sembrar(s);
      await s.marcarComprado(ids['Leche']!);
      expect((await s.opcionesDeCierre()).libro, isNull);
      await expectLater(
        cerrarCompra(s, cuenta: 'cuenta-efectivo'),
        _errorDe('libro de la casa'),
      );
      expect(e.repo.movimientos, isEmpty);
    });

    test('sin cuenta de pago no registra', () async {
      final e = EntornoPresupuesto();
      final s = e.servicio();
      final ids = await e.sembrar(s);
      await s.marcarComprado(ids['Leche']!);
      await expectLater(
        cerrarCompra(s, cuenta: ' '),
        _errorDe('cuenta'),
      );
      expect(e.repo.movimientos, isEmpty);
    });

    test('un rechazo permanente del servidor se avisa con su motivo y no deja '
        'nada: ni gasto ni vínculo; la lista sigue ofreciendo el cierre',
        () async {
      final e = EntornoPresupuesto();
      final s = e.servicio();
      final ids = await e.sembrar(s);
      await s.marcarComprado(ids['Leche']!);
      e.repo.rechazarProximoCierre =
          'Algún producto ya no está marcado como comprado.';
      await expectLater(
        cerrarCompra(s, cuenta: 'cuenta-efectivo'),
        _errorDe('ya no está marcado como comprado'),
      );
      expect(e.repo.movimientos, isEmpty);
      expect((await e.repo.items()).every((i) => i.movimientoId == null), isTrue);
      expect((await s.vista(lunes7)).lote.productos, 1);
      // Se vuelve a cerrar y entra: un solo gasto.
      final r = await cerrarCompra(s, cuenta: 'cuenta-efectivo');
      expect(r.totalCentavos, 5700);
      expect(e.repo.movimientos, hasLength(1));
    });

    test('se registra exactamente lo que la persona confirmó: si la lista '
        'cambió desde la confirmación, no se escribe nada', () async {
      final e = EntornoPresupuesto();
      final s = e.servicio();
      final ids = await e.sembrar(s);
      await s.marcarComprado(ids['Leche']!);
      await s.marcarComprado(ids['Tortillas']!);
      final confirmado = (await s.vista(lunes7)).lote;
      expect(confirmado.totalCentavos, 5700 + 2400);
      // Entre la confirmación y el cierre, alguien regresa un producto.
      await s.regresar(ids['Tortillas']!);
      await expectLater(
        s.registrarCompraEnFinanzas(
          semana: lunes7,
          cuentaPagoId: 'cuenta-efectivo',
          confirmado: confirmado,
        ),
        _errorDe('cambió'),
      );
      expect(e.repo.movimientos, isEmpty);
      // Con el lote nuevo confirmado, sí.
      final r = await cerrarCompra(s, cuenta: 'cuenta-efectivo');
      expect(r.totalCentavos, 5700);
      expect(e.repo.movimientos.single.centavos, 5700);
    });

    test('el servicio manda el total confirmado: el servidor lo contrasta con '
        'la suma de los precios', () async {
      final e = EntornoPresupuesto();
      final s = e.servicio();
      final ids = await e.sembrar(s);
      await s.marcarComprado(ids['Leche']!);
      final r = await cerrarCompra(s, cuenta: 'cuenta-efectivo');
      expect(r.pendienteDeSubir, isFalse);
      // Directo al repositorio con un total distinto: lo rechaza (AL001).
      await s.marcarComprado(ids['Tortillas']!);
      await expectLater(
        e.repo.registrarLote(
          movimientoId: 'otro',
          cuentaPagoId: 'cuenta-efectivo',
          ids: [ids['Tortillas']!],
          montoEsperadoCentavos: 1,
          nota: 'x',
          fecha: DateTime(2026, 12, 10),
        ),
        _errorDe('precio de la lista cambió'),
      );
      expect(e.repo.movimientos, hasLength(1));
    });

    test('un lote cambiado a media operación lo rechaza el servidor al ligar '
        'un gasto que ya existe: la suma debe ser exacta (reparación)',
        () async {
      final e = EntornoPresupuesto();
      final s = e.servicio();
      final ids = await e.sembrar(s);
      await s.marcarComprado(ids['Leche']!);
      e.repo.movimientos.add(
        const MovimientoLoteRegistrado(
          id: 'mov-a-mano',
          centavos: 1,
          cuentaPagoId: 'cuenta-efectivo',
          nota: 'x',
        ),
      );
      await expectLater(
        e.repo.vincularLote('mov-a-mano', [ids['Leche']!]),
        _errorDe('un solo movimiento'),
      );
    });
  });

  group('D3 y D6: ningún precio llega a voz ni a IA; D32: nada de Papá', () {
    final archivos = [
      'lib/modulos/alimentacion/datos/presupuesto_simple.dart',
      'lib/modulos/alimentacion/casos_uso/servicio_presupuesto_simple.dart',
      'lib/modulos/alimentacion/casos_uso/captura_presupuesto.dart',
      'lib/modulos/alimentacion/casos_uso/menu_en_presupuesto.dart',
      'lib/modulos/alimentacion/estado/proveedores_presupuesto.dart',
      'lib/modulos/alimentacion/pantallas/presupuesto.dart',
      'lib/modulos/alimentacion/pantallas/tarjeta_presupuesto.dart',
      'lib/modulos/alimentacion/pantallas/hojas_presupuesto.dart',
      'lib/modulos/alimentacion/pantallas/presupuesto_comun.dart',
    ];

    test('no importan voz, asistente, herramientas, red ni IA', () {
      final prohibido = RegExp(
        r"^import '[^']*(voz|asistente|herramientas|gravity/|sugerir|"
        r"sugeridor|supabase|http|firebase|url_launcher|share)[^']*'",
        multiLine: true,
      );
      for (final ruta in archivos) {
        final texto = File(ruta).readAsStringSync();
        expect(
          prohibido.allMatches(texto).map((m) => m.group(0)),
          isEmpty,
          reason: ruta,
        );
      }
    });

    test('ninguna cadena ni identificador menciona a Papá; solo el interruptor '
        'decide si el familiar entra', () {
      for (final ruta in archivos) {
        final lineas = File(ruta).readAsLinesSync();
        for (var n = 0; n < lineas.length; n++) {
          final l = lineas[n].trimLeft();
          if (l.startsWith('//')) continue;
          expect(
            l.contains(RegExp('Papá|MenuId\\.papa|menuPapa', caseSensitive: true)),
            isFalse,
            reason: '$ruta:${n + 1}: $l',
          );
        }
      }
    });
  });
}
