/// Modo Casa de la tablet (D14, `DISENO_UX_UI.md` sección 11): cuenta de rol
/// Casa, sin dinero ni datos clínicos. Arriba se elige el contexto; a un lado,
/// quién usa la tablet (entra con su PIN).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../nucleo/contratos/roles.dart';
import '../../nucleo/papa/modo_papa.dart';
import '../../nucleo/permisos/permisos.dart';
import '../../nucleo/sesion/proveedores_sesion.dart';
import '../../nucleo/tablet/controlador_tablet.dart';
import '../../nucleo/tablet/usuarios_tablet.dart';
import '../navegacion.dart';
import 'dialogo_agregar_persona.dart';
import 'dialogo_pin.dart';
import 'registro_tablet_casa.dart';

/// Tarjetas de cada contexto. Lo que la cuenta Casa todavía no puede mostrar
/// (D3, D23: sin dinero, sin datos clínicos, sin Alimentación) lo dice así, sin
/// prometer una fase. Hábitos es personal: se abre con nombre y PIN.
/// Título de la tarjeta de Cuidados del contexto general (se oculta con el
/// módulo de Papá y Cuidados desconectado).
const String tarjetaTurnoDeCuidados = 'Turno de cuidados';

const Map<String, List<(String, String)>> tarjetasPorContexto = {
  'general': [
    ('Hoy en la casa', 'Aún no hay nada del día de la casa por mostrar.'),
    ('Avisos', 'Sin avisos por ahora.'),
    (tarjetaTurnoDeCuidados, 'Entra con tu PIN para ver tu turno.'),
  ],
  'cocina': [
    (
      'Receta paso a paso',
      'Todavía no se muestra en la tablet de la casa; búscala en Alimentación '
          'con tu PIN.',
    ),
    (
      'Lista de compras',
      'Todavía no se muestra en la tablet de la casa; se usa en Alimentación '
          'desde el teléfono.',
    ),
  ],
  // Mi gimnasio (Fase 8, PG-17): con nombre y PIN, cada persona abre su
  // Entrenamiento de hoy y su sesión; la sesión retiene la tablet 10 minutos
  // desde el último toque. Las molestias nunca están aquí.
  'gimnasio': [
    (
      'Serie y descanso',
      'Elige tu nombre y escribe tu PIN para abrir tu entrenamiento de hoy. '
          'Aquí ves tu serie y tu descanso; las molestias están solo en tu '
          'teléfono y aquí no se tienen en cuenta.',
    ),
  ],
  'cuidados': [
    (
      'Recordatorios del turno',
      'Todavía no se muestran aquí; sin nombres ni medicamentos cuando '
          'lleguen.',
    ),
    ('Mi turno', 'La cuidadora entra con su PIN para ver su turno.'),
  ],
};

IconData iconoDeContexto(String id) => switch (id) {
  'cocina' => Icons.soup_kitchen_outlined,
  'gimnasio' => Icons.fitness_center,
  'cuidados' => Icons.volunteer_activism_outlined,
  _ => Icons.home_outlined,
};

class PantallaModoCasa extends ConsumerWidget {
  const PantallaModoCasa({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final estado = ref.watch(controladorTabletProvider);
    final papa = ref.watch(modoPapaConectadoProvider);
    final tema = Theme.of(context);
    // Con el módulo de Papá y Cuidados desconectado no hay contexto de
    // Cuidados: si era el elegido, se muestra el general.
    final contexto = !papa && estado.configuracion.contexto == 'cuidados'
        ? 'general'
        : estado.configuracion.contexto;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.blur_circular, color: tema.colorScheme.primary),
                  const SizedBox(width: 8),
                  Text('GRAVITY · Casa', style: tema.textTheme.titleLarge),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      children: [
                        for (final modulo in modulosNavegables(
                          Rol.casa,
                          papaConectado: papa,
                        ))
                          TextButton.icon(
                            onPressed: () => context.go(rutaDeModulo(modulo)),
                            icon: Icon(iconoDeModulo(modulo)),
                            label: Text(nombreModulo(modulo)),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _SelectorContexto(actual: contexto, papa: papa),
              const SizedBox(height: 16),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, limites) {
                    final horizontal = limites.maxWidth > limites.maxHeight;
                    final contenido = _ContenidoContexto(
                      contexto: contexto,
                      papa: papa,
                    );
                    final personas = _SelectorPersona(
                      estado: estado,
                      papa: papa,
                    );
                    return horizontal
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(flex: 3, child: contenido),
                              const SizedBox(width: 24),
                              Expanded(flex: 2, child: personas),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: contenido),
                              const SizedBox(height: 16),
                              Expanded(child: personas),
                            ],
                          );
                  },
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 56,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: FilledButton.tonalIcon(
                        key: const ValueKey('escribir-a-gravity'),
                        onPressed: () => escribirAGravityEnTabletCasa(context),
                        icon: const Icon(Icons.chat_bubble_outline),
                        label: const Text('Escribir a GRAVITY'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    FilledButton.icon(
                      key: const ValueKey('registrar-tablet-casa'),
                      onPressed: () => mostrarRegistrarEnTabletCasa(context),
                      icon: const Icon(Icons.add_circle_outline),
                      label: const Text('Registrar'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SelectorContexto extends ConsumerWidget {
  const _SelectorContexto({required this.actual, required this.papa});

  final String actual;
  final bool papa;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final contexto in contextosCasa)
        if (papa || contexto.id != 'cuidados')
          ChoiceChip(
            avatar: Icon(iconoDeContexto(contexto.id)),
            label: Text(contexto.nombre),
            selected: contexto.id == actual,
            onSelected: (_) => ref
                .read(controladorTabletProvider.notifier)
                .elegirContexto(contexto.id),
          ),
    ],
  );
}

class _ContenidoContexto extends StatelessWidget {
  const _ContenidoContexto({required this.contexto, required this.papa});

  final String contexto;
  final bool papa;

  @override
  Widget build(BuildContext context) {
    final tarjetas =
        tarjetasPorContexto[contexto] ?? tarjetasPorContexto['general']!;
    return ListView(
      children: [
        for (final (titulo, detalle) in tarjetas)
          // «Turno de cuidados» no se muestra con el módulo desconectado.
          if (papa || titulo != tarjetaTurnoDeCuidados)
            Card(
              child: ListTile(
                title: Text(titulo),
                subtitle: Text(detalle),
                minTileHeight: 64,
              ),
            ),
      ],
    );
  }
}

class _SelectorPersona extends ConsumerWidget {
  const _SelectorPersona({required this.estado, required this.papa});

  final EstadoTablet estado;
  final bool papa;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = Theme.of(context);
    final demostracion = ref.watch(servicioSesionProvider).esDemostracion;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('¿Quién usa la tablet?', style: tema.textTheme.titleMedium),
            if (demostracion)
              Text(
                'Demostración: el PIN es ${ControladorTablet.pinDeDemostracion}.',
                style: tema.textTheme.bodySmall,
              ),
            const SizedBox(height: 8),
            Expanded(
              child: !estado.cargado
                  ? const Center(child: CircularProgressIndicator())
                  : estado.usuarios.isEmpty
                  ? const Center(
                      child: Text(
                        'Aún no hay personas en esta tablet.',
                        textAlign: TextAlign.center,
                      ),
                    )
                  : ListView(
                      children: [
                        for (final usuario in estado.usuarios)
                          if (papa || !rolInactivoSinPapa(usuario.rol))
                            ListTile(
                              leading: CircleAvatar(
                                child: Text(
                                  usuario.nombre.characters.first.toUpperCase(),
                                ),
                              ),
                              title: Text(usuario.nombre),
                              subtitle: Text(nombreRol(usuario.rol)),
                              minTileHeight: 56,
                              onTap: () => mostrarDialogoPin(context, usuario),
                            ),
                      ],
                    ),
            ),
            TextButton.icon(
              onPressed: () => mostrarDialogoAgregarPersona(context),
              icon: const Icon(Icons.person_add_alt),
              label: const Text('Agregar persona'),
            ),
          ],
        ),
      ),
    );
  }
}
