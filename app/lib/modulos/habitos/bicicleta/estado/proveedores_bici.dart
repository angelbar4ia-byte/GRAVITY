/// Estado de «Bicicleta» con Riverpod: el servicio de la persona que está en
/// pantalla, lo que Hoy y las pantallas piden y las ayudas para recargar.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart' show StateProvider;
import 'package:habitos_dominio/habitos_dominio.dart' show lunesDe;

import '../../../../app/avisos/con_avisos.dart'
    show recordatoriosHabitosProvider, tipoEquipoAvisosProvider;
import '../../../../app/bicicleta/proveedores_bicicleta.dart';
import '../../../../app/bicicleta/proveedores_pareja.dart'
    show accionesParejaProvider, modoParejaProvider;
import '../../../../app/gimnasio/proveedores_gimnasio.dart'
    show personaEnPantallaProvider;
import '../../../../app/sesion_efectiva.dart';
import '../../../../diseno/proveedores.dart' show relojProvider;
import '../../../../nucleo/bici/ubicacion_local.dart';
import '../../../../nucleo/base_local/base_local.dart' show BaseLocal;
import '../../../../nucleo/cola/cola_sin_conexion.dart' show ColaSinConexion;
import '../../../../nucleo/cola/proveedores_cola.dart'
    show baseLocalProvider, colaSinConexionProvider;
import '../../../../nucleo/seguridad/proveedores_seguridad.dart'
    show almacenSeguroProvider;
import '../../../../nucleo/sesion/proveedores_sesion.dart';
import '../../../../nucleo/sesion/servicio_sesion_supabase.dart';
import '../../estado/proveedores.dart';
import '../../gimnasio/estado/proveedores_gimnasio.dart'
    show modoFocoActivoProvider, servicioGimnasioProvider;
import '../casos_uso/copia_local_bici.dart';
import '../casos_uso/puente_pareja_bici.dart';
import '../casos_uso/servicio_bicicleta.dart';
import '../datos/lector_bici.dart';
import '../datos/modelos_bici.dart';

/// Para volver a pedir los datos de la bicicleta tras cada cambio.
final versionBiciProvider = StateProvider<int>((_) => 0);

/// Recarga la bicicleta y Hoy de Hábitos (la tarjeta y el conteo viven allí).
void recargarBici(WidgetRef ref) {
  ref.read(versionBiciProvider.notifier).state++;
  ref.read(versionHabitosProvider.notifier).state++;
}

/// El lector del servidor: el cliente activo de Supabase; sin sesión real
/// (demostración, pruebas), no hay nada que bajar.
final lectorBiciProvider = Provider<LectorBici>((ref) {
  final sesion = ref.watch(sesionEfectivaProvider);
  final servicio = ref.watch(servicioSesionProvider);
  if (sesion != null && servicio is ServicioSesionSupabase) {
    return LectorBiciSupabase(() => servicio.clienteActivo);
  }
  return const LectorBiciNulo();
});

/// Lo que la bicicleta recuerda solo en este equipo (cronómetro, marcas…).
final copiaLocalBiciProvider = Provider<CopiaLocalBici?>((ref) {
  final persona = ref.watch(personaEnPantallaProvider);
  return persona == null
      ? null
      : CopiaLocalBici(ref.watch(almacenSeguroProvider), persona);
});

ColaSinConexion? _colaOMenos(Ref ref) {
  try {
    return ref.watch(colaSinConexionProvider);
  } catch (_) {
    return null;
  }
}

BaseLocal? _baseOMenos(Ref ref) {
  try {
    return ref.watch(baseLocalProvider);
  } catch (_) {
    return null;
  }
}

/// Lo que la bici le dice al modo pareja (D31): **solo** día, hora y duración
/// prevista de la salida planeada. Todo se lee **al usarlo** (`ref.read`): que
/// cambie el modo pareja no reconstruye el servicio de la bici.
///
/// - `seComparte`: el modo está activo y este equipo comparte (teléfono o tablet
///   personal). Si no se puede saber, es `false`.
/// - `compartir` y `quitar`: las acciones de la plataforma; la bici no guarda
///   nada de esto en su copia local ni lo manda a ningún otro lado.
PuenteParejaBici puenteParejaBici(Ref ref) => PuenteParejaBici(
  seComparte: () async =>
      (await ref.read(modoParejaProvider.future)).seComparteMiSalida,
  compartir: ({required fecha, required inicioMin, required duracionMin}) =>
      ref
          .read(accionesParejaProvider)
          .compartirMiSalida(
            fecha: fecha,
            inicioMin: inicioMin,
            duracionMin: duracionMin,
          ),
  quitar: (fecha) => ref.read(accionesParejaProvider).quitarMiSalida(fecha),
);

/// El servicio de la persona que está en pantalla (`null` si nadie entró).
final servicioBicicletaProvider = Provider<ServicioBicicleta?>((ref) {
  final persona = ref.watch(personaEnPantallaProvider);
  final copia = ref.watch(copiaLocalBiciProvider);
  if (persona == null || copia == null) return null;
  return ServicioBicicleta(
    repo: ref.watch(repositorioBiciProvider),
    persona: persona,
    agenda: ref.watch(repositorioAgendaProvider),
    registros: ref.watch(repositorioHabitosProvider),
    local: copia,
    ubicacion: ref.watch(ubicacionLocalProvider),
    // Sin señal, lo que no se pueda escribir en Hábitos queda en la cola.
    cola: _colaOMenos(ref),
    base: _baseOMenos(ref),
    lector: ref.watch(lectorBiciProvider),
    gimnasio: ref.watch(servicioGimnasioProvider),
    reprogramar: () async {
      await ref.read(recordatoriosHabitosProvider).reprogramar();
    },
    equipo: ref.watch(tipoEquipoAvisosProvider),
    pareja: puenteParejaBici(ref),
    foco: () => ref.read(modoFocoActivoProvider.future),
    ahora: ref.watch(relojProvider).ahora,
  );
});

/// Baja una vez del servidor lo de la persona (último cambio gana). `false`
/// sin conexión: la app sigue con lo local.
final bajadaBiciProvider = FutureProvider<bool>((ref) async {
  final s = ref.watch(servicioBicicletaProvider);
  if (s == null) return false;
  final ok = await s.bajarDelServidor();
  if (ok) ref.read(versionBiciProvider.notifier).state++;
  return ok;
});

final datosBiciProvider = FutureProvider<DatosBici?>((ref) {
  ref.watch(versionBiciProvider);
  return ref.watch(servicioBicicletaProvider)?.cargar();
});

/// La tarjeta de Hoy y su contexto.
final hoyBiciProvider = FutureProvider<HoyBici?>((ref) async {
  ref.watch(versionBiciProvider);
  ref.watch(versionHabitosProvider);
  final s = ref.watch(servicioBicicletaProvider);
  if (s == null) return null;
  return s.hoyBici();
});

/// El plan de la próxima salida (Planear, Preparación y Registro).
final planSalidaProvider = FutureProvider<PlanSalida?>((ref) async {
  ref.watch(versionBiciProvider);
  ref.watch(versionHabitosProvider);
  final s = ref.watch(servicioBicicletaProvider);
  if (s == null) return null;
  return s.planDe();
});

/// Cuántos elementos de bicicleta hay hoy y cuántos están hechos (para
/// `habitos.resumen_hoy`: **solo el conteo**, sin cifras ni rutas).
final conteoBiciHoyProvider = FutureProvider<({int total, int hechos})>((
  ref,
) async {
  ref.watch(versionBiciProvider);
  ref.watch(versionHabitosProvider);
  // Sin base local todavía (una pantalla suelta, la demostración antes de
  // abrirla), la bicicleta no suma nada: nunca rompe el resumen de Hoy.
  try {
    final s = ref.watch(servicioBicicletaProvider);
    if (s == null) return (total: 0, hechos: 0);
    return await s.conteoDeHoy();
  } catch (_) {
    return (total: 0, hechos: 0);
  }
});

/// El id del objetivo «Bicicleta» de quien está en pantalla: Hoy lo muestra con
/// la tarjeta de la bicicleta, no como un hábito más.
final idObjetivoBiciProvider = Provider<String?>((ref) {
  final p = ref.watch(personaEnPantallaProvider);
  return p == null ? null : idObjetivoBicicleta(p);
});

/// Las rutas, el contacto y los enlaces **de este equipo** (`null` si nadie
/// entró). En la laptop y en la tablet pública no hay nada.
final lecturaUbicacionProvider = FutureProvider<LecturaUbicacion?>((ref) async {
  ref.watch(versionBiciProvider);
  final u = ref.watch(ubicacionLocalProvider);
  if (u == null) return null;
  try {
    return await u.leer();
  } catch (_) {
    return const LecturaUbicacion();
  }
});

/// Hasta qué minuto del día de hoy la persona pasó su revisión semanal a más
/// tarde con *Pasar mi revisión a más tarde* (4.7); `null` si no lo hizo. Nunca
/// cambia la hora de Ajustes: solo la oculta de Hoy por hoy.
final revisionPospuestaHastaProvider = FutureProvider<int?>((ref) async {
  ref.watch(versionBiciProvider);
  ref.watch(versionHabitosProvider);
  try {
    final copia = ref.watch(copiaLocalBiciProvider);
    if (copia == null) return null;
    return await copia.revisionHasta(ref.watch(relojProvider).ahora());
  } catch (_) {
    return null;
  }
});

/// El lunes de esta semana.
final lunesDeEstaSemanaBiciProvider = Provider<DateTime>(
  (ref) => lunesDe(ref.watch(relojProvider).ahora()),
);
