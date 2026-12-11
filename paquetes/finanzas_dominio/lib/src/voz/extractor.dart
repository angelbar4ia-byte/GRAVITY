/// Extractor: segmento → [BorradorMovimiento] (spec fase-8 registro por voz,
/// 4.1 etapa 4 y 6.1).
///
/// Junta lo que dijo la frase (monto, fecha, cuenta, quién pagó, para quién,
/// concepto) con lo que el resolutor entiende del hogar. Los atributos dichos
/// una vez antes del primer monto o al final se comparten con los segmentos que
/// no traen el suyo. Cada campo lleva su confianza y la **posición** (rango de
/// palabras) de la expresión que lo originó, nunca la expresión.
library;

import '../fecha.dart';
import 'contexto_de_voz.dart';
import 'fechas_habladas.dart';
import 'lexico.dart';
import 'modelos_voz.dart';
import 'resolutor.dart';
import 'segmentador.dart';
import 'tokens_voz.dart';

T? _primero<T>(Iterable<T> xs) => xs.isEmpty ? null : xs.first;

Referencia? _referencia(
  List<Referencia> refs,
  TipoReferencia tipo,
  Segmentacion seg,
  int? dueno,
) {
  final propias = [
    for (final r in refs)
      if (r.tipo == tipo && seg.duenoDe(r.rango.inicio) == dueno) r,
  ];
  return _primero(propias);
}

FechaEncontrada? _fecha(
  List<FechaEncontrada> fechas,
  Segmentacion seg,
  int? dueno,
) => _primero([
  for (final f in fechas)
    if (seg.duenoDe(f.rango.inicio) == dueno) f,
]);

/// Lo que viene justo antes del concepto (saltando artículos): «en», «de»…
String? _antesDe(List<TokenVoz> tokens, int primero) {
  var j = primero - 1;
  while (j >= 0 && articulos.contains(tokens[j].n)) {
    j--;
  }
  return j >= 0 ? tokens[j].n : null;
}

/// Un borrador **sin monto** (la frase tenía verbo pero no cantidad): se
/// pregunta «¿De cuánto fue?».
List<BorradorMovimiento> borradorSinMonto({
  required List<TokenVoz> tokens,
  required ContextoDeVoz ctx,
  required TipoBorrador tipo,
  required List<Referencia> refs,
  required List<FechaEncontrada> fechas,
  required Set<int> consumidos,
}) {
  final t = normalizadosDe(tokens);
  final concepto = [
    for (var i = 0; i < t.length; i++)
      if (!consumidos.contains(i) &&
          !separadores.contains(t[i]) &&
          !palabrasDeRelleno.contains(t[i]) &&
          !verbosDeGasto.contains(t[i]) &&
          !verbosDeIngreso.contains(t[i]))
        i,
  ];
  final seg = Segmentacion(
    segmentos: const [],
    esTicket: false,
    conceptoAntes: false,
    encabezado: const [],
    inicios: const [],
    fines: const [],
  );
  return [
    _armar(
      tokens: tokens,
      ctx: ctx,
      tipo: tipo,
      refs: refs,
      fechas: fechas,
      seg: seg,
      segmento: null,
      concepto: concepto,
      monto: const CampoVoz<int>.faltante(),
      grupoId: null,
      comercioDeTicket: const CampoVoz<String>.vacio(),
    ),
  ];
}

/// Un borrador por segmento. Si la frase es un ticket, todos comparten
/// `grupoId`, cuenta, fecha y comercio.
List<BorradorMovimiento> extraerBorradores({
  required List<TokenVoz> tokens,
  required ContextoDeVoz ctx,
  required TipoBorrador tipo,
  required Segmentacion seg,
  required List<Referencia> refs,
  required List<FechaEncontrada> fechas,
}) {
  final grupoId = seg.esTicket && seg.segmentos.length >= 2
      ? ctx.nuevoId()
      : null;
  var comercioDeTicket = const CampoVoz<String>.vacio();
  if (grupoId != null &&
      seg.encabezado.isNotEmpty &&
      tipo == TipoBorrador.gasto) {
    final tras = _antesDe(tokens, seg.encabezado.first);
    comercioDeTicket = resolverConcepto(
      tokens,
      seg.encabezado,
      ctx,
      tras: tras,
    ).comercio;
  }
  return [
    for (final s in seg.segmentos)
      _armar(
        tokens: tokens,
        ctx: ctx,
        tipo: tipo,
        refs: refs,
        fechas: fechas,
        seg: seg,
        segmento: s,
        concepto: s.concepto,
        monto: CampoVoz<int>(
          valor: s.monto.centavos,
          confianza: s.monto.confianza,
          alternativas: s.monto.alternativas,
          posicion: s.monto.rango,
        ),
        grupoId: grupoId,
        comercioDeTicket: comercioDeTicket,
      ),
  ];
}

BorradorMovimiento _armar({
  required List<TokenVoz> tokens,
  required ContextoDeVoz ctx,
  required TipoBorrador tipo,
  required List<Referencia> refs,
  required List<FechaEncontrada> fechas,
  required Segmentacion seg,
  required Segmento? segmento,
  required List<int> concepto,
  required CampoVoz<int> monto,
  required String? grupoId,
  required CampoVoz<String> comercioDeTicket,
}) {
  final i = segmento?.indice;
  Referencia? ref(TipoReferencia tp) =>
      _referencia(refs, tp, seg, i) ?? _referencia(refs, tp, seg, null);

  // Cuenta.
  CampoVoz<String> cuenta;
  final rc = ref(TipoReferencia.cuenta);
  if (rc != null && rc.ids.length == 1) {
    cuenta = CampoVoz<String>(
      valor: rc.ids.first,
      confianza: rc.confianza,
      posicion: rc.contenido,
    );
  } else if (rc != null && rc.ids.length > 1) {
    cuenta = CampoVoz<String>(
      confianza: Confianza.dudosa,
      alternativas: rc.ids,
      posicion: rc.contenido,
    );
  } else {
    final ultima = ctx.ultimaCuentaId;
    final valida = [for (final c in cuentasElegibles(ctx, tipo)) c.id];
    cuenta = ultima != null && valida.contains(ultima)
        ? CampoVoz<String>(valor: ultima, confianza: Confianza.probable)
        : const CampoVoz<String>.faltante();
  }

  // Fecha.
  final fe = _fecha(fechas, seg, i) ?? _fecha(fechas, seg, null);
  final fecha = fe?.campo ?? CampoVoz<Fecha>(valor: ctx.hoy);

  // Quién pagó y para quién.
  CampoVoz<String> realizadoPor;
  final rq = ref(TipoReferencia.quienPago);
  if (rq == null) {
    realizadoPor = CampoVoz<String>(valor: ctx.personaId);
  } else if (rq.ids.isNotEmpty) {
    realizadoPor = CampoVoz<String>(
      valor: rq.ids.first,
      posicion: rq.contenido,
    );
  } else {
    realizadoPor = CampoVoz<String>(
      confianza: Confianza.faltante,
      posicion: rq.contenido,
    );
  }
  final rp = ref(TipoReferencia.paraQuien);
  final paraQuien = rp == null || rp.ids.isEmpty
      ? const CampoVoz<String>.vacio()
      : CampoVoz<String>(valor: rp.ids.first, posicion: rp.contenido);

  // Concepto: categoría y comercio (solo en los gastos).
  var categoria = const CampoVoz<String>.vacio();
  var comercio = const CampoVoz<String>.vacio();
  if (tipo == TipoBorrador.gasto) {
    if (concepto.isEmpty) {
      categoria = const CampoVoz<String>.faltante();
    } else {
      final r = resolverConcepto(
        tokens,
        concepto,
        ctx,
        tras: _antesDe(tokens, concepto.first),
        dudoso: segmento?.conceptoDeLadoOpuesto ?? false,
      );
      categoria = r.categoria;
      comercio = r.comercio;
    }
    if (comercioDeTicket.valor != null) comercio = comercioDeTicket;
  }

  return revalidar(
    BorradorMovimiento(
      id: ctx.nuevoId(),
      tipo: tipo,
      monto: monto,
      categoria: categoria,
      cuenta: cuenta,
      fecha: fecha,
      realizadoPor: realizadoPor,
      comercio: comercio,
      paraQuien: paraQuien,
      grupoId: grupoId,
    ),
    ctx,
  );
}
