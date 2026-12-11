/// Depósitos, retiros, transferencias y pagos de tarjeta por voz (decisión del
/// dueño, 11/dic/2026; `docs/specs/fase-8-voz-total.md`, sección 7).
///
/// Reglas que no se rompen:
///
/// - **Siempre con confirmación de un toque.** La voz solo arma una tarjeta
///   (`BorradorTraspaso`); nunca confirma ni guarda (D8). «Guardar» dicho lleva
///   el foco al botón.
/// - **Nada se adivina.** «Depósito» (sin sujeto claro) pregunta si lo
///   depositó la persona o se lo depositaron. Dos cuentas con el mismo nombre,
///   una cuenta que no existe o origen igual a destino: se pregunta con
///   botones; **no** se crean cuentas.
/// - **D35 sin excepciones.** La revisión de [revisarTraspasos] corre
///   [excesoDeCompras] (la misma regla del repositorio y del servidor): un
///   retiro o una transferencia que sale de una tarjeta de crédito no cabe si
///   excede lo disponible. Además, hoy el libro **no admite** una disposición de
///   efectivo con tarjeta de crédito (`fin_a_validar`: una transferencia va de
///   un activo a un activo), así que la voz ni siquiera arma esa tarjeta: la
///   rechaza con [AvisoDeTurno.retiroDeTarjeta].
/// - **Transferencia entre personas: solo propone.** La tarjeta dice «Proponer»;
///   quien la recibe la confirma. Rutas permitidas: pareja → dueño,
///   dueño → casa y pareja → casa. **«Para papá» no existe** (D32).
/// - El dinero **nunca** va a la IA en la nube ni a la voz de salida (D3, D6):
///   las frases fijas no llevan cifras. Todo `toString` está redactado.
/// - Dinero en centavos. La fecha del movimiento es siempre la de hoy.
library;

import '../datos_finanzas.dart';
import '../dinero.dart';
import '../fecha.dart';
import '../libro.dart';
import '../libros.dart' show TipoLibro;
import '../limite_tarjeta.dart';
import 'contexto_de_voz.dart';
import 'conversacion.dart' show AvisoDeTurno;
import 'fechas_habladas.dart';
import 'lexico.dart';
import 'modelos_voz.dart';
import 'numeros_hablados.dart';
import 'preguntas.dart' show maximoDeBotones;
import 'resolutor.dart';
import 'revision_de_lote.dart';
import 'tokens_voz.dart';

/// Qué clase de traspaso es.
enum TipoTraspaso {
  /// Efectivo → cuenta de banco.
  deposito,

  /// Cuenta de banco → efectivo.
  retiro,

  /// Entre dos cuentas propias líquidas (efectivo o banco).
  entreCuentas,

  /// Abono a una tarjeta de crédito (`pagoDeuda`).
  pagoTarjeta,

  /// Propuesta a otra persona (pareja, dueño o la casa). No mueve nada hasta
  /// que quien la recibe la confirma.
  entrePersonas,
}

/// Las tres rutas que existen entre personas (`RutaTransferencia` en la app).
enum RutaVoz {
  parejaADueno('pareja_a_dueno'),
  duenoACasa('dueno_a_casa'),
  parejaACasa('pareja_a_casa');

  const RutaVoz(this.codigo);

  /// El código que entiende el servidor (`fin_proponer_transferencia`).
  final String codigo;

  bool get esACasa => this != parejaADueno;
}

/// Lo que se le puede preguntar a la persona sobre un traspaso.
enum PreguntaDeTraspaso { sujetoDelDeposito, monto, origen, destino, subcuenta }

/// Las respuestas del botón de [PreguntaDeTraspaso.sujetoDelDeposito].
const String respuestaLoDepositeYo = 'yo';
const String respuestaMeLoDepositaron = 'otro';

/// La tarjeta de un traspaso: lo entendido de **una** frase.
class BorradorTraspaso {
  const BorradorTraspaso({
    required this.id,
    required this.tipo,
    required this.monto,
    this.origen = const CampoVoz<String>.vacio(),
    this.destino = const CampoVoz<String>.vacio(),
    required this.fecha,
    this.ruta,
    this.destinoPersonaId,
    this.subcuentaId,
    this.sujetoPendiente = false,
    this.direccionAmbar = false,
  });

  final String id;
  final TipoTraspaso tipo;

  /// Centavos.
  final CampoVoz<int> monto;

  /// Cuenta de la que sale. En [TipoTraspaso.entrePersonas] es una cuenta de
  /// dinero **propia** (`p_cuenta_origen`): la pregunta cuando hay varias.
  final CampoVoz<String> origen;

  /// Cuenta a la que entra (vacío en [TipoTraspaso.entrePersonas]).
  final CampoVoz<String> destino;
  final Fecha fecha;

  /// Solo en [TipoTraspaso.entrePersonas].
  final RutaVoz? ruta;

  /// Persona que recibe (solo en [RutaVoz.parejaADueno]; nulo si va a la casa).
  /// Se fija al armar la tarjeta: la propuesta puede salir horas después, sin
  /// señal, y no debe depender de nada más que de lo ya decidido.
  final String? destinoPersonaId;

  /// Subcuenta de la casa que recibe (solo en las rutas a la casa); la elige
  /// la persona con un botón (la app conoce las subcuentas).
  final String? subcuentaId;

  /// «Depósito» sin sujeto claro: falta preguntar si lo depositó la persona o
  /// se lo depositaron. Mientras tanto no se puede confirmar.
  final bool sujetoPendiente;

  /// El verbo fue ambiguo en la dirección («saqué», «pasé»): la tarjeta
  /// resalta en ámbar de dónde sale y adónde entra.
  final bool direccionAmbar;

  /// El tipo de movimiento del libro que saldría (nulo si es una propuesta).
  TipoMovimiento? get tipoDeMovimiento => switch (tipo) {
    TipoTraspaso.pagoTarjeta => TipoMovimiento.pagoDeuda,
    TipoTraspaso.entrePersonas => null,
    _ => TipoMovimiento.transferencia,
  };

  bool get esPropuesta => tipo == TipoTraspaso.entrePersonas;

  /// Las preguntas pendientes, en el orden fijo.
  List<PreguntaDeTraspaso> get pendientes => [
    if (sujetoPendiente) PreguntaDeTraspaso.sujetoDelDeposito,
    if (monto.valor == null || monto.pideRespuesta) PreguntaDeTraspaso.monto,
    if (origen.valor == null || origen.pideRespuesta) PreguntaDeTraspaso.origen,
    if (!esPropuesta && (destino.valor == null || destino.pideRespuesta))
      PreguntaDeTraspaso.destino,
    if (esPropuesta && ruta?.esACasa == true && subcuentaId == null)
      PreguntaDeTraspaso.subcuenta,
  ];

  /// Nada pendiente: se puede revisar y confirmar con un toque.
  bool get completo => pendientes.isEmpty;

  BorradorTraspaso copiar({
    CampoVoz<int>? monto,
    CampoVoz<String>? origen,
    CampoVoz<String>? destino,
    String? subcuentaId,
    bool? sujetoPendiente,
    bool? direccionAmbar,
  }) => BorradorTraspaso(
    id: id,
    tipo: tipo,
    monto: monto ?? this.monto,
    origen: origen ?? this.origen,
    destino: destino ?? this.destino,
    fecha: fecha,
    ruta: ruta,
    destinoPersonaId: destinoPersonaId,
    subcuentaId: subcuentaId ?? this.subcuentaId,
    sujetoPendiente: sujetoPendiente ?? this.sujetoPendiente,
    direccionAmbar: direccionAmbar ?? this.direccionAmbar,
  );

  @override
  String toString() => 'BorradorTraspaso(${tipo.name})';
}

/// Lo que salió de una frase de traspaso.
class ResultadoTraspaso {
  const ResultadoTraspaso({
    this.borrador,
    this.avisos = const [],
    this.montoNoSoportado,
  });

  /// La tarjeta nueva (nula si se rechazó).
  final BorradorTraspaso? borrador;
  final List<AvisoDeTurno> avisos;

  /// Si se rechazó, el monto dicho (para abrir la pantalla manual con él).
  final int? montoNoSoportado;

  @override
  String toString() => 'ResultadoTraspaso';
}

// ---------------------------------------------------------------- léxico

const Set<String> _depositoYo = {'deposite', 'depositamos', 'meti', 'metimos'};
const Set<String> _depositoAmbiguo = {'deposito', 'depositaron', 'depositos'};
const Set<String> _retiro = {'retire', 'retiramos', 'retiro', 'retiros'};
const Set<String> _sacar = {'saque', 'sacamos'};
const Set<String> _transferir = {'transferi', 'transferimos', 'transferencia'};
const Set<String> _pasar = {'pase', 'pasamos'};
const Set<String> _mandar = {'mande', 'mandamos', 'aporte', 'aportamos'};
const Set<String> _pagar = {'pague', 'pagamos'};

/// Palabras que muestran que la frase habla de cuentas aunque no diga cuál.
const Set<String> _palabrasDeCuenta = {
  'cuenta', 'cuentas', 'ahorro', 'ahorros', 'banco', 'efectivo', 'tarjeta', //
  'cajero', 'billetera', 'nomina', 'debito', 'credito', //
};
const Set<String> _origenMarcas = {'de', 'del', 'desde', 'con'};
const Set<String> _destinoMarcas = {'a', 'al', 'en', 'hacia', 'para'};
const Set<String> _marcas = {
  'de', 'del', 'desde', 'con', 'a', 'al', 'en', 'hacia', 'para', //
};

class _Mencion {
  const _Mencion(this.ids, this.confianza, this.inicio, this.fin, this.marca);
  final List<String> ids;
  final Confianza confianza;
  final int inicio;
  final int fin;

  /// La preposición que la abre (`de`, `a`, `con`…), si la hay.
  final String? marca;

  bool get esOrigen => marca != null && _origenMarcas.contains(marca);
  bool get esDestino => marca != null && _destinoMarcas.contains(marca);
}

String? _marcaDe(List<String> t, int inicio, int fin) {
  // La última preposición dentro de la expresión.
  for (var k = fin - 2; k >= inicio; k--) {
    if (_marcas.contains(t[k])) return t[k];
  }
  var j = inicio - 1;
  while (j >= 0 && articulos.contains(t[j])) {
    j--;
  }
  return j >= 0 && _marcas.contains(t[j]) ? t[j] : null;
}

List<_Mencion> _menciones(
  List<String> t,
  ContextoDeVoz ctx,
  Set<int> reservados,
) {
  final salida = <_Mencion>[];
  var i = 0;
  while (i < t.length) {
    if (reservados.contains(i)) {
      i++;
      continue;
    }
    final c = buscarCuentaDicha(t, i, ctx.cuentasPagables, ctx);
    if (c != null &&
        c.fin > i &&
        !Iterable<int>.generate(
          c.fin - i,
          (k) => i + k,
        ).any(reservados.contains)) {
      salida.add(_Mencion(c.ids, c.confianza, i, c.fin, _marcaDe(t, i, c.fin)));
      i = c.fin;
      continue;
    }
    i++;
  }
  return salida;
}

// ------------------------------------------------------------ cuentas

List<Cuenta> _de(ContextoDeVoz ctx, Set<TipoCuenta> tipos) => [
  for (final c in ctx.cuentasPagables)
    if (tipos.contains(c.tipo)) c,
];

TipoCuenta? _tipoDe(ContextoDeVoz ctx, String id) => ctx.cuenta(id)?.tipo;

/// Las cuentas del conjunto [tipos] que la mención [m] nombra.
List<String> _idsDeTipo(ContextoDeVoz ctx, _Mencion m, Set<TipoCuenta> tipos) =>
    [
      for (final id in m.ids)
        if (tipos.contains(_tipoDe(ctx, id))) id,
    ];

/// Un campo de cuenta a partir de las lecturas [ids] de una mención: una
/// segura, varias dudosas (pregunta con botones), ninguna faltante.
CampoVoz<String> _campoDe(List<String> ids, Confianza confianza) {
  if (ids.isEmpty) return const CampoVoz<String>.faltante();
  if (ids.length == 1) {
    return CampoVoz<String>(valor: ids.first, confianza: confianza);
  }
  return CampoVoz<String>(confianza: Confianza.dudosa, alternativas: ids);
}

/// El lado de efectivo cuando no se dijo cuenta: la única de efectivo, en
/// ámbar; si hay varias, pregunta; si no hay, queda en rojo.
CampoVoz<String> _efectivoPorOmision(ContextoDeVoz ctx) {
  final e = [
    for (final c in _de(ctx, {TipoCuenta.efectivo})) c.id,
  ];
  if (e.length == 1) {
    return CampoVoz<String>(valor: e.first, confianza: Confianza.probable);
  }
  if (e.isEmpty) return const CampoVoz<String>.faltante();
  return CampoVoz<String>(confianza: Confianza.dudosa, alternativas: e);
}

/// Cuentas de dinero (efectivo o banco) del libro **personal** de quien dicta:
/// el servidor solo admite una propuesta desde ahí (`fin_proponer_transferencia`).
List<String> _cuentasPropiasDeDinero(ContextoDeVoz ctx) {
  final propios = {
    for (final l in ctx.libros)
      if (l.tipo == TipoLibro.personal && l.titularId == ctx.personaId) l.id,
  };
  return [
    for (final c in _de(ctx, {TipoCuenta.efectivo, TipoCuenta.banco}))
      if (c.libroId != null && propios.contains(c.libroId)) c.id,
  ];
}

/// El origen de una propuesta: la única cuenta propia de dinero, en ámbar; con
/// varias, pregunta; sin ninguna, queda en rojo.
CampoVoz<String> _origenPropioPorOmision(ContextoDeVoz ctx) {
  final ids = _cuentasPropiasDeDinero(ctx);
  if (ids.length == 1) {
    return CampoVoz<String>(valor: ids.first, confianza: Confianza.probable);
  }
  if (ids.isEmpty) return const CampoVoz<String>.faltante();
  return CampoVoz<String>(confianza: Confianza.dudosa, alternativas: ids);
}

/// El lado del banco cuando no se dijo cuenta: la única, en ámbar; con varias,
/// la última usada (si es de banco) como propuesta en ámbar que sí **pregunta**.
CampoVoz<String> _bancoPorOmision(ContextoDeVoz ctx) {
  final b = [
    for (final c in _de(ctx, {TipoCuenta.banco})) c.id,
  ];
  if (b.length == 1) {
    return CampoVoz<String>(valor: b.first, confianza: Confianza.probable);
  }
  if (b.isEmpty) return const CampoVoz<String>.faltante();
  final ultima = ctx.ultimaCuentaId;
  return CampoVoz<String>(
    valor: ultima != null && b.contains(ultima) ? ultima : null,
    confianza: Confianza.dudosa,
    alternativas: b,
  );
}

/// El lado de la tarjeta de un pago cuando solo se dijo «la tarjeta».
CampoVoz<String> _tarjetaPorOmision(ContextoDeVoz ctx) {
  final t = [
    for (final c in _de(ctx, {TipoCuenta.tarjeta})) c.id,
  ];
  if (t.length == 1) {
    return CampoVoz<String>(valor: t.first, confianza: Confianza.probable);
  }
  if (t.isEmpty) return const CampoVoz<String>.faltante();
  return CampoVoz<String>(confianza: Confianza.dudosa, alternativas: t);
}

// --------------------------------------------------------- el intérprete

ResultadoTraspaso _rechazo(AvisoDeTurno aviso, [int? monto]) =>
    ResultadoTraspaso(avisos: [aviso], montoNoSoportado: monto);

/// Interpreta [tokens] como un depósito, retiro, transferencia o pago de
/// tarjeta. Devuelve `null` si la frase **no** es de esta clase (entonces
/// sigue el flujo de gastos e ingresos).
///
/// «Me depositaron», «me cayeron»: son un ingreso extra (flujo existente), no
/// un depósito propio: devuelve `null`.
ResultadoTraspaso? interpretarTraspaso(
  ContextoDeVoz ctx,
  List<TokenVoz> tokens,
) {
  final t = normalizadosDe(tokens);
  if (t.isEmpty) return null;
  bool tiene(String w) => t.contains(w);
  bool algunaDe(Set<String> s) => t.any(s.contains);

  // «Me depositaron»: ingreso extra.
  if ((tiene('depositaron') || tiene('deposito')) &&
      (tiene('me') || tiene('nos'))) {
    return null;
  }

  TipoTraspaso? tipo;
  var sujetoPendiente = false;
  var direccionAmbar = false;
  // «pasé», «mandé» y «metí» se usan todos los días para otra cosa («pasé por
  // el súper», «mandé arreglar la lavadora»): sin una cuenta o una persona
  // dicha no son un traspaso y la frase sigue como gasto.
  var verboCotidiano = false;
  if (algunaDe(_depositoYo)) {
    tipo = TipoTraspaso.deposito;
    verboCotidiano = !algunaDe({'deposite', 'depositamos'});
  } else if (algunaDe(_depositoAmbiguo)) {
    tipo = TipoTraspaso.deposito;
    sujetoPendiente = true;
  } else if (algunaDe(_retiro)) {
    tipo = TipoTraspaso.retiro;
  } else if (algunaDe(_transferir) || algunaDe(_pasar)) {
    tipo = TipoTraspaso.entreCuentas;
    direccionAmbar = algunaDe(_pasar);
    verboCotidiano = !algunaDe(_transferir);
  } else if (algunaDe(_sacar)) {
    // «saqué» también es gasto: solo es retiro con cajero o con un banco.
    tipo = TipoTraspaso.retiro;
    direccionAmbar = true;
  } else if (algunaDe(_mandar)) {
    tipo = TipoTraspaso.entrePersonas;
    verboCotidiano = !algunaDe({'aporte', 'aportamos'});
  } else if (algunaDe(_pagar)) {
    tipo = TipoTraspaso.pagoTarjeta;
  }
  if (tipo == null) return null;

  // «Papá» no existe para la voz (D32): ni como destino, ni su cuenta.
  if (tiene('papa')) {
    return _rechazo(
      AvisoDeTurno.sinRutaEntrePersonas,
      encontrarMontos(t).where((m) => !m.rechazado).firstOrNull?.centavos,
    );
  }

  // Montos y fecha.
  final montos = encontrarMontos(t);
  final reservados = <int>{
    for (final m in montos)
      for (var i = m.rango.inicio; i < m.rango.fin; i++) i,
  };
  final fecha = buscarFecha(t, ctx.hoy, reservados: reservados);
  if (fecha != null) {
    final dia = fecha.campo.valor;
    if (dia != null && dia != ctx.hoy) {
      return _rechazo(
        AvisoDeTurno.traspasoSoloHoy,
        montos.where((m) => !m.rechazado).firstOrNull?.centavos,
      );
    }
    for (var i = fecha.rango.inicio; i < fecha.rango.fin; i++) {
      reservados.add(i);
    }
  }
  final validos = [
    for (final m in montos)
      if (!m.rechazado) m,
  ];
  final primerRechazo = montos.where((m) => m.rechazado).firstOrNull;
  final menciones = _menciones(t, ctx, reservados);
  if (verboCotidiano &&
      menciones.isEmpty &&
      !tiene('casa') &&
      !algunaDe(_palabrasDeCuenta) &&
      _destinoPersona(t, ctx, reservados) == null) {
    return null;
  }

  // Cuál de los verbos dudosos de verdad es de esta clase.
  if (tipo == TipoTraspaso.pagoTarjeta) {
    final comoDestino = menciones.any(
      (m) =>
          !_origenDePago(m) &&
          _idsDeTipo(ctx, m, {TipoCuenta.tarjeta}).isNotEmpty,
    );
    if (!comoDestino && !_palabraTarjetaDeDestino(t)) return null;
  }
  if (tipo == TipoTraspaso.retiro && algunaDe(_sacar)) {
    final hayBancoOCajero =
        tiene('cajero') ||
        menciones.any(
          (m) => _idsDeTipo(ctx, m, {
            TipoCuenta.banco,
            TipoCuenta.tarjeta,
          }).isNotEmpty,
        );
    if (!hayBancoOCajero) return null;
  }

  // Ahorro: bolsas y retiros de ahorro exigen señal; no son de la voz.
  final nombraAhorro =
      tiene('ahorro') ||
      tiene('ahorros') ||
      menciones.any((m) => _idsDeTipo(ctx, m, {TipoCuenta.ahorro}).isNotEmpty);
  final primerMonto = validos.firstOrNull?.centavos;
  if (nombraAhorro && tipo != TipoTraspaso.pagoTarjeta) {
    return _rechazo(AvisoDeTurno.ahorroNoPorVoz, primerMonto);
  }

  // Entre personas: ruta y destino (casa, pareja, dueño).
  RutaVoz? ruta;
  if (tipo == TipoTraspaso.entreCuentas && menciones.isEmpty) {
    // «pasé mil a mi pareja» sin cuentas: ¿es una transferencia entre personas?
    if (_destinoPersona(t, ctx, reservados) != null || tiene('casa')) {
      tipo = TipoTraspaso.entrePersonas;
    }
  }
  if (tipo == TipoTraspaso.entreCuentas && menciones.length == 1) {
    final esCasa =
        tiene('casa') && !menciones.any((m) => _tocaToken(t, m, 'casa'));
    if (esCasa) tipo = TipoTraspaso.entrePersonas;
  }
  if (tipo == TipoTraspaso.entrePersonas) {
    final dest = _destinoPersona(t, ctx, reservados);
    // «aporté mil» sin destino es a la casa; «aporté mil a mi mamá» nombra a
    // alguien que la voz no reconoce y no se manda a la casa por omisión.
    final aCasa =
        dest == _DestinoPersona.casa ||
        (dest == null &&
            algunaDe({'aporte', 'aportamos'}) &&
            !_nombraOtroDestino(t, reservados));
    ruta = switch (ctx.parteEnTransferencias) {
      ParteEnTransferencias.dueno when aCasa => RutaVoz.duenoACasa,
      ParteEnTransferencias.pareja when aCasa => RutaVoz.parejaACasa,
      ParteEnTransferencias.pareja when dest == _DestinoPersona.dueno =>
        RutaVoz.parejaADueno,
      _ => null,
    };
    if (ruta == null) {
      // Sin ruta permitida (por ejemplo dueño → pareja): se ofrece lo manual.
      return _rechazo(AvisoDeTurno.sinRutaEntrePersonas, primerMonto);
    }
  }

  // Un solo monto por frase.
  if (primerRechazo != null && validos.isEmpty) {
    return ResultadoTraspaso(
      avisos: [
        switch (primerRechazo.rechazo!) {
          MotivoDeRechazo.montoSobreTope => AvisoDeTurno.montoSobreTope,
          MotivoDeRechazo.montoFueraDeRango => AvisoDeTurno.montoFueraDeRango,
          MotivoDeRechazo.montoNoValido => AvisoDeTurno.montoNoValido,
        },
      ],
    );
  }
  if (validos.length > 1) {
    return _rechazo(AvisoDeTurno.unTraspasoPorFrase);
  }
  final CampoVoz<int> monto;
  if (validos.isEmpty) {
    monto = const CampoVoz<int>.faltante();
  } else {
    final m = validos.first;
    monto = m.centavos != null
        ? CampoVoz<int>(valor: m.centavos, confianza: m.confianza)
        : CampoVoz<int>(
            confianza: Confianza.dudosa,
            alternativas: m.alternativas,
          );
  }

  final clase = tipo;
  final id = ctx.nuevoId();
  BorradorTraspaso borrador(
    CampoVoz<String> origen,
    CampoVoz<String> destino,
  ) => BorradorTraspaso(
    id: id,
    tipo: clase,
    monto: monto,
    origen: origen,
    destino: destino,
    fecha: ctx.hoy,
    sujetoPendiente: sujetoPendiente,
    direccionAmbar: direccionAmbar,
  );

  if (clase == TipoTraspaso.entrePersonas) {
    return ResultadoTraspaso(
      borrador: BorradorTraspaso(
        id: id,
        tipo: clase,
        monto: monto,
        origen: _origenPropioPorOmision(ctx),
        fecha: ctx.hoy,
        ruta: ruta,
        destinoPersonaId: ruta == RutaVoz.parejaADueno ? ctx.duenoId : null,
      ),
    );
  }

  const liquidas = {TipoCuenta.efectivo, TipoCuenta.banco};

  switch (clase) {
    case TipoTraspaso.deposito:
      // Origen: el efectivo. Destino: la cuenta de banco dicha.
      final aBanco = [
        for (final m in menciones)
          if (!m.esOrigen && _idsDeTipo(ctx, m, {TipoCuenta.banco}).isNotEmpty)
            m,
      ];
      if (menciones.any((m) => !m.esOrigen && _soloTarjeta(ctx, m))) {
        return _rechazo(AvisoDeTurno.destinoTarjeta, primerMonto);
      }
      CampoVoz<String> destino;
      if (aBanco.isNotEmpty) {
        final ids = _idsDeTipo(ctx, aBanco.first, {TipoCuenta.banco});
        destino = ids.isEmpty
            ? const CampoVoz<String>.faltante()
            : _campoDe(ids, aBanco.first.confianza);
      } else {
        destino = _bancoPorOmision(ctx);
      }
      final deEfectivo = menciones
          .where((m) => _idsDeTipo(ctx, m, {TipoCuenta.efectivo}).isNotEmpty)
          .firstOrNull;
      final origen = deEfectivo == null
          ? _efectivoPorOmision(ctx)
          : _campoDe(
              _idsDeTipo(ctx, deEfectivo, {TipoCuenta.efectivo}),
              deEfectivo.confianza,
            );
      return ResultadoTraspaso(borrador: borrador(origen, destino));

    case TipoTraspaso.retiro:
      if (menciones.any(
        (m) =>
            m.esOrigen &&
            _idsDeTipo(ctx, m, {TipoCuenta.tarjeta}).isNotEmpty &&
            _idsDeTipo(ctx, m, liquidas).isEmpty,
      )) {
        // Disposición de efectivo con tarjeta de crédito: hoy el libro no la
        // admite (pendiente de backend); la voz no la ofrece.
        return _rechazo(AvisoDeTurno.retiroDeTarjeta, primerMonto);
      }
      final deBanco = menciones
          .where(
            (m) =>
                _idsDeTipo(ctx, m, {TipoCuenta.banco}).isNotEmpty &&
                !m.esDestino,
          )
          .firstOrNull;
      final origen = deBanco == null
          ? _bancoPorOmision(ctx)
          : _campoDe(
              _idsDeTipo(ctx, deBanco, {TipoCuenta.banco}),
              deBanco.confianza,
            );
      final aEfectivo = menciones
          .where((m) => _idsDeTipo(ctx, m, {TipoCuenta.efectivo}).isNotEmpty)
          .firstOrNull;
      final destino = aEfectivo == null
          ? _efectivoPorOmision(ctx)
          : _campoDe(
              _idsDeTipo(ctx, aEfectivo, {TipoCuenta.efectivo}),
              aEfectivo.confianza,
            );
      if (origen.valor != null &&
          _tipoDe(ctx, origen.valor!) == TipoCuenta.tarjeta) {
        return _rechazo(AvisoDeTurno.retiroDeTarjeta, primerMonto);
      }
      return ResultadoTraspaso(borrador: borrador(origen, destino));

    case TipoTraspaso.entreCuentas:
      // Una tarjeta de crédito como origen de una transferencia: D35 y el
      // libro (activo → activo). No se ofrece por voz.
      final deTarjeta = menciones.any(
        (m) =>
            !m.esDestino &&
            _idsDeTipo(ctx, m, {TipoCuenta.tarjeta}).isNotEmpty &&
            _idsDeTipo(ctx, m, liquidas).isEmpty,
      );
      if (deTarjeta) return _rechazo(AvisoDeTurno.retiroDeTarjeta, primerMonto);
      if (menciones.any(
        (m) =>
            _idsDeTipo(ctx, m, {TipoCuenta.tarjeta}).isNotEmpty &&
            _idsDeTipo(ctx, m, liquidas).isEmpty,
      )) {
        return _rechazo(AvisoDeTurno.destinoTarjeta, primerMonto);
      }
      _Mencion? origenM;
      _Mencion? destinoM;
      final libres = <_Mencion>[];
      for (final m in menciones) {
        if (_idsDeTipo(ctx, m, liquidas).isEmpty) continue;
        if (m.esOrigen && origenM == null) {
          origenM = m;
        } else if (m.esDestino && destinoM == null) {
          destinoM = m;
        } else {
          libres.add(m);
        }
      }
      origenM ??= libres.isEmpty ? null : libres.removeAt(0);
      destinoM ??= libres.isEmpty ? null : libres.removeAt(0);
      var origen = origenM == null
          ? const CampoVoz<String>.faltante()
          : _campoDe(_idsDeTipo(ctx, origenM, liquidas), origenM.confianza);
      var destino = destinoM == null
          ? const CampoVoz<String>.faltante()
          : _campoDe(_idsDeTipo(ctx, destinoM, liquidas), destinoM.confianza);
      // Misma cuenta dos veces: se pregunta el destino, nunca se adivina.
      if (origen.valor != null && origen.valor == destino.valor) {
        destino = CampoVoz<String>(
          confianza: Confianza.dudosa,
          alternativas: [
            for (final c in _de(ctx, liquidas))
              if (c.id != origen.valor) c.id,
          ],
        );
      }
      if (origen.valor != null &&
          _tipoDe(ctx, origen.valor!) == TipoCuenta.tarjeta) {
        origen = const CampoVoz<String>.faltante();
      }
      return ResultadoTraspaso(borrador: borrador(origen, destino));

    case TipoTraspaso.pagoTarjeta:
      final tarjetaM = menciones
          .where(
            (m) =>
                !_origenDePago(m) &&
                _idsDeTipo(ctx, m, {TipoCuenta.tarjeta}).isNotEmpty,
          )
          .firstOrNull;
      final otras = [
        for (final m in menciones)
          if (!identical(m, tarjetaM)) m,
      ];
      // El origen debe ser líquido: una tarjeta no paga una tarjeta.
      if (otras.any(
        (m) =>
            _idsDeTipo(ctx, m, {TipoCuenta.tarjeta}).isNotEmpty &&
            _idsDeTipo(ctx, m, liquidas).isEmpty,
      )) {
        return _rechazo(AvisoDeTurno.pagoConTarjeta, primerMonto);
      }
      final destino = tarjetaM == null
          ? _tarjetaPorOmision(ctx)
          : _campoDe(
              _idsDeTipo(ctx, tarjetaM, {TipoCuenta.tarjeta}),
              tarjetaM.confianza,
            );
      final origenM = otras
          .where((m) => _idsDeTipo(ctx, m, liquidas).isNotEmpty)
          .firstOrNull;
      final origen = origenM == null
          ? const CampoVoz<String>.faltante()
          : _campoDe(_idsDeTipo(ctx, origenM, liquidas), origenM.confianza);
      return ResultadoTraspaso(borrador: borrador(origen, destino));

    case TipoTraspaso.entrePersonas:
      return null;
  }
}

/// La mención nombra solo tarjetas de crédito (ninguna cuenta líquida).
bool _soloTarjeta(ContextoDeVoz ctx, _Mencion m) =>
    _idsDeTipo(ctx, m, {TipoCuenta.tarjeta}).isNotEmpty &&
    _idsDeTipo(ctx, m, {TipoCuenta.efectivo, TipoCuenta.banco}).isEmpty;

/// En un pago, la mención sale de «con» o «desde»; cualquier otra (a, de, la…)
/// es la tarjeta que se paga.
bool _origenDePago(_Mencion m) => m.marca == 'con' || m.marca == 'desde';

bool _tocaToken(List<String> t, _Mencion m, String palabra) {
  for (var i = m.inicio; i < m.fin; i++) {
    if (t[i] == palabra) return true;
  }
  return false;
}

/// «la tarjeta», «a la tarjeta», «pagué la tarjeta»: la palabra funciona como
/// el destino del pago (y no como «con la tarjeta», que es un gasto).
bool _palabraTarjetaDeDestino(List<String> t) {
  for (var i = 0; i < t.length; i++) {
    if (t[i] != 'tarjeta') continue;
    var j = i - 1;
    while (j >= 0 && articulos.contains(t[j])) {
      j--;
    }
    // «con la tarjeta», «en la tarjeta», «desde la tarjeta»: es el origen o el
    // lugar de un gasto, no la tarjeta que se paga.
    if (j >= 0 && !{'con', 'en', 'desde', 'por'}.contains(t[j])) return true;
  }
  return false;
}

enum _DestinoPersona { casa, pareja, dueno, otra }

const Set<String> _rellenoDeDestino = {
  'la', 'el', 'lo', 'los', 'las', 'mi', 'mis', 'nuestra', 'nuestro', 'un', //
  'una', 'de', 'del', 'por', 'y', 'que', 'pesos', 'peso', 'hoy', 'ya', //
  'todo', 'esto', 'mas', 'para', 'a', 'al', 'en', 'cuenta', //
};

/// Después de «a», «al» o «para» hay alguien o algo que no es relleno ni parte
/// del monto: la frase nombra un destino que la voz no reconoció.
bool _nombraOtroDestino(List<String> t, Set<int> reservados) {
  for (var i = 0; i < t.length - 1; i++) {
    if (reservados.contains(i)) continue;
    if (t[i] != 'a' && t[i] != 'al' && t[i] != 'para') continue;
    for (var j = i + 1; j < t.length; j++) {
      if (reservados.contains(j)) continue;
      if (_rellenoDeDestino.contains(t[j])) continue;
      return true;
    }
  }
  return false;
}

/// A quién va una transferencia entre personas: la casa, la pareja, el dueño
/// u otra persona del hogar. **«Papá» no existe** (D32): ni su nombre se
/// reconoce (el contexto no lo incluye). `null` si no se nombró a nadie.
_DestinoPersona? _destinoPersona(
  List<String> t,
  ContextoDeVoz ctx,
  Set<int> reservados,
) {
  for (var i = 0; i < t.length; i++) {
    if (reservados.contains(i)) continue;
    final w = t[i];
    if (w == 'casa') return _DestinoPersona.casa;
    if (w == 'pareja' || w == 'esposa' || w == 'esposo') {
      return _DestinoPersona.pareja;
    }
    if (w == 'dueno') return _DestinoPersona.dueno;
  }
  for (final p in ctx.personas) {
    if (p.id == ctx.personaId) continue;
    final nombre = [for (final x in tokenizarVoz(p.nombre)) x.n];
    if (nombre.isEmpty) continue;
    if (t.contains(nombre.first)) {
      return p.id == ctx.duenoId ? _DestinoPersona.dueno : _DestinoPersona.otra;
    }
  }
  return null;
}

// ------------------------------------------------------------ preguntas

/// Una pregunta de un traspaso con sus botones.
class PreguntaDeTraspasoConOpciones {
  const PreguntaDeTraspasoConOpciones({
    required this.tipo,
    required this.traspasoId,
    this.opciones = const [],
  });

  final PreguntaDeTraspaso tipo;
  final String traspasoId;
  final List<OpcionDeRespuesta> opciones;

  @override
  String toString() => 'PreguntaDeTraspaso(${tipo.name})';
}

String _etiqueta(ContextoDeVoz ctx, Cuenta c) {
  final repetida =
      ctx.cuentasPagables.where((o) => o.nombre == c.nombre).length > 1;
  if (!repetida) return c.nombre;
  final l = ctx.libro(c.libroId);
  return l == null ? c.nombre : '${c.nombre} · ${l.nombre}';
}

List<OpcionDeRespuesta> _opciones(ContextoDeVoz ctx, List<String> ids) => [
  for (final id in ids.take(maximoDeBotones))
    if (ctx.cuenta(id) != null)
      OpcionDeRespuesta(id: id, etiqueta: _etiqueta(ctx, ctx.cuenta(id)!)),
];

/// La primera pregunta pendiente de [b] con sus botones (una a la vez), o
/// `null` si ya está completo. Origen y destino ofrecen solo cuentas que valen
/// para ese lado: nunca una tarjeta como origen, ni una cuenta que la persona
/// no puede escribir (no están en el contexto).
PreguntaDeTraspasoConOpciones? preguntaDeTraspaso(
  ContextoDeVoz ctx,
  BorradorTraspaso b,
) {
  final p = b.pendientes.firstOrNull;
  if (p == null) return null;
  switch (p) {
    case PreguntaDeTraspaso.sujetoDelDeposito:
      return PreguntaDeTraspasoConOpciones(
        tipo: p,
        traspasoId: b.id,
        opciones: const [
          OpcionDeRespuesta(
            id: respuestaLoDepositeYo,
            etiqueta: 'Lo deposité yo',
          ),
          OpcionDeRespuesta(
            id: respuestaMeLoDepositaron,
            etiqueta: 'Me lo depositaron',
          ),
        ],
      );
    case PreguntaDeTraspaso.monto:
      return PreguntaDeTraspasoConOpciones(
        tipo: p,
        traspasoId: b.id,
        opciones: [
          for (final c in b.monto.alternativas)
            OpcionDeRespuesta(
              id: '$c',
              etiqueta: '\$${formatearCentavos(c)}',
              centavos: c,
            ),
        ],
      );
    case PreguntaDeTraspaso.origen:
      return PreguntaDeTraspasoConOpciones(
        tipo: p,
        traspasoId: b.id,
        opciones: _opciones(
          ctx,
          b.origen.alternativas.isNotEmpty
              ? b.origen.alternativas
              : _idsParaLado(ctx, b, origen: true),
        ),
      );
    case PreguntaDeTraspaso.destino:
      return PreguntaDeTraspasoConOpciones(
        tipo: p,
        traspasoId: b.id,
        opciones: _opciones(
          ctx,
          b.destino.alternativas.isNotEmpty
              ? b.destino.alternativas
              : _idsParaLado(ctx, b, origen: false),
        ),
      );
    case PreguntaDeTraspaso.subcuenta:
      // Las subcuentas de la casa las conoce la app, que pinta los botones.
      return PreguntaDeTraspasoConOpciones(tipo: p, traspasoId: b.id);
  }
}

List<String> _idsParaLado(
  ContextoDeVoz ctx,
  BorradorTraspaso b, {
  required bool origen,
}) {
  if (b.esPropuesta) return origen ? _cuentasPropiasDeDinero(ctx) : const [];
  final Set<TipoCuenta> tipos = switch ((b.tipo, origen)) {
    (TipoTraspaso.deposito, true) => {TipoCuenta.efectivo},
    (TipoTraspaso.deposito, false) => {TipoCuenta.banco},
    (TipoTraspaso.retiro, true) => {TipoCuenta.banco},
    (TipoTraspaso.retiro, false) => {TipoCuenta.efectivo},
    (TipoTraspaso.pagoTarjeta, true) => {TipoCuenta.efectivo, TipoCuenta.banco},
    (TipoTraspaso.pagoTarjeta, false) => {TipoCuenta.tarjeta},
    _ => {TipoCuenta.efectivo, TipoCuenta.banco},
  };
  final otro = origen ? b.destino.valor : b.origen.valor;
  return [
    for (final c in _de(ctx, tipos))
      if (c.id != otro) c.id,
  ];
}

/// Aplica la respuesta de un botón ([opcionId]) a [pregunta] de [b] y
/// devuelve el borrador nuevo; `null` si la respuesta no vale (no cambia nada).
///
/// «Me lo depositaron» **no** cambia el borrador: lo resuelve
/// `Conversacion.elegirTraspaso`, que pasa a un ingreso extra.
BorradorTraspaso? aplicarRespuestaDeTraspaso(
  ContextoDeVoz ctx,
  BorradorTraspaso b,
  PreguntaDeTraspaso pregunta,
  String opcionId,
) {
  CampoVoz<String> segura(String v) => CampoVoz<String>(valor: v);
  switch (pregunta) {
    case PreguntaDeTraspaso.sujetoDelDeposito:
      if (opcionId != respuestaLoDepositeYo) return null;
      return b.copiar(sujetoPendiente: false);
    case PreguntaDeTraspaso.monto:
      final c = int.tryParse(opcionId);
      if (c == null || c <= 0 || c >= topeDeMontoCentavos) return null;
      return b.copiar(monto: CampoVoz<int>(valor: c));
    case PreguntaDeTraspaso.origen:
      if (!_idsParaLado(ctx, b, origen: true).contains(opcionId)) return null;
      return _sinMismaCuenta(
        ctx,
        b.copiar(origen: segura(opcionId), direccionAmbar: false),
      );
    case PreguntaDeTraspaso.destino:
      if (!_idsParaLado(ctx, b, origen: false).contains(opcionId)) return null;
      return _sinMismaCuenta(ctx, b.copiar(destino: segura(opcionId)));
    case PreguntaDeTraspaso.subcuenta:
      if (opcionId.isEmpty) return null;
      return b.copiar(subcuentaId: opcionId);
  }
}

BorradorTraspaso _sinMismaCuenta(ContextoDeVoz ctx, BorradorTraspaso b) {
  if (b.origen.valor == null || b.origen.valor != b.destino.valor) return b;
  return b.copiar(
    destino: CampoVoz<String>(
      confianza: Confianza.dudosa,
      alternativas: [
        for (final id in _idsParaLado(ctx, b, origen: false))
          if (id != b.origen.valor) id,
      ],
    ),
  );
}

/// Intenta leer [tokens] como la **respuesta hablada** a la primera pregunta
/// pendiente de [b]: un monto, una cuenta («BBVA»), «yo» / «me lo depositaron».
/// `null` si no era una respuesta.
BorradorTraspaso? responderTraspasoHablado(
  ContextoDeVoz ctx,
  BorradorTraspaso b,
  List<TokenVoz> tokens,
) {
  final p = b.pendientes.firstOrNull;
  if (p == null) return null;
  final t = normalizadosDe(tokens);
  switch (p) {
    case PreguntaDeTraspaso.sujetoDelDeposito:
      if (t.contains('yo') || t.contains('deposite')) {
        return b.copiar(sujetoPendiente: false);
      }
      return null;
    case PreguntaDeTraspaso.monto:
      final montos = [
        for (final m in encontrarMontos(t))
          if (!m.rechazado && m.centavos != null) m,
      ];
      if (montos.length != 1) return null;
      return b.copiar(monto: CampoVoz<int>(valor: montos.first.centavos));
    case PreguntaDeTraspaso.origen:
    case PreguntaDeTraspaso.destino:
      final esOrigen = p == PreguntaDeTraspaso.origen;
      final validas = {
        for (final id in _idsParaLado(ctx, b, origen: esOrigen)) id,
      };
      final r = resolverCuentaEnRespuesta(tokens, ctx, [
        for (final c in ctx.cuentasPagables)
          if (validas.contains(c.id)) c,
      ]);
      if (r == null || r.ids.length != 1) return null;
      return aplicarRespuestaDeTraspaso(ctx, b, p, r.ids.first);
    case PreguntaDeTraspaso.subcuenta:
      return null;
  }
}

/// La tarjeta de «me lo depositaron»: un **ingreso extra** (flujo existente) con
/// el monto y la cuenta que ya se habían entendido. Sin movimiento de efectivo.
BorradorMovimiento ingresoDeDepositoAjeno(
  ContextoDeVoz ctx,
  BorradorTraspaso b,
) {
  final destino = b.destino.valor != null && !b.destino.pideRespuesta
      ? b.destino
      : const CampoVoz<String>.faltante();
  return revalidar(
    BorradorMovimiento(
      id: ctx.nuevoId(),
      tipo: TipoBorrador.ingresoExtra,
      monto: b.monto,
      cuenta: destino,
      fecha: CampoVoz<Fecha>(valor: b.fecha),
      realizadoPor: CampoVoz<String>(valor: ctx.personaId),
    ),
    ctx,
  );
}

// ------------------------------------------------------------- revisión

/// El movimiento del libro que saldría de [b] (solo para revisarlo y, en la
/// app, para guardarlo). `null` si no está completo o es una propuesta.
Movimiento? movimientoDeTraspaso(
  BorradorTraspaso b,
  DateTime ahora,
  String personaId,
) {
  final tipo = b.tipoDeMovimiento;
  if (tipo == null || !b.completo) return null;
  return Movimiento(
    id: b.id,
    tipo: tipo,
    fecha: b.fecha,
    registradoEn: ahora,
    cuentaOrigenId: b.origen.valor!,
    cuentaDestinoId: b.destino.valor!,
    monto: b.monto.valor!,
    realizadoPor: personaId,
    registradoPor: personaId,
    via: ViaCaptura.voz,
  );
}

/// Un movimiento reciente de un par de cuentas (guardado o en cola), para el
/// posible duplicado.
class TraspasoReciente {
  const TraspasoReciente({
    required this.origenId,
    required this.destinoId,
    required this.monto,
    required this.registradoEn,
  });

  final String origenId;
  final String destinoId;
  final int monto;
  final DateTime registradoEn;

  @override
  String toString() => 'TraspasoReciente';
}

/// La clave de un par origen → destino para el historial por par.
String parDeCuentas(String origenId, String destinoId) =>
    '$origenId>$destinoId';

/// Revisa los traspasos [borradores] (en orden) y devuelve los avisos, con el
/// id del traspaso en `borradorId`:
///
/// - [TipoAviso.noCabeEnTarjeta]: **D35 sin excepciones**, con
///   [excesoDeCompras] (la misma regla del repositorio). Un abono del mismo
///   lote suma; un retiro o transferencia desde tarjeta resta.
/// - [TipoAviso.montoMuyAlto]: desde \$100,000, segundo toque.
/// - [TipoAviso.montoAtipico]: más de 5 veces el percentil 90 de 90 días de
///   ese par (con al menos 5 movimientos); sin historial, desde \$5,000.
/// - [TipoAviso.posibleDuplicado]: mismo par y monto en 10 minutos.
///
/// [historial] va por [parDeCuentas]; [recientes] son los últimos minutos.
List<AvisoDeLote> revisarTraspasos({
  required DatosFinanzas datos,
  required List<BorradorTraspaso> borradores,
  required DateTime ahora,
  required String personaId,
  Map<String, List<int>> historial = const {},
  List<TraspasoReciente> recientes = const [],
}) {
  final avisos = <AvisoDeLote>[];
  final aceptados = <Movimiento>[];
  final vistos = <BorradorTraspaso>[];
  for (final b in borradores) {
    final monto = b.monto.valor;
    final m = movimientoDeTraspaso(b, ahora, personaId);
    if (m != null) {
      final exceso = excesoDeCompras(datos, [...aceptados, m]);
      if (exceso != null) {
        avisos.add(
          AvisoDeLote(
            tipo: TipoAviso.noCabeEnTarjeta,
            borradorId: b.id,
            exceso: exceso,
          ),
        );
      } else {
        aceptados.add(m);
      }
    }
    if (monto != null && !b.monto.pideRespuesta) {
      if (monto >= montoParaSegundaConfirmacionCentavos) {
        avisos.add(AvisoDeLote(tipo: TipoAviso.montoMuyAlto, borradorId: b.id));
      }
      if (b.esPropuesta &&
          vistos.any(
            (o) => o.esPropuesta && o.ruta == b.ruta && o.monto.valor == monto,
          )) {
        // Dos propuestas iguales en la misma sesión: sin señal una queda en la
        // cola y no se ve, así que se avisa antes de confirmar la segunda.
        avisos.add(
          AvisoDeLote(tipo: TipoAviso.posibleDuplicado, borradorId: b.id),
        );
      }
      if (!b.esPropuesta && b.origen.valor != null && b.destino.valor != null) {
        final origen = b.origen.valor!;
        final destino = b.destino.valor!;
        final duplicado =
            vistos.any(
              (o) =>
                  !o.esPropuesta &&
                  o.origen.valor == origen &&
                  o.destino.valor == destino &&
                  o.monto.valor == monto,
            ) ||
            recientes.any(
              (r) =>
                  r.origenId == origen &&
                  r.destinoId == destino &&
                  r.monto == monto &&
                  ahora.difference(r.registradoEn).abs() <= ventanaDeDuplicado,
            );
        if (duplicado) {
          avisos.add(
            AvisoDeLote(tipo: TipoAviso.posibleDuplicado, borradorId: b.id),
          );
        }
        final h = historial[parDeCuentas(origen, destino)];
        final atipico = h != null && h.length >= minimoDeHistorialParaAtipico
            ? monto > 5 * percentil90(h)
            : monto >= montoAtipicoSinHistorialCentavos;
        if (atipico) {
          avisos.add(
            AvisoDeLote(tipo: TipoAviso.montoAtipico, borradorId: b.id),
          );
        }
      }
    }
    vistos.add(b);
  }
  return avisos;
}
