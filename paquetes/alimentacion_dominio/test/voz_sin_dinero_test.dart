import 'package:alimentacion_dominio/alimentacion_dominio.dart';
import 'package:test/test.dart';

import 'ejemplo.dart';

void main() {
  test(
    'solo pendientes, en orden de alta, con nombre y cantidad (criterio 16)',
    () {
      final items = listaEjemplo();
      items[0] = items[0].marcarComprado(
        porId: ana,
        en: DateTime(2026, 12, 9, 17),
      );
      final r = pendientesSinDinero(items);
      expect(r.map((x) => x.lectura), [
        'Jitomate, 0.75',
        'Pollo, 1.25',
        'Tortillas, 1',
        'Arroz, 2',
        'Pan, 1',
      ]);
    },
  );

  test('la lectura no contiene precios, totales ni restante', () {
    final items = listaEjemplo();
    final texto = pendientesSinDinero(items).map((x) => x.lectura).join('. ');
    for (final i in items) {
      final t = i.totalCentavos;
      if (t != null) expect(texto, isNot(contains('$t')));
      final p = i.precioUnitarioCentavos;
      if (p != null) expect(texto, isNot(contains('$p')));
    }
    expect(texto, isNot(contains('\$')));
    expect(texto, isNot(contains('28088')));
    expect(texto, isNot(contains('121912')));
    expect(texto, isNot(contains('150000')));
  });

  test('el tipo no tiene campos de dinero', () {
    // La proyección solo expone nombre, cantidad y lectura: si alguien le
    // agrega precio, esta prueba (y la revisión) lo notan.
    const r = RenglonSinDinero(nombre: 'Leche', cantidad: '2');
    expect(r.nombre, 'Leche');
    expect(r.cantidad, '2');
    expect(r.lectura, 'Leche, 2');
  });

  test('lista vacía da lista vacía', () {
    expect(pendientesSinDinero(const []), isEmpty);
  });
}
