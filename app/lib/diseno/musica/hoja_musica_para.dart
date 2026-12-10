/// La hoja **«Música para…»** (M3): las listas de una actividad con la
/// **sugerida arriba**, un toque en una fila la abre, y *Agregar una lista*
/// al final. También el contenedor [HojaMusica] y [mostrarHojaMusica] para
/// presentar cualquier hoja de Música (esta o el formulario de una lista).
library;

import 'package:flutter/material.dart';

import '../superficies.dart';
import '../valores_diseno.dart';
import 'piezas_musica.dart';
import 'textos_musica.dart';
import 'tipos_musica.dart';

/// El contenedor de una hoja de Música: panel del tema con esquinas
/// redondeadas arriba, un asa decorativa y desplazamiento si no cabe. Hasta
/// 640 dp de ancho (la laptop no la estira).
class HojaMusica extends StatelessWidget {
  const HojaMusica({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    final radio = BorderRadius.vertical(top: Radius.circular(v.radioGrande));
    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Material(
          color: v.panel,
          shape: RoundedRectangleBorder(
            borderRadius: radio,
            side: BorderSide(color: v.borde, width: v.grosorBorde),
          ),
          clipBehavior: Clip.antiAlias,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(e * 2, e * 1.5, e * 2, e * 2.5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                ExcludeSemantics(
                  child: Center(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: v.borde,
                        borderRadius: BorderRadius.circular(2),
                      ),
                      child: const SizedBox(width: 40, height: 4),
                    ),
                  ),
                ),
                SizedBox(height: e * 2),
                child,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Presenta una hoja de Música sobre la pantalla (sube con el teclado y
/// respeta las áreas seguras). Devuelve lo que la hoja cierre con
/// `Navigator.pop`.
Future<T?> mostrarHojaMusica<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Colors.transparent,
  builder: (contexto) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(contexto).bottom),
    child: HojaMusica(child: builder(contexto)),
  ),
);

/// El contenido de la hoja «Música para…» de una actividad.
///
/// [listas] viene en su orden: la **primera es la sugerida** y lleva la marca.
/// Un toque en una fila llama a [alAbrir] con su `id`; nada se abre solo.
class HojaMusicaPara extends StatelessWidget {
  const HojaMusicaPara({
    super.key,
    required this.actividad,
    required this.listas,
    this.estado = EstadoVistaMusica.listo,
    this.mensajes = const MensajesEstadoMusica(),
    this.idNoSePudoAbrir,
    this.alAbrir,
    this.alAgregar,
    this.alCopiarEnlace,
    this.alCerrar,
    this.alReintentar,
  });

  final ActividadMusicaVista actividad;

  /// Las listas de la actividad, la sugerida primero.
  final List<ListaMusicaVista> listas;
  final EstadoVistaMusica estado;

  /// Si no se indican, el estado vacío dice «Aún no tienes música para…».
  final MensajesEstadoMusica mensajes;

  /// El `id` de la lista que no se pudo abrir.
  final String? idNoSePudoAbrir;
  final ValueChanged<String>? alAbrir;

  /// *Agregar una lista* (lleva a M2 con la actividad preseleccionada).
  final VoidCallback? alAgregar;
  final VoidCallback? alCopiarEnlace;
  final VoidCallback? alCerrar;
  final VoidCallback? alReintentar;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    final titulo = FrasesMusica.musicaPara(actividad.paraTexto);
    EstadoVistaMusica? reemplazo;
    if (estado == EstadoVistaMusica.cargando ||
        estado == EstadoVistaMusica.error) {
      reemplazo = estado;
    } else if (listas.isEmpty) {
      reemplazo = estado == EstadoVistaMusica.sinConexion
          ? EstadoVistaMusica.sinConexion
          : EstadoVistaMusica.vacio;
    }
    final mensajesVacio = MensajesEstadoMusica(
      vacio: FrasesMusica.aunNoTienesMusica(actividad.paraTexto),
      vacioDetalle: mensajes.vacioDetalle == TextosMusica.vacioDetalle
          ? null
          : mensajes.vacioDetalle,
      textoAccionVacia: TextosMusica.agregaUnaLista,
      cargando: mensajes.cargando,
      sinConexion: mensajes.sinConexion,
      error: mensajes.error,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Icon(actividad.icono, size: 22, color: v.acento),
            SizedBox(width: e * 1.25),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(titulo, style: v.titulo(tamano: 20)),
              ),
            ),
          ],
        ),
        SizedBox(height: e * 2),
        if (reemplazo != null)
          CuerpoEstadoMusica(
            estado: reemplazo,
            mensajes: mensajesVacio,
            alReintentar: alReintentar,
            alAccionVacia: alAgregar,
          )
        else ...[
          if (estado == EstadoVistaMusica.sinConexion) ...[
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: MarcaMusica(
                texto: mensajes.sinConexion,
                icono: Icons.cloud_off_outlined,
              ),
            ),
            SizedBox(height: e * 1.5),
          ],
          for (var i = 0; i < listas.length; i++) ...[
            if (i > 0) SizedBox(height: e),
            _FilaHoja(
              lista: listas[i],
              actividad: actividad,
              sugerida: i == 0,
              alAbrir: alAbrir == null ? null : () => alAbrir!(listas[i].id),
            ),
            if (listas[i].id == idNoSePudoAbrir) ...[
              SizedBox(height: e),
              AvisoNoSePudoAbrirMusica(alCopiarEnlace: alCopiarEnlace),
            ],
          ],
          if (alAgregar != null) ...[
            SizedBox(height: e * 1.5),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: const ValueKey('musica-hoja-agregar'),
                onPressed: alAgregar,
                style: TextButton.styleFrom(
                  minimumSize: const Size(zonaTactilMusica, zonaTactilMusica),
                ),
                icon: const Icon(Icons.add, size: 18),
                label: const Text(TextosMusica.agregaUnaLista),
              ),
            ),
          ],
        ],
        if (alCerrar != null) ...[
          SizedBox(height: e),
          OutlinedButton(
            key: const ValueKey('musica-hoja-cerrar'),
            onPressed: alCerrar,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(altoAccionMusica),
            ),
            child: const Text(TextosMusica.cerrar),
          ),
        ],
      ],
    );
  }
}

/// Una fila de la hoja: toda ella es el botón (56 dp o más) y dice «Abrir».
class _FilaHoja extends StatelessWidget {
  const _FilaHoja({
    required this.lista,
    required this.actividad,
    required this.sugerida,
    required this.alAbrir,
  });

  final ListaMusicaVista lista;
  final ActividadMusicaVista actividad;
  final bool sugerida;
  final VoidCallback? alAbrir;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    final forma = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(v.radioMediano),
      side: BorderSide(
        color: sugerida ? v.acento : v.borde,
        width: v.grosorBorde + (sugerida ? 0.5 : 0),
      ),
    );
    final etiqueta = [
      FrasesMusica.abrirLista(lista.nombre, lista.servicioTexto),
      if (sugerida) 'Sugerida para ${actividad.texto}',
    ].join('. ');
    return Semantics(
      button: true,
      enabled: alAbrir != null,
      onTap: alAbrir,
      label: etiqueta,
      excludeSemantics: true,
      child: Material(
        color: sugerida ? v.chipSeleccionado : v.panel,
        shape: forma,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: alAbrir,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: e * 1.5,
                vertical: e * 1.25,
              ),
              child: Row(
                children: [
                  Icon(Icons.music_note_outlined, size: 22, color: v.acento),
                  SizedBox(width: e * 1.25),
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
                          style: v.lectura(tamano: 13.5, color: v.textoTenue),
                        ),
                        if (sugerida) ...[
                          SizedBox(height: e * 0.75),
                          MarcaMusica(
                            texto: TextosMusica.sugerida,
                            icono: Icons.star_outline,
                            color: v.exito,
                            enfasis: true,
                          ),
                        ],
                        SizedBox(height: e * 0.75),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.open_in_new,
                              size: 18,
                              color: v.textoFuerte,
                            ),
                            SizedBox(width: e * 0.75),
                            Flexible(
                              child: Text(
                                TextosMusica.abrir,
                                style: v.lectura(
                                  tamano: 14.5,
                                  peso: FontWeight.w700,
                                  color: v.textoFuerte,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
