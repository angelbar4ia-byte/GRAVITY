/// Piezas pequeñas que comparten los componentes del modo pareja: los estados
/// de pantalla (vacío, cargando, sin conexión, error), la marca con icono y
/// palabra y una línea con icono. Todo lee del tema: nunca colores fijos.
library;

import 'package:flutter/material.dart';

import '../tema.dart';
import '../valores_diseno.dart';
import 'textos_pareja.dart';

/// Zona táctil mínima de los controles del modo pareja: 48 dp.
const double zonaTactilPareja = zonaTactilMinima;

/// Alto de los botones principales (aceptar, dejar de compartir): 56 dp.
const double altoAccionPareja = 56;

/// Qué muestra un componente: su contenido o uno de los estados de pantalla
/// (`DISENO_UX_UI.md:49`). Sin reintentos automáticos: el botón *Reintentar*
/// lo toca la persona.
enum EstadoVistaPareja {
  /// Con contenido.
  listo,

  /// Sin datos todavía.
  vacio,

  /// Esperando datos.
  cargando,

  /// Sin red: se avisa sin suponer nada.
  sinConexion,

  /// Algo falló; sin culpa y con *Reintentar*.
  error,
}

/// Los textos de los estados de un componente. Cada componente trae los
/// suyos por omisión.
@immutable
class MensajesEstadoPareja {
  const MensajesEstadoPareja({
    this.vacio = TextosPareja.sinSalidaDeLaPareja,
    this.vacioDetalle,
    this.cargando = TextosPareja.cargando,
    this.sinConexion = TextosPareja.sinConexion,
    this.error = TextosPareja.errorGenerico,
  });

  final String vacio;
  final String? vacioDetalle;
  final String cargando;
  final String sinConexion;
  final String error;

  /// El mensaje que corresponde a [estado] (el vacío si es [listo]).
  String de(EstadoVistaPareja estado) => switch (estado) {
    EstadoVistaPareja.listo || EstadoVistaPareja.vacio => vacio,
    EstadoVistaPareja.cargando => cargando,
    EstadoVistaPareja.sinConexion => sinConexion,
    EstadoVistaPareja.error => error,
  };
}

/// Cuerpo compacto de un estado que no es [EstadoVistaPareja.listo]: icono,
/// palabras y, si corresponde, *Reintentar* (48 dp o más). Se anuncia al
/// lector de pantalla. Nunca reintenta solo.
class CuerpoEstadoPareja extends StatelessWidget {
  const CuerpoEstadoPareja({
    super.key,
    required this.estado,
    this.mensajes = const MensajesEstadoPareja(),
    this.alReintentar,
  }) : assert(estado != EstadoVistaPareja.listo);

  final EstadoVistaPareja estado;
  final MensajesEstadoPareja mensajes;

  /// Para *sin conexión* y *error*.
  final VoidCallback? alReintentar;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    final quieto = MediaQuery.disableAnimationsOf(context);
    final mensaje = mensajes.de(estado);
    final (icono, colorIcono, palabra) = switch (estado) {
      EstadoVistaPareja.vacio => (Icons.inbox_outlined, v.textoTenue, 'Vacío'),
      EstadoVistaPareja.sinConexion => (
        Icons.cloud_off_outlined,
        v.textoTenue,
        'Sin conexión',
      ),
      EstadoVistaPareja.error => (Icons.error_outline, v.alerta, 'Error'),
      _ => (Icons.hourglass_empty, v.textoTenue, 'Cargando'),
    };
    final conAccion =
        (estado == EstadoVistaPareja.sinConexion ||
            estado == EstadoVistaPareja.error) &&
        alReintentar != null;
    return Semantics(
      container: true,
      liveRegion: true,
      label: '$palabra. $mensaje',
      excludeSemantics: !conAccion,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: e * 1.5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (estado == EstadoVistaPareja.cargando)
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
            if (estado == EstadoVistaPareja.vacio &&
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
                  minimumSize: const Size(zonaTactilPareja, zonaTactilPareja),
                ),
                onPressed: alReintentar,
                child: const Text(TextosPareja.reintentar),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Marca con icono y palabra (nunca solo color). Baja a otra línea el texto
/// si no cabe.
class MarcaPareja extends StatelessWidget {
  const MarcaPareja({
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

/// Una línea de texto con un icono a la izquierda (el icono no se lee: la
/// frase ya dice todo).
class LineaConIconoPareja extends StatelessWidget {
  const LineaConIconoPareja({
    super.key,
    required this.icono,
    required this.texto,
    this.color,
    this.fuerte = false,
  });

  final IconData icono;
  final String texto;
  final Color? color;

  /// Texto más marcado (para lo que no debe pasar desapercibido).
  final bool fuerte;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: ExcludeSemantics(
            child: Icon(icono, size: 18, color: color ?? v.textoTenue),
          ),
        ),
        SizedBox(width: v.espacio),
        Expanded(
          child: Text(
            texto,
            style: v.lectura(
              tamano: 14,
              peso: fuerte ? FontWeight.w700 : FontWeight.w400,
              color: fuerte ? v.textoFuerte : v.texto,
            ),
          ),
        ),
      ],
    );
  }
}
