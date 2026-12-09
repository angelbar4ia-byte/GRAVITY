/// Lo que la ficha de una tarjeta muestra de su estado de cuenta (Fase 8):
/// `LDE_aj` (referencia), la insignia «N por revisar» y las puertas a rectificar
/// y conciliar (laptop) o a ver lo que no sale (teléfono).
library;

import 'package:finanzas_dominio/finanzas_dominio.dart' show Deuda;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../estado/proveedores.dart';
import '../../estado/proveedores_conciliacion.dart';
import '../comunes.dart';
import 'dialogo_rectificar_limite.dart';
import 'vista_conciliacion.dart';

class BloqueConciliacionTarjeta extends ConsumerWidget {
  const BloqueConciliacionTarjeta({
    super.key,
    required this.deuda,
    required this.telefono,
  });

  final Deuda deuda;
  final bool telefono;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(contextoFinanzasProvider);
    final servicio = ref.watch(servicioConciliacionProvider);
    if (!servicio.puedeVer(deuda.id)) return const SizedBox.shrink();
    final r = servicio.resumen(deuda.id);
    if (r.ultimoEstado == null) return const SizedBox.shrink();
    final aj = r.disponibleAjustado;
    final tema = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        key: ValueKey('conciliacion-${deuda.id}'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (aj != null)
            Wrap(
              key: ValueKey('lde-aj-${deuda.id}'),
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Según tu estado de cuenta, ajustado con lo que registraste '
                  'después: ',
                  style: tema.textTheme.bodySmall,
                ),
                // Con signo: puede quedar sobre el límite.
                Monto(aj.valor, signo: true),
              ],
            ),
          if (r.porRevisar > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Chip(
                key: ValueKey('por-revisar-${deuda.id}'),
                avatar: const Icon(Icons.flag_outlined, size: 18),
                label: Text('${r.porRevisar} por revisar'),
              ),
            ),
          Wrap(
            spacing: 8,
            children: [
              if (!telefono && r.puedeConciliar)
                TextButton(
                  key: ValueKey('rectificar-${deuda.id}'),
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => DialogoRectificarLimite(deuda: deuda),
                  ),
                  child: const Text('Rectificar límite disponible'),
                ),
              if (!telefono && r.puedeConciliar)
                TextButton(
                  key: ValueKey('conciliar-${deuda.id}'),
                  onPressed: () => abrirConciliacion(
                    context,
                    deudaId: deuda.id,
                    telefono: false,
                  ),
                  child: const Text('Conciliar con el estado'),
                ),
              if (telefono)
                TextButton(
                  key: ValueKey('ver-conciliacion-${deuda.id}'),
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: () => abrirConciliacion(
                    context,
                    deudaId: deuda.id,
                    telefono: true,
                  ),
                  child: const Text('Ver lo que no sale'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
