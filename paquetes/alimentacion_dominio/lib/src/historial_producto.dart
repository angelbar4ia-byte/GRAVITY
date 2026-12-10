/// Historial de precios **por producto** de la lista simple (orden del dueño,
/// 11/dic/2026): cada producto comprado con precio queda comparable por nombre
/// normalizado, con fecha y precio unitario.
/// Especificación: `docs/specs/fase-8-alimentacion-presupuesto-simple.md`,
/// sección 18.
///
/// - **Se calcula, no se guarda aparte:** sale de los renglones comprados con
///   precio que ya están en la lista (`ali_lista_simple`). Regresar una compra
///   a pendiente, o corregir su precio, cambia el historial solo: no hay una
///   segunda copia que se desfase.
/// - **Precio unitario tal como se escribió.** La lista no lleva unidad de
///   medida: «1 kg» y «2 piezas» del mismo nombre se comparan por el precio
///   unitario capturado; la persona decide si son comparables.
/// - **Sin precio no hay historial:** un renglón sin precio nunca se inventa.
/// - Dinero en centavos; promedio con la regla R1 (medios lejos de cero).
/// - Nada de aquí llega a la voz ni a la IA en la nube (D3, D6).
library;

import 'dinero.dart';
import 'presupuesto_simple.dart';

/// Una compra con precio de un producto.
class CompraDeProducto {
  const CompraDeProducto({
    required this.itemId,
    required this.fecha,
    required this.precioUnitarioCentavos,
    required this.cantidadMilesimas,
    required this.compradoPorId,
  });

  final String itemId;

  /// Cuándo se marcó comprado.
  final DateTime fecha;
  final int precioUnitarioCentavos;
  final int cantidadMilesimas;
  final String compradoPorId;
}

/// Todas las compras con precio de un producto, la más reciente primero.
class HistorialProducto {
  const HistorialProducto._({
    required this.clave,
    required this.nombre,
    required this.compras,
  });

  /// Nombre sin mayúsculas, acentos ni espacios de sobra (`claveDeNombre`).
  final String clave;

  /// Cómo se escribió en la compra más reciente.
  final String nombre;

  /// La más reciente primero; nunca vacía.
  final List<CompraDeProducto> compras;

  CompraDeProducto get ultima => compras.first;
  int get ultimoCentavos => ultima.precioUnitarioCentavos;

  /// La compra anterior a la última, o `null` si solo hay una.
  CompraDeProducto? get anterior => compras.length > 1 ? compras[1] : null;

  /// Último precio − precio anterior (positivo: subió). `null` con una sola
  /// compra.
  int? get cambioCentavos =>
      anterior == null ? null : ultimoCentavos - anterior!.precioUnitarioCentavos;

  int get minimoCentavos => compras
      .map((c) => c.precioUnitarioCentavos)
      .reduce((a, b) => a < b ? a : b);
  int get maximoCentavos => compras
      .map((c) => c.precioUnitarioCentavos)
      .reduce((a, b) => a > b ? a : b);

  /// Promedio simple de los precios unitarios, al centavo (R1).
  int get promedioCentavos {
    var suma = 0;
    for (final c in compras) {
      suma += c.precioUnitarioCentavos;
    }
    return dividirRedondeando(suma, compras.length);
  }
}

/// Agrupa por producto las compras con precio de [items]. Los productos salen
/// con la compra más reciente primero; dentro de uno, igual. Ignora pendientes
/// y renglones sin precio.
List<HistorialProducto> historialPorProducto(Iterable<ItemLista> items) {
  final porClave = <String, List<(ItemLista, DateTime)>>{};
  for (final i in items) {
    final precio = i.precioUnitarioCentavos;
    final cuando = i.compradoEn;
    if (!i.comprado || precio == null || cuando == null) continue;
    porClave.putIfAbsent(claveDeNombre(i.nombre), () => []).add((i, cuando));
  }
  int masReciente((ItemLista, DateTime) a, (ItemLista, DateTime) b) {
    final c = b.$2.compareTo(a.$2);
    return c != 0 ? c : b.$1.id.compareTo(a.$1.id);
  }

  final r = <HistorialProducto>[];
  for (final e in porClave.entries) {
    final ordenadas = [...e.value]..sort(masReciente);
    r.add(
      HistorialProducto._(
        clave: e.key,
        nombre: ordenadas.first.$1.nombre,
        compras: [
          for (final (i, cuando) in ordenadas)
            CompraDeProducto(
              itemId: i.id,
              fecha: cuando,
              precioUnitarioCentavos: i.precioUnitarioCentavos!,
              cantidadMilesimas: i.cantidadMilesimas,
              compradoPorId: i.compradoPorId!,
            ),
        ],
      ),
    );
  }
  r.sort((a, b) {
    final c = b.ultima.fecha.compareTo(a.ultima.fecha);
    return c != 0 ? c : a.clave.compareTo(b.clave);
  });
  return r;
}
