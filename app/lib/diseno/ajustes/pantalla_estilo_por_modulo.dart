/// Ajustes › Apariencia › Estilo por módulo (DISENO_UX_UI, sección 5): para
/// cada módulo y submódulo, tres opciones: **Automática** (la personalidad de la
/// tabla), **Igual al estilo global** o **Elegir otro estilo** (decisión del
/// dueño, 9/dic/2026).
///
/// Reglas:
/// - La bici, el entrenamiento y Cuidados conservan siempre su alto contraste
///   (excepción por función), con cualquier estilo.
/// - Solo se ofrecen los estilos que cumplen el contraste mínimo de día y de
///   noche ([estilosParaModulosProvider]); ningún módulo puede quedar con uno
///   que no.
/// - La tablet pública de la casa tiene su propio estilo y **no** muestra esta
///   pantalla (equipo sin persona en pantalla: [claveHogar]).
/// - Cuidados no aparece mientras el módulo de Papá esté desconectado (D32).
/// - GRAVITY (la pantalla principal) es el estilo global: no tiene fila.
///
/// Lo elegido se guarda por persona en el almacén de apariencia. Nada de aquí
/// usa colores fijos: todo sale del tema.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../nucleo/contratos/roles.dart';
import '../../nucleo/papa/modo_papa.dart';
import '../almacen_apariencia.dart';
import '../componentes/etiqueta_panel.dart';
import '../estilo.dart';
import '../personalidad_modulo.dart';
import '../proveedores.dart';
import '../valores_diseno.dart';

/// Nombre visible de cada destino (sección 5).
const Map<Modulo, String> nombresModulos = {
  Modulo.finanzas: 'Finanzas',
  Modulo.habitos: 'Hábitos',
  Modulo.cuidados: 'Cuidados',
  Modulo.alimentacion: 'Alimentación',
  Modulo.casa: 'Casa',
  Modulo.ajustes: 'Ajustes',
};

const Map<Submodulo, String> nombresSubmodulos = {
  Submodulo.espiritual: 'Hábitos › Espiritual',
  Submodulo.entrenamiento: 'Hábitos › Entrenamiento',
  Submodulo.bici: 'Hábitos › Bici',
  Submodulo.ingles: 'Hábitos › Inglés',
  Submodulo.habitosEliminar: 'Hábitos › Hábitos a eliminar',
  Submodulo.desarrollador: 'Ajustes › Desarrollador',
};

/// Los destinos que se muestran, en el orden de la sección 5. Sin GRAVITY (es
/// el estilo global) y, con [papaConectado] en falso, sin Cuidados (D32).
List<DestinoPersonalidad> destinosVisibles({required bool papaConectado}) => [
  for (final modulo in nombresModulos.keys)
    if (modulo != Modulo.cuidados || papaConectado) ...[
      DestinoPersonalidad(modulo),
      for (final sub in Submodulo.values)
        if (sub.modulo == modulo) DestinoPersonalidad(modulo, sub),
    ],
];

/// La pantalla completa (con barra y botón para volver).
class PantallaEstiloPorModulo extends StatelessWidget {
  const PantallaEstiloPorModulo({super.key});

  /// La abre encima de Ajustes › Apariencia.
  static Future<void> abrir(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const PantallaEstiloPorModulo()),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Estilo por módulo')),
    body: const SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(16),
        child: SeccionEstiloPorModulo(),
      ),
    ),
  );
}

/// El contenido: una fila por módulo y submódulo. En la tablet pública de la
/// casa solo explica que usa su propio estilo.
class SeccionEstiloPorModulo extends ConsumerWidget {
  const SeccionEstiloPorModulo({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    if (ref.watch(claveAparienciaProvider) == claveHogar) {
      return Text(
        'La tablet de la casa tiene su propio estilo.',
        key: const ValueKey('estilo-modulo-hogar'),
        style: v.lectura(color: v.textoTenue),
      );
    }
    final papa = ref.watch(modoPapaConectadoProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Cada módulo puede seguir su personalidad (Automática), usar el '
          'estilo global (Igual al estilo) o tener otro estilo solo para él. '
          'La bici y el entrenamiento siempre van en alto contraste, con '
          'cualquier estilo.',
          style: v.lectura(tamano: 14, color: v.textoTenue),
        ),
        SizedBox(height: e * 2),
        const EtiquetaPanel('Módulos'),
        SizedBox(height: e),
        for (final destino in destinosVisibles(papaConectado: papa))
          FilaEstiloModulo(
            key: ValueKey('fila-${destino.id}'),
            destino: destino,
          ),
      ],
    );
  }
}

/// Una fila: nombre, personalidad automática y las tres opciones; con «Elegir
/// otro estilo», los estilos que se pueden dar al módulo.
class FilaEstiloModulo extends ConsumerWidget {
  const FilaEstiloModulo({super.key, required this.destino});

  final DestinoPersonalidad destino;

  String get _nombre =>
      nombresSubmodulos[destino.submodulo] ?? nombresModulos[destino.modulo]!;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ValoresDiseno.de(context);
    final e = v.espacio;
    final eleccion = ref.watch(
      opcionesPersonalidadProvider.select((m) => eleccionEfectiva(m, destino)),
    );
    final estilos = ref.watch(estilosParaModulosProvider);
    final global = ref.watch(estiloProvider);
    final automatica = destino.automatica;
    final notifier = ref.read(opcionesPersonalidadProvider.notifier);

    void fijar(OpcionPersonalidad opcion, [String? estiloId]) {
      notifier.fijar(
        destino.modulo,
        opcion,
        submodulo: destino.submodulo,
        estiloId: estiloId,
      );
    }

    final selector = Semantics(
      label: 'Estilo de $_nombre',
      child: DropdownButton<OpcionPersonalidad>(
        key: ValueKey('personalidad-${destino.id}'),
        value: eleccion.opcion,
        isExpanded: true,
        underline: const SizedBox(),
        onChanged: (nueva) {
          if (nueva == null) return;
          if (nueva == OpcionPersonalidad.otroEstilo) {
            // Empieza por el estilo que ya tenía; si no, el global (si se
            // puede) o el primero que cumple el contraste.
            final inicial =
                eleccion.estiloId ??
                (estilos.any((s) => s.id == global.id)
                    ? global.id
                    : estilos.first.id);
            fijar(nueva, inicial);
          } else {
            fijar(nueva);
          }
        },
        items: const [
          DropdownMenuItem(
            value: OpcionPersonalidad.automatica,
            child: Text('Automática', overflow: TextOverflow.ellipsis),
          ),
          DropdownMenuItem(
            value: OpcionPersonalidad.igualAlEstilo,
            child: Text('Igual al estilo', overflow: TextOverflow.ellipsis),
          ),
          DropdownMenuItem(
            value: OpcionPersonalidad.otroEstilo,
            child: Text('Elegir otro estilo', overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );

    return Padding(
      padding: EdgeInsets.symmetric(vertical: e * 1.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(_nombre, style: v.lectura(color: v.textoFuerte)),
          Text(
            automatica.tieneExcepciones
                ? '${automatica.nombre} · siempre en alto contraste'
                : automatica.nombre,
            style: v.lectura(tamano: 13, color: v.textoTenue),
          ),
          selector,
          if (eleccion.opcion == OpcionPersonalidad.otroEstilo) ...[
            SizedBox(height: e),
            Wrap(
              spacing: e,
              runSpacing: e,
              children: [
                for (final Estilo estilo in estilos)
                  ChoiceChip(
                    key: ValueKey('estilo-modulo-${destino.id}-${estilo.id}'),
                    label: Text(estilo.nombre),
                    selected: estilo.id == eleccion.estiloId,
                    onSelected: (_) =>
                        fijar(OpcionPersonalidad.otroEstilo, estilo.id),
                  ),
              ],
            ),
          ],
          if (automatica.tieneExcepciones &&
              eleccion.opcion != OpcionPersonalidad.automatica) ...[
            SizedBox(height: e),
            Text(
              'Sigue en alto contraste: es una excepción por función.',
              key: ValueKey('excepcion-${destino.id}'),
              style: v.lectura(tamano: 13, color: v.textoTenue),
            ),
          ],
        ],
      ),
    );
  }
}
