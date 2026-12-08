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

    test('la lista de anfitriones es la misma que la del servidor', () {
      expect(anfitrionesDeMusicaPermitidos, [
        'open.spotify.com',
        'spotify.link',
        'music.amazon.com',
        'music.amazon.com.mx',
        'music.amazon.com.br',
        'music.amazon.com.au',
        'music.amazon.co.uk',
        'music.amazon.co.jp',
        'music.amazon.ca',
        'music.amazon.de',
        'music.amazon.es',
        'music.amazon.fr',
        'music.amazon.it',
        'music.amazon.in',
        'music.amazon.nl',
        'music.youtube.com',
        'youtube.com',
        'www.youtube.com',
        'youtu.be',
        'music.apple.com',
        'deezer.com',
        'www.deezer.com',
        'dzr.page.link',
        'soundcloud.com',
        'on.soundcloud.com',
        'tidal.com',
        'listen.tidal.com',
      ]);
      expect(tiendasDeAmazonMusic, hasLength(13));
      expect(
        [for (final t in tiendasDeAmazonMusic) 'music.amazon.$t'],
        anfitrionesDeMusicaPermitidos.where((h) => h.startsWith('music.amazon.')),
      );
      // Sin comodines ni mayúsculas.
      for (final h in anfitrionesDeMusicaPermitidos) {
        expect(h, isNot(contains('*')));
        expect(h, h.toLowerCase());
      }
    });

    test('los enlaces de cada servicio se aceptan', () {
      for (final e in [
        'https://open.spotify.com/playlist/37i9dQZF1DX0XUsuxWHRQd',
        'https://spotify.link/AbCdEfGh123',
        for (final t in tiendasDeAmazonMusic)
          'https://music.amazon.$t/playlists/B012345678',
        'https://music.youtube.com/playlist?list=PLabc123',
        'https://youtube.com/playlist?list=PLabc123',
        'https://www.youtube.com/playlist?list=PLabc123',
        'https://youtu.be/abc123XYZ',
        'https://music.apple.com/mx/playlist/mi-lista/pl.abc',
        'https://deezer.com/mx/playlist/123456',
        'https://www.deezer.com/mx/playlist/123456',
        'https://dzr.page.link/AbCd',
        'https://soundcloud.com/usuario/sets/lista',
        'https://on.soundcloud.com/AbCd',
        'https://tidal.com/browse/playlist/abc-123',
        'https://listen.tidal.com/playlist/abc-123',
        // El anfitrión no distingue mayúsculas (como el servidor).
        'https://Open.Spotify.COM/playlist/abc',
        // Sin ruta, con consulta o con ancla.
        'https://youtu.be?list=abc123',
        'https://tidal.com#lista-abc',
      ]) {
        expect(lista(e).validar(), isEmpty, reason: e);
        expect(esEnlaceDeMusica(e), isTrue, reason: e);
      }
    });

    test('cualquier otro sitio se rechaza, aunque parezca de música', () {
      for (final e in [
        // Mapas y rutas.
        'https://www.google.com/maps/place/Parque',
        'https://maps.app.goo.gl/AbCdEf12345',
        'https://www.strava.com/routes/3456789012',
        'https://www.komoot.com/tour/123456789',
        'https://www.openstreetmap.org/#map=16/19.4326/-99.1332',
        'https://es.wikiloc.com/rutas-ciclismo/ruta-1234',
        'https://ejemplo.mx/lista-de-musica',
        // Falsos subdominios y dominios parecidos.
        'https://open.spotify.com.malo.mx/playlist/abc',
        'https://notspotify.com/playlist/abc',
        'https://evilspotify.com/playlist/abc',
        'https://youtube.com.malo.mx/watch?v=abc',
        'https://spotify.com.evil.test/x',
        'https://amazon.com/music/lista',
        // Subdominios comodín: ya no se aceptan.
        'https://m.youtube.com/playlist?list=PLabc123',
        'https://open.deezer.com/playlist/123',
        'https://api.soundcloud.com/playlists/123',
        'https://www.music.youtube.com/playlist?list=abc',
        'https://play.tidal.com/playlist/abc',
        'https://www.soundcloud.com/usuario/sets/lista',
        'https://www.spotify.link/AbCd',
        // Amazon: solo las trece tiendas.
        'https://music.amazon.xyz/playlists/abc',
        'https://music.amazon.com.cn/playlists/abc',
        'https://music.amazon.malo.com/playlists/abc',
        'https://music.amazon.com.mx.malo.mx/playlists/abc',
        'https://www.music.amazon.com/playlists/abc',
        'https://music.amazon./playlists/abc',
        // Punto final.
        'https://youtu.be./abc123XYZ',
        'https://open.spotify.com./playlist/abc',
        // Usuario, puerto, barra invertida, %-codificación, anfitrión vacío.
        'https://usuario@open.spotify.com/playlist/abc',
        'https://open.spotify.com@evil.example/x',
        'https://open.spotify.com:443/playlist/abc',
        'https://open.spotify.com\\@evil.example/x',
        'https://open.spotify%2Ecom/playlist/abc',
        'https://open%2espotify.com/playlist/abc',
        'https:///playlist/abc-123',
        // Esquema en mayúsculas o sin cifrar.
        'HTTPS://open.spotify.com/playlist/abc',
        'http://open.spotify.com/playlist/abc',
      ]) {
        final errores = lista(e).validar();
        expect(errores, isNotEmpty, reason: e);
        expect(esEnlaceDeMusica(e), isFalse, reason: e);
      }
      // El motivo se dice aparte para que la pantalla muestre el mensaje.
      for (final e in [
        'https://www.strava.com/routes/3456789012',
        'https://m.youtube.com/playlist?list=PLabc123',
        'https://music.amazon.xyz/playlists/abc',
        'https://open.spotify.com./playlist/abc',
        'https://open.spotify.com:443/playlist/abc',
      ]) {
        expect(
          lista(e).validar(),
          contains(errorServicioDeMusicaNoPermitido),
          reason: e,
        );
      }
    });

    test('el anfitrión se compara exacto, sin mayúsculas', () {
      expect(esAnfitrionDeMusica('Open.Spotify.com'), isTrue);
      expect(esAnfitrionDeMusica('music.amazon.com.mx'), isTrue);
      expect(esAnfitrionDeMusica('open.spotify.com.'), isFalse);
      expect(esAnfitrionDeMusica(' open.spotify.com'), isFalse);
      expect(esAnfitrionDeMusica('open.spotify.com:443'), isFalse);
      expect(esAnfitrionDeMusica('www.open.spotify.com'), isFalse);
      expect(esAnfitrionDeMusica(''), isFalse);
      expect(esAnfitrionDeMusica('music.amazon.'), isFalse);
      expect(esAnfitrionDeMusica('music.amazon.xyz'), isFalse);
    });

    test('anfitrionCrudoDeEnlace toma lo que hay hasta / ? #, sin normalizar', () {
      expect(anfitrionCrudoDeEnlace('https://youtu.be/abc'), 'youtu.be');
      expect(anfitrionCrudoDeEnlace('https://youtu.be?x=1'), 'youtu.be');
      expect(anfitrionCrudoDeEnlace('https://youtu.be#a'), 'youtu.be');
      expect(anfitrionCrudoDeEnlace('https://u@youtu.be:80/a'), 'u@youtu.be:80');
      expect(anfitrionCrudoDeEnlace('https:///a'), '');
      expect(anfitrionCrudoDeEnlace('HTTPS://youtu.be/a'), isNull);
      expect(anfitrionCrudoDeEnlace('http://youtu.be/a'), isNull);
    });

    test('validarEnlace con anfitriones exactos: motivo «servicio»', () {
      final permitidos = anfitrionesDeMusicaPermitidos.toSet();
      const https = {EsquemaEnlace.https};
      expect(
        validarEnlace(
          'https://youtu.be/abc',
          permitidos: https,
          anfitrionesExactos: permitidos,
        ).valido,
        isTrue,
      );
      for (final e in [
        'https://m.youtube.com/abc',
        'https://youtu.be:443/abc',
        'https://youtu.be./abc',
      ]) {
        final r = validarEnlace(
          e,
          permitidos: https,
          anfitrionesExactos: permitidos,
        );
        expect(r.valido, isFalse, reason: e);
      }
      expect(
        validarEnlace(
          'https://m.youtube.com/abc',
          permitidos: https,
          anfitrionesExactos: permitidos,
        ).motivo,
        'servicio',
      );
      // Sin la lista, se comporta como siempre.
      expect(
        validarEnlace('https://m.youtube.com/abc', permitidos: https).valido,
        isTrue,
      );
    });

    test('el mensaje para la persona es llano y sin culpa', () {
      expect(mensajeEnlaceDeMusicaNoPermitido, startsWith('Pega aquí solo'));
      expect(mensajeEnlaceDeMusicaNoPermitido, isNot(contains('!')));
    });
  });
}
