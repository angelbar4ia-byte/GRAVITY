/// Lector de «Bicicleta»: baja del servidor las cinco tablas de la persona
/// (`hab_bici_*` y `hab_musica_listas`; RLS: solo lo suyo) para fusionarlas con
/// lo local.
///
/// Sigue el patrón del lector del gimnasio: un cliente que se pide al usar, sin
/// estado. **Solo lee**: lo que la persona hace se guarda primero en el equipo y
/// sube por la cola (`RepositorioBici`); este lector nunca escribe.
///
/// Sin conexión (o con cualquier fallo) devuelve `null` y la app sigue con lo
/// local: nunca bloquea ni reintenta sola. Las tablas se leen **por tramos** de
/// 1 000 filas con un tope de seguridad.
library;

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Lo que trajo el servidor, con los nombres de columna de las tablas, listo
/// para `RepositorioBici.fusionarDelServidor`.
class FilasBiciServidor {
  const FilasBiciServidor({
    this.perfil = const [],
    this.bicicletas = const [],
    this.mantenimientos = const [],
    this.salidas = const [],
    this.listasMusica = const [],
  });

  final List<Map<String, Object?>> perfil;
  final List<Map<String, Object?>> bicicletas;
  final List<Map<String, Object?>> mantenimientos;
  final List<Map<String, Object?>> salidas;
  final List<Map<String, Object?>> listasMusica;

  int get total =>
      perfil.length +
      bicicletas.length +
      mantenimientos.length +
      salidas.length +
      listasMusica.length;
}

abstract interface class LectorBici {
  /// Lee las cinco tablas de la persona. `null` si no se pudo (sin red, sin
  /// sesión, error del servidor).
  Future<FilasBiciServidor?> leer();
}

/// Lee un tramo `[desde, a]` de una tabla.
typedef LeerTablaBici =
    Future<List<Map<String, Object?>>> Function(String tabla, int desde, int a);

/// El lector sobre cualquier fuente que sepa leer un tramo de una tabla (el
/// cliente de Supabase en la app; una función en las pruebas).
class LectorBiciDeTablas implements LectorBici {
  LectorBiciDeTablas(this._leerTramo, {this.tramo = 1000, this.tope = 5000});

  final LeerTablaBici _leerTramo;
  final int tramo;

  /// Filas máximas por tabla (la cuota del servidor para salidas es de 1 500).
  final int tope;

  Future<List<Map<String, Object?>>> _tabla(String nombre) async {
    final r = <Map<String, Object?>>[];
    for (var d = 0; d < tope; d += tramo) {
      final parte = await _leerTramo(nombre, d, d + tramo - 1);
      r.addAll(parte);
      if (parte.length < tramo) break;
    }
    return r;
  }

  @override
  Future<FilasBiciServidor?> leer() async {
    try {
      return FilasBiciServidor(
        perfil: await _tabla('hab_bici_perfil'),
        bicicletas: await _tabla('hab_bici_bicicletas'),
        mantenimientos: await _tabla('hab_bici_mantenimientos'),
        salidas: await _tabla('hab_bici_salidas'),
        listasMusica: await _tabla('hab_musica_listas'),
      );
    } catch (error) {
      // Sin red o sin permiso: se sigue con lo local. No se anota el contenido.
      debugPrint(
        'Bicicleta: no se pudo bajar del servidor (${error.runtimeType}).',
      );
      return null;
    }
  }
}

/// El lector de la app: el cliente activo de Supabase.
class LectorBiciSupabase extends LectorBiciDeTablas {
  LectorBiciSupabase(SupabaseClient Function() cliente)
    : super(
        (tabla, desde, a) async => [
          for (final f
              in await cliente()
                  .from(tabla)
                  .select()
                  .order('modificado_en', ascending: true)
                  .range(desde, a))
            (f as Map).cast<String, Object?>(),
        ],
      );
}

/// Sin servidor (demostración y pruebas): no hay nada que bajar.
class LectorBiciNulo implements LectorBici {
  const LectorBiciNulo();

  @override
  Future<FilasBiciServidor?> leer() async => null;
}
