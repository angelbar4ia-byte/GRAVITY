/// Lector de la **música**: baja del servidor las listas de la persona
/// (`hab_musica_listas`; RLS «solo tú») para fusionarlas con lo local.
///
/// Sigue el patrón del lector de la bicicleta: un cliente que se pide al usar,
/// sin estado. **Solo lee**: lo que la persona hace se guarda primero en el
/// equipo y sube por la cola; este lector nunca escribe.
///
/// Sin conexión (o con cualquier fallo) devuelve `null` y la app sigue con lo
/// local: nunca bloquea ni reintenta sola. La tabla se lee **por tramos** de
/// 1 000 filas con un tope de seguridad (la cuota del servidor es de 100 listas
/// por persona). No se anota el contenido en ningún mensaje.
library;

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../cola/contrato_musica.dart';

abstract interface class LectorMusica {
  /// Lee las listas de la persona con los nombres de columna de la tabla. `null`
  /// si no se pudo (sin red, sin sesión, error del servidor).
  Future<List<Map<String, Object?>>?> leer();
}

/// Lee un tramo `[desde, a]` de una tabla.
typedef LeerTablaMusica =
    Future<List<Map<String, Object?>>> Function(String tabla, int desde, int a);

/// El lector sobre cualquier fuente que sepa leer un tramo de una tabla (el
/// cliente de Supabase en la app; una función en las pruebas).
class LectorMusicaDeTablas implements LectorMusica {
  LectorMusicaDeTablas(this._leerTramo, {this.tramo = 1000, this.tope = 5000});

  final LeerTablaMusica _leerTramo;
  final int tramo;
  final int tope;

  @override
  Future<List<Map<String, Object?>>?> leer() async {
    try {
      final filas = <Map<String, Object?>>[];
      for (var d = 0; d < tope; d += tramo) {
        final parte = await _leerTramo(tablaListasDeMusica, d, d + tramo - 1);
        filas.addAll(parte);
        if (parte.length < tramo) break;
      }
      return filas;
    } catch (error) {
      debugPrint(
        'Música: no se pudo bajar del servidor (${error.runtimeType}).',
      );
      return null;
    }
  }
}

/// El lector de la app: el cliente activo de Supabase.
class LectorMusicaSupabase extends LectorMusicaDeTablas {
  LectorMusicaSupabase(
    SupabaseClient Function() cliente, {
    super.tramo,
    super.tope,
  }) : super(
        (tabla, desde, a) async => [
          for (final f
              in await cliente()
                  .from(tabla)
                  .select()
                  .order('modificado_en', ascending: true)
                  .order('id', ascending: true)
                  .range(desde, a))
            (f as Map).cast<String, Object?>(),
        ],
      );
}

/// Sin servidor (demostración y pruebas): no hay nada que bajar.
class LectorMusicaNulo implements LectorMusica {
  const LectorMusicaNulo();

  @override
  Future<List<Map<String, Object?>>?> leer() async => null;
}
