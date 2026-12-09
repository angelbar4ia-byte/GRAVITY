/// Conciliar una tarjeta con su estado de cuenta (Fase 8, E2 y E3).
///
/// - **Laptop:** lista «sin revisar» con casillas y el botón «Todo lo demás sí
///   sale», agregar un movimiento que aún no sale, resolver las alertas.
/// - **Teléfono:** solo lectura de lo que no sale, con **Anular** (para quitar
///   un error al momento). Nada de conciliar ni rectificar en el teléfono.
/// - Los montos se ocultan con el interruptor de privacidad (`Monto`); el estado
///   se dice con texto, no solo con color.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart'
    show
        Deuda,
        EstadoConciliacion,
        Fecha,
        SituacionDeMovimiento,
        TipoComparable,
        confiabilidadDelCorte,
        disponibleDelLibroAlCorte,
        motivosSugeridosDeAnulacion,
        periodoDesdeDelCorte;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../casos_uso/servicio_conciliacion.dart' show ResumenConciliacion;
import '../../estado/proveedores.dart';
import '../../estado/proveedores_conciliacion.dart';
import '../comunes.dart';
import 'dialogo_movimiento_pendiente.dart';
import 'dialogo_resolver.dart';

/// Abre la conciliación de la tarjeta [deudaId].
Future<void> abrirConciliacion(
  BuildContext context, {
  required String deudaId,
  required bool telefono,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    builder: (_) => VistaConciliacion(deudaId: deudaId, telefono: telefono),
  ),
);

class VistaConciliacion extends ConsumerStatefulWidget {
  const VistaConciliacion({
    super.key,
    required this.deudaId,
    required this.telefono,
  });

  final String deudaId;
  final bool telefono;

  @override
  ConsumerState<VistaConciliacion> createState() => _VistaState();
}

class _VistaState extends ConsumerState<VistaConciliacion> {
  final Set<String> _noSalen = {};
  Fecha? _desde;
  bool _ocupado = false;

  Future<void> _conciliar(Fecha corte) async {
    setState(() => _ocupado = true);
    try {
      await ref
          .read(servicioConciliacionProvider)
          .conciliarManual(
            deudaId: widget.deudaId,
            corte: corte,
            noSalen: _noSalen,
            desdeManual: _desde,
          );
      if (mounted) {
        setState(_noSalen.clear);
        avisar(context, 'Listo: lo demás quedó como «sale en el estado».');
      }
    } catch (e) {
      if (mounted) avisarError(context, e);
    }
    if (mounted) setState(() => _ocupado = false);
  }

  Future<void> _anular(SituacionDeMovimiento s) async {
    final motivo = TextEditingController(
      text: motivosSugeridosDeAnulacion.first,
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Anular este movimiento'),
        content: TextField(
          key: const ValueKey('anular-motivo'),
          controller: motivo,
          maxLength: 200,
          decoration: const InputDecoration(
            labelText: 'Motivo de la anulación',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const ValueKey('anular-confirmar'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Anular'),
          ),
        ],
      ),
    );
    final texto = motivo.text;
    motivo.dispose();
    if (ok != true || !mounted) return;
    try {
      await ref
          .read(servicioFinanzasProvider)
          .anular(s.movimientoId, motivo: texto);
    } catch (e) {
      if (mounted) avisarError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = ref.watch(contextoFinanzasProvider).value;
    final servicio = ref.watch(servicioConciliacionProvider);
    final titulo = AppBar(title: const Text('Conciliar con el estado'));
    if (c == null || !servicio.puedeVer(widget.deudaId)) {
      return Scaffold(
        appBar: titulo,
        body: const Center(child: Text('No tienes acceso a esta tarjeta.')),
      );
    }
    final resumen = servicio.resumen(widget.deudaId);
    final corte = resumen.panorama.ultimoCorte?.fechaCorte;
    if (corte == null) {
      return Scaffold(
        appBar: titulo,
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Text('Primero captura el estado de cuenta de la tarjeta.'),
          ),
        ),
      );
    }
    final editar = !widget.telefono && resumen.puedeConciliar;
    final anular = resumen.puedeConciliar;
    final periodo = periodoDesdeDelCorte(
      c.datos,
      widget.deudaId,
      corte,
      desdeManual: _desde,
    );
    final lista = servicio.listaManual(
      widget.deudaId,
      corte,
      desdeManual: _desde,
    );
    final enEspera = resumen.panorama.de(EstadoConciliacion.enEspera);
    final porRevisar = [
      ...resumen.panorama.de(EstadoConciliacion.fuera),
      ...resumen.panorama.de(EstadoConciliacion.porRevisar),
    ];
    final confianza = confiabilidadDelCorte(c.datos, widget.deudaId, corte);
    return Scaffold(
      appBar: AppBar(title: Text('Conciliar · ${resumen.deuda.titulo}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Corte del ${textoFecha(corte)}. Esto es una referencia: no '
            'cambia lo disponible para comprar.',
            key: const ValueKey('conc-intro'),
          ),
          const SizedBox(height: 8),
          if (!confianza.confiable)
            Container(
              key: const ValueKey('conc-no-confiable'),
              padding: const EdgeInsets.all(8),
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                border: Border.all(color: Theme.of(context).colorScheme.error),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'La comparación no parece confiable este corte: casi todo '
                'quedó fuera. Revisa si capturaste el corte y el periodo '
                'correctos antes de tocar los movimientos.',
              ),
            ),
          _Diferencia(resumen: resumen, deuda: resumen.deuda, corte: corte),
          _Seccion(
            clave: 'conc-en-espera',
            titulo: 'Pendientes de aparecer',
            vacio: 'No hay movimientos esperando aparecer.',
            filas: [
              for (final s in enEspera)
                _FilaMovimiento(
                  situacion: s,
                  accion: anular
                      ? TextButton(
                          key: ValueKey('anular-${s.movimientoId}'),
                          onPressed: () => _anular(s),
                          child: const Text('Anular'),
                        )
                      : null,
                ),
            ],
          ),
          _Seccion(
            clave: 'conc-por-revisar',
            titulo: 'Por revisar',
            vacio: 'Nada por revisar.',
            filas: [
              for (final s in porRevisar)
                _FilaMovimiento(
                  situacion: s,
                  accion: editar
                      ? TextButton(
                          key: ValueKey('resolver-${s.movimientoId}'),
                          onPressed: () => showDialog<void>(
                            context: context,
                            builder: (_) => DialogoResolverAlerta(
                              deuda: resumen.deuda,
                              situacion: s,
                            ),
                          ),
                          child: const Text('Resolver'),
                        )
                      : anular
                      ? TextButton(
                          key: ValueKey('anular-${s.movimientoId}'),
                          onPressed: () => _anular(s),
                          child: const Text('Anular'),
                        )
                      : null,
                ),
            ],
          ),
          if (editar) ...[
            const Divider(),
            Text('Sin revisar', style: Theme.of(context).textTheme.titleMedium),
            if (periodo == null)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Es el primer estado de esta tarjeta: dime desde cuándo '
                    'empieza su periodo.',
                  ),
                  OutlinedButton(
                    key: const ValueKey('conc-desde'),
                    onPressed: () async {
                      final f = await elegirFecha(
                        context,
                        corte.sumarDias(-30),
                      );
                      if (f != null) setState(() => _desde = f);
                    },
                    child: const Text('Elegir fecha de inicio'),
                  ),
                ],
              )
            else if (lista.isEmpty)
              const Text(
                'No hay movimientos sin revisar.',
                key: ValueKey('conc-lista-vacia'),
              )
            else ...[
              const Text(
                'Marca lo que NO sale en el estado. Lo demás sí sale.',
              ),
              for (final s in lista)
                CheckboxListTile(
                  key: ValueKey('nosale-${s.movimientoId}'),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                  value: _noSalen.contains(s.movimientoId),
                  onChanged: _ocupado
                      ? null
                      : (v) => setState(() {
                          if (v ?? false) {
                            _noSalen.add(s.movimientoId);
                          } else {
                            _noSalen.remove(s.movimientoId);
                          }
                        }),
                  title: _TextoMovimiento(s),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton(
                  key: const ValueKey('conc-todo-lo-demas'),
                  onPressed: _ocupado ? null : () => _conciliar(corte),
                  child: const Text('Todo lo demás sí sale'),
                ),
              ),
            ],
            const Divider(),
            OutlinedButton(
              key: const ValueKey('conc-agregar-pendiente'),
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => DialogoMovimientoPendiente(
                  deuda: resumen.deuda,
                  corte: corte,
                ),
              ),
              child: const Text(
                'Agregar un movimiento que aún no sale en este estado',
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Δ = límite disponible del estado − disponible del libro al corte, y lo que
/// la explica (lo que registraste y el estado aún no trae).
class _Diferencia extends StatelessWidget {
  const _Diferencia({
    required this.resumen,
    required this.deuda,
    required this.corte,
  });

  final ResumenConciliacion resumen;
  final Deuda deuda;
  final Fecha corte;

  @override
  Widget build(BuildContext context) => Consumer(
    builder: (context, ref, _) {
      final c = ref.watch(contextoFinanzasProvider).value;
      final lde = resumen.ultimoEstado?.limiteDisponible;
      if (c == null || lde == null) return const SizedBox.shrink();
      final libro = disponibleDelLibroAlCorte(c.datos, deuda.id, corte);
      if (libro == null) return const SizedBox.shrink();
      var noSale = 0;
      for (final s in resumen.panorama.de(EstadoConciliacion.enEspera)) {
        if (s.comparable.fecha.despuesDe(corte)) continue;
        noSale += s.comparable.efecto;
      }
      final delta = lde - libro;
      final residuo = delta - noSale;
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
          key: const ValueKey('conc-diferencia'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DatoConMonto('Diferencia con tu libro', delta, signo: true),
            DatoConMonto('Explicada por lo que aún no sale', noSale),
            DatoConMonto('Sin explicar', residuo, signo: true),
          ],
        ),
      );
    },
  );
}

class _Seccion extends StatelessWidget {
  const _Seccion({
    required this.clave,
    required this.titulo,
    required this.vacio,
    required this.filas,
  });

  final String clave;
  final String titulo;
  final String vacio;
  final List<Widget> filas;

  @override
  Widget build(BuildContext context) => Column(
    key: ValueKey(clave),
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(titulo, style: Theme.of(context).textTheme.titleMedium),
      ),
      if (filas.isEmpty) Text(vacio) else ...filas,
    ],
  );
}

class _TextoMovimiento extends StatelessWidget {
  const _TextoMovimiento(this.s);

  final SituacionDeMovimiento s;

  @override
  Widget build(BuildContext context) {
    final m = s.comparable;
    final nombre = (m.comercio ?? '').trim().isEmpty
        ? (m.tipo == TipoComparable.compra ? 'Compra' : 'Abono')
        : m.comercio!;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [Text('${textoFecha(m.fecha)} · $nombre'), Monto(m.monto)],
    );
  }
}

class _FilaMovimiento extends StatelessWidget {
  const _FilaMovimiento({required this.situacion, this.accion});

  final SituacionDeMovimiento situacion;
  final Widget? accion;

  @override
  Widget build(BuildContext context) => Padding(
    key: ValueKey('mov-${situacion.movimientoId}'),
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        _TextoMovimiento(situacion),
        Text('(${situacion.estado.etiqueta})'),
        ?accion,
      ],
    ),
  );
}
