/// Datos sensibles de Hábitos en la app (Fase 3, D13, D21): quién puede tener
/// las llaves en este equipo y las piezas que usa el módulo de Hábitos.
///
/// - Teléfono: llaves en el almacén seguro (Keystore).
/// - **Tablet personal** y laptop: igual, pero cifradas con el PIN de la persona
///   y abiertas solo mientras está dentro (D21).
/// - **Tablet pública de la casa: nada**; no guarda llaves ni sobres.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../nucleo/avisos/repositorio_avisos.dart';
import '../../nucleo/cola/proveedores_cola.dart';
import '../../nucleo/seguridad/proveedores_seguridad.dart';
import '../../nucleo/sensibles/llaves_habitos.dart';
import '../../nucleo/sensibles/mis_datos.dart';
import '../../nucleo/sensibles/nube_cifrada.dart';
import '../../nucleo/sensibles/sobres.dart';
import '../../nucleo/sensibles/subida_diferida.dart';
import '../avisos/con_avisos.dart';

/// ¿Este equipo puede guardar las llaves de Hábitos?
bool equipoPuedeTenerLlaves(TipoEquipoAvisos tipo) =>
    tipo != TipoEquipoAvisos.tabletPublica;

/// ¿Van cifradas con el PIN de la persona?
bool llavesVanConPin(TipoEquipoAvisos tipo) =>
    tipo == TipoEquipoAvisos.tabletPersonal || tipo == TipoEquipoAvisos.laptop;

final llavesHabitosProvider = Provider<LlavesHabitos>((ref) {
  final tipo = ref.watch(tipoEquipoAvisosProvider);
  final llaves = LlavesHabitos(
    ref.watch(almacenSeguroProvider),
    permitido: () => equipoPuedeTenerLlaves(ref.read(tipoEquipoAvisosProvider)),
    protegidaConPin: llavesVanConPin(tipo),
  );
  ref.onDispose(llaves.olvidarEnMemoria);
  return llaves;
});

final almacenDeSobresProvider = Provider<AlmacenDeSobres>(
  (ref) => AlmacenDeSobres(ref.watch(almacenSeguroProvider)),
);

final modosLocalesProvider = Provider<ModosLocales>(
  (ref) => ModosLocales(ref.watch(almacenSeguroProvider)),
);

/// Hábitos lo sustituye con su implementación (descifra en memoria).
final fuenteDeDatosHabitosProvider = Provider<FuenteDeDatosHabitos?>(
  (ref) => null,
);

final nubeDeHabitosProvider = Provider<NubeDeHabitos?>((ref) => null);

/// El servidor de la nube cifrada (E7, P5). El arranque lo fija con Supabase;
/// sin servidor (demostración) no hay nube que administrar.
final administracionNubeHabitosProvider = Provider<AdministracionNubeHabitos?>(
  (ref) => null,
);

/// Activar, cambiar de modo, añadir equipo, cambiar la frase y reiniciar la
/// nube cifrada de Hábitos (`nucleo/sensibles/nube_cifrada.dart`). `null` si
/// no hay servidor.
final nubeCifradaHabitosProvider = Provider<NubeCifradaHabitos?>((ref) {
  final servidor = ref.watch(administracionNubeHabitosProvider);
  if (servidor == null) return null;
  return NubeCifradaHabitos(
    llaves: ref.watch(llavesHabitosProvider),
    sobres: ref.watch(almacenDeSobresProvider),
    modos: ref.watch(modosLocalesProvider),
    almacen: ref.watch(almacenSeguroProvider),
    servidor: servidor,
  );
});

final subidaDiferidaProvider = Provider<SubidaDiferidaDeSobres>(
  (ref) => SubidaDiferidaDeSobres(
    sobres: ref.watch(almacenDeSobresProvider),
    modos: ref.watch(modosLocalesProvider),
    cola: ref.watch(colaSinConexionProvider),
    almacen: ref.watch(almacenSeguroProvider),
  ),
);

/// Borra la copia local del entrenamiento de una persona (tablas locales de
/// «Mi gimnasio» y lo suyo que espera en la cola). La app lo conecta en el
/// arranque (`conexionesDeLaApp`); sin conectar, no borra nada local.
final alBorrarEntrenamientoProvider =
    Provider<Future<void> Function(String personaId)?>((ref) => null);

/// Borra la copia local de la bicicleta de una persona (tablas locales y lo
/// suyo que espera en la cola); con `incluirMusica` también los enlaces de
/// música (solo el alcance `todo`). La app lo conecta en el arranque; sin
/// conectar, no borra nada local. Las rutas y el contacto
/// (`ubicacion_local`) los borra el propio `BorradoDeMisDatos` (son sobres).
final alBorrarBicicletaProvider =
    Provider<
      Future<void> Function(String personaId, {required bool incluirMusica})?
    >((ref) => null);

/// Borra la copia local de la música de una persona (las listas y lo suyo que
/// esperaba en la cola; alcance `musica` de «Borrar mis datos» y parte de
/// `todo`). La app lo conecta en el arranque; sin conectar, no borra nada local.
/// `bicicleta` y `entrenamiento` **no** lo llaman.
final alBorrarMusicaProvider =
    Provider<Future<void> Function(String personaId)?>((ref) => null);

/// Borra el rastro de la bicicleta en la agenda de Hábitos (objetivo
/// «Bicicleta», sus registros por fecha y los dos bloques) en el equipo y en el
/// servidor; sin señal queda en la cola. Solo con el alcance `bicicleta`
/// (decisión del dueño, 7/dic/2026). La app lo conecta en el arranque; sin
/// conectar, no borra nada de la agenda.
final alBorrarRastroBicicletaEnAgendaProvider =
    Provider<Future<void> Function(String personaId)?>((ref) => null);

/// Borra lo que la persona compartió con su pareja (modo pareja o equipo de la
/// bicicleta): en el equipo, en la cola y con un `DELETE` encolado; con
/// `revocar` (alcance `todo`) además encola la revocación. La app lo conecta en
/// el arranque; sin conectar, no borra nada de lo compartido.
final alBorrarSalidaCompartidaProvider =
    Provider<Future<void> Function(String personaId, {required bool revocar})?>(
      (ref) => null,
    );

final borradoDeMisDatosProvider = Provider<BorradoDeMisDatos>(
  (ref) => BorradoDeMisDatos(
    sobres: ref.watch(almacenDeSobresProvider),
    llaves: ref.watch(llavesHabitosProvider),
    modos: ref.watch(modosLocalesProvider),
    almacen: ref.watch(almacenSeguroProvider),
    nube: ref.watch(nubeDeHabitosProvider),
    cola: ref.watch(colaSinConexionProvider),
    alBorrarEntrenamiento: ref.watch(alBorrarEntrenamientoProvider),
    alBorrarBicicleta: ref.watch(alBorrarBicicletaProvider),
    alBorrarRastroBicicletaEnAgenda: ref.watch(
      alBorrarRastroBicicletaEnAgendaProvider,
    ),
    alBorrarSalidaCompartida: ref.watch(alBorrarSalidaCompartidaProvider),
    alBorrarMusica: ref.watch(alBorrarMusicaProvider),
  ),
);
