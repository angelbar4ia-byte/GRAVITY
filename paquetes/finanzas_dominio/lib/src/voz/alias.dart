/// Apodos del hogar: qué se puede aprender y qué **nunca** (spec fase-8 registro
/// por voz, 4.7).
///
/// Un apodo es una palabra o expresión corta («pan», «la azul», «los niños»).
/// No se guarda el audio, la frase completa, montos, fechas ni nombres de
/// comercio dentro de una frase. Un candidato con dígitos, con más de 4 palabras
/// o de más de 40 caracteres se descarta y **no se aprende**.
library;

import 'fechas_habladas.dart';
import 'lexico.dart';
import 'modelos_voz.dart';
import 'numeros_hablados.dart';
import 'tokens_voz.dart';

/// Máximo de palabras de un apodo.
const int maximoDePalabrasDeApodo = 4;

/// Máximo de caracteres de un apodo.
const int maximoDeCaracteresDeApodo = 40;

final RegExp _soloLetras = RegExp(r'^[a-z]+$');
const Set<String> _prefijosQueSeQuitan = {
  'de',
  'del',
  'en',
  'con',
  'para',
  'por',
  'a',
};

bool _noEsApodo(String w) =>
    esPalabraDeNumero(w) ||
    esPalabraDeFecha(w) ||
    verbosDeGasto.contains(w) ||
    verbosDeIngreso.contains(w) ||
    verbosNoSoportados.contains(w) ||
    verbosDeAnular.contains(w) ||
    separadores.contains(w);

/// `true` si [alias] (ya normalizado) se puede guardar como apodo.
bool esApodoAprendible(String alias) {
  if (alias.isEmpty || alias.length > maximoDeCaracteresDeApodo) return false;
  if (RegExp(r'\d').hasMatch(alias)) return false; // sin dígitos
  final palabras = alias.split(' ');
  if (palabras.length > maximoDePalabrasDeApodo) return false;
  for (final p in palabras) {
    if (!_soloLetras.hasMatch(p) || _noEsApodo(p)) return false;
  }
  return true;
}

/// El apodo candidato que originó un campo: las palabras de [posicion] en
/// [texto], normalizadas. `null` si no hay posición, si lleva dígitos, números
/// en palabras, fechas, verbos, más de 4 palabras o más de 40 caracteres.
String? derivarAlias(String texto, RangoTokens? posicion) {
  if (posicion == null) return null;
  final t = tokenizarVoz(texto);
  if (posicion.inicio < 0 || posicion.fin > t.length || posicion.largo <= 0) {
    return null;
  }
  final palabras = [
    for (var i = posicion.inicio; i < posicion.fin; i++) t[i].n,
  ];
  while (palabras.isNotEmpty && _prefijosQueSeQuitan.contains(palabras.first)) {
    palabras.removeAt(0);
  }
  final alias = palabras.join(' ');
  return esApodoAprendible(alias) ? alias : null;
}

/// Qué campo corrigió la persona.
enum CampoCorregido { monto, fecha, categoria, cuenta, comercio, persona }

/// El apodo que se ofrece recordar tras una corrección (4.7): solo si cambió
/// un campo que enseña (categoría, cuenta, comercio o persona). Una corrección
/// de **monto** o **fecha** no enseña nada.
String? aliasPorCorreccion(
  String texto, {
  required CampoCorregido campo,
  required RangoTokens? posicion,
}) {
  if (campo == CampoCorregido.monto || campo == CampoCorregido.fecha) {
    return null;
  }
  return derivarAlias(texto, posicion);
}

/// Qué clase de cosa nombra un apodo.
enum TipoApodo { cuenta, categoria, persona, comercio }

/// Un apodo guardado. **Solo** estos campos (4.7): sin frase, sin montos.
class Apodo {
  const Apodo({
    required this.alias,
    required this.tipo,
    required this.destinoId,
    required this.libroId,
    this.veces = 1,
  });

  /// Normalizado (sin acentos, minúsculas).
  final String alias;
  final TipoApodo tipo;

  /// Id de la cuenta, categoría o persona; en un comercio, su nombre.
  final String destinoId;

  /// Los apodos de un libro privado no se ven en otro (D19).
  final String libroId;
  final int veces;

  @override
  String toString() => 'Apodo(${tipo.name})';
}

/// El diccionario del hogar: apodos → entidad. Inmutable; cada cambio devuelve
/// un diccionario nuevo.
class DiccionarioDelHogar {
  const DiccionarioDelHogar([this.apodos = const []]);

  const DiccionarioDelHogar.vacio() : apodos = const [];

  final List<Apodo> apodos;

  /// Los apodos de [tipo] que se ven desde [librosVisibles].
  List<Apodo> de(TipoApodo tipo, Set<String> librosVisibles) => [
    for (final a in apodos)
      if (a.tipo == tipo && librosVisibles.contains(a.libroId)) a,
  ];

  /// Aprende [aliasNormalizado]; si no se puede guardar (4.7) devuelve el
  /// diccionario sin cambios. Si ya existe, suma una vez.
  DiccionarioDelHogar aprender({
    required String aliasNormalizado,
    required TipoApodo tipo,
    required String destinoId,
    required String libroId,
  }) {
    if (!esApodoAprendible(aliasNormalizado)) return this;
    final lista = [...apodos];
    final i = lista.indexWhere(
      (a) =>
          a.alias == aliasNormalizado && a.tipo == tipo && a.libroId == libroId,
    );
    if (i >= 0) {
      final a = lista[i];
      lista[i] = Apodo(
        alias: a.alias,
        tipo: tipo,
        destinoId: destinoId,
        libroId: libroId,
        veces: a.veces + 1,
      );
    } else {
      lista.add(
        Apodo(
          alias: aliasNormalizado,
          tipo: tipo,
          destinoId: destinoId,
          libroId: libroId,
        ),
      );
    }
    return DiccionarioDelHogar(List.unmodifiable(lista));
  }

  /// Borra un apodo (efectivo y definitivo).
  DiccionarioDelHogar olvidar({
    required String aliasNormalizado,
    required TipoApodo tipo,
    required String libroId,
  }) => DiccionarioDelHogar(
    List.unmodifiable([
      for (final a in apodos)
        if (!(a.alias == aliasNormalizado &&
            a.tipo == tipo &&
            a.libroId == libroId))
          a,
    ]),
  );

  /// «Borrar todo lo aprendido».
  DiccionarioDelHogar borrarTodo() => const DiccionarioDelHogar.vacio();

  @override
  String toString() => 'DiccionarioDelHogar(${apodos.length})';
}

/// La nota «Para: Nombre» (hasta 40 caracteres, sin dígitos) mientras no exista
/// un campo propio (decisión del dueño, 11/dic/2026). `null` si el nombre lleva
/// dígitos o está vacío.
String? notaParaQuien(String nombre) {
  final limpio = nombre.trim();
  if (limpio.isEmpty || RegExp(r'\d').hasMatch(limpio)) return null;
  final nota = 'Para: $limpio';
  return nota.length <= 40 ? nota : nota.substring(0, 40).trimRight();
}
