// Vínculos de estado de cuenta de una compra a meses (MSI): `msi_id`, `como =
// difiere` y baja lógica de la ficha (migraciones 20261165 y 20261167). Datos
// inventados.
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

void main() {
  final en = DateTime.utc(2026, 12, 16);

  VinculoEstadoCuenta msi({
    ComoVinculo como = ComoVinculo.difiere,
    ResultadoVinculo resultado = ResultadoVinculo.conciliado,
  }) => VinculoEstadoCuenta.deMsi(
    id: 'v1',
    libroId: 'l',
    deudaId: 'tarjeta',
    fechaCorte: Fecha(2026, 12, 15),
    msiId: 'msi-1',
    resultado: resultado,
    como: como,
    registradoPor: 'p',
    registradoEn: en,
  );

  test('un vínculo de MSI expone su msi_id y se marca como de MSI', () {
    final v = msi();
    expect(v.esDeMsi, isTrue);
    expect(v.msiId, 'msi-1');
    expect(v.movimientoId, 'msi-1');
  });

  test('un vínculo de movimiento no tiene msi_id', () {
    final v = VinculoEstadoCuenta(
      id: 'v2',
      libroId: 'l',
      deudaId: 'tarjeta',
      fechaCorte: Fecha(2026, 12, 15),
      movimientoId: 'mov-1',
      resultado: ResultadoVinculo.enEspera,
      como: ComoVinculo.marcadoPorPersona,
      registradoPor: 'p',
      registradoEn: en,
    );
    expect(v.esDeMsi, isFalse);
    expect(v.msiId, isNull);
  });

  test('«difiere» solo vale con el resultado conciliado', () {
    expect(() => msi(), returnsNormally);
    expect(
      () => msi(resultado: ResultadoVinculo.fuera),
      throwsA(isA<AssertionError>()),
    );
  });

  test('«difiere» no vale en un vínculo de movimiento', () {
    expect(
      () => VinculoEstadoCuenta(
        id: 'v3',
        libroId: 'l',
        deudaId: 'tarjeta',
        fechaCorte: Fecha(2026, 12, 15),
        movimientoId: 'mov-1',
        resultado: ResultadoVinculo.conciliado,
        como: ComoVinculo.difiere,
        registradoPor: 'p',
        registradoEn: en,
      ),
      throwsA(isA<AssertionError>()),
    );
  });

  test('Msi.copiar(activo) da de baja la ficha sin tocar lo demás', () {
    final m = Msi(
      id: 'msi-1',
      libroId: 'l',
      deudaId: 'd',
      tarjetaDeudaId: 'tarjeta',
      cuentaPasivoId: 'c',
      comercio: 'Tienda de ejemplo',
      fechaCompra: Fecha(2026, 12, 1),
      montoTotal: 600000,
      mensualidades: 12,
    );
    final baja = m.copiar(activo: false);
    expect(baja.activo, isFalse);
    expect(baja.id, m.id);
    expect(baja.montoTotal, 600000);
    expect(baja.mensualidades, 12);
    expect(m.activo, isTrue);
  });
}
