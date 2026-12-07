/// Los borrados por `id` que **aún esperan en la cola** (B7-M8).
///
/// Sin señal, quitar una salida, un mantenimiento, una serie o una sesión borra
/// del equipo y **encola** el borrado; el servidor sigue teniendo la fila hasta
/// que la cola llegue. Si en ese lapso se baja el servidor (al abrir el módulo),
/// la fila «resucitaría» en el equipo y, cuando la cola por fin borrara en el
/// servidor, la copia local ya no se iría. La bajada usa esto para **no traer
/// de vuelta** lo que la persona ya quitó.
///
/// Cuentan los borrados `pendiente` (esperan señal o reintento) y `rechazado`
/// (el servidor aún no lo atendió y la persona decide): el servidor sigue con la
/// fila en ambos casos. Un borrado `enviado` ya se aplicó y uno `descartado` es
/// una decisión de la persona de dejar la fila donde está.
library;

import 'dart:convert';

import 'package:drift/drift.dart';

import '../base_local/base_local.dart';

/// Para cada tabla del servidor, los `id` cuyo borrado espera en la cola de
/// [persona]. [tipoATabla] es el mapa «tipo de borrado → tabla»
/// (`borradosBici`, `borradosGimnasio`).
Future<Map<String, Set<String>>> borradosPendientesPorTabla(
  BaseLocal base,
  String persona,
  Map<String, String> tipoATabla,
) async {
  final filas =
      await (base.select(base.pendientes)..where(
            (t) =>
                t.personaId.equals(persona) &
                t.tipo.isIn(tipoATabla.keys) &
                (t.estado.equalsValue(EstadoPendiente.pendiente) |
                    t.estado.equalsValue(EstadoPendiente.rechazado)),
          ))
          .get();
  final salida = <String, Set<String>>{};
  for (final f in filas) {
    final tabla = tipoATabla[f.tipo];
    if (tabla == null) continue;
    try {
      final id = (jsonDecode(f.carga) as Map)['id'];
      if (id is String) (salida[tabla] ??= {}).add(id);
    } catch (_) {
      // Una carga que no se puede leer no impide traer lo demás.
    }
  }
  return salida;
}
