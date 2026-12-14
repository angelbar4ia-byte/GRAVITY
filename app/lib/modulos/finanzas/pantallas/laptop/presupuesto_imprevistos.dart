/// Imprevistos en Armar (Fase 8, etapa 5; spec 4.7 y 5.3): una partida variable
/// con rol `imprevistos`, al 5 % del ingreso semanal por omisión. La categoría
/// «Imprevistos» se crea **solo con confirmación**; nunca se propone recortar
/// la partida y lo que no se gasta vuelve al remanente.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart'
    hide Semaforo, formatearCentavos, TipoLibro, puntosBaseEnCien;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../estado/presupuesto_armar.dart';
import '../../estado/presupuesto_prevision.dart';
import '../../estado/proveedores.dart';
import '../../estado/proveedores_fase2.dart';
import '../../estado/proveedores_prevision.dart';
import '../comunes.dart';
import '../fase2/dialogos_fase2.dart' show DialogoRetiro, FormaDialogo;

class TarjetaImprevistos extends ConsumerWidget {
  const TarjetaImprevistos({
    super.key,
    required this.contexto,
    required this.resumen,
    required this.editar,
  });

  final ContextoFinanzas contexto;
  final ResumenDeArmar resumen;
  final bool editar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = contexto;
    final sobre = sobreImprevistos(c.datos, c.libroId);
    if (sobre == null) return _Inactivo(contexto: c, resumen: resumen, editar: editar);
    return _Activo(contexto: c, resumen: resumen, sobre: sobre, editar: editar);
  }
}

class _Inactivo extends StatelessWidget {
  const _Inactivo({
    required this.contexto,
    required this.resumen,
    required this.editar,
  });

  final ContextoFinanzas contexto;
  final ResumenDeArmar resumen;
  final bool editar;

  @override
  Widget build(BuildContext context) {
    final propuesto = montoInicialDeImprevistos(resumen.plan.ingreso);
    return Container(
      key: const ValueKey('imprevistos-inactivo'),
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Imprevistos', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 4),
          const Text(
            'Un colchón semanal para lo que no se planea (una llanta, una '
            'medicina). Lo que no se gasta vuelve al remanente.',
          ),
          if (propuesto > 0)
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('Se sugiere el 5 % de tu ingreso semanal: '),
                Monto(propuesto),
              ],
            ),
          if (editar && propuesto > 0)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.icon(
                key: const ValueKey('imprevistos-activar'),
                style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => _DialogoActivar(
                    contexto: contexto,
                    propuesto: propuesto,
                  ),
                ),
                icon: const Icon(Icons.add),
                label: const Text('Activar Imprevistos'),
              ),
            ),
        ],
      ),
    );
  }
}

class _DialogoActivar extends ConsumerStatefulWidget {
  const _DialogoActivar({required this.contexto, required this.propuesto});

  final ContextoFinanzas contexto;
  final int propuesto;

  @override
  ConsumerState<_DialogoActivar> createState() => _DialogoActivarState();
}

class _DialogoActivarState extends ConsumerState<_DialogoActivar> {
  final _forma = GlobalKey<FormState>();
  late final TextEditingController _monto = TextEditingController(
    text: textoDeCentavos(widget.propuesto),
  );

  @override
  void dispose() {
    _monto.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.contexto;
    final existe = categoriaImprevistos(c.datos) != null;
    return FormaDialogo(
      titulo: 'Activar Imprevistos',
      textoGuardar: 'Activar',
      forma: _forma,
      alGuardar: () async {
        final monto = centavosDeTexto(_monto.text);
        await ref
            .read(servicioPrevisionProvider)
            .activarImprevistos(c.libroId, monto: monto ?? 0);
      },
      campos: [
        CampoMonto(
          key: const ValueKey('imprevistos-monto'),
          controlador: _monto,
          etiqueta: 'Monto por semana',
        ),
        const SizedBox(height: 8),
        Text(
          existe
              ? 'Usará la categoría «Imprevistos» que ya tienes.'
              : 'Se creará la categoría «Imprevistos» para registrar estos '
                    'gastos. Podrás cambiarle el nombre después.',
          key: const ValueKey('imprevistos-categoria-nota'),
        ),
      ],
    );
  }
}

class _Activo extends ConsumerWidget {
  const _Activo({
    required this.contexto,
    required this.resumen,
    required this.sobre,
    required this.editar,
  });

  final ContextoFinanzas contexto;
  final ResumenDeArmar resumen;
  final Sobre sobre;
  final bool editar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = contexto;
    final gasto = gastoSemanalDeImprevistos(c.datos, c.libroId, sobre, c.hoy);
    final promedio = promedioRealDeImprevistos(gasto);
    final servicio2 = ref.read(servicioFase2Provider);
    final fondo = servicio2.fondo(c.libroId, resumen.semana);
    final bolsa = c.datos
        .bolsasDe(c.libroId)
        .where((b) => b.tipo == TipoBolsaAhorro.fondoEmergencia)
        .firstOrNull;
    final conCosto = c.datos
        .deudasDe(c.libroId)
        .any((d) => d.activa && d.tasaAnualPuntosBase > 0);
    final grandes = imprevistosGrandesDeLaSemana(
      c.datos,
      c.libroId,
      sobre,
      c.hoy,
      hayDeudaConCosto: conCosto,
      saldoDelFondo: fondo?.saldo ?? 0,
    );
    return Container(
      key: const ValueKey('imprevistos-activo'),
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Imprevistos', style: Theme.of(context).textTheme.titleSmall),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('Apartas '),
              Monto(sobre.montoSemanal),
              const Text(' por semana. Lo que no se gasta vuelve al remanente.'),
            ],
          ),
          if (promedio != null && editar && promedio != sobre.montoSemanal)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(
                key: const ValueKey('imprevistos-promedio'),
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 4,
                children: [
                  const Text('En las últimas 8 semanas gastaste en promedio '),
                  Monto(promedio),
                  TextButton(
                    key: const ValueKey('imprevistos-usar-promedio'),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: () async {
                      await intentar(
                        context,
                        () => ref
                            .read(servicioPrevisionProvider)
                            .cambiarMontoDeImprevistos(sobre, promedio),
                      );
                    },
                    child: const Text('Usar ese monto'),
                  ),
                ],
              ),
            ),
          for (final g in grandes)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(
                key: ValueKey('imprevisto-grande-${g.movimiento.id}'),
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 4,
                children: [
                  const Icon(Icons.info_outline, size: 18),
                  const Text('Un gasto de '),
                  Monto(g.movimiento.monto),
                  Text(
                    g.evaluacion.propuesta == PropuestaDeImprevisto.tomarDelFondo
                        ? 'es grande para Imprevistos. Puedes tomarlo de tu '
                              'fondo de emergencia.'
                        : 'es grande para Imprevistos. Con tu deuda no hay '
                              'fondo aún: lo absorbe la cascada.',
                  ),
                  if (editar &&
                      g.evaluacion.propuesta ==
                          PropuestaDeImprevisto.tomarDelFondo &&
                      bolsa != null)
                    TextButton(
                      key: ValueKey('imprevisto-fondo-${g.movimiento.id}'),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (_) => DialogoRetiro(contexto: c, bolsa: bolsa),
                      ),
                      child: const Text('Retirar del fondo'),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
