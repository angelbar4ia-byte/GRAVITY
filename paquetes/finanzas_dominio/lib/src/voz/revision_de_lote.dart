/// Revisión del lote antes de guardar (spec fase-8 registro por voz, 3.4, 3.5 y
/// 6.1): tarjeta al límite, monto atípico, posible duplicado y fecha futura.
///
/// **La regla del límite de tarjeta no se duplica**: se llama a
/// [excesoDeCompras] (`limite_tarjeta.dart`, D35 y D36) con las compras del lote
/// **en orden**; dos compras que caben solas pero no juntas marcan la segunda.
library;

import '../datos_finanzas.dart';
import '../fecha.dart';
import '../libro.dart';
import '../limite_tarjeta.dart';
import 'modelos_voz.dart';
import 'numeros_hablados.dart';

enum TipoAviso {
  /// No cabe en la tarjeta (no se puede saltar: D35, D36).
  noCabeEnTarjeta,

  /// Mismo libro, cuenta, categoría y monto en pocos minutos.
  posibleDuplicado,

  /// Mucho mayor que lo habitual en la categoría.
  montoAtipico,

  /// Desde \$100,000: segunda confirmación.
  montoMuyAlto,

  /// La fecha cae después de hoy.
  fechaFutura,
}

/// Un aviso sobre un borrador. Su `toString` no lleva cifras.
class AvisoDeLote {
  const AvisoDeLote({
    required this.tipo,
    required this.borradorId,
    this.exceso,
  });

  final TipoAviso tipo;
  final String borradorId;

  /// Las cifras del exceso (solo para la pantalla, con montos ocultos si toca).
  final ExcesoDeLimite? exceso;

  /// `true` si impide guardar y **no** se puede aceptar con un toque.
  bool get bloquea =>
      tipo == TipoAviso.noCabeEnTarjeta || tipo == TipoAviso.fechaFutura;

  /// `true` si pide un segundo toque («Es correcto», «Es otro»).
  bool get pideSegundoToque =>
      tipo == TipoAviso.montoAtipico ||
      tipo == TipoAviso.posibleDuplicado ||
      tipo == TipoAviso.montoMuyAlto;

  @override
  String toString() => 'AvisoDeLote(${tipo.name})';
}

/// Un movimiento reciente (ya guardado o en cola) para detectar duplicados.
class MovimientoReciente {
  const MovimientoReciente({
    required this.libroId,
    required this.cuentaId,
    required this.categoriaId,
    required this.monto,
    required this.registradoEn,
  });

  final String libroId;
  final String cuentaId;
  final String? categoriaId;
  final int monto;
  final DateTime registradoEn;

  @override
  String toString() => 'MovimientoReciente';
}

/// Ventana del posible duplicado (propuesta, pregunta 8 del dueño).
const Duration ventanaDeDuplicado = Duration(minutes: 10);

/// Monto desde el cual, sin historial, un gasto es atípico (\$5,000).
const int montoAtipicoSinHistorialCentavos = 500000;

/// Mínimo de movimientos para calcular el percentil 90.
const int minimoDeHistorialParaAtipico = 5;

/// Percentil 90 por «rango más cercano» de [montos].
int percentil90(List<int> montos) {
  final o = [...montos]..sort();
  final i = (0.9 * o.length).ceil() - 1;
  return o[i < 0 ? 0 : i];
}

/// El movimiento del libro que saldría de un borrador **completo** (solo para
/// revisar el límite; no se guarda).
Movimiento? movimientoDeBorrador(
  DatosFinanzas datos,
  BorradorMovimiento b,
  DateTime ahora,
  String personaId,
) {
  if (!b.completo || b.tipo != TipoBorrador.gasto) return null;
  final cat = b.categoria.valor;
  final destino =
      (cat == null ? null : datos.arbol.cuentaGastoDe(cat)) ??
      [
        for (final c in datos.cuentas)
          if (c.tipo == TipoCuenta.porClasificar) c.id,
      ].firstOrNull ??
      'por-clasificar';
  return Movimiento(
    id: b.id,
    tipo: TipoMovimiento.gasto,
    fecha: b.fecha.valor!,
    registradoEn: ahora,
    cuentaOrigenId: b.cuenta.valor!,
    cuentaDestinoId: destino,
    monto: b.monto.valor!,
    realizadoPor: b.realizadoPor.valor ?? personaId,
    registradoPor: personaId,
    via: ViaCaptura.voz,
    categoriaId: cat,
    grupoId: b.grupoId,
  );
}

/// Revisa el lote [borradores] (en orden) y devuelve los avisos.
///
/// - [historial] son los montos de los últimos 90 días **por categoría**.
/// - [recientes] son movimientos de los últimos minutos (guardados o en cola).
/// - [ahora] se inyecta: aquí no se lee el reloj.
List<AvisoDeLote> revisarLote({
  required DatosFinanzas datos,
  required List<BorradorMovimiento> borradores,
  required Fecha hoy,
  required DateTime ahora,
  required String personaId,
  Map<String, List<int>> historial = const {},
  List<MovimientoReciente> recientes = const [],
}) {
  final avisos = <AvisoDeLote>[];

  // 1. Tarjeta al límite: las compras del lote, una tras otra, contra la
  // **misma** regla que el repositorio (`excesoDeCompras`).
  final aceptadas = <Movimiento>[];
  for (final b in borradores) {
    final m = movimientoDeBorrador(datos, b, ahora, personaId);
    if (m == null) continue;
    final exceso = excesoDeCompras(datos, [...aceptadas, m]);
    if (exceso != null) {
      avisos.add(
        AvisoDeLote(
          tipo: TipoAviso.noCabeEnTarjeta,
          borradorId: b.id,
          exceso: exceso,
        ),
      );
    } else {
      aceptadas.add(m);
    }
  }

  // 2. Duplicado, atípico, muy alto y fecha futura.
  final vistos = <BorradorMovimiento>[];
  for (final b in borradores) {
    final monto = b.monto.valor;
    if (monto != null && !b.monto.pideRespuesta) {
      final duplicado =
          vistos.any((o) => _mismo(o, b)) ||
          recientes.any(
            (r) =>
                r.libroId == b.libro.valor &&
                r.cuentaId == b.cuenta.valor &&
                r.categoriaId == b.categoria.valor &&
                r.monto == monto &&
                ahora.difference(r.registradoEn).abs() <= ventanaDeDuplicado,
          );
      if (duplicado) {
        avisos.add(
          AvisoDeLote(tipo: TipoAviso.posibleDuplicado, borradorId: b.id),
        );
      }
      if (_esAtipico(monto, b.categoria.valor, historial)) {
        avisos.add(AvisoDeLote(tipo: TipoAviso.montoAtipico, borradorId: b.id));
      }
      if (monto >= montoParaSegundaConfirmacionCentavos) {
        avisos.add(AvisoDeLote(tipo: TipoAviso.montoMuyAlto, borradorId: b.id));
      }
    }
    final f = b.fecha.valor;
    if (f != null && f.despuesDe(hoy)) {
      avisos.add(AvisoDeLote(tipo: TipoAviso.fechaFutura, borradorId: b.id));
    }
    vistos.add(b);
  }
  return avisos;
}

bool _mismo(BorradorMovimiento a, BorradorMovimiento b) =>
    a.libro.valor != null &&
    a.libro.valor == b.libro.valor &&
    a.cuenta.valor == b.cuenta.valor &&
    a.categoria.valor == b.categoria.valor &&
    a.monto.valor == b.monto.valor;

bool _esAtipico(
  int monto,
  String? categoriaId,
  Map<String, List<int>> historial,
) {
  final h = categoriaId == null ? null : historial[categoriaId];
  if (h != null && h.length >= minimoDeHistorialParaAtipico) {
    return monto > 5 * percentil90(h);
  }
  return monto >= montoAtipicoSinHistorialCentavos;
}
