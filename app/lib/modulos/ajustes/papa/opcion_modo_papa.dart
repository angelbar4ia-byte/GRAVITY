/// Ajustes › «Módulo de Papá y Cuidados»: el interruptor local que oculta (o
/// vuelve a mostrar) todo lo de Papá y de Cuidados en este equipo
/// (`nucleo/papa/modo_papa.dart`). Apagado por omisión. No cambia permisos ni
/// borra nada: los datos siguen guardados.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../nucleo/contratos/roles.dart';
import '../../../nucleo/papa/modo_papa.dart';
import '../../../nucleo/permisos/permisos.dart';

/// Quién ve la opción: quien administra Ajustes (el dueño) y no es una cuenta
/// de solo lectura.
bool puedeCambiarModoPapa(Rol rol, {bool esMaestra = false}) =>
    !esSoloLectura(rol, esMaestra: esMaestra) &&
    puede(rol, Modulo.ajustes, Accion.administrar);

class OpcionModoPapa extends ConsumerWidget {
  const OpcionModoPapa({super.key, required this.rol, this.esMaestra = false});

  final Rol rol;
  final bool esMaestra;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!puedeCambiarModoPapa(rol, esMaestra: esMaestra)) {
      return const SizedBox.shrink();
    }
    final conectado = ref.watch(modoPapaConectadoProvider);
    return SwitchListTile(
      key: const ValueKey('ajustes-modo-papa'),
      secondary: const Icon(Icons.volunteer_activism_outlined),
      title: const Text('Módulo de Papá y Cuidados'),
      subtitle: Text(
        conectado ? textoModoPapaConectado : textoModoPapaDesconectado,
      ),
      value: conectado,
      onChanged: (encender) async {
        final notificador = ref.read(modoPapaConectadoProvider.notifier);
        if (!encender) {
          notificador.fijar(false);
          return;
        }
        final confirmado = await showDialog<bool>(
          context: context,
          builder: (contexto) => AlertDialog(
            key: const ValueKey('confirmar-modo-papa'),
            title: const Text('¿Reactivar el módulo de Papá y Cuidados?'),
            content: const Text(
              'Volverán en este equipo las pantallas, los avisos y las '
              'órdenes de Papá y de Cuidados. Los datos nunca se borraron.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(contexto).pop(false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                key: const ValueKey('confirmar-modo-papa-si'),
                onPressed: () => Navigator.of(contexto).pop(true),
                child: const Text('Reactivar'),
              ),
            ],
          ),
        );
        if (confirmado ?? false) notificador.fijar(true);
      },
    );
  }
}
