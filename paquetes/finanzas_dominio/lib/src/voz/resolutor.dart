/// Resolutor: pasa lo dicho a ids reales del hogar (spec fase-8 registro por
/// voz, 4.4 y 6.1). Cuenta de origen, quién pagó, para quién, categoría y
/// comercio, siempre contra lo que la persona **puede usar para escribir**.
///
/// Usa [normalizarTexto] (vía el tokenizador). Ninguna función conserva el
/// texto: trabajan sobre palabras y devuelven ids y posiciones.
library;

import '../categorias.dart';
import '../fecha.dart';
import '../libro.dart';
import '../libros.dart';
import 'alias.dart';
import 'contexto_de_voz.dart';
import 'lexico.dart';
import 'modelos_voz.dart';
import 'tokens_voz.dart';

/// De qué trata una referencia hallada en la frase.
enum TipoReferencia { cuenta, quienPago, paraQuien }

/// Una referencia a una cuenta o persona, ya resuelta contra el contexto.
class Referencia {
  const Referencia({
    required this.tipo,
    required this.rango,
    required this.contenido,
    required this.ids,
    required this.confianza,
  });

  final TipoReferencia tipo;

  /// Todas las palabras que consume (con la preposición o el verbo).
  final RangoTokens rango;

  /// Solo la expresión (para aprender el apodo).
  final RangoTokens contenido;

  /// Los candidatos: uno es seguro; varios, dudoso; ninguno, desconocido.
  final List<String> ids;
  final Confianza confianza;

  @override
  String toString() => 'Referencia(${tipo.name})';
}

List<String> _sinArticulos(List<String> p) {
  var i = 0;
  while (i < p.length - 1 && articulos.contains(p[i])) {
    i++;
  }
  return p.sublist(i);
}

List<String> _sinRelleno(List<String> p) => [
  for (final w in p)
    if (w != 'de' && w != 'del' && !articulos.contains(w)) w,
];

bool _mismas(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

List<String> _palabras(String texto) => [
  for (final t in tokenizarVoz(texto)) t.n,
];

class _CoincidenciaDeCuenta {
  const _CoincidenciaDeCuenta(this.ids, this.fin, this.confianza);
  final List<String> ids;
  final int fin;
  final Confianza confianza;
}

/// Busca una cuenta desde [inicio] (tras saltar artículos y «cuenta» o
/// «tarjeta»), con la expresión más larga posible. Prioridad: apodo exacto,
/// nombre exacto, nombre que contiene todas las palabras dichas.
_CoincidenciaDeCuenta? _buscarCuenta(
  List<String> t,
  int inicio,
  List<Cuenta> candidatas,
  ContextoDeVoz ctx,
) {
  final alias = ctx.diccionario.de(TipoApodo.cuenta, ctx.idsDeLibros);
  final idsCandidatas = {for (final c in candidatas) c.id};
  final nombres = {
    for (final c in candidatas) c.id: _sinRelleno(_palabras(c.nombre)),
  };
  final starts = <int>{};
  var s = inicio;
  while (s < t.length && articulos.contains(t[s])) {
    s++;
  }
  starts.add(s);
  var s2 = s;
  while (s2 < t.length &&
      (palabrasDeCuenta.contains(t[s2]) || articulos.contains(t[s2]))) {
    s2++;
  }
  starts.add(s2);
  for (final start in starts) {
    for (var largo = 4; largo >= 1; largo--) {
      final fin = start + largo;
      if (fin > t.length) continue;
      final span = t.sublist(start, fin);
      if (span.any((w) => separadores.contains(w) || w == ':')) continue;
      final dicho = _sinRelleno(span);
      if (dicho.isEmpty) continue;
      // 1. Apodo exacto.
      final porApodo = <String>{
        for (final a in alias)
          if (idsCandidatas.contains(a.destinoId) &&
              _mismas(_sinRelleno(_palabras(a.alias)), dicho))
            a.destinoId,
      };
      if (porApodo.isNotEmpty) {
        return _CoincidenciaDeCuenta(
          porApodo.toList(),
          fin,
          porApodo.length == 1 ? Confianza.segura : Confianza.dudosa,
        );
      }
      // 2. Nombre exacto.
      final exactas = [
        for (final c in candidatas)
          if (_mismas(nombres[c.id]!, dicho)) c.id,
      ];
      if (exactas.isNotEmpty) {
        return _CoincidenciaDeCuenta(
          exactas,
          fin,
          exactas.length == 1 ? Confianza.segura : Confianza.dudosa,
        );
      }
      // 3. Todas las palabras dichas están en el nombre.
      final contienen = [
        for (final c in candidatas)
          if (dicho.every(nombres[c.id]!.contains)) c.id,
      ];
      if (contienen.isNotEmpty) {
        return _CoincidenciaDeCuenta(
          contienen,
          fin,
          contienen.length == 1 ? Confianza.segura : Confianza.dudosa,
        );
      }
    }
  }
  return null;
}

/// Una cuenta dicha en la frase (para depósitos, retiros, transferencias y
/// pagos de tarjeta): busca desde [inicio] entre [candidatas] con la expresión
/// más larga posible. `null` si no hay. Mismo criterio que el gasto: apodo,
/// nombre exacto y nombre que contiene lo dicho.
({List<String> ids, int fin, Confianza confianza})? buscarCuentaDicha(
  List<String> t,
  int inicio,
  List<Cuenta> candidatas,
  ContextoDeVoz ctx,
) {
  final c = _buscarCuenta(t, inicio, candidatas, ctx);
  return c == null ? null : (ids: c.ids, fin: c.fin, confianza: c.confianza);
}

/// Las cuentas que valen según el tipo de movimiento: un ingreso extra no entra
/// a una tarjeta de crédito.
List<Cuenta> cuentasElegibles(ContextoDeVoz ctx, TipoBorrador tipo) => [
  for (final c in ctx.cuentasPagables)
    if (tipo == TipoBorrador.gasto || c.tipo != TipoCuenta.tarjeta) c,
];

class _CoincidenciaDePersona {
  const _CoincidenciaDePersona(this.id, this.fin);
  final String id;
  final int fin;
}

_CoincidenciaDePersona? _buscarPersona(
  List<String> t,
  int inicio,
  ContextoDeVoz ctx, {
  required bool aceptarNombres,
}) {
  final alias = ctx.diccionario.de(TipoApodo.persona, ctx.idsDeLibros);
  var s = inicio;
  while (s < t.length &&
      articulos.contains(t[s]) &&
      !_esAliasConArticulo(t, s, alias)) {
    s++;
  }
  for (var largo = 3; largo >= 1; largo--) {
    final fin = s + largo;
    if (fin > t.length) continue;
    final span = t.sublist(s, fin);
    final dicho = _sinArticulos(span);
    for (final a in alias) {
      if (ctx.persona(a.destinoId) != null &&
          _mismas(_sinArticulos(_palabras(a.alias)), dicho)) {
        return _CoincidenciaDePersona(a.destinoId, fin);
      }
    }
    if (!aceptarNombres) continue;
    for (final p in ctx.personas) {
      final nombre = _palabras(p.nombre);
      if (nombre.isEmpty) continue;
      if (_mismas(nombre, dicho) ||
          (dicho.length == 1 && nombre.first == dicho.first)) {
        return _CoincidenciaDePersona(p.id, fin);
      }
    }
  }
  return null;
}

bool _esAliasConArticulo(List<String> t, int s, List<Apodo> alias) {
  for (final a in alias) {
    final p = _palabras(a.alias);
    if (p.isNotEmpty &&
        articulos.contains(p.first) &&
        s + p.length <= t.length) {
      var igual = true;
      for (var i = 0; i < p.length; i++) {
        if (t[s + i] != p[i]) igual = false;
      }
      if (igual) return true;
    }
  }
  return false;
}

/// Todas las referencias de la frase (cuenta, quién pagó, para quién), en
/// orden de aparición. [tipo] decide qué cuentas valen.
List<Referencia> localizarReferencias(
  List<TokenVoz> tokens,
  ContextoDeVoz ctx,
  TipoBorrador tipo,
) {
  final t = normalizadosDe(tokens);
  final candidatas = cuentasElegibles(ctx, tipo);
  final refs = <Referencia>[];
  final usado = <int>{};
  bool libre(int a, int b) {
    for (var i = a; i < b; i++) {
      if (usado.contains(i)) return false;
    }
    return true;
  }

  void tomar(Referencia r) {
    refs.add(r);
    for (var i = r.rango.inicio; i < r.rango.fin; i++) {
      usado.add(i);
    }
  }

  for (var m = 0; m < t.length; m++) {
    if (usado.contains(m)) continue;
    final w = t[m];
    // «pagó Alex», «pagó Roberto»
    if (w == 'pago' && m + 1 < t.length) {
      final p = _buscarPersona(t, m + 1, ctx, aceptarNombres: true);
      if (p != null && libre(m, p.fin)) {
        tomar(
          Referencia(
            tipo: TipoReferencia.quienPago,
            rango: RangoTokens(m, p.fin),
            contenido: RangoTokens(m + 1, p.fin),
            ids: [p.id],
            confianza: Confianza.segura,
          ),
        );
        continue;
      }
      // Un nombre propio que no es del hogar: se pregunta «¿Quién pagó?».
      final o = tokens[m + 1].o;
      if (p == null &&
          o.isNotEmpty &&
          o[0] != o[0].toLowerCase() &&
          !RegExp(r'\d').hasMatch(o) &&
          libre(m, m + 2)) {
        tomar(
          Referencia(
            tipo: TipoReferencia.quienPago,
            rango: RangoTokens(m, m + 2),
            contenido: RangoTokens(m + 1, m + 2),
            ids: const [],
            confianza: Confianza.faltante,
          ),
        );
        continue;
      }
    }
    if ((w == 'para' || w == 'de' || w == 'del') && m + 1 < t.length) {
      final p = _buscarPersona(t, m + 1, ctx, aceptarNombres: w == 'para');
      if (p != null && libre(m, p.fin)) {
        tomar(
          Referencia(
            tipo: TipoReferencia.paraQuien,
            rango: RangoTokens(m, p.fin),
            contenido: RangoTokens(m + 1, p.fin),
            ids: [p.id],
            confianza: Confianza.segura,
          ),
        );
        continue;
      }
    }
    if (marcadoresDeCuenta.contains(w) && m + 1 < t.length) {
      final c = _buscarCuenta(t, m + 1, candidatas, ctx);
      if (c != null && libre(m, c.fin)) {
        tomar(
          Referencia(
            tipo: TipoReferencia.cuenta,
            rango: RangoTokens(m, c.fin),
            contenido: RangoTokens(m + 1, c.fin),
            ids: c.ids,
            confianza: c.confianza,
          ),
        );
      }
    }
  }
  return refs;
}

/// Resuelve una cuenta en una **respuesta corta** («con la Nu», «efectivo»,
/// «la azul»): con o sin preposición, solo entre [candidatas].
({List<String> ids, Confianza confianza, RangoTokens posicion})?
resolverCuentaEnRespuesta(
  List<TokenVoz> tokens,
  ContextoDeVoz ctx,
  List<Cuenta> candidatas,
) {
  final t = normalizadosDe(tokens);
  for (var i = 0; i < t.length; i++) {
    final desde = marcadoresDeCuenta.contains(t[i]) ? i + 1 : i;
    final c = _buscarCuenta(t, desde, candidatas, ctx);
    if (c != null) {
      return (
        ids: c.ids,
        confianza: c.confianza,
        posicion: RangoTokens(desde, c.fin),
      );
    }
    if (desde != i) continue;
  }
  return null;
}

/// Lo que salió de interpretar el concepto de un movimiento.
class ResolucionDeConcepto {
  const ResolucionDeConcepto({
    this.categoria = const CampoVoz<String>.faltante(),
    this.comercio = const CampoVoz<String>.vacio(),
  });

  final CampoVoz<String> categoria;
  final CampoVoz<String> comercio;
}

String? _subcategoria(ContextoDeVoz ctx, String raiz, String sub) {
  final r = ctx.categorias.buscar(raiz);
  if (r == null || !r.visible) return null;
  for (final h in ctx.categorias.hijas(r.id)) {
    if (!h.visible) continue;
    if (normalizarNombre(h.nombre).startsWith(sub)) return h.id;
  }
  return null;
}

/// Mapa nombre normalizado → ids de las categorías visibles con ese nombre.
Map<String, List<String>> _nombresDeCategorias(ContextoDeVoz ctx) {
  final m = <String, List<String>>{};
  for (final c in ctx.categorias.todas) {
    if (!c.visible) continue;
    m.putIfAbsent(normalizarNombre(c.nombre), () => []).add(c.id);
  }
  return m;
}

/// Interpreta las palabras del concepto ([indices] de [tokens], en orden):
/// apodo del hogar, comercio ya visto, nombre de una categoría y sinónimos.
///
/// [tras] es lo que está justo antes del concepto («en»): un lugar que no es
/// categoría ni comercio conocido se propone como comercio (ámbar).
ResolucionDeConcepto resolverConcepto(
  List<TokenVoz> tokens,
  List<int> indices,
  ContextoDeVoz ctx, {
  String? tras,
  bool dudoso = false,
}) {
  if (indices.isEmpty) return const ResolucionDeConcepto();
  final c = [for (final i in indices) tokens[i].n];
  final pos = RangoTokens(indices.first, indices.last + 1);
  final visibles = ctx.idsDeLibros;
  final porId = {
    for (final k in ctx.categorias.todas)
      if (k.visible) k.id: k,
  };

  // Subexpresiones contiguas (de más larga a más corta).
  Iterable<List<String>> spans() sync* {
    for (var largo = c.length < 4 ? c.length : 4; largo >= 1; largo--) {
      for (var i = 0; i + largo <= c.length; i++) {
        yield c.sublist(i, i + largo);
      }
    }
  }

  // Comercio ya visto o con apodo.
  String? comercio;
  String? categoriaDelComercio;
  for (final v in ctx.comerciosVistos) {
    final nombre = _palabras(v.nombre);
    if (nombre.isEmpty) continue;
    if (spans().any((s) => _mismas(_sinArticulos(s), _sinArticulos(nombre)))) {
      comercio = v.nombre;
      categoriaDelComercio = v.categoriaId;
      break;
    }
  }
  if (comercio == null) {
    for (final a in ctx.diccionario.de(TipoApodo.comercio, visibles)) {
      final alias = _palabras(a.alias);
      if (spans().any((s) => _mismas(_sinArticulos(s), _sinArticulos(alias)))) {
        for (final v in ctx.comerciosVistos) {
          if (normalizarNombre(v.nombre) == normalizarNombre(a.destinoId)) {
            comercio = v.nombre;
            categoriaDelComercio = v.categoriaId;
          }
        }
        comercio ??= a.destinoId;
        break;
      }
    }
  }

  // Apodo de categoría (gana sobre lo demás).
  final porApodo = <String>{};
  for (final a in ctx.diccionario.de(TipoApodo.categoria, visibles)) {
    final alias = _palabras(a.alias);
    if (porId.containsKey(a.destinoId) &&
        spans().any((s) => _mismas(_sinArticulos(s), _sinArticulos(alias)))) {
      porApodo.add(a.destinoId);
    }
  }
  final candidatas = <String>{...porApodo};
  if (candidatas.isEmpty) {
    // Nombre exacto de una categoría del árbol.
    final nombres = _nombresDeCategorias(ctx);
    for (final s in spans()) {
      final clave = _sinArticulos(s).join(' ');
      final ids = nombres[clave];
      if (ids != null) candidatas.addAll(ids);
    }
    // Sinónimos base.
    for (final w in c) {
      for (final f in formasDeBusqueda(w)) {
        final par = sinonimosDeCategoria[f];
        if (par == null) continue;
        final id = _subcategoria(ctx, par.$1, par.$2);
        if (id != null) {
          candidatas.add(id);
          break;
        }
      }
    }
  }
  // Una categoría y su propia descendiente cuentan como una (la más específica).
  final especificas = {
    for (final id in candidatas)
      if (!candidatas.any(
        (otra) =>
            otra != id && ctx.categorias.conDescendientes(id).contains(otra),
      ))
        id,
  };

  CampoVoz<String> categoria;
  if (especificas.length == 1) {
    categoria = CampoVoz<String>(
      valor: especificas.first,
      confianza: dudoso ? Confianza.dudosa : Confianza.segura,
      posicion: pos,
    );
  } else if (especificas.length > 1) {
    categoria = CampoVoz<String>(
      confianza: Confianza.dudosa,
      alternativas: especificas.take(5).toList(),
      posicion: pos,
    );
  } else if (categoriaDelComercio != null &&
      porId.containsKey(categoriaDelComercio)) {
    categoria = CampoVoz<String>(
      valor: categoriaDelComercio,
      confianza: Confianza.probable,
      posicion: pos,
    );
  } else {
    categoria = CampoVoz<String>(confianza: Confianza.faltante, posicion: pos);
  }

  CampoVoz<String> campoComercio = const CampoVoz<String>.vacio();
  if (comercio != null) {
    campoComercio = CampoVoz<String>(
      valor: comercio,
      confianza: Confianza.segura,
      posicion: pos,
    );
  } else if (tras == 'en' && especificas.isEmpty) {
    // «en Soriana»: un lugar que no es categoría ni comercio conocido.
    final nombre = [for (final i in indices) tokens[i].o].join(' ').trim();
    if (nombre.isNotEmpty) {
      campoComercio = CampoVoz<String>(
        valor: nombre.length > 80 ? nombre.substring(0, 80) : nombre,
        confianza: Confianza.probable,
        posicion: pos,
      );
    }
  }
  return ResolucionDeConcepto(categoria: categoria, comercio: campoComercio);
}

/// Resuelve una categoría en una **respuesta corta** («gasolina», «la
/// primera», «por clasificar»): `null` si no se entiende.
CampoVoz<String>? resolverCategoriaEnRespuesta(
  List<TokenVoz> tokens,
  ContextoDeVoz ctx,
) {
  final indices = [
    for (var i = 0; i < tokens.length; i++)
      if (!palabrasDeRelleno.contains(tokens[i].n)) i,
  ];
  final r = resolverConcepto(tokens, indices, ctx);
  return r.categoria.valor != null ? r.categoria : null;
}

/// Revalida un borrador contra el contexto: el libro sale de la cuenta, quien
/// pagó debe ser miembro de ese libro y el libro representado pide motivo.
BorradorMovimiento revalidar(BorradorMovimiento b, ContextoDeVoz ctx) {
  // Libro.
  CampoVoz<String> libro;
  final cuenta = ctx.cuenta(b.cuenta.valor);
  if (cuenta != null && !b.cuenta.pideRespuesta) {
    libro = CampoVoz<String>(
      valor: cuenta.libroId,
      confianza: b.cuenta.confianza == Confianza.segura
          ? Confianza.segura
          : Confianza.probable,
    );
  } else if (ctx.libros.length == 1) {
    libro = CampoVoz<String>(
      valor: ctx.libros.first.id,
      confianza: Confianza.probable,
    );
  } else if (b.libro.valor != null && ctx.libro(b.libro.valor) != null) {
    libro = b.libro;
  } else {
    libro = const CampoVoz<String>.faltante();
  }
  // Quién pagó: debe ser miembro del libro.
  var quien = b.realizadoPor;
  final libroId = libro.valor;
  if (libroId != null) {
    final miembros = [for (final p in ctx.miembrosDe(libroId)) p.id];
    if (quien.valor != null) {
      quien = ctx.esMiembro(libroId, quien.valor!)
          ? CampoVoz<String>(
              valor: quien.valor,
              confianza: quien.confianza == Confianza.dudosa
                  ? Confianza.segura
                  : quien.confianza,
              posicion: quien.posicion,
            )
          : CampoVoz<String>(
              valor: quien.valor,
              confianza: Confianza.dudosa,
              alternativas: miembros,
              posicion: quien.posicion,
            );
    } else {
      quien = CampoVoz<String>(
        confianza: Confianza.faltante,
        alternativas: miembros,
        posicion: quien.posicion,
      );
    }
  }
  // Motivo: obligatorio en el libro representado.
  var motivo = b.motivo;
  final representado = ctx.libro(libroId)?.tipo == TipoLibro.representado;
  if (representado && motivo.valor == null) {
    motivo = const CampoVoz<String>.faltante();
  } else if (!representado) {
    motivo = const CampoVoz<String>.vacio();
  }
  return b.copiar(libro: libro, realizadoPor: quien, motivo: motivo);
}

/// La fecha que usa el resolutor cuando no se dijo ninguna.
CampoVoz<Fecha> fechaPorOmision(ContextoDeVoz ctx) =>
    CampoVoz<Fecha>(valor: ctx.hoy);
