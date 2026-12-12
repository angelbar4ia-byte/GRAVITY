/// Finanzas en el teléfono (`DISENO_UX_UI.md` sección 9; especificación 6.2):
/// la semana resumida (cascada con semáforo, partidas con medidor y alerta de
/// flujo) y los movimientos recientes. Cada persona ve sus libros (D19).
library;

import 'package:finanzas_dominio/finanzas_dominio.dart'
    hide Semaforo, formatearCentavos, TipoLibro, puntosBaseEnCien;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/pantallas/marco_pantalla.dart';
import '../../../../diseno/diseno.dart';
import '../../../../app/dispositivo.dart';
import '../../../../nucleo/contratos/roles.dart';
import '../../../../nucleo/contratos/rutas.dart';
import '../../estado/proveedores.dart';
import '../../estado/proveedores_dispersion.dart';
import '../../estado/proveedores_fugas.dart';
import '../comunes.dart';
import '../fila_movimiento.dart';
import '../fugas/tarjeta_revisa_cobro.dart';
import '../tarjeta_ingreso_anulado.dart';
import '../tarjeta_por_repartir.dart';
import '../totales_movimientos.dart';
import 'presupuesto_telefono.dart';

/// Semana resumida (raíz de Finanzas en el teléfono y la tablet).
class PantallaSemanaTelefono extends ConsumerWidget {
  const PantallaSemanaTelefono({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => TemaModulo(
    modulo: Modulo.finanzas,
    child: MarcoPantalla(
      titulo: 'Finanzas',
      acciones: const [BotonMontos()],
      cuerpo: ConDatosFinanzas(
        builder: (context, c) => RefreshIndicator(
          onRefresh: () =>
              ref.read(sincroniaFinanzasProvider).actualizarAhora(),
          child: _SemanaResumida(contexto: c),
        ),
      ),
    ),
  );
}

class _SemanaResumida extends ConsumerWidget {
  const _SemanaResumida({required this.contexto});

  final ContextoFinanzas contexto;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = contexto;
    final semana = Semana.de(c.hoy);
    final v = vistaSemana(c.datos, c.libroId, semana, hoy: c.hoy);
    final ocultos = ref.watch(montosOcultosProvider);
    final hueco = SizedBox(height: ValoresDiseno.de(context).espacio * 2);
    final variables = [
      for (final p in v.real.partidas)
        if (p.partida.tipo == TipoPartida.variable) p,
    ];
    final recientes = movimientosDelLibro(c).take(5).toList();
    final riesgo = v.flujo.primerDiaEnRiesgo;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SelectorLibroFinanzas(contexto: c),
        if (c.libros.length > 1) const SizedBox(height: 8),
        marcaDe(c),
        const Align(
          alignment: AlignmentDirectional.centerStart,
          child: MarcaMontosOcultos(),
        ),
        hueco,
        if (ref.watch(ingresosPendientesProvider).isNotEmpty) ...[
          const TarjetaPorRepartir(),
          hueco,
        ],
        // H-03: un ingreso anulado tenía reparto; sus movimientos siguen.
        if (ref.watch(repartosAnuladosPendientesProvider).isNotEmpty) ...[
          const TarjetaIngresoAnuladoConReparto(),
          hueco,
        ],
        // Fugas (Fase 8, bloque 6): una pregunta de la revisión de cobros; sin
        // cifras. Solo si la persona ve las fugas y hay preguntas.
        if (ref.watch(preguntasPendientesProvider) > 0) ...[
          TarjetaRevisaUnCobro(contexto: c),
          hueco,
        ],
        TarjetaModulo(
          key: const ValueKey('finanzas-semana-resumen'),
          titulo: textoSemana(semana),
          icono: Icons.waterfall_chart,
          accion: Semaforo(
            estado: estadoDe(v.indicadores.remanente),
            etiqueta:
                'Remanente ${formatearPuntosBase(v.indicadores.remanentePuntosBase, decimales: 1)}',
            tamanoTexto: 12,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GadgetCascada(escalones: escalonesDe(v), montosOcultos: ocultos),
              if (v.estado == EstadoSemana.borrador) ...[
                const SizedBox(height: 8),
                Text(
                  'La semana aún no está activada: el plan sale de tu '
                  'configuración.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (c.puedeEscribir && v.planSemanal.ingreso > 0)
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(
                      key: const ValueKey('finanzas-activar-semana'),
                      onPressed: () => intentar(
                        context,
                        () => ref
                            .read(servicioFinanzasProvider)
                            .activarSemana(c.libroId, semana),
                      ),
                      child: const Text('Activar semana'),
                    ),
                  ),
              ],
            ],
          ),
        ),
        // Presupuesto (etapa 6): solo en el teléfono, no en la tablet.
        if (veLaTarjetaDePresupuesto(c, ref.watch(tipoDispositivoProvider))) ...[
          hueco,
          TarjetaHoyPresupuesto(contexto: c),
        ],
        if (riesgo != null) ...[
          hueco,
          TarjetaModulo(
            key: const ValueKey('finanzas-alerta-flujo'),
            titulo: 'Alerta de flujo',
            icono: Icons.warning_amber_rounded,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'El ${textoFecha(riesgo.fecha)} el saldo puede bajar a',
                  ),
                ),
                Monto(riesgo.saldoPeorCaso),
              ],
            ),
          ),
        ],
        if (variables.isNotEmpty) ...[
          hueco,
          TarjetaModulo(
            titulo: 'Partidas',
            icono: Icons.donut_large_outlined,
            child: Column(
              children: [
                for (final p in variables)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: MedidorPresupuesto(
                      key: ValueKey('medidor-${p.partida.id}'),
                      etiqueta: v.infoPartida(p.partida.id).nombre,
                      asignadoCentavos: p.disponible,
                      gastadoCentavos: p.gastado,
                      montosOcultos: ocultos,
                      ambarDesdePuntosBase:
                          v.planSemanal.parametros.umbrales.partidaAmbarDesde,
                      rojoArribaDePuntosBase:
                          v.planSemanal.parametros.umbrales.partidaRojoArribaDe,
                    ),
                  ),
              ],
            ),
          ),
        ],
        hueco,
        TarjetaModulo(
          titulo: 'Movimientos recientes',
          icono: Icons.receipt_long_outlined,
          accion: TextButton(
            key: const ValueKey('finanzas-ver-movimientos'),
            onPressed: () => context.go('${Rutas.finanzas}/movimientos'),
            child: const Text('Ver todos'),
          ),
          child: recientes.isEmpty
              ? const Text('Aún no hay movimientos en este libro.')
              : Column(
                  children: [
                    for (final m in recientes)
                      FilaMovimiento(movimiento: m, contexto: c),
                  ],
                ),
        ),
        hueco,
        OutlinedButton.icon(
          key: const ValueKey('finanzas-ver-reportes'),
          onPressed: () => context.go('${Rutas.finanzas}/reportes'),
          icon: const Icon(Icons.assessment_outlined),
          label: const Text('Reportes'),
        ),
        if (ref.watch(puedeVerFugasProvider)) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('finanzas-ver-deudas'),
                onPressed: () => context.go('${Rutas.finanzas}/deudas'),
                icon: const Icon(Icons.credit_card_outlined),
                label: const Text('Deudas'),
              ),
              OutlinedButton.icon(
                key: const ValueKey('finanzas-ver-fugas'),
                onPressed: () => context.go('${Rutas.finanzas}/fugas'),
                icon: const Icon(Icons.water_drop_outlined),
                label: const Text('Fugas'),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Movimientos del libro activo (teléfono): periodo, tira de totales por tipo
/// (tocar un total filtra la lista) y la lista con anular.
class PantallaMovimientosTelefono extends ConsumerWidget {
  const PantallaMovimientosTelefono({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => TemaModulo(
    modulo: Modulo.finanzas,
    child: MarcoPantalla(
      titulo: 'Movimientos',
      rutaAnterior: Rutas.finanzas,
      acciones: const [BotonMontos()],
      cuerpo: ConDatosFinanzas(
        builder: (context, c) => _MovimientosTelefono(contexto: c),
      ),
    ),
  );
}

class _MovimientosTelefono extends ConsumerStatefulWidget {
  const _MovimientosTelefono({required this.contexto});

  final ContextoFinanzas contexto;

  @override
  ConsumerState<_MovimientosTelefono> createState() =>
      _MovimientosTelefonoState();
}

class _MovimientosTelefonoState extends ConsumerState<_MovimientosTelefono> {
  RangoMovimientos _rango = RangoMovimientos.todo;
  TipoResumen? _tipo;

  @override
  Widget build(BuildContext context) {
    final c = widget.contexto;
    final vista = c.datos.vista(c.libroId);
    final periodo = _rango.periodo(c.hoy);
    final totales = totalesPorTipo(vista, periodo);
    final lista = [
      for (final m in movimientosDelLibro(c))
        if ((periodo == null || periodo.contiene(m.fecha)) &&
            (_tipo == null || tipoResumenDe(m, vista) == _tipo))
          m,
    ].take(100).toList();
    // Todo se desplaza junto: con letra grande el encabezado (periodos y
    // totales) ocupa mucho y no debe desbordar.
    return RefreshIndicator(
      onRefresh: () => ref.read(sincroniaFinanzasProvider).actualizarAhora(),
      child: CustomScrollView(
        key: const ValueKey('movimientos-lista'),
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: SelectorLibroFinanzas(contexto: c),
                ),
                const Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: MarcaMontosOcultos(),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: SingleChildScrollView(
                    key: const ValueKey('movimientos-periodos'),
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final r in RangoMovimientos.values) ...[
                          ChoiceChip(
                            key: ValueKey('movimientos-periodo-${r.name}'),
                            label: Text(r.etiqueta),
                            selected: _rango == r,
                            onSelected: (_) => setState(() => _rango = r),
                          ),
                          const SizedBox(width: 8),
                        ],
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: TiraTotales(
                    totales: totales,
                    enUnaFila: true,
                    seleccionado: _tipo,
                    alElegir: (t) => setState(() => _tipo = t),
                  ),
                ),
              ],
            ),
          ),
          if (lista.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: EstadoVacio(
                icono: Icons.receipt_long_outlined,
                mensaje: _tipo == null && _rango == RangoMovimientos.todo
                    ? 'Aún no hay movimientos en este libro.'
                    : 'Aún no hay movimientos en este periodo.',
              ),
            )
          else
            SliverList.builder(
              itemCount: lista.length,
              itemBuilder: (context, i) =>
                  FilaMovimiento(movimiento: lista[i], contexto: c),
            ),
        ],
      ),
    );
  }
}
