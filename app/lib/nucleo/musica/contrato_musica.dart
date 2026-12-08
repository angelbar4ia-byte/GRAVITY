/// El **contrato neutral** de la música por actividad (spec `fase-8-musica.md`
/// 6.3, PM-06 y C-M7): lo que **cualquier módulo** (Alimentación, la lectura, la
/// oración, el gimnasio, la bici, el trabajo, el SOS) necesita para ofrecer un
/// botón «Música» **sin importar de Hábitos ni de la bicicleta**.
///
/// - [RepositorioMusica]: el **puerto**. Listas por actividad, guardar con
///   varias actividades, quitar, «poner primero» y la **sugerida** (la de menor
///   `orden` cuya lista incluye la actividad; si no hay, nada: nunca otra
///   actividad). Está atado a **una persona**: el proveedor da el de quien está
///   en pantalla, o [RepositorioMusicaNulo] (oculta el botón) si no hay Hábitos,
///   permiso o equipo que lo admita (cuidador, Hogar, cuenta maestra, tablet
///   pública).
/// - [ListaDeMusica]: una lista, con su servicio derivado del enlace.
/// - Errores con mensaje listo para la persona, sin culpa ([ErrorDeMusica]).
///
/// **Sin historial:** nada de aquí guarda qué lista se abrió ni cuándo; abrir
/// una lista no llama al repositorio (CA-M-09). **Sin IA y sin bocinas:** este
/// archivo no importa el cliente del asistente ni el puente de casa (CA-M-23 y
/// CA-M-25).
library;

import 'package:flutter/foundation.dart';

import 'actividades_musica.dart';
import 'enlaces_musica.dart';

/// Una lista de música de la persona: un enlace `https` de un servicio
/// permitido, con su nombre y las actividades a las que sirve.
@immutable
class ListaDeMusica {
  ListaDeMusica({
    required this.id,
    required this.nombre,
    required List<ActividadDeMusica> actividades,
    required this.enlace,
    required this.orden,
    this.app = 'otra',
    this.modificadoEn,
  }) : actividades = List.unmodifiable(actividades);

  final String id;
  final String nombre;

  /// Las actividades de la lista (1 a 10, sin repetir); la **primera** es la
  /// principal.
  final List<ActividadDeMusica> actividades;
  final String enlace;

  /// De 1 a 20; un solo valor por fila (el servidor no lo separa por
  /// actividad).
  final int orden;

  /// La columna `app` (`spotify`, `amazon_music` u `otra`).
  final String app;

  /// Cuándo se cambió en este equipo o en el servidor (UTC). `null` en una
  /// lista armada a mano.
  final DateTime? modificadoEn;

  /// La actividad principal (la primera).
  ActividadDeMusica get principal => actividades.first;

  /// ¿La lista sirve a [actividad]?
  bool sirveA(ActividadDeMusica actividad) => actividades.contains(actividad);

  /// El servicio derivado del enlace («Spotify», «Amazon Music»…); solo se
  /// muestra.
  ServicioDeMusica? get servicio => servicioDeEnlace(enlace);

  /// «Spotify», o `''` si el enlace no es de un servicio permitido.
  String get servicioTexto => servicio?.nombre ?? '';

  /// Una copia con otros campos.
  ListaDeMusica copiar({
    String? nombre,
    List<ActividadDeMusica>? actividades,
    String? enlace,
    int? orden,
    String? app,
    DateTime? modificadoEn,
  }) => ListaDeMusica(
    id: id,
    nombre: nombre ?? this.nombre,
    actividades: actividades ?? this.actividades,
    enlace: enlace ?? this.enlace,
    orden: orden ?? this.orden,
    app: app ?? this.app,
    modificadoEn: modificadoEn ?? this.modificadoEn,
  );

  @override
  bool operator ==(Object other) =>
      other is ListaDeMusica &&
      other.id == id &&
      other.nombre == nombre &&
      listEquals(other.actividades, actividades) &&
      other.enlace == enlace &&
      other.orden == orden;

  @override
  int get hashCode =>
      Object.hash(id, nombre, Object.hashAll(actividades), enlace, orden);

  @override
  String toString() => 'ListaDeMusica($id, $nombre, ${[
    for (final a in actividades) a.id,
  ]}, orden $orden)';
}

/// El puerto de la música por actividad, atado a **una persona**.
abstract interface class RepositorioMusica {
  /// `false` si este equipo o esta persona no tiene música (el botón no se
  /// muestra y nada se consulta): [RepositorioMusicaNulo].
  bool get disponible;

  /// Avisa (sin datos) cada vez que cambian las listas en este equipo: guardar,
  /// quitar, poner primero o traer lo del servidor. Para que el botón y la
  /// pantalla se refresquen.
  Stream<void> get cambios;

  /// Las listas de la persona, **ya ordenadas** (`orden`, nombre, id). Con
  /// [actividad], solo las que **incluyen** esa actividad.
  Future<List<ListaDeMusica>> listas({ActividadDeMusica? actividad});

  /// La lista sugerida para [actividad]: la de menor `orden` entre las que la
  /// incluyen (empate por nombre). **Si no hay ninguna, `null`: nunca otra
  /// actividad.**
  Future<ListaDeMusica?> sugerida(ActividadDeMusica actividad);

  /// Agrega (sin [id]) o cambia (con [id]) una lista. [actividades] es de 1 a
  /// 10, sin repetir; la primera es la principal. Limpia del enlace los
  /// parámetros de seguimiento (`si`, `utm_*`). Local primero y a la cola, con
  /// el mismo id al reintentar. Lanza un [ErrorDeMusica] **antes** de tocar el
  /// equipo o la cola si algo no cumple.
  Future<ListaDeMusica> guardar({
    String? id,
    required String nombre,
    required String enlace,
    required List<ActividadDeMusica> actividades,
  });

  /// Devuelve una lista que se acababa de quitar (el «Deshacer»): la misma fila
  /// (id y orden), otra vez en el equipo y en la cola. Cancela el borrado que
  /// aún esperaba en la cola, si lo hay.
  Future<ListaDeMusica> restaurar(ListaDeMusica lista);

  /// Quita la lista [id]: la borra del equipo y encola el borrado. No falla si
  /// ya no existe.
  Future<void> quitar(String id);

  /// «Poner primero»: la lista [id] pasa a `orden` 1 **de esa actividad** y las
  /// demás que la incluyen se recorren (2, 3…, hasta 20). [actividad] debe ser
  /// una de las de la lista.
  Future<void> ponerPrimero(String id, {required ActividadDeMusica actividad});
}

/// El de quien no tiene música (cuidador, Hogar, cuenta maestra, tablet pública,
/// nadie en sesión): **no consulta ni guarda nada**; el botón no se muestra.
class RepositorioMusicaNulo implements RepositorioMusica {
  const RepositorioMusicaNulo();

  @override
  bool get disponible => false;

  @override
  Stream<void> get cambios => const Stream<void>.empty();

  @override
  Future<List<ListaDeMusica>> listas({ActividadDeMusica? actividad}) async =>
      const [];

  @override
  Future<ListaDeMusica?> sugerida(ActividadDeMusica actividad) async => null;

  @override
  Future<ListaDeMusica> guardar({
    String? id,
    required String nombre,
    required String enlace,
    required List<ActividadDeMusica> actividades,
  }) => Future.error(const MusicaNoDisponible());

  @override
  Future<ListaDeMusica> restaurar(ListaDeMusica lista) =>
      Future.error(const MusicaNoDisponible());

  @override
  Future<void> quitar(String id) => Future.error(const MusicaNoDisponible());

  @override
  Future<void> ponerPrimero(
    String id, {
    required ActividadDeMusica actividad,
  }) => Future.error(const MusicaNoDisponible());
}

// ------------------------------------------------------------------ errores

/// Algo que la persona puede arreglar, con el mensaje listo (sin culpa, sin
/// tecnicismos, sin `!`).
sealed class ErrorDeMusica implements Exception {
  const ErrorDeMusica();

  /// Lo que se le dice a la persona.
  String get mensaje;

  @override
  String toString() => mensaje;
}

/// Un campo no cumple: `nombre`, `enlace`, `actividades` u `orden`.
class MusicaInvalida extends ErrorDeMusica {
  const MusicaInvalida(this.campo, {this.motivo});

  final String campo;

  /// Para `enlace`: `forma`, `ubicacion` o `servicio`; para `actividades`:
  /// `vacia`, `repetida`, `muchas`, `desconocida` o `principal`.
  final String? motivo;

  /// ¿El enlace no es de un servicio de música permitido (o es una ruta)?
  /// La pantalla muestra entonces el texto de «Pega aquí solo listas de
  /// música…» (`mensajeEnlaceDeMusicaNoPermitido` del dominio).
  bool get esServicioNoPermitido =>
      campo == 'enlace' && (motivo == 'servicio' || motivo == 'ubicacion');

  @override
  String get mensaje => switch (campo) {
    'nombre' => 'Ponle un nombre de 1 a 60 letras.',
    'enlace' =>
      esServicioNoPermitido
          ? 'Pega aquí solo listas de música: Spotify, Amazon Music, YouTube '
                'Music, YouTube, Apple Music, Deezer, SoundCloud o Tidal.'
          : 'Revisa el enlace: tiene que empezar con https:// y tener de 10 a '
                '300 caracteres.',
    'actividades' => 'Elige de 1 a 10 actividades para esta lista.',
    'orden' => 'El orden va de 1 a 20.',
    _ => 'Revisa los datos de la lista.',
  };
}

/// Ya hay 20 listas para esa actividad.
class MusicaActividadLlena extends ErrorDeMusica {
  const MusicaActividadLlena(this.actividad);

  final ActividadDeMusica actividad;

  @override
  String get mensaje => 'Ya tienes 20 listas para esto; quita una.';
}

/// Ya hay 100 listas.
class MusicaTopeDeListas extends ErrorDeMusica {
  const MusicaTopeDeListas();

  @override
  String get mensaje => 'Llegaste al tope de listas.';
}

/// Este equipo o esta persona no tiene música.
class MusicaNoDisponible extends ErrorDeMusica {
  const MusicaNoDisponible();

  @override
  String get mensaje => 'La música no está disponible en este equipo.';
}

/// La lista que se quería cambiar ya no está.
class MusicaListaNoExiste extends ErrorDeMusica {
  const MusicaListaNoExiste();

  @override
  String get mensaje => 'Esa lista ya no está.';
}
