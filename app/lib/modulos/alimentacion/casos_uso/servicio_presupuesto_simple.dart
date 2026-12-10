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
  });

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
  const OpcionesCierreCompra({required this.libro, required this.cuentas});

  /// `null`: el dueño todavía no elige el libro de la casa.
  final LibroCasaAlimentacion? libro;
  final List<CuentaPago> cuentas;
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

  Future<VistaPresupuesto> vista(DateTime semana) async {
    _exigir(permisos.puedeVerLista);
    final lunes = dom.lunesDe(semana);
    final hoy = _ahora();
    final items = await _repo.items();
    final lista = dom.listaDeSemana(items, semana: lunes, hoy: hoy);
    ResumenPresupuesto? resumen;
    final dom.EstadoPresupuesto estado;
    var propio = false;
    if (permisos.puedeVerCifras) {
      resumen = await _repo.resumen(lunes);
      estado = resumen.estado;
      propio = (await _repo.montos()).any((m) => m.semana == lunes);
    } else {
      estado = await _repo.estado(lunes);
    }
    final puedeRegistrar = permisos.puedeMarcarComprado;
    return VistaPresupuesto(
      semana: lunes,
      esSemanaActual: lunes == dom.lunesDe(hoy),
      estado: estado,
      resumen: resumen,
      lista: lista,
      aportes: permisos.puedeVerCifras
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
      puedeQuitarMonto:
          permisos.puedeFijarMonto && propio && !lunes.isBefore(semanaDeHoy),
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

  /// Fija o reemplaza el monto desde [semana] (dueño y pareja).
  Future<void> fijarMonto(DateTime semana, int centavos) async {
    _exigir(permisos.puedeFijarMonto);
    final m = dom.MontoSemanal(semana: dom.lunesDe(semana), centavos: centavos);
    await _repo.fijarMonto(m.semana, m.centavos);
  }

  /// Quita el monto fijado en [semana]: solo hoy o una futura (la pasada ya se
  /// vio). Devuelve `false` si esa semana no tenía uno propio.
  Future<bool> quitarMonto(DateTime semana) async {
    _exigir(permisos.puedeFijarMonto);
    final lunes = dom.lunesDe(semana);
    if (lunes.isBefore(semanaDeHoy)) {
      throw const dom.ErrorPresupuestoSimple(
        'Una semana pasada no se quita: para corregirla, fija otro monto.',
      );
    }
    return _repo.quitarMonto(lunes);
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
  }) async {
    _exigir(permisos.puedeAgregar);
    final ahora = _ahora();
    final semana = semanaParaAgregar(semanaVista ?? ahora);
    final id = _nuevoId();
    // Valida con las reglas del dominio antes de ir al servidor.
    dom.ItemLista(
      id: id,
      nombre: nombre,
      cantidadMilesimas: cantidadMilesimas,
      precioUnitarioCentavos: precioUnitarioCentavos,
      semana: semana,
      agregadoPorId: personaId.isEmpty ? 'yo' : personaId,
      agregadoEn: ahora,
    );
    return _repo.agregar(
      id: id,
      nombre: nombre,
      cantidadMilesimas: cantidadMilesimas,
      precioUnitarioCentavos: precioUnitarioCentavos,
      semana: semana,
      agregadoEn: ahora,
    );
  }

  /// Edita un pendiente: dueño y pareja cualquiera; el familiar solo los suyos.
  Future<dom.ItemLista> editar(
    String id, {
    String? nombre,
    int? cantidadMilesimas,
    int? precioUnitarioCentavos,
    bool quitarPrecio = false,
  }) async {
    final item = await _item(id);
    _exigir(permisos.puedeEditar(item, personaId));
    item.editar(
      nombre: nombre,
      cantidadMilesimas: cantidadMilesimas,
      precioUnitarioCentavos: precioUnitarioCentavos,
      quitarPrecio: quitarPrecio,
    );
    return _repo.editar(
      id,
      nombre: nombre,
      cantidadMilesimas: cantidadMilesimas,
      precioUnitarioCentavos: precioUnitarioCentavos,
      quitarPrecio: quitarPrecio,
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
  }) async {
    _exigir(permisos.puedeMarcarComprado);
    final item = await _item(id);
    final ahora = _ahora();
    item.marcarComprado(
      porId: personaId.isEmpty ? 'yo' : personaId,
      en: ahora,
      precioUnitarioCentavos: precioUnitarioCentavos,
      cantidadMilesimas: cantidadMilesimas,
    );
    return _repo.marcar(
      id,
      precioUnitarioCentavos: precioUnitarioCentavos,
      cantidadMilesimas: cantidadMilesimas,
      compradoEn: ahora,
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

  /// Libro de la casa y cuentas de pago para ofrecer el cierre.
  Future<OpcionesCierreCompra> opcionesDeCierre() async {
    _exigir(permisos.puedeMarcarComprado);
    return OpcionesCierreCompra(
      libro: await _repo.libroDeLaCasa(),
      cuentas: await _repo.cuentasDePagoCasa(),
    );
  }

  /// Registra **un solo** gasto de Alimentación en el libro compartido de la
  /// casa con todo lo comprado de [semana] que aún no está en Finanzas, y liga
  /// los productos a él, **en una sola operación del servidor**
  /// (`ali_registrar_lote_simple`): o quedan el gasto y el vínculo, o nada.
  /// Solo después de que la persona confirma; nunca se llama sola al marcar
  /// comprado.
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
  }) async {
    _exigir(permisos.puedeMarcarComprado);
    if (cuentaPagoId.trim().isEmpty) {
      throw const dom.ErrorPresupuestoSimple(
        'Elige con qué cuenta se pagó la compra.',
      );
    }
    if (await _repo.libroDeLaCasa() == null) {
      throw const dom.ErrorPresupuestoSimple(
        'Todavía no hay un libro de la casa elegido. El dueño lo elige en '
        'Finanzas.',
      );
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
    final movimientoId = _nuevoId();
    final subido = await _repo.registrarLote(
      movimientoId: movimientoId,
      cuentaPagoId: cuentaPagoId,
      ids: lote.ids,
      montoEsperadoCentavos: lote.totalCentavos,
      nota:
          'Compra de la lista (${lote.productos} '
          '${lote.productos == 1 ? 'producto' : 'productos'})',
      fecha: ahora,
    );
    return ResultadoRegistroLote(
      movimientoId: movimientoId,
      productos: lote.productos,
      totalCentavos: lote.totalCentavos,
      pendienteDeSubir: !subido,
    );
  }
}
