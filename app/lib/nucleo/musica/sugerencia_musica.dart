/// La **sugerencia por actividad** y el orden de las listas: funciones **puras y
/// deterministas** (mismas entradas, mismas salidas; sin reloj, sin azar, sin
/// red, sin historial y sin IA), probadas con tablas de ejemplos (spec
/// `fase-8-musica.md` 4.3 y 4.4, PM-03; CA-M-05 y CA-M-06).
///
/// **Regla de la lista sugerida.** Entre las listas que **incluyen** la actividad
/// del módulo (una lista puede servir a varias, decisión del dueño del
/// 8/dic/2026), la de **menor `orden`**; el empate lo decide el **nombre** (sin
/// distinguir mayúsculas) y, si aún empatan, el `id`, para que el resultado
/// nunca dependa del orden en que llegaron. **Si no hay ninguna de esa
/// actividad, no hay sugerida: nunca se cae en una lista de otra actividad**
/// (sería una sorpresa). Tampoco mira la hora, lo que se escuchó ni el
/// contexto: eso no existe.
library;

import '../cola/contrato_musica.dart';
import 'actividades_musica.dart';
import 'contrato_musica.dart';

/// Compara dos listas: `orden`, luego nombre (sin mayúsculas), luego nombre
/// exacto y por último `id`. Total y estable.
int compararListasDeMusica(ListaDeMusica a, ListaDeMusica b) {
  final porOrden = a.orden.compareTo(b.orden);
  if (porOrden != 0) return porOrden;
  final porNombre = a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase());
  if (porNombre != 0) return porNombre;
  final exacto = a.nombre.compareTo(b.nombre);
  if (exacto != 0) return exacto;
  return a.id.compareTo(b.id);
}

/// Las listas ordenadas (`orden`, nombre, id), sin tocar las originales.
List<ListaDeMusica> ordenarListasDeMusica(Iterable<ListaDeMusica> listas) =>
    [...listas]..sort(compararListasDeMusica);

/// Las listas de [actividad] (las que la **incluyen**), en su orden.
List<ListaDeMusica> listasDeActividad(
  Iterable<ListaDeMusica> listas,
  ActividadDeMusica actividad,
) => ordenarListasDeMusica(listas.where((l) => l.sirveA(actividad)));

/// La lista sugerida para [actividad], o `null` si ninguna la incluye. Ver la
/// regla arriba. No depende del orden de [listas].
ListaDeMusica? listaSugeridaPara(
  Iterable<ListaDeMusica> listas,
  ActividadDeMusica actividad,
) {
  ListaDeMusica? mejor;
  for (final l in listas) {
    if (!l.sirveA(actividad)) continue;
    if (mejor == null || compararListasDeMusica(l, mejor) < 0) mejor = l;
  }
  return mejor;
}

/// Las listas agrupadas por actividad, para la pantalla Música: cada actividad
/// con **sus** listas en su orden. Una lista de varias actividades aparece en
/// cada grupo. Las actividades sin listas no aparecen. Las claves siguen el
/// orden de [ActividadDeMusica].
Map<ActividadDeMusica, List<ListaDeMusica>> agruparListasPorActividad(
  Iterable<ListaDeMusica> listas,
) {
  final salida = <ActividadDeMusica, List<ListaDeMusica>>{};
  for (final a in ActividadDeMusica.values) {
    final delGrupo = listasDeActividad(listas, a);
    if (delGrupo.isNotEmpty) salida[a] = delGrupo;
  }
  return salida;
}

/// El `orden` que toma una lista **nueva** cuya actividad principal es
/// [principal]: el siguiente de esa actividad (máximo + 1), sin pasar de 20. Con
/// 20 listas ya en la actividad lanza [MusicaActividadLlena].
int siguienteOrdenDeMusica(
  Iterable<ListaDeMusica> listas,
  ActividadDeMusica principal,
) {
  final deLaActividad = listas.where((l) => l.sirveA(principal)).toList();
  if (deLaActividad.length >= maximoListasPorActividad) {
    throw MusicaActividadLlena(principal);
  }
  var maximo = 0;
  for (final l in deLaActividad) {
    if (l.orden > maximo) maximo = l.orden;
  }
  final siguiente = maximo + 1;
  return siguiente > ordenMaximoDeMusica ? ordenMaximoDeMusica : siguiente;
}

/// El `orden` que toma una lista **nueva** que sirve a [actividades]: queda
/// **al final en cada una** (el mayor de [siguienteOrdenDeMusica] de cada
/// actividad), para que agregar una lista de varias actividades no pase por
/// delante de la primera de ninguna de las otras (el servidor guarda un solo
/// `orden` por fila). Con 20 listas ya en alguna de las actividades lanza
/// [MusicaActividadLlena].
int siguienteOrdenParaActividades(
  Iterable<ListaDeMusica> listas,
  Iterable<ActividadDeMusica> actividades,
) {
  var siguiente = ordenMinimoDeMusica;
  for (final a in actividades) {
    final o = siguienteOrdenDeMusica(listas, a);
    if (o > siguiente) siguiente = o;
  }
  return siguiente;
}

/// «Poner primero»: el `orden` que toma cada lista de [actividad] cuando [id]
/// pasa al lugar 1; las demás se recorren en su orden actual (2, 3…, sin pasar
/// de 20). Devuelve solo las que **cambian** (id → nuevo orden). Vacío si [id]
/// no incluye la actividad o ya está primero y todo está en su sitio.
Map<String, int> ordenesAlPonerPrimero(
  Iterable<ListaDeMusica> listas,
  String id,
  ActividadDeMusica actividad,
) {
  final del = listasDeActividad(listas, actividad);
  final elegida = del.where((l) => l.id == id).toList();
  if (elegida.isEmpty) return const {};
  final secuencia = [elegida.single, ...del.where((l) => l.id != id)];
  final cambios = <String, int>{};
  for (var i = 0; i < secuencia.length; i++) {
    final nuevo = i + 1 > ordenMaximoDeMusica ? ordenMaximoDeMusica : i + 1;
    if (secuencia[i].orden != nuevo) cambios[secuencia[i].id] = nuevo;
  }
  return cambios;
}
