/// El servicio del **modo pareja o equipo de la bicicleta** de **una persona**
/// (la que está en pantalla): une el consentimiento (las funciones del servidor),
/// lo que yo comparto (local primero, cola) y lo que comparte mi pareja (solo
/// lectura). Es lo que usa la pantalla; no hay Realtime ni aviso: las ofertas se
/// ven **al abrir** la bici.
///
/// Reglas (decisión D31 del dueño, 8/dic/2026):
///
/// - Se comparte **solo la salida planeada**; con el consentimiento de las dos
///   personas, revocable. Si sale solo, se queda para él. Nunca ruta, ubicación,
///   distancia, bicicleta ni contacto.
/// - **Revocar** cierra el vínculo para las dos y borra lo compartido: aquí, lo
///   local y lo que esperaba en la cola **antes** de preguntar al servidor, y en
///   el servidor, lo de las dos personas. Sin señal, la revocación queda en la
///   cola (y mientras espere no se sube nada).
/// - **«Borrar bicicleta»** borra lo que compartí pero **no** el consentimiento;
///   **«Borrar todo»** además revoca ([alBorrar]).
/// - Teléfono y tablet personal activan y comparten; la laptop puede ver y
///   revocar; la tablet pública no ve nada ([AccesoPareja]).
library;

import 'acceso_pareja.dart';
import 'cliente_pareja.dart';
import 'modelos_pareja.dart';
import 'repositorio_salida_compartida.dart';

/// Cómo terminó una revocación.
enum ResultadoRevocar {
  /// El servidor cerró el vínculo y borró lo compartido de las dos personas.
  hecha,

  /// Sin señal: lo local ya se borró y la revocación **espera en la cola**; se
  /// hará sola al volver la señal.
  enCola,
}

class ServicioPareja {
  ServicioPareja({
    required this.persona,
    required this._cliente,
    required this.repo,
    required this.acceso,
  });

  /// La persona que está en pantalla.
  final String persona;
  final ClientePareja _cliente;
  final RepositorioSalidaCompartida repo;
  final AccesoPareja acceso;

  /// Mi estado del vínculo. `null` si no se pudo saber (sin señal, sin sesión,
  /// tablet pública): entonces **no se supone que haya vínculo**.
  Future<EstadoPareja?> estado({bool forzar = false}) =>
      repo.estado(persona, forzar: forzar);

  /// Las demás personas del hogar con Hábitos, para elegir pareja. `null` si no
  /// se pudo consultar o este equipo no activa el modo pareja.
  Future<List<PersonaPareja>?> candidatas() async {
    if (!acceso.puedeConceder) return null;
    try {
      return await _cliente.candidatas();
    } on ErrorPareja {
      return null;
    }
  }

  /// Acepto compartir mi salida planeada con [conPersonaId]. Solo abre algo
  /// cuando esa persona también me acepta. Cambiar de pareja cierra el vínculo
  /// anterior y borra lo compartido (aquí también). Devuelve el estado nuevo.
  /// Lanza [ErrorPareja] (p. ej. `parejaInvalida`, `sinConexion`).
  Future<EstadoPareja?> conceder(String conPersonaId) async {
    if (!acceso.puedeConceder) throw _noEnEsteEquipo;
    await _cliente.conceder(conPersonaId);
    // El servidor borra lo mío al conceder (parte de cero): aquí igual.
    await repo.borrarSoloLocal(persona);
    repo.olvidarEstado(persona);
    return estado(forzar: true);
  }

  /// Rechazo la oferta de [dePersonaId]: se cierra para las dos y se borra lo
  /// compartido. Devuelve el estado nuevo. Lanza [ErrorPareja].
  Future<EstadoPareja?> rechazar(String dePersonaId) async {
    if (!acceso.puedeConceder) throw _noEnEsteEquipo;
    await _cliente.rechazar(dePersonaId);
    await repo.borrarSoloLocal(persona);
    repo.olvidarEstado(persona);
    return estado(forzar: true);
  }

  /// Retiro mi consentimiento: el vínculo se acaba para las dos personas y se
  /// borra lo compartido. Lo local y lo que esperaba subir se borra **primero**
  /// (nada se sube mientras tanto). Sin señal, la revocación queda en la cola
  /// ([ResultadoRevocar.enCola]). Lanza [ErrorPareja] si el servidor la niega.
  Future<ResultadoRevocar> revocar() async {
    if (!acceso.puedeRevocar) throw _noEnEsteEquipo;
    await repo.borrarSoloLocal(persona);
    repo.olvidarEstado(persona);
    try {
      await _cliente.revocar();
      return ResultadoRevocar.hecha;
    } on ErrorPareja catch (e) {
      if (e.tipo != TipoErrorPareja.sinConexion) rethrow;
      await repo.encolarRevocacion(persona);
      return ResultadoRevocar.enCola;
    }
  }

  /// Comparte mi salida planeada. Ver [DestinoDeMiSalida].
  Future<DestinoDeMiSalida> compartirMiSalida({
    required DateTime fecha,
    required int inicioMin,
    required int duracionMin,
  }) => repo.compartirMiSalida(
    persona,
    fecha: fecha,
    inicioMin: inicioMin,
    duracionMin: duracionMin,
  );

  Future<List<SalidaCompartidaMia>> misSalidasCompartidas() =>
      repo.misSalidasCompartidas(persona);

  Future<void> quitarMiSalida(DateTime fecha) =>
      repo.quitarMiSalida(persona, fecha);

  /// Las salidas planeadas de mi pareja vigente (solo lectura). `null` sin
  /// conexión o sin acceso; vacía sin vínculo.
  Future<List<SalidaDeLaPareja>?> salidasDeMiPareja({bool forzar = false}) =>
      repo.salidasDeMiPareja(persona, forzar: forzar);

  /// La más cercana de las salidas de mi pareja, o `null` (sin conexión, sin
  /// vínculo o sin salidas).
  Future<SalidaDeLaPareja?> salidaDeMiPareja({bool forzar = false}) async {
    final todas = await salidasDeMiPareja(forzar: forzar);
    return todas == null || todas.isEmpty ? null : todas.first;
  }

  /// «Borrar mis datos»: con el alcance `bicicleta` borra lo que compartí (local,
  /// cola y `DELETE` en el servidor) y **no toca el consentimiento**; con
  /// [revocar] (alcance `todo`) además encola la revocación.
  Future<void> alBorrar({required bool revocar}) =>
      repo.alBorrarMisDatos(persona, revocar: revocar);

  static const _noEnEsteEquipo = ErrorPareja(
    TipoErrorPareja.sinPermiso,
    'El modo pareja no está disponible en este equipo.',
  );
}
