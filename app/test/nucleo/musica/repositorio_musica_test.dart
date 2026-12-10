// El repositorio local de la música (local primero + cola): guardar con varias
// actividades, limpieza del enlace, topes, quitar, deshacer, poner primero,
// aislamiento por persona y la bajada del servidor (último gana, respeta los
// borrados que esperan en la cola). Casos malos: lo que el servidor rechazaría
// (enlace de ruta, actividades vacías/repetidas/11, tope de 100 y de 20) NO entra
// a la cola ni al equipo.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/cola/contrato_musica.dart';
import 'package:gravity/nucleo/musica/actividades_musica.dart';
import 'package:gravity/nucleo/musica/contrato_musica.dart';
import 'package:gravity/nucleo/musica/repositorio_musica.dart';

import 'ayuda_musica.dart';

const cocinar = ActividadDeMusica.cocinar;
const leer = ActividadDeMusica.leer;
const bici = ActividadDeMusica.bicicleta;

void main() {
  late EquipoMusica e;
  late RepositorioMusicaLocal repo;

  setUp(() async {
    e = await EquipoMusica.abrir();
    repo = e.repo;
  });
  tearDown(() => e.cerrar());

  Future<int> filasLocales() async =>
      (await e.base.select(e.base.musicaListas).get()).length;

  Future<void> expectNadaEntro() async {
    expect(await filasLocales(), 0, reason: 'nada en el equipo');
    expect(await e.pendientes(), isEmpty, reason: 'nada en la cola');
  }

  group('guardar: local primero y a la cola', () {
    test('guarda en el equipo y encola con el tipo y las columnas del contrato', () async {
      final l = await repo.guardar(
        nombre: ' Cocina tranquila ',
        enlace: spotify,
        actividades: [cocinar],
      );
      expect(l.nombre, 'Cocina tranquila');
      expect(l.actividades, [cocinar]);
      expect(l.orden, 1);
      expect(l.app, 'spotify');
      expect(RegExp(r'^[0-9a-f-]{36}$').hasMatch(l.id), isTrue);

      final locales = await repo.listas();
      expect(locales.single.id, l.id);

      final cola = await e.pendientes(TipoColaMusica.lista);
      expect(cola, hasLength(1));
      expect(cola.single.personaId, persona);
      final carga = jsonDecode(cola.single.carga) as Map<String, Object?>;
      expect(carga.keys.toSet(), columnasQueSeMandanMusica);
      expect(carga['id'], l.id);
      expect(carga['actividad'], 'cocinar');
      expect(carga['actividades'], ['cocinar']);
      expect(carga['app'], 'spotify');
      expect(carga['orden'], 1);
      expect(carga.keys.any(claveHablaDeHistorialMusica), isFalse);
      expect(carga.containsKey('persona_id'), isFalse);
    });

    test('una lista para varias actividades: UNA fila; la primera es la principal', () async {
      final l = await repo.guardar(
        nombre: 'Tranquila',
        enlace: amazon,
        actividades: [leer, cocinar, ActividadDeMusica.descansar],
      );
      expect(await filasLocales(), 1);
      expect(l.principal, leer);
      final carga =
          jsonDecode((await e.pendientes()).single.carga) as Map<String, Object?>;
      expect(carga['actividad'], 'leer');
      expect(carga['actividades'], ['leer', 'cocinar', 'descansar']);
      expect(carga['app'], 'amazon_music');
      // La sugerida de cada una de sus actividades es ella; de otra, nada.
      expect((await repo.sugerida(cocinar))!.id, l.id);
      expect((await repo.sugerida(ActividadDeMusica.descansar))!.id, l.id);
      expect(await repo.sugerida(bici), isNull);
    });

    test('una lista nueva de varias actividades no pasa por delante de la primera de las otras', () async {
      final soloLeer = await repo.guardar(nombre: 'Solo leer', enlace: spotify, actividades: [leer]);
      final soloCocinar = await repo.guardar(nombre: 'Solo cocinar', enlace: spotify, actividades: [cocinar]);
      final mezcla = await repo.guardar(nombre: 'Aaa mezcla', enlace: amazon, actividades: [cocinar, leer]);
      expect(mezcla.orden, 2);
      expect((await repo.sugerida(leer))!.id, soloLeer.id);
      expect((await repo.sugerida(cocinar))!.id, soloCocinar.id);
      // Pero sigue sirviendo a las dos: «poner primero» la sube en cada una.
      await repo.ponerPrimero(mezcla.id, actividad: cocinar);
      expect((await repo.sugerida(cocinar))!.id, mezcla.id);
    });

    test('el servicio de cada enlace: spotify, amazon_music u otra', () async {
      final a = await repo.guardar(nombre: 'A', enlace: spotify, actividades: [cocinar]);
      final b = await repo.guardar(nombre: 'B', enlace: amazon, actividades: [cocinar]);
      final c = await repo.guardar(nombre: 'C', enlace: youtubeMusic, actividades: [cocinar]);
      expect([a.app, b.app, c.app], ['spotify', 'amazon_music', 'otra']);
      expect([a.servicioTexto, b.servicioTexto, c.servicioTexto], [
        'Spotify',
        'Amazon Music',
        'YouTube Music',
      ]);
    });

    test('el orden es el siguiente DE LA ACTIVIDAD', () async {
      final a = await repo.guardar(nombre: 'A', enlace: spotify, actividades: [cocinar]);
      final b = await repo.guardar(nombre: 'B', enlace: spotify, actividades: [cocinar]);
      final c = await repo.guardar(nombre: 'C', enlace: spotify, actividades: [bici]);
      expect([a.orden, b.orden, c.orden], [1, 2, 1]);
    });

    test('limpia si y utm_* al guardar, en el equipo y en la cola, sin romper el enlace', () async {
      final l = await repo.guardar(
        nombre: 'Con rastro',
        enlace: 'https://open.spotify.com/playlist/37i9?si=ABC123&utm_source=x&context=spotify%3Aalbum',
        actividades: [cocinar],
      );
      const limpio = 'https://open.spotify.com/playlist/37i9?context=spotify%3Aalbum';
      expect(l.enlace, limpio);
      expect((await repo.listas()).single.enlace, limpio);
      final carga =
          jsonDecode((await e.pendientes()).single.carga) as Map<String, Object?>;
      expect(carga['enlace'], limpio);
      expect(jsonEncode(carga), isNot(contains('ABC123')));
    });

    test('editar conserva el id y el orden; cambiar la principal toma el siguiente de la nueva', () async {
      await repo.guardar(nombre: 'Otra', enlace: spotify, actividades: [leer]);
      final a = await repo.guardar(nombre: 'A', enlace: spotify, actividades: [cocinar]);
      e.adelantar(const Duration(minutes: 1));
      final editada = await repo.guardar(
        id: a.id,
        nombre: 'A renombrada',
        enlace: amazon,
        actividades: [cocinar, leer],
      );
      expect(editada.id, a.id);
      expect(editada.orden, a.orden);
      expect(await filasLocales(), 2);
      expect((await repo.listas(actividad: leer)).map((l) => l.nombre), [
        'A renombrada',
        'Otra',
      ]);

      // Cambia la principal: toma el siguiente orden de la nueva actividad.
      final movida = await repo.guardar(
        id: a.id,
        nombre: 'A renombrada',
        enlace: amazon,
        actividades: [leer],
      );
      expect(movida.principal, leer);
      expect(movida.orden, 2); // «Otra» ya tenía el 1 en leer
    });

    test('editar una lista que ya no está: MusicaListaNoExiste', () async {
      await expectLater(
        repo.guardar(
          id: '00000000-0000-4000-8000-000000000001',
          nombre: 'x',
          enlace: spotify,
          actividades: [cocinar],
        ),
        throwsA(isA<MusicaListaNoExiste>()),
      );
      await expectNadaEntro();
    });

    test('mismo cambio con la misma hora es UNA entrada en la cola (idempotencia)', () async {
      final a = await repo.guardar(nombre: 'A', enlace: spotify, actividades: [cocinar]);
      await repo.guardar(id: a.id, nombre: 'A', enlace: spotify, actividades: [cocinar]);
      expect(await e.pendientes(TipoColaMusica.lista), hasLength(1));
      // Otro cambio de la misma fila, otra entrada.
      await repo.guardar(id: a.id, nombre: 'A2', enlace: spotify, actividades: [cocinar]);
      expect(await e.pendientes(TipoColaMusica.lista), hasLength(2));
    });

    test('la hora de una fila nunca retrocede aunque el reloj se atrase', () async {
      final a = await repo.guardar(nombre: 'A', enlace: spotify, actividades: [cocinar]);
      final antes = (await repo.listas()).single.modificadoEn!;
      e.adelantar(const Duration(hours: -3));
      await repo.guardar(id: a.id, nombre: 'B', enlace: spotify, actividades: [cocinar]);
      expect((await repo.listas()).single.modificadoEn!.isBefore(antes), isFalse);
    });
  });

  group('casos malos: lo que el servidor rechazaría no entra a la cola', () {
    Future<void> rechaza(
      Future<Object?> Function() hacer,
      bool Function(MusicaInvalida) cumple,
    ) async {
      await expectLater(
        hacer(),
        throwsA(isA<MusicaInvalida>().having(cumple, 'cumple', isTrue)),
      );
      await expectNadaEntro();
    }

    test('enlace de ruta, de mapa o de otro servicio: «solo listas de música»', () async {
      for (final malo in [
        'https://www.strava.com/routes/123456',
        'https://www.google.com/maps/@19.4326,-99.1332,15z',
        'https://maps.google.com/?q=19.4326,-99.1332',
        'https://m.youtube.com/playlist?list=PL1',
      ]) {
        await rechaza(
          () => repo.guardar(nombre: 'Ruta', enlace: malo, actividades: [bici]),
          (e) => e.campo == 'enlace' && e.esServicioNoPermitido,
        );
      }
    });

    test('http, otro esquema y enlaces rotos: se rechazan', () async {
      for (final malo in [
        'http://open.spotify.com/playlist/x',
        'javascript:alert(1)',
        'https://open.spotify.com/a b',
        '',
        'no es un enlace',
      ]) {
        await rechaza(
          () => repo.guardar(nombre: 'X', enlace: malo, actividades: [cocinar]),
          (e) => e.campo == 'enlace',
        );
      }
    });

    test('actividades vacías, repetidas y once', () async {
      await rechaza(
        () => repo.guardar(nombre: 'X', enlace: spotify, actividades: []),
        (e) => e.campo == 'actividades' && e.motivo == 'vacia',
      );
      await rechaza(
        () => repo.guardar(nombre: 'X', enlace: spotify, actividades: [cocinar, cocinar]),
        (e) => e.campo == 'actividades' && e.motivo == 'repetida',
      );
      await rechaza(
        () => repo.guardar(
          nombre: 'X',
          enlace: spotify,
          actividades: [...ActividadDeMusica.values, cocinar],
        ),
        (e) => e.campo == 'actividades' && e.motivo == 'muchas',
      );
    });

    test('nombre vacío o de más de 60', () async {
      await rechaza(
        () => repo.guardar(nombre: '   ', enlace: spotify, actividades: [cocinar]),
        (e) => e.campo == 'nombre',
      );
      await rechaza(
        () => repo.guardar(nombre: 'a' * 61, enlace: spotify, actividades: [cocinar]),
        (e) => e.campo == 'nombre',
      );
    });

    test('con las diez actividades en una sola lista sí se guarda', () async {
      await repo.guardar(
        nombre: 'Para todo',
        enlace: spotify,
        actividades: ActividadDeMusica.values,
      );
      expect(await filasLocales(), 1);
    });

    test('la lista 21 de una actividad: «Ya tienes 20 listas para esto; quita una.»', () async {
      for (var i = 1; i <= 20; i++) {
        await repo.guardar(nombre: 'L$i', enlace: spotify, actividades: [cocinar]);
      }
      final antes = (await e.pendientes()).length;
      await expectLater(
        repo.guardar(nombre: 'L21', enlace: spotify, actividades: [cocinar]),
        throwsA(
          isA<MusicaActividadLlena>().having(
            (x) => x.mensaje,
            'mensaje',
            'Ya tienes 20 listas para esto; quita una.',
          ),
        ),
      );
      expect(await filasLocales(), 20);
      expect((await e.pendientes()).length, antes);
      // Otra actividad sigue libre; sumar la llena a una lista existente, no.
      final otra = await repo.guardar(nombre: 'Leer 1', enlace: spotify, actividades: [leer]);
      await expectLater(
        repo.guardar(
          id: otra.id,
          nombre: 'Leer 1',
          enlace: spotify,
          actividades: [leer, cocinar],
        ),
        throwsA(isA<MusicaActividadLlena>()),
      );
    });

    test('la lista 101: «Llegaste al tope de listas.»', () async {
      // 10 actividades × 10 listas = 100.
      for (final a in ActividadDeMusica.values) {
        for (var i = 1; i <= 10; i++) {
          await repo.guardar(nombre: '${a.id} $i', enlace: spotify, actividades: [a]);
        }
      }
      expect(await filasLocales(), 100);
      final antes = (await e.pendientes()).length;
      await expectLater(
        repo.guardar(nombre: 'una más', enlace: spotify, actividades: [cocinar]),
        throwsA(
          isA<MusicaTopeDeListas>().having(
            (x) => x.mensaje,
            'mensaje',
            'Llegaste al tope de listas.',
          ),
        ),
      );
      expect(await filasLocales(), 100);
      expect((await e.pendientes()).length, antes);
      // Editar una de las 100 sí se puede.
      final una = (await repo.listas()).first;
      await repo.guardar(
        id: una.id,
        nombre: 'renombrada',
        enlace: spotify,
        actividades: una.actividades,
      );
    });
  });

  group('quitar, deshacer y poner primero', () {
    test('quitar borra del equipo y encola el borrado por id', () async {
      final a = await repo.guardar(nombre: 'A', enlace: spotify, actividades: [cocinar]);
      await repo.quitar(a.id);
      expect(await repo.listas(), isEmpty);
      final borrados = await e.pendientes(TipoColaMusica.listaBorrar);
      expect(borrados, hasLength(1));
      expect(jsonDecode(borrados.single.carga), {'id': a.id});
      // Quitar lo que ya no está no falla.
      await repo.quitar(a.id);
      await repo.quitar('00000000-0000-4000-8000-0000000000aa');
    });

    test('el «Deshacer» devuelve la misma fila y cancela el borrado que esperaba', () async {
      final a = await repo.guardar(
        nombre: 'A',
        enlace: spotify,
        actividades: [cocinar, leer],
      );
      await repo.quitar(a.id);
      e.adelantar(const Duration(seconds: 5));
      final vuelta = await repo.restaurar(a);
      expect(vuelta.id, a.id);
      expect(vuelta.orden, a.orden);
      expect(vuelta.actividades, [cocinar, leer]);
      expect((await repo.listas()).single.id, a.id);
      // El borrado ya no espera: subirlo se llevaría la lista que volvió.
      final borrados = await e.pendientes(TipoColaMusica.listaBorrar);
      expect(borrados.map((r) => r.estado.name), ['descartado']);
      // Y sube con el MISMO id.
      final r = await e.cola.procesar();
      expect(r.rechazados, 0, reason: '${await e.cola.requierenAtencion()}');
      expect(e.servidor.de('hab_musica_listas', persona).map((f) => f['id']), [a.id]);
    });

    test('poner primero: la elegida es 1; las demás se recorren; cada cambio se encola', () async {
      final a = await repo.guardar(nombre: 'A', enlace: spotify, actividades: [cocinar]);
      final b = await repo.guardar(nombre: 'B', enlace: spotify, actividades: [cocinar]);
      final c = await repo.guardar(nombre: 'C', enlace: spotify, actividades: [cocinar]);
      final otra = await repo.guardar(nombre: 'X', enlace: spotify, actividades: [leer]);
      final antes = (await e.pendientes()).length;
      e.adelantar(const Duration(seconds: 3));
      await repo.ponerPrimero(c.id, actividad: cocinar);
      final listas = await repo.listas(actividad: cocinar);
      expect(listas.map((l) => (l.nombre, l.orden)), [('C', 1), ('A', 2), ('B', 3)]);
      expect((await repo.sugerida(cocinar))!.id, c.id);
      // Solo cambiaron A, B y C; la de otra actividad ni se tocó.
      expect((await e.pendientes()).length, antes + 3);
      expect((await repo.listas(actividad: leer)).single.orden, otra.orden);
      // a y b siguen existiendo con su id.
      expect({a.id, b.id}.every((id) => listas.any((l) => l.id == id)), isTrue);
    });

    test('poner primero una que no sirve a esa actividad o que no está', () async {
      final a = await repo.guardar(nombre: 'A', enlace: spotify, actividades: [cocinar]);
      await expectLater(
        repo.ponerPrimero(a.id, actividad: leer),
        throwsA(isA<MusicaInvalida>()),
      );
      await expectLater(
        repo.ponerPrimero('00000000-0000-4000-8000-0000000000aa', actividad: cocinar),
        throwsA(isA<MusicaListaNoExiste>()),
      );
    });
  });

  group('por persona y avisos', () {
    test('lo de una persona no lo ve otra en la misma tablet', () async {
      final deBeto = RepositorioMusicaLocal(e.base, persona: otraPersona, cola: e.cola);
      addTearDown(deBeto.cerrar);
      await repo.guardar(nombre: 'De Ana', enlace: spotify, actividades: [cocinar]);
      await deBeto.guardar(nombre: 'De Beto', enlace: amazon, actividades: [cocinar]);
      expect((await repo.listas()).map((l) => l.nombre), ['De Ana']);
      expect((await deBeto.listas()).map((l) => l.nombre), ['De Beto']);
      expect((await repo.sugerida(cocinar))!.nombre, 'De Ana');
      expect((await deBeto.sugerida(cocinar))!.nombre, 'De Beto');
      await deBeto.quitar((await deBeto.listas()).single.id);
      expect(await repo.listas(), hasLength(1));
    });

    test('cambios avisa al guardar, quitar y poner primero', () async {
      var avisos = 0;
      final sub = repo.cambios.listen((_) => avisos++);
      addTearDown(sub.cancel);
      final a = await repo.guardar(nombre: 'A', enlace: spotify, actividades: [cocinar]);
      await Future<void>.delayed(Duration.zero);
      expect(avisos, 1);
      await repo.quitar(a.id);
      await Future<void>.delayed(Duration.zero);
      expect(avisos, 2);
    });

    test('sin cola (demostración y pruebas) solo se guarda en el equipo', () async {
      final solo = RepositorioMusicaLocal(e.base, persona: otraPersona);
      addTearDown(solo.cerrar);
      await solo.guardar(nombre: 'Solo local', enlace: spotify, actividades: [cocinar]);
      expect(await solo.listas(), hasLength(1));
      expect(await e.pendientes(), isEmpty);
    });
  });

  group('la tabla local no tiene columnas de historial, cuenta ni token (CA-M-09, CA-M-13)', () {
    test('las columnas son exactamente las de la lista', () async {
      final columnas = [
        for (final c in await e.base.customSelect('pragma table_info("musica_listas")').get())
          c.read<String>('name'),
      ];
      expect(columnas.toSet(), {
        'id',
        'persona_id',
        'nombre',
        'actividad',
        'actividades',
        'app',
        'enlace',
        'orden',
        'modificado_en',
      });
      expect(columnas.any(claveHablaDeHistorialMusica), isFalse);
    });

    test('no hay ninguna otra tabla de música (sesiones, historial…)', () async {
      final tablas = [
        for (final t in await e.base
            .customSelect("select name from sqlite_master where type = 'table'")
            .get())
          t.read<String>('name'),
      ];
      expect(tablas.where((t) => t.contains('musica')), ['musica_listas']);
      expect(tablas.any((t) => t.contains('sesion_musica') || t.contains('escuch')), isFalse);
    });
  });

  group('la bajada del servidor (último gana, respeta lo que se quitó)', () {
    Map<String, Object?> remota({
      String id = '11111111-1111-4111-8111-111111111111',
      String nombre = 'Remota',
      String actividad = 'cocinar',
      Object? actividades = const ['cocinar'],
      String app = 'spotify',
      String enlace = spotify,
      int orden = 1,
      String modificado = '2026-12-08T12:00:00+00:00',
      bool conActividades = true,
    }) => {
      'id': id,
      'persona_id': persona,
      'hogar_id': 'hogar',
      'nombre': nombre,
      'actividad': actividad,
      if (conActividades) 'actividades': actividades,
      'app': app,
      'enlace': enlace,
      'orden': orden,
      'modificado_en': modificado,
      'actualizado_en': '2026-12-08T12:00:01+00:00',
    };

    test('trae lo nuevo con sus actividades y avisa', () async {
      var avisos = 0;
      final sub = repo.cambios.listen((_) => avisos++);
      addTearDown(sub.cancel);
      final n = await repo.fusionarDelServidor([
        remota(actividad: 'leer', actividades: ['leer', 'cocinar'], orden: 3),
      ]);
      expect(n, 1);
      final l = (await repo.listas()).single;
      expect(l.actividades, [leer, cocinar]);
      expect(l.orden, 3);
      await Future<void>.delayed(Duration.zero);
      expect(avisos, 1);
      // Sin cambios no avisa.
      expect(await repo.fusionarDelServidor([remota(actividad: 'leer', actividades: ['leer', 'cocinar'], orden: 3)]), 0);
    });

    test('lo local más nuevo o igual se queda; lo remoto más nuevo gana', () async {
      final l = await repo.guardar(nombre: 'Local', enlace: spotify, actividades: [cocinar]);
      // Más viejo que lo local (10:00 locales = ?): pone una hora lejana al pasado.
      expect(
        await repo.fusionarDelServidor([
          remota(id: l.id, nombre: 'Vieja', modificado: '2020-01-01T00:00:00+00:00'),
        ]),
        0,
      );
      expect((await repo.listas()).single.nombre, 'Local');
      // Más nueva: gana.
      expect(
        await repo.fusionarDelServidor([
          remota(id: l.id, nombre: 'Nueva', modificado: '2099-01-01T00:00:00+00:00'),
        ]),
        1,
      );
      expect((await repo.listas()).single.nombre, 'Nueva');
      // A la misma hora que la de lo local: se queda lo local.
      final hora = (await repo.listas()).single.modificadoEn!.toIso8601String();
      expect(await repo.fusionarDelServidor([remota(id: l.id, nombre: 'Igual', modificado: hora)]), 0);
      expect((await repo.listas()).single.nombre, 'Nueva');
    });

    test('NO trae de vuelta lo que se quitó sin señal (borrado pendiente)', () async {
      final l = await repo.guardar(nombre: 'A', enlace: spotify, actividades: [cocinar]);
      await repo.quitar(l.id);
      expect(
        await repo.fusionarDelServidor([
          remota(id: l.id, nombre: 'A', modificado: '2099-01-01T00:00:00+00:00'),
        ]),
        0,
      );
      expect(await repo.listas(), isEmpty);
      // Otra lista del servidor sí entra.
      expect(await repo.fusionarDelServidor([remota()]), 1);
    });

    test('un servidor anterior (sin actividades) se deriva de `actividad`', () async {
      await repo.fusionarDelServidor([remota(actividad: 'fuerza', conActividades: false)]);
      expect((await repo.listas()).single.actividades, [ActividadDeMusica.fuerza]);
    });

    test('caso malo: filas ajenas que no cumplen las reglas se omiten', () async {
      final n = await repo.fusionarDelServidor([
        remota(enlace: 'https://www.strava.com/routes/1'),
        remota(actividades: ['leer', 'cocinar']), // la primera no es `actividad`
        remota(actividades: ['cocinar', 'cocinar']),
        remota(actividad: 'musica', actividades: ['musica']),
        remota(orden: 99),
        {...remota(), 'modificado_en': null},
      ]);
      expect(n, 0);
      expect(await repo.listas(), isEmpty);
    });

    test('las columnas de más que traiga el servidor no se guardan', () async {
      await repo.fusionarDelServidor([
        {...remota(), 'ultima_vez': '2026-12-08', 'token': 'x'},
      ]);
      final l = (await repo.listas()).single;
      expect(l.toString(), isNot(contains('token')));
      expect((await repo.listas()), hasLength(1));
    });
  });

  group('migración de la tabla local (versión 7)', () {
    test('la versión de la base es la 7 y la columna existe con valor por omisión', () async {
      expect(e.base.schemaVersion, 7);
      // Una fila insertada sin `actividades` (como la de antes) se deriva.
      await e.base.into(e.base.musicaListas).insert(
        MusicaListasCompanion.insert(
          id: '22222222-2222-4222-8222-222222222222',
          personaId: persona,
          nombre: 'De antes',
          actividad: 'traslado',
          app: 'otra',
          enlace: youtubeMusic,
          orden: 1,
          modificadoEn: DateTime(2026, 11, 1),
        ),
      );
      final l = (await repo.listas()).single;
      expect(l.actividades, [ActividadDeMusica.traslado]);
    });
  });
}
