// HALLAZGO V-A1 · docs/revisiones/fase-8-registro-voz-alimentacion-ci.md
//
// El adaptador del micrófono (`ReconocedorSpeechToText`) vuelve a escuchar de
// inmediato tras cada frase (modo continuo) y trata los estados `done` y
// `notListening` del plugin como «cierra el flujo actual». Leyendo el plugin
// `speech_to_text` 7.5.0 (Android, SpeechToTextPlugin.kt) el orden real es:
//
//   * `listen()` devuelve `false` EN SILENCIO si el plugin todavía cree que
//     escucha (`startListening`: `if (... || isListening()) result.success(false)`).
//   * Tras un resultado FINAL el plugin NO marca `notListening`: lo marca el
//     temporizador de fin de habla (`onEndOfSpeech`, `pauseFor` = 3 s aquí),
//     que manda `notListening` y `done`.
//
// Con ese orden, la segunda escucha (re-armada al instante) no escucha nada y
// el estado `done` tardío cierra el flujo NUEVO sin eventos. Esta prueba usa un
// puente falso que imita esas dos reglas del plugin (lectura del código, no
// ejecutado en aparato: sección «No verificado» del informe).
//
// CORREGIDO (11/dic/2026, agente finanzas): el adaptador ahora espera a que el
// plugin pase a `notListening`/`done` antes de rearmar, y los cierres tardíos
// de la sesión anterior no cierran la nueva. Ya no lleva la etiqueta
// `hallazgo`: corre en el CI.
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/finanzas/voz/reconocedor/reconocedor_speech_to_text.dart';
import 'package:gravity/modulos/finanzas/voz/reconocedor/reconocedor_voz.dart';

/// Imita lo que el plugin real hace con `listening`, `listen()` y los estados.
class PuenteComoElPlugin implements PuenteDictado {
  void Function(String)? _alEstado;
  void Function(String, bool)? _alResultado;
  bool _escuchandoElPlugin = false;
  int escuchasPedidas = 0;
  int escuchasQueSiEscucharon = 0;

  @override
  Future<bool> iniciar({
    required void Function(String claveDeError) alError,
    required void Function(String estado) alEstado,
  }) async {
    _alEstado = alEstado;
    return true;
  }

  @override
  Future<List<String>> locales() async => ['es_MX'];

  @override
  Future<void> escuchar({
    required bool soloLocal,
    required String localeId,
    required Duration pausa,
    required Duration maximo,
    required void Function(String texto, bool esFinal) alResultado,
  }) async {
    escuchasPedidas++;
    if (_escuchandoElPlugin) return; // `result.success(false)` en silencio.
    _escuchandoElPlugin = true;
    escuchasQueSiEscucharon++;
    _alResultado = alResultado;
    _alEstado?.call('listening');
  }

  /// El reconocedor del sistema entrega la frase final (no cambia `listening`).
  void llegaLaFrase(String texto) => _alResultado?.call(texto, true);

  /// El temporizador de fin de habla (`pauseFor`) por fin marca el fin.
  void vencePauseFor() {
    _escuchandoElPlugin = false;
    _alEstado?.call('notListening');
    _alEstado?.call('done');
  }

  @override
  Future<void> detener() async {}
  @override
  Future<void> cancelar() async {}
}

ReconocedorSpeechToText _armar(PuenteComoElPlugin p) => ReconocedorSpeechToText(
  puente: p,
  esAndroid: true,
  aprobadoPorV0: true,
  sdk: () async => 34,
  tiempoDeLocales: const Duration(milliseconds: 50),
);

void main() {
  test('CONTROL: una frase suelta llega completa y el flujo se cierra', () async {
    final p = PuenteComoElPlugin();
    final r = _armar(p);
    await r.prepararParaEscuchar();
    final eventos = <EventoVoz>[];
    final cerrado = Completer<void>();
    r.escuchar().listen(eventos.add, onDone: cerrado.complete);
    await Future<void>.delayed(Duration.zero);
    p.llegaLaFrase('cien de gasolina');
    await cerrado.future.timeout(const Duration(seconds: 1));
    expect(eventos.single, isA<VozFinal>());
  });

  test(
    'tras una frase, la escucha re-armada al instante SÍ debería escuchar y no ser cerrada por el estado tardío',
    () async {
      final p = PuenteComoElPlugin();
      final r = _armar(p);
      await r.prepararParaEscuchar();

      // 1.ª frase.
      final primera = Completer<void>();
      r.escuchar().listen((_) {}, onDone: primera.complete);
      await Future<void>.delayed(Duration.zero);
      p.llegaLaFrase('cien de gasolina');
      await primera.future;

      // Lo que hace la sesión (`_escucharUnaVez`, onDone): re-armar al instante.
      final eventos2 = <EventoVoz>[];
      var cerro2 = false;
      r.escuchar().listen(eventos2.add, onDone: () => cerro2 = true);
      await Future<void>.delayed(Duration.zero);

      // Pasan los segundos de `pauseFor` y el plugin manda `notListening`/`done`.
      p.vencePauseFor();
      await Future<void>.delayed(Duration.zero);

      expect(
        p.escuchasQueSiEscucharon,
        2,
        reason:
            'la 2.ª escucha se pidió con el plugin aún «escuchando»: listen() '
            'devolvió false y no hubo micrófono',
      );
      expect(
        cerro2,
        isFalse,
        reason: 'el estado `done` de la 1.ª frase cerró el flujo de la 2.ª',
      );
    },
  );
}
