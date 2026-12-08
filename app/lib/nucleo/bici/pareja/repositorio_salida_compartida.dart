/// Repositorio de la **salida compartida con la pareja** (modo pareja o equipo de
/// la bicicleta; decisión D31, spec `fase-8-habitos-bicicleta.md` 7.4, 16 y 18):
/// **local primero**, cola para subir, lector para ver la de la pareja.
///
/// Se comparte **solo la salida planeada** (día, hora de inicio y duración
/// prevista) y solo con el consentimiento de las dos personas. Si sale solo, se
/// queda para él. **Nunca** ruta, lugar, distancia, desnivel, bicicleta ni
/// contacto: la fila local y la carga de la cola solo tienen cuatro campos y las
/// claves se revisan ([claveProhibidaEnSalidaCompartida]).
///
/// ### Mi salida ([compartirMiSalida])
///
/// 1. Solo teléfono y tablet personal ([AccesoPareja.puedeCompartir]).
/// 2. Si el equipo ya tiene una **revocación esperando** en la cola, no se sube
///    nada.
/// 3. Se pregunta a `hab_pareja_estado` (un «sí hay vínculo» vale **60
///    segundos** en caché; un «no hay» se vuelve a preguntar; el estado nunca se
///    supone):
///    - **vínculo vigente:** se guarda en el equipo y se **encola** la subida
///      (`habitos.bici_salida_compartida`);
///    - **sin vínculo:** no se guarda ni se sube nada (se queda para la persona);
///    - **sin señal (no se pudo preguntar):** se guarda en el equipo marcada
///      `porCompartir` y **no se sube nada**; no se cree que haya vínculo. Cuando
///      un estado posterior confirma el vínculo, sube sola; si confirma que no
///      lo hay, se borra.
///
/// ### La salida de mi pareja ([salidasDeMiPareja])
///
/// Solo con vínculo vigente y con un `GET` de solo lectura al servidor; **no se
/// guarda en el equipo**. Sin conexión devuelve `null`. Nunca lleva el nombre de
/// alguien que no sea la pareja vigente.
///
/// ### Borrar
///
/// - [quitarMiSalida]: un día (local, lo pendiente de ese día y el `DELETE`).
/// - [borrarLoCompartido]: todo lo que yo compartí (local, cola y `DELETE` de
///   todo). **No toca el consentimiento** («Borrar bicicleta»).
/// - [encolarRevocacion]: la función `hab_pareja_revocar` en la cola (revocar sin
///   señal, o «Borrar todo»).
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';

import '../../base_local/base_local.dart';
import '../../cola/cola_sin_conexion.dart';
import '../../cola/contrato_pareja_bici.dart';
import '../../gimnasio/uuid_v5.dart';
import '../ids_bici.dart';
import 'acceso_pareja.dart';
import 'cliente_pareja.dart';
import 'lector_salida_pareja.dart';
import 'modelos_pareja.dart';

/// Una salida compartida no cumple las reglas de la tabla (la misma validación
/// que el servidor, antes de guardarla y encolarla). Dice qué campo, nunca su
/// valor.
class SalidaCompartidaInvalida extends ArgumentError {
  SalidaCompartidaInvalida(this.campo)
    : super('Dato inválido en la salida compartida: $campo.');

  final String campo;
}

/// Qué pasó al intentar compartir mi salida planeada.
enum DestinoDeMiSalida {
  /// Hay vínculo vigente: se guardó y quedó en la cola para subir.
  compartida,

  /// No hay vínculo vigente (o falta que la otra persona acepte): **no se
  /// guardó ni se subió nada**; la salida se queda para la persona.
  sinVinculo,

  /// No se pudo confirmar el vínculo (sin señal): se guardó en el equipo y **no
  /// se subió nada**; subirá sola cuando se confirme el vínculo.
  sinSenal,

  /// Este equipo no comparte (laptop, tablet pública).
  equipoNoAdmite,

  /// Hay una revocación esperando en la cola: no se sube nada.
  revocacionPendiente,
}

class RepositorioSalidaCompartida {
  RepositorioSalidaCompartida(
    this._base, {
    required this._cliente,
    required this._lector,
    required this.acceso,
    this._cola,
    DateTime Function()? reloj,
    this.vigenciaDelEstado = const Duration(seconds: 60),
  }) : _reloj = reloj ?? DateTime.now;

  final BaseLocal _base;
  final ClientePareja _cliente;
  final LectorSalidaPareja _lector;
  final AccesoPareja acceso;

  /// Con cola, lo que se comparte se encola para subirlo. Sin ella (pruebas de
  /// lo local) solo se guarda en el equipo.
  final ColaSinConexion? _cola;
  final DateTime Function() _reloj;

  /// Cuánto vale una respuesta de `hab_pareja_estado` antes de volver a
  /// preguntar (corta: el vínculo lo puede cerrar la otra persona).
  final Duration vigenciaDelEstado;

  final Map<String, ({EstadoPareja estado, DateTime hasta})> _cache = {};

  // ------------------------------------------------------------------ estado

  /// Mi estado del vínculo, de `hab_pareja_estado` (en caché por
  /// [vigenciaDelEstado]; [forzar] pregunta siempre). `null` si no se pudo
  /// saber (sin señal, sin sesión, sin permiso, tablet pública): **entonces no
  /// se supone que haya vínculo** y no se usa una respuesta vieja.
  ///
  /// Cada respuesta nueva pone en orden lo local: sin vínculo vigente, lo que
  /// había guardado para compartir se borra (no se comparte nada); con vínculo,
  /// lo que esperaba por falta de señal se encola.
  Future<EstadoPareja?> estado(String persona, {bool forzar = false}) async {
    if (!acceso.puedeVer) return null;
    final c = _cache[persona];
    if (!forzar && c != null && c.hasta.isAfter(_reloj())) return c.estado;
    final EstadoPareja e;
    try {
      e = await _cliente.estado();
    } on ErrorPareja {
      _cache.remove(persona);
      return null;
    }
    _cache[persona] = (estado: e, hasta: _reloj().add(vigenciaDelEstado));
    await _alConocerEstado(persona, e);
    return e;
  }

  /// Olvida lo que se sabía del estado de [persona] (tras conceder, revocar o
  /// rechazar): la próxima consulta pregunta al servidor.
  void olvidarEstado(String persona) => _cache.remove(persona);

  Future<void> _alConocerEstado(String persona, EstadoPareja e) async {
    if (!e.vigente) {
      await _purgarLocalYSubidas(persona);
      return;
    }
    if (await hayRevocacionPendiente(persona)) return;
    if (acceso.puedeCompartir) {
      final porCompartir = await (_base.select(
        _base.biciSalidaCompartida,
      )..where((t) => t.personaId.equals(persona) & t.porCompartir)).get();
      for (final f in porCompartir) {
        await _encolarSubida(
          persona,
          f.fecha,
          f.inicio,
          f.duracionPrevistaMin,
          f.modificadoEn,
        );
        await (_base.update(_base.biciSalidaCompartida)..where(
              (t) => t.personaId.equals(persona) & t.fecha.equals(f.fecha),
            ))
            .write(
              const BiciSalidaCompartidaCompanion(porCompartir: Value(false)),
            );
      }
    }
    await _traerLoMioDelServidor(persona);
  }

  /// Con el vínculo vigente, trae de vuelta **lo que yo ya compartí** (mi propia
  /// salida en el servidor), para que lo que muestra este equipo no dependa de
  /// haberlo planeado aquí (otro equipo, o tras salir y volver a entrar). Solo
  /// lectura; el último gana por `modificado_en`; no resucita lo que espera su
  /// borrado en la cola. Sin señal no hace nada.
  Future<void> _traerLoMioDelServidor(String persona) async {
    final filas = await _lector.leer(
      parejaId: persona,
      desde: fechaIsoPareja(_reloj()),
    );
    if (filas == null) return;
    final borrados = await _borradosPendientes(persona);
    for (final f in filas) {
      if (f['persona_id'] != persona) continue;
      final fila = _filaValida(f);
      if (fila == null) continue;
      if (borrados.contains('todas') || borrados.contains(fila.dia)) continue;
      final modificado = DateTime.tryParse('${f['modificado_en']}');
      if (modificado == null) continue;
      final local =
          await (_base.select(_base.biciSalidaCompartida)..where(
                (t) => t.personaId.equals(persona) & t.fecha.equals(fila.dia),
              ))
              .getSingleOrNull();
      final remoto = _aSegundos(modificado.toUtc());
      if (local != null && !remoto.isAfter(local.modificadoEn)) continue;
      await _base
          .into(_base.biciSalidaCompartida)
          .insertOnConflictUpdate(
            BiciSalidaCompartidaCompanion(
              personaId: Value(persona),
              fecha: Value(fila.dia),
              inicio: Value(formatoHora(fila.inicioMin)),
              duracionPrevistaMin: Value(fila.duracionMin),
              porCompartir: const Value(false),
              modificadoEn: Value(remoto),
            ),
          );
    }
  }

  /// Los días (`AAAA-MM-DD`) cuyo borrado espera en la cola, y `todas` si espera
  /// el de todo lo compartido.
  Future<Set<String>> _borradosPendientes(String persona) async {
    final filas =
        await (_base.select(_base.pendientes)..where(
              (t) =>
                  t.personaId.equals(persona) &
                  t.tipo.equals(TipoColaPareja.salidaCompartidaBorrar) &
                  (t.estado.equalsValue(EstadoPendiente.pendiente) |
                      t.estado.equalsValue(EstadoPendiente.rechazado)),
            ))
            .get();
    final salida = <String>{};
    for (final f in filas) {
      try {
        final carga = jsonDecode(f.carga) as Map;
        if (carga['todas'] == true) salida.add('todas');
        if (carga['fecha'] is String) salida.add(carga['fecha'] as String);
      } catch (_) {
        // Una carga ilegible no impide traer lo demás.
      }
    }
    return salida;
  }

  /// Una fila del servidor con las reglas de la tabla; `null` si no las cumple.
  ({String dia, int inicioMin, int duracionMin})? _filaValida(
    Map<String, Object?> f,
  ) {
    final fecha = f['fecha'];
    final inicio = minutosDeHora(f['inicio']);
    final dur = f['duracion_prevista_min'];
    final dia =
        fecha is String && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(fecha)
        ? DateTime.tryParse(fecha)
        : null;
    if (dia == null || inicio == null || dur is! int || dur < 30 || dur > 720) {
      return null;
    }
    return (dia: fecha! as String, inicioMin: inicio, duracionMin: dur);
  }

  // --------------------------------------------------------- mi salida (subir)

  /// Comparte mi salida planeada del día [fecha]: hora de inicio [inicioMin]
  /// (minutos desde la medianoche) y duración prevista [duracionMin] (30 a 720).
  /// Ver la cabecera para lo que pasa con y sin vínculo.
  ///
  /// Lanza [SalidaCompartidaInvalida] si los datos no cumplen las reglas del
  /// servidor (nunca llegan a la cola).
  Future<DestinoDeMiSalida> compartirMiSalida(
    String persona, {
    required DateTime fecha,
    required int inicioMin,
    required int duracionMin,
  }) async {
    if (inicioMin < 0 || inicioMin > 23 * 60 + 59) {
      throw SalidaCompartidaInvalida('inicio');
    }
    if (duracionMin < 30 || duracionMin > 720) {
      throw SalidaCompartidaInvalida('duracion_prevista_min');
    }
    final dia = fechaIsoPareja(fecha);
    final inicio = formatoHora(inicioMin);
    if (!acceso.puedeCompartir) return DestinoDeMiSalida.equipoNoAdmite;
    if (await hayRevocacionPendiente(persona)) {
      return DestinoDeMiSalida.revocacionPendiente;
    }
    // Solo una respuesta **de que sí hay vínculo** se toma de la caché (si
    // estuviera vieja, el servidor la niega con 55000 y no sale nada); un «no hay
    // vínculo» se vuelve a preguntar, para no negarle el modo pareja a quien
    // acaba de ser aceptada.
    final c = _cache[persona];
    final e = c != null && c.hasta.isAfter(_reloj()) && c.estado.vigente
        ? c.estado
        : await estado(persona, forzar: true);
    if (e == null) {
      // No se pudo saber: se guarda, no se sube y no se cree que hay vínculo.
      await _escribirLocal(
        persona,
        dia,
        inicio,
        duracionMin,
        porCompartir: true,
      );
      return DestinoDeMiSalida.sinSenal;
    }
    if (!e.vigente) return DestinoDeMiSalida.sinVinculo;
    final sello = await _escribirLocal(
      persona,
      dia,
      inicio,
      duracionMin,
      porCompartir: false,
    );
    await _encolarSubida(persona, dia, inicio, duracionMin, sello);
    return DestinoDeMiSalida.compartida;
  }

  /// Lo que yo comparto (o espero compartir), del día más cercano al más lejano.
  Future<List<SalidaCompartidaMia>> misSalidasCompartidas(
    String persona,
  ) async {
    final filas =
        await (_base.select(_base.biciSalidaCompartida)
              ..where((t) => t.personaId.equals(persona))
              ..orderBy([(t) => OrderingTerm.asc(t.fecha)]))
            .get();
    return [
      for (final f in filas)
        SalidaCompartidaMia(
          fecha: DateTime.parse(f.fecha),
          inicioMin: minutosDeHora(f.inicio)!,
          duracionMin: f.duracionPrevistaMin,
          porCompartir: f.porCompartir,
        ),
    ];
  }

  /// Quita lo que compartí del día [fecha]: lo local, lo que esperaba subir de
  /// ese día y, si ya estaba (o pudo estar) en el servidor, encola su `DELETE`.
  Future<void> quitarMiSalida(String persona, DateTime fecha) async {
    final dia = fechaIsoPareja(fecha);
    final actual =
        await (_base.select(_base.biciSalidaCompartida)
              ..where((t) => t.personaId.equals(persona) & t.fecha.equals(dia)))
            .getSingleOrNull();
    await _quitarSubidasPendientes(persona, dia);
    await (_base.delete(
      _base.biciSalidaCompartida,
    )..where((t) => t.personaId.equals(persona) & t.fecha.equals(dia))).go();
    if (actual != null && !actual.porCompartir) {
      await _encolarBorrado(persona, {'fecha': dia}, dia);
    }
  }

  // ---------------------------------------------------------- mi pareja (leer)

  /// Las salidas planeadas de mi pareja, de hoy en adelante. `null` si no se
  /// pudo saber (sin conexión, tablet pública…); lista vacía si no hay vínculo
  /// vigente o no hay salidas. **No guarda nada** en el equipo.
  Future<List<SalidaDeLaPareja>?> salidasDeMiPareja(
    String persona, {
    bool forzar = false,
  }) async {
    if (!acceso.puedeVer) return null;
    final e = await estado(persona, forzar: forzar);
    if (e == null) return null;
    final pareja = e.vigente ? e.pareja : null;
    if (pareja == null) return const [];
    final filas = await _lector.leer(
      parejaId: pareja.id,
      desde: fechaIsoPareja(_reloj()),
    );
    if (filas == null) return null;
    final salida = <SalidaDeLaPareja>[];
    for (final f in filas) {
      // Defensa: solo lo de mi pareja vigente, nunca otra fila.
      if (f['persona_id'] != pareja.id) continue;
      final fila = _filaValida(f);
      if (fila == null) continue;
      salida.add(
        SalidaDeLaPareja(
          fecha: DateTime.parse(fila.dia),
          inicioMin: fila.inicioMin,
          duracionMin: fila.duracionMin,
          nombreDeLaPareja: pareja.nombre,
        ),
      );
    }
    salida.sort((a, b) => a.fecha.compareTo(b.fecha));
    return salida;
  }

  // ------------------------------------------------------------------- borrar

  /// Borra **todo lo que yo compartí**: lo local, lo que esperaba en la cola
  /// (subidas y borrados) y encola el `DELETE` de todo en el servidor. **No toca
  /// el consentimiento** (solo `todo` lo retira, con [encolarRevocacion]).
  Future<void> borrarLoCompartido(String persona) async {
    await _purgarLocalYSubidas(persona);
    await _borrarPendientes(persona, {TipoColaPareja.salidaCompartidaBorrar});
    await _encolarBorrado(persona, {'todas': true}, 'todas');
  }

  /// Lo que hace «Borrar mis datos»: con el alcance `bicicleta`
  /// ([revocar] falso) borra todo lo compartido ([borrarLoCompartido]) y deja el
  /// consentimiento; con `todo` ([revocar] verdadero) además encola la
  /// revocación ([encolarRevocacion]).
  Future<void> alBorrarMisDatos(String persona, {required bool revocar}) async {
    await borrarLoCompartido(persona);
    if (revocar) await encolarRevocacion(persona);
    olvidarEstado(persona);
  }

  /// Borra de este equipo lo que compartí y lo que esperaba subir, **sin**
  /// encolar nada (el servidor ya lo borra por su cuenta: revocar, rechazar,
  /// conceder a otra persona).
  Future<void> borrarSoloLocal(String persona) async {
    await _purgarLocalYSubidas(persona);
    await _borrarPendientes(persona, {TipoColaPareja.salidaCompartidaBorrar});
  }

  /// Pone en la cola `hab_pareja_revocar('bici_salida')` (idempotente; no repite
  /// si ya hay una esperando). Mientras espere, no se sube nada.
  Future<void> encolarRevocacion(String persona) async {
    final cola = _cola;
    if (cola == null) return;
    if (await hayRevocacionPendiente(persona)) return;
    await cola.encolar(
      tipo: TipoColaPareja.revocar,
      id: uuidV5(
        espacioIdsBici,
        'cola|${TipoColaPareja.revocar}|$persona|'
        '${_reloj().microsecondsSinceEpoch}',
      ),
      carga: cargaDeRevocar,
      personaId: persona,
    );
  }

  /// ¿Espera en la cola una revocación de [persona]?
  Future<bool> hayRevocacionPendiente(String persona) async {
    final filas =
        await (_base.select(_base.pendientes)..where(
              (t) =>
                  t.personaId.equals(persona) &
                  t.tipo.equals(TipoColaPareja.revocar) &
                  t.estado.equalsValue(EstadoPendiente.pendiente),
            ))
            .get();
    return filas.isNotEmpty;
  }

  // ------------------------------------------------------------------ interno

  static DateTime _aSegundos(DateTime t) => DateTime.fromMillisecondsSinceEpoch(
    t.millisecondsSinceEpoch ~/ 1000 * 1000,
  );

  /// Guarda la fila local; el sello **nunca retrocede** para ese día.
  Future<DateTime> _escribirLocal(
    String persona,
    String dia,
    String inicio,
    int duracionMin, {
    required bool porCompartir,
  }) async {
    final anterior =
        await (_base.select(_base.biciSalidaCompartida)
              ..where((t) => t.personaId.equals(persona) & t.fecha.equals(dia)))
            .getSingleOrNull();
    final ahora = _aSegundos(_reloj());
    final sello = anterior != null && anterior.modificadoEn.isAfter(ahora)
        ? anterior.modificadoEn
        : ahora;
    await _base
        .into(_base.biciSalidaCompartida)
        .insertOnConflictUpdate(
          BiciSalidaCompartidaCompanion(
            personaId: Value(persona),
            fecha: Value(dia),
            inicio: Value(inicio),
            duracionPrevistaMin: Value(duracionMin),
            porCompartir: Value(porCompartir),
            modificadoEn: Value(sello),
          ),
        );
    return sello;
  }

  /// Revisa que la carga sea exactamente la de la tabla (cuatro columnas, ninguna
  /// de ruta o lugar) y la encola.
  Future<void> _encolarSubida(
    String persona,
    String dia,
    String inicio,
    int duracionMin,
    DateTime sello,
  ) async {
    final cola = _cola;
    if (cola == null) return;
    final carga = <String, Object?>{
      'fecha': dia,
      'inicio': inicio,
      'duracion_prevista_min': duracionMin,
      'modificado_en': sello.toUtc().toIso8601String(),
    };
    final permitidas = columnasQueSeMandanPareja[tablaSalidaCompartida]!;
    for (final k in carga.keys) {
      if (!permitidas.contains(k) || claveProhibidaEnSalidaCompartida(k)) {
        throw SalidaCompartidaInvalida(k);
      }
    }
    // Mismo cambio, misma entrada (idempotente); otro cambio del mismo día, otra
    // entrada: el servidor se queda con el `modificado_en` más reciente.
    final huella = sha1.convert(utf8.encode(jsonEncode(carga))).toString();
    await cola.encolar(
      tipo: TipoColaPareja.salidaCompartida,
      id: uuidV5(
        espacioIdsBici,
        'cola|${TipoColaPareja.salidaCompartida}|$persona|$dia|'
        '${sello.millisecondsSinceEpoch}|$huella',
      ),
      carga: carga,
      personaId: persona,
    );
  }

  Future<void> _encolarBorrado(
    String persona,
    Map<String, Object?> carga,
    String clave,
  ) async {
    final cola = _cola;
    if (cola == null) return;
    await cola.encolar(
      tipo: TipoColaPareja.salidaCompartidaBorrar,
      id: uuidV5(
        espacioIdsBici,
        'cola|${TipoColaPareja.salidaCompartidaBorrar}|$persona|$clave|'
        '${_reloj().microsecondsSinceEpoch}',
      ),
      carga: carga,
      personaId: persona,
    );
  }

  /// Borra de [base] la copia local de lo que [persona] compartió, **sin tocar la
  /// cola**: lo hacen salir, una baja o quitar a la persona de la tablet (lo que
  /// ya está en el servidor se vuelve a traer al abrir).
  static Future<void> borrarCopiaLocal(BaseLocal base, String persona) =>
      (base.delete(
        base.biciSalidaCompartida,
      )..where((t) => t.personaId.equals(persona))).go();

  Future<void> _purgarLocalYSubidas(String persona) async {
    await borrarCopiaLocal(_base, persona);
    await _borrarPendientes(persona, {TipoColaPareja.salidaCompartida});
  }

  Future<void> _borrarPendientes(String persona, Set<String> tipos) =>
      (_base.delete(
        _base.pendientes,
      )..where((t) => t.personaId.equals(persona) & t.tipo.isIn(tipos))).go();

  Future<void> _quitarSubidasPendientes(String persona, String dia) async {
    final filas =
        await (_base.select(_base.pendientes)..where(
              (t) =>
                  t.personaId.equals(persona) &
                  t.tipo.equals(TipoColaPareja.salidaCompartida),
            ))
            .get();
    for (final f in filas) {
      try {
        if ((jsonDecode(f.carga) as Map)['fecha'] != dia) continue;
      } catch (_) {
        continue;
      }
      await (_base.delete(
        _base.pendientes,
      )..where((t) => t.id.equals(f.id))).go();
    }
  }
}
