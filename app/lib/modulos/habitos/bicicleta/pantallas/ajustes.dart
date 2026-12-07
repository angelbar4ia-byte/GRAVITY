/// B9 · Ajustes › Bicicleta (6.1, 4, 7; RB8): los valores de las reglas son
/// **datos editables**, no constantes de las pantallas. Duración prevista, margen
/// antes de la revisión, aviso de salida muy larga, meta del mes, hora y aviso de
/// la salida, carga de piernas, número de emergencias, listas de música, enlaces
/// de clima y mapa (solo en este equipo), «Sobre esta guía» y «Mis datos».
///
/// **Pareja** (decisión del dueño, 25/nov/2026): si sale con su pareja, la salida
/// planeada (día, hora y duración prevista) solo se comparte en modo pareja o
/// equipo; si sale solo, se queda para él; nunca la ruta ni la ubicación. Hábitos
/// **no tiene todavía** un mecanismo de compartir con la pareja (regla 109 de la
/// Fase 3: «no se comparte nada»), así que el interruptor está **apagado y sin
/// efecto**, con la nota «Pendiente de servidor», y dice exactamente lo que se
/// compartiría.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:habitos_dominio/habitos_dominio.dart' as dom;

import '../../../../app/avisos/con_avisos.dart' show tipoEquipoAvisosProvider;
import '../../../../app/bicicleta/acceso_bicicleta.dart';
import '../../../../app/bicicleta/proveedores_bicicleta.dart'
    show ubicacionLocalProvider;
import '../../../../diseno/bici/bici.dart' as ui;
import '../../../../diseno/componentes/tarjeta_modulo.dart';
import '../../../../diseno/valores_diseno.dart';
import '../../../../nucleo/bici/ubicacion_local.dart';
import '../../../../nucleo/contratos/rutas.dart';
import '../casos_uso/servicio_bicicleta.dart';
import '../datos/modelos_bici.dart';
import '../estado/proveedores_bici.dart';
import 'comun_bici.dart';
import 'textos_habitos_bici.dart';
import 'vistas_bici.dart';

class PantallaAjustesBici extends ConsumerWidget {
  const PantallaAjustesBici({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final servicio = ref.watch(servicioBicicletaProvider);
    return MarcoBici(
      destino: DestinoBici.ajustes,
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
  late final TextEditingController _emergencias = TextEditingController(
    text: widget.plan.reglas.numeroEmergencias,
  );
  final _nombreLista = TextEditingController();
  final _enlaceLista = TextEditingController();
  final _clima = TextEditingController();
  final _mapa = TextEditingController();
  bool _enlacesCargados = false;
  String? _errorLista;
  String? _errorEnlaces;
  String? _errorEmergencias;

  ServicioBicicleta get _s => widget.servicio;
  dom.ReglasBicicleta get _r => widget.plan.reglas;

  @override
  void dispose() {
    for (final c in [_emergencias, _nombreLista, _enlaceLista, _clima, _mapa]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _seguro(Future<void> Function() hacer) async {
    try {
      await hacer();
    } on Exception {
      if (mounted) avisarBici(context, TextosHabitosBici.noSePudoGuardar);
      return;
    }
    if (mounted) recargarBici(ref);
  }

  Future<void> _guardarEnlaces(UbicacionLocal u) async {
    final clima = _clima.text.trim();
    final mapa = _mapa.text.trim();
    try {
      await u.guardarEnlaces(
        EnlacesLocales(
          clima: clima.isEmpty ? null : clima,
          mapa: mapa.isEmpty ? null : mapa,
        ),
      );
    } on UbicacionInvalida {
      setState(() => _errorEnlaces = TextosHabitosBici.enlaceInvalido);
      return;
    } on Exception {
      setState(() => _errorEnlaces = TextosHabitosBici.noSePudoGuardar);
      return;
    }
    if (!mounted) return;
    setState(() => _errorEnlaces = null);
    ref.read(versionBiciProvider.notifier).state++;
    avisarBici(context, TextosHabitosBici.enlacesGuardados);
  }

  Future<void> _agregarLista() async {
    try {
      await _s.guardarLista(
        nombre: _nombreLista.text,
        enlace: _enlaceLista.text,
        orden: widget.datos.listas.length + 1,
      );
    } on ArgumentError catch (e) {
      setState(
        () => _errorLista = e.message == dom.errorServicioDeMusicaNoPermitido
            ? TextosHabitosBici.listaSoloMusica
            : TextosHabitosBici.enlaceInvalido,
      );
      return;
    } on Exception {
      setState(() => _errorLista = TextosHabitosBici.noSePudoGuardar);
      return;
    }
    if (!mounted) return;
    _nombreLista.clear();
    _enlaceLista.clear();
    setState(() => _errorLista = null);
    recargarBici(ref);
  }

  Future<void> _horaSalida() async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: _r.salidaInicioMin ~/ 60,
        minute: _r.salidaInicioMin % 60,
      ),
    );
    if (t == null) return;
    await _seguro(
      () => _s.cambiarHoraSalida(t.hour * 60 + t.minute, plan: widget.plan),
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    final gap = SizedBox(height: e * 1.5);
    final d = widget.datos;
    final r = _r;
    final equipo = ref.watch(tipoEquipoAvisosProvider);
    final admiteUbicacion = equipoAdmiteUbicacion(equipo);
    final lectura = ref.watch(lecturaUbicacionProvider).value;
    if (!_enlacesCargados && lectura != null) {
      _enlacesCargados = true;
      _clima.text = lectura.enlaces.clima ?? '';
      _mapa.text = lectura.enlaces.mapa ?? '';
    }
    final u = ref.watch(ubicacionLocalProvider);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TarjetaModulo(
          titulo: TextosHabitosBici.valoresSalida,
          icono: Icons.tune,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ui.SelectorPasosBici(
                etiqueta: TextosHabitosBici.duracionPrevista,
                valorTexto: dom.duracionTexto(r.duracionPrevistaMin),
                descripcionAccesible:
                    'Duración prevista: ${dom.duracionTexto(r.duracionPrevistaMin)}',
                etiquetaMenos: 'Quitar 15 minutos',
                etiquetaMas: 'Agregar 15 minutos',
                alMenos: r.duracionPrevistaMin - 15 >= 30
                    ? () => _seguro(
                        () => _s.guardarReglas(
                          d,
                          duracionPrevistaMin: r.duracionPrevistaMin - 15,
                        ),
                      )
                    : null,
                alMas: r.duracionPrevistaMin + 15 <= 720
                    ? () => _seguro(
                        () => _s.guardarReglas(
                          d,
                          duracionPrevistaMin: r.duracionPrevistaMin + 15,
                        ),
                      )
                    : null,
              ),
              SizedBox(height: e * 2),
              ui.SelectorPasosBici(
                etiqueta: TextosHabitosBici.margenRevision,
                valorTexto: '${r.margenRevisionMin} min',
                descripcionAccesible:
                    'Margen antes de la revisión: ${r.margenRevisionMin} minutos',
                etiquetaMenos: 'Quitar 15 minutos de margen',
                etiquetaMas: 'Agregar 15 minutos de margen',
                alMenos: r.margenRevisionMin - 15 >= 0
                    ? () => _seguro(
                        () => _s.guardarReglas(
                          d,
                          margenRevisionMin: r.margenRevisionMin - 15,
                        ),
                      )
                    : null,
                alMas: r.margenRevisionMin + 15 <= 240
                    ? () => _seguro(
                        () => _s.guardarReglas(
                          d,
                          margenRevisionMin: r.margenRevisionMin + 15,
                        ),
                      )
                    : null,
              ),
              SizedBox(height: e * 2),
              ui.SelectorPasosBici(
                etiqueta: TextosHabitosBici.avisoLarga,
                valorTexto: '${r.topeAumentoPct} %',
                descripcionAccesible:
                    'Aviso de salida más larga que tus últimas: '
                    '${r.topeAumentoPct} por ciento',
                etiquetaMenos: 'Bajar 5 por ciento',
                etiquetaMas: 'Subir 5 por ciento',
                alMenos: r.topeAumentoPct - 5 >= 5
                    ? () => _seguro(
                        () => _s.guardarReglas(
                          d,
                          topeAumentoPct: r.topeAumentoPct - 5,
                        ),
                      )
                    : null,
                alMas: r.topeAumentoPct + 5 <= 50
                    ? () => _seguro(
                        () => _s.guardarReglas(
                          d,
                          topeAumentoPct: r.topeAumentoPct + 5,
                        ),
                      )
                    : null,
              ),
              SizedBox(height: e * 2),
              ui.SelectorPasosBici(
                etiqueta: TextosHabitosBici.metaMensual,
                valorTexto: '${r.metaMensual} salidas',
                descripcionAccesible: 'Meta del mes: ${r.metaMensual} salidas',
                etiquetaMenos: 'Una salida menos',
                etiquetaMas: 'Una salida más',
                alMenos: r.metaMensual > 1
                    ? () => _seguro(() => _s.guardarMeta(r.metaMensual - 1))
                    : null,
                alMas: r.metaMensual < 31
                    ? () => _seguro(() => _s.guardarMeta(r.metaMensual + 1))
                    : null,
              ),
              SizedBox(height: e * 2),
              Text(TextosHabitosBici.horaSalida, style: v.etiquetaPanel()),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: OutlinedButton.icon(
                  key: const ValueKey('bici-hora-salida'),
                  onPressed: _horaSalida,
                  icon: const Icon(Icons.schedule),
                  label: Text('Sábado · ${horaT(r.salidaInicioMin)}'),
                ),
              ),
              if (widget.plan.enLaAgenda) ...[
                SizedBox(height: e * 2),
                ui.SelectorPasosBici(
                  etiqueta: TextosHabitosBici.avisoSalida,
                  valorTexto: '${r.salidaRecordarMin} min',
                  descripcionAccesible:
                      'Aviso ${r.salidaRecordarMin} minutos antes de salir',
                  etiquetaMenos: 'Quitar 15 minutos de aviso',
                  etiquetaMas: 'Agregar 15 minutos de aviso',
                  alMenos: r.salidaRecordarMin - 15 >= 0
                      ? () => _seguro(
                          () => _s.cambiarAvisoSalida(r.salidaRecordarMin - 15),
                        )
                      : null,
                  alMas: r.salidaRecordarMin + 15 <= 240
                      ? () => _seguro(
                          () => _s.cambiarAvisoSalida(r.salidaRecordarMin + 15),
                        )
                      : null,
                ),
              ],
              SizedBox(height: e * 2),
              Text(TextosHabitosBici.cargaPiernas, style: v.etiquetaPanel()),
              SizedBox(height: e),
              Wrap(
                spacing: e,
                runSpacing: e,
                children: [
                  for (final c in ui.CargaPiernas.values)
                    ui.OpcionBici(
                      texto: c.texto,
                      icono: c.icono,
                      seleccionada: cargaDominio(c) == r.cargaPiernas,
                      etiquetaAccesible: 'Carga de piernas: ${c.texto}',
                      alTocar: () => _seguro(
                        () => _s.guardarReglas(d, cargaPiernas: cargaDominio(c)),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        gap,
        TarjetaModulo(
          titulo: TextosHabitosBici.emergencias,
          icono: Icons.call,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const ValueKey('bici-emergencias'),
                controller: _emergencias,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: TextosHabitosBici.emergencias,
                  helperText: TextosHabitosBici.emergenciasAyuda,
                  errorText: _errorEmergencias,
                ),
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: OutlinedButton(
                  key: const ValueKey('bici-emergencias-guardar'),
                  onPressed: () async {
                    try {
                      await _s.guardarNumeroEmergencias(_emergencias.text);
                    } on ArgumentError {
                      setState(() => _errorEmergencias = 'Escribe solo el número.');
                      return;
                    }
                    if (!mounted) return;
                    setState(() => _errorEmergencias = null);
                    recargarBici(ref);
                  },
                  child: const Text(ui.TextosBici.guardar),
                ),
              ),
            ],
          ),
        ),
        gap,
        TarjetaModulo(
          titulo: TextosHabitosBici.musica,
          icono: Icons.music_note_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final l in d.listas)
                ListTile(
                  key: ValueKey('bici-lista-${l.id}'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(l.nombre),
                  subtitle: Text(l.enlace, overflow: TextOverflow.ellipsis),
                  trailing: IconButton(
                    tooltip: TextosHabitosBici.quitar,
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _seguro(() => _s.borrarLista(l.id)),
                  ),
                ),
              TextField(
                key: const ValueKey('bici-lista-nombre'),
                controller: _nombreLista,
                maxLength: 60,
                decoration: const InputDecoration(
                  labelText: TextosHabitosBici.nombreLista,
                ),
              ),
              TextField(
                key: const ValueKey('bici-lista-enlace'),
                controller: _enlaceLista,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(
                  labelText: TextosHabitosBici.enlaceLista,
                  errorText: _errorLista,
                ),
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: OutlinedButton(
                  key: const ValueKey('bici-lista-agregar'),
                  onPressed: _agregarLista,
                  child: const Text(TextosHabitosBici.agregarLista),
                ),
              ),
            ],
          ),
        ),
        if (admiteUbicacion && u != null) ...[
          gap,
          TarjetaModulo(
            titulo: TextosHabitosBici.enlacesClima,
            icono: Icons.cloud_outlined,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  key: const ValueKey('bici-enlace-clima'),
                  controller: _clima,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: TextosHabitosBici.enlaceClima,
                  ),
                ),
                TextField(
                  key: const ValueKey('bici-enlace-mapa'),
                  controller: _mapa,
                  keyboardType: TextInputType.url,
                  decoration: InputDecoration(
                    labelText: TextosHabitosBici.enlaceMapa,
                    errorText: _errorEnlaces,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(ui.TextosBici.soloEnEsteEquipo),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: OutlinedButton(
                    key: const ValueKey('bici-enlaces-guardar'),
                    onPressed: () => _guardarEnlaces(u),
                    child: const Text(TextosHabitosBici.guardarEnlaces),
                  ),
                ),
              ],
            ),
          ),
        ],
        gap,
        TarjetaModulo(
          titulo: TextosHabitosBici.parejaTitulo,
          icono: Icons.people_outline,
          accion: const ui.MarcaBici(
            texto: TextosHabitosBici.parejaPendiente,
            icono: Icons.hourglass_empty,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Apagado y sin efecto: no hay todavía dónde compartirlo.
              const SwitchListTile(
                key: ValueKey('bici-pareja'),
                contentPadding: EdgeInsets.zero,
                title: Text(TextosHabitosBici.parejaTitulo),
                subtitle: Text(TextosHabitosBici.parejaPendiente),
                value: false,
                onChanged: null,
              ),
              const Text(TextosHabitosBici.parejaAyuda),
              const SizedBox(height: 8),
              const Text(
                '${TextosHabitosBici.parejaSeComparte}'
                '${TextosHabitosBici.parejaLista}.',
                key: ValueKey('bici-pareja-lista'),
              ),
              const SizedBox(height: 8),
              const Text(TextosHabitosBici.parejaNada),
            ],
          ),
        ),
        gap,
        TarjetaModulo(
          titulo: TextosHabitosBici.sobreEstaGuia,
          icono: Icons.info_outline,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: const [
              Text(dom.MensajesBici.lineaFija),
              SizedBox(height: 8),
              Text(TextosHabitosBici.mantenimientoYGuia),
              SizedBox(height: 8),
              ui.TarjetaContenidoEnRevisionBici(compacta: true),
            ],
          ),
        ),
        gap,
        TarjetaModulo(
          titulo: 'Mis datos',
          icono: Icons.lock_outline,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Mis datos de la bicicleta'),
            subtitle: const Text(
              'Exportar o borrar lo de la bicicleta, en Ajustes.',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.go(Rutas.ajustes),
          ),
        ),
      ],
    );
  }
}
