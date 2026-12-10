/// Repositorio local de la **música por actividad** (Fase 8, M3): **local
/// primero**, la misma cola y la misma tabla que ya usaba la bicicleta
/// (`hab_musica_listas`, tipos `habitos.musica_lista` y
/// `habitos.musica_lista_borrar`) pero con **varias actividades por lista** y las
/// diez actividades (spec `fase-8-musica.md` 4, 5 y 9.3; decisiones del dueño
/// del 8/dic/2026).
///
/// Implementa el puerto neutral [RepositorioMusica] para **una persona**:
///
/// - **Validación previa igual al servidor** ([validarFilaMusica]): diez ids, de
///   1 a 10 sin repetir, la primera es `actividad`, anfitrión exacto de los 27,
///   `orden` de 1 a 20, tope de 100 listas (y de 20 por actividad, regla de la
///   app). Lo que el servidor rechazaría (23514, 54000) **no entra a la cola**.
/// - **Limpia al guardar** los parámetros de seguimiento del enlace (`si`,
///   `utm_*`) sin romper el enlace ([limpiarEnlaceDeMusica], PM-07).
/// - **Local primero y cola:** cada cambio se guarda en la tabla local y se
///   encola con el mismo id (v4 de la lista) para que el reintento no duplique;
///   el servidor se queda con el `modificado_en` más reciente (**último gana**).
///   Nunca se escribe directo con `upsert`.
/// - **Sin historial** (PM-04, CA-M-09): no hay ninguna operación que guarde qué
///   lista se abrió ni cuándo, y la tabla local no tiene columna para eso.
/// - **Borrado:** [borrarTodoDe] es el alcance `musica` de «Borrar mis datos»
///   (el servidor lo hace con `hab_borrar_mis_datos('musica')`; aquí, lo local y
///   lo que esperaba en la cola). `bicicleta` y `entrenamiento` **no** las tocan.
/// - **Bajada del servidor** ([fusionarDelServidor]): último gana por
///   `modificado_en` y **respeta los borrados que esperan en la cola** (B7-M8).
library;

import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';

import '../base_local/base_local.dart';
import '../cola/borrados_pendientes.dart';
import '../cola/cola_sin_conexion.dart';
import '../cola/contrato_musica.dart';
import '../gimnasio/uuid_v5.dart';
import 'actividades_musica.dart';
import 'contrato_musica.dart';
import 'enlaces_musica.dart';
import 'ids_musica.dart';
import 'lector_musica.dart';
import 'sugerencia_musica.dart';
import 'validacion_musica.dart';

/// Quita los segundos sueltos: lo que guarda drift (segundos desde 1970).
DateTime _aSegundos(DateTime t) => DateTime.fromMillisecondsSinceEpoch(
  t.millisecondsSinceEpoch ~/ 1000 * 1000,
);

String? _aIsoUtc(Object? v) {
  if (v == null) return null;
  if (v is DateTime) return v.toUtc().toIso8601String();
  if (v is String) return DateTime.tryParse(v)?.toUtc().toIso8601String();
  return null;
}

/// La fila local como lista del contrato (las actividades se derivan de
/// `actividad` si la columna está vacía o no se puede leer).
extension MusicaListaComoLista on MusicaListaFila {
  ListaDeMusica aListaDeMusica() => ListaDeMusica(
    id: id,
    nombre: nombre,
    actividades: actividadesDeFila(actividades, actividad),
    enlace: enlace,
    orden: orden,
    app: app,
    modificadoEn: modificadoEn.toUtc(),
  );

  /// Con los nombres de columna del servidor (lo que entrega PostgREST).
  Map<String, Object?> aMapaServidorMusica() => {
    'id': id,
    'nombre': nombre,
    'actividad': actividad,
    'actividades': [for (final a in actividadesDeFila(actividades, actividad)) a.id],
    'app': app,
    'enlace': enlace,
    'orden': orden,
    'modificado_en': modificadoEn.toUtc().toIso8601String(),
  };
}

/// Borra de este equipo **lo de la música** de [persona] (alcance `musica` de
/// «Borrar mis datos» y la parte de música del alcance `todo`): las listas y,
/// con [incluirCola], lo suyo que esperaba en la cola (`habitos.musica_*`).
/// Lo de la nube lo borra `hab_borrar_mis_datos`.
Future<void> borrarMusicaLocalDe(
  BaseLocal base,
  String persona, {
  bool incluirCola = true,
}) => base.transaction(() async {
  await (base.delete(
    base.musicaListas,
  )..where((t) => t.personaId.equals(persona))).go();
  if (incluirCola) {
    await (base.delete(base.pendientes)..where(
          (t) =>
              t.personaId.equals(persona) &
              t.tipo.like('${TipoColaMusica.prefijo}%'),
        ))
        .go();
  }
});

/// El repositorio de **una** persona.
class RepositorioMusicaLocal implements RepositorioMusica {
  RepositorioMusicaLocal(
    this._base, {
    required this.persona,
    this._cola,
    DateTime Function()? reloj,
  }) : _reloj = reloj ?? DateTime.now;

  final BaseLocal _base;

  /// A quién pertenecen las listas.
  final String persona;

  /// Con cola, cada cambio se encola para subirlo. Sin ella (pruebas de lo
  /// local, demostración) solo se guarda en el equipo.
  final ColaSinConexion? _cola;
  final DateTime Function() _reloj;

  final StreamController<void> _cambios = StreamController<void>.broadcast();

  @override
  bool get disponible => true;

  @override
  Stream<void> get cambios => _cambios.stream;

  /// Cierra el avisador de cambios (al soltar el repositorio).
  Future<void> cerrar() => _cambios.close();

  void _avisar() {
    if (!_cambios.isClosed) _cambios.add(null);
  }

  // ------------------------------------------------------------------- leer

  Future<List<ListaDeMusica>> _todas() async {
    final filas = await (_base.select(
      _base.musicaListas,
    )..where((t) => t.personaId.equals(persona))).get();
    return ordenarListasDeMusica([for (final f in filas) f.aListaDeMusica()]);
  }

  @override
  Future<List<ListaDeMusica>> listas({ActividadDeMusica? actividad}) async {
    final todas = await _todas();
    return actividad == null ? todas : listasDeActividad(todas, actividad);
  }

  @override
  Future<ListaDeMusica?> sugerida(ActividadDeMusica actividad) async =>
      listaSugeridaPara(await _todas(), actividad);

  // ----------------------------------------------------------------- guardar

  /// Las actividades que pide la persona: de 1 a 10, sin repetir.
  void _exigirActividades(List<ActividadDeMusica> actividades) {
    if (actividades.isEmpty) throw const MusicaInvalida('actividades', motivo: 'vacia');
    if (actividades.length > maximoActividadesPorLista) {
      throw const MusicaInvalida('actividades', motivo: 'muchas');
    }
    if (actividades.toSet().length != actividades.length) {
      throw const MusicaInvalida('actividades', motivo: 'repetida');
    }
  }

  Map<String, Object?> _fila({
    required String id,
    required String nombre,
    required String enlace,
    required List<ActividadDeMusica> actividades,
    required int orden,
    required DateTime sello,
  }) => {
    'id': id,
    'nombre': nombre,
    'actividad': actividades.isEmpty ? null : actividades.first.id,
    'actividades': [for (final a in actividades) a.id],
    'app': servicioDeEnlace(enlace)?.app ?? 'otra',
    'enlace': enlace,
    'orden': orden,
    'modificado_en': sello.toUtc().toIso8601String(),
  };

  /// Valida la fila como el servidor; un campo malo es un [MusicaInvalida].
  void _validar(Map<String, Object?> fila) {
    try {
      validarFilaMusica(fila);
    } on FilaMusicaInvalida catch (e) {
      throw MusicaInvalida(e.campo, motivo: e.motivo);
    }
  }

  /// Los topes: 100 listas por persona y 20 por actividad (las actividades que
  /// la lista **gana** respecto a [actual]).
  void _exigirTopes(
    List<ListaDeMusica> todas,
    List<ActividadDeMusica> actividades, {
    required String id,
    ListaDeMusica? actual,
  }) {
    final otras = todas.where((l) => l.id != id).toList();
    if (actual == null && todas.length >= maximoListasDeMusica) {
      throw const MusicaTopeDeListas();
    }
    for (final a in actividades) {
      if (actual != null && actual.sirveA(a)) continue;
      if (otras.where((l) => l.sirveA(a)).length >= maximoListasPorActividad) {
        throw MusicaActividadLlena(a);
      }
    }
  }

  @override
  Future<ListaDeMusica> guardar({
    String? id,
    required String nombre,
    required String enlace,
    required List<ActividadDeMusica> actividades,
  }) async {
    final todas = await _todas();
    ListaDeMusica? actual;
    if (id != null) {
      for (final l in todas) {
        if (l.id == id) actual = l;
      }
      if (actual == null) throw const MusicaListaNoExiste();
    }
    final idFinal = id ?? IdsMusica.lista();
    final nombreLimpio = nombre.trim();
    final enlaceLimpio = limpiarEnlaceDeMusica(enlace);

    // Primero lo que la persona escribió (con un orden provisional válido).
    _exigirActividades(actividades);
    _validar(
      _fila(
        id: idFinal,
        nombre: nombreLimpio,
        enlace: enlaceLimpio,
        actividades: actividades,
        orden: actual?.orden ?? ordenMinimoDeMusica,
        sello: _reloj(),
      ),
    );

    // Luego los topes y el orden.
    _exigirTopes(todas, actividades, id: idFinal, actual: actual);
    final principal = actividades.first;
    final orden = actual != null && actual.principal == principal
        ? actual.orden
        : siguienteOrdenParaActividades(
            todas.where((l) => l.id != idFinal),
            actividades,
          );

    return _escribir(
      id: idFinal,
      nombre: nombreLimpio,
      enlace: enlaceLimpio,
      actividades: actividades,
      orden: orden,
      anterior: actual?.modificadoEn,
    );
  }

  @override
  Future<ListaDeMusica> restaurar(ListaDeMusica lista) async {
    final todas = await _todas();
    final actividades = List<ActividadDeMusica>.of(lista.actividades);
    final nombreLimpio = lista.nombre.trim();
    final enlaceLimpio = limpiarEnlaceDeMusica(lista.enlace);
    _exigirActividades(actividades);
    _validar(
      _fila(
        id: lista.id,
        nombre: nombreLimpio,
        enlace: enlaceLimpio,
        actividades: actividades,
        orden: lista.orden,
        sello: _reloj(),
      ),
    );
    ListaDeMusica? actual;
    for (final l in todas) {
      if (l.id == lista.id) actual = l;
    }
    _exigirTopes(todas, actividades, id: lista.id, actual: actual);
    // El borrado que aún esperaba en la cola ya no corresponde: si se mandara,
    // se llevaría la lista que acaba de volver.
    await _cancelarBorradoPendiente(lista.id);
    return _escribir(
      id: lista.id,
      nombre: nombreLimpio,
      enlace: enlaceLimpio,
      actividades: actividades,
      orden: lista.orden,
      anterior: actual?.modificadoEn ?? lista.modificadoEn,
    );
  }

  /// Valida, encola y guarda en lo local una lista ya revisada.
  Future<ListaDeMusica> _escribir({
    required String id,
    required String nombre,
    required String enlace,
    required List<ActividadDeMusica> actividades,
    required int orden,
    DateTime? anterior,
  }) async {
    final ahora = _aSegundos(_reloj());
    // Nunca retrocede para esa fila (si el reloj del equipo se atrasó).
    final ant = anterior == null ? null : _aSegundos(anterior.toLocal());
    final sello = ant != null && ant.isAfter(ahora) ? ant : ahora;
    final fila = _fila(
      id: id,
      nombre: nombre,
      enlace: enlace,
      actividades: actividades,
      orden: orden,
      sello: sello,
    );
    _validar(fila);
    // Primero la cola y después lo local, sin una transacción que abarque las
    // dos (como `RepositorioBici`): si algo se corta entre las dos, lo peor es
    // una fila que sube sin estar aún en el equipo, nunca un cambio local que no
    // llegue a subir.
    await _encolar(fila, sello);
    await _escribirLocal(fila, sello);
    _avisar();
    return ListaDeMusica(
      id: id,
      nombre: nombre,
      actividades: actividades,
      enlace: enlace,
      orden: orden,
      app: fila['app']! as String,
      modificadoEn: sello.toUtc(),
    );
  }

  // ------------------------------------------------------------------ quitar

  @override
  Future<void> quitar(String id) async {
    await _encolarBorrado(id);
    await (_base.delete(
      _base.musicaListas,
    )..where((t) => t.personaId.equals(persona) & t.id.equals(id))).go();
    _avisar();
  }

  // ------------------------------------------------------------ poner primero

  @override
  Future<void> ponerPrimero(
    String id, {
    required ActividadDeMusica actividad,
  }) async {
    final todas = await _todas();
    ListaDeMusica? elegida;
    for (final l in todas) {
      if (l.id == id) elegida = l;
    }
    if (elegida == null) throw const MusicaListaNoExiste();
    if (!elegida.sirveA(actividad)) {
      throw const MusicaInvalida('actividades', motivo: 'principal');
    }
    final cambios = ordenesAlPonerPrimero(todas, id, actividad);
    for (final l in todas) {
      final nuevo = cambios[l.id];
      if (nuevo == null) continue;
      await _escribir(
        id: l.id,
        nombre: l.nombre,
        enlace: l.enlace,
        actividades: l.actividades,
        orden: nuevo,
        anterior: l.modificadoEn,
      );
    }
  }

  // ------------------------------------------------------------------ borrar

  /// Borra de este equipo lo de la música de la persona (alcance `musica`).
  Future<void> borrarTodoDe({bool incluirCola = true}) =>
      borrarMusicaLocalDe(_base, persona, incluirCola: incluirCola);

  // ------------------------------------------------- bajada desde el servidor

  /// Mezcla en el equipo lo que trajo el servidor (filas con los nombres de
  /// columna de `hab_musica_listas`, tal como las entrega PostgREST), con el
  /// **último cambio gana** por `modificado_en`: lo local más nuevo o igual se
  /// queda. No encola nada (ya está en el servidor). Devuelve cuántas filas
  /// cambiaron en este equipo.
  ///
  /// **Respeta los borrados que esperan en la cola** (B7-M8): una lista que la
  /// persona quitó sin señal no vuelve aunque el servidor aún la tenga. Una fila
  /// ajena que no cumple las reglas (o que no trae `modificado_en`) se omite. Si
  /// el servidor no trae `actividades` (versión anterior), se deriva de
  /// `actividad`.
  Future<int> fusionarDelServidor(List<Map<String, Object?>> filas) async {
    var cambiadas = 0;
    final pendientes = await borradosPendientesPorTabla(_base, persona, {
      TipoColaMusica.listaBorrar: tablaListasDeMusica,
    });
    final quitados = pendientes[tablaListasDeMusica] ?? const <String>{};
    await _base.transaction(() async {
      for (final remota in filas) {
        final fila = _normalizarRemota(remota);
        if (fila == null) continue;
        final id = fila['id']! as String;
        final local =
            await (_base.select(_base.musicaListas)..where(
                  (t) => t.personaId.equals(persona) & t.id.equals(id),
                ))
                .getSingleOrNull();
        // Un borrado pendiente de esta fila: no se trae de vuelta (si la persona
        // la volvió a crear, ya está en el equipo y se compara).
        if (local == null && quitados.contains(id)) continue;
        final remotoEn = _aSegundos(
          DateTime.parse(fila['modificado_en']! as String),
        );
        if (local != null &&
            !remotoEn.isAfter(_aSegundos(local.modificadoEn))) {
          continue;
        }
        await _escribirLocal(fila, remotoEn);
        cambiadas++;
      }
    });
    if (cambiadas > 0) _avisar();
    return cambiadas;
  }

  /// Baja las listas con [lector] y las mezcla. `0` si no se pudo leer (sin
  /// red): la app sigue con lo local.
  Future<int> traerDelServidor(LectorMusica lector) async {
    final filas = await lector.leer();
    if (filas == null) return 0;
    return fusionarDelServidor(filas);
  }

  Map<String, Object?>? _normalizarRemota(Map<String, Object?> r) {
    final fila = <String, Object?>{
      for (final e in r.entries)
        if (columnasQueSeMandanMusica.contains(e.key)) e.key: e.value,
    };
    fila['modificado_en'] = _aIsoUtc(fila['modificado_en']);
    if (fila['modificado_en'] == null) return null;
    final actividad = fila['actividad'];
    final crudas = fila['actividades'];
    if (crudas == null && actividad is String) {
      fila['actividades'] = [actividad];
    } else if (crudas is List) {
      fila['actividades'] = [for (final a in crudas) a];
    }
    try {
      validarFilaMusica(fila);
    } on FilaMusicaInvalida {
      return null; // una fila ajena que no cumple las reglas: se omite
    }
    return fila;
  }

  // ------------------------------------------------------------------ interno

  Future<void> _encolar(Map<String, Object?> fila, DateTime sello) async {
    final cola = _cola;
    if (cola == null) return;
    // Solo lo que el servidor admite y nada de historial, cuenta ni token.
    final limpia = {
      for (final e in fila.entries)
        if (columnasQueSeMandanMusica.contains(e.key) &&
            !claveHablaDeHistorialMusica(e.key))
          e.key: e.value,
    };
    // Mismo cambio, misma entrada (idempotente); otro cambio de la misma fila,
    // otra entrada: el servidor se queda con el `modificado_en` más reciente.
    final huella = sha1.convert(utf8.encode(jsonEncode(limpia))).toString();
    await cola.encolar(
      tipo: TipoColaMusica.lista,
      id: uuidV5(
        espacioIdsMusica,
        'cola|${TipoColaMusica.lista}|$persona|${fila['id']}|'
        '${sello.millisecondsSinceEpoch}|$huella',
      ),
      carga: limpia,
      personaId: persona,
    );
  }

  Future<void> _encolarBorrado(String id) async {
    final cola = _cola;
    if (cola == null) return;
    await cola.encolar(
      tipo: TipoColaMusica.listaBorrar,
      id: uuidV5(
        espacioIdsMusica,
        'cola|${TipoColaMusica.listaBorrar}|$persona|$id|'
        '${_reloj().microsecondsSinceEpoch}',
      ),
      carga: {'id': id},
      personaId: persona,
    );
  }

  /// Marca como descartados los borrados de [id] que aún esperan en la cola.
  Future<void> _cancelarBorradoPendiente(String id) async {
    final esperan =
        await (_base.select(_base.pendientes)..where(
              (t) =>
                  t.personaId.equals(persona) &
                  t.tipo.equals(TipoColaMusica.listaBorrar) &
                  t.estado.equalsValue(EstadoPendiente.pendiente),
            ))
            .get();
    for (final f in esperan) {
      try {
        if ((jsonDecode(f.carga) as Map)['id'] != id) continue;
      } catch (_) {
        continue;
      }
      await (_base.update(_base.pendientes)..where((t) => t.id.equals(f.id)))
          .write(
            PendientesCompanion(estado: Value(EstadoPendiente.descartado)),
          );
    }
  }

  Future<void> _escribirLocal(Map<String, Object?> f, DateTime sello) async {
    final ids = [for (final a in (f['actividades']! as List)) a as String];
    await _base
        .into(_base.musicaListas)
        .insertOnConflictUpdate(
          MusicaListasCompanion(
            id: Value(f['id']! as String),
            personaId: Value(persona),
            nombre: Value((f['nombre']! as String).trim()),
            actividad: Value(f['actividad']! as String),
            actividades: Value(jsonEncode(ids)),
            app: Value(f['app']! as String),
            enlace: Value(f['enlace']! as String),
            orden: Value(f['orden']! as int),
            modificadoEn: Value(sello),
          ),
        );
  }
}
