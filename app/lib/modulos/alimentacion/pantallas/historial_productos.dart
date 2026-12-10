/// «Precios de lo que compras» (`/alimentacion/presupuesto/precios`): por
/// producto de la lista simple, sus compras con precio (la más reciente
/// primero) para comparar. Orden del dueño del 11/dic/2026; especificación,
/// sección 18.
///
/// - Sale de los renglones comprados con precio que ya están en la lista: no
///   hay copia aparte ni nada que salga de la app (D3, D6).
/// - La lista no lleva unidad ni tienda: se compara el precio unitario que se
///   escribió, y la pantalla lo dice.
/// - Con los montos ocultos no se ve un solo precio.
library;

import 'package:alimentacion_dominio/alimentacion_dominio.dart' as dom;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/pantallas/marco_pantalla.dart';
import '../../../diseno/diseno.dart';
import '../../../nucleo/contratos/roles.dart';
import '../../../nucleo/contratos/rutas.dart';
import '../estado/proveedores_presupuesto.dart';
import 'presupuesto_comun.dart';

String _fecha(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/'
    '${d.year}';

class PantallaPreciosProductos extends ConsumerWidget {
  const PantallaPreciosProductos({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => TemaModulo(
    modulo: Modulo.alimentacion,
    child: MarcoPantalla(
      titulo: 'Precios de lo que compras',
      rutaAnterior: '${Rutas.alimentacion}/presupuesto',
      cuerpo: const _Cuerpo(),
    ),
  );
}

class _Cuerpo extends ConsumerWidget {
  const _Cuerpo();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final servicio = ref.watch(servicioPresupuestoSimpleProvider);
    if (!servicio.puedeVer) {
      return const EstadoVacio(
        mensaje: 'Esta lista no está disponible para tu cuenta',
        detalle: 'Pide al dueño que te dé acceso.',
        icono: Icons.lock_outline,
      );
    }
    if (!servicio.disponible) {
      return const EstadoVacio(
        mensaje: 'Todavía no está activo en tu hogar',
        detalle:
            'Los precios aparecerán cuando el presupuesto de comida esté '
            'activo.',
        icono: Icons.shopping_basket_outlined,
      );
    }
    return ref
        .watch(historialProductosProvider)
        .when(
          skipLoadingOnReload: true,
          loading: () => const EstadoCargando(),
          error: (_, _) => EstadoError(
            mensaje: 'No pudimos cargar los precios.',
            alReintentar: () => ref.invalidate(historialProductosProvider),
          ),
          data: (productos) => productos.isEmpty
              ? const EstadoVacio(
                  mensaje: 'Sin compras con precio todavía',
                  detalle:
                      'Cuando marques comprado un producto de la lista con su '
                      'precio, aparecerá aquí para comparar.',
                  icono: Icons.history,
                )
              : _Lista(productos: productos),
        );
  }
}

class _Lista extends ConsumerWidget {
  const _Lista({required this.productos});

  final List<dom.HistorialProducto> productos;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ValoresDiseno.de(context);
    final ocultos = montosOcultos(ref);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      children: [
        if (ocultos) ...[
          const Align(
            alignment: AlignmentDirectional.centerStart,
            child: MarcaMontosOcultos(),
          ),
          const SizedBox(height: 8),
        ],
        Text(
          'Es el precio por unidad que escribiste al comprar. La lista no '
          'guarda la unidad ni la tienda: compara con tu criterio.',
          style: v.lectura(tamano: 14, color: v.textoTenue),
        ),
        const SizedBox(height: 12),
        for (final p in productos) _Producto(producto: p, ocultos: ocultos),
      ],
    );
  }
}

class _Producto extends StatelessWidget {
  const _Producto({required this.producto, required this.ocultos});

  final dom.HistorialProducto producto;
  final bool ocultos;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final p = producto;
    final cambio = p.cambioCentavos;
    final frase = cambio == null
        ? 'Una compra'
        : cambio == 0
        ? 'Igual que la anterior'
        : cambio > 0
        ? 'Subió ${pesosTexto(ocultos, cambio)}'
        : 'Bajó ${pesosTexto(ocultos, -cambio)}';
    return ExpansionTile(
      key: ValueKey('precios-${p.clave}'),
      tilePadding: EdgeInsets.zero,
      title: Text(p.nombre),
      subtitle: LineaConMontos(
        'Última: ${pesosTexto(ocultos, p.ultimoCentavos)} · $frase',
        estilo: v.lectura(tamano: 14, color: v.textoTenue),
      ),
      children: [
        if (p.compras.length > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: LineaConMontos(
                'Más barato ${pesosTexto(ocultos, p.minimoCentavos)} · '
                'promedio ${pesosTexto(ocultos, p.promedioCentavos)} · '
                'más caro ${pesosTexto(ocultos, p.maximoCentavos)}',
                estilo: v.lectura(tamano: 14, color: v.textoFuerte),
              ),
            ),
          ),
        for (final c in p.compras)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: LineaConMontos(
                '${_fecha(c.fecha)} · ${pesosTexto(ocultos, c.precioUnitarioCentavos)}'
                ' × ${dom.cantidadATexto(c.cantidadMilesimas)}',
                estilo: v.lectura(tamano: 14, color: v.textoTenue),
              ),
            ),
          ),
      ],
    );
  }
}
