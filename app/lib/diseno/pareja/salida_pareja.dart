/// Las dos filas de **salida compartida**: la de mi pareja («Mi pareja sale el
/// sábado a las 8:00, unas 4 h», solo lectura) y la mía (compartida, o «por
/// compartir» si aún no hay señal). Solo dicen día, hora y duración prevista:
/// nunca ruta, ubicación, distancia, bicicleta ni contacto.
library;

import 'package:flutter/material.dart';

import '../valores_diseno.dart';
import 'piezas_pareja.dart';
import 'textos_pareja.dart';
import 'tipos_pareja.dart';

/// Un panel de una fila de salida (borde y panel del tema, sin sombra propia).
class _PanelFila extends StatelessWidget {
  const _PanelFila({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: v.panel,
        border: Border.all(color: v.borde, width: v.grosorBorde),
        borderRadius: BorderRadius.circular(v.radioMediano),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: zonaTactilPareja),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: v.espacio * 1.5,
            vertical: v.espacio * 1.25,
          ),
          child: child,
        ),
      ),
    );
  }
}

/// La salida planeada de **mi pareja**, solo lectura: «Mi pareja sale el
/// sábado a las 8:00, unas 4 h». Sin botones: no se toca ni se edita desde
/// aquí. Sin salida ([salida] `null`), dice que todavía no hay una.
class FilaSalidaDeLaPareja extends StatelessWidget {
  const FilaSalidaDeLaPareja({
    super.key,
    this.salida,
    this.hoy,
    this.estado = EstadoVistaPareja.listo,
    this.mensajes = const MensajesEstadoPareja(),
    this.alReintentar,
  });

  /// La salida de mi pareja; `null` si no hay (se dibuja el estado vacío).
  final SalidaParejaVista? salida;

  /// El día de hoy, para decir «hoy», «mañana» o «el sábado». Por omisión, el
  /// reloj del equipo.
  final DateTime? hoy;
  final EstadoVistaPareja estado;
  final MensajesEstadoPareja mensajes;
  final VoidCallback? alReintentar;

  /// «Mi pareja sale el sábado a las 8:00, unas 4 h».
  static String frase(SalidaParejaVista s, DateTime hoy) =>
      FrasesPareja.miParejaSale(s.cuando(hoy), s.horaTexto, s.duracionTexto);

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    final s = salida;
    final efectivo = estado == EstadoVistaPareja.listo && s == null
        ? EstadoVistaPareja.vacio
        : estado;
    if (efectivo != EstadoVistaPareja.listo) {
      return _PanelFila(
        child: CuerpoEstadoPareja(
          estado: efectivo,
          mensajes: mensajes,
          alReintentar: alReintentar,
        ),
      );
    }
    final texto = frase(s!, hoy ?? DateTime.now());
    final nombre = s.nombre;
    final etiqueta = nombre == null || nombre.isEmpty
        ? '$texto. ${TextosPareja.soloLectura}'
        : '$texto. ${FrasesPareja.loComparte(nombre)}. '
              '${TextosPareja.soloLectura}';
    return Semantics(
      container: true,
      label: etiqueta,
      excludeSemantics: true,
      child: _PanelFila(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.group_outlined, size: 22, color: v.acento),
            SizedBox(width: e * 1.25),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    texto,
                    style: v.lectura(
                      tamano: 15,
                      peso: FontWeight.w700,
                      color: v.textoFuerte,
                    ),
                  ),
                  if (nombre != null && nombre.isNotEmpty) ...[
                    SizedBox(height: e * 0.5),
                    Text(
                      FrasesPareja.loComparte(nombre),
                      style: v.lectura(tamano: 13.5, color: v.textoTenue),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// **Mi** salida planeada y si mi pareja ya la ve: «Tu pareja ve tu salida: el
/// sábado a las 8:00, unas 4 h», o «Tu salida, por compartir» con la marca
/// **Por compartir** (icono y palabra) cuando no hubo señal. Solo lectura.
class FilaMiSalidaCompartida extends StatelessWidget {
  const FilaMiSalidaCompartida({
    super.key,
    this.salida,
    this.hoy,
    this.estado = EstadoVistaPareja.listo,
    this.mensajes = const MensajesEstadoPareja(
      vacio: 'Tu salida planeada se queda para ti.',
      cargando: 'Buscando tu salida compartida…',
    ),
    this.alReintentar,
  });

  /// Mi salida; `null` si no hay (se dibuja el estado vacío).
  final SalidaParejaVista? salida;
  final DateTime? hoy;
  final EstadoVistaPareja estado;
  final MensajesEstadoPareja mensajes;
  final VoidCallback? alReintentar;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    final s = salida;
    final efectivo = estado == EstadoVistaPareja.listo && s == null
        ? EstadoVistaPareja.vacio
        : estado;
    if (efectivo != EstadoVistaPareja.listo) {
      return _PanelFila(
        child: CuerpoEstadoPareja(
          estado: efectivo,
          mensajes: mensajes,
          alReintentar: alReintentar,
        ),
      );
    }
    final cuando = s!.cuando(hoy ?? DateTime.now());
    final texto = s.porCompartir
        ? FrasesPareja.tuSalidaPorCompartir(
            cuando,
            s.horaTexto,
            s.duracionTexto,
          )
        : FrasesPareja.tuSalida(cuando, s.horaTexto, s.duracionTexto);
    final etiqueta = s.porCompartir
        ? '$texto. ${TextosPareja.porCompartirDetalle}'
        : texto;
    return Semantics(
      container: true,
      label: etiqueta,
      excludeSemantics: true,
      child: _PanelFila(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              s.porCompartir ? Icons.schedule_send_outlined : Icons.share,
              size: 22,
              color: s.porCompartir ? v.alerta : v.acento,
            ),
            SizedBox(width: e * 1.25),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    texto,
                    style: v.lectura(
                      tamano: 15,
                      peso: FontWeight.w700,
                      color: v.textoFuerte,
                    ),
                  ),
                  if (s.porCompartir) ...[
                    SizedBox(height: e * 0.75),
                    const MarcaPareja(
                      texto: TextosPareja.porCompartir,
                      icono: Icons.schedule,
                    ),
                    SizedBox(height: e * 0.5),
                    Text(
                      TextosPareja.porCompartirDetalle,
                      style: v.lectura(tamano: 13.5, color: v.textoTenue),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
