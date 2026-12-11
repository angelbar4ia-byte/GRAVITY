/// Sobres de pagos grandes (5.6 ter del diseño; sección 4.2 y 4.3 de
/// `docs/specs/fase-8-finanzas-presupuesto-seccion.md`). Dart puro; dinero en
/// centavos; semana en lunes; sin reloj propio (todo recibe `hoy`).
///
/// Un **gasto previsible** ([GastoPrevisible]) es la definición del gasto que
/// llega (predial, agua potable, refrendo, seguro). Un **sobre**
/// ([SobrePrevision]) es el apartado virtual de **un ciclo** de ese gasto:
/// cuando se paga, el sobre se cierra y nace el del ciclo siguiente.
///
/// ## Lo que se calcula y no se guarda (decisión del dueño, 12/dic/2026)
///
/// - **Saldo apartado** = `apartado_inicial` + Σ de las partidas `prevision`
///   de las semanas **cerradas** ([saldoApartado]). La semana en curso suma al
///   cerrarse; una semana pasada que nunca se activó no suma.
/// - **Aportación semanal** = `techo((objetivo − A) ÷ n)` ([aportacionSemanal]),
///   con `n` = semanas restantes contando la semana de hoy y la del
///   vencimiento ajustado ([semanasRestantes]).
/// - La ocurrencia del sobre es **solo el vencimiento**.
///
/// ## Redondeo (documentado)
///
/// La aportación se redondea **hacia arriba** al centavo (techo) y se
/// **recalcula cada semana** con lo que ya está apartado. Por eso el total del
/// ciclo es **exactamente** el objetivo: las semanas pagan el techo y la
/// última semana ([semanasRestantes] = 1) paga solo lo que falta, que nunca es
/// más que la semana anterior ni negativo. El último ciclo absorbe el residuo.
library;

import 'ahorro.dart' show reposicionTrasRetiro;
import 'calendario.dart';
import 'fecha.dart';
import 'flujo.dart';
import 'frecuencia.dart';
import 'presupuesto.dart';
import 'semana.dart';

/// Tope de un monto previsible (del servidor; evita desbordes en los cálculos).
const int maximoMontoPrevisible = 99999999999;

/// Ciclos permitidos en meses: bimestral, trimestral, semestral y anual. Lo
/// mensual es un compromiso, no un previsible. Nulo = pago único.
const Set<int> ciclosPermitidosEnMeses = {2, 3, 6, 12};

/// A dónde va lo que sobra de un sobre al pagarlo (`sobrante_a`). Por decisión
/// del dueño el valor por omisión es [siguienteCiclo].
enum DestinoDelSobrante {
  siguienteCiclo('siguiente_ciclo'),
  remanente('remanente');

  const DestinoDelSobrante(this.clave);
  final String clave;

  static DestinoDelSobrante deClave(String? clave) =>
      clave == remanente.clave ? remanente : siguienteCiclo;
}

/// Estado guardado de un sobre (`fin_sobres_prevision.estado`). «Cubierto» y
/// «No alcanza» **no se guardan**: son [EstadoDerivadoDelSobre].
enum EstadoDelSobre {
  apartando('apartando'),
  pagado('pagado'),
  cancelado('cancelado');

  const EstadoDelSobre(this.clave);
  final String clave;

  static EstadoDelSobre deClave(String? clave) {
    for (final e in values) {
      if (e.clave == clave) return e;
    }
    return apartando;
  }
}

/// El gasto que llega (`fin_gastos_previsibles`): qué es, cada cuánto vuelve y
/// de dónde sale. Es configuración, no libro de movimientos.
class GastoPrevisible {
  final String id;
  final String libroId;
  final String nombre;
  final String cuentaGastoId;
  final String? categoriaId;

  /// Monto estimado de cada pago, en centavos (1 a [maximoMontoPrevisible]).
  final int montoEstimado;

  /// Cada cuántos meses vuelve (2, 3, 6 o 12); nulo = pago único.
  final int? cicloMeses;

  /// Ancla calendario del primer ciclo: de ella se derivan los siguientes sin
  /// acumular el corrimiento de febrero.
  final Fecha primerVencimiento;

  /// Regla si el vencimiento cae en día inhábil. Por omisión, el siguiente día
  /// hábil (5.6 ter).
  final ReglaDiaInhabil regla;
  final Prioridad prioridad;
  final bool protegida;
  final DestinoDelSobrante sobranteA;
  final String? bienId;
  final bool activo;

  const GastoPrevisible({
    required this.id,
    required this.libroId,
    required this.nombre,
    required this.cuentaGastoId,
    this.categoriaId,
    required this.montoEstimado,
    this.cicloMeses,
    required this.primerVencimiento,
    this.regla = ReglaDiaInhabil.siguienteDiaHabil,
    this.prioridad = Prioridad.necesario,
    this.protegida = false,
    this.sobranteA = DestinoDelSobrante.siguienteCiclo,
    this.bienId,
    this.activo = true,
  });

  /// Revisa los límites del servidor. Lanza [ArgumentError] con un mensaje en
  /// español, sin cifras.
  void validar() {
    if (nombre.trim().isEmpty || nombre.trim().length > 80) {
      throw ArgumentError('El nombre debe tener de 1 a 80 caracteres');
    }
    if (montoEstimado < 1) {
      throw ArgumentError('El monto debe ser mayor que cero');
    }
    if (montoEstimado > maximoMontoPrevisible) {
      throw ArgumentError('El monto es demasiado grande');
    }
    final c = cicloMeses;
    if (c != null && !ciclosPermitidosEnMeses.contains(c)) {
      throw ArgumentError(
        'El ciclo debe ser bimestral, trimestral, semestral o anual',
      );
    }
  }

  /// Vencimiento **nominal** del ciclo [ciclo] (1 = el primero), anclado al
  /// día de [primerVencimiento]: si el mes es más corto, el último día (el
  /// 29/feb de un año bisiesto vuelve el 29/feb en el siguiente bisiesto, y en
  /// los demás años cae el 28/feb).
  ///
  /// Un pago único solo tiene el ciclo 1.
  Fecha vencimientoDelCiclo(int ciclo) {
    if (ciclo < 1) throw ArgumentError('El ciclo empieza en 1');
    final meses = cicloMeses;
    if (ciclo == 1) return primerVencimiento;
    if (meses == null) {
      throw ArgumentError('Un pago único no tiene más ciclos');
    }
    return Fecha.enMes(
      primerVencimiento.anio,
      primerVencimiento.mes + (ciclo - 1) * meses,
      primerVencimiento.dia,
    );
  }

  /// La partida de reserva que entra al plan con [aportacion] semanal
  /// (compromiso del presupuesto desde el primer día, aun con deuda).
  PartidaPlan partida(String sobreId, int aportacion) => PartidaPlan.reserva(
    id: sobreId,
    nombre: nombre,
    monto: aportacion,
    frecuencia: Frecuencia.semanal,
    cuentaGastoId: cuentaGastoId,
    protegida: protegida,
    prioridad: prioridad,
  );
}

/// El apartado virtual de un ciclo de un [GastoPrevisible]
/// (`fin_sobres_prevision`).
class SobrePrevision {
  final String id;
  final String gastoId;

  /// Número de ciclo (1 el primero); único por gasto.
  final int ciclo;

  /// Fecha **nominal** de este ciclo; la ajustada a día hábil se calcula
  /// ([vencimientoAjustado]) porque el calendario de inhábiles cambia.
  final Fecha vencimiento;

  /// Lo que se quiere tener al vencer. Se copia del monto estimado al nacer y
  /// se puede ajustar mientras el sobre esté abierto.
  final int objetivo;

  /// Lo que la persona declara que **ya tiene** al crear el sobre, o lo que
  /// sobró del ciclo anterior.
  final int apartadoInicial;

  /// Dónde está el dinero (solo para mostrar «disponible real»; no mueve nada).
  final String? cuentaDestinoId;
  final EstadoDelSobre estado;
  final String? pagoMovimientoId;
  final Fecha? pagadoEl;

  const SobrePrevision({
    required this.id,
    required this.gastoId,
    this.ciclo = 1,
    required this.vencimiento,
    required this.objetivo,
    this.apartadoInicial = 0,
    this.cuentaDestinoId,
    this.estado = EstadoDelSobre.apartando,
    this.pagoMovimientoId,
    this.pagadoEl,
  });

  bool get abierto => estado == EstadoDelSobre.apartando;

  /// Revisa los límites del servidor. Lanza [ArgumentError] con un mensaje en
  /// español, sin cifras.
  void validar() {
    if (ciclo < 1) throw ArgumentError('El ciclo empieza en 1');
    if (objetivo < 1) {
      throw ArgumentError('El objetivo debe ser mayor que cero');
    }
    if (objetivo > maximoMontoPrevisible) {
      throw ArgumentError('El objetivo es demasiado grande');
    }
    if (apartadoInicial < 0) {
      throw ArgumentError('Lo apartado no puede ser negativo');
    }
    if (apartadoInicial > objetivo) {
      throw ArgumentError('Lo que ya tienes no puede pasar del objetivo');
    }
    final pagado = estado == EstadoDelSobre.pagado;
    if (pagado != (pagoMovimientoId != null) || pagado != (pagadoEl != null)) {
      throw ArgumentError(
        'Un sobre pagado lleva su movimiento y su fecha; los demás, ninguno',
      );
    }
  }

  SobrePrevision copiar({
    Fecha? vencimiento,
    int? objetivo,
    int? apartadoInicial,
    String? cuentaDestinoId,
    EstadoDelSobre? estado,
    String? pagoMovimientoId,
    Fecha? pagadoEl,
  }) => SobrePrevision(
    id: id,
    gastoId: gastoId,
    ciclo: ciclo,
    vencimiento: vencimiento ?? this.vencimiento,
    objetivo: objetivo ?? this.objetivo,
    apartadoInicial: apartadoInicial ?? this.apartadoInicial,
    cuentaDestinoId: cuentaDestinoId ?? this.cuentaDestinoId,
    estado: estado ?? this.estado,
    pagoMovimientoId: pagoMovimientoId ?? this.pagoMovimientoId,
    pagadoEl: pagadoEl ?? this.pagadoEl,
  );
}

/// Lo que una partida `prevision` de una semana asignó a un sobre.
class AportacionDeSemana {
  final String sobreId;
  final Semana semana;
  final int asignado;

  /// La semana ya se cerró: solo entonces suma al apartado.
  final bool cerrada;

  const AportacionDeSemana({
    required this.sobreId,
    required this.semana,
    required this.asignado,
    required this.cerrada,
  });
}

// ----------------------------------------------------------------- cálculos

/// División entera **hacia arriba** (techo) de [numerador] entre
/// [denominador], para numeradores positivos.
int techoDeDivision(int numerador, int denominador) {
  if (denominador <= 0) {
    throw ArgumentError.value(denominador, 'denominador', 'debe ser positivo');
  }
  if (numerador <= 0) return 0;
  return (numerador + denominador - 1) ~/ denominador;
}

/// Fecha en que de verdad vence el [sobre] de [gasto]: su fecha nominal
/// ajustada con la regla del gasto y el calendario del hogar (5.6 ter; P5).
Fecha vencimientoAjustado(
  GastoPrevisible gasto,
  SobrePrevision sobre,
  CalendarioDiasInhabiles calendario,
) => ajustarADiaHabil(sobre.vencimiento, gasto.regla, calendario);

/// Semanas restantes `n` hasta [vencimientoAjustado], desde la semana de
/// [hoy]: el número de lunes de la semana de hoy a la del vencimiento,
/// **contando ambas**; mínimo 1.
///
/// Ejemplo (P1): semana 1 y vencimiento en la semana 12 → 12 (las
/// aportaciones son las semanas 1 a 12). El pago llega en la semana `n`.
int semanasRestantes(Fecha hoy, Fecha vencimientoAjustado) {
  final n =
      Semana.de(hoy).semanasHasta(Semana.de(vencimientoAjustado)) + 1;
  return n < 1 ? 1 : n;
}

/// Aportación de esta semana: `techo((objetivo − apartado) ÷ n)`; en la última
/// semana ([semanasRestantes] = 1) es lo que falta, nunca más. Con el
/// apartado en o sobre el objetivo es 0 (cubierto).
int aportacionSemanal({
  required int objetivo,
  required int apartado,
  required int semanasRestantes,
}) {
  final falta = objetivo - apartado;
  if (falta <= 0) return 0;
  if (semanasRestantes <= 1) return falta;
  return techoDeDivision(falta, semanasRestantes);
}

/// Saldo apartado de [sobre]: `apartado_inicial` + Σ de lo asignado en las
/// semanas **cerradas** a ese sobre. La semana en curso y las semanas que
/// nunca se activaron no suman.
int saldoApartado(
  SobrePrevision sobre,
  Iterable<AportacionDeSemana> aportaciones,
) =>
    sobre.apartadoInicial +
    aportaciones
        .where((a) => a.sobreId == sobre.id && a.cerrada)
        .fold(0, (t, a) => t + a.asignado);

/// Saldo, apartado y disponible real de una cuenta de previsión.
class DisponibleReal {
  final int saldo;
  final int apartado;

  const DisponibleReal(this.saldo, this.apartado);

  int get disponible => saldo - apartado;
}

/// «Saldo / apartado / disponible real» de una cuenta: [saldoDeLaCuenta] sale
/// del libro; el apartado es la suma de [apartados] (el saldo apartado de cada
/// sobre abierto que usa esa cuenta como destino).
DisponibleReal disponibleRealDeCuenta(
  int saldoDeLaCuenta,
  Iterable<int> apartados,
) => DisponibleReal(saldoDeLaCuenta, apartados.fold(0, (t, a) => t + a));

// ------------------------------------------------------------- estado y aviso

/// Estado calculado de un sobre (nunca se guarda).
enum EstadoDerivadoDelSobre {
  /// Lo apartado alcanza el objetivo.
  cubierto,

  /// Hay aportación y es igual o menor a la partida de la semana en curso.
  apartando,

  /// La aportación necesaria supera la partida de la semana en curso, o llegó
  /// el día del pago y falta.
  noAlcanza,

  /// El vencimiento ajustado ya pasó y el sobre sigue abierto.
  vencidoSinPagar,
  pagado,
  cancelado,
}

/// Las salidas que ofrece el aviso «el sobre no alcanza» (5.6 ter). Son
/// **texto**: ninguna se aplica sola ni se asume un descuento.
enum OpcionParaCubrir {
  moverLaFecha('Mover la fecha de pago, si el trámite lo permite.'),
  parcialidades('Pagar en parcialidades o a meses, si el proveedor lo ofrece.'),
  recortarCategoria('Recortar una categoría para apartar más.'),
  cubrirConElRemanente('Cubrir la diferencia con el remanente.');

  const OpcionParaCubrir(this.texto);
  final String texto;
}

/// El aviso en pantalla «el sobre no alcanza» (P6): la nueva aportación, la
/// diferencia y las opciones.
class AvisoSobreNoAlcanza {
  /// Lo que habría que apartar cada semana desde ahora.
  final int aportacionNecesaria;

  /// Lo que la semana en curso tiene asignado hoy (cero si no está activada).
  final int aportacionActual;
  final List<OpcionParaCubrir> opciones;

  const AvisoSobreNoAlcanza({
    required this.aportacionNecesaria,
    required this.aportacionActual,
    this.opciones = OpcionParaCubrir.values,
  });

  /// Cuánto sube la aportación semanal.
  int get diferencia => aportacionNecesaria - aportacionActual;
}

/// Todo lo que la pantalla necesita saber de un sobre hoy.
class EvaluacionDeSobre {
  final GastoPrevisible gasto;
  final SobrePrevision sobre;
  final Fecha vencimientoAjustado;

  /// `true` si la regla de día inhábil movió el vencimiento («pasó del sábado
  /// al lunes»).
  final bool seMovio;
  final int semanasRestantes;
  final int saldoApartado;

  /// Aportación que toca esta semana según lo apartado.
  final int aportacionNecesaria;
  final EstadoDerivadoDelSobre estado;

  /// Presente solo si [estado] es [EstadoDerivadoDelSobre.noAlcanza].
  final AvisoSobreNoAlcanza? aviso;

  const EvaluacionDeSobre({
    required this.gasto,
    required this.sobre,
    required this.vencimientoAjustado,
    required this.seMovio,
    required this.semanasRestantes,
    required this.saldoApartado,
    required this.aportacionNecesaria,
    required this.estado,
    required this.aviso,
  });

  /// Lo que falta para el objetivo.
  int get falta {
    final f = sobre.objetivo - saldoApartado;
    return f > 0 ? f : 0;
  }

  /// «Vence en X semanas»: las semanas que faltan sin contar la de hoy.
  int get venceEnSemanas => semanasRestantes - 1;
}

/// Evalúa [sobre] a [hoy]. [asignadoEstaSemana] es lo que la partida de la
/// semana en curso tiene asignado a este sobre; nulo si la semana no está
/// activada (entonces la aportación se calcula fresca y no puede quedar
/// corta).
EvaluacionDeSobre evaluarSobre({
  required GastoPrevisible gasto,
  required SobrePrevision sobre,
  required Fecha hoy,
  required Iterable<AportacionDeSemana> aportaciones,
  CalendarioDiasInhabiles? calendario,
  int? asignadoEstaSemana,
}) {
  final inhabiles = calendario ?? CalendarioFijo.vacio;
  final ajustado = vencimientoAjustado(gasto, sobre, inhabiles);
  final n = semanasRestantes(hoy, ajustado);
  final apartado = saldoApartado(sobre, aportaciones);
  final necesaria = aportacionSemanal(
    objetivo: sobre.objetivo,
    apartado: apartado,
    semanasRestantes: n,
  );

  EstadoDerivadoDelSobre estado;
  if (sobre.estado == EstadoDelSobre.pagado) {
    estado = EstadoDerivadoDelSobre.pagado;
  } else if (sobre.estado == EstadoDelSobre.cancelado) {
    estado = EstadoDerivadoDelSobre.cancelado;
  } else if (hoy.despuesDe(ajustado)) {
    estado = EstadoDerivadoDelSobre.vencidoSinPagar;
  } else if (apartado >= sobre.objetivo) {
    estado = EstadoDerivadoDelSobre.cubierto;
  } else if (!hoy.antesDe(ajustado)) {
    // Llegó el día del pago y falta.
    estado = EstadoDerivadoDelSobre.noAlcanza;
  } else if (asignadoEstaSemana != null && necesaria > asignadoEstaSemana) {
    estado = EstadoDerivadoDelSobre.noAlcanza;
  } else {
    estado = EstadoDerivadoDelSobre.apartando;
  }

  return EvaluacionDeSobre(
    gasto: gasto,
    sobre: sobre,
    vencimientoAjustado: ajustado,
    seMovio: ajustado != sobre.vencimiento,
    semanasRestantes: n,
    saldoApartado: apartado,
    aportacionNecesaria: necesaria,
    estado: estado,
    aviso: estado == EstadoDerivadoDelSobre.noAlcanza
        ? AvisoSobreNoAlcanza(
            aportacionNecesaria: necesaria,
            aportacionActual: asignadoEstaSemana ?? 0,
          )
        : null,
  );
}

// ------------------------------------------------------------------ proyección

/// El total que los sobres piden en una semana, con su desglose por gasto.
class SemanaProyectada {
  final Semana semana;
  final Map<String, int> porGasto;

  const SemanaProyectada(this.semana, this.porGasto);

  int get total => porGasto.values.fold(0, (t, a) => t + a);
}

/// Proyecta, semana a semana, lo que piden los sobres abiertos desde [desde]
/// durante [semanas] semanas, suponiendo que cada aportación se aparta
/// completa y que cada pago se hace en su semana por el objetivo exacto.
///
/// Después de cada pago nace el ciclo siguiente (si el gasto tiene ciclo y
/// sigue activo) con `objetivo = monto estimado` y su apartado inicial en cero:
/// así sale el régimen del diseño ($500.50, $418.00, $318.00, $278.00 y luego
/// $190.00 por semana). Un sobre ya vencido paga lo que falta la primera
/// semana y se da por pagado esa semana.
///
/// [apartadoPorSobre] trae el saldo apartado de cada sobre abierto (por
/// omisión, su `apartado_inicial`).
List<SemanaProyectada> proyectarAportaciones({
  required Semana desde,
  required int semanas,
  required Iterable<GastoPrevisible> gastos,
  required Iterable<SobrePrevision> sobresAbiertos,
  Map<String, int> apartadoPorSobre = const {},
  CalendarioDiasInhabiles? calendario,
}) {
  if (semanas < 0 || semanas > 1040) {
    throw ArgumentError.value(semanas, 'semanas', 'debe ir de 0 a 1040');
  }
  final inhabiles = calendario ?? CalendarioFijo.vacio;
  final porId = {for (final g in gastos) g.id: g};
  final filas = [
    for (var i = 0; i < semanas; i++) <String, int>{},
  ];
  for (final s in sobresAbiertos.where((s) => s.abierto)) {
    final gasto = porId[s.gastoId];
    if (gasto == null || !gasto.activo) continue;
    var ciclo = s.ciclo;
    var objetivo = s.objetivo;
    var apartado = apartadoPorSobre[s.id] ?? s.apartadoInicial;
    var vence = ajustarADiaHabil(s.vencimiento, gasto.regla, inhabiles);
    for (var w = 0; w < semanas; w++) {
      final semana = desde.mas(w);
      final n = semanasRestantes(semana.inicio, vence);
      final a = aportacionSemanal(
        objetivo: objetivo,
        apartado: apartado,
        semanasRestantes: n,
      );
      if (a > 0) filas[w][gasto.id] = (filas[w][gasto.id] ?? 0) + a;
      apartado += a;
      if (n > 1) continue;
      // Semana del pago: se paga el objetivo y nace el ciclo siguiente.
      final sobrante = apartado > objetivo ? apartado - objetivo : 0;
      if (gasto.cicloMeses == null) break;
      ciclo += 1;
      objetivo = gasto.montoEstimado;
      final inicial = gasto.sobranteA == DestinoDelSobrante.siguienteCiclo
          ? (sobrante < objetivo ? sobrante : objetivo)
          : 0;
      apartado = inicial;
      vence = ajustarADiaHabil(
        gasto.vencimientoDelCiclo(ciclo),
        gasto.regla,
        inhabiles,
      );
    }
  }
  return List.unmodifiable([
    for (var i = 0; i < semanas; i++)
      SemanaProyectada(desde.mas(i), Map.unmodifiable(filas[i])),
  ]);
}

// ---------------------------------------------------------------- pagar

/// Efecto de pagar un gasto desde su sobre (P4): se registra un gasto normal
/// (el libro no cambia de reglas) y se **vincula** al sobre.
class EfectoDelPago {
  /// Lo que el sobre había apartado al llegar el pago, **contando la
  /// aportación de la semana del pago** (el dinero se aparta al vivir la
  /// semana).
  final int apartadoAlPagar;
  final int pagado;

  /// Gasto devengado de la partida de reserva de esa semana:
  /// `asignado + (pagado − apartado)` ([gastoDevengado]).
  final int gastoDevengado;

  /// Lo pagado de más (cae en el sobregasto de la semana y se absorbe por la
  /// regla de 5.6 bis: remanente, luego abono planeado; nunca gastos
  /// protegidos).
  final int sobregasto;

  /// Lo apartado de más (sigue el [DestinoDelSobrante]).
  final int sobrante;

  /// Lo que se debe pasar a `cerrarSemana` como gasto de la partida: con el
  /// sobrante destinado al ciclo siguiente, la diferencia a favor **no** se
  /// libera al remanente (sigue apartada); con destino remanente, sí.
  final int gastoParaElCierre;

  const EfectoDelPago({
    required this.apartadoAlPagar,
    required this.pagado,
    required this.gastoDevengado,
    required this.sobregasto,
    required this.sobrante,
    required this.gastoParaElCierre,
  });
}

/// Calcula el efecto de pagar [montoPagado] desde un sobre cuyo saldo apartado
/// al empezar la semana era [saldoAlInicioDeSemana] y con la aportación de la
/// semana ya asignada ([asignadoSemanal]).
///
/// Si se pagó exactamente lo apartado, la diferencia es 0 y **no se resta dos
/// veces** del presupuesto de la semana.
EfectoDelPago efectoDelPagoDeSobre({
  required int asignadoSemanal,
  required int saldoAlInicioDeSemana,
  required int montoPagado,
  DestinoDelSobrante sobranteA = DestinoDelSobrante.siguienteCiclo,
}) {
  final apartado = saldoAlInicioDeSemana + asignadoSemanal;
  final devengado = gastoDevengado(asignadoSemanal, [(apartado, montoPagado)]);
  final diferencia = montoPagado - apartado;
  final sobregasto = diferencia > 0 ? diferencia : 0;
  final sobrante = diferencia < 0 ? -diferencia : 0;
  return EfectoDelPago(
    apartadoAlPagar: apartado,
    pagado: montoPagado,
    gastoDevengado: devengado,
    sobregasto: sobregasto,
    sobrante: sobrante,
    gastoParaElCierre: sobranteA == DestinoDelSobrante.siguienteCiclo
        ? asignadoSemanal + sobregasto
        : devengado,
  );
}

/// En la **vista de flujo** el pago aparece completo en la semana en que
/// ocurrió, aunque el presupuesto ya lo hubiera apartado.
EventoFlujo eventoDeFlujoDelPago(
  GastoPrevisible gasto,
  Fecha fecha,
  int montoPagado,
) => EventoFlujo(fecha, -montoPagado, gasto.nombre);

/// El ciclo siguiente que nace al pagar, y lo que sobra al remanente.
class SobreSiguiente {
  /// Nulo si el gasto no tiene ciclo (pago único) o está dado de baja.
  final SobrePrevision? sobre;

  /// Lo que sobró y no cabe en el apartado del ciclo siguiente: va al
  /// remanente.
  final int alRemanente;

  const SobreSiguiente(this.sobre, this.alRemanente);
}

/// Cierra el ciclo [pagado] y arma el siguiente: `objetivo = monto estimado`,
/// vencimiento = `primer vencimiento + ciclo × meses` (anclado), y su apartado
/// inicial es el sobrante (con destino [DestinoDelSobrante.siguienteCiclo]) o
/// cero. [apartadoAlPagar] es el saldo que había al pagar y [montoPagado] lo
/// que costó. Lo que no cabe en el nuevo objetivo va al remanente.
///
/// [nuevoId] lo pone quien guarda (el dominio no genera ids).
SobreSiguiente sobreSiguiente({
  required GastoPrevisible gasto,
  required SobrePrevision pagado,
  required int apartadoAlPagar,
  required int montoPagado,
  required String nuevoId,
}) {
  final sobrante = apartadoAlPagar > montoPagado
      ? apartadoAlPagar - montoPagado
      : 0;
  if (gasto.cicloMeses == null || !gasto.activo) {
    return SobreSiguiente(null, sobrante);
  }
  final objetivo = gasto.montoEstimado;
  var inicial = 0;
  if (gasto.sobranteA == DestinoDelSobrante.siguienteCiclo) {
    inicial = sobrante < objetivo ? sobrante : objetivo;
  }
  return SobreSiguiente(
    SobrePrevision(
      id: nuevoId,
      gastoId: gasto.id,
      ciclo: pagado.ciclo + 1,
      vencimiento: gasto.vencimientoDelCiclo(pagado.ciclo + 1),
      objetivo: objetivo,
      apartadoInicial: inicial,
      cuentaDestinoId: pagado.cuentaDestinoId,
    ),
    sobrante - inicial,
  );
}

// --------------------------------------------------------- imprevisto grande

/// Qué se propone ante un imprevisto (P8).
enum PropuestaDeImprevisto {
  /// No es grande: lo absorbe la partida de Imprevistos y la cascada.
  ninguna,

  /// Sin deuda con costo: tomarlo del fondo de emergencia con el diálogo de
  /// «Retiro de emergencia» (que pide motivo). Nunca mueve dinero sola.
  tomarDelFondo,

  /// Con deuda con costo no hay fondo de emergencia todavía: lo absorbe la
  /// cascada.
  absorberPorLaCascada,
}

/// Resultado de evaluar un imprevisto.
class EvaluacionDeImprevisto {
  final PropuestaDeImprevisto propuesta;

  /// Lo que habría que reponer al fondo tras el retiro de emergencia (la
  /// función existente [reposicionTrasRetiro]); cero si no se propone retiro.
  final int reposicion;

  const EvaluacionDeImprevisto(this.propuesta, this.reposicion);
}

/// Veces la partida de Imprevistos a partir de las cuales un imprevisto es
/// «grande» (valor por omisión del diseño, editable en Ajustes de Finanzas).
const int multiploDeImprevistoGrande = 4;

/// Un imprevisto es grande si su monto es **mayor** que [multiplo] veces la
/// partida de Imprevistos (con la partida en cero, cualquier gasto lo es).
bool esImprevistoGrande(
  int monto,
  int partidaDeImprevistos, {
  int multiplo = multiploDeImprevistoGrande,
}) => monto > multiplo * partidaDeImprevistos;

/// Evalúa un imprevisto de [monto] contra la partida de Imprevistos.
///
/// [hayDeudaConCosto]: con deuda con costo no hay fondo de emergencia todavía
/// (5.6 ter) y el imprevisto se absorbe por la cascada. [saldoDelFondo] es lo
/// que tiene el fondo de emergencia; la propuesta toma lo que alcance y la
/// reposición se calcula con [reposicionTrasRetiro].
EvaluacionDeImprevisto evaluarImprevisto({
  required int monto,
  required int partidaDeImprevistos,
  required bool hayDeudaConCosto,
  int saldoDelFondo = 0,
  int multiplo = multiploDeImprevistoGrande,
}) {
  if (!esImprevistoGrande(monto, partidaDeImprevistos, multiplo: multiplo)) {
    return const EvaluacionDeImprevisto(PropuestaDeImprevisto.ninguna, 0);
  }
  if (hayDeudaConCosto) {
    return const EvaluacionDeImprevisto(
      PropuestaDeImprevisto.absorberPorLaCascada,
      0,
    );
  }
  final retiro = monto < saldoDelFondo ? monto : saldoDelFondo;
  return EvaluacionDeImprevisto(
    PropuestaDeImprevisto.tomarDelFondo,
    reposicionTrasRetiro(
      saldoAntes: saldoDelFondo,
      saldoAhora: saldoDelFondo - retiro,
    ),
  );
}
