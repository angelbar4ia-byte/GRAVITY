/// Estado del libro de la casa para las compras de comida (Ajustes de
/// Finanzas). Ver `datos/libro_casa_alimentacion.dart`.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart' show TipoLibro;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/sesion_efectiva.dart';
import '../../../nucleo/contratos/roles.dart';
import '../../../nucleo/sesion/proveedores_sesion.dart';
import '../../../nucleo/sesion/servicio_sesion_supabase.dart';
import '../datos/fuente_tablas.dart';
import '../datos/libro_casa_alimentacion.dart';
import 'proveedores.dart';

/// Repositorio según la sesión: Supabase con una sesión real; en memoria (los
/// libros compartidos que ve la persona) en demostración.
final repositorioLibroCasaAlimentacionProvider =
    Provider<RepositorioLibroCasaAlimentacion>((ref) {
      final sesion = ref.watch(sesionEfectivaProvider);
      final servicio = ref.watch(servicioSesionProvider);
      if (servicio is ServicioSesionSupabase && sesion?.hogarId != null) {
        return RepositorioLibroCasaAlimentacionSupabase(
          FuenteTablasSupabase(() => servicio.clienteActivo),
          hogarId: sesion!.hogarId!,
        );
      }
      // Se lee el contexto al escribir (no se observa): cambiar los libros no
      // debe borrar lo que se eligió en esta sesión de demostración.
      return RepositorioLibroCasaAlimentacionEnMemoria(
        librosCompartidos: () => {
          for (final l
              in ref.read(contextoFinanzasProvider).value?.libros ?? const [])
            if (l.tipo == TipoLibro.compartido && !l.archivado) l.id,
        },
        puedeEscribir: () =>
            sesion?.rol == Rol.dueno && !(sesion?.esMaestra ?? false),
      );
    });

/// El libro elegido (`null` si todavía no hay). `fijar` guarda en el servidor y
/// solo después cambia lo que se ve: si falla, queda lo anterior.
final libroCasaAlimentacionProvider =
    AsyncNotifierProvider<LibroCasaAlimentacionNotifier, String?>(
      LibroCasaAlimentacionNotifier.new,
    );

class LibroCasaAlimentacionNotifier extends AsyncNotifier<String?> {
  RepositorioLibroCasaAlimentacion get _repo =>
      ref.read(repositorioLibroCasaAlimentacionProvider);

  @override
  Future<String?> build() {
    ref.watch(repositorioLibroCasaAlimentacionProvider);
    return _repo.libroElegidoId();
  }

  /// Fija [libroId] (o lo quita con `null`). Lanza el error del servidor tal
  /// cual (`ErrorFinanzas`) para que la pantalla lo diga.
  Future<void> fijar(String? libroId) async {
    await _repo.elegir(libroId);
    state = AsyncData(libroId);
  }

  /// Vuelve a leer lo del servidor (otro aparato pudo cambiarlo).
  Future<void> refrescar() async {
    try {
      state = AsyncData(await _repo.libroElegidoId());
    } catch (e, st) {
      if (!state.hasValue) state = AsyncError(e, st);
    }
  }
}
