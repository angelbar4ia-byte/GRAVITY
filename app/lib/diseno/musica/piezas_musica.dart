/// Piezas pequeñas que comparten los componentes de Música: los estados de
/// pantalla (vacío, cargando, sin conexión, error), la marca con icono y
/// palabra, la etiqueta de actividad, el aviso «No se pudo abrir» y una línea
/// de mensaje de error. Todo lee del tema: nunca colores fijos.
library;

import 'package:flutter/material.dart';

import '../tema.dart';
import '../valores_diseno.dart';
import 'textos_musica.dart';
import 'tipos_musica.dart';

/// Zona táctil mínima de los controles de Música: 48 dp.
const double zonaTactilMusica = zonaTactilMinima;

/// Alto de los botones grandes (agregar una lista, guardar): 56 dp.
const double altoAccionMusica = 56;

/// Los textos de los estados de un componente. Cada componente trae los suyos
/// por omisión; la pantalla puede cambiarlos.
@immutable
class MensajesEstadoMusica {
  const MensajesEstadoMusica({
    this.vacio = TextosMusica.vacio,
    this.vacioDetalle = TextosMusica.vacioDetalle,
    this.textoAccionVacia = TextosMusica.agregarUnaLista,
    this.cargando = TextosMusica.cargando,
    this.sinConexion = TextosMusica.sinConexionGenerico,
    this.error = TextosMusica.errorGenerico,
  });

  final String vacio;
  final String? vacioDetalle;

  /// Texto de la única acción sugerida del estado vacío; sin él no hay botón.
  final String? textoAccionVacia;
  final String cargando;
  final String sinConexion;
  final String error;

  /// El mensaje que corresponde a [estado] (el vacío si es [listo]).
  String de(EstadoVistaMusica estado) => switch (estado) {
    EstadoVistaMusica.listo || EstadoVistaMusica.vacio => vacio,
    EstadoVistaMusica.cargando => cargando,
    EstadoVistaMusica.sinConexion => sinConexion,
    EstadoVistaMusica.error => error,
  };
}

/// Cuerpo compacto de un estado que no es [EstadoVistaMusica.listo]: icono,
/// palabras y, si corresponde, un botón de 48 dp o más. Se anuncia al lector
/// de pantalla. Nunca reintenta solo.
class CuerpoEstadoMusica extends StatelessWidget {
  const CuerpoEstadoMusica({
    super.key,
    required this.estado,
    this.mensajes = const MensajesEstadoMusica(),
    this.alReintentar,
    this.alAccionVacia,
  }) : assert(estado != EstadoVistaMusica.listo);

  final EstadoVistaMusica estado;
  final MensajesEstadoMusica mensajes;

  /// Para *sin conexión* y *error*.
  final VoidCallback? alReintentar;

  /// La acción del estado vacío (con [MensajesEstadoMusica.textoAccionVacia]).
  final VoidCallback? alAccionVacia;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    final quieto = MediaQuery.disableAnimationsOf(context);
    final mensaje = mensajes.de(estado);
    final (icono, colorIcono, palabra) = switch (estado) {
      EstadoVistaMusica.vacio => (
        Icons.library_music_outlined,
        v.textoTenue,
        'Vacío',
      ),
      EstadoVistaMusica.sinConexion => (
        Icons.cloud_off_outlined,
        v.textoTenue,
        'Sin conexión',
      ),
      EstadoVistaMusica.error => (Icons.error_outline, v.alerta, 'Error'),
      _ => (Icons.hourglass_empty, v.textoTenue, 'Cargando'),
    };
    final conAccion =
        (estado == EstadoVistaMusica.sinConexion ||
            estado == EstadoVistaMusica.error) &&
        alReintentar != null;
    final conAccionVacia =
        estado == EstadoVistaMusica.vacio &&
        mensajes.textoAccionVacia != null &&
        alAccionVacia != null;
    return Semantics(
      container: true,
      liveRegion: true,
      label: '$palabra. $mensaje',
      excludeSemantics: !(conAccion || conAccionVacia),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: e * 1.5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (estado == EstadoVistaMusica.cargando)
              SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  color: v.acento,
                  value: quieto ? 0.35 : null,
                ),
              )
            else
              ExcludeSemantics(child: Icon(icono, size: 32, color: colorIcono)),
            SizedBox(height: e),
            Text(
              mensaje,
              textAlign: TextAlign.center,
              style: v.lectura(
                tamano: 15,
                peso: FontWeight.w600,
                color: v.textoFuerte,
              ),
            ),
            if (estado == EstadoVistaMusica.vacio &&
                mensajes.vacioDetalle != null) ...[
              SizedBox(height: e * 0.5),
              Text(
                mensajes.vacioDetalle!,
                textAlign: TextAlign.center,
                style: v.lectura(tamano: 13.5, color: v.textoTenue),
              ),
            ],
            if (conAccion) ...[
              SizedBox(height: e * 1.5),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(zonaTactilMusica, zonaTactilMusica),
                ),
                onPressed: alReintentar,
                child: const Text(TextosMusica.reintentar),
              ),
            ],
            if (conAccionVacia) ...[
              SizedBox(height: e * 1.5),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(zonaTactilMusica, altoAccionMusica),
                ),
                onPressed: alAccionVacia,
                icon: const Icon(Icons.add, size: 20),
                label: Text(mensajes.textoAccionVacia!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Marca con icono y palabra (nunca solo color): estados y etiquetas. Baja a
/// otra línea el texto si no cabe.
class MarcaMusica extends StatelessWidget {
  const MarcaMusica({
    super.key,
    required this.texto,
    required this.icono,
    this.color,
    this.enfasis = false,
  });

  final String texto;
  final IconData icono;

  /// Color del icono y del borde; por omisión, el texto tenue.
  final Color? color;

  /// Relleno suave del color (para lo que no debe pasar desapercibido).
  final bool enfasis;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final tono = color ?? v.textoTenue;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: enfasis
            ? Color.alphaBlend(tono.withValues(alpha: 0.12), v.panel)
            : null,
        border: Border.all(color: tono, width: v.grosorBorde),
        borderRadius: BorderRadius.circular(v.radioGrande * 2),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: v.espacio * 1.25,
          vertical: v.espacio * 0.5,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(child: Icon(icono, size: 16, color: tono)),
            SizedBox(width: v.espacio * 0.6),
            Flexible(
              child: Text(
                texto,
                style: v.lectura(
                  tamano: 13,
                  peso: FontWeight.w600,
                  color: v.textoFuerte,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// La etiqueta de una actividad: **icono y palabra** (nunca solo color). La
/// principal lleva además la palabra «principal», borde y relleno.
class EtiquetaActividadMusica extends StatelessWidget {
  const EtiquetaActividadMusica({
    super.key,
    required this.actividad,
    this.principal = false,
  });

  final ActividadMusicaVista actividad;
  final bool principal;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    return MarcaMusica(
      texto: principal
          ? '${actividad.texto} · ${TextosMusica.principal}'
          : actividad.texto,
      icono: actividad.icono,
      color: principal ? v.acento : v.textoTenue,
      enfasis: principal,
    );
  }
}

/// El aviso **«No se pudo abrir»** (4.7): dice qué hacer sin culpa y ofrece
/// *Copiar el enlace* (48 dp o más). Nunca reintenta solo.
class AvisoNoSePudoAbrirMusica extends StatelessWidget {
  const AvisoNoSePudoAbrirMusica({super.key, this.alCopiarEnlace});

  /// Copia el enlace al portapapeles; sin él no hay botón.
  final VoidCallback? alCopiarEnlace;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Color.alphaBlend(v.alerta.withValues(alpha: 0.08), v.panel),
          border: Border.all(color: v.alerta, width: v.grosorBorde),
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
                liveRegion: true,
                label: 'Aviso: ${TextosMusica.noSePudoAbrir}',
                excludeSemantics: true,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.link_off, size: 20, color: v.alerta),
                    SizedBox(width: e),
                    Expanded(
                      child: Text(
                        'Aviso: ${TextosMusica.noSePudoAbrir}',
                        style: v.lectura(tamano: 14, color: v.texto),
                      ),
                    ),
                  ],
                ),
              ),
              if (alCopiarEnlace != null) ...[
                SizedBox(height: e),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    key: const ValueKey('musica-copiar-enlace'),
                    onPressed: alCopiarEnlace,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(
                        zonaTactilMusica,
                        zonaTactilMusica,
                      ),
                    ),
                    icon: const Icon(Icons.copy, size: 18),
                    label: const Text(TextosMusica.copiarElEnlace),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Un mensaje de error de un campo: **icono y palabras** (nunca solo color),
/// se anuncia al lector de pantalla.
class MensajeErrorMusica extends StatelessWidget {
  const MensajeErrorMusica({super.key, required this.texto});

  final String texto;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    return Semantics(
      liveRegion: true,
      container: true,
      label: 'Error: $texto',
      excludeSemantics: true,
      child: Padding(
        padding: EdgeInsets.only(top: v.espacio * 0.75),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline, size: 18, color: v.alerta),
            SizedBox(width: v.espacio),
            Expanded(
              child: Text(
                texto,
                style: v.lectura(
                  tamano: 13.5,
                  peso: FontWeight.w600,
                  color: v.textoFuerte,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
