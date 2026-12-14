/// Presupuesto de comida simple (decisión del dueño, 10/dic/2026): un monto
/// semanal del hogar y una lista de compras con precios que **resta** del
/// monto. Especificación: `docs/specs/fase-8-alimentacion-presupuesto-simple.md`.
///
/// Reglas que este archivo cumple:
/// - Dinero en centavos (`int`); cantidades en milésimas (`int`).
/// - Semana de lunes a domingo.
/// - Los precios los escribe el usuario: un renglón sin precio **no suma**
///   (nunca se inventa uno); el resumen solo avisa cuántos faltan.
/// - Todo es gasto **del hogar**: quién agregó un producto es solo atribución;
///   no hay saldos entre personas.
/// - Sin red, sin IA y sin Flutter. Nada de Papá: la lista es del hogar.
library;

import 'dinero.dart';
import 'semana.dart';
import 'unidad_tienda.dart';

/// Umbral por omisión de «ya casi»: 10 % del monto, en puntos base
/// (10,000 puntos base = 100 %). Editable (decisión del dueño, 11/dic/2026):
/// cada monto semanal lleva el suyo y se hereda con él.
const int umbralCercaPorOmision = 1000;

/// Umbral máximo de «ya casi»: 50 % del monto (5,000 puntos base). El mismo
/// tope que el servidor (`ali_presupuesto_semanal.umbral_cerca_pb`).
const int maxUmbralCercaPuntosBase = 5000;

/// Monto máximo semanal que acepta el dominio: $1,000,000.00.
const int maxMontoSemanalCentavos = 100000000;

/// Largo máximo del nombre de un producto.
const int maxNombreProducto = 80;

/// Error de una regla del presupuesto simple. El [mensaje] va en español y se
/// puede mostrar tal cual.
class ErrorPresupuestoSimple implements Exception {
  const ErrorPresupuestoSimple(this.mensaje);
  final String mensaje;

  @override
  String toString() => 'ErrorPresupuestoSimple: $mensaje';
}

/// Nombre sin espacios de sobra: recorta y junta los espacios repetidos.
String limpiarNombre(String nombre) =>
    recortarEspacios(nombre.replaceAll(RegExp(r'[ \t\n\r\f\v]+'), ' '));

/// Monto semanal de comida: desde la semana [semana] (lunes) vale [centavos],
/// hasta que se fije otro.
///
/// [personaId] `null` es el monto **del hogar**; con una persona (dueño o
/// pareja) es **su** monto, que solo resta lo que ella agregó (decisión del
/// dueño, 11/dic/2026). [umbralCercaPuntosBase] es el umbral de «ya casi» de
/// este monto (puntos base del monto; 1000 = 10 %): se hereda con él.
class MontoSemanal {
  factory MontoSemanal({
    required DateTime semana,
    required int centavos,
    String? personaId,
    int umbralCercaPuntosBase = umbralCercaPorOmision,
  }) {
    if (!esLunes(semana)) {
      throw const ErrorPresupuestoSimple('La semana empieza en lunes.');
    }
    if (centavos <= 0 || centavos > maxMontoSemanalCentavos) {
      throw const ErrorPresupuestoSimple(
        'El monto semanal va en centavos, mayor que cero y de hasta '
        '\$1,000,000.00.',
      );
    }
    validarUmbralCerca(umbralCercaPuntosBase);
    if (personaId != null && personaId.trim().isEmpty) {
      throw const ErrorPresupuestoSimple('Falta de quién es el monto.');
    }
    return MontoSemanal._(
      soloDia(semana),
      centavos,
      personaId,
      umbralCercaPuntosBase,
    );
  }

  const MontoSemanal._(
    this.semana,
    this.centavos,
    this.personaId,
    this.umbralCercaPuntosBase,
  );

  /// Lunes desde el que vale.
  final DateTime semana;
  final int centavos;

  /// `null`: monto del hogar. Si no, la persona cuyo monto es.
  final String? personaId;

  /// Umbral de «ya casi» en puntos base del monto (1000 = 10 %).
  final int umbralCercaPuntosBase;
}

/// Valida un umbral de «ya casi»: de 0 a 5,000 puntos base (0 % a 50 %).
void validarUmbralCerca(int puntosBase) {
  if (puntosBase < 0 || puntosBase > maxUmbralCercaPuntosBase) {
    throw const ErrorPresupuestoSimple(
      'El umbral de «Ya casi» va de 0 % a 50 % del monto.',
    );
  }
}

/// El monto que vale en la semana de [semana]: el último fijado en esa semana
/// o antes (el monto se **hereda**), del ámbito [personaId] (`null` = hogar).
/// `null` si todavía no se fijó ninguno. Si una semana trae dos montos, gana el
/// que va después en la lista.
MontoSemanal? montoSemanalVigente(
  Iterable<MontoSemanal> montos,
  DateTime semana, {
  String? personaId,
}) {
  final lunes = lunesDe(semana);
  MontoSemanal? mejor;
  for (final m in montos) {
    if (m.personaId != personaId) continue;
    if (m.semana.isAfter(lunes)) continue;
    if (mejor == null || !m.semana.isBefore(mejor.semana)) mejor = m;
  }
  return mejor;
}

/// Monto que vale en la semana de [semana] (ver [montoSemanalVigente]). `null`
/// si todavía no se fijó ninguno.
int? montoVigente(
  Iterable<MontoSemanal> montos,
  DateTime semana, {
  String? personaId,
}) => montoSemanalVigente(montos, semana, personaId: personaId)?.centavos;

/// Umbral de «ya casi» que vale en [semana]: el del monto vigente (se hereda
/// con él) o, sin monto, el de por omisión (10 %).
int umbralVigente(
  Iterable<MontoSemanal> montos,
  DateTime semana, {
  String? personaId,
}) =>
    montoSemanalVigente(
      montos,
      semana,
      personaId: personaId,
    )?.umbralCercaPuntosBase ??
    umbralCercaPorOmision;

/// Un producto de la lista de compras del hogar.
///
/// Inmutable: cada cambio devuelve otro renglón. Todas las reglas de campos
/// se validan al construirlo (también al leerlo del servidor).
class ItemLista {
  /// Construye y valida un renglón. [semana] es el lunes en que cuenta al
  /// agregarse; por omisión, el de [agregadoEn]. Los tres campos de compra
  /// ([compradoEn], [compradoPorId] y [comprado]) van todos o ninguno.
  factory ItemLista({
    required String id,
    required String nombre,
    required int cantidadMilesimas,
    required String agregadoPorId,
    required DateTime agregadoEn,
    int? precioUnitarioCentavos,
    DateTime? semana,
    bool comprado = false,
    DateTime? compradoEn,
    String? compradoPorId,
    String? movimientoId,
    String? comercio,
    UnidadCompra? unidad,
  }) {
    if (id.trim().isEmpty) {
      throw const ErrorPresupuestoSimple('El producto necesita un id.');
    }
    if (agregadoPorId.trim().isEmpty) {
      throw const ErrorPresupuestoSimple('Falta quién agregó el producto.');
    }
    if (tieneControl(nombre)) {
      throw const ErrorPresupuestoSimple(
        'El nombre del producto no lleva caracteres de control.',
      );
    }
    final limpio = limpiarNombre(nombre);
    if (limpio.isEmpty || !tieneCaracterVisible(limpio)) {
      throw const ErrorPresupuestoSimple('Escribe el nombre del producto.');
    }
    if (limpio.length > maxNombreProducto) {
      throw const ErrorPresupuestoSimple(
        'El nombre del producto es de hasta $maxNombreProducto caracteres.',
      );
    }
    if (cantidadMilesimas < 1 || cantidadMilesimas > maxCantidadMilesimas) {
      throw const ErrorPresupuestoSimple(
        'La cantidad es mayor que cero y de hasta 9,999.999.',
      );
    }
    if (precioUnitarioCentavos != null &&
        (precioUnitarioCentavos < 1 ||
            precioUnitarioCentavos > maxPrecioUnitarioCentavos)) {
      throw const ErrorPresupuestoSimple(
        'El precio va en centavos, mayor que cero y de hasta \$100,000.00. '
        'Sin precio, déjalo vacío.',
      );
    }
    final lunes = semana ?? lunesDe(agregadoEn);
    if (!esLunes(lunes)) {
      throw const ErrorPresupuestoSimple('La semana empieza en lunes.');
    }
    final fueComprado = comprado;
    if (fueComprado != (compradoEn != null && compradoPorId != null) ||
        (!fueComprado && (compradoEn != null || compradoPorId != null))) {
      throw const ErrorPresupuestoSimple(
        'Una compra lleva quién la hizo y cuándo; un pendiente, ninguno.',
      );
    }
    if (movimientoId != null && !fueComprado) {
      throw const ErrorPresupuestoSimple(
        'Solo una compra marcada puede tener movimiento.',
      );
    }
    return ItemLista._(
      id: id,
      nombre: limpio,
      cantidadMilesimas: cantidadMilesimas,
      precioUnitarioCentavos: precioUnitarioCentavos,
      semana: soloDia(lunes),
      agregadoPorId: agregadoPorId,
      agregadoEn: agregadoEn,
      comprado: fueComprado,
      compradoEn: compradoEn,
      compradoPorId: compradoPorId,
      movimientoId: movimientoId,
      comercio: validarComercio(comercio),
      unidad: unidad,
    );
  }

  const ItemLista._({
    required this.id,
    required this.nombre,
    required this.cantidadMilesimas,
    required this.precioUnitarioCentavos,
    required this.semana,
    required this.agregadoPorId,
    required this.agregadoEn,
    required this.comprado,
    required this.compradoEn,
    required this.compradoPorId,
    required this.movimientoId,
    this.comercio,
    this.unidad,
  });

  final String id;
  final String nombre;
  final int cantidadMilesimas;

  /// `null`: todavía sin precio (no suma).
  final int? precioUnitarioCentavos;

  /// Lunes de la semana en que se agregó (o de la futura elegida).
  final DateTime semana;

  /// Quién lo agregó: solo atribución, no da propiedad del gasto.
  final String agregadoPorId;
  final DateTime agregadoEn;
  final bool comprado;
  final DateTime? compradoEn;
  final String? compradoPorId;

  /// Movimiento de Finanzas que lo registró. Hoy siempre `null`: la conexión
  /// con Finanzas es una decisión pendiente del dueño (especificación, sección 4).
  final String? movimientoId;

  /// Tienda donde se compró o se piensa comprar (opcional; 1 a 60 caracteres,
  /// ya limpia). Solo sirve para comparar precios: nunca va a Finanzas, a la
  /// voz ni a la IA.
  final String? comercio;

  /// Unidad del precio y de la cantidad (opcional): para comparar «por kilo» o
  /// «por litro».
  final UnidadCompra? unidad;

  /// `true` si ya tiene precio.
  bool get tienePrecio => precioUnitarioCentavos != null;

  /// Total del renglón en centavos (R1), o `null` si no tiene precio.
  int? get totalCentavos => precioUnitarioCentavos == null
      ? null
      : totalDeRenglon(precioUnitarioCentavos!, cantidadMilesimas);

  /// Cambia el nombre, la cantidad o el precio de un pendiente. [quitarPrecio]
  /// lo deja sin precio. Un renglón comprado no se edita (se regresa antes).
  ItemLista editar({
    String? nombre,
    int? cantidadMilesimas,
    int? precioUnitarioCentavos,
    bool quitarPrecio = false,
    String? comercio,
    UnidadCompra? unidad,
    bool quitarComercio = false,
    bool quitarUnidad = false,
  }) {
    if (comprado) {
      throw const ErrorPresupuestoSimple(
        'Un producto comprado no se edita: regrésalo a pendiente primero.',
      );
    }
    _exigirUnaCosa(comercio, unidad, quitarComercio, quitarUnidad);
    return _copiar(
      nombre: nombre,
      cantidadMilesimas: cantidadMilesimas,
      precio: quitarPrecio
          ? null
          : (precioUnitarioCentavos ?? this.precioUnitarioCentavos),
      comercio: quitarComercio ? null : (comercio ?? this.comercio),
      unidad: quitarUnidad ? null : (unidad ?? this.unidad),
    );
  }

  static void _exigirUnaCosa(
    String? comercio,
    UnidadCompra? unidad,
    bool quitarComercio,
    bool quitarUnidad,
  ) {
    if ((quitarComercio && comercio != null) ||
        (quitarUnidad && unidad != null)) {
      throw const ErrorPresupuestoSimple(
        'Indica la tienda o la unidad, o quítalas; no las dos cosas.',
      );
    }
  }

  /// Marca el producto como comprado por [porId] en [en]. Con [precioUnitarioCentavos]
  /// o [cantidadMilesimas] se corrigen a lo que dice el ticket; con [comercio]
  /// y [unidad] se anotan la tienda y la unidad reales (`null` conserva lo que
  /// había; [quitarComercio] y [quitarUnidad] lo vacían).
  ItemLista marcarComprado({
    required String porId,
    required DateTime en,
    int? precioUnitarioCentavos,
    int? cantidadMilesimas,
    String? comercio,
    UnidadCompra? unidad,
    bool quitarComercio = false,
    bool quitarUnidad = false,
  }) {
    if (comprado) {
      throw const ErrorPresupuestoSimple('El producto ya está comprado.');
    }
    _exigirUnaCosa(comercio, unidad, quitarComercio, quitarUnidad);
    return _copiar(
      cantidadMilesimas: cantidadMilesimas,
      precio: precioUnitarioCentavos ?? this.precioUnitarioCentavos,
      comercio: quitarComercio ? null : (comercio ?? this.comercio),
      unidad: quitarUnidad ? null : (unidad ?? this.unidad),
      comprado: true,
      compradoEn: en,
      compradoPorId: porId,
    );
  }

  /// Regresa una compra a pendiente. Si ya tiene movimiento en Finanzas no se
  /// regresa: se corrige allá con una anulación (libro solo-agregar).
  ItemLista regresarAPendiente() {
    if (!comprado) {
      throw const ErrorPresupuestoSimple('El producto ya está pendiente.');
    }
    if (movimientoId != null) {
      throw const ErrorPresupuestoSimple(
        'Esta compra ya está en Finanzas: se corrige allá con una anulación.',
      );
    }
    return _copiar(comprado: false, borrarCompra: true);
  }

  /// Anota el movimiento de Finanzas que registró esta compra (solo si el
  /// dueño aprueba la conexión; hoy nadie lo llama).
  ItemLista conMovimiento(String movimientoId) {
    if (!comprado) {
      throw const ErrorPresupuestoSimple(
        'Solo una compra marcada se registra en Finanzas.',
      );
    }
    return _copiar(movimientoId: movimientoId);
  }

  ItemLista _copiar({
    String? nombre,
    int? cantidadMilesimas,
    Object? precio = _igual,
    Object? comercio = _igual,
    Object? unidad = _igual,
    bool? comprado,
    DateTime? compradoEn,
    String? compradoPorId,
    String? movimientoId,
    bool borrarCompra = false,
  }) => ItemLista(
    id: id,
    nombre: nombre ?? this.nombre,
    cantidadMilesimas: cantidadMilesimas ?? this.cantidadMilesimas,
    precioUnitarioCentavos: identical(precio, _igual)
        ? precioUnitarioCentavos
        : precio as int?,
    comercio: identical(comercio, _igual) ? this.comercio : comercio as String?,
    unidad: identical(unidad, _igual) ? this.unidad : unidad as UnidadCompra?,
    semana: semana,
    agregadoPorId: agregadoPorId,
    agregadoEn: agregadoEn,
    comprado: comprado ?? this.comprado,
    compradoEn: borrarCompra ? null : (compradoEn ?? this.compradoEn),
    compradoPorId: borrarCompra ? null : (compradoPorId ?? this.compradoPorId),
    movimientoId: borrarCompra ? null : (movimientoId ?? this.movimientoId),
  );
}

const Object _igual = Object();

/// Estado de la semana frente al monto. No lleva cifras: sirve también para
/// quien solo ve el indicador.
enum EstadoPresupuesto {
  /// Todavía no hay monto fijado.
  sinMonto,

  /// Queda más del umbral.
  dentro,

  /// Queda poco (de cero al umbral, ambos incluidos).
  cerca,

  /// La lista pasa del monto.
  pasado,
}

/// Estado según [montoCentavos] y [restanteCentavos]. `cerca` si el restante
/// es de 0 a [umbralCercaPuntosBase] del monto (comparación exacta, sin
/// decimales).
EstadoPresupuesto estadoDe({
  required int? montoCentavos,
  required int? restanteCentavos,
  int umbralCercaPuntosBase = umbralCercaPorOmision,
}) {
  if (montoCentavos == null || restanteCentavos == null) {
    return EstadoPresupuesto.sinMonto;
  }
  if (restanteCentavos < 0) return EstadoPresupuesto.pasado;
  if (restanteCentavos * 10000 <= montoCentavos * umbralCercaPuntosBase) {
    return EstadoPresupuesto.cerca;
  }
  return EstadoPresupuesto.dentro;
}

/// Un renglón tal como se ve en una semana concreta.
class ItemEnSemana {
  const ItemEnSemana(this.item, {required this.arrastrado});
  final ItemLista item;

  /// Pendiente que se agregó en una semana anterior y se conserva en la
  /// actual («De la semana pasada»).
  final bool arrastrado;
}

/// Semana a la que cuenta un renglón estando hoy en [hoy]:
/// - comprado: la semana de `compradoEn`;
/// - pendiente: su propia semana, salvo que sea anterior a la de hoy, y
///   entonces se conserva en la de hoy (**arrastre**).
DateTime semanaEfectiva(ItemLista item, DateTime hoy) {
  if (item.comprado) return lunesDe(item.compradoEn!);
  final actual = lunesDe(hoy);
  return item.semana.isBefore(actual) ? actual : item.semana;
}

/// La lista de [semana]: pendientes primero y comprados abajo, cada grupo en
/// el orden en que se agregaron.
List<ItemEnSemana> listaDeSemana(
  Iterable<ItemLista> items, {
  required DateTime semana,
  required DateTime hoy,
}) {
  final lunes = lunesDe(semana);
  final r = [
    for (final i in items)
      if (semanaEfectiva(i, hoy) == lunes)
        ItemEnSemana(i, arrastrado: !i.comprado && i.semana.isBefore(lunes)),
  ];
  int orden(ItemEnSemana a, ItemEnSemana b) {
    if (a.item.comprado != b.item.comprado) return a.item.comprado ? 1 : -1;
    final f = a.item.agregadoEn.compareTo(b.item.agregadoEn);
    return f != 0 ? f : a.item.id.compareTo(b.item.id);
  }

  r.sort(orden);
  return r;
}

/// Totales de una semana frente a su monto.
class ResumenSemana {
  const ResumenSemana({
    required this.semana,
    required this.montoCentavos,
    required this.gastadoCentavos,
    required this.porComprarCentavos,
    required this.sinPrecio,
    required this.productos,
    required this.comprados,
    required this.estado,
    this.umbralCercaPuntosBase = umbralCercaPorOmision,
  });

  /// Lunes de la semana.
  final DateTime semana;

  /// Umbral de «ya casi» con el que se calculó [estado] (puntos base).
  final int umbralCercaPuntosBase;

  /// Monto que vale esa semana; `null` si todavía no hay ninguno.
  final int? montoCentavos;

  /// Suma de los renglones comprados en la semana (con precio).
  final int gastadoCentavos;

  /// Suma de los pendientes de la semana (con precio).
  final int porComprarCentavos;

  /// Renglones de la semana sin precio: no suman.
  final int sinPrecio;
  final int productos;
  final int comprados;
  final EstadoPresupuesto estado;

  int get pendientes => productos - comprados;

  /// Gastado + por comprar.
  int get comprometidoCentavos => gastadoCentavos + porComprarCentavos;

  /// Monto − comprometido (negativo si la lista pasa del monto). `null` sin monto.
  int? get restanteCentavos =>
      montoCentavos == null ? null : montoCentavos! - comprometidoCentavos;

  /// Cuánto pasa la lista del monto; 0 si no pasa o no hay monto.
  int get sobregiroCentavos {
    final r = restanteCentavos;
    return r != null && r < 0 ? -r : 0;
  }
}

/// Resumen de [semana] con el monto heredado de [montos].
///
/// Con [personaId] es el resumen **de una persona**: solo cuenta lo que ella
/// agregó y usa su propio monto; sin él, el del hogar (toda la lista). El
/// umbral de «ya casi» es [umbralCercaPuntosBase] si se da; si no, el del monto
/// vigente (se hereda con él) o 10 %.
ResumenSemana resumenDeSemana({
  required Iterable<ItemLista> items,
  required Iterable<MontoSemanal> montos,
  required DateTime semana,
  required DateTime hoy,
  int? umbralCercaPuntosBase,
  String? personaId,
}) {
  final lunes = lunesDe(semana);
  final propios = personaId == null
      ? items
      : items.where((i) => i.agregadoPorId == personaId);
  final lista = listaDeSemana(propios, semana: lunes, hoy: hoy);
  var gastado = 0;
  var porComprar = 0;
  var sinPrecio = 0;
  var comprados = 0;
  for (final e in lista) {
    final i = e.item;
    if (i.comprado) comprados++;
    final t = i.totalCentavos;
    if (t == null) {
      sinPrecio++;
    } else if (i.comprado) {
      gastado += t;
    } else {
      porComprar += t;
    }
  }
  final vigente = montoSemanalVigente(montos, lunes, personaId: personaId);
  final monto = vigente?.centavos;
  final umbral =
      umbralCercaPuntosBase ??
      vigente?.umbralCercaPuntosBase ??
      umbralCercaPorOmision;
  final restante = monto == null ? null : monto - gastado - porComprar;
  return ResumenSemana(
    semana: lunes,
    montoCentavos: monto,
    gastadoCentavos: gastado,
    porComprarCentavos: porComprar,
    sinPrecio: sinPrecio,
    productos: lista.length,
    comprados: comprados,
    umbralCercaPuntosBase: umbral,
    estado: estadoDe(
      montoCentavos: monto,
      restanteCentavos: restante,
      umbralCercaPuntosBase: umbral,
    ),
  );
}

/// Un resumen por cada semana de [desde] a [hasta] (ambas incluidas), del hogar
/// o de [personaId].
List<ResumenSemana> resumenesPorSemana({
  required Iterable<ItemLista> items,
  required Iterable<MontoSemanal> montos,
  required DateTime desde,
  required DateTime hasta,
  required DateTime hoy,
  int? umbralCercaPuntosBase,
  String? personaId,
}) => [
  for (final s in semanasEntre(desde, hasta))
    resumenDeSemana(
      items: items,
      montos: montos,
      semana: s,
      hoy: hoy,
      umbralCercaPuntosBase: umbralCercaPuntosBase,
      personaId: personaId,
    ),
];

/// Lo que agregó una persona en una semana. Solo informa: el gasto es del
/// hogar y nadie debe nada por lo que agregó.
class AporteDePersona {
  const AporteDePersona({
    required this.personaId,
    required this.productos,
    required this.sinPrecio,
    required this.gastadoCentavos,
    required this.porComprarCentavos,
  });

  final String personaId;
  final int productos;
  final int sinPrecio;
  final int gastadoCentavos;
  final int porComprarCentavos;

  int get comprometidoCentavos => gastadoCentavos + porComprarCentavos;
}

/// Quién agregó qué en la lista de una semana: de mayor a menor monto
/// comprometido (empates por id de persona). Pasa la lista que devuelve
/// [listaDeSemana] (con `.map((e) => e.item)`).
List<AporteDePersona> aportesPorPersona(Iterable<ItemLista> itemsDeLaSemana) {
  final acum =
      <
        String,
        List<int>
      >{}; // id -> [productos, sinPrecio, gastado, porComprar]
  for (final i in itemsDeLaSemana) {
    final a = acum.putIfAbsent(i.agregadoPorId, () => [0, 0, 0, 0]);
    a[0]++;
    final t = i.totalCentavos;
    if (t == null) {
      a[1]++;
    } else if (i.comprado) {
      a[2] += t;
    } else {
      a[3] += t;
    }
  }
  final r = [
    for (final e in acum.entries)
      AporteDePersona(
        personaId: e.key,
        productos: e.value[0],
        sinPrecio: e.value[1],
        gastadoCentavos: e.value[2],
        porComprarCentavos: e.value[3],
      ),
  ];
  r.sort((a, b) {
    final c = b.comprometidoCentavos.compareTo(a.comprometidoCentavos);
    return c != 0 ? c : a.personaId.compareTo(b.personaId);
  });
  return r;
}

/// Cómo quedaría la semana si se agrega un producto: para el aviso amable.
/// Nunca impide agregar.
class SimulacionAgregado {
  const SimulacionAgregado({
    required this.costoCentavos,
    required this.sinPrecio,
    required this.restanteDespuesCentavos,
    required this.sobregiroAntesCentavos,
    required this.sobregiroDespuesCentavos,
    required this.estadoDespues,
  });

  /// Lo que suma el producto (0 si no tiene precio).
  final int costoCentavos;

  /// `true` si el producto no tiene precio y por eso no suma.
  final bool sinPrecio;

  /// `null` si no hay monto.
  final int? restanteDespuesCentavos;
  final int sobregiroAntesCentavos;
  final int sobregiroDespuesCentavos;
  final EstadoPresupuesto estadoDespues;

  /// La lista pasa del monto con este producto.
  bool get pasaDelMonto => sobregiroDespuesCentavos > 0;

  /// La lista ya pasaba del monto antes de agregarlo.
  bool get yaEstabaPasado => sobregiroAntesCentavos > 0;
}

SimulacionAgregado simularAgregar(
  ResumenSemana resumen,
  ItemLista nuevo, {
  int umbralCercaPuntosBase = umbralCercaPorOmision,
}) {
  final costo = nuevo.totalCentavos ?? 0;
  final antes = resumen.restanteCentavos;
  final despues = antes == null ? null : antes - costo;
  return SimulacionAgregado(
    costoCentavos: costo,
    sinPrecio: !nuevo.tienePrecio,
    restanteDespuesCentavos: despues,
    sobregiroAntesCentavos: resumen.sobregiroCentavos,
    sobregiroDespuesCentavos: despues != null && despues < 0 ? -despues : 0,
    estadoDespues: estadoDe(
      montoCentavos: resumen.montoCentavos,
      restanteCentavos: despues,
      umbralCercaPuntosBase: umbralCercaPuntosBase,
    ),
  );
}

/// Rangos de invisibles sin glifo (misma lista que la migración
/// 20261186 del servidor), sin los controles.
const String _rangosInvisibles =
    '\\u00AD\\u034F\\u061C\\u115F\\u1160\\u17B4\\u17B5\\u180B-\\u180F\\u200B-\\u200F'
    '\\u2028-\\u202E\\u2060-\\u206F\\u2800\\u3164\\uFE00-\\uFE0F\\uFEFF\\uFFA0'
    '\\uFFF9-\\uFFFB\\u{1BCA0}-\\u{1BCA3}\\u{1D173}-\\u{1D17A}\\u{E0001}'
    '\\u{E0020}-\\u{E007F}\\u{E0100}-\\u{E01EF}';

/// Espacios que se recortan y no cuentan como visibles.
const String _rangosEspacios =
    '\\u0020\\u00A0\\u1680\\u2000-\\u200A\\u202F\\u205F\\u3000';

/// Marcas combinantes: solas no cuentan como visibles.
const String _rangosMarcas =
    '\\u0300-\\u036F\\u1AB0-\\u1AFF\\u1DC0-\\u1DFF\\u20D0-\\u20FF\\uFE20-\\uFE2F';

const String _controles = '\\u0000-\\u0008\\u000E-\\u001F\\u007F-\\u009F';

/// Control o invisible (la lista del servidor).
final RegExp _invisibles = RegExp(
  '[$_controles$_rangosInvisibles]',
  unicode: true,
);

/// Control (el nombre del producto solo rechaza estos).
final RegExp _control = RegExp('[$_controles]', unicode: true);

/// Carácter visible: ni espacio, ni marca, ni invisible, ni control.
final RegExp _visible = RegExp(
  '[^$_rangosEspacios$_rangosMarcas$_rangosInvisibles$_controles]',
  unicode: true,
);

/// Espacios de los extremos que se recortan en la tienda.
final RegExp _espaciosExtremos = RegExp(
  '^[$_rangosEspacios]+|[$_rangosEspacios]+\$',
  unicode: true,
);

/// `true` si [texto] trae control o invisibles (se revisa antes de juntar
/// espacios, como el servidor).
bool tieneInvisibles(String texto) => _invisibles.hasMatch(texto);

/// `true` si [texto] trae caracteres de control.
bool tieneControl(String texto) => _control.hasMatch(texto);

/// `true` si [texto] trae al menos un carácter visible (fuera de espacios,
/// marcas combinantes, invisibles y controles).
bool tieneCaracterVisible(String texto) => _visible.hasMatch(texto);

/// Recorta los espacios (también los no ASCII) de los extremos.
String recortarEspacios(String texto) =>
    texto.replaceAll(_espaciosExtremos, '');

/// Clave de tienda: sin invisibles ni marcas combinantes, para comparar.
String quitarMarcasEInvisibles(String texto) => texto.replaceAll(
  RegExp('[$_rangosMarcas$_rangosInvisibles]', unicode: true),
  '',
);

/// Nombre sin mayúsculas, acentos ni espacios de sobra, para detectar un
/// producto repetido («Leche», «leche » y «LÉCHE» son el mismo). Acentos
/// precompuestos (NFC) y descompuestos (NFD: letra + marca combinante
/// U+0300–U+036F) dan la misma clave.
String claveDeNombre(String nombre) {
  const de = 'áàäâéèëêíìïîóòöôúùüûñÁÀÄÂÉÈËÊÍÌÏÎÓÒÖÔÚÙÜÛÑ';
  const a = 'aaaaeeeeiiiioooouuuunAAAAEEEEIIIIOOOOUUUUN';
  final sb = StringBuffer();
  for (final r in limpiarNombre(nombre).runes) {
    if (r >= 0x0300 && r <= 0x036F) continue; // marca combinante (NFD)
    final c = String.fromCharCode(r);
    final k = de.indexOf(c);
    sb.write(k >= 0 ? a[k] : c);
  }
  return sb.toString().toLowerCase();
}

/// `true` si ya hay un pendiente con ese nombre (para avisar «ya está en la
/// lista»; agregarlo otra vez sigue permitido).
bool hayPendienteRepetido(Iterable<ItemLista> items, String nombre) {
  final k = claveDeNombre(nombre);
  return items.any((i) => !i.comprado && claveDeNombre(i.nombre) == k);
}

/// Compras marcadas que aún no están en Finanzas, listas para registrarse en
/// **un solo movimiento** (opción B de la especificación, sección 4). Hoy no
/// hay nada conectado: es solo el cálculo.
class LotePorRegistrar {
  const LotePorRegistrar({
    required this.ids,
    required this.totalCentavos,
    required this.sinPrecio,
  });

  /// Renglones que entran al lote (comprados, con precio y sin movimiento).
  final List<String> ids;
  final int totalCentavos;

  /// Comprados sin precio: no entran al lote.
  final int sinPrecio;

  int get productos => ids.length;
}

LotePorRegistrar lotePorRegistrar(Iterable<ItemLista> items) {
  final ids = <String>[];
  var total = 0;
  var sinPrecio = 0;
  for (final i in items) {
    if (!i.comprado || i.movimientoId != null) continue;
    final t = i.totalCentavos;
    if (t == null) {
      sinPrecio++;
    } else {
      ids.add(i.id);
      total += t;
    }
  }
  return LotePorRegistrar(ids: ids, totalCentavos: total, sinPrecio: sinPrecio);
}

/// Las tiendas ya usadas en [items] (pendientes y comprados), la de uso más
/// reciente primero, sin repetir («Bodega» y «bodega » son una sola; queda la
/// escritura más reciente). Para ofrecerlas al capturar. Solo nombres de
/// tienda: nada de precios.
List<String> tiendasUsadas(Iterable<ItemLista> items) {
  final conTienda = [
    for (final i in items)
      if (i.comercio != null) i,
  ];
  DateTime cuando(ItemLista i) => i.compradoEn ?? i.agregadoEn;
  conTienda.sort((a, b) {
    final c = cuando(b).compareTo(cuando(a));
    return c != 0 ? c : b.id.compareTo(a.id);
  });
  final vistas = <String>{};
  return [
    for (final i in conTienda)
      if (vistas.add(claveDeTienda(i.comercio!))) i.comercio!,
  ];
}
