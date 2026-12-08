/// El **botón «Música» compartido** (6.3): cualquier módulo lo pone en su
/// pantalla (bici, gimnasio, receta, lector, oración, bloques de trabajo y
/// traslado). Un toque abre la lista sugerida de esa actividad en tu app de
/// música; con varias listas, un segundo botón (la flecha) abre la hoja para
/// elegir otra.
///
/// Estados: **con lista** («Música · Cocina tranquila»), **sin lista de esa
/// actividad** («Agrega una lista»; nunca cae en una lista de otra
/// actividad), **no se pudo abrir** (aviso y *Copiar el enlace*), cargando,
/// error y **oculto** (sin Hábitos o equipo sin permiso: no se dibuja nada).
/// Tamaño **compacto** de 48 dp o **grande** de 64 dp (bici y gimnasio, en
/// movimiento). Hereda la personalidad de la pantalla que lo contiene.
library;

import 'package:flutter/material.dart';

import '../valores_diseno.dart';
import 'piezas_musica.dart';
import 'textos_musica.dart';
import 'tipos_musica.dart';

/// El botón «Música».
class BotonMusica extends StatelessWidget {
  const BotonMusica({
    super.key,
    required this.estado,
    required this.actividad,
    this.nombreDeLaLista,
    this.servicioTexto,
    this.tamano = TamanoBotonMusica.compacto,
    this.hayMasListas = false,
    this.alAbrir,
    this.alElegirOtra,
    this.alAgregar,
    this.alCopiarEnlace,
    this.alReintentar,
  });

  final EstadoBotonMusica estado;

  /// La actividad del contexto («Cocinar»): da las frases del lector de
  /// pantalla («Agrega una lista de música para cocinar»).
  final ActividadMusicaVista actividad;

  /// El nombre de la lista sugerida («Cocina tranquila»).
  final String? nombreDeLaLista;

  /// El servicio de la lista sugerida («Amazon Music»); solo para el lector.
  final String? servicioTexto;
  final TamanoBotonMusica tamano;

  /// Hay otras listas de la actividad: se dibuja la flecha para elegir.
  final bool hayMasListas;

  /// Abre la lista sugerida (un toque; nunca solo).
  final VoidCallback? alAbrir;

  /// Abre la hoja «Música para…».
  final VoidCallback? alElegirOtra;

  /// *Agrega una lista*: lleva a M2 con la actividad preseleccionada.
  final VoidCallback? alAgregar;

  /// Copia el enlace (del aviso «No se pudo abrir»).
  final VoidCallback? alCopiarEnlace;
  final VoidCallback? alReintentar;

  @override
  Widget build(BuildContext context) {
    if (estado == EstadoBotonMusica.oculto) return const SizedBox.shrink();
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    final alto = tamano.alto;
    final grande = tamano == TamanoBotonMusica.grande;
    final tamanoLetra = grande ? 17.0 : 15.0;
    final estilo = OutlinedButton.styleFrom(
      minimumSize: Size(zonaTactilMusica, alto),
      textStyle: v.lectura(tamano: tamanoLetra, peso: FontWeight.w700),
    );
    final iconoTam = grande ? 26.0 : 22.0;

    switch (estado) {
      case EstadoBotonMusica.oculto:
        return const SizedBox.shrink();
      case EstadoBotonMusica.cargando:
        return Semantics(
          container: true,
          liveRegion: true,
          label: TextosMusica.cargandoBoton,
          excludeSemantics: true,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: alto),
            child: Row(
              children: [
                SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 3,
                    color: v.acento,
                    value: MediaQuery.disableAnimationsOf(context)
                        ? 0.35
                        : null,
                  ),
                ),
                SizedBox(width: e * 1.25),
                Expanded(
                  child: Text(
                    TextosMusica.cargandoBoton,
                    style: v.lectura(tamano: 14, color: v.textoTenue),
                  ),
                ),
              ],
            ),
          ),
        );
      case EstadoBotonMusica.error:
        return Semantics(
          container: true,
          liveRegion: true,
          label: 'Error. ${TextosMusica.errorBoton}',
          excludeSemantics: alReintentar == null,
          child: Wrap(
            spacing: e,
            runSpacing: e * 0.5,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(Icons.error_outline, size: 22, color: v.alerta),
              Text(
                TextosMusica.errorBoton,
                style: v.lectura(
                  tamano: 14,
                  peso: FontWeight.w600,
                  color: v.textoFuerte,
                ),
              ),
              if (alReintentar != null)
                OutlinedButton(
                  key: const ValueKey('musica-boton-reintentar'),
                  onPressed: alReintentar,
                  style: OutlinedButton.styleFrom(
                    minimumSize: Size(zonaTactilMusica, alto),
                  ),
                  child: const Text(TextosMusica.reintentar),
                ),
            ],
          ),
        );
      case EstadoBotonMusica.sinLista:
        return Semantics(
          button: true,
          enabled: alAgregar != null,
          onTap: alAgregar,
          label: FrasesMusica.botonSinListaAccesible(actividad.paraTexto),
          excludeSemantics: true,
          child: OutlinedButton.icon(
            key: const ValueKey('musica-boton-agregar'),
            onPressed: alAgregar,
            style: estilo,
            icon: Icon(Icons.add, size: iconoTam),
            label: const Text(TextosMusica.agregaUnaLista),
          ),
        );
      case EstadoBotonMusica.conLista:
      case EstadoBotonMusica.noSePudoAbrir:
        final principal = Semantics(
          button: true,
          enabled: alAbrir != null,
          onTap: alAbrir,
          label: FrasesMusica.botonConListaAccesible(
            nombreDeLaLista,
            servicioTexto,
          ),
          excludeSemantics: true,
          child: OutlinedButton.icon(
            key: const ValueKey('musica-boton-abrir'),
            onPressed: alAbrir,
            style: estilo,
            icon: Icon(Icons.music_note, size: iconoTam),
            label: Text(
              FrasesMusica.botonConLista(nombreDeLaLista),
              textAlign: TextAlign.start,
            ),
          ),
        );
        final flecha = Semantics(
          button: true,
          enabled: alElegirOtra != null,
          onTap: alElegirOtra,
          label: FrasesMusica.elegirOtraAccesible(actividad.paraTexto),
          excludeSemantics: true,
          child: Tooltip(
            message: TextosMusica.elegirOtraLista,
            child: OutlinedButton(
              key: const ValueKey('musica-boton-elegir'),
              onPressed: alElegirOtra,
              style: OutlinedButton.styleFrom(
                minimumSize: Size(alto, alto),
                padding: EdgeInsets.zero,
              ),
              child: Icon(Icons.arrow_drop_down, size: iconoTam + 6),
            ),
          ),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: principal),
                if (hayMasListas) ...[SizedBox(width: e), flecha],
              ],
            ),
            if (estado == EstadoBotonMusica.noSePudoAbrir) ...[
              SizedBox(height: e),
              AvisoNoSePudoAbrirMusica(alCopiarEnlace: alCopiarEnlace),
            ],
          ],
        );
    }
  }
}
