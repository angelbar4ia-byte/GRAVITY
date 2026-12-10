/// Conciliar el libro con el estado de cuenta de una tarjeta
/// (`docs/specs/fase-8-finanzas-conciliacion-estado-cuenta.md`, entregas E2 y
/// E3). Dart puro, en centavos enteros, sin red ni IA.
///
/// - Qué movimientos del libro se comparan ([movimientosComparables]).
/// - En qué estado está cada uno frente a los cortes ([situacionesDeLaTarjeta];
///   estados de la sección 4.2: `en_espera`, `conciliado`, `fuera`, `resuelto`).
/// - El disponible estimado por el estado ([disponibleAjustadoPorEstado]):
///   **referencia**, nunca decide un bloqueo (D35).
/// - La lista manual «sin revisar» con «Todo lo demás sí sale»
///   ([conciliarListaManual]).
/// - Cómo se resuelve una alerta ([vinculoDeResolucion]).
/// - Cuándo y qué avisa al teléfono ([avisosDeConciliacion]): una frase fija,
///   **sin cifras, comercios ni nombre de tarjeta** (D3, D6).
library;

import 'ahorro_datos.dart';
import 'conciliacion_datos.dart';
import 'configuracion.dart';
import 'datos_finanzas.dart';
import 'emparejar_estado_cuenta.dart';
import 'fecha.dart';
import 'libro.dart';
import 'libros.dart';
import 'limite_disponible_estado.dart';
import 'limite_tarjeta.dart';
import 'motivo.dart';

// ----------------------------------------------------- qué se compara

/// La deuda [deudaId] y la cuenta de su tarjeta, o `null` si no es una tarjeta
/// de crédito con libro.
({Deuda deuda, Cuenta cuenta})? _tarjetaDeDeuda(
  DatosFinanzas d,
  String deudaId,
) {
  final deuda = d.deudas.where((x) => x.id == deudaId).firstOrNull;
  final cuentaId = deuda?.cuentaPasivoId;
  final cuenta = cuentaId == null ? null : d.cuenta(cuentaId);
  if (deuda == null || cuenta == null || cuenta.tipo != TipoCuenta.tarjeta) {
    return null;
  }
  return (deuda: deuda, cuenta: cuenta);
}

/// Los movimientos del libro de la tarjeta de [deudaId] que se **comparan** con
/// el estado de cuenta (sección 2 de la especificación): activos (ni anulados ni
/// contraasientos), confirmados, de tipo compra con la tarjeta, pago o
/// transferencia hacia ella, o reembolso.
///
/// **No comparables:** apertura o saldo inicial, anulaciones y su original,
/// cargos del banco (tienen su aviso de duplicado), lo importado de un estado de
/// cuenta (`via = importacion`), compras a MSI (su origen es la cuenta del MSI)
/// y los pendientes de confirmar.
List<MovimientoComparable> movimientosComparables(
  DatosFinanzas d,
  String deudaId,
) {
  final t = _tarjetaDeDeuda(d, deudaId);
  if (t == null) return const [];
  final vista = d.vista(t.deuda.libroId);
  final lista = <MovimientoComparable>[];
  for (final m in vista.movimientos) {
    if (m.tipo == TipoMovimiento.anulacion || m.anulaA != null) continue;
    if (m.via == ViaCaptura.importacion) continue;
    if (vista.estadoDe(m.id) != EstadoMovimiento.confirmado) continue;
    if (vista.estaAnulado(m.id)) continue;
    TipoComparable? tipo;
    if (m.tipo == TipoMovimiento.gasto &&
        m.cuentaOrigenId == t.cuenta.id &&
        esCompraConTarjeta(d, m)) {
      tipo = TipoComparable.compra;
    } else if ((m.tipo == TipoMovimiento.pagoDeuda ||
            m.tipo == TipoMovimiento.transferencia) &&
        m.cuentaDestinoId == t.cuenta.id) {
      tipo = TipoComparable.pago;
    } else if (m.tipo == TipoMovimiento.reembolso &&
        m.cuentaDestinoId == t.cuenta.id) {
      tipo = TipoComparable.reembolso;
    }
    if (tipo == null) continue;
    lista.add(
      MovimientoComparable(
        id: m.id,
        fecha: m.fecha,
        tipo: tipo,
        monto: m.monto,
        comercio: m.comercio,
        registradoEn: m.registradoEn,
      ),
    );
  }
  lista.sort((a, b) {
    final r = a.fecha.compareTo(b.fecha);
    return r != 0 ? r : a.id.compareTo(b.id);
  });
  return lista;
}

// ------------------------------------------------------------- vínculos

/// El vínculo vigente (el más reciente) de cada movimiento frente a un corte.
Map<String, VinculoEstadoCuenta> vinculosVigentesDelCorte(
  Iterable<VinculoEstadoCuenta> vinculos,
  String deudaId,
  Fecha corte,
) {
  final porMovimiento = <String, VinculoEstadoCuenta>{};
  for (final v in vinculos) {
    if (v.deudaId != deudaId || v.fechaCorte != corte) continue;
    final actual = porMovimiento[v.movimientoId];
    if (actual == null || v.masRecienteQue(actual)) {
      porMovimiento[v.movimientoId] = v;
    }
  }
  return porMovimiento;
}

/// El vínculo más reciente de un movimiento, frente a cualquier corte.
Map<String, VinculoEstadoCuenta> vinculosVigentesDeLaTarjeta(
  Iterable<VinculoEstadoCuenta> vinculos,
  String deudaId,
) {
  final porMovimiento = <String, VinculoEstadoCuenta>{};
  for (final v in vinculos) {
    if (v.deudaId != deudaId) continue;
    final actual = porMovimiento[v.movimientoId];
    if (actual == null || v.masRecienteQue(actual)) {
      porMovimiento[v.movimientoId] = v;
    }
  }
  return porMovimiento;
}

/// La conciliación vigente de cada corte de [deudaId].
Map<Fecha, CorteConciliado> cortesConciliadosVigentes(
  Iterable<CorteConciliado> cortes,
  String deudaId,
) {
  final porCorte = <Fecha, CorteConciliado>{};
  for (final c in cortes) {
    if (c.deudaId != deudaId) continue;
    final actual = porCorte[c.fechaCorte];
    if (actual == null || c.masRecienteQue(actual)) porCorte[c.fechaCorte] = c;
  }
  return porCorte;
}

// ------------------------------------------------------------ estados

/// En qué está un movimiento comparable frente a los cortes de su tarjeta.
enum EstadoConciliacion {
  /// No hay con qué comparar: no hay estado de cuenta o el periodo del corte
  /// que lo cubre es desconocido (caso límite 1).
  sinComparar('Sin comparar'),

  /// Lo cubre un corte que aún no se concilia.
  sinRevisar('Sin revisar'),

  /// Pendiente de aparecer: todavía no tiene por qué estar en el estado.
  enEspera('Pendiente de aparecer'),

  /// Salió en el estado (o se da por salido).
  conciliado('Sale en el estado'),

  /// Debía salir y no salió. **Es lo único que alerta.**
  fuera('Sin pareja en el estado'),

  /// La persona lo cerró.
  resuelto('Resuelto'),

  /// Esperó 45 días sin estado que lo cubra: se revisa en la app, **sin aviso
  /// al teléfono**.
  porRevisar('Por revisar'),

  /// Se registró después de conciliar el corte que lo cubre: no alerta; ofrece
  /// volver a conciliar ese corte.
  registradoDespues('Registrado después de conciliar');

  const EstadoConciliacion(this.etiqueta);

  /// Texto para la pantalla (nunca solo color).
  final String etiqueta;
}

/// Un movimiento comparable con su estado de conciliación.
class SituacionDeMovimiento {
  const SituacionDeMovimiento({
    required this.comparable,
    required this.estado,
    this.vinculo,
    this.corte,
  });

  final MovimientoComparable comparable;
  final EstadoConciliacion estado;

  /// El vínculo vigente (el más reciente), si lo tiene.
  final VinculoEstadoCuenta? vinculo;

  /// El corte con el que se relaciona ahora: el del vínculo o el que lo cubre.
  final Fecha? corte;

  String get movimientoId => comparable.id;

  /// `true` si entra a la alerta (sección 6.1): solo `fuera`.
  bool get alerta => estado == EstadoConciliacion.fuera;

  /// `true` si cuenta en la insignia «N por revisar» de la ficha.
  bool get porRevisar =>
      estado == EstadoConciliacion.fuera ||
      estado == EstadoConciliacion.porRevisar;
}

/// El estado de cada movimiento comparable de la tarjeta de [deudaId] con lo
/// guardado hasta [hoy] (sección 4.2). Sin reloj: [hoy] lo da quien llama.
///
/// Un movimiento **posterior al corte** es `en_espera` sin marcar nada
/// (derivado). Con vínculo, vale el más reciente.
List<SituacionDeMovimiento> situacionesDeLaTarjeta(
  DatosFinanzas d,
  String deudaId, {
  required Fecha hoy,
  ParametrosConciliacion parametros = parametrosDeConciliacion,
}) {
  final comparables = movimientosComparables(d, deudaId);
  final cortes = [
    for (final e in estadosVigentesDeLaDeuda(d.estadosDeCuenta, deudaId))
      e.fechaCorte,
  ];
  final vinculos = vinculosVigentesDeLaTarjeta(d.vinculosEstadoCuenta, deudaId);
  final conciliados = cortesConciliadosVigentes(d.cortesConciliados, deudaId);

  Fecha? cubre(Fecha f, {Fecha? despuesDe}) {
    for (final c in cortes) {
      if (despuesDe != null && !c.despuesDe(despuesDe)) continue;
      if (!f.despuesDe(c)) return c;
    }
    return null;
  }

  bool esperaVencida(MovimientoComparable m) =>
      m.fecha.diasHasta(hoy) >= parametros.esperaMaximaDias;

  SituacionDeMovimiento de(MovimientoComparable m) {
    SituacionDeMovimiento s(
      EstadoConciliacion e, {
      VinculoEstadoCuenta? v,
      Fecha? corte,
    }) => SituacionDeMovimiento(
      comparable: m,
      estado: e,
      vinculo: v,
      corte: corte ?? v?.fechaCorte,
    );

    final v = vinculos[m.id];
    if (v != null) {
      switch (v.resultado) {
        case ResultadoVinculo.conciliado:
          return s(EstadoConciliacion.conciliado, v: v);
        case ResultadoVinculo.resuelto:
          return s(EstadoConciliacion.resuelto, v: v);
        case ResultadoVinculo.fuera:
          return s(EstadoConciliacion.fuera, v: v);
        case ResultadoVinculo.enEspera:
          final siguiente = cubre(m.fecha, despuesDe: v.fechaCorte);
          if (siguiente != null) {
            return s(EstadoConciliacion.sinRevisar, v: v, corte: siguiente);
          }
          return s(
            esperaVencida(m)
                ? EstadoConciliacion.porRevisar
                : EstadoConciliacion.enEspera,
            v: v,
          );
      }
    }
    if (cortes.isEmpty) return s(EstadoConciliacion.sinComparar);
    final c = cubre(m.fecha);
    if (c == null) {
      return s(
        esperaVencida(m)
            ? EstadoConciliacion.porRevisar
            : EstadoConciliacion.enEspera,
        corte: cortes.last,
      );
    }
    final conciliado = conciliados[c];
    if (conciliado != null) {
      return s(
        m.registradoEn.isAfter(conciliado.registradoEn)
            ? EstadoConciliacion.registradoDespues
            : EstadoConciliacion.sinRevisar,
        corte: c,
      );
    }
    final periodoConocido = cortes.first != c;
    return s(
      periodoConocido
          ? EstadoConciliacion.sinRevisar
          : EstadoConciliacion.sinComparar,
      corte: c,
    );
  }

  return [for (final m in comparables) de(m)];
}

/// Todo lo que la ficha y la vista de conciliación muestran de una tarjeta.
class PanoramaDeConciliacion {
  const PanoramaDeConciliacion({
    required this.deudaId,
    required this.situaciones,
    required this.cortes,
  });

  final String deudaId;
  final List<SituacionDeMovimiento> situaciones;

  /// Los registros vigentes de cada corte, del más antiguo al más reciente.
  final List<EstadoDeCuenta> cortes;

  List<SituacionDeMovimiento> de(EstadoConciliacion estado) => [
    for (final s in situaciones)
      if (s.estado == estado) s,
  ];

  /// «N por revisar»: `fuera` y `por revisar` (sección 6.2: la insignia queda
  /// hasta resolverse, aunque ya no avise al teléfono).
  int get porRevisar => situaciones.where((s) => s.porRevisar).length;

  EstadoDeCuenta? get ultimoCorte => cortes.isEmpty ? null : cortes.last;
}

PanoramaDeConciliacion panoramaDeConciliacion(
  DatosFinanzas d,
  String deudaId, {
  required Fecha hoy,
  ParametrosConciliacion parametros = parametrosDeConciliacion,
}) => PanoramaDeConciliacion(
  deudaId: deudaId,
  situaciones: situacionesDeLaTarjeta(
    d,
    deudaId,
    hoy: hoy,
    parametros: parametros,
  ),
  cortes: estadosVigentesDeLaDeuda(d.estadosDeCuenta, deudaId),
);

// ------------------------------------------------- el disponible por el estado

/// El disponible estimado por el estado de cuenta (`LDE_aj`, sección 3.3):
///
/// `LDE_aj = LDE − Σ(compras del libro que no están en ese estado) +
/// Σ(pagos y reembolsos del libro que no están en ese estado)`
///
/// «No están en ese estado» = los movimientos comparables **sin vínculo
/// `conciliado` con ese corte** y con fecha posterior al corte, o que están en
/// espera o fuera. Cada movimiento cae en **uno** de los dos grupos (ya está
/// dentro del LDE, o se resta o suma aparte): nunca se cuenta dos veces.
///
/// **Referencia:** no mueve el disponible de D35 ni decide un bloqueo. Puede ser
/// negativa (sobregiro según el estado).
class DisponibleAjustadoPorEstado {
  const DisponibleAjustadoPorEstado({
    required this.limiteDisponible,
    required this.corte,
    required this.compras,
    required this.abonos,
    required this.movimientoIds,
  });

  /// El LDE del registro vigente del corte.
  final int limiteDisponible;
  final Fecha corte;

  /// Σ de las compras del libro que no están en el estado (positivo).
  final int compras;

  /// Σ de los pagos y reembolsos del libro que no están en el estado
  /// (positivo).
  final int abonos;

  /// Los movimientos que se restan o suman aparte.
  final List<String> movimientoIds;

  int get valor => limiteDisponible - compras + abonos;

  /// Cuánto rebasa el límite según el estado (0 si no lo rebasa).
  int get sobreElLimite => valor < 0 ? -valor : 0;
}

/// `LDE_aj` de la tarjeta de [deudaId] con su último estado de cuenta, o `null`
/// si el último estado no trae límite disponible.
DisponibleAjustadoPorEstado? disponibleAjustadoPorEstado(
  DatosFinanzas d,
  String deudaId,
) {
  final estado = d.ultimoEstadoDeCuenta(deudaId);
  final lde = estado?.limiteDisponible;
  if (estado == null || lde == null) return null;
  final corte = estado.fechaCorte;
  final vinculos = vinculosVigentesDelCorte(
    d.vinculosEstadoCuenta,
    deudaId,
    corte,
  );
  var compras = 0;
  var abonos = 0;
  final ids = <String>[];
  for (final m in movimientosComparables(d, deudaId)) {
    final v = vinculos[m.id];
    final aparte =
        (v?.resultado == ResultadoVinculo.enEspera ||
            v?.resultado == ResultadoVinculo.fuera) ||
        (m.fecha.despuesDe(corte) &&
            v?.resultado != ResultadoVinculo.conciliado);
    if (!aparte) continue;
    ids.add(m.id);
    if (m.efecto > 0) {
      compras += m.efecto;
    } else {
      abonos += -m.efecto;
    }
  }
  return DisponibleAjustadoPorEstado(
    limiteDisponible: lde,
    corte: corte,
    compras: compras,
    abonos: abonos,
    movimientoIds: ids,
  );
}

/// El disponible del libro **al corte** de la tarjeta de [deudaId]: límite de la
/// ficha − saldo con lo de fecha `≤ corte` − MSI pendiente (la misma fórmula de
/// D35, mirada en esa fecha). `null` sin tarjeta o sin límite. Es solo para
/// explicar la diferencia con el límite disponible del estado.
int? disponibleDelLibroAlCorte(
  DatosFinanzas d,
  String deudaId,
  Fecha corte, {
  bool msiOcupanLimite = true,
}) {
  final t = _tarjetaDeDeuda(d, deudaId);
  final limite = t?.cuenta.limiteCentavos;
  if (t == null || limite == null || limite <= 0) return null;
  final vista = d.vista(t.deuda.libroId);
  final saldo = vista.saldo(t.cuenta.id, hasta: corte);
  var msi = 0;
  if (msiOcupanLimite) {
    for (final m in d.msi) {
      if (!m.activo || m.tarjetaDeudaId != deudaId) continue;
      final c = d.cuenta(m.cuentaPasivoId);
      if (c == null) continue;
      final s = d.vista(c.libroId ?? t.deuda.libroId).saldo(c.id, hasta: corte);
      if (s > 0) msi += s;
    }
  }
  return limite - saldo - msi;
}

// ------------------------------------------------------ lista manual

/// El periodo `(desde, corte]` de un corte: el corte anterior capturado o, si
/// no hay, el [desdeManual] que la persona pone. `null` si es desconocido (caso
/// límite 1): no se concilia.
Fecha? periodoDesdeDelCorte(
  DatosFinanzas d,
  String deudaId,
  Fecha corte, {
  Fecha? desdeManual,
}) {
  Fecha? anterior;
  for (final e in estadosVigentesDeLaDeuda(d.estadosDeCuenta, deudaId)) {
    if (e.fechaCorte.antesDe(corte)) anterior = e.fechaCorte;
  }
  if (anterior != null) return anterior;
  if (desdeManual != null && desdeManual.antesDe(corte)) return desdeManual;
  return null;
}

/// Los movimientos de la lista manual de un corte: comparables con fecha
/// `≤ corte` y `> desde − gracia` (los que vienen en espera del corte anterior
/// y los del periodo) que aún no están conciliados ni resueltos ni `fuera`.
/// Vacío si el periodo es desconocido.
List<SituacionDeMovimiento> listaManualDeCorte(
  DatosFinanzas d,
  String deudaId,
  Fecha corte, {
  required Fecha hoy,
  Fecha? desdeManual,
  ParametrosConciliacion parametros = parametrosDeConciliacion,
}) {
  final desde = periodoDesdeDelCorte(
    d,
    deudaId,
    corte,
    desdeManual: desdeManual,
  );
  if (desde == null) return const [];
  final piso = desde.sumarDias(-parametros.graciaDias);
  final lista = <SituacionDeMovimiento>[];
  for (final s in situacionesDeLaTarjeta(
    d,
    deudaId,
    hoy: hoy,
    parametros: parametros,
  )) {
    final f = s.comparable.fecha;
    if (f.despuesDe(corte) || !f.despuesDe(piso)) continue;
    switch (s.estado) {
      case EstadoConciliacion.conciliado:
      case EstadoConciliacion.resuelto:
      case EstadoConciliacion.fuera:
        continue;
      case EstadoConciliacion.sinComparar:
      case EstadoConciliacion.sinRevisar:
      case EstadoConciliacion.enEspera:
      case EstadoConciliacion.porRevisar:
      case EstadoConciliacion.registradoDespues:
        lista.add(s);
    }
  }
  return lista;
}

/// Calcula el id de un vínculo (UUID estable, lo decide quien llama): el mismo
/// movimiento, corte, resultado, cómo y vínculo anterior dan el mismo id
/// (reenviar no duplica; un cambio de opinión posterior da otro id).
typedef IdVinculo = String Function(
  String movimientoId,
  Fecha corte,
  ResultadoVinculo resultado,
  ComoVinculo como,
  String? previoId,
);

/// Lo que guarda una conciliación a mano.
class ConciliacionLista {
  const ConciliacionLista({required this.vinculos, required this.corte});

  final List<VinculoEstadoCuenta> vinculos;
  final CorteConciliado corte;
}

/// Concilia a mano el corte [corte]: la persona marca en [noSalen] lo que **no**
/// sale en su estado y todo lo demás de [lista] **sí sale**.
///
/// - Lo marcado → `fuera` o, si está en la gracia del corte, `en_espera`
///   (`marcado_por_persona`).
/// - Lo demás → `conciliado` (`manual`).
/// - Sin líneas del estado no hay emparejamiento: una captura a mano sin lista
///   nunca produce alertas por sí sola (sin datos, no se acusa).
ConciliacionLista conciliarListaManual({
  required List<SituacionDeMovimiento> lista,
  required Set<String> noSalen,
  required String libroId,
  required String deudaId,
  required Fecha corte,
  required String registradoPor,
  required DateTime registradoEn,
  required IdVinculo idVinculo,
  required String idCorte,
  ParametrosConciliacion parametros = parametrosDeConciliacion,
}) {
  final ids = {for (final s in lista) s.movimientoId};
  if (noSalen.any((id) => !ids.contains(id))) {
    throw const ErrorConciliacion(
      'Marcaste un movimiento que no está en la lista de este corte.',
    );
  }
  final vinculos = <VinculoEstadoCuenta>[];
  for (final s in lista) {
    final marcado = noSalen.contains(s.movimientoId);
    final resultado = !marcado
        ? ResultadoVinculo.conciliado
        : parametros.enGracia(s.comparable.fecha, corte)
        ? ResultadoVinculo.enEspera
        : ResultadoVinculo.fuera;
    final como = marcado ? ComoVinculo.marcadoPorPersona : ComoVinculo.manual;
    final previo = s.vinculo;
    // Nada cambió frente a lo ya decidido en este corte: no se agrega otro.
    if (previo != null &&
        previo.fechaCorte == corte &&
        previo.resultado == resultado &&
        previo.como == como) {
      continue;
    }
    vinculos.add(
      VinculoEstadoCuenta(
        id: idVinculo(s.movimientoId, corte, resultado, como, s.vinculo?.id),
        libroId: libroId,
        deudaId: deudaId,
        fechaCorte: corte,
        movimientoId: s.movimientoId,
        resultado: resultado,
        como: como,
        registradoPor: registradoPor,
        registradoEn: registradoEn,
      ),
    );
  }
  return ConciliacionLista(
    vinculos: vinculos,
    corte: CorteConciliado(
      id: idCorte,
      libroId: libroId,
      deudaId: deudaId,
      fechaCorte: corte,
      via: ViaConciliacion.manual,
      comparables: lista.length,
      registradoPor: registradoPor,
      registradoEn: registradoEn,
    ),
  );
}

/// Concilia con las **líneas del estado** (lector de PDF, E4): empareja
/// automáticamente y devuelve los vínculos y el resumen. Las líneas no se
/// guardan: solo cuántas faltan en la app. Las posibles con diferencia **no**
/// producen vínculo hasta que la persona decida ([ResultadoEmparejamiento
/// .confirmarPosible] o [ResultadoEmparejamiento.rechazarPosible]); mientras
/// tanto el movimiento queda en espera.
ConciliacionLista conciliarConEmparejamiento({
  required List<SituacionDeMovimiento> lista,
  required ResultadoEmparejamiento resultado,
  required String libroId,
  required String deudaId,
  required Fecha corte,
  required String registradoPor,
  required DateTime registradoEn,
  required IdVinculo idVinculo,
  required String idCorte,
}) {
  final vinculos = <VinculoEstadoCuenta>[];
  VinculoEstadoCuenta v(
    SituacionDeMovimiento s,
    ResultadoVinculo r,
    ComoVinculo c,
  ) => VinculoEstadoCuenta(
    id: idVinculo(s.movimientoId, corte, r, c, s.vinculo?.id),
    libroId: libroId,
    deudaId: deudaId,
    fechaCorte: corte,
    movimientoId: s.movimientoId,
    resultado: r,
    como: c,
    registradoPor: registradoPor,
    registradoEn: registradoEn,
  );
  for (final s in lista) {
    final pareja = resultado.parejaDe(s.movimientoId);
    if (pareja != null) {
      vinculos.add(v(s, ResultadoVinculo.conciliado, pareja.como));
      continue;
    }
    final sin = resultado.sinParejaDe(s.movimientoId);
    if (sin != null) {
      vinculos.add(v(s, sin.resultado, ComoVinculo.sinPareja));
    }
  }
  return ConciliacionLista(
    vinculos: vinculos,
    corte: CorteConciliado(
      id: idCorte,
      libroId: libroId,
      deudaId: deudaId,
      fechaCorte: corte,
      via: ViaConciliacion.pdf,
      comparables: lista.length,
      lineasSinCapturar: resultado.lineasFaltantes.length,
      registradoPor: registradoPor,
      registradoEn: registradoEn,
    ),
  );
}

/// El vínculo `en_espera` de un movimiento que se agrega desde la conciliación
/// con fecha anterior o igual al corte («Agregar un movimiento que aún no sale
/// en este estado»): `marcado_por_persona`.
VinculoEstadoCuenta vinculoDePendiente({
  required String movimientoId,
  required String libroId,
  required String deudaId,
  required Fecha corte,
  required String registradoPor,
  required DateTime registradoEn,
  required IdVinculo idVinculo,
}) => VinculoEstadoCuenta(
  id: idVinculo(
    movimientoId,
    corte,
    ResultadoVinculo.enEspera,
    ComoVinculo.marcadoPorPersona,
    null,
  ),
  libroId: libroId,
  deudaId: deudaId,
  fechaCorte: corte,
  movimientoId: movimientoId,
  resultado: ResultadoVinculo.enEspera,
  como: ComoVinculo.marcadoPorPersona,
  registradoPor: registradoPor,
  registradoEn: registradoEn,
);

// --------------------------------------------------------- resolver

/// Cómo se resuelve una alerta (sección 6.4): todo con confirmación.
enum SalidaDeAlerta {
  /// Ya apareció en un estado: `conciliado` (`ya_aparecio`).
  yaAparecio,

  /// Todavía no aparece, es reciente: vuelve a `en_espera` hasta el estado
  /// siguiente (**una sola vez** por corte).
  todaviaNo,

  /// Fue un error mío: abre la anulación con contraasiento; el vínculo es
  /// `resuelto` (`error_anulado`).
  errorMio,

  /// No es de esta tarjeta: reclasificar; el vínculo es `resuelto`.
  noEsDeEstaTarjeta,

  /// Revisado, está bien: `resuelto` (`revisado_ok`) con nota opcional.
  revisadoOk,
}

/// Puede cerrarse un movimiento con estado [s]: `fuera` o `por revisar`.
bool sePuedeResolver(SituacionDeMovimiento s) =>
    s.estado == EstadoConciliacion.fuera ||
    s.estado == EstadoConciliacion.porRevisar;

/// El vínculo con el que se resuelve [situacion]. No borra nada: es un vínculo
/// más reciente. [corte] es el corte contra el que se resuelve (el del vínculo
/// `fuera`; con «ya apareció», el estado más reciente).
VinculoEstadoCuenta vinculoDeResolucion({
  required SituacionDeMovimiento situacion,
  required SalidaDeAlerta salida,
  required Fecha corte,
  required String libroId,
  required String deudaId,
  required Iterable<VinculoEstadoCuenta> vinculosDeLaTarjeta,
  required String registradoPor,
  required DateTime registradoEn,
  required IdVinculo idVinculo,
  String? nota,
}) {
  if (!sePuedeResolver(situacion)) {
    throw const ErrorConciliacion('Ese movimiento no tiene nada por revisar.');
  }
  final limpia = nota?.trim();
  if (limpia != null && limpia.runes.length > notaVinculoMaxima) {
    throw const ErrorConciliacion(
      'La nota admite hasta $notaVinculoMaxima letras.',
    );
  }
  final (resultado, como) = switch (salida) {
    SalidaDeAlerta.yaAparecio => (
      ResultadoVinculo.conciliado,
      ComoVinculo.yaAparecio,
    ),
    SalidaDeAlerta.todaviaNo => (
      ResultadoVinculo.enEspera,
      ComoVinculo.marcadoPorPersona,
    ),
    SalidaDeAlerta.errorMio || SalidaDeAlerta.noEsDeEstaTarjeta => (
      ResultadoVinculo.resuelto,
      ComoVinculo.errorAnulado,
    ),
    SalidaDeAlerta.revisadoOk => (
      ResultadoVinculo.resuelto,
      ComoVinculo.revisadoOk,
    ),
  };
  if (salida == SalidaDeAlerta.todaviaNo) {
    final yaUsada = vinculosDeLaTarjeta.any(
      (v) =>
          v.movimientoId == situacion.movimientoId &&
          v.fechaCorte == corte &&
          v.resultado == ResultadoVinculo.enEspera &&
          v.como == ComoVinculo.marcadoPorPersona,
    );
    if (yaUsada) {
      throw const ErrorConciliacion(
        'Ya lo regresaste a espera una vez para este estado de cuenta.',
      );
    }
  }
  final conNota =
      (salida == SalidaDeAlerta.revisadoOk ||
          salida == SalidaDeAlerta.errorMio) &&
      limpia != null &&
      limpia.isNotEmpty;
  return VinculoEstadoCuenta(
    id: idVinculo(
      situacion.movimientoId,
      corte,
      resultado,
      como,
      situacion.vinculo?.id,
    ),
    libroId: libroId,
    deudaId: deudaId,
    fechaCorte: corte,
    movimientoId: situacion.movimientoId,
    resultado: resultado,
    como: como,
    nota: conNota ? limpia : null,
    registradoPor: registradoPor,
    registradoEn: registradoEn,
  );
}

/// Motivo sugerido al anular por «fue un error mío» (la persona puede
/// cambiarlo; debe pasar [motivoValido]: al menos 3 caracteres visibles).
const motivosSugeridosDeAnulacion = [
  'Registrado de más',
  'El banco no lo cobró',
];

// ---------------------------------------------------------- confiabilidad

/// Cuántos movimientos tienen (o tuvieron) un vínculo `fuera` frente a [corte]
/// y de cuántos se comparó: para la regla «no parece confiable».
class ConfiabilidadDeCorte {
  const ConfiabilidadDeCorte({
    required this.comparables,
    required this.fuera,
    required this.parametros,
  });

  final int comparables;
  final int fuera;
  final ParametrosConciliacion parametros;

  /// Con seis o más comparables y **más de la mitad** `fuera`, casi siempre es
  /// el periodo equivocado o una plantilla mal leída, no veinte errores del
  /// dueño (P-C5): no se avisa.
  bool get confiable =>
      comparables < parametros.minimoParaConfiabilidad ||
      fuera * 2 <= comparables;
}

ConfiabilidadDeCorte confiabilidadDelCorte(
  DatosFinanzas d,
  String deudaId,
  Fecha corte, {
  ParametrosConciliacion parametros = parametrosDeConciliacion,
}) {
  final conVinculo = <String>{};
  final fuera = <String>{};
  for (final v in d.vinculosEstadoCuenta) {
    if (v.deudaId != deudaId || v.fechaCorte != corte) continue;
    conVinculo.add(v.movimientoId);
    if (v.resultado == ResultadoVinculo.fuera) fuera.add(v.movimientoId);
  }
  final resumen = cortesConciliadosVigentes(
    d.cortesConciliados,
    deudaId,
  )[corte];
  return ConfiabilidadDeCorte(
    comparables: resumen?.comparables ?? conVinculo.length,
    fuera: fuera.length,
    parametros: parametros,
  );
}

// ------------------------------------------------------------- avisos

/// La frase fija del aviso de «movimiento fuera del estado» (sección 6.3):
/// **sin importes, sin comercios y sin el nombre de la tarjeta**.
const fraseAvisoMovimientoFuera =
    'Revisa tu tarjeta: hay movimientos que registraste y no salen en el '
    'estado de cuenta.';

/// La frase fija del aviso de la línea que el banco cobró y no está capturada
/// (decisión P-C3 del dueño, 10/dic/2026): mismas reglas, sin cifras.
const fraseAvisoLineaSinCapturar =
    'Revisa tu tarjeta: el banco cobró algo que no tienes capturado.';

/// Las dos clases de aviso de la conciliación (P-C3).
enum TipoAvisoConciliacion {
  /// Un movimiento registrado quedó fuera del estado.
  movimientoFuera(
    'fuera_ec',
    'movimiento_fuera_de_estado',
    fraseAvisoMovimientoFuera,
  ),

  /// El banco cobró una línea que no está capturada.
  lineaSinCapturar(
    'falta_ec',
    'linea_sin_capturar',
    fraseAvisoLineaSinCapturar,
  );

  const TipoAvisoConciliacion(
    this.prefijoDeClave,
    this.tipoDeAlerta,
    this.frase,
  );

  /// Prefijo de la clave del aviso: `fuera_ec:<deuda>:<corte>:n`.
  final String prefijoDeClave;

  /// `tipo` del catálogo de alertas (`TipoAlerta.clave`).
  final String tipoDeAlerta;

  /// La frase fija (sin cifras).
  final String frase;
}

/// Un aviso que corresponde que exista hoy.
class AvisoDeConciliacion {
  const AvisoDeConciliacion({
    required this.tipo,
    required this.deudaId,
    required this.corte,
    required this.numero,
  });

  final TipoAvisoConciliacion tipo;
  final String deudaId;
  final Fecha corte;

  /// 1 = el aviso; 2 = el recordatorio de `límite − 3 días`.
  final int numero;

  /// Clave única: impide repetirlo (`fuera_ec:<deuda>:<corte>:<n>`).
  String get clave => '${tipo.prefijoDeClave}:$deudaId:$corte:$numero';

  String get frase => tipo.frase;

  @override
  String toString() => 'AvisoDeConciliacion($clave)';
}

/// Los avisos que corresponde que existan **hoy** para un corte (sección 6.2),
/// los dos tipos de P-C3. El servidor los crea una sola vez por clave, así que
/// llamar otra vez no duplica. Un solo aviso por tarjeta y corte y por tipo,
/// aunque haya varios movimientos.
///
/// - `hoy ≤ corte` o sin conciliar el corte: nada.
/// - `conciliadoEl < límite`: el aviso (`:1`) mientras `hoy < límite`.
/// - A `límite − 3 días`: **un** recordatorio (`:2`), solo si sigue abierto y se
///   concilió antes de esa fecha.
/// - `hoy ≥ límite` o conciliado después del límite: ningún aviso al teléfono
///   (queda la insignia en la app).
/// - Una conciliación que «no parece confiable» no avisa.
List<AvisoDeConciliacion> avisosDeConciliacion({
  required String deudaId,
  required Fecha corte,
  required Fecha limitePago,
  required Fecha hoy,
  required Fecha? conciliadoEl,
  required int fueraSinResolver,
  required int lineasSinCapturar,
  required bool confiable,
}) {
  if (conciliadoEl == null || !confiable || !hoy.despuesDe(corte)) {
    return const [];
  }
  if (!hoy.antesDe(limitePago) || !conciliadoEl.antesDe(limitePago)) {
    return const [];
  }
  final recordatorio = limitePago.sumarDias(-3);
  final lista = <AvisoDeConciliacion>[];
  void agregar(TipoAvisoConciliacion tipo, int abiertos) {
    if (abiertos <= 0) return;
    lista.add(
      AvisoDeConciliacion(
        tipo: tipo,
        deudaId: deudaId,
        corte: corte,
        numero: 1,
      ),
    );
    if (!hoy.antesDe(recordatorio) && conciliadoEl.antesDe(recordatorio)) {
      lista.add(
        AvisoDeConciliacion(
          tipo: tipo,
          deudaId: deudaId,
          corte: corte,
          numero: 2,
        ),
      );
    }
  }

  agregar(TipoAvisoConciliacion.movimientoFuera, fueraSinResolver);
  agregar(TipoAvisoConciliacion.lineaSinCapturar, lineasSinCapturar);
  return lista;
}

/// A quién llega el aviso de la conciliación (P-C6, respuesta del dueño del
/// 10/dic/2026): a **todas las personas que escriben en el libro** de la
/// tarjeta, no solo a quien registró el movimiento. Quién lo registró no
/// importa: dos personas que escriben en un compartido reciben el mismo aviso.
///
/// Lo que **no** cambia (D19, regla 41):
/// - un lector (el que ve un compartido público sin ser miembro), la pareja en
///   un libro personal, la cuenta maestra, el familiar y el cuidador no lo
///   reciben (no escriben en ese libro);
/// - un libro archivado no tiene a nadie que escriba, así que no hay aviso;
/// - en el libro de Papá, el albacea (o el suplente solo si no hay albacea
///   vigente, D17).
///
/// [sinEscritura] son las personas que, aun siendo miembros, no escriben (la
/// cuenta maestra que no es la dueña: [permisoEnLibro] con `soloLectura`);
/// [sinRolFinanzas] las que no tienen el rol de Finanzas. Devuelve ids
/// únicos, ordenados, para que el resultado sea siempre el mismo.
List<String> destinatariosDeAvisoDeConciliacion(
  Libro libro, {
  required Fecha hoy,
  Set<String> sinEscritura = const {},
  Set<String> sinRolFinanzas = const {},
}) {
  final ids = <String>{};
  for (final m in libro.vigentes(hoy)) {
    final permiso = permisoEnLibro(
      libro,
      m.personaId,
      hoy: hoy,
      rolConFinanzas: !sinRolFinanzas.contains(m.personaId),
      soloLectura: sinEscritura.contains(m.personaId),
    );
    if (permiso.escribir) ids.add(m.personaId);
  }
  return ids.toList()..sort();
}

/// Los avisos de conciliación de la tarjeta de [deudaId] con lo guardado hoy:
/// para cada corte conciliado, cuántos movimientos siguen `fuera` y cuántas
/// líneas siguen sin capturar. Es lo que el servidor calcula con vínculos (ids y
/// resultado) y los resúmenes sin cifras.
List<AvisoDeConciliacion> avisosPendientesDeLaTarjeta(
  DatosFinanzas d,
  String deudaId, {
  required Fecha hoy,
  ParametrosConciliacion parametros = parametrosDeConciliacion,
}) {
  final situaciones = situacionesDeLaTarjeta(
    d,
    deudaId,
    hoy: hoy,
    parametros: parametros,
  );
  final conciliados = cortesConciliadosVigentes(d.cortesConciliados, deudaId);
  final lista = <AvisoDeConciliacion>[];
  for (final e in estadosVigentesDeLaDeuda(d.estadosDeCuenta, deudaId)) {
    final c = conciliados[e.fechaCorte];
    if (c == null) continue;
    final abiertos = situaciones
        .where((s) => s.alerta && s.vinculo?.fechaCorte == e.fechaCorte)
        .length;
    lista.addAll(
      avisosDeConciliacion(
        deudaId: deudaId,
        corte: e.fechaCorte,
        limitePago: e.fechaLimitePago,
        hoy: hoy,
        conciliadoEl: Fecha.deDateTime(c.registradoEn),
        fueraSinResolver: abiertos,
        lineasSinCapturar: c.lineasSinCapturar,
        confiable: confiabilidadDelCorte(
          d,
          deudaId,
          e.fechaCorte,
          parametros: parametros,
        ).confiable,
      ),
    );
  }
  return lista;
}

/// El motivo de una anulación es válido si tiene al menos [motivoMinimo]
/// caracteres visibles (regla 70; mismo criterio que el libro).
bool motivoDeAnulacionValido(String? motivo) => motivoValido(motivo);
