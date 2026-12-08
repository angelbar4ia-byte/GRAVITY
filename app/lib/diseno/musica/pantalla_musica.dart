/// El cuerpo de la pantalla **Música** (M1): una línea honesta («Abre tus
/// listas en tu app de música…»), las listas agrupadas por actividad, cada
/// una con su botón *Abrir*, y *Agregar una lista* al final. Con los cuatro
/// estados: vacío, cargando, sin conexión (se siguen viendo las listas
/// guardadas en este equipo) y error.
library;

import 'package:flutter/material.dart';

import '../valores_diseno.dart';
import 'fila_lista_musica.dart';
import 'piezas_musica.dart';
import 'textos_musica.dart';
import 'tipos_musica.dart';

/// Las listas de música por actividad.
///
/// **Callbacks** (todos reciben el `id` de la lista; ninguno abre nada solo):
/// - [alAbrir]: la persona tocó *Abrir*.
/// - [alPonerPrimero]: la lista pasa al primer lugar de **ese** grupo.
/// - [alEditar], [alQuitar]: del menú de la fila.
/// - [alCopiarEnlace]: del aviso «No se pudo abrir».
/// - [alAgregar]: *Agregar una lista*; recibe la actividad del grupo vacío que
///   la pidió, o `null` si salió del botón de abajo.
class ListaMusicaPorActividad extends StatelessWidget {
  const ListaMusicaPorActividad({
    super.key,
    required this.grupos,
    this.estado = EstadoVistaMusica.listo,
    this.mensajes = const MensajesEstadoMusica(),
    this.idNoSePudoAbrir,
    this.mostrarIntroduccion = true,
    this.alAbrir,
    this.alEditar,
    this.alPonerPrimero,
    this.alQuitar,
    this.alCopiarEnlace,
    this.alAgregar,
    this.alReintentar,
  });

  /// Los grupos que se dibujan, en el orden dado. Un grupo sin listas dice que
  /// aún no hay música para esa actividad y ofrece agregar una.
  final List<GrupoMusicaVista> grupos;

  /// `cargando` y `error` reemplazan el cuerpo; `sinConexion` deja ver las
  /// listas guardadas con un aviso (sin listas, dice el estado); `vacio` o
  /// `listo` sin ninguna lista muestran el estado vacío.
  final EstadoVistaMusica estado;
  final MensajesEstadoMusica mensajes;

  /// El `id` de la lista que no se pudo abrir, para avisarlo en su fila.
  final String? idNoSePudoAbrir;

  /// La línea «Abre tus listas en tu app de música…».
  final bool mostrarIntroduccion;

  final ValueChanged<String>? alAbrir;
  final ValueChanged<String>? alEditar;

  /// Recibe el `id` de la lista y la actividad del grupo.
  final void Function(String id, ActividadMusicaVista actividad)?
  alPonerPrimero;
  final ValueChanged<String>? alQuitar;
  final ValueChanged<String>? alCopiarEnlace;
  final ValueChanged<ActividadMusicaVista?>? alAgregar;
  final VoidCallback? alReintentar;

  bool get _sinListas => grupos.every((g) => g.listas.isEmpty);

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    final intro = mostrarIntroduccion
        ? [
            Text(
              TextosMusica.introduccion,
              style: v.lectura(tamano: 14.5, color: v.texto),
            ),
            SizedBox(height: e * 2),
          ]
        : const <Widget>[];

    EstadoVistaMusica? reemplazo;
    if (estado == EstadoVistaMusica.cargando ||
        estado == EstadoVistaMusica.error) {
      reemplazo = estado;
    } else if (_sinListas) {
      reemplazo = estado == EstadoVistaMusica.sinConexion
          ? EstadoVistaMusica.sinConexion
          : EstadoVistaMusica.vacio;
    }
    if (reemplazo != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ...intro,
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: v.borde, width: v.grosorBorde),
              borderRadius: BorderRadius.circular(v.radioMediano),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: e * 1.5),
              child: CuerpoEstadoMusica(
                estado: reemplazo,
                mensajes: mensajes,
                alReintentar: alReintentar,
                alAccionVacia: alAgregar == null
                    ? null
                    : () => alAgregar!(null),
              ),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ...intro,
        if (estado == EstadoVistaMusica.sinConexion) ...[
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: MarcaMusica(
              texto: mensajes.sinConexion,
              icono: Icons.cloud_off_outlined,
            ),
          ),
          SizedBox(height: e * 2),
        ],
        for (final g in grupos) ...[
          _Grupo(
            grupo: g,
            idNoSePudoAbrir: idNoSePudoAbrir,
            alAbrir: alAbrir,
            alEditar: alEditar,
            alPonerPrimero: alPonerPrimero,
            alQuitar: alQuitar,
            alCopiarEnlace: alCopiarEnlace,
            alAgregar: alAgregar,
          ),
          SizedBox(height: e * 2),
        ],
        if (alAgregar != null)
          FilledButton.icon(
            key: const ValueKey('musica-agregar'),
            onPressed: () => alAgregar!(null),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(altoAccionMusica),
            ),
            icon: const Icon(Icons.add, size: 22),
            label: const Text(TextosMusica.agregarUnaLista),
          ),
      ],
    );
  }
}

class _Grupo extends StatelessWidget {
  const _Grupo({
    required this.grupo,
    required this.idNoSePudoAbrir,
    required this.alAbrir,
    required this.alEditar,
    required this.alPonerPrimero,
    required this.alQuitar,
    required this.alCopiarEnlace,
    required this.alAgregar,
  });

  final GrupoMusicaVista grupo;
  final String? idNoSePudoAbrir;
  final ValueChanged<String>? alAbrir;
  final ValueChanged<String>? alEditar;
  final void Function(String id, ActividadMusicaVista actividad)?
  alPonerPrimero;
  final ValueChanged<String>? alQuitar;
  final ValueChanged<String>? alCopiarEnlace;
  final ValueChanged<ActividadMusicaVista?>? alAgregar;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    final a = grupo.actividad;
    final n = grupo.listas.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          label: n == 0
              ? '${a.texto}, sin listas'
              : '${a.texto}, ${n == 1 ? '1 lista' : '$n listas'}',
          excludeSemantics: true,
          child: Row(
            children: [
              Icon(a.icono, size: 20, color: v.acento),
              SizedBox(width: e),
              Expanded(
                child: Text(
                  a.texto,
                  style: v.titulo(tamano: 17, peso: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: e),
        if (n == 0)
          _GrupoVacio(
            actividad: a,
            alAgregar: alAgregar == null ? null : () => alAgregar!(a),
          )
        else
          for (var i = 0; i < n; i++) ...[
            if (i > 0) SizedBox(height: e),
            FilaListaMusica(
              lista: grupo.listas[i],
              actividadDelGrupo: a,
              posicion: i + 1,
              total: n,
              noSePudoAbrir: grupo.listas[i].id == idNoSePudoAbrir,
              alAbrir: alAbrir == null
                  ? null
                  : () => alAbrir!(grupo.listas[i].id),
              alEditar: alEditar == null
                  ? null
                  : () => alEditar!(grupo.listas[i].id),
              alPonerPrimero: alPonerPrimero == null
                  ? null
                  : () => alPonerPrimero!(grupo.listas[i].id, a),
              alQuitar: alQuitar == null
                  ? null
                  : () => alQuitar!(grupo.listas[i].id),
              alCopiarEnlace: alCopiarEnlace == null
                  ? null
                  : () => alCopiarEnlace!(grupo.listas[i].id),
            ),
          ],
      ],
    );
  }
}

/// Un grupo sin listas: «Aún no tienes música para cocinar.» y *Agregar una
/// lista* (48 dp o más), sin culpa.
class _GrupoVacio extends StatelessWidget {
  const _GrupoVacio({required this.actividad, required this.alAgregar});

  final ActividadMusicaVista actividad;
  final VoidCallback? alAgregar;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    final texto = FrasesMusica.aunNoTienesMusica(actividad.paraTexto);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: v.borde, width: v.grosorBorde),
        borderRadius: BorderRadius.circular(v.radioMediano),
      ),
      child: Padding(
        padding: EdgeInsets.all(e * 1.5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(texto, style: v.lectura(tamano: 14, color: v.texto)),
            if (alAgregar != null) ...[
              SizedBox(height: e * 0.5),
              Semantics(
                button: true,
                onTap: alAgregar,
                label:
                    '${TextosMusica.agregarUnaLista} '
                    '${actividad.paraTexto}',
                excludeSemantics: true,
                child: TextButton.icon(
                  key: ValueKey('musica-agregar-${actividad.id}'),
                  onPressed: alAgregar,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(
                      zonaTactilMusica,
                      zonaTactilMusica,
                    ),
                  ),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text(TextosMusica.agregarUnaLista),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
