/// Tipos de **presentación** del módulo Música: datos ya calculados que las
/// pantallas entregan a los componentes. No importan el dominio de Hábitos:
/// quien arma la pantalla convierte `ListaMusica` y `ActividadMusica` a estos
/// tipos simples. Cada actividad lleva **icono y palabra**, nunca solo color.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Las diez actividades del dueño (4.1 de la especificación). `id` es el valor
/// que guarda el servidor; `devocional` conserva su id para «Orar».
enum ActividadMusicaVista {
  bicicleta('bicicleta', 'Bicicleta', 'para la bicicleta', Icons.directions_bike),
  fuerza(
    'fuerza',
    'Gimnasio · fuerza',
    'para tu entrenamiento de fuerza',
    Icons.fitness_center,
  ),
  regenerativo(
    'regenerativo',
    'Gimnasio · regenerativo',
    'para tu sesión regenerativa',
    Icons.spa_outlined,
  ),
  traslado('traslado', 'Traslado', 'para el traslado', Icons.commute),
  devocional(
    'devocional',
    'Orar y devocional',
    'para orar',
    Icons.self_improvement,
  ),
  cocinar('cocinar', 'Cocinar', 'para cocinar', Icons.restaurant),
  leer('leer', 'Leer', 'para leer', Icons.menu_book_outlined),
  trabajar('trabajar', 'Trabajar', 'para trabajar', Icons.work_outline),
  descansar(
    'descansar',
    'Descansar y calma',
    'para descansar',
    Icons.bedtime_outlined,
  ),
  otra('otra', 'Otras', 'para lo que quieras', Icons.queue_music);

  const ActividadMusicaVista(this.id, this.texto, this.paraTexto, this.icono);

  /// El id del servidor (`cocinar`, `devocional`…).
  final String id;

  /// El nombre que se lee y se ve: «Cocinar», «Gimnasio · fuerza».
  final String texto;

  /// Para frases: «para cocinar», «para la bicicleta».
  final String paraTexto;
  final IconData icono;

  /// La actividad con ese [id], o `null` si no existe.
  static ActividadMusicaVista? porId(String id) {
    for (final a in values) {
      if (a.id == id) return a;
    }
    return null;
  }
}

/// Qué muestra un componente: su contenido o uno de los estados de pantalla
/// (`DISENO_UX_UI.md:49`). Sin reintentos automáticos: el botón *Reintentar*
/// lo toca la persona.
enum EstadoVistaMusica {
  /// Con contenido.
  listo,

  /// Sin listas todavía; con una sola acción sugerida.
  vacio,

  /// Esperando datos.
  cargando,

  /// Sin red: lo guardado en este equipo se sigue viendo y usando.
  sinConexion,

  /// Algo falló; sin culpa y con *Reintentar*.
  error,
}

/// Una lista de música de la persona, con datos ya armados. Una lista puede
/// servir a **varias** actividades (decisión del dueño, 8/dic/2026): la
/// primera de [actividades] es la **principal**.
@immutable
class ListaMusicaVista {
  const ListaMusicaVista({
    required this.id,
    required this.nombre,
    required this.servicioTexto,
    required this.actividades,
  }) : assert(actividades.length > 0, 'Una lista sirve a una actividad o más');

  final String id;

  /// El nombre que le puso la persona («Cocina tranquila»).
  final String nombre;

  /// El servicio derivado del enlace («Spotify», «Amazon Music»). Solo se
  /// muestra: GRAVITY no inicia sesión en ninguno.
  final String servicioTexto;

  /// Las actividades de la lista; la **primera** es la principal.
  final List<ActividadMusicaVista> actividades;

  ActividadMusicaVista get principal => actividades.first;

  /// «Cocinar y Leer»: para el lector de pantalla.
  String get actividadesTexto {
    final t = actividades.map((a) => a.texto).toList();
    if (t.length == 1) return t.first;
    return '${t.sublist(0, t.length - 1).join(', ')} y ${t.last}';
  }
}

/// Las listas de una actividad, en su orden (la primera es la sugerida). La
/// pantalla las agrupa; una lista de varias actividades aparece en cada grupo.
@immutable
class GrupoMusicaVista {
  const GrupoMusicaVista({required this.actividad, this.listas = const []});

  final ActividadMusicaVista actividad;
  final List<ListaMusicaVista> listas;
}

/// Lo que la persona escribió en el formulario de una lista.
@immutable
class DatosListaMusica {
  const DatosListaMusica({
    required this.nombre,
    required this.enlace,
    required this.actividades,
  });

  final String nombre;

  /// El enlace pegado, sin espacios a los lados. Aún sin limpiar ni validar
  /// contra los servicios permitidos (eso lo hace el dominio).
  final String enlace;

  /// Las actividades elegidas, en el orden en que se eligieron: la primera es
  /// la principal.
  final List<ActividadMusicaVista> actividades;
}

/// Cómo está el botón «Música» que cualquier módulo pone en su pantalla.
enum EstadoBotonMusica {
  /// No se dibuja nada: sin Hábitos, equipo sin permiso o botón apagado.
  oculto,

  /// Buscando la lista sugerida.
  cargando,

  /// Hay lista sugerida: un toque la abre.
  conLista,

  /// No hay lista de esa actividad: invita a agregar una (nunca cae en una de
  /// otra actividad).
  sinLista,

  /// La lista no se pudo abrir: avisa y ofrece copiar el enlace.
  noSePudoAbrir,

  /// Algo falló al buscar la lista; con *Reintentar*.
  error,
}

/// Tamaño del botón «Música»: 48 dp en reposo, 64 dp en las pantallas en
/// movimiento (bici, gimnasio).
enum TamanoBotonMusica {
  compacto(48),
  grande(64);

  const TamanoBotonMusica(this.alto);

  final double alto;
}
