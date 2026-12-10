/// Estado del presupuesto de comida simple (Fase 8, D35 y D36).
library;

import 'package:alimentacion_dominio/alimentacion_dominio.dart' as dom;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart' show StateProvider;

import '../../../app/alimentacion/presupuesto_servidor.dart';
import '../../../app/sesion_efectiva.dart';
import '../../../diseno/proveedores.dart' show relojProvider;
import '../../../nucleo/papa/modo_papa.dart';
import '../casos_uso/libro_casa.dart';
import '../casos_uso/menu_en_presupuesto.dart';
import '../casos_uso/servicio_presupuesto_simple.dart';
import '../datos/presupuesto_simple.dart';
import 'proveedores.dart';

/// El repositorio del servidor (tablas `ali_presupuesto_semanal` y
/// `ali_lista_simple`, funciones `ali_*_simple` y cola sin conexión), **solo**
/// con sesión real y una cuenta que la matriz de permisos deja ver la lista:
/// dueño, pareja, cuenta maestra y, con el módulo de Papá conectado, el
/// familiar (D32). La cuenta Casa, la cuidadora y la tablet pública no lo
/// reciben nunca (D5, D28). Sin él, una sesión real muestra «todavía no está
/// activo» en lugar de datos que se pierdan o de ejemplo.
final repositorioPresupuestoServidorProvider =
    Provider<RepositorioPresupuestoSimple?>((ref) {
      if (!ref.watch(permisosPresupuestoProvider).puedeVerLista) return null;
      return ref.watch(repositorioPresupuestoDelServidorProvider);
    });

/// Demostración y pruebas: memoria, vacía. Sesión real: el del servidor si
/// existe; si no, el honesto sin servidor.
final repositorioPresupuestoSimpleProvider =
    Provider<RepositorioPresupuestoSimple>((ref) {
      if (ref.watch(alimentacionSinServidorProvider)) {
        return ref.watch(repositorioPresupuestoServidorProvider) ??
            const RepositorioPresupuestoSimpleSinServidor();
      }
      return RepositorioPresupuestoSimpleEnMemoria(
        ahora: ref.read(relojProvider).ahora,
        // Se lee al escribir: si cambia la persona en la tablet, lo agregado
        // queda con la persona de ese momento y la lista no se pierde.
        personaActual: () =>
            ref.read(sesionEfectivaProvider)?.persona.id ?? 'persona',
        menu: FuenteMenuDesdeAlimentacion(
          ref.read(repositorioAlimentacionProvider),
        ),
      );
    });

/// Cuenta de Alimentación de quien usa la app ahora. La cuenta **Casa** (la
/// tablet pública «Hogar», también cuando alguien entra con su PIN solo para
/// una acción y la pantalla sigue en modo Casa) no ve nada del presupuesto
/// (D14, D28).
final cuentaPresupuestoProvider = Provider<dom.CuentaAlimentacion>((ref) {
  final s = ref.watch(sesionEfectivaProvider);
  if (s == null || ref.watch(enAccionDeTabletCasaProvider)) {
    return dom.CuentaAlimentacion.casa;
  }
  return cuentaAlimentacionDe(s.rol, esMaestra: s.esMaestra);
});

/// Qué puede hacer esta cuenta. Con el módulo de Papá y Cuidados desconectado
/// (D32) el familiar no tiene Alimentación.
final permisosPresupuestoProvider = Provider<dom.PermisosPresupuestoSimple>(
  (ref) => dom.PermisosPresupuestoSimple(
    ref.watch(cuentaPresupuestoProvider),
    papaConectado: ref.watch(modoPapaConectadoProvider),
  ),
);

final servicioPresupuestoSimpleProvider = Provider<ServicioPresupuestoSimple>(
  (ref) => ServicioPresupuestoSimple(
    ref.watch(repositorioPresupuestoSimpleProvider),
    permisos: ref.watch(permisosPresupuestoProvider),
    personaId: ref.watch(sesionEfectivaProvider)?.persona.id ?? '',
    ahora: ref.read(relojProvider).ahora,
  ),
);

/// Lunes de la semana que se está viendo en la pantalla del presupuesto.
final semanaPresupuestoProvider = StateProvider<DateTime>(
  (ref) => dom.lunesDe(ref.read(relojProvider).ahora()),
);

/// Qué monto se está viendo en la pantalla: `null` = el del hogar; si no, el de
/// esa persona (el propio, o el de cualquiera si es la cuenta maestra). Al salir
/// de la pantalla vuelve al del hogar.
final ambitoPresupuestoProvider = StateProvider.autoDispose<String?>(
  (_) => null,
);

/// Contador para volver a pedir datos tras cada cambio.
final versionPresupuestoProvider = StateProvider<int>((_) => 0);

/// La vista de una semana (lunes). La tarjeta pide la de hoy; la pantalla, la
/// que se está mirando. Se suelta al salir de la pantalla: así una semana que
/// se vuelve a mirar se calcula con la fecha de ese momento (el arrastre de lo
/// no comprado depende de «hoy»).
final vistaPresupuestoProvider = FutureProvider.autoDispose
    .family<VistaPresupuesto, DateTime>((ref, semana) {
      ref.watch(versionPresupuestoProvider);
      return ref.watch(servicioPresupuestoSimpleProvider).vista(semana);
    });

/// Historial de precios por producto de la lista simple (sección 18).
final historialProductosProvider =
    FutureProvider.autoDispose<List<dom.HistorialProducto>>((ref) {
      ref.watch(versionPresupuestoProvider);
      return ref.watch(servicioPresupuestoSimpleProvider).historialDeProductos();
    });

/// La vista de una semana del monto de **una persona** (solo lo que ella agregó
/// y su propio monto). Misma vida que [vistaPresupuestoProvider].
final vistaPresupuestoDePersonaProvider = FutureProvider.autoDispose
    .family<VistaPresupuesto, ({DateTime semana, String personaId})>((
      ref,
      clave,
    ) {
      ref.watch(versionPresupuestoProvider);
      return ref
          .watch(servicioPresupuestoSimpleProvider)
          .vista(clave.semana, personaId: clave.personaId);
    });

/// El libro de la casa de Alimentación (`ali_ajustes.libro_casa_id`): leerlo,
/// elegirlo la primera vez que se cierra una compra y cambiarlo. **Es el que
/// reutiliza Ajustes de Finanzas** para cambiarlo. El dueño y la pareja lo
/// guardan (`ali_fijar_libro_casa`); la cuenta maestra lo lee.
final servicioLibroCasaProvider = Provider<ServicioLibroCasa>(
  (ref) => ServicioLibroCasa(
    ref.watch(repositorioPresupuestoSimpleProvider).libros,
    puedeElegir: ref.watch(permisosPresupuestoProvider).puedeElegirLibroDeLaCasa,
  ),
);

/// Cómo está el libro de la casa ahora (guardado, único, varios o ninguno), con
/// los libros compartidos del hogar. Tras cambiarlo, `ref.invalidate` esto.
final libroCasaProvider = FutureProvider.autoDispose<SituacionLibroCasa>((
  ref,
) {
  ref.watch(versionPresupuestoProvider);
  return ref.watch(servicioLibroCasaProvider).situacion();
});
