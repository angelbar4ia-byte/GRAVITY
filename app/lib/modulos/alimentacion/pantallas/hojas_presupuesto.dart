/// Hojas de captura del presupuesto de comida: agregar o editar un producto,
/// marcar comprado con lo que dice el ticket, fijar o quitar el monto semanal y
/// cerrar la compra en Finanzas.
///
/// Reglas de la hoja (especificación, secciones 2 y 6):
/// - Menos de 10 segundos para agregar: nombre, cantidad (1 por omisión) y
///   precio **opcional** («lo pongo después»). La tienda y la unidad también
///   son opcionales (sección 19): vacías no estorban y se mandan como `null`.
/// - Nunca se bloquea nada. Si la lista pasa del monto se **dice** antes de
///   confirmar, con dos botones del mismo peso: «Agregar de todos modos» y
///   «Revisar la lista». Sin «Cancelar» alarmante ni rojo.
/// - Los botones van en columna a todo el ancho: con letra 2.0 en 360 dp no se
///   cortan, y cada uno mide 48 dp o más.
library;

import 'package:alimentacion_dominio/alimentacion_dominio.dart' as dom;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../diseno/diseno.dart';
import '../../../nucleo/contratos/roles.dart';
import '../casos_uso/captura_presupuesto.dart';
import '../casos_uso/libro_casa.dart';
import '../casos_uso/servicio_presupuesto_simple.dart';
import '../datos/libro_casa.dart';
import '../datos/modelos.dart' show CuentaPago;
import '../estado/proveedores_presupuesto.dart';
import 'campos_tienda_unidad.dart';
import 'presupuesto_comun.dart';

Future<T?> _hoja<T>(BuildContext context, Widget cuerpo) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => TemaModulo(
        modulo: Modulo.alimentacion,
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: cuerpo,
          ),
        ),
      ),
    );

/// Agrega un producto, o edita [item] si se da. Devuelve el producto guardado.
Future<dom.ItemLista?> mostrarHojaProducto(
  BuildContext context,
  VistaPresupuesto vista, {
  dom.ItemLista? item,
}) => _hoja<dom.ItemLista>(context, HojaProducto(vista: vista, item: item));

/// Marca comprado un pendiente. Devuelve el producto ya comprado.
Future<dom.ItemLista?> mostrarHojaMarcar(
  BuildContext context,
  dom.ItemLista item,
) => _hoja<dom.ItemLista>(context, HojaMarcar(item: item));

/// Fija, reemplaza o quita el monto semanal. Devuelve `true` si cambió.
Future<bool?> mostrarHojaMonto(BuildContext context, VistaPresupuesto vista) =>
    _hoja<bool>(context, HojaMonto(vista: vista));

/// Ofrece registrar la compra en el libro de la casa (con confirmación).
Future<ResultadoRegistroLote?> mostrarHojaCierre(
  BuildContext context,
  VistaPresupuesto vista,
) => _hoja<ResultadoRegistroLote>(context, HojaCierre(vista: vista));

TextStyle _titulo(BuildContext context) =>
    ValoresDiseno.de(context).titulo(tamano: 18);

Widget _texto(BuildContext context, String t, {bool tenue = true}) {
  final v = ValoresDiseno.de(context);
  return LineaConMontos(
    t,
    estilo: v.lectura(
      tamano: 14,
      color: tenue ? v.textoTenue : v.textoFuerte,
    ),
  );
}

Widget _lineaError(BuildContext context, String t) {
  final v = ValoresDiseno.de(context);
  return Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Text(
      t,
      key: const ValueKey('error-hoja'),
      style: v.lectura(tamano: 14, color: v.alerta, peso: FontWeight.w600),
    ),
  );
}

const _decimal = TextInputType.numberWithOptions(decimal: true);

// ---------------------------------------------------------------------------
// Agregar o editar un producto
// ---------------------------------------------------------------------------

class HojaProducto extends ConsumerStatefulWidget {
  const HojaProducto({super.key, required this.vista, this.item});

  final VistaPresupuesto vista;

  /// `null`: producto nuevo.
  final dom.ItemLista? item;

  @override
  ConsumerState<HojaProducto> createState() => _HojaProductoState();
}

class _HojaProductoState extends ConsumerState<HojaProducto> {
  late final TextEditingController _nombre = TextEditingController(
    text: widget.item?.nombre ?? '',
  );
  late final TextEditingController _cantidad = TextEditingController(
    text: widget.item == null
        ? '1'
        : dom.cantidadATexto(widget.item!.cantidadMilesimas),
  );
  late final TextEditingController _precio = TextEditingController(
    text: widget.item?.precioUnitarioCentavos == null
        ? ''
        : centavosAEditable(widget.item!.precioUnitarioCentavos!),
  );
  late final TextEditingController _tienda = TextEditingController(
    text: widget.item?.comercio ?? '',
  );
  late dom.UnidadCompra? _unidad = widget.item?.unidad;
  String? _error;
  bool _guardando = false;

  bool get _editando => widget.item != null;

  @override
  void dispose() {
    _nombre.dispose();
    _cantidad.dispose();
    _precio.dispose();
    _tienda.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    if (_guardando) return;
    final servicio = ref.read(servicioPresupuestoSimpleProvider);
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      final cantidad = cantidadObligatoria(_cantidad.text);
      final precio = precioOpcional(_precio.text);
      // Vacío es «sin tienda» (se manda null, nunca ''); si antes tenía una,
      // se pide quitarla.
      final tienda = _tienda.text.trim().isEmpty ? null : _tienda.text;
      final guardado = _editando
          ? await servicio.editar(
              widget.item!.id,
              nombre: _nombre.text,
              cantidadMilesimas: cantidad,
              precioUnitarioCentavos: precio,
              quitarPrecio: precio == null && widget.item!.tienePrecio,
              comercio: tienda,
              unidad: _unidad,
              quitarComercio: tienda == null && widget.item!.comercio != null,
              quitarUnidad: _unidad == null && widget.item!.unidad != null,
            )
          : await servicio.agregar(
              nombre: _nombre.text,
              cantidadMilesimas: cantidad,
              precioUnitarioCentavos: precio,
              semanaVista: widget.vista.semana,
              comercio: tienda,
              unidad: _unidad,
            );
      ref.read(versionPresupuestoProvider.notifier).state++;
      if (mounted) Navigator.pop(context, guardado);
    } catch (e) {
      if (mounted) {
        setState(() {
          _guardando = false;
          _error = mensajeDeError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final ocultos = montosOcultos(ref);
    final servicio = ref.watch(servicioPresupuestoSimpleProvider);
    final cantidad = cantidadAMilesimas(_cantidad.text);
    final precioTexto = _precio.text.trim();
    final precioLeido = precioTexto.isEmpty ? null : pesosACentavos(precioTexto);
    final precioValido =
        precioTexto.isEmpty ||
        (precioLeido != null &&
            precioLeido >= 1 &&
            precioLeido <= dom.maxPrecioUnitarioCentavos);
    final total = (cantidad != null && precioLeido != null && precioValido)
        ? dom.totalDeRenglon(precioLeido, cantidad)
        : null;
    final aviso = _editando
        ? null
        : servicio.avisoAlAgregar(
            widget.vista,
            nombre: _nombre.text,
            cantidadMilesimas: cantidad,
            precioUnitarioCentavos: precioValido ? precioLeido : null,
          );
    final sim = aviso?.simulacion;
    final avisoPasa =
        sim != null && !sim.sinPrecio && sim.costoCentavos > 0 && sim.pasaDelMonto;

    final quien = _editando
        ? 'Lo agregó ${widget.vista.nombreDe(widget.item!.agregadoPorId)}. '
              'Es gasto del hogar.'
        : 'Lo agregas tú. Es gasto del hogar, no de una persona.';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _editando ? 'Editar producto' : 'Agregar a la lista',
          style: _titulo(context),
        ),
        const SizedBox(height: 4),
        _texto(context, quien),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('campo-nombre'),
          controller: _nombre,
          autofocus: !_editando,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.next,
          inputFormatters: [
            LengthLimitingTextInputFormatter(dom.maxNombreProducto),
          ],
          decoration: const InputDecoration(labelText: 'Producto'),
          onChanged: (_) => setState(() => _error = null),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('campo-cantidad'),
          controller: _cantidad,
          keyboardType: _decimal,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: 'Cantidad',
            errorText: cantidad == null || cantidad < 1
                ? 'Escribe una cantidad, por ejemplo 2 o 0.75'
                : null,
          ),
          onChanged: (_) => setState(() => _error = null),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('campo-precio'),
          controller: _precio,
          keyboardType: _decimal,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            labelText: 'Precio por unidad (opcional)',
            prefixText: '\$ ',
            helperText: 'Si no lo sabes, déjalo vacío y lo pones después.',
            helperMaxLines: 3,
            errorText: precioValido
                ? null
                : 'Escribe el precio en pesos, de \$0.01 a \$100,000.00',
            errorMaxLines: 3,
          ),
          onChanged: (_) => setState(() => _error = null),
        ),
        const SizedBox(height: 12),
        CamposTiendaUnidad(
          llaveTienda: const ValueKey('campo-tienda'),
          llaveUnidad: const ValueKey('campo-unidad'),
          tienda: _tienda,
          unidad: _unidad,
          alCambiarTienda: () => setState(() => _error = null),
          alCambiarUnidad: (u) => setState(() {
            _unidad = u;
            _error = null;
          }),
        ),
        if (total != null) ...[
          const SizedBox(height: 8),
          LineaConMontos(
            'Total del renglón: ${pesosTexto(ocultos, total)}',
            estilo: v.lectura(
              tamano: 15,
              peso: FontWeight.w600,
              color: v.textoFuerte,
            ),
          ),
        ],
        if (sim != null) ...[
          const SizedBox(height: 8),
          _AvisoRestante(
            simulacion: sim,
            ocultos: ocultos,
            propio: widget.vista.esDePersona,
          ),
        ],
        if (aviso != null && aviso.yaEnLista) ...[
          const SizedBox(height: 8),
          _texto(
            context,
            'Ya hay «${dom.limpiarNombre(_nombre.text)}» en la lista. Puedes '
            'agregarlo otra vez si lo necesitas.',
          ),
        ],
        if (aviso != null && aviso.yaEnMenu) ...[
          const SizedBox(height: 8),
          _texto(
            context,
            'Ya está en el menú de la semana: agregarlo aquí lo restaría '
            'dos veces del monto.',
          ),
        ],
        if (_error != null) _lineaError(context, _error!),
        const SizedBox(height: 16),
        if (avisoPasa) ...[
          // Dos botones del mismo peso: ninguno empuja a una decisión.
          OutlinedButton(
            key: const ValueKey('agregar-de-todos-modos'),
            onPressed: _guardando ? null : _guardar,
            child: const Text('Agregar de todos modos'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            key: const ValueKey('revisar-la-lista'),
            onPressed: _guardando ? null : () => Navigator.pop(context),
            child: const Text('Revisar la lista'),
          ),
        ] else
          FilledButton(
            key: const ValueKey('guardar-producto'),
            onPressed: _guardando ? null : _guardar,
            child: Text(_editando ? 'Guardar cambios' : 'Agregar a la lista'),
          ),
      ],
    );
  }
}

/// Cómo quedaría la semana con el producto, en frases sin culpa.
class _AvisoRestante extends StatelessWidget {
  const _AvisoRestante({
    required this.simulacion,
    required this.ocultos,
    this.propio = false,
  });

  final dom.SimulacionAgregado simulacion;
  final bool ocultos;

  /// Se mira el monto propio de la persona (solo cuenta lo que ella agrega).
  final bool propio;

  @override
  Widget build(BuildContext context) {
    final s = simulacion;
    final String texto;
    final delMonto = propio ? 'de tu monto' : 'del monto de la semana';
    if (s.sinPrecio) {
      texto = propio
          ? 'Sin precio no suma a tu monto.'
          : 'Sin precio no suma al monto de la semana.';
    } else if (s.pasaDelMonto) {
      final cuanto = pesosTexto(ocultos, s.sobregiroDespuesCentavos);
      texto = s.yaEstabaPasado
          ? '${propio ? 'Lo que agregas ya pasaba de tu monto' : 'La lista ya pasaba del monto'}. '
                'Con esto pasa $cuanto. Puedes quitar algo, subir el monto o '
                'dejarlo así.'
          : 'Con esto ${propio ? 'lo que agregas' : 'la lista'} pasa '
                '$cuanto $delMonto. Puedes quitar algo, subir el monto o '
                'dejarlo así.';
    } else if (s.restanteDespuesCentavos != null) {
      texto =
          'Con esto quedarían '
          '${pesosTexto(ocultos, s.restanteDespuesCentavos!)} $delMonto.';
    } else {
      return const SizedBox.shrink();
    }
    return Container(
      key: const ValueKey('aviso-restante'),
      child: _texto(context, texto, tenue: false),
    );
  }
}

// ---------------------------------------------------------------------------
// Marcar comprado
// ---------------------------------------------------------------------------

class HojaMarcar extends ConsumerStatefulWidget {
  const HojaMarcar({super.key, required this.item});

  final dom.ItemLista item;

  @override
  ConsumerState<HojaMarcar> createState() => _HojaMarcarState();
}

class _HojaMarcarState extends ConsumerState<HojaMarcar> {
  late final TextEditingController _cantidad = TextEditingController(
    text: dom.cantidadATexto(widget.item.cantidadMilesimas),
  );
  late final TextEditingController _precio = TextEditingController(
    text: widget.item.precioUnitarioCentavos == null
        ? ''
        : centavosAEditable(widget.item.precioUnitarioCentavos!),
  );
  // La tienda y la unidad planeadas (si las hay) se ofrecen ya puestas; la
  // persona pone las reales del ticket.
  late final TextEditingController _tienda = TextEditingController(
    text: widget.item.comercio ?? '',
  );
  late dom.UnidadCompra? _unidad = widget.item.unidad;
  String? _error;
  bool _guardando = false;

  @override
  void dispose() {
    _cantidad.dispose();
    _precio.dispose();
    _tienda.dispose();
    super.dispose();
  }

  Future<void> _marcar() async {
    if (_guardando) return;
    final servicio = ref.read(servicioPresupuestoSimpleProvider);
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      // Vacío es «sin tienda»: se manda null (nunca ''), o se pide quitarla.
      final tienda = _tienda.text.trim().isEmpty ? null : _tienda.text;
      final comprado = await servicio.marcarComprado(
        widget.item.id,
        cantidadMilesimas: cantidadObligatoria(_cantidad.text),
        precioUnitarioCentavos: precioOpcional(_precio.text),
        comercio: tienda,
        unidad: _unidad,
        quitarComercio: tienda == null && widget.item.comercio != null,
        quitarUnidad: _unidad == null && widget.item.unidad != null,
      );
      ref.read(versionPresupuestoProvider.notifier).state++;
      if (mounted) Navigator.pop(context, comprado);
    } catch (e) {
      if (mounted) {
        setState(() {
          _guardando = false;
          _error = mensajeDeError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final ocultos = montosOcultos(ref);
    final cantidad = cantidadAMilesimas(_cantidad.text);
    final precioTexto = _precio.text.trim();
    final precio = precioTexto.isEmpty ? null : pesosACentavos(precioTexto);
    final total = (cantidad != null && precio != null && precio >= 1)
        ? dom.totalDeRenglon(precio, cantidad)
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Marcar comprado', style: _titulo(context)),
        const SizedBox(height: 4),
        Text(
          widget.item.nombre,
          style: v.lectura(tamano: 16, peso: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        _texto(
          context,
          'Pon lo que dice el ticket: ahí manda el precio real.',
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('marcar-cantidad'),
          controller: _cantidad,
          keyboardType: _decimal,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(labelText: 'Cantidad comprada'),
          onChanged: (_) => setState(() => _error = null),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('marcar-precio'),
          controller: _precio,
          keyboardType: _decimal,
          textInputAction: TextInputAction.done,
          decoration: const InputDecoration(
            labelText: 'Precio por unidad',
            prefixText: '\$ ',
            helperText: 'Vacío: queda comprado sin precio y no suma.',
            helperMaxLines: 2,
          ),
          onChanged: (_) => setState(() => _error = null),
        ),
        const SizedBox(height: 12),
        CamposTiendaUnidad(
          llaveTienda: const ValueKey('marcar-tienda'),
          llaveUnidad: const ValueKey('marcar-unidad'),
          tienda: _tienda,
          unidad: _unidad,
          ayuda: 'Dónde lo compraste. Sirve para comparar precios entre '
              'tiendas; no sale de la app.',
          alCambiarTienda: () => setState(() => _error = null),
          alCambiarUnidad: (u) => setState(() {
            _unidad = u;
            _error = null;
          }),
        ),
        if (total != null) ...[
          const SizedBox(height: 8),
          LineaConMontos(
            'Total del renglón: ${pesosTexto(ocultos, total)}',
            estilo: v.lectura(
              tamano: 15,
              peso: FontWeight.w600,
              color: v.textoFuerte,
            ),
          ),
        ],
        if (_error != null) _lineaError(context, _error!),
        const SizedBox(height: 16),
        FilledButton(
          key: const ValueKey('confirmar-comprado'),
          onPressed: _guardando ? null : _marcar,
          child: const Text('Marcar comprado'),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Ahora no'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Monto semanal (del hogar o propio) y aviso «Ya casi»
// ---------------------------------------------------------------------------

class HojaMonto extends ConsumerStatefulWidget {
  const HojaMonto({super.key, required this.vista});

  final VistaPresupuesto vista;

  @override
  ConsumerState<HojaMonto> createState() => _HojaMontoState();
}

class _HojaMontoState extends ConsumerState<HojaMonto> {
  late final TextEditingController _monto = TextEditingController(
    text: widget.vista.resumen?.montoCentavos == null
        ? ''
        : centavosAEditable(widget.vista.resumen!.montoCentavos!),
  );

  /// El aviso «Ya casi» como porcentaje del monto (10 por omisión).
  late final TextEditingController _umbral = TextEditingController(
    text: puntosBaseAPorcentaje(widget.vista.umbralCercaPuntosBase),
  );
  String? _error;
  bool _guardando = false;

  @override
  void dispose() {
    _monto.dispose();
    _umbral.dispose();
    super.dispose();
  }

  Future<void> _accion(Future<void> Function() hacer) async {
    if (_guardando) return;
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await hacer();
      ref.read(versionPresupuestoProvider.notifier).state++;
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _guardando = false;
          _error = mensajeDeError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final servicio = ref.watch(servicioPresupuestoSimpleProvider);
    final vista = widget.vista;
    final rango = rangoDeSemana(vista.semana);
    final hayMonto = vista.resumen?.montoCentavos != null;
    final propio = vista.esDePersona;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          propio ? 'Mi monto semanal de comida' : 'Monto semanal de comida',
          style: _titulo(context),
        ),
        const SizedBox(height: 4),
        _texto(
          context,
          propio
              ? 'Es tu monto propio: solo resta lo que agregas tú a la lista. '
                    'El monto del hogar sigue existiendo aparte. Vale desde la '
                    'semana del $rango y las siguientes, hasta que lo '
                    'cambies. Las semanas anteriores no cambian.'
              : 'Es el monto de todo el hogar. Vale desde la semana del $rango '
                    'y las siguientes, hasta que lo cambies. Las semanas '
                    'anteriores no cambian.',
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('campo-monto'),
          controller: _monto,
          autofocus: true,
          keyboardType: _decimal,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'Monto por semana',
            prefixText: '\$ ',
          ),
          onChanged: (_) => setState(() => _error = null),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('campo-umbral'),
          controller: _umbral,
          keyboardType: _decimal,
          textInputAction: TextInputAction.done,
          decoration: const InputDecoration(
            labelText: 'Aviso «Ya casi» (% del monto)',
            suffixText: '%',
            helperText:
                'Aparece «Ya casi» cuando queda este porcentaje del monto o '
                'menos. Vacío deja el de siempre (10 % la primera vez).',
            helperMaxLines: 4,
            errorMaxLines: 3,
          ),
          onChanged: (_) => setState(() => _error = null),
        ),
        if (_error != null) _lineaError(context, _error!),
        const SizedBox(height: 16),
        FilledButton(
          key: const ValueKey('guardar-monto'),
          onPressed: _guardando
              ? null
              : () => _accion(
                  () => servicio.fijarMonto(
                    vista.semana,
                    montoObligatorio(_monto.text),
                    personaId: vista.personaId,
                    umbralCercaPuntosBase: umbralOpcional(_umbral.text),
                  ),
                ),
          child: Text(hayMonto ? 'Guardar cambios' : 'Fijar monto'),
        ),
        if (vista.puedeQuitarMonto) ...[
          const SizedBox(height: 8),
          TextButton(
            key: const ValueKey('quitar-monto'),
            onPressed: _guardando
                ? null
                : () => _accion(
                    () => servicio.quitarMonto(
                      vista.semana,
                      personaId: vista.personaId,
                    ),
                  ),
            child: const Text('Quitar el monto de esta semana'),
          ),
          const SizedBox(height: 4),
          _texto(
            context,
            'Después de quitarlo, la semana usa el monto anterior; si no hay '
            'ninguno, queda sin monto y la lista sigue sumando lo que anotes.',
          ),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Cierre de la compra en Finanzas
// ---------------------------------------------------------------------------

class HojaCierre extends ConsumerStatefulWidget {
  const HojaCierre({super.key, required this.vista});

  final VistaPresupuesto vista;

  @override
  ConsumerState<HojaCierre> createState() => _HojaCierreState();
}

class _HojaCierreState extends ConsumerState<HojaCierre> {
  late Future<OpcionesCierreCompra> _opciones = ref
      .read(servicioPresupuestoSimpleProvider)
      .opcionesDeCierre();
  String? _cuentaId;

  /// Con varios libros compartidos: el que la persona eligió y sus cuentas.
  String? _libroId;
  Future<List<CuentaPago>>? _cuentasDelLibro;
  String? _error;
  bool _guardando = false;

  /// El servidor respondió `AL007` (no hay libro guardado ni un único
  /// compartido): se muestra el selector y, al confirmar, se guarda la elección
  /// con `ali_fijar_libro_casa` y se reintenta el cierre con el mismo
  /// movimiento.
  ErrorLibroCasaPorElegir? _reintento;

  /// Los libros del selector de `AL007`: los que trajo el error o, si no
  /// llegaron, los que lee el servicio.
  Future<OpcionesCierreCompra> _opcionesParaElegir(
    ErrorLibroCasaPorElegir e,
  ) async {
    var libros = e.opciones;
    if (libros.isEmpty) {
      libros = (await ref
              .read(servicioPresupuestoSimpleProvider)
              .libroCasa
              .situacion())
          .opciones;
    }
    return OpcionesCierreCompra(
      libro: null,
      cuentas: const [],
      situacion: SituacionLibroCasa(
        estado: libros.isEmpty
            ? EstadoLibroCasa.sinLibros
            : EstadoLibroCasa.variosSinElegir,
        opciones: libros,
        puedeElegir: true,
      ),
    );
  }

  void _elegirLibro(String? id) {
    if (id == null) return;
    setState(() {
      _libroId = id;
      _cuentaId = null;
      _error = null;
      _cuentasDelLibro = ref
          .read(servicioPresupuestoSimpleProvider)
          .cuentasDeLibro(id);
    });
  }

  /// Un solo paso: el servidor registra el gasto y liga los productos juntos
  /// (o no deja nada). Se manda el total que se ve en esta hoja.
  Future<void> _registrar() async {
    if (_guardando) return;
    final servicio = ref.read(servicioPresupuestoSimpleProvider);
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      final r = await servicio.registrarCompraEnFinanzas(
        semana: widget.vista.semana,
        cuentaPagoId: _cuentaId ?? '',
        confirmado: widget.vista.lote,
        libroId: _libroId,
        reintento: _reintento,
      );
      ref.read(versionPresupuestoProvider.notifier).state++;
      // El libro quedó guardado: Ajustes de Finanzas lo vuelve a leer.
      ref.invalidate(libroCasaProvider);
      if (mounted) Navigator.pop(context, r);
    } on ErrorLibroCasaPorElegir catch (e) {
      // `AL007`: se deja elegir el libro (selector) y se reintenta el cierre.
      if (mounted) {
        setState(() {
          _guardando = false;
          _error = null;
          _reintento = e;
          _libroId = null;
          _cuentaId = null;
          _cuentasDelLibro = null;
          _opciones = _opcionesParaElegir(e);
        });
      }
    } catch (e) {
      // Un rechazo del servidor (un precio cambió, un producto ya no está
      // comprado…) llega con su motivo y no deja nada registrado: se corrige
      // la lista y se vuelve a cerrar.
      if (mounted) {
        ref.read(versionPresupuestoProvider.notifier).state++;
        setState(() {
          _guardando = false;
          _error = mensajeDeError(e);
        });
      }
    }
  }

  Widget _soloAviso(String texto) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      _texto(context, texto),
      const SizedBox(height: 12),
      FilledButton(
        key: const ValueKey('entendido'),
        onPressed: () => Navigator.pop(context),
        child: const Text('Entendido'),
      ),
    ],
  );

  /// La cuenta de pago y el botón de confirmar, ya con el libro decidido.
  List<Widget> _formularioDeCuenta(
    OpcionesCierreCompra o,
    LibroCasaAlimentacion libro,
    List<CuentaPago> cuentas,
  ) {
    final ocultos = montosOcultos(ref);
    final lote = widget.vista.lote;
    if (cuentas.isEmpty) {
      return [
        _texto(
          context,
          'No hay una cuenta de pago disponible en «${libro.nombre}». '
          'Agrégala en Finanzas y vuelve a intentar.',
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Entendido'),
        ),
      ];
    }
    _cuentaId ??= cuentas
        .where((c) => c.porOmision)
        .map((c) => c.id)
        .followedBy(cuentas.map((c) => c.id))
        .firstOrNull;
    final unico = o.situacion?.estado == EstadoLibroCasa.unicoSinGuardar;
    return [
      _texto(
        context,
        'Se registra un solo gasto de Alimentación en «${libro.nombre}» por '
        '${pesosTexto(ocultos, lote.totalCentavos)} '
        '(${lote.productos} '
        '${lote.productos == 1 ? 'producto' : 'productos'}). No se '
        'registra nada hasta que lo confirmes.',
        tenue: false,
      ),
      if (unico) ...[
        const SizedBox(height: 8),
        Text(
          '«${libro.nombre}» es el único libro compartido del hogar: se usa '
          'como el libro de la casa y queda guardado.',
          key: const ValueKey('nota-libro-unico'),
          style: ValoresDiseno.de(
            context,
          ).lectura(tamano: 14, color: ValoresDiseno.de(context).textoTenue),
        ),
      ],
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        key: const ValueKey('cuenta-de-pago'),
        initialValue: _cuentaId,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Pagado con'),
        items: [
          for (final c in cuentas)
            DropdownMenuItem(
              value: c.id,
              child: Text(c.nombre, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (c) => setState(() => _cuentaId = c),
      ),
      if (lote.sinPrecio > 0) ...[
        const SizedBox(height: 8),
        _texto(
          context,
          '${lote.sinPrecio} '
          '${lote.sinPrecio == 1 ? 'compra sin precio no entra' : 'compras sin precio no entran'}: '
          'ponles precio y se ofrecen después.',
        ),
      ],
      if (_error != null) _lineaError(context, _error!),
      const SizedBox(height: 16),
      FilledButton(
        key: const ValueKey('confirmar-registro'),
        onPressed: _guardando ? null : _registrar,
        child: const Text('Registrar el gasto'),
      ),
      const SizedBox(height: 8),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Ahora no'),
      ),
    ];
  }

  /// Hay varios libros compartidos y todavía no se eligió el de la casa.
  List<Widget> _elegirElLibro(OpcionesCierreCompra o) {
    final libros = o.librosPorElegir;
    final elegido = libros.where((l) => l.id == _libroId).firstOrNull;
    return [
      if (_reintento != null) ...[
        KeyedSubtree(
          key: const ValueKey('aviso-libro-sin-elegir'),
          child: _texto(
            context,
            'Falta elegir el libro de la casa para registrar esta compra. No '
            'se registró nada todavía.',
            tenue: false,
          ),
        ),
        const SizedBox(height: 8),
      ],
      _texto(
        context,
        'Tu hogar tiene varios libros compartidos. Elige cuál es el libro de '
        'la casa: ahí se registra el gasto de la compra. La elección queda '
        'guardada y la cambias después en Ajustes de Finanzas.',
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        key: const ValueKey('libro-de-la-casa'),
        initialValue: _libroId,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Libro de la casa'),
        items: [
          for (final l in libros)
            DropdownMenuItem(
              value: l.id,
              child: Text(l.nombre, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: _elegirLibro,
      ),
      const SizedBox(height: 12),
      if (elegido == null)
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Ahora no'),
        )
      else
        FutureBuilder<List<CuentaPago>>(
          future: _cuentasDelLibro,
          builder: (context, snap) {
            if (snap.hasError) {
              return _texto(
                context,
                'No pudimos leer las cuentas de «${elegido.nombre}». Elige el '
                'libro otra vez.',
              );
            }
            if (!snap.hasData) return const EstadoCargando();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: _formularioDeCuenta(o, elegido, snap.data!),
            );
          },
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<OpcionesCierreCompra>(
      future: _opciones,
      builder: (context, snap) {
        final children = <Widget>[
          Text('Registrar la compra en Finanzas', style: _titulo(context)),
          const SizedBox(height: 8),
        ];
        if (snap.hasError) {
          children
            ..add(
              _texto(
                context,
                'No pudimos leer el libro de la casa. Intenta de nuevo.',
              ),
            )
            ..add(const SizedBox(height: 12))
            ..add(
              OutlinedButton(
                onPressed: () => setState(() {
                  final r = _reintento;
                  _opciones = r != null
                      ? _opcionesParaElegir(r)
                      : ref
                            .read(servicioPresupuestoSimpleProvider)
                            .opcionesDeCierre();
                }),
                child: const Text('Reintentar'),
              ),
            );
        } else if (!snap.hasData) {
          children.add(const EstadoCargando());
        } else {
          final o = snap.data!;
          final estado = o.situacion?.estado;
          if (estado == EstadoLibroCasa.sinLibros ||
              estado == EstadoLibroCasa.noDisponible ||
              (o.libro == null && !o.hayQueElegirLibro)) {
            children.add(
              _soloAviso(
                estado == EstadoLibroCasa.noDisponible
                    ? 'El libro de la casa todavía no está activo en tu hogar. '
                          'Mientras tanto puedes registrar la compra en '
                          'Finanzas a mano.'
                    : 'Todavía no hay un libro de la casa: no hay un libro '
                          'compartido en Finanzas. Créalo allá y vuelve a '
                          'cerrar la compra; mientras tanto puedes registrarla '
                          'a mano.',
              ),
            );
          } else if (o.seGuardaAlCerrar && !o.puedeGuardarLibro) {
            // Quien no puede dejar guardado el libro (`ali_fijar_libro_casa`
            // es del dueño y la pareja) lo ve explicado, no un error.
            children.add(_soloAviso(mensajeNoEligeElLibro));
          } else if (o.hayQueElegirLibro) {
            children.addAll(_elegirElLibro(o));
          } else {
            children.addAll(
              _formularioDeCuenta(o, o.libro!, o.cuentas),
            );
          }
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: children,
        );
      },
    );
  }
}
