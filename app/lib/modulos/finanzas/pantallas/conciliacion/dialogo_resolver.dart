/// Cerrar la alerta de un movimiento «fuera del estado» (Fase 8, E3, sección
/// 6.4). Todo con confirmación de la persona; nada se borra: cada salida agrega
/// un vínculo más reciente.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart'
    show
        Deuda,
        SalidaDeAlerta,
        SituacionDeMovimiento,
        TipoLibro,
        motivosSugeridosDeAnulacion,
        notaVinculoMaxima;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../estado/proveedores.dart';
import '../../estado/proveedores_conciliacion.dart';
import '../comunes.dart';
import '../fase2/dialogos_fase2.dart' show FormaDialogo;

class DialogoResolverAlerta extends ConsumerStatefulWidget {
  const DialogoResolverAlerta({
    super.key,
    required this.deuda,
    required this.situacion,
  });

  final Deuda deuda;
  final SituacionDeMovimiento situacion;

  @override
  ConsumerState<DialogoResolverAlerta> createState() => _ResolverState();
}

class _ResolverState extends ConsumerState<DialogoResolverAlerta> {
  final _forma = GlobalKey<FormState>();
  final _nota = TextEditingController();
  final _motivoAnulacion = TextEditingController();
  final _motivoLibro = TextEditingController();
  SalidaDeAlerta _salida = SalidaDeAlerta.yaAparecio;

  @override
  void initState() {
    super.initState();
    _motivoAnulacion.text = motivosSugeridosDeAnulacion.first;
  }

  @override
  void dispose() {
    _nota.dispose();
    _motivoAnulacion.dispose();
    _motivoLibro.dispose();
    super.dispose();
  }

  static const _opciones = <SalidaDeAlerta, String>{
    SalidaDeAlerta.yaAparecio: 'Ya apareció en el estado',
    SalidaDeAlerta.todaviaNo: 'Todavía no aparece, es reciente',
    SalidaDeAlerta.errorMio: 'Fue un error mío: anularlo',
    SalidaDeAlerta.revisadoOk: 'Lo revisé y está bien',
  };

  @override
  Widget build(BuildContext context) {
    final c = ref.watch(contextoFinanzasProvider).value;
    final libro = c?.datos.libro(widget.deuda.libroId);
    final representado = libro?.tipo == TipoLibro.representado;
    return FormaDialogo(
      titulo: 'Qué pasó con este movimiento',
      necesitaSenal: true,
      forma: _forma,
      campos: [
        RadioGroup<SalidaDeAlerta>(
          groupValue: _salida,
          onChanged: (v) => setState(() => _salida = v ?? _salida),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final e in _opciones.entries)
                RadioListTile<SalidaDeAlerta>(
                  key: ValueKey('resolver-${e.key.name}'),
                  contentPadding: EdgeInsets.zero,
                  value: e.key,
                  title: Text(e.value),
                ),
            ],
          ),
        ),
        if (_salida == SalidaDeAlerta.errorMio)
          TextField(
            key: const ValueKey('resolver-motivo-anulacion'),
            controller: _motivoAnulacion,
            maxLength: 200,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Motivo de la anulación',
              errorText: errorDeMotivo(_motivoAnulacion.text),
              errorMaxLines: 3,
            ),
          ),
        if (_salida == SalidaDeAlerta.revisadoOk)
          TextField(
            key: const ValueKey('resolver-nota'),
            controller: _nota,
            maxLength: notaVinculoMaxima,
            decoration: const InputDecoration(labelText: 'Nota (opcional)'),
          ),
        if (representado)
          TextField(
            key: const ValueKey('resolver-motivo'),
            controller: _motivoLibro,
            maxLength: 200,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Motivo (obligatorio)',
              errorText: errorDeMotivo(_motivoLibro.text),
              errorMaxLines: 3,
            ),
          ),
      ],
      alGuardar: () async {
        await ref
            .read(servicioConciliacionProvider)
            .resolver(
              deudaId: widget.deuda.id,
              movimientoId: widget.situacion.movimientoId,
              salida: _salida,
              nota:
                  _salida == SalidaDeAlerta.revisadoOk && _nota.text.isNotEmpty
                  ? _nota.text
                  : null,
              motivo: _salida == SalidaDeAlerta.errorMio
                  ? _motivoAnulacion.text
                  : (representado ? _motivoLibro.text : null),
            );
      },
    );
  }
}
