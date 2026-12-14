/// Modelos del intérprete de voz (spec fase-8 registro por voz, 4.1 y 6.1).
///
/// **Ninguna clase retiene el texto dictado ni lo imprime**: todos los
/// `toString` están redactados (sin montos, comercios, nombres ni frases). Las
/// posiciones son rangos de índices de palabras ([RangoTokens]), no subcadenas.
library;

import '../fecha.dart';

/// Confianza de un campo: un conjunto cerrado, no un número (4.1).
enum Confianza {
  /// Dicho de forma explícita y única.
  segura,

  /// Inferido: se muestra en ámbar y **no** interrumpe.
  probable,

  /// Varias lecturas: ámbar y pregunta.
  dudosa,

  /// No se dijo: rojo si es obligatorio y pregunta.
  faltante,
}

/// Posición de una expresión: palabras `[inicio, fin)` de la frase tokenizada.
class RangoTokens {
  const RangoTokens(this.inicio, this.fin);

  final int inicio;
  final int fin;

  int get largo => fin - inicio;

  bool contiene(int indice) => indice >= inicio && indice < fin;

  @override
  bool operator ==(Object other) =>
      other is RangoTokens && other.inicio == inicio && other.fin == fin;

  @override
  int get hashCode => Object.hash(inicio, fin);

  @override
  String toString() => 'RangoTokens($inicio, $fin)';
}

/// Un campo del borrador con su confianza, lecturas alternativas y la posición
/// de la expresión que lo originó (para aprender apodos, 4.7).
class CampoVoz<T> {
  const CampoVoz({
    this.valor,
    this.confianza = Confianza.segura,
    this.alternativas = const [],
    this.posicion,
  });

  /// Campo sin dato (obligatorio o no).
  const CampoVoz.faltante()
    : valor = null,
      confianza = Confianza.faltante,
      alternativas = const [],
      posicion = null;

  /// Campo que no aplica o que la persona decidió dejar vacío (por ejemplo
  /// «Por clasificar»): sin valor y **sin pendiente**.
  const CampoVoz.vacio()
    : valor = null,
      confianza = Confianza.segura,
      alternativas = const [],
      posicion = null;

  final T? valor;
  final Confianza confianza;
  final List<T> alternativas;
  final RangoTokens? posicion;

  /// `true` si hay que preguntar: faltante o dudoso.
  bool get pideRespuesta =>
      confianza == Confianza.faltante || confianza == Confianza.dudosa;

  /// `true` si se muestra en ámbar (probable o dudoso con valor).
  bool get esAmbar =>
      confianza == Confianza.probable ||
      (confianza == Confianza.dudosa && valor != null);

  CampoVoz<T> conConfianza(Confianza c) => CampoVoz<T>(
    valor: valor,
    confianza: c,
    alternativas: alternativas,
    posicion: posicion,
  );

  @override
  String toString() => 'CampoVoz<$T>(${confianza.name})';
}

/// Qué clase de movimiento sale de la frase (esta tanda: gasto e ingreso extra).
enum TipoBorrador { gasto, ingresoExtra }

/// El borrador de un movimiento: lo entendido de **una** tarjeta.
///
/// Los ids son los reales del contexto (cuenta, categoría, libro, persona). Los
/// tickets son varias líneas con el mismo [grupoId].
class BorradorMovimiento {
  const BorradorMovimiento({
    required this.id,
    required this.tipo,
    required this.monto,
    this.categoria = const CampoVoz<String>.vacio(),
    this.cuenta = const CampoVoz<String>.faltante(),
    this.libro = const CampoVoz<String>.faltante(),
    required this.fecha,
    this.realizadoPor = const CampoVoz<String>.faltante(),
    this.comercio = const CampoVoz<String>.vacio(),
    this.paraQuien = const CampoVoz<String>.vacio(),
    this.motivo = const CampoVoz<String>.vacio(),
    this.grupoId,
  });

  /// Se genera al armar la tarjeta, no al guardar (6.2, punto 4).
  final String id;
  final TipoBorrador tipo;

  /// Centavos.
  final CampoVoz<int> monto;

  /// Categoría de gasto. Sin valor y segura = «Por clasificar» (o no aplica).
  final CampoVoz<String> categoria;

  /// Cuenta de origen (gasto) o de destino (ingreso extra).
  final CampoVoz<String> cuenta;
  final CampoVoz<String> libro;
  final CampoVoz<Fecha> fecha;

  /// Quién pagó: por omisión, quien dicta.
  final CampoVoz<String> realizadoPor;

  /// Comercio (texto que la persona confirmó o que ya estaba en el libro).
  final CampoVoz<String> comercio;

  /// Persona del hogar a quien va el gasto («para Mateo»).
  final CampoVoz<String> paraQuien;

  /// Motivo del movimiento (obligatorio en el libro representado).
  final CampoVoz<String> motivo;

  /// Las líneas de un ticket comparten este id.
  final String? grupoId;

  /// `true` si el movimiento tiene monto, cuenta y libro sin dudas: se puede
  /// convertir en un movimiento del libro.
  bool get completo =>
      monto.valor != null &&
      !monto.pideRespuesta &&
      cuenta.valor != null &&
      !cuenta.pideRespuesta &&
      libro.valor != null &&
      realizadoPor.valor != null &&
      !realizadoPor.pideRespuesta;

  BorradorMovimiento copiar({
    CampoVoz<int>? monto,
    CampoVoz<String>? categoria,
    CampoVoz<String>? cuenta,
    CampoVoz<String>? libro,
    CampoVoz<Fecha>? fecha,
    CampoVoz<String>? realizadoPor,
    CampoVoz<String>? comercio,
    CampoVoz<String>? paraQuien,
    CampoVoz<String>? motivo,
    String? grupoId,
  }) => BorradorMovimiento(
    id: id,
    tipo: tipo,
    monto: monto ?? this.monto,
    categoria: categoria ?? this.categoria,
    cuenta: cuenta ?? this.cuenta,
    libro: libro ?? this.libro,
    fecha: fecha ?? this.fecha,
    realizadoPor: realizadoPor ?? this.realizadoPor,
    comercio: comercio ?? this.comercio,
    paraQuien: paraQuien ?? this.paraQuien,
    motivo: motivo ?? this.motivo,
    grupoId: grupoId ?? this.grupoId,
  );

  @override
  String toString() => 'BorradorMovimiento(${tipo.name})';
}

/// Las preguntas, en el orden fijo de 4.6.
enum TipoPreguntaVoz {
  monto,
  cuenta,
  libro,
  quienPago,
  categoria,
  fecha,
  motivo,
}

/// Una respuesta posible a una pregunta (un botón). La [etiqueta] sale solo en
/// pantalla; su `toString` es constante.
class OpcionDeRespuesta {
  const OpcionDeRespuesta({
    required this.id,
    required this.etiqueta,
    this.centavos,
  });

  /// Id de la cuenta, categoría, libro o persona; o una clave fija
  /// ([OpcionDeRespuesta.otra], [OpcionDeRespuesta.porClasificar],
  /// [OpcionDeRespuesta.otroDia]).
  final String id;
  final String etiqueta;
  final int? centavos;

  static const String otra = '_otra';
  static const String porClasificar = '_por_clasificar';
  static const String otroDia = '_otro_dia';

  @override
  String toString() => 'OpcionDeRespuesta';
}

/// Una pregunta pendiente sobre uno o varios borradores.
class PreguntaPendiente {
  const PreguntaPendiente({
    required this.tipo,
    required this.borradorIds,
    this.opciones = const [],
  });

  final TipoPreguntaVoz tipo;

  /// Si son varios, es una sola pregunta para todos («¿Con qué cuenta fueron
  /// los dos?»).
  final List<String> borradorIds;
  final List<OpcionDeRespuesta> opciones;

  @override
  String toString() => 'PreguntaPendiente(${tipo.name})';
}

/// Avisos y rechazos de la interpretación (sin texto: son claves).
enum AvisoDeInterpretacion {
  /// No hubo un movimiento en la frase.
  noEntendi,

  /// Más de 8 montos: se tomaron los primeros ocho.
  muchosMovimientos,

  /// Depósito, retiro, transferencia o pago de tarjeta (4.3).
  esoNoPorVoz,

  /// Monto cero o negativo (N16).
  montoNoValido,

  /// Monto desde \$1,000,000 (N17).
  montoSobreTope,

  /// Cifra enorme o magnitud ilegible («mil millones»): «monto fuera de rango».
  montoFueraDeRango,
}

/// Lo que el intérprete devuelve de una frase. Su `toString` no lleva datos.
class ResultadoInterpretacion {
  const ResultadoInterpretacion({
    this.borradores = const [],
    this.preguntas = const [],
    this.avisos = const [],
    this.anularUltimo = false,
    this.montoNoSoportado,
  });

  /// Un borrador por movimiento (las líneas de un ticket van seguidas y con el
  /// mismo `grupoId`).
  final List<BorradorMovimiento> borradores;

  /// Las preguntas pendientes, en el orden fijo.
  final List<PreguntaPendiente> preguntas;
  final List<AvisoDeInterpretacion> avisos;

  /// «Borra el último gasto»: propone anular (3.3), no anula.
  final bool anularUltimo;

  /// En un depósito, retiro o transferencia: el monto, para no perderlo y
  /// abrir la pantalla manual con él puesto (4.3).
  final int? montoNoSoportado;

  bool get entendio =>
      borradores.isNotEmpty ||
      anularUltimo ||
      avisos.contains(AvisoDeInterpretacion.esoNoPorVoz);

  @override
  String toString() =>
      'ResultadoInterpretacion(${borradores.length} borradores, '
      '${preguntas.length} preguntas, ${avisos.length} avisos)';
}
