/// Pantalla neutra para quien solo tenía Cuidados (la cuidadora) mientras el
/// módulo de Papá y Cuidados está desconectado (`nucleo/papa/modo_papa.dart`).
/// No lleva datos ni cifras: solo dice que la cuenta no está activa por ahora y
/// deja salir.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../nucleo/contratos/dispositivo.dart';
import '../../nucleo/papa/modo_papa.dart';
import '../../nucleo/sesion/proveedores_sesion.dart';
import '../../nucleo/tablet/controlador_tablet.dart';
import '../dispositivo.dart';

class PantallaCuentaInactiva extends ConsumerWidget {
  const PantallaCuentaInactiva({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = Theme.of(context);
    final esTablet =
        ref.watch(tipoDispositivoProvider) == TipoDispositivo.tablet;
    return Scaffold(
      key: const ValueKey('cuenta-inactiva'),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.pause_circle_outline,
                    size: 56,
                    color: tema.colorScheme.primary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    textoCuentaNoActiva,
                    textAlign: TextAlign.center,
                    style: tema.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    key: const ValueKey('cuenta-inactiva-salir'),
                    onPressed: () => esTablet
                        ? ref
                              .read(controladorTabletProvider.notifier)
                              .volverAlReposo()
                        : ref.read(servicioSesionProvider).salir(),
                    icon: const Icon(Icons.logout),
                    label: Text(esTablet ? 'Volver' : 'Salir'),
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
