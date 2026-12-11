// Historial de precios por producto de la lista simple (sección 18). Datos
// inventados.
import 'package:alimentacion_dominio/alimentacion_dominio.dart';
import 'package:test/test.dart';

const _ana = 'persona-ana';
const _luis = 'persona-luis';

ItemLista _item(
  String id,
  String nombre, {
  int? precio,
  bool comprado = true,
  DateTime? cuando,
  String por = _ana,
  int milesimas = 1000,
}) => ItemLista(
  id: id,
  nombre: nombre,
  cantidadMilesimas: milesimas,
  precioUnitarioCentavos: precio,
  agregadoPorId: _ana,
  agregadoEn: DateTime(2026, 12, 1, 9),
  semana: DateTime.utc(2026, 11, 30),
  comprado: comprado,
  compradoEn: comprado ? (cuando ?? DateTime(2026, 12, 2, 10)) : null,
  compradoPorId: comprado ? por : null,
);

void main() {
  test('agrupa por nombre normalizado, sin importar mayúsculas ni acentos', () {
    final h = historialPorProducto([
      _item('1', 'Jitomate', precio: 3200, cuando: DateTime(2026, 12, 2)),
      _item('2', 'JITOMATE ', precio: 3500, cuando: DateTime(2026, 12, 9)),
      _item('3', 'Limón', precio: 2000, cuando: DateTime(2026, 12, 5)),
      _item('4', 'limon', precio: 2200, cuando: DateTime(2026, 12, 6)),
    ]);
    expect(h.map((e) => e.clave).toSet(), {'jitomate', 'limon'});
    final jito = h.firstWhere((e) => e.clave == 'jitomate');
    expect(jito.compras.map((c) => c.precioUnitarioCentavos), [3500, 3200]);
    expect(jito.nombre, 'JITOMATE');
  });

  test('ignora pendientes y renglones sin precio: nunca se inventa uno', () {
    final h = historialPorProducto([
      _item('1', 'Pan', precio: null),
      _item('2', 'Leche', precio: 2850, comprado: false),
      _item('3', 'Arroz', precio: 6350),
    ]);
    expect(h.map((e) => e.clave), ['arroz']);
  });

  test('último, anterior, cambio, mínimo, máximo y promedio (R1)', () {
    final h = historialPorProducto([
      _item('1', 'Leche', precio: 2800, cuando: DateTime(2026, 11, 20)),
      _item('2', 'Leche', precio: 3001, cuando: DateTime(2026, 12, 1)),
      _item('3', 'Leche', precio: 2850, cuando: DateTime(2026, 12, 8)),
    ]).single;
    expect(h.ultimoCentavos, 2850);
    expect(h.anterior!.precioUnitarioCentavos, 3001);
    expect(h.cambioCentavos, -151);
    expect(h.minimoCentavos, 2800);
    expect(h.maximoCentavos, 3001);
    // (2800 + 3001 + 2850) / 3 = 2883.67 -> 2884
    expect(h.promedioCentavos, 2884);
  });

  test('una sola compra: sin cambio ni anterior', () {
    final h = historialPorProducto([_item('1', 'Arroz', precio: 6350)]).single;
    expect(h.cambioCentavos, isNull);
    expect(h.anterior, isNull);
    expect(h.promedioCentavos, 6350);
  });

  test(
    'la fecha y quién compró se conservan; el mismo día se ordena por id',
    () {
      final h = historialPorProducto([
        _item('a', 'Tortillas', precio: 2400, por: _luis),
        _item('b', 'Tortillas', precio: 2500),
      ]).single;
      expect(h.compras.map((c) => c.itemId), ['b', 'a']);
      expect(h.compras.last.compradoPorId, _luis);
      expect(h.ultima.fecha, DateTime(2026, 12, 2, 10));
    },
  );

  test('los productos salen con la compra más reciente primero', () {
    final h = historialPorProducto([
      _item('1', 'Arroz', precio: 6350, cuando: DateTime(2026, 12, 1)),
      _item('2', 'Pollo', precio: 8990, cuando: DateTime(2026, 12, 8)),
    ]);
    expect(h.map((e) => e.clave), ['pollo', 'arroz']);
  });

  test('regresar una compra a pendiente la saca del historial', () {
    final i = _item('1', 'Leche', precio: 2850);
    expect(historialPorProducto([i]), hasLength(1));
    expect(historialPorProducto([i.regresarAPendiente()]), isEmpty);
  });
}
