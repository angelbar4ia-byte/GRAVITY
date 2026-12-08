/// Ids de la música: el de una lista es un UUID v4 que genera el dispositivo (no
/// hay un hecho natural que lo calcule, como el día de una salida); los de la
/// **cola** son UUID v5 deterministas, para que guardar lo mismo dos veces con
/// la misma hora sea **una** entrada (idempotencia).
///
/// El espacio de nombres es propio de la música y **nunca cambia**: cambiarlo
/// haría que el mismo hecho produjera otro id en la cola.
library;

import 'package:uuid/uuid.dart';

/// Espacio de nombres de la cola de la música (v4 fijo, no es secreto).
const espacioIdsMusica = '3b6d0f94-2c1e-4a7b-9d58-e4a1c7f20b36';

abstract final class IdsMusica {
  /// Id nuevo de una lista (v4, del dispositivo).
  static String lista() => const Uuid().v4();
}
