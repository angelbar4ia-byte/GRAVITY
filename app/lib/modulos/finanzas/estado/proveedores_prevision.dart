/// Estado de los pagos grandes (Fase 8, etapa 5): el repositorio, lo cargado,
/// el servicio y lo calculado del libro activo.
///
/// El repositorio es el de **Supabase** con la sesión real (migraciones
/// `20261181` a `20261185`) y el de **memoria** en demostración y en las
/// pruebas. Las pantallas trabajan contra la interfaz [RepositorioPrevision].
/// El dinero de esta sección nunca va a la IA ni a las bocinas (D3, D6).
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../app/sesion_efectiva.dart';
import '../../../nucleo/sesion/proveedores_sesion.dart';
import '../../../nucleo/sesion/servicio_sesion_supabase.dart';
import '../casos_uso/servicio_prevision.dart';
import '../datos/fuente_tablas.dart';
import '../datos/repositorio_prevision.dart';
import '../datos/repositorio_prevision_supabase.dart';
import 'presupuesto_prevision.dart';
import 'proveedores.dart';

/// Dónde se guardan los pagos grandes: Supabase con la sesión de la persona;
/// en demostración y sin sesión, en memoria. Se reinicia al cambiar de persona.
final repositorioPrevisionProvider = Provider<RepositorioPrevision>((ref) {
  final sesion = ref.watch(sesionEfectivaProvider);
  final servicio = ref.watch(servicioSesionProvider);
  if (sesion != null &&
      servicio is ServicioSesionSupabase &&
      sesion.hogarId != null) {
    final repo = RepositorioPrevisionSupabase(
      fuente: FuenteTablasSupabase(() => servicio.clienteActivo),
    );
    ref.onDispose(repo.cerrar);
    // Un fallo de carga nunca tumba la pantalla; sin señal se vuelve a pedir
    // con la próxima recarga de Finanzas.
    unawaited(repo.cargar().then((_) {}, onError: (Object _) {}));
    final registro = ref.read(recargasAuxiliaresFinanzasProvider);
    Future<void> recargar() => repo.cargar();
    registro.add(recargar);
    ref.onDispose(() => registro.remove(recargar));
    return repo;
  }
  final repo = RepositorioPrevisionEnMemoria(
    datosDeFinanzas: () =>
        ref.read(repositorioFinanzasProvider).actual?.datos ??
        (throw StateError('Finanzas aún no está cargada')),
  );
  ref.onDispose(repo.cerrar);
  return repo;
});

/// Lo cargado, vivo: cambia al crear, ajustar, pagar o dar de baja.
final previsionGuardadaProvider =
    NotifierProvider<PrevisionGuardada, DatosPrevision>(PrevisionGuardada.new);

class PrevisionGuardada extends Notifier<DatosPrevision> {
  @override
  DatosPrevision build() {
    final repo = ref.watch(repositorioPrevisionProvider);
    final suscripcion = repo.cambios.listen((d) => state = d);
    ref.onDispose(suscripcion.cancel);
    return repo.actuales;
  }
}

/// Los pagos grandes del libro [libroId] (gastos activos y sus sobres).
final previsionDelLibroProvider = Provider.family<PrevisionDelLibro, String>((
  ref,
  libroId,
) => PrevisionDelLibro.de(ref.watch(previsionGuardadaProvider), libroId));

/// Casos de uso de los pagos grandes con la persona, su rol y el reloj.
final servicioPrevisionProvider = Provider<ServicioPrevision>(
  (ref) => ServicioPrevision(
    finanzas: ref.watch(servicioFinanzasProvider),
    repositorio: ref.watch(repositorioPrevisionProvider),
  ),
);

/// Claves de aviso ya emitidas en la sesión de esta persona.
final avisosPrevisionEmitidosProvider = Provider<Set<String>>((ref) {
  ref.watch(sesionEfectivaProvider.select((s) => s?.persona.id));
  return <String>{};
});

/// Sugerencias de «esto se repitió» (P7) que la persona descartó. Se recuerdan
/// por libro y, en lo posible, en el dispositivo (no es un dato financiero:
/// solo la clave de la sugerencia).
final sugerenciasDescartadasProvider =
    NotifierProvider<SugerenciasDescartadas, Set<String>>(
      SugerenciasDescartadas.new,
    );

class SugerenciasDescartadas extends Notifier<Set<String>> {
  static const _llave = 'finanzas.previsible.descartadas';

  @override
  Set<String> build() {
    ref.watch(sesionEfectivaProvider.select((s) => s?.persona.id));
    unawaited(_leer());
    return const {};
  }

  Future<void> _leer() async {
    try {
      final p = await SharedPreferences.getInstance();
      final guardadas = p.getStringList(_llave);
      if (guardadas != null && ref.mounted) {
        state = {...state, ...guardadas};
      }
    } catch (_) {
      // Sin almacén local: se recuerda solo mientras la sesión dure.
    }
  }

  /// La clave de una sugerencia de un libro.
  static String clave(String libroId, String categoriaId, int mes) =>
      '$libroId:$categoriaId:$mes';

  Future<void> descartar(String clave) async {
    state = {...state, clave};
    try {
      final p = await SharedPreferences.getInstance();
      await p.setStringList(_llave, state.toList());
    } catch (_) {
      // Ver [build].
    }
  }
}
