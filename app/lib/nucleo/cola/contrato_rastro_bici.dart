/// Lo que la cola sabe del **borrado del rastro de la bicicleta en la agenda de
/// Hábitos** (decisión del dueño, 7/dic/2026, B7-M6): al elegir «Borrar mis datos
/// › bicicleta» se van también el objetivo «Bicicleta», sus registros por fecha
/// y los dos bloques de la agenda (preparación del viernes y salida del
/// sábado). Con señal se borran directo; sin señal quedan aquí, como los demás
/// borrados, y suben cuando vuelve.
///
/// - **Dos tipos** de borrado por `id` (`DELETE … WHERE id = …`, idempotente):
///   el objetivo (`hab_objetivos`; sus registros y los bloques ligados se van en
///   cascada en el servidor) y cada bloque (`hab_bloques`; sus registros se van
///   en cascada). Los dos llevan el prefijo `habitos.`: son **personales**
///   ([esTipoPersonal]) y nunca salen con el origen «tablet de la casa».
/// - **Van al final**, después de todo lo que la cola pueda tener de Hábitos
///   (objetivo, registros y las salidas con su bloque): borrar antes de subir lo
///   que apunta a esas filas daría 23503 o lo dejaría vivo.
/// - **No empiezan con `habitos.bici_`**: el barrido del borrado de la bicicleta
///   (`RepositorioBici.borrarSegunAlcance`) no se los lleva por delante.
/// - **Nada de gimnasio ni de música**: solo los ids de la bicicleta.
library;

/// Tipos de la cola del rastro de la bicicleta en la agenda.
abstract final class TipoColaRastroBici {
  static const objetivoBorrar = 'habitos.rastro_bici_objetivo_borrar';
  static const bloqueBorrar = 'habitos.rastro_bici_bloque_borrar';

  static const todos = {objetivoBorrar, bloqueBorrar};
}

/// Tipo → tabla de los borrados por `id`.
const Map<String, String> borradosRastroBici = {
  TipoColaRastroBici.objetivoBorrar: 'hab_objetivos',
  TipoColaRastroBici.bloqueBorrar: 'hab_bloques',
};

/// Nivel de subida de estos borrados: después de los demás (los de la bicicleta
/// llegan a 3).
const Map<String, int> nivelesDeSubidaRastroBici = {
  'hab_objetivos#borrar': 4,
  'hab_bloques#borrar': 4,
};
