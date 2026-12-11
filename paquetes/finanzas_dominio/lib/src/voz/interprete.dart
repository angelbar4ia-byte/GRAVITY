/// Intérprete de voz: la entrada única (spec fase-8 registro por voz, 6.1).
///
/// `InterpreteDeVoz(ctx).interpretar(texto)` normaliza, segmenta, extrae y
/// resuelve **con reglas locales** (sin IA, sin red, sin audio). El texto entra,
/// se usa y **no se conserva**: nada de lo que devuelve lo contiene (las
/// posiciones son rangos de palabras).
library;

import 'contexto_de_voz.dart';
import 'preguntas.dart';
import 'extractor.dart';
import 'fechas_habladas.dart';
import 'lexico.dart';
import 'modelos_voz.dart';
import 'numeros_hablados.dart';
import 'resolutor.dart';
import 'segmentador.dart';
import 'tokens_voz.dart';
import '../categorias.dart';

class InterpreteDeVoz {
  InterpreteDeVoz(this.ctx);

  final ContextoDeVoz ctx;

  /// Interpreta una frase dictada o escrita.
  ///
  /// Con [preguntaActual], la frase es la **respuesta** a esa pregunta (modo
  /// corto): no se parte en movimientos nuevos. Ver [Conversacion] para el
  /// uso completo.
  ResultadoInterpretacion interpretar(String texto) {
    final tokens = tokenizarVoz(texto);
    if (tokens.isEmpty) {
      return const ResultadoInterpretacion(
        avisos: [AvisoDeInterpretacion.noEntendi],
      );
    }
    final t = normalizadosDe(tokens);

    // «borra el último gasto»: solo propone anular.
    if (_pideAnularUltimo(t)) {
      return const ResultadoInterpretacion(anularUltimo: true);
    }

    final tieneVerboDeGasto = t.any(verbosDeGasto.contains);
    final tieneVerboDeIngreso = t.any(verbosDeIngreso.contains);
    final noSoportado = _esNoSoportado(t);
    final tipo = tieneVerboDeIngreso && !noSoportado
        ? TipoBorrador.ingresoExtra
        : TipoBorrador.gasto;

    final refs = localizarReferencias(tokens, ctx, tipo);
    final consumidos = <int>{
      for (final r in refs)
        for (var i = r.rango.inicio; i < r.rango.fin; i++) i,
    };

    // Fechas (hasta tres expresiones).
    final fechas = <FechaEncontrada>[];
    final reservadosDeFecha = <int>{};
    for (var k = 0; k < 3; k++) {
      final f = buscarFecha(
        t,
        ctx.hoy,
        reservados: {...consumidos, ...reservadosDeFecha},
      );
      if (f == null) break;
      fechas.add(f);
      for (var i = f.rango.inicio; i < f.rango.fin; i++) {
        reservadosDeFecha.add(i);
      }
    }

    var montos = encontrarMontos(
      t,
      reservados: {...consumidos, ...reservadosDeFecha},
    );
    // «el 5» sin mes solo es fecha si hay otro monto en la frase.
    final sueltas = [
      for (final f in fechas)
        if (f.diaSuelto) f,
    ];
    if (sueltas.isNotEmpty && montos.where((m) => !m.rechazado).isEmpty) {
      for (final f in sueltas) {
        fechas.remove(f);
        for (var i = f.rango.inicio; i < f.rango.fin; i++) {
          reservadosDeFecha.remove(i);
        }
      }
      montos = encontrarMontos(
        t,
        reservados: {...consumidos, ...reservadosDeFecha},
      );
    }
    consumidos.addAll(reservadosDeFecha);

    final validos = [
      for (final m in montos)
        if (!m.rechazado) m,
    ];
    final avisos = <AvisoDeInterpretacion>[
      for (final m in montos)
        if (m.rechazo == MotivoDeRechazo.montoSobreTope)
          AvisoDeInterpretacion.montoSobreTope
        else if (m.rechazo == MotivoDeRechazo.montoFueraDeRango)
          AvisoDeInterpretacion.montoFueraDeRango
        else if (m.rechazo == MotivoDeRechazo.montoNoValido)
          AvisoDeInterpretacion.montoNoValido,
    ];

    // Depósito, retiro, transferencia o pago de tarjeta: no se registra.
    if (noSoportado) {
      final primero = validos.isEmpty ? null : validos.first.centavos;
      return ResultadoInterpretacion(
        avisos: const [AvisoDeInterpretacion.esoNoPorVoz],
        montoNoSoportado: primero,
      );
    }

    if (validos.isEmpty) {
      if (avisos.isNotEmpty) return ResultadoInterpretacion(avisos: avisos);
      if (!tieneVerboDeGasto && !tieneVerboDeIngreso) {
        return const ResultadoInterpretacion(
          avisos: [AvisoDeInterpretacion.noEntendi],
        );
      }
      final borradores = borradorSinMonto(
        tokens: tokens,
        ctx: ctx,
        tipo: tipo,
        refs: refs,
        fechas: fechas,
        consumidos: consumidos,
      );
      return ResultadoInterpretacion(
        borradores: borradores,
        preguntas: calcularPreguntas(ctx, borradores),
        avisos: avisos,
      );
    }

    var usados = validos;
    if (usados.length > maximoDeMovimientosPorFrase) {
      usados = usados.take(maximoDeMovimientosPorFrase).toList();
      avisos.add(AvisoDeInterpretacion.muchosMovimientos);
    }

    final comerciosNormalizados = {
      for (final v in ctx.comerciosVistos) normalizarNombre(v.nombre),
    };
    final seg = segmentar(
      tokens,
      usados,
      consumidos,
      esEncabezado: (palabras) =>
          palabras.every(tiendasGenericas.contains) ||
          comerciosNormalizados.contains(palabras.join(' ')),
    );
    final borradores = extraerBorradores(
      tokens: tokens,
      ctx: ctx,
      tipo: tipo,
      seg: seg,
      refs: refs,
      fechas: fechas,
    );
    return ResultadoInterpretacion(
      borradores: borradores,
      preguntas: calcularPreguntas(ctx, borradores),
      avisos: avisos,
    );
  }

  bool _pideAnularUltimo(List<String> t) {
    if (!t.contains('ultimo') && !t.contains('ultima')) return false;
    if (t.any(
      (w) => const {
        'borra',
        'borrar',
        'anula',
        'anular',
        'elimina',
        'eliminar',
      }.contains(w),
    )) {
      return true;
    }
    final quita = t.any((w) => w == 'quita' || w == 'quitar');
    return quita &&
        t.any(
          (w) => const {'gasto', 'movimiento', 'registro', 'pago'}.contains(w),
        );
  }

  bool _esNoSoportado(List<String> t) {
    if (t.any(verbosNoSoportados.contains)) return true;
    for (var i = 0; i < t.length; i++) {
      if (t[i] == 'pague' || t[i] == 'pagamos') {
        var j = i + 1;
        while (j < t.length && articulos.contains(t[j])) {
          j++;
        }
        if (j < t.length && palabrasDePagoDeDeuda.contains(t[j])) return true;
      }
    }
    return false;
  }
}
