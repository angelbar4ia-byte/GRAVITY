/// Proveedores del registro por voz de Finanzas (spec fase-8 registro por voz).
library;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kDebugMode, kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/dispositivo.dart' show tipoDispositivoProvider;
import '../../../../nucleo/contratos/dispositivo.dart';
import '../../../../nucleo/tablet/controlador_tablet.dart';
import '../reconocedor/reconocedor_speech_to_text.dart';
import '../reconocedor/reconocedor_voz.dart';

/// **Compuerta de V0** (spec, sección 10): el micrófono real no se enciende
/// hasta que la prueba de piso en el A52 lo apruebe. Para la prueba se
/// sobrescribe a `true` (ver la lista de pasos del reporte). Por omisión,
/// apagado: la pantalla funciona escribiendo.
///
/// Para la prueba de piso, el APK de DEPURACIÓN del CI se compila con
/// `--dart-define=GRAVITY_PRUEBA_DICTADO=true` (autorizado por el dueño el
/// 11/dic/2026). Los APK y .aab FIRMADOS nunca llevan esa definición: el
/// micrófono sigue apagado en ellos hasta que el dueño apruebe V0. Además, la
/// definición solo cuenta en compilaciones de depuración (`kDebugMode`): una
/// compilación `release` con el define puesto por error NO abre la compuerta.
const bool _pruebaDeDictado = bool.fromEnvironment('GRAVITY_PRUEBA_DICTADO');
final dictadoAprobadoPorV0Provider =
    Provider<bool>((ref) => kDebugMode && _pruebaDeDictado);

/// `true` en la **tablet pública de la casa**: sin micrófono ni voz de salida
/// (respuesta del dueño, 11/dic/2026: «La tablet pública no pero la personal
/// sí»). La tablet personal usa la misma puerta estricta que el teléfono.
final esTabletPublicaProvider = Provider<bool>((ref) {
  if (ref.watch(tipoDispositivoProvider) != TipoDispositivo.tablet) {
    return false;
  }
  return !ref.watch(
    controladorTabletProvider.select((e) => e.configuracion.esPersonal),
  );
});

/// El reconocedor de la pantalla de voz. Solo Android, fuera de la tablet
/// pública y con la compuerta de V0 abierta tiene micrófono.
final reconocedorVozProvider = Provider.autoDispose<ReconocedorVoz>((ref) {
  final reconocedor = ReconocedorSpeechToText(
    esAndroid:
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        !ref.watch(esTabletPublicaProvider),
    aprobadoPorV0: ref.watch(dictadoAprobadoPorV0Provider),
  );
  ref.onDispose(reconocedor.liberar);
  return reconocedor;
});

/// Tiempo sin hablar tras el cual el micrófono se apaga solo (3.2).
final silencioMaximoVozProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 60),
);
