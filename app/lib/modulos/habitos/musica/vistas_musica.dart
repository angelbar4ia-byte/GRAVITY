/// Conversiones entre el contrato de música (`nucleo/musica`) y los tipos de
/// presentación de diseño (`diseno/musica`): el diseño no conoce el dominio y
/// la pantalla es quien los junta. Todo es puro y determinista.
library;

import '../../../diseno/musica/musica.dart';
import '../../../nucleo/musica/actividades_musica.dart';
import '../../../nucleo/musica/contrato_musica.dart';
import '../../../nucleo/musica/sugerencia_musica.dart';

/// La actividad de presentación que corresponde a [a] (los ids son los mismos).
ActividadMusicaVista vistaDeActividad(ActividadDeMusica a) =>
    ActividadMusicaVista.porId(a.id)!;

/// La actividad del contrato que corresponde a [v], o `null` si no existe.
ActividadDeMusica? actividadDeVista(ActividadMusicaVista v) =>
    ActividadDeMusica.porId(v.id);

/// Las actividades del contrato, en el mismo orden en que la persona las eligió
/// (la primera es la principal).
List<ActividadDeMusica> actividadesDeVistas(
  Iterable<ActividadMusicaVista> vistas,
) => [for (final v in vistas) ?actividadDeVista(v)];

/// La lista de presentación de [l]: nombre, servicio derivado del enlace y sus
/// actividades en su orden (la principal primero).
ListaMusicaVista vistaDeLista(ListaDeMusica l) => ListaMusicaVista(
  id: l.id,
  nombre: l.nombre,
  servicioTexto: l.servicioTexto,
  actividades: [for (final a in l.actividades) vistaDeActividad(a)],
);

/// Los grupos que dibuja la pantalla Música: cada actividad **que tiene listas**,
/// en el orden de las diez; una lista de varias actividades aparece **en cada
/// una**. Si se pide [primero] (la actividad que preselecciona la ruta), su grupo
/// va arriba aunque no tenga listas.
List<GrupoMusicaVista> gruposDeMusica(
  Iterable<ListaDeMusica> listas, {
  ActividadDeMusica? primero,
}) {
  final agrupadas = agruparListasPorActividad(listas);
  final grupos = <GrupoMusicaVista>[
    for (final e in agrupadas.entries)
      GrupoMusicaVista(
        actividad: vistaDeActividad(e.key),
        listas: [for (final l in e.value) vistaDeLista(l)],
      ),
  ];
  if (primero == null) return grupos;
  final i = grupos.indexWhere((g) => g.actividad.id == primero.id);
  if (i < 0) {
    return [GrupoMusicaVista(actividad: vistaDeActividad(primero)), ...grupos];
  }
  final elegido = grupos.removeAt(i);
  return [elegido, ...grupos];
}
