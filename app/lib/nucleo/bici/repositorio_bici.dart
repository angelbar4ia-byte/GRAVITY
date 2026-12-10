/// Repositorio local de la **bicicleta** y de los **enlaces de música** (Fase 8,
/// B3): **local primero**.
///
/// Todo lo que la persona hace (perfil, bicicletas, mantenimientos y lecturas
/// del odómetro, salidas y enlaces de música) se guarda **primero** en las
/// tablas locales (drift, espejo de `hab_bici_*` y `hab_musica_listas`) y, en
/// la misma operación, se **encola** para subirlo con los tipos `habitos.bici_*`
/// y `habitos.musica_lista` (`contrato_bici.dart`). Sin red todo funciona; al
/// volver la señal la cola sube con **el mismo id** y el reintento no duplica
/// (CA-B-24). **Ningún registro se escribe directo con `upsert`** a Supabase.
///
/// - **Entrada con los tipos del dominio** (`Salida`, `Bicicleta`,
///   `RegistroMantenimiento`, `PerfilBici`, `ListaMusica`): este repositorio
///   toma su `aJson()`, lo valida ([validarFilaBici]: las mismas reglas que el
///   servidor), lo guarda y lo sube tal cual. Lo que lee lo entrega como filas
///   tipadas de drift (con `aMapaServidor()`) y con conversores al dominio.
/// - **Último cambio gana:** cada escritura lleva su `modificado_en` (la hora
///   del dispositivo, que nunca retrocede para esa fila).
/// - **Ids:** la salida y el mantenimiento deben traer su id UUID v5
///   ([IdsBici]); si no coincide se rechaza (otro id para el mismo día daría
///   23505, permanente). Las bicicletas y los enlaces llevan UUID v4.
/// - **Sin ubicación, nunca:** no hay columna de ruta, trazo, latitud,
///   longitud, domicilio ni contacto, la salida no se enlaza con ninguna ruta y
///   las cargas se revisan para que ninguna clave hable de eso (CA-B-18,
///   CA-B-25). Las rutas y el contacto viven en `UbicacionLocal`.
/// - **Borrado:** [borrarBiciDe] (alcance `bicicleta`) **no toca la música**;
///   [borrarTodoDe] (alcance `todo`) sí (decisión del dueño, 25/nov/2026).
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:habitos_dominio/habitos_dominio.dart';

import '../base_local/base_local.dart';
import '../cola/borrados_pendientes.dart';
import '../cola/cola_sin_conexion.dart';
import '../cola/contrato_bici.dart';
import '../cola/contrato_pareja_bici.dart' show TipoColaPareja;
import '../gimnasio/uuid_v5.dart';
import '../musica/actividades_musica.dart';
import 'ids_bici.dart';
import 'validacion_bici.dart';

// ------------------------------------------------- preparación: forma del servidor

/// `PreparacionPersonal.aJson()` del dominio es `{catalogo: […], propios:
/// […]}`, pero `hab_bici_perfil.preparacion` es **una lista** de puntos
/// (`{id, activo}` del catálogo y `{texto}` propios; el validador del servidor
/// da 23514 a cualquier otra forma). Esta es la forma de la columna.
List<Map<String, Object?>> preparacionAFilaServidor(
  Map<String, Object?> deDominio,
) => [
  for (final c in (deDominio['catalogo'] as List? ?? const []))
    {
      'id': (c as Map)['id'],
      'activo': c['activo'],
    },
  for (final p in (deDominio['propios'] as List? ?? const []))
    {'texto': (p as Map)['texto']},
];

/// Lo contrario: de la lista de la columna al mapa que lee
/// `PreparacionPersonal.desdeJson`.
Map<String, Object?> preparacionDeFilaServidor(List<Object?> lista) => {
  'catalogo': [
    for (final e in lista)
      if (e is Map && e.containsKey('id')) {'id': e['id'], 'activo': e['activo']},
  ],
  'propios': [
    for (final e in lista)
      if (e is Map && e.containsKey('texto')) {'texto': e['texto']},
  ],
};

// ------------------------------------------------------------------- filas

/// Las filas locales como las espera el servidor (para encolar y exportar).
extension BiciPerfilComoMapa on BiciPerfilFila {
  List<Object?> get preparacionComoLista =>
      (jsonDecode(preparacion) as List).cast<Object?>();

  Map<String, Object?> aMapaServidor() => {
    'bicicleta_activa_id': bicicletaActivaId,
    'duracion_prevista_min': this.duracionPrevistaMin,
    'margen_revision_min': margenRevisionMin,
    'carga_piernas': cargaPiernas,
    'tope_aumento_pct': topeAumentoPct,
    'preparacion': preparacionComoLista,
    'intervalo_agua_min': intervaloAguaMin,
    'intervalo_comida_min': intervaloComidaMin,
    'aviso_visto_en': avisoVistoEn?.toUtc().toIso8601String(),
    'modificado_en': modificadoEn.toUtc().toIso8601String(),
  };

  /// El perfil como lo usa el dominio.
  PerfilBici aPerfil() => PerfilBici(
    bicicletaActivaId: bicicletaActivaId,
    reglas: const ReglasBicicleta().copiaCon(
      duracionPrevistaMin: this.duracionPrevistaMin,
      margenRevisionMin: margenRevisionMin,
      topeAumentoPct: topeAumentoPct,
      cargaPiernas: CargaPiernas.deId(cargaPiernas) ?? CargaPiernas.normal,
    ),
    preparacion: PreparacionPersonal.desdeJson(
      preparacionDeFilaServidor(preparacionComoLista),
    ),
    avisoVistoEn: avisoVistoEn,
  );
}

extension BiciBicicletaComoMapa on BiciBicicletaFila {
  Map<String, Object?>? get intervalosComoMapa => intervalos == null
      ? null
      : (jsonDecode(intervalos!) as Map).cast<String, Object?>();

  Map<String, Object?> aMapaServidor() => {
    'id': id,
    'nombre': nombre,
    'tipo': tipo,
    'odometro_inicial_m': odometroInicialM,
    'intervalos': intervalosComoMapa,
    'activa': activa,
    'modificado_en': modificadoEn.toUtc().toIso8601String(),
  };

  Bicicleta aBicicleta() => Bicicleta(
    id: id,
    nombre: nombre,
    tipo: TipoBicicleta.deId(tipo),
    odometroInicialM: odometroInicialM,
    intervalos: {
      for (final e in (intervalosComoMapa ?? const {}).entries)
        if (TareaMantenimiento.deId(e.key) != null)
          TareaMantenimiento.deId(e.key)!: IntervaloMantenimiento.desdeJson(
            (e.value! as Map).cast<String, Object?>(),
          ),
    },
    activa: activa,
  );
}

extension BiciMantenimientoComoMapa on BiciMantenimientoFila {
  Map<String, Object?> aMapaServidor() => {
    'id': id,
    'bicicleta_id': bicicletaId,
    'tarea': tarea,
    'fecha': fecha,
    'odometro_m': this.odometroM,
    'nota': nota,
    'modificado_en': modificadoEn.toUtc().toIso8601String(),
  };

  RegistroMantenimiento aRegistro() => RegistroMantenimiento(
    id: id,
    bicicletaId: bicicletaId,
    tarea: TareaMantenimiento.deId(tarea) ?? TareaMantenimiento.otra,
    fecha: DateTime.parse(fecha),
    odometroM: this.odometroM,
    nota: nota,
  );
}

extension BiciSalidaComoMapa on BiciSalidaFila {
  Map<String, Object?> aMapaServidor() => {
    'id': id,
    'fecha': fecha,
    'n': n,
    'bloque_id': bloqueId,
    'bicicleta_id': bicicletaId,
    'inicio': inicio,
    'duracion_min': duracionMin,
    'distancia_m': distanciaM,
    'desnivel_m': desnivelM,
    'superficie': superficie,
    'esfuerzo': esfuerzo,
    'clima': clima,
    'acompanado': acompanado,
    'estado': estado,
    'motivo': motivo,
    'modificado_en': modificadoEn.toUtc().toIso8601String(),
  };

  Salida aSalida() => Salida(
    id: id,
    fecha: DateTime.parse(fecha),
    n: n,
    bloqueId: bloqueId,
    bicicletaId: bicicletaId,
    inicioMin: inicio == null ? null : _minutosDe(inicio!),
    duracionMin: duracionMin,
    distanciaM: distanciaM,
    desnivelM: desnivelM,
    superficie: SuperficieSalida.deId(superficie),
    esfuerzo: esfuerzo,
    clima: ClimaSalida.deId(clima),
    acompanado: acompanado,
    estado: EstadoSalida.deId(estado) ?? EstadoSalida.hecha,
    motivo: MotivoOmision.deId(motivo),
  );
}

extension MusicaListaComoMapa on MusicaListaFila {
  Map<String, Object?> aMapaServidor() => {
    'id': id,
    'nombre': nombre,
    'actividad': actividad,
    'app': app,
    'enlace': enlace,
    'orden': orden,
    'modificado_en': modificadoEn.toUtc().toIso8601String(),
  };

  ListaMusica aLista() => ListaMusica(
    id: id,
    nombre: nombre,
    actividad: ActividadMusica.values.firstWhere(
      (a) => a.id == actividad,
      orElse: () => ActividadMusica.bicicleta,
    ),
    app: AppMusica.values.firstWhere(
      (a) => a.id == app,
      orElse: () => AppMusica.otra,
    ),
    enlace: enlace,
    orden: orden,
  );
}

// --------------------------------------------------------------- utilidades

String? _aIsoUtc(Object? v) {
  if (v == null) return null;
  if (v is DateTime) return v.toUtc().toIso8601String();
  if (v is String) return DateTime.tryParse(v)?.toUtc().toIso8601String();
  return null;
}

/// Hora `HH:MM` (el servidor devuelve `HH:MM:SS`).
String? _hhmm(Object? v) =>
    v is String ? (v.length >= 5 ? v.substring(0, 5) : v) : null;

int _minutosDe(String hhmm) {
  final p = hhmm.split(':');
  return int.parse(p[0]) * 60 + int.parse(p[1]);
}

/// Quita los segundos sueltos: lo que guarda drift (segundos desde 1970).
DateTime _aSegundos(DateTime t) => DateTime.fromMillisecondsSinceEpoch(
  t.millisecondsSinceEpoch ~/ 1000 * 1000,
);

/// Los ids de `ActividadMusica` del dominio de la bicicleta (las cinco de antes
/// de Música).
final List<String> _actividadesQueConoceLaBici = [
  for (final a in ActividadMusica.values) a.id,
];

String _fechaIso(DateTime f) =>
    '${f.year.toString().padLeft(4, '0')}-'
    '${f.month.toString().padLeft(2, '0')}-'
    '${f.day.toString().padLeft(2, '0')}';

class RepositorioBici {
  RepositorioBici(
    this._base, {
    this._cola,
    DateTime Function()? reloj,
  }) : _reloj = reloj ?? DateTime.now;

  final BaseLocal _base;

  /// Con cola, cada cambio se encola para subirlo. Sin ella (pruebas de lo
  /// local, demostración) solo se guarda en el equipo.
  final ColaSinConexion? _cola;
  final DateTime Function() _reloj;

  // ------------------------------------------------------------------ perfil

  Future<BiciPerfilFila?> perfil(String persona) => (_base.select(
    _base.biciPerfil,
  )..where((t) => t.personaId.equals(persona))).getSingleOrNull();

  /// El perfil como lo usa el dominio (el de por omisión si aún no hay fila).
  Future<PerfilBici> perfilDominio(String persona) async =>
      (await perfil(persona))?.aPerfil() ?? const PerfilBici();

  /// Guarda el perfil completo: reglas, lista de preparación y «Entendido».
  /// Conserva lo de la V2 (intervalos de agua y comida) que ya hubiera.
  Future<BiciPerfilFila> guardarPerfil(String persona, PerfilBici p) async {
    final actual = await perfil(persona);
    final json = p.aJson();
    final fila = <String, Object?>{
      ...json,
      'preparacion': preparacionAFilaServidor(
        (json['preparacion']! as Map).cast<String, Object?>(),
      ),
      'intervalo_agua_min': actual?.intervaloAguaMin,
      'intervalo_comida_min': actual?.intervaloComidaMin,
      'aviso_visto_en': _aIsoUtc(json['aviso_visto_en']),
    };
    await _guardar(
      tabla: 'hab_bici_perfil',
      persona: persona,
      fila: fila,
      tipo: TipoColaBici.perfil,
      clave: 'perfil',
      anterior: actual?.modificadoEn,
    );
    return (await perfil(persona))!;
  }

  /// Marca «Entendido» de la línea fija de la guía (1.2).
  Future<void> marcarAvisoVisto(String persona) async {
    final p = await perfilDominio(persona);
    await guardarPerfil(
      persona,
      PerfilBici(
        bicicletaActivaId: p.bicicletaActivaId,
        reglas: p.reglas,
        preparacion: p.preparacion,
        avisoVistoEn: _reloj().toUtc(),
      ),
    );
  }

  // -------------------------------------------------------------- bicicletas

  Future<List<BiciBicicletaFila>> bicicletas(String persona) =>
      (_base.select(_base.biciBicicletas)
            ..where((t) => t.personaId.equals(persona))
            ..orderBy([(t) => OrderingTerm.asc(t.nombre)]))
          .get();

  Future<BiciBicicletaFila?> bicicleta(String persona, String id) =>
      (_base.select(_base.biciBicicletas)
            ..where((t) => t.personaId.equals(persona) & t.id.equals(id)))
          .getSingleOrNull();

  /// Agrega o cambia una bicicleta. El id es UUID v4 ([IdsBici.bicicleta]).
  Future<void> guardarBicicleta(String persona, Bicicleta b) async {
    final actual = await bicicleta(persona, b.id);
    await _guardar(
      tabla: 'hab_bici_bicicletas',
      persona: persona,
      fila: b.aJson(),
      tipo: TipoColaBici.bicicleta,
      clave: 'bici:${b.id}',
      anterior: actual?.modificadoEn,
    );
  }

  /// Quita una bicicleta. En el servidor se van también sus mantenimientos y
  /// las salidas y el perfil quedan sin bicicleta; aquí igual.
  Future<void> borrarBicicleta(String persona, String id) async {
    await _encolarBorrado(persona, TipoColaBici.bicicletaBorrar, id);
    await _base.transaction(() async {
      await (_base.delete(_base.biciMantenimientos)..where(
            (t) => t.personaId.equals(persona) & t.bicicletaId.equals(id),
          ))
          .go();
      await (_base.update(_base.biciSalidas)..where(
            (t) => t.personaId.equals(persona) & t.bicicletaId.equals(id),
          ))
          .write(const BiciSalidasCompanion(bicicletaId: Value(null)));
      await (_base.update(_base.biciPerfil)..where(
            (t) =>
                t.personaId.equals(persona) & t.bicicletaActivaId.equals(id),
          ))
          .write(const BiciPerfilCompanion(bicicletaActivaId: Value(null)));
      await (_base.delete(
        _base.biciBicicletas,
      )..where((t) => t.personaId.equals(persona) & t.id.equals(id))).go();
    });
  }

  // ----------------------------------------------------------- mantenimientos

  Future<List<BiciMantenimientoFila>> mantenimientos(
    String persona, {
    String? bicicletaId,
  }) =>
      (_base.select(_base.biciMantenimientos)
            ..where(
              (t) =>
                  t.personaId.equals(persona) &
                  (bicicletaId == null
                      ? const Constant(true)
                      : t.bicicletaId.equals(bicicletaId)),
            )
            ..orderBy([(t) => OrderingTerm.desc(t.fecha)]))
          .get();

  /// Guarda una tarea hecha o una lectura del odómetro. El id debe ser el v5
  /// de (persona, bicicleta, tarea, fecha) ([IdsBici.mantenimiento]).
  Future<void> guardarMantenimiento(
    String persona,
    RegistroMantenimiento r,
  ) async {
    final esperado = IdsBici.mantenimiento(
      persona,
      r.bicicletaId,
      r.tarea.id,
      r.fecha,
    );
    if (r.id != esperado) throw FilaBiciInvalida('hab_bici_mantenimientos', 'id');
    final actual =
        await (_base.select(_base.biciMantenimientos)
              ..where((t) => t.personaId.equals(persona) & t.id.equals(r.id)))
            .getSingleOrNull();
    await _guardar(
      tabla: 'hab_bici_mantenimientos',
      persona: persona,
      fila: r.aJson(),
      tipo: TipoColaBici.mantenimiento,
      clave: 'mant:${r.id}',
      anterior: actual?.modificadoEn,
    );
  }

  Future<void> borrarMantenimiento(String persona, String id) async {
    await _encolarBorrado(persona, TipoColaBici.mantenimientoBorrar, id);
    await (_base.delete(
      _base.biciMantenimientos,
    )..where((t) => t.personaId.equals(persona) & t.id.equals(id))).go();
  }

  // ----------------------------------------------------------------- salidas

  /// Salidas de la persona, de la más nueva a la más vieja; con [desde] y
  /// [hasta] (`AAAA-MM-DD`, incluyentes) se acota.
  Future<List<BiciSalidaFila>> salidas(
    String persona, {
    String? desde,
    String? hasta,
  }) =>
      (_base.select(_base.biciSalidas)
            ..where(
              (t) =>
                  t.personaId.equals(persona) &
                  (desde == null
                      ? const Constant(true)
                      : t.fecha.isBiggerOrEqualValue(desde)) &
                  (hasta == null
                      ? const Constant(true)
                      : t.fecha.isSmallerOrEqualValue(hasta)),
            )
            ..orderBy([
              (t) => OrderingTerm.desc(t.fecha),
              (t) => OrderingTerm.desc(t.n),
            ]))
          .get();

  Future<BiciSalidaFila?> salidaDelDia(
    String persona,
    DateTime fecha, {
    int n = 1,
  }) =>
      (_base.select(_base.biciSalidas)..where(
            (t) =>
                t.personaId.equals(persona) &
                t.fecha.equals(_fechaIso(fecha)) &
                t.n.equals(n),
          ))
          .getSingleOrNull();

  /// Guarda (o actualiza) una salida. El id debe ser el v5 de (persona, fecha,
  /// número) ([IdsBici.salida]); si no coincide se rechaza (otro id para el
  /// mismo día daría 23505). Devuelve la fila guardada.
  Future<BiciSalidaFila> guardarSalida(String persona, Salida s) async {
    final esperado = IdsBici.salida(persona, s.fecha, n: s.n);
    if (s.id != esperado) throw FilaBiciInvalida('hab_bici_salidas', 'id');
    final actual =
        await (_base.select(_base.biciSalidas)
              ..where((t) => t.personaId.equals(persona) & t.id.equals(s.id)))
            .getSingleOrNull();
    await _guardar(
      tabla: 'hab_bici_salidas',
      persona: persona,
      fila: s.aJson(),
      tipo: TipoColaBici.salida,
      clave: 'sal:${s.id}',
      anterior: actual?.modificadoEn,
    );
    return (await salidaDelDia(persona, s.fecha, n: s.n))!;
  }

  Future<void> borrarSalida(String persona, String id) async {
    await _encolarBorrado(persona, TipoColaBici.salidaBorrar, id);
    await (_base.delete(
      _base.biciSalidas,
    )..where((t) => t.personaId.equals(persona) & t.id.equals(id))).go();
  }

  // ----------------------------------------------------------------- música

  /// Las listas que la **bicicleta** conoce: las de las cinco actividades de
  /// antes. Las de las actividades nuevas de Música (cocinar, leer, trabajar,
  /// descansar y otras) **no se devuelven**: el dominio de la bici solo tiene
  /// cinco y las confundiría con listas de la bicicleta. Las ve la música
  /// (`RepositorioMusicaLocal`, `nucleo/musica/`).
  Future<List<MusicaListaFila>> listasMusica(
    String persona, {
    String? actividad,
  }) =>
      (_base.select(_base.musicaListas)
            ..where(
              (t) =>
                  t.personaId.equals(persona) &
                  t.actividad.isIn(_actividadesQueConoceLaBici) &
                  (actividad == null
                      ? const Constant(true)
                      : t.actividad.equals(actividad)),
            )
            ..orderBy([
              (t) => OrderingTerm.asc(t.orden),
              (t) => OrderingTerm.asc(t.nombre),
            ]))
          .get();

  /// Agrega o cambia un enlace de música (`https`, sin coordenadas).
  Future<void> guardarListaMusica(String persona, ListaMusica l) async {
    final actual =
        await (_base.select(_base.musicaListas)
              ..where((t) => t.personaId.equals(persona) & t.id.equals(l.id)))
            .getSingleOrNull();
    await _guardar(
      tabla: 'hab_musica_listas',
      persona: persona,
      fila: l.aJson(),
      tipo: TipoColaBici.musica,
      clave: 'mus:${l.id}',
      anterior: actual?.modificadoEn,
    );
  }

  Future<void> borrarListaMusica(String persona, String id) async {
    await _encolarBorrado(persona, TipoColaBici.musicaBorrar, id);
    await (_base.delete(
      _base.musicaListas,
    )..where((t) => t.personaId.equals(persona) & t.id.equals(id))).go();
  }

  // ------------------------------------------------------------------ borrar

  /// Borra de este equipo **lo de la bicicleta** de [persona] (alcance
  /// `bicicleta` de «Borrar mis datos»): perfil, bicicletas, mantenimientos y
  /// salidas, y, con [incluirCola], lo suyo que espera en la cola. **No toca los
  /// enlaces de música** (decisión del dueño, 25/nov/2026). Las rutas y el
  /// contacto (`ubicacion_local`) los borra `UbicacionLocal.borrarTodo`. Lo de
  /// la nube lo borra `hab_borrar_mis_datos`.
  ///
  /// Salir, baja o quitar a la persona de la tablet (M5): **sin** cola, como el
  /// resto de las copias locales; lo que aún no subió sigue esperando y sube con
  /// su sesión, y lo ya subido se vuelve a traer del servidor.
  Future<void> borrarBiciDe(String persona, {bool incluirCola = true}) =>
      _borrar(persona, incluirMusica: false, incluirCola: incluirCola);

  /// Borra de este equipo **todo**: lo de la bicicleta y los enlaces de música
  /// (alcance `todo`).
  Future<void> borrarTodoDe(String persona, {bool incluirCola = true}) =>
      _borrar(persona, incluirMusica: true, incluirCola: incluirCola);

  /// Lo que conecta «Borrar mis datos»: `incluirMusica` solo con `todo`.
  Future<void> borrarSegunAlcance(
    String persona, {
    required bool incluirMusica,
    bool incluirCola = true,
  }) => _borrar(persona, incluirMusica: incluirMusica, incluirCola: incluirCola);

  Future<void> _borrar(
    String persona, {
    required bool incluirMusica,
    required bool incluirCola,
  }) => _base.transaction(() async {
    await (_base.delete(
      _base.biciMantenimientos,
    )..where((t) => t.personaId.equals(persona))).go();
    await (_base.delete(
      _base.biciSalidas,
    )..where((t) => t.personaId.equals(persona))).go();
    await (_base.delete(
      _base.biciBicicletas,
    )..where((t) => t.personaId.equals(persona))).go();
    await (_base.delete(
      _base.biciPerfil,
    )..where((t) => t.personaId.equals(persona))).go();
    if (incluirMusica) {
      await (_base.delete(
        _base.musicaListas,
      )..where((t) => t.personaId.equals(persona))).go();
    }
    if (incluirCola) {
      // Lo de la salida compartida con la pareja (`habitos.bici_salida_compartida…`)
      // lo borra `RepositorioSalidaCompartida.borrarLoCompartido`, que además
      // **deja encolado** el `DELETE` del servidor: este barrido no se lo lleva.
      await (_base.delete(_base.pendientes)..where(
            (t) =>
                t.personaId.equals(persona) &
                t.tipo.like('${TipoColaBici.prefijoBici}%') &
                t.tipo.like('${TipoColaPareja.prefijoSalidaCompartida}%').not(),
          ))
          .go();
      if (incluirMusica) {
        await (_base.delete(_base.pendientes)..where(
              (t) =>
                  t.personaId.equals(persona) &
                  t.tipo.like('${TipoColaBici.prefijoMusica}%'),
            ))
            .go();
      }
    }
  });

  // ------------------------------------------------- bajada desde el servidor

  /// Mezcla en el equipo lo que trajo el servidor (filas con los nombres de
  /// columna de `hab_bici_*` y `hab_musica_listas`, tal como las entrega
  /// PostgREST), con el **último cambio gana** por `modificado_en`: lo local
  /// más nuevo o igual se queda. No encola nada (ya está en el servidor).
  /// Devuelve cuántas filas cambiaron en este equipo.
  ///
  /// **Respeta los borrados que esperan en la cola** (B7-M8): una salida, un
  /// mantenimiento, una bicicleta o un enlace que la persona quitó sin señal no
  /// vuelve aunque el servidor aún lo tenga. Al quitar una bicicleta, sus
  /// mantenimientos tampoco vuelven y lo que la nombraba (salidas, perfil)
  /// queda sin bicicleta, igual que al quitarla aquí.
  Future<int> fusionarDelServidor(
    String persona, {
    List<Map<String, Object?>> perfil = const [],
    List<Map<String, Object?>> bicicletas = const [],
    List<Map<String, Object?>> mantenimientos = const [],
    List<Map<String, Object?>> salidas = const [],
    List<Map<String, Object?>> listasMusica = const [],
  }) async {
    var cambiadas = 0;
    final pendientes = await borradosPendientesPorTabla(
      _base,
      persona,
      borradosBici,
    );
    final bicisQuitadas = pendientes['hab_bici_bicicletas'] ?? const {};
    await _base.transaction(() async {
      final orden = <(String, List<Map<String, Object?>>)>[
        ('hab_bici_bicicletas', bicicletas),
        ('hab_bici_perfil', perfil),
        ('hab_bici_mantenimientos', mantenimientos),
        ('hab_bici_salidas', salidas),
        ('hab_musica_listas', listasMusica),
      ];
      for (final (tabla, filas) in orden) {
        final quitados = pendientes[tabla] ?? const {};
        for (final remota in filas) {
          final fila = _normalizarRemota(tabla, remota);
          if (fila == null) continue;
          final local = await _modificadoLocal(tabla, persona, fila);
          // Un borrado pendiente de esta fila: no se trae de vuelta (si la
          // persona la volvió a crear, ya está en el equipo y se compara).
          if (local == null && quitados.contains(fila['id'])) continue;
          // Sus mantenimientos se van con la bicicleta quitada.
          if (tabla == 'hab_bici_mantenimientos' &&
              bicisQuitadas.contains(fila['bicicleta_id'])) {
            continue;
          }
          // Lo que apuntaba a la bicicleta quitada queda sin bicicleta.
          if (tabla == 'hab_bici_salidas' &&
              bicisQuitadas.contains(fila['bicicleta_id'])) {
            fila['bicicleta_id'] = null;
          }
          if (tabla == 'hab_bici_perfil' &&
              bicisQuitadas.contains(fila['bicicleta_activa_id'])) {
            fila['bicicleta_activa_id'] = null;
          }
          final remotoEn = DateTime.parse(fila['modificado_en']! as String);
          if (local != null && !_aSegundos(remotoEn).isAfter(local)) continue;
          await _escribirLocal(tabla, persona, fila, _aSegundos(remotoEn));
          cambiadas++;
        }
      }
    });
    return cambiadas;
  }

  Map<String, Object?>? _normalizarRemota(String tabla, Map<String, Object?> r) {
    final permitidas = columnasQueSeMandanBici[tabla]!;
    final fila = {
      for (final e in r.entries)
        if (permitidas.contains(e.key)) e.key: e.value,
    };
    // `actividades` (varias actividades por lista) no es de la bicicleta: se
    // aparta para validar y se conserva si es coherente con `actividad`.
    final actividadesRemotas = tabla == 'hab_musica_listas'
        ? r['actividades']
        : null;
    for (final c in const ['aviso_visto_en', 'modificado_en']) {
      if (fila.containsKey(c)) fila[c] = _aIsoUtc(fila[c]);
    }
    if (fila['inicio'] != null) fila['inicio'] = _hhmm(fila['inicio']);
    if (fila['modificado_en'] == null) return null;
    try {
      validarFilaBici(tabla, fila);
    } on FilaBiciInvalida {
      return null; // una fila ajena que no cumple las reglas: se omite
    }
    if (actividadesRemotas is List &&
        actividadesRemotas.isNotEmpty &&
        actividadesRemotas.first == fila['actividad'] &&
        actividadesRemotas.every(
          (a) => a is String && ActividadDeMusica.porId(a) != null,
        ) &&
        actividadesRemotas.toSet().length == actividadesRemotas.length) {
      fila['actividades'] = [for (final a in actividadesRemotas) a];
    }
    return fila;
  }

  // ------------------------------------------------------------------ interno

  /// Valida, encola y guarda en lo local. Devuelve el `id` de la fila (o la
  /// clave) para quien lo necesite.
  Future<String> _guardar({
    required String tabla,
    required String persona,
    required Map<String, Object?> fila,
    required String tipo,
    required String clave,
    DateTime? anterior,
  }) async {
    final ahora = _aSegundos(_reloj());
    // Nunca retrocede para esa fila (si el reloj del equipo se atrasó).
    final sello = anterior != null && anterior.isAfter(ahora)
        ? anterior
        : ahora;
    final completa = {
      ...fila,
      'modificado_en': sello.toUtc().toIso8601String(),
    };
    validarFilaBici(tabla, completa);
    // Primero la cola y después lo local, **sin** una transacción que abarque
    // las dos (ver `RepositorioGimnasio._guardar`): si algo se corta entre las
    // dos, lo peor es una fila que sube sin estar aún en el equipo, nunca un
    // cambio local que no llegue a subir.
    await _encolar(persona, tipo, clave, completa, sello);
    await _escribirLocal(tabla, persona, completa, sello);
    return (completa['id'] as String?) ?? clave;
  }

  Future<void> _encolar(
    String persona,
    String tipo,
    String clave,
    Map<String, Object?> carga,
    DateTime sello,
  ) async {
    final cola = _cola;
    if (cola == null) return;
    // Sin columnas que ponga el servidor ni nada que no esté en el grant.
    final permitidas =
        columnasQueSeMandanBici[destinosUpsertBici[tipo]!.tabla]!;
    final limpia = {
      for (final e in carga.entries)
        if (permitidas.contains(e.key)) e.key: e.value,
    };
    // Mismo cambio, misma entrada (idempotente); otro cambio de la misma fila,
    // otra entrada: el servidor se queda con el `modificado_en` más reciente.
    final huella = sha1.convert(utf8.encode(jsonEncode(limpia))).toString();
    await cola.encolar(
      tipo: tipo,
      id: uuidV5(
        espacioIdsBici,
        'cola|$tipo|$persona|$clave|${sello.millisecondsSinceEpoch}|$huella',
      ),
      carga: limpia,
      personaId: persona,
    );
  }

  Future<void> _encolarBorrado(String persona, String tipo, String id) async {
    final cola = _cola;
    if (cola == null) return;
    await cola.encolar(
      tipo: tipo,
      id: uuidV5(
        espacioIdsBici,
        'cola|$tipo|$persona|$id|${_reloj().microsecondsSinceEpoch}',
      ),
      carga: {'id': id},
      personaId: persona,
    );
  }

  Future<DateTime?> _modificadoLocal(
    String tabla,
    String persona,
    Map<String, Object?> f,
  ) async => switch (tabla) {
    'hab_bici_perfil' => (await perfil(persona))?.modificadoEn,
    'hab_bici_bicicletas' =>
      (await bicicleta(persona, f['id']! as String))?.modificadoEn,
    'hab_bici_mantenimientos' =>
      (await (_base.select(_base.biciMantenimientos)..where(
                (t) =>
                    t.personaId.equals(persona) &
                    t.id.equals(f['id']! as String),
              ))
              .getSingleOrNull())
          ?.modificadoEn,
    'hab_bici_salidas' =>
      (await (_base.select(_base.biciSalidas)..where(
                (t) =>
                    t.personaId.equals(persona) &
                    t.id.equals(f['id']! as String),
              ))
              .getSingleOrNull())
          ?.modificadoEn,
    'hab_musica_listas' =>
      (await (_base.select(_base.musicaListas)..where(
                (t) =>
                    t.personaId.equals(persona) &
                    t.id.equals(f['id']! as String),
              ))
              .getSingleOrNull())
          ?.modificadoEn,
    _ => null,
  };

  /// Escribe la fila (ya validada) en la tabla local.
  Future<void> _escribirLocal(
    String tabla,
    String persona,
    Map<String, Object?> f,
    DateTime sello,
  ) async {
    DateTime? instante(Object? v) =>
        v == null ? null : DateTime.parse(v as String).toUtc();
    switch (tabla) {
      case 'hab_bici_perfil':
        await _base
            .into(_base.biciPerfil)
            .insertOnConflictUpdate(
              BiciPerfilCompanion(
                personaId: Value(persona),
                bicicletaActivaId: Value(f['bicicleta_activa_id'] as String?),
                duracionPrevistaMin: Value(f['duracion_prevista_min']! as int),
                margenRevisionMin: Value(f['margen_revision_min']! as int),
                cargaPiernas: Value(f['carga_piernas']! as String),
                topeAumentoPct: Value(f['tope_aumento_pct']! as int),
                preparacion: Value(jsonEncode(f['preparacion'])),
                intervaloAguaMin: Value(f['intervalo_agua_min'] as int?),
                intervaloComidaMin: Value(f['intervalo_comida_min'] as int?),
                avisoVistoEn: Value(instante(f['aviso_visto_en'])),
                modificadoEn: Value(sello),
              ),
            );
      case 'hab_bici_bicicletas':
        await _base
            .into(_base.biciBicicletas)
            .insertOnConflictUpdate(
              BiciBicicletasCompanion(
                id: Value(f['id']! as String),
                personaId: Value(persona),
                nombre: Value(f['nombre']! as String),
                tipo: Value(f['tipo'] as String?),
                odometroInicialM: Value(f['odometro_inicial_m']! as int),
                intervalos: Value(
                  f['intervalos'] == null ? null : jsonEncode(f['intervalos']),
                ),
                activa: Value(f['activa']! as bool),
                modificadoEn: Value(sello),
              ),
            );
      case 'hab_bici_mantenimientos':
        await _base
            .into(_base.biciMantenimientos)
            .insertOnConflictUpdate(
              BiciMantenimientosCompanion(
                id: Value(f['id']! as String),
                personaId: Value(persona),
                bicicletaId: Value(f['bicicleta_id']! as String),
                tarea: Value(f['tarea']! as String),
                fecha: Value(f['fecha']! as String),
                odometroM: Value(f['odometro_m'] as int?),
                nota: Value(f['nota'] as String?),
                modificadoEn: Value(sello),
              ),
            );
      case 'hab_bici_salidas':
        await _base
            .into(_base.biciSalidas)
            .insertOnConflictUpdate(
              BiciSalidasCompanion(
                id: Value(f['id']! as String),
                personaId: Value(persona),
                fecha: Value(f['fecha']! as String),
                n: Value(f['n']! as int),
                bloqueId: Value(f['bloque_id'] as String?),
                bicicletaId: Value(f['bicicleta_id'] as String?),
                inicio: Value(_hhmm(f['inicio'])),
                duracionMin: Value(f['duracion_min'] as int?),
                distanciaM: Value(f['distancia_m'] as int?),
                desnivelM: Value(f['desnivel_m'] as int?),
                superficie: Value(f['superficie'] as String?),
                esfuerzo: Value(f['esfuerzo'] as int?),
                clima: Value(f['clima'] as String?),
                acompanado: Value(f['acompanado']! as bool),
                estado: Value(f['estado']! as String),
                motivo: Value(f['motivo'] as String?),
                modificadoEn: Value(sello),
              ),
            );
      case 'hab_musica_listas':
        // Una lista de varias actividades (Música, 8/dic/2026): la bici solo
        // conoce `actividad`. Si la fila trae `actividades` (de la bajada del
        // servidor), se guarda; si no, se conservan las que ya tenía **mientras
        // su primera siga siendo `actividad`** (así lo hace el servidor) y, si no,
        // la lista pasa a ser solo de `actividad`.
        final principal = f['actividad']! as String;
        final trae = f['actividades'];
        final previas =
            trae is List
            ? null
            : await (_base.select(_base.musicaListas)..where(
                    (t) =>
                        t.personaId.equals(persona) &
                        t.id.equals(f['id']! as String),
                  ))
                  .getSingleOrNull();
        final actividadesLocal = trae is List
            ? jsonEncode(trae)
            : (previas != null &&
                  actividadesDeFila(previas.actividades, previas.actividad)
                          .first
                          .id ==
                      principal)
            ? previas.actividades
            : jsonEncode([principal]);
        await _base
            .into(_base.musicaListas)
            .insertOnConflictUpdate(
              MusicaListasCompanion(
                id: Value(f['id']! as String),
                personaId: Value(persona),
                nombre: Value(f['nombre']! as String),
                actividad: Value(principal),
                actividades: Value(actividadesLocal),
                app: Value(f['app']! as String),
                enlace: Value(f['enlace']! as String),
                orden: Value(f['orden']! as int),
                modificadoEn: Value(sello),
              ),
            );
      default:
        throw FilaBiciInvalida(tabla, 'tabla');
    }
  }
}
