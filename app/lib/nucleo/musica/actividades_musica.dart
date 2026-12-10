/// Las diez actividades de la música (spec `fase-8-musica.md` 4.1, PM-02;
/// decisión del dueño del 8/dic/2026: «las diez son las del dueño», «leer
/// incluye libros»).
///
/// **Neutral:** no importa Hábitos ni la bicicleta, para que Alimentación, la
/// lectura, la oración, el gimnasio y la bici pidan «la música de esta
/// actividad» sin depender de quien la guarda (C-M7, PM-06). Los ids son
/// **exactamente** los que acepta el servidor (migración
/// `20261158000000_habitos_musica_actividades.sql`): las cinco de antes
/// conservan el suyo y `devocional` sigue siendo el id de «orar».
library;

import 'dart:convert';

/// Para qué usa la persona una lista de música.
enum ActividadDeMusica {
  bicicleta('bicicleta', 'Bicicleta'),
  fuerza('fuerza', 'Gimnasio · fuerza (A, B y C)'),
  regenerativo('regenerativo', 'Gimnasio · regenerativo'),
  traslado('traslado', 'Traslado'),

  /// «Orar o devocional»: conserva su id para no migrar nada.
  devocional('devocional', 'Orar y devocional'),
  cocinar('cocinar', 'Cocinar'),

  /// La Biblia y también los libros (decisión del dueño, 8/dic/2026).
  leer('leer', 'Leer'),
  trabajar('trabajar', 'Trabajar'),
  descansar('descansar', 'Descansar y calma'),

  /// Las personalizadas («Limpiar la casa»): no hay sugerencia automática para
  /// ellas, porque ninguna pantalla las dispara (se abren desde Música).
  otra('otra', 'Otras');

  const ActividadDeMusica(this.id, this.texto);

  /// El valor que guarda y valida el servidor.
  final String id;

  /// Cómo se llama en la interfaz (español de México).
  final String texto;

  /// La actividad con ese [id], o `null` si no es una de las diez (se distingue
  /// mayúscula de minúscula: `Cocinar` no es `cocinar`).
  static ActividadDeMusica? porId(String? id) {
    if (id == null) return null;
    for (final a in values) {
      if (a.id == id) return a;
    }
    return null;
  }

  /// Los ids de las diez, en orden.
  static List<String> get ids => [for (final a in values) a.id];
}

/// Las actividades de la lista de una fila local o del servidor, en su orden.
///
/// [json] es el arreglo JSON de la columna local `actividades` (o `null`/vacío en
/// las filas de antes de la versión 7); si no se puede leer o trae algo fuera de
/// las diez, se deriva **solo** de [principal] (`actividad`): nunca se adivina
/// otra actividad.
List<ActividadDeMusica> actividadesDeFila(
  String? json,
  String principal,
) {
  final unica = ActividadDeMusica.porId(principal);
  final lista = decodificarActividades(json);
  if (lista != null && lista.isNotEmpty && lista.first.id == principal) {
    return lista;
  }
  return unica == null ? const [] : [unica];
}

/// Lee un arreglo JSON de ids (`["cocinar","leer"]`). `null` si no es un arreglo
/// de ids válidos y sin repetir.
List<ActividadDeMusica>? decodificarActividades(String? json) {
  if (json == null || json.isEmpty) return null;
  final Object? valor;
  try {
    valor = jsonDecode(json);
  } catch (_) {
    return null;
  }
  if (valor is! List) return null;
  final salida = <ActividadDeMusica>[];
  for (final v in valor) {
    final a = v is String ? ActividadDeMusica.porId(v) : null;
    if (a == null || salida.contains(a)) return null;
    salida.add(a);
  }
  return salida;
}

/// Escribe las actividades como arreglo JSON (`["cocinar","leer"]`).
String codificarActividades(Iterable<ActividadDeMusica> actividades) =>
    jsonEncode([for (final a in actividades) a.id]);
