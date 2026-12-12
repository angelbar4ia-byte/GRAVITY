/// Pestaña **Armar** de Presupuesto (spec 5.2): los pasos en orden, cada uno
/// con su estado («Listo», «Falta», «Revisa»), su total y su botón; la cascada
/// fija a la derecha (arriba y plegable si no cabe); «Lo que falta» y
/// «Activar semana». El paso 3 (sobres de pagos grandes), Imprevistos y el
/// calendario llegan en la etapa 5: aquí son estados «Próximamente».
library;

import 'package:finanzas_dominio/finanzas_dominio.dart'
    hide Semaforo, formatearCentavos, TipoLibro, puntosBaseEnCien;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../diseno/diseno.dart';
import '../../estado/presupuesto_armar.dart';
import '../../estado/proveedores.dart';
import '../comunes.dart';
import 'dialogos_config.dart';
import 'marco_laptop.dart';
import 'presupuesto.dart' show puedeEditarPresupuesto;
import 'presupuesto_grupos.dart';

class PestanaArmar extends ConsumerStatefulWidget {
  const PestanaArmar({super.key, required this.contexto});

  final ContextoFinanzas contexto;

  @override
  ConsumerState<PestanaArmar> createState() => _PestanaArmarState();
}

class _PestanaArmarState extends ConsumerState<PestanaArmar> {
  /// Sobres como estaban antes de un cambio masivo (para «Deshacer»).
  List<Sobre>? _hechos;
  String? _textoHecho;
  bool _tocando = false;

  Future<void> _aplicar(
    String titulo,
    String mensaje,
    Future<List<Sobre>> Function() accion,
    String hecho,
  ) async {
    final ok = await confirmar(
      context,
      titulo: titulo,
      mensaje: mensaje,
      textoAccion: 'Aplicar',
    );
    if (!ok || !mounted) return;
    setState(() => _tocando = true);
    try {
      final antes = await accion();
      if (mounted) {
        setState(() {
          _hechos = antes;
          _textoHecho = hecho;
        });
      }
    } catch (e) {
      if (mounted) avisarError(context, e);
    } finally {
      if (mounted) setState(() => _tocando = false);
    }
  }

  Future<void> _deshacer() async {
    final antes = _hechos;
    if (antes == null) return;
    setState(() => _tocando = true);
    try {
      await ref.read(servicioFinanzasProvider).deshacerRecortes(antes);
      if (mounted) setState(() => _hechos = null);
    } catch (e) {
      if (mounted) avisarError(context, e);
    } finally {
      if (mounted) setState(() => _tocando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.contexto;
    final r = resumenDeArmar(c.datos, c.libroId, c.hoy);
    final editar = puedeEditarPresupuesto(c);
    final ocultos = ref.watch(montosOcultosProvider);
    final pasos = <Widget>[
      _PasoIngresos(contexto: c, resumen: r, editar: editar),
      _PasoCompromisos(contexto: c, resumen: r, editar: editar),
      _PasoProximamente(paso: r.paso(ClavePaso.sobres)),
      _PasoVariables(
        contexto: c,
        resumen: r,
        editar: editar,
        tocando: _tocando,
        hechos: _hechos,
        textoHecho: _textoHecho,
        alAplicar: _aplicar,
        alDeshacer: _deshacer,
      ),
      _PasoDeudas(contexto: c, resumen: r),
      _PasoRemanente(
        contexto: c,
        resumen: r,
        editar: editar,
        tocando: _tocando,
        hechos: _hechos,
        textoHecho: _textoHecho,
        alAplicar: _aplicar,
        alDeshacer: _deshacer,
      ),
      _Resumen(contexto: c, resumen: r, editar: editar),
    ];
    return LayoutBuilder(
      builder: (context, limites) {
        final grande = MediaQuery.textScalerOf(context).scale(1) > 1.3;
        final ancho = limites.maxWidth >= 1000 && !grande;
        final e = ValoresDiseno.de(context).espacio;
        if (ancho) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: ContenidoLaptop(children: pasos)),
              SizedBox(
                width: 360,
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(0, e, e * 3, e * 2),
                  child: _CascadaDelPlan(
                    key: const ValueKey('armar-cascada-fija'),
                    resumen: r,
                    ocultos: ocultos,
                  ),
                ),
              ),
            ],
          );
        }
        return ContenidoLaptop(
          children: [
            ExpansionTile(
              key: const ValueKey('armar-cascada-plegable'),
              initiallyExpanded: !grande,
              title: const Text('Tu cascada'),
              children: [
                _CascadaDelPlan(resumen: r, ocultos: ocultos),
              ],
            ),
            ...pasos,
          ],
        );
      },
    );
  }
}

// ------------------------------------------------------------- cascada

class _CascadaDelPlan extends StatelessWidget {
  const _CascadaDelPlan({super.key, required this.resumen, required this.ocultos});

  final ResumenDeArmar resumen;
  final bool ocultos;

  @override
  Widget build(BuildContext context) {
    final p = resumen.plan;
    return TarjetaModulo(
      titulo: 'Cascada · ${textoSemana(resumen.semana)}',
      icono: Icons.waterfall_chart,
      child: p.ingreso <= 0
          ? const Text(
              'Agrega un ingreso para ver tu plan.',
              key: ValueKey('armar-cascada-vacia'),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GadgetCascada(
                  montosOcultos: ocultos,
                  escalones: [
                    EscalonCascada(
                      etiqueta: 'Ingreso',
                      planeadoCentavos: p.ingreso,
                    ),
                    EscalonCascada(
                      etiqueta: '− Presupuesto',
                      planeadoCentavos: p.presupuesto,
                    ),
                    EscalonCascada(
                      etiqueta: '− Deuda',
                      planeadoCentavos: p.deudaPlaneada,
                    ),
                    EscalonCascada(
                      etiqueta: '= Remanente',
                      planeadoCentavos: p.remanente,
                      tono: tonoDe(p.semaforoDelRemanente),
                    ),
                  ],
                ),
                DatoConMonto('Techo de presupuesto', p.techo),
                DatoConMonto('Meta de remanente', p.metaRemanente),
                if (!p.dentroDelTecho)
                  Wrap(
                    key: const ValueKey('armar-pasa-del-techo'),
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Icon(Icons.warning_amber_rounded, size: 18),
                      const Text(' Pasa del techo por '),
                      Monto(p.presupuesto - p.techo),
                    ],
                  ),
              ],
            ),
    );
  }
}

// ---------------------------------------------------------- tarjeta de paso

class _ChipDePaso extends StatelessWidget {
  const _ChipDePaso(this.paso);

  final PasoDeArmar paso;

  @override
  Widget build(BuildContext context) {
    final (icono, estado) = switch (paso.estado) {
      EstadoDePaso.listo => (Icons.check_circle_outline, EstadoSemaforo.verde),
      EstadoDePaso.falta => (Icons.error_outline, EstadoSemaforo.rojo),
      EstadoDePaso.revisa => (
        Icons.warning_amber_rounded,
        EstadoSemaforo.ambar,
      ),
      EstadoDePaso.proximamente => (Icons.schedule, EstadoSemaforo.ambar),
    };
    final v = ValoresDiseno.de(context);
    final color = paso.estado == EstadoDePaso.proximamente
        ? v.textoTenue
        : estado.color(v);
    return Row(
      key: ValueKey('armar-chip-${paso.clave.name}'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icono, size: 18, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            paso.estado.texto,
            style: TextStyle(color: color, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

class _TarjetaPaso extends StatelessWidget {
  const _TarjetaPaso({
    required this.paso,
    required this.hijos,
    this.total,
    this.etiquetaTotal,
  });

  final PasoDeArmar paso;
  final List<Widget> hijos;
  final int? total;
  final String? etiquetaTotal;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: paso.etiquetaSemantica,
    child: TarjetaModulo(
      key: ValueKey('armar-paso-${paso.clave.name}'),
      titulo: '${paso.clave.numero}. ${paso.clave.titulo}',
      accion: _ChipDePaso(paso),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (total != null)
            DatoConMonto(etiquetaTotal ?? 'Por semana', total!),
          if (paso.nota != null && paso.estado != EstadoDePaso.listo)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                paso.nota!,
                key: ValueKey('armar-nota-${paso.clave.name}'),
              ),
            ),
          ...hijos,
        ],
      ),
    ),
  );
}

ButtonStyle get _min48 =>
    TextButton.styleFrom(minimumSize: const Size(48, 48));

class _PasoProximamente extends StatelessWidget {
  const _PasoProximamente({required this.paso});

  final PasoDeArmar paso;

  @override
  Widget build(BuildContext context) => _TarjetaPaso(
    paso: paso,
    hijos: const [
      Text(
        'Próximamente: predial, refrendo y seguros anuales se apartan semana a '
        'semana. Mientras tanto, tus reservas siguen en Compromisos fijos.',
        key: ValueKey('armar-sobres-proximamente'),
      ),
    ],
  );
}

// ------------------------------------------------------------ 1. ingresos

class _PasoIngresos extends StatelessWidget {
  const _PasoIngresos({
    required this.contexto,
    required this.resumen,
    required this.editar,
  });

  final ContextoFinanzas contexto;
  final ResumenDeArmar resumen;
  final bool editar;

  @override
  Widget build(BuildContext context) {
    final c = contexto;
    final ingresos = ingresosVigentes(c.datos, c.libroId, c.hoy);
    final mes = presupuestoDelMesDeLibro(
      c.datos,
      c.libroId,
      c.hoy.anio,
      c.hoy.mes,
      c.hoy,
    );
    return _TarjetaPaso(
      paso: resumen.paso(ClavePaso.ingresos),
      total: resumen.plan.ingreso,
      etiquetaTotal: 'Ingreso por semana',
      hijos: [
        if (ingresos.isNotEmpty)
          DatoConMonto(
            'Ingreso del mes (calendario real, ${nombreDelMes(c.hoy.mes)})',
            mes.ingreso,
          ),
        for (final i in ingresos)
          Padding(
            key: ValueKey('armar-ingreso-${i.id}'),
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(i.nombre),
                    Text('· ${nombreCerteza(i.certeza)}'),
                    Monto(
                      i.planEn(resumen.semana)?.equivalente.semanal ?? 0,
                    ),
                    const Text('por semana'),
                  ],
                ),
                Builder(
                  builder: (_) {
                    final proximos = i
                        .pagosEntre(
                          c.hoy,
                          c.hoy.sumarDias(70),
                          c.datos.calendario,
                        )
                        .take(2)
                        .map((p) => textoFecha(p.$1.ajustada))
                        .join(' · ');
                    return proximos.isEmpty
                        ? const SizedBox.shrink()
                        : Text('Próximas fechas: $proximos');
                  },
                ),
                if (editar)
                  Wrap(
                    spacing: 4,
                    children: [
                      if (i.vigenciaActual != null)
                        TextButton(
                          key: ValueKey('armar-ingreso-neto-${i.id}'),
                          style: _min48,
                          onPressed: () => showDialog<void>(
                            context: context,
                            builder: (_) =>
                                DialogoCambiarNeto(ingreso: i, hoy: c.hoy),
                          ),
                          child: const Text('Cambiar neto'),
                        ),
                      TextButton(
                        key: ValueKey('armar-ingreso-editar-${i.id}'),
                        style: _min48,
                        onPressed: () => showDialog<void>(
                          context: context,
                          builder: (_) =>
                              DialogoEditarIngreso(contexto: c, ingreso: i),
                        ),
                        child: const Text('Editar'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        if (ingresos.isEmpty) const Text('Agrega al menos un ingreso.'),
        if (editar)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton.icon(
              key: const ValueKey('armar-ingreso-nuevo'),
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => DialogoIngreso(contexto: c),
              ),
              icon: const Icon(Icons.add),
              label: const Text('Nuevo ingreso'),
            ),
          ),
      ],
    );
  }
}

// -------------------------------------------------------- 2. compromisos

class _PasoCompromisos extends ConsumerWidget {
  const _PasoCompromisos({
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
    final vigentes = compromisosVigentes(c.datos, c.libroId, c.hoy);
    final semanal = {
      for (final r in resumen.plan.partidas)
        if (r.origen.tipo != TipoPartida.variable) r.origen.id: r.semanal,
    };
    final grupos = totalesPorGrupo(
      vigentes,
      semanalPorId: semanal,
      mes: (anio: c.hoy.anio, mes: c.hoy.mes),
      inhabiles: c.datos.calendario,
    );
    final total = grupos.fold(0, (t, g) => t + g.semanal);
    final arbol = c.datos.arbol;
    final sugeridos = <(Compromiso, GrupoCompromiso)>[
      for (final x in vigentes)
        if (x.grupo == GrupoCompromiso.otro)
          if (grupoSugeridoParaCategoria(
                x.categoriaId == null ? null : arbol.porId(x.categoriaId)?.nombre,
              )
              case final g?)
            (x, g),
    ];
    return _TarjetaPaso(
      paso: resumen.paso(ClavePaso.compromisos),
      total: total,
      etiquetaTotal: 'Compromisos por semana',
      hijos: [
        GruposDeCompromisos(
          grupos: grupos,
          mes: nombreDelMes(c.hoy.mes),
          alEditar: editar
              ? (x) => showDialog<void>(
                  context: context,
                  builder: (_) => DialogoCompromiso(contexto: c, compromiso: x),
                )
              : null,
        ),
        if (editar && sugeridos.isNotEmpty) ...[
          const EtiquetaPanel('Sugerencias de grupo'),
          for (final (x, g) in sugeridos)
            Wrap(
              key: ValueKey('armar-sugerencia-${x.id}'),
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Text('${x.nombre} → ${g.etiqueta}'),
                TextButton(
                  key: ValueKey('armar-sugerencia-usar-${x.id}'),
                  style: _min48,
                  onPressed: () => intentar(
                    context,
                    () => ref
                        .read(servicioFinanzasProvider)
                        .editarCompromiso(x.copiar(grupo: g)),
                  ),
                  child: const Text('Usar'),
                ),
              ],
            ),
        ],
        if (editar)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton.icon(
              key: const ValueKey('armar-compromiso-nuevo'),
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => DialogoCompromiso(contexto: c),
              ),
              icon: const Icon(Icons.add),
              label: const Text('Nuevo compromiso'),
            ),
          ),
      ],
    );
  }
}

// ------------------------------------------------------------ 4. variables

typedef _AlAplicar =
    Future<void> Function(
      String titulo,
      String mensaje,
      Future<List<Sobre>> Function() accion,
      String hecho,
    );

class _PasoVariables extends ConsumerWidget {
  const _PasoVariables({
    required this.contexto,
    required this.resumen,
    required this.editar,
    required this.tocando,
    required this.hechos,
    required this.textoHecho,
    required this.alAplicar,
    required this.alDeshacer,
  });

  final ContextoFinanzas contexto;
  final ResumenDeArmar resumen;
  final bool editar;
  final bool tocando;
  final List<Sobre>? hechos;
  final String? textoHecho;
  final _AlAplicar alAplicar;
  final Future<void> Function() alDeshacer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = contexto;
    final v = resumen.vista;
    final sobres = {for (final s in c.datos.sobresDe(c.libroId)) s.id: s};
    final partidas = [
      for (final p in v.real.partidas)
        if (p.partida.tipo == TipoPartida.variable) p,
    ]..sort((a, b) {
        final ia = a.partida.esImprevistos ? 0 : 1;
        final ib = b.partida.esImprevistos ? 0 : 1;
        return ia != ib
            ? ia.compareTo(ib)
            : a.partida.nombre.compareTo(b.partida.nombre);
      });
    final totalVariables = partidas.fold(0, (t, p) => t + p.asignado);
    // «Sugerir hasta el techo»: reparte lo que queda sin tocar Imprevistos.
    final plan = resumen.plan;
    final fijos = plan.partidas
        .where((r) => r.origen.tipo != TipoPartida.variable)
        .fold(0, (t, r) => t + r.semanal);
    final imprevistos = plan.partidas
        .where((r) => r.origen.esImprevistos)
        .fold(0, (t, r) => t + r.semanal);
    final ajustables = [
      for (final r in plan.partidas)
        if (r.origen.tipo == TipoPartida.variable && !r.origen.esImprevistos)
          r,
    ];
    final paraSobres = plan.techo - fijos - imprevistos;
    Map<String, int>? propuesta;
    if (ajustables.isNotEmpty && paraSobres > 0 && plan.ingreso > 0) {
      final pesos = [
        for (final r in ajustables) r.semanal == 0 ? 1 : r.semanal,
      ];
      final suma = pesos.fold(0, (t, x) => t + x);
      final partes = repartirConMayorResto([
        for (final p in pesos) p * paraSobres,
      ], suma);
      propuesta = {
        for (var i = 0; i < ajustables.length; i++)
          ajustables[i].origen.id: partes[i],
      };
    }
    return _TarjetaPaso(
      paso: resumen.paso(ClavePaso.variables),
      total: totalVariables,
      hijos: [
        for (final p in partidas)
          _FilaVariable(
            key: ValueKey('armar-variable-${p.partida.id}'),
            nombre: p.partida.nombre,
            esImprevistos: p.partida.esImprevistos,
            disponible: p.disponible,
            gastado: p.gastado,
            sobre: sobres[p.partida.id],
            editar: editar,
            alEditar: sobres[p.partida.id] == null
                ? null
                : () => showDialog<void>(
                    context: context,
                    builder: (_) => DialogoSobre(
                      contexto: c,
                      sobre: sobres[p.partida.id],
                    ),
                  ),
          ),
        if (!partidas.any((p) => p.partida.esImprevistos))
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 4),
            child: Text(
              'Imprevistos (un colchón para lo que no esperabas): '
              'próximamente.',
              key: ValueKey('armar-imprevistos-proximamente'),
            ),
          ),
        if (editar)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                key: const ValueKey('armar-sobre-nuevo'),
                style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => DialogoSobre(contexto: c),
                ),
                icon: const Icon(Icons.add),
                label: const Text('Nueva partida'),
              ),
              if (propuesta != null)
                OutlinedButton(
                  key: const ValueKey('armar-sugerir-techo'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: tocando
                      ? null
                      : () => alAplicar(
                          'Sugerir hasta el techo',
                          'Se reparte lo que queda hasta el techo entre '
                              '${ajustables.length} '
                              '${ajustables.length == 1 ? 'partida' : 'partidas'} '
                              '(Imprevistos no se toca). Podrás deshacerlo.',
                          () => ref
                              .read(servicioFinanzasProvider)
                              .cambiarMontosDeSobres(c.libroId, propuesta!),
                          'Partidas ajustadas hasta el techo.',
                        ),
                  child: const Text('Sugerir hasta el techo'),
                ),
            ],
          ),
        if (hechos != null && hechos!.isNotEmpty)
          _Deshacer(
            texto: textoHecho ?? 'Cambio aplicado.',
            tocando: tocando,
            alDeshacer: alDeshacer,
          ),
      ],
    );
  }
}

class _Deshacer extends StatelessWidget {
  const _Deshacer({
    required this.texto,
    required this.tocando,
    required this.alDeshacer,
  });

  final String texto;
  final bool tocando;
  final Future<void> Function() alDeshacer;

  @override
  Widget build(BuildContext context) => Wrap(
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 8,
    children: [
      Text(texto, key: const ValueKey('armar-hecho')),
      TextButton(
        key: const ValueKey('armar-deshacer'),
        style: _min48,
        onPressed: tocando ? null : alDeshacer,
        child: const Text('Deshacer'),
      ),
    ],
  );
}

class _FilaVariable extends StatelessWidget {
  const _FilaVariable({
    super.key,
    required this.nombre,
    required this.esImprevistos,
    required this.disponible,
    required this.gastado,
    required this.sobre,
    required this.editar,
    required this.alEditar,
  });

  final String nombre;
  final bool esImprevistos;
  final int disponible;
  final int gastado;
  final Sobre? sobre;
  final bool editar;
  final VoidCallback? alEditar;

  @override
  Widget build(BuildContext context) {
    final uso = UsoPresupuesto(
      asignadoCentavos: disponible,
      gastadoCentavos: gastado,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(nombre, style: Theme.of(context).textTheme.titleSmall),
              if (esImprevistos)
                const Chip(
                  label: Text('Imprevistos'),
                  visualDensity: VisualDensity.compact,
                ),
              if (sobre?.protegida ?? false) const Text('· protegida'),
              if (sobre != null) Text('· ${nombrePrioridad(sobre!.prioridad)}'),
            ],
          ),
          Wrap(
            spacing: 16,
            children: [
              DatoConMonto('Asignado', disponible),
              DatoConMonto('Gastado', gastado),
              if (sobre != null && sobre!.pisoMinimo > 0)
                DatoConMonto('Piso', sobre!.pisoMinimo),
            ],
          ),
          Semaforo(
            estado: uso.estado,
            conIcono: true,
            etiqueta: '${uso.textoEstado} · ${uso.textoPorcentaje}',
          ),
          if (esImprevistos)
            const Text(
              'Lo que no se gasta vuelve al remanente.',
            ),
          if (editar && alEditar != null)
            TextButton(
              key: ValueKey('armar-editar-${sobre?.id}'),
              style: _min48,
              onPressed: alEditar,
              child: const Text('Editar'),
            ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------- 5. deudas

class _PasoDeudas extends StatelessWidget {
  const _PasoDeudas({required this.contexto, required this.resumen});

  final ContextoFinanzas contexto;
  final ResumenDeArmar resumen;

  @override
  Widget build(BuildContext context) {
    final c = contexto;
    final deudas = [
      for (final d in c.datos.deudasDe(c.libroId))
        if (d.activa) d,
    ];
    final orden = ordenDeAbonoExtra([
      for (final d in deudas) d.plan(saldo: saldoDeDeuda(c.datos, d)),
    ]);
    return _TarjetaPaso(
      paso: resumen.paso(ClavePaso.deudas),
      total: resumen.plan.deudaPlaneada,
      etiquetaTotal: 'Abonos por semana',
      hijos: [
        if (deudas.isEmpty) const Text('Sin deudas en este libro.'),
        for (final d in deudas)
          Padding(
            key: ValueKey('armar-deuda-${d.id}'),
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(d.nombre),
                const Text('abono'),
                Monto(d.abono),
                const Text('mínimo'),
                Monto(d.minimo),
                if (d.abono < d.minimo)
                  const Wrap(
                    children: [
                      Icon(Icons.warning_amber_rounded, size: 16),
                      Text(' Abono por debajo del mínimo'),
                    ],
                  ),
              ],
            ),
          ),
        if (orden.isNotEmpty)
          Text(
            'Orden del abono extra: ${orden.map((x) => x.nombre).join(' → ')}',
            key: const ValueKey('armar-orden-extra'),
          ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton(
            key: const ValueKey('armar-ir-deudas'),
            style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => context.go(SeccionFinanzas.deudas.ruta),
            child: const Text('Abrir deudas'),
          ),
        ),
      ],
    );
  }
}

// -------------------------------------------------------- 6. remanente

class _PasoRemanente extends ConsumerWidget {
  const _PasoRemanente({
    required this.contexto,
    required this.resumen,
    required this.editar,
    required this.tocando,
    required this.hechos,
    required this.textoHecho,
    required this.alAplicar,
    required this.alDeshacer,
  });

  final ContextoFinanzas contexto;
  final ResumenDeArmar resumen;
  final bool editar;
  final bool tocando;
  final List<Sobre>? hechos;
  final String? textoHecho;
  final _AlAplicar alAplicar;
  final Future<void> Function() alDeshacer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = contexto;
    final p = resumen.plan;
    final exceso = p.presupuesto - p.techo;
    final propuesta = p.ingreso > 0 && exceso > 0
        ? proponerRecortes(exceso, [
            for (final r in p.partidas)
              (partida: r.origen, disponible: r.semanal, gastado: 0),
          ])
        : null;
    final aplicables = propuesta == null
        ? null
        : recortesAplicables(propuesta, c.datos.sobresDe(c.libroId));
    return _TarjetaPaso(
      paso: resumen.paso(ClavePaso.remanente),
      hijos: [
        if (p.ingreso <= 0)
          const Text('Agrega un ingreso para ver tu plan.')
        else ...[
          DatoConMonto('Remanente planeado', p.remanente, signo: true),
          DatoConMonto('Meta de remanente', p.metaRemanente),
          DatoConMonto('Techo de presupuesto', p.techo),
          Text(
            'Remanente ${formatearPuntosBase(p.tasaRemanentePuntosBase)} '
            '(meta ${formatearPuntosBase(p.parametros.metaRemanentePuntosBase, decimales: 0)}). '
            'Primero se paga deuda y después se ahorra.',
          ),
          if (exceso > 0)
            Wrap(
              key: const ValueKey('armar-paso-pasa-del-techo'),
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Icon(Icons.warning_amber_rounded, size: 18),
                const Text(' El presupuesto pasa del techo por '),
                Monto(exceso),
              ],
            ),
          if (propuesta != null) ...[
            const SizedBox(height: 8),
            const EtiquetaPanel('Recortes propuestos'),
            for (final r in propuesta.recortes)
              Wrap(
                spacing: 8,
                children: [Text(r.partida.nombre), Monto(r.monto)],
              ),
            if (propuesta.faltante > 0)
              Wrap(
                spacing: 8,
                children: [
                  const Text('Falta cubrir sin tocar lo protegido:'),
                  Monto(propuesta.faltante),
                ],
              ),
            if (aplicables != null && aplicables.aMano.isNotEmpty)
              const Text(
                'Lo que no es una partida variable se decide a mano en '
                'Compromisos fijos.',
              ),
            if (editar && aplicables != null && aplicables.hayQueAplicar)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: FilledButton(
                  key: const ValueKey('armar-aplicar-recortes'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: tocando
                      ? null
                      : () => alAplicar(
                          'Aplicar recortes',
                          'Se baja el monto semanal de '
                              '${aplicables.cambios.length} '
                              '${aplicables.cambios.length == 1 ? 'partida' : 'partidas'} '
                              '(lo protegido, Imprevistos y los pisos '
                              'mínimos no se tocan). Podrás deshacerlo.',
                          () => ref
                              .read(servicioFinanzasProvider)
                              .aplicarRecortes(c.libroId, aplicables),
                          'Recortes aplicados.',
                        ),
                  child: const Text('Aplicar recortes'),
                ),
              ),
          ],
          if (hechos != null && hechos!.isNotEmpty)
            _Deshacer(
              texto: textoHecho ?? 'Cambio aplicado.',
              tocando: tocando,
              alDeshacer: alDeshacer,
            ),
        ],
      ],
    );
  }
}

// ------------------------------------------------------------- resumen

class _Resumen extends ConsumerWidget {
  const _Resumen({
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
    final servicio = ref.read(servicioFinanzasProvider);
    final cerrada = resumen.vista.estado == EstadoSemana.cerrada;
    return TarjetaModulo(
      key: const ValueKey('armar-resumen'),
      titulo: 'Resumen y lo que falta',
      icono: Icons.checklist_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (resumen.faltas.isEmpty)
            const Text(
              'Todo en orden: no falta nada.',
              key: ValueKey('armar-nada-falta'),
            )
          else
            for (final f in resumen.faltas)
              Padding(
                key: ValueKey('armar-falta-${f.clave}'),
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  children: [
                    const Icon(Icons.radio_button_unchecked, size: 16),
                    Text(f.texto),
                    if (f.monto != null) Monto(f.monto!),
                  ],
                ),
              ),
          const SizedBox(height: 8),
          if (resumen.semanaActivada)
            Text(
              cerrada
                  ? 'La semana está cerrada: se ve, no se cambia.'
                  : 'La semana ya está activada.',
              key: const ValueKey('armar-semana-activada'),
            )
          else if (editar)
            FilledButton.icon(
              key: const ValueKey('armar-activar'),
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: resumen.sePuedeActivar
                  ? () async {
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
                    }
                  : null,
              icon: const Icon(Icons.play_arrow),
              label: const Text('Activar semana'),
            ),
        ],
      ),
    );
  }
}
