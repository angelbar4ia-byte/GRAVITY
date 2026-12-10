/// Casos de uso de la conciliación del libro con el estado de cuenta (Fase 8,
/// `docs/specs/fase-8-finanzas-conciliacion-estado-cuenta.md`): rectificar el
/// límite disponible del estado (E1), movimientos pendientes de aparecer y lista
/// manual (E2) y resolver la alerta de «fuera del estado» (E3).
///
/// Los cálculos son de `finanzas_dominio`; aquí se validan permisos, se arman las
/// filas nuevas (siempre **solo agregar**) y se guardan.
///
/// - **Necesita señal** (como la captura del estado de cuenta): sin ella no se
///   guarda nada y el diálogo lo dice.
/// - **Permisos por libro (D19):** solo quien escribe en el libro de la tarjeta;
///   la cuenta maestra solo lee; en el libro de Papá cada cambio pide motivo.
/// - **Nada a la IA ni a las bocinas (D3, D6):** ningún texto de aquí lleva
///   cifras ni comercios; los errores son frases fijas.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:finanzas_dominio/finanzas_dominio.dart' as dominio;

import '../datos/repositorio.dart';
import 'servicio_finanzas.dart';

/// Lo que dice la ficha de una tarjeta sobre su estado de cuenta.
class ResumenConciliacion {
  const ResumenConciliacion({
    required this.deuda,
    required this.panorama,
    this.ultimoEstado,
    this.disponibleAjustado,
    required this.puedeConciliar,
  });

  final Deuda deuda;
  final PanoramaDeConciliacion panorama;

  /// El registro vigente del último corte.
  final EstadoDeCuenta? ultimoEstado;

  /// `LDE_aj` (referencia); `null` sin límite disponible en el último estado.
  final DisponibleAjustadoPorEstado? disponibleAjustado;

  /// La persona actual escribe en el libro de la tarjeta.
  final bool puedeConciliar;

  /// La insignia «N por revisar».
  int get porRevisar => panorama.porRevisar;
}

/// Lo que devuelve agregar un movimiento que aún no sale en el estado.
class ResultadoPendiente {
  const ResultadoPendiente({required this.registro, required this.vinculo});

  final ResultadoRegistro registro;

  /// El vínculo `en_espera` (nulo si la fecha es posterior al corte, caso en que
  /// ya es «pendiente de aparecer» sin marcar nada, o si el movimiento quedó en
  /// la cola y el vínculo no se sube todavía: caso 18).
  final VinculoEstadoCuenta? vinculo;
}

class ServicioConciliacionEstado {
  ServicioConciliacionEstado(this.base, {this.hayRed});

  final ServicioFinanzas base;

  /// Si hay red ahora (`null`: se supone que sí).
  final bool Function()? hayRed;

  DatosFinanzas get _d => base.datos;

  void _exigirSenal() {
    if (hayRed != null && !hayRed!()) throw ErrorFinanzas.necesitaConexion;
  }

  T _dominio<T>(T Function() accion) {
    try {
      return accion();
    } on ErrorConciliacion catch (e) {
      throw ErrorFinanzas(e.mensaje);
    }
  }

  /// La hora de un vínculo nuevo: nunca antes ni igual al vínculo más reciente
  /// de la tarjeta (con el reloj atrasado o dos cambios en el mismo instante, el
  /// «más reciente» seguiría siendo el anterior).
  DateTime _ahoraParaVinculos(String deudaId) {
    var ultimo = base.ahora;
    var hayMasNuevo = false;
    for (final v in _d.vinculosEstadoCuenta) {
      if (v.deudaId == deudaId && !v.registradoEn.isBefore(ultimo)) {
        ultimo = v.registradoEn;
        hayMasNuevo = true;
      }
    }
    return hayMasNuevo ? ultimo.add(const Duration(milliseconds: 1)) : ultimo;
  }

  Deuda _tarjeta(String deudaId) {
    final deuda = _d.deudas.where((d) => d.id == deudaId).firstOrNull;
    final cuenta = deuda?.cuentaPasivoId == null
        ? null
        : _d.cuenta(deuda!.cuentaPasivoId!);
    if (deuda == null || cuenta?.tipo != TipoCuenta.tarjeta) {
      throw const ErrorFinanzas('Solo una tarjeta de crédito se concilia.');
    }
    return deuda;
  }

  String _idVinculo(
    String deudaId,
    String movimientoId,
    Fecha corte,
    ResultadoVinculo r,
    ComoVinculo c,
    String? previoId,
  ) => idEstable(
    ClavesId.vinculoEstadoCuenta(
      deudaId,
      '$corte',
      movimientoId,
      r.clave,
      c.clave,
      previoId,
    ),
  );

  IdVinculo _idsDe(String deudaId) =>
      (movimientoId, corte, r, c, previo) =>
          _idVinculo(deudaId, movimientoId, corte, r, c, previo);

  // ------------------------------------------------------------- lectura

  /// Lo que la ficha de la tarjeta muestra (lectura: no exige escribir).
  ResumenConciliacion resumen(String deudaId) {
    final deuda = _tarjeta(deudaId);
    return ResumenConciliacion(
      deuda: deuda,
      panorama: panoramaDeConciliacion(_d, deudaId, hoy: base.hoy),
      ultimoEstado: _d.ultimoEstadoDeCuenta(deudaId),
      disponibleAjustado: disponibleAjustadoPorEstado(_d, deudaId),
      puedeConciliar: _puedeEscribir(deuda.libroId),
    );
  }

  bool _puedeEscribir(String libroId) {
    try {
      base.exigirEscribir(libroId);
      return true;
    } on ErrorFinanzas {
      return false;
    }
  }

  /// `true` si la persona ve la conciliación de esa tarjeta (D19): lee el libro y
  /// no es la cuenta maestra sin consulta vigente.
  bool puedeVer(String deudaId) {
    final deuda = _d.deudas.where((d) => d.id == deudaId).firstOrNull;
    return deuda != null && base.permiso(deuda.libroId).leer;
  }

  // ------------------------------------------------------------------ E1

  /// Rectifica el límite disponible del estado de cuenta del corte [corte]
  /// (por omisión, el último): **agrega** un registro nuevo con `rectifica_a`;
  /// el anterior no se toca. Es referencia: no cambia el límite de la ficha ni
  /// el disponible de D35.
  ///
  /// [confirmoCuadre]: obligatorio si el estado trae los datos del PDF y
  /// `límite − uso` difiere de lo escrito. [motivo]: en el libro de Papá (solo
  /// con el módulo conectado), 3 caracteres visibles.
  Future<EstadoDeCuenta> rectificarLimiteDisponible({
    required String deudaId,
    Fecha? corte,
    required int limiteDisponible,
    bool confirmoCuadre = false,
    String? motivo,
  }) async {
    _exigirSenal();
    final deuda = _tarjeta(deudaId);
    base.exigirEscribir(deuda.libroId);
    base.quienDe(deuda.libroId, motivo);
    final vigente = corte == null
        ? _d.ultimoEstadoDeCuenta(deudaId)
        : estadoVigenteDelCorte(_d.estadosDeCuenta, deudaId, corte);
    if (vigente == null) {
      throw const ErrorFinanzas(
        'Primero captura el estado de cuenta de ese corte.',
      );
    }
    // Más reciente que el vigente aunque el reloj del equipo vaya atrasado.
    final ahora = base.ahora.isAfter(vigente.registradoEn)
        ? base.ahora
        : vigente.registradoEn.add(const Duration(milliseconds: 1));
    final nuevo = _dominio(
      () => dominio.rectificarLimiteDisponible(
        vigente,
        limiteDisponible: limiteDisponible,
        id: idEstable(
          ClavesId.estadoCuentaRectificado(
            deudaId,
            '${vigente.fechaCorte}',
            vigente.id,
            limiteDisponible,
          ),
        ),
        registradoEn: ahora,
        confirmoCuadre: confirmoCuadre,
      ),
    );
    if (identical(nuevo, vigente)) return vigente;
    await base.repositorio.agregarEstadoDeCuenta(nuevo);
    return nuevo;
  }

  // ------------------------------------------------------------------ E2

  /// Los movimientos de la lista manual de [corte] («sin revisar»). Vacío si el
  /// periodo es desconocido (pasa [desdeManual] para ponerlo).
  List<SituacionDeMovimiento> listaManual(
    String deudaId,
    Fecha corte, {
    Fecha? desdeManual,
  }) {
    _tarjeta(deudaId);
    return listaManualDeCorte(
      _d,
      deudaId,
      corte,
      hoy: base.hoy,
      desdeManual: desdeManual,
    );
  }

  /// Concilia a mano el corte [corte]: lo de [noSalen] **no sale** en el estado
  /// y todo lo demás de la lista **sí sale** («Todo lo demás sí sale»). Guarda
  /// los vínculos y el resumen sin cifras; nada del libro cambia.
  Future<ConciliacionLista> conciliarManual({
    required String deudaId,
    required Fecha corte,
    required Set<String> noSalen,
    Fecha? desdeManual,
    String? motivo,
  }) async {
    _exigirSenal();
    final deuda = _tarjeta(deudaId);
    base.exigirEscribir(deuda.libroId);
    base.quienDe(deuda.libroId, motivo);
    if (estadoVigenteDelCorte(_d.estadosDeCuenta, deudaId, corte) == null) {
      throw const ErrorFinanzas('Ese corte no tiene estado de cuenta.');
    }
    final lista = listaManualDeCorte(
      _d,
      deudaId,
      corte,
      hoy: base.hoy,
      desdeManual: desdeManual,
    );
    if (lista.isEmpty &&
        periodoDesdeDelCorte(_d, deudaId, corte, desdeManual: desdeManual) ==
            null) {
      throw const ErrorFinanzas(
        'No se sabe desde cuándo va este estado de cuenta: captura el estado '
        'anterior o escribe la fecha de inicio.',
      );
    }
    final previo = cortesConciliadosVigentes(
      _d.cortesConciliados,
      deudaId,
    )[corte];
    final r = _dominio(
      () => conciliarListaManual(
        lista: lista,
        noSalen: noSalen,
        libroId: deuda.libroId,
        deudaId: deudaId,
        corte: corte,
        registradoPor: base.personaId,
        registradoEn: _ahoraParaVinculos(deudaId),
        idVinculo: _idsDe(deudaId),
        idCorte: idEstable(
          ClavesId.corteConciliado(
            deudaId,
            '$corte',
            ViaConciliacion.manual.clave,
            lista.length,
            0,
            previo?.id,
          ),
        ),
      ),
    );
    await _guardar(r);
    return r;
  }

  Future<void> _guardar(ConciliacionLista r) async {
    // Primero los vínculos (dependen de movimientos ya guardados), después el
    // resumen que abre la ventana del aviso.
    await base.repositorio.agregarVinculosEstadoCuenta(r.vinculos);
    await base.repositorio.agregarCorteConciliado(r.corte);
  }

  /// «Agregar un movimiento que aún no sale en este estado»: un gasto con la
  /// tarjeta con fecha anterior o igual al corte [corte] y, en el mismo lote, su
  /// vínculo `en_espera` (`marcado_por_persona`). Pasa por **todas** las reglas
  /// de siempre: permiso, reglas del libro y el límite de D35 (sin excepción:
  /// si excede lo disponible no se crea ni el movimiento ni el vínculo).
  Future<ResultadoPendiente> agregarMovimientoQueAunNoSale({
    required String deudaId,
    required Fecha corte,
    required List<LineaGasto> lineas,
    Fecha? fecha,
    String? comercio,
    String? nota,
    String? motivo,
  }) async {
    _exigirSenal();
    final deuda = _tarjeta(deudaId);
    if (estadoVigenteDelCorte(_d.estadosDeCuenta, deudaId, corte) == null) {
      throw const ErrorFinanzas('Ese corte no tiene estado de cuenta.');
    }
    final registro = await base.registrarGasto(
      libroId: deuda.libroId,
      cuentaOrigenId: deuda.cuentaPasivoId!,
      lineas: lineas,
      fecha: fecha ?? corte,
      comercio: comercio,
      nota: nota,
      motivo: motivo,
    );
    final f = fecha ?? corte;
    // Posterior al corte ya es «pendiente de aparecer» sin marcar nada; en la
    // cola, el vínculo no se sube (depende del movimiento: caso 18).
    if (f.despuesDe(corte) || registro.enCola) {
      return ResultadoPendiente(registro: registro, vinculo: null);
    }
    final vinculos = [
      for (final m in registro.movimientos)
        vinculoDePendiente(
          movimientoId: m.id,
          libroId: deuda.libroId,
          deudaId: deudaId,
          corte: corte,
          registradoPor: base.personaId,
          registradoEn: base.ahora,
          idVinculo: _idsDe(deudaId),
        ),
    ];
    await base.repositorio.agregarVinculosEstadoCuenta(vinculos);
    return ResultadoPendiente(registro: registro, vinculo: vinculos.first);
  }

  // ------------------------------------------------------------------ E3

  /// Empareja las líneas del estado (solo en memoria; las trae el lector de PDF)
  /// con el libro. Devuelve lo que se mostraría; **no guarda nada**.
  ({
    List<SituacionDeMovimiento> lista,
    List<MovimientoComparable> movimientos,
    ResultadoEmparejamiento resultado,
    Fecha desde,
  })
  emparejar({
    required String deudaId,
    required Fecha corte,
    required List<LineaEstado> lineas,
    Fecha? desdeManual,
  }) {
    _tarjeta(deudaId);
    final desde = periodoDesdeDelCorte(
      _d,
      deudaId,
      corte,
      desdeManual: desdeManual,
    );
    if (desde == null) {
      throw const ErrorFinanzas(
        'No se sabe desde cuándo va este estado de cuenta.',
      );
    }
    final lista = listaManualDeCorte(
      _d,
      deudaId,
      corte,
      hoy: base.hoy,
      desdeManual: desdeManual,
    );
    final movimientos = [for (final s in lista) s.comparable];
    return (
      lista: lista,
      movimientos: movimientos,
      resultado: emparejarEstadoDeCuenta(
        corte: corte,
        desde: desde,
        movimientos: movimientos,
        lineas: lineas,
      ),
      desde: desde,
    );
  }

  /// Guarda una conciliación con las líneas del estado ya emparejadas y
  /// revisadas por la persona. Las líneas **no se guardan**: solo los vínculos
  /// y cuántas líneas faltan en la app.
  Future<ConciliacionLista> guardarConciliacionConLineas({
    required String deudaId,
    required Fecha corte,
    required List<SituacionDeMovimiento> lista,
    required ResultadoEmparejamiento resultado,
    String? motivo,
  }) async {
    _exigirSenal();
    final deuda = _tarjeta(deudaId);
    base.exigirEscribir(deuda.libroId);
    base.quienDe(deuda.libroId, motivo);
    final previo = cortesConciliadosVigentes(
      _d.cortesConciliados,
      deudaId,
    )[corte];
    final r = conciliarConEmparejamiento(
      lista: lista,
      resultado: resultado,
      libroId: deuda.libroId,
      deudaId: deudaId,
      corte: corte,
      registradoPor: base.personaId,
      registradoEn: _ahoraParaVinculos(deudaId),
      idVinculo: _idsDe(deudaId),
      idCorte: idEstable(
        ClavesId.corteConciliado(
          deudaId,
          '$corte',
          ViaConciliacion.pdf.clave,
          lista.length,
          resultado.lineasFaltantes.length,
          previo?.id,
        ),
      ),
    );
    await _guardar(r);
    return r;
  }

  /// Cierra la alerta de [movimientoId] con [salida] (sección 6.4). Todo con
  /// confirmación de la persona; nada se borra.
  ///
  /// - [salida] `errorMio`: anula el movimiento con contraasiento; [motivo] es
  ///   el motivo de la anulación (por omisión, el primero sugerido).
  /// - [salida] `noEsDeEstaTarjeta`: registra el mismo gasto en
  ///   [cuentaNuevaId] y anula el original (solo compras).
  /// - [salida] `revisadoOk`: [nota] opcional de hasta 120 letras.
  Future<VinculoEstadoCuenta> resolver({
    required String deudaId,
    required String movimientoId,
    required SalidaDeAlerta salida,
    String? nota,
    String? motivo,
    String? cuentaNuevaId,
  }) async {
    _exigirSenal();
    final deuda = _tarjeta(deudaId);
    base.exigirEscribir(deuda.libroId);
    final resumen = this.resumen(deudaId);
    final situacion = resumen.panorama.situaciones
        .where((s) => s.movimientoId == movimientoId)
        .firstOrNull;
    if (situacion == null || !sePuedeResolver(situacion)) {
      throw const ErrorFinanzas('Ese movimiento ya no tiene nada por revisar.');
    }
    final latest = resumen.panorama.ultimoCorte?.fechaCorte;
    final corte = salida == SalidaDeAlerta.yaAparecio
        ? (latest ?? situacion.corte ?? situacion.vinculo!.fechaCorte)
        : (situacion.vinculo?.fechaCorte ?? situacion.corte ?? latest!);

    // Se valida todo antes de tocar el libro.
    final vinculo = _dominio(
      () => vinculoDeResolucion(
        situacion: situacion,
        salida: salida,
        corte: corte,
        libroId: deuda.libroId,
        deudaId: deudaId,
        vinculosDeLaTarjeta: _d.vinculosEstadoCuenta.where(
          (v) => v.deudaId == deudaId,
        ),
        registradoPor: base.personaId,
        registradoEn: _ahoraParaVinculos(deudaId),
        idVinculo: _idsDe(deudaId),
        nota: nota,
      ),
    );

    if (salida == SalidaDeAlerta.errorMio) {
      final m = (motivo == null || motivo.trim().isEmpty)
          ? motivosSugeridosDeAnulacion.first
          : motivo;
      if (!motivoDeAnulacionValido(m)) {
        throw const ErrorFinanzas(
          'Escribe el motivo de la anulación: $mensajeMotivoCorto',
        );
      }
      await base.anular(movimientoId, motivo: m);
    } else if (salida == SalidaDeAlerta.noEsDeEstaTarjeta) {
      await _moverACuenta(
        movimientoId,
        cuentaNuevaId: cuentaNuevaId,
        tarjetaId: deuda.cuentaPasivoId!,
        motivo: motivo,
      );
    }
    await base.repositorio.agregarVinculosEstadoCuenta([vinculo]);
    return vinculo;
  }

  /// «No es de esta tarjeta»: el mismo gasto en otra cuenta del libro y el
  /// original anulado con contraasiento. Primero el nuevo (si no cabe en el
  /// límite de la otra tarjeta, nada cambia).
  Future<void> _moverACuenta(
    String movimientoId, {
    required String? cuentaNuevaId,
    required String tarjetaId,
    String? motivo,
  }) async {
    final original = _d.movimientos
        .where((m) => m.id == movimientoId)
        .firstOrNull;
    if (original == null || original.tipo != TipoMovimiento.gasto) {
      throw const ErrorFinanzas(
        'Solo una compra se pasa a otra cuenta; para lo demás usa Anular.',
      );
    }
    final nueva = cuentaNuevaId == null ? null : _d.cuenta(cuentaNuevaId);
    if (nueva == null ||
        nueva.id == tarjetaId ||
        nueva.libroId != _d.cuenta(tarjetaId)?.libroId ||
        (nueva.clase != ClaseCuenta.activo &&
            nueva.clase != ClaseCuenta.pasivo)) {
      throw const ErrorFinanzas('Elige otra cuenta de este libro.');
    }
    final m = (motivo == null || motivo.trim().isEmpty)
        ? 'No era de esa tarjeta'
        : motivo;
    if (!motivoDeAnulacionValido(m)) {
      throw const ErrorFinanzas(
        'Escribe el motivo de la anulación: $mensajeMotivoCorto',
      );
    }
    await base.registrarGasto(
      libroId: nueva.libroId!,
      cuentaOrigenId: nueva.id,
      lineas: [
        LineaGasto(monto: original.monto, categoriaId: original.categoriaId),
      ],
      fecha: original.fecha,
      comercio: original.comercio,
      nota: original.nota,
      motivo: original.motivo ?? m,
    );
    await base.anular(movimientoId, motivo: m);
  }

  /// Los avisos que corresponde que existan hoy para [deudaId] (lo que el
  /// servidor calcula con vínculos): frase fija, sin cifras.
  List<AvisoDeConciliacion> avisosPendientes(String deudaId) {
    _tarjeta(deudaId);
    return avisosPendientesDeLaTarjeta(_d, deudaId, hoy: base.hoy);
  }

  /// A quién llegan los avisos de la tarjeta de [deudaId] (P-C6, respuesta del
  /// dueño del 10/dic/2026): a **todas las personas que escriben en su libro**,
  /// no solo a quien registró el movimiento (antes, solo esta última). Quién
  /// registró cada movimiento no entra en el cálculo.
  ///
  /// Es el espejo, en la app, de lo que el servidor decide al emitir (la
  /// autoridad es el servidor, con RLS): nunca incluye a un lector, a la pareja
  /// de un libro personal ni a la cuenta maestra (D19). Devuelve ids ordenados y
  /// únicos; vacío si el libro está archivado. No lleva importes ni comercios.
  List<String> destinatariosDeAvisos(String deudaId) {
    final deuda = _tarjeta(deudaId);
    final libro = _d.libro(deuda.libroId);
    if (libro == null) return const [];
    return destinatariosDeAvisoDeConciliacion(
      libro,
      hoy: base.hoy,
      // La sesión de la cuenta maestra que no es la dueña nunca escribe.
      sinEscritura: base.soloLectura ? {base.personaId} : const {},
    );
  }
}
