/// Tarjeta «Presupuesto de comida» de la raíz de Alimentación: «Quedan
/// $1,219.12 de $1,500.00 esta semana» con el indicador «Cabe / Ya casi / Se
/// pasó». Funciona sin receta y sin menú (especificación, sección 2).
///
/// Quién ve qué (sección 5): dueño, pareja y cuenta maestra ven las cifras (la
/// maestra solo lee); el familiar —solo con el módulo de Papá y Cuidados
/// conectado— ve el indicador sin monto ni restante; la cuidadora y la cuenta
/// Casa (tablet pública) no ven la tarjeta.
library;

import 'package:alimentacion_dominio/alimentacion_dominio.dart' as dom;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../diseno/diseno.dart';
import '../../../nucleo/contratos/rutas.dart';
import '../casos_uso/servicio_presupuesto_simple.dart';
import '../estado/proveedores_presupuesto.dart';
import 'hojas_presupuesto.dart';
import 'presupuesto_comun.dart';

class TarjetaPresupuestoComida extends ConsumerWidget {
  const TarjetaPresupuestoComida({super.key});

  static const titulo = 'Presupuesto de comida';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final servicio = ref.watch(servicioPresupuestoSimpleProvider);
    if (!servicio.puedeVer) return const SizedBox.shrink();
    final v = ValoresDiseno.de(context);
    void abrir() => context.go('${Rutas.alimentacion}/presupuesto');

    if (!servicio.disponible) {
      return TarjetaModulo(
        key: const ValueKey('tarjeta-presupuesto'),
        titulo: titulo,
        icono: Icons.shopping_basket_outlined,
        child: Text(
          'Todavía no está activo en tu hogar. Aparecerá aquí cuando '
          'Alimentación esté lista.',
          style: v.lectura(tamano: 14, color: v.textoTenue),
        ),
      );
    }

    final vista = ref.watch(vistaPresupuestoProvider(servicio.semanaDeHoy));
    return vista.when(
      skipLoadingOnReload: true,
      loading: () => TarjetaModulo(
        key: const ValueKey('tarjeta-presupuesto'),
        titulo: titulo,
        icono: Icons.shopping_basket_outlined,
        child: Text(
          'Cargando…',
          style: v.lectura(tamano: 14, color: v.textoTenue),
        ),
      ),
      error: (_, _) => TarjetaModulo(
        key: const ValueKey('tarjeta-presupuesto'),
        titulo: titulo,
        icono: Icons.shopping_basket_outlined,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'No pudimos leer el presupuesto.',
              style: v.lectura(tamano: 14, color: v.textoTenue),
            ),
            SizedBox(height: v.espacio),
            OutlinedButton(
              onPressed: () => ref.invalidate(vistaPresupuestoProvider),
              child: const Text('Reintentar'),
            ),
          ],
        ),
      ),
      data: (vista) => _Contenido(vista: vista, alAbrir: abrir),
    );
  }
}

class _Contenido extends ConsumerWidget {
  const _Contenido({required this.vista, required this.alAbrir});

  final VistaPresupuesto vista;
  final VoidCallback alAbrir;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    final servicio = ref.watch(servicioPresupuestoSimpleProvider);
    final ocultos = montosOcultos(ref);
    final resumen = vista.resumen;
    final sinMonto = vista.estado == dom.EstadoPresupuesto.sinMonto;

    final String principal;
    final List<String> notas;
    if (resumen != null) {
      principal = fraseDeRestante(resumen, ocultos: ocultos, pasada: false);
      notas = [
        if (vista.estado == dom.EstadoPresupuesto.pasado)
          'Puedes quitar algo, subir el monto o dejarlo así.',
        if (sinMonto && servicio.puedeFijarMonto)
          'Fija un monto semanal para ver cuánto queda.',
        ...notasDeResumen(resumen),
      ];
    } else {
      // Solo el indicador: ninguna cifra (el familiar).
      // La palabra ya está en el indicador; aquí va la frase amable.
      principal = frasePorEstado(vista.estado);
      notas = const [];
    }

    return TarjetaModulo(
      key: const ValueKey('tarjeta-presupuesto'),
      titulo: TarjetaPresupuestoComida.titulo,
      icono: Icons.shopping_basket_outlined,
      accion: sinMonto ? null : IndicadorEstado(vista.estado),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (resumen != null && ocultos) ...[
            const Align(
              alignment: AlignmentDirectional.centerStart,
              child: MarcaMontosOcultos(),
            ),
            SizedBox(height: e),
          ],
          LineaConMontos(
            principal,
            estilo: v.lectura(
              tamano: 17,
              peso: FontWeight.w700,
              color: v.textoFuerte,
            ),
          ),
          for (final n in notas) ...[
            SizedBox(height: e * 0.5),
            LineaConMontos(
              n,
              estilo: v.lectura(tamano: 14, color: v.textoTenue),
            ),
          ],
          SizedBox(height: e * 1.5),
          FilledButton(
            key: const ValueKey('abrir-presupuesto'),
            onPressed: alAbrir,
            child: const Text('Abrir la lista'),
          ),
          // Agregar un producto (nombre, cantidad, precio opcional) sin pasar
          // por la lista: quien puede agregar lo hace desde la raíz.
          if (servicio.puedeAgregar) ...[
            SizedBox(height: e),
            OutlinedButton.icon(
              key: const ValueKey('tarjeta-agregar'),
              onPressed: () => mostrarHojaProducto(context, vista),
              icon: const Icon(Icons.add),
              label: const Text('Agregar a la lista'),
            ),
          ],
          if (sinMonto && servicio.puedeFijarMonto) ...[
            SizedBox(height: e),
            OutlinedButton(
              key: const ValueKey('tarjeta-fijar-monto'),
              onPressed: () => mostrarHojaMonto(context, vista),
              child: const Text('Fijar monto'),
            ),
          ],
        ],
      ),
    );
  }
}
