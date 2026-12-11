/// Campos opcionales «Tienda» y «Unidad» de la lista de compras simple
/// (decisión del dueño, 11/dic/2026; especificación, sección 19).
///
/// - **Tienda:** texto de hasta 60 caracteres, opcional. Debajo salen, como
///   sugerencia, las tiendas **ya usadas** (la misma tienda no se parte en dos
///   por una mayúscula: la comparación ignora mayúsculas y acentos).
/// - **Unidad:** selector de las trece unidades del servidor; «Sin unidad» es
///   la primera y la de por omisión.
/// - Dejarlos vacíos es lo normal: no estorban y no bloquean nada.
/// - Nada de aquí sale de la app (D3, D6): solo sirve para comparar precios.
library;

import 'package:alimentacion_dominio/alimentacion_dominio.dart' as dom;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../estado/proveedores_presupuesto.dart';

/// Las tiendas ya usadas, para sugerir. Vacío mientras carga o si falla: la
/// sugerencia es un apoyo, nunca un requisito.
final tiendasUsadasProvider = FutureProvider.autoDispose<List<String>>((
  ref,
) async {
  ref.watch(versionPresupuestoProvider);
  final servicio = ref.watch(servicioPresupuestoSimpleProvider);
  if (!servicio.puedeVer || !servicio.disponible) return const [];
  try {
    return await servicio.tiendasUsadas();
  } catch (_) {
    return const [];
  }
});

/// «Tienda» y «Unidad» juntas. El estado (texto y unidad elegida) lo lleva
/// quien la usa.
class CamposTiendaUnidad extends ConsumerWidget {
  const CamposTiendaUnidad({
    super.key,
    required this.tienda,
    required this.unidad,
    required this.alCambiarTienda,
    required this.alCambiarUnidad,
    required this.llaveTienda,
    required this.llaveUnidad,
    this.ayuda,
  });

  final TextEditingController tienda;
  final dom.UnidadCompra? unidad;

  /// Avisa que cambió la tienda (para repintar y limpiar errores).
  final VoidCallback alCambiarTienda;

  /// Avisa que se eligió otra unidad (`null`: «Sin unidad»).
  final ValueChanged<dom.UnidadCompra?> alCambiarUnidad;
  final Key llaveTienda;
  final Key llaveUnidad;

  /// Texto bajo la tienda; por omisión, para qué sirve.
  final String? ayuda;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usadas = ref.watch(tiendasUsadasProvider).asData?.value ?? const [];
    final escrito = dom.claveDeTienda(tienda.text);
    final sugeridas = [
      for (final t in usadas)
        if (dom.claveDeTienda(t) != escrito &&
            (escrito.isEmpty || dom.claveDeTienda(t).contains(escrito)))
          t,
    ].take(5).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          key: llaveTienda,
          controller: tienda,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          inputFormatters: [LengthLimitingTextInputFormatter(dom.maxComercio)],
          decoration: InputDecoration(
            labelText: 'Tienda (opcional)',
            helperText:
                ayuda ?? 'Sirve para comparar precios entre tiendas.',
            helperMaxLines: 3,
          ),
          onChanged: (_) => alCambiarTienda(),
        ),
        if (sugeridas.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final t in sugeridas)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 220),
                  child: ActionChip(
                    key: ValueKey('tienda-sugerida-${dom.claveDeTienda(t)}'),
                    label: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis),
                    onPressed: () {
                      tienda.text = t;
                      tienda.selection = TextSelection.collapsed(
                        offset: t.length,
                      );
                      alCambiarTienda();
                    },
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        DropdownButtonFormField<dom.UnidadCompra?>(
          key: llaveUnidad,
          initialValue: unidad,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Unidad (opcional)',
            helperText: 'Para comparar «por kilo» o «por litro».',
            helperMaxLines: 2,
          ),
          items: [
            const DropdownMenuItem<dom.UnidadCompra?>(
              value: null,
              child: Text('Sin unidad'),
            ),
            for (final u in dom.UnidadCompra.values)
              DropdownMenuItem<dom.UnidadCompra?>(
                value: u,
                child: Text(u.nombre, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: alCambiarUnidad,
        ),
      ],
    );
  }
}
