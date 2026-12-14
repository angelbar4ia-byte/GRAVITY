/// El «dock» de la pantalla de voz (spec fase-8 registro por voz, 3.2): botón
/// de micrófono grande (72 dp), una línea de estado, el campo para escribir y
/// «Guardar todo». A letra 2.0 pasa a dos filas y **nunca ocupa más del 40 %**
/// de la altura (la lista queda desplazable; el dock no se desborda).
///
/// Sin micrófono (puerta cerrada), **no hay botón de micrófono**.
library;

import 'package:flutter/material.dart';

import '../../../../diseno/diseno.dart';

/// Alto mínimo del botón de micrófono (spec 3.2).
const double altoMicrofono = 72;

class DockVoz extends StatelessWidget {
  const DockVoz({
    super.key,
    required this.estado,
    required this.conMicrofono,
    required this.escuchando,
    required this.ocupado,
    required this.alTocarMicrofono,
    required this.escribiendo,
    required this.campo,
    required this.alEnviar,
    required this.cantidadParaGuardar,
    required this.alGuardar,
    this.textoDeGuardarDeshabilitado,
    this.focoGuardar,
  });

  /// Para llevar el foco al botón cuando la voz dice «guardar» (no guarda).
  final FocusNode? focoGuardar;

  final String estado;
  final bool conMicrofono;
  final bool escuchando;
  final bool ocupado;
  final VoidCallback alTocarMicrofono;
  final bool escribiendo;
  final TextEditingController campo;
  final VoidCallback alEnviar;
  final int cantidadParaGuardar;

  /// `null` si «Guardar todo» está deshabilitado.
  final VoidCallback? alGuardar;
  final String? textoDeGuardarDeshabilitado;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final alto = MediaQuery.sizeOf(context).height;
    return Material(
      color: v.panel,
      elevation: 0,
      shape: Border(top: BorderSide(color: v.borde, width: v.grosorBorde)),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: alto * 0.4),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (conMicrofono) ...[
                      BotonMicrofono(
                        escuchando: escuchando,
                        habilitado: !ocupado,
                        alTocar: alTocarMicrofono,
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          estado,
                          key: const ValueKey('voz-estado'),
                          style: v.lectura(tamano: 15, color: v.texto),
                        ),
                      ),
                    ),
                  ],
                ),
                if (escribiendo)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: TextField(
                            key: const ValueKey('voz-campo-escribir'),
                            controller: campo,
                            minLines: 1,
                            maxLines: 3,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => alEnviar(),
                            // S6: el campo no aprende de la persona.
                            enableSuggestions: false,
                            autocorrect: false,
                            enableIMEPersonalizedLearning: false,
                            smartDashesType: SmartDashesType.disabled,
                            smartQuotesType: SmartQuotesType.disabled,
                            contextMenuBuilder: _menuSinPegar,
                            decoration: const InputDecoration(
                              labelText: 'Escribe la frase',
                            ),
                          ),
                        ),
                        IconButton(
                          key: const ValueKey('voz-enviar'),
                          tooltip: 'Enviar la frase',
                          constraints: const BoxConstraints(
                            minWidth: zonaTactilMinima,
                            minHeight: zonaTactilMinima,
                          ),
                          icon: const Icon(Icons.send),
                          onPressed: alEnviar,
                        ),
                      ],
                    ),
                  ),
                if (cantidadParaGuardar > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: FilledButton.icon(
                      key: const ValueKey('voz-guardar-todo'),
                      focusNode: focoGuardar,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(zonaTactilMinima),
                      ),
                      onPressed: alGuardar,
                      icon: const Icon(Icons.check),
                      label: Text('Guardar todo ($cantidadParaGuardar)'),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// El menú del campo de escribir sin «Pegar» (S6: sin portapapeles).
Widget _menuSinPegar(BuildContext context, EditableTextState estado) =>
    AdaptiveTextSelectionToolbar.buttonItems(
      anchors: estado.contextMenuAnchors,
      buttonItems: [
        for (final i in estado.contextMenuButtonItems)
          if (i.type != ContextMenuButtonType.paste) i,
      ],
    );

class BotonMicrofono extends StatefulWidget {
  const BotonMicrofono({
    super.key,
    required this.escuchando,
    required this.habilitado,
    required this.alTocar,
  });

  final bool escuchando;
  final bool habilitado;
  final VoidCallback alTocar;

  @override
  State<BotonMicrofono> createState() => _BotonMicrofonoState();
}

class _BotonMicrofonoState extends State<BotonMicrofono>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulso = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void dispose() {
    _pulso.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    // «Reducir movimiento» del sistema: el micrófono no pulsa (prueba 56).
    final animar = widget.escuchando && !MediaQuery.disableAnimationsOf(context);
    if (animar && !_pulso.isAnimating) {
      _pulso.repeat(reverse: true);
    } else if (!animar && _pulso.isAnimating) {
      _pulso.stop();
      _pulso.value = 0;
    }
    return Semantics(
      button: true,
      enabled: widget.habilitado,
      label: widget.escuchando ? 'Detener el micrófono' : 'Hablar',
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: _pulso,
        builder: (context, hijo) => Transform.scale(
          scale: 1 + 0.08 * _pulso.value,
          child: hijo,
        ),
        child: SizedBox(
          width: altoMicrofono,
          height: altoMicrofono,
          child: Material(
            color: widget.escuchando ? v.alerta : v.acento,
            shape: const CircleBorder(),
            child: InkWell(
              key: const ValueKey('voz-microfono'),
              customBorder: const CircleBorder(),
              onTap: widget.habilitado ? widget.alTocar : null,
              child: Icon(
                widget.escuchando ? Icons.stop : Icons.mic,
                size: 36,
                color: v.sobreAcento,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
