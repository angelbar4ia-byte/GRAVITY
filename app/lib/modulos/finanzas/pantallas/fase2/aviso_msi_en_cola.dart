/// «Se guardó en cola»: lo que se le dice a la persona cuando una compra a
/// meses (MSI) **no llegó al servidor todavía** (sin señal, o porque el límite
/// de la tarjeta aún no deja pasar la compra).
///
/// La compra queda guardada en este equipo y sube sola por la cola: se
/// reintenta hasta **24 horas** y, si sigue sin pasar, queda en «Por revisar»
/// para que la persona decida. Si antes registra un abono a la tarjeta, puede
/// pasar sola. Tono calmado y sin culpa: no hay nada que hacer ahora.
/// Sin cifras ni nombres (nada de esto va a voz ni a IA).
library;

import 'package:flutter/material.dart';

import '../../../../diseno/diseno.dart';

const String tituloMsiEnCola = 'Se guardó en cola';

const String textoMsiEnColaGuardada =
    'Tu compra a meses quedó guardada en este equipo y aún no llega al '
    'servidor. Puede ser que no haya señal o que el límite de la tarjeta '
    'todavía no deje pasar la compra.';

const String textoMsiEnColaReintento =
    'La app lo reintentará sola hasta por 24 horas. Si sigue sin pasar, '
    'quedará en «Por revisar» para que decidas qué hacer.';

const String textoMsiEnColaAbono =
    'Si registras un abono a la tarjeta antes, puede pasar sola.';

const String textoMsiEnColaTranquilo = 'No tienes que hacer nada ahora.';

/// El cuerpo del aviso (también sirve dentro de otra hoja).
class CuerpoAvisoMsiEnCola extends StatelessWidget {
  const CuerpoAvisoMsiEnCola({super.key});

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final estilo = v.lectura(tamano: 14, color: v.texto);
    final e = v.espacio;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.schedule_outlined, size: 20, color: v.alerta),
              SizedBox(width: e),
              Expanded(child: Text(textoMsiEnColaGuardada, style: estilo)),
            ],
          ),
          SizedBox(height: e),
          Text(
            textoMsiEnColaReintento,
            key: const ValueKey('msi-en-cola-reintento'),
            style: estilo,
          ),
          SizedBox(height: e),
          Text(
            textoMsiEnColaAbono,
            key: const ValueKey('msi-en-cola-abono'),
            style: estilo,
          ),
          SizedBox(height: e),
          Text(
            textoMsiEnColaTranquilo,
            style: v.lectura(tamano: 13, color: v.textoTenue),
          ),
        ],
      ),
    );
  }
}

/// El diálogo del aviso: un botón «Entendido» de 48 dp.
class DialogoMsiEnCola extends StatelessWidget {
  const DialogoMsiEnCola({super.key});

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const ValueKey('aviso-msi-en-cola'),
    scrollable: true,
    title: Semantics(header: true, child: const Text(tituloMsiEnCola)),
    content: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 480),
      child: const CuerpoAvisoMsiEnCola(),
    ),
    actions: [
      FilledButton(
        key: const ValueKey('msi-en-cola-entendido'),
        style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Entendido'),
      ),
    ],
  );
}

/// Muestra el aviso «Se guardó en cola».
Future<void> mostrarAvisoMsiEnCola(BuildContext context) => showDialog<void>(
  context: context,
  builder: (_) => const DialogoMsiEnCola(),
);
