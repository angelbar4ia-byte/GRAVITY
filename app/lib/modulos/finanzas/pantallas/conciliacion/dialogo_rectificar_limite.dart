/// Rectificar el límite disponible del estado de cuenta (Fase 8, E1).
///
/// Es **referencia**: agrega un registro nuevo (el anterior se conserva) y no
/// cambia el límite de la ficha ni lo disponible para comprar (D35). En el libro
/// de Papá se pide un motivo (D32). Solo laptop.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart'
    show
        Deuda,
        EstadoDeCuenta,
        TipoLibro,
        cuadreDeLimiteDisponible,
        historialDeLimiteDisponible,
        importeConSigno,
        limiteDisponibleExcedeElLimite,
        motivoValido;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../estado/proveedores.dart';
import '../../estado/proveedores_conciliacion.dart';
import '../comunes.dart';
import '../fase2/dialogos_fase2.dart' show FormaDialogo;
import 'campo_importe_con_signo.dart';

class DialogoRectificarLimite extends ConsumerStatefulWidget {
  const DialogoRectificarLimite({super.key, required this.deuda});

  final Deuda deuda;

  @override
  ConsumerState<DialogoRectificarLimite> createState() => _RectificarState();
}

class _RectificarState extends ConsumerState<DialogoRectificarLimite> {
  final _forma = GlobalKey<FormState>();
  final _importe = TextEditingController();
  final _motivo = TextEditingController();
  bool _confirmo = false;

  @override
  void dispose() {
    _importe.dispose();
    _motivo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = ref.watch(contextoFinanzasProvider).valueOrNull;
    final datos = c?.datos;
    final estados = datos == null
        ? <EstadoDeCuenta>[]
        : datos.estadosDeCuenta
              .where((e) => e.deudaId == widget.deuda.id)
              .toList();
    final vigente = datos?.ultimoEstadoDeCuenta(widget.deuda.id);
    if (vigente == null) {
      return AlertDialog(
        title: const Text('Rectificar límite disponible'),
        content: const Text(
          'Primero captura el estado de cuenta de ese corte.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cerrar'),
          ),
        ],
      );
    }
    final historial = historialDeLimiteDisponible(estados, vigente.fechaCorte);
    final escrito = importeConSigno(_importe.text);
    final cuadre = escrito == null
        ? null
        : cuadreDeLimiteDisponible(vigente, escrito);
    final excede = escrito != null &&
        limiteDisponibleExcedeElLimite(vigente, escrito);
    final libro = datos?.libro(widget.deuda.libroId);
    final representado = libro?.tipo == TipoLibro.representado;
    return FormaDialogo(
      titulo: 'Rectificar límite disponible',
      necesitaSenal: true,
      forma: _forma,
      campos: [
        Text(
          'Es solo una referencia: no cambia el límite de la tarjeta ni lo '
          'disponible para comprar.',
          key: const ValueKey('rect-referencia'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (vigente.limiteDisponible != null)
          DatoConMonto(
            'Hoy dice (corte ${textoFecha(vigente.fechaCorte)})',
            vigente.limiteDisponible!,
            signo: true,
          ),
        if (historial.length > 1)
          Column(
            key: const ValueKey('rect-historial'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Antes decía:'),
              for (final e in historial.where((e) => e.id != vigente.id))
                if (e.limiteDisponible != null)
                  DatoConMonto(
                    textoFecha(Fecha.deDateTime(e.registradoEn)),
                    e.limiteDisponible!,
                    signo: true,
                  ),
            ],
          ),
        KeyedSubtree(
          key: const ValueKey('rect-importe'),
          child: CampoImporteConSigno(
            controlador: _importe,
            etiqueta: 'Límite disponible que dice el estado',
            alCambiar: (_) => setState(() {}),
          ),
        ),
        if (excede)
          Text(
            'Es más que el límite de la tarjeta: revísalo antes de guardar.',
            key: const ValueKey('rect-excede'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (cuadre != null && cuadre.difiere)
          CheckboxListTile(
            key: const ValueKey('rect-cuadre'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _confirmo,
            onChanged: (v) => setState(() => _confirmo = v ?? false),
            title: const Text(
              'No cuadra con el límite menos el uso del estado. Confirmo que '
              'es lo que dice mi estado de cuenta.',
            ),
          ),
        if (representado)
          TextField(
            key: const ValueKey('rect-motivo'),
            controller: _motivo,
            maxLength: 200,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Motivo (obligatorio)',
              helperText: 'Se registra en nombre de ${libro!.nombre}.',
              errorText: errorDeMotivo(_motivo.text),
              errorMaxLines: 3,
            ),
          ),
      ],
      alGuardar: () async {
        if (representado && !motivoValido(_motivo.text)) {
          throw const ErrorFinanzasMotivo();
        }
        await ref
            .read(servicioConciliacionProvider)
            .rectificarLimiteDisponible(
              deudaId: widget.deuda.id,
              limiteDisponible: importeConSigno(_importe.text)!,
              confirmoCuadre: _confirmo,
              motivo: representado ? _motivo.text : null,
            );
      },
    );
  }
}
