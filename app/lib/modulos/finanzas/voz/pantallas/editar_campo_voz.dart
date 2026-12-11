/// Edición de **un solo campo** con un toque (spec fase-8 registro por voz,
/// 3.2 «Editando un campo» y 3.3 punto 6): una hoja inferior con solo ese
/// campo. Se **reutilizan** los selectores de la hoja de gasto (categorías con
/// búsqueda, fecha); no hay pantallas intermedias.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart'
    hide
        Semaforo,
        formatearCentavos,
        TipoLibro,
        VisibilidadLibro,
        puntosBaseEnCien;
import 'package:flutter/material.dart';

import '../../../../diseno/diseno.dart';
import '../../casos_uso/servicio_finanzas.dart' show comercioMaximo;
import '../../pantallas/comunes.dart' show elegirFecha;
import '../../pantallas/registro/hoja_gasto.dart' show ListaCategorias;
import 'tarjeta_voz.dart';

/// Un cambio a un borrador.
typedef CambioDeBorrador = BorradorMovimiento Function(BorradorMovimiento);

/// Abre el selector de [campo] para [b] y devuelve el cambio a aplicar (o
/// `null` si la persona no eligió nada).
Future<CambioDeBorrador?> elegirCampoDeVoz(
  BuildContext context, {
  required CampoTarjeta campo,
  required BorradorMovimiento b,
  required ContextoDeVoz ctx,
  required DatosFinanzas datos,
}) async {
  final n = NombresVoz(ctx);
  switch (campo) {
    case CampoTarjeta.monto:
      final c = await showModalBottomSheet<int>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => _HojaMonto(inicial: b.monto.valor ?? 0),
      );
      if (c == null || c <= 0 || c >= topeDeMontoCentavos) return null;
      return (BorradorMovimiento x) => x.copiar(monto: CampoVoz<int>(valor: c));
    case CampoTarjeta.categoria:
      final id = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => ListaCategorias(datos: datos),
      );
      if (id == null) return null;
      return (BorradorMovimiento x) => x.copiar(
        categoria: id.isEmpty
            ? const CampoVoz<String>.vacio()
            : CampoVoz<String>(valor: id),
      );
    case CampoTarjeta.cuenta:
      final cuentas = [
        for (final cu in ctx.cuentasPagables)
          if (b.tipo == TipoBorrador.gasto || cu.clase == ClaseCuenta.activo)
            cu,
      ];
      final id = await _elegirDeLista(
        context,
        titulo: b.tipo == TipoBorrador.gasto ? 'Cuenta' : 'Entra a',
        opciones: [
          for (final cu in cuentas)
            (
              cu.id,
              cu.nombre,
              ctx.libros.length > 1 ? n.libro(cu.libroId) : null,
            ),
        ],
        vacio: 'No hay cuentas donde registrar.',
      );
      if (id == null) return null;
      final libro = ctx.cuenta(id)?.libroId;
      if (libro == null) return null;
      return (BorradorMovimiento x) => x.copiar(
        cuenta: CampoVoz<String>(valor: id),
        libro: CampoVoz<String>(valor: libro),
      );
    case CampoTarjeta.libro:
      final id = await _elegirDeLista(
        context,
        titulo: 'Libro',
        opciones: [for (final l in ctx.libros) (l.id, l.nombre, null)],
        vacio: 'No tienes un libro donde registrar.',
      );
      if (id == null) return null;
      return (BorradorMovimiento x) => x.copiar(
        libro: CampoVoz<String>(valor: id),
        cuenta: ctx.cuenta(x.cuenta.valor)?.libroId == id
            ? x.cuenta
            : const CampoVoz<String>.faltante(),
      );
    case CampoTarjeta.fecha:
      final f = await elegirFecha(context, b.fecha.valor ?? ctx.hoy);
      if (f == null) return null;
      return (BorradorMovimiento x) => x.copiar(fecha: CampoVoz<Fecha>(valor: f));
    case CampoTarjeta.comercio:
      final t = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => _HojaComercio(inicial: b.comercio.valor ?? ''),
      );
      if (t == null) return null;
      final limpio = t.trim().replaceAll(RegExp(r'\s+'), ' ');
      return (BorradorMovimiento x) => x.copiar(
        comercio: limpio.isEmpty
            ? const CampoVoz<String>.vacio()
            : CampoVoz<String>(valor: limpio),
      );
    case CampoTarjeta.quienPago:
      final libro = b.libro.valor;
      final miembros = libro == null
          ? <PersonaDelHogar>[]
          : ctx.miembrosDe(libro);
      final id = await _elegirDeLista(
        context,
        titulo: 'Quién pagó',
        opciones: [
          for (final p in miembros)
            (p.id, p.id == ctx.personaId ? 'Tú' : p.nombre, null),
        ],
        vacio: 'Elige primero el libro.',
      );
      if (id == null) return null;
      return (BorradorMovimiento x) => x.copiar(realizadoPor: CampoVoz<String>(valor: id));
    case CampoTarjeta.paraQuien:
      final id = await _elegirDeLista(
        context,
        titulo: 'Para quién',
        opciones: [
          ('', 'Nadie', null),
          for (final p in ctx.personas) (p.id, p.nombre, null),
        ],
        vacio: 'No hay personas.',
      );
      if (id == null) return null;
      return (BorradorMovimiento x) => x.copiar(
        paraQuien: id.isEmpty
            ? const CampoVoz<String>.vacio()
            : CampoVoz<String>(valor: id),
      );
  }
}

Future<String?> _elegirDeLista(
  BuildContext context, {
  required String titulo,
  required List<(String, String, String?)> opciones,
  required String vacio,
}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => SafeArea(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Text(titulo, style: Theme.of(context).textTheme.titleLarge),
        ),
        Flexible(
          child: opciones.isEmpty
              ? Padding(padding: const EdgeInsets.all(16), child: Text(vacio))
              : ListView(
                  shrinkWrap: true,
                  children: [
                    for (final (id, nombre, detalle) in opciones)
                      ListTile(
                        key: ValueKey('opcion-$id'),
                        minTileHeight: zonaTactilMinima,
                        title: Text(nombre),
                        subtitle: detalle == null ? null : Text(detalle),
                        onTap: () => Navigator.of(context).pop(id),
                      ),
                  ],
                ),
        ),
      ],
    ),
  ),
);

class _HojaMonto extends StatefulWidget {
  const _HojaMonto({required this.inicial});
  final int inicial;

  @override
  State<_HojaMonto> createState() => _HojaMontoState();
}

class _HojaMontoState extends State<_HojaMonto> {
  late int _monto = widget.inicial;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                formatearCentavos(_monto),
                key: const ValueKey('voz-monto-editando'),
                style: v.numero(
                  tamano: 32,
                  peso: FontWeight.w600,
                  color: v.textoFuerte,
                ),
              ),
            ),
            const SizedBox(height: 8),
            TecladoMonto(
              centavosIniciales: widget.inicial,
              compacto: true,
              alCambiar: (c) => setState(() => _monto = c),
            ),
            const SizedBox(height: 8),
            FilledButton(
              key: const ValueKey('voz-monto-listo'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(zonaTactilMinima),
              ),
              onPressed: _monto > 0 && _monto < topeDeMontoCentavos
                  ? () => Navigator.of(context).pop(_monto)
                  : null,
              child: const Text('Listo'),
            ),
          ],
        ),
      ),
    );
  }
}

class _HojaComercio extends StatefulWidget {
  const _HojaComercio({required this.inicial});
  final String inicial;

  @override
  State<_HojaComercio> createState() => _HojaComercioState();
}

class _HojaComercioState extends State<_HojaComercio> {
  late final _c = TextEditingController(text: widget.inicial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      16,
      8,
      16,
      8 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const ValueKey('voz-comercio-campo'),
          controller: _c,
          autofocus: true,
          maxLength: comercioMaximo,
          enableSuggestions: false,
          autocorrect: false,
          decoration: const InputDecoration(labelText: 'Comercio'),
        ),
        FilledButton(
          key: const ValueKey('voz-comercio-listo'),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(zonaTactilMinima),
          ),
          onPressed: () => Navigator.of(context).pop(_c.text),
          child: const Text('Listo'),
        ),
      ],
    ),
  );
}
