/// Adaptador A: `speech_to_text` 7.5.0 con la **puerta estricta** (spec fase-8
/// registro por voz, 8.4 y 8.5). Cero paquetes nuevos.
///
/// Lo que se sabe del paquete (leído, no ejecutado; sección 8.1): `onDevice`
/// cae **en silencio** al reconocedor de red si no puede cumplirlo. Por eso:
///
/// - solo se ofrece el micrófono en Android 13 o más (API 33);
/// - **en cada escucha** se pide `onDevice: true`;
/// - antes de escuchar, `locales()` (con tiempo máximo de 2 s) debe listar
///   `es_MX`;
/// - cualquier error de red o de idioma se trata como «sin modelo» y **nunca**
///   se reintenta con red: la sesión queda marcada hasta [liberar].
///
/// **Compuerta de V0:** mientras [aprobadoPorV0] sea falso, la puerta da
/// [PuertaVoz.apagadoPorPrueba] y no se enciende ningún micrófono.
///
/// Privacidad: el texto reconocido solo sale por [VozParcial] y [VozFinal]; el
/// texto de los errores del plugin se mapea a un código y se **descarta**; este
/// archivo no imprime nada.
library;

import 'dart:async';

import 'package:finanzas_dominio/finanzas_dominio.dart'
    show CodigoErrorVoz, codigoDeErrorDelReconocedor;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:speech_to_text/speech_to_text.dart';

import 'reconocedor_voz.dart';

/// Primera versión de Android con reconocimiento local fiable (API 33).
const int sdkMinimoDeDictadoLocal = 33;

/// Tiempo máximo de `locales()` (8.4, punto 3): sin respuesta = sin modelo.
const Duration tiempoMaximoDeLocales = Duration(seconds: 2);

/// El idioma que se exige instalado sin conexión.
const String localeExigido = 'es_MX';

/// Lo que necesita el adaptador del plugin (para poder probarlo sin teléfono).
abstract interface class PuenteDictado {
  /// Pide el permiso del micrófono si falta (el plugin lo hace al iniciar).
  Future<bool> iniciar({
    required void Function(String claveDeError) alError,
    required void Function(String estado) alEstado,
  });

  /// Ids de los idiomas (`es_MX`) que el reconocedor dice tener.
  Future<List<String>> locales();

  Future<void> escuchar({
    required bool soloLocal,
    required String localeId,
    required Duration pausa,
    required Duration maximo,
    required void Function(String texto, bool esFinal) alResultado,
  });

  Future<void> detener();
  Future<void> cancelar();
}

/// El puente real con `speech_to_text`.
class PuenteSpeechToText implements PuenteDictado {
  PuenteSpeechToText([SpeechToText? motor]) : _motor = motor ?? SpeechToText();
  final SpeechToText _motor;

  @override
  Future<bool> iniciar({
    required void Function(String claveDeError) alError,
    required void Function(String estado) alEstado,
  }) => _motor.initialize(
    onError: (e) => alError(e.errorMsg),
    onStatus: alEstado,
  );

  @override
  Future<List<String>> locales() async => [
    for (final l in await _motor.locales()) l.localeId,
  ];

  @override
  Future<void> escuchar({
    required bool soloLocal,
    required String localeId,
    required Duration pausa,
    required Duration maximo,
    required void Function(String texto, bool esFinal) alResultado,
  }) async {
    await _motor.listen(
      listenOptions: SpeechListenOptions(
        partialResults: true,
        onDevice: soloLocal,
        listenMode: ListenMode.dictation,
        localeId: localeId,
        pauseFor: pausa,
        listenFor: maximo,
        cancelOnError: true,
      ),
      onResult: (r) => alResultado(r.recognizedWords, r.finalResult),
    );
  }

  @override
  Future<void> detener() => _motor.stop();

  @override
  Future<void> cancelar() => _motor.cancel();
}

/// Versión de Android (API). Sin paquetes nuevos se pide al canal de la
/// plataforma; si el canal no existe, devuelve `null` y la puerta **no abre**
/// (estricta). Ver el reporte: plataforma agrega el canal.
typedef LectorDeSdkAndroid = Future<int?> Function();

const MethodChannel canalDePlataforma = MethodChannel('gravity/plataforma');

Future<int?> sdkDeAndroidPorCanal() async {
  try {
    return await canalDePlataforma.invokeMethod<int>('sdkInt');
  } catch (_) {
    return null;
  }
}

class ReconocedorSpeechToText implements ReconocedorVoz {
  ReconocedorSpeechToText({
    PuenteDictado? puente,
    required this.esAndroid,
    required this.aprobadoPorV0,
    LectorDeSdkAndroid? sdk,
    this.tiempoDeLocales = tiempoMaximoDeLocales,
    this.pausa = const Duration(seconds: 3),
    this.maximo = const Duration(seconds: 30),
  }) : _puente = puente ?? PuenteSpeechToText(),
       _sdk = sdk ?? sdkDeAndroidPorCanal;

  final bool esAndroid;
  final bool aprobadoPorV0;
  final Duration tiempoDeLocales;
  final Duration pausa;
  final Duration maximo;
  final PuenteDictado _puente;
  final LectorDeSdkAndroid _sdk;

  bool _iniciado = false;
  bool _salioDelModoLocal = false;
  StreamController<EventoVoz>? _flujo;

  @override
  Future<ResultadoPuerta> comprobar() async {
    if (!esAndroid) return const ResultadoPuerta(PuertaVoz.noDisponibleAqui);
    if (!aprobadoPorV0) return const ResultadoPuerta(PuertaVoz.apagadoPorPrueba);
    if (_salioDelModoLocal) {
      return const ResultadoPuerta(
        PuertaVoz.sinModeloLocal,
        MotivoSinModelo.salioDelModoLocal,
      );
    }
    final sdk = await _sdk();
    if (sdk == null) {
      return const ResultadoPuerta(
        PuertaVoz.sinModeloLocal,
        MotivoSinModelo.versionDesconocida,
      );
    }
    if (sdk < sdkMinimoDeDictadoLocal) {
      return const ResultadoPuerta(
        PuertaVoz.sinModeloLocal,
        MotivoSinModelo.androidViejo,
      );
    }
    return const ResultadoPuerta(PuertaVoz.listoPeroSinPermiso);
  }

  @override
  Future<ResultadoPuerta> prepararParaEscuchar() async {
    final previa = await comprobar();
    if (previa.puerta != PuertaVoz.listoPeroSinPermiso &&
        previa.puerta != PuertaVoz.listo) {
      return previa;
    }
    if (!_iniciado) {
      bool ok;
      try {
        ok = await _puente.iniciar(
          alError: _alErrorDelPlugin,
          alEstado: _alEstadoDelPlugin,
        );
      } catch (_) {
        ok = false;
      }
      if (!ok) return const ResultadoPuerta(PuertaVoz.sinPermiso);
      _iniciado = true;
    }
    try {
      final ids = await _puente.locales().timeout(tiempoDeLocales);
      if (!ids.any(_esEspanolMexico)) {
        return const ResultadoPuerta(
          PuertaVoz.sinModeloLocal,
          MotivoSinModelo.sinEspanolMexico,
        );
      }
    } on TimeoutException {
      return const ResultadoPuerta(
        PuertaVoz.sinModeloLocal,
        MotivoSinModelo.sinRespuesta,
      );
    } catch (_) {
      return const ResultadoPuerta(
        PuertaVoz.sinModeloLocal,
        MotivoSinModelo.sinReconocedor,
      );
    }
    return const ResultadoPuerta(PuertaVoz.listo);
  }

  static bool _esEspanolMexico(String id) =>
      id.replaceAll('-', '_').toLowerCase() == localeExigido.toLowerCase();

  void _alErrorDelPlugin(String clave) {
    // El texto crudo del plugin se mapea a un código y se descarta (7.3).
    final codigo = codigoDeErrorDelReconocedor(clave);
    if (codigo == CodigoErrorVoz.sinModeloLocal) _salioDelModoLocal = true;
    _cerrarConError(codigo);
  }

  void _alEstadoDelPlugin(String estado) {
    if (estado == 'done' || estado == 'notListening') _cerrar();
  }

  void _cerrarConError(CodigoErrorVoz codigo) {
    final f = _flujo;
    if (f == null || f.isClosed) return;
    f.add(VozError(codigo));
    f.close();
  }

  void _cerrar() {
    final f = _flujo;
    if (f != null && !f.isClosed) f.close();
  }

  @override
  Stream<EventoVoz> escuchar() {
    _cerrar();
    final c = StreamController<EventoVoz>();
    _flujo = c;
    if (_salioDelModoLocal || !_iniciado) {
      // Sin puerta abierta no se escucha, y **nunca** se reintenta con red.
      c.add(
        VozError(
          _salioDelModoLocal
              ? CodigoErrorVoz.sinModeloLocal
              : CodigoErrorVoz.sinReconocedor,
        ),
      );
      c.close();
      return c.stream;
    }
    () async {
      try {
        await _puente.escuchar(
          soloLocal: true, // En cada escucha: 8.4, punto 6.
          localeId: localeExigido,
          pausa: pausa,
          maximo: maximo,
          alResultado: (texto, esFinal) {
            if (c.isClosed) return;
            if (esFinal) {
              c.add(VozFinal(texto));
              c.close();
            } else {
              c.add(VozParcial(texto));
            }
          },
        );
      } catch (_) {
        // Nunca se interpola el error del plugin.
        _cerrarConError(CodigoErrorVoz.desconocido);
      }
    }();
    return c.stream;
  }

  @override
  Future<void> detener() async {
    try {
      await _puente.detener();
    } catch (_) {}
  }

  @override
  Future<void> liberar() async {
    _cerrar();
    try {
      await _puente.cancelar();
    } catch (_) {}
  }
}
