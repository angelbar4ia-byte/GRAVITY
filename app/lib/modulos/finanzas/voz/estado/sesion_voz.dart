/// La sesión de «Registrar por voz»: un `Notifier` **efímero** (spec fase-8
/// registro por voz, 3.2, 3.3 y 5.2). Vive solo mientras la pantalla esté
/// abierta (`autoDispose`), no se restaura y no escribe nada en ningún
/// registro. El texto dictado se usa y solo queda en pantalla (burbuja «Tú»),
/// que se descarta al salir.
///
/// Todo `toString` está redactado (S2).
library;

import 'dart:async';

import 'package:finanzas_dominio/finanzas_dominio.dart'
    hide
        Semaforo,
        formatearCentavos,
        TipoLibro,
        VisibilidadLibro,
        puntosBaseEnCien;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../diseno/proveedores.dart' show relojProvider;
import '../../../../nucleo/conectividad/conectividad.dart' show hayRedProvider;
import '../../casos_uso/servicio_finanzas.dart';
import '../../datos/repositorio.dart' show ErrorFinanzas;
import '../../datos/transferencias.dart'
    show
        PropuestaRechazada,
        PropuestaTransferencia,
        ResultadoPropuesta,
        RutaTransferencia;
import '../../estado/proveedores_transferencias.dart'
    show repositorioTransferenciasProvider;
import '../../estado/proveedores.dart';
import '../casos_uso/registrar_lote_voz.dart';
import 'avisos_app_voz.dart';
import '../reconocedor/reconocedor_voz.dart';
import 'contexto_voz.dart';
import 'proveedores_voz.dart';

/// En qué está la pantalla (3.2). «Confirmando», «Preguntando» y «Editando» se
/// deducen de la conversación y de la hoja de edición.
enum FaseVoz {
  sinComprobar,
  reposo,
  pidiendoPermiso,
  escuchando,
  procesando,
  guardando,
}

/// Lo que se dibuja en la línea de tiempo (lo más nuevo abajo).
sealed class ItemLinea {
  const ItemLinea();
}

/// Burbuja «Tú»: solo en pantalla.
class ItemTu extends ItemLinea {
  const ItemTu(this.texto);
  final String texto;
  @override
  String toString() => 'ItemTu';
}

/// Una frase fija de la app (avisos de un turno).
class ItemAviso extends ItemLinea {
  const ItemAviso(this.aviso);
  final AvisoDeTurno aviso;
  @override
  String toString() => 'ItemAviso(${aviso.name})';
}

/// «¿Quieres crear ese libro?»: la frase nombró un libro que no existe. Solo
/// el hecho; el nombre dicho no se guarda. No crea nada.
class ItemCrearLibro extends ItemLinea {
  const ItemCrearLibro(this.nombre);

  /// El nombre limpio que dictó la persona (solo para la pregunta).
  final String nombre;
  @override
  String toString() => 'ItemCrearLibro';
}

enum ResultadoLibroNuevo { creado, sinConexion, fallo }

/// Lo que pasó al confirmar «Crear»: se creó, no había señal o no se pudo.
/// Sin detalles del servidor.
class ItemLibroNuevo extends ItemLinea {
  const ItemLibroNuevo(this.resultado, this.nombre, this.parejaNombre);
  final ResultadoLibroNuevo resultado;
  final String nombre;
  final String? parejaNombre;
  @override
  String toString() => 'ItemLibroNuevo(${resultado.name})';
}

/// Un error del reconocedor, solo como código (7.3).
class ItemErrorVoz extends ItemLinea {
  const ItemErrorVoz(this.codigo);
  final CodigoErrorVoz codigo;
  @override
  String toString() => 'ItemErrorVoz(${codigo.name})';
}

/// El micrófono se apagó por silencio.
class ItemSilencio extends ItemLinea {
  const ItemSilencio();
  @override
  String toString() => 'ItemSilencio';
}

/// Las tarjetas que salieron de una frase (por id de borrador).
class ItemTarjetas extends ItemLinea {
  const ItemTarjetas(this.ids);
  final List<String> ids;
  @override
  String toString() => 'ItemTarjetas(${ids.length})';
}

/// Las tarjetas de traspaso (depósito, retiro, transferencia, pago de tarjeta,
/// propuesta) que salieron de una frase (por id).
class ItemTarjetasTraspaso extends ItemLinea {
  const ItemTarjetasTraspaso(this.ids);
  final List<String> ids;
  @override
  String toString() => 'ItemTarjetasTraspaso(${ids.length})';
}

/// Una propuesta de transferencia ya enviada: la persona que la recibe la
/// confirma. Solo el hecho, sin cifras.
class ItemPropuestaEnviada extends ItemLinea {
  const ItemPropuestaEnviada();
  @override
  String toString() => 'ItemPropuestaEnviada';
}

/// Una propuesta de transferencia que quedó en la cola sin conexión (no había
/// señal): se enviará al volver la red, una sola vez. Sin cifras.
class ItemPropuestaEnCola extends ItemLinea {
  const ItemPropuestaEnCola();
  @override
  String toString() => 'ItemPropuestaEnCola';
}

/// Lo guardado, plegado en una línea.
class ItemGuardado extends ItemLinea {
  const ItemGuardado(
    this.cantidad, {
    required this.enCola,
    this.deshecho = false,
    this.vinculados = 0,
    this.sinVincular = 0,
  });
  final int cantidad;
  final bool enCola;
  final bool deshecho;

  /// Pagos fijos marcados como cumplidos junto con este guardado.
  final int vinculados;

  /// Pagos fijos que la persona pidió vincular y no se pudieron (en cola, o
  /// falló): el gasto sí quedó guardado.
  final int sinVincular;
  @override
  String toString() => 'ItemGuardado($cantidad)';
}

/// Un pago fijo que se marcó cumplido al guardar (para poder deshacerlo).
class VinculoHecho {
  const VinculoHecho(this.libroId, this.vencimiento);
  final String libroId;
  final Vencimiento vencimiento;
  @override
  String toString() => 'VinculoHecho';
}

const _noSet = Object();

class EstadoSesionVoz {
  const EstadoSesionVoz({
    this.fase = FaseVoz.sinComprobar,
    this.puerta,
    this.conversacion,
    this.items = const [],
    this.parcial = '',
    this.escribiendo = false,
    this.ocultarLoDicho = false,
    this.fallosSeguidos = 0,
    this.sinLibro = false,
    this.loteGuardado,
    this.guardados = 0,
    this.anulacionPropuesta,
    this.montoNoSoportado,
    this.error,
    this.errores = 0,
    this.codigoDeError,
    this.vincular = const {},
    this.fechasDichas = const {},
    this.vinculados = const [],
    this.avisoMostrado = false,
    this.fechasConfirmadas = const {},
    this.pedidosDeToqueGuardar = 0,
    this.pedidosDeToqueConfirmar = 0,
    this.pedidosDeToqueDeshacer = 0,
  });

  /// Cuántas veces la voz pidió «toca Confirmar» en una tarjeta de traspaso.
  final int pedidosDeToqueConfirmar;

  /// «Deshacer» dicho: sube cada vez; la pantalla lleva el foco al botón
  /// «Deshacer» (no anula: el contraasiento exige el toque).
  final int pedidosDeToqueDeshacer;

  /// Cuántas veces la voz pidió «toca Guardar» (la pantalla lleva el foco al
  /// botón). La voz nunca guarda sola.
  final int pedidosDeToqueGuardar;

  final FaseVoz fase;

  /// Tarjetas (ids) cuyo pago fijo la persona **confirmó** vincular.
  final Set<String> vincular;

  /// Tarjetas (id) que se registrarán en esta semana, con la fecha dictada
  /// (va en la nota). Confirmado por la persona.
  final Map<String, Fecha> fechasDichas;

  /// Tarjetas (id) con una fecha en semana cerrada que la persona confirmó
  /// con «Guardar con la fecha dicha» (vale solo para esa fecha).
  final Map<String, Fecha> fechasConfirmadas;

  /// El aviso de «lo puede oír quien esté cerca» ya se mostró completo en esta
  /// sesión (se queda completo hasta que se cierre la pantalla).
  final bool avisoMostrado;

  /// Pagos fijos vinculados en el último guardado.
  final List<VinculoHecho> vinculados;
  final ResultadoPuerta? puerta;
  final Conversacion? conversacion;
  final List<ItemLinea> items;

  /// Lo que va entendiendo el reconocedor (solo en pantalla).
  final String parcial;

  /// El dock muestra el campo para escribir la frase.
  final bool escribiendo;
  final bool ocultarLoDicho;
  final int fallosSeguidos;

  /// No hay un libro donde registrar.
  final bool sinLibro;

  /// Lo último guardado (para «Guardado · Deshacer»).
  final ResultadoRegistro? loteGuardado;

  /// Cuántos lotes se han guardado (la pantalla avisa al subir).
  final int guardados;

  /// Id del movimiento cuya anulación se propuso («borra el último gasto»).
  final String? anulacionPropuesta;
  final int? montoNoSoportado;

  /// Último error al guardar (la pantalla lo muestra con `avisarError`).
  final Object? error;
  final int errores;

  /// Último error del reconocedor, como código.
  final CodigoErrorVoz? codigoDeError;

  bool get ocupado =>
      fase == FaseVoz.guardando || fase == FaseVoz.pidiendoPermiso;

  EstadoSesionVoz copiar({
    FaseVoz? fase,
    ResultadoPuerta? puerta,
    Conversacion? conversacion,
    List<ItemLinea>? items,
    String? parcial,
    bool? escribiendo,
    bool? ocultarLoDicho,
    int? fallosSeguidos,
    bool? sinLibro,
    ResultadoRegistro? loteGuardado,
    int? guardados,
    Object? anulacionPropuesta = _noSet,
    Object? montoNoSoportado = _noSet,
    Object? error = _noSet,
    int? errores,
    Object? codigoDeError = _noSet,
    Set<String>? vincular,
    Map<String, Fecha>? fechasDichas,
    List<VinculoHecho>? vinculados,
    bool? avisoMostrado,
    Map<String, Fecha>? fechasConfirmadas,
    int? pedidosDeToqueGuardar,
    int? pedidosDeToqueConfirmar,
    int? pedidosDeToqueDeshacer,
  }) => EstadoSesionVoz(
    pedidosDeToqueConfirmar:
        pedidosDeToqueConfirmar ?? this.pedidosDeToqueConfirmar,
    pedidosDeToqueDeshacer:
        pedidosDeToqueDeshacer ?? this.pedidosDeToqueDeshacer,
    pedidosDeToqueGuardar: pedidosDeToqueGuardar ?? this.pedidosDeToqueGuardar,
    fechasConfirmadas: fechasConfirmadas ?? this.fechasConfirmadas,
    avisoMostrado: avisoMostrado ?? this.avisoMostrado,
    vincular: vincular ?? this.vincular,
    fechasDichas: fechasDichas ?? this.fechasDichas,
    vinculados: vinculados ?? this.vinculados,
    fase: fase ?? this.fase,
    puerta: puerta ?? this.puerta,
    conversacion: conversacion ?? this.conversacion,
    items: items ?? this.items,
    parcial: parcial ?? this.parcial,
    escribiendo: escribiendo ?? this.escribiendo,
    ocultarLoDicho: ocultarLoDicho ?? this.ocultarLoDicho,
    fallosSeguidos: fallosSeguidos ?? this.fallosSeguidos,
    sinLibro: sinLibro ?? this.sinLibro,
    loteGuardado: loteGuardado ?? this.loteGuardado,
    guardados: guardados ?? this.guardados,
    anulacionPropuesta: identical(anulacionPropuesta, _noSet)
        ? this.anulacionPropuesta
        : anulacionPropuesta as String?,
    montoNoSoportado: identical(montoNoSoportado, _noSet)
        ? this.montoNoSoportado
        : montoNoSoportado as int?,
    error: identical(error, _noSet) ? this.error : error,
    errores: errores ?? this.errores,
    codigoDeError: identical(codigoDeError, _noSet)
        ? this.codigoDeError
        : codigoDeError as CodigoErrorVoz?,
  );

  @override
  String toString() =>
      'EstadoSesionVoz(${fase.name}, ${items.length} elementos)';
}

/// Motivo de la anulación propuesta por voz.
const motivoAnulacionPorVoz = 'Anulado desde Registrar por voz';

final sesionVozProvider =
    NotifierProvider.autoDispose<SesionVoz, EstadoSesionVoz>(SesionVoz.new);

class SesionVoz extends Notifier<EstadoSesionVoz> {
  StreamSubscription<EventoVoz>? _suscripcion;
  Timer? _silencio;
  bool _escuchando = false;
  int _rearmesSinEventos = 0;
  ContextoFinanzas? _c;

  @override
  EstadoSesionVoz build() {
    ref.onDispose(() {
      _escuchando = false;
      _silencio?.cancel();
      _suscripcion?.cancel();
    });
    return const EstadoSesionVoz();
  }

  ReconocedorVoz get _reconocedor => ref.read(reconocedorVozProvider);

  ContextoFinanzas? get _contexto =>
      ref.read(contextoFinanzasProvider).value ?? _c;

  // ------------------------------------------------------------- arranque

  /// Comprueba la puerta del micrófono (no pide permisos) y arma el contexto.
  /// Se llama al abrir y al volver a la pantalla.
  Future<void> iniciar(ContextoFinanzas c) async {
    _c = c;
    final repo = ref.read(repositorioFinanzasProvider).actual;
    final contextoVoz = contextoDeVozDesde(
      c,
      personasDePapa: repo == null ? const {} : titularesRepresentados(repo.datos),
      generadorDeIds: ref.read(servicioFinanzasProvider).nuevoId,
    );
    final sinLibro = contextoVoz.libros.isEmpty;
    final previa = state.conversacion;
    final puerta = await _reconocedor.comprobar();
    state = state.copiar(
      puerta: puerta,
      sinLibro: sinLibro,
      conversacion: previa ?? Conversacion.nueva(contextoVoz),
      fase: state.fase == FaseVoz.sinComprobar ? FaseVoz.reposo : state.fase,
      // Sin micrófono, la pantalla sirve escribiendo.
      escribiendo: state.escribiendo || !puerta.ofreceMicrofono,
    );
  }

  // ----------------------------------------------------------- micrófono

  Future<void> tocarMicrofono() async {
    if (state.fase == FaseVoz.escuchando) {
      await detenerEscucha();
      return;
    }
    if (state.ocupado || state.puerta == null || state.sinLibro) return;
    if (!state.puerta!.ofreceMicrofono) return;
    state = state.copiar(
      fase: FaseVoz.pidiendoPermiso,
      codigoDeError: null,
    );
    final puerta = await _reconocedor.prepararParaEscuchar();
    if (!puerta.ofreceMicrofono) {
      state = state.copiar(
        puerta: puerta,
        fase: FaseVoz.reposo,
        escribiendo: true,
      );
      return;
    }
    state = state.copiar(puerta: puerta, fase: FaseVoz.escuchando, parcial: '');
    _escuchando = true;
    _rearmesSinEventos = 0;
    _armarSilencio();
    _escucharUnaVez();
  }

  void _escucharUnaVez() {
    _suscripcion?.cancel();
    var hubo = false;
    _suscripcion = _reconocedor.escuchar().listen(
      (e) {
        hubo = true;
        _rearmesSinEventos = 0;
        _alEvento(e);
      },
      onDone: () {
        if (!_escuchando) return;
        if (!hubo && ++_rearmesSinEventos > 5) {
          _apagarPorError(CodigoErrorVoz.desconocido);
          return;
        }
        // Modo continuo: se re-arma solo tras cada frase.
        _escucharUnaVez();
      },
    );
  }

  void _alEvento(EventoVoz e) {
    switch (e) {
      case VozParcial(:final texto):
        _armarSilencio();
        state = state.copiar(parcial: texto);
      case VozFinal(:final texto):
        _armarSilencio();
        state = state.copiar(parcial: '');
        if (texto.trim().isNotEmpty) decir(texto);
      case VozError(:final codigo):
        switch (codigo) {
          // Silencio del reconocedor: se sigue escuchando hasta el tiempo.
          case CodigoErrorVoz.noEntendi || CodigoErrorVoz.tiempo:
            break;
          case CodigoErrorVoz.sinModeloLocal:
            _apagarPorError(codigo, puerta: PuertaVoz.sinModeloLocal);
          case CodigoErrorVoz.sinPermiso:
            _apagarPorError(codigo, puerta: PuertaVoz.sinPermiso);
          default:
            _apagarPorError(codigo);
        }
    }
  }

  void _apagarPorError(CodigoErrorVoz codigo, {PuertaVoz? puerta}) {
    _escuchando = false;
    _silencio?.cancel();
    _suscripcion?.cancel();
    unawaited(_reconocedor.detener());
    state = state.copiar(
      fase: FaseVoz.reposo,
      parcial: '',
      codigoDeError: codigo,
      puerta: puerta == null
          ? state.puerta
          : ResultadoPuerta(
              puerta,
              puerta == PuertaVoz.sinModeloLocal
                  ? MotivoSinModelo.salioDelModoLocal
                  : null,
            ),
      escribiendo: true,
      fallosSeguidos: state.fallosSeguidos + 1,
      items: [...state.items, ItemErrorVoz(codigo)],
    );
  }

  void _armarSilencio() {
    _silencio?.cancel();
    _silencio = Timer(ref.read(silencioMaximoVozProvider), () {
      if (!_escuchando) return;
      detenerEscucha();
      state = state.copiar(items: [...state.items, const ItemSilencio()]);
    });
  }

  Future<void> detenerEscucha() async {
    _escuchando = false;
    _silencio?.cancel();
    try {
      await _reconocedor.detener();
    } catch (_) {}
    await _suscripcion?.cancel();
    _suscripcion = null;
    if (!ref.mounted) return;
    if (state.fase == FaseVoz.escuchando) {
      state = state.copiar(fase: FaseVoz.reposo, parcial: '');
    }
  }

  /// La app pasó a segundo plano (`paused`/`inactive`): el micrófono se apaga
  /// al instante y **no** se reanuda solo al volver (V-A2). Si no se estaba
  /// escuchando no hace nada (por ejemplo, durante el diálogo del permiso).
  Future<void> detenerPorSegundoPlano() async {
    if (!ref.mounted) return;
    if (!_escuchando && state.fase != FaseVoz.escuchando) return;
    await detenerEscucha();
  }

  // --------------------------------------------------------------- turnos

  void alternarEscribir() =>
      state = state.copiar(escribiendo: !state.escribiendo);

  void alternarOcultarLoDicho() =>
      state = state.copiar(ocultarLoDicho: !state.ocultarLoDicho);

  /// Un turno: la persona dijo o escribió [texto]. Se usa y se descarta (solo
  /// queda la burbuja «Tú» en pantalla).
  void decir(String texto) {
    final conv = state.conversacion;
    if (conv == null || state.fase == FaseVoz.guardando) return;
    final antes = {for (final b in conv.borradores) b.id};
    final antesTraspasos = {for (final b in conv.traspasos) b.id};
    final r = conv.decir(texto);
    var nueva = _revisar(r.estado);
    final items = [...state.items, ItemTu(texto)];
    final nuevos = [
      for (final b in nueva.borradores)
        if (!antes.contains(b.id)) b.id,
    ];
    if (nuevos.isNotEmpty) items.add(ItemTarjetas(nuevos));
    final nuevosTraspasos = [
      for (final b in nueva.traspasos)
        if (!antesTraspasos.contains(b.id)) b.id,
    ];
    if (nuevosTraspasos.isNotEmpty) {
      items.add(ItemTarjetasTraspaso(nuevosTraspasos));
    }
    for (final a in r.avisos) {
      items.add(ItemAviso(a));
    }
    final nombreLibro = r.libroNuevo;
    if (nombreLibro != null) items.add(ItemCrearLibro(nombreLibro));
    final fallo =
        nuevos.isEmpty &&
        nuevosTraspasos.isEmpty &&
        r.accion == AccionDeTurno.ninguna &&
        (r.avisos.contains(AvisoDeTurno.noEntendi) ||
            r.avisos.contains(AvisoDeTurno.respuestaNoEntendida));
    state = state.copiar(
      conversacion: nueva,
      items: items,
      fallosSeguidos: fallo ? state.fallosSeguidos + 1 : 0,
      montoNoSoportado: r.montoNoSoportado,
      anulacionPropuesta: r.accion == AccionDeTurno.proponerAnularUltimo
          ? r.movimientoAAnular
          : null,
    );
    switch (r.accion) {
      case AccionDeTurno.enfocarGuardar:
        // «Guardar» dicho no guarda: el foco va al botón y se espera el toque.
        state = state.copiar(pedidosDeToqueGuardar: state.pedidosDeToqueGuardar + 1);
      case AccionDeTurno.enfocarConfirmar:
        // Igual que «guardar»: la voz no confirma un traspaso, solo lleva el
        // foco al botón «Confirmar».
        state = state.copiar(
          pedidosDeToqueConfirmar: state.pedidosDeToqueConfirmar + 1,
        );
      case AccionDeTurno.cancelar:
        cancelarTodo();
      case AccionDeTurno.enfocarDeshacer:
        // Igual que «guardar»: la voz no escribe el contraasiento, solo lleva
        // el foco al botón «Deshacer».
        state = state.copiar(
          pedidosDeToqueDeshacer: state.pedidosDeToqueDeshacer + 1,
        );
      case AccionDeTurno.proponerAnularUltimo:
      case AccionDeTurno.ninguna:
        break;
    }
  }

  /// Contesta con un botón de la pregunta pendiente.
  void elegir(PreguntaPendiente pregunta, String opcionId) {
    final conv = state.conversacion;
    if (conv == null) return;
    state = state.copiar(
      conversacion: _revisar(conv.elegir(pregunta, opcionId)),
      fallosSeguidos: 0,
    );
  }

  /// Contesta con un botón la pregunta de una tarjeta de traspaso. «Me lo
  /// depositaron» la convierte en un ingreso extra (flujo existente).
  void elegirTraspaso(
    String traspasoId,
    PreguntaDeTraspaso pregunta,
    String opcionId,
  ) {
    final conv = state.conversacion;
    if (conv == null) return;
    final antes = {for (final b in conv.borradores) b.id};
    final nueva = _revisar(conv.elegirTraspaso(traspasoId, pregunta, opcionId));
    final nuevos = [
      for (final b in nueva.borradores)
        if (!antes.contains(b.id)) b.id,
    ];
    state = state.copiar(
      conversacion: nueva,
      fallosSeguidos: 0,
      items: nuevos.isEmpty
          ? null
          : [...state.items, ItemTarjetas(nuevos)],
    );
  }

  /// Descarta una tarjeta de traspaso.
  void quitarTraspaso(String id) {
    final conv = state.conversacion;
    if (conv == null) return;
    state = state.copiar(conversacion: _revisar(conv.quitarTraspaso(id)));
  }

  /// **Un toque**: confirma el traspaso [id]. Nada lo confirma por voz (D8).
  ///
  /// - Depósito, retiro, entre cuentas y pago de tarjeta: un movimiento del
  ///   libro con `via = voz`. El límite de la tarjeta (D35) lo revisa el
  ///   repositorio igual que en el registro manual.
  /// - Entre personas: **solo propone** (`fin_proponer_transferencia`); quien
  ///   la recibe la confirma. No mueve dinero. Sin señal se guarda en la cola
  ///   sin conexión con su id y su fecha, y se envía al volver la red sin
  ///   duplicarse; un rechazo definitivo del servidor llega como error.
  Future<void> confirmarTraspaso(String id) async {
    final conv = state.conversacion;
    if (conv == null || state.fase == FaseVoz.guardando) return;
    if (!conv.puedeConfirmarTraspaso(id)) return;
    final b = conv.traspasos.firstWhere((x) => x.id == id);
    final estabaEscuchando = state.fase == FaseVoz.escuchando;
    state = state.copiar(fase: FaseVoz.guardando, error: null);
    try {
      ResultadoRegistro? r;
      ResultadoPropuesta? propuesta;
      if (b.esPropuesta) {
        // El id (el de la tarjeta, un UUID) y la fecha se fijaron al armarla:
        // un doble toque o un reintento mandan lo MISMO (el servidor es
        // idempotente por `p_id`). Sin señal queda en la cola sin conexión.
        propuesta = await ref
            .read(repositorioTransferenciasProvider)
            .enviarPropuesta(
              PropuestaTransferencia(
                id: b.id,
                ruta: RutaTransferencia.desdeCodigo(b.ruta!.codigo)!,
                cuentaOrigenId: b.origen.valor!,
                destinoPersonaId: b.destinoPersonaId,
                montoCentavos: b.monto.valor!,
                fecha: b.fecha,
                subcuentaId: b.subcuentaId,
              ),
              intentarYa: ref.read(hayRedProvider),
            );
      } else {
        r = await ref
            .read(servicioFinanzasProvider)
            .registrarMovimiento(
              tipo: b.tipoDeMovimiento!,
              cuentaOrigenId: b.origen.valor!,
              cuentaDestinoId: b.destino.valor!,
              monto: b.monto.valor!,
              fecha: b.fecha,
              via: ViaCaptura.voz,
              id: b.id,
            );
      }
      if (!ref.mounted) return;
      final actual = state.conversacion ?? conv;
      state = state.copiar(
        fase: estabaEscuchando ? FaseVoz.escuchando : FaseVoz.reposo,
        conversacion: _revisar(actual.traspasoConfirmado(id)),
        loteGuardado: r,
        guardados: r == null ? null : state.guardados + 1,
        items: [
          ...state.items,
          if (propuesta != null && propuesta.enCola)
            const ItemPropuestaEnCola()
          else if (propuesta != null)
            const ItemPropuestaEnviada()
          else
            ItemGuardado(1, enCola: r!.enCola),
        ],
        fallosSeguidos: 0,
      );
    } catch (e) {
      if (!ref.mounted) return;
      // Un rechazo definitivo del servidor ya salió de la cola: la tarjeta se
      // quita (volver a proponer arma otra, con otro id) y se avisa.
      final actual = state.conversacion ?? conv;
      state = state.copiar(
        fase: estabaEscuchando ? FaseVoz.escuchando : FaseVoz.reposo,
        conversacion: e is PropuestaRechazada
            ? _revisar(actual.quitarTraspaso(id))
            : null,
        error: e,
        errores: state.errores + 1,
      );
    }
  }

  /// Cambia un campo con un selector (un toque, 3.3 punto 6).
  void editar(
    String borradorId,
    BorradorMovimiento Function(BorradorMovimiento) cambio,
  ) {
    final conv = state.conversacion;
    if (conv == null) return;
    final nueva = _revisar(conv.editar(borradorId, cambio));
    var dichas = state.fechasDichas;
    final hoy = _contexto?.hoy;
    final b = nueva.borradores.where((x) => x.id == borradorId).firstOrNull;
    if (hoy != null &&
        b != null &&
        dichas.containsKey(borradorId) &&
        fechaDelBorrador(b, hoy) != hoy) {
      // La fecha se cambió a mano: la nota «Fecha dicha» ya no corresponde.
      dichas = {...dichas}..remove(borradorId);
    }
    state = state.copiar(conversacion: nueva, fechasDichas: dichas);
  }

  void quitar(String borradorId) {
    final conv = state.conversacion;
    if (conv == null) return;
    state = state.copiar(
      conversacion: _revisar(conv.quitar(borradorId)),
      vincular: {...state.vincular}..remove(borradorId),
      fechasDichas: {...state.fechasDichas}..remove(borradorId),
      fechasConfirmadas: {...state.fechasConfirmadas}..remove(borradorId),
    );
  }

  /// «No» a «¿Quieres crear ese libro?»: se quita la pregunta.
  void descartarPreguntaDeLibro() {
    state = state.copiar(
      items: [
        for (final i in state.items)
          if (i is! ItemCrearLibro) i,
      ],
    );
  }

  bool _creandoLibro = false;

  /// «Crear»: la persona confirmó crear el libro compartido con su pareja.
  /// Una sola llamada a `crearLibroCompartido`; sin señal no se crea y se
  /// avisa (no se encola). Nada de lo dictado se guarda con esto.
  Future<void> crearLibroNuevo(ItemCrearLibro item) async {
    final c = _contexto;
    if (c == null || _creandoLibro) return;
    final propuesta = propuestaDeLibroNuevo(c, item.nombre);
    if (!propuesta.sePuedeCrear) return;
    _creandoLibro = true;
    ResultadoLibroNuevo resultado;
    try {
      await ref.read(servicioFinanzasProvider).crearLibroCompartido(
        propuesta.nombre,
        [propuesta.parejaId!],
      );
      resultado = ResultadoLibroNuevo.creado;
    } on ErrorFinanzas catch (e) {
      resultado = e.sinConexion
          ? ResultadoLibroNuevo.sinConexion
          : ResultadoLibroNuevo.fallo;
    } catch (_) {
      resultado = ResultadoLibroNuevo.fallo;
    } finally {
      _creandoLibro = false;
    }
    state = state.copiar(
      items: [
        for (final i in state.items)
          if (identical(i, item))
            ItemLibroNuevo(resultado, item.nombre, propuesta.parejaNombre)
          else
            i,
      ],
    );
  }

  void marcarAvisoMostrado() {
    if (!state.avisoMostrado) state = state.copiar(avisoMostrado: true);
  }

  /// La persona confirma (o retira) vincular el gasto con su pago fijo. Nunca
  /// se vincula sin este toque.
  void alternarVincular(String borradorId) {
    final nuevo = {...state.vincular};
    if (!nuevo.add(borradorId)) nuevo.remove(borradorId);
    state = state.copiar(vincular: nuevo);
  }

  /// «Guardar con la fecha dicha»: la persona confirma la fecha que cae en
  /// una semana cerrada. Nunca se elige sola.
  void confirmarFechaDicha(String borradorId) {
    final conv = state.conversacion;
    final c = _contexto;
    if (conv == null || c == null) return;
    final b = conv.borradores.where((x) => x.id == borradorId).firstOrNull;
    if (b == null) return;
    state = state.copiar(
      fechasConfirmadas: {
        ...state.fechasConfirmadas,
        borradorId: fechaDelBorrador(b, c.hoy),
      },
    );
  }

  /// Retira la elección de fecha para decidir otra vez.
  void cambiarEleccionDeFecha(String borradorId) {
    if (state.fechasDichas.containsKey(borradorId)) {
      volverALaFechaDicha(borradorId);
    }
    state = state.copiar(
      fechasConfirmadas: {...state.fechasConfirmadas}..remove(borradorId),
    );
  }

  /// Tarjetas con fecha en semana cerrada sin confirmar (no se puede guardar).
  List<String> fechasPorConfirmar() {
    final conv = state.conversacion;
    final c = _contexto;
    if (conv == null || c == null) return const [];
    return borradoresConFechaPorConfirmar(
      c.datos,
      conv.borradores,
      c.hoy,
      confirmadas: state.fechasConfirmadas,
      pasadasAHoy: state.fechasDichas.keys.toSet(),
    );
  }

  /// «Registrar en esta semana»: la tarjeta pasa a la fecha de hoy y la fecha
  /// dictada queda en la nota. Lo pide la persona con un botón.
  void registrarEnEstaSemana(String borradorId) {
    final conv = state.conversacion;
    final c = _contexto;
    if (conv == null || c == null) return;
    final b = conv.borradores.where((x) => x.id == borradorId).firstOrNull;
    if (b == null) return;
    final dicha = fechaDelBorrador(b, c.hoy);
    state = state.copiar(
      conversacion: _revisar(
        conv.editar(
          borradorId,
          (x) => x.copiar(fecha: CampoVoz<Fecha>(valor: c.hoy)),
        ),
      ),
      fechasDichas: {...state.fechasDichas, borradorId: dicha},
    );
  }

  /// Vuelve a la fecha dictada (se queda en la semana cerrada).
  void volverALaFechaDicha(String borradorId) {
    final conv = state.conversacion;
    final dicha = state.fechasDichas[borradorId];
    if (conv == null || dicha == null) return;
    state = state.copiar(
      conversacion: _revisar(
        conv.editar(
          borradorId,
          (x) => x.copiar(fecha: CampoVoz<Fecha>(valor: dicha)),
        ),
      ),
      fechasDichas: {...state.fechasDichas}..remove(borradorId),
    );
  }

  /// «Es correcto» / «Es otro».
  void reconocer(String borradorId, TipoAviso tipo) {
    final conv = state.conversacion;
    if (conv == null) return;
    state = state.copiar(conversacion: conv.reconocer(borradorId, tipo));
  }

  void cancelarTodo() {
    final conv = state.conversacion;
    if (conv == null) return;
    state = state.copiar(
      conversacion: _revisar(
        Conversacion.nueva(conv.ctx, guardadosDeLaSesion: conv.guardados),
      ),
      anulacionPropuesta: null,
      vincular: const {},
      fechasDichas: const {},
      fechasConfirmadas: const {},
    );
  }

  /// Recalcula los avisos del lote (límite de tarjeta, duplicado, atípico,
  /// fecha futura) con los datos de ahora.
  Conversacion _revisar(Conversacion conv) {
    final c = _contexto;
    if (c == null) return conv;
    final ahora = ref.read(relojProvider).ahora();
    return conv
        .conAvisos(
          revisarLote(
            datos: c.datos,
            borradores: conv.borradores,
            hoy: c.hoy,
            ahora: ahora,
            personaId: c.personaId,
            historial: historialPorCategoria(c.datos, c.hoy),
            recientes: recientesDe(c.datos, c.personaId, ahora),
          ),
        )
        .conAvisosTraspaso(
          revisarTraspasos(
            datos: c.datos,
            borradores: conv.traspasos,
            ahora: ahora,
            personaId: c.personaId,
            historial: historialDeTraspasos(c.datos, c.hoy),
            recientes: traspasosRecientesDe(c.datos, c.personaId, ahora),
          ),
        );
  }

  // --------------------------------------------------------------- guardar

  /// Guardar todo: **una sola llamada** al repositorio con todo el lote. Un
  /// doble toque no duplica (la fase `guardando` lo frena y los ids de cada
  /// movimiento se generaron al armar la tarjeta).
  Future<void> guardar() async {
    final conv = state.conversacion;
    if (conv == null || !conv.puedeGuardar || state.fase == FaseVoz.guardando) {
      return;
    }
    // Una fecha en semana cerrada pide confirmación explícita (ni la voz ni un
    // doble toque la saltan).
    if (fechasPorConfirmar().isNotEmpty) return;
    final estabaEscuchando = state.fase == FaseVoz.escuchando;
    state = state.copiar(fase: FaseVoz.guardando, error: null);
    try {
      final servicio = ref.read(servicioFinanzasProvider);
      final c = _contexto;
      final pedidos = {...state.vincular};
      // Los pagos fijos se resuelven con los datos de ANTES de guardar.
      final aVincular = c == null || pedidos.isEmpty
          ? <PagoFijoCoincide>[]
          : [
              for (final p in pagosFijosQueCoinciden(
                c.datos,
                conv.borradores,
                c.hoy,
              ))
                if (pedidos.contains(p.borradorId)) p,
            ];
      final r = await registrarLoteVoz(
        servicio,
        conv.ctx,
        conv.borradores,
        notasExtra: {
          for (final e in state.fechasDichas.entries)
            e.key: notaFechaDicha(e.value),
        },
      );
      // Vincular solo cuando el gasto ya está en el servidor: la ocurrencia lo
      // referencia. En cola, se avisa y se deja para después.
      final hechos = <VinculoHecho>[];
      var sinVincular = 0;
      for (final p in aVincular) {
        if (r.enCola) {
          sinVincular++;
          continue;
        }
        final libroId = conv.borradores
            .firstWhere((b) => b.id == p.borradorId)
            .libro
            .valor!;
        try {
          await servicio.vincularPagoFijo(
            libroId,
            p.vencimiento,
            movimientoId: p.borradorId,
          );
          hechos.add(VinculoHecho(libroId, p.vencimiento));
        } catch (_) {
          // El gasto ya quedó guardado; el aviso lo dice sin detalles.
          sinVincular++;
        }
      }
      final despues = _revisar(conv.alGuardar());
      state = state.copiar(
        fase: estabaEscuchando ? FaseVoz.escuchando : FaseVoz.reposo,
        conversacion: despues,
        loteGuardado: r,
        guardados: state.guardados + 1,
        items: [
          ...state.items,
          ItemGuardado(
            r.movimientos.length,
            enCola: r.enCola,
            vinculados: hechos.length,
            sinVincular: sinVincular,
          ),
        ],
        vincular: const {},
        fechasDichas: const {},
        fechasConfirmadas: const {},
        vinculados: hechos,
        fallosSeguidos: 0,
      );
    } catch (e) {
      state = state.copiar(
        fase: estabaEscuchando ? FaseVoz.escuchando : FaseVoz.reposo,
        error: e,
        errores: state.errores + 1,
      );
    }
  }

  /// Deshace el último lote guardado (un contraasiento por movimiento).
  Future<void> deshacer() async {
    final lote = state.loteGuardado;
    if (lote == null) return;
    try {
      final servicio = ref.read(servicioFinanzasProvider);
      await servicio.deshacer(lote);
      // El pago fijo vinculado vuelve a quedar pendiente.
      for (final v in state.vinculados) {
        try {
          await servicio.desvincularPagoFijo(v.libroId, v.vencimiento);
        } catch (_) {}
      }
      state = state.copiar(
        vinculados: const [],
        items: [
          ...state.items,
          ItemGuardado(lote.movimientos.length, enCola: false, deshecho: true),
        ],
      );
    } catch (e) {
      state = state.copiar(error: e, errores: state.errores + 1);
    }
  }

  /// Confirma la anulación propuesta («borra el último gasto»).
  Future<void> anularPropuesta() async {
    final id = state.anulacionPropuesta;
    if (id == null) return;
    try {
      await ref
          .read(servicioFinanzasProvider)
          .anular(id, motivo: motivoAnulacionPorVoz);
      state = state.copiar(anulacionPropuesta: null);
    } catch (e) {
      state = state.copiar(
        anulacionPropuesta: null,
        error: e,
        errores: state.errores + 1,
      );
    }
  }

  void dejarLaAnulacion() => state = state.copiar(anulacionPropuesta: null);
}
