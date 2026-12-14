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
/// - **Precio unitario tal como se escribió** cuando el renglón no lleva
///   unidad. Con **tienda y unidad opcionales** (decisión del dueño,
///   11/dic/2026; especificación, sección 19) cada producto se parte en
///   [GrupoDePrecios] comparables: «por kilo» (`kg` y `g`, 1 kg = 1000 g), «por
///   litro» (`l` y `ml`), una misma unidad (`pieza`, `paquete`, `caja`,
///   `botella`, `lata`, `docena`, `manojo`, `bolsa`, `rollo`: **no se convierten entre sí**) y «sin unidad»
///   (como se escribió). Dentro de cada grupo se compara entre tiendas: precio
///   comparable mínimo, máximo y promedio por tienda y la tienda más barata, solo
///   con datos reales (sin tienda no hay comparación; una sola tienda no es
///   «la más barata»).
/// - **Sin precio no hay historial:** un renglón sin precio nunca se inventa.
/// - Dinero en centavos; promedio con la regla R1 (medios lejos de cero).
/// - Nada de aquí llega a la voz ni a la IA en la nube (D3, D6).
library;

import 'dinero.dart';
import 'presupuesto_simple.dart';
import 'unidad_tienda.dart';

/// Una compra con precio de un producto.
class CompraDeProducto {
  const CompraDeProducto({
    required this.itemId,
    required this.fecha,
    required this.precioUnitarioCentavos,
    required this.cantidadMilesimas,
    required this.compradoPorId,
    this.comercio,
    this.unidad,
  });

  final String itemId;

  /// Cuándo se marcó comprado.
  final DateTime fecha;
  final int precioUnitarioCentavos;
  final int cantidadMilesimas;
  final String compradoPorId;

  /// Tienda donde se compró (si se anotó).
  final String? comercio;

  /// Unidad del precio y de la cantidad (si se anotó).
  final UnidadCompra? unidad;

  /// Precio **comparable** dentro de su grupo: por kilo si es `kg` o `g`, por
  /// litro si es `l` o `ml` (1 kg = 1000 g; exacto en centavos) y el precio tal
  /// cual en cualquier otro caso.
  int get precioComparableCentavos {
    final u = unidad;
    if (u == null || !u.seConvierte) return precioUnitarioCentavos;
    return precioUnitarioCentavos * 1000 ~/ u.factorABase;
  }
}

/// Con qué se comparan las compras de un [GrupoDePrecios].
enum BaseDeComparacion {
  /// `kg` y `g`, en precio por kilo.
  porKilo,

  /// `l` y `ml`, en precio por litro.
  porLitro,

  /// Una unidad que no se convierte (pieza, paquete, caja, botella, lata,
  /// docena, manojo, bolsa, rollo): solo se compara con ella misma.
  mismaUnidad,

  /// Compras sin unidad: el precio tal como se escribió.
  sinUnidad,
}

/// Lo que se pagó por un producto en una tienda (precios comparables).
class PrecioEnTienda {
  const PrecioEnTienda._({
    required this.clave,
    required this.nombre,
    required this.compras,
  });

  /// `claveDeTienda`: sin mayúsculas, acentos ni espacios de sobra.
  final String clave;

  /// Cómo se escribió la tienda en su compra más reciente.
  final String nombre;

  /// La más reciente primero; nunca vacía.
  final List<CompraDeProducto> compras;

  int get ultimoCentavos => compras.first.precioComparableCentavos;

  /// Fecha de la compra más reciente en esta tienda.
  DateTime get ultimaFecha => compras.first.fecha;
  int get minimoCentavos => compras
      .map((c) => c.precioComparableCentavos)
      .reduce((a, b) => a < b ? a : b);
  int get maximoCentavos => compras
      .map((c) => c.precioComparableCentavos)
      .reduce((a, b) => a > b ? a : b);

  /// Promedio simple de los precios comparables, al centavo (R1).
  int get promedioCentavos {
    var suma = 0;
    for (final c in compras) {
      suma += c.precioComparableCentavos;
    }
    return dividirRedondeando(suma, compras.length);
  }
}

/// Las compras de un producto que se pueden comparar entre sí.
class GrupoDePrecios {
  const GrupoDePrecios._({
    required this.base,
    required this.unidad,
    required this.compras,
  });

  final BaseDeComparacion base;

  /// Solo con [BaseDeComparacion.mismaUnidad]: cuál.
  final UnidadCompra? unidad;

  /// La más reciente primero; nunca vacía.
  final List<CompraDeProducto> compras;

  CompraDeProducto get ultima => compras.first;
  int get ultimoCentavos => ultima.precioComparableCentavos;

  /// Último precio comparable − el de la compra anterior (positivo: subió).
  /// `null` con una sola compra.
  int? get cambioCentavos => compras.length > 1
      ? ultimoCentavos - compras[1].precioComparableCentavos
      : null;

  int get minimoCentavos => compras
      .map((c) => c.precioComparableCentavos)
      .reduce((a, b) => a < b ? a : b);
  int get maximoCentavos => compras
      .map((c) => c.precioComparableCentavos)
      .reduce((a, b) => a > b ? a : b);

  /// Promedio simple de los precios comparables, al centavo (R1).
  int get promedioCentavos {
    var suma = 0;
    for (final c in compras) {
      suma += c.precioComparableCentavos;
    }
    return dividirRedondeando(suma, compras.length);
  }

  /// Compras de este grupo que traen tienda.
  int get conTienda => compras.where((c) => c.comercio != null).length;

  /// Compras de este grupo sin tienda: no entran a la comparación.
  int get sinTienda => compras.length - conTienda;

  /// Una fila por tienda con compras comparables en este grupo, de menor a
  /// mayor **último precio comparable** (lo que costó la compra más reciente en
  /// esa tienda). Empate: menor promedio, luego por nombre. Cada fila trae su
  /// último precio y fecha, mínimo y máximo vistos. Nunca hay una tienda sin
  /// compras.
  List<PrecioEnTienda> get tiendas {
    final porClave = <String, List<CompraDeProducto>>{};
    for (final c in compras) {
      final t = c.comercio;
      if (t == null) continue;
      porClave.putIfAbsent(claveDeTienda(t), () => []).add(c);
    }
    final r = [
      for (final e in porClave.entries)
        PrecioEnTienda._(
          clave: e.key,
          nombre: e.value.first.comercio!,
          compras: e.value,
        ),
    ];
    r.sort((a, b) {
      var c = a.ultimoCentavos.compareTo(b.ultimoCentavos);
      if (c == 0) c = a.promedioCentavos.compareTo(b.promedioCentavos);
      return c != 0 ? c : a.clave.compareTo(b.clave);
    });
    return r;
  }

  /// La tienda más barata: la de menor **último precio comparable** (decisión
  /// del dueño, 11/dic/2026; no el promedio). `null` si hay menos de dos
  /// tiendas con datos o si la de menor precio empata con otra: no hay una
  /// única más barata que inventar.
  PrecioEnTienda? get tiendaMasBarata {
    final t = tiendas;
    if (t.length < 2) return null;
    return t[0].ultimoCentavos == t[1].ultimoCentavos ? null : t.first;
  }

  /// Cuánto más cara es, por último precio comparable, la tienda más cara que
  /// la más barata. `null` si no hay [tiendaMasBarata].
  int? get diferenciaEntreTiendasCentavos {
    final t = tiendas;
    return tiendaMasBarata == null
        ? null
        : t.last.ultimoCentavos - t.first.ultimoCentavos;
  }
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
  int? get cambioCentavos => anterior == null
      ? null
      : ultimoCentavos - anterior!.precioUnitarioCentavos;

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

  /// `true` si alguna compra trae tienda o unidad: la pantalla compara por
  /// grupo. Si no, se ve como antes (precio tal como se escribió).
  bool get tieneTiendaOUnidad =>
      compras.any((c) => c.comercio != null || c.unidad != null);

  /// Las compras partidas en grupos que sí se pueden comparar (ver
  /// [BaseDeComparacion]); el grupo con la compra más reciente primero y, dentro
  /// de cada uno, la más reciente primero. Las estadísticas de arriba
  /// ([minimoCentavos], [promedioCentavos]…) **no** distinguen unidades: úsalas
  /// solo si [tieneTiendaOUnidad] es `false`.
  List<GrupoDePrecios> get grupos {
    final porLlave = <String, List<CompraDeProducto>>{};
    final orden = <String>[];
    for (final c in compras) {
      final u = c.unidad;
      final llave = u == null
          ? 'sin'
          : switch (u.familia) {
              FamiliaUnidad.masa => 'kilo',
              FamiliaUnidad.volumen => 'litro',
              FamiliaUnidad.otra => 'u:${u.codigo}',
            };
      if (!porLlave.containsKey(llave)) orden.add(llave);
      porLlave.putIfAbsent(llave, () => []).add(c);
    }
    return [
      for (final llave in orden)
        GrupoDePrecios._(
          base: switch (llave) {
            'sin' => BaseDeComparacion.sinUnidad,
            'kilo' => BaseDeComparacion.porKilo,
            'litro' => BaseDeComparacion.porLitro,
            _ => BaseDeComparacion.mismaUnidad,
          },
          unidad: llave.startsWith('u:') ? porLlave[llave]!.first.unidad : null,
          compras: porLlave[llave]!,
        ),
    ];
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
              comercio: i.comercio,
              unidad: i.unidad,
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
