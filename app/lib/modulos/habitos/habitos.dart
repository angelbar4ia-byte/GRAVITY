/// Módulo **Hábitos** de GRAVITY (agente habitos, Fase 3).
///
/// Lo que la plataforma conecta en `app/lib/app/pantallas_externas.dart`:
///
/// - [rutasHabitos]: rutas **relativas** a `/habitos` (raíz = Hoy; `objetivos`,
///   `sos`, `reservado` y `eliminar/:tipo`; las tres últimas reservadas).
/// - [hojaPausa], [hojaHabito] y [hojaConsumo]: las tres opciones del (+)
///   (SOS, hábito del día y consumo) en una hoja.
/// - [servicioHabitosProvider], [hoyHabitosProvider] y
///   [repositorioHabitosProvider]: estado.
/// - [consultaLocalHabitos]: texto discreto para `habitos.resumen_hoy`
///   (nunca incluye hábitos sensibles ni sale del equipo, D3/D13).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:go_router/go_router.dart';

import 'estado/proveedores.dart';
import 'bicicleta/casos_uso/servicio_bicicleta.dart' show idBloqueBici;
import 'bicicleta/estado/proveedores_bici.dart'
    show conteoBiciHoyProvider, idObjetivoBiciProvider;
import 'bicicleta/pantallas/pareja_bici.dart'
    show explicacionDeRegistroDeHabitos;
import 'bicicleta/pantallas_bicicleta.dart' show pantallaDeBicicleta;
import 'gimnasio/estado/proveedores_gimnasio.dart'
    show conteoGimnasioHoyProvider, idObjetivoEntrenamientoProvider;
import 'gimnasio/pantallas_gimnasio.dart' show pantallaDeGimnasio;
import 'musica/pantallas_musica.dart' show pantallaDeMusica;
import '../../app/bicicleta/proveedores_bicicleta.dart'
    show hayBloquesDeBiciProvider;
import '../../app/bicicleta/rutas_bicicleta.dart' show pantallaBicicletaProvider;
import '../../app/gimnasio/rutas_gimnasio.dart' show pantallaGimnasioProvider;
import '../../app/musica/rutas_musica.dart' show pantallaMusicaProvider;
import '../../app/pantallas/registros_atencion.dart'
    show explicacionDeRegistroProvider;
import '../../app/sesion_efectiva.dart' show sesionEfectivaProvider;
import '../../app/sensibles/sensibles.dart' show fuenteDeDatosHabitosProvider;
import '../../nucleo/avisos/proveedores_avisos.dart'
    show fuenteDeRecordatoriosHabitosProvider;
import 'casos_uso/servicio_eliminar.dart';
import 'datos/fuentes_plataforma.dart';
import 'pantallas/agenda.dart';
import 'pantallas/asistente.dart';
import 'pantallas/eliminar.dart';
import 'pantallas/espiritual.dart';
import 'pantallas/hoja_registro.dart';
import 'pantallas/hoy.dart';
import 'pantallas/lector.dart';
import 'pantallas/progreso.dart';
import 'pantallas/objetivos.dart';
import 'pantallas/pausa.dart';

export 'estado/proveedores.dart'
    show
        hoyHabitosProvider,
        repositorioHabitosProvider,
        servicioHabitosProvider;

Page<void> Function(BuildContext, GoRouterState) _pagina(
  Widget Function(BuildContext) b,
) =>
    (context, state) =>
        NoTransitionPage<void>(key: state.pageKey, child: b(context));

List<RouteBase> rutasHabitos() => [
  GoRoute(path: '/', pageBuilder: _pagina((_) => const PantallaHoyHabitos())),
  GoRoute(
    path: 'objetivos',
    pageBuilder: _pagina((_) => const PantallaObjetivos()),
  ),
  GoRoute(path: 'agenda', pageBuilder: _pagina((_) => const PantallaAgenda())),
  GoRoute(
    path: 'asistente',
    pageBuilder: _pagina((_) => const PantallaAsistente()),
  ),
  GoRoute(
    path: 'espiritual',
    pageBuilder: _pagina((_) => const PantallaEspiritual()),
  ),
  GoRoute(
    path: 'lector',
    pageBuilder: (context, state) => NoTransitionPage<void>(
      key: state.pageKey,
      child: PantallaLector(
        libro: int.tryParse(state.uri.queryParameters['libro'] ?? '') ?? 43,
        cap: int.tryParse(state.uri.queryParameters['cap'] ?? '') ?? 1,
      ),
    ),
  ),
  GoRoute(
    path: 'lector/nota',
    pageBuilder: (context, state) => NoTransitionPage<void>(
      key: state.pageKey,
      child: PantallaNotaLector(
        libro: int.tryParse(state.uri.queryParameters['libro'] ?? '') ?? 43,
        cap: int.tryParse(state.uri.queryParameters['cap'] ?? '') ?? 1,
        ver: int.tryParse(state.uri.queryParameters['ver'] ?? '') ?? 1,
      ),
    ),
  ),
  GoRoute(path: 'planes', pageBuilder: _pagina((_) => const PantallaPlanes())),
  GoRoute(
    path: 'devocional',
    pageBuilder: _pagina((_) => const PantallaDevocional()),
  ),
  GoRoute(
    path: 'oracion',
    pageBuilder: _pagina((_) => const PantallaOracion()),
  ),
  GoRoute(
    path: 'progreso',
    pageBuilder: _pagina((_) => const PantallaProgreso()),
  ),
  GoRoute(
    path: 'revision',
    pageBuilder: _pagina((_) => const PantallaRevision()),
  ),
  GoRoute(path: 'sos', pageBuilder: _pagina((_) => const PantallaPausa())),
  GoRoute(
    path: 'reservado',
    pageBuilder: _pagina((_) => const PantallaReservado()),
  ),
  GoRoute(
    path: 'eliminar/:tipo',
    pageBuilder: (context, state) => NoTransitionPage<void>(
      key: state.pageKey,
      child: PantallaHabitoEliminar(
        tipo: TipoHabito.values.firstWhere(
          (t) => t.name == state.pathParameters['tipo'],
          orElse: () => TipoHabito.cigarrillo,
        ),
      ),
    ),
  ),
];

/// SOS "tengo un antojo" como pantalla completa dentro de la hoja del (+) o
/// del diálogo de Ctrl + N: al terminar cierra esa hoja (no navega). Va detrás
/// de la puerta reservada (PIN, sin capturas, nunca en la tablet pública).
Widget hojaPausa() => Builder(
  builder: (contexto) =>
      PantallaPausa(alTerminar: () => Navigator.of(contexto).pop()),
);

/// Registro rápido de un hábito del día (botón (+)): lista lo de hoy con
/// *Hecho* y *Deshacer*. Solo objetivos normales, nada sensible.
Widget hojaHabito() => const HojaHabito();

/// Registro rápido de un consumo (cigarrillo o refresco) en un toque con
/// *Deshacer*. Reservado: detrás de la puerta (PIN o huella, FLAG_SECURE,
/// oculto en modo privado, nunca en la tablet pública; D13 y D21).
Widget hojaConsumo() => const HojaConsumo();

/// Respuesta de `habitos.resumen_hoy` (solo lo no sensible). El entrenamiento y
/// la bici cuentan cada uno como **un elemento más** (solo el conteo: nunca
/// cargas, series, molestias ni cifras de salidas, D3 y D6) y sus objetivos no se
/// cuentan dos veces.
final consultaLocalHabitos = FutureProvider<String>((ref) async {
  final gim = await ref.watch(conteoGimnasioHoyProvider.future);
  final bici = await ref.watch(conteoBiciHoyProvider.future);
  return ref
      .watch(servicioHabitosProvider)
      .resumenHoy(
        excluirObjetivoId: ref.watch(idObjetivoEntrenamientoProvider),
        excluirObjetivoIds: {?ref.watch(idObjetivoBiciProvider)},
        extraTotal: gim.total + bici.total,
        extraHechos: gim.hechos + bici.hechos,
      );
});

/// Lo que la plataforma suma a los `overrides` de Riverpod: exportar mis
/// datos y recordatorios locales de Hábitos.
List<Override> get sobrescriturasHabitos => [
  // Las pantallas reales de «Mi gimnasio» (E1 a E10) en lugar de las maquetas.
  pantallaGimnasioProvider.overrideWithValue(pantallaDeGimnasio),
  // Las pantallas reales de «Bicicleta» (B1 a B9) en lugar de las maquetas.
  pantallaBicicletaProvider.overrideWithValue(pantallaDeBicicleta),
  // Las pantallas reales de «Música» (M1, M2 y M4) en lugar de las maquetas.
  pantallaMusicaProvider.overrideWithValue(pantallaDeMusica),
  // «Por revisar»: una salida compartida que el servidor negó por falta de
  // consentimiento (55000) se explica con «Activa el modo pareja».
  explicacionDeRegistroProvider.overrideWithValue(
    explicacionDeRegistroDeHabitos,
  ),
  // Con los bloques de la bicicleta en la agenda, esos bloques ya recuerdan y
  // los avisos propios de la bicicleta no se duplican.
  hayBloquesDeBiciProvider.overrideWith(
    (ref) =>
        () async {
          final persona = ref.read(sesionEfectivaProvider)?.persona.id;
          if (persona == null) return false;
          try {
            final ids = {
              idBloqueBici(persona, 'salida'),
              idBloqueBici(persona, 'preparar'),
            };
            final bloques = await ref.read(repositorioAgendaProvider).bloques();
            return bloques.any((b) => b.activo && ids.contains(b.id));
          } catch (_) {
            return false;
          }
        },
  ),
  fuenteDeDatosHabitosProvider.overrideWith(
    (ref) => FuenteDeDatosDeHabitos(
      ref.watch(repositorioHabitosProvider),
      ref.watch(repositorioAgendaProvider),
      ref.watch(documentosSensiblesProvider),
    ),
  ),
  fuenteDeRecordatoriosHabitosProvider.overrideWith(
    (ref) => FuenteDeRecordatoriosDeHabitos(
      ref.watch(repositorioAgendaProvider),
      ref.watch(servicioEliminarProvider),
    ),
  ),
];
