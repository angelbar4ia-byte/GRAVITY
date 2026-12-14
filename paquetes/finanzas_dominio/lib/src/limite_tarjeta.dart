/// Tarjeta al límite (`docs/specs/fase-8-finanzas-limite-y-totales.md`, parte A).
///
/// Una compra con tarjeta de crédito que exceda lo **disponible** no se
/// registra (decisión del dueño, 10/dic/2026). Aquí vive la regla, en Dart
/// puro y en centavos: cuánto hay disponible, qué cuenta como compra y qué no,
/// y cuándo una compra (o un lote de líneas de un mismo ticket) excede.
///
/// - **Disponible = límite − saldo adeudado − compras pendientes − MSI
///   pendiente** (este último solo si los MSI ocupan límite, P8). Es la misma
///   fórmula con la que el emisor cuenta el uso del límite: el saldo, **el
///   saldo restante de las compras a meses sin intereses** (no la
///   mensualidad) y los intereses, comisiones e IVA ya cobrados (que en el
///   libro son cargos del banco sobre la cuenta de la tarjeta).
/// - El disponible **puede ser negativo** (sobregiro): la persona ve 0 y el
///   aviso «Tu tarjeta está N sobre el límite»; toda compra se bloquea hasta
///   que los abonos lo levanten.
/// - Sin límite definido no se bloquea nada.
/// - Quedan fuera de la regla: apertura, anulaciones y contraasientos,
///   reembolsos, pagos de deuda, transferencias que **no** salen de una tarjeta
///   (las que sí salen de una tarjeta de crédito, es decir retiros o
///   disposiciones de efectivo, se revisan igual que una compra: 11/dic/2026),
///   cargos del banco e importaciones.
library;

import 'categorias.dart';
import 'configuracion.dart';
import 'datos_finanzas.dart';
import 'fecha.dart';
import 'libro.dart';

/// Cuánto hay disponible en una tarjeta de crédito y de dónde sale.
class DisponibleTarjeta {
  const DisponibleTarjeta({
    required this.cuentaId,
    required this.nombre,
    required this.limite,
    required this.saldo,
    this.comprasPendientes = 0,
    this.msiPendiente = 0,
    this.deudaId,
    this.limiteDisponibleDelEstado,
    this.corteDelEstado,
  });

  final String cuentaId;
  final String nombre;

  /// Deuda ligada a la tarjeta (su ficha), si existe.
  final String? deudaId;

  /// Límite de crédito en centavos; `null` = sin límite definido.
  final int? limite;

  /// Saldo adeudado de la cuenta (solo lo confirmado).
  final int saldo;

  /// Compras que aún esperan confirmación: ya cuentan como ocupadas.
  final int comprasPendientes;

  /// **Saldo restante** (lo que falta por pagar, no la mensualidad) de los MSI
  /// ligados que ocupan límite.
  final int msiPendiente;

  /// El límite disponible que dice el **último estado de cuenta capturado**,
  /// solo como referencia: nunca sustituye el cálculo del libro. `null` si no
  /// hay estado o no se capturó ese dato. Puede ser negativo (sobregiro).
  final int? limiteDisponibleDelEstado;

  /// Fecha de corte de ese estado de cuenta.
  final Fecha? corteDelEstado;

  /// `true` si la tarjeta no tiene límite (o es cero): no se bloquea nada.
  bool get sinLimite => limite == null || limite! <= 0;

  /// Lo ocupado: saldo + compras pendientes + MSI pendiente.
  int get usado => saldo + comprasPendientes + msiPendiente;

  /// Límite − usado, **puede ser negativo** (la tarjeta ya rebasó el límite por
  /// cargos del banco o por anular un abono). `null` sin límite.
  int? get disponibleExacto => sinLimite ? null : limite! - usado;

  /// Lo que se le muestra a la persona: nunca negativo. `null` sin límite.
  int? get disponible {
    final d = disponibleExacto;
    return d == null ? null : (d < 0 ? 0 : d);
  }

  /// Cuánto se rebasó el límite (sobregiro), en centavos; 0 si no se rebasó o
  /// no hay límite.
  int get sobreLimite {
    final d = disponibleExacto;
    return d == null || d >= 0 ? 0 : -d;
  }

  /// `true` si la tarjeta está por encima de su límite.
  bool get estaSobreElLimite => sobreLimite > 0;
}

/// El disponible de la tarjeta [cuentaId] con lo que hay en [d] (el libro
/// local, **incluida la cola sin conexión**). `null` si la cuenta no existe, no
/// es una tarjeta o no tiene libro.
///
/// [msiOcupanLimite] es la bandera de la tarjeta (P8); por omisión verdadera.
DisponibleTarjeta? disponibleDeTarjeta(
  DatosFinanzas d,
  String cuentaId, {
  bool msiOcupanLimite = true,
}) {
  final cuenta = d.cuenta(cuentaId);
  final libroId = cuenta?.libroId;
  if (cuenta == null || cuenta.tipo != TipoCuenta.tarjeta || libroId == null) {
    return null;
  }
  final vista = d.vista(libroId);
  final saldo = vista.saldo(cuentaId);

  // Lo pendiente de confirmar: una compra (sale de la tarjeta) ocupa; un abono
  // pendiente no libera hasta confirmarse.
  var pendientes = 0;
  for (final m in vista.movimientos) {
    if (m.cuentaOrigenId != cuentaId) continue;
    final estado = vista.estadoDe(m.id);
    if (estado == EstadoMovimiento.pendiente ||
        estado == EstadoMovimiento.enRevision) {
      pendientes += m.monto;
    }
  }

  final deuda = deudaDeTarjeta(d, cuentaId);
  var msi = 0;
  if (msiOcupanLimite && deuda != null) {
    for (final m in d.msi) {
      if (!m.activo || m.tarjetaDeudaId != deuda.id) continue;
      final cuentaMsi = d.cuenta(m.cuentaPasivoId);
      if (cuentaMsi == null) continue;
      final s = d.vista(cuentaMsi.libroId ?? libroId).saldo(cuentaMsi.id);
      if (s > 0) msi += s;
    }
  }
  final estado = deuda == null ? null : d.ultimoEstadoDeCuenta(deuda.id);
  return DisponibleTarjeta(
    cuentaId: cuentaId,
    nombre: cuenta.nombre,
    deudaId: deuda?.id,
    limite: cuenta.limiteCentavos,
    saldo: saldo,
    comprasPendientes: pendientes,
    msiPendiente: msi,
    limiteDisponibleDelEstado: estado?.limiteDisponible,
    corteDelEstado: estado?.limiteDisponible == null
        ? null
        : estado!.fechaCorte,
  );
}

/// La deuda (ficha) cuya cuenta pasivo es la tarjeta [cuentaId], si existe.
Deuda? deudaDeTarjeta(DatosFinanzas d, String cuentaId) {
  for (final x in d.deudas) {
    if (x.cuentaPasivoId == cuentaId) return x;
  }
  return null;
}

final RegExp _cargoDelBanco = RegExp(
  r'comision|interes|cargos financieros|anualidad',
);

/// `true` si el gasto [m] es un **cargo del banco** (intereses, comisiones,
/// anualidad): su destino es una cuenta de gasto financiero o su categoría
/// (o alguna de sus ancestras) se llama así. Mismo criterio por nombre que el
/// análisis de fugas silenciosas.
bool esCargoDelBanco(DatosFinanzas d, Movimiento m) {
  final destino = d.cuenta(m.cuentaDestinoId);
  if (destino?.tipo == TipoCuenta.gastoFinanciero) return true;
  return esCategoriaDeCargoDelBanco(d, m.categoriaId ?? destino?.categoriaId);
}

/// `true` si la categoría [categoriaId] (o alguna de sus ancestras) se llama
/// comisión, interés, cargos financieros o anualidad. Sirve a las pantallas
/// para saber, antes de guardar, si un gasto es cargo del banco.
bool esCategoriaDeCargoDelBanco(DatosFinanzas d, String? categoriaId) =>
    categoriaId != null &&
    _cargoDelBanco.hasMatch(normalizarNombre(d.arbol.ruta(categoriaId)));

/// `true` si [m] es un **retiro o una transferencia que sale de una tarjeta de
/// crédito** (una disposición de efectivo): decisión del dueño, 11/dic/2026
/// (D35, pregunta 15 de `fase-8-voz-total.md`). Pesa contra lo disponible igual
/// que una compra y **no hereda ninguna excepción** de la compra: no existe el
/// «cargo del banco» ni la importación para una transferencia, así que una con
/// categoría «Comisión» o vía `importacion` tampoco se salta el límite (igual
/// que el servidor, migración 20261177). Solo cuenta el ORIGEN: una
/// transferencia cuyo destino es una tarjeta no gasta límite. Las anulaciones
/// (`anulaA`) no se revisan.
bool esDisposicionConTarjeta(DatosFinanzas d, Movimiento m) =>
    m.tipo == TipoMovimiento.transferencia &&
    m.anulaA == null &&
    d.cuenta(m.cuentaOrigenId)?.tipo == TipoCuenta.tarjeta;

/// `true` si [m] es una **compra con tarjeta** y por eso se revisa contra lo
/// disponible: un `gasto` que sale de una tarjeta de crédito, que no es un
/// cargo del banco y que no viene de una importación; o, desde el 11/dic/2026,
/// un retiro o transferencia que sale de una tarjeta ([esDisposicionConTarjeta]).
bool esCompraConTarjeta(DatosFinanzas d, Movimiento m) =>
    esDisposicionConTarjeta(d, m) ||
    (m.tipo == TipoMovimiento.gasto &&
        m.via != ViaCaptura.importacion &&
        d.cuenta(m.cuentaOrigenId)?.tipo == TipoCuenta.tarjeta &&
        !esCargoDelBanco(d, m));

/// Una compra que no cabe en lo disponible.
class ExcesoDeLimite {
  const ExcesoDeLimite({
    required this.cuentaId,
    required this.nombreTarjeta,
    required this.limite,
    required this.disponible,
    required this.solicitado,
    this.sobreLimite = 0,
    this.deudaId,
  });

  final String cuentaId;
  final String nombreTarjeta;
  final String? deudaId;
  final int limite;

  /// Lo disponible, nunca negativo.
  final int disponible;

  /// Cuánto se rebasó el límite (sobregiro); 0 si no se rebasó.
  final int sobreLimite;

  /// Lo que se quiso comprar (la suma de las líneas del ticket).
  final int solicitado;

  /// El mensaje de la decisión del dueño: claro, sin culpa y **sin cifras**
  /// (por eso es seguro para el error, los registros y la voz). Es el mismo
  /// texto que el `hint` de `FN001` en el servidor (migraciones 20261159 y
  /// 20261177) para gastos, retiros y transferencias: una prueba de la app lo
  /// compara con la migración.
  static const String texto =
      'Esta compra supera lo disponible de la tarjeta. '
      'Registra un abono primero.';

  /// El mensaje, sin cifras.
  String get mensaje => texto;

  /// Las cifras que acompañan al mensaje, ya formateadas con [formato] (por
  /// ejemplo `$1,200.00`, o `••••` si los montos están ocultos): lo disponible
  /// (nunca negativo) y, si se rebasó el límite, cuánto. **No se leen en voz
  /// alta** (D3, D6).
  List<String> cifras(String Function(int centavos) formato) => [
    'Disponible: ${formato(disponible)}.',
    if (sobreLimite > 0) textoSobreLimite(formato(sobreLimite)),
  ];

  /// «Tu tarjeta está N sobre el límite.»
  static String textoSobreLimite(String monto) =>
      'Tu tarjeta está $monto sobre el límite.';
}

/// ¿Cabe una compra de [monto] en la tarjeta [cuentaId]? Devuelve el exceso o
/// `null` si cabe (o si no hay nada que revisar: no es tarjeta, o no tiene
/// límite). Un monto igual al disponible cabe; un centavo más, no.
ExcesoDeLimite? excesoDeCompra(
  DatosFinanzas d, {
  required String cuentaId,
  required int monto,
  bool msiOcupanLimite = true,
}) {
  final disp = disponibleDeTarjeta(
    d,
    cuentaId,
    msiOcupanLimite: msiOcupanLimite,
  );
  if (disp == null || disp.sinLimite) return null;
  return monto <= disp.disponibleExacto!
      ? null
      : ExcesoDeLimite(
          cuentaId: cuentaId,
          nombreTarjeta: disp.nombre,
          deudaId: disp.deudaId,
          limite: disp.limite!,
          disponible: disp.disponible!,
          sobreLimite: disp.sobreLimite,
          solicitado: monto,
        );
}

/// Una línea de un gasto por revisar: su [monto] y su categoría.
typedef LineaPorRevisar = ({int monto, String? categoriaId});

/// ¿Caben las [lineas] de un gasto con la tarjeta [cuentaId]? Lo que la
/// pantalla pregunta **antes de guardar**, con el mismo criterio que el
/// servicio: se suman las líneas que son compra (las de una categoría de
/// cargos del banco no) y se compara con lo disponible. `null` si cabe.
ExcesoDeLimite? excesoDeGasto(
  DatosFinanzas d, {
  required String cuentaId,
  required Iterable<LineaPorRevisar> lineas,
  bool msiOcupanLimite = true,
}) {
  var compras = 0;
  for (final l in lineas) {
    if (l.monto > 0 && !esCategoriaDeCargoDelBanco(d, l.categoriaId)) {
      compras += l.monto;
    }
  }
  if (compras <= 0) return null;
  return excesoDeCompra(
    d,
    cuentaId: cuentaId,
    monto: compras,
    msiOcupanLimite: msiOcupanLimite,
  );
}

/// Revisa los movimientos [nuevos] (un registro completo: todas las líneas de
/// un ticket) contra el disponible de cada tarjeta que tocan. Devuelve el
/// primer exceso o `null`.
///
/// - Se suman **todas las compras** del lote por tarjeta (todo o nada).
/// - Lo demás del lote que toca la tarjeta cuenta a favor o en contra: lo que
///   entra a la tarjeta (un abono, una anulación) suma al disponible; lo que
///   sale y no es compra (un cargo del banco) lo resta.
/// - Un movimiento que ya está en [d] (reintento idempotente) debe quitarse
///   antes de llamar: aquí solo van los nuevos.
ExcesoDeLimite? excesoDeCompras(
  DatosFinanzas d,
  Iterable<Movimiento> nuevos, {
  bool msiOcupanLimite = true,
}) {
  final lista = nuevos.toList();
  final tarjetas = <String>[
    for (final m in lista)
      if (esCompraConTarjeta(d, m)) m.cuentaOrigenId,
  ];
  for (final cuentaId in tarjetas.toSet()) {
    var compras = 0;
    var ajuste = 0;
    for (final m in lista) {
      if (m.cuentaOrigenId == cuentaId && esCompraConTarjeta(d, m)) {
        compras += m.monto;
      } else if (m.cuentaDestinoId == cuentaId) {
        ajuste += m.monto;
      } else if (m.cuentaOrigenId == cuentaId) {
        ajuste -= m.monto;
      }
    }
    final disp = disponibleDeTarjeta(
      d,
      cuentaId,
      msiOcupanLimite: msiOcupanLimite,
    );
    if (disp == null || disp.sinLimite) continue;
    final neto = disp.disponibleExacto! + ajuste;
    if (compras > neto) {
      return ExcesoDeLimite(
        cuentaId: cuentaId,
        nombreTarjeta: disp.nombre,
        deudaId: disp.deudaId,
        limite: disp.limite!,
        disponible: neto < 0 ? 0 : neto,
        sobreLimite: neto < 0 ? -neto : 0,
        solicitado: compras,
      );
    }
  }
  return null;
}

/// Una compra a MSI **nueva** ligada a una tarjeta (`tarjetaDeudaId` = su
/// deuda) ocupa su [pendiente] del límite: debe caber en lo disponible. `null`
/// si cabe, si no hay tarjeta ligada con cuenta, si no tiene límite o si los
/// MSI no ocupan límite.
ExcesoDeLimite? excesoDeMsiNuevo(
  DatosFinanzas d, {
  required String? tarjetaDeudaId,
  required int pendiente,
  bool msiOcupanLimite = true,
}) {
  if (tarjetaDeudaId == null || !msiOcupanLimite) return null;
  final deuda = d.deudas.where((x) => x.id == tarjetaDeudaId).firstOrNull;
  final cuentaId = deuda?.cuentaPasivoId;
  if (cuentaId == null) return null;
  return excesoDeCompra(d, cuentaId: cuentaId, monto: pendiente);
}
