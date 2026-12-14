/// Pestaña Calendario del Presupuesto (Fase 8, etapa 5; spec 4.4): las 13
/// semanas que vienen, con lo que entra, lo que sale y los vencimientos de los
/// pagos grandes («vence en X semanas»). Solo lee; no escribe nada.
///
/// Accesible: cada semana es un bloque con su resumen leído de corrido
/// (semana, entra, sale, lo que vence) y, debajo, la **tabla alternativa en
/// texto** para quien usa lector de pantalla.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart'
    hide Semaforo, formatearCentavos, TipoLibro, puntosBaseEnCien;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../diseno/diseno.dart';
import '../../estado/presupuesto_prevision.dart';
import '../../estado/proveedores.dart';
import '../../estado/proveedores_prevision.dart';
import '../comunes.dart';
import 'marco_laptop.dart';
import 'presupuesto_sobres.dart' show textoVenceEn;

(IconData, String) _tipoDe(TipoDeRenglon t) => switch (t) {
  TipoDeRenglon.ingreso => (Icons.south_west, 'Entra'),
  TipoDeRenglon.compromiso => (Icons.event_repeat, 'Compromiso'),
  TipoDeRenglon.reserva => (Icons.savings_outlined, 'Reserva'),
  TipoDeRenglon.abono => (Icons.credit_score_outlined, 'Abono a deuda'),
  TipoDeRenglon.vencimientoDeSobre => (Icons.event_available, 'Pago grande'),
};

String _renglonTexto(RenglonDeCalendario r, bool ocultos) {
  final (_, tipo) = _tipoDe(r.tipo);
  final monto = ocultos ? 'monto oculto' : formatearCentavos(r.monto);
  final mov = r.seMovio
      ? ', pasó del ${textoFecha(r.programada)} al ${textoFecha(r.fecha)}'
      : '';
  final vence = r.venceEnSemanas == null
      ? ''
      : ', ${textoVenceEn(r.venceEnSemanas!)}';
  return '$tipo: ${r.nombre}, $monto, ${textoFecha(r.fecha)}$mov$vence';
}

class PestanaCalendario extends ConsumerWidget {
  const PestanaCalendario({super.key, required this.contexto});

  final ContextoFinanzas contexto;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = contexto;
    final p = ref.watch(previsionDelLibroProvider(c.libroId));
    final ocultos = ref.watch(montosOcultosProvider);
    final filas = calendarioDelLibro(c.datos, p, c.libroId, c.hoy);
    final hayAlgo = filas.any((f) => f.renglones.isNotEmpty);
    return ContenidoLaptop(
      key: const ValueKey('presupuesto-calendario'),
      children: [
          Text(
            'Las próximas 13 semanas',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          const Text(
            'Lo que entra, lo que sale y cuándo vence cada pago grande. Solo '
            'entran tus ingresos seguros y lo que ya configuraste.',
          ),
          if (!hayAlgo)
            const EstadoVacio(
              key: ValueKey('calendario-vacio'),
              icono: Icons.event_note_outlined,
              mensaje: 'Aún no hay nada que mostrar.',
              detalle:
                  'Cuando registres ingresos, compromisos o pagos grandes '
                  'aparecerán aquí, semana por semana.',
            ),
          for (final f in filas) _Semana(fila: f, ocultos: ocultos),
      ],
    );
  }
}

String _resumenSemana(FilaDeCalendario f, bool ocultos) {
  final entra = ocultos ? 'monto oculto' : formatearCentavos(f.entra);
  final sale = ocultos ? 'monto oculto' : formatearCentavos(f.sale);
  final partes = [
    textoSemana(f.semana),
    if (f.esLaDeHoy) 'semana actual',
    'entra $entra',
    'sale $sale',
    for (final r in f.renglones) _renglonTexto(r, ocultos),
    if (f.cruce != null) f.cruce!.nota,
  ];
  return partes.join('; ');
}

class _Semana extends StatelessWidget {
  const _Semana({required this.fila, required this.ocultos});

  final FilaDeCalendario fila;
  final bool ocultos;

  @override
  Widget build(BuildContext context) {
    final f = fila;
    final tema = Theme.of(context);
    return Semantics(
      container: true,
      label: _resumenSemana(f, ocultos),
      child: ExcludeSemantics(
        child: Container(
          key: ValueKey('calendario-semana-${f.semana.inicio}'),
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: f.esLaDeHoy ? tema.colorScheme.primaryContainer : null,
            border: Border.all(
              color: f.esLaDeHoy
                  ? tema.colorScheme.primary
                  : tema.dividerColor,
              width: f.esLaDeHoy ? 2 : 1,
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    textoSemana(f.semana),
                    style: tema.textTheme.titleSmall,
                  ),
                  if (f.esLaDeHoy)
                    const Text(
                      'Esta semana',
                      key: ValueKey('calendario-esta-semana'),
                    ),
                  if (f.renglones.isNotEmpty) ...[
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Icon(Icons.south_west, size: 16),
                        const Text(' Entra '),
                        Monto(f.entra),
                      ],
                    ),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Icon(Icons.north_east, size: 16),
                        const Text(' Sale '),
                        Monto(f.sale),
                      ],
                    ),
                  ],
                ],
              ),
              if (f.renglones.isEmpty)
                const Text('Sin movimientos programados.'),
              for (final r in f.renglones)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    children: [
                      Icon(_tipoDe(r.tipo).$1, size: 18),
                      Text('${_tipoDe(r.tipo).$2}: ${r.nombre}'),
                      Monto(r.monto),
                      Text(textoFecha(r.fecha)),
                      if (r.seMovio)
                        Text(
                          '(del ${textoFecha(r.programada)} al '
                          '${textoFecha(r.fecha)})',
                        ),
                      if (r.venceEnSemanas != null)
                        Text(textoVenceEn(r.venceEnSemanas!)),
                    ],
                  ),
                ),
              if (f.cruce != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(f.cruce!.nota),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
