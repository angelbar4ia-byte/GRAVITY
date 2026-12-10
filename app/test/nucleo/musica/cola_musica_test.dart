// La música sin red y la cola: lo guardado queda en el equipo y SUBE CON EL MISMO
// ID al volver la señal; el reintento no duplica; último gana; el servidor
// aplica sus reglas (trigger de actividades, 23514, 54000, 42P10) y la app no
// manda nada que lo contradiga. Contra el PostgREST simulado de las tablas
// `hab_*` (ampliado con `actividades`, los 27 anfitriones, el tope y el `GET` por
// tramos).
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/nucleo/bici/repositorio_bici.dart';
import 'package:gravity/nucleo/cola/contrato_musica.dart';
import 'package:gravity/nucleo/musica/actividades_musica.dart';
import 'package:gravity/nucleo/musica/lector_musica.dart';
import 'package:habitos_dominio/habitos_dominio.dart' as dom;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../bici/ayuda_bici.dart' as bici;
import '../bici/servidor_hab_simulado.dart';
import 'ayuda_musica.dart';

const cocinar = ActividadDeMusica.cocinar;
const leer = ActividadDeMusica.leer;

void main() {
  late EquipoMusica e;

  setUp(() async => e = await EquipoMusica.abrir());
  tearDown(() => e.cerrar());

  List<Map<String, Object?>> enServidor([String quien = persona]) =>
      e.servidor.de('hab_musica_listas', quien);

  group('sin conexión primero, luego sube con el mismo id', () {
    test('con el servidor caído todo queda local y en la cola; no es un error', () async {
      e.servidor.caido = true;
      final a = await e.repo.guardar(nombre: 'A', enlace: spotify, actividades: [cocinar, leer]);
      final b = await e.repo.guardar(nombre: 'B', enlace: amazon, actividades: [leer]);
      expect(await e.repo.listas(), hasLength(2));

      final r = await e.cola.procesar();
      expect(r.enviados, 0);
      expect(r.rechazados, 0);
      expect(await e.cola.requierenAtencion(), isEmpty);
      expect(e.servidor.filas, isEmpty);

      e.servidor.caido = false;
      e.adelantar(const Duration(hours: 1));
      final r2 = await e.cola.procesar();
      expect(r2.rechazados, 0);
      expect(r2.restantes, 0);
      expect(enServidor().map((f) => f['id']).toSet(), {a.id, b.id});
      final fa = enServidor().firstWhere((f) => f['id'] == a.id);
      expect(fa['actividad'], 'cocinar');
      expect(fa['actividades'], ['cocinar', 'leer']);
      expect(fa['app'], 'spotify');
    });

    test('la subida es un upsert por persona_id,id (nunca on_conflict=id) y no manda persona_id', () async {
      await e.repo.guardar(nombre: 'A', enlace: spotify, actividades: [cocinar]);
      await e.cola.procesar();
      final post = e.servidor.posts('hab_musica_listas').single;
      expect(post.onConflict, 'persona_id,id');
      expect(post.prefer, contains('merge-duplicates'));
      expect(post.fila.keys.toSet(), columnasQueSeMandanMusica);
      expect(post.fila.keys.any(claveHablaDeHistorialMusica), isFalse);
    });

    test('una respuesta perdida y el reintento NO duplican', () async {
      await e.repo.guardar(nombre: 'A', enlace: spotify, actividades: [cocinar]);
      e.servidor.perderRespuestas = 1;
      await e.cola.procesar();
      e.adelantar(const Duration(minutes: 5));
      await e.cola.procesar();
      e.adelantar(const Duration(minutes: 5));
      final r = await e.cola.procesar();
      expect(r.restantes, 0);
      expect(enServidor(), hasLength(1));
    });

    test('último gana: la edición pisa a la anterior en el servidor', () async {
      final a = await e.repo.guardar(nombre: 'Antes', enlace: spotify, actividades: [cocinar]);
      await e.cola.procesar();
      e.adelantar(const Duration(minutes: 1));
      await e.repo.guardar(id: a.id, nombre: 'Después', enlace: amazon, actividades: [cocinar, leer]);
      e.adelantar(const Duration(hours: 1));
      await e.cola.procesar();
      final f = enServidor().single;
      expect(f['nombre'], 'Después');
      expect(f['actividades'], ['cocinar', 'leer']);
      expect(f['app'], 'amazon_music');
    });

    test('quitar sube un DELETE por id y la fila se va del servidor', () async {
      final a = await e.repo.guardar(nombre: 'A', enlace: spotify, actividades: [cocinar]);
      await e.cola.procesar();
      expect(enServidor(), hasLength(1));
      await e.repo.quitar(a.id);
      await e.cola.procesar();
      expect(enServidor(), isEmpty);
      expect(e.servidor.peticiones.last.metodo, 'DELETE');
    });
  });

  group('lo que contesta el servidor', () {
    test('un 23514 es permanente: «requiere atención», no se reintenta', () async {
      await e.repo.guardar(nombre: 'A', enlace: spotify, actividades: [cocinar]);
      e.servidor.fallar(
        'hab_musica_listas',
        const ErrorHab('23514', 'violates check constraint'),
      );
      final r = await e.cola.procesar();
      expect(r.rechazados, 1);
      expect(await e.cola.requierenAtencion(), hasLength(1));
      e.adelantar(const Duration(hours: 5));
      await e.cola.procesar();
      expect(e.servidor.posts('hab_musica_listas'), hasLength(1));
    });

    test('el tope de listas del servidor (54000) es permanente', () async {
      e.servidor.topes['hab_musica_listas'] = 1;
      await e.repo.guardar(nombre: 'Una', enlace: spotify, actividades: [cocinar]);
      await e.repo.guardar(nombre: 'Dos', enlace: spotify, actividades: [leer]);
      final r = await e.cola.procesar();
      expect(r.rechazados, 1);
      expect(enServidor(), hasLength(1));
      expect(await e.cola.requierenAtencion(), hasLength(1));
    });

    test('caso malo: on_conflict=id solo (sin la persona) da 42P10', () async {
      await expectLater(
        e.cliente.from('hab_musica_listas').upsert({
          'id': '9f1b2c34-5d6e-4f70-8a91-b2c3d4e5f607',
          'nombre': 'x',
          'actividad': 'cocinar',
          'actividades': ['cocinar'],
          'app': 'spotify',
          'enlace': spotify,
          'orden': 1,
          'modificado_en': '2026-12-08T10:00:00Z',
        }, onConflict: 'id'),
        throwsA(isA<PostgrestException>().having((x) => x.code, 'code', '42P10')),
      );
    });

    test('el servidor simulado rechaza con 23514 lo que el de verdad rechaza', () async {
      Map<String, Object?> cuerpo({
        Object? actividad = 'cocinar',
        Object? actividades = const ['cocinar'],
        String enlace = spotify,
        String nombre = 'x',
        int orden = 1,
      }) => {
        'id': '9f1b2c34-5d6e-4f70-8a91-b2c3d4e5f607',
        'nombre': nombre,
        'actividad': actividad,
        'actividades': ?actividades,
        'app': 'spotify',
        'enlace': enlace,
        'orden': orden,
        'modificado_en': '2026-12-08T10:00:00Z',
      };
      Future<String?> codigo(Map<String, Object?> c) async {
        try {
          await e.cliente.from('hab_musica_listas').upsert(c, onConflict: 'persona_id,id');
          return null;
        } on PostgrestException catch (x) {
          return x.code;
        }
      }

      expect(await codigo(cuerpo(actividades: <String>[])), '23514');
      expect(await codigo(cuerpo(actividades: ['cocinar', 'cocinar'])), '23514');
      expect(await codigo(cuerpo(actividades: [...ActividadDeMusica.ids, 'cocinar'])), '23514');
      expect(await codigo(cuerpo(actividades: ['cocinar', 'spotify'])), '23514');
      expect(await codigo(cuerpo(actividad: 'leer', actividades: ['cocinar', 'leer'])), '23514');
      expect(await codigo(cuerpo(actividad: 'musica', actividades: null)), '23514');
      expect(await codigo(cuerpo(enlace: 'https://www.strava.com/routes/1')), '23514');
      expect(await codigo(cuerpo(enlace: 'https://m.youtube.com/playlist?list=PL1')), '23514');
      expect(await codigo(cuerpo(orden: 21)), '23514');
      expect(enServidor(), isEmpty);
      // Y lo bueno entra.
      expect(await codigo(cuerpo()), isNull);
      expect(enServidor(), hasLength(1));
    });
  });

  group('convivir con la app que solo conoce una actividad (la bici)', () {
    test('la bici sigue guardando y subiendo su lista; el servidor deriva `actividades`', () async {
      final repoBici = RepositorioBici(e.base, cola: e.cola, reloj: () => e.ahora);
      await repoBici.guardarListaMusica(persona, bici.lista());
      await e.cola.procesar();
      final f = enServidor().single;
      expect(f['actividad'], 'bicicleta');
      expect(f['actividades'], ['bicicleta']);
      // Y lo ve la música, con su actividad.
      final l = (await e.repo.listas(actividad: ActividadDeMusica.bicicleta)).single;
      expect(l.actividades, [ActividadDeMusica.bicicleta]);
    });

    test('si la bici edita una lista de varias actividades sin cambiar la principal, se conservan', () async {
      final repoBici = RepositorioBici(e.base, cola: e.cola, reloj: () => e.ahora);
      final m = await e.repo.guardar(
        nombre: 'Mezcla',
        enlace: spotify,
        actividades: [ActividadDeMusica.bicicleta, cocinar],
      );
      await e.cola.procesar();
      e.adelantar(const Duration(minutes: 1));
      await repoBici.guardarListaMusica(
        persona,
        dom.ListaMusica(
          id: m.id,
          nombre: 'Mezcla editada en la bici',
          actividad: dom.ActividadMusica.bicicleta,
          app: dom.AppMusica.spotify,
          enlace: spotify,
          orden: m.orden,
        ),
      );
      e.adelantar(const Duration(hours: 1));
      await e.cola.procesar();
      // Servidor: lo que cambió la bici y las actividades intactas.
      final f = enServidor().single;
      expect(f['nombre'], 'Mezcla editada en la bici');
      expect(f['actividades'], ['bicicleta', 'cocinar']);
      // Equipo: igual.
      final l = (await e.repo.listas()).single;
      expect(l.nombre, 'Mezcla editada en la bici');
      expect(l.actividades, [ActividadDeMusica.bicicleta, cocinar]);
    });

    test('si la bici cambia la principal, la lista pasa a ser solo de esa (como el servidor)', () async {
      final repoBici = RepositorioBici(e.base, cola: e.cola, reloj: () => e.ahora);
      final m = await e.repo.guardar(
        nombre: 'Mezcla',
        enlace: spotify,
        actividades: [ActividadDeMusica.bicicleta, cocinar],
      );
      await e.cola.procesar();
      e.adelantar(const Duration(minutes: 1));
      await repoBici.guardarListaMusica(
        persona,
        dom.ListaMusica(
          id: m.id,
          nombre: 'Mezcla',
          actividad: dom.ActividadMusica.traslado,
          app: dom.AppMusica.spotify,
          enlace: spotify,
          orden: m.orden,
        ),
      );
      e.adelantar(const Duration(hours: 1));
      await e.cola.procesar();
      expect(enServidor().single['actividades'], ['traslado']);
      expect((await e.repo.listas()).single.actividades, [ActividadDeMusica.traslado]);
    });

    test('lo que baja por el camino de la bici conserva las actividades', () async {
      final repoBici = RepositorioBici(e.base, cola: e.cola, reloj: () => e.ahora);
      await repoBici.fusionarDelServidor(
        persona,
        listasMusica: [
          {
            'id': '33333333-3333-4333-8333-333333333333',
            'nombre': 'Del servidor',
            'actividad': 'leer',
            'actividades': ['leer', 'cocinar'],
            'app': 'otra',
            'enlace': youtubeMusic,
            'orden': 2,
            'modificado_en': '2026-12-08T12:00:00+00:00',
          },
        ],
      );
      expect((await e.repo.listas()).single.actividades, [leer, cocinar]);
      // La bici no la ve como suya: su dominio solo conoce cinco actividades.
      expect(await repoBici.listasMusica(persona), isEmpty);
    });

    test('caso malo: las listas de las actividades nuevas NO aparecen como listas de la bicicleta', () async {
      final repoBici = RepositorioBici(e.base, cola: e.cola, reloj: () => e.ahora);
      await e.repo.guardar(nombre: 'Cocina', enlace: spotify, actividades: [cocinar]);
      await e.repo.guardar(nombre: 'Leer', enlace: amazon, actividades: [leer]);
      await e.repo.guardar(nombre: 'Trabajo', enlace: amazon, actividades: [ActividadDeMusica.trabajar]);
      await e.repo.guardar(nombre: 'Calma', enlace: amazon, actividades: [ActividadDeMusica.descansar]);
      await e.repo.guardar(nombre: 'Mis cosas', enlace: amazon, actividades: [ActividadDeMusica.otra]);
      final deBici = await e.repo.guardar(nombre: 'Pedalear', enlace: spotify, actividades: [ActividadDeMusica.bicicleta]);
      expect(await e.repo.listas(), hasLength(6));
      // La bici solo ve la suya (y las de las cinco de antes).
      expect((await repoBici.listasMusica(persona)).map((f) => f.id), [deBici.id]);
      expect(
        (await repoBici.listasMusica(persona, actividad: 'cocinar')),
        isEmpty,
      );
    });
  });

  group('el lector por tramos y la bajada a otro equipo', () {
    test('un segundo equipo de la misma persona trae las listas con sus actividades', () async {
      final a = await e.repo.guardar(nombre: 'A', enlace: spotify, actividades: [cocinar, leer]);
      await e.repo.guardar(nombre: 'B', enlace: amazon, actividades: [ActividadDeMusica.trabajar]);
      await e.cola.procesar();

      final otro = await EquipoMusica.abrir(servidor: e.servidor);
      addTearDown(() => otro.cerrar(cerrarServidor: false));
      final n = await otro.repo.traerDelServidor(
        LectorMusicaSupabase(() => otro.cliente),
      );
      expect(n, 2);
      final listas = await otro.repo.listas();
      expect(listas.map((l) => l.nombre).toSet(), {'A', 'B'});
      expect(
        listas.firstWhere((l) => l.id == a.id).actividades,
        [cocinar, leer],
      );
      // Traerlas otra vez no cambia nada.
      expect(
        await otro.repo.traerDelServidor(LectorMusicaSupabase(() => otro.cliente)),
        0,
      );
    });

    test('lee por tramos (aunque el tramo sea de 2) y no repite', () async {
      for (var i = 1; i <= 5; i++) {
        await e.repo.guardar(nombre: 'L$i', enlace: spotify, actividades: [cocinar]);
      }
      await e.cola.procesar();
      final filas = await LectorMusicaSupabase(
        () => e.cliente,
        tramo: 2,
      ).leer();
      expect(filas, hasLength(5));
      expect(filas!.map((f) => f['id']).toSet(), hasLength(5));
      final gets = e.servidor.peticiones.where((p) => p.metodo == 'GET').toList();
      expect(gets, hasLength(3)); // 2 + 2 + 1
      expect(gets.first.uri.queryParameters['limit'], '2');
    });

    test('sin conexión: null y no se rompe nada (se sigue con lo local)', () async {
      await e.repo.guardar(nombre: 'A', enlace: spotify, actividades: [cocinar]);
      e.servidor.caido = true;
      final lector = LectorMusicaSupabase(() => e.cliente);
      expect(await lector.leer(), isNull);
      expect(await e.repo.traerDelServidor(lector), 0);
      expect(await e.repo.traerDelServidor(const LectorMusicaNulo()), 0);
      expect(await e.repo.listas(), hasLength(1));
    });

    test('lo que se quitó sin señal no vuelve al bajar, y luego se borra en el servidor', () async {
      final a = await e.repo.guardar(nombre: 'A', enlace: spotify, actividades: [cocinar]);
      await e.cola.procesar();
      e.servidor.caido = true;
      await e.repo.quitar(a.id);
      e.servidor.caido = false;
      // El servidor aún la tiene (más nueva que lo local): no vuelve.
      expect(enServidor(), hasLength(1));
      final n = await e.repo.traerDelServidor(LectorMusicaSupabase(() => e.cliente));
      expect(n, 0);
      expect(await e.repo.listas(), isEmpty);
      e.adelantar(const Duration(hours: 1));
      await e.cola.procesar();
      expect(enServidor(), isEmpty);
    });
  });

  test('la carga de la cola no lleva nada que no sea de la lista', () async {
    await e.repo.guardar(nombre: 'A', enlace: spotify, actividades: [cocinar]);
    for (final r in await e.pendientes()) {
      final carga = jsonDecode(r.carga) as Map<String, Object?>;
      for (final k in carga.keys) {
        expect(columnasQueSeMandanMusica, contains(k));
        expect(claveHablaDeHistorialMusica(k), isFalse, reason: k);
      }
    }
  });
}
