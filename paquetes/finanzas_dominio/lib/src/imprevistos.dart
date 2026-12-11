/// Imprevistos (5.6 ter, punto 4; sección 3.4 y 4.4 de
/// `docs/specs/fase-8-finanzas-presupuesto-seccion.md`) y la sugerencia de
/// volver previsible un gasto que se repite (P7). Dart puro; centavos.
///
/// **Decisión del dueño (12/dic/2026):** la partida de Imprevistos es del
/// **5 %** del ingreso semanal por omisión (la especificación decía 2 %).
///
/// La partida es un sobre variable con rol propio ([RolSobre.imprevistos]):
/// lo no gastado **vuelve al remanente** (con deuda, se propone como abono
/// extra, P9), nunca se propone recortarla y el imprevisto grande se evalúa
/// con [evaluarImprevisto] (en `prevision.dart`).
library;

import 'dinero.dart';
import 'fecha.dart';

/// Porcentaje por omisión de la partida de Imprevistos: 5 % del ingreso
/// semanal (500 puntos base).
const int imprevistosPorOmisionPuntosBase = 500;

/// Monto inicial de Imprevistos: [puntosBase] del [ingresoSemanal], redondeado
/// al centavo (R1). Es editable.
///
/// Ejemplo (derivado del ingreso de 5.6 bis): 5 % de $7,384.62 = **$369.23**.
int montoInicialDeImprevistos(
  int ingresoSemanal, {
  int puntosBase = imprevistosPorOmisionPuntosBase,
}) {
  if (ingresoSemanal <= 0) return 0;
  return aplicarPorcentaje(ingresoSemanal, puntosBase);
}

/// Semanas con datos que se necesitan para proponer el promedio real.
const int semanasParaPromediarImprevistos = 8;

/// Propuesta (nunca aplicada sola) a partir de lo realmente gastado en
/// Imprevistos: el promedio de las últimas [semanasParaPromediarImprevistos]
/// semanas, redondeado al centavo. Con menos semanas de datos no propone
/// nada (no se inventa un promedio).
int? promedioRealDeImprevistos(Iterable<int> gastoSemanal) {
  final lista = gastoSemanal.toList();
  if (lista.length < semanasParaPromediarImprevistos) return null;
  final ultimas = lista.sublist(
    lista.length - semanasParaPromediarImprevistos,
  );
  return dividirRedondeando(
    ultimas.fold(0, (t, g) => t + g),
    semanasParaPromediarImprevistos,
  );
}

// ------------------------------------------------------------------- P7

/// Tolerancia de «monto parecido» de la sugerencia P7: ±20 %.
///
/// Es un valor **inventado** por la especificación (pregunta 10), confirmado
/// por omisión por el dueño.
const int toleranciaDeMontoParecidoPuntosBase = 2000;

/// Un gasto registrado que no está programado (sin compromiso ni sobre de
/// previsión ligado), para buscar repeticiones.
class GastoRegistrado {
  final String movimientoId;
  final Fecha fecha;
  final String categoriaId;
  final int monto;

  /// Tiene ligado un compromiso o un sobre de previsión.
  final bool programado;

  const GastoRegistrado({
    required this.movimientoId,
    required this.fecha,
    required this.categoriaId,
    required this.monto,
    this.programado = false,
  });
}

/// La sugerencia de convertir un gasto repetido en gasto previsible.
class SugerenciaDePrevisible {
  final String categoriaId;

  /// Mes (1 a 12) en que se repitió.
  final int mes;

  /// Monto de la última ocurrencia (base del monto estimado propuesto).
  final int montoSugerido;

  /// Fecha de la última ocurrencia (base del primer vencimiento propuesto).
  final Fecha ultimaFecha;

  /// Los dos movimientos que se repitieron (el anterior y el último).
  final List<String> movimientoIds;

  const SugerenciaDePrevisible({
    required this.categoriaId,
    required this.mes,
    required this.montoSugerido,
    required this.ultimaFecha,
    required this.movimientoIds,
  });
}

/// `true` si [b] está a menos de [toleranciaPuntosBase] (inclusive) de [a],
/// midiendo contra [a].
bool montoParecido(
  int a,
  int b, {
  int toleranciaPuntosBase = toleranciaDeMontoParecidoPuntosBase,
}) {
  if (a <= 0 || b <= 0) return false;
  final diferencia = (b - a).abs();
  return diferencia * puntosBaseEnCien <= toleranciaPuntosBase * a;
}

/// P7. Busca gastos **no programados** que se repitieron en el **mismo mes del
/// año siguiente**, con la misma categoría y un monto parecido, y sugiere
/// convertirlos en gasto previsible. Solo cuentan los que ya ocurrieron a
/// [hoy]. Sin repetición, o con un compromiso o sobre ya ligado
/// ([GastoRegistrado.programado]), no sugiere.
///
/// [categoriasConPrevisible] son las categorías que ya tienen un gasto
/// previsible: no se vuelve a sugerir. Devuelve a lo más una sugerencia por
/// categoría y mes, con la repetición más reciente.
List<SugerenciaDePrevisible> sugerirPrevisibles(
  Iterable<GastoRegistrado> gastos, {
  required Fecha hoy,
  Set<String> categoriasConPrevisible = const {},
  int toleranciaPuntosBase = toleranciaDeMontoParecidoPuntosBase,
}) {
  final candidatos = gastos
      .where(
        (g) =>
            !g.programado &&
            !g.fecha.despuesDe(hoy) &&
            !categoriasConPrevisible.contains(g.categoriaId),
      )
      .toList();
  final mejores = <(String, int), SugerenciaDePrevisible>{};
  for (final nuevo in candidatos) {
    for (final viejo in candidatos) {
      if (viejo.categoriaId != nuevo.categoriaId) continue;
      if (viejo.fecha.mes != nuevo.fecha.mes) continue;
      if (nuevo.fecha.anio != viejo.fecha.anio + 1) continue;
      if (!montoParecido(
        viejo.monto,
        nuevo.monto,
        toleranciaPuntosBase: toleranciaPuntosBase,
      )) {
        continue;
      }
      final llave = (nuevo.categoriaId, nuevo.fecha.mes);
      final previa = mejores[llave];
      if (previa == null || nuevo.fecha.despuesDe(previa.ultimaFecha)) {
        mejores[llave] = SugerenciaDePrevisible(
          categoriaId: nuevo.categoriaId,
          mes: nuevo.fecha.mes,
          montoSugerido: nuevo.monto,
          ultimaFecha: nuevo.fecha,
          movimientoIds: List.unmodifiable([
            viejo.movimientoId,
            nuevo.movimientoId,
          ]),
        );
      }
    }
  }
  final lista = mejores.values.toList()
    ..sort((a, b) {
      final c = a.categoriaId.compareTo(b.categoriaId);
      return c != 0 ? c : a.mes.compareTo(b.mes);
    });
  return List.unmodifiable(lista);
}
