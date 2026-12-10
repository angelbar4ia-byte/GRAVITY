// Casos de uso de Música en Hábitos (Fase 8, M5): validar el enlace que se pega,
// guardar con varias actividades, quitar con «Deshacer», poner primero y abrir
// con un toque sin guardar nada. Con casos malos (CA-M-02, 05, 06, 09, 15 y 17).
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/musica/rutas_musica.dart' show pantallaMusicaProvider;
import 'package:gravity/modulos/habitos/habitos.dart' show sobrescriturasHabitos;
import 'package:gravity/modulos/habitos/musica/pantallas_musica.dart'
    show pantallaDeMusica;
import 'package:gravity/app/musica/proveedores_musica.dart';
import 'package:gravity/diseno/musica/musica.dart';
import 'package:gravity/modulos/habitos/musica/casos_uso/servicio_musica.dart';
import 'package:gravity/modulos/habitos/musica/pantallas/ajustes_musica.dart';
import 'package:gravity/modulos/habitos/musica/vistas_musica.dart';
import 'package:habitos_dominio/habitos_dominio.dart'
    show MensajesHabitos, mensajeEnlaceDeMusicaNoPermitido;

import 'ayuda_musica_app.dart';

void main() {
  late MundoMusica m;
  late ServicioMusica s;

  setUp(() {
    m = MundoMusica();
    s = ServicioMusica(
      repositorio: m.repo,
      abridor: AbridorDeMusica(EnlacesExternos(m.abridor)),
    );
  });
  tearDown(() => m.cerrar());

  group('el enlace que se pega (mismas reglas que el servidor)', () {
    test('un enlace de cada servicio permitido sirve', () {
      for (final bueno in [
        spotify,
        amazon,
        youtubeMusic,
        'https://music.apple.com/mx/playlist/ejemplo/pl.u-abc',
        'https://www.deezer.com/mx/playlist/1',
        'https://soundcloud.com/ejemplo/sets/mezcla',
        'https://tidal.com/browse/playlist/abc',
        'https://youtu.be/abc',
        // Con parámetros de seguimiento: se limpian al guardar, no estorban.
        'https://open.spotify.com/playlist/abc123?si=XYZ&utm_source=copy',
      ]) {
        expect(s.mensajeDelEnlace(bueno), isNull, reason: bueno);
      }
    });

    test('vacío no dice nada: eso lo dice el formulario', () {
      expect(s.mensajeDelEnlace(''), isNull);
      expect(s.mensajeDelEnlace('   '), isNull);
    });

    test('CASO MALO: una ruta o un mapa dice «solo listas de música»', () {
      for (final malo in [
        googleMaps,
        strava,
        osm,
        'https://maps.google.com/?q=19.4326,-99.1332',
        'https://www.komoot.com/tour/1',
        'https://m.youtube.com/playlist?list=PL1', // anfitrión que no es de la lista
        'https://music.amazon.xyz/playlists/x',
        'https://usuario@open.spotify.com/playlist/x',
        'https://open.spotify.com:443/playlist/x',
      ]) {
        expect(
          s.mensajeDelEnlace(malo),
          mensajeEnlaceDeMusicaNoPermitido,
          reason: malo,
        );
      }
    });

    test('CASO MALO: sin https, con espacios o fuera de medida pide revisar', () {
      const revisar =
          'Revisa el enlace: tiene que empezar con https:// y tener de 10 a '
          '300 caracteres.';
      for (final malo in [
        'http://open.spotify.com/playlist/x',
        'javascript:alert(1)',
        'tel:+520000000000',
        'mi lista favorita',
        'https://open.spotify.com/playlist/x y z',
        'https://open.spotify.com/${'a' * 300}',
      ]) {
        expect(s.mensajeDelEnlace(malo), revisar, reason: malo);
      }
    });

    test('un http:// de otro sitio dice «solo listas de música»', () {
      expect(
        s.mensajeDelEnlace('http://www.google.com/maps/@1,2,3z'),
        mensajeEnlaceDeMusicaNoPermitido,
      );
    });

    test('el servicio se deriva del enlace y solo se muestra', () {
      expect(s.servicioDelEnlace(spotify), 'Spotify');
      expect(s.servicioDelEnlace(amazon), 'Amazon Music');
      expect(s.servicioDelEnlace(youtubeMusic), 'YouTube Music');
      expect(s.servicioDelEnlace(googleMaps), isNull);
      expect(s.servicioDelEnlace('basura'), isNull);
    });
  });

  group('guardar', () {
    DatosListaMusica datos(
      String nombre,
      String enlace,
      List<ActividadMusicaVista> actividades,
    ) => DatosListaMusica(
      nombre: nombre,
      enlace: enlace,
      actividades: actividades,
    );

    test('una lista para varias actividades: una sola fila que aparece en cada una',
        () async {
      final l = await s.guardar(
        datos('Tranquila', spotify, [
          ActividadMusicaVista.cocinar,
          ActividadMusicaVista.leer,
        ]),
      );
      expect(l.actividades, [ActividadDeMusica.cocinar, ActividadDeMusica.leer]);
      expect(l.principal, ActividadDeMusica.cocinar);
      expect(await m.repo.listas(), hasLength(1));
      expect((await m.repo.listas(actividad: ActividadDeMusica.cocinar)).single.id, l.id);
      expect((await m.repo.listas(actividad: ActividadDeMusica.leer)).single.id, l.id);
      // En las demás no está: nunca se cae en otra actividad.
      expect(await m.repo.sugerida(ActividadDeMusica.bicicleta), isNull);
      expect(await m.repo.sugerida(ActividadDeMusica.devocional), isNull);
      // Y sube por la cola con el mismo id.
      expect(await m.enCola(), 1);
    });

    test('CASO MALO: sin actividades no se guarda nada ni se encola', () async {
      await expectLater(
        s.guardar(datos('Sin rumbo', spotify, const [])),
        throwsA(isA<MusicaInvalida>()),
      );
      expect(await m.repo.listas(), isEmpty);
      expect(await m.enCola(), 0);
    });

    test('CASO MALO: un enlace de ruta o de mapa se rechaza y no entra a la cola',
        () async {
      for (final malo in [googleMaps, strava, osm]) {
        await expectLater(
          s.guardar(datos('Mi ruta', malo, [ActividadMusicaVista.bicicleta])),
          throwsA(
            isA<MusicaInvalida>().having(
              (e) => e.esServicioNoPermitido,
              'pide «solo listas de música»',
              isTrue,
            ),
          ),
          reason: malo,
        );
      }
      expect(await m.repo.listas(), isEmpty);
      expect(await m.enCola(), 0);
    });

    test('CASO MALO: la lista 21 de una actividad se rechaza con su mensaje',
        () async {
      for (var i = 0; i < 20; i++) {
        await s.guardar(datos('Lista $i', spotify, [ActividadMusicaVista.cocinar]));
      }
      await expectLater(
        s.guardar(datos('Una más', spotify, [ActividadMusicaVista.cocinar])),
        throwsA(
          isA<MusicaActividadLlena>().having(
            (e) => e.mensaje,
            'mensaje',
            'Ya tienes 20 listas para esto; quita una.',
          ),
        ),
      );
      expect(await m.repo.listas(), hasLength(20));
    });

    test('cambiar una lista no duplica y la primera actividad es la principal',
        () async {
      final l = await s.guardar(
        datos('Cocina', spotify, [ActividadMusicaVista.cocinar]),
      );
      final c = await s.guardar(
        datos('Cocina y calma', amazon, [
          ActividadMusicaVista.descansar,
          ActividadMusicaVista.cocinar,
        ]),
        id: l.id,
      );
      expect(c.id, l.id);
      expect(c.principal, ActividadDeMusica.descansar);
      expect(await m.repo.listas(), hasLength(1));
    });

    test('un error que no es de música no enseña detalles', () {
      expect(
        mensajeDeErrorDeMusica(StateError('detalle interno')),
        'No se pudo guardar. Puedes intentarlo otra vez.',
      );
      expect(
        mensajeDeErrorDeMusica(const MusicaTopeDeListas()),
        'Llegaste al tope de listas.',
      );
    });
  });

  group('quitar, deshacer y poner primero', () {
    test('quitar y «Deshacer» devuelven la misma lista (id y orden)', () async {
      final a = await m.lista('Una', spotify, [ActividadDeMusica.cocinar]);
      final b = await m.lista('Dos', amazon, [ActividadDeMusica.cocinar]);
      await s.quitar(a);
      expect(await m.repo.listas(), [b]);
      final volvio = await s.deshacerQuitar(a);
      expect(volvio.id, a.id);
      expect(volvio.orden, a.orden);
      expect((await m.repo.listas()).map((l) => l.id), [a.id, b.id]);
    });

    test('quitar una lista que ya no está no falla', () async {
      final a = await m.lista('Una', spotify, [ActividadDeMusica.cocinar]);
      await s.quitar(a);
      await s.quitar(a);
      expect(await m.repo.listas(), isEmpty);
    });

    test('poner primero cambia la sugerida solo en esa actividad', () async {
      final a = await m.lista('Una', spotify, [
        ActividadDeMusica.cocinar,
        ActividadDeMusica.leer,
      ]);
      final b = await m.lista('Dos', amazon, [ActividadDeMusica.cocinar]);
      expect((await m.repo.sugerida(ActividadDeMusica.cocinar))!.id, a.id);
      await s.ponerPrimero(b.id, ActividadMusicaVista.cocinar);
      expect((await m.repo.sugerida(ActividadDeMusica.cocinar))!.id, b.id);
      // En «leer» solo está la primera: sigue igual.
      expect((await m.repo.sugerida(ActividadDeMusica.leer))!.id, a.id);
    });

    test('CASO MALO: poner primero en una actividad que la lista no sirve', () async {
      final a = await m.lista('Una', spotify, [ActividadDeMusica.cocinar]);
      // No cambia nada y no lanza algo que no sea un error de música.
      try {
        await s.ponerPrimero(a.id, ActividadMusicaVista.leer);
      } on ErrorDeMusica {
        // también es válido avisar sin culpa
      }
      expect((await m.repo.listas()).single.orden, a.orden);
    });
  });

  group('abrir: un toque, nada más', () {
    test('abre el enlace y NO escribe nada (ni local ni en la cola)', () async {
      final l = await m.lista('Cocina', spotify, [ActividadDeMusica.cocinar]);
      final antes = await m.enCola();
      final r = await s.abrir(l);
      expect(r, ResultadoDeAbrirMusica.abierta);
      expect(m.abridor.abiertos.single.toString(), spotify);
      expect(await m.enCola(), antes);
      expect(await m.repo.listas(), [l]);
    });

    test('con un repositorio espía, abrir no hace ninguna llamada', () async {
      final espia = RepositorioEspia();
      final servicio = ServicioMusica(
        repositorio: espia,
        abridor: AbridorDeMusica(EnlacesExternos(m.abridor)),
      );
      final l = await m.lista('Cocina', spotify, [ActividadDeMusica.cocinar]);
      await servicio.abrir(l);
      expect(espia.llamadas, isEmpty, reason: espia.llamadas.join(', '));
    });

    test('si no hay app que lo abra dice «no se pudo abrir» y no lanza', () async {
      final l = await m.lista('Cocina', spotify, [ActividadDeMusica.cocinar]);
      m.abridor.puede = false;
      expect(await s.abrir(l), ResultadoDeAbrirMusica.noSePudoAbrir);
      m.abridor.puede = true;
      m.abridor.lanza = true;
      expect(await s.abrir(l), ResultadoDeAbrirMusica.noSePudoAbrir);
    });

    test('CASO MALO: un enlace que no es de música ni siquiera llama al sistema',
        () async {
      for (final malo in [googleMaps, strava, 'javascript:alert(1)']) {
        final l = ListaDeMusica(
          id: 'x',
          nombre: 'Rara',
          actividades: [ActividadDeMusica.otra],
          enlace: malo,
          orden: 1,
        );
        expect(await s.abrir(l), ResultadoDeAbrirMusica.noSePudoAbrir);
      }
      expect(m.abridor.abiertos, isEmpty);
    });
  });

  group('vistas', () {
    test('las diez actividades de diseño son las diez del contrato, con el mismo id',
        () {
      expect(
        [for (final a in ActividadMusicaVista.values) a.id],
        ActividadDeMusica.ids,
      );
      for (final a in ActividadDeMusica.values) {
        expect(vistaDeActividad(a).id, a.id);
        expect(actividadDeVista(vistaDeActividad(a)), a);
      }
    });

    test('una lista de varias actividades aparece en cada grupo y la preseleccionada va arriba',
        () async {
      final a = await m.lista('Tranquila', spotify, [
        ActividadDeMusica.cocinar,
        ActividadDeMusica.leer,
      ]);
      final b = await m.lista('Pesas', amazon, [ActividadDeMusica.fuerza]);
      final grupos = gruposDeMusica([a, b]);
      expect([for (final g in grupos) g.actividad.id], ['fuerza', 'cocinar', 'leer']);
      expect(grupos[1].listas.single.id, a.id);
      expect(grupos[2].listas.single.id, a.id);
      // La preseleccionada sube; si no tiene listas, aparece vacía arriba.
      expect(
        [for (final g in gruposDeMusica([a, b], primero: ActividadDeMusica.leer)) g.actividad.id],
        ['leer', 'fuerza', 'cocinar'],
      );
      final vacia = gruposDeMusica([a, b], primero: ActividadDeMusica.trabajar);
      expect(vacia.first.actividad.id, 'trabajar');
      expect(vacia.first.listas, isEmpty);
    });
  });

  group('tono y límites del módulo (código fuente)', () {
    final carpeta = Directory('lib/modulos/habitos/musica');
    final archivos = [
      for (final f in carpeta.listSync(recursive: true))
        if (f is File && f.path.endsWith('.dart')) f,
    ];

    test('los textos fijos no culpan ni llevan «!»', () {
      final textos = [
        ...TextosAjustesMusica.todos,
        textoEnlaceCopiado,
        mensajeDeErrorDeMusica(StateError('x')),
        mensajeDelEnlaceDeMusica(googleMaps)!,
      ];
      for (final t in textos) {
        expect(t.contains('!'), isFalse, reason: t);
        for (final p in MensajesHabitos.prohibidas) {
          expect(t.toLowerCase().contains(p), isFalse, reason: '$p en «$t»');
        }
      }
    });

    test('ningún archivo de Música habla de historial, IA, bocinas ni cuentas', () {
      expect(archivos, isNotEmpty);
      for (final f in archivos) {
        final t = f.readAsStringSync();
        final importa = RegExp(r"^import .*$", multiLine: true)
            .allMatches(t)
            .map((x) => x.group(0)!)
            .join('\n');
        // Sin IA ni bocinas (CA-M-23 y CA-M-25).
        expect(importa.contains('puente_casa'), isFalse, reason: f.path);
        expect(importa.contains('asistente'), isFalse, reason: f.path);
        expect(importa.contains('UsoVoz'), isFalse, reason: f.path);
        expect(t.contains('UsoVoz.bocinas'), isFalse, reason: f.path);
        // Sin historial de escucha (CA-M-09).
        for (final prohibida in [
          'SesionMusica',
          'ultimaVez',
          'ultima_vez',
          'escuchado',
          'vecesAbierta',
        ]) {
          expect(t.contains(prohibida), isFalse, reason: '$prohibida en ${f.path}');
        }
      }
    });
  });

  group('conexión y límites', () {
    test('Hábitos sobrescribe las pantallas de Música (no quedan las maquetas)', () {
      final c = ProviderContainer(overrides: sobrescriturasHabitos);
      addTearDown(c.dispose);
      expect(identical(c.read(pantallaMusicaProvider), pantallaDeMusica), isTrue);
    });

    test('sin paquetes ni permisos nuevos (CA-M-16)', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      for (final paquete in [
        'audio_session',
        'audio_service',
        'just_audio',
        'spotify_sdk',
        'flutter_blue_plus',
        'receive_sharing_intent',
      ]) {
        expect(pubspec.contains('$paquete:'), isFalse, reason: paquete);
      }
      final manifiesto = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync();
      for (final permiso in [
        'BLUETOOTH',
        'BIND_NOTIFICATION_LISTENER_SERVICE',
        'FOREGROUND_SERVICE',
        'READ_MEDIA',
      ]) {
        expect(manifiesto.contains(permiso), isFalse, reason: permiso);
      }
      // Ningún filtro de «compartir» (recibir enlaces queda para después).
      expect(manifiesto.contains('android.intent.action.SEND"'), isFalse);
      expect(manifiesto.contains('android.intent.action.SEND_MULTIPLE'), isFalse);
    });
  });
}
