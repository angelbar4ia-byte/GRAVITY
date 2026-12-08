/// Proveedores de **Música** para la app (Fase 8, M3; spec `fase-8-musica.md` 6.3,
/// 7.2 y PM-06). Es lo que usan **todos los módulos** (Hábitos, Alimentación, la
/// lectura, la oración, el gimnasio, la bici…) para poner el botón «Música» sin
/// importar de Hábitos ni de la bicicleta.
///
/// ## API para la pantalla y para los demás módulos
///
/// - `accesoMusicaProvider` (`AccesoMusica`): `puedeUsar` y, si no, `motivo`
///   (`sin_habitos`, `tablet_publica`, `sin_sesion`). **Si es `false`, el botón
///   no se dibuja y nada se consulta.** `musicaDisponibleProvider` es el mismo
///   dato como `bool`.
/// - `repositorioMusicaProvider` (`RepositorioMusica`): el de la persona en
///   pantalla; [RepositorioMusicaNulo] (`disponible == false`) si no hay acceso.
///   Métodos: `listas({actividad})`, `sugerida(actividad)`, `guardar(id?,
///   nombre, enlace, actividades)`, `restaurar(lista)` (el «Deshacer»),
///   `quitar(id)`, `ponerPrimero(id, actividad:)` y el flujo `cambios`. Lanzan un
///   `ErrorDeMusica` con `mensaje` listo para mostrar (`MusicaInvalida`,
///   `MusicaActividadLlena`, `MusicaTopeDeListas`, `MusicaNoDisponible`,
///   `MusicaListaNoExiste`); `MusicaInvalida.esServicioNoPermitido` dice que hay
///   que mostrar «Pega aquí solo listas de música…».
/// - `listasMusicaProvider` (`FutureProvider<List<ListaDeMusica>>`): todas las
///   listas, ordenadas; se **refresca solo** al cambiar (guardar, quitar, poner
///   primero o traer del servidor). Para la pantalla Música agrupa con
///   `agruparListasPorActividad(listas)`.
/// - `listaSugeridaMusicaProvider(actividad)`
///   (`FutureProvider.family<ListaDeMusica?, ActividadDeMusica>`): la lista
///   sugerida de esa actividad, o `null` si no hay ninguna **de esa actividad**
///   (el botón dice entonces «Agregar música para…»). Se refresca solo.
/// - `abridorDeMusicaProvider` (`AbridorDeMusica`): `abrir(lista)` y
///   `abrirEnlace(enlace)` → `ResultadoDeAbrirMusica` (`abierta` o
///   `noSePudoAbrir`; **nunca lanza**). Es lo que llama el botón **con un toque**;
///   no guarda nada. Con `noSePudoAbrir`: «No se pudo abrir. Abre tu app de música
///   y busca tu lista.» y *Copiar el enlace* (la pantalla usa el portapapeles).
/// - `bajarMusicaProvider` (`Future<int> Function()`): baja las listas del
///   servidor y las fusiona (último gana, respeta borrados pendientes); devuelve
///   cuántas cambiaron o `0` sin señal. Se llama **al abrir** la pantalla Música;
///   no hay Realtime.
/// - Rutas: `RutasMusica.lista`, `.agregar`, `.listaDe(actividadId)` y
///   `.agregarPara(actividadId)` (el parámetro `?actividad=` solo preselecciona).
///   Las pantallas se enchufan sobrescribiendo `pantallaMusicaProvider`.
///
/// **Equipos y roles:** teléfono, laptop y tablet personal sí; la **tablet
/// pública no tiene música ni con nombre y PIN**; cuidador, Hogar y la cuenta
/// maestra no usan Hábitos y no la ven.
///
/// **Sin historial, sin IA, sin bocinas:** ningún proveedor guarda qué lista se
/// abrió ni cuándo; nada de esto llama al asistente ni al puente de casa.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../nucleo/cola/proveedores_cola.dart';
import '../../nucleo/musica/abridor_de_enlaces.dart';
import '../../nucleo/musica/abridor_musica.dart';
import '../../nucleo/musica/actividades_musica.dart';
import '../../nucleo/musica/contrato_musica.dart';
import '../../nucleo/musica/lector_musica.dart';
import '../../nucleo/musica/repositorio_musica.dart';
import '../../nucleo/sesion/proveedores_sesion.dart';
import '../../nucleo/sesion/servicio_sesion_supabase.dart';
import '../avisos/con_avisos.dart' show tipoEquipoAvisosProvider;
import '../sesion_efectiva.dart';
import 'acceso_musica.dart';

export '../../nucleo/musica/abridor_de_enlaces.dart'
    show AbridorDeEnlaces, AbridorNulo, AbridorUrlLauncher, EnlacesExternos;
export '../../nucleo/musica/abridor_musica.dart'
    show AbridorDeMusica, ResultadoDeAbrirMusica;
export '../../nucleo/musica/actividades_musica.dart' show ActividadDeMusica;
export '../../nucleo/musica/contrato_musica.dart'
    show
        ErrorDeMusica,
        ListaDeMusica,
        MusicaActividadLlena,
        MusicaInvalida,
        MusicaListaNoExiste,
        MusicaNoDisponible,
        MusicaTopeDeListas,
        RepositorioMusica,
        RepositorioMusicaNulo;
export '../../nucleo/musica/enlaces_musica.dart'
    show ServicioDeMusica, limpiarEnlaceDeMusica, servicioDeEnlace;
export '../../nucleo/musica/sugerencia_musica.dart'
    show
        agruparListasPorActividad,
        listaSugeridaPara,
        listasDeActividad,
        ordenarListasDeMusica;
export 'acceso_musica.dart' show AccesoMusica, DestinoMusica, RutasMusica;

/// Quien abre enlaces de otras apps (`https`, `tel`, `sms`, `geo`). El arranque
/// pone `url_launcher`; por omisión (pruebas, demostración) no abre nada.
/// **Neutral:** lo usan la música, la bicicleta y los demás módulos.
final abridorDeEnlacesProvider = Provider<AbridorDeEnlaces>(
  (ref) => const AbridorNulo(),
);

final enlacesExternosProvider = Provider<EnlacesExternos>(
  (ref) => EnlacesExternos(ref.watch(abridorDeEnlacesProvider)),
);

/// «Abrir» una lista de música con un toque (solo servicios de música
/// permitidos; no guarda nada).
final abridorDeMusicaProvider = Provider<AbridorDeMusica>(
  (ref) => AbridorDeMusica(ref.watch(enlacesExternosProvider)),
);

/// Qué puede hacer **esta persona** en **este equipo** con la música.
final accesoMusicaProvider = Provider<AccesoMusica>((ref) {
  final sesion = ref.watch(sesionEfectivaProvider);
  return AccesoMusica.de(
    rol: sesion?.rol,
    esMaestra: sesion?.esMaestra ?? false,
    equipo: ref.watch(tipoEquipoAvisosProvider),
  );
});

/// ¿Se muestra el botón «Música» y existen las pantallas? (`false` en la tablet
/// pública, para el cuidador, Hogar y la cuenta maestra.)
final musicaDisponibleProvider = Provider<bool>(
  (ref) => ref.watch(accesoMusicaProvider).puedeUsar,
);

/// El repositorio de la persona en pantalla: tablas locales y cola, **local
/// primero**. Sin acceso (tablet pública, rol sin Hábitos, nadie en sesión) es el
/// nulo: **no toca la base ni la cola**.
final repositorioMusicaProvider = Provider<RepositorioMusica>((ref) {
  final acceso = ref.watch(accesoMusicaProvider);
  final persona = ref.watch(sesionEfectivaProvider)?.persona.id;
  if (!acceso.puedeUsar || persona == null) {
    return const RepositorioMusicaNulo();
  }
  final repo = RepositorioMusicaLocal(
    ref.watch(baseLocalProvider),
    persona: persona,
    cola: ref.watch(colaSinConexionProvider),
  );
  ref.onDispose(repo.cerrar);
  return repo;
});

/// Todas las listas de la persona, ordenadas. Se refresca solo cuando cambian.
final listasMusicaProvider = FutureProvider.autoDispose<List<ListaDeMusica>>((
  ref,
) {
  final repo = ref.watch(repositorioMusicaProvider);
  final suscripcion = repo.cambios.listen((_) => ref.invalidateSelf());
  ref.onDispose(suscripcion.cancel);
  return repo.listas();
});

/// La lista sugerida para una actividad (la de menor `orden` de las que la
/// incluyen); `null` si no hay ninguna **de esa actividad**. Se refresca sola.
final listaSugeridaMusicaProvider = FutureProvider.autoDispose
    .family<ListaDeMusica?, ActividadDeMusica>((ref, actividad) {
      final repo = ref.watch(repositorioMusicaProvider);
      final suscripcion = repo.cambios.listen((_) => ref.invalidateSelf());
      ref.onDispose(suscripcion.cancel);
      return repo.sugerida(actividad);
    });

/// Lee las listas del servidor con la sesión de quien está en pantalla. Sin
/// sesión real (demostración, pruebas) no hay servidor: no baja nada.
final lectorMusicaProvider = Provider<LectorMusica>((ref) {
  final sesion = ref.watch(sesionEfectivaProvider);
  final servicio = ref.watch(servicioSesionProvider);
  if (sesion != null && servicio is ServicioSesionSupabase) {
    return LectorMusicaSupabase(() => servicio.clienteActivo);
  }
  return const LectorMusicaNulo();
});

/// Baja las listas del servidor y las fusiona con lo local (último gana; no trae
/// de vuelta lo que se quitó sin señal). Devuelve cuántas cambiaron; `0` sin
/// señal, sin servidor o sin acceso. **No se llama sola**: la pantalla Música lo
/// pide al abrirse.
final bajarMusicaProvider = Provider<Future<int> Function()>((ref) {
  final repo = ref.watch(repositorioMusicaProvider);
  return () async {
    if (repo is! RepositorioMusicaLocal) return 0;
    return repo.traerDelServidor(ref.read(lectorMusicaProvider));
  };
});
