/// Orden de navegación «abre la bici» (Fase 8, Hábitos · Bicicleta de los sábados).
///
/// docs/specs/fase-8-habitos-bicicleta.md, 7, 8 (fila B6) y 9 (CA-B-27 y 32): la
/// herramienta `habitos.abrir_bicicleta` **solo navega** a la pantalla de la
/// bicicleta de Hábitos. No lee salidas, kilómetros, mantenimientos, rutas,
/// coordenadas, enlaces de ruta ni el contacto de emergencia, no escribe, no
/// habla por las bocinas (D6) y su resultado nunca llega a la IA en la nube
/// (Hábitos es solo local, D3 y D13). La barra de órdenes la resuelve sin IA, y
/// la orden no se guarda en ningún historial.
///
/// **No está en el catálogo del asistente en la nube**
/// (`supabase/functions/gravity-asistente/catalogo.json`): ni siquiera el
/// nombre «bicicleta» sale del dispositivo (filtro de D3 de la sección 7.3:
/// ruta, lat, lon, traza, contacto, telefono, domicilio, distancia, salida y
/// odometro nunca llegan al asistente). Una prueba lo vigila
/// (`test/modulos/gravity/conversacion/bicicleta_sin_ia_test.dart`).
///
/// El destino es [destinoBicicleta]: la ruta que declara plataforma (B3) en el
/// router de Hábitos junto con las demás de `bicicleta/…`. Cambiar a dónde lleva
/// la orden es cambiar esa constante y nada más.
///
/// El catálogo de la barra (`catalogo_ordenes.dart`) la agrega sin repetirla
/// cuando `nucleo/herramientas` la registre; este archivo solo conserva la
/// definición, igual que `orden_entrenamiento.dart`.
library;

import '../../../nucleo/contratos/roles.dart';
import '../../../nucleo/contratos/rutas.dart';
import '../../../nucleo/herramientas/herramientas.dart';

/// Destino de la orden: Hábitos › Bicicleta. Ruta **no reservada** (no pide PIN):
/// las pantallas que sí llevan rutas y contacto (FLAG_SECURE) son otras y esta
/// orden nunca las nombra.
const String destinoBicicleta = '${Rutas.habitos}/bicicleta';

/// Hábitos › Bicicleta («abre la bici», «qué toca el sábado en la bici»). Solo
/// abre la vista. No la recibe la cuenta maestra que no es la dueña (Hábitos es
/// de cada quien, `hab_activa`), ni la cuidadora ni Casa.
final herramientaAbrirBicicletaHabitos = HerramientaNavegacion(
  nombre: 'habitos.abrir_bicicleta',
  modulo: Modulo.habitos,
  roles: rolesParaNavegar(Modulo.habitos),
  ruta: destinoBicicleta,
  etiqueta: 'Bicicleta',
  palabrasClave: const [
    'bicicleta',
    'bicicletas',
    'bici',
    'ciclismo',
    // Con «hoy» o «toca» solos, la orden llevaría a Hábitos › Hoy: por eso las
    // frases completas (la palabra clave más larga gana, `InterpreteOrdenes`).
    'qué toca el sábado en la bici',
    'qué toca el sábado en bicicleta',
    'qué toca hoy en la bici',
    'qué toca hoy en bicicleta',
    'qué toca en la bici',
    'salida del sábado',
  ],
  paraSoloLectura: false,
  historial: false,
  descripcion:
      'Abre Hábitos › Bicicleta. Solo abre la vista: no lee ni dice salidas, '
      'kilómetros, rutas ni contactos, nada va a la IA y no se guarda en '
      'ningún historial.',
);
