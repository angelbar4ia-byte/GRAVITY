// La puerta estricta del reconocimiento sin conexión (spec fase-8 registro por
// voz, 8.4; pruebas 35, 46, 47 y 48). Con un puente falso: no hay teléfono.
import 'dart:async';

import 'package:finanzas_dominio/finanzas_dominio.dart'
    show CodigoErrorVoz, codigoDeErrorDelReconocedor;
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/finanzas/voz/reconocedor/reconocedor_speech_to_text.dart';
import 'package:gravity/modulos/finanzas/voz/reconocedor/reconocedor_voz.dart';

const centinela = 'centinela quinientos pesos soriana';

class PuenteFalso implements PuenteDictado {
  bool permiso = true;
  List<String> idiomas = ['es_MX', 'en_US'];
  bool localesCuelga = false;
  int escuchas = 0;
  final List<bool> soloLocalEnCadaEscucha = [];
  final List<String> localesEnCadaEscucha = [];
  void Function(String)? alError;
  void Function(String, bool)? alResultado;
  bool lanzaAlEscuchar = false;

  @override
  Future<bool> iniciar({
    required void Function(String claveDeError) alError,
    required void Function(String estado) alEstado,
  }) async {
    this.alError = alError;
    return permiso;
  }

  @override
  Future<List<String>> locales() => localesCuelga
      ? Completer<List<String>>().future
      : Future.value(idiomas);

  @override
  Future<void> escuchar({
    required bool soloLocal,
    required String localeId,
    required Duration pausa,
    required Duration maximo,
    required void Function(String texto, bool esFinal) alResultado,
  }) async {
    escuchas++;
    soloLocalEnCadaEscucha.add(soloLocal);
    localesEnCadaEscucha.add(localeId);
    this.alResultado = alResultado;
    if (lanzaAlEscuchar) throw StateError(centinela);
  }

  @override
  Future<void> detener() async {}
  @override
  Future<void> cancelar() async {}
}

ReconocedorSpeechToText armar(
  PuenteFalso puente, {
  bool android = true,
  bool aprobado = true,
  int? sdk = 34,
}) => ReconocedorSpeechToText(
  puente: puente,
  esAndroid: android,
  aprobadoPorV0: aprobado,
  sdk: () async => sdk,
  tiempoDeLocales: const Duration(milliseconds: 50),
);

void main() {
  group('comprobar() (no pide permisos)', () {
    test('Windows, web, iOS: sin micrófono, sí escribir (prueba 48)', () async {
      final p = PuenteFalso();
      final r = await armar(p, android: false).comprobar();
      expect(r.puerta, PuertaVoz.noDisponibleAqui);
      expect(r.ofreceMicrofono, isFalse);
    });

    test('mientras V0 no lo apruebe, no hay micrófono', () async {
      final r = await armar(PuenteFalso(), aprobado: false).comprobar();
      expect(r.puerta, PuertaVoz.apagadoPorPrueba);
      expect(r.ofreceMicrofono, isFalse);
    });

    test('Android 12 (API 32): sin modelo, con su motivo (prueba 46)', () async {
      final r = await armar(PuenteFalso(), sdk: 32).comprobar();
      expect(r.puerta, PuertaVoz.sinModeloLocal);
      expect(r.motivo, MotivoSinModelo.androidViejo);
    });

    test('versión desconocida: la puerta estricta no abre', () async {
      final r = await armar(PuenteFalso(), sdk: null).comprobar();
      expect(r.puerta, PuertaVoz.sinModeloLocal);
      expect(r.motivo, MotivoSinModelo.versionDesconocida);
    });

    test('Android 13: listo pero sin pedir el permiso todavía', () async {
      final p = PuenteFalso();
      final r = await armar(p, sdk: 33).comprobar();
      expect(r.puerta, PuertaVoz.listoPeroSinPermiso);
      expect(r.ofreceMicrofono, isTrue);
      expect(p.alError, isNull, reason: 'no se inicializó nada');
    });
  });

  group('prepararParaEscuchar() (primer toque en el micrófono)', () {
    test('permiso negado: sin micrófono', () async {
      final r = await armar(PuenteFalso()..permiso = false)
          .prepararParaEscuchar();
      expect(r.puerta, PuertaVoz.sinPermiso);
    });

    test('sin español de México sin conexión: sin modelo', () async {
      final r = await armar(PuenteFalso()..idiomas = ['en_US', 'es_ES'])
          .prepararParaEscuchar();
      expect(r.puerta, PuertaVoz.sinModeloLocal);
      expect(r.motivo, MotivoSinModelo.sinEspanolMexico);
    });

    test('solo español de EE. UU. sin conexión: se acepta y se escucha con ese idioma',
        () async {
      final p = PuenteFalso()..idiomas = ['en_US', 'es_US'];
      final r = armar(p);
      final puerta = await r.prepararParaEscuchar();
      expect(puerta.puerta, PuertaVoz.listo);
      final sub = r.escuchar().listen((_) {});
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(p.localesEnCadaEscucha, ['es_US']);
      expect(p.soloLocalEnCadaEscucha, [true]);
      await sub.cancel();
    });

    test('español latino (es-419) se acepta; es_MX tiene prioridad', () async {
      final latino = PuenteFalso()..idiomas = ['es-419', 'es_ES'];
      final r1 = armar(latino);
      expect((await r1.prepararParaEscuchar()).puerta, PuertaVoz.listo);
      final varios = PuenteFalso()..idiomas = ['es_US', 'es_MX', 'es_419'];
      final r2 = armar(varios);
      expect((await r2.prepararParaEscuchar()).puerta, PuertaVoz.listo);
      final sub = r2.escuchar().listen((_) {});
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(varios.localesEnCadaEscucha, ['es_MX']);
      await sub.cancel();
    });

    test('solo español de España: no se acepta', () async {
      final r = await armar(PuenteFalso()..idiomas = ['es_ES', 'es-ES'])
          .prepararParaEscuchar();
      expect(r.puerta, PuertaVoz.sinModeloLocal);
      expect(r.motivo, MotivoSinModelo.sinEspanolMexico);
    });

    test('locales() colgado vence a los 2 s (aquí 50 ms) → sin modelo', () async {
      final r = await armar(PuenteFalso()..localesCuelga = true)
          .prepararParaEscuchar();
      expect(r.puerta, PuertaVoz.sinModeloLocal);
      expect(r.motivo, MotivoSinModelo.sinRespuesta);
    });

    test('es-MX con guion también cuenta', () async {
      final r = await armar(PuenteFalso()..idiomas = ['es-MX'])
          .prepararParaEscuchar();
      expect(r.puerta, PuertaVoz.listo);
    });

    test('el plazo por omisión es de 2 segundos', () {
      expect(tiempoMaximoDeLocales, const Duration(seconds: 2));
    });
  });

  group('escuchar()', () {
    test('en CADA escucha pide reconocimiento local (onDevice)', () async {
      final p = PuenteFalso();
      final r = armar(p);
      await r.prepararParaEscuchar();
      for (var i = 0; i < 3; i++) {
        final eventos = <EventoVoz>[];
        final sub = r.escuchar().listen(eventos.add);
        await Future<void>.delayed(Duration.zero);
        p.alResultado!('cien de gasolina', false);
        p.alResultado!('cien de gasolina', true);
        await sub.asFuture<void>();
        expect(eventos.map((e) => e.runtimeType), [VozParcial, VozFinal]);
      }
      expect(p.escuchas, 3);
      expect(p.soloLocalEnCadaEscucha, [true, true, true]);
    });

    test('error de red: sin modelo y NUNCA se reintenta con red (47)', () async {
      for (final clave in ['error_network', 'error_server']) {
        final p = PuenteFalso();
        final r = armar(p);
        await r.prepararParaEscuchar();
        final eventos = <EventoVoz>[];
        final sub = r.escuchar().listen(eventos.add);
        await Future<void>.delayed(Duration.zero);
        p.alError!(clave);
        await sub.asFuture<void>();
        expect((eventos.single as VozError).codigo, CodigoErrorVoz.sinModeloLocal);
        // Otra escucha: ni siquiera se llama al plugin.
        final otra = await r.escuchar().toList();
        expect((otra.single as VozError).codigo, CodigoErrorVoz.sinModeloLocal);
        expect(p.escuchas, 1, reason: clave);
        expect(
          (await r.comprobar()).motivo,
          MotivoSinModelo.salioDelModoLocal,
        );
      }
    });

    test('lo que lance el plugin no se interpola en ningún error (35)', () async {
      final p = PuenteFalso()..lanzaAlEscuchar = true;
      final r = armar(p);
      await r.prepararParaEscuchar();
      final eventos = await r.escuchar().toList();
      expect((eventos.single as VozError).codigo, CodigoErrorVoz.desconocido);
      expect('${eventos.single}', isNot(contains(centinela)));
    });

    test('ningún evento imprime el texto reconocido', () {
      expect(const VozParcial(centinela).toString(), isNot(contains(centinela)));
      expect(const VozFinal(centinela).toString(), isNot(contains(centinela)));
      expect(
        const ResultadoPuerta(PuertaVoz.listo).toString(),
        isNot(contains(centinela)),
      );
    });
  });

  test('mapeo completo de errores del plugin a códigos (prueba 35)', () {
    const tabla = {
      'error_permission': CodigoErrorVoz.sinPermiso,
      'error_network': CodigoErrorVoz.sinModeloLocal,
      'error_server': CodigoErrorVoz.sinModeloLocal,
      'error_language_unavailable': CodigoErrorVoz.sinModeloLocal,
      'error_language_not_supported': CodigoErrorVoz.sinModeloLocal,
      'error_busy': CodigoErrorVoz.ocupado,
      'error_audio_error': CodigoErrorVoz.sinAudio,
      'error_no_match': CodigoErrorVoz.noEntendi,
      'error_speech_timeout': CodigoErrorVoz.noEntendi,
      'error_client': CodigoErrorVoz.sinReconocedor,
      'cualquier cosa $centinela': CodigoErrorVoz.desconocido,
    };
    for (final e in tabla.entries) {
      expect(codigoDeErrorDelReconocedor(e.key), e.value, reason: e.key);
    }
  });
}
