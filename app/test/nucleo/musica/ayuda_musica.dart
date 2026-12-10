/// Ayudas de las pruebas de la música: un equipo (base local en memoria, cola y
/// repositorio de una persona) contra el servidor simulado de las tablas `hab_*`
/// (`test/nucleo/bici/servidor_hab_simulado.dart`, ampliado con la música). Los
/// ejemplos (listas, enlaces, nombres) son **inventados**.
library;

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/cola/cola_sin_conexion.dart';
import 'package:gravity/nucleo/cola/contrato_gimnasio.dart';
import 'package:gravity/nucleo/cola/enviador_supabase.dart';
import 'package:gravity/nucleo/musica/actividades_musica.dart';
import 'package:gravity/nucleo/musica/repositorio_musica.dart';
import 'package:gravity/nucleo/sensibles/mis_datos.dart'
    show funcionBorrarMisDatos, tipoColaBorrado;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../bici/servidor_hab_simulado.dart';

const persona = 'uid-ana';
const otraPersona = 'uid-beto';

const spotify = 'https://open.spotify.com/playlist/abc123';
const amazon = 'https://music.amazon.com.mx/playlists/B0EJEMPLO';
const youtubeMusic = 'https://music.youtube.com/playlist?list=PLejemplo';

/// Un equipo de una persona. [cerrar] en el `tearDown`.
class EquipoMusica {
  EquipoMusica._(
    this.servidor,
    this.cliente,
    this.base,
    this.cola,
    this.repo,
    this._reloj,
  );

  final ServidorHabSimulado servidor;
  final SupabaseClient cliente;
  final BaseLocal base;
  final ColaSinConexion cola;
  final RepositorioMusicaLocal repo;
  final _Reloj _reloj;

  /// Adelanta el reloj de este equipo.
  void adelantar(Duration d) => _reloj.ahora = _reloj.ahora.add(d);
  DateTime get ahora => _reloj.ahora;

  static Future<EquipoMusica> abrir({
    ServidorHabSimulado? servidor,
    String quien = persona,
    bool conCola = true,
    DateTime? ahora,
  }) async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final s = servidor ?? await ServidorHabSimulado.iniciar();
    s.pareja.persona(quien, 'Persona de ejemplo');
    final c = await s.cliente(quien);
    final b = BaseLocal.enMemoria();
    final reloj = _Reloj(ahora ?? DateTime(2026, 12, 8, 10));
    final cola = ColaSinConexion(
      base: b,
      enviador: EnviadorSupabase(
        c,
        tablas: const {},
        upserts: destinosUpsertDeLaApp,
        borrados: borradosDeLaApp,
        funciones: {tipoColaBorrado: funcionBorrarMisDatos},
      ),
      reloj: () => reloj.ahora,
    );
    return EquipoMusica._(
      s,
      c,
      b,
      cola,
      RepositorioMusicaLocal(
        b,
        persona: quien,
        cola: conCola ? cola : null,
        reloj: () => reloj.ahora,
      ),
      reloj,
    );
  }

  /// Los registros de la cola de un tipo.
  Future<List<RegistroPendiente>> pendientes([String? tipo]) async => [
    for (final r in await cola.registros())
      if (tipo == null || r.tipo == tipo) r,
  ];

  Future<void> cerrar({bool cerrarServidor = true}) async {
    await repo.cerrar();
    await cola.cerrar();
    await cliente.dispose();
    await base.close();
    if (cerrarServidor) await servidor.cerrar();
  }
}

class _Reloj {
  _Reloj(this.ahora);
  DateTime ahora;
}

/// Guarda una lista de ejemplo.
extension EjemplosDeLista on RepositorioMusicaLocal {
  Future<void> ejemplo(
    String nombre, {
    List<ActividadDeMusica> actividades = const [ActividadDeMusica.cocinar],
    String enlace = spotify,
  }) async {
    await guardar(nombre: nombre, enlace: enlace, actividades: actividades);
  }
}
