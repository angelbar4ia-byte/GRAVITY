/// La **fila de una lista** de la pantalla Música: nombre, servicio, las
/// actividades como etiquetas con icono y palabra (la principal marcada), su
/// posición, el botón *Abrir* (48 dp o más), *Poner primero* y un menú con
/// *Editar* y *Quitar*. El lector de pantalla oye una sola frase: «Lista
/// Cocina tranquila, de Amazon Music, para Cocinar y Leer…».
library;

import 'package:flutter/material.dart';

import '../valores_diseno.dart';
import 'piezas_musica.dart';
import 'textos_musica.dart';
import 'tipos_musica.dart';

/// Una acción del menú de la fila.
enum _AccionFila { editar, quitar }

/// La fila de una lista dentro del grupo de una actividad.
///
/// La **primera** de su grupo ([posicion] 1) es la lista **sugerida** de esa
/// actividad y lleva la marca «Sugerida».
class FilaListaMusica extends StatelessWidget {
  const FilaListaMusica({
    super.key,
    required this.lista,
    required this.actividadDelGrupo,
    required this.posicion,
    required this.total,
    this.noSePudoAbrir = false,
    this.alAbrir,
    this.alEditar,
    this.alPonerPrimero,
    this.alQuitar,
    this.alCopiarEnlace,
  });

  final ListaMusicaVista lista;

  /// El grupo (actividad) en el que se dibuja esta fila.
  final ActividadMusicaVista actividadDelGrupo;

  /// Lugar de la lista en su grupo, desde 1.
  final int posicion;

  /// Cuántas listas tiene el grupo.
  final int total;

  /// El último intento de abrirla no encontró la app: se avisa debajo.
  final bool noSePudoAbrir;

  /// Abre la lista en la app de música (un toque; nunca solo).
  final VoidCallback? alAbrir;
  final VoidCallback? alEditar;

  /// Pone la lista en primer lugar de su grupo; solo se ofrece si no lo es.
  final VoidCallback? alPonerPrimero;
  final VoidCallback? alQuitar;

  /// Copia el enlace (del aviso «No se pudo abrir»).
  final VoidCallback? alCopiarEnlace;

  bool get _esSugerida => posicion == 1;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    final varias = lista.actividades.length > 1;
    final resumen = FrasesMusica.filaAccesible(
      nombre: lista.nombre,
      servicio: lista.servicioTexto,
      actividades: lista.actividadesTexto,
      principal: lista.principal.texto,
      posicion: posicion,
      total: total,
      sugeridaPara: _esSugerida ? actividadDelGrupo.texto : null,
    );
    final puedePonerPrimero = alPonerPrimero != null && posicion > 1;
    final hayMenu = alEditar != null || alQuitar != null;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: v.panel,
          border: Border.all(color: v.borde, width: v.grosorBorde),
          borderRadius: BorderRadius.circular(v.radioMediano),
        ),
        child: Padding(
          padding: EdgeInsets.all(e * 1.5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                container: true,
                label: resumen,
                excludeSemantics: true,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (total > 1) ...[
                      _Posicion(numero: posicion),
                      SizedBox(width: e * 1.25),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            lista.nombre,
                            style: v.lectura(
                              tamano: 16,
                              peso: FontWeight.w700,
                              color: v.textoFuerte,
                            ),
                          ),
                          SizedBox(height: e * 0.25),
                          Text(
                            lista.servicioTexto,
                            style: v.lectura(
                              tamano: 13.5,
                              color: v.textoTenue,
                            ),
                          ),
                          SizedBox(height: e),
                          Wrap(
                            spacing: e,
                            runSpacing: e * 0.75,
                            children: [
                              for (var i = 0; i < lista.actividades.length; i++)
                                EtiquetaActividadMusica(
                                  actividad: lista.actividades[i],
                                  principal: varias && i == 0,
                                ),
                              if (_esSugerida)
                                MarcaMusica(
                                  texto: TextosMusica.sugerida,
                                  icono: Icons.star_outline,
                                  color: v.exito,
                                  enfasis: true,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: e * 1.25),
              Wrap(
                spacing: e,
                runSpacing: e * 0.5,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Semantics(
                    button: true,
                    enabled: alAbrir != null,
                    onTap: alAbrir,
                    label: FrasesMusica.abrirLista(
                      lista.nombre,
                      lista.servicioTexto,
                    ),
                    excludeSemantics: true,
                    child: FilledButton.icon(
                      key: ValueKey('musica-abrir-${lista.id}'),
                      onPressed: alAbrir,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(
                          zonaTactilMusica,
                          zonaTactilMusica,
                        ),
                      ),
                      icon: const Icon(Icons.open_in_new, size: 18),
                      label: const Text(TextosMusica.abrir),
                    ),
                  ),
                  if (puedePonerPrimero)
                    Semantics(
                      button: true,
                      onTap: alPonerPrimero,
                      label:
                          '${TextosMusica.ponerPrimero}: ${lista.nombre}, '
                          'en ${actividadDelGrupo.texto}',
                      excludeSemantics: true,
                      child: TextButton.icon(
                        key: ValueKey('musica-primero-${lista.id}'),
                        onPressed: alPonerPrimero,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(
                            zonaTactilMusica,
                            zonaTactilMusica,
                          ),
                        ),
                        icon: const Icon(Icons.vertical_align_top, size: 18),
                        label: const Text(TextosMusica.ponerPrimero),
                      ),
                    ),
                  if (hayMenu)
                    PopupMenuButton<_AccionFila>(
                      key: ValueKey('musica-menu-${lista.id}'),
                      tooltip: FrasesMusica.masAccionesDe(lista.nombre),
                      icon: const Icon(Icons.more_vert),
                      iconSize: 24,
                      constraints: const BoxConstraints(minWidth: 160),
                      onSelected: (a) => switch (a) {
                        _AccionFila.editar => alEditar?.call(),
                        _AccionFila.quitar => alQuitar?.call(),
                      },
                      itemBuilder: (context) => [
                        if (alEditar != null)
                          const PopupMenuItem(
                            value: _AccionFila.editar,
                            height: zonaTactilMusica,
                            child: Text(TextosMusica.editar),
                          ),
                        if (alQuitar != null)
                          const PopupMenuItem(
                            value: _AccionFila.quitar,
                            height: zonaTactilMusica,
                            child: Text(TextosMusica.quitar),
                          ),
                      ],
                    ),
                ],
              ),
              if (noSePudoAbrir) ...[
                SizedBox(height: e * 1.25),
                AvisoNoSePudoAbrirMusica(alCopiarEnlace: alCopiarEnlace),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// El número de la lista en su grupo (con su palabra en la frase del lector).
class _Posicion extends StatelessWidget {
  const _Posicion({required this.numero});

  final int numero;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: v.textoTenue, width: v.grosorBorde),
        borderRadius: BorderRadius.circular(v.radioChico),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: v.espacio * 0.75),
          child: Center(
            widthFactor: 1,
            child: Text(
              '$numero',
              style: v.numero(
                tamano: 14,
                peso: FontWeight.w700,
                color: v.textoFuerte,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
