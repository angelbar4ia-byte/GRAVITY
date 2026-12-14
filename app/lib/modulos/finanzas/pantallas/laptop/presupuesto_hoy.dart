/// Pestaña **Hoy** de Presupuesto (spec 4.6 y 5.3): lo que cae hoy y el ritmo
/// sugerido por partida (Día), la foto de la semana y el resumen del mes.
/// El ritmo es una guía, **no un límite**. «Hoy» sale del reloj de la app,
/// nunca de la hora real dentro de las pruebas.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart'
    hide Semaforo, formatearCentavos, TipoLibro, puntosBaseEnCien;
import 'package:finanzas_dominio/finanzas_dominio.dart' as dom show Semaforo;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../diseno/diseno.dart';
import '../../estado/presupuesto_armar.dart';
import '../../estado/proveedores.dart';
import '../../estado/proveedores_prevision.dart';
import '../comunes.dart';
import 'marco_laptop.dart';
import 'presupuesto.dart' show PestanaPresupuesto, puedeEditarPresupuesto;

class PestanaHoy extends ConsumerWidget {
  const PestanaHoy({super.key, required this.contexto});

  final ContextoFinanzas contexto;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = contexto;
    final prevision = ref.watch(previsionDelLibroProvider(c.libroId));
    final resumen = resumenDeArmar(
      c.datos,
      c.libroId,
      c.hoy,
      prevision: prevision,
    );
    final vista = resumen.vista;
    final plan = planDeHoyDeLibro(
      c.datos,
      c.libroId,
      c.hoy,
      vista,
      prevision: prevision,
    );
    final mes = presupuestoDelMesDeLibro(
      c.datos,
      c.libroId,
      c.hoy.anio,
      c.hoy.mes,
      c.hoy,
      prevision: prevision,
    );
    final ocultos = ref.watch(montosOcultosProvider);
    return ContenidoLaptop(
      children: [
        _TarjetaDia(plan: plan, hoy: c.hoy),
        _TarjetaSemana(
          contexto: c,
          resumen: resumen,
          cruce: plan.cruce,
          ocultos: ocultos,
        ),
        _TarjetaMes(mes: mes, hoy: c.hoy),
      ],
    );
  }
}

class _TarjetaDia extends StatelessWidget {
  const _TarjetaDia({required this.plan, required this.hoy});

  final PlanDeHoy plan;
  final Fecha hoy;

  static (IconData, String) _tipo(TipoEventoDelDia t) => switch (t) {
    TipoEventoDelDia.ingreso => (Icons.south_west, 'Entra'),
    TipoEventoDelDia.compromiso => (Icons.receipt_long_outlined, 'Se paga'),
    TipoEventoDelDia.abono => (Icons.credit_card_outlined, 'Abono a deuda'),
    TipoEventoDelDia.vencimientoDeSobre => (
      Icons.event_outlined,
      'Vence un pago grande',
    ),
  };

  @override
  Widget build(BuildContext context) => TarjetaModulo(
    key: const ValueKey('hoy-dia'),
    titulo: 'Hoy · ${fechaLarga(aDateTime(hoy))}',
    icono: Icons.today_outlined,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (plan.eventos.isEmpty)
          const Text('Hoy no cae ningún pago ni ingreso.')
        else
          for (final e in plan.eventos)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [
                  Icon(_tipo(e.tipo).$1, size: 18),
                  Text('${_tipo(e.tipo).$2}: ${e.nombre}'),
                  Monto(e.monto),
                  if (e.seMovio)
                    Text('(era ${textoFecha(e.programada)})'),
                ],
              ),
            ),
        if (plan.ritmos.isNotEmpty) ...[
          const SizedBox(height: 12),
          const EtiquetaPanel('Ritmo sugerido por día'),
          const SizedBox(height: 4),
          for (final r in plan.ritmos)
            Padding(
              key: ValueKey('hoy-ritmo-${r.sobreId}'),
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [
                  Text('${r.nombre}:'),
                  Monto(r.ritmo),
                  Text(
                    r.restante <= 0
                        ? 'por día · ya no queda en esta partida'
                        : 'por día · quedan ${r.diasQueQuedan} '
                              '${r.diasQueQuedan == 1 ? 'día' : 'días'}',
                  ),
                ],
              ),
            ),
          const SizedBox(height: 4),
          const Text(
            'Es una guía para repartir lo que queda, no un límite.',
            key: ValueKey('hoy-ritmo-nota'),
          ),
        ],
      ],
    ),
  );
}

class _TarjetaSemana extends ConsumerWidget {
  const _TarjetaSemana({
    required this.contexto,
    required this.resumen,
    required this.cruce,
    required this.ocultos,
  });

  final ContextoFinanzas contexto;
  final ResumenDeArmar resumen;
  final CruceDeMes? cruce;
  final bool ocultos;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = contexto;
    final v = resumen.vista;
    final servicio = ref.read(servicioFinanzasProvider);
    final cerrada = v.estado == EstadoSemana.cerrada;
    return TarjetaModulo(
      key: const ValueKey('hoy-semana'),
      titulo: 'Esta semana · ${textoSemana(resumen.semana)}',
      icono: Icons.date_range_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (cruce != null) Text(cruce!.nota, key: const ValueKey('hoy-cruce')),
          if (!resumen.semanaActivada) ...[
            const Text(
              'Esta semana no está activada.',
              key: ValueKey('hoy-semana-sin-activar'),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (puedeEditarPresupuesto(c) && resumen.sePuedeActivar)
                  FilledButton.icon(
                    key: const ValueKey('hoy-activar'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: () async {
                      if (await intentar(
                            context,
                            () => servicio.activarSemana(
                              c.libroId,
                              resumen.semana,
                            ),
                          ) &&
                          context.mounted) {
                        avisar(context, 'Semana activada.');
                      }
                    },
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Activar semana'),
                  ),
                OutlinedButton(
                  key: const ValueKey('hoy-ir-armar'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: () => context.go(PestanaPresupuesto.armar.ruta),
                  child: const Text('Ver el plan'),
                ),
              ],
            ),
          ] else ...[
            if (cerrada)
              const Text(
                'La semana está cerrada: se ve, no se cambia.',
                key: ValueKey('hoy-semana-cerrada'),
              ),
            GadgetCascada(escalones: escalonesDe(v), montosOcultos: ocultos),
            const SizedBox(height: 4),
            _Semaforos(vista: v),
            const SizedBox(height: 8),
            OutlinedButton(
              key: const ValueKey('hoy-ir-semana'),
              style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => context.go(SeccionFinanzas.semana.ruta),
              child: const Text('Abrir la semana'),
            ),
          ],
        ],
      ),
    );
  }
}

/// Cuántas partidas variables están en cada semáforo (con icono y texto).
class _Semaforos extends StatelessWidget {
  const _Semaforos({required this.vista});

  final VistaSemana vista;

  @override
  Widget build(BuildContext context) {
    final rojas = vista.real.partidas
        .where(
          (p) =>
              p.partida.tipo == TipoPartida.variable &&
              p.semaforo == dom.Semaforo.rojo,
        )
        .length;
    return Wrap(
      spacing: 12,
      children: [
        if (rojas == 0)
          const Semaforo(
            estado: EstadoSemaforo.verde,
            conIcono: true,
            etiqueta: 'Ninguna partida pasó de su monto',
          )
        else
          Semaforo(
            estado: EstadoSemaforo.rojo,
            conIcono: true,
            etiqueta: rojas == 1
                ? '1 partida pasó de su monto'
                : '$rojas partidas pasaron de su monto',
          ),
      ],
    );
  }
}

class _TarjetaMes extends StatelessWidget {
  const _TarjetaMes({required this.mes, required this.hoy});

  final PresupuestoDelMes mes;
  final Fecha hoy;

  @override
  Widget build(BuildContext context) => TarjetaModulo(
    key: const ValueKey('hoy-mes'),
    titulo: 'Este mes · ${nombreDelMes(mes.mes)} ${mes.anio}',
    icono: Icons.calendar_view_month_outlined,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (mes.diaDeHoy != null)
          BarraProgreso(
            valor: mes.diaDeHoy! / mes.diasDelMes,
            etiqueta: 'Día ${mes.diaDeHoy} de ${mes.diasDelMes}',
            textoValor: '${mes.diaDeHoy} / ${mes.diasDelMes}',
          ),
        const SizedBox(height: 8),
        if (mes.sinIngreso)
          const Text(
            'Sin ingreso en este mes.',
            key: ValueKey('hoy-mes-sin-ingreso'),
          )
        else ...[
          DatoConMonto('Ingreso del mes', mes.ingreso),
          DatoConMonto('Presupuesto del mes', mes.presupuesto),
          DatoConMonto('Deuda del mes', mes.deuda),
          DatoConMonto('Remanente del mes', mes.remanente, signo: true),
        ],
        const SizedBox(height: 8),
        OutlinedButton(
          key: const ValueKey('hoy-ir-mes'),
          style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: () => context.go(PestanaPresupuesto.mes.ruta),
          child: const Text('Ver el mes'),
        ),
      ],
    ),
  );
}
