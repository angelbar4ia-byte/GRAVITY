// Calendario de 13 semanas (sección 4.7; prueba «Calendario» de la 10).
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

import 'ayuda_presupuesto_seccion.dart';

List<FilaDeCalendario> calendario({
  Fecha? hoy,
  List<PrevisionDeHoy> previsiones = const [],
  int? saldoInicial,
  List<Ingreso>? ingresos,
  List<Compromiso>? compromisos,
  List<Deuda> deudas = const [],
  CalendarioDiasInhabiles? cal,
}) => calendarioDeSemanas(
  hoy: hoy ?? Fecha(2026, 10, 28),
  ingresos: ingresos ?? [ingresoAna(), ingresoAlex()],
  compromisos:
      compromisos ?? [compromisosEjemplo().firstWhere((c) => c.id == 'renta')],
  deudas: deudas,
  previsiones: previsiones,
  saldoInicial: saldoInicial,
  calendario: cal,
);

void main() {
  group('13 semanas con los ingresos y la renta de 5.6 bis', () {
    final filas = calendario();

    test('son 13 filas desde la semana de hoy, y solo esa se resalta', () {
      expect(filas, hasLength(13));
      expect(filas.first.semana.inicio, Fecha(2026, 10, 26));
      expect(filas.last.semana.inicio, Fecha(2027, 1, 18));
      expect(filas.where((f) => f.esLaDeHoy).map((f) => f.semana.inicio), [
        Fecha(2026, 10, 26),
      ]);
    });

    test('la semana del 26/oct. entra \$0 y sale \$8,000', () {
      expect(filas[0].entra, 0);
      expect(filas[0].sale, 800000);
      expect(filas[0].neto, -800000);
      expect(filas[0].renglones.single.nombre, 'Renta');
      expect(filas[0].renglones.single.fecha, Fecha(2026, 11, 1));
    });

    test('la semana del 2/nov. entra \$23,000', () {
      expect(filas[1].entra, 2300000);
      expect(filas[1].sale, 0);
    });

    test('un pago que se movió lo dice: del sáb 31/oct al lun 2/nov', () {
      final movidos = filas[1].renglones.where((r) => r.seMovio).toList();
      expect(movidos, hasLength(2));
      for (final r in movidos) {
        expect(r.programada, Fecha(2026, 10, 31));
        expect(r.fecha, Fecha(2026, 11, 2));
        expect(r.entra, isTrue);
      }
    });

    test('al cabo de 13 semanas: 6 pagos de Ana, 3 de Alex y 3 rentas', () {
      expect(
        filas.fold<int>(0, (t, f) => t + f.entra),
        6 * 900000 + 3 * 1400000,
      );
      expect(filas.fold<int>(0, (t, f) => t + f.sale), 3 * 800000);
    });

    test(
      'el neto es entra − sale y los renglones están ordenados por fecha',
      () {
        for (final f in filas) {
          expect(f.neto, f.entra - f.sale);
          final fechas = f.renglones.map((r) => r.fecha).toList();
          expect(fechas, [...fechas]..sort());
          for (final r in f.renglones) {
            expect(f.semana.contiene(r.fecha), isTrue);
          }
        }
      },
    );

    test('las semanas que cruzan de mes traen su nota', () {
      expect(filas[0].cruce, isNotNull);
      expect(filas[1].cruce, isNull);
    });
  });

  group('saldo proyectado', () {
    test(
      'acumula los netos desde el saldo con que empieza la semana de hoy',
      () {
        final filas = calendario(saldoInicial: 1000000);
        expect(filas[0].saldoProyectado, 200000);
        expect(filas[1].saldoProyectado, 200000 + 2300000);
        expect(calendario().first.saldoProyectado, isNull);
      },
    );
  });

  group('sobres de pagos grandes en el calendario', () {
    final hoy = Fecha(2026, 10, 28);
    final predial = gastoPrevisible(
      'predial',
      'Predial',
      156000,
      Fecha(2027, 1, 18), // lunes: 12 semanas después de la semana de hoy
    );
    final prev = (gasto: predial, sobre: sobreDe(predial));

    test('el pago sale en su semana y «vence en X» coincide con el sobre', () {
      final filas = calendario(hoy: hoy, previsiones: [prev]);
      final fila = filas.last;
      final r = fila.renglones.singleWhere(
        (r) => r.tipo == TipoDeRenglon.vencimientoDeSobre,
      );
      expect(r.monto, 156000);
      expect(fila.sale, 156000 + 0);
      final ev = evaluarSobre(
        gasto: predial,
        sobre: prev.sobre,
        hoy: hoy,
        aportaciones: const [],
      );
      expect(r.venceEnSemanas, 12);
      expect(r.venceEnSemanas, ev.venceEnSemanas);
      expect(ev.semanasRestantes, 13);
    });

    test('un vencimiento fuera de las 13 semanas no aparece', () {
      final lejos = gastoPrevisible(
        'lejos',
        'Lejos',
        100000,
        Fecha(2027, 2, 1),
      );
      final filas = calendario(
        previsiones: [(gasto: lejos, sobre: sobreDe(lejos))],
      );
      expect(
        filas
            .expand((f) => f.renglones)
            .where((r) => r.tipo == TipoDeRenglon.vencimientoDeSobre),
        isEmpty,
      );
    });

    test('un vencimiento en sábado se muestra el lunes, con su nota', () {
      final sab = gastoPrevisible('s', 'Sábado', 50000, Fecha(2026, 11, 14));
      final filas = calendario(
        previsiones: [(gasto: sab, sobre: sobreDe(sab))],
      );
      final r = filas
          .expand((f) => f.renglones)
          .singleWhere((r) => r.tipo == TipoDeRenglon.vencimientoDeSobre);
      expect(r.programada, Fecha(2026, 11, 14));
      expect(r.fecha, Fecha(2026, 11, 16));
      expect(r.seMovio, isTrue);
    });

    test('un sobre pagado o cancelado no vuelve a salir', () {
      final cancelado = sobreDe(predial)
          .copiar(estado: EstadoDelSobre.cancelado);
      final filas = calendario(
        hoy: hoy,
        previsiones: [(gasto: predial, sobre: cancelado)],
      );
      expect(
        filas
            .expand((f) => f.renglones)
            .where((r) => r.tipo == TipoDeRenglon.vencimientoDeSobre),
        isEmpty,
      );
    });
  });

  group('lo que no entra', () {
    test('ingresos inciertos y compromisos sin calendario no tienen fecha', () {
      final filas = calendario(
        ingresos: [ingresoAna().copiar(certeza: Certeza.incierta)],
        compromisos: [
          compromisosEjemplo().firstWhere((c) => c.id == 'placas-predial'),
        ],
      );
      expect(filas.expand((f) => f.renglones), isEmpty);
      expect(filas.fold<int>(0, (t, f) => t + f.entra + f.sale), 0);
    });

    test('abonos y reservas con calendario aparecen con su tipo', () {
      final filas = calendario(deudas: deudasEjemplo());
      final tipos = filas.expand((f) => f.renglones).map((r) => r.tipo).toSet();
      expect(tipos, {
        TipoDeRenglon.ingreso,
        TipoDeRenglon.compromiso,
        TipoDeRenglon.abono,
      });
    });
  });

  group('bordes de fecha', () {
    test('hoy en domingo: la primera fila es la semana que termina hoy', () {
      final f = calendario(hoy: Fecha(2026, 11, 1));
      expect(f.first.semana.inicio, Fecha(2026, 10, 26));
      expect(f.first.esLaDeHoy, isTrue);
    });

    test('a la medianoche del domingo al lunes cambia la semana de hoy', () {
      final domingo = calendario(hoy: Fecha(2026, 11, 1));
      final lunes = calendario(hoy: Fecha(2026, 11, 2));
      expect(
        lunes.first.semana.inicio,
        domingo.first.semana.inicio.sumarDias(7),
      );
    });

    test('un horizonte inválido se rechaza', () {
      expect(
        () => calendarioDeSemanas(hoy: Fecha(2026, 10, 28), semanas: 0),
        throwsArgumentError,
      );
      expect(
        () => calendarioDeSemanas(hoy: Fecha(2026, 10, 28), semanas: 105),
        throwsArgumentError,
      );
      expect(
        calendarioDeSemanas(hoy: Fecha(2026, 10, 28), semanas: 1),
        hasLength(1),
      );
    });
  });
}
