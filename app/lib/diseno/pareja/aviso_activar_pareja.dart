/// El aviso amable del **caso 55000** («Activa el modo pareja»): cuando una
/// salida compartida no se pudo enviar porque falta el consentimiento de las
/// dos personas. No culpa ni alarma: dice qué pasa (tu salida solo la ves tú) y
/// ofrece un botón que lleva al modo pareja. Se usa en «Por revisar».
library;

import 'package:flutter/material.dart';

import '../valores_diseno.dart';
import 'piezas_pareja.dart';
import 'textos_pareja.dart';

/// Aviso «Activa el modo pareja» con su botón.
class AvisoActivaModoPareja extends StatelessWidget {
  const AvisoActivaModoPareja({
    super.key,
    this.alIrAlModo,
    this.puedeActivar = true,
  });

  /// Lleva a la tarjeta del modo pareja. Sin él, el botón no se dibuja.
  final VoidCallback? alIrAlModo;

  /// Este equipo puede activar el modo pareja; la laptop solo lo ve, y en su
  /// lugar el aviso dice dónde activarlo.
  final bool puedeActivar;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    final conBoton = puedeActivar && alIrAlModo != null;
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
                label:
                    'Aviso: ${TextosPareja.avisoActivaTitulo}. '
                    '${TextosPareja.avisoActivaCuerpo}',
                excludeSemantics: true,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline, size: 20, color: v.alerta),
                    SizedBox(width: e),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Aviso: ${TextosPareja.avisoActivaTitulo}',
                            style: v.lectura(
                              tamano: 15,
                              peso: FontWeight.w700,
                              color: v.textoFuerte,
                            ),
                          ),
                          SizedBox(height: e * 0.5),
                          Text(
                            TextosPareja.avisoActivaCuerpo,
                            style: v.lectura(tamano: 14, color: v.texto),
                          ),
                          if (!puedeActivar) ...[
                            SizedBox(height: e * 0.5),
                            Text(
                              TextosPareja.avisoActivaLaptop,
                              style: v.lectura(
                                tamano: 14,
                                peso: FontWeight.w600,
                                color: v.textoFuerte,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (conBoton) ...[
                SizedBox(height: e * 1.5),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FilledButton.icon(
                    key: const ValueKey('pareja-ir-al-modo'),
                    onPressed: alIrAlModo,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(
                        zonaTactilPareja,
                        altoAccionPareja,
                      ),
                    ),
                    icon: const Icon(Icons.group_outlined, size: 20),
                    label: const Text(TextosPareja.irAlModo),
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
