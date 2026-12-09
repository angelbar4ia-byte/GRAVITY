/// Conecta los avisos con la app (Fase 2, D20): crea el [ServicioAvisos] con
/// el contexto del equipo (teléfono, tablet personal o pública, laptop; quién
/// está dentro), lo arranca, registra el equipo al entrar una persona y lo da de
/// baja al salir, y abre la bandeja al tocar una notificación.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../modulos/cuidados/estado/proveedores.dart'
    show repositorioCuidadosProvider, versionCuidadosProvider;
import '../../nucleo/avisos/notificador.dart' show AccionDeNotificacion;
import '../../nucleo/avisos/proveedores_avisos.dart';
import 'accion_posponer_toma.dart';
import 'recordatorios_cuidados.dart';
import '../../nucleo/avisos/aviso.dart';
import '../../nucleo/avisos/aviso_descanso.dart'
    show ServicioAvisoDescanso, esCargaDeAvisoDescanso;
import '../../nucleo/avisos/recordatorios.dart';
import '../../nucleo/avisos/recordatorios_habitos.dart'
    show FuenteDeRecordatoriosHabitos;
import '../../nucleo/bici/recordatorios_bici.dart'
    show FuenteCombinadaDeRecordatorios, esCargaDeAvisoBici;
import '../../nucleo/avisos/servicio_recordatorios_habitos.dart';
import '../../nucleo/avisos/repositorio_avisos.dart';
import '../../nucleo/avisos/servicio_avisos.dart';
import '../../nucleo/contratos/dispositivo.dart';
import '../../nucleo/contratos/roles.dart';
import '../../nucleo/contratos/rutas.dart';
import '../../nucleo/papa/modo_papa.dart';
import '../../nucleo/papa/sincronia_modo_papa.dart';
import '../../nucleo/permisos/permisos.dart' show puedeUsarHabitos;
import '../../nucleo/seguridad/pin.dart' show rolVeDinero;
import '../../nucleo/seguridad/proveedores_seguridad.dart';
import '../../nucleo/sesion/proveedores_sesion.dart';
import '../../nucleo/tablet/controlador_tablet.dart';
import '../../diseno/proveedores.dart' show relojProvider;
import '../dispositivo.dart';
import '../bicicleta/acceso_bicicleta.dart' show RutasBicicleta;
import '../gimnasio/acceso_gimnasio.dart' show RutasGimnasio;
import '../navegacion.dart';
import '../router.dart';
import '../sesion_efectiva.dart';

/// Qué clase de equipo es este para los avisos.
final tipoEquipoAvisosProvider = Provider<TipoEquipoAvisos>((ref) {
  return switch (ref.watch(tipoDispositivoProvider)) {
    TipoDispositivo.telefono => TipoEquipoAvisos.telefono,
    TipoDispositivo.laptop => TipoEquipoAvisos.laptop,
    TipoDispositivo.tablet =>
      ref.watch(
            controladorTabletProvider.select((e) => e.configuracion.esPersonal),
          )
          ? TipoEquipoAvisos.tabletPersonal
          : TipoEquipoAvisos.tabletPublica,
  };
});

/// Quién está dentro: la persona de la sesión efectiva (en la tablet, la que
/// entró con su PIN). La cuenta Hogar no es una persona con avisos.
final contextoAvisosProvider = Provider<ContextoAvisos>((ref) {
  final sesion = ref.watch(sesionEfectivaProvider);
  final rol = sesion?.rol;
  final papa = ref.watch(modoPapaConectadoProvider);
  return ContextoAvisos(
    tipo: ref.watch(tipoEquipoAvisosProvider),
    personaId: rol == null || rol == Rol.casa ? null : sesion!.persona.id,
    esMaestra: sesion?.esMaestra ?? false,
    puedeRecibir: rol != null && rolVeDinero(rol),
    usaHabitos:
        rol != null &&
        puedeUsarHabitos(rol, esMaestra: sesion?.esMaestra ?? false),
    // Con el módulo de Papá y Cuidados desconectado, nadie recibe avisos de
    // Cuidados ni de Papá (la cuidadora, ninguno).
    recibeCuidados: papa && (rol == Rol.cuidador || rol == Rol.dueno),
    papaConectado: papa,
  );
});

/// Fuentes de recordatorios que se suman a la de Hábitos (la bicicleta, Fase 8).
/// El arranque las pone; sin ellas, solo cuenta la de Hábitos.
final fuentesExtraDeRecordatoriosProvider =
    Provider<List<FuenteDeRecordatoriosHabitos>>((ref) => const []);

/// Recordatorios locales de Hábitos (Fase 3): teléfono y tablet personal.
final recordatoriosHabitosProvider = Provider<ServicioRecordatoriosHabitos>((
  ref,
) {
  final extra = ref.watch(fuentesExtraDeRecordatoriosProvider);
  return ServicioRecordatoriosHabitos(
    notificador: ref.watch(notificadorProvider),
    fuente: extra.isEmpty
        ? ref.watch(fuenteDeRecordatoriosHabitosProvider)
        : FuenteCombinadaDeRecordatorios([
            ref.watch(fuenteDeRecordatoriosHabitosProvider),
            ...extra,
          ]),
    almacen: ref.watch(almacenSeguroProvider),
    contexto: () => ref.read(contextoAvisosProvider),
    preferencias: () async {
      try {
        return await ref.read(repositorioAvisosProvider)?.preferencias() ??
            const PreferenciasAvisos();
      } catch (_) {
        return const PreferenciasAvisos();
      }
    },
  );
});

/// El aviso local «Termina tu descanso» de Mi gimnasio (Fase 8, PG-18): lo
/// programa y lo cancela el temporizador de descanso de la sesión en curso
/// (`alCambiarDescanso`). Mismas reglas que los recordatorios de Hábitos: solo
/// el teléfono y la tablet personal, y respeta el interruptor de Ajustes ›
/// Notificaciones.
final servicioAvisoDescansoProvider = Provider<ServicioAvisoDescanso>(
  (ref) => ServicioAvisoDescanso(
    notificador: ref.watch(notificadorProvider),
    contexto: () => ref.read(contextoAvisosProvider),
    preferencias: () async {
      try {
        return await ref.read(repositorioAvisosProvider)?.preferencias() ??
            const PreferenciasAvisos();
      } catch (_) {
        return const PreferenciasAvisos();
      }
    },
    activado: () => ref.read(recordatoriosHabitosProvider).activado(),
  ),
);

/// Reprograma los recordatorios de Cuidados (tomas y comidas) de quien está
/// de turno en este equipo. Sin sesión, solo cancela lo anterior. Con el módulo
/// de Papá y Cuidados desconectado **no programa nada** y cancela lo que había
/// (vuelve a programarlos al reconectarlo).
Future<void> reprogramarCuidadosDeEsteEquipo(WidgetRef ref) async {
  try {
    final papa = ref.read(modoPapaConectadoProvider);
    final sesion = papa ? ref.read(sesionEfectivaProvider) : null;
    PreferenciasAvisos prefs;
    try {
      prefs =
          await ref.read(repositorioAvisosProvider)?.preferencias() ??
          const PreferenciasAvisos();
    } catch (_) {
      prefs = const PreferenciasAvisos();
    }
    await reprogramarRecordatoriosCuidados(
      repositorio: ref.read(repositorioCuidadosProvider),
      notificador: ref.read(notificadorProvider),
      almacen: ref.read(almacenSeguroProvider),
      rol: sesion?.rol, // sin sesión (o con el módulo apagado): solo cancela
      personaId: sesion?.persona.id,
      esMaestra: sesion?.esMaestra ?? false,
      ahora: ref.read(relojProvider).ahora(),
      preferencias: prefs,
      tabletPublica:
          ref.read(tipoEquipoAvisosProvider) == TipoEquipoAvisos.tabletPublica,
    );
  } catch (_) {
    // Los recordatorios nunca rompen la app.
  }
}

/// Ruta a la que lleva tocar un aviso del servidor según su [tipo]: la toma de
/// Cuidados abre Medicamentos; todo lo demás, la bandeja.
String rutaAlAbrirAvisoDeTipo(String? tipo) => tipo == 'recordatorio_toma'
    ? RutasApp.cuidadosMedicamentos
    : RutasApp.avisos;

/// Lee el aviso (la carga de un push es su id) para decidir adónde ir; si no
/// se puede leer, abre la bandeja.
Future<void> _abrirAvisoDelServidor(Ref ref, String? id) async {
  String? tipo;
  if (id != null) {
    try {
      tipo = (await ref.read(repositorioAvisosProvider)?.leer(id))?.tipo;
    } catch (_) {}
  }
  ref.read(routerProvider).go(rutaAlAbrirAvisoDeTipo(tipo));
}

final servicioAvisosProvider = Provider<ServicioAvisos>((ref) {
  final notificador = ref.watch(notificadorProvider);
  final servicio = ServicioAvisos(
    notificador: notificador,
    fuentePush: ref.watch(fuentePushProvider),
    repositorio: () => ref.read(repositorioAvisosProvider),
    almacen: ref.watch(almacenSeguroProvider),
    contexto: () => ref.read(contextoAvisosProvider),
    recordatorios: RecordatoriosLocales(
      notificador: notificador,
      almacen: ref.watch(almacenSeguroProvider),
      vencimientos: ref.watch(fuenteDeVencimientosProvider),
    ),
    alAbrirAviso: (carga) {
      // Los recordatorios de Hábitos llevan su clave (`hab:…`); abrir uno lleva
      // a Hábitos (lo sensible pide el PIN allí), no a la bandeja de Finanzas.
      // «Termina tu descanso» lleva a la sesión en curso.
      if (esCargaDeAvisoDescanso(carga)) {
        ref.read(routerProvider).go(RutasGimnasio.sesionEnCurso);
        return;
      }
      // Los avisos de la bicicleta abren Bicicleta (sin datos en el aviso).
      if (esCargaDeAvisoBici(carga)) {
        ref.read(routerProvider).go(RutasBicicleta.hoy);
        return;
      }
      if (carga != null && carga.startsWith('hab:')) {
        ref.read(routerProvider).go(Rutas.habitos);
        return;
      }
      // Cuidados: el aviso de toma (local o del servidor) abre Medicamentos;
      // no escribe nada ni marca la toma desde el aviso.
      if (carga != null && carga.startsWith('cui:recordatorio_toma:')) {
        // Con el módulo de Papá y Cuidados desconectado no hay a dónde ir.
        if (ref.read(modoPapaConectadoProvider)) {
          ref.read(routerProvider).go(RutasApp.cuidadosMedicamentos);
        }
        return;
      }
      unawaited(_abrirAvisoDelServidor(ref, carga));
    },
    alAccion: (carga, accion) {
      // Cuidados: *Posponer al siguiente turno* llama a cui_posponer_toma.
      if (accion == AccionDeNotificacion.posponerTurno) {
        // Con el módulo de Papá y Cuidados desconectado no se atiende.
        if (!ref.read(modoPapaConectadoProvider)) return;
        unawaited(
          posponerTomaDesdeAviso(
            carga: carga,
            accion: accion,
            repositorio: ref.read(repositorioCuidadosProvider),
            notificador: notificador,
          ),
        );
        return;
      }
      unawaited(ref.read(recordatoriosHabitosProvider).alAccion(carga, accion));
    },
  );
  ref.onDispose(() => unawaited(servicio.detener()));
  return servicio;
});

/// Envuelve la app: arranca el servicio y sigue los cambios de persona.
class ConAvisos extends ConsumerStatefulWidget {
  const ConAvisos({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ConAvisos> createState() => _ConAvisosState();
}

class _ConAvisosState extends ConsumerState<ConAvisos> {
  String? _persona;

  @override
  void initState() {
    super.initState();
    final servicio = ref.read(servicioAvisosProvider);
    unawaited(
      servicio
          .iniciar()
          .then((_) {
            if (!mounted) return Future<void>.value();
            _persona = ref.read(contextoAvisosProvider).personaId;
            return servicio.alEntrarPersona();
          })
          .then((_) => ref.read(recordatoriosHabitosProvider).reprogramar())
          .then((_) {
            if (mounted) return reprogramarCuidadosDeEsteEquipo(ref);
          }),
    );
    // El interruptor de Papá se pone al día con la bandera del servidor al
    // abrir (el dueño la escribe; los demás equipos la leen).
    unawaited(ref.read(sincroniaModoPapaProvider).sincronizar());
    // La tarea diaria de los recordatorios de Hábitos (cada 12 h con la app
    // abierta; al reiniciar el teléfono los reprograma la biblioteca).
    _diaria = Timer.periodic(const Duration(hours: 12), (_) {
      unawaited(ref.read(recordatoriosHabitosProvider).reprogramar());
      unawaited(reprogramarCuidadosDeEsteEquipo(ref));
    });
  }

  Timer? _diaria;

  @override
  void dispose() {
    _diaria?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Cada cambio de persona (entrar, salir, PIN en la tablet): el equipo se
    // da de baja de la anterior y se registra a nombre de la nueva.
    ref.listen(contextoAvisosProvider.select((c) => (c.personaId, c.tipo)), (
      anterior,
      actual,
    ) {
      if (anterior == actual) return;
      final servicio = ref.read(servicioAvisosProvider);
      final haySesion = ref.read(sesionActualProvider) != null;
      unawaited(() async {
        if (_persona != null) {
          await servicio.alSalirPersona(conservarToken: haySesion);
        }
        _persona = actual.$1;
        if (_persona != null) await servicio.alEntrarPersona();
        await ref.read(recordatoriosHabitosProvider).reprogramar();
        await reprogramarCuidadosDeEsteEquipo(ref);
        // Un descanso en curso era de la persona anterior: su aviso no debe
        // sonar para la siguiente.
        await ref.read(servicioAvisoDescansoProvider).cancelar();
      }());
    });
    // Entra otra persona o cambia la sesión: se vuelve a leer la bandera.
    ref.listen(sesionActualProvider.select((s) => s?.persona.id), (a, b) {
      if (a != b && b != null) {
        unawaited(ref.read(sincroniaModoPapaProvider).sincronizar());
      }
    });
    // Cambia el turno o las tomas del día (se marcó, se pospuso, se guardó un
    // turno): se vuelve a programar.
    ref.listen(versionCuidadosProvider, (_, _) {
      unawaited(reprogramarCuidadosDeEsteEquipo(ref));
    });
    // Se apaga o se enciende el módulo de Papá y Cuidados: cancela los
    // recordatorios ya programados o los vuelve a programar.
    ref.listen(modoPapaConectadoProvider, (_, _) {
      unawaited(reprogramarCuidadosDeEsteEquipo(ref));
      // También los recordatorios de pagos del libro de Papá (Finanzas).
      unawaited(ref.read(servicioAvisosProvider).reprogramarRecordatorios());
    });
    return widget.child;
  }
}
