/// Lector de la **salida planeada de mi pareja** (modo pareja o equipo, decisión
/// D31): `GET /hab_bici_salida_compartida?persona_id=eq.<pareja>&fecha=gte.<hoy>`.
///
/// **Solo lee.** Lo que la persona comparte sube por la cola
/// (`RepositorioSalidaCompartida`); este lector nunca escribe. El id de la pareja
/// sale de `hab_pareja_estado().pareja.persona_id` (sin vínculo la lista del
/// servidor viene vacía). Pide **solo cinco columnas** y **no guarda nada** en
/// este equipo.
///
/// Sin conexión (o con cualquier error) devuelve `null` y la app sigue sin la
/// salida de la pareja: nunca bloquea ni reintenta sola. Los errores no cargan
/// datos.
library;

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../cola/contrato_pareja_bici.dart' show tablaSalidaCompartida;

/// Las columnas que se piden: las cuatro de la salida y la persona (para
/// descartar cualquier fila que no sea de [LectorSalidaPareja.leer]'s pareja).
const columnasQueSeLeenDeLaPareja =
    'persona_id,fecha,inicio,duracion_prevista_min,modificado_en';

abstract interface class LectorSalidaPareja {
  /// Las salidas planeadas de [parejaId] con fecha desde [desde]
  /// (`AAAA-MM-DD`), de la más cercana a la más lejana. `null` si no se pudo
  /// leer (sin red, sin sesión, error).
  Future<List<Map<String, Object?>>?> leer({
    required String parejaId,
    required String desde,
  });
}

/// Sobre el cliente de Supabase activo.
class LectorSalidaParejaSupabase implements LectorSalidaPareja {
  LectorSalidaParejaSupabase(this._cliente, {this.tope = 60});

  final SupabaseClient Function() _cliente;

  /// Filas máximas (una por día; el servidor las poda a los 30 días).
  final int tope;

  @override
  Future<List<Map<String, Object?>>?> leer({
    required String parejaId,
    required String desde,
  }) async {
    try {
      final c = _cliente();
      if (c.auth.currentSession == null) return null;
      final filas = await c
          .from(tablaSalidaCompartida)
          .select(columnasQueSeLeenDeLaPareja)
          .eq('persona_id', parejaId)
          .gte('fecha', desde)
          .order('fecha', ascending: true)
          .limit(tope);
      return [for (final f in filas) Map<String, Object?>.from(f)];
    } catch (e) {
      // Sin datos en el mensaje: solo el tipo de error.
      debugPrint('No se pudo leer la salida de la pareja (${e.runtimeType}).');
      return null;
    }
  }
}

/// Sin servidor: no hay nada que leer.
class LectorSalidaParejaNulo implements LectorSalidaPareja {
  const LectorSalidaParejaNulo();

  @override
  Future<List<Map<String, Object?>>?> leer({
    required String parejaId,
    required String desde,
  }) async => null;
}

/// Lo que devuelve una función (pruebas).
class LectorSalidaParejaDeFunciones implements LectorSalidaPareja {
  LectorSalidaParejaDeFunciones(this._leer);

  final Future<List<Map<String, Object?>>?> Function(
    String parejaId,
    String desde,
  )
  _leer;

  @override
  Future<List<Map<String, Object?>>?> leer({
    required String parejaId,
    required String desde,
  }) => _leer(parejaId, desde);
}
