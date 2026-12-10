// Totales de deudas (criterios T1 a T3 de
// docs/specs/fase-8-finanzas-limite-y-totales.md). Datos inventados.
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

final libroAna = Libro(
  id: 'libro-ana',
  nombre: 'Finanzas de Ana',
  tipo: TipoLibro.personal,
  titularId: 'ana',
);
final libroAlex = Libro(
  id: 'libro-alex',
  nombre: 'Finanzas de Alex',
  tipo: TipoLibro.personal,
  titularId: 'alex',
);
final libroCasa = Libro(
  id: 'libro-casa',
  nombre: 'Gastos de la casa',
  tipo: TipoLibro.compartido,
);
final libroPapa = Libro(
  id: 'libro-papa',
  nombre: 'Papá (ejemplo)',
  tipo: TipoLibro.representado,
  titularId: 'papa',
);

var _n = 0;

/// Un libro con una deuda por cada [saldos]; `null` = sin cuenta (saldo
/// desconocido); un negativo se modela con un pago de más.
class _Mundo {
  final cuentas = <Cuenta>[];
  final movimientos = <Movimiento>[];
  final deudas = <Deuda>[];

  void agregarDeuda(
    Libro libro,
    String nombre,
    int? saldo, {
    bool activa = true,
    ClaseDeuda clase = ClaseDeuda.tarjeta,
    TipoCuenta tipo = TipoCuenta.tarjeta,
  }) {
    final id = 'd${++_n}';
    String? cuentaId;
    if (saldo != null) {
      cuentaId = 'c$id';
      cuentas.add(
        Cuenta(id: cuentaId, nombre: nombre, tipo: tipo, libroId: libro.id),
      );
      final aperturaId = 'ap-${libro.id}';
      if (!cuentas.any((c) => c.id == aperturaId)) {
        cuentas.add(
          Cuenta(
            id: aperturaId,
            nombre: 'Apertura',
            tipo: TipoCuenta.apertura,
            libroId: libro.id,
          ),
        );
        cuentas.add(
          Cuenta(
            id: 'banco-${libro.id}',
            nombre: 'Banco',
            tipo: TipoCuenta.banco,
            libroId: libro.id,
          ),
        );
      }
      if (saldo > 0) {
        movimientos.add(_apertura(cuentaId, aperturaId, saldo));
      } else if (saldo < 0) {
        // Pagó de más: el saldo queda negativo.
        movimientos.add(
          Movimiento(
            id: 'p$id',
            tipo: TipoMovimiento.apertura,
            fecha: Fecha(2026, 12, 1),
            registradoEn: DateTime.utc(2026, 12, 1, 9),
            cuentaOrigenId: aperturaId,
            cuentaDestinoId: 'banco-${libro.id}',
            monto: -saldo,
            realizadoPor: 'ana',
          ),
        );
        movimientos.add(
          Movimiento(
            id: 'q$id',
            tipo: TipoMovimiento.pagoDeuda,
            fecha: Fecha(2026, 12, 2),
            registradoEn: DateTime.utc(2026, 12, 2, 9),
            cuentaOrigenId: 'banco-${libro.id}',
            cuentaDestinoId: cuentaId,
            monto: -saldo,
            realizadoPor: 'ana',
          ),
        );
      }
    }
    deudas.add(
      Deuda(
        id: id,
        libroId: libro.id,
        nombre: nombre,
        tipo: clase.tipo,
        clase: clase,
        cuentaPasivoId: cuentaId,
        abono: 100000,
        frecuencia: Frecuencia.mensual,
        tasaAnualPuntosBase: clase.exigeTasa ? 4500 : 0,
        activa: activa,
      ),
    );
  }

  Movimiento _apertura(String cuentaId, String aperturaId, int monto) =>
      Movimiento(
        id: 'a$cuentaId',
        tipo: TipoMovimiento.apertura,
        fecha: Fecha(2026, 12, 1),
        registradoEn: DateTime.utc(2026, 12, 1, 8),
        cuentaOrigenId: cuentaId,
        cuentaDestinoId: aperturaId,
        monto: monto,
        realizadoPor: 'ana',
      );

  DatosFinanzas datos(List<Libro> libros) => DatosFinanzas(
    libros: libros,
    cuentas: cuentas,
    movimientos: movimientos,
    deudas: deudas,
  );
}

void main() {
  group('Total y desglose (T1)', () {
    test('suma los saldos positivos de las deudas activas y el desglose suma '
        'el total', () {
      final m = _Mundo()
        ..agregarDeuda(libroAna, 'Tarjeta A', 1000000) // $10,000.00
        ..agregarDeuda(
          libroAna,
          'Préstamo A',
          250050,
          clase: ClaseDeuda.prestamo,
        )
        ..agregarDeuda(libroAlex, 'Tarjeta B', 300000)
        ..agregarDeuda(libroCasa, 'Tarjeta casa', 80000);
      final t = totalesDeDeudas(m.datos([libroAna, libroAlex, libroCasa]), [
        libroAna,
        libroAlex,
        libroCasa,
      ], primeroPersonaId: 'ana');
      expect(t.total, 1000000 + 250050 + 300000 + 80000);
      expect(t.deudasConSaldo, 4);
      expect(t.sinSaldoConocido, 0);
      expect(t.grupos.map((g) => g.clave), ['ana', 'alex', 'libro-casa']);
      expect(t.grupos.map((g) => g.total), [1250050, 300000, 80000]);
      expect(t.grupos.map((g) => g.tipo), [
        TipoGrupoDeuda.persona,
        TipoGrupoDeuda.persona,
        TipoGrupoDeuda.libroCompartido,
      ]);
      expect(t.grupos.fold(0, (s, g) => s + g.total), t.total);
      expect(t.grupos.first.personaId, 'ana');
      expect(t.grupos.last.personaId, isNull);
    });

    test('quien mira va primero aunque su libro esté después', () {
      final m = _Mundo()
        ..agregarDeuda(libroAna, 'A', 100)
        ..agregarDeuda(libroAlex, 'B', 200);
      final t = totalesDeDeudas(m.datos([libroAna, libroAlex]), [
        libroAna,
        libroAlex,
      ], primeroPersonaId: 'alex');
      expect(t.grupos.map((g) => g.clave), ['alex', 'ana']);
    });

    test('un libro sin deudas aparece con cero', () {
      final t = totalesDeDeudas(_Mundo().datos([libroAna]), [libroAna]);
      expect(t.total, 0);
      expect(t.grupos, hasLength(1));
      expect(t.grupos.single.total, 0);
      expect(t.deudasConSaldo, 0);
    });

    test('sin libros no hay nada', () {
      final m = _Mundo()..agregarDeuda(libroAna, 'A', 100);
      final t = totalesDeDeudas(m.datos([libroAna]), const []);
      expect(t.total, 0);
      expect(t.grupos, isEmpty);
    });
  });

  group('Qué cuenta y qué no (T2, T3)', () {
    test('sin saldo conocido no se suma; inactiva y negativa no cuentan', () {
      final m = _Mundo()
        ..agregarDeuda(libroAna, 'Con saldo', 500000)
        ..agregarDeuda(libroAna, 'Sin cuenta', null)
        ..agregarDeuda(libroAna, 'Inactiva', 900000, activa: false)
        ..agregarDeuda(libroAna, 'Pagó de más', -20000)
        ..agregarDeuda(libroAna, 'Liquidada', 0);
      final t = totalesDeDeudas(m.datos([libroAna]), [libroAna]);
      expect(t.total, 500000);
      expect(t.deudasConSaldo, 1);
      expect(t.sinSaldoConocido, 1);
    });

    test('sin doble conteo: la tarjeta y su MSI suman cada uno una vez', () {
      final m = _Mundo()
        ..agregarDeuda(libroAna, 'Tarjeta', 400000)
        ..agregarDeuda(
          libroAna,
          'MSI refri',
          600000,
          clase: ClaseDeuda.msi,
          tipo: TipoCuenta.prestamo,
        );
      final t = totalesDeDeudas(m.datos([libroAna]), [libroAna]);
      expect(t.total, 1000000);
      expect(t.deudasConSaldo, 2);
    });

    test('un libro repetido en la lista no se suma dos veces', () {
      final m = _Mundo()..agregarDeuda(libroAna, 'A', 700);
      final t = totalesDeDeudas(m.datos([libroAna]), [libroAna, libroAna]);
      expect(t.total, 700);
    });
  });

  group('Solo lo que la persona puede leer', () {
    final m = _Mundo()
      ..agregarDeuda(libroAna, 'Tarjeta de Ana', 111100)
      ..agregarDeuda(libroAlex, 'Tarjeta de Alex', 222200)
      ..agregarDeuda(libroCasa, 'Tarjeta casa', 333300)
      ..agregarDeuda(libroPapa, 'Deuda de Papá', 444400);
    final datos = m.datos([libroAna, libroAlex, libroCasa, libroPapa]);

    test('Ana no suma lo de Alex ni lo de Papá si no están en su lista', () {
      final t = totalesDeDeudas(datos, [libroAna, libroCasa]);
      expect(t.total, 111100 + 333300);
      expect(t.grupos.map((g) => g.clave), ['ana', 'libro-casa']);
    });

    test('Alex ve lo suyo y lo compartido', () {
      final t = totalesDeDeudas(datos, [libroAlex, libroCasa]);
      expect(t.total, 222200 + 333300);
    });

    test('el libro representado va en su propia fila, al final', () {
      final t = totalesDeDeudas(datos, [
        libroPapa,
        libroCasa,
        libroAna,
      ], primeroPersonaId: 'ana');
      expect(t.grupos.map((g) => g.tipo), [
        TipoGrupoDeuda.persona,
        TipoGrupoDeuda.libroCompartido,
        TipoGrupoDeuda.libroRepresentado,
      ]);
      expect(t.total, 111100 + 333300 + 444400);
    });

    test('una deuda de un libro que no se pasó nunca entra al total', () {
      final t = totalesDeDeudas(datos, const []);
      expect(t.total, 0);
    });
  });
}
