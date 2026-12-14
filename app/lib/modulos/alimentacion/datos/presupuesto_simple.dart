/// Presupuesto de comida simple (D35 y D36, 10/dic/2026): datos y repositorio.
/// Especificación: `docs/specs/fase-8-alimentacion-presupuesto-simple.md`.
///
/// El **dominio** (`paquetes/alimentacion_dominio`) calcula; este archivo solo
/// define lo que el servidor devuelve y escribe:
///
/// - [RepositorioPresupuestoSimple] es la misma interfaz que luego implementará
///   Supabase (tablas `ali_presupuesto_semanal` y `ali_lista_simple` y las
///   funciones `ali_*_simple`). Cada método dice qué función del servidor
///   reemplaza.
/// - [RepositorioPresupuestoSimpleEnMemoria] hace de servidor en las pruebas y
///   en la demostración (sin datos de ejemplo: empieza vacío).
/// - [RepositorioPresupuestoSimpleSinServidor] es el honesto de una sesión real
///   mientras no haya repositorio de Supabase: no inventa nada.
///
/// Dinero en centavos, cantidades en milésimas, semana en lunes. Nada de lo de
/// aquí llega a la voz ni a la IA en la nube (D3, D6): este archivo no importa
/// nada de voz ni de asistente.
library;

import 'package:alimentacion_dominio/alimentacion_dominio.dart' as dom;

import 'libro_casa.dart';
import 'modelos.dart' show CuentaPago;

export 'libro_casa.dart' show ErrorLibroCasaPorElegir, LibroCasaAlimentacion;

/// Lo que aporta el menú por ingrediente a una semana. En el monto del hogar
/// restan el menú de la casa, el del dueño y el de la pareja; **el de Papá
/// nunca** (D36). El servidor lo suma una sola vez por fila.
class MenuEnPresupuesto {
  const MenuEnPresupuesto({
    this.gastadoCentavos = 0,
    this.porComprarCentavos = 0,
    this.sinPrecio = 0,
    this.conPrecioSupuesto = 0,
    this.nombres = const [],
  });

  static const vacio = MenuEnPresupuesto();

  /// Lo ya comprado del menú, con su precio real.
  final int gastadoCentavos;

  /// Lo pendiente del menú: cantidad × precio vigente del ingrediente.
  final int porComprarCentavos;

  /// Ingredientes del menú sin precio: no suman (nunca se inventa uno).
  final int sinPrecio;

  /// Pendientes que suman con un precio **base supuesto** (se avisa).
  final int conPrecioSupuesto;

  /// Nombres de los ingredientes del menú de la semana, para avisar «ya está
  /// en el menú» (el servidor no puede detectar el mismo producto escrito a
  /// mano en la lista y en el menú).
  final List<String> nombres;

  int get totalCentavos => gastadoCentavos + porComprarCentavos;
}

/// Quién da el aporte del menú por ingrediente de una semana (lunes).
abstract interface class FuenteMenuPresupuesto {
  Future<MenuEnPresupuesto> deSemana(DateTime lunes);
}

/// Sin menú: la lista simple sola.
class FuenteMenuPresupuestoVacia implements FuenteMenuPresupuesto {
  const FuenteMenuPresupuestoVacia();

  @override
  Future<MenuEnPresupuesto> deSemana(DateTime lunes) async =>
      MenuEnPresupuesto.vacio;
}

/// Resumen de una semana **con cifras** (`ali_resumen_presupuesto_simple`):
/// la lista simple (del dominio) más lo que resta el menú por ingrediente.
class ResumenPresupuesto {
  const ResumenPresupuesto({
    required this.lista,
    this.menu = MenuEnPresupuesto.vacio,
    this.umbralCercaPuntosBase = dom.umbralCercaPorOmision,
    this.personaId,
  });

  /// Solo la lista simple (monto, gastado, por comprar y sin precio).
  final dom.ResumenSemana lista;
  final MenuEnPresupuesto menu;

  /// Umbral de «Ya casi» con el que se calcula [estado] (puntos base del
  /// monto; 1000 = 10 %). Es el del monto vigente: se hereda con él.
  final int umbralCercaPuntosBase;

  /// `null`: resumen del hogar. Si no, el de esa persona (solo lo que ella
  /// agregó y su propio monto).
  final String? personaId;

  DateTime get semana => lista.semana;
  int? get montoCentavos => lista.montoCentavos;
  int get gastadoCentavos => lista.gastadoCentavos + menu.gastadoCentavos;
  int get porComprarCentavos =>
      lista.porComprarCentavos + menu.porComprarCentavos;
  int get comprometidoCentavos => gastadoCentavos + porComprarCentavos;

  /// Monto − comprometido (negativo si pasa del monto). `null` sin monto.
  int? get restanteCentavos =>
      montoCentavos == null ? null : montoCentavos! - comprometidoCentavos;
  int get sobregiroCentavos {
    final r = restanteCentavos;
    return r != null && r < 0 ? -r : 0;
  }

  /// Productos de la lista simple sin precio (no suman).
  int get sinPrecio => lista.sinPrecio;

  dom.EstadoPresupuesto get estado => dom.estadoDe(
    montoCentavos: montoCentavos,
    restanteCentavos: restanteCentavos,
    umbralCercaPuntosBase: umbralCercaPuntosBase,
  );

  /// El mismo resumen para `simularAgregar` del dominio, con el menú ya
  /// sumado (así el aviso al agregar cuenta todo lo que resta del monto).
  dom.ResumenSemana get paraSimular => dom.ResumenSemana(
    semana: lista.semana,
    montoCentavos: montoCentavos,
    gastadoCentavos: gastadoCentavos,
    porComprarCentavos: porComprarCentavos,
    sinPrecio: lista.sinPrecio,
    productos: lista.productos,
    comprados: lista.comprados,
    estado: estado,
  );
}

/// El gasto de un lote de compras que se registró en el libro de la casa.
class MovimientoLoteRegistrado {
  const MovimientoLoteRegistrado({
    required this.id,
    required this.centavos,
    required this.cuentaPagoId,
    required this.nota,
  });
  final String id;
  final int centavos;
  final String cuentaPagoId;
  final String nota;
}

/// Repositorio del presupuesto de comida simple. Misma interfaz para la
/// memoria y para Supabase. Los permisos los hace cumplir el servidor (RLS); el
/// servicio también los revisa para no ofrecer lo que no corresponde.
abstract interface class RepositorioPresupuestoSimple {
  /// `false` donde no hay servidor todavía (sesión real sin repositorio).
  bool get disponible;

  /// Montos fijados (tabla `ali_presupuesto_semanal`; la RLS se los oculta al
  /// familiar). Sin [personaId], los del **hogar**; con él, los **propios** de
  /// esa persona (solo los ve ella y la cuenta maestra).
  Future<List<dom.MontoSemanal>> montos({String? personaId});

  /// Personas con un monto propio fijado (para que la cuenta maestra sepa de
  /// quién puede leer uno). Dueño y pareja solo ven el suyo.
  Future<Set<String>> personasConMonto();

  /// Renglones de la lista (tabla `ali_lista_simple`, de todas las semanas).
  Future<List<dom.ItemLista>> items();

  /// `ali_resumen_presupuesto_simple`: con cifras (dueño, pareja y maestra).
  /// Con [personaId], el de esa persona (solo lo que ella agregó y su monto).
  Future<ResumenPresupuesto> resumen(DateTime semana, {String? personaId});

  /// `ali_estado_presupuesto_simple`: solo «Cabe / Ya casi / Se pasó», sin
  /// monto ni restante. Lo puede pedir también el familiar, pero solo del hogar.
  Future<dom.EstadoPresupuesto> estado(DateTime semana, {String? personaId});

  /// Nombres de las personas del hogar por id (solo para «Agregó Ana»).
  Future<Map<String, String>> nombresDePersonas();

  /// Nombres de los ingredientes del menú de esa semana, para «ya está en el
  /// menú».
  Future<List<String>> nombresDelMenu(DateTime semana);

  /// `ali_fijar_monto_semanal`: fija o reemplaza el monto desde [semana]. Con
  /// [personaId] es el monto **propio** de esa persona (solo ella lo fija).
  /// [umbralCercaPuntosBase] es el umbral de «Ya casi» (0 a 5,000 puntos base;
  /// 1000 = 10 %); sin él, se hereda el del monto anterior.
  Future<void> fijarMonto(
    DateTime semana,
    int centavos, {
    String? personaId,
    int? umbralCercaPuntosBase,
  });

  /// `ali_quitar_monto_semanal`: quita el monto fijado en [semana] (hoy o
  /// futura), del hogar o de [personaId]. `false` si no había.
  Future<bool> quitarMonto(DateTime semana, {String? personaId});

  /// `ali_agregar_item_simple`: idempotente por [id] (lo genera el
  /// dispositivo). Quién lo agregó lo pone el servidor.
  ///
  /// [comercio] (tienda) y [unidad] son opcionales (`ali_agregar_item_simple`,
  /// migración `20261175`): `null` si la persona no escribió nada; nunca texto
  /// vacío.
  Future<dom.ItemLista> agregar({
    required String id,
    required String nombre,
    required int cantidadMilesimas,
    int? precioUnitarioCentavos,
    required DateTime semana,
    required DateTime agregadoEn,
    String? comercio,
    dom.UnidadCompra? unidad,
  });

  /// `ali_editar_item_simple`: edita un pendiente. `null` conserva; para vaciar
  /// la tienda o la unidad ya guardadas, [quitarComercio] / [quitarUnidad]
  /// (`p_quitar_comercio` / `p_quitar_unidad`); poner y quitar lo mismo a la
  /// vez se rechaza.
  Future<dom.ItemLista> editar(
    String id, {
    String? nombre,
    int? cantidadMilesimas,
    int? precioUnitarioCentavos,
    bool quitarPrecio = false,
    String? comercio,
    dom.UnidadCompra? unidad,
    bool quitarComercio = false,
    bool quitarUnidad = false,
  });

  /// `ali_borrar_item_simple`: quita un pendiente. `false` si ya no existía.
  Future<bool> borrar(String id);

  /// `ali_marcar_item_simple`: marca comprado con lo que dice el ticket, también
  /// la tienda y la unidad reales (`null` conserva lo que había; `quitar*` lo
  /// vacía). Un comprado no cambia de tienda ni de unidad: se regresa a
  /// pendiente primero.
  Future<dom.ItemLista> marcar(
    String id, {
    int? precioUnitarioCentavos,
    int? cantidadMilesimas,
    required DateTime compradoEn,
    String? comercio,
    dom.UnidadCompra? unidad,
    bool quitarComercio = false,
    bool quitarUnidad = false,
  });

  /// `ali_regresar_item_simple`: regresa un comprado a pendiente.
  Future<dom.ItemLista> regresar(String id);

  /// El libro de la casa: leerlo, ver los compartidos y guardarlo
  /// (`ali_ajustes.libro_casa_id`). El servicio del libro es el mismo que usa
  /// Ajustes de Finanzas.
  RepositorioLibroCasa get libros;

  /// El libro compartido de la casa, o `null` si todavía no se ha guardado.
  Future<LibroCasaAlimentacion?> libroDeLaCasa();

  /// Cuentas de pago que se ofrecen para el gasto de la casa (la de omisión
  /// viene marcada). Solo nombres. Sin [libroId], las del libro guardado; con
  /// él, las de ese libro (para ofrecerlas antes de guardar la elección).
  Future<List<CuentaPago>> cuentasDePagoCasa({String? libroId});

  /// `ali_registrar_lote_simple`: cierra la compra en UNA transacción del
  /// servidor: inserta el **un solo** gasto de Alimentación en el libro de la
  /// casa (categoría Alimentación) y liga los productos de [ids] a él; o queda
  /// todo, o nada. [movimientoId] lo genera el dispositivo: reenviar no duplica.
  /// [montoEsperadoCentavos] es el total que la persona vio y confirmó; si ya no
  /// es la suma de los precios, el servidor lo rechaza. Solo después de que la
  /// persona confirma.
  ///
  /// Devuelve `true` si el servidor ya lo aceptó y `false` si quedó guardado
  /// para subir cuando haya señal. Un rechazo permanente (un precio cambió, un
  /// producto ya no está comprado…) se lanza como [dom.ErrorPresupuestoSimple]
  /// con el motivo en español, sin cifras.
  ///
  /// Con `AL007` (no hay libro guardado ni un único compartido) lanza
  /// [ErrorLibroCasaPorElegir]: la persona elige el libro, se guarda con
  /// `ali_fijar_libro_casa` y el cierre se **reintenta con el mismo**
  /// [movimientoId] (el registro rechazado se reactiva, no se duplica).
  Future<bool> registrarLote({
    required String movimientoId,
    required String cuentaPagoId,
    required List<String> ids,
    required int montoEsperadoCentavos,
    required String nota,
    required DateTime fecha,
  });

  /// Deja de intentar un cierre que el servidor rechazó con `AL007` cuando la
  /// persona, al elegir el libro, cambió también la cuenta de pago (el cierre
  /// nuevo lleva otro movimiento). No toca lo que ya subió.
  Future<void> descartarCierre(String movimientoId);

  /// `ali_vincular_lote_simple`: **solo reparación** de un gasto que ya existe
  /// en el libro de la casa (hecho por el flujo anterior o a mano). El cierre
  /// normal es [registrarLote]. La suma de los totales de los productos debe ser
  /// exactamente el monto del movimiento.
  Future<void> vincularLote(String movimientoId, List<String> ids);
}

/// Sesión real sin repositorio de servidor todavía: no se muestra nada de
/// ejemplo ni se guarda nada que se pierda.
class RepositorioPresupuestoSimpleSinServidor
    implements RepositorioPresupuestoSimple {
  const RepositorioPresupuestoSimpleSinServidor();

  static const _mensaje =
      'El presupuesto de comida todavía no está activo en tu hogar.';

  @override
  bool get disponible => false;

  @override
  Future<List<dom.MontoSemanal>> montos({String? personaId}) async =>
      const [];
  @override
  Future<Set<String>> personasConMonto() async => const {};
  @override
  Future<List<dom.ItemLista>> items() async => const [];
  @override
  Future<ResumenPresupuesto> resumen(
    DateTime semana, {
    String? personaId,
  }) async => ResumenPresupuesto(
    lista: dom.resumenDeSemana(
      items: const [],
      montos: const [],
      semana: semana,
      hoy: semana,
    ),
    personaId: personaId,
  );
  @override
  Future<dom.EstadoPresupuesto> estado(
    DateTime semana, {
    String? personaId,
  }) async => dom.EstadoPresupuesto.sinMonto;
  @override
  Future<Map<String, String>> nombresDePersonas() async => const {};
  @override
  Future<List<String>> nombresDelMenu(DateTime semana) async => const [];
  @override
  Future<void> fijarMonto(
    DateTime semana,
    int centavos, {
    String? personaId,
    int? umbralCercaPuntosBase,
  }) => throw const dom.ErrorPresupuestoSimple(_mensaje);
  @override
  Future<bool> quitarMonto(DateTime semana, {String? personaId}) =>
      throw const dom.ErrorPresupuestoSimple(_mensaje);
  @override
  Future<dom.ItemLista> agregar({
    required String id,
    required String nombre,
    required int cantidadMilesimas,
    int? precioUnitarioCentavos,
    required DateTime semana,
    required DateTime agregadoEn,
    String? comercio,
    dom.UnidadCompra? unidad,
  }) => throw const dom.ErrorPresupuestoSimple(_mensaje);
  @override
  Future<dom.ItemLista> editar(
    String id, {
    String? nombre,
    int? cantidadMilesimas,
    int? precioUnitarioCentavos,
    bool quitarPrecio = false,
    String? comercio,
    dom.UnidadCompra? unidad,
    bool quitarComercio = false,
    bool quitarUnidad = false,
  }) => throw const dom.ErrorPresupuestoSimple(_mensaje);
  @override
  Future<bool> borrar(String id) =>
      throw const dom.ErrorPresupuestoSimple(_mensaje);
  @override
  Future<dom.ItemLista> marcar(
    String id, {
    int? precioUnitarioCentavos,
    int? cantidadMilesimas,
    required DateTime compradoEn,
    String? comercio,
    dom.UnidadCompra? unidad,
    bool quitarComercio = false,
    bool quitarUnidad = false,
  }) => throw const dom.ErrorPresupuestoSimple(_mensaje);
  @override
  Future<dom.ItemLista> regresar(String id) =>
      throw const dom.ErrorPresupuestoSimple(_mensaje);
  @override
  RepositorioLibroCasa get libros => const RepositorioLibroCasaSinServidor();
  @override
  Future<LibroCasaAlimentacion?> libroDeLaCasa() async => null;
  @override
  Future<List<CuentaPago>> cuentasDePagoCasa({String? libroId}) async =>
      const [];
  @override
  Future<bool> registrarLote({
    required String movimientoId,
    required String cuentaPagoId,
    required List<String> ids,
    required int montoEsperadoCentavos,
    required String nota,
    required DateTime fecha,
  }) => throw const dom.ErrorPresupuestoSimple(_mensaje);
  @override
  Future<void> descartarCierre(String movimientoId) async {}
  @override
  Future<void> vincularLote(String movimientoId, List<String> ids) =>
      throw const dom.ErrorPresupuestoSimple(_mensaje);
}

/// Servidor en memoria: las reglas del servidor con el dominio. Empieza vacío;
/// las pruebas lo llenan.
///
/// Aproximación (el servidor manda): el **menú por ingrediente** no se reparte
/// por persona aquí; el resumen de una persona solo suma lo que ella agregó a la
/// lista. Con Supabase, el servidor suma además la lista de menú de su cuenta.
class RepositorioPresupuestoSimpleEnMemoria
    implements RepositorioPresupuestoSimple {
  RepositorioPresupuestoSimpleEnMemoria({
    DateTime Function()? ahora,
    String Function()? personaActual,
    FuenteMenuPresupuesto? menu,
    Map<String, String>? nombres,
    LibroCasaAlimentacion? libroCasa,
    List<LibroCasaAlimentacion>? librosCompartidos,
    this.cuentasPago = const [],
  }) : _ahora = ahora ?? DateTime.now,
       _persona = personaActual ?? (() => 'persona'),
       _menu = menu ?? const FuenteMenuPresupuestoVacia(),
       nombres = nombres ?? {},
       _libros = RepositorioLibroCasaEnMemoria(
         libroElegido: libroCasa,
         compartidosDelHogar: librosCompartidos,
       );

  final DateTime Function() _ahora;
  final String Function() _persona;
  final FuenteMenuPresupuesto _menu;
  final RepositorioLibroCasaEnMemoria _libros;

  /// Personas del hogar por id (las pruebas la llenan).
  final Map<String, String> nombres;

  /// Libro de la casa elegido; `null` = todavía no hay.
  LibroCasaAlimentacion? get libroCasa => _libros.libroElegido;
  set libroCasa(LibroCasaAlimentacion? v) => _libros.libroElegido = v;

  /// Libros compartidos del hogar entre los que se puede elegir (pruebas).
  List<LibroCasaAlimentacion> get librosCompartidos =>
      _libros.compartidosDelHogar;

  @override
  RepositorioLibroCasaEnMemoria get libros => _libros;

  /// Cuentas de pago que ofrece el libro de la casa.
  List<CuentaPago> cuentasPago;

  final List<dom.MontoSemanal> _montos = [];
  final List<dom.ItemLista> _items = [];

  /// Gastos que se registraron en el libro de la casa (pruebas).
  final List<MovimientoLoteRegistrado> movimientos = [];

  /// Pide que el próximo vínculo falle una vez (pruebas del reintento).
  bool fallarProximoVinculo = false;

  /// Si no es `null`, el próximo cierre de la compra se rechaza con este motivo
  /// (sin escribir nada), como un rechazo permanente del servidor.
  String? rechazarProximoCierre;

  /// Pruebas: el próximo cierre responde `AL007` (el servidor no tiene libro
  /// guardado ni un único compartido) y lanza [ErrorLibroCasaPorElegir].
  bool pedirLibroEnElProximoCierre = false;

  /// Los movimientos que el servidor rechazó con `AL007` (pruebas): un
  /// reintento con el mismo id lo repite aquí.
  final List<String> cierresPedidos = [];

  /// Los cierres que se dejaron de intentar (pruebas).
  final List<String> cierresDescartados = [];

  @override
  bool get disponible => true;

  @override
  Future<List<dom.MontoSemanal>> montos({String? personaId}) async => [
    for (final m in _montos)
      if (m.personaId == personaId) m,
  ];

  @override
  Future<Set<String>> personasConMonto() async => {
    for (final m in _montos)
      if (m.personaId != null) m.personaId!,
  };

  @override
  Future<List<dom.ItemLista>> items() async => List.of(_items);

  @override
  Future<ResumenPresupuesto> resumen(
    DateTime semana, {
    String? personaId,
  }) async {
    final lunes = dom.lunesDe(semana);
    final lista = dom.resumenDeSemana(
      items: _items,
      montos: _montos,
      semana: lunes,
      hoy: _ahora(),
      personaId: personaId,
    );
    return ResumenPresupuesto(
      lista: lista,
      // El menú por ingrediente solo se suma al monto del hogar (ver arriba).
      menu: personaId == null
          ? await _menu.deSemana(lunes)
          : MenuEnPresupuesto.vacio,
      umbralCercaPuntosBase: lista.umbralCercaPuntosBase,
      personaId: personaId,
    );
  }

  @override
  Future<dom.EstadoPresupuesto> estado(
    DateTime semana, {
    String? personaId,
  }) async => (await resumen(semana, personaId: personaId)).estado;

  @override
  Future<Map<String, String>> nombresDePersonas() async => Map.of(nombres);

  @override
  Future<List<String>> nombresDelMenu(DateTime semana) async =>
      (await _menu.deSemana(dom.lunesDe(semana))).nombres;

  @override
  Future<void> fijarMonto(
    DateTime semana,
    int centavos, {
    String? personaId,
    int? umbralCercaPuntosBase,
  }) async {
    if (personaId != null && personaId != _persona()) {
      throw const dom.ErrorPresupuestoSimple(
        'El monto de una persona solo lo fija ella.',
      );
    }
    final lunes = dom.lunesDe(semana);
    // El umbral se hereda con el monto: el de esa semana, si no el del último
    // monto anterior del mismo ámbito, si no 10 %.
    final heredado = dom.umbralVigente(_montos, lunes, personaId: personaId);
    final m = dom.MontoSemanal(
      semana: semana,
      centavos: centavos,
      personaId: personaId,
      umbralCercaPuntosBase: umbralCercaPuntosBase ?? heredado,
    );
    _montos
      ..removeWhere((x) => x.semana == m.semana && x.personaId == personaId)
      ..add(m);
  }

  @override
  Future<bool> quitarMonto(DateTime semana, {String? personaId}) async {
    if (personaId != null && personaId != _persona()) {
      throw const dom.ErrorPresupuestoSimple(
        'El monto de una persona solo lo quita ella.',
      );
    }
    if (!dom.esLunes(semana)) {
      throw const dom.ErrorPresupuestoSimple('La semana empieza en lunes.');
    }
    final lunes = dom.soloDia(semana);
    if (lunes.isBefore(dom.lunesDe(_ahora()))) {
      throw const dom.ErrorPresupuestoSimple(
        'Una semana pasada no se quita: para corregirla, fija otro monto.',
      );
    }
    final antes = _montos.length;
    _montos.removeWhere((x) => x.semana == lunes && x.personaId == personaId);
    return _montos.length != antes;
  }

  int _donde(String id) => _items.indexWhere((i) => i.id == id);

  dom.ItemLista _existente(String id) {
    final k = _donde(id);
    if (k < 0) {
      throw const dom.ErrorPresupuestoSimple(
        'Ese producto ya no está en la lista.',
      );
    }
    return _items[k];
  }

  @override
  Future<dom.ItemLista> agregar({
    required String id,
    required String nombre,
    required int cantidadMilesimas,
    int? precioUnitarioCentavos,
    required DateTime semana,
    required DateTime agregadoEn,
    String? comercio,
    dom.UnidadCompra? unidad,
  }) async {
    final previo = _donde(id);
    if (previo >= 0) {
      // Reintento de la cola: el mismo id de la misma persona no duplica.
      if (_items[previo].agregadoPorId == _persona()) return _items[previo];
      throw const dom.ErrorPresupuestoSimple(
        'Ese producto ya existe en la lista de otra persona.',
      );
    }
    final item = dom.ItemLista(
      id: id,
      nombre: nombre,
      cantidadMilesimas: cantidadMilesimas,
      precioUnitarioCentavos: precioUnitarioCentavos,
      semana: semana,
      agregadoPorId: _persona(),
      agregadoEn: agregadoEn,
      comercio: comercio,
      unidad: unidad,
    );
    _items.add(item);
    return item;
  }

  @override
  Future<dom.ItemLista> editar(
    String id, {
    String? nombre,
    int? cantidadMilesimas,
    int? precioUnitarioCentavos,
    bool quitarPrecio = false,
    String? comercio,
    dom.UnidadCompra? unidad,
    bool quitarComercio = false,
    bool quitarUnidad = false,
  }) async {
    final nuevo = _existente(id).editar(
      nombre: nombre,
      cantidadMilesimas: cantidadMilesimas,
      precioUnitarioCentavos: precioUnitarioCentavos,
      quitarPrecio: quitarPrecio,
      comercio: comercio,
      unidad: unidad,
      quitarComercio: quitarComercio,
      quitarUnidad: quitarUnidad,
    );
    _items[_donde(id)] = nuevo;
    return nuevo;
  }

  @override
  Future<bool> borrar(String id) async {
    final k = _donde(id);
    if (k < 0) return false;
    if (_items[k].comprado) {
      throw const dom.ErrorPresupuestoSimple(
        'Un producto comprado no se quita: regrésalo a pendiente primero.',
      );
    }
    _items.removeAt(k);
    return true;
  }

  @override
  Future<dom.ItemLista> marcar(
    String id, {
    int? precioUnitarioCentavos,
    int? cantidadMilesimas,
    required DateTime compradoEn,
    String? comercio,
    dom.UnidadCompra? unidad,
    bool quitarComercio = false,
    bool quitarUnidad = false,
  }) async {
    final actual = _existente(id);
    final nuevo = actual.marcarComprado(
      porId: _persona(),
      en: compradoEn,
      precioUnitarioCentavos: precioUnitarioCentavos,
      cantidadMilesimas: cantidadMilesimas,
      comercio: comercio,
      unidad: unidad,
      quitarComercio: quitarComercio,
      quitarUnidad: quitarUnidad,
    );
    _items[_donde(id)] = nuevo;
    return nuevo;
  }

  @override
  Future<dom.ItemLista> regresar(String id) async {
    final nuevo = _existente(id).regresarAPendiente();
    _items[_donde(id)] = nuevo;
    return nuevo;
  }

  @override
  Future<LibroCasaAlimentacion?> libroDeLaCasa() async => libroCasa;

  @override
  Future<List<CuentaPago>> cuentasDePagoCasa({String? libroId}) async =>
      List.of(cuentasPago);

  @override
  Future<bool> registrarLote({
    required String movimientoId,
    required String cuentaPagoId,
    required List<String> ids,
    required int montoEsperadoCentavos,
    required String nota,
    required DateTime fecha,
  }) async {
    if (rechazarProximoCierre != null) {
      final motivo = rechazarProximoCierre!;
      rechazarProximoCierre = null;
      throw dom.ErrorPresupuestoSimple(motivo);
    }
    if (pedirLibroEnElProximoCierre) {
      // `AL007`: el servidor no tiene libro guardado ni un único compartido.
      pedirLibroEnElProximoCierre = false;
      cierresPedidos.add(movimientoId);
      throw ErrorLibroCasaPorElegir(
        movimientoId: movimientoId,
        cuentaPagoId: cuentaPagoId,
      );
    }
    if (libroCasa == null) {
      throw const dom.ErrorPresupuestoSimple(
        'Todavía no hay un libro de la casa elegido.',
      );
    }
    if (ids.isEmpty || ids.toSet().length != ids.length) {
      throw const dom.ErrorPresupuestoSimple(
        'Indica los productos distintos de la compra.',
      );
    }
    // Las mismas reglas del servidor, en el mismo orden: todo o nada.
    var suma = 0;
    for (final id in ids) {
      final i = _items.where((x) => x.id == id).firstOrNull;
      if (i == null) {
        throw const dom.ErrorPresupuestoSimple(
          'Algún producto de la compra ya no está en la lista.',
        );
      }
      if (!i.comprado) {
        throw const dom.ErrorPresupuestoSimple(
          'Algún producto ya no está marcado como comprado.',
        );
      }
      if (i.totalCentavos == null) {
        throw const dom.ErrorPresupuestoSimple(
          'Algún producto de la compra no tiene precio.',
        );
      }
      if (i.movimientoId != null && i.movimientoId != movimientoId) {
        throw const dom.ErrorPresupuestoSimple(
          'Algún producto ya está ligado a otro gasto de Finanzas.',
        );
      }
      suma += i.totalCentavos!;
    }
    if (suma != montoEsperadoCentavos) {
      throw const dom.ErrorPresupuestoSimple(
        'Un precio de la lista cambió después de que confirmaste el total. '
        'Revisa el total y cierra la compra otra vez.',
      );
    }
    // Idempotente: el mismo movimiento no se escribe dos veces.
    if (movimientos.every((m) => m.id != movimientoId)) {
      movimientos.add(
        MovimientoLoteRegistrado(
          id: movimientoId,
          centavos: suma,
          cuentaPagoId: cuentaPagoId,
          nota: nota,
        ),
      );
    }
    for (final id in ids) {
      _items[_donde(id)] = _items[_donde(id)].conMovimiento(movimientoId);
    }
    return true;
  }

  @override
  Future<void> descartarCierre(String movimientoId) async {
    cierresDescartados.add(movimientoId);
  }

  @override
  Future<void> vincularLote(String movimientoId, List<String> ids) async {
    if (fallarProximoVinculo) {
      fallarProximoVinculo = false;
      throw StateError('Sin señal para ligar la compra.');
    }
    final mov = movimientos.where((m) => m.id == movimientoId).firstOrNull;
    if (mov == null) {
      throw const dom.ErrorPresupuestoSimple('El movimiento no existe.');
    }
    var suma = 0;
    for (final id in ids) {
      final i = _existente(id);
      if (!i.comprado || i.totalCentavos == null) {
        throw const dom.ErrorPresupuestoSimple(
          'Solo se ligan productos comprados y con precio.',
        );
      }
      if (i.movimientoId != null && i.movimientoId != movimientoId) {
        throw const dom.ErrorPresupuestoSimple(
          'Algún producto ya está en otro movimiento de Finanzas.',
        );
      }
      suma += i.totalCentavos!;
    }
    if (suma != mov.centavos) {
      throw const dom.ErrorPresupuestoSimple(
        'La suma de los productos no es el monto del movimiento: es un solo '
        'movimiento por toda la compra.',
      );
    }
    for (final id in ids) {
      _items[_donde(id)] = _items[_donde(id)].conMovimiento(movimientoId);
    }
  }
}
