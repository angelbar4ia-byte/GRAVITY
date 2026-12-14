import 'package:alimentacion_dominio/alimentacion_dominio.dart';
import 'package:test/test.dart';

import 'ejemplo.dart';

void main() {
  final propio = ItemLista(
    id: 'p1',
    nombre: 'Yogur',
    cantidadMilesimas: 1000,
    precioUnitarioCentavos: 1800,
    agregadoPorId: ana,
    agregadoEn: DateTime(2026, 12, 9),
  );
  final comprado = propio.marcarComprado(
    porId: beto,
    en: DateTime(2026, 12, 9, 17),
  );

  PermisosPresupuestoSimple p(CuentaAlimentacion c, {bool papa = false}) =>
      PermisosPresupuestoSimple(c, papaConectado: papa);

  group('dueño y pareja (criterio 15)', () {
    for (final c in [CuentaAlimentacion.dueno, CuentaAlimentacion.pareja]) {
      test('$c lleva la lista completa', () {
        final x = p(c);
        expect(x.puedeVerLista, isTrue);
        expect(x.puedeVerCifras, isTrue);
        expect(x.veSoloIndicador, isFalse);
        expect(x.puedeFijarMonto, isTrue);
        expect(x.puedeAgregar, isTrue);
        expect(x.puedeMarcarComprado, isTrue);
        expect(x.puedeRegresarComprado, isTrue);
        expect(x.puedeEditar(propio, beto), isTrue); // aunque no lo agregó
        expect(x.puedeBorrar(propio, beto), isTrue);
        expect(
          x.puedeEditar(comprado, ana),
          isFalse,
        ); // un comprado no se edita
      });
      test('$c no cambia con el interruptor de Papá', () {
        for (final papa in [true, false]) {
          expect(p(c, papa: papa).puedeAgregar, isTrue);
          expect(p(c, papa: papa).puedeVerCifras, isTrue);
        }
      });
    }
  });

  group('cuenta maestra: solo lectura (D19)', () {
    final x = p(CuentaAlimentacion.maestra);
    test('ve todo y no escribe nada', () {
      expect(x.puedeVerLista, isTrue);
      expect(x.puedeVerCifras, isTrue);
      expect(x.puedeFijarMonto, isFalse);
      expect(x.puedeAgregar, isFalse);
      expect(x.puedeMarcarComprado, isFalse);
      expect(x.puedeRegresarComprado, isFalse);
      expect(x.puedeEditar(propio, ana), isFalse);
      expect(x.puedeBorrar(propio, ana), isFalse);
    });
  });

  group('familiar', () {
    test('con Papá desconectado (D32) no ve ni hace nada', () {
      final x = p(CuentaAlimentacion.familiar);
      expect(x.puedeVerLista, isFalse);
      expect(x.puedeVerCifras, isFalse);
      expect(x.veSoloIndicador, isFalse);
      expect(x.puedeAgregar, isFalse);
      expect(x.puedeEditar(propio, ana), isFalse);
      expect(x.puedeBorrar(propio, ana), isFalse);
    });
    test('con Papá conectado: ve la lista sin cifras y agrega', () {
      final x = p(CuentaAlimentacion.familiar, papa: true);
      expect(x.puedeVerLista, isTrue);
      expect(x.puedeVerCifras, isFalse);
      expect(x.veSoloIndicador, isTrue);
      expect(x.puedeVerAvisoConCifras, isFalse);
      expect(x.puedeAgregar, isTrue);
      expect(x.puedeFijarMonto, isFalse);
      expect(x.puedeMarcarComprado, isFalse);
      expect(x.puedeRegresarComprado, isFalse);
    });
    test('edita y borra solo lo suyo y pendiente', () {
      final x = p(CuentaAlimentacion.familiar, papa: true);
      expect(x.puedeEditar(propio, ana), isTrue);
      expect(x.puedeBorrar(propio, ana), isTrue);
      expect(x.puedeEditar(propio, beto), isFalse); // lo agregó otra persona
      expect(x.puedeBorrar(propio, beto), isFalse);
      expect(x.puedeEditar(comprado, ana), isFalse); // ya comprado
    });
  });

  group('cuidadora y Casa nunca (D5, D28)', () {
    for (final c in [CuentaAlimentacion.cuidador, CuentaAlimentacion.casa]) {
      for (final papa in [true, false]) {
        test('$c (Papá conectado: $papa) no ve ni agrega', () {
          final x = p(c, papa: papa);
          expect(x.puedeVerLista, isFalse);
          expect(x.puedeVerCifras, isFalse);
          expect(x.veSoloIndicador, isFalse);
          expect(x.puedeFijarMonto, isFalse);
          expect(x.puedeAgregar, isFalse);
          expect(x.puedeMarcarComprado, isFalse);
          expect(x.puedeEditar(propio, ana), isFalse);
          expect(x.puedeBorrar(propio, ana), isFalse);
        });
      }
    }
    test('el modo Casa de la tablet pública no muestra nada', () {
      expect(PermisosPresupuestoSimple.veEnModoCasa, isFalse);
    });
  });

  test(
    'con la app real hoy (Papá desconectado) solo ven dueño, pareja y maestra',
    () {
      final quienVe = [
        for (final c in CuentaAlimentacion.values)
          if (p(c).puedeVerLista) c,
      ];
      expect(quienVe, [
        CuentaAlimentacion.dueno,
        CuentaAlimentacion.pareja,
        CuentaAlimentacion.maestra,
      ]);
    },
  );

  group('monto por persona y libro de la casa (decisión del 11/dic/2026)', () {
    test('dueño y pareja ven y fijan solo su monto propio', () {
      for (final c in [CuentaAlimentacion.dueno, CuentaAlimentacion.pareja]) {
        final x = p(c);
        expect(x.puedeVerMontoDePersona(ana, ana), isTrue);
        expect(x.puedeFijarMontoDePersona(ana, ana), isTrue);
        // El de otra persona no se ve ni se fija.
        expect(x.puedeVerMontoDePersona(beto, ana), isFalse);
        expect(x.puedeFijarMontoDePersona(beto, ana), isFalse);
        // Sin saber quién es quien consulta no hay monto propio.
        expect(x.puedeVerMontoDePersona('', ''), isFalse);
        expect(x.puedeFijarMontoDePersona('', ''), isFalse);
      }
    });

    test('la cuenta maestra ve el de cualquiera y no fija ninguno', () {
      final x = p(CuentaAlimentacion.maestra);
      expect(x.puedeVerMontoDePersona(ana, beto), isTrue);
      expect(x.puedeVerMontoDePersona(beto, beto), isTrue);
      expect(x.puedeFijarMontoDePersona(ana, ana), isFalse);
      expect(x.puedeFijarMontoDePersona(beto, beto), isFalse);
    });

    test('familiar, cuidadora y Casa nunca ven ni fijan uno', () {
      for (final c in [
        CuentaAlimentacion.familiar,
        CuentaAlimentacion.cuidador,
        CuentaAlimentacion.casa,
      ]) {
        for (final papa in [true, false]) {
          final x = p(c, papa: papa);
          expect(x.puedeVerMontoDePersona(ana, ana), isFalse, reason: '$c');
          expect(x.puedeFijarMontoDePersona(ana, ana), isFalse, reason: '$c');
        }
      }
    });

    test(
      'el dueño y la pareja eligen el libro de la casa (ali_fijar_libro_casa); '
      'nadie más',
      () {
        const quienes = {CuentaAlimentacion.dueno, CuentaAlimentacion.pareja};
        for (final c in CuentaAlimentacion.values) {
          expect(
            p(c).puedeElegirLibroDeLaCasa,
            quienes.contains(c),
            reason: '$c',
          );
          expect(
            p(c, papa: true).puedeElegirLibroDeLaCasa,
            quienes.contains(c),
            reason: '$c con Papá',
          );
        }
      },
    );
  });
}
