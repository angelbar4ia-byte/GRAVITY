/// Lo que la cola sabe de dos escrituras de **Hábitos** que «Mi gimnasio» hace
/// al terminar una sesión (spec `docs/specs/fase-8-habitos-gimnasio.md`, 9.1,
/// H-12, CA-G-32; cierre G6-A1):
///
/// - el **registro del día** (`hab_registros`: el bloque de la agenda y el
///   objetivo «Entrenamiento» quedan «hecho» o «parcial»), y
/// - el **objetivo «Entrenamiento»** (`hab_objetivos`), que el registro necesita.
///
/// Sin señal, la sesión no debe quedarse sin cerrar: el servicio intenta
/// escribir directo (como siempre) y, si falla, deja esto en la cola con los
/// tipos de abajo. Lo registrado nunca se pierde.
///
/// - Ambos tipos llevan el prefijo `habitos.`: son **personales**
///   ([esTipoPersonal]) y nunca salen con el origen «tablet de la casa».
/// - **Registro: upsert** (`INSERT … ON CONFLICT (id) DO UPDATE`), último gana
///   por `modificado_en`, como `hab_registros` ya lo hace con la escritura
///   directa. El `id` es estable (UUID v5 del bloque u objetivo y la fecha), así
///   que un reintento no duplica ni choca con el índice de un elemento por día.
/// - **Objetivo: insertar y no pisar** (`ON CONFLICT (id) DO NOTHING`, por
///   `tablas` del enviador): sin señal el servicio no sabe si la persona ya
///   cambió el título o la meta, y reponer el objetivo no debe deshacerlo.
/// - **Orden de subida:** el objetivo antes que el registro (llave foránea); si
///   aun así falta algo (23503, por ejemplo el bloque de la agenda), se
///   reintenta.
library;

import 'contrato_gimnasio.dart' show DestinoUpsert, llavePorPersonaConId;

/// Tipos de la cola de Hábitos que usa «Mi gimnasio».
abstract final class TipoColaHabitos {
  static const registro = 'habitos.registro';
  static const objetivo = 'habitos.objetivo';
}

/// Tipo → destino de las escrituras por upsert.
const Map<String, DestinoUpsert> destinosUpsertHabitos = {
  TipoColaHabitos.registro: DestinoUpsert(
    'hab_registros',
    llavePorPersonaConId,
    llevaId: true,
  ),
};

/// `on_conflict` de cada tabla de Hábitos que la app escribe por upsert o por
/// «insertar y no pisar» (PostgREST `?on_conflict=`), desde las migraciones
/// `20261154000000_habitos_llaves_por_persona` y
/// `20261155000000_habitos_musica_aparte_y_llaves_por_persona_2`:
///
/// - `hab_objetivos`, `hab_bloques`, `hab_registros` y `hab_marcas_biblia`: la
///   llave primaria es `(persona_id, id)`. Un `on_conflict=id` solo ya no tiene
///   llave única que lo respalde (Postgres responde 42P10).
/// - `hab_revisiones`: la llave primaria también es `(persona_id, id)`, pero la
///   app resuelve por su único natural `(persona_id, semana)` (una revisión por
///   semana y persona); sigue valiendo.
///
/// La app **no manda `persona_id`**: el trigger `hab_a_propio` (BEFORE INSERT)
/// lo pone antes de que Postgres busque el conflicto. Lo que no está aquí (por
/// ejemplo las tablas de Finanzas) resuelve por `id`.
const Map<String, String> onConflictDeHabitos = {
  'hab_objetivos': llavePorPersonaConId,
  'hab_bloques': llavePorPersonaConId,
  'hab_registros': llavePorPersonaConId,
  'hab_marcas_biblia': llavePorPersonaConId,
  'hab_revisiones': 'persona_id,semana',
};

/// Tipo → tabla de las altas que **no pisan** lo que ya hay (`DO NOTHING`).
const Map<String, String> tablasInsertarHabitos = {
  TipoColaHabitos.objetivo: 'hab_objetivos',
};

/// Nivel de subida por tabla (cada ronda sube primero los de nivel menor).
const Map<String, int> nivelesDeSubidaHabitos = {
  'hab_objetivos': 0,
  'hab_registros': 1,
};
