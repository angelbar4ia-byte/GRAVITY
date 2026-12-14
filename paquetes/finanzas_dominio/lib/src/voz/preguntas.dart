/// La cola de preguntas (spec fase-8 registro por voz, 4.6): **solo lo que
/// falta**, en orden fijo y una a la vez.
///
/// Orden: monto → cuenta → libro → quién pagó → categoría → fecha (y, en el
/// libro representado, el motivo). Lo `probable` no interrumpe; lo `dudosa` o
/// `faltante` obligatorio sí. Si un borrador no tiene monto, solo se pregunta el
/// monto (no hay nada que guardar aún). Si varias tarjetas tienen la misma duda
/// (cuenta, libro, quién pagó, fecha, motivo) se pregunta **una vez**.
library;

import '../dinero.dart';
import '../libro.dart';
import 'contexto_de_voz.dart';
import 'modelos_voz.dart';

/// Máximo de botones de respuesta de una pregunta.
const int maximoDeBotones = 5;

String _etiquetaDeCuenta(ContextoDeVoz ctx, Cuenta c) {
  final repetida =
      ctx.cuentasPagables.where((o) => o.nombre == c.nombre).length > 1;
  if (!repetida) return c.nombre;
  final l = ctx.libro(c.libroId);
  return l == null ? c.nombre : '${c.nombre} · ${l.nombre}';
}

List<OpcionDeRespuesta> _opcionesDeCuenta(
  ContextoDeVoz ctx,
  BorradorMovimiento b,
) {
  final ids = b.cuenta.alternativas.isNotEmpty
      ? b.cuenta.alternativas
      : [
          for (final c in ctx.cuentasPagables)
            if (b.tipo == TipoBorrador.gasto || c.tipo != TipoCuenta.tarjeta)
              c.id,
        ];
  return [
    for (final id in ids.take(maximoDeBotones))
      if (ctx.cuenta(id) != null)
        OpcionDeRespuesta(
          id: id,
          etiqueta: _etiquetaDeCuenta(ctx, ctx.cuenta(id)!),
        ),
    if (b.cuenta.alternativas.isEmpty)
      const OpcionDeRespuesta(id: OpcionDeRespuesta.otra, etiqueta: 'Otra'),
  ];
}

List<OpcionDeRespuesta> _opcionesDeCategoria(
  ContextoDeVoz ctx,
  BorradorMovimiento b,
) {
  final ids = <String>[
    ...b.categoria.alternativas,
    for (final s in ctx.categoriasSugeridas)
      if (!b.categoria.alternativas.contains(s)) s,
  ];
  return [
    for (final id in ids.take(maximoDeBotones))
      if (ctx.categorias.porId(id) != null)
        OpcionDeRespuesta(id: id, etiqueta: ctx.categorias.ruta(id)),
    const OpcionDeRespuesta(
      id: OpcionDeRespuesta.porClasificar,
      etiqueta: 'Por clasificar',
    ),
  ];
}

List<OpcionDeRespuesta> _opcionesDeQuienPago(
  ContextoDeVoz ctx,
  BorradorMovimiento b,
) {
  final libroId = b.libro.valor;
  final personas = libroId == null ? ctx.personas : ctx.miembrosDe(libroId);
  return [
    for (final p in personas.take(maximoDeBotones))
      OpcionDeRespuesta(id: p.id, etiqueta: p.nombre),
  ];
}

List<OpcionDeRespuesta> _opcionesDeMonto(BorradorMovimiento b) => [
  for (final c in b.monto.alternativas)
    OpcionDeRespuesta(
      id: '$c',
      etiqueta: '\$${formatearCentavos(c)}',
      centavos: c,
    ),
];

List<OpcionDeRespuesta> _opcionesDeFecha() => const [
  OpcionDeRespuesta(id: 'hoy', etiqueta: 'Hoy'),
  OpcionDeRespuesta(id: 'ayer', etiqueta: 'Ayer'),
  OpcionDeRespuesta(id: 'antier', etiqueta: 'Antier'),
  OpcionDeRespuesta(id: OpcionDeRespuesta.otroDia, etiqueta: 'Otro día'),
];

typedef _Cruda = ({
  TipoPreguntaVoz tipo,
  int indice,
  List<OpcionDeRespuesta> opciones,
});

/// Las preguntas pendientes de [borradores], en el orden fijo de 4.6.
List<PreguntaPendiente> calcularPreguntas(
  ContextoDeVoz ctx,
  List<BorradorMovimiento> borradores,
) {
  final crudas = <_Cruda>[];
  for (var i = 0; i < borradores.length; i++) {
    final b = borradores[i];
    void agregar(TipoPreguntaVoz tipo, List<OpcionDeRespuesta> opciones) =>
        crudas.add((tipo: tipo, indice: i, opciones: opciones));
    if (b.monto.pideRespuesta || b.monto.valor == null) {
      agregar(TipoPreguntaVoz.monto, _opcionesDeMonto(b));
      continue;
    }
    final sinCuenta = b.cuenta.pideRespuesta || b.cuenta.valor == null;
    if (sinCuenta) agregar(TipoPreguntaVoz.cuenta, _opcionesDeCuenta(ctx, b));
    if ((b.libro.pideRespuesta || b.libro.valor == null) && !sinCuenta) {
      agregar(TipoPreguntaVoz.libro, [
        for (final l in ctx.libros.take(maximoDeBotones))
          OpcionDeRespuesta(id: l.id, etiqueta: l.nombre),
      ]);
    }
    if (b.realizadoPor.pideRespuesta || b.realizadoPor.valor == null) {
      agregar(TipoPreguntaVoz.quienPago, _opcionesDeQuienPago(ctx, b));
    }
    if (b.tipo == TipoBorrador.gasto && b.categoria.pideRespuesta) {
      agregar(TipoPreguntaVoz.categoria, _opcionesDeCategoria(ctx, b));
    }
    if (b.fecha.pideRespuesta || b.fecha.valor == null) {
      agregar(TipoPreguntaVoz.fecha, _opcionesDeFecha());
    }
    if (b.motivo.pideRespuesta) {
      agregar(TipoPreguntaVoz.motivo, const []);
    }
  }
  const agrupables = {
    TipoPreguntaVoz.cuenta,
    TipoPreguntaVoz.libro,
    TipoPreguntaVoz.quienPago,
    TipoPreguntaVoz.fecha,
    TipoPreguntaVoz.motivo,
  };
  final grupos = <String, List<String>>{};
  final primeros = <String, int>{};
  final tipos = <String, TipoPreguntaVoz>{};
  final opciones = <String, List<OpcionDeRespuesta>>{};
  for (final c in crudas) {
    final clave = agrupables.contains(c.tipo)
        ? '${c.tipo.index}|${[for (final o in c.opciones) o.id].join(',')}'
        : '${c.tipo.index}|${borradores[c.indice].id}';
    grupos.putIfAbsent(clave, () => []).add(borradores[c.indice].id);
    primeros.putIfAbsent(clave, () => c.indice);
    tipos[clave] = c.tipo;
    opciones[clave] = c.opciones;
  }
  final claves = grupos.keys.toList()
    ..sort((a, b) {
      final t = tipos[a]!.index.compareTo(tipos[b]!.index);
      return t != 0 ? t : primeros[a]!.compareTo(primeros[b]!);
    });
  return [
    for (final k in claves)
      PreguntaPendiente(
        tipo: tipos[k]!,
        borradorIds: grupos[k]!,
        opciones: opciones[k]!,
      ),
  ];
}
