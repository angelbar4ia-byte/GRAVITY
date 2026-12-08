/// Proveedores del **modo pareja o equipo de la bicicleta** (Fase 8, decisión D31;
/// migración `20261157000000_habitos_bici_pareja.sql`).
///
/// Se comparte **solo la salida planeada** (día, hora y duración prevista), con el
/// consentimiento de las dos personas y revocable. Nunca ruta, ubicación,
/// distancia, bicicleta ni contacto. **No hay Realtime ni aviso**: las ofertas y
/// la salida de la pareja se ven **al abrir** la bici (cada proveedor consulta al
/// crearse) y tras conceder, revocar o rechazar.
///
/// ## API para la pantalla
///
/// - `modoParejaProvider` (`FutureProvider<ModoPareja>`): todo lo que la pantalla
///   necesita para dibujar el interruptor «Salgo con mi pareja»: la fase
///   ([FaseModoPareja]), `nombreDeLaPareja` (**solo con vínculo vigente**),
///   `ofertas`, `invitadaA`, y `puedeActivar`, `puedeRevocar`,
///   `seComparteMiSalida` y `veLaSalidaDeLaPareja` ya recortados por equipo.
///   Con `fase == noDisponible` (tablet pública, quien no usa Hábitos) **no se
///   dibuja nada** del modo pareja.
/// - `parejaEstadoProvider` (`FutureProvider<EstadoPareja?>`): el estado crudo de
///   `hab_pareja_estado`; `null` si no se pudo consultar (sin señal: no se supone
///   nada).
/// - `salidaDeMiParejaProvider` (`FutureProvider<SalidaDeLaPareja?>`): la salida
///   planeada más cercana de mi pareja; `null` sin vínculo, sin salidas o sin
///   conexión. `salidasDeMiParejaProvider`: la lista (`null` sin conexión).
/// - `misSalidasCompartidasProvider`: lo que yo comparto (o espero compartir).
/// - `candidatasParejaProvider`: las personas que pueden ser mi pareja (`null`
///   sin conexión o en un equipo que no activa el modo pareja).
/// - `accionesParejaProvider` (`AccionesPareja`): `conceder(id)`, `rechazar(id)`,
///   `revocar()`, `compartirMiSalida(...)`, `quitarMiSalida(fecha)` y
///   `refrescar()`; cada una **refresca** los proveedores de arriba al terminar.
///   `conceder`, `rechazar` y `revocar` lanzan `ErrorPareja` (con un `mensaje` para
///   mostrar y un `tipo`: `sinConexion`, `parejaInvalida`, `sinPermiso`…).
///
/// **Equipos:** teléfono y tablet personal activan y comparten; la laptop ve y
/// revoca; la tablet pública no ve nada (`AccesoPareja`).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart' show StateProvider;

import '../../nucleo/bici/pareja/acceso_pareja.dart';
import '../../nucleo/bici/pareja/cliente_pareja.dart';
import '../../nucleo/bici/pareja/lector_salida_pareja.dart';
import '../../nucleo/bici/pareja/modelos_pareja.dart';
import '../../nucleo/bici/pareja/modo_pareja.dart';
import '../../nucleo/bici/pareja/repositorio_salida_compartida.dart';
import '../../nucleo/bici/pareja/servicio_pareja.dart';
import '../../nucleo/cola/proveedores_cola.dart';
import '../../nucleo/permisos/permisos.dart' show puedeUsarHabitos;
import '../../nucleo/sesion/proveedores_sesion.dart';
import '../../nucleo/sesion/servicio_sesion_supabase.dart';
import '../avisos/con_avisos.dart' show tipoEquipoAvisosProvider;
import '../gimnasio/proveedores_gimnasio.dart' show personaEnPantallaProvider;
import '../sesion_efectiva.dart';

export '../../nucleo/bici/pareja/acceso_pareja.dart' show AccesoPareja;
export '../../nucleo/bici/pareja/modelos_pareja.dart'
    show
        ConcesionPropia,
        ErrorPareja,
        EstadoPareja,
        OfertaPareja,
        PersonaPareja,
        SalidaCompartidaMia,
        SalidaDeLaPareja,
        TipoErrorPareja;
export '../../nucleo/bici/pareja/modo_pareja.dart'
    show FaseModoPareja, ModoPareja;
export '../../nucleo/bici/pareja/repositorio_salida_compartida.dart'
    show DestinoDeMiSalida, SalidaCompartidaInvalida;
export '../../nucleo/bici/pareja/servicio_pareja.dart' show ResultadoRevocar;

/// Las funciones del servidor del modo pareja, con la sesión de quien está en
/// pantalla. Sin sesión real (demostración, pruebas) no hay servidor: todo falla
/// con `ErrorPareja.sinSesion` y la app sigue con lo local.
final clienteParejaProvider = Provider<ClientePareja>((ref) {
  final sesion = ref.watch(sesionEfectivaProvider);
  final servicio = ref.watch(servicioSesionProvider);
  if (sesion != null && servicio is ServicioSesionSupabase) {
    return ClienteParejaSupabase(() => servicio.clienteActivo);
  }
  return const ClienteParejaNulo();
});

/// El lector (solo lectura) de la salida planeada de la pareja.
final lectorSalidaParejaProvider = Provider<LectorSalidaPareja>((ref) {
  final sesion = ref.watch(sesionEfectivaProvider);
  final servicio = ref.watch(servicioSesionProvider);
  if (sesion != null && servicio is ServicioSesionSupabase) {
    return LectorSalidaParejaSupabase(() => servicio.clienteActivo);
  }
  return const LectorSalidaParejaNulo();
});

/// Qué puede hacer **este equipo** y **esta persona** con el modo pareja:
/// teléfono y tablet personal activan y comparten, la laptop ve y revoca, la
/// tablet pública nada; quien no usa Hábitos (cuenta maestra, cuidador, Hogar),
/// nada.
final accesoParejaProvider = Provider<AccesoPareja>((ref) {
  final sesion = ref.watch(sesionEfectivaProvider);
  if (sesion == null ||
      !puedeUsarHabitos(sesion.rol, esMaestra: sesion.esMaestra)) {
    return AccesoPareja.ninguno;
  }
  return AccesoPareja.deEquipo(ref.watch(tipoEquipoAvisosProvider));
});

/// Local primero y cola: lo que **yo** comparto, y la lectura de lo de mi pareja.
/// Vive mientras dure la sesión (guarda el estado en caché de 60 segundos).
final repositorioSalidaCompartidaProvider =
    Provider<RepositorioSalidaCompartida>(
      (ref) => RepositorioSalidaCompartida(
        ref.watch(baseLocalProvider),
        cliente: ref.watch(clienteParejaProvider),
        lector: ref.watch(lectorSalidaParejaProvider),
        acceso: ref.watch(accesoParejaProvider),
        cola: ref.watch(colaSinConexionProvider),
      ),
    );

/// El servicio de la persona que está en pantalla (`null` si nadie entró).
final servicioParejaProvider = Provider<ServicioPareja?>((ref) {
  final persona = ref.watch(personaEnPantallaProvider);
  if (persona == null) return null;
  return ServicioPareja(
    persona: persona,
    cliente: ref.watch(clienteParejaProvider),
    repo: ref.watch(repositorioSalidaCompartidaProvider),
    acceso: ref.watch(accesoParejaProvider),
  );
});

/// Para volver a consultar el modo pareja tras conceder, revocar o rechazar.
final versionParejaProvider = StateProvider<int>((_) => 0);

/// Mi estado del vínculo, **consultado al abrir** (cada vez que la pantalla lo
/// pide de nuevo). `null` si no se pudo saber.
final parejaEstadoProvider = FutureProvider.autoDispose<EstadoPareja?>((
  ref,
) async {
  ref.watch(versionParejaProvider);
  final s = ref.watch(servicioParejaProvider);
  if (s == null) return null;
  return s.estado(forzar: true);
});

/// El modo pareja como lo dibuja la pantalla (ver la cabecera).
final modoParejaProvider = FutureProvider.autoDispose<ModoPareja>((ref) async {
  final acceso = ref.watch(accesoParejaProvider);
  if (!acceso.puedeVer) return ModoPareja.noDisponible;
  final estado = await ref.watch(parejaEstadoProvider.future);
  return ModoPareja.de(acceso: acceso, estado: estado);
});

/// Las salidas planeadas de mi pareja (de hoy en adelante). `null` sin conexión
/// o sin acceso; vacía sin vínculo vigente.
final salidasDeMiParejaProvider =
    FutureProvider.autoDispose<List<SalidaDeLaPareja>?>((ref) async {
      ref.watch(versionParejaProvider);
      // El estado de arriba ya se consultó: la lista usa esa respuesta.
      await ref.watch(parejaEstadoProvider.future);
      final s = ref.watch(servicioParejaProvider);
      if (s == null) return null;
      return s.salidasDeMiPareja();
    });

/// La salida planeada **más cercana** de mi pareja, o `null` (sin vínculo, sin
/// salidas o sin conexión).
final salidaDeMiParejaProvider =
    FutureProvider.autoDispose<SalidaDeLaPareja?>((ref) async {
      final todas = await ref.watch(salidasDeMiParejaProvider.future);
      return todas == null || todas.isEmpty ? null : todas.first;
    });

/// Lo que yo comparto (o espero compartir cuando haya señal).
final misSalidasCompartidasProvider =
    FutureProvider.autoDispose<List<SalidaCompartidaMia>>((ref) async {
      ref.watch(versionParejaProvider);
      final s = ref.watch(servicioParejaProvider);
      if (s == null) return const [];
      return s.misSalidasCompartidas();
    });

/// Las personas del hogar que pueden ser mi pareja. `null` sin conexión o en un
/// equipo que no activa el modo pareja.
final candidatasParejaProvider =
    FutureProvider.autoDispose<List<PersonaPareja>?>((ref) async {
      ref.watch(versionParejaProvider);
      return ref.watch(servicioParejaProvider)?.candidatas();
    });

/// Las acciones del modo pareja. Cada una refresca los proveedores al terminar.
final accionesParejaProvider = Provider<AccionesPareja>(
  (ref) => AccionesPareja(ref),
);

class AccionesPareja {
  AccionesPareja(this._ref);

  final Ref _ref;

  ServicioPareja get _servicio {
    final s = _ref.read(servicioParejaProvider);
    if (s == null) throw ErrorPareja.sinSesion;
    return s;
  }

  void refrescar() => _ref.read(versionParejaProvider.notifier).state++;

  /// Acepto compartir mi salida planeada con [personaId]. Solo abre algo cuando
  /// esa persona también me acepta. Lanza [ErrorPareja].
  Future<EstadoPareja?> conceder(String personaId) async {
    try {
      return await _servicio.conceder(personaId);
    } finally {
      refrescar();
    }
  }

  /// Rechazo la oferta de [personaId]. Lanza [ErrorPareja].
  Future<EstadoPareja?> rechazar(String personaId) async {
    try {
      return await _servicio.rechazar(personaId);
    } finally {
      refrescar();
    }
  }

  /// Retiro mi consentimiento: se cierra para las dos personas y se borra lo
  /// compartido. Sin señal queda en la cola. Lanza [ErrorPareja].
  Future<ResultadoRevocar> revocar() async {
    try {
      return await _servicio.revocar();
    } finally {
      refrescar();
    }
  }

  /// Comparte mi salida planeada del día [fecha] (ver [DestinoDeMiSalida]).
  Future<DestinoDeMiSalida> compartirMiSalida({
    required DateTime fecha,
    required int inicioMin,
    required int duracionMin,
  }) async {
    try {
      return await _servicio.compartirMiSalida(
        fecha: fecha,
        inicioMin: inicioMin,
        duracionMin: duracionMin,
      );
    } finally {
      refrescar();
    }
  }

  Future<void> quitarMiSalida(DateTime fecha) async {
    try {
      await _servicio.quitarMiSalida(fecha);
    } finally {
      refrescar();
    }
  }
}
