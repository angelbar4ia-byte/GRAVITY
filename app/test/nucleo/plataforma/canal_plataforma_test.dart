// El canal nativo de solo lectura `gravity/plataforma` (método `sdkInt`) que
// usa la puerta del dictado (spec fase-8 registro por voz, 8.4). Aquí se simula
// el lado nativo; el Kotlin real lo comprueba el CI de Android.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/finanzas/voz/reconocedor/reconocedor_speech_to_text.dart';
import 'package:gravity/modulos/finanzas/voz/reconocedor/reconocedor_voz.dart';

class _PuenteQueNoSeUsa implements PuenteDictado {
  @override
  Future<bool> iniciar({
    required void Function(String claveDeError) alError,
    required void Function(String estado) alEstado,
  }) async => true;
  @override
  Future<List<String>> locales() async => ['es_MX'];
  @override
  Future<void> escuchar({
    required bool soloLocal,
    required String localeId,
    required Duration pausa,
    required Duration maximo,
    required void Function(String texto, bool esFinal) alResultado,
  }) async {}
  @override
  Future<void> detener() async {}
  @override
  Future<void> cancelar() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final mensajero =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final llamadas = <String>[];

  void simular(Future<Object?>? Function(MethodCall) atiende) {
    mensajero.setMockMethodCallHandler(canalDePlataforma, (llamada) async {
      llamadas.add(llamada.method);
      return atiende(llamada);
    });
  }

  setUp(llamadas.clear);
  tearDown(() => mensajero.setMockMethodCallHandler(canalDePlataforma, null));

  Future<ResultadoPuerta> puerta() => ReconocedorSpeechToText(
    puente: _PuenteQueNoSeUsa(),
    esAndroid: true,
    aprobadoPorV0: true,
  ).comprobar();

  test('el canal se llama gravity/plataforma y pide sdkInt', () async {
    simular((_) async => 34);
    expect(canalDePlataforma.name, 'gravity/plataforma');
    expect(await sdkDeAndroidPorCanal(), 34);
    expect(llamadas, ['sdkInt']);
  });

  test('sdkInt 33 abre la compuerta', () async {
    simular((_) async => 33);
    expect((await puerta()).puerta, PuertaVoz.listoPeroSinPermiso);
  });

  test('sdkInt 32 la cierra (androidViejo)', () async {
    simular((_) async => 32);
    final r = await puerta();
    expect(r.puerta, PuertaVoz.sinModeloLocal);
    expect(r.motivo, MotivoSinModelo.androidViejo);
  });

  test('null cierra con versionDesconocida', () async {
    simular((_) async => null);
    expect(await sdkDeAndroidPorCanal(), isNull);
    final r = await puerta();
    expect(r.puerta, PuertaVoz.sinModeloLocal);
    expect(r.motivo, MotivoSinModelo.versionDesconocida);
  });

  test('un fallo del canal cierra con versionDesconocida', () async {
    simular((_) async => throw PlatformException(code: 'x'));
    final r = await puerta();
    expect(r.motivo, MotivoSinModelo.versionDesconocida);
  });

  test('sin canal nativo (MissingPluginException) cierra', () async {
    mensajero.setMockMethodCallHandler(canalDePlataforma, null);
    final r = await puerta();
    expect(r.motivo, MotivoSinModelo.versionDesconocida);
  });
}
