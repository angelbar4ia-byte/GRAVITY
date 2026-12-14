/// Casos de uso del presupuesto de comida simple (D35 y D36; especificación
/// `fase-8-alimentacion-presupuesto-simple.md`).
///
/// - **Permisos** (sección 5): el servicio rechaza lo que la interfaz oculta;
///   la verdad sigue siendo el servidor (RLS, D5). La tabla de quién puede qué
///   está en `PermisosPresupuestoSimple` del dominio.
/// - **Sin culpa** (sección 6): nada de aquí bloquea agregar, editar ni marcar
///   comprado cuando la lista pasa del monto; solo se calcula el aviso.
/// - **Finanzas** (sección 4, opción B confirmada en D36): marcar comprado
///   **nunca** crea un movimiento. Registrar la compra en el libro de la casa es
///   un paso aparte que la persona confirma ([registrarCompraEnFinanzas]), que
///   el servidor cierra en UNA transacción (gasto y vínculo juntos,
///   `ali_registrar_lote_simple`) con el total que la persona vio.
/// - **D3 y D6:** ningún precio, monto ni restante sale de aquí hacia la voz ni
///   hacia la IA en la nube. Este archivo no importa nada de voz ni de
///   asistente.
library;

import 'package:alimentacion_dominio/alimentacion_dominio.dart' as dom;
import 'package:uuid/uuid.dart';

import '../../../nucleo/contratos/roles.dart';
import '../datos/modelos.dart' show CuentaPago;
import '../datos/presupuesto_simple.dart';
import 'libro_casa.dart';
import 'servicio_alimentacion.dart' show PermisoDenegado;

/// Cuenta de Alimentación que corresponde a un rol (misma idea que
/// `ali_cuenta_de`). La cuenta maestra es un coadministrador con la marca.
dom.CuentaAlimentacion cuentaAlimentacionDe(Rol rol, {bool esMaestra = false}) =>
    switch (rol) {
      Rol.dueno => dom.CuentaAlimentacion.dueno,
      Rol.coadministrador =>
        esMaestra
            ? dom.CuentaAlimentacion.maestra
            : dom.CuentaAlimentacion.pareja,
      Rol.familiar => dom.CuentaAlimentacion.familiar,
      Rol.cuidador => dom.CuentaAlimentacion.cuidador,
      Rol.casa => dom.CuentaAlimentacion.casa,
    };

/// A quién pertenece el monto que se está viendo: al **hogar** o a una persona.
class AmbitoPresupuesto {
  const AmbitoPresupuesto({required this.personaId, required this.etiqueta});

  /// `null`: el monto del hogar.
  final String? personaId;

  /// «Del hogar», «Mío» o el nombre de la persona (cuenta maestra).
  final String etiqueta;

  @override
  bool operator ==(Object other) =>
      other is AmbitoPresupuesto &&
      other.personaId == personaId &&
      other.etiqueta == etiqueta;

  @override
  int get hashCode => Object.hash(personaId, etiqueta);
}

/// Todo lo que pinta la pantalla de una semana.
class VistaPresupuesto {
  const VistaPresupuesto({
    required this.semana,
    required this.esSemanaActual,
    required this.estado,
    required this.resumen,
    required this.lista,
    required this.aportes,
    required this.nombres,
    required this.nombresDelMenu,
    required this.lote,
    required this.tieneMontoPropio,
    required this.puedeQuitarMonto,
    this.personaId,
    this.ambitos = const [],
    this.puedeFijarMontoAqui = false,
    this.esMio = false,
  });

  /// `null`: la vista del **hogar** (todo lo agregado y el monto del hogar). Si
  /// no, la de esa persona: solo lo que ella agregó y su propio monto.
  final String? personaId;

  /// El monto que se ve es el **propio** de quien usa la app.
  final bool esMio;

  /// Los montos que esta cuenta puede ver (el del hogar primero). Con uno solo,
  /// no se ofrece elegir.
  final List<AmbitoPresupuesto> ambitos;

  /// Esta cuenta puede fijar o quitar el monto que se está viendo.
  final bool puedeFijarMontoAqui;

  /// Es la vista de una persona y no la del hogar.
  bool get esDePersona => personaId != null;

  /// Lunes de la semana.
  final DateTime semana;
  final bool esSemanaActual;
  final dom.EstadoPresupuesto estado;

  /// Con cifras. `null` para quien solo ve el indicador (el familiar).
  final ResumenPresupuesto? resumen;

  /// Pendientes primero, comprados abajo, en el orden en que se agregaron.
  final List<dom.ItemEnSemana> lista;

  /// Quién agregó qué (informativo; el gasto es del hogar). Vacío sin cifras.
  final List<dom.AporteDePersona> aportes;

  /// Nombres de las personas por id.
  final Map<String, String> nombres;

  /// Claves (sin mayúsculas ni acentos) de los ingredientes del menú.
  final Set<String> nombresDelMenu;

  /// Compras de la semana por registrar en Finanzas (vacío si la cuenta no
  /// puede registrarlas).
  final dom.LotePorRegistrar lote;

  /// Esa semana tiene un monto fijado en ella (no solo heredado).
  final bool tieneMontoPropio;

  /// Se puede quitar el monto de esa semana (hoy o futura).
  final bool puedeQuitarMonto;

  bool get hayCifras => resumen != null;

  /// Umbral de «Ya casi» (puntos base del monto) del monto que se ve; 10 % si
  /// no hay cifras.
  int get umbralCercaPuntosBase =>
      resumen?.umbralCercaPuntosBase ?? dom.umbralCercaPorOmision;

  /// Hay productos pendientes o comprados en la semana.
  bool get tieneProductos => lista.isNotEmpty;

  List<dom.ItemEnSemana> get pendientes => [
    for (final e in lista)
      if (!e.item.comprado) e,
  ];
  List<dom.ItemEnSemana> get comprados => [
    for (final e in lista)
      if (e.item.comprado) e,
  ];

  /// «Ana» por id; «Alguien del hogar» si ya no está.
  String nombreDe(String personaId) =>
      nombres[personaId] ?? 'Alguien del hogar';
}

/// Cómo quedaría la lista si se agrega el producto (para el aviso amable). No
/// impide agregar.
class AvisoAlAgregar {
  const AvisoAlAgregar({
    this.simulacion,
    this.yaEnLista = false,
    this.yaEnMenu = false,
  });

  /// `null` si la cuenta no ve cifras (el familiar) o el producto no se pudo
  /// armar todavía.
  final dom.SimulacionAgregado? simulacion;

  /// Ya hay un pendiente con ese nombre.
  final bool yaEnLista;

  /// Ya está en el menú de la semana (restaría dos veces).
  final bool yaEnMenu;

  bool get pasaDelMonto => simulacion?.pasaDelMonto ?? false;
}

/// Lo que dejó el cierre de la compra.
class ResultadoRegistroLote {
  const ResultadoRegistroLote({
    required this.movimientoId,
    required this.productos,
    required this.totalCentavos,
    this.pendienteDeSubir = false,
  });
  final String movimientoId;
  final int productos;
  final int totalCentavos;

  /// `true` si el cierre quedó guardado pero el servidor todavía no lo
  /// confirma (sin señal): se registra solo cuando vuelva.
  final bool pendienteDeSubir;
}

/// Lo que se necesita para ofrecer el cierre de la compra.
class OpcionesCierreCompra {
  const OpcionesCierreCompra({
    required this.libro,
    required this.cuentas,
    this.situacion,
  });

  /// El libro con el que se cerraría: el guardado, o el único compartido del
  /// hogar. `null` si hay que elegirlo (varios) o no hay ninguno.
  final LibroCasaAlimentacion? libro;

  /// Cuentas de pago de [libro] (vacío mientras no se elija el libro).
  final List<CuentaPago> cuentas;

  /// Cómo está el libro de la casa (guardado, único, varios, ninguno).
  final SituacionLibroCasa? situacion;

  /// Hay varios libros compartidos y todavía no se eligió el de la casa.
  bool get hayQueElegirLibro => situacion?.hayQueElegir ?? false;

  /// Los libros entre los que se elige (con varios).
  List<LibroCasaAlimentacion> get librosPorElegir =>
      situacion?.opciones ?? const [];

  /// Esta cuenta puede dejar guardado el libro de la casa (dueño y pareja).
  bool get puedeGuardarLibro => situacion?.puedeElegir ?? true;

  /// El libro se guardará al cerrar esta compra (no estaba guardado todavía).
  bool get seGuardaAlCerrar =>
      situacion != null && situacion!.estado != EstadoLibroCasa.elegido;
}

class ServicioPresupuestoSimple {
  ServicioPresupuestoSimple(
    this._repo, {
    required this.permisos,
    this.personaId = '',
    DateTime Function()? ahora,
    String Function()? nuevoId,
  }) : _ahora = ahora ?? DateTime.now,
       _nuevoId = nuevoId ?? (() => const Uuid().v4());

  final RepositorioPresupuestoSimple _repo;
  final dom.PermisosPresupuestoSimple permisos;

  /// El libro de la casa de esta cuenta: leerlo, elegirlo la primera vez y
  /// cambiarlo. Es el mismo servicio que usa Ajustes de Finanzas.
  late final ServicioLibroCasa libroCasa = ServicioLibroCasa(
    _repo.libros,
    puedeElegir: permisos.puedeElegirLibroDeLaCasa,
  );

  /// Persona que usa la app ahora (para «solo lo mío»).
  final String personaId;
  final DateTime Function() _ahora;
  final String Function() _nuevoId;

  /// `false` donde todavía no hay servidor para el presupuesto.
  bool get disponible => _repo.disponible;

  /// Esta cuenta ve la lista (y, según su caso, las cifras o solo el
  /// indicador).
  bool get puedeVer => permisos.puedeVerLista;
  bool get puedeAgregar => permisos.puedeAgregar;
  bool get puedeFijarMonto => permisos.puedeFijarMonto;
  bool get puedeMarcarComprado => permisos.puedeMarcarComprado;

  /// Lunes de la semana de hoy.
  DateTime get semanaDeHoy => dom.lunesDe(_ahora());

  void _exigir(bool permitido) {
    if (!permitido) throw const PermisoDenegado();
  }

  /// Semana en que contaría un producto agregado mientras se mira [vista]:
  /// la misma si es de hoy o futura; una pasada se agrega a la de hoy.
  DateTime semanaParaAgregar(DateTime vista) {
    final lunes = dom.lunesDe(vista);
    return lunes.isBefore(semanaDeHoy) ? semanaDeHoy : lunes;
  }

  /// Historial de precios **por producto** de la lista simple (orden del dueño,
  /// 11/dic/2026; especificación, sección 18): cada producto comprado con
  /// precio, agrupado por nombre normalizado, con fecha y precio unitario. Se
  /// calcula de los renglones que esta cuenta ya puede leer; no se guarda aparte
  /// ni sale de la app. Lo ve quien ve la lista (con o sin cifras de monto).
  Future<List<dom.HistorialProducto>> historialDeProductos() async {
    _exigir(permisos.puedeVerLista);
    return dom.historialPorProducto(await _repo.items());
  }

  /// Las tiendas ya usadas en la lista (sin repetir, la más reciente primero),
  /// para ofrecerlas al capturar (orden del dueño, 11/dic/2026; especificación,
  /// sección 19). Solo nombres de tienda. Las ve quien ve la lista.
  Future<List<String>> tiendasUsadas() async {
    _exigir(permisos.puedeVerLista);
    return dom.tiendasUsadas(await _repo.items());
  }

  /// La tienda que escribió la persona, lista para mandar: `null` si la dejó
  /// vacía (nunca texto vacío) y, si es la misma que una ya usada («bodega» por
  /// «Bodega»), con esa escritura, para que el servidor —que distingue
  /// mayúsculas— no parta una tienda en dos.
  Future<String?> _tiendaParaMandar(String? escrita) async {
    final limpia = dom.tiendaOpcional(escrita);
    if (limpia == null) return null;
    return dom.tiendaCanonica(limpia, dom.tiendasUsadas(await _repo.items()));
  }

  /// Los montos que esta cuenta puede ver: el del hogar y, según la cuenta, el
  /// propio (dueño y pareja) o los de las personas que tienen uno (cuenta
  /// maestra, solo lectura). El familiar solo ve el indicador del hogar.
  Future<List<AmbitoPresupuesto>> ambitos() async {
    final r = <AmbitoPresupuesto>[
      const AmbitoPresupuesto(personaId: null, etiqueta: 'Del hogar'),
    ];
    if (!permisos.puedeVerCifras) return r;
    if (permisos.puedeFijarMonto) {
      // Dueño y pareja: «Mío». Sin saber quién es, no hay monto propio.
      if (personaId.isNotEmpty) {
        r.add(AmbitoPresupuesto(personaId: personaId, etiqueta: 'Mío'));
      }
      return r;
    }
    // Cuenta maestra: el de cada persona que tiene uno, en solo lectura.
    final nombres = await _repo.nombresDePersonas();
    final con = (await _repo.personasConMonto()).toList()
      ..sort(
        (a, b) => (nombres[a] ?? a).compareTo(nombres[b] ?? b),
      );
    for (final id in con) {
      r.add(
        AmbitoPresupuesto(
          personaId: id,
          etiqueta: nombres[id] ?? 'Alguien del hogar',
        ),
      );
    }
    return r;
  }

  /// La vista de [semana] del hogar o, con [personaId], la de esa persona
  /// (solo lo que ella agregó y su propio monto). Dueño y pareja piden la
  /// propia; la cuenta maestra, la de cualquiera; los demás, solo el hogar.
  Future<VistaPresupuesto> vista(DateTime semana, {String? personaId}) async {
    _exigir(permisos.puedeVerLista);
    if (personaId != null) {
      _exigir(permisos.puedeVerMontoDePersona(personaId, this.personaId));
    }
    final lunes = dom.lunesDe(semana);
    final hoy = _ahora();
    final todos = await _repo.items();
    final items = personaId == null
        ? todos
        : [
            for (final i in todos)
              if (i.agregadoPorId == personaId) i,
          ];
    final lista = dom.listaDeSemana(items, semana: lunes, hoy: hoy);
    ResumenPresupuesto? resumen;
    final dom.EstadoPresupuesto estado;
    var propio = false;
    if (permisos.puedeVerCifras) {
      resumen = await _repo.resumen(lunes, personaId: personaId);
      estado = resumen.estado;
      propio = (await _repo.montos(
        personaId: personaId,
      )).any((m) => m.semana == lunes);
    } else {
      estado = await _repo.estado(lunes);
    }
    // El cierre de la compra es del hogar: no se ofrece en la vista de una
    // persona (cerraría solo lo que ella agregó, y el gasto es de todos).
    final puedeRegistrar = permisos.puedeMarcarComprado && personaId == null;
    final fija = personaId == null
        ? permisos.puedeFijarMonto
        : permisos.puedeFijarMontoDePersona(personaId, this.personaId);
    return VistaPresupuesto(
      semana: lunes,
      esSemanaActual: lunes == dom.lunesDe(hoy),
      estado: estado,
      resumen: resumen,
      lista: lista,
      aportes: permisos.puedeVerCifras && personaId == null
          ? dom.aportesPorPersona([for (final e in lista) e.item])
          : const [],
      nombres: await _repo.nombresDePersonas(),
      nombresDelMenu: {
        for (final n in await _repo.nombresDelMenu(lunes))
          dom.claveDeNombre(n),
      },
      lote: dom.lotePorRegistrar([
        if (puedeRegistrar)
          for (final e in lista)
            if (e.item.comprado) e.item,
      ]),
      tieneMontoPropio: propio,
      puedeQuitarMonto: fija && propio && !lunes.isBefore(semanaDeHoy),
      personaId: personaId,
      esMio: personaId != null && personaId == this.personaId,
      ambitos: await ambitos(),
      puedeFijarMontoAqui: fija,
    );
  }

  /// El aviso de cómo quedaría la lista con el producto. Calcula con lo que ya
  /// está en [vista] (sin ir al servidor). Quien no ve cifras no recibe
  /// simulación: el familiar ve el indicador, no cuánto sobra.
  AvisoAlAgregar avisoAlAgregar(
    VistaPresupuesto vista, {
    required String nombre,
    required int? cantidadMilesimas,
    required int? precioUnitarioCentavos,
  }) {
    final clave = dom.claveDeNombre(nombre);
    final yaEnLista =
        clave.isNotEmpty &&
        dom.hayPendienteRepetido([for (final e in vista.lista) e.item], nombre);
    final yaEnMenu = clave.isNotEmpty && vista.nombresDelMenu.contains(clave);
    dom.SimulacionAgregado? simulacion;
    final resumen = vista.resumen;
    if (permisos.puedeVerAvisoConCifras &&
        resumen != null &&
        cantidadMilesimas != null) {
      try {
        final provisional = dom.ItemLista(
          id: 'vista-previa',
          nombre: nombre.trim().isEmpty ? 'Producto' : nombre,
          cantidadMilesimas: cantidadMilesimas,
          precioUnitarioCentavos: precioUnitarioCentavos,
          agregadoPorId: personaId.isEmpty ? 'yo' : personaId,
          agregadoEn: _ahora(),
          semana: semanaParaAgregar(vista.semana),
        );
        simulacion = dom.simularAgregar(
          resumen.paraSimular,
          provisional,
          umbralCercaPuntosBase: resumen.umbralCercaPuntosBase,
        );
      } on dom.ErrorPresupuestoSimple {
        simulacion = null;
      }
    }
    return AvisoAlAgregar(
      simulacion: simulacion,
      yaEnLista: yaEnLista,
      yaEnMenu: yaEnMenu,
    );
  }

  // --- Monto semanal --------------------------------------------------------

  /// Fija o reemplaza el monto desde [semana]: el del hogar (dueño y pareja) o,
  /// con [personaId], el **propio** (solo la persona misma, dueño o pareja).
  /// [umbralCercaPuntosBase] es el umbral de «Ya casi» (0 a 5,000 puntos base;
  /// 1000 = 10 %); sin él, se hereda el del monto anterior (10 % la primera
  /// vez).
  Future<void> fijarMonto(
    DateTime semana,
    int centavos, {
    String? personaId,
    int? umbralCercaPuntosBase,
  }) async {
    _exigir(_puedeFijar(personaId));
    final m = dom.MontoSemanal(
      semana: dom.lunesDe(semana),
      centavos: centavos,
      personaId: personaId,
      umbralCercaPuntosBase:
          umbralCercaPuntosBase ?? dom.umbralCercaPorOmision,
    );
    await _repo.fijarMonto(
      m.semana,
      m.centavos,
      personaId: personaId,
      umbralCercaPuntosBase: umbralCercaPuntosBase,
    );
  }

  bool _puedeFijar(String? personaId) => personaId == null
      ? permisos.puedeFijarMonto
      : permisos.puedeFijarMontoDePersona(personaId, this.personaId);

  /// Quita el monto fijado en [semana] (del hogar o el propio): solo hoy o una
  /// futura (la pasada ya se vio). Devuelve `false` si esa semana no tenía uno
  /// propio.
  Future<bool> quitarMonto(DateTime semana, {String? personaId}) async {
    _exigir(_puedeFijar(personaId));
    final lunes = dom.lunesDe(semana);
    if (lunes.isBefore(semanaDeHoy)) {
      throw const dom.ErrorPresupuestoSimple(
        'Una semana pasada no se quita: para corregirla, fija otro monto.',
      );
    }
    return _repo.quitarMonto(lunes, personaId: personaId);
  }

  // --- Lista ----------------------------------------------------------------

  Future<dom.ItemLista> _item(String id) async {
    final item = (await _repo.items()).where((i) => i.id == id).firstOrNull;
    if (item == null) {
      throw const dom.ErrorPresupuestoSimple(
        'Ese producto ya no está en la lista.',
      );
    }
    return item;
  }

  /// Agrega un producto (dueño, pareja y el familiar cuando corresponde). El
  /// gasto es del hogar: quién lo agregó es solo atribución. Nunca se bloquea
  /// por pasar del monto. [semanaVista] es la semana que se está mirando.
  Future<dom.ItemLista> agregar({
    required String nombre,
    required int cantidadMilesimas,
    int? precioUnitarioCentavos,
    DateTime? semanaVista,
    String? comercio,
    dom.UnidadCompra? unidad,
  }) async {
    _exigir(permisos.puedeAgregar);
    final ahora = _ahora();
    final semana = semanaParaAgregar(semanaVista ?? ahora);
    final id = _nuevoId();
    final tienda = await _tiendaParaMandar(comercio);
    // Valida con las reglas del dominio antes de ir al servidor.
    dom.ItemLista(
      id: id,
      nombre: nombre,
      cantidadMilesimas: cantidadMilesimas,
      precioUnitarioCentavos: precioUnitarioCentavos,
      semana: semana,
      agregadoPorId: personaId.isEmpty ? 'yo' : personaId,
      agregadoEn: ahora,
      comercio: tienda,
      unidad: unidad,
    );
    return _repo.agregar(
      id: id,
      nombre: nombre,
      cantidadMilesimas: cantidadMilesimas,
      precioUnitarioCentavos: precioUnitarioCentavos,
      semana: semana,
      agregadoEn: ahora,
      comercio: tienda,
      unidad: unidad,
    );
  }

  /// Edita un pendiente: dueño y pareja cualquiera; el familiar solo los suyos.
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
    final item = await _item(id);
    _exigir(permisos.puedeEditar(item, personaId));
    final tienda = await _tiendaParaMandar(comercio);
    item.editar(
      nombre: nombre,
      cantidadMilesimas: cantidadMilesimas,
      precioUnitarioCentavos: precioUnitarioCentavos,
      quitarPrecio: quitarPrecio,
      comercio: tienda,
      unidad: unidad,
      quitarComercio: quitarComercio,
      quitarUnidad: quitarUnidad,
    );
    return _repo.editar(
      id,
      nombre: nombre,
      cantidadMilesimas: cantidadMilesimas,
      precioUnitarioCentavos: precioUnitarioCentavos,
      quitarPrecio: quitarPrecio,
      comercio: tienda,
      unidad: unidad,
      quitarComercio: quitarComercio,
      quitarUnidad: quitarUnidad,
    );
  }

  /// Quita un pendiente de la lista (no es libro de movimientos).
  Future<bool> borrar(String id) async {
    final item = (await _repo.items()).where((i) => i.id == id).firstOrNull;
    if (item == null) return false;
    _exigir(permisos.puedeBorrar(item, personaId));
    return _repo.borrar(id);
  }

  /// Marca comprado (dueño y pareja), con lo que dice el ticket. **No** crea
  /// ningún movimiento en Finanzas: eso es [registrarCompraEnFinanzas], aparte
  /// y con confirmación.
  Future<dom.ItemLista> marcarComprado(
    String id, {
    int? precioUnitarioCentavos,
    int? cantidadMilesimas,
    String? comercio,
    dom.UnidadCompra? unidad,
    bool quitarComercio = false,
    bool quitarUnidad = false,
  }) async {
    _exigir(permisos.puedeMarcarComprado);
    final item = await _item(id);
    final ahora = _ahora();
    final tienda = await _tiendaParaMandar(comercio);
    item.marcarComprado(
      porId: personaId.isEmpty ? 'yo' : personaId,
      en: ahora,
      precioUnitarioCentavos: precioUnitarioCentavos,
      cantidadMilesimas: cantidadMilesimas,
      comercio: tienda,
      unidad: unidad,
      quitarComercio: quitarComercio,
      quitarUnidad: quitarUnidad,
    );
    return _repo.marcar(
      id,
      precioUnitarioCentavos: precioUnitarioCentavos,
      cantidadMilesimas: cantidadMilesimas,
      compradoEn: ahora,
      comercio: tienda,
      unidad: unidad,
      quitarComercio: quitarComercio,
      quitarUnidad: quitarUnidad,
    );
  }

  /// Regresa un comprado a pendiente (su costo vuelve a «por comprar»). Con
  /// movimiento en Finanzas se rechaza: se corrige allá con una anulación.
  Future<dom.ItemLista> regresar(String id) async {
    _exigir(permisos.puedeRegresarComprado);
    (await _item(id)).regresarAPendiente();
    return _repo.regresar(id);
  }

  // --- Cierre de la compra (sección 4, opción B) ---------------------------------

  /// Libro de la casa y cuentas de pago para ofrecer el cierre. Con un único
  /// libro compartido se usa ese; con varios, [OpcionesCierreCompra.libro] es
  /// `null` hasta que la persona elija (se ofrecen en
  /// [OpcionesCierreCompra.librosPorElegir] y sus cuentas con [cuentasDeLibro]).
  Future<OpcionesCierreCompra> opcionesDeCierre() async {
    _exigir(permisos.puedeMarcarComprado);
    final sit = await libroCasa.situacion();
    final libro = sit.libro;
    return OpcionesCierreCompra(
      libro: libro,
      cuentas: libro == null
          ? const []
          : await _repo.cuentasDePagoCasa(libroId: libro.id),
      situacion: sit,
    );
  }

  /// Cuentas de pago de [libroId] (un libro compartido del hogar), para ofrecer
  /// la cuenta antes de que la elección del libro quede guardada.
  Future<List<CuentaPago>> cuentasDeLibro(String libroId) async {
    _exigir(permisos.puedeMarcarComprado);
    return _repo.cuentasDePagoCasa(libroId: libroId);
  }

  /// Registra **un solo** gasto de Alimentación en el libro compartido de la
  /// casa con todo lo comprado de [semana] que aún no está en Finanzas, y liga
  /// los productos a él, **en una sola operación del servidor**
  /// (`ali_registrar_lote_simple`): o quedan el gasto y el vínculo, o nada.
  /// Solo después de que la persona confirma; nunca se llama sola al marcar
  /// comprado.
  ///
  /// [libroId] es el libro que la persona eligió cuando el hogar tiene varios
  /// libros compartidos y todavía no hay uno guardado; con uno solo o ya
  /// guardado se ignora.
  ///
  /// [reintento] es el [ErrorLibroCasaPorElegir] que lanzó un cierre anterior
  /// (el servidor respondió `AL007`: no hay libro guardado ni un único
  /// compartido). Con él, [libroId] es obligatorio: se guarda la elección con
  /// `ali_fijar_libro_casa` (dueño y pareja; sin señal no se guarda) y el
  /// cierre se repite con el **mismo** movimiento (`p_movimiento_id`) si la
  /// cuenta de pago es la misma; si la persona eligió otra cuenta, el intento
  /// anterior se deja de intentar y el cierre lleva un movimiento nuevo.
  ///
  /// [confirmado] es el lote que la persona vio en la confirmación: se manda su
  /// total como el importe esperado y, si desde entonces la lista cambió (otro
  /// equipo, otro precio), no se registra nada y se pide revisar. El id del
  /// movimiento lo genera este teléfono, así reenviar no duplica. Un rechazo
  /// permanente del servidor llega como [dom.ErrorPresupuestoSimple] con el
  /// motivo en español; sin señal el cierre queda guardado y
  /// [ResultadoRegistroLote.pendienteDeSubir] lo dice.
  Future<ResultadoRegistroLote> registrarCompraEnFinanzas({
    required DateTime semana,
    required String cuentaPagoId,
    required dom.LotePorRegistrar confirmado,
    String? libroId,
    ErrorLibroCasaPorElegir? reintento,
  }) async {
    _exigir(permisos.puedeMarcarComprado);
    if (cuentaPagoId.trim().isEmpty) {
      throw const dom.ErrorPresupuestoSimple(
        'Elige con qué cuenta se pagó la compra.',
      );
    }
    if (reintento != null) {
      // `AL007` de un cierre anterior: se guarda la elección con la función
      // (idempotente: repetir el mismo libro no escribe nada) y se repite el
      // cierre. Sin libro elegido no se manda nada.
      if (libroId == null || libroId.trim().isEmpty) {
        throw const dom.ErrorPresupuestoSimple(
          'Elige el libro de la casa: hay varios libros compartidos.',
        );
      }
      await libroCasa.cambiar(libroId);
    } else {
      // El libro de la casa: el guardado; el único compartido, que se guarda;
      // o el que la persona eligió ([libroId]) entre varios, que se guarda. Si
      // el servidor aun así dice `AL007`, se reintenta con [reintento].
      await libroCasa.usarParaLaCompra(libroId: libroId);
    }
    final lunes = dom.lunesDe(semana);
    final ahora = _ahora();
    final lote = dom.lotePorRegistrar([
      for (final e in dom.listaDeSemana(
        await _repo.items(),
        semana: lunes,
        hoy: ahora,
      ))
        if (e.item.comprado) e.item,
    ]);
    if (lote.productos == 0) {
      throw const dom.ErrorPresupuestoSimple(
        'No hay compras con precio por registrar en esta semana.',
      );
    }
    // Lo que se registra es exactamente lo que la persona confirmó.
    if (lote.totalCentavos != confirmado.totalCentavos ||
        lote.ids.toSet().length != confirmado.ids.toSet().length ||
        !lote.ids.toSet().containsAll(confirmado.ids)) {
      throw const dom.ErrorPresupuestoSimple(
        'La lista cambió después de que confirmaste el total, así que no se '
        'registró nada. Revisa la compra y ciérrala otra vez.',
      );
    }
    // El mismo movimiento del intento que dio `AL007` (idempotente en el
    // servidor y en la cola), salvo que la cuenta de pago cambió.
    final mismoMovimiento =
        reintento != null && reintento.cuentaPagoId == cuentaPagoId;
    if (reintento != null && !mismoMovimiento) {
      await _repo.descartarCierre(reintento.movimientoId);
    }
    final movimientoId = mismoMovimiento
        ? reintento.movimientoId
        : _nuevoId();
    final bool subido;
    try {
      subido = await _repo.registrarLote(
        movimientoId: movimientoId,
        cuentaPagoId: cuentaPagoId,
        ids: lote.ids,
        montoEsperadoCentavos: lote.totalCentavos,
        nota:
            'Compra de la lista (${lote.productos} '
            '${lote.productos == 1 ? 'producto' : 'productos'})',
        fecha: ahora,
      );
    } on ErrorLibroCasaPorElegir catch (e) {
      // `AL007`: se ofrecen los libros compartidos para elegir uno. Si no se
      // pudieron leer, el selector queda vacío y la hoja lo explica.
      var opciones = const <LibroCasaAlimentacion>[];
      try {
        opciones = (await libroCasa.situacion()).opciones;
      } on dom.ErrorPresupuestoSimple {
        // Sin lista: la hoja pide reintentar.
      }
      throw e.conOpciones(opciones);
    }
    return ResultadoRegistroLote(
      movimientoId: movimientoId,
      productos: lote.productos,
      totalCentavos: lote.totalCentavos,
      pendienteDeSubir: !subido,
    );
  }
}
