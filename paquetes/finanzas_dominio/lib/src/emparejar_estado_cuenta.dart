/// Emparejar el libro contra las líneas de un estado de cuenta (función pura,
/// sin red ni IA; `docs/specs/fase-8-finanzas-conciliacion-estado-cuenta.md`,
/// sección 5.2). Dinero en centavos enteros.
///
/// Convención de signo: el **efecto sobre la tarjeta** de un movimiento (y el
/// importe de una línea) es **positivo si es un cargo** (compra) y **negativo
/// si es un abono** (pago o reembolso), como en el estado de cuenta.
///
/// Reglas, en este orden:
///
/// 1. **Uno a uno:** una línea empareja con un movimiento y viceversa.
/// 2. **Pasada 1, exacta:** mismo importe y misma dirección con
///    `|fecha libro − fecha línea| ≤ t` (3 días en compras y reembolsos, 5 en
///    pagos). Gana la fecha más cercana; si empatan, el comercio más parecido
///    (solo desempata, **nunca** es obligatorio); si siguen empatados, el menor
///    `id`.
/// 3. **Pasada 2, débil:** mismo importe, línea dentro del periodo pero fuera
///    de `t`: `conciliado` con `debil` (se lista en «Revisar», no alerta).
/// 4. **Pasada 3, posible con diferencia:** misma dirección, `|fecha| ≤ t`,
///    importes distintos con diferencia de a lo más 20 % del importe del libro
///    y comercio parecido. **No se empareja sola**: la persona confirma o
///    rechaza; mientras tanto el movimiento queda en espera.
/// 5. **Lo que sobra:** líneas sin movimiento → «falta en la app»; movimientos
///    sin línea → `fuera` si `fecha ≤ corte − gracia`, `en_espera` si no.
/// 6. **Posible duplicado:** un movimiento sin pareja con el mismo importe, tipo
///    y fecha cercana que otro que sí la tiene → «¿Lo registraste dos veces?».
///
/// El texto de una línea vive **solo en memoria**, durante la conciliación.
library;

import 'categorias.dart' show normalizarNombre;
import 'conciliacion_datos.dart';
import 'fecha.dart';

/// Las tolerancias de la conciliación (decisión P-C2 del dueño, 10/dic/2026:
/// quedan como están escritas; son constantes documentadas que se ajustan con
/// la experiencia real).
class ParametrosConciliacion {
  const ParametrosConciliacion({
    this.graciaDias = 3,
    this.toleranciaComprasDias = 3,
    this.toleranciaPagosDias = 5,
    this.esperaMaximaDias = 45,
    this.diferenciaMaximaPb = 2000,
    this.minimoParaConfiabilidad = 6,
  });

  /// Un movimiento con fecha `> corte − graciaDias` (los días `C−2`, `C−1` y
  /// `C` con 3) puede publicarse **después** del corte: no se espera en este
  /// estado.
  final int graciaDias;

  /// Tolerancia de fecha de compras y reembolsos.
  final int toleranciaComprasDias;

  /// Tolerancia de fecha de pagos (se aplican con retraso).
  final int toleranciaPagosDias;

  /// Tope de la espera si el estado siguiente no se ha cargado.
  final int esperaMaximaDias;

  /// «Posible con diferencia»: hasta este porcentaje (en puntos base; 2000 =
  /// 20 %) del importe del libro.
  final int diferenciaMaximaPb;

  /// Con esta cantidad o más de comparables y **más de la mitad** `fuera`, la
  /// conciliación «no parece confiable» y no avisa (P-C5).
  final int minimoParaConfiabilidad;

  int toleranciaDe(TipoComparable tipo) =>
      tipo == TipoComparable.pago ? toleranciaPagosDias : toleranciaComprasDias;

  /// `true` si [fecha] está en la gracia del corte [corte].
  bool enGracia(Fecha fecha, Fecha corte) =>
      fecha.despuesDe(corte.sumarDias(-graciaDias));
}

/// Los valores por omisión (P-C2).
const ParametrosConciliacion parametrosDeConciliacion =
    ParametrosConciliacion();

/// Qué clase de movimiento del libro se compara.
enum TipoComparable {
  /// Compra con la tarjeta (efecto positivo).
  compra,

  /// Pago o transferencia **hacia** la tarjeta (efecto negativo).
  pago,

  /// Reembolso a la tarjeta (efecto negativo).
  reembolso,
}

/// Un movimiento del libro listo para compararse.
class MovimientoComparable {
  const MovimientoComparable({
    required this.id,
    required this.fecha,
    required this.tipo,
    required this.monto,
    this.comercio,
    required this.registradoEn,
  });

  final String id;
  final Fecha fecha;
  final TipoComparable tipo;

  /// Centavos, siempre positivo.
  final int monto;

  /// Solo para desempatar y para «posible con diferencia»; nunca sale del
  /// dispositivo.
  final String? comercio;
  final DateTime registradoEn;

  /// Efecto sobre la tarjeta: `+monto` una compra, `−monto` un pago o un
  /// reembolso.
  int get efecto => tipo == TipoComparable.compra ? monto : -monto;
}

/// Una línea del estado de cuenta (solo en memoria).
class LineaEstado {
  const LineaEstado({
    required this.id,
    required this.fecha,
    required this.importe,
    this.texto,
  });

  final String id;
  final Fecha fecha;

  /// Centavos con signo: positivo un cargo, negativo un abono.
  final int importe;

  /// La descripción del banco, solo en memoria; solo desempata.
  final String? texto;
}

/// Qué tan parecido es el comercio al texto de la línea: 0 = nada, 1 = comparte
/// una palabra de 4 letras o más, 2 = uno contiene al otro. Sin acentos ni
/// mayúsculas.
int parecidoDeComercio(String? comercio, String? texto) {
  if (comercio == null || texto == null) return 0;
  final c = normalizarNombre(comercio);
  final t = normalizarNombre(texto);
  if (c.length < 3 || t.length < 3) return 0;
  if (t.contains(c) || c.contains(t)) return 2;
  for (final palabra in c.split(' ')) {
    if (palabra.length >= 4 && t.contains(palabra)) return 1;
  }
  return 0;
}

/// Una pareja movimiento–línea.
class ParejaEmparejada {
  const ParejaEmparejada({
    required this.movimientoId,
    required this.lineaId,
    required this.como,
    this.diferencia = 0,
  });

  final String movimientoId;
  final String lineaId;

  /// `exacto`, `tolerancia`, `debil` o `manual` (una posible confirmada).
  final ComoVinculo como;

  /// `efecto del libro − importe de la línea`; cero salvo una posible con
  /// diferencia que la persona confirmó.
  final int diferencia;
}

/// Una posible pareja con diferencia: espera la decisión de la persona.
class PosibleConDiferencia {
  const PosibleConDiferencia({
    required this.movimientoId,
    required this.lineaId,
    required this.diferencia,
  });

  final String movimientoId;
  final String lineaId;

  /// `efecto del libro − importe de la línea` (negativo si el banco cobró más).
  final int diferencia;
}

/// Un movimiento que no encontró pareja y qué le toca.
class MovimientoSinPareja {
  const MovimientoSinPareja({
    required this.movimientoId,
    required this.resultado,
    this.posibleDuplicado = false,
    this.conPosible = false,
  });

  final String movimientoId;

  /// `fuera` o `en_espera`.
  final ResultadoVinculo resultado;

  /// Pista «¿Lo registraste dos veces?» (ofrece Anular).
  final bool posibleDuplicado;

  /// Tiene una «posible con diferencia» sin decidir: queda en espera.
  final bool conPosible;
}

/// Lo que salió de emparejar.
class ResultadoEmparejamiento {
  const ResultadoEmparejamiento({
    required this.parejas,
    required this.posibles,
    required this.sinPareja,
    required this.lineasFaltantes,
  });

  final List<ParejaEmparejada> parejas;
  final List<PosibleConDiferencia> posibles;
  final List<MovimientoSinPareja> sinPareja;

  /// Ids de las líneas que están en el estado y no en el libro («falta en la
  /// app»).
  final List<String> lineasFaltantes;

  ParejaEmparejada? parejaDe(String movimientoId) {
    for (final p in parejas) {
      if (p.movimientoId == movimientoId) return p;
    }
    return null;
  }

  MovimientoSinPareja? sinParejaDe(String movimientoId) {
    for (final s in sinPareja) {
      if (s.movimientoId == movimientoId) return s;
    }
    return null;
  }

  /// Los movimientos que alertan: `fuera` y no «posible» sin decidir.
  List<MovimientoSinPareja> get fuera => [
    for (final s in sinPareja)
      if (s.resultado == ResultadoVinculo.fuera) s,
  ];

  /// La persona confirma una posible: pasa a pareja `manual` (con su
  /// diferencia). Nada cambia si no existe.
  ResultadoEmparejamiento confirmarPosible(String movimientoId) {
    final posible = posibles
        .where((p) => p.movimientoId == movimientoId)
        .firstOrNull;
    if (posible == null) return this;
    return ResultadoEmparejamiento(
      parejas: [
        ...parejas,
        ParejaEmparejada(
          movimientoId: posible.movimientoId,
          lineaId: posible.lineaId,
          como: ComoVinculo.manual,
          diferencia: posible.diferencia,
        ),
      ],
      posibles: [
        for (final p in posibles)
          if (p.movimientoId != movimientoId) p,
      ],
      sinPareja: [
        for (final s in sinPareja)
          if (s.movimientoId != movimientoId) s,
      ],
      lineasFaltantes: lineasFaltantes,
    );
  }

  /// La persona rechaza una posible: el movimiento queda sin pareja (`fuera` o
  /// `en_espera` por su fecha, según [corte] y [parametros]) y la línea «falta
  /// en la app». [fechaDelMovimiento] es la del movimiento.
  ResultadoEmparejamiento rechazarPosible(
    String movimientoId, {
    required Fecha fechaDelMovimiento,
    required Fecha corte,
    ParametrosConciliacion parametros = parametrosDeConciliacion,
  }) {
    final posible = posibles
        .where((p) => p.movimientoId == movimientoId)
        .firstOrNull;
    if (posible == null) return this;
    final espera = parametros.enGracia(fechaDelMovimiento, corte);
    return ResultadoEmparejamiento(
      parejas: parejas,
      posibles: [
        for (final p in posibles)
          if (p.movimientoId != movimientoId) p,
      ],
      sinPareja: [
        for (final s in sinPareja)
          if (s.movimientoId == movimientoId)
            MovimientoSinPareja(
              movimientoId: movimientoId,
              resultado: espera
                  ? ResultadoVinculo.enEspera
                  : ResultadoVinculo.fuera,
              posibleDuplicado: s.posibleDuplicado,
            )
          else
            s,
      ],
      lineasFaltantes: [...lineasFaltantes, posible.lineaId],
    );
  }
}

class _Candidato {
  _Candidato(this.m, this.l, this.dias, this.parecido, this.diferencia);

  final MovimientoComparable m;
  final LineaEstado l;
  final int dias;
  final int parecido;
  final int diferencia;
}

/// Empareja [movimientos] con [lineas] del estado con corte [corte] y periodo
/// `(desde, corte]`. Determinista: el mismo insumo da siempre el mismo
/// resultado, sin depender del orden de las listas ni de la hora.
ResultadoEmparejamiento emparejarEstadoDeCuenta({
  required Fecha corte,
  required Fecha desde,
  required List<MovimientoComparable> movimientos,
  required List<LineaEstado> lineas,
  ParametrosConciliacion parametros = parametrosDeConciliacion,
}) {
  final libres = {for (final m in movimientos) m.id: m};
  final lineasLibres = {for (final l in lineas) l.id: l};
  final parejas = <ParejaEmparejada>[];

  int dias(MovimientoComparable m, LineaEstado l) =>
      m.fecha.diasHasta(l.fecha).abs();

  int orden(_Candidato a, _Candidato b) {
    var r = a.dias.compareTo(b.dias);
    if (r != 0) return r;
    r = b.parecido.compareTo(a.parecido);
    if (r != 0) return r;
    r = a.diferencia.abs().compareTo(b.diferencia.abs());
    if (r != 0) return r;
    r = a.m.id.compareTo(b.m.id);
    if (r != 0) return r;
    return a.l.id.compareTo(b.l.id);
  }

  List<_Candidato> candidatos(bool Function(_Candidato) sirve) {
    final lista = <_Candidato>[];
    for (final m in libres.values) {
      for (final l in lineasLibres.values) {
        final c = _Candidato(
          m,
          l,
          dias(m, l),
          parecidoDeComercio(m.comercio, l.texto),
          m.efecto - l.importe,
        );
        if (sirve(c)) lista.add(c);
      }
    }
    return lista..sort(orden);
  }

  void tomar(List<_Candidato> lista, ComoVinculo Function(_Candidato) como) {
    for (final c in lista) {
      if (!libres.containsKey(c.m.id) || !lineasLibres.containsKey(c.l.id)) {
        continue;
      }
      libres.remove(c.m.id);
      lineasLibres.remove(c.l.id);
      parejas.add(
        ParejaEmparejada(movimientoId: c.m.id, lineaId: c.l.id, como: como(c)),
      );
    }
  }

  // Pasada 1: exacta (mismo importe y dirección, dentro de la tolerancia).
  tomar(
    candidatos(
      (c) => c.diferencia == 0 && c.dias <= parametros.toleranciaDe(c.m.tipo),
    ),
    (c) => c.dias == 0 ? ComoVinculo.exacto : ComoVinculo.tolerancia,
  );

  // Pasada 2: débil (mismo importe, línea del periodo, fuera de la tolerancia).
  tomar(
    candidatos(
      (c) =>
          c.diferencia == 0 &&
          c.l.fecha.despuesDe(desde) &&
          !c.l.fecha.despuesDe(corte),
    ),
    (_) => ComoVinculo.debil,
  );

  // Pasada 3: posible con diferencia (no se empareja sola).
  final posibles = <PosibleConDiferencia>[];
  final enPosible = <String>{};
  final lineasEnPosible = <String>{};
  for (final c in candidatos(
    (c) =>
        c.diferencia != 0 &&
        (c.m.efecto > 0) == (c.l.importe > 0) &&
        c.dias <= parametros.toleranciaDe(c.m.tipo) &&
        c.parecido > 0 &&
        c.diferencia.abs() * 10000 <= c.m.monto * parametros.diferenciaMaximaPb,
  )) {
    if (enPosible.contains(c.m.id) || lineasEnPosible.contains(c.l.id)) {
      continue;
    }
    enPosible.add(c.m.id);
    lineasEnPosible.add(c.l.id);
    posibles.add(
      PosibleConDiferencia(
        movimientoId: c.m.id,
        lineaId: c.l.id,
        diferencia: c.diferencia,
      ),
    );
  }

  // Lo que sobra.
  final conPareja = {for (final p in parejas) p.movimientoId: p};
  final sinPareja = <MovimientoSinPareja>[];
  final ordenados = libres.values.toList()
    ..sort((a, b) {
      final r = a.fecha.compareTo(b.fecha);
      return r != 0 ? r : a.id.compareTo(b.id);
    });
  for (final m in ordenados) {
    final posible = enPosible.contains(m.id);
    final hermano = movimientos.any(
      (o) =>
          o.id != m.id &&
          conPareja.containsKey(o.id) &&
          o.tipo == m.tipo &&
          o.efecto == m.efecto &&
          o.fecha.diasHasta(m.fecha).abs() <= parametros.toleranciaDe(m.tipo),
    );
    sinPareja.add(
      MovimientoSinPareja(
        movimientoId: m.id,
        resultado: posible || parametros.enGracia(m.fecha, corte)
            ? ResultadoVinculo.enEspera
            : ResultadoVinculo.fuera,
        posibleDuplicado: !posible && hermano,
        conPosible: posible,
      ),
    );
  }
  final faltantes = [
    for (final l in lineas)
      if (lineasLibres.containsKey(l.id) && !lineasEnPosible.contains(l.id))
        l.id,
  ]..sort();

  return ResultadoEmparejamiento(
    parejas: parejas,
    posibles: posibles,
    sinPareja: sinPareja,
    lineasFaltantes: faltantes,
  );
}

/// Cómo se explica la diferencia entre el límite disponible del estado y el
/// disponible del libro al corte (sección 3.3 de la especificación):
/// `Δ = Σ(libro que no sale en el estado) − Σ(estado que no está en el libro)
/// ± diferencias de importe`.
class DiferenciaExplicada {
  const DiferenciaExplicada({
    required this.delta,
    required this.libroNoSale,
    required this.estadoNoEsta,
    required this.diferenciasDeImporte,
  });

  /// `LDE − disponible del libro al corte`.
  final int delta;

  /// Σ del efecto de los movimientos sin pareja (fuera y en espera) que el
  /// libro tiene al corte y el estado no.
  final int libroNoSale;

  /// Σ de las líneas del estado que no están en el libro.
  final int estadoNoEsta;

  /// Σ(efecto del libro − importe de la línea) de las parejas con importe
  /// distinto (posibles con diferencia, confirmadas o no).
  final int diferenciasDeImporte;

  int get explicado => libroNoSale - estadoNoEsta + diferenciasDeImporte;

  /// Lo que queda sin explicar (MSI, cargos del banco o pagos en tránsito); la
  /// pantalla lo dice tal cual y no inventa una causa.
  int get residuo => delta - explicado;
}

/// La diferencia explicada de un corte. [movimientos] y [lineas] son los que se
/// emparejaron en [resultado]; solo cuentan los movimientos con fecha `≤ corte`
/// (el disponible del libro al corte no incluye lo posterior).
DiferenciaExplicada explicarDiferencia({
  required int limiteDisponibleDelEstado,
  required int disponibleDelLibroAlCorte,
  required Fecha corte,
  required List<MovimientoComparable> movimientos,
  required List<LineaEstado> lineas,
  required ResultadoEmparejamiento resultado,
}) {
  final porId = {for (final m in movimientos) m.id: m};
  final lineaPorId = {for (final l in lineas) l.id: l};
  var libroNoSale = 0;
  for (final s in resultado.sinPareja) {
    final m = porId[s.movimientoId];
    if (m == null || m.fecha.despuesDe(corte) || s.conPosible) continue;
    libroNoSale += m.efecto;
  }
  var estadoNoEsta = 0;
  for (final id in resultado.lineasFaltantes) {
    estadoNoEsta += lineaPorId[id]?.importe ?? 0;
  }
  var diferencias = 0;
  for (final p in resultado.parejas) {
    diferencias += p.diferencia;
  }
  for (final p in resultado.posibles) {
    diferencias += p.diferencia;
  }
  return DiferenciaExplicada(
    delta: limiteDisponibleDelEstado - disponibleDelLibroAlCorte,
    libroNoSale: libroNoSale,
    estadoNoEsta: estadoNoEsta,
    diferenciasDeImporte: diferencias,
  );
}
