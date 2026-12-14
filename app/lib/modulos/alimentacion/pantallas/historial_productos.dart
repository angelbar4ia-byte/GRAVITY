/// «Precios de lo que compras» (`/alimentacion/presupuesto/precios`): por
/// producto de la lista simple, sus compras con precio (la más reciente
/// primero) para comparar. Orden del dueño del 11/dic/2026; especificación,
/// sección 18.
///
/// - Sale de los renglones comprados con precio que ya están en la lista: no
///   hay copia aparte ni nada que salga de la app (D3, D6).
/// - Sin tienda ni unidad se compara el precio unitario que se escribió, como
///   siempre. Con **tienda y unidad opcionales** (sección 19) cada producto se
///   parte en grupos comparables («por kilo», «por litro», una misma unidad,
///   «sin unidad») y dentro de cada uno se compara entre tiendas. Solo kg↔g y
///   l↔ml se convierten.
/// - La tienda no es dinero, pero se ve solo con el mismo permiso que los
///   precios (quien ve la lista) y nunca sale de la app.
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
          'Es el precio por unidad que escribiste al comprar. Con tienda y '
          'unidad, también se compara entre tiendas.',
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
    final p = producto;
    return p.tieneTiendaOUnidad
        ? _ProductoConGrupos(producto: p, ocultos: ocultos)
        : _ProductoSimple(producto: p, ocultos: ocultos);
  }
}

String _frase(bool ocultos, int? cambio) => cambio == null
    ? 'Una compra'
    : cambio == 0
    ? 'Igual que la anterior'
    : cambio > 0
    ? 'Subió ${pesosTexto(ocultos, cambio)}'
    : 'Bajó ${pesosTexto(ocultos, -cambio)}';

/// Sin tienda ni unidad: se ve como siempre.
class _ProductoSimple extends StatelessWidget {
  const _ProductoSimple({required this.producto, required this.ocultos});

  final dom.HistorialProducto producto;
  final bool ocultos;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final p = producto;
    final frase = _frase(ocultos, p.cambioCentavos);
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

/// Cómo se nombra la base de un grupo: «por kilo», «por litro», «por pieza»…
String _porBase(dom.GrupoDePrecios g) => switch (g.base) {
  dom.BaseDeComparacion.porKilo => ' por kilo',
  dom.BaseDeComparacion.porLitro => ' por litro',
  dom.BaseDeComparacion.mismaUnidad => ' por ${g.unidad!.singular}',
  dom.BaseDeComparacion.sinUnidad => '',
};

String _tituloGrupo(dom.GrupoDePrecios g) => switch (g.base) {
  dom.BaseDeComparacion.porKilo => 'Por kilo',
  dom.BaseDeComparacion.porLitro => 'Por litro',
  dom.BaseDeComparacion.mismaUnidad =>
    'Por ${g.unidad!.singular} (no se convierte a otras unidades)',
  dom.BaseDeComparacion.sinUnidad => 'Sin unidad (precio como lo escribiste)',
};

/// Con tienda o unidad: un bloque por grupo comparable.
class _ProductoConGrupos extends StatelessWidget {
  const _ProductoConGrupos({required this.producto, required this.ocultos});

  final dom.HistorialProducto producto;
  final bool ocultos;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final p = producto;
    final grupos = p.grupos;
    final primero = grupos.first;
    final tiendaUltima = primero.ultima.comercio;
    return ExpansionTile(
      key: ValueKey('precios-${p.clave}'),
      tilePadding: EdgeInsets.zero,
      title: Text(p.nombre),
      subtitle: LineaConMontos(
        'Última: ${pesosTexto(ocultos, primero.ultimoCentavos)}'
        '${_porBase(primero)}'
        '${tiendaUltima == null ? '' : ' en $tiendaUltima'} · '
        '${_frase(ocultos, primero.cambioCentavos)}',
        estilo: v.lectura(tamano: 14, color: v.textoTenue),
      ),
      children: [
        for (final g in grupos)
          _GrupoDePrecios(
            llave: '${p.clave}-${g.base.name}-${g.unidad?.codigo ?? ''}',
            grupo: g,
            ocultos: ocultos,
          ),
      ],
    );
  }
}

class _GrupoDePrecios extends StatelessWidget {
  const _GrupoDePrecios({
    required this.llave,
    required this.grupo,
    required this.ocultos,
  });

  final String llave;
  final dom.GrupoDePrecios grupo;
  final bool ocultos;

  Widget _linea(
    BuildContext context,
    String texto, {
    bool fuerte = false,
    Key? key,
  }) {
    final v = ValoresDiseno.de(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: LineaConMontos(
          texto,
          key: key,
          estilo: v.lectura(
            tamano: 14,
            color: fuerte ? v.textoFuerte : v.textoTenue,
            peso: fuerte ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final g = grupo;
    final por = _porBase(g);
    final tiendas = g.tiendas;
    final barata = g.tiendaMasBarata;
    return Padding(
      key: ValueKey('grupo-$llave'),
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _linea(context, _tituloGrupo(g), fuerte: true),
          if (g.compras.length > 1)
            _linea(
              context,
              'Más barato ${pesosTexto(ocultos, g.minimoCentavos)}$por · '
              'promedio ${pesosTexto(ocultos, g.promedioCentavos)}$por · '
              'más caro ${pesosTexto(ocultos, g.maximoCentavos)}$por',
              fuerte: true,
            ),
          if (tiendas.isNotEmpty) ...[
            _linea(
              context,
              'Por tienda (por su último precio, de menor a mayor)',
              fuerte: true,
            ),
            for (final t in tiendas)
              _TiendaDelGrupo(
                llave: llave,
                tienda: t,
                esBarata: barata != null && t.clave == barata.clave,
                por: por,
                ocultos: ocultos,
              ),
            if (barata != null && g.diferenciaEntreTiendasCentavos != null)
              _linea(
                context,
                'Por su último precio, comprar en ${barata.nombre} cuesta '
                '${pesosTexto(ocultos, g.diferenciaEntreTiendasCentavos!)}$por '
                'menos que en la tienda más cara. Revisa el mínimo y el '
                'máximo: una oferta de un día puede no repetirse.',
                key: ValueKey('ahorro-$llave'),
              )
            else if (tiendas.length > 1)
              _linea(
                context,
                'Las dos tiendas más baratas costaron lo mismo la última vez: '
                'no hay una sola más barata.',
              ),
            if (g.sinTienda > 0)
              _linea(
                context,
                '${g.sinTienda} ${g.sinTienda == 1 ? 'compra sin tienda no entra' : 'compras sin tienda no entran'} '
                'a la comparación.',
              ),
          ] else if (g.compras.length > 1 || g.base != dom.BaseDeComparacion.sinUnidad)
            _linea(context, 'Anota la tienda al comprar para compararla.'),
          for (final c in g.compras) _linea(context, _compra(c, g)),
        ],
      ),
    );
  }

  String _compra(dom.CompraDeProducto c, dom.GrupoDePrecios g) {
    final u = c.unidad;
    final cantidad = u == null
        ? dom.cantidadATexto(c.cantidadMilesimas)
        : u.etiquetaCantidad(c.cantidadMilesimas);
    final convertida = u != null &&
        u.seConvierte &&
        c.precioComparableCentavos != c.precioUnitarioCentavos;
    return '${_fecha(c.fecha)} · '
        '${pesosTexto(ocultos, c.precioUnitarioCentavos)}'
        '${u == null ? '' : ' por ${u.singular}'}'
        ' × $cantidad'
        '${c.comercio == null ? '' : ' · ${c.comercio}'}'
        '${convertida ? ' (= ${pesosTexto(ocultos, c.precioComparableCentavos)}${_porBase(g)})' : ''}';
  }
}

/// Una tienda del grupo: último precio y fecha, y el mínimo y el máximo vistos.
/// Se lee como un solo elemento y el texto baja de renglón (letra grande).
class _TiendaDelGrupo extends StatelessWidget {
  const _TiendaDelGrupo({
    required this.llave,
    required this.tienda,
    required this.esBarata,
    required this.por,
    required this.ocultos,
  });

  final String llave;
  final dom.PrecioEnTienda tienda;
  final bool esBarata;
  final String por;
  final bool ocultos;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final t = tienda;
    final n = t.compras.length;
    final titulo = '${t.nombre}${esBarata ? ' (la más barata)' : ''}';
    final ultimo = 'Último ${pesosTexto(ocultos, t.ultimoCentavos)}$por · '
        '${_fecha(t.ultimaFecha)}';
    final rango = n > 1
        ? 'Visto de ${pesosTexto(ocultos, t.minimoCentavos)} a '
              '${pesosTexto(ocultos, t.maximoCentavos)}$por · $n compras'
        : '1 compra';
    return Padding(
      key: ValueKey('tienda-$llave-${t.clave}'),
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Semantics(
        container: true,
        label: '$titulo. $ultimo. $rango.'.replaceAll(montoOculto, 'monto oculto'),
        excludeSemantics: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              titulo,
              style: v.lectura(
                tamano: 14,
                color: v.textoFuerte,
                peso: FontWeight.w600,
              ),
            ),
            LineaConMontos(
              ultimo,
              estilo: v.lectura(tamano: 14, color: v.textoFuerte),
            ),
            LineaConMontos(
              rango,
              estilo: v.lectura(tamano: 14, color: v.textoTenue),
            ),
          ],
        ),
      ),
    );
  }
}
