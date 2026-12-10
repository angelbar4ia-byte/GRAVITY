/// El **rastro de la bicicleta en la agenda de Hábitos** y su borrado
/// (decisión del dueño, 7/dic/2026; B7-M6).
///
/// «Borrar mis datos › bicicleta» ya borra las cuatro tablas `hab_bici_*`, las
/// rutas y el contacto y la copia local. Pero la bicicleta deja otras tres cosas
/// que **Hábitos** guarda en sus propias tablas: el objetivo «Bicicleta», sus
/// registros por fecha (uno por sábado: el patrón de salidas) y los dos bloques
/// de la agenda (preparación del viernes y salida del sábado). Con el alcance
/// `bicicleta` también se van, en el servidor y en el equipo. Con `todo` ya se
/// van con todo lo demás (`hab_borrar_datos_de`); el gimnasio y la música **no se
/// tocan**.
///
/// - **Quién lo hace.** Los ids son de la bicicleta (UUID v5 de la persona) y los
///   conoce el servicio de la bicicleta de Hábitos: él implementa
///   [BorradorDeRastroBiciEnAgenda]. La plataforma solo lo conecta al borrado
///   ([BorradoDeMisDatos.alBorrarRastroBicicletaEnAgenda]).
/// - **Sin señal** el borrado no se pierde: [encolarBorradoDelRastroBici] deja en
///   la cola un borrado por `id` del objetivo y de cada bloque (tipos
///   [TipoColaRastroBici], los sube el enviador como cualquier otro borrado) y
///   quita de la cola lo que de eso aún esperaba **subir** (el objetivo, los
///   registros) para que no resucite lo borrado. Los registros se van en cascada
///   al borrar el objetivo y el bloque (`on delete cascade`).
library;

import 'dart:convert';

import 'package:drift/drift.dart';

import '../base_local/base_local.dart';
import '../cola/cola_sin_conexion.dart';
import '../cola/contrato_habitos.dart' show TipoColaHabitos;
import '../cola/contrato_rastro_bici.dart';
import '../gimnasio/uuid_v5.dart';
import 'ids_bici.dart';

/// Lo que implementa el servicio de la bicicleta de Hábitos
/// (`ServicioBicicleta.borrarRastroEnAgenda`).
abstract interface class BorradorDeRastroBiciEnAgenda {
  /// Borra el objetivo «Bicicleta» de la persona, sus registros por fecha y sus
  /// bloques de la agenda (preparación y salida), en el equipo y en el servidor.
  /// Sin señal, lo que no pueda borrar ahora lo deja en la cola
  /// ([encolarBorradoDelRastroBici]). Idempotente.
  Future<void> borrarRastroEnAgenda();
}

/// Deja en la cola el borrado del [objetivoId] y de cada bloque de [bloqueIds]
/// de [persona] y quita de la cola lo que de ellos esperaba **subir** (el
/// objetivo en `habitos.objetivo`, los registros en `habitos.registro` cuyo
/// `objetivo_id` o `bloque_id` es uno de estos).
///
/// Cada entrada lleva un id propio de este momento ([ahora]): como el objetivo y
/// los bloques tienen siempre el mismo id, un segundo «Borrar mis datos ›
/// bicicleta» (tras volver a usar la bicicleta) debe poder encolarse otra vez.
Future<void> encolarBorradoDelRastroBici({
  required BaseLocal base,
  required ColaSinConexion cola,
  required String persona,
  required String objetivoId,
  required Iterable<String> bloqueIds,
  DateTime? ahora,
}) async {
  final instante = (ahora ?? DateTime.now()).microsecondsSinceEpoch;
  final bloques = bloqueIds.toSet();
  // Lo que esperaba subir de estos ids no debe resucitarlos.
  final filas =
      await (base.select(base.pendientes)..where(
            (t) =>
                t.personaId.equals(persona) &
                t.tipo.isIn(const [
                  TipoColaHabitos.objetivo,
                  TipoColaHabitos.registro,
                ]) &
                (t.estado.equalsValue(EstadoPendiente.pendiente) |
                    t.estado.equalsValue(EstadoPendiente.rechazado)),
          ))
          .get();
  final sobran = <String>[];
  for (final f in filas) {
    try {
      final c = (jsonDecode(f.carga) as Map).cast<String, Object?>();
      final esDeLaBici = f.tipo == TipoColaHabitos.objetivo
          ? c['id'] == objetivoId
          : c['objetivo_id'] == objetivoId || bloques.contains(c['bloque_id']);
      if (esDeLaBici) sobran.add(f.id);
    } catch (_) {
      // Una carga ilegible no es de la bicicleta que se conoce: se deja.
    }
  }
  if (sobran.isNotEmpty) {
    await (base.delete(base.pendientes)..where((t) => t.id.isIn(sobran))).go();
  }
  Future<void> encolar(String tipo, String id) => cola.encolar(
    tipo: tipo,
    id: uuidV5(espacioIdsBici, 'cola|$tipo|$persona|$id|$instante'),
    carga: {'id': id},
    personaId: persona,
  );
  await encolar(TipoColaRastroBici.objetivoBorrar, objetivoId);
  for (final b in bloques) {
    await encolar(TipoColaRastroBici.bloqueBorrar, b);
  }
}
