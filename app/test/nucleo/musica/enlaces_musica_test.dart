// CA-M-02, CA-M-03 y CA-M-04: los 27 anfitriones y solo ellos, la limpieza de
// los parámetros de seguimiento (`si`, `utm_*`) sin romper el enlace y el
// servicio derivado del anfitrión.
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/nucleo/musica/enlaces_musica.dart';
import 'package:habitos_dominio/habitos_dominio.dart';

void main() {
  group('limpieza del enlace (4.6, PM-07)', () {
    const casos = <String, String>{
      // Lo que se quita.
      'https://open.spotify.com/playlist/37i9?si=ABC123':
          'https://open.spotify.com/playlist/37i9',
      'https://open.spotify.com/playlist/37i9?si=ABC&utm_source=x':
          'https://open.spotify.com/playlist/37i9',
      'https://open.spotify.com/playlist/37i9?utm_campaign=a&utm_medium=b':
          'https://open.spotify.com/playlist/37i9',
      'https://music.youtube.com/playlist?list=PL1&si=Zzz':
          'https://music.youtube.com/playlist?list=PL1',
      'https://music.youtube.com/playlist?si=Zzz&list=PL1':
          'https://music.youtube.com/playlist?list=PL1',
      'https://www.youtube.com/watch?v=aB&list=PL1&utm_term=q&t=30':
          'https://www.youtube.com/watch?v=aB&list=PL1&t=30',
      // Mayúsculas en el nombre del parámetro.
      'https://open.spotify.com/album/x?SI=ABC&UTM_Source=y':
          'https://open.spotify.com/album/x',
      // El fragmento se conserva.
      'https://open.spotify.com/album/x?si=A#parte':
          'https://open.spotify.com/album/x#parte',
      // Lo que se conserva: identifica la lista.
      'https://music.youtube.com/playlist?list=PL1&v=2&t=30':
          'https://music.youtube.com/playlist?list=PL1&v=2&t=30',
      'https://open.spotify.com/playlist/37i9?context=spotify%3Aalbum%3Ax':
          'https://open.spotify.com/playlist/37i9?context=spotify%3Aalbum%3Ax',
      'https://music.apple.com/mx/playlist/x/pl.123?p=1':
          'https://music.apple.com/mx/playlist/x/pl.123?p=1',
      // Sin parámetros: no cambia.
      'https://open.spotify.com/playlist/37i9':
          'https://open.spotify.com/playlist/37i9',
      // Un parámetro que solo se parece: se queda.
      'https://open.spotify.com/playlist/x?sin=1&utmx=2&xsi=3':
          'https://open.spotify.com/playlist/x?sin=1&utmx=2&xsi=3',
      // Espacios a los lados.
      '  https://open.spotify.com/playlist/x?si=A  ':
          'https://open.spotify.com/playlist/x',
    };

    for (final e in casos.entries) {
      test(e.key, () {
        final r = limpiarEnlaceDeMusica(e.key);
        expect(r, e.value);
        // Idempotente.
        expect(limpiarEnlaceDeMusica(r), r);
      });
    }

    test('nunca cambia el anfitrión ni la ruta ni agrega parámetros', () {
      for (final e in casos.keys) {
        final antes = Uri.parse(e.trim());
        final despues = Uri.parse(limpiarEnlaceDeMusica(e));
        expect(despues.host, antes.host);
        expect(despues.path, antes.path);
        expect(
          despues.queryParametersAll.keys.toSet().difference(
            antes.queryParametersAll.keys.toSet(),
          ),
          isEmpty,
          reason: e,
        );
      }
    });

    test('caso malo: nunca se quitan los que identifican la lista', () {
      for (final p in ['list', 'v', 't', 'p', 'context', 'id']) {
        final e = 'https://music.youtube.com/playlist?$p=1&si=2';
        expect(limpiarEnlaceDeMusica(e), contains('$p=1'), reason: p);
        expect(limpiarEnlaceDeMusica(e), isNot(contains('si=')));
      }
    });
  });

  group('servicio derivado (4.5, PM-05)', () {
    test('los 27 anfitriones del dominio dan un servicio; son 8 y 27 en total', () {
      expect(anfitrionesDeMusicaPermitidos, hasLength(27));
      final servicios = <ServicioDeMusica>{};
      for (final h in anfitrionesDeMusicaPermitidos) {
        final s = servicioDeEnlace('https://$h/lista/1');
        expect(s, isNotNull, reason: h);
        servicios.add(s!);
      }
      expect(servicios, ServicioDeMusica.values.toSet());
      expect(servicios, hasLength(8));
    });

    test('app: spotify y amazon_music tienen la suya; los demás, otra', () {
      expect(servicioDeEnlace('https://open.spotify.com/x')!.app, 'spotify');
      expect(servicioDeEnlace('https://spotify.link/x')!.app, 'spotify');
      for (final tienda in tiendasDeAmazonMusic) {
        expect(
          servicioDeEnlace('https://music.amazon.$tienda/x')!.app,
          'amazon_music',
          reason: tienda,
        );
      }
      for (final h in [
        'music.youtube.com',
        'youtu.be',
        'music.apple.com',
        'deezer.com',
        'soundcloud.com',
        'tidal.com',
      ]) {
        expect(servicioDeEnlace('https://$h/x')!.app, 'otra', reason: h);
      }
    });

    test('los nombres que se muestran', () {
      expect(servicioDeEnlace('https://music.amazon.com.mx/x')!.nombre, 'Amazon Music');
      expect(servicioDeEnlace('https://music.youtube.com/x')!.nombre, 'YouTube Music');
      expect(servicioDeEnlace('https://youtu.be/x')!.nombre, 'YouTube');
    });

    test('caso malo: un anfitrión no permitido no da servicio', () {
      for (final malo in [
        'https://m.youtube.com/x',
        'https://music.amazon.xyz/x',
        'https://open.deezer.com/x',
        'https://api.soundcloud.com/x',
        'https://www.google.com/maps/@19.43,-99.13',
        'https://www.strava.com/routes/1',
        'https://www.komoot.com/tour/1',
        'http://open.spotify.com/x',
        'javascript:alert(1)',
        'https://usuario@open.spotify.com/x',
        'https://open.spotify.com:443/x',
        'https://open.spotify.com./x',
        'https://open.spotify.com\\@evil.test/x',
        '',
      ]) {
        expect(servicioDeEnlace(malo), isNull, reason: malo);
      }
    });
  });
}
