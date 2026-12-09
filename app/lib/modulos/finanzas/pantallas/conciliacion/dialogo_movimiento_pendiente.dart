/// «Agregar un movimiento que aún no sale en este estado» (Fase 8, E2): una
/// compra ya hecha que el banco todavía no refleja. Pasa por el límite de la
/// tarjeta (D35) **sin excepción** (P-C1): si no cabe, no se crea nada.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart'
    show Deuda, Fecha, TipoLibro;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../casos_uso/servicio_finanzas.dart' show LineaGasto;
import '../../estado/proveedores.dart';
import '../../estado/proveedores_conciliacion.dart';
import '../comunes.dart';
import '../fase2/dialogos_fase2.dart' show FormaDialogo;

class DialogoMovimientoPendiente extends ConsumerStatefulWidget {
  const DialogoMovimientoPendiente({
    super.key,
    required this.deuda,
    required this.corte,
  });

  final Deuda deuda;
  final Fecha corte;

  @override
  ConsumerState<DialogoMovimientoPendiente> createState() => _PendienteState();
}

class _PendienteState extends ConsumerState<DialogoMovimientoPendiente> {
  final _forma = GlobalKey<FormState>();
  final _monto = TextEditingController();
  final _comercio = TextEditingController();
  final _motivo = TextEditingController();
  late Fecha _fecha;

  @override
  void initState() {
    super.initState();
    _fecha = ref.read(hoyFinanzasProvider);
  }

  @override
  void dispose() {
    _monto.dispose();
    _comercio.dispose();
    _motivo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = ref.watch(contextoFinanzasProvider).value;
    final libro = c?.datos.libro(widget.deuda.libroId);
    final representado = libro?.tipo == TipoLibro.representado;
    return FormaDialogo(
      titulo: 'Movimiento que aún no sale',
      necesitaSenal: true,
      forma: _forma,
      campos: [
        Text(
          'Una compra ya hecha que el banco todavía no refleja. Cuenta contra '
          'el límite de la tarjeta como cualquier compra.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        KeyedSubtree(
          key: const ValueKey('pend-monto'),
          child: CampoMonto(controlador: _monto, etiqueta: 'Monto'),
        ),
        OutlinedButton(
          key: const ValueKey('pend-fecha'),
          onPressed: () async {
            final f = await elegirFecha(context, _fecha);
            if (f != null) setState(() => _fecha = f);
          },
          child: Text('Fecha: ${textoFecha(_fecha)}'),
        ),
        TextField(
          key: const ValueKey('pend-comercio'),
          controller: _comercio,
          maxLength: 60,
          decoration: const InputDecoration(labelText: 'Comercio (opcional)'),
        ),
        if (representado)
          TextField(
            key: const ValueKey('pend-motivo'),
            controller: _motivo,
            maxLength: 200,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Motivo (obligatorio)',
              errorText: errorDeMotivo(_motivo.text),
              errorMaxLines: 3,
            ),
          ),
      ],
      alGuardar: () async {
        await ref
            .read(servicioConciliacionProvider)
            .agregarMovimientoQueAunNoSale(
              deudaId: widget.deuda.id,
              corte: widget.corte,
              lineas: [LineaGasto(monto: centavosDeTexto(_monto.text)!)],
              fecha: _fecha,
              comercio: _comercio.text.trim().isEmpty ? null : _comercio.text,
              motivo: representado ? _motivo.text : null,
            );
      },
    );
  }
}
