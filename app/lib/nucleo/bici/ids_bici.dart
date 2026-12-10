/// Ids estables de la bicicleta (spec 2, convención 3 y 5.2): UUID v5 para lo
/// que no debe duplicarse al reintentar, UUID v4 (del dispositivo) para las
/// bicicletas y los enlaces de música.
///
/// - **Salida:** v5 de (persona, fecha, número del día). El servidor tiene
///   además un único `(persona_id, fecha, n)`: con otro id para el mismo día y
///   número da 23505, que la cola trata como permanente.
/// - **Mantenimiento:** v5 de (persona, bicicleta, tarea, fecha). Igual que
///   arriba, con el único `(persona_id, bicicleta_id, tarea, fecha)`.
///
/// **La persona entra siempre en el id.** Desde la migración 20261154 la llave
/// primaria del servidor es `(persona_id, id)`, así que dos personas pueden
/// tener el mismo id sin chocar, pero un id que no llevara a la persona
/// obligaría a calcular el mismo para todo el hogar.
///
/// El espacio de nombres es propio del módulo y **nunca cambia**: cambiarlo
/// haría que el mismo hecho produjera otro id y se duplicara.
library;

import 'package:uuid/uuid.dart';

import '../gimnasio/uuid_v5.dart';

/// Espacio de nombres de los ids de la bicicleta (v4 fijo, no es secreto).
const espacioIdsBici = '7e2a4c18-5b9d-4f63-8a1c-d3f09b6e5a27';

abstract final class IdsBici {
  static String _fecha(DateTime f) =>
      '${f.year.toString().padLeft(4, '0')}-'
      '${f.month.toString().padLeft(2, '0')}-'
      '${f.day.toString().padLeft(2, '0')}';

  /// Id de la salida de [persona] del día [fecha] y número [n] (1 a 3). Solo
  /// cuenta el día, no la hora.
  static String salida(String persona, DateTime fecha, {int n = 1}) =>
      uuidV5(espacioIdsBici, 'salida|$persona|${_fecha(fecha)}|$n');

  /// Id del mantenimiento (o de la lectura del odómetro) de [persona] para la
  /// [bicicletaId], la [tarea] (el id de `TareaMantenimiento`) y el día
  /// [fecha].
  static String mantenimiento(
    String persona,
    String bicicletaId,
    String tarea,
    DateTime fecha,
  ) => uuidV5(
    espacioIdsBici,
    'mantenimiento|$persona|$bicicletaId|$tarea|${_fecha(fecha)}',
  );

  /// Id nuevo de una bicicleta (v4, del dispositivo).
  static String bicicleta() => const Uuid().v4();

  /// Id nuevo de un enlace de música (v4, del dispositivo).
  static String listaMusica() => const Uuid().v4();

  /// Id nuevo de una ruta guardada en el equipo (v4; no sube a ningún lado).
  static String ruta() => const Uuid().v4();
}
