/// Pantalla «Presupuesto de comida» (`/alimentacion/presupuesto`): el monto
/// semanal del hogar y la lista de compras con precios que lo resta.
/// Especificación: `docs/specs/fase-8-alimentacion-presupuesto-simple.md`.
///
/// - Funciona sin receta y sin menú (sección 2).
/// - Sin culpa (sección 6): nada se bloquea; el estado «Cabe / Ya casi / Se
///   pasó» usa icono y texto, ámbar y nunca rojo de alarma.
/// - Quien no ve cifras (el familiar) ve solo el indicador y los renglones.
/// - Marcar comprado **no** registra nada en Finanzas; el cierre de la compra
///   se ofrece aparte y la persona lo confirma (sección 4).
/// - Monto **por persona** (decisión del dueño, 11/dic/2026): dueño y pareja
///   tienen además un monto propio que solo resta lo que ellos agregan; la
///   cuenta maestra lo lee. El familiar solo ve el indicador del hogar.
/// - Nada de aquí llega a la voz ni a la IA en la nube (D3, D6).
library;

import 'package:alimentacion_dominio/alimentacion_dominio.dart' as dom;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/pantallas/marco_pantalla.dart';
import '../../../diseno/diseno.dart';
import '../../../nucleo/contratos/roles.dart';
import '../../../nucleo/contratos/rutas.dart';
import '../casos_uso/captura_presupuesto.dart' show puntosBaseAPorcentaje;
import '../casos_uso/servicio_presupuesto_simple.dart';
import '../estado/proveedores_presupuesto.dart';
import 'hojas_presupuesto.dart';
import 'presupuesto_comun.dart';

class PantallaPresupuesto extends ConsumerWidget {
  const PantallaPresupuesto({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final servicio = ref.watch(servicioPresupuestoSimpleProvider);
    return TemaModulo(
      modulo: Modulo.alimentacion,
      child: MarcoPantalla(
        titulo: 'Presupuesto de comida',
        rutaAnterior: Rutas.alimentacion,
        acciones: [
          // Precios de lo ya comprado, por producto (sección 18).
          if (servicio.puedeVer && servicio.disponible)
            IconButton(
              key: const ValueKey('abrir-precios'),
              icon: const Icon(Icons.price_change_outlined),
              tooltip: 'Precios de lo que compras',
              onPressed: () =>
                  context.go('${Rutas.alimentacion}/presupuesto/precios'),
            ),
        ],
        cuerpo: const _Cuerpo(),
      ),
    );
  }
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
            'El presupuesto de comida aparecerá cuando Alimentación esté '
            'activa.',
        icono: Icons.shopping_basket_outlined,
      );
    }
    final semana = ref.watch(semanaPresupuestoProvider);
    final ambito = ref.watch(ambitoPresupuestoProvider);
    final vista = ambito == null
        ? ref.watch(vistaPresupuestoProvider(semana))
        : ref.watch(
            vistaPresupuestoDePersonaProvider((
              semana: semana,
              personaId: ambito,
            )),
          );
    return vista.when(
      skipLoadingOnReload: true,
      loading: () => const EstadoCargando(),
      error: (_, _) => EstadoError(
        mensaje: 'No pudimos cargar la lista.',
        alReintentar: () {
          ref.invalidate(vistaPresupuestoProvider);
          ref.invalidate(vistaPresupuestoDePersonaProvider);
        },
      ),
      data: (vista) => _Contenido(vista: vista),
    );
  }
}

class _Contenido extends ConsumerWidget {
  const _Contenido({required this.vista});

  final VistaPresupuesto vista;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final servicio = ref.watch(servicioPresupuestoSimpleProvider);
    final v = ValoresDiseno.de(context);
    final pendientes = vista.pendientes;
    final comprados = vista.comprados;
    final semanaPasada = vista.semana.isBefore(servicio.semanaDeHoy);
    final puedeAgregarAqui = servicio.puedeAgregar && !semanaPasada;

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            children: [
              _NavegadorSemana(vista: vista),
              if (vista.ambitos.length > 1) _SelectorAmbito(vista: vista),
              const SizedBox(height: 8),
              _TarjetaResumen(vista: vista),
              if (vista.lote.productos > 0) ...[
                const SizedBox(height: 12),
                _TarjetaCierre(vista: vista),
              ],
              const SizedBox(height: 16),
              if (!vista.tieneProductos)
                _ListaVacia(
                  puedeAgregar: puedeAgregarAqui,
                  semanaPasada: semanaPasada,
                  alAgregar: () => _agregar(context, vista),
                )
              else ...[
                if (semanaPasada)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Una semana que ya pasó solo muestra lo que se compró '
                      'en ella.',
                      style: v.lectura(tamano: 14, color: v.textoTenue),
                    ),
                  ),
                if (pendientes.isNotEmpty)
                  _Seccion(
                    titulo: 'Por comprar · ${pendientes.length}',
                    entradas: pendientes,
                    vista: vista,
                  ),
                if (comprados.isNotEmpty)
                  _Seccion(
                    titulo: 'Comprados · ${comprados.length}',
                    entradas: comprados,
                    vista: vista,
                  ),
              ],
              if (vista.aportes.isNotEmpty) ...[
                const SizedBox(height: 16),
                _QuienAgrego(vista: vista),
              ],
            ],
          ),
        ),
        if (puedeAgregarAqui)
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: const ValueKey('agregar-producto'),
                  onPressed: () => _agregar(context, vista),
                  icon: const Icon(Icons.add),
                  label: const Text('Agregar a la lista'),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Lo que sobrevive a que el renglón se dibuje en otro lugar: el contenedor de
/// Riverpod y el mensajero de la pantalla. Un renglón comprado cambia de
/// sección y su elemento se descarta; el aviso «Deshacer» sigue vivo y debe
/// poder actuar sin el `ref` ni el `context` del renglón.
class _Entorno {
  _Entorno(BuildContext context)
    : contenedor = ProviderScope.containerOf(context),
      mensajero = ScaffoldMessenger.of(context);

  final ProviderContainer contenedor;
  final ScaffoldMessengerState mensajero;

  ServicioPresupuestoSimple get servicio =>
      contenedor.read(servicioPresupuestoSimpleProvider);

  void refrescar() => contenedor.read(versionPresupuestoProvider.notifier).state++;

  void avisar(String mensaje) => mensajero
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(mensaje)));

  /// Aviso breve con «Deshacer» (no borra nada: quien lo usa decide qué hace).
  void avisarConDeshacer(String mensaje, Future<void> Function() deshacer) =>
      mensajero
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(mensaje),
            duration: const Duration(seconds: 6),
            persist: false,
            action: SnackBarAction(label: 'Deshacer', onPressed: deshacer),
          ),
        );

  Future<void> intentar(Future<void> Function() accion) async {
    try {
      await accion();
      refrescar();
    } catch (e) {
      avisar(mensajeDeError(e));
    }
  }
}

Future<void> _agregar(BuildContext context, VistaPresupuesto vista) async {
  final entorno = _Entorno(context);
  final item = await mostrarHojaProducto(context, vista);
  if (item == null) return;
  entorno.avisarConDeshacer(
    'Agregaste ${item.nombre}',
    () => entorno.intentar(() async {
      await entorno.servicio.borrar(item.id);
    }),
  );
}

Future<void> _marcar(BuildContext context, dom.ItemLista item) async {
  final entorno = _Entorno(context);
  final comprado = await mostrarHojaMarcar(context, item);
  if (comprado == null) return;
  entorno.avisarConDeshacer(
    'Comprado: ${comprado.nombre}',
    () => entorno.intentar(() async {
      await entorno.servicio.regresar(item.id);
    }),
  );
}

Future<void> _regresar(BuildContext context, dom.ItemLista item) async {
  final entorno = _Entorno(context);
  try {
    await entorno.servicio.regresar(item.id);
    entorno.refrescar();
  } catch (e) {
    entorno.avisar(mensajeDeError(e));
    return;
  }
  entorno.avisarConDeshacer(
    '${item.nombre} volvió a pendiente',
    () => entorno.intentar(() async {
      await entorno.servicio.marcarComprado(
        item.id,
        precioUnitarioCentavos: item.precioUnitarioCentavos,
        cantidadMilesimas: item.cantidadMilesimas,
      );
    }),
  );
}

Future<void> _quitar(BuildContext context, dom.ItemLista item) async {
  final entorno = _Entorno(context);
  final quitar = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('¿Quitar de la lista?'),
      content: Text('«${item.nombre}» se quita de la lista de compras.'),
      actions: [
        TextButton(
          key: const ValueKey('quitar-confirmar'),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Quitar'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Dejarlo'),
        ),
      ],
    ),
  );
  if (quitar != true) return;
  await entorno.intentar(() async {
    await entorno.servicio.borrar(item.id);
    entorno.avisar('Quitaste ${item.nombre} de la lista.');
  });
}

// ---------------------------------------------------------------------------

class _NavegadorSemana extends ConsumerWidget {
  const _NavegadorSemana({required this.vista});

  final VistaPresupuesto vista;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ValoresDiseno.de(context);
    final servicio = ref.watch(servicioPresupuestoSimpleProvider);
    void mover(int dias) =>
        ref.read(semanaPresupuestoProvider.notifier).state = dom.sumarDias(
          vista.semana,
          dias,
        );
    return Column(
      children: [
        Row(
          children: [
            IconButton(
              key: const ValueKey('semana-anterior'),
              icon: const Icon(Icons.chevron_left),
              tooltip: 'Semana anterior',
              onPressed: () => mover(-7),
            ),
            Expanded(
              child: Text(
                'Semana del ${rangoDeSemana(vista.semana)}',
                textAlign: TextAlign.center,
                style: v.lectura(
                  tamano: 16,
                  peso: FontWeight.w600,
                  color: v.textoFuerte,
                ),
              ),
            ),
            IconButton(
              key: const ValueKey('semana-siguiente'),
              icon: const Icon(Icons.chevron_right),
              tooltip: 'Semana siguiente',
              onPressed: () => mover(7),
            ),
          ],
        ),
        if (vista.semana != servicio.semanaDeHoy)
          TextButton(
            key: const ValueKey('ir-a-hoy'),
            onPressed: () =>
                ref.read(semanaPresupuestoProvider.notifier).state =
                    servicio.semanaDeHoy,
            child: const Text('Ir a esta semana'),
          ),
      ],
    );
  }
}

/// Elige qué monto se ve: el del hogar, el propio (dueño y pareja) o el de una
/// persona (cuenta maestra, solo lectura). Solo aparece si hay más de uno.
class _SelectorAmbito extends ConsumerWidget {
  const _SelectorAmbito({required this.vista});

  final VistaPresupuesto vista;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Semantics(
      container: true,
      label: 'Monto que se ve',
      child: LayoutBuilder(
        builder: (context, caja) => Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final a in vista.ambitos)
              ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: 48,
                  maxWidth: caja.maxWidth,
                ),
                child: ChoiceChip(
                  key: ValueKey('ambito-${a.personaId ?? 'hogar'}'),
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  label: Text(
                    a.etiqueta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  selected: a.personaId == vista.personaId,
                  onSelected: (_) =>
                      ref.read(ambitoPresupuestoProvider.notifier).state =
                          a.personaId,
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _TarjetaResumen extends ConsumerWidget {
  const _TarjetaResumen({required this.vista});

  final VistaPresupuesto vista;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    final servicio = ref.watch(servicioPresupuestoSimpleProvider);
    final ocultos = montosOcultos(ref);
    final r = vista.resumen;
    final pasada = vista.semana.isBefore(servicio.semanaDeHoy);
    final sinMonto = vista.estado == dom.EstadoPresupuesto.sinMonto;

    Widget dato(String etiqueta, int centavos, {bool fuerte = false}) => Padding(
      padding: EdgeInsets.only(top: e * 0.5),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: e,
        children: [
          Text(
            etiqueta,
            style: v.lectura(
              tamano: 14,
              color: fuerte ? v.textoFuerte : v.textoTenue,
            ),
          ),
          LineaConMontos(
            pesosTexto(ocultos, centavos),
            estilo: v.numero(
              tamano: 15,
              peso: fuerte ? FontWeight.w700 : FontWeight.w500,
              color: v.textoFuerte,
            ),
          ),
        ],
      ),
    );

    final List<Widget> cuerpo;
    if (r == null) {
      // Solo el indicador: ni monto ni restante.
      cuerpo = [
        Text(
          frasePorEstado(vista.estado),
          style: v.lectura(tamano: 15, color: v.textoFuerte),
        ),
      ];
    } else {
      final notas = notasDeResumen(r);
      cuerpo = [
        if (ocultos) ...[
          const Align(
            alignment: AlignmentDirectional.centerStart,
            child: MarcaMontosOcultos(),
          ),
          SizedBox(height: e),
        ],
        LineaConMontos(
          fraseDeRestante(r, ocultos: ocultos, pasada: pasada),
          estilo: v.lectura(
            tamano: 17,
            peso: FontWeight.w700,
            color: v.textoFuerte,
          ),
        ),
        if (vista.estado == dom.EstadoPresupuesto.pasado)
          Padding(
            padding: EdgeInsets.only(top: e * 0.5),
            child: Text(
              'Puedes quitar algo, subir el monto o dejarlo así.',
              style: v.lectura(tamano: 14, color: v.textoTenue),
            ),
          ),
        if (sinMonto)
          Padding(
            padding: EdgeInsets.only(top: e * 0.5),
            child: Text(
              vista.puedeFijarMontoAqui
                  ? (vista.esDePersona
                        ? 'Fija un monto propio para ver cuánto queda de lo '
                              'que agregas tú. La lista suma igual.'
                        : 'Fija un monto semanal para ver cuánto queda. La '
                              'lista suma igual.')
                  : 'Todavía no hay un monto. La lista suma igual.',
              style: v.lectura(tamano: 14, color: v.textoTenue),
            ),
          ),
        if (vista.esDePersona)
          Padding(
            padding: EdgeInsets.only(top: e * 0.5),
            child: Text(
              vista.esMio
                  ? 'Cuenta solo lo que agregaste tú. El gasto sigue siendo '
                        'del hogar.'
                  : 'Cuenta solo lo que agregó ${vista.nombreDe(vista.personaId!)}.',
              key: const ValueKey('nota-monto-persona'),
              style: v.lectura(tamano: 14, color: v.textoTenue),
            ),
          ),
        SizedBox(height: e),
        if (r.montoCentavos != null) dato('Monto', r.montoCentavos!),
        if (r.montoCentavos != null)
          Padding(
            padding: EdgeInsets.only(top: e * 0.5),
            child: Text(
              '«Ya casi» aparece cuando queda el '
              '${puntosBaseAPorcentaje(vista.umbralCercaPuntosBase)} % del '
              'monto o menos.',
              key: const ValueKey('nota-umbral'),
              style: v.lectura(tamano: 13, color: v.textoTenue),
            ),
          ),
        dato('Ya gastado', r.lista.gastadoCentavos),
        dato('Por comprar', r.lista.porComprarCentavos),
        if (r.menu.totalCentavos > 0)
          dato('Del menú de la semana', r.menu.totalCentavos),
        for (final n in notas)
          Padding(
            padding: EdgeInsets.only(top: e),
            child: Text(
              n,
              style: v.lectura(tamano: 13, color: v.textoTenue),
            ),
          ),
        if (vista.puedeFijarMontoAqui) ...[
          SizedBox(height: e * 1.5),
          OutlinedButton(
            key: const ValueKey('fijar-monto'),
            onPressed: () => mostrarHojaMonto(context, vista),
            child: Text(
              sinMonto
                  ? 'Fijar monto'
                  : 'Cambiar o quitar monto o aviso «Ya casi»',
            ),
          ),
        ],
      ];
    }

    final titulo = vista.esDePersona
        ? (vista.esMio
              ? 'Mi monto'
              : 'Monto de ${vista.nombreDe(vista.personaId!)}')
        : (pasada ? 'Esa semana' : 'Esta semana');
    return TarjetaModulo(
      key: const ValueKey('resumen-semana'),
      titulo: titulo,
      icono: Icons.shopping_basket_outlined,
      accion: sinMonto ? null : IndicadorEstado(vista.estado),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: cuerpo,
      ),
    );
  }
}

class _TarjetaCierre extends ConsumerWidget {
  const _TarjetaCierre({required this.vista});

  final VistaPresupuesto vista;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    final ocultos = montosOcultos(ref);
    final lote = vista.lote;
    return TarjetaModulo(
      key: const ValueKey('cierre-compra'),
      titulo: 'Cerrar la compra',
      icono: Icons.receipt_long_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LineaConMontos(
            '${lote.productos} '
            '${lote.productos == 1 ? 'producto comprado' : 'productos comprados'} '
            'por ${pesosTexto(ocultos, lote.totalCentavos)} '
            '${lote.productos == 1 ? 'todavía no está' : 'todavía no están'} '
            'en Finanzas.',
            estilo: v.lectura(tamano: 15, color: v.textoFuerte),
          ),
          SizedBox(height: e * 0.5),
          Text(
            'Si quieres, se registran como un solo gasto de Alimentación en '
            'el libro de la casa. No se hace nada sin tu confirmación.',
            style: v.lectura(tamano: 14, color: v.textoTenue),
          ),
          SizedBox(height: e * 1.5),
          OutlinedButton(
            key: const ValueKey('registrar-en-finanzas'),
            onPressed: () async {
              final entorno = _Entorno(context);
              final r = await mostrarHojaCierre(context, vista);
              if (r != null) {
                entorno.avisar(
                  r.pendienteDeSubir
                      ? 'La compra quedó guardada y se registrará en '
                            'Finanzas cuando haya señal.'
                      : 'Compra registrada en Finanzas.',
                );
              }
            },
            child: const Text('Registrar la compra en Finanzas'),
          ),
        ],
      ),
    );
  }
}

class _ListaVacia extends StatelessWidget {
  const _ListaVacia({
    required this.puedeAgregar,
    required this.semanaPasada,
    required this.alAgregar,
  });

  final bool puedeAgregar;
  final bool semanaPasada;
  final VoidCallback alAgregar;

  @override
  Widget build(BuildContext context) => EstadoVacio(
    mensaje: semanaPasada
        ? 'No se compró nada esa semana'
        : 'La lista está vacía',
    detalle: semanaPasada
        ? null
        : (puedeAgregar
              ? 'Agrega lo que vas a comprar; con precio se resta del monto.'
              : 'Cuando alguien agregue algo, aparecerá aquí.'),
    icono: Icons.shopping_cart_outlined,
  );
}

class _Seccion extends StatelessWidget {
  const _Seccion({
    required this.titulo,
    required this.entradas,
    required this.vista,
  });

  final String titulo;
  final List<dom.ItemEnSemana> entradas;
  final VistaPresupuesto vista;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Semantics(
              header: true,
              child: Text(
                titulo,
                style: v.titulo(tamano: 16, color: v.textoFuerte),
              ),
            ),
          ),
          for (final e in entradas)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _Renglon(entrada: e, vista: vista),
            ),
        ],
      ),
    );
  }
}

class _Renglon extends ConsumerWidget {
  const _Renglon({required this.entrada, required this.vista});

  final dom.ItemEnSemana entrada;
  final VistaPresupuesto vista;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    final item = entrada.item;
    final servicio = ref.watch(servicioPresupuestoSimpleProvider);
    final permisos = ref.watch(permisosPresupuestoProvider);
    final ocultos = montosOcultos(ref);
    final comprado = item.comprado;
    final puedeMarcar = !comprado && permisos.puedeMarcarComprado;
    final puedeRegresar =
        comprado && permisos.puedeRegresarComprado && item.movimientoId == null;
    final puedeEditar = permisos.puedeEditar(item, servicio.personaId);
    final puedeBorrar = permisos.puedeBorrar(item, servicio.personaId);

    // Con unidad: «2.5 kg × $38.00 = $95.00»; sin ella, como siempre.
    final cantidad = item.unidad?.etiquetaCantidad(item.cantidadMilesimas) ??
        dom.cantidadATexto(item.cantidadMilesimas);
    final tienda = item.comercio;
    final precio = item.precioUnitarioCentavos;
    final total = item.totalCentavos;
    final detalle = precio == null || total == null
        ? '$cantidad · Sin precio todavía'
        : '$cantidad × ${pesosTexto(ocultos, precio)} = '
              '${pesosTexto(ocultos, total)}';
    final quien = item.agregadoPorId == servicio.personaId
        ? 'Lo agregaste tú'
        : 'Lo agregó ${vista.nombreDe(item.agregadoPorId)}';
    final marcas = [
      if (entrada.arrastrado) 'De la semana pasada',
      quien,
      if (item.movimientoId != null) 'Ya está en Finanzas',
    ];

    final contenido = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 48,
          height: 48,
          child: Icon(
            comprado ? Icons.check_circle : Icons.radio_button_unchecked,
            color: comprado ? v.exito : v.textoTenue,
          ),
        ),
        Expanded(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: e * 1.5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.nombre,
                  style: v.lectura(
                    tamano: 16,
                    peso: FontWeight.w600,
                    color: v.textoFuerte,
                  ),
                ),
                SizedBox(height: e * 0.5),
                LineaConMontos(
                  detalle,
                  estilo: v.lectura(tamano: 14, color: v.texto),
                ),
                if (tienda != null) ...[
                  SizedBox(height: e * 0.5),
                  Text(
                    key: ValueKey('tienda-${item.id}'),
                    'Tienda: $tienda',
                    style: v.lectura(tamano: 13, color: v.textoTenue),
                  ),
                ],
                SizedBox(height: e * 0.5),
                Text(
                  marcas.join(' · '),
                  style: v.lectura(tamano: 13, color: v.textoTenue),
                ),
              ],
            ),
          ),
        ),
        if (puedeEditar || puedeBorrar || puedeRegresar)
          PopupMenuButton<String>(
            key: ValueKey('menu-${item.id}'),
            tooltip: 'Más opciones de ${item.nombre}',
            icon: const Icon(Icons.more_vert),
            onSelected: (accion) {
              switch (accion) {
                case 'editar':
                  mostrarHojaProducto(context, vista, item: item);
                case 'quitar':
                  _quitar(context, item);
                case 'regresar':
                  _regresar(context, item);
              }
            },
            itemBuilder: (_) => [
              if (puedeEditar)
                const PopupMenuItem(value: 'editar', child: Text('Editar')),
              if (puedeBorrar)
                const PopupMenuItem(
                  value: 'quitar',
                  child: Text('Quitar de la lista'),
                ),
              if (puedeRegresar)
                const PopupMenuItem(
                  value: 'regresar',
                  child: Text('Regresar a pendiente'),
                ),
            ],
          ),
      ],
    );

    return Card(
      key: ValueKey('renglon-${item.id}'),
      clipBehavior: Clip.antiAlias,
      child: puedeMarcar
          ? InkWell(
              onTap: () => _marcar(context, item),
              child: Semantics(
                button: true,
                hint: 'Toca para marcar comprado',
                child: contenido,
              ),
            )
          : contenido,
    );
  }
}

class _QuienAgrego extends ConsumerWidget {
  const _QuienAgrego({required this.vista});

  final VistaPresupuesto vista;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    final ocultos = montosOcultos(ref);
    return TarjetaModulo(
      key: const ValueKey('quien-agrego'),
      titulo: 'Quién agregó',
      icono: Icons.groups_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final a in vista.aportes)
            Padding(
              padding: EdgeInsets.only(bottom: e * 0.5),
              child: LineaConMontos(
                '${vista.nombreDe(a.personaId)}: ${a.productos} '
                '${a.productos == 1 ? 'producto' : 'productos'}'
                '${a.comprometidoCentavos > 0 ? ' · ${pesosTexto(ocultos, a.comprometidoCentavos)}' : ''}'
                '${a.sinPrecio > 0 ? ' · ${a.sinPrecio} sin precio' : ''}',
                estilo: v.lectura(tamano: 14, color: v.textoFuerte),
              ),
            ),
          SizedBox(height: e * 0.5),
          Text(
            'Es gasto del hogar: nadie debe nada por lo que agregó.',
            style: v.lectura(tamano: 13, color: v.textoTenue),
          ),
        ],
      ),
    );
  }
}
