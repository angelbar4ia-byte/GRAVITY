// V-A1 (revisión de calidad, 11/dic/2026): la escucha continua no debe perder
// frases. El plugin `speech_to_text` sigue en «listening» hasta que vence
// `pauseFor`, y mientras tanto `listen()` devuelve false en silencio. El
// adaptador rearma esperando `notListening`/`done`, con una sola orden de
// parar y una espera acotada; nunca en bucle. La puerta estricta no se relaja.
import 'dart:async';

import 'package:finanzas_dominio/finanzas_dominio.dart' show CodigoErrorVoz;
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/finanzas/voz/reconocedor/reconocedor_speech_to_text.dart';
import 'package:gravity/modulos/finanzas/voz/reconocedor/reconocedor_voz.dart';

/// Imita las dos reglas del plugin: `listen()` no hace nada si ya «escucha» y
/// `listening` solo termina con `notListening` + `done`.
class PuenteComoElPlugin implements PuenteDictado {
  void Function(String)? _alEstado;
  void Function(String, bool)? _alResultado;
  bool plugin = false;
  bool detenerLibera = false;
  int pedidas = 0;
  int escucharon = 0;
  int detenciones = 0;
  final soloLocal = <bool>[];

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
    pedidas++;
    this.soloLocal.add(soloLocal);
    if (plugin) return;
    plugin = true;
    escucharon++;
    _alResultado = alResultado;
    _alEstado?.call('listening');
  }

  void frase(String t) => _alResultado?.call(t, true);

  void vencePauseFor() {
    plugin = false;
    _alEstado?.call('notListening');
    _alEstado?.call('done');
  }

  @override
  Future<void> detener() async {
    detenciones++;
    if (detenerLibera) vencePauseFor();
  }

  @override
  Future<void> cancelar() async {}
}

ReconocedorSpeechToText armar(PuenteComoElPlugin p) => ReconocedorSpeechToText(
  puente: p,
  esAndroid: true,
  aprobadoPorV0: true,
  sdk: () async => 34,
  tiempoDeLocales: const Duration(milliseconds: 50),
  esperaDelPlugin: const Duration(milliseconds: 80),
  esperaTrasDetener: const Duration(milliseconds: 40),
);

Future<void> _tic([int ms = 0]) => Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  test('tres frases seguidas: ninguna se pierde ni se cierra por un done viejo', () async {
    final p = PuenteComoElPlugin();
    final r = armar(p);
    await r.prepararParaEscuchar();
    final recibidas = <String>[];
    for (var i = 1; i <= 3; i++) {
      final cerrado = Completer<void>();
      var cerroSinEventos = false;
      var hubo = false;
      r.escuchar().listen((e) {
        hubo = true;
        if (e is VozFinal) recibidas.add(e.texto);
      }, onDone: () {
        cerroSinEventos = !hubo;
        cerrado.complete();
      });
      await _tic();
      // Lo que la sesión ve: el plugin SÍ está escuchando de verdad.
      expect(p.escucharon, i, reason: 'la escucha $i debe tener micrófono');
      p.frase('frase $i');
      await cerrado.future.timeout(const Duration(seconds: 1));
      expect(cerroSinEventos, isFalse);
      // La sesión rearma al instante, el plugin aún no ha soltado.
      if (i < 3) {
        final siguiente = <EventoVoz>[];
        var cerroLaSiguiente = false;
        r.escuchar().listen(siguiente.add, onDone: () => cerroLaSiguiente = true);
        await _tic();
        expect(p.escucharon, i, reason: 'todavía esperando al plugin');
        p.vencePauseFor();
        await _tic();
        expect(p.escucharon, i + 1);
        expect(cerroLaSiguiente, isFalse, reason: 'el done viejo no la cierra');
        // Se entrega en la siguiente vuelta del ciclo.
        p.frase('frase ${i + 1}');
        await _tic();
        expect(siguiente.single, isA<VozFinal>());
        recibidas.add((siguiente.single as VozFinal).texto);
        // Prepara el siguiente turno del ciclo con el plugin ya escuchando.
        p.vencePauseFor();
        i++;
      }
    }
    expect(recibidas, ['frase 1', 'frase 2', 'frase 3']);
    expect(p.pedidas, p.escucharon, reason: 'nunca se llamó a listen() ocupado');
    expect(p.soloLocal.every((x) => x), isTrue, reason: 'siempre onDevice');
  });

  test('si el plugin no se libera: una sola orden de parar y error acotado', () async {
    final p = PuenteComoElPlugin();
    final r = armar(p);
    await r.prepararParaEscuchar();
    r.escuchar().listen((_) {});
    await _tic();
    p.frase('uno');
    await _tic();
    final eventos = <EventoVoz>[];
    final fin = Completer<void>();
    r.escuchar().listen(eventos.add, onDone: fin.complete);
    await fin.future.timeout(const Duration(seconds: 2));
    expect(p.detenciones, 1, reason: 'una sola orden de parar, sin bucle');
    expect(p.pedidas, 1, reason: 'no llama a listen() con el plugin ocupado');
    expect((eventos.single as VozError).codigo, CodigoErrorVoz.desconocido);
  });

  test('si parar sí libera al plugin, la escucha rearma y escucha', () async {
    final p = PuenteComoElPlugin()..detenerLibera = true;
    final r = armar(p);
    await r.prepararParaEscuchar();
    r.escuchar().listen((_) {});
    await _tic();
    expect(p.escucharon, 1);
    final eventos = <EventoVoz>[];
    r.escuchar().listen(eventos.add);
    await _tic(200);
    expect(p.escucharon, 2);
    p.frase('dos');
    await _tic();
    expect(eventos.single, isA<VozFinal>());
    expect(p.soloLocal, [true, true]);
  });

  test('detener mientras espera al plugin cancela la escucha pendiente', () async {
    final p = PuenteComoElPlugin();
    final r = armar(p);
    await r.prepararParaEscuchar();
    r.escuchar().listen((_) {});
    await _tic();
    var cerro = false;
    r.escuchar().listen((_) {}, onDone: () => cerro = true);
    await _tic();
    await r.detener();
    await _tic();
    expect(cerro, isTrue);
    p.vencePauseFor();
    await _tic();
    expect(p.escucharon, 1, reason: 'no se enciende el micrófono después');
  });
}
