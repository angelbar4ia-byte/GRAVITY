// Presupuesto de comida simple: monto por persona, umbral «Ya casi» editable y
// libro de la casa del cierre de compra (decisiones del dueño del 11/dic/2026).
// Servicio y repositorio en memoria. Datos inventados.
import 'package:alimentacion_dominio/alimentacion_dominio.dart' as dom;
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/alimentacion/casos_uso/captura_presupuesto.dart';
import 'package:gravity/modulos/alimentacion/casos_uso/libro_casa.dart';
import 'package:gravity/modulos/alimentacion/casos_uso/servicio_alimentacion.dart'
    show PermisoDenegado;
import 'package:gravity/modulos/alimentacion/casos_uso/servicio_presupuesto_simple.dart';
import 'package:gravity/modulos/alimentacion/datos/libro_casa.dart';
import 'package:gravity/nucleo/contratos/roles.dart';

import 'presupuesto_ayuda.dart';

Matcher _errorDe(String parte) => throwsA(
  isA<dom.ErrorPresupuestoSimple>().having(
    (e) => e.mensaje,
    'mensaje',
    contains(parte),
  ),
);

Future<ResultadoRegistroLote> _cerrar(
  ServicioPresupuestoSimple s, {
  String cuenta = 'cuenta-efectivo',
  String? libroId,
  ErrorLibroCasaPorElegir? reintento,
}) async => s.registrarCompraEnFinanzas(
  semana: lunes7,
  cuentaPagoId: cuenta,
  confirmado: (await s.vista(lunes7)).lote,
  libroId: libroId,
  reintento: reintento,
);

void main() {
  group('captura del umbral «Ya casi»', () {
    test('porcentaje escrito a puntos base, sin double', () {
      expect(umbralOpcional('10'), 1000);
      expect(umbralOpcional(' 7.5 % '), 750);
      expect(umbralOpcional('12,25'), 1225);
      expect(umbralOpcional('0'), 0);
      expect(umbralOpcional('50'), 5000);
      expect(umbralOpcional(''), isNull);
      expect(umbralOpcional('  '), isNull);
    });

    test('fuera de 0 a 50 %, con letras o con tres decimales: error claro', () {
      for (final malo in ['50.01', '51', '100', '-1', 'abc', '1.234', '1..2']) {
        expect(
          () => umbralOpcional(malo),
          throwsA(
            isA<dom.ErrorPresupuestoSimple>().having(
              (e) => e.mensaje,
              'mensaje',
              contains('0 % a 50 %'),
            ),
          ),
          reason: malo,
        );
      }
    });

    test('puntos base a porcentaje editable', () {
      expect(puntosBaseAPorcentaje(1000), '10');
      expect(puntosBaseAPorcentaje(750), '7.5');
      expect(puntosBaseAPorcentaje(1225), '12.25');
      expect(puntosBaseAPorcentaje(0), '0');
      expect(puntosBaseAPorcentaje(5000), '50');
    });
  });

  group('umbral «Ya casi» editable (monto del hogar)', () {
    test('sin tocarlo vale 10 %; el monto del hogar sigue existiendo', () async {
      final e = EntornoPresupuesto();
      final s = e.servicio();
      await s.fijarMonto(lunes7, 10000);
      final v = await s.vista(lunes7);
      expect(v.umbralCercaPuntosBase, 1000);
      expect(v.resumen!.montoCentavos, 10000);
    });

    test('con 15 % restante: 10 % da «Cabe» y 20 % da «Ya casi»', () async {
      final e = EntornoPresupuesto();
      final s = e.servicio();
      await s.fijarMonto(lunes7, 10000);
      await s.agregar(
        nombre: 'Despensa',
        cantidadMilesimas: 1000,
        precioUnitarioCentavos: 8500,
      );
      expect((await s.vista(lunes7)).estado, dom.EstadoPresupuesto.dentro);
      await s.fijarMonto(lunes7, 10000, umbralCercaPuntosBase: 2000);
      final v = await s.vista(lunes7);
      expect(v.umbralCercaPuntosBase, 2000);
      expect(v.estado, dom.EstadoPresupuesto.cerca);
    });

    test('con 0 % solo avisa cuando ya no queda nada y pasa a «Se pasó»', () async {
      final e = EntornoPresupuesto();
      final s = e.servicio();
      await s.fijarMonto(lunes7, 10000, umbralCercaPuntosBase: 0);
      await s.agregar(
        nombre: 'Despensa',
        cantidadMilesimas: 1000,
        precioUnitarioCentavos: 9900,
      );
      expect((await s.vista(lunes7)).estado, dom.EstadoPresupuesto.dentro);
      await s.agregar(
        nombre: 'Pan',
        cantidadMilesimas: 1000,
        precioUnitarioCentavos: 100,
      );
      // Queda exactamente 0: con 0 % ya es «Ya casi», no «Se pasó».
      expect((await s.vista(lunes7)).estado, dom.EstadoPresupuesto.cerca);
      await s.agregar(
        nombre: 'Sal',
        cantidadMilesimas: 1000,
        precioUnitarioCentavos: 100,
      );
      expect((await s.vista(lunes7)).estado, dom.EstadoPresupuesto.pasado);
    });

    test('el umbral se hereda con el monto de las semanas siguientes', () async {
      final e = EntornoPresupuesto();
      final s = e.servicio();
      await s.fijarMonto(lunes7, 10000, umbralCercaPuntosBase: 2500);
      // Otro monto en la semana siguiente sin tocar el umbral: conserva 25 %.
      await s.fijarMonto(lunes14, 12000);
      expect((await s.vista(lunes14)).umbralCercaPuntosBase, 2500);
      // Con uno explícito, solo cambia desde esa semana.
      await s.fijarMonto(lunes28, 12000, umbralCercaPuntosBase: 500);
      expect((await s.vista(lunes28)).umbralCercaPuntosBase, 500);
      expect((await s.vista(lunes14)).umbralCercaPuntosBase, 2500);
      expect((await s.vista(lunes7)).umbralCercaPuntosBase, 2500);
    });

    test('un umbral fuera de 0 a 5000 puntos base no se guarda', () async {
      final e = EntornoPresupuesto();
      final s = e.servicio();
      await expectLater(
        s.fijarMonto(lunes7, 10000, umbralCercaPuntosBase: 5001),
        throwsA(isA<dom.ErrorPresupuestoSimple>()),
      );
      await expectLater(
        s.fijarMonto(lunes7, 10000, umbralCercaPuntosBase: -1),
        throwsA(isA<dom.ErrorPresupuestoSimple>()),
      );
      expect((await s.vista(lunes7)).resumen!.montoCentavos, isNull);
    });
  });

  group('monto semanal por persona', () {
    test('dueño y pareja tienen el suyo: «Mío» además de «Del hogar»', () async {
      final e = EntornoPresupuesto();
      final dueno = e.servicio();
      final pareja = e.servicio(rol: Rol.coadministrador, persona: personaLuis);
      expect([for (final a in await dueno.ambitos()) a.etiqueta], [
        'Del hogar',
        'Mío',
      ]);
      expect([for (final a in await pareja.ambitos()) a.personaId], [
        null,
        personaLuis,
      ]);
    });

    test('el monto propio solo resta lo que agrega esa persona; el del hogar '
        'sigue igual', () async {
      final e = EntornoPresupuesto();
      final ana = e.servicio();
      await ana.fijarMonto(lunes7, 150000);
      await ana.fijarMonto(lunes7, 50000, personaId: personaAna);
      await ana.agregar(
        nombre: 'Leche',
        cantidadMilesimas: 2000,
        precioUnitarioCentavos: 2850,
      );
      final luis = e.servicio(rol: Rol.coadministrador, persona: personaLuis);
      await luis.agregar(
        nombre: 'Jitomate',
        cantidadMilesimas: 750,
        precioUnitarioCentavos: 3200,
      );

      final hogar = await ana.vista(lunes7);
      expect(hogar.resumen!.montoCentavos, 150000);
      expect(hogar.resumen!.comprometidoCentavos, 5700 + 2400);

      e.personaActual = personaAna;
      final propia = await ana.vista(lunes7, personaId: personaAna);
      expect(propia.esMio, isTrue);
      expect(propia.resumen!.montoCentavos, 50000);
      expect(propia.resumen!.comprometidoCentavos, 5700);
      expect(propia.resumen!.restanteCentavos, 44300);
      expect([for (final x in propia.lista) x.item.nombre], ['Leche']);
      // En la vista de una persona no se ofrece cerrar la compra del hogar ni
      // el reparto «quién agregó».
      expect(propia.lote.productos, 0);
      expect(propia.aportes, isEmpty);
      expect(propia.puedeFijarMontoAqui, isTrue);

      // El monto de Luis no existe todavía: su vista es «sin monto» y solo
      // cuenta lo que agregó él.
      e.personaActual = personaLuis;
      final deLuis = await luis.vista(lunes7, personaId: personaLuis);
      expect(deLuis.resumen!.montoCentavos, isNull);
      expect(deLuis.estado, dom.EstadoPresupuesto.sinMonto);
      expect([for (final x in deLuis.lista) x.item.nombre], ['Jitomate']);
    });

    test('el monto propio tiene su propio umbral, aparte del del hogar', () async {
      final e = EntornoPresupuesto();
      final ana = e.servicio();
      await ana.fijarMonto(lunes7, 150000, umbralCercaPuntosBase: 500);
      await ana.fijarMonto(
        lunes7,
        50000,
        personaId: personaAna,
        umbralCercaPuntosBase: 3000,
      );
      expect((await ana.vista(lunes7)).umbralCercaPuntosBase, 500);
      expect(
        (await ana.vista(lunes7, personaId: personaAna)).umbralCercaPuntosBase,
        3000,
      );
      // Sin umbral, el monto propio nuevo parte de 10 %, no del del hogar.
      await ana.fijarMonto(lunes14, 60000, personaId: personaAna);
      expect(
        (await ana.vista(lunes14, personaId: personaAna)).umbralCercaPuntosBase,
        3000,
      );
      final luis = e.servicio(rol: Rol.coadministrador, persona: personaLuis);
      await luis.fijarMonto(lunes7, 20000, personaId: personaLuis);
      expect(
        (await luis.vista(lunes7, personaId: personaLuis)).umbralCercaPuntosBase,
        1000,
      );
    });

    test('quitar el monto propio no toca el del hogar', () async {
      final e = EntornoPresupuesto();
      final ana = e.servicio();
      await ana.fijarMonto(lunes7, 150000);
      await ana.fijarMonto(lunes7, 50000, personaId: personaAna);
      expect(await ana.quitarMonto(lunes7, personaId: personaAna), isTrue);
      expect(
        (await ana.vista(lunes7, personaId: personaAna)).resumen!.montoCentavos,
        isNull,
      );
      expect((await ana.vista(lunes7)).resumen!.montoCentavos, 150000);
      expect(await ana.quitarMonto(lunes7, personaId: personaAna), isFalse);
    });

    test('nadie fija ni quita el monto de otra persona', () async {
      final e = EntornoPresupuesto();
      final ana = e.servicio();
      final luis = e.servicio(rol: Rol.coadministrador, persona: personaLuis);
      await expectLater(
        luis.fijarMonto(lunes7, 1000, personaId: personaAna),
        throwsA(isA<PermisoDenegado>()),
      );
      await expectLater(
        ana.quitarMonto(lunes7, personaId: personaLuis),
        throwsA(isA<PermisoDenegado>()),
      );
    });

    test('dueño y pareja no ven el monto del otro', () async {
      final e = EntornoPresupuesto();
      final ana = e.servicio();
      final luis = e.servicio(rol: Rol.coadministrador, persona: personaLuis);
      await luis.fijarMonto(lunes7, 20000, personaId: personaLuis);
      await expectLater(
        ana.vista(lunes7, personaId: personaLuis),
        throwsA(isA<PermisoDenegado>()),
      );
      await expectLater(
        luis.vista(lunes7, personaId: personaAna),
        throwsA(isA<PermisoDenegado>()),
      );
    });

    test('la cuenta maestra lee el monto de cada persona pero no fija nada',
        () async {
      final e = EntornoPresupuesto();
      final ana = e.servicio();
      await ana.fijarMonto(lunes7, 50000, personaId: personaAna);
      final luis = e.servicio(rol: Rol.coadministrador, persona: personaLuis);
      await luis.fijarMonto(lunes7, 20000, personaId: personaLuis);
      final m = e.servicio(rol: Rol.coadministrador, maestra: true);
      // Solo se ofrecen las personas que tienen un monto, con su nombre.
      expect([for (final a in await m.ambitos()) a.etiqueta], [
        'Del hogar',
        'Ana',
        'Luis',
      ]);
      final v = await m.vista(lunes7, personaId: personaLuis);
      expect(v.resumen!.montoCentavos, 20000);
      expect(v.esMio, isFalse);
      expect(v.puedeFijarMontoAqui, isFalse);
      expect(v.puedeQuitarMonto, isFalse);
      await expectLater(
        m.fijarMonto(lunes7, 1000, personaId: personaLuis),
        throwsA(isA<PermisoDenegado>()),
      );
      await expectLater(
        m.fijarMonto(lunes7, 1000),
        throwsA(isA<PermisoDenegado>()),
      );
    });

    test('el familiar con Papá conectado solo ve el indicador del hogar, sin '
        'cifras ni montos de personas', () async {
      final e = EntornoPresupuesto();
      final ana = e.servicio();
      await ana.fijarMonto(lunes7, 150000);
      await ana.fijarMonto(lunes7, 50000, personaId: personaAna);
      final f = e.servicio(
        rol: Rol.familiar,
        papaConectado: true,
        persona: personaLuis,
      );
      expect([for (final a in await f.ambitos()) a.personaId], [null]);
      final v = await f.vista(lunes7);
      expect(v.resumen, isNull);
      expect(v.hayCifras, isFalse);
      expect(v.puedeFijarMontoAqui, isFalse);
      await expectLater(
        f.vista(lunes7, personaId: personaAna),
        throwsA(isA<PermisoDenegado>()),
      );
      await expectLater(
        f.fijarMonto(lunes7, 1000, personaId: personaLuis),
        throwsA(isA<PermisoDenegado>()),
      );
    });

    test('Casa/tablet y cuidadora no ven ni fijan nada', () async {
      final e = EntornoPresupuesto();
      for (final rol in [Rol.casa, Rol.cuidador]) {
        final s = e.servicio(rol: rol, persona: personaLuis);
        await expectLater(s.vista(lunes7), throwsA(isA<PermisoDenegado>()));
        await expectLater(
          s.vista(lunes7, personaId: personaLuis),
          throwsA(isA<PermisoDenegado>()),
        );
        await expectLater(
          s.fijarMonto(lunes7, 1000, personaId: personaLuis),
          throwsA(isA<PermisoDenegado>()),
        );
        expect([for (final a in await s.ambitos()) a.personaId], [null]);
      }
    });

    test('el repositorio en memoria tampoco deja fijar el monto de otra '
        'persona', () async {
      final e = EntornoPresupuesto();
      e.personaActual = personaAna;
      await expectLater(
        e.repo.fijarMonto(lunes7, 1000, personaId: personaLuis),
        throwsA(isA<dom.ErrorPresupuestoSimple>()),
      );
      expect(await e.repo.personasConMonto(), isEmpty);
      await e.repo.fijarMonto(lunes7, 1000, personaId: personaAna);
      expect(await e.repo.personasConMonto(), {personaAna});
      expect((await e.repo.montos()).where((m) => m.personaId == null), isEmpty);
      expect(
        (await e.repo.montos(personaId: personaAna)).single.centavos,
        1000,
      );
    });
  });

  group('libro de la casa del cierre de compra', () {
    Future<ServicioPresupuestoSimple> conUnaCompra(
      EntornoPresupuesto e, {
      Rol rol = Rol.dueno,
    }) async {
      final s = e.servicio(rol: rol);
      final ids = await e.sembrar(s);
      await s.marcarComprado(ids['Leche']!);
      return s;
    }

    test('ya guardado: se usa ese y no se vuelve a guardar', () async {
      final e = EntornoPresupuesto();
      final s = await conUnaCompra(e);
      final o = await s.opcionesDeCierre();
      expect(o.situacion!.estado, EstadoLibroCasa.elegido);
      expect(o.libro!.id, 'libro-casa');
      expect(o.hayQueElegirLibro, isFalse);
      expect(o.seGuardaAlCerrar, isFalse);
      await _cerrar(s);
      expect(e.repo.libros.guardados, 0);
      expect(e.repo.movimientos, hasLength(1));
    });

    test('un único libro compartido: se usa solo y queda guardado al cerrar',
        () async {
      final e = EntornoPresupuesto(
        libro: null,
        compartidos: const [libroGastosCasa],
      );
      final s = await conUnaCompra(e);
      final o = await s.opcionesDeCierre();
      expect(o.situacion!.estado, EstadoLibroCasa.unicoSinGuardar);
      expect(o.libro!.id, 'libro-casa');
      expect(o.cuentas, isNotEmpty);
      expect(o.hayQueElegirLibro, isFalse);
      expect(o.seGuardaAlCerrar, isTrue);
      expect(o.puedeGuardarLibro, isTrue);
      // Todavía no se guardó nada: solo al confirmar.
      expect(e.repo.libros.libroElegido, isNull);
      await _cerrar(s);
      expect(e.repo.libros.libroElegido!.id, 'libro-casa');
      expect(e.repo.libros.guardados, 1);
      // La segunda compra ya no pregunta ni guarda otra vez.
      expect((await s.opcionesDeCierre()).seGuardaAlCerrar, isFalse);
    });

    test('varios libros compartidos: se pregunta y la elección queda guardada',
        () async {
      final e = EntornoPresupuesto(
        libro: null,
        compartidos: const [libroViaje, libroGastosCasa],
      );
      final s = await conUnaCompra(e);
      final o = await s.opcionesDeCierre();
      expect(o.situacion!.estado, EstadoLibroCasa.variosSinElegir);
      expect(o.hayQueElegirLibro, isTrue);
      expect(o.libro, isNull);
      expect(o.cuentas, isEmpty);
      expect(o.librosPorElegir, hasLength(2));
      // Sin elegir no se registra nada.
      await expectLater(_cerrar(s), _errorDe('Elige el libro de la casa'));
      expect(e.repo.movimientos, isEmpty);
      expect(e.repo.libros.libroElegido, isNull);
      // Un libro que no es de los compartidos tampoco.
      await expectLater(
        _cerrar(s, libroId: 'libro-ajeno'),
        _errorDe('no es uno de los libros compartidos'),
      );
      // Las cuentas de pago se piden del libro elegido, antes de guardarlo.
      expect(await s.cuentasDeLibro('libro-viaje'), isNotEmpty);
      final r = await _cerrar(s, libroId: 'libro-viaje');
      expect(r.productos, 1);
      expect(e.repo.libros.libroElegido!.id, 'libro-viaje');
      expect(e.repo.libros.guardados, 1);
      expect((await s.opcionesDeCierre()).libro!.id, 'libro-viaje');
    });

    test('la pareja también deja guardado el libro (ali_fijar_libro_casa): el '
        'único compartido se usa y se guarda', () async {
      final e = EntornoPresupuesto(
        libro: null,
        compartidos: const [libroGastosCasa],
      );
      final s = await conUnaCompra(e, rol: Rol.coadministrador);
      final o = await s.opcionesDeCierre();
      expect(o.puedeGuardarLibro, isTrue);
      expect(o.seGuardaAlCerrar, isTrue);
      final r = await _cerrar(s);
      expect(r.productos, 1);
      expect(e.repo.movimientos, hasLength(1));
      expect(e.repo.libros.libroElegido!.id, 'libro-casa');
      expect(e.repo.libros.guardados, 1);
    });

    test('la pareja con varios libros: elige y queda guardado', () async {
      final e = EntornoPresupuesto(
        libro: null,
        compartidos: const [libroViaje, libroGastosCasa],
      );
      final s = await conUnaCompra(e, rol: Rol.coadministrador);
      expect((await s.opcionesDeCierre()).hayQueElegirLibro, isTrue);
      await expectLater(_cerrar(s), _errorDe('Elige el libro de la casa'));
      await _cerrar(s, libroId: 'libro-viaje');
      expect(e.repo.libros.libroElegido!.id, 'libro-viaje');
    });

    test('la cuenta maestra no cierra compras ni guarda el libro: se le '
        'explica sin mencionar un error del servidor', () async {
      final e = EntornoPresupuesto(
        libro: null,
        compartidos: const [libroGastosCasa],
      );
      final m = e.servicio(rol: Rol.coadministrador, maestra: true);
      expect(m.libroCasa.puedeElegir, isFalse);
      await expectLater(m.libroCasa.cambiar('libro-casa'), _errorDe('Solo el dueño o la pareja'));
      expect(e.repo.libros.guardados, 0);
    });

    group('AL007: el servidor no tiene libro guardado ni un único compartido',
        () {
      Future<(ServicioPresupuestoSimple, EntornoPresupuesto)> montar(
        Rol rol,
      ) async {
        final e = EntornoPresupuesto(
          compartidos: const [libroGastosCasa, libroViaje],
        );
        final s = await conUnaCompra(e, rol: rol);
        return (s, e);
      }

      for (final rol in [Rol.dueno, Rol.coadministrador]) {
        test('${rol.name}: muestra la elección, la guarda con la función y '
            'reintenta con el mismo movimiento', () async {
          final (s, e) = await montar(rol);
          e.repo.pedirLibroEnElProximoCierre = true;
          late ErrorLibroCasaPorElegir err;
          try {
            await _cerrar(s);
            fail('debía pedir el libro');
          } on ErrorLibroCasaPorElegir catch (x) {
            err = x;
          }
          expect([for (final l in err.opciones) l.id], [
            'libro-casa',
            'libro-viaje',
          ]);
          expect(err.cuentaPagoId, 'cuenta-efectivo');
          expect(e.repo.movimientos, isEmpty);
          // Reintentar sin elegir libro no manda nada.
          await expectLater(
            _cerrar(s, reintento: err),
            _errorDe('Elige el libro de la casa'),
          );
          expect(e.repo.movimientos, isEmpty);
          // Elige el libro: se guarda y el cierre usa el MISMO movimiento.
          final r = await _cerrar(s, libroId: 'libro-viaje', reintento: err);
          expect(r.movimientoId, err.movimientoId);
          expect(e.repo.libros.libroElegido!.id, 'libro-viaje');
          expect(e.repo.libros.guardados, 1);
          expect(e.repo.movimientos.single.id, err.movimientoId);
          expect(e.repo.cierresDescartados, isEmpty);
        });
      }

      test('si cambia la cuenta de pago, el intento anterior se deja y el '
          'cierre lleva otro movimiento', () async {
        final (s, e) = await montar(Rol.dueno);
        e.repo.pedirLibroEnElProximoCierre = true;
        late ErrorLibroCasaPorElegir err;
        try {
          await _cerrar(s);
          fail('debía pedir el libro');
        } on ErrorLibroCasaPorElegir catch (x) {
          err = x;
        }
        final r = await _cerrar(
          s,
          cuenta: 'cuenta-tarjeta',
          libroId: 'libro-casa',
          reintento: err,
        );
        expect(r.movimientoId, isNot(err.movimientoId));
        expect(e.repo.cierresDescartados, [err.movimientoId]);
        expect(e.repo.movimientos.single.id, r.movimientoId);
      });

      test('sin permiso para guardar el libro no se reintenta nada', () async {
        final e = EntornoPresupuesto(
          compartidos: const [libroGastosCasa, libroViaje],
        );
        final s = await conUnaCompra(e);
        e.repo.pedirLibroEnElProximoCierre = true;
        late ErrorLibroCasaPorElegir err;
        try {
          await _cerrar(s);
          fail('debía pedir el libro');
        } on ErrorLibroCasaPorElegir catch (x) {
          err = x;
        }
        final f = e.servicio(rol: Rol.familiar, papaConectado: true);
        await expectLater(
          f.registrarCompraEnFinanzas(
            semana: lunes7,
            cuentaPagoId: 'cuenta-efectivo',
            confirmado: (await s.vista(lunes7)).lote,
            libroId: 'libro-viaje',
            reintento: err,
          ),
          throwsA(isA<PermisoDenegado>()),
        );
        expect(e.repo.movimientos, isEmpty);
        expect(e.repo.libros.guardados, 0);
      });
    });

    test('la pareja sí cierra cuando el dueño ya dejó el libro guardado',
        () async {
      final e = EntornoPresupuesto();
      final s = await conUnaCompra(e, rol: Rol.coadministrador);
      final r = await _cerrar(s);
      expect(r.productos, 1);
      expect(e.repo.movimientos, hasLength(1));
    });

    test('sin ningún libro compartido avisa con el motivo y no registra',
        () async {
      final e = EntornoPresupuesto(libro: null);
      final s = await conUnaCompra(e);
      final o = await s.opcionesDeCierre();
      expect(o.situacion!.estado, EstadoLibroCasa.sinLibros);
      expect(o.libro, isNull);
      expect(o.hayQueElegirLibro, isFalse);
      await expectLater(
        _cerrar(s),
        _errorDe('Todavía no hay un libro de la casa'),
      );
      expect(e.repo.movimientos, isEmpty);
    });

    test('la cuenta maestra y quien no marca compras no cierran compras',
        () async {
      final e = EntornoPresupuesto();
      final m = e.servicio(rol: Rol.coadministrador, maestra: true);
      await expectLater(m.opcionesDeCierre(), throwsA(isA<PermisoDenegado>()));
      await expectLater(
        m.cuentasDeLibro('libro-casa'),
        throwsA(isA<PermisoDenegado>()),
      );
    });

    group('servicio reutilizable (Ajustes de Finanzas)', () {
      test('cambiar: el dueño y la pareja, solo entre los compartidos; los '
          'demás no', () async {
        final e = EntornoPresupuesto(
          compartidos: const [libroGastosCasa, libroViaje],
        );
        final dueno = e.servicio();
        final cambio = await dueno.libroCasa.cambiar('libro-viaje');
        expect(cambio.nombre, 'Viaje');
        expect((await dueno.libroCasa.situacion()).libro!.id, 'libro-viaje');
        await expectLater(
          dueno.libroCasa.cambiar('libro-ajeno'),
          _errorDe('no es uno de los libros compartidos'),
        );
        final pareja = e.servicio(rol: Rol.coadministrador);
        expect((await pareja.libroCasa.cambiar('libro-casa')).id, 'libro-casa');
        expect((await dueno.libroCasa.situacion()).libro!.id, 'libro-casa');
        expect(e.repo.libros.guardados, 2);
        for (final (rol, maestra, papa) in [
          (Rol.coadministrador, true, false),
          (Rol.familiar, false, true),
          (Rol.familiar, false, false),
          (Rol.cuidador, false, false),
          (Rol.casa, false, false),
        ]) {
          final otro = e.servicio(rol: rol, maestra: maestra, papaConectado: papa);
          await expectLater(
            otro.libroCasa.cambiar('libro-viaje'),
            _errorDe('Solo el dueño o la pareja eligen'),
            reason: '$rol $maestra $papa',
          );
        }
        expect((await pareja.libroCasa.situacion()).libro!.id, 'libro-casa');
        expect(e.repo.libros.guardados, 2);
      });

      test('situación sin servidor: no disponible, sin inventar nada', () async {
        const repo = RepositorioLibroCasaSinServidor();
        final s = ServicioLibroCasa(repo, puedeElegir: true);
        expect(s.disponible, isFalse);
        expect((await s.situacion()).estado, EstadoLibroCasa.noDisponible);
        await expectLater(
          s.usarParaLaCompra(),
          _errorDe('todavía no está activo'),
        );
        await expectLater(
          s.cambiar('x'),
          _errorDe('todavía no está activo'),
        );
      });
    });
  });

  group('permisos del dominio para el monto por persona y el libro', () {
    test('quién ve y quién fija el monto de una persona', () {
      final dueno = dom.PermisosPresupuestoSimple(dom.CuentaAlimentacion.dueno);
      final maestra = dom.PermisosPresupuestoSimple(
        dom.CuentaAlimentacion.maestra,
      );
      final familiar = dom.PermisosPresupuestoSimple(
        dom.CuentaAlimentacion.familiar,
        papaConectado: true,
      );
      expect(dueno.puedeVerMontoDePersona('a', 'a'), isTrue);
      expect(dueno.puedeVerMontoDePersona('b', 'a'), isFalse);
      expect(maestra.puedeVerMontoDePersona('b', 'a'), isTrue);
      expect(familiar.puedeVerMontoDePersona('a', 'a'), isFalse);
      expect(dueno.puedeFijarMontoDePersona('a', 'a'), isTrue);
      expect(maestra.puedeFijarMontoDePersona('a', 'a'), isFalse);
      expect(dueno.puedeElegirLibroDeLaCasa, isTrue);
      expect(
        dom.PermisosPresupuestoSimple(dom.CuentaAlimentacion.pareja)
            .puedeElegirLibroDeLaCasa,
        isTrue,
      );
      expect(maestra.puedeElegirLibroDeLaCasa, isFalse);
      expect(familiar.puedeElegirLibroDeLaCasa, isFalse);
    });
  });
}
