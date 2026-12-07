import 'package:habitos_dominio/habitos_dominio.dart';
import 'package:test/test.dart';

void main() {
  group('CA-B-14 enlaces (solo https, tel, sms y geo)', () {
    test('se aceptan los cuatro esquemas', () {
      expect(
        validarEnlace('https://open.spotify.com/playlist/abc').esquema,
        EsquemaEnlace.https,
      );
      expect(validarEnlace('tel:+520000000000').esquema, EsquemaEnlace.tel);
      expect(
        validarEnlace('sms:+520000000000?body=hola').esquema,
        EsquemaEnlace.sms,
      );
      expect(validarEnlace('geo:0,0?q=algo').esquema, EsquemaEnlace.geo);
      expect(
        validarEnlace('  https://ejemplo.mx/x  ').enlace,
        'https://ejemplo.mx/x',
      );
    });

    test('CASO MALO: se rechazan javascript, intent, file, content, http y '
        'cualquier otro', () {
      final malos = {
        'javascript:alert(1)': 'esquema',
        'JavaScript:alert(1)': 'esquema',
        'intent://scan/#Intent;scheme=zxing;end': 'esquema',
        'file:///sdcard/x.gpx': 'esquema',
        'content://com.app/x': 'esquema',
        'http://ejemplo.mx/lista': 'sin_cifrar',
        'ftp://ejemplo.mx/x': 'esquema',
        'market://details?id=x': 'esquema',
        'data:text/html,<b>x</b>': 'esquema',
        'ejemplo.mx/sin-esquema': 'forma',
        '': 'vacio',
        'https://': 'forma',
        'https:/ejemplo.mx': 'forma',
        'tel:': 'forma',
        'https://user:clave@ejemplo.mx/x': 'credenciales',
        'https://ejemplo.mx/ con espacio': 'caracteres',
      };
      for (final e in malos.entries) {
        final r = validarEnlace(e.key);
        expect(r.valido, isFalse, reason: e.key);
        expect(r.motivo, e.value, reason: e.key);
      }
    });

    test('se puede limitar a https (música y clima)', () {
      const soloHttps = {EsquemaEnlace.https};
      expect(
        validarEnlace('tel:+520000000000', permitidos: soloHttps).motivo,
        'no_permitido',
      );
      expect(
        validarEnlace('https://ejemplo.mx/x', permitidos: soloHttps).valido,
        isTrue,
      );
    });

    test('un enlace con coordenadas es una ruta: se detecta', () {
      expect(enlaceLlevaUbicacion('geo:19.432608,-99.133209'), isTrue);
      expect(
        enlaceLlevaUbicacion('https://mapa.ejemplo/?q=19.4326,-99.1332'),
        isTrue,
      );
      expect(
        enlaceLlevaUbicacion('https://mapa.ejemplo/@19.4326,-99.1332,15z'),
        isTrue,
      );
      expect(
        enlaceLlevaUbicacion('https://open.spotify.com/playlist/abc'),
        isFalse,
      );
    });

    test('listas de música: https de 10 a 300 caracteres, orden de 1 a 20', () {
      ListaMusica lista(String enlace, {int orden = 1}) => ListaMusica(
        id: 'l',
        nombre: 'Ruta del sábado',
        actividad: ActividadMusica.bicicleta,
        app: AppMusica.spotify,
        enlace: enlace,
        orden: orden,
      );
      expect(lista('https://open.spotify.com/playlist/abc').validar(), isEmpty);
      expect(lista('http://open.spotify.com/x').validar(), isNotEmpty);
      // 10 justo, pero «ab» no es un servicio de música (B7-M5).
      expect(lista('https://ab').validar(), isNotEmpty);
      expect(lista('https://a').validar(), isNotEmpty); // 9 < 10
      expect(lista('https://a.mx/${'x' * 300}').validar(), isNotEmpty);
      expect(lista('tel:+520000000000').validar(), isNotEmpty);
      expect(lista('javascript:alert(1)').validar(), isNotEmpty);
      expect(lista('https://ejemplo.mx/x', orden: 21).validar(), isNotEmpty);
      expect(
        lista('https://mapa.ejemplo/?q=19.4326,-99.1332').validar(),
        isNotEmpty,
      );
      expect(lista('https://open.spotify.com/playlist/abc').aJson().keys, [
        'id',
        'nombre',
        'actividad',
        'app',
        'enlace',
        'orden',
      ]);
    });
  });

  group('B7-M5 · solo servicios de música permitidos', () {
    ListaMusica lista(String enlace) => ListaMusica(
      id: 'l',
      nombre: 'Mi lista',
      actividad: ActividadMusica.bicicleta,
      app: AppMusica.otra,
      enlace: enlace,
    );

    test('la lista de anfitriones es la decidida por el dueño', () {
      expect(anfitrionesDeMusicaPermitidos, [
        'open.spotify.com',
        'spotify.link',
        'music.amazon.*',
        'music.youtube.com',
        'youtube.com',
        'youtu.be',
        'music.apple.com',
        'deezer.com',
        'dzr.page.link',
        'soundcloud.com',
        'on.soundcloud.com',
        'tidal.com',
      ]);
    });

    test('los enlaces de cada servicio se aceptan', () {
      for (final e in [
        'https://open.spotify.com/playlist/37i9dQZF1DX0XUsuxWHRQd',
        'https://spotify.link/AbCdEfGh123',
        'https://music.amazon.com/playlists/B012345678',
        'https://music.amazon.com.mx/playlists/B012345678',
        'https://music.amazon.es/user-playlists/abc',
        'https://music.amazon.co.uk/playlists/abc',
        'https://music.youtube.com/playlist?list=PLabc123',
        'https://www.youtube.com/playlist?list=PLabc123',
        'https://m.youtube.com/playlist?list=PLabc123',
        'https://youtu.be/abc123XYZ',
        'https://music.apple.com/mx/playlist/mi-lista/pl.abc',
        'https://www.deezer.com/mx/playlist/123456',
        'https://dzr.page.link/AbCd',
        'https://soundcloud.com/usuario/sets/lista',
        'https://on.soundcloud.com/AbCd',
        'https://tidal.com/browse/playlist/abc-123',
        'https://listen.tidal.com/playlist/abc-123',
      ]) {
        expect(lista(e).validar(), isEmpty, reason: e);
      }
    });

    test('cualquier otro sitio se rechaza, aunque parezca de música', () {
      for (final e in [
        'https://www.google.com/maps/place/Parque',
        'https://maps.app.goo.gl/AbCdEf12345',
        'https://www.strava.com/routes/3456789012',
        'https://ejemplo.mx/lista-de-musica',
        // Anfitriones que solo se parecen.
        'https://open.spotify.com.malo.mx/playlist/abc',
        'https://notspotify.com/playlist/abc',
        'https://youtube.com.malo.mx/watch?v=abc',
        'https://music.amazon.malo.com/playlists/abc',
        'https://music.amazon.com.mx.malo.mx/playlists/abc',
        'https://amazon.com/music/lista',
        'https://spotify.com.evil.test/x',
      ]) {
        expect(
          lista(e).validar(),
          contains(errorServicioDeMusicaNoPermitido),
          reason: e,
        );
      }
    });

    test('el anfitrión se compara sin mayúsculas ni punto final', () {
      expect(esAnfitrionDeMusica('Open.Spotify.com'), isTrue);
      expect(esAnfitrionDeMusica('open.spotify.com.'), isTrue);
      expect(esAnfitrionDeMusica(''), isFalse);
      expect(esAnfitrionDeMusica('music.amazon.'), isFalse);
      expect(esAnfitrionDeMusica('music.amazon.com.mx'), isTrue);
    });

    test('el mensaje para la persona es llano y sin culpa', () {
      expect(mensajeEnlaceDeMusicaNoPermitido, startsWith('Pega aquí solo'));
      expect(mensajeEnlaceDeMusicaNoPermitido, isNot(contains('!')));
    });
  });
}
