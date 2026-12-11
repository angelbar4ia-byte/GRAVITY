/// Transferencias entre personas y aportación de referencia a la casa
/// (Fase 8, bloque 1; D19).
///
/// - Una persona **propone** una transferencia por una de las tres rutas
///   permitidas; el **receptor** la confirma o la rechaza con un botón. Sin
///   confirmación no se mueve nada (el servidor, `fin_responder_transferencia`,
///   es quien registra el movimiento en los libros).
/// - La **aportación de referencia** reparte el total del periodo en 50%
///   Papá y 50% entre el dueño y la pareja. Es una guía: la aportación es
///   libre y nadie queda como deudor.
///
/// Dinero en centavos. Nada de esto sale a la IA ni a las bocinas (D3).
library;

import 'dart:async';

import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:uuid/uuid.dart';

import '../../../nucleo/base_local/base_local.dart' show EstadoPendiente;
import '../../../nucleo/cola/cola_sin_conexion.dart';
import '../../../nucleo/cola/contrato_transferencias.dart';
import 'fuente_tablas.dart';
import 'repositorio.dart';

// ------------------------------------------------------------------ rutas

/// Las tres rutas permitidas (respuesta del dueño, 8/nov/2026).
enum RutaTransferencia {
  parejaADueno('pareja_a_dueno', 'Pareja → dueño'),
  duenoACasa('dueno_a_casa', 'Dueño → casa'),
  parejaACasa('pareja_a_casa', 'Pareja → casa'),

  /// Reembolso de una compra de Papá: la propone el albacea y la confirma quien compró (Fase 8 v1.6).
  papaAPersona('papa_a_persona', 'Papá → persona');

  const RutaTransferencia(this.codigo, this.titulo);

  /// Texto que se guarda en el servidor.
  final String codigo;
  final String titulo;

  /// `true` si el destino es la cuenta general de la casa.
  bool get esACasa => this == duenoACasa || this == parejaACasa;

  static RutaTransferencia? desdeCodigo(String? c) {
    for (final r in values) {
      if (r.codigo == c) return r;
    }
    return null;
  }
}

/// Quién es la persona frente a las rutas (según su rol en el hogar).
enum ParteTransferencia { dueno, pareja, otra }

/// Las rutas que [parte] puede **proponer**: dueño → casa; pareja → dueño y
/// pareja → casa. Cualquier otra persona no propone ninguna.
List<RutaTransferencia> rutasQueOfrece(ParteTransferencia parte) =>
    switch (parte) {
      ParteTransferencia.dueno => const [RutaTransferencia.duenoACasa],
      ParteTransferencia.pareja => const [
        RutaTransferencia.parejaADueno,
        RutaTransferencia.parejaACasa,
      ],
      ParteTransferencia.otra => const [],
    };

enum EstadoTransferencia {
  pendiente('Pendiente'),
  confirmada('Confirmada'),
  rechazada('Rechazada'),
  cancelada('Cancelada');

  const EstadoTransferencia(this.titulo);
  final String titulo;

  static EstadoTransferencia desdeTexto(String? t) {
    for (final e in values) {
      if (e.name == t) return e;
    }
    return EstadoTransferencia.pendiente;
  }
}

/// Lo que se puede hacer con una transferencia (`p_accion`).
enum AccionTransferencia {
  confirmar,
  rechazar,
  cancelar;

  String get paraServidor => name;
}

/// Largo máximo de la nota corta.
const largoMaximoNotaTransferencia = 80;

class Transferencia {
  const Transferencia({
    required this.id,
    required this.ruta,
    required this.origenId,
    required this.receptorId,
    required this.montoCentavos,
    required this.estado,
    required this.creadaEn,
    this.nota = '',
    this.subcuentaId,
  });

  final String id;
  final RutaTransferencia ruta;
  final String origenId;

  /// Quien debe confirmar.
  final String receptorId;
  final int montoCentavos;
  final EstadoTransferencia estado;
  final DateTime creadaEn;
  final String nota;

  /// Subcuenta de la casa que recibe (solo en las rutas a la casa).
  final String? subcuentaId;

  Transferencia conEstado(EstadoTransferencia nuevo) => Transferencia(
    id: id,
    ruta: ruta,
    origenId: origenId,
    receptorId: receptorId,
    montoCentavos: montoCentavos,
    estado: nuevo,
    creadaEn: creadaEn,
    nota: nota,
    subcuentaId: subcuentaId,
  );

  /// Desde una fila de `fin_transferencias`.
  static Transferencia? deFila(Map<String, dynamic> f) {
    final ruta = RutaTransferencia.desdeCodigo('${f['ruta']}');
    if (ruta == null) return null;
    return Transferencia(
      id: '${f['id']}',
      ruta: ruta,
      origenId: '${f['origen_id']}',
      receptorId: '${f['receptor_id']}',
      montoCentavos: (f['monto_centavos'] as num).toInt(),
      estado: EstadoTransferencia.desdeTexto(f['estado'] as String?),
      creadaEn: DateTime.parse('${f['creado_en'] ?? f['created_at']}'),
      nota: '${f['nota'] ?? ''}',
      subcuentaId: f['subcuenta_id'] == null ? null : '${f['subcuenta_id']}',
    );
  }
}

/// Error de validación al proponer; `null` si es válida. A la casa, la
/// subcuenta destino es obligatoria; de pareja a dueño no se pide.
String? errorAlProponer(
  int? montoCentavos,
  String nota, {
  RutaTransferencia? ruta,
  String? subcuentaId,
}) {
  if (ruta != null && ruta.esACasa && (subcuentaId ?? '').isEmpty) {
    return 'Elige la subcuenta de la casa que recibe.';
  }
  if (montoCentavos == null || montoCentavos <= 0) {
    return 'Escribe un monto mayor que cero.';
  }
  if (nota.trim().length > largoMaximoNotaTransferencia) {
    return 'La nota admite hasta $largoMaximoNotaTransferencia caracteres.';
  }
  return null;
}

// ---------------------------------------------------------------- periodo

/// Periodo de la aportación de referencia (configurable por el dueño).
enum PeriodoAportacion {
  semana('semana', 'Semana'),
  mes('mes', 'Mes'),
  bimestre('bimestre', 'Bimestre'),
  semestre('semestre', 'Semestre'),
  anio('anio', 'Año');

  const PeriodoAportacion(this.codigo, this.titulo);
  final String codigo;
  final String titulo;

  static PeriodoAportacion desdeCodigo(Object? c) {
    for (final p in values) {
      if (p.codigo == c) return p;
    }
    return PeriodoAportacion.mes;
  }

  /// Primer y último día (incluidos) del periodo que contiene a [hoy]. La
  /// semana empieza en lunes; bimestre y semestre, en meses calendario.
  (Fecha, Fecha) rango(Fecha hoy) {
    switch (this) {
      case PeriodoAportacion.semana:
        final inicio = hoy.sumarDias(-(hoy.diaSemana - 1));
        return (inicio, inicio.sumarDias(6));
      case PeriodoAportacion.mes:
        return (hoy.primerDiaDelMes, hoy.ultimoDiaDelMes);
      case PeriodoAportacion.bimestre:
        return _porMeses(hoy, 2);
      case PeriodoAportacion.semestre:
        return _porMeses(hoy, 6);
      case PeriodoAportacion.anio:
        return _porMeses(hoy, 12);
    }
  }

  static (Fecha, Fecha) _porMeses(Fecha hoy, int largo) {
    final primero = ((hoy.mes - 1) ~/ largo) * largo + 1;
    final ultimo = primero + largo - 1;
    return (
      Fecha.enMes(hoy.anio, primero, 1),
      Fecha.enMes(hoy.anio, ultimo, 1).ultimoDiaDelMes,
    );
  }
}

// ------------------------------------------------------------ referencia

/// Reparto de referencia de [totalCentavos]: 50% Papá y 50% entre el dueño y
/// la pareja. Redondeo explícito: Papá recibe la mitad hacia abajo; la otra
/// mitad se parte entre el dueño (el centavo sobrante, si lo hay) y la pareja.
/// Las tres partes suman siempre el total.
class ReferenciaAportacion {
  const ReferenciaAportacion({
    required this.totalCentavos,
    required this.papaCentavos,
    required this.duenoCentavos,
    required this.parejaCentavos,
  });

  factory ReferenciaAportacion.de(int totalCentavos) {
    final total = totalCentavos < 0 ? 0 : totalCentavos;
    final papa = total ~/ 2;
    final resto = total - papa;
    final pareja = resto ~/ 2;
    return ReferenciaAportacion(
      totalCentavos: total,
      papaCentavos: papa,
      duenoCentavos: resto - pareja,
      parejaCentavos: pareja,
    );
  }

  final int totalCentavos;
  final int papaCentavos;
  final int duenoCentavos;
  final int parejaCentavos;

  int get sumaCentavos => papaCentavos + duenoCentavos + parejaCentavos;
}

// ------------------------------------------- referencia por subcuenta

/// Subcuenta de la casa (un servicio: luz, teléfono...).
class SubcuentaCasa {
  const SubcuentaCasa({required this.id, required this.nombre});
  final String id;
  final String nombre;
}

/// Personas que aparecen en la referencia de una subcuenta.
enum ParteReferencia { papa, dueno, pareja }

/// Reparto de referencia de una subcuenta en puntos base (10000 = 100%). Por
/// omisión 50/25/25 (Papá, dueño, pareja). La suma no pasa de 100%.
class ReparteReferencia {
  const ReparteReferencia({
    this.papaPb = 5000,
    this.duenoPb = 2500,
    this.parejaPb = 2500,
  });

  static const porOmision = ReparteReferencia();

  final int papaPb;
  final int duenoPb;
  final int parejaPb;

  int get sumaPb => papaPb + duenoPb + parejaPb;

  int de(ParteReferencia p) => switch (p) {
    ParteReferencia.papa => papaPb,
    ParteReferencia.dueno => duenoPb,
    ParteReferencia.pareja => parejaPb,
  };

  ReparteReferencia con(ParteReferencia p, int pb) => ReparteReferencia(
    papaPb: p == ParteReferencia.papa ? pb : papaPb,
    duenoPb: p == ParteReferencia.dueno ? pb : duenoPb,
    parejaPb: p == ParteReferencia.pareja ? pb : parejaPb,
  );

  /// Error de validación; `null` si es válido.
  String? get error {
    for (final v in [papaPb, duenoPb, parejaPb]) {
      if (v < 0 || v > 10000) return 'Cada parte va de 0% a 100%.';
    }
    if (sumaPb > 10000) return 'El reparto de una subcuenta no pasa de 100%.';
    return null;
  }

  /// Reparte [totalCentavos] según estas partes; el centavo sobrante de los
  /// redondeos hacia abajo se queda en Papá solo si el reparto suma 100%.
  Map<ParteReferencia, int> repartir(int totalCentavos) {
    final total = totalCentavos < 0 ? 0 : totalCentavos;
    final d = total * duenoPb ~/ 10000;
    final p = total * parejaPb ~/ 10000;
    var a = total * papaPb ~/ 10000;
    if (sumaPb == 10000) a = total - d - p;
    return {
      ParteReferencia.papa: a,
      ParteReferencia.dueno: d,
      ParteReferencia.pareja: p,
    };
  }
}

/// Total de gastos de la casa en el periodo: gastos confirmados contra
/// cuentas del libro [libroCasaId], con fecha en [desde]..[hasta], sin los
/// anulados (ni los contraasientos).
int totalGastoCasa(
  DatosFinanzas datos,
  String libroCasaId,
  Fecha desde,
  Fecha hasta,
) {
  final cuentasCasa = {
    for (final c in datos.cuentas)
      if (c.libroId == libroCasaId) c.id,
  };
  final anulados = {
    for (final m in datos.movimientos)
      if (m.tipo == TipoMovimiento.anulacion && m.anulaA != null) m.anulaA!,
  };
  var total = 0;
  for (final m in datos.movimientos) {
    if (m.tipo != TipoMovimiento.gasto) continue;
    if (m.estadoInicial != EstadoMovimiento.confirmado) continue;
    if (anulados.contains(m.id)) continue;
    if (!cuentasCasa.contains(m.cuentaOrigenId)) continue;
    if (m.fecha.compareTo(desde) < 0 || m.fecha.compareTo(hasta) > 0) continue;
    total += m.monto;
  }
  return total;
}

/// Lo aportado a la casa en el periodo por [personaId]: transferencias
/// **confirmadas** a la casa, con la fecha de creación dentro del periodo.
int aportadoPorPersona(
  List<Transferencia> transferencias,
  String personaId,
  Fecha desde,
  Fecha hasta,
) {
  var suma = 0;
  for (final t in transferencias) {
    if (t.estado != EstadoTransferencia.confirmada || !t.ruta.esACasa) continue;
    if (t.origenId != personaId) continue;
    final f = Fecha.deDateTime(t.creadaEn);
    if (f.compareTo(desde) < 0 || f.compareTo(hasta) > 0) continue;
    suma += t.montoCentavos;
  }
  return suma;
}

// -------------------------------------------------------------- propuesta

/// Largo máximo de la nota que acepta el servidor (`p_nota`).
const largoMaximoNotaServidor = 200;

/// Una propuesta lista para enviarse o encolarse. El [id] y la [fecha] se
/// **fijan una sola vez**, al armarla: son los mismos en todos los reintentos
/// (el servidor es idempotente por `p_id` y compara también la fecha).
class PropuestaTransferencia {
  PropuestaTransferencia({
    String? id,
    required this.ruta,
    required this.cuentaOrigenId,
    this.destinoPersonaId,
    required this.montoCentavos,
    required this.fecha,
    this.nota = '',
    this.subcuentaId,
  }) : id = id ?? const Uuid().v4();

  final String id;
  final RutaTransferencia ruta;

  /// Cuenta de dinero propia de la que sale (`p_cuenta_origen`).
  final String cuentaOrigenId;

  /// Persona que recibe (`p_destino_persona`); nulo si va a la casa.
  final String? destinoPersonaId;
  final int montoCentavos;
  final Fecha fecha;
  final String nota;

  /// Subcuenta de la casa (`p_subcuenta`); nula si va a una persona.
  final String? subcuentaId;

  /// Error de validación en español; `null` si se puede enviar. Es la misma
  /// regla del servidor, para no encolar algo que sería un rechazo seguro.
  String? get error {
    if (cuentaOrigenId.isEmpty) return 'Elige la cuenta de la que sale.';
    if (!ruta.esACasa && (destinoPersonaId ?? '').isEmpty) {
      return 'Falta la persona que recibe.';
    }
    if (nota.trim().length > largoMaximoNotaServidor) {
      return 'La nota admite hasta $largoMaximoNotaServidor caracteres.';
    }
    return errorAlProponer(
      montoCentavos,
      nota,
      ruta: ruta,
      subcuentaId: subcuentaId,
    );
  }

  /// Los parámetros de `fin_proponer_transferencia`, tal como viajan por la
  /// cola. `p_fecha` va **siempre**.
  Map<String, Object?> get carga => {
    'p_id': id,
    'p_cuenta_origen': cuentaOrigenId,
    'p_destino_persona': ruta.esACasa ? null : destinoPersonaId,
    'p_monto_centavos': montoCentavos,
    'p_fecha': '$fecha',
    'p_nota': nota.trim().isEmpty ? null : nota.trim(),
    'p_subcuenta': ruta.esACasa ? subcuentaId : null,
  };

  @override
  String toString() => 'PropuestaTransferencia';
}

/// El servidor rechazó la propuesta de forma definitiva (23505, 42501 o 22023):
/// ya no está en la cola ni se reintenta. [mensaje] es un motivo en español, sin
/// códigos ni cifras.
class PropuestaRechazada extends ErrorFinanzas {
  const PropuestaRechazada(super.mensaje);
}

/// Qué pasó con una propuesta.
class ResultadoPropuesta {
  const ResultadoPropuesta._(this.id, this.enCola, this.estado);

  /// Subió: [estado] es el que tiene en el servidor (leído de
  /// `fin_transferencias`; `pendiente` si el receptor aún no responde).
  const ResultadoPropuesta.enviada(String id, EstadoTransferencia estado)
    : this._(id, false, estado);

  /// Quedó en la cola sin conexión: se enviará cuando haya señal.
  const ResultadoPropuesta.enCola(String id) : this._(id, true, null);

  final String id;
  final bool enCola;
  final EstadoTransferencia? estado;

  @override
  String toString() => 'ResultadoPropuesta(${enCola ? 'enCola' : 'enviada'})';
}

// ------------------------------------------------------------ repositorio

abstract interface class RepositorioTransferencias {
  /// Propone una transferencia (`fin_proponer_transferencia`); devuelve el id.
  /// A la casa, [subcuentaId] es obligatoria (`p_subcuenta`); sin [cuentaOrigenId]
  /// el servidor no la acepta. Sin señal queda en la cola (ver
  /// [enviarPropuesta]).
  Future<String> proponer({
    required RutaTransferencia ruta,
    required int montoCentavos,
    String nota = '',
    String? subcuentaId,
    String? id,
    String? cuentaOrigenId,
    String? destinoPersonaId,
    Fecha? fecha,
  });

  /// Envía [propuesta]; si no hay señal ([intentarYa] `false` o el servidor no
  /// contesta), la **guarda en la cola sin conexión** con su mismo `id` y la
  /// manda al volver la red, sin duplicarse. Un doble toque (mismo `id`) no
  /// crea otra. Un rechazo definitivo del servidor lanza [ErrorFinanzas] con un
  /// motivo en español y **no** se reintenta.
  Future<ResultadoPropuesta> enviarPropuesta(
    PropuestaTransferencia propuesta, {
    bool intentarYa = true,
  });

  /// Subcuentas de la casa (servicios) para elegir destino.
  Future<List<SubcuentaCasa>> subcuentas();

  /// Reparto de referencia de cada subcuenta (por omisión 50/25/25).
  Future<ReparteReferencia> referencia(String subcuentaId);

  /// Solo el dueño (`fin_casa_fijar_referencia`).
  Future<void> fijarReferencia(String subcuentaId, ReparteReferencia reparto);

  /// Confirma, rechaza o cancela (`fin_responder_transferencia`).
  Future<void> responder(String transferenciaId, AccionTransferencia accion);

  /// Las transferencias que la persona puede ver (las suyas), recientes primero.
  Future<List<Transferencia>> listar();

  /// Periodo configurado de la aportación.
  Future<PeriodoAportacion> periodo();

  /// Solo el dueño (`fin_fijar_periodo_aportacion`).
  Future<void> fijarPeriodo(PeriodoAportacion periodo);
}

class RepositorioTransferenciasSupabase implements RepositorioTransferencias {
  RepositorioTransferenciasSupabase(
    this.fuente, {
    required this.cola,
    required this.personaId,
    this.esperaSubida = const Duration(milliseconds: 1500),
    this.esperaLecturaDeEstado = const Duration(seconds: 2),
    Fecha Function()? hoy,
  }) : _hoy = hoy ?? (() => Fecha.deDateTime(DateTime.now()));

  final FuenteTablas fuente;

  /// La cola sin conexión (misma que la de gastos y compras a meses).
  final ColaSinConexion cola;

  /// Quien propone: el registro de la cola se envía solo con su sesión.
  final String personaId;

  /// Cuánto se espera el envío inmediato antes de dejarlo en la cola.
  final Duration esperaSubida;

  /// Plazo de la lectura del estado real tras subir la propuesta.
  final Duration esperaLecturaDeEstado;
  final Fecha Function() _hoy;

  @override
  Future<String> proponer({
    required RutaTransferencia ruta,
    required int montoCentavos,
    String nota = '',
    String? subcuentaId,
    String? id,
    String? cuentaOrigenId,
    String? destinoPersonaId,
    Fecha? fecha,
  }) async {
    final r = await enviarPropuesta(
      PropuestaTransferencia(
        id: id,
        ruta: ruta,
        cuentaOrigenId: cuentaOrigenId ?? '',
        destinoPersonaId: destinoPersonaId,
        montoCentavos: montoCentavos,
        fecha: fecha ?? _hoy(),
        nota: nota,
        subcuentaId: subcuentaId,
      ),
    );
    return r.id;
  }

  @override
  Future<ResultadoPropuesta> enviarPropuesta(
    PropuestaTransferencia propuesta, {
    bool intentarYa = true,
  }) async {
    final error = propuesta.error;
    if (error != null) throw ErrorFinanzas(error);
    // Mismo id: `encolar` ignora un id repetido (doble toque, o reenviar algo
    // que ya está en la cola) y nunca cambia lo ya guardado.
    await cola.encolar(
      tipo: TipoColaTransferencias.proponer,
      carga: propuesta.carga,
      id: propuesta.id,
      personaId: personaId,
    );
    if (!intentarYa) return ResultadoPropuesta.enCola(propuesta.id);
    try {
      await cola.procesar().timeout(esperaSubida);
    } on TimeoutException {
      // Sigue en la cola: se reintenta sola.
    } catch (_) {
      // La cola reintenta sola.
    }
    final registro = (await cola.registros())
        .where((r) => r.id == propuesta.id)
        .firstOrNull;
    switch (registro?.estado) {
      case EstadoPendiente.enviado:
        // Tras un envío (o un reenvío) se lee el estado REAL del servidor: el
        // receptor pudo responder entre tanto.
        return ResultadoPropuesta.enviada(
          propuesta.id,
          await _estadoReal(propuesta.id),
        );
      case EstadoPendiente.rechazado:
        // Rechazo definitivo: sale de la cola (no se reintenta) y se avisa.
        final motivo =
            registro!.ultimoError ?? motivoTransferenciaNoAceptada;
        await cola.descartar(propuesta.id);
        throw PropuestaRechazada(motivo);
      case EstadoPendiente.descartado:
        throw const PropuestaRechazada(motivoTransferenciaNoAceptada);
      case EstadoPendiente.pendiente:
      case null:
        return ResultadoPropuesta.enCola(propuesta.id);
    }
  }

  Future<EstadoTransferencia> _estadoReal(String id) async {
    try {
      // Con plazo: si la lectura no contesta, la propuesta ya subió y la
      // pantalla no se queda en «guardando».
      final filas = await fuente
          .leer('fin_transferencias')
          .timeout(esperaLecturaDeEstado);
      for (final f in filas) {
        if ('${f['id']}' == id) {
          return EstadoTransferencia.desdeTexto(f['estado'] as String?);
        }
      }
    } on TimeoutException {
      // Sin respuesta a tiempo: se supone que sigue pendiente del receptor.
    } catch (_) {
      // Sin lectura: se supone que sigue pendiente del receptor.
    }
    return EstadoTransferencia.pendiente;
  }

  @override
  Future<List<SubcuentaCasa>> subcuentas() async {
    final subs = await fuente.leer('fin_casa_subcuentas');
    final cats = await fuente.leer('fin_categorias');
    final nombres = {for (final c in cats) '${c['id']}': '${c['nombre']}'};
    return [
      for (final s in subs)
        if (s['activa'] != false)
          SubcuentaCasa(
            id: '${s['id']}',
            nombre: nombres['${s['categoria_id']}'] ?? 'Subcuenta',
          ),
    ];
  }

  @override
  Future<ReparteReferencia> referencia(String subcuentaId) async {
    final filas = await fuente.leer('fin_casa_referencias');
    var r = ReparteReferencia.porOmision;
    for (final f in filas) {
      if ('${f['subcuenta_id']}' != subcuentaId) continue;
      final pb = (f['parte_pb'] as num).toInt();
      final parte = switch ('${f['parte'] ?? f['rol']}') {
        'papa' => ParteReferencia.papa,
        'pareja' => ParteReferencia.pareja,
        _ => ParteReferencia.dueno,
      };
      r = r.con(parte, pb);
    }
    return r;
  }

  @override
  Future<void> fijarReferencia(
    String subcuentaId,
    ReparteReferencia reparto,
  ) async {
    final error = reparto.error;
    if (error != null) throw ErrorFinanzas(error);
    for (final p in ParteReferencia.values) {
      await fuente.rpc('fin_casa_fijar_referencia', {
        'p_subcuenta': subcuentaId,
        'p_parte': p.name,
        'p_parte_pb': reparto.de(p),
      });
    }
  }

  @override
  Future<void> responder(
    String transferenciaId,
    AccionTransferencia accion,
  ) async {
    await fuente.rpc('fin_responder_transferencia', {
      'p_transferencia': transferenciaId,
      'p_accion': accion.paraServidor,
    });
  }

  @override
  Future<List<Transferencia>> listar() async {
    final filas = await fuente.leer('fin_transferencias');
    return [for (final f in filas) ?Transferencia.deFila(f)]
      ..sort((a, b) => b.creadaEn.compareTo(a.creadaEn));
  }

  @override
  Future<PeriodoAportacion> periodo() async => PeriodoAportacion.desdeCodigo(
    await fuente.rpc('fin_periodo_aportacion', {}),
  );

  @override
  Future<void> fijarPeriodo(PeriodoAportacion periodo) async {
    await fuente.rpc('fin_fijar_periodo_aportacion', {
      'p_periodo': periodo.codigo,
    });
  }
}

/// Para pruebas y demostración (varias personas comparten el almacén con
/// [comoPersona]).
class RepositorioTransferenciasEnMemoria implements RepositorioTransferencias {
  RepositorioTransferenciasEnMemoria({
    required String personaId,
    required String duenoId,
    required String parejaId,
    DateTime Function()? reloj,
  }) : _personaId = personaId, // ignore: prefer_initializing_formals
       _a = _Almacen(duenoId, parejaId, reloj ?? DateTime.now);

  RepositorioTransferenciasEnMemoria._(this._personaId, this._a);

  final String _personaId;
  final _Almacen _a;

  RepositorioTransferenciasEnMemoria comoPersona(String personaId) =>
      RepositorioTransferenciasEnMemoria._(personaId, _a);

  /// Propuestas guardadas sin señal que aún no se envían (para pruebas).
  int get propuestasEnCola => _a.enCola.length;

  /// Vuelve la señal: se envía lo que estaba en la «cola», una vez cada id.
  Future<void> alVolverLaRed() async {
    final pendientes = _a.enCola.entries.toList();
    _a.enCola.clear();
    for (final e in pendientes) {
      await comoPersona(e.value.$1).enviarPropuesta(e.value.$2);
    }
  }

  /// Cuántas confirmaciones se aplicaron (para pruebas: lo que "se movió").
  int get movimientosAplicados => _a.aplicados;

  ParteTransferencia get _parte => _personaId == _a.duenoId
      ? ParteTransferencia.dueno
      : _personaId == _a.parejaId
      ? ParteTransferencia.pareja
      : ParteTransferencia.otra;

  @override
  Future<ResultadoPropuesta> enviarPropuesta(
    PropuestaTransferencia propuesta, {
    bool intentarYa = true,
  }) async {
    if (_a.filas.any((t) => t.id == propuesta.id)) {
      // Mismo id: no se duplica.
      return ResultadoPropuesta.enviada(
        propuesta.id,
        _a.filas.firstWhere((t) => t.id == propuesta.id).estado,
      );
    }
    if (!intentarYa) {
      // Sin señal: queda en la «cola» (mismo id: un doble toque no la duplica).
      _a.enCola.putIfAbsent(propuesta.id, () => (_personaId, propuesta));
      return ResultadoPropuesta.enCola(propuesta.id);
    }
    final id = await proponer(
      id: propuesta.id,
      ruta: propuesta.ruta,
      montoCentavos: propuesta.montoCentavos,
      nota: propuesta.nota,
      subcuentaId: propuesta.subcuentaId,
      cuentaOrigenId: propuesta.cuentaOrigenId,
      destinoPersonaId: propuesta.destinoPersonaId,
      fecha: propuesta.fecha,
    );
    return ResultadoPropuesta.enviada(id, EstadoTransferencia.pendiente);
  }

  @override
  Future<String> proponer({
    required RutaTransferencia ruta,
    required int montoCentavos,
    String nota = '',
    String? subcuentaId,
    String? id,
    String? cuentaOrigenId,
    String? destinoPersonaId,
    Fecha? fecha,
  }) async {
    if (id != null && _a.filas.any((t) => t.id == id)) return id;
    if (!rutasQueOfrece(_parte).contains(ruta)) {
      throw const ErrorFinanzas('Esa ruta no está permitida.');
    }
    final error = errorAlProponer(
      montoCentavos,
      nota,
      ruta: ruta,
      subcuentaId: subcuentaId,
    );
    if (error != null) throw ErrorFinanzas(error);
    if (ruta.esACasa && !_a.subcuentas.any((s) => s.id == subcuentaId)) {
      throw const ErrorFinanzas('Esa subcuenta no existe en la casa.');
    }
    // Receptor: el dueño en pareja → dueño; en las rutas a la casa confirma
    // el otro adulto (el servidor es quien lo decide de verdad).
    final receptor = ruta == RutaTransferencia.parejaADueno
        ? _a.duenoId
        : (_personaId == _a.duenoId ? _a.parejaId : _a.duenoId);
    final idNuevo = id ?? 'transf-${++_a.contador}';
    _a.filas.add(
      Transferencia(
        id: idNuevo,
        ruta: ruta,
        origenId: _personaId,
        receptorId: receptor,
        montoCentavos: montoCentavos,
        estado: EstadoTransferencia.pendiente,
        creadaEn: _a.reloj(),
        nota: nota.trim(),
        subcuentaId: ruta.esACasa ? subcuentaId : null,
      ),
    );
    return idNuevo;
  }

  @override
  Future<List<SubcuentaCasa>> subcuentas() async => List.of(_a.subcuentas);

  @override
  Future<ReparteReferencia> referencia(String subcuentaId) async =>
      _a.referencias[subcuentaId] ?? ReparteReferencia.porOmision;

  @override
  Future<void> fijarReferencia(
    String subcuentaId,
    ReparteReferencia reparto,
  ) async {
    if (_personaId != _a.duenoId) {
      throw const ErrorFinanzas('Solo el dueño cambia el reparto.');
    }
    final error = reparto.error;
    if (error != null) throw ErrorFinanzas(error);
    _a.referencias[subcuentaId] = reparto;
  }

  @override
  Future<void> responder(
    String transferenciaId,
    AccionTransferencia accion,
  ) async {
    final i = _a.filas.indexWhere((t) => t.id == transferenciaId);
    if (i < 0) throw const ErrorFinanzas('No existe esa transferencia.');
    final t = _a.filas[i];
    if (t.estado != EstadoTransferencia.pendiente) {
      throw const ErrorFinanzas('La transferencia ya no está pendiente.');
    }
    switch (accion) {
      case AccionTransferencia.confirmar:
        if (t.receptorId != _personaId) {
          throw const ErrorFinanzas('Solo quien recibe puede confirmar.');
        }
        _a.filas[i] = t.conEstado(EstadoTransferencia.confirmada);
        _a.aplicados++;
      case AccionTransferencia.rechazar:
        if (t.receptorId != _personaId) {
          throw const ErrorFinanzas('Solo quien recibe puede rechazar.');
        }
        _a.filas[i] = t.conEstado(EstadoTransferencia.rechazada);
      case AccionTransferencia.cancelar:
        if (t.origenId != _personaId) {
          throw const ErrorFinanzas('Solo quien propuso puede cancelar.');
        }
        _a.filas[i] = t.conEstado(EstadoTransferencia.cancelada);
    }
  }

  @override
  Future<List<Transferencia>> listar() async => [
    for (final t in _a.filas.reversed)
      if (t.origenId == _personaId || t.receptorId == _personaId) t,
  ];

  @override
  Future<PeriodoAportacion> periodo() async => _a.periodo;

  @override
  Future<void> fijarPeriodo(PeriodoAportacion periodo) async {
    if (_personaId != _a.duenoId) {
      throw const ErrorFinanzas('Solo el dueño cambia el periodo.');
    }
    _a.periodo = periodo;
  }
}

class _Almacen {
  _Almacen(this.duenoId, this.parejaId, this.reloj);
  final List<SubcuentaCasa> subcuentas = const [
    SubcuentaCasa(id: 'sub-servicios', nombre: 'Servicios'),
    SubcuentaCasa(id: 'sub-luz', nombre: 'Luz'),
    SubcuentaCasa(id: 'sub-telefono', nombre: 'Teléfono'),
  ];
  final Map<String, ReparteReferencia> referencias = {};
  final String duenoId;
  final String parejaId;
  final DateTime Function() reloj;
  final List<Transferencia> filas = [];
  final Map<String, (String, PropuestaTransferencia)> enCola = {};
  PeriodoAportacion periodo = PeriodoAportacion.mes;
  int contador = 0;
  int aplicados = 0;
}
