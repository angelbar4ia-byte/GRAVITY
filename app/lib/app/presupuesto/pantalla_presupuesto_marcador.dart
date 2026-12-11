/// Marcador de la sección Presupuesto (Fase 8, etapa 3). La etapa 4 la
/// reemplaza por la pantalla real (Hoy, Armar, Mes y «Primera vez»).
library;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../modulos/finanzas/pantallas/laptop/marco_laptop.dart';
import '../../nucleo/herramientas/navegacion.dart' show RutasDeHerramientas;

/// `true` cuando el teléfono ya tiene su pantalla de Presupuesto (decisión del
/// dueño, 12/dic/2026: en el teléfono también se crean conceptos y se editan
/// montos). La define la etapa 4; mientras sea `false`, la ruta
/// `/finanzas/presupuesto` solo existe en la laptop y el teléfono vuelve al
/// inicio de Finanzas. La tablet de la casa y la cuidadora nunca la tienen.
const bool presupuestoEnTelefonoListo = false;

class PantallaPresupuestoMarcador extends StatelessWidget {
  const PantallaPresupuestoMarcador({super.key});

  @override
  Widget build(BuildContext context) {
    final pestana = GoRouterState.of(context).uri.queryParameters['pestana'];
    final primeraVez = pestana == RutasDeHerramientas.pestanaPrimeraVez;
    return MarcoFinanzasLaptop(
      seccion: SeccionFinanzas.presupuesto,
      builder: (context, c) => SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Align(
          alignment: Alignment.topLeft,
          child: Column(
            key: const ValueKey('presupuesto-marcador'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Presupuesto: en construcción',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (primeraVez) ...[
                const SizedBox(height: 8),
                const Text(
                  'Primera vez: en construcción',
                  key: ValueKey('presupuesto-primera-vez'),
                ),
                const SizedBox(height: 8),
                // Mientras llega «Primera vez», el asistente de la Fase 1
                // sigue a mano (solo quien administra el libro).
                if (c.puedeAdministrar)
                  OutlinedButton(
                    key: const ValueKey('presupuesto-asistente-actual'),
                    onPressed: () => context.go(
                      RutasDeHerramientas.asistenteActualFinanzas,
                    ),
                    child: const Text('Abrir el asistente actual'),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
