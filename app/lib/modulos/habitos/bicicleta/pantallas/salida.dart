/// B4 · Registro de la salida y cronómetro (4.5, F-B1 a F-B4; CA-B-34).
///
/// - **El cronómetro es por instantes** (spec 3.1, PB-20): *Empezar* guarda la
///   hora y *Terminar* abre la hoja; sobrevive a cerrar la app; se hace parado,
///   nunca en movimiento. Sin GPS, sin pantalla encendida y sin servicio.
/// - **La distancia, el desnivel y el esfuerzo los escribe la persona** (de su
///   ciclocomputador o su app): GRAVITY no los valida contra un mapa.
/// - Se guarda **primero en el equipo**; sin señal nunca hay una excepción cruda.
/// - Una salida que no sale (clima, seguridad u otra razón) se anota sin mensaje
///   de ruptura.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:habitos_dominio/habitos_dominio.dart' as dom;

import '../../../../app/bicicleta/acceso_bicicleta.dart';
import '../../../../diseno/bici/bici.dart' as ui;
import '../../../../diseno/componentes/tarjeta_modulo.dart';
import '../../../../diseno/proveedores.dart' show relojProvider;
import '../../../../diseno/valores_diseno.dart';
import '../../../../nucleo/bici/ubicacion_local.dart';
import '../casos_uso/copia_local_bici.dart';
import '../casos_uso/servicio_bicicleta.dart';
import '../estado/proveedores_bici.dart';
import 'comun_bici.dart';
import 'planear.dart' show rutaSemanaProvider;
import 'textos_habitos_bici.dart';
import 'vistas_bici.dart';

/// Lo que el formulario necesita saber antes de abrirse.
class ContextoSalida {
  const ContextoSalida({
    required this.plan,
    required this.cronometro,
    required this.existente,
    required this.clima,
    required this.ruta,
    required this.bicicleta,
  });

  final PlanSalida plan;
  final CronometroGuardado? cronometro;
  final dom.Salida? existente;
  final dom.ClimaSalida? clima;
  final RutaLocal? ruta;
  final String? bicicleta;
}

final contextoSalidaProvider = FutureProvider<ContextoSalida?>((ref) async {
  ref.watch(versionBiciProvider);
  final s = ref.watch(servicioBicicletaProvider);
  if (s == null) return null;
  final d = await s.cargar();
  final plan = await s.planDe(datos: d);
  return ContextoSalida(
    plan: plan,
    cronometro: await s.cronometro(),
    existente: d.salidaDelDia(s.hoy),
    clima: await s.climaDe(plan.fecha),
    ruta: await ref.watch(rutaSemanaProvider.future),
    bicicleta: d.activa?.nombre,
  );
});

class PantallaSalida extends ConsumerWidget {
  const PantallaSalida({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final servicio = ref.watch(servicioBicicletaProvider);
    return MarcoBici(
      destino: DestinoBici.salida,
      sport: true,
      cuerpo: servicio == null
          ? const SinPersonaBici()
          : vistaAsincronaBici<ContextoSalida?>(
              ref.watch(contextoSalidaProvider),
              alReintentar: () => ref.invalidate(contextoSalidaProvider),
              listo: (c) => c == null
                  ? const SinPersonaBici()
                  : _Cuerpo(contexto: c, servicio: servicio),
            ),
    );
  }
}

class _Cuerpo extends ConsumerStatefulWidget {
  const _Cuerpo({required this.contexto, required this.servicio});

  final ContextoSalida contexto;
  final ServicioBicicleta servicio;

  @override
  ConsumerState<_Cuerpo> createState() => _EstadoCuerpo();
}

class _EstadoCuerpo extends ConsumerState<_Cuerpo> {
  late DateTime _fecha;
  late int _duracion;
  late int _inicioMin;
  late final TextEditingController _desnivel;
  String _distancia = '';
  ui.SuperficieSalida? _superficie;
  int? _esfuerzo;
  ui.ClimaBici? _clima;
  bool _acompanado = false;
  bool _guardando = false;

  ServicioBicicleta get _s => widget.servicio;
  ContextoSalida get _c => widget.contexto;

  @override
  void initState() {
    super.initState();
    final c = _c;
    final e = c.existente;
    _fecha = e?.fecha ?? _s.hoy;
    _inicioMin = e?.inicioMin ?? c.plan.inicioMin;
    _duracion = e?.duracionMin ?? c.plan.duracionMin;
    final crono = c.cronometro;
    if (e == null && crono != null) {
      _inicioMin = crono.inicio.hour * 60 + crono.inicio.minute;
      if (!crono.enCurso) {
        final m = crono.minutos(_s.ahora);
        if (m >= 1) _duracion = m;
      }
    }
    final km = e?.distanciaM ?? c.ruta?.distanciaM;
    _distancia = km == null ? '' : kmCaja(km);
    _desnivel = TextEditingController(
      text: (e?.desnivelM ?? c.ruta?.desnivelM)?.toString() ?? '',
    );
    _superficie = superficieVista(e?.superficie) ??
        superficieVista(c.plan.superficie);
    _esfuerzo = e?.esfuerzo;
    _clima = climaVista(e?.clima ?? c.clima);
    _acompanado = e?.acompanado ?? false;
  }

  @override
  void dispose() {
    _desnivel.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    if (_guardando) return;
    int? metros;
    int? desnivel;
    try {
      metros = metrosDeKm(_distancia);
    } on FormatException {
      avisarBici(context, TextosHabitosBici.distanciaInvalida);
      return;
    }
    try {
      desnivel = enteroDe(_desnivel.text);
    } on FormatException {
      avisarBici(context, TextosHabitosBici.desnivelInvalido);
      return;
    }
    setState(() => _guardando = true);
    final ResultadoSalidaBici r;
    try {
      r = await _s.guardarSalida(
        SalidaCaptura(
          fecha: _fecha,
          inicioMin: _inicioMin,
          duracionMin: _duracion,
          distanciaM: metros,
          desnivelM: desnivel,
          superficie: superficieDominio(_superficie),
          esfuerzo: _esfuerzo,
          clima: climaDominio(_clima),
          acompanado: _acompanado,
          rutaId: _c.ruta?.id,
        ),
      );
    } on Exception {
      // Nunca una excepción cruda: lo que escribiste sigue aquí.
      if (mounted) {
        setState(() => _guardando = false);
        avisarBici(context, TextosHabitosBici.noSePudoGuardar);
      }
      return;
    }
    if (!mounted) return;
    recargarBici(ref);
    final fecha = _fecha;
    avisarBici(
      context,
      [
        TextosHabitosBici.salidaRegistrada,
        if (r.progresion.mostrarNota) dom.MensajesBici.progresionNota,
        if (r.enviarDespues) TextosHabitosBici.sinNubeSeEnviara,
      ].join(' '),
      alDeshacer: () async {
        await _s.deshacerSalida(fecha: fecha);
        recargarBici(ref);
      },
    );
    context.go(DestinoBici.hoy.ruta);
  }

  Future<void> _noSali(dom.MotivoOmision motivo) async {
    final fecha = _fecha;
    try {
      await _s.omitirSalida(motivo, fecha: fecha);
    } on Exception {
      if (mounted) avisarBici(context, TextosHabitosBici.noSePudoGuardar);
      return;
    }
    if (!mounted) return;
    recargarBici(ref);
    avisarBici(
      context,
      dom.MensajesBici.noSalio,
      alDeshacer: () async {
        await _s.deshacerSalida(fecha: fecha);
        recargarBici(ref);
      },
    );
    context.go(DestinoBici.hoy.ruta);
  }

  Future<void> _cambiarFecha() async {
    final hoy = _s.hoy;
    final f = await showDatePicker(
      context: context,
      initialDate: DateTime(_fecha.year, _fecha.month, _fecha.day),
      firstDate: hoy.subtract(const Duration(days: 60)),
      lastDate: hoy,
    );
    if (f != null) setState(() => _fecha = dom.soloDia(f));
  }

  Future<void> _cambiarHora() async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _inicioMin ~/ 60, minute: _inicioMin % 60),
    );
    if (t != null) setState(() => _inicioMin = t.hour * 60 + t.minute);
  }

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final gap = SizedBox(height: v.espacio * 1.5);
    final crono = _c.cronometro;
    final salida = crono == null
        ? null
        : ui.SalidaCronometrada(inicio: crono.inicio, fin: crono.fin);
    final reloj = ref.watch(relojProvider);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TarjetaModulo(
          titulo: ui.TextosBici.cronometro,
          icono: Icons.timer_outlined,
          child: ui.CronometroSalida(
            salida: salida,
            ahora: reloj.ahora,
            alEmpezar: () async {
              await _s.empezarCronometro();
              if (mounted) recargarBici(ref);
            },
            alTerminar: () async {
              await _s.terminarCronometro();
              if (mounted) recargarBici(ref);
            },
            alRegistrar: _guardar,
          ),
        ),
        gap,
        TarjetaModulo(
          titulo: 'Desnivel',
          icono: Icons.terrain,
          child: TextField(
            key: const ValueKey('registro-desnivel'),
            controller: _desnivel,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: TextosHabitosBici.desnivel,
            ),
          ),
        ),
        gap,
        ui.HojaRegistroSalida(
          fechaTexto: fechaCorta(_fecha),
          horaTexto: horaT(_inicioMin),
          duracionTexto: dom.duracionTexto(_duracion),
          distanciaTexto: _distancia,
          bicicletaTexto: _c.bicicleta,
          superficie: _superficie,
          esfuerzo: _esfuerzo,
          clima: _clima,
          respuestaClimaTexto: respuestaClimaTexto(climaDominio(_clima)),
          acompanado: _acompanado,
          alMenosDuracion: _duracion > 15
              ? () => setState(() => _duracion -= 15)
              : null,
          alMasDuracion: _duracion < 1440
              ? () => setState(() => _duracion += 15)
              : null,
          alCambiarFecha: _cambiarFecha,
          alCambiarHora: _cambiarHora,
          alCambiarDistancia: (t) => _distancia = t,
          alElegirSuperficie: (x) => setState(() => _superficie = x),
          alElegirEsfuerzo: (x) => setState(() => _esfuerzo = x),
          alElegirClima: (x) => setState(() => _clima = x),
          alCambiarAcompanado: (x) => setState(() => _acompanado = x),
          alTodoComoPlaneado: _guardar,
          alGuardar: _guardar,
          alCancelar: () => context.go(DestinoBici.hoy.ruta),
        ),
        gap,
        TarjetaModulo(
          titulo: TextosHabitosBici.hoyNoSali,
          icono: Icons.remove_circle_outline,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(TextosHabitosBici.hoyNoSaliAyuda),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    key: const ValueKey('bici-no-sali-clima'),
                    onPressed: () => _noSali(dom.MotivoOmision.clima),
                    child: const Text(TextosHabitosBici.motivoClima),
                  ),
                  OutlinedButton(
                    key: const ValueKey('bici-no-sali-seguridad'),
                    onPressed: () => _noSali(dom.MotivoOmision.seguridad),
                    child: const Text(TextosHabitosBici.motivoSeguridad),
                  ),
                  OutlinedButton(
                    key: const ValueKey('bici-no-sali-otra'),
                    onPressed: () => _noSali(dom.MotivoOmision.otra),
                    child: const Text(TextosHabitosBici.motivoOtra),
                  ),
                ],
              ),
            ],
          ),
        ),
        gap,
        Text(
          TextosHabitosBici.empezarAyuda,
          style: v.lectura(tamano: 13.5, color: v.textoTenue),
        ),
      ],
    );
  }
}
