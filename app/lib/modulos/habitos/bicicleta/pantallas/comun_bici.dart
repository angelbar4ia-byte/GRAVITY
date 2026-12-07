/// Piezas comunes de las pantallas de «Bicicleta»: marco, estados de carga,
/// avisos con *Deshacer* y diálogos.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/bicicleta/acceso_bicicleta.dart';
import '../../../../app/pantallas/marco_pantalla.dart';
import '../../../../diseno/bici/bici.dart' as ui;
import '../../../../diseno/personalidad_modulo.dart';
import '../../../../diseno/tema_modulo.dart';
import '../../../../nucleo/contratos/roles.dart';
import '../../../../nucleo/contratos/rutas.dart';
import 'textos_habitos_bici.dart';

/// El marco de una pantalla de «Bicicleta»: título, regreso a la entrada y, en
/// las pantallas en movimiento (B4), la personalidad Sport.
class MarcoBici extends ConsumerWidget {
  const MarcoBici({
    super.key,
    required this.destino,
    required this.cuerpo,
    this.sport = false,
    this.acciones = const [],
  });

  final DestinoBici destino;
  final Widget cuerpo;
  final bool sport;
  final List<Widget> acciones;

  @override
  Widget build(BuildContext context, WidgetRef ref) => TemaModulo(
    modulo: Modulo.habitos,
    submodulo: sport ? Submodulo.bici : null,
    child: MarcoPantalla(
      titulo: destino.titulo,
      rutaAnterior: destino == DestinoBici.hoy
          ? Rutas.habitos
          : RutasBicicleta.hoy,
      acciones: acciones,
      cuerpo: SafeArea(child: AnchoCentradoBici(child: cuerpo)),
    ),
  );
}

/// Centra el contenido con un ancho cómodo en la laptop y la tablet.
class AnchoCentradoBici extends StatelessWidget {
  const AnchoCentradoBici({super.key, required this.child, this.ancho = 760});

  final Widget child;
  final double ancho;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: ancho),
      child: child,
    ),
  );
}

/// Un `AsyncValue` con los estados de la pantalla (cargando y error con
/// *Reintentar*; nunca reintenta solo).
Widget vistaAsincronaBici<T>(
  AsyncValue<T> v, {
  required Widget Function(T datos) listo,
  required VoidCallback alReintentar,
}) => v.when(
  data: listo,
  loading: () => const Center(
    child: ui.CuerpoEstadoBici(estado: ui.EstadoVistaBici.cargando),
  ),
  error: (_, _) => Center(
    child: ui.CuerpoEstadoBici(
      estado: ui.EstadoVistaBici.error,
      alReintentar: alReintentar,
    ),
  ),
);

/// Sin sesión en este equipo.
class SinPersonaBici extends StatelessWidget {
  const SinPersonaBici({super.key});

  @override
  Widget build(BuildContext context) => const Center(
    child: ui.CuerpoEstadoBici(
      estado: ui.EstadoVistaBici.vacio,
      mensajes: ui.MensajesEstadoBici(vacio: TextosHabitosBici.sinSesion),
    ),
  );
}

/// Un aviso breve; con [alDeshacer], *Deshacer*.
void avisarBici(
  BuildContext context,
  String texto, {
  Future<void> Function()? alDeshacer,
}) {
  final m = ScaffoldMessenger.maybeOf(context);
  if (m == null) return;
  m
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(texto),
        action: alDeshacer == null
            ? null
            : SnackBarAction(
                label: ui.TextosBici.deshacer,
                onPressed: () => alDeshacer(),
              ),
      ),
    );
}

/// Una pregunta de sí o no (la persona confirma lo que cambia).
Future<bool> confirmarBici(
  BuildContext context, {
  required String titulo,
  required String texto,
  String si = TextosHabitosBici.confirmar,
}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(titulo),
      content: Text(texto),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(c).pop(false),
          child: const Text(TextosHabitosBici.cancelar),
        ),
        FilledButton(
          onPressed: () => Navigator.of(c).pop(true),
          child: Text(si),
        ),
      ],
    ),
  );
  return r ?? false;
}

/// Va a otra pantalla de la bicicleta.
void irABici(BuildContext context, DestinoBici d) => context.go(d.ruta);
