/// Guardar un lote de tarjetas de voz (spec fase-8 registro por voz, 6.2).
///
/// **No duplica reglas**: arma cada movimiento con las mismas funciones que el
/// registro manual ([ServicioFinanzas.armarGasto] y
/// [ServicioFinanzas.armarIngresoExtra]) y los guarda con **una sola llamada**
/// a `agregarMovimientos` (`via = voz`). Esa llamada revisa el límite de
/// tarjeta de todo el lote junto y, si una compra no cabe, lanza
/// `ErrorLimiteTarjeta` **sin encolar nada** (D35, D36).
///
/// Privacidad: ningún mensaje de este archivo lleva texto dictado.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart';

import '../../casos_uso/servicio_finanzas.dart';
import '../../datos/repositorio.dart' show ErrorFinanzas;

/// Largo máximo de la nota «Para: …» (4.4).
const largoMaximoNotaParaQuien = 40;

/// La nota «Para: Mateo» (≤ 40 caracteres, sin dígitos), o `null` si no hay a
/// quién. El «para quién» va en la nota por ahora (decisión del dueño,
/// 11/dic/2026).
String? notaParaQuien(String? nombre) {
  if (nombre == null) return null;
  final limpio = nombre
      .replaceAll(RegExp(r'[0-9]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (limpio.isEmpty) return null;
  final nota = 'Para: $limpio';
  return nota.length <= largoMaximoNotaParaQuien
      ? nota
      : nota.substring(0, largoMaximoNotaParaQuien).trimRight();
}

/// Une la nota «Para: …» con otra nota fija (por ejemplo «Fecha dicha: …»).
String? juntarNotas(String? a, String? b) {
  if (a == null) return b;
  if (b == null) return a;
  return '$a · $b';
}

/// Guarda [borradores] (todos completos) como un solo lote. Devuelve lo
/// registrado, listo para «Guardado · Deshacer» (`ServicioFinanzas.deshacer`
/// anula todo el lote con contraasiento).
Future<ResultadoRegistro> registrarLoteVoz(
  ServicioFinanzas servicio,
  ContextoDeVoz ctx,
  List<BorradorMovimiento> borradores, {
  Map<String, String> notasExtra = const {},
}) async {
  if (borradores.isEmpty) {
    throw const ErrorFinanzas('No hay nada que guardar.');
  }
  final movimientos = <Movimiento>[];
  for (final b in borradores) {
    if (!b.completo) {
      throw const ErrorFinanzas('Falta algo en una tarjeta.');
    }
    final libroId = b.libro.valor!;
    final cuentaId = b.cuenta.valor!;
    final fecha = b.fecha.valor;
    final nombreParaQuien = ctx.persona(b.paraQuien.valor)?.nombre;
    final nota = juntarNotas(
      notaParaQuien(nombreParaQuien),
      notasExtra[b.id],
    );
    final motivo = b.motivo.valor;
    switch (b.tipo) {
      case TipoBorrador.gasto:
        movimientos.addAll(
          servicio.armarGasto(
            libroId: libroId,
            cuentaOrigenId: cuentaId,
            lineas: [
              LineaGasto(
                monto: b.monto.valor!,
                categoriaId: b.categoria.valor,
                id: b.id,
              ),
            ],
            fecha: fecha,
            nota: nota,
            motivo: motivo,
            via: ViaCaptura.voz,
            comercio: b.comercio.valor,
            pagoPor: b.realizadoPor.valor,
            grupoId: b.grupoId,
          ),
        );
      case TipoBorrador.ingresoExtra:
        movimientos.add(
          await servicio.armarIngresoExtra(
            libroId: libroId,
            monto: b.monto.valor!,
            cuentaDestinoId: cuentaId,
            fecha: fecha,
            nota: nota,
            motivo: motivo,
            via: ViaCaptura.voz,
            id: b.id,
          ),
        );
    }
  }
  final resultado = await servicio.repositorio.agregarMovimientos(movimientos);
  final libros = {
    for (final b in borradores) b.libro.valor!,
  };
  for (final id in libros) {
    servicio.avisarCambioDeLibro(id);
  }
  return ResultadoRegistro(movimientos, resultado);
}
