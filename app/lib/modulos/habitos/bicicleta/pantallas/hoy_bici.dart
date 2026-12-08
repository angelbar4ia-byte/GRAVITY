/// B1 · «Bicicleta»: la entrada de la bicicleta y la tarjeta que Hoy de Hábitos
/// reutiliza (6.1 y 6.2).
///
/// - **Salí** es un toque (F-B1, CA-B-34); *Empezar* y *Terminar* guardan
///   instantes y se hacen parado.
/// - Sin culpa: un sábado sin salir no deja ningún aviso rojo ni mensaje de
///   ruptura.
/// - La guía («Esta guía no sustituye tu prudencia…») se muestra la primera vez
///   y se guarda la fecha del *Entendido*.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:habitos_dominio/habitos_dominio.dart' as dom;

import '../../../../app/avisos/con_avisos.dart' show tipoEquipoAvisosProvider;
import '../../../../app/bicicleta/acceso_bicicleta.dart';
import '../../../../diseno/bici/bici.dart' as ui;
import '../../../../diseno/componentes/tarjeta_modulo.dart';
import '../../../../diseno/valores_diseno.dart';
import '../../../../nucleo/avisos/repositorio_avisos.dart'
    show TipoEquipoAvisos;
import '../casos_uso/servicio_bicicleta.dart';
import '../datos/modelos_bici.dart';
import '../estado/proveedores_bici.dart';
import '../../../../app/bicicleta/proveedores_pareja.dart'
    show modoParejaProvider;
import 'comun_bici.dart';
import 'pareja_bici.dart';
import 'textos_habitos_bici.dart';
import 'vistas_bici.dart';

// --------------------------------------------------------------------- tarjeta

/// La tarjeta «Bicicleta» conectada a los datos. En Hoy de Hábitos solo ocupa
/// lugar el viernes y el sábado (y el día de una salida ya guardada) y si la
/// persona ya vio la guía; en B1 siempre dice algo.
class TarjetaBiciHoyConectada extends ConsumerWidget {
  const TarjetaBiciHoyConectada({super.key, this.enHoy = false});

  final bool enHoy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ServicioBicicleta? servicio;
    try {
      servicio = ref.watch(servicioBicicletaProvider);
    } catch (_) {
      // Sin base local (una pantalla suelta, la demostración antes de abrirla):
      // la bicicleta no ocupa lugar y nunca rompe Hoy.
      return const SizedBox.shrink();
    }
    final hoy = ref.watch(hoyBiciProvider);
    return hoy.when(
      loading: () => enHoy
          ? const SizedBox.shrink()
          : const ui.TarjetaBiciHoy(
              momento: ui.MomentoSalida.diaDeSalida,
              salidaTexto: '',
              estado: ui.EstadoVistaBici.cargando,
            ),
      error: (_, _) => enHoy
          ? const SizedBox.shrink()
          : ui.TarjetaBiciHoy(
              momento: ui.MomentoSalida.diaDeSalida,
              salidaTexto: '',
              estado: ui.EstadoVistaBici.error,
              alReintentar: () => ref.invalidate(hoyBiciProvider),
            ),
      data: (h) {
        if (h == null || servicio == null) return const SizedBox.shrink();
        if (enHoy && (!h.avisoVisto || h.momento == MomentoHoyBici.ninguno)) {
          return const SizedBox.shrink();
        }
        if (h.momento == MomentoHoyBici.ninguno) {
          return _ProximaSalida(plan: h.plan);
        }
        return _TarjetaConDatos(h: h, servicio: servicio, enHoy: enHoy);
      },
    );
  }
}

class _TarjetaConDatos extends ConsumerWidget {
  const _TarjetaConDatos({
    required this.h,
    required this.servicio,
    required this.enHoy,
  });

  final HoyBici h;
  final ServicioBicicleta servicio;
  final bool enHoy;

  Future<void> _guardar(
    BuildContext context,
    WidgetRef ref,
    Future<ResultadoSalidaBici> Function() hacer,
    String texto,
  ) async {
    final ResultadoSalidaBici r;
    try {
      r = await hacer();
    } on Exception {
      // Nunca una excepción cruda: lo registrado sigue en este equipo.
      if (!context.mounted) return;
      avisarBici(context, TextosHabitosBici.noSePudoGuardar);
      return;
    }
    recargarBici(ref);
    if (!context.mounted) return;
    avisarBici(
      context,
      r.enviarDespues ? '$texto. ${TextosHabitosBici.sinNubeSeEnviara}' : texto,
      alDeshacer: () async {
        await servicio.deshacerSalida();
        recargarBici(ref);
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = h.plan;
    final vispera = h.momento == MomentoHoyBici.vispera;
    final enSabado =
        h.momento == MomentoHoyBici.diaDeSalida ||
        h.momento == MomentoHoyBici.enCurso;
    final conRevision = enSabado && plan.revisionEnSabado;
    final notas = <String>[
      ?_nota(),
      for (final t in vispera ? h.mantenimientoToca : const <dom.TareaMantenimiento>[])
        dom.MensajesBici.mantenimientoToca(nombreTarea(t)),
      if (plan.agendaSinLeer) TextosHabitosBici.agendaSinLeer,
    ];
    return ui.TarjetaBiciHoy(
      momento: momentoVista(h.momento),
      salidaTexto: vispera
          ? 'Mañana · ${horaT(plan.inicioMin)}'
          : horaT(plan.inicioMin),
      detalleTexto: vispera
          ? duracionAprox(plan.duracionMin)
          : '${fechaCorta(plan.fecha)} · ${duracionAprox(plan.duracionMin)}',
      regresoTexto: enSabado ? horaT(plan.regresoMin) : null,
      revisionTexto: conRevision ? horaT(plan.revisionMin) : null,
      encaje: conRevision ? encajeVista(plan.encaje) : null,
      encajeTexto: conRevision ? encajeTexto(plan.encaje) : null,
      preparacionTexto: (vispera || h.momento == MomentoHoyBici.diaDeSalida) &&
              h.totalPrep > 0
          ? '${h.preparados} de ${h.totalPrep}'
          : null,
      notaTexto: notas.isEmpty ? null : notas.join(' '),
      modoFoco: h.enFoco,
      alPreparar: () => context.go(DestinoBici.preparacion.ruta),
      alSali: () => _guardar(
        context,
        ref,
        servicio.marcarSali,
        TextosHabitosBici.guardado,
      ),
      alEmpezar: () async {
        await servicio.empezarCronometro();
        recargarBici(ref);
      },
      alTerminar: () async {
        await servicio.terminarCronometro();
        recargarBici(ref);
        if (context.mounted) context.go(DestinoBici.salida.ruta);
      },
      alRegistrar: () => context.go(DestinoBici.salida.ruta),
      alPosponerRevision: h.ofrecerPasarRevision
          ? () async {
              await servicio.pasarRevisionAMasTarde(plan);
              recargarBici(ref);
              if (!context.mounted) return;
              avisarBici(
                context,
                TextosHabitosBici.revisionPasada,
                alDeshacer: () async {
                  await servicio.deshacerPasarRevision();
                  recargarBici(ref);
                },
              );
            }
          : null,
      alDeshacer: () async {
        await servicio.deshacerSalida();
        recargarBici(ref);
      },
      alAbrir: () => context.go(
        enHoy ? DestinoBici.hoy.ruta : DestinoBici.planear.ruta,
      ),
    );
  }

  /// El mensaje del catálogo según el momento (sin culpa).
  String? _nota() => switch (h.momento) {
    MomentoHoyBici.hecha => dom.MensajesBici.salidaRegistrada,
    MomentoHoyBici.omitida => dom.MensajesBici.noSalio,
    _ => h.tarjeta.mensaje == dom.MensajesBici.preparaTuSalida
        ? null
        : h.tarjeta.mensaje,
  };
}

/// Los demás días: la próxima salida en una línea y el camino a Planear.
class _ProximaSalida extends StatelessWidget {
  const _ProximaSalida({required this.plan});

  final PlanSalida plan;

  @override
  Widget build(BuildContext context) => ui.TarjetaPlanSalida(
    diaHoraTexto: '${fechaCorta(plan.fecha)} · ${horaT(plan.inicioMin)}',
    duracionTexto: duracionAprox(plan.duracionMin),
    regresoTexto: horaT(plan.regresoMin),
    revisionTexto: plan.revisionEnSabado ? horaT(plan.revisionMin) : null,
    encaje: plan.revisionEnSabado ? encajeVista(plan.encaje) : null,
    encajeTexto: plan.revisionEnSabado ? encajeTexto(plan.encaje) : null,
  );
}

// ------------------------------------------------------------------ pantalla

class PantallaBicicletaHoy extends ConsumerWidget {
  const PantallaBicicletaHoy({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final servicio = ref.watch(servicioBicicletaProvider);
    // La primera vez baja del servidor lo de la persona (sin señal, no pasa
    // nada).
    ref.watch(bajadaBiciProvider);
    // El modo pareja se consulta **al abrir** la bici (no hay aviso ni
    // Realtime): las ofertas y la salida de mi pareja se ven aquí.
    ref.watch(modoParejaProvider);
    return MarcoBici(
      destino: DestinoBici.hoy,
      cuerpo: servicio == null
          ? const SinPersonaBici()
          : vistaAsincronaBici<DatosBici?>(
              ref.watch(datosBiciProvider),
              alReintentar: () => ref.invalidate(datosBiciProvider),
              listo: (d) => d == null
                  ? const SinPersonaBici()
                  : _Cuerpo(datos: d, servicio: servicio),
            ),
    );
  }
}

class _Cuerpo extends ConsumerWidget {
  const _Cuerpo({required this.datos, required this.servicio});

  final DatosBici datos;
  final ServicioBicicleta servicio;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ValoresDiseno.de(context);
    final gap = SizedBox(height: v.espacio * 1.5);
    final equipo = ref.watch(tipoEquipoAvisosProvider);
    final publica = equipo == TipoEquipoAvisos.tabletPublica;
    final reglas =
        ref.watch(planSalidaProvider).value?.reglas ??
        const dom.ReglasBicicleta();
    final avance = dom.avanceMensual(
      salidas: datos.salidas,
      mes: ref.watch(lunesDeEstaSemanaBiciProvider),
      reglas: reglas,
    );
    var clima = 0, seguridad = 0;
    for (final s in datos.salidas) {
      if (s.estado != dom.EstadoSalida.omitida) continue;
      if (s.fecha.year != avance.anio || s.fecha.month != avance.mes) continue;
      if (s.motivo == dom.MotivoOmision.clima) clima++;
      if (s.motivo == dom.MotivoOmision.seguridad) seguridad++;
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (!publica && !datos.avisoVisto) ...[
          _Guia(servicio: servicio),
          gap,
        ] else if (!publica && datos.bicicletas.isEmpty) ...[
          _PrimeraBici(servicio: servicio),
          gap,
        ],
        const TarjetaBiciHoyConectada(),
        // Modo pareja (D31): solo con el modo activo. Hoy de Hábitos no cambia.
        FilasParejaBici(servicio: servicio),
        gap,
        ui.MetaMensualBici(
          mesTexto: mesTexto(ref.watch(lunesDeEstaSemanaBiciProvider)),
          hechas: avance.salidas,
          meta: avance.meta,
          omitidasPorClima: clima,
          omitidasPorSeguridad: seguridad,
        ),
        if (!publica) ...[
          gap,
          _Navegacion(equipo: equipo),
        ],
      ],
    );
  }
}

class _Guia extends ConsumerWidget {
  const _Guia({required this.servicio});

  final ServicioBicicleta servicio;

  @override
  Widget build(BuildContext context, WidgetRef ref) => TarjetaModulo(
    titulo: TextosHabitosBici.sobreEstaGuia,
    icono: Icons.info_outline,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(TextosHabitosBici.bienvenida),
        const SizedBox(height: 8),
        const Text(dom.MensajesBici.lineaFija),
        const SizedBox(height: 8),
        const ui.TarjetaContenidoEnRevisionBici(compacta: true),
        const SizedBox(height: 12),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton(
            key: const ValueKey('bici-entendido'),
            onPressed: () async {
              try {
                await servicio.aceptarAviso();
              } on Exception {
                if (context.mounted) {
                  avisarBici(context, TextosHabitosBici.noSePudoGuardar);
                }
                return;
              }
              recargarBici(ref);
            },
            child: const Text(ui.TextosBici.entendido),
          ),
        ),
      ],
    ),
  );
}

/// F-B5: nombre y kilómetros que lleva hoy (lo escribe la persona).
class _PrimeraBici extends ConsumerStatefulWidget {
  const _PrimeraBici({required this.servicio});

  final ServicioBicicleta servicio;

  @override
  ConsumerState<_PrimeraBici> createState() => _EstadoPrimeraBici();
}

class _EstadoPrimeraBici extends ConsumerState<_PrimeraBici> {
  final _nombre = TextEditingController();
  final _km = TextEditingController();
  dom.TipoBicicleta? _tipo;

  @override
  void dispose() {
    _nombre.dispose();
    _km.dispose();
    super.dispose();
  }

  Future<void> _agregar() async {
    int? metros;
    try {
      metros = metrosDeKm(_km.text);
    } on FormatException {
      avisarBici(context, TextosHabitosBici.distanciaInvalida);
      return;
    }
    try {
      await widget.servicio.crearBicicleta(
        nombre: _nombre.text,
        tipo: _tipo,
        odometroInicialM: metros ?? 0,
      );
    } on Exception {
      if (mounted) avisarBici(context, TextosHabitosBici.noSePudoGuardar);
      return;
    }
    if (mounted) recargarBici(ref);
  }

  @override
  Widget build(BuildContext context) => TarjetaModulo(
    titulo: TextosHabitosBici.primeraBici,
    icono: Icons.directions_bike,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(TextosHabitosBici.primeraBiciAyuda),
        const SizedBox(height: 8),
        TextField(
          key: const ValueKey('bici-nombre'),
          controller: _nombre,
          maxLength: 40,
          decoration: const InputDecoration(
            labelText: TextosHabitosBici.nombreBici,
          ),
        ),
        TextField(
          key: const ValueKey('bici-odometro'),
          controller: _km,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: TextosHabitosBici.odometroActual,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final t in dom.TipoBicicleta.values)
              ChoiceChip(
                label: Text(_nombreTipo(t)),
                selected: _tipo == t,
                onSelected: (s) => setState(() => _tipo = s ? t : null),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton(
            key: const ValueKey('bici-agregar'),
            onPressed: _agregar,
            child: const Text(TextosHabitosBici.agregarBici),
          ),
        ),
      ],
    ),
  );
}

String _nombreTipo(dom.TipoBicicleta t) => switch (t) {
  dom.TipoBicicleta.montana => 'Montaña',
  dom.TipoBicicleta.ruta => 'Ruta',
  dom.TipoBicicleta.gravel => 'Gravel',
  dom.TipoBicicleta.urbana => 'Urbana',
  dom.TipoBicicleta.otra => 'Otra',
};

/// Nombre de un tipo de bicicleta (también para Mi bici).
String nombreTipoBici(dom.TipoBicicleta t) => _nombreTipo(t);

class _Navegacion extends StatelessWidget {
  const _Navegacion({required this.equipo});

  final TipoEquipoAvisos equipo;

  @override
  Widget build(BuildContext context) {
    Widget fila(DestinoBici d, IconData icono, String texto) {
      if (!biciDisponibleEn(d, equipo)) return const SizedBox.shrink();
      return ListTile(
        key: ValueKey('bici-ir-${d.name}'),
        leading: Icon(icono),
        title: Text(texto),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.go(d.ruta),
      );
    }

    return TarjetaModulo(
      titulo: 'Bicicleta',
      icono: Icons.directions_bike,
      child: Column(
        children: [
          fila(DestinoBici.planear, Icons.event_available,
              TextosHabitosBici.planearSalida),
          fila(DestinoBici.preparacion, Icons.checklist,
              TextosHabitosBici.preparacion),
          fila(DestinoBici.salida, Icons.timer_outlined,
              TextosHabitosBici.registrarSalida),
          fila(DestinoBici.historial, Icons.bar_chart,
              TextosHabitosBici.historial),
          fila(DestinoBici.rutas, Icons.alt_route, TextosHabitosBici.rutas),
          fila(DestinoBici.miBici, Icons.build_outlined,
              TextosHabitosBici.miBici),
          fila(DestinoBici.seguridad, Icons.health_and_safety_outlined,
              TextosHabitosBici.seguridad),
          fila(DestinoBici.ajustes, Icons.tune, TextosHabitosBici.ajustes),
        ],
      ),
    );
  }
}
