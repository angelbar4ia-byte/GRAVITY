// CA-B-33 y CA-B-14 (la parte de la plataforma): *Llamar* es un toque y abre el
// marcador con el número; *Avisar mi hora de regreso* abre la aplicación de
// mensajes con el texto y NO envía nada; el manifiesto no declara SEND_SMS,
// READ_CONTACTS ni CALL_PHONE (ni ubicación, ni nada de V2); solo se abren
// enlaces https, tel, sms y geo, y nada se abre sin un toque.
//
// Caso malo: la app NUNCA llama ni envía sin un toque, y un enlace con otro
// esquema no llega al sistema.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/nucleo/bici/enlaces_externos.dart';
import 'package:gravity/nucleo/bici/ubicacion_local.dart';
import 'package:habitos_dominio/habitos_dominio.dart' show MensajesBici;


class _AbridorFalso implements AbridorDeEnlaces {
  _AbridorFalso({this.hayApp = true});

  final bool hayApp;
  final List<Uri> abiertos = [];

  @override
  Future<bool> abrir(Uri uri) async {
    abiertos.add(uri);
    return hayApp;
  }
}

const _contacto = ContactoLocal(nombre: 'Mi contacto', telefono: '+52 55 5555 0188');

String _manifiesto() => File(
  'android/app/src/main/AndroidManifest.xml',
).readAsStringSync();

void main() {
  group('Llamar (un toque)', () {
    test('abre el marcador con el número, limpio, y nada más', () async {
      final abridor = _AbridorFalso();
      final ok = await ContactoDeEmergencia(
        EnlacesExternos(abridor),
      ).llamar(_contacto);
      expect(ok, isTrue);
      expect(abridor.abiertos, hasLength(1));
      final uri = abridor.abiertos.single;
      expect(uri.scheme, 'tel');
      expect(uri.path, '+525555550188');
      expect(uri.hasQuery, isFalse);
    });

    test('el 911 (o el número del país de Ajustes) abre el marcador', () async {
      final abridor = _AbridorFalso();
      await ContactoDeEmergencia(
        EnlacesExternos(abridor),
      ).llamarAEmergencias('911');
      expect(abridor.abiertos.single.toString(), 'tel:911');
    });

    test('sin app que lo abra, devuelve false y no se rompe nada', () async {
      final ok = await ContactoDeEmergencia(
        EnlacesExternos(_AbridorFalso(hayApp: false)),
      ).llamar(_contacto);
      expect(ok, isFalse);
      expect(
        await ContactoDeEmergencia(
          const EnlacesExternos(AbridorNulo()),
        ).llamar(_contacto),
        isFalse,
      );
    });
  });

  group('Avisar mi hora de regreso (abre mensajes; no envía)', () {
    test('abre sms: con el texto del dominio y el número del contacto', () async {
      final abridor = _AbridorFalso();
      final ok = await ContactoDeEmergencia(EnlacesExternos(abridor))
          .avisarMiHoraDeRegreso(
        const ContactoLocal(nombre: 'Mi contacto', telefono: '+52 55 5555 0188'),
        salidaMin: 8 * 60,
        regresoMin: 12 * 60,
      );
      expect(ok, isTrue);
      final uri = abridor.abiertos.single;
      expect(uri.scheme, 'sms');
      expect(uri.path, '+525555550188');
      expect(
        uri.queryParameters['body'],
        'Salgo a las 8:00 y regreso hacia las 12:00. No me vigila nadie: si no '
        'sé de ti, llámame.',
      );
      expect(uri.queryParameters['body'], MensajesBici.avisoRegreso(480, 720));
      // Una sola apertura: la persona toca Enviar en su aplicación.
      expect(abridor.abiertos, hasLength(1));
    });

    test('con un mensaje propio, usa el de la persona', () async {
      final abridor = _AbridorFalso();
      await ContactoDeEmergencia(EnlacesExternos(abridor)).avisarMiHoraDeRegreso(
        const ContactoLocal(
          nombre: 'a',
          telefono: '5555',
          mensaje: 'Salí: ¿me llamas a las 12?',
        ),
        salidaMin: 480,
        regresoMin: 720,
      );
      expect(
        abridor.abiertos.single.queryParameters['body'],
        'Salí: ¿me llamas a las 12?',
      );
    });

    test('el cuerpo con acentos, espacios y saltos de línea se conserva', () {
      const texto = 'Salí\ncon "calma" & sin prisa: 50%';
      final uri = uriMensaje('+52 55', texto);
      expect(Uri.parse(uri.toString()).queryParameters['body'], texto);
      expect(uri.toString(), isNot(contains(' ')));
    });
  });

  group('caso malo: nunca llama ni envía sin un toque', () {
    test('armar, leer y guardar el contacto no abre nada', () async {
      final abridor = _AbridorFalso();
      // Construir los servicios y usar la ubicación no toca el sistema.
      final servicio = ContactoDeEmergencia(EnlacesExternos(abridor));
      expect(servicio, isNotNull);
      uriLlamar(_contacto.telefono);
      uriMensaje(_contacto.telefono, 'x');
      expect(abridor.abiertos, isEmpty);
    });

    test('la clase del contacto no sabe de libretas ni de envíos', () {
      // Solo guarda lo que la persona escribió.
      expect(
        _contacto.aMapaLocal().keys.toSet(),
        {'nombre', 'telefono', 'mensaje'},
      );
    });

    test('nada de lib/ usa permisos de llamada, SMS o contactos', () {
      final prohibidos = RegExp(
        'CALL_PHONE|SEND_SMS|READ_CONTACTS|WRITE_CONTACTS|READ_SMS|'
        'RECEIVE_SMS|contacts_service|flutter_contacts|telephony|sms_advanced',
      );
      for (final f in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        if (f.path.endsWith('operaciones.g.dart')) continue; // texto de la API
        final texto = f.readAsStringSync();
        for (final linea in texto.split('\n')) {
          // Los comentarios que lo explican no cuentan.
          if (linea.trimLeft().startsWith('//')) continue;
          expect(
            prohibidos.hasMatch(linea),
            isFalse,
            reason: '${f.path}: $linea',
          );
        }
      }
    });
  });

  group('solo https, tel, sms y geo; nada se abre sin un toque (CA-B-14)', () {
    test('los cuatro esquemas permitidos se abren', () async {
      final abridor = _AbridorFalso();
      final e = EnlacesExternos(abridor);
      for (final ok in [
        'https://musica.ejemplo.test/lista/abc',
        'tel:+525555550188',
        'sms:+525555550188?body=hola',
        'geo:19.4326,-99.1332',
      ]) {
        expect(await e.abrir(ok), isTrue, reason: ok);
      }
      expect(abridor.abiertos, hasLength(4));
    });

    test('los demás esquemas no llegan al sistema', () async {
      final abridor = _AbridorFalso();
      final e = EnlacesExternos(abridor);
      for (final malo in [
        'javascript:alert(1)',
        'intent://scan/#Intent;scheme=zxing;end',
        'file:///sdcard/Download/x.gpx',
        'content://com.android.contacts/contacts',
        'http://musica.ejemplo.test/lista',
        'ftp://ejemplo.test/x',
        'data:text/html,<b>x</b>',
        'market://details?id=x',
        'https://usuario:clave@ejemplo.test/',
        'https://',
        '',
        '   ',
        'no es un enlace',
      ]) {
        expect(await e.abrir(malo), isFalse, reason: malo);
      }
      expect(abridor.abiertos, isEmpty);
    });

    test('música, clima y mapa: solo https (tel y sms aquí, no)', () async {
      final abridor = _AbridorFalso();
      final e = EnlacesExternos(abridor);
      expect(await e.abrirHttps('https://clima.ejemplo.test'), isTrue);
      expect(await e.abrirHttps('tel:911'), isFalse);
      expect(await e.abrirHttps('sms:911'), isFalse);
      expect(await e.abrirHttps('geo:1,2'), isFalse);
      expect(abridor.abiertos, hasLength(1));
    });

    test('con la app destino ausente devuelve false y no lanza', () async {
      final e = EnlacesExternos(_AbridorFalso(hayApp: false));
      expect(await e.abrir('https://musica.ejemplo.test/x'), isFalse);
    });
  });

  group('el manifiesto: queries sí, permisos nuevos no', () {
    test('declara <queries> de https, tel, sms y geo', () {
      final m = _manifiesto();
      final queries = RegExp(
        '<queries>(.*?)</queries>',
        dotAll: true,
      ).firstMatch(m)!.group(1)!;
      for (final esquema in ['https', 'tel', 'sms', 'geo']) {
        expect(
          queries,
          contains('android:scheme="$esquema"'),
          reason: esquema,
        );
      }
      // Y conserva lo de antes (texto, voz y TTS).
      expect(queries, contains('PROCESS_TEXT'));
      expect(queries, contains('android.speech.RecognitionService'));
      expect(queries, contains('TTS_SERVICE'));
    });

    test('la lista exacta de permisos NO cambia', () {
      final permisos = RegExp(
        r'uses-permission android:name="android\.permission\.(\w+)"',
      ).allMatches(_manifiesto()).map((m) => m.group(1)).toSet();
      expect(permisos, {
        'INTERNET',
        'USE_BIOMETRIC',
        'POST_NOTIFICATIONS',
        'RECEIVE_BOOT_COMPLETED',
        'VIBRATE',
        'CAMERA',
        // RECORD_AUDIO solo está en src/debug mientras V0 no se apruebe.
      });
    });

    test('ni ubicación, ni servicio en primer plano, ni llamadas, SMS, '
        'contactos, Bluetooth ni Health Connect', () {
      final m = _manifiesto();
      for (final p in [
        'ACCESS_FINE_LOCATION',
        'ACCESS_COARSE_LOCATION',
        'ACCESS_BACKGROUND_LOCATION',
        'FOREGROUND_SERVICE',
        'WAKE_LOCK',
        'BLUETOOTH',
        'SEND_SMS',
        'READ_SMS',
        'READ_CONTACTS',
        'WRITE_CONTACTS',
        'CALL_PHONE',
        'health.',
        'READ_EXERCISE',
        'WRITE_EXERCISE',
      ]) {
        expect(m, isNot(contains(p)), reason: p);
      }
    });

    test('sigue sin respaldo automático', () {
      final m = _manifiesto();
      expect(m, contains('android:allowBackup="false"'));
    });

    test('pubspec.yaml y pubspec.lock no traen paquetes de GPS, mapas, '
        'Bluetooth, Health Connect ni Spotify (la V1 no los necesita)', () {
      for (final archivo in ['pubspec.yaml', 'pubspec.lock']) {
        final texto = '\n${File(archivo).readAsStringSync().toLowerCase()}';
        for (final p in [
          'geolocator',
          'location',
          'flutter_map',
          'maplibre_gl',
          'latlong2',
          'gpx',
          'flutter_foreground_task',
          'flutter_background_geolocation',
          'wakelock_plus',
          'flutter_blue_plus',
          'spotify_sdk',
          'health',
        ]) {
          expect(
            texto,
            isNot(contains('\n  $p:')),
            reason: '$archivo no debe traer $p',
          );
        }
      }
    });
  });
}
