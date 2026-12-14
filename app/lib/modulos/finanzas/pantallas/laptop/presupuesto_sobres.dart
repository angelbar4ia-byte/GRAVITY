/// Paso 3 de Armar: **sobres de pagos grandes** (Fase 8, etapa 5; spec 4.2, 5.2
/// y 6): lo que llega una o dos veces al año (predial, refrendo, seguro) se
/// aparta semana a semana. Aquí se crea, se ajusta, se paga desde el sobre, se
/// deshace un pago y se da de baja; también se convierte una reserva (una por
/// una, con confirmación) y se muestra la sugerencia «esto se repitió» (P7).
///
/// - Todo va por las RPC del servidor: sin conexión los botones quedan
///   **deshabilitados con la razón escrita** (nada se encola).
/// - Quien solo lee no ve botones; quien escribe puede **vincular un pago**;
///   quien administra, todo lo demás (D5).
/// - El saldo apartado se pide al servidor y nunca se guarda. Las cifras
///   respetan «ocultar montos». Nada de esto va a la IA ni a las bocinas.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart'
    hide Semaforo, formatearCentavos, TipoLibro, puntosBaseEnCien;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../diseno/diseno.dart';
import '../../../../nucleo/conectividad/conectividad.dart' show hayRedProvider;
import '../../estado/presupuesto_armar.dart';
import '../../estado/presupuesto_prevision.dart';
import '../../estado/proveedores.dart';
import '../../estado/proveedores_prevision.dart';
import '../comunes.dart';
import 'presupuesto_paso.dart';
import 'presupuesto_sobres_dialogos.dart';

/// Razón que se escribe cuando los botones están deshabilitados sin señal.
const textoSinSenalPrevision =
    'Sin conexión: para cambiar tus pagos grandes necesitas señal. Puedes '
    'revisarlos, pero no guardar.';

String textoVenceEn(int semanas) => switch (semanas) {
  <= 0 => 'vence esta semana',
  1 => 'vence en 1 semana',
  _ => 'vence en $semanas semanas',
};

class PasoSobres extends ConsumerStatefulWidget {
  const PasoSobres({
    super.key,
    required this.contexto,
    required this.resumen,
    required this.editar,
  });

  final ContextoFinanzas contexto;
  final ResumenDeArmar resumen;

  /// La pantalla ya sabe si quien mira administra el libro.
  final bool editar;

  @override
  ConsumerState<PasoSobres> createState() => _PasoSobresState();
}

class _PasoSobresState extends ConsumerState<PasoSobres> {
  String _ultimosAvisos = '';

  /// Emite (sin esperar, sin lanzar) el aviso «no alcanza» de lo que no
  /// alcanza; solo cuando cambia el conjunto. Sin cifras ni nombres.
  void _emitirAvisos(String libroId, List<EvaluacionDeSobre> ev) {
    final firma = [
      for (final e in ev)
        if (e.estado == EstadoDerivadoDelSobre.noAlcanza) e.sobre.id,
    ].join(',');
    if (firma.isEmpty || firma == _ultimosAvisos) return;
    _ultimosAvisos = firma;
    final servicio = ref.read(servicioPrevisionProvider);
    final emitidas = ref.read(avisosPrevisionEmitidosProvider);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      servicio.emitirAvisos(libroId, ev, emitidas);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.contexto;
    final r = widget.resumen;
    final p = ref.watch(previsionDelLibroProvider(c.libroId));
    final hayRed = ref.watch(hayRedProvider);
    final sinSenal = c.carga.desdeCopia || !hayRed;
    final puedeAdministrar = c.puedeAdministrar;
    final puedeVincular = c.puedeEscribir;
    final prev = r.prevision;
    _emitirAvisos(c.libroId, prev.evaluaciones);

    final pagados = _ultimosPagados(p);
    final conversiones = conversionesPosibles(c.datos, c.libroId, c.hoy);
    final sugerencias = puedeAdministrar
        ? _sugerenciasVisibles(c, p)
        : const <SugerenciaDePrevisible>[];

    return TarjetaDePaso(
      paso: r.paso(ClavePaso.sobres),
      hijos: [
        if (prev.hay) ...[
          Wrap(
            key: const ValueKey('sobres-resumen'),
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('Aportas '),
              Monto(prev.aportacionSemanal),
              const Text(' por semana'),
              if (prev.alAnio > 0) ...[
                const Text('; en régimen '),
                Monto(prev.aportacionEnRegimen),
                const Text(' por semana, '),
                Monto(prev.alAnio),
                const Text(' al año'),
              ],
              const Text('.'),
            ],
          ),
          if (r.cascada.pasaDelTecho)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Wrap(
                key: const ValueKey('sobres-pasa-del-techo'),
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Icon(Icons.warning_amber_rounded, size: 18),
                  const Text(' Con tus pagos grandes pasas del techo por '),
                  Monto(r.cascada.exceso),
                  const Text(
                    '. El primer año cuesta más; revisa los recortes más '
                    'abajo.',
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          for (final e in prev.evaluaciones)
            _TarjetaSobre(
              key: ValueKey('sobre-${e.gasto.id}'),
              contexto: c,
              evaluacion: e,
              cuenta: e.sobre.cuentaDestinoId == null
                  ? null
                  : c.datos.cuenta(e.sobre.cuentaDestinoId!)?.nombre,
              puedeAdministrar: puedeAdministrar,
              puedeVincular: puedeVincular,
              sinSenal: sinSenal,
            ),
        ] else
          const Text(
            'Aún no tienes pagos grandes. Un sobre aparta cada semana un poco '
            'para que el pago no te agarre de sorpresa.',
            key: ValueKey('sobres-vacio'),
          ),
        if (pagados.isNotEmpty) ...[
          const SizedBox(height: 8),
          const EtiquetaPanel('Pagos registrados'),
          for (final (g, s) in pagados)
            _FilaPagado(
              key: ValueKey('sobre-pagado-${s.id}'),
              nombre: g.nombre,
              sobre: s,
              puedeDeshacer: puedeAdministrar,
              sinSenal: sinSenal,
            ),
        ],
        if (sinSenal && (puedeAdministrar || puedeVincular))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              key: const ValueKey('sobres-sin-senal'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.cloud_off_outlined, size: 18),
                const SizedBox(width: 8),
                const Expanded(child: Text(textoSinSenalPrevision)),
              ],
            ),
          ),
        if (puedeAdministrar && r.reservasDobles.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              key: const ValueKey('sobres-doble-conteo'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.warning_amber_rounded, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Esto cuenta doble: ${r.reservasDobles.map((x) => x.nombre).join(', ')} '
                    'sigue como reserva y también como pago grande. Convierte '
                    'o da de baja la reserva.',
                  ),
                ),
              ],
            ),
          ),
        if (puedeAdministrar && conversiones.isNotEmpty) ...[
          const SizedBox(height: 8),
          const EtiquetaPanel('Reservas que puedes convertir'),
          const Text(
            'Una por una y con tu confirmación. Al convertirla, la reserva se '
            'da de baja para no contar doble.',
          ),
          for (final conv in conversiones)
            _FilaConversion(
              key: ValueKey('reserva-${conv.reserva.id}'),
              contexto: c,
              conversion: conv,
              sinSenal: sinSenal,
            ),
        ],
        for (final s in sugerencias)
          _TarjetaSugerencia(
            key: ValueKey('sugerencia-previsible-${s.categoriaId}-${s.mes}'),
            contexto: c,
            sugerencia: s,
            sinSenal: sinSenal,
          ),
        if (puedeAdministrar)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.icon(
                key: const ValueKey('sobres-nuevo'),
                style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: sinSenal
                    ? null
                    : () => showDialog<void>(
                        context: context,
                        builder: (_) => DialogoPagoGrande(contexto: c),
                      ),
                icon: const Icon(Icons.add),
                label: const Text('Nuevo pago grande'),
              ),
            ),
          ),
      ],
    );
  }

  /// El último pago registrado de cada gasto activo.
  List<(GastoPrevisible, SobrePrevision)> _ultimosPagados(
    PrevisionDelLibro p,
  ) {
    final r = <(GastoPrevisible, SobrePrevision)>[];
    for (final g in p.gastos) {
      SobrePrevision? ultimo;
      for (final s in p.sobres) {
        if (s.gastoId != g.id || s.estado != EstadoDelSobre.pagado) continue;
        if (ultimo == null || s.ciclo > ultimo.ciclo) ultimo = s;
      }
      if (ultimo != null) r.add((g, ultimo));
    }
    r.sort((a, b) => b.$2.pagadoEl!.compareTo(a.$2.pagadoEl!));
    return r;
  }

  List<SugerenciaDePrevisible> _sugerenciasVisibles(
    ContextoFinanzas c,
    PrevisionDelLibro p,
  ) {
    final descartadas = ref.watch(sugerenciasDescartadasProvider);
    return [
      for (final s in sugerenciasDePrevisible(c.datos, p, c.libroId, c.hoy))
        if (!descartadas.contains(
          SugerenciasDescartadas.clave(c.libroId, s.categoriaId, s.mes),
        ))
          s,
    ];
  }
}

// --------------------------------------------------------- tarjeta de sobre

(IconData, String, EstadoSemaforo) _estadoDe(EstadoDerivadoDelSobre e) =>
    switch (e) {
      EstadoDerivadoDelSobre.cubierto => (
        Icons.check_circle_outline,
        'Cubierto',
        EstadoSemaforo.verde,
      ),
      EstadoDerivadoDelSobre.apartando => (
        Icons.savings_outlined,
        'Apartando',
        EstadoSemaforo.verde,
      ),
      EstadoDerivadoDelSobre.noAlcanza => (
        Icons.warning_amber_rounded,
        'No alcanza',
        EstadoSemaforo.ambar,
      ),
      EstadoDerivadoDelSobre.vencidoSinPagar => (
        Icons.error_outline,
        'Vencido sin pagar',
        EstadoSemaforo.rojo,
      ),
      EstadoDerivadoDelSobre.pagado => (
        Icons.check_circle_outline,
        'Pagado',
        EstadoSemaforo.verde,
      ),
      EstadoDerivadoDelSobre.cancelado => (
        Icons.block,
        'Dado de baja',
        EstadoSemaforo.ambar,
      ),
    };

class _TarjetaSobre extends ConsumerWidget {
  const _TarjetaSobre({
    super.key,
    required this.contexto,
    required this.evaluacion,
    required this.cuenta,
    required this.puedeAdministrar,
    required this.puedeVincular,
    required this.sinSenal,
  });

  final ContextoFinanzas contexto;
  final EvaluacionDeSobre evaluacion;
  final String? cuenta;
  final bool puedeAdministrar;
  final bool puedeVincular;
  final bool sinSenal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = evaluacion;
    final v = ValoresDiseno.de(context);
    final ocultos = ref.watch(montosOcultosProvider);
    final (icono, textoEstado, semaforo) = _estadoDe(e.estado);
    final avance = e.sobre.objetivo <= 0
        ? 0.0
        : (e.saldoApartado / e.sobre.objetivo).clamp(0.0, 1.0);
    final apartadoTexto = ocultos
        ? 'monto oculto'
        : '${formatearCentavos(e.saldoApartado)} de '
              '${formatearCentavos(e.sobre.objetivo)}';
    final vence = fechaLarga(aDateTime(e.vencimientoAjustado));
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                e.gasto.nombre,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              Row(
                key: ValueKey('sobre-estado-${e.gasto.id}'),
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icono, size: 18, color: semaforo.color(v)),
                  const SizedBox(width: 4),
                  Text(
                    textoEstado,
                    style: TextStyle(
                      color: semaforo.color(v),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
          Wrap(
            spacing: 16,
            children: [
              DatoConMonto('Pago estimado', e.sobre.objetivo),
              DatoConMonto('Apartas por semana', e.aportacionNecesaria),
            ],
          ),
          Text(
            'Vence el $vence · ${textoVenceEn(e.venceEnSemanas)}',
            key: ValueKey('sobre-vence-${e.gasto.id}'),
          ),
          if (e.seMovio)
            Text(
              'Pasó del ${fechaLarga(aDateTime(e.sobre.vencimiento))} al '
              '${fechaLarga(aDateTime(e.vencimientoAjustado))} por ser día '
              'inhábil.',
              key: ValueKey('sobre-movido-${e.gasto.id}'),
            ),
          const SizedBox(height: 4),
          Semantics(
            label: 'Apartado $apartadoTexto',
            excludeSemantics: true,
            child: LinearProgressIndicator(
              key: ValueKey('sobre-barra-${e.gasto.id}'),
              value: avance.toDouble(),
              minHeight: 8,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('Apartado: '),
                Monto(e.saldoApartado),
                const Text(' de '),
                Monto(e.sobre.objetivo),
                if (cuenta != null) Text(' · en $cuenta'),
              ],
            ),
          ),
          if (e.aviso != null) AvisoNoAlcanza(aviso: e.aviso!),
          if (e.estado == EstadoDerivadoDelSobre.vencidoSinPagar)
            const Text(
              'Ya venció y no tiene pago. Pásalo desde el sobre cuando '
              'registres el gasto o ajusta su fecha.',
            ),
          if (puedeAdministrar || puedeVincular)
            Wrap(
              spacing: 4,
              children: [
                if (puedeVincular)
                  TextButton(
                    key: ValueKey('sobre-pagar-${e.gasto.id}'),
                    style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                    onPressed: sinSenal
                        ? null
                        : () => showDialog<void>(
                            context: context,
                            builder: (_) => DialogoPagarSobre(
                              contexto: contexto,
                              evaluacion: e,
                            ),
                          ),
                    child: const Text('Pagar desde el sobre'),
                  ),
                if (puedeAdministrar)
                  TextButton(
                    key: ValueKey('sobre-ajustar-${e.gasto.id}'),
                    style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                    onPressed: sinSenal
                        ? null
                        : () => showDialog<void>(
                            context: context,
                            builder: (_) => DialogoAjustarSobre(
                              contexto: contexto,
                              evaluacion: e,
                            ),
                          ),
                    child: const Text('Ajustar'),
                  ),
                if (puedeAdministrar)
                  TextButton(
                    key: ValueKey('sobre-baja-${e.gasto.id}'),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      foregroundColor: Theme.of(context).colorScheme.error,
                    ),
                    onPressed: sinSenal
                        ? null
                        : () async {
                            final ok = await confirmar(
                              context,
                              titulo: 'Dar de baja ${e.gasto.nombre}',
                              mensaje:
                                  'Deja de apartarse desde esta semana si aún '
                                  'no la activas y, si ya está activa, desde '
                                  'la siguiente. Lo ya apartado y gastado en '
                                  'semanas cerradas no se toca.',
                              textoAccion: 'Dar de baja',
                            );
                            if (!ok || !context.mounted) return;
                            final servicio = ref.read(servicioPrevisionProvider);
                            if (await intentar(
                                  context,
                                  () => servicio.darDeBaja(e.gasto.id),
                                ) &&
                                context.mounted) {
                              avisar(context, 'Pago grande dado de baja.');
                            }
                          },
                    child: const Text('Dar de baja'),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _FilaPagado extends ConsumerWidget {
  const _FilaPagado({
    super.key,
    required this.nombre,
    required this.sobre,
    required this.puedeDeshacer,
    required this.sinSenal,
  });

  final String nombre;
  final SobrePrevision sobre;
  final bool puedeDeshacer;
  final bool sinSenal;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Wrap(
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 8,
    children: [
      const Icon(Icons.check_circle_outline, size: 18),
      Text('$nombre · pagado el ${fechaLarga(aDateTime(sobre.pagadoEl!))}'),
      if (puedeDeshacer)
        TextButton(
          key: ValueKey('sobre-deshacer-${sobre.id}'),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: sinSenal
              ? null
              : () async {
                  final ok = await confirmar(
                    context,
                    titulo: 'Deshacer el pago de $nombre',
                    mensaje:
                        'El sobre vuelve a quedar abierto. Solo se puede si el '
                        'gasto que lo pagó ya se anuló en Movimientos y el '
                        'ciclo siguiente aún no tiene historia.',
                    textoAccion: 'Deshacer pago',
                  );
                  if (!ok || !context.mounted) return;
                  final servicio = ref.read(servicioPrevisionProvider);
                  if (await intentar(
                        context,
                        () => servicio.deshacerPago(sobre.id),
                      ) &&
                      context.mounted) {
                    avisar(context, 'Pago deshecho: el sobre volvió a abrirse.');
                  }
                },
          child: const Text('Deshacer pago'),
        ),
    ],
  );
}

// -------------------------------------------------------- convertir reserva

class _FilaConversion extends StatelessWidget {
  const _FilaConversion({
    super.key,
    required this.contexto,
    required this.conversion,
    required this.sinSenal,
  });

  final ContextoFinanzas contexto;
  final ConversionDeReserva conversion;
  final bool sinSenal;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        Text(conversion.reserva.nombre),
        const Text('aparta'),
        Monto(conversion.aportacionSemanalActual),
        const Text('por semana'),
        TextButton(
          key: ValueKey('reserva-convertir-${conversion.reserva.id}'),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: sinSenal
              ? null
              : () => showDialog<void>(
                  context: context,
                  builder: (_) => DialogoConvertirReserva(
                    contexto: contexto,
                    propuesta: conversion,
                  ),
                ),
          child: const Text('Convertir en pago grande'),
        ),
      ],
    ),
  );
}

// ------------------------------------------------------ P7: esto se repitió

class _TarjetaSugerencia extends ConsumerWidget {
  const _TarjetaSugerencia({
    super.key,
    required this.contexto,
    required this.sugerencia,
    required this.sinSenal,
  });

  final ContextoFinanzas contexto;
  final SugerenciaDePrevisible sugerencia;
  final bool sinSenal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = contexto;
    final s = sugerencia;
    final nombre = c.datos.arbol.porId(s.categoriaId)?.nombre ?? 'Un gasto';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          border: Border.all(color: Theme.of(context).dividerColor),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              children: [
                const Icon(Icons.lightbulb_outline, size: 18),
                Text('Esto se repitió: $nombre en ${nombreDelMes(s.mes)}.'),
                const Text('¿Lo apartas como pago grande? Último monto:'),
                Monto(s.montoSugerido),
              ],
            ),
            Wrap(
              spacing: 4,
              children: [
                TextButton(
                  key: ValueKey(
                    'sugerencia-crear-${s.categoriaId}-${s.mes}',
                  ),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: sinSenal
                      ? null
                      : () => showDialog<void>(
                          context: context,
                          builder: (_) => DialogoPagoGrande(
                            contexto: c,
                            sugerencia: s,
                          ),
                        ),
                  child: const Text('Crear pago grande'),
                ),
                TextButton(
                  key: ValueKey(
                    'sugerencia-descartar-${s.categoriaId}-${s.mes}',
                  ),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: () => ref
                      .read(sugerenciasDescartadasProvider.notifier)
                      .descartar(
                        SugerenciasDescartadas.clave(
                          c.libroId,
                          s.categoriaId,
                          s.mes,
                        ),
                      ),
                  child: const Text('Descartar'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
