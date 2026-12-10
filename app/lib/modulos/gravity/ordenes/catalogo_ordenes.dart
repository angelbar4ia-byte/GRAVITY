/// El catálogo de la barra de órdenes de GRAVITY (solo navegación, sin IA).
///
/// Es el de la plataforma (`herramientasNavegacion`) más las órdenes de Hábitos
/// de la Fase 8 que todavía no están registradas en `nucleo/herramientas`: el
/// entrenamiento (`orden_entrenamiento.dart`) y la bicicleta
/// (`orden_bicicleta.dart`). Cuando la plataforma las registre, aquí se dejan
/// pasar sin repetirlas y este archivo no cambia.
///
/// **Es el registro de la barra, no el de la conversación con la IA**
/// (`registroDeGravity`): estas órdenes no se ofrecen al asistente en la nube a
/// propósito (D3, D13: ni el nombre «entrenamiento» ni el de «bicicleta» salen
/// del dispositivo). Hasta que el dueño decida si la IA puede nombrar
/// herramientas, la decisión es la conservadora: no.
library;

import '../../../nucleo/contratos/roles.dart';
import '../../../nucleo/herramientas/herramientas.dart';
import 'orden_bicicleta.dart';
import 'orden_entrenamiento.dart';

/// Órdenes de Hábitos de la Fase 8 que define la barra, en el orden en que se
/// sugieren (después de lo último de Hábitos).
final List<HerramientaNavegacion> ordenesDeHabitosFase8 = List.unmodifiable([
  herramientaAbrirEntrenamientoHabitos,
  herramientaAbrirBicicletaHabitos,
]);

/// El catálogo de la barra de órdenes: el de la plataforma más
/// [ordenesDeHabitosFase8], sin repetir las que `nucleo/herramientas` ya
/// registre. Van después de lo último de Hábitos, que es donde se sugieren.
List<HerramientaNavegacion> catalogoDeOrdenes() {
  final base = herramientasNavegacion;
  final nombres = {for (final h in base) h.nombre};
  final faltan = [
    for (final h in ordenesDeHabitosFase8)
      if (!nombres.contains(h.nombre)) h,
  ];
  if (faltan.isEmpty) return base;
  final ultimaDeHabitos = base.lastIndexWhere(
    (h) => h.modulo == Modulo.habitos,
  );
  return List.unmodifiable([
    ...base.take(ultimaDeHabitos + 1),
    ...faltan,
    ...base.skip(ultimaDeHabitos + 1),
  ]);
}

/// Registro de la barra: las herramientas de [catalogoDeOrdenes]. Es el
/// registro con el que la barra ejecuta una orden; el del panel de conversación
/// con la IA (`registroDeGravity`) no las lleva a propósito.
RegistroHerramientas registroDeOrdenes() =>
    RegistroHerramientas(catalogoDeOrdenes());
