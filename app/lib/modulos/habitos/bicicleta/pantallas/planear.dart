/// B2 · Planear la salida (6.3): hora, duración, ruta, bicicleta, regreso,
/// encaje con la revisión de las 14:30, las 48 horas de piernas, preparación,
/// mantenimiento, clima, música y seguridad.
///
/// **Propone, nunca mueve:** acortar la salida, pasar la revisión a más tarde o
/// al domingo, mover la sesión C o declarar la ruta ligera son botones que la
/// persona toca (y confirma, si cambian Ajustes), y todos se pueden deshacer. El
/// clima son cinco casillas y un enlace a la app que la persona ya usa; no hay
/// ningún servicio de clima ni de mapas (V1, sin paquetes).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:habitos_dominio/habitos_dominio.dart' as dom;

import '../../../../app/avisos/con_avisos.dart' show tipoEquipoAvisosProvider;
import '../../../../app/bicicleta/acceso_bicicleta.dart';
import '../../../../app/bicicleta/proveedores_bicicleta.dart'
    show contactoDeEmergenciaProvider, enlacesExternosProvider;
import '../../../../app/musica/proveedores_musica.dart'
    show ActividadDeMusica, musicaDisponibleProvider;
import '../../../../diseno/bici/bici.dart' as ui;
import '../../../../diseno/componentes/tarjeta_modulo.dart';
import '../../../../diseno/musica/musica.dart' show TamanoBotonMusica;
import '../../../../diseno/valores_diseno.dart';
import '../../../../nucleo/bici/ubicacion_local.dart';
import '../../musica/boton_musica_para.dart';
import '../casos_uso/servicio_bicicleta.dart';
import '../datos/modelos_bici.dart';
import '../estado/proveedores_bici.dart';
import '../../../../app/bicicleta/proveedores_pareja.dart'
    show modoParejaProvider;
import 'comun_bici.dart';
import 'pareja_bici.dart';
import 'textos_habitos_bici.dart';
import 'vistas_bici.dart';

/// El aviso de piernas de la semana (4.6).
final piernasProvider = FutureProvider<PiernasVista?>((ref) async {
  ref.watch(versionBiciProvider);
  final s = ref.watch(servicioBicicletaProvider);
  final d = await ref.watch(datosBiciProvider.future);
  final p = await ref.watch(planSalidaProvider.future);
  if (s == null || d == null || p == null) return null;
  return s.piernas(d, p);
});

/// La casilla de clima de la salida de esta semana.
final climaSemanaProvider = FutureProvider<dom.ClimaSalida?>((ref) async {
  ref.watch(versionBiciProvider);
  final s = ref.watch(servicioBicicletaProvider);
  final p = await ref.watch(planSalidaProvider.future);
  if (s == null || p == null) return null;
  return s.climaDe(p.fecha);
});

/// La ruta elegida para la salida de esta semana (solo en este equipo).
final rutaSemanaProvider = FutureProvider<RutaLocal?>((ref) async {
  ref.watch(versionBiciProvider);
  final s = ref.watch(servicioBicicletaProvider);
  final p = await ref.watch(planSalidaProvider.future);
  if (s == null || p == null) return null;
  return s.rutaDe(p.fecha);
});

/// Cuántos puntos de la lista lleva marcados la salida de esta semana.
final progresoPrepProvider =
    FutureProvider<({int marcados, int total, dom.MomentoPreparacion momento})?>(
      (ref) async {
        ref.watch(versionBiciProvider);
        final s = ref.watch(servicioBicicletaProvider);
        final d = await ref.watch(datosBiciProvider.future);
        final p = await ref.watch(planSalidaProvider.future);
        if (s == null || d == null || p == null) return null;
        final momento = s.hoy.weekday == DateTime.saturday
            ? dom.MomentoPreparacion.antesDeSalir
            : dom.MomentoPreparacion.viernes;
        final puntos = s.puntos(d, momento, superficie: p.superficie);
        final marcas = await s.marcasDe(p.fecha, momento);
        final r = dom.progresoPreparacion(puntos, marcas);
        return (marcados: r.marcados, total: r.total, momento: momento);
      },
    );

class PantallaPlanear extends ConsumerWidget {
  const PantallaPlanear({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final servicio = ref.watch(servicioBicicletaProvider);
    // El modo pareja se consulta **al abrir** (no hay aviso ni Realtime).
    ref.watch(modoParejaProvider);
    return MarcoBici(
      destino: DestinoBici.planear,
      cuerpo: servicio == null
          ? const SinPersonaBici()
          : vistaAsincronaBici<DatosBici?>(
              ref.watch(datosBiciProvider),
              alReintentar: () => ref.invalidate(datosBiciProvider),
              listo: (d) => d == null
                  ? const SinPersonaBici()
                  : vistaAsincronaBici<PlanSalida?>(
                      ref.watch(planSalidaProvider),
                      alReintentar: () => ref.invalidate(planSalidaProvider),
                      listo: (p) => p == null
                          ? const SinPersonaBici()
                          : _Cuerpo(datos: d, plan: p, servicio: servicio),
                    ),
            ),
    );
  }
}

class _Cuerpo extends ConsumerStatefulWidget {
  const _Cuerpo({
    required this.datos,
    required this.plan,
    required this.servicio,
  });

  final DatosBici datos;
  final PlanSalida plan;
  final ServicioBicicleta servicio;

  @override
  ConsumerState<_Cuerpo> createState() => _EstadoCuerpo();
}

class _EstadoCuerpo extends ConsumerState<_Cuerpo> {
  dom.EstadoAnimo? _animo;
  final _fallidos = <ui.TipoEnlace>{};

  ServicioBicicleta get _s => widget.servicio;
  PlanSalida get _p => widget.plan;

  Future<void> _seguro(Future<void> Function() hacer) async {
    try {
      await hacer();
    } on Exception {
      if (mounted) avisarBici(context, TextosHabitosBici.noSePudoGuardar);
      return;
    }
    if (mounted) recargarBici(ref);
  }

  Future<void> _cambiarHora() async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: _p.inicioMin ~/ 60,
        minute: _p.inicioMin % 60,
      ),
    );
    if (t == null) return;
    await _seguro(() => _s.cambiarHoraSalida(t.hour * 60 + t.minute, plan: _p));
  }

  Future<void> _elegirRuta() async {
    final lectura = ref.read(lecturaUbicacionProvider).value;
    final rutas = lectura?.rutas ?? const <RutaLocal>[];
    final actual = ref.read(rutaSemanaProvider).value?.id;
    final elegida = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: const Text(TextosHabitosBici.sinRuta),
              leading: Icon(
                actual == null
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
              ),
              onTap: () => Navigator.of(c).pop(''),
            ),
            for (final r in rutas)
              ListTile(
                key: ValueKey('bici-ruta-${r.id}'),
                title: Text(r.nombre),
                subtitle: r.distanciaM == null ? null : Text(kmTexto(r.distanciaM!)),
                leading: Icon(
                  actual == r.id
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                ),
                onTap: () => Navigator.of(c).pop(r.id),
              ),
            if (rutas.isEmpty)
              ListTile(
                title: const Text(TextosHabitosBici.nuevaRuta),
                leading: const Icon(Icons.add),
                onTap: () {
                  Navigator.of(c).pop();
                  context.go(DestinoBici.rutas.ruta);
                },
              ),
          ],
        ),
      ),
    );
    if (elegida == null) return;
    await _seguro(() => _s.elegirRuta(_p.fecha, elegida.isEmpty ? null : elegida));
    if (mounted && elegida.isNotEmpty) {
      avisarBici(context, TextosHabitosBici.rutaPuesta);
    }
  }

  Future<void> _elegirBici() async {
    final d = widget.datos;
    if (d.bicicletas.isEmpty) {
      context.go(DestinoBici.miBici.ruta);
      return;
    }
    final id = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final b in d.bicicletas)
              ListTile(
                key: ValueKey('bici-elegir-${b.id}'),
                title: Text(b.nombre),
                leading: Icon(
                  b.id == d.activa?.id
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                ),
                onTap: () => Navigator.of(c).pop(b.id),
              ),
          ],
        ),
      ),
    );
    if (id == null) return;
    await _seguro(() => _s.elegirActiva(d, id));
  }

  Future<void> _abrir(ui.TipoEnlace tipo, String? enlace) async {
    if (enlace == null) return;
    final ok = await ref.read(enlacesExternosProvider).abrirHttps(enlace);
    if (!mounted) return;
    setState(() => ok ? _fallidos.remove(tipo) : _fallidos.add(tipo));
    if (!ok) avisarBici(context, ui.TextosBici.noSePudoAbrir);
  }

  Future<void> _abrirMusica() async {
    final listas = widget.datos.listasDeBici;
    if (listas.isEmpty) return;
    var lista = listas.first;
    if (listas.length > 1) {
      final id = await showModalBottomSheet<String>(
        context: context,
        builder: (c) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final l in listas)
                ListTile(
                  title: Text(l.nombre),
                  onTap: () => Navigator.of(c).pop(l.id),
                ),
            ],
          ),
        ),
      );
      if (id == null) return;
      lista = listas.firstWhere((l) => l.id == id);
    }
    await _abrir(ui.TipoEnlace.musica, lista.enlace);
  }

  Future<void> _ponerEnAgenda() async {
    final ResultadoAgendaBici r;
    try {
      r = await _s.ponerEnMiAgenda(datos: widget.datos);
    } on Exception {
      if (mounted) avisarBici(context, TextosHabitosBici.agendaSinSenal);
      return;
    }
    if (!mounted) return;
    recargarBici(ref);
    avisarBici(
      context,
      r.sinSenal
          ? TextosHabitosBici.agendaSinSenal
          : (r.hayConflicto
                ? TextosHabitosBici.agendaPuestaConflicto
                : TextosHabitosBici.agendaPuesta),
    );
  }

  Future<void> _opcionesPiernas(PiernasVista pv) async {
    final aviso = pv.aviso;
    if (aviso == null) return;
    final o = await showDialog<dom.OpcionPiernas>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text(TextosHabitosBici.piernasOpciones),
        children: [
          for (final op in aviso.opciones)
            SimpleDialogOption(
              key: ValueKey('bici-piernas-${op.name}'),
              onPressed: () => Navigator.of(c).pop(op),
              child: Text(dom.MensajesBici.deOpcionPiernas(op)),
            ),
        ],
      ),
    );
    if (o == null || !mounted) return;
    switch (o) {
      case dom.OpcionPiernas.moverCAlMartes:
        await _seguro(() async {
          await _s.moverCAlMartes();
        });
      case dom.OpcionPiernas.declararRutaLigera:
        await _seguro(() => _s.declararRutaLigera(widget.datos));
      case dom.OpcionPiernas.dejarloAsi:
        await _seguro(() => _s.dejarPiernasAsi(_p.fecha));
      case dom.OpcionPiernas.moverLaRuta:
        await _cambiarHora();
    }
  }

  Future<void> _propuesta(dom.PropuestaRevision p) async {
    switch (p) {
      case dom.PropuestaRevision.acortarSalida:
        final antes = await _s.acortarSalida(_p);
        if (!mounted) return;
        recargarBici(ref);
        avisarBici(
          context,
          TextosHabitosBici.salidaAcortada,
          alDeshacer: () async {
            await _s.restaurarDuracion(_p.fecha, antes);
            if (mounted) recargarBici(ref);
          },
        );
      case dom.PropuestaRevision.revisionMasTarde:
        final nueva = ((_p.encaje.listoMin + 14) ~/ 15) * 15;
        final ok = await confirmarBici(
          context,
          titulo: TextosHabitosBici.revisionTitulo,
          texto:
              '${TextosHabitosBici.revisionCambiaraA} (${horaT(nueva)})',
        );
        if (!ok || !mounted) return;
        final antes = await _s.moverRevisionAHora(nueva);
        if (!mounted) return;
        recargarBici(ref);
        avisarBici(
          context,
          TextosHabitosBici.guardado,
          alDeshacer: () async {
            await _s.restaurarRevision(horaMin: antes);
            if (mounted) recargarBici(ref);
          },
        );
      case dom.PropuestaRevision.revisionElDomingo:
        final ok = await confirmarBici(
          context,
          titulo: TextosHabitosBici.revisionTitulo,
          texto: TextosHabitosBici.revisionDomingoCambiara,
        );
        if (!ok || !mounted) return;
        final antes = await _s.moverRevisionAlDomingo();
        if (!mounted) return;
        recargarBici(ref);
        avisarBici(
          context,
          TextosHabitosBici.guardado,
          alDeshacer: () async {
            await _s.restaurarRevision(dia: antes);
            if (mounted) recargarBici(ref);
          },
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final gap = SizedBox(height: v.espacio * 1.5);
    final p = _p;
    final d = widget.datos;
    final equipo = ref.watch(tipoEquipoAvisosProvider);
    final admiteUbicacion = equipoAdmiteUbicacion(equipo);
    final lectura = ref.watch(lecturaUbicacionProvider).value;
    final contacto = lectura?.contacto;
    final ruta = ref.watch(rutaSemanaProvider).value;
    final climaElegido = ref.watch(climaSemanaProvider).value;
    final piernas = ref.watch(piernasProvider).value;
    final prep = ref.watch(progresoPrepProvider).value;
    final conRevision = p.revisionEnSabado;
    final toca = [
      for (final e in _s.mantenimientoDe(d))
        if (e.estado == dom.EstadoTarea.toca) nombreTarea(e.tarea),
    ];
    final sinRegistro = [
      for (final e in _s.mantenimientoDe(d))
        if (e.estado == dom.EstadoTarea.sinRegistro) nombreTarea(e.tarea),
    ];
    // Con Música disponible, la lista de la bici la da el botón compartido
    // («Música», actividad `bicicleta`, la sugerida del puerto neutral: ve
    // también las listas que sirven a varias actividades). Sin ella (la tablet
    // pública no tiene Música) queda el «Abrir mi lista» de antes.
    final conMusica = ref.watch(musicaDisponibleProvider);
    final enlaces = <ui.EnlaceVista>[
      if (!conMusica && d.listasDeBici.isNotEmpty)
        ui.EnlaceVista(
          tipo: ui.TipoEnlace.musica,
          texto: ui.TextosBici.abrirMiLista,
          noSePudoAbrir: _fallidos.contains(ui.TipoEnlace.musica),
          alAbrir: _abrirMusica,
        ),
      if (lectura?.enlaces.mapa != null)
        ui.EnlaceVista(
          tipo: ui.TipoEnlace.mapa,
          texto: ui.TextosBici.abrirMiRuta,
          noSePudoAbrir: _fallidos.contains(ui.TipoEnlace.mapa),
          alAbrir: () => _abrir(ui.TipoEnlace.mapa, lectura!.enlaces.mapa),
        ),
    ];
    final hayClima = lectura?.enlaces.clima != null;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ui.TarjetaPlanSalida(
          diaHoraTexto: '${fechaCorta(p.fecha)} · ${horaT(p.inicioMin)}',
          duracionTexto: duracionAprox(p.duracionMin),
          regresoTexto: horaT(p.regresoMin),
          revisionTexto: conRevision ? horaT(p.revisionMin) : null,
          encaje: conRevision ? encajeVista(p.encaje) : null,
          encajeTexto: conRevision ? encajeTexto(p.encaje) : null,
          rutaTexto: admiteUbicacion ? ruta?.nombre : null,
          bicicletaTexto: p.bicicleta?.nombre,
          odometroTexto: p.odometroM == null ? null : kmTexto(p.odometroM!),
          alElegirRuta: admiteUbicacion ? _elegirRuta : null,
          alCambiarHora: _cambiarHora,
          alElegirBicicleta: _elegirBici,
        ),
        // Modo pareja (D31): solo con el modo activo; la salida de mi pareja
        // (solo lectura) y la mía.
        FilasParejaBici(servicio: _s),
        if (p.agendaSinLeer) ...[
          gap,
          const Text(TextosHabitosBici.agendaSinLeer),
        ],
        if (conRevision && !p.encaje.cabe) ...[
          gap,
          ui.AvisoBici(
            texto: dom.MensajesBici.revisionNoCabe,
            acciones: [
              for (final prop in p.encaje.propuestas)
                ui.AccionAvisoBici(
                  texto: dom.MensajesBici.dePropuestaRevision(prop),
                  alTocar: () => _propuesta(prop),
                ),
            ],
          ),
        ],
        if (piernas != null && piernas.mostrar) ...[
          gap,
          ui.AvisoBici(
            key: const ValueKey('bici-aviso-piernas'),
            texto:
                '${dom.MensajesBici.piernasIntervalo(
                  piernas.aviso!.sesionC.tipo,
                  piernas.aviso!.intervaloMin,
                )} ${dom.MensajesBici.piernasAviso}',
            acciones: [
              ui.AccionAvisoBici(
                texto: ui.TextosBici.verOpciones,
                alTocar: () => _opcionesPiernas(piernas),
              ),
              ui.AccionAvisoBici(
                texto: ui.TextosBici.dejarloAsi,
                alTocar: () => _seguro(() => _s.dejarPiernasAsi(p.fecha)),
              ),
            ],
          ),
        ],
        gap,
        TarjetaModulo(
          titulo: TextosHabitosBici.comoAmaneciste,
          icono: Icons.bedtime_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<dom.EstadoAnimo>(
                emptySelectionAllowed: true,
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: dom.EstadoAnimo.descansado,
                    label: Text(TextosHabitosBici.descansado),
                  ),
                  ButtonSegment(
                    value: dom.EstadoAnimo.normal,
                    label: Text(TextosHabitosBici.normal),
                  ),
                  ButtonSegment(
                    value: dom.EstadoAnimo.cansado,
                    label: Text(TextosHabitosBici.cansado),
                  ),
                ],
                selected: {?_animo},
                onSelectionChanged: (s) =>
                    setState(() => _animo = s.isEmpty ? null : s.first),
              ),
              if (_animo != null &&
                  dom.propuestaPorAnimo(_animo!) != null) ...[
                const SizedBox(height: 8),
                Text(
                  dom.propuestaPorAnimo(_animo!)!.texto,
                  key: const ValueKey('bici-cansado'),
                ),
              ],
            ],
          ),
        ),
        gap,
        TarjetaModulo(
          titulo: TextosHabitosBici.preparacion,
          icono: Icons.checklist,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                prep == null
                    ? TextosHabitosBici.preparacion
                    : 'Preparación (${prep.marcados} de ${prep.total})',
                key: const ValueKey('bici-prep-progreso'),
                style: v.lectura(
                  tamano: 16,
                  peso: FontWeight.w700,
                  color: v.textoFuerte,
                ),
              ),
              OutlinedButton(
                key: const ValueKey('bici-abrir-prep'),
                onPressed: () => context.go(DestinoBici.preparacion.ruta),
                child: const Text(ui.TextosBici.abrir),
              ),
            ],
          ),
        ),
        gap,
        TarjetaModulo(
          titulo: 'Mantenimiento',
          icono: Icons.build_outlined,
          accion: const ui.MarcaBici(
            texto: ui.TextosBici.borrador,
            icono: Icons.rule_folder_outlined,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                [
                  if (toca.isNotEmpty) 'Toca: ${toca.join(', ')}.',
                  if (sinRegistro.isNotEmpty)
                    'Sin registro: ${sinRegistro.join(', ')}.',
                  if (toca.isEmpty && sinRegistro.isEmpty) 'Todo al día.',
                ].join(' '),
                key: const ValueKey('bici-mant-resumen'),
              ),
              TextButton(
                onPressed: () => context.go(DestinoBici.miBici.ruta),
                child: const Text(ui.TextosBici.abrir),
              ),
            ],
          ),
        ),
        gap,
        ui.CasillasClima(
          seleccionado: climaVista(climaElegido),
          respuestaTexto: respuestaClimaTexto(climaElegido),
          hayEnlace: hayClima,
          alVerClima: hayClima
              ? () => _abrir(ui.TipoEnlace.clima, lectura!.enlaces.clima)
              : null,
          alElegir: (c) =>
              _seguro(() => _s.guardarClima(p.fecha, climaDominio(c))),
        ),
        if (conMusica) ...[
          gap,
          const BotonMusicaPara(
            actividad: ActividadDeMusica.bicicleta,
            tamano: TamanoBotonMusica.grande,
          ),
        ],
        if (enlaces.isNotEmpty) ...[
          gap,
          ui.ListaEnlaces(enlaces: enlaces),
        ],
        gap,
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (admiteUbicacion) ...[
              OutlinedButton.icon(
                key: const ValueKey('bici-avisar-regreso'),
                onPressed: () async {
                  if (contacto == null) {
                    context.go(DestinoBici.seguridad.ruta);
                    return;
                  }
                  final ok = await ref
                      .read(contactoDeEmergenciaProvider)
                      .avisarMiHoraDeRegreso(
                        contacto,
                        salidaMin: p.inicioMin,
                        regresoMin: p.regresoMin,
                      );
                  if (!ok && context.mounted) {
                    avisarBici(context, ui.TextosBici.noSePudoAbrir);
                  }
                },
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(ui.zonaTactilBici, 56),
                ),
                icon: const Icon(Icons.sms_outlined, size: 20),
                label: const Text(ui.TextosBici.avisarMiHoraDeRegreso),
              ),
              OutlinedButton.icon(
                key: const ValueKey('bici-llamar-contacto'),
                onPressed: () async {
                  if (contacto == null) {
                    context.go(DestinoBici.seguridad.ruta);
                    return;
                  }
                  final ok = await ref
                      .read(contactoDeEmergenciaProvider)
                      .llamar(contacto);
                  if (!ok && context.mounted) {
                    avisarBici(context, ui.TextosBici.noSePudoAbrir);
                  }
                },
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(ui.zonaTactilBici, 56),
                ),
                icon: const Icon(Icons.call, size: 20),
                label: const Text(ui.TextosBici.llamarAMiContacto),
              ),
            ],
          ],
        ),
        if (!admiteUbicacion) ...[
          const SizedBox(height: 8),
          const Text(ui.TextosBici.rutasSoloEnTelefono),
        ],
        gap,
        TarjetaModulo(
          titulo: 'Agenda',
          icono: Icons.event_available,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (p.enLaAgenda) const Text(TextosHabitosBici.yaEnAgenda),
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: FilledButton.icon(
                  key: const ValueKey('bici-poner-agenda'),
                  onPressed: _ponerEnAgenda,
                  icon: const Icon(Icons.event_available),
                  label: const Text(TextosHabitosBici.ponerEnAgenda),
                ),
              ),
            ],
          ),
        ),
        gap,
        Text(
          ui.TextosBici.guiaNoSustituyeCorta,
          style: v.lectura(tamano: 13.5, color: v.textoTenue),
        ),
        gap,
        const ui.TarjetaContenidoEnRevisionBici(compacta: true),
      ],
    );
  }
}
