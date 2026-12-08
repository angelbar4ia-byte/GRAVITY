/// Lo que la cola sabe del servidor del **modo pareja o equipo de la bicicleta**
/// (migración `20261157000000_habitos_bici_pareja.sql`; `supabase/README.md`,
/// «Modo pareja o equipo de la bicicleta»; spec
/// `docs/specs/fase-8-habitos-bicicleta.md`, 7.4, 16 y 18; decisión D31):
///
/// - Se comparte **solo la salida planeada**: día, hora de inicio y duración
///   prevista, y solo con el consentimiento de las dos personas, revocable.
///   **Nunca** ruta, ubicación, distancia, desnivel, bicicleta ni contacto.
/// - **Tipos de la cola.** Los tres llevan el prefijo `habitos.`: son
///   **personales** ([esTipoPersonal]) y nunca salen con el origen «tablet de la
///   casa».
///   - `habitos.bici_salida_compartida`: **upsert** con
///     `on_conflict=persona_id,fecha` y **solo cuatro columnas**
///     ([columnasQueSeMandanPareja]). Mandar `persona_id`, `hogar_id`,
///     `pareja_persona_id` o `actualizado_en` da 42501; `on_conflict=fecha` solo
///     da 42P10.
///   - `habitos.bici_salida_compartida_borrar`: `DELETE` de lo que **yo**
///     compartí, siempre con filtro (`fecha=eq.<día>` o `persona_id=eq.<yo>`: el
///     servidor niega un `DELETE` sin filtro); la política de borrado deja a la
///     dueña borrar lo suyo aunque el vínculo ya no exista.
///   - `habitos.pareja_revocar`: la función `hab_pareja_revocar('bici_salida')`
///     (idempotente) para cuando la persona revoca o borra todo sin señal.
/// - **Orden de subida.** La salida compartida sube **después de la salida local**
///   (`hab_bici_salidas`, nivel 2); sus borrados, al final (después de los de la
///   bicicleta y el rastro en la agenda).
/// - **Errores.** 55000 («Falta el consentimiento de los dos…») **no es un
///   reintento infinito**: queda en «requiere atención» con el texto «Activa el
///   modo pareja» (la pareja o la persona aún no aceptó, o alguien revocó);
///   23503 y la falta de red se reintentan; 42P10 es un **error de la app** (la
///   llave del conflicto no existe) y queda en atención con ese motivo, nunca se
///   descarta en silencio; 42501 (sin Hábitos o columna que pone el servidor),
///   23514 (duración fuera de 30 a 720), 23502 (falta un campo), 54000 (tope de
///   400) y 42703 (columna que no existe) son permanentes.
/// - **Sin ubicación, nunca:** ninguna clave de la carga habla de rutas, lugares,
///   distancia, desnivel, bicicleta, odómetro ni contacto
///   ([claveProhibidaEnSalidaCompartida]).
///
/// La prueba `test/nucleo/bici/contrato_pareja_test.dart` lee la migración y
/// falla si la tabla deja de coincidir con ella.
library;

import 'contrato_bici.dart' show claveHablaDeUbicacion;
import 'contrato_gimnasio.dart' show DestinoUpsert;

/// Permiso del modo pareja de la bicicleta (`hab_pareja_consentimientos.permiso`).
const permisoBiciSalida = 'bici_salida';

/// Tabla del servidor donde vive la salida compartida.
const tablaSalidaCompartida = 'hab_bici_salida_compartida';

/// Tipos de la cola del modo pareja.
abstract final class TipoColaPareja {
  static const salidaCompartida = 'habitos.bici_salida_compartida';
  static const salidaCompartidaBorrar = 'habitos.bici_salida_compartida_borrar';
  static const revocar = 'habitos.pareja_revocar';

  static const altas = {salidaCompartida};
  static const borrados = {salidaCompartidaBorrar};
  static const funciones = {revocar};
  static const todos = {salidaCompartida, salidaCompartidaBorrar, revocar};

  /// Prefijo de la salida compartida (alta y borrado), para barrer lo pendiente
  /// de una persona.
  static const prefijoSalidaCompartida = 'habitos.bici_salida_compartida';
}

/// Tipo → destino del upsert: la llave es **persona y día**.
const Map<String, DestinoUpsert> destinosUpsertPareja = {
  TipoColaPareja.salidaCompartida: DestinoUpsert(
    tablaSalidaCompartida,
    'persona_id,fecha',
  ),
};

/// Tipo → tabla de los borrados de la salida compartida. **No** borran por `id`
/// (la tabla no tiene): la carga dice `{fecha: 'AAAA-MM-DD'}` (un día) o
/// `{todas: true}` (todo lo que la persona compartió).
const Map<String, String> borradosPareja = {
  TipoColaPareja.salidaCompartidaBorrar: tablaSalidaCompartida,
};

/// Tipo → función del servidor (la carga son sus parámetros).
const Map<String, String> funcionesPareja = {
  TipoColaPareja.revocar: 'hab_pareja_revocar',
};

/// Parámetros de [TipoColaPareja.revocar].
const Map<String, Object?> cargaDeRevocar = {'p_permiso': permisoBiciSalida};

/// Nivel de subida: después de las salidas locales (nivel 2 en
/// `nivelesDeSubidaBici`); los borrados, al final (después de los del rastro en
/// la agenda, nivel 4).
const Map<String, int> nivelesDeSubidaPareja = {
  tablaSalidaCompartida: 3,
  '$tablaSalidaCompartida#borrar': 5,
};

/// Columnas que **pone el servidor**: la carga nunca las lleva (mandarlas da
/// 42501).
const Map<String, Set<String>> columnasQuePoneElServidorPareja = {
  tablaSalidaCompartida: {
    'persona_id',
    'hogar_id',
    'pareja_persona_id',
    'actualizado_en',
  },
};

/// Columnas que la app **puede mandar** (las del `grant insert`): solo estas
/// cuatro. La prueba las compara con la migración.
const Map<String, Set<String>> columnasQueSeMandanPareja = {
  tablaSalidaCompartida: {
    'fecha',
    'inicio',
    'duracion_prevista_min',
    'modificado_en',
  },
};

/// Claves que **nunca** deben viajar con la salida compartida, además de las de
/// ubicación, rutas y contacto ([claveHablaDeUbicacion]).
const List<String> raicesProhibidasEnSalidaCompartida = [
  'distancia',
  'desnivel',
  'bicicleta',
  'odometro',
  'lugar',
  'punto',
  'destino',
  'origen',
  'bloque',
  'salida_id',
  'musica',
  'esfuerzo',
  'clima',
  'nota',
];

/// `true` si [clave] (nombre de columna o clave de una carga) no debe ir con la
/// salida compartida: habla de ubicación, rutas o contacto, o de algo que el
/// modo pareja nunca comparte (distancia, desnivel, bicicleta…).
bool claveProhibidaEnSalidaCompartida(String clave) {
  final c = clave.toLowerCase();
  return claveHablaDeUbicacion(c) ||
      raicesProhibidasEnSalidaCompartida.any(c.contains);
}

/// Texto que ve la persona cuando el servidor niega la escritura por falta de
/// consentimiento (55000).
const motivoFaltaModoPareja =
    'Activa el modo pareja: falta el consentimiento de los dos para compartir '
    'tu salida (55000).';
