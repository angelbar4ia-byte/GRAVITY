/// La conversación: una **máquina de estados en Dart puro** (spec fase-8
/// registro por voz, sección 5). Sin IA y sin red.
///
/// El intérprete produce borradores y la cola de preguntas ([calcularPreguntas]);
/// la pantalla hace **una pregunta a la vez**, y la respuesta (hablada, escrita o
/// con un botón) completa el borrador sin volver a preguntar. Solo hay una lista
/// **cerrada** de comandos de voz. «Guardar» dicho en voz nunca salta un rojo ni
/// un aviso pendiente (D8: la voz no autoriza).
///
/// El estado vive en memoria; **no guarda frases**: cada turno usa el texto y lo
/// descarta, y todos los `toString` están redactados.
library;

import '../fecha.dart';
import '../estado_cuenta_pdf/normalizar_texto.dart';
import '../motivo.dart';
import 'contexto_de_voz.dart';
import 'fechas_habladas.dart';
import 'frases_fijas.dart';
import 'interprete.dart';
import 'traspasos_voz.dart';
import 'lexico.dart';
import 'modelos_voz.dart';
import 'numeros_hablados.dart';
import 'preguntas.dart';
import 'resolutor.dart';
import 'revision_de_lote.dart';
import 'tokens_voz.dart';

export 'modelos_voz.dart' show TipoPreguntaVoz;

/// Qué le pide la conversación a la pantalla.
enum AccionDeTurno {
  ninguna,

  /// La persona dijo «guardar»: la voz **no guarda** (decisión del dueño,
  /// 11/dic/2026; D8). Lleva el foco al botón «Guardar todo» y pide el toque.
  /// Solo se emite cuando ya se puede guardar.
  enfocarGuardar,

  /// «Guardar» dicho con solo traspasos: lleva el foco al botón «Confirmar» (o
  /// «Proponer») de la primera tarjeta lista. Tampoco confirma.
  enfocarConfirmar,

  /// Se descartó todo lo no guardado.
  cancelar,

  /// «Deshacer» dicho: lleva el foco al botón «Deshacer» del último lote
  /// guardado. **No anula nada**: el contraasiento exige el toque (la voz no
  /// escribe en el libro, que es solo-agregar).
  enfocarDeshacer,

  /// Mostrar la tarjeta de anulación del último movimiento de esta sesión.
  proponerAnularUltimo,
}

/// Avisos de un turno (sin texto: claves).
enum AvisoDeTurno {
  noEntendi,
  respuestaNoEntendida,
  guardarBloqueadoPorFaltantes,
  guardarBloqueadoPorAvisos,
  nadaQueBorrar,
  muchosMovimientos,
  esoNoPorVoz,
  montoNoValido,
  montoSobreTope,
  montoFueraDeRango,

  /// «Guardar» dicho en voz: se pide el toque en el botón.
  tocaGuardar,

  /// «Guardar» dicho con solo una tarjeta de traspaso: se pide el toque en
  /// «Confirmar» (o «Proponer»).
  tocaConfirmar,

  // Depósitos, retiros, transferencias y pagos de tarjeta (voz total, 7).
  /// Una frase con más de un traspaso: uno por frase.
  unTraspasoPorFrase,

  /// Retiro o transferencia desde una tarjeta de crédito: hoy el libro no la
  /// admite y D35 la revisaría igual; no se ofrece por voz.
  retiroDeTarjeta,

  /// El origen de un pago de tarjeta no puede ser una tarjeta.
  pagoConTarjeta,

  /// Una transferencia entre cuentas con una tarjeta de destino: se paga con
  /// «pagué … a la tarjeta».
  destinoTarjeta,

  /// Ahorro (bolsas y retiros de ahorro) exige señal: no es de la voz.
  ahorroNoPorVoz,

  /// No hay ruta de transferencia entre personas (por ejemplo dueño → pareja).
  sinRutaEntrePersonas,

  /// Los traspasos por voz se registran con la fecha de hoy.
  traspasoSoloHoy,
}

/// El resultado de un turno de la conversación.
class ResultadoDeTurno {
  const ResultadoDeTurno({
    required this.estado,
    this.accion = AccionDeTurno.ninguna,
    this.avisos = const [],
    this.frase,
    this.montoNoSoportado,
    this.movimientoAAnular,
    this.libroNuevo,
  });

  final Conversacion estado;
  final AccionDeTurno accion;
  final List<AvisoDeTurno> avisos;

  /// La frase fija que se diría en voz (si la persona lo activó).
  final FraseFija? frase;

  /// En un depósito, retiro o transferencia: el monto para abrir lo manual.
  final int? montoNoSoportado;

  /// Con [AccionDeTurno.proponerAnularUltimo]: el movimiento a anular.
  final String? movimientoAAnular;

  /// La frase dijo «en el libro de …» y ese libro no existe (ni es el de
  /// Papá, que no existe para la voz): el **nombre limpio** (hasta
  /// [largoMaximoNombreLibroNuevo] caracteres, sin símbolos ni cifras raras).
  /// Solo sirve para preguntar «¿Quieres crear ese libro?» y, si la persona
  /// confirma, ponerle nombre; no se guarda en ningún otro lado y no sale en
  /// ningún `toString`. La frase completa nunca se guarda.
  final String? libroNuevo;

  bool get libroInexistente => libroNuevo != null;

  ResultadoDeTurno _marcado(String? nombreLibroNuevo) =>
      nombreLibroNuevo == null
      ? this
      : ResultadoDeTurno(
          estado: estado,
          accion: accion,
          avisos: avisos,
          frase: frase,
          montoNoSoportado: montoNoSoportado,
          movimientoAAnular: movimientoAAnular,
          libroNuevo: nombreLibroNuevo,
        );

  @override
  String toString() => 'ResultadoDeTurno(${accion.name})';
}

bool _enRojo(BorradorMovimiento b) =>
    b.monto.valor == null ||
    b.monto.pideRespuesta ||
    b.cuenta.valor == null ||
    b.cuenta.pideRespuesta ||
    b.libro.valor == null ||
    b.realizadoPor.valor == null ||
    b.realizadoPor.pideRespuesta ||
    b.motivo.pideRespuesta;

/// El estado de una sesión de voz.
class Conversacion {
  Conversacion._({
    required this.ctx,
    required List<BorradorMovimiento> borradores,
    required List<AvisoDeLote> avisos,
    required Set<String> reconocidos,
    required List<String> guardados,
    List<BorradorTraspaso> traspasos = const [],
    List<AvisoDeLote> avisosTraspaso = const [],
  }) : borradores = List.unmodifiable(borradores),
       traspasos = List.unmodifiable(traspasos),
       avisosTraspaso = List.unmodifiable(avisosTraspaso),
       avisos = List.unmodifiable(avisos),
       _reconocidos = Set.unmodifiable(reconocidos),
       guardados = List.unmodifiable(guardados);

  /// Una conversación vacía. [guardadosDeLaSesion] son los ids de lo que esta
  /// persona ya guardó en esta sesión (para «borra el último gasto»).
  factory Conversacion.nueva(
    ContextoDeVoz ctx, {
    List<String> guardadosDeLaSesion = const [],
  }) => Conversacion._(
    ctx: ctx,
    borradores: const [],
    avisos: const [],
    reconocidos: const {},
    guardados: guardadosDeLaSesion,
  );

  final ContextoDeVoz ctx;
  final List<BorradorMovimiento> borradores;

  /// Los avisos de la revisión del lote ([revisarLote]), que la app entrega con
  /// [conAvisos].
  final List<AvisoDeLote> avisos;
  final Set<String> _reconocidos;

  /// Ids de lo guardado en esta sesión, en orden.
  final List<String> guardados;

  /// Las tarjetas de traspaso (depósito, retiro, transferencia, pago de tarjeta
  /// o propuesta entre personas). Cada una se confirma **sola, con un toque**.
  final List<BorradorTraspaso> traspasos;

  /// Los avisos de [revisarTraspasos] (el límite de la tarjeta, segundo toque).
  final List<AvisoDeLote> avisosTraspaso;

  Conversacion _copiar({
    List<BorradorMovimiento>? borradores,
    List<AvisoDeLote>? avisos,
    Set<String>? reconocidos,
    List<String>? guardados,
    List<BorradorTraspaso>? traspasos,
    List<AvisoDeLote>? avisosTraspaso,
  }) => Conversacion._(
    ctx: ctx,
    borradores: borradores ?? this.borradores,
    avisos: avisos ?? this.avisos,
    reconocidos: reconocidos ?? _reconocidos,
    guardados: guardados ?? this.guardados,
    traspasos: traspasos ?? this.traspasos,
    avisosTraspaso: avisosTraspaso ?? this.avisosTraspaso,
  );

  static String _clave(AvisoDeLote a) => '${a.borradorId}|${a.tipo.name}';

  // ---- Lo que ve la pantalla -------------------------------------------

  /// Las tarjetas: un ticket es una sola con varias líneas.
  List<List<BorradorMovimiento>> get tarjetas {
    final salida = <List<BorradorMovimiento>>[];
    final porGrupo = <String, List<BorradorMovimiento>>{};
    for (final b in borradores) {
      final g = b.grupoId;
      if (g == null) {
        salida.add([b]);
      } else if (porGrupo.containsKey(g)) {
        porGrupo[g]!.add(b);
      } else {
        final lista = [b];
        porGrupo[g] = lista;
        salida.add(lista);
      }
    }
    return salida;
  }

  /// Las preguntas pendientes, en el orden fijo (una a la vez).
  List<PreguntaPendiente> get preguntas => calcularPreguntas(ctx, borradores);

  PreguntaPendiente? get siguientePregunta {
    final p = preguntas;
    return p.isEmpty ? null : p.first;
  }

  /// Hay una tarjeta en rojo (monto, cuenta, libro o quién pagó sin resolver).
  bool get hayRojos => borradores.any(_enRojo);

  /// Avisos que impiden guardar: los que no se pueden aceptar (límite de
  /// tarjeta) y los que piden un segundo toque que todavía no se dio.
  List<AvisoDeLote> get avisosPendientes => [
    for (final a in avisos)
      if (a.bloquea ||
          (a.pideSegundoToque && !_reconocidos.contains(_clave(a))))
        a,
  ];

  /// «Guardar todo» está habilitado (también para «guardar» dicho en voz).
  bool get puedeGuardar =>
      borradores.isNotEmpty && !hayRojos && avisosPendientes.isEmpty;

  // ---- Cambios con un toque --------------------------------------------

  /// Reemplaza los avisos de la revisión del lote. Se conserva solo lo que la
  /// persona ya aceptó y que sigue vigente.
  Conversacion conAvisos(List<AvisoDeLote> nuevos) {
    final vigentes = {
      for (final a in nuevos) _clave(a),
      for (final a in avisosTraspaso) _clave(a),
    };
    return _copiar(
      avisos: nuevos,
      reconocidos: {
        for (final c in _reconocidos)
          if (vigentes.contains(c)) c,
      },
    );
  }

  /// La persona pulsó «Es correcto» o «Es otro»: solo vale para los avisos que
  /// piden segundo toque (el del límite no se puede aceptar).
  Conversacion reconocer(String borradorId, TipoAviso tipo) {
    final a = [
      ...avisos,
      ...avisosTraspaso,
    ].where((x) => x.borradorId == borradorId && x.tipo == tipo);
    if (a.isEmpty || !a.first.pideSegundoToque) return this;
    return _copiar(reconocidos: {..._reconocidos, _clave(a.first)});
  }

  // ---- Traspasos (depósito, retiro, transferencia, pago de tarjeta) ----------

  /// Reemplaza los avisos de [revisarTraspasos] (se conserva lo ya aceptado).
  Conversacion conAvisosTraspaso(List<AvisoDeLote> nuevos) {
    final vigentes = {
      for (final a in nuevos) _clave(a),
      for (final a in avisos) _clave(a),
    };
    return _copiar(
      avisosTraspaso: nuevos,
      reconocidos: {
        for (final c in _reconocidos)
          if (vigentes.contains(c)) c,
      },
    );
  }

  /// Los avisos de [traspasoId] que impiden confirmar: el límite de la tarjeta
  /// (no se acepta con ningún toque) y los que piden un segundo toque que
  /// todavía no se dio.
  List<AvisoDeLote> avisosPendientesDeTraspaso(String traspasoId) => [
    for (final a in avisosTraspaso)
      if (a.borradorId == traspasoId &&
          (a.bloquea ||
              (a.pideSegundoToque && !_reconocidos.contains(_clave(a)))))
        a,
  ];

  /// El traspaso [id] se puede confirmar con un toque: nada pendiente ni
  /// avisos sin atender. **La voz nunca lo confirma** (D8).
  bool puedeConfirmarTraspaso(String id) {
    final b = traspasos.where((x) => x.id == id).firstOrNull;
    return b != null && b.completo && avisosPendientesDeTraspaso(id).isEmpty;
  }

  /// La pregunta pendiente de un traspaso (la primera tarjeta con duda).
  PreguntaDeTraspasoConOpciones? get siguientePreguntaDeTraspaso {
    for (final b in traspasos) {
      final p = preguntaDeTraspaso(ctx, b);
      if (p != null) return p;
    }
    return null;
  }

  /// La persona tocó un botón de [pregunta] de un traspaso. «Me lo
  /// depositaron» lo convierte en un **ingreso extra** (flujo existente).
  Conversacion elegirTraspaso(
    String traspasoId,
    PreguntaDeTraspaso pregunta,
    String opcionId,
  ) {
    final b = traspasos.where((x) => x.id == traspasoId).firstOrNull;
    if (b == null) return this;
    if (pregunta == PreguntaDeTraspaso.sujetoDelDeposito &&
        opcionId == respuestaMeLoDepositaron) {
      return _copiar(
        traspasos: [
          for (final x in traspasos)
            if (x.id != traspasoId) x,
        ],
        avisosTraspaso: [
          for (final a in avisosTraspaso)
            if (a.borradorId != traspasoId) a,
        ],
        borradores: [...borradores, ingresoDeDepositoAjeno(ctx, b)],
      );
    }
    final nuevo = aplicarRespuestaDeTraspaso(ctx, b, pregunta, opcionId);
    if (nuevo == null) return this;
    return _copiar(
      traspasos: [
        for (final x in traspasos)
          if (x.id == traspasoId) nuevo else x,
      ],
    );
  }

  /// Quita la tarjeta de traspaso [id] (la persona la descartó o ya se guardó).
  Conversacion quitarTraspaso(String id) => _copiar(
    traspasos: [
      for (final x in traspasos)
        if (x.id != id) x,
    ],
    avisosTraspaso: [
      for (final a in avisosTraspaso)
        if (a.borradorId != id) a,
    ],
  );

  /// Tras confirmar un traspaso: la tarjeta sale y queda en lo guardado.
  Conversacion traspasoConfirmado(String id) =>
      quitarTraspaso(id)._copiar(guardados: [...guardados, id]);

  /// Quita una tarjeta (y todas las líneas de su ticket).
  Conversacion quitar(String borradorId) {
    final b = borradores.where((x) => x.id == borradorId);
    if (b.isEmpty) return this;
    final g = b.first.grupoId;
    final quedan = [
      for (final x in borradores)
        if (g == null ? x.id != borradorId : x.grupoId != g) x,
    ];
    return _copiar(
      borradores: quedan,
      avisos: [
        for (final a in avisos)
          if (quedan.any((x) => x.id == a.borradorId)) a,
      ],
    );
  }

  /// Aplica un cambio hecho con un selector (categoría, cuenta, fecha, monto…)
  /// y revalida el borrador.
  Conversacion editar(
    String borradorId,
    BorradorMovimiento Function(BorradorMovimiento) cambio,
  ) => _copiar(
    borradores: [
      for (final b in borradores)
        if (b.id == borradorId) revalidar(cambio(b), ctx) else b,
    ],
  );

  /// La persona tocó un botón de [pregunta].
  Conversacion elegir(PreguntaPendiente pregunta, String opcionId) {
    var e = this;
    for (final id in pregunta.borradorIds) {
      e = e._aplicar(id, pregunta.tipo, opcionId);
    }
    return e;
  }

  Conversacion _aplicar(
    String borradorId,
    TipoPreguntaVoz tipo,
    String opcionId,
  ) {
    CampoVoz<String> segura(String v) => CampoVoz<String>(valor: v);
    switch (tipo) {
      case TipoPreguntaVoz.monto:
        final c = int.tryParse(opcionId);
        if (c == null || c <= 0 || c >= topeDeMontoCentavos) return this;
        return editar(
          borradorId,
          (b) => b.copiar(monto: CampoVoz<int>(valor: c)),
        );
      case TipoPreguntaVoz.cuenta:
        if (ctx.cuenta(opcionId) == null) return this;
        return editar(borradorId, (b) => b.copiar(cuenta: segura(opcionId)));
      case TipoPreguntaVoz.libro:
        if (ctx.libro(opcionId) == null) return this;
        return editar(borradorId, (b) => b.copiar(libro: segura(opcionId)));
      case TipoPreguntaVoz.quienPago:
        if (ctx.persona(opcionId) == null) return this;
        return editar(
          borradorId,
          (b) => b.copiar(realizadoPor: segura(opcionId)),
        );
      case TipoPreguntaVoz.categoria:
        if (opcionId == OpcionDeRespuesta.porClasificar) {
          return editar(
            borradorId,
            (b) => b.copiar(categoria: const CampoVoz<String>.vacio()),
          );
        }
        if (ctx.categorias.porId(opcionId) == null) return this;
        return editar(borradorId, (b) => b.copiar(categoria: segura(opcionId)));
      case TipoPreguntaVoz.fecha:
        final f = switch (opcionId) {
          'hoy' => ctx.hoy,
          'ayer' => ctx.hoy.sumarDias(-1),
          'antier' => ctx.hoy.sumarDias(-2),
          _ => null,
        };
        if (f == null) return this;
        return editar(
          borradorId,
          (b) => b.copiar(fecha: CampoVoz<Fecha>(valor: f)),
        );
      case TipoPreguntaVoz.motivo:
        return this;
    }
  }

  /// Tras guardar: las tarjetas pasan a «guardado» y la lista queda vacía.
  Conversacion alGuardar() => _copiar(
    borradores: const [],
    avisos: const [],
    reconocidos: const {},
    guardados: [...guardados, for (final b in borradores) b.id],
  );

  // ---- Un turno de conversación ----------------------------------------

  /// Un turno: la persona dijo o escribió [texto]. Primero los comandos
  /// cerrados; luego, si hay una pregunta pendiente, se lee como su respuesta
  /// (modo corto); si no, se interpreta como movimientos nuevos. El texto se
  /// usa y se descarta.
  ResultadoDeTurno decir(String texto) {
    try {
      return _decir(texto);
    } on FormatException {
      // Defensa en profundidad (V-M1): nada de lo dictado sale en el error.
      return ResultadoDeTurno(
        estado: this,
        avisos: const [AvisoDeTurno.montoFueraDeRango],
        frase: FraseFija.esoNoPorVoz,
      );
    }
  }

  ResultadoDeTurno _decir(String texto) {
    final tokens = tokenizarVoz(texto);
    final t = normalizadosDe(tokens);
    if (t.isEmpty) {
      return ResultadoDeTurno(
        estado: this,
        avisos: const [AvisoDeTurno.noEntendi],
        frase: FraseFija.noEntendi,
      );
    }
    final comando = _comando(t);
    if (comando != null) return comando;

    // Depósito, retiro, transferencia o pago de tarjeta: una tarjeta propia
    // que se confirma sola, con un toque. Una respuesta corta («yo», «de
    // BBVA», «mil doscientos») contesta la pregunta pendiente; una frase con
    // monto es un traspaso nuevo.
    final dePregunta = siguientePreguntaDeTraspaso;
    if (dePregunta != null &&
        (dePregunta.tipo == PreguntaDeTraspaso.monto || !_traeMonto(t))) {
      final b = traspasos.firstWhere((x) => x.id == dePregunta.traspasoId);
      final r = responderTraspasoHablado(ctx, b, tokens);
      if (r != null) {
        final e = _copiar(
          traspasos: [
            for (final x in traspasos)
              if (x.id == b.id) r else x,
          ],
        );
        final sig = e.siguientePreguntaDeTraspaso;
        return ResultadoDeTurno(
          estado: e,
          frase: sig == null
              ? FraseFija.traspasoListo
              : fraseDePreguntaDeTraspaso(sig.tipo),
        );
      }
    }
    final traspaso = interpretarTraspaso(ctx, tokens);
    if (traspaso != null) return _conTraspaso(traspaso);

    final pregunta = siguientePregunta;
    if (pregunta != null) {
      final r = _responder(texto, tokens, pregunta);
      if (r != null) {
        final sig = r.siguientePregunta;
        return ResultadoDeTurno(
          estado: r,
          frase: sig == null
              ? (r.borradores.isEmpty ? null : FraseFija.reviseYGuarda)
              : fraseDePregunta(sig.tipo),
        );
      }
      // Una respuesta de puro monto que sigue ambigua («dos cincuenta») no es
      // un movimiento nuevo: se vuelve a preguntar.
      if (pregunta.tipo == TipoPreguntaVoz.monto && _soloMontos(t)) {
        return ResultadoDeTurno(
          estado: this,
          avisos: const [AvisoDeTurno.respuestaNoEntendida],
          frase: FraseFija.noEntendi,
        );
      }
      // No era la respuesta: ¿trae movimientos nuevos?
      final nuevo = InterpreteDeVoz(ctx).interpretar(texto);
      if (nuevo.borradores.isEmpty && !nuevo.anularUltimo) {
        return ResultadoDeTurno(
          estado: this,
          avisos: const [AvisoDeTurno.respuestaNoEntendida],
          frase: FraseFija.noEntendi,
        );
      }
      return _conInterpretacion(nuevo)
          ._marcado(nombreDeLibroInexistente(tokens, ctx));
    }
    return _conInterpretacion(InterpreteDeVoz(ctx).interpretar(texto))
        ._marcado(nombreDeLibroInexistente(tokens, ctx));
  }

  ResultadoDeTurno _conTraspaso(ResultadoTraspaso r) {
    final b = r.borrador;
    if (b == null) {
      return ResultadoDeTurno(
        estado: this,
        avisos: r.avisos,
        frase: FraseFija.esoNoPorVoz,
        montoNoSoportado: r.montoNoSoportado,
      );
    }
    final nuevo = _copiar(traspasos: [...traspasos, b]);
    final sig = preguntaDeTraspaso(ctx, b);
    return ResultadoDeTurno(
      estado: nuevo,
      frase: sig == null
          ? FraseFija.traspasoListo
          : fraseDePreguntaDeTraspaso(sig.tipo),
    );
  }

  bool _traeMonto(List<String> t) =>
      encontrarMontos(t).any((m) => !m.rechazado);

  bool _soloMontos(List<String> t) {
    final montos = encontrarMontos(t);
    if (montos.isEmpty) return false;
    final dentro = {
      for (final m in montos)
        for (var i = m.rango.inicio; i < m.rango.fin; i++) i,
    };
    return dentro.length == t.length;
  }

  ResultadoDeTurno _conInterpretacion(ResultadoInterpretacion r) {
    if (r.anularUltimo) {
      if (guardados.isEmpty) {
        return ResultadoDeTurno(
          estado: this,
          avisos: const [AvisoDeTurno.nadaQueBorrar],
        );
      }
      return ResultadoDeTurno(
        estado: this,
        accion: AccionDeTurno.proponerAnularUltimo,
        movimientoAAnular: guardados.last,
      );
    }
    final avisos = <AvisoDeTurno>[
      for (final a in r.avisos)
        switch (a) {
          AvisoDeInterpretacion.noEntendi => AvisoDeTurno.noEntendi,
          AvisoDeInterpretacion.muchosMovimientos =>
            AvisoDeTurno.muchosMovimientos,
          AvisoDeInterpretacion.esoNoPorVoz => AvisoDeTurno.esoNoPorVoz,
          AvisoDeInterpretacion.montoNoValido => AvisoDeTurno.montoNoValido,
          AvisoDeInterpretacion.montoSobreTope => AvisoDeTurno.montoSobreTope,
          AvisoDeInterpretacion.montoFueraDeRango =>
            AvisoDeTurno.montoFueraDeRango,
        },
    ];
    final nuevo = _copiar(borradores: [...borradores, ...r.borradores]);
    FraseFija? frase;
    if (avisos.contains(AvisoDeTurno.muchosMovimientos)) {
      frase = FraseFija.muchosMovimientos;
    } else if (avisos.contains(AvisoDeTurno.esoNoPorVoz) ||
        avisos.contains(AvisoDeTurno.montoSobreTope) ||
        avisos.contains(AvisoDeTurno.montoFueraDeRango) ||
        avisos.contains(AvisoDeTurno.montoNoValido)) {
      frase = avisos.contains(AvisoDeTurno.montoNoValido)
          ? FraseFija.noEntendi
          : FraseFija.esoNoPorVoz;
    } else if (r.borradores.isEmpty) {
      frase = FraseFija.noEntendi;
    } else {
      final sig = nuevo.siguientePregunta;
      frase = sig == null ? FraseFija.reviseYGuarda : fraseDePregunta(sig.tipo);
    }
    return ResultadoDeTurno(
      estado: nuevo,
      avisos: avisos,
      frase: frase,
      montoNoSoportado: r.montoNoSoportado,
    );
  }

  // ---- Comandos de voz (lista cerrada) ---------------------------------

  ResultadoDeTurno? _comando(List<String> t) {
    final j = t.join(' ');
    if (const {
      'guardar',
      'guarda',
      'guardalo',
      'guardar todo',
      'guarda todo',
      'listo',
      'confirmar',
      'confirma',
    }.contains(j)) {
      return _guardarPorVoz();
    }
    // «ya» suelto no cancela: es una palabra de uso común y, con la escucha
    // continua, vaciaría todas las tarjetas pendientes.
    if (const {'cancelar', 'cancela'}.contains(j)) {
      return ResultadoDeTurno(
        estado: _copiar(
          borradores: const [],
          avisos: const [],
          reconocidos: const {},
          traspasos: const [],
          avisosTraspaso: const [],
        ),
        accion: AccionDeTurno.cancelar,
      );
    }
    if (const {'deshacer', 'deshaz'}.contains(j)) {
      return ResultadoDeTurno(
        estado: this,
        accion: guardados.isEmpty
            ? AccionDeTurno.ninguna
            : AccionDeTurno.enfocarDeshacer,
        avisos: guardados.isEmpty
            ? const [AvisoDeTurno.nadaQueBorrar]
            : const [],
      );
    }
    // «quita el segundo», «quita el último» (si hay tarjetas)
    if (t.length >= 3 &&
        (t[0] == 'quita' || t[0] == 'quitar' || t[0] == 'elimina') &&
        t[1] == 'el' &&
        (ordinales.containsKey(t[2]) || t[2] == 'ultimo') &&
        t.length == 3 &&
        borradores.isNotEmpty) {
      final tj = tarjetas;
      final i = t[2] == 'ultimo' ? tj.length - 1 : ordinales[t[2]]! - 1;
      if (i < 0 || i >= tj.length) {
        return ResultadoDeTurno(
          estado: this,
          avisos: const [AvisoDeTurno.respuestaNoEntendida],
        );
      }
      return ResultadoDeTurno(estado: quitar(tj[i].first.id));
    }
    // «cámbialo a ayer»
    if (t.length >= 3 &&
        t[0] == 'cambialo' &&
        t[1] == 'a' &&
        borradores.isNotEmpty) {
      final f = buscarFecha(t.sublist(2), ctx.hoy);
      final v = f?.campo.valor;
      if (v == null) {
        return ResultadoDeTurno(
          estado: this,
          avisos: const [AvisoDeTurno.respuestaNoEntendida],
          frase: FraseFija.noEntendi,
        );
      }
      final ultima = tarjetas.last;
      var e = this;
      for (final b in ultima) {
        e = e.editar(b.id, (x) => x.copiar(fecha: CampoVoz<Fecha>(valor: v)));
      }
      return ResultadoDeTurno(estado: e);
    }
    // «el segundo es en efectivo»
    if (t.length >= 4 &&
        t[0] == 'el' &&
        ordinales.containsKey(t[1]) &&
        t[2] == 'es' &&
        borradores.isNotEmpty) {
      final tj = tarjetas;
      final i = ordinales[t[1]]! - 1;
      final r = i < tj.length
          ? resolverCuentaEnRespuesta(
              [for (final w in t.sublist(3)) TokenVoz(w, w)],
              ctx,
              ctx.cuentasPagables,
            )
          : null;
      if (r == null || r.ids.length != 1) {
        return ResultadoDeTurno(
          estado: this,
          avisos: const [AvisoDeTurno.respuestaNoEntendida],
          frase: FraseFija.noEntendi,
        );
      }
      var e = this;
      for (final b in tj[i]) {
        e = e.editar(
          b.id,
          (x) => x.copiar(cuenta: CampoVoz<String>(valor: r.ids.first)),
        );
      }
      return ResultadoDeTurno(estado: e);
    }
    return null;
  }

  ResultadoDeTurno _guardarPorVoz() {
    if (borradores.isEmpty && traspasos.isNotEmpty) {
      // La voz no confirma un traspaso: pide el toque en su botón.
      final algunoListo = traspasos.any((b) => puedeConfirmarTraspaso(b.id));
      return ResultadoDeTurno(
        estado: this,
        accion: algunoListo
            ? AccionDeTurno.enfocarConfirmar
            : AccionDeTurno.ninguna,
        avisos: const [AvisoDeTurno.tocaConfirmar],
        frase: FraseFija.tocaConfirmar,
      );
    }
    if (borradores.isEmpty) {
      return ResultadoDeTurno(
        estado: this,
        avisos: const [AvisoDeTurno.noEntendi],
        frase: FraseFija.noEntendi,
      );
    }
    if (puedeGuardar) {
      // La voz no autoriza el guardado: solo lleva la atención al botón.
      return ResultadoDeTurno(
        estado: this,
        accion: AccionDeTurno.enfocarGuardar,
        avisos: const [AvisoDeTurno.tocaGuardar],
        frase: FraseFija.tocaGuardar,
      );
    }
    if (hayRojos) {
      final sig = siguientePregunta;
      return ResultadoDeTurno(
        estado: this,
        avisos: const [AvisoDeTurno.guardarBloqueadoPorFaltantes],
        frase: sig == null ? null : fraseDePregunta(sig.tipo),
      );
    }
    final noCabe = avisosPendientes.any(
      (a) => a.tipo == TipoAviso.noCabeEnTarjeta,
    );
    return ResultadoDeTurno(
      estado: this,
      avisos: const [AvisoDeTurno.guardarBloqueadoPorAvisos],
      frase: noCabe ? FraseFija.noCabeEnTarjeta : FraseFija.revisaCampoAmbar,
    );
  }

  // ---- Respuesta corta a la pregunta actual ----------------------------

  Conversacion? _responder(
    String texto,
    List<TokenVoz> tokens,
    PreguntaPendiente p,
  ) {
    final t = normalizadosDe(tokens);
    // «la primera», «el segundo»: un botón por su lugar.
    final ord = [
      for (final w in t)
        if (ordinales.containsKey(w)) ordinales[w]!,
    ];
    if (ord.length == 1 && t.length <= 3 && p.tipo != TipoPreguntaVoz.motivo) {
      final botones = [
        for (final o in p.opciones)
          if (o.id != OpcionDeRespuesta.otra &&
              o.id != OpcionDeRespuesta.otroDia)
            o,
      ];
      final i = ord.first - 1;
      if (i >= 0 && i < botones.length) return elegir(p, botones[i].id);
      return null;
    }
    switch (p.tipo) {
      case TipoPreguntaVoz.monto:
        final montos = encontrarMontos(t);
        final ok = [
          for (final m in montos)
            if (!m.rechazado &&
                m.centavos != null &&
                m.confianza != Confianza.dudosa)
              m,
        ];
        if (ok.isEmpty) return null;
        return elegir(p, '${ok.first.centavos}');
      case TipoPreguntaVoz.cuenta:
        final candidatas = [
          for (final o in p.opciones)
            if (ctx.cuenta(o.id) != null) ctx.cuenta(o.id)!,
        ];
        final r = resolverCuentaEnRespuesta(
          tokens,
          ctx,
          candidatas.isEmpty ? ctx.cuentasPagables : candidatas,
        );
        if (r == null || r.ids.length != 1) return null;
        return elegir(p, r.ids.first);
      case TipoPreguntaVoz.categoria:
        if (t.contains('clasificar')) {
          return elegir(p, OpcionDeRespuesta.porClasificar);
        }
        final c = resolverCategoriaEnRespuesta(tokens, ctx);
        if (c == null) return null;
        return elegir(p, c.valor!);
      case TipoPreguntaVoz.fecha:
        final f = buscarFecha(t, ctx.hoy);
        final v = f?.campo.valor;
        if (v == null) return null;
        var e = this;
        for (final id in p.borradorIds) {
          e = e.editar(id, (b) => b.copiar(fecha: CampoVoz<Fecha>(valor: v)));
        }
        return e;
      case TipoPreguntaVoz.quienPago:
        for (final o in p.opciones) {
          final nombre = [for (final k in tokenizarVoz(o.etiqueta)) k.n];
          if (nombre.isNotEmpty &&
              (nombre.first == t.last || nombre.join(' ') == t.join(' '))) {
            return elegir(p, o.id);
          }
        }
        return null;
      case TipoPreguntaVoz.libro:
        for (final o in p.opciones) {
          final nombre = [for (final k in tokenizarVoz(o.etiqueta)) k.n];
          if (nombre.isNotEmpty && nombre.every(t.contains)) {
            return elegir(p, o.id);
          }
        }
        return null;
      case TipoPreguntaVoz.motivo:
        final motivo = texto.trim();
        if (!motivoValido(motivo)) return null;
        var e = this;
        for (final id in p.borradorIds) {
          e = e.editar(
            id,
            (b) => b.copiar(motivo: CampoVoz<String>(valor: motivo)),
          );
        }
        return e;
    }
  }

  @override
  String toString() =>
      'Conversacion(${borradores.length} borradores, ${guardados.length} guardados)';
}

const _palabrasQueCortanElNombre = {
  'con',
  'por',
  'para',
  'ayer',
  'antier',
  'anteayer',
  'hoy',
  'en',
  'y',
  ',',
  'pague',
  'pago',
  'tarjeta',
  'efectivo',
};

/// Largo máximo del nombre de un libro nuevo dictado.
const largoMaximoNombreLibroNuevo = 40;

/// Quita artículos del inicio, símbolos y cifras sueltas; deja la primera
/// letra en mayúscula. `null` si no queda nada útil.
String? _nombreLimpio(List<TokenVoz> palabras) {
  final w = [for (final p in palabras) p.o];
  while (w.isNotEmpty &&
      const {
        'el',
        'la',
        'las',
        'los',
        'un',
        'una',
      }.contains(w.first.toLowerCase())) {
    w.removeAt(0);
  }
  var t = w.join(' ');
  t = t.replaceAll(RegExp(r'[^\p{L}\p{N} ]', unicode: true), '');
  t = t.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (t.runes.length > largoMaximoNombreLibroNuevo) {
    t = String.fromCharCodes(t.runes.take(largoMaximoNombreLibroNuevo)).trim();
  }
  if (t.length < 2) return null;
  return t[0].toUpperCase() + t.substring(1);
}

/// ¿La frase dice «en el libro (de) X» y ningún libro del contexto se llama
/// así? Solo con «en el libro», «en mi libro» o «al libro»; «en mi libro»
/// sin nombre es el propio. El libro de Papá no existe para la voz: «libro de
/// papá» no cuenta. Devuelve el nombre **limpio** de X (para preguntar si se
/// crea) o `null`.
String? nombreDeLibroInexistente(List<TokenVoz> tokens, ContextoDeVoz ctx) {
  final t = normalizadosDe(tokens);
  for (var i = 0; i < t.length; i++) {
    int? despues;
    if (i + 2 < t.length &&
        t[i] == 'en' &&
        (t[i + 1] == 'el' || t[i + 1] == 'mi') &&
        t[i + 2] == 'libro') {
      despues = i + 3;
    } else if (i + 1 < t.length && t[i] == 'al' && t[i + 1] == 'libro') {
      despues = i + 2;
    }
    if (despues == null) continue;
    var j = despues;
    if (j < t.length && (t[j] == 'de' || t[j] == 'del')) j++;
    final nombre = <int>[];
    while (j < t.length &&
        nombre.length < 3 &&
        !_palabrasQueCortanElNombre.contains(t[j]) &&
        encontrarMontos([t[j]]).isEmpty) {
      nombre.add(j);
      j++;
    }
    if (nombre.isEmpty) continue;
    final palabras = [for (final k in nombre) t[k]];
    if (palabras.any((w) => w == 'papa' || w == 'papas')) continue;
    final existe = ctx.libros.any((l) {
      final n = normalizarTexto(l.nombre).split(' ');
      return palabras.any((w) => w.length >= 3 && n.contains(w));
    });
    if (existe) continue;
    final limpio = _nombreLimpio([for (final k in nombre) tokens[k]]);
    if (limpio != null) return limpio;
  }
  return null;
}
