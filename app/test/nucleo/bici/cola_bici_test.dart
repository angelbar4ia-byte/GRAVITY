// CA-B-24: el registro, el historial y el mantenimiento de la bicicleta
// funcionan sin red; lo hecho se encola con los tipos habitos.bici_* y
// habitos.musica_lista y SUBE CON EL MISMO ID al volver la señal; el reintento no
// duplica y el orden respeta las llaves. Contra un PostgREST simulado que aplica
// las reglas de las migraciones 20261153 a 20261155 (upsert último gana con la
// llave primaria por persona, únicos naturales, llaves foráneas, cuota) y el
// contrato de errores de la cola:
//
// - 23514, 23505 (otro id), 42501 y 54000: permanentes (requieren atención, no
//   se reintentan);
// - 23503: se reintenta y no detiene la ronda;
// - orden: bicicletas y música; luego perfil y mantenimientos; luego salidas.
//
// Caso malo: nada se escribe directo con `upsert`; sin la cola, el servidor no
// recibe nada.
import 'dart:convert';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/bici/ids_bici.dart';
import 'package:gravity/nucleo/bici/repositorio_bici.dart';
import 'package:gravity/nucleo/cola/cola_sin_conexion.dart';
import 'package:gravity/nucleo/cola/contrato_bici.dart';
import 'package:gravity/nucleo/cola/contrato_gimnasio.dart';
import 'package:gravity/nucleo/cola/enviador_supabase.dart';
import 'package:habitos_dominio/habitos_dominio.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'ayuda_bici.dart' as ej;
import 'servidor_hab_simulado.dart';

void main() {
  // Una prueba abre dos bases (dos equipos).
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late ServidorHabSimulado servidor;
  late SupabaseClient cliente;
  late BaseLocal base;
  late DateTime ahora;
  late ColaSinConexion cola;
  late RepositorioBici repo;

  EnviadorSupabase enviador(SupabaseClient c) => EnviadorSupabase(
    c,
    tablas: const {},
    upserts: destinosUpsertDeLaApp,
    borrados: borradosDeLaApp,
  );

  setUp(() async {
    servidor = await ServidorHabSimulado.iniciar();
    cliente = await servidor.cliente(ej.persona);
    base = BaseLocal.enMemoria();
    ahora = DateTime(2026, 11, 28, 12, 30);
    cola = ColaSinConexion(
      base: base,
      enviador: enviador(cliente),
      reloj: () => ahora,
    );
    repo = RepositorioBici(base, cola: cola, reloj: () => ahora);
  });

  tearDown(() async {
    await cola.cerrar();
    await cliente.dispose();
    await base.close();
    await servidor.cerrar();
  });

  Future<RegistroPendiente> registro(String tipo, {int cual = 0}) async =>
      (await cola.registros()).where((r) => r.tipo == tipo).toList()[cual];

  /// Una bici con un mantenimiento, una salida, el perfil y una lista.
  Future<({String bici, String salida, String mant})> todo() async {
    final b = ej.bicicleta();
    await repo.guardarBicicleta(ej.persona, b);
    final s = ej.salida(bicicletaId: b.id);
    await repo.guardarSalida(ej.persona, s);
    final m = ej.mantenimiento(bicicletaId: b.id);
    await repo.guardarMantenimiento(ej.persona, m);
    await repo.guardarPerfil(
      ej.persona,
      PerfilBici(bicicletaActivaId: b.id),
    );
    await repo.guardarListaMusica(ej.persona, ej.lista());
    return (bici: b.id, salida: s.id, mant: m.id);
  }

  group('sin conexión primero, luego sube con el mismo id', () {
    test(
      'con el servidor caído todo queda local y en la cola; no es un error',
      () async {
        servidor.caido = true;
        final ids = await todo();
        // Local: se lee al instante.
        expect((await repo.salidas(ej.persona)).single.id, ids.salida);
        expect(await repo.bicicletas(ej.persona), hasLength(1));
        expect(await repo.mantenimientos(ej.persona), hasLength(1));

        final r = await cola.procesar();
        expect(r.enviados, 0);
        expect(r.rechazados, 0);
        expect(await cola.requierenAtencion(), isEmpty);
        expect(servidor.filas, isEmpty);

        // Vuelve la señal (pasa la espera).
        servidor.caido = false;
        ahora = ahora.add(const Duration(hours: 1));
        final r2 = await cola.procesar();
        expect(r2.rechazados, 0);
        expect(r2.restantes, 0);
        expect(
          servidor.de('hab_bici_salidas', ej.persona).map((s) => s['id']),
          [ids.salida],
        );
        expect(servidor.de('hab_bici_bicicletas', ej.persona), hasLength(1));
        expect(
          servidor.de('hab_bici_mantenimientos', ej.persona).single['id'],
          ids.mant,
        );
        expect(servidor.de('hab_bici_perfil', ej.persona), hasLength(1));
        expect(servidor.de('hab_musica_listas', ej.persona), hasLength(1));
        // La salida subió con SU id v5, el mismo que tiene en el equipo.
        expect(
          servidor.de('hab_bici_salidas', ej.persona).single['id'],
          IdsBici.salida(ej.persona, ej.sabado),
        );
      },
    );

    test(
      'la respuesta se pierde, el servidor sí guardó: el reintento no duplica',
      () async {
        final ids = await todo();
        servidor.perderRespuestas = 1;
        await cola.procesar();
        ahora = ahora.add(const Duration(minutes: 5));
        await cola.procesar();
        ahora = ahora.add(const Duration(minutes: 5));
        final r = await cola.procesar();
        expect(r.restantes, 0);
        for (final t in [
          'hab_bici_salidas',
          'hab_bici_bicicletas',
          'hab_bici_mantenimientos',
          'hab_bici_perfil',
          'hab_musica_listas',
        ]) {
          expect(servidor.de(t, ej.persona), hasLength(1), reason: t);
        }
        expect(servidor.de('hab_bici_salidas', ej.persona).single['id'], ids.salida);
      },
    );

    test(
      'guardar lo mismo dos veces con la misma hora es UNA entrada en la cola '
      '(idempotencia propia)',
      () async {
        final b = ej.bicicleta();
        await repo.guardarBicicleta(ej.persona, b);
        await repo.guardarBicicleta(ej.persona, b);
        expect(
          (await cola.registros()).where(
            (r) => r.tipo == TipoColaBici.bicicleta,
          ),
          hasLength(1),
        );
        await cola.procesar();
        await cola.procesar();
        expect(servidor.posts('hab_bici_bicicletas'), hasLength(1));
        expect(servidor.de('hab_bici_bicicletas', ej.persona), hasLength(1));
      },
    );

    test(
      'dos equipos registran la misma salida: mismo id y converge (último gana)',
      () async {
        final baseB = BaseLocal.enMemoria();
        addTearDown(baseB.close);
        var ahoraB = ahora.add(const Duration(minutes: 30));
        final colaB = ColaSinConexion(
          base: baseB,
          enviador: enviador(await servidor.cliente(ej.persona)),
          reloj: () => ahoraB,
        );
        addTearDown(colaB.cerrar);
        final repoB = RepositorioBici(baseB, cola: colaB, reloj: () => ahoraB);

        await repo.guardarSalida(ej.persona, ej.salida(esfuerzo: 2));
        await repoB.guardarSalida(ej.persona, ej.salida(esfuerzo: 5));
        expect(
          (await repo.salidaDelDia(ej.persona, ej.sabado))!.id,
          (await repoB.salidaDelDia(ej.persona, ej.sabado))!.id,
        );
        // B (más nuevo) llega primero; A (más viejo) después: se queda el de B.
        await colaB.procesar();
        await cola.procesar();
        final s = servidor.de('hab_bici_salidas', ej.persona);
        expect(s, hasLength(1));
        expect(s.single['esfuerzo'], 5);
        ahoraB = ahoraB.add(const Duration(minutes: 1));
      },
    );

    test(
      'editar: se sube la salida y después corregida, con el MISMO id',
      () async {
        await repo.guardarSalida(ej.persona, ej.salida(distanciaM: 60000));
        await cola.procesar();
        ahora = ahora.add(const Duration(minutes: 45));
        await repo.guardarSalida(ej.persona, ej.salida(distanciaM: 61500));
        await cola.procesar();
        final s = servidor.de('hab_bici_salidas', ej.persona).single;
        expect(s['id'], IdsBici.salida(ej.persona, ej.sabado));
        expect(s['distancia_m'], 61500);
        expect(servidor.posts('hab_bici_salidas'), hasLength(2));
      },
    );
  });

  group('orden de subida por llaves', () {
    test(
      'creado al revés (salida, mantenimiento, perfil, bicicleta), sube en orden '
      'en UNA ronda sin 23503',
      () async {
        final b = ej.bicicleta();
        // Se encolan en el peor orden posible: primero lo que depende de todo.
        await repo.guardarSalida(ej.persona, ej.salida(bicicletaId: b.id));
        await repo.guardarMantenimiento(
          ej.persona,
          ej.mantenimiento(bicicletaId: b.id),
        );
        await repo.guardarPerfil(ej.persona, PerfilBici(bicicletaActivaId: b.id));
        await repo.guardarListaMusica(ej.persona, ej.lista());
        await repo.guardarBicicleta(ej.persona, b);

        final r = await cola.procesar();
        expect(
          (r.enviados, r.reintentos, r.rechazados, r.restantes),
          (5, 0, 0, 0),
        );
        final niveles = [
          for (final p in servidor.peticiones.where((p) => p.metodo == 'POST'))
            nivelesDeSubidaBici[p.tabla]!,
        ];
        expect(
          niveles,
          [...niveles]..sort(),
          reason: servidor.ordenDeTablas.join(' > '),
        );
        final orden = servidor.ordenDeTablas;
        expect(orden.last, 'hab_bici_salidas');
        expect(
          orden.indexOf('hab_bici_bicicletas'),
          lessThan(orden.indexOf('hab_bici_perfil')),
        );
        expect(
          orden.indexOf('hab_bici_bicicletas'),
          lessThan(orden.indexOf('hab_bici_mantenimientos')),
        );
        expect(
          orden.indexOf('hab_bici_mantenimientos'),
          lessThan(orden.indexOf('hab_bici_salidas')),
        );
      },
    );

    test('un borrado sube después de las altas de la ronda', () async {
      final b = ej.bicicleta();
      await repo.guardarBicicleta(ej.persona, b);
      final s = ej.salida(bicicletaId: b.id);
      await repo.guardarSalida(ej.persona, s);
      await repo.borrarSalida(ej.persona, s.id); // deshacer antes de que suba
      await cola.procesar();
      expect(servidor.de('hab_bici_salidas', ej.persona), isEmpty);
      expect(servidor.ordenDeTablas, [
        'hab_bici_bicicletas',
        'hab_bici_salidas',
        'hab_bici_salidas#DELETE',
      ]);
    });
  });

  group('contrato de las peticiones', () {
    test(
      'upsert por la llave primaria de cada tabla, con merge-duplicates y sin '
      'columnas del servidor',
      () async {
        await todo();
        await cola.procesar();
        const esperadas = {
          'hab_bici_perfil': 'persona_id',
          'hab_bici_bicicletas': 'persona_id,id',
          'hab_bici_mantenimientos': 'persona_id,id',
          'hab_bici_salidas': 'persona_id,id',
          'hab_musica_listas': 'persona_id,id',
        };
        for (final e in esperadas.entries) {
          final p = servidor.posts(e.key).single;
          expect(p.onConflict, e.value, reason: e.key);
          expect(p.prefer, contains('resolution=merge-duplicates'));
          expect(
            p.fila.keys.toSet().difference(columnasQueSeMandanBici[e.key]!),
            isEmpty,
            reason: 'columnas de más en ${e.key}',
          );
          expect(
            p.fila.keys.toSet().intersection(
              columnasQuePoneElServidorBici[e.key]!,
            ),
            isEmpty,
          );
        }
      },
    );

    test('la preparación sube como LISTA (la forma que valida el servidor)',
        () async {
      await repo.guardarPerfil(
        ej.persona,
        PerfilBici(
          preparacion: const PreparacionPersonal().conPropio('Cargar la cámara'),
        ),
      );
      await cola.procesar();
      final prep = servidor.de('hab_bici_perfil', ej.persona).single['preparacion'];
      expect(prep, isA<List>());
      expect((prep as List).whereType<Map>().where((e) => e.containsKey('texto')),
          hasLength(1));
      expect(await cola.requierenAtencion(), isEmpty);
    });

    test(
      'el mapa que arma el dominio (PerfilBici.aJson) NO sirve tal cual: el '
      'servidor lo rechaza con 23514 (por eso el repositorio lo adapta)',
      () async {
        final tal = const PerfilBici().aJson();
        expect(tal['preparacion'], isA<Map>());
        await expectLater(
          cliente
              .from('hab_bici_perfil')
              .upsert({...tal, 'modificado_en': '2026-11-28T00:00:00Z'},
                  onConflict: 'persona_id'),
          throwsA(
            isA<PostgrestException>().having((e) => e.code, 'código', '23514'),
          ),
        );
      },
    );

    test('un on_conflict=id solo (la llave de antes) lo rechaza el servidor '
        '(42P10): la app ya no lo usa', () async {
      await expectLater(
        cliente
            .from('hab_bici_salidas')
            .upsert({'id': 'x', 'modificado_en': '2026-11-28T00:00:00Z'},
                onConflict: 'id'),
        throwsA(
          isA<PostgrestException>().having((e) => e.code, 'código', '42P10'),
        ),
      );
    });

    test(
      'ninguna carga ni petición lleva claves de ubicación, rutas o contacto',
      () async {
        await todo();
        await cola.procesar();
        // Las CLAVES (columnas y campos), no los valores: el catálogo de la
        // preparación tiene un punto «telefono_cargando» que es un valor.
        Iterable<String> claves(Object? v) sync* {
          if (v is Map) {
            for (final e in v.entries) {
              yield '${e.key}';
              yield* claves(e.value);
            }
          } else if (v is List) {
            for (final x in v) {
              yield* claves(x);
            }
          }
        }

        for (final r in await cola.registros()) {
          for (final k in claves(jsonDecode(r.carga))) {
            expect(claveHablaDeUbicacion(k), isFalse, reason: '${r.tipo}.$k');
          }
        }
        for (final p in servidor.peticiones) {
          if (p.cuerpo == null) continue;
          for (final k in claves(p.cuerpo)) {
            expect(claveHablaDeUbicacion(k), isFalse, reason: '${p.tabla}.$k');
          }
        }
      },
    );

    test('borrar una salida ya subida la borra también en el servidor', () async {
      final s = ej.salida();
      await repo.guardarSalida(ej.persona, s);
      await cola.procesar();
      expect(servidor.de('hab_bici_salidas', ej.persona), hasLength(1));
      await repo.borrarSalida(ej.persona, s.id);
      await cola.procesar();
      expect(servidor.de('hab_bici_salidas', ej.persona), isEmpty);
      final borrado = servidor.peticiones.last;
      expect(borrado.metodo, 'DELETE');
      expect(borrado.uri.queryParameters['id'], 'eq.${s.id}');
    });

    test(
      'borrar una bicicleta ya subida: se van sus mantenimientos y las salidas '
      'quedan sin bicicleta, como en el servidor',
      () async {
        final ids = await todo();
        await cola.procesar();
        await repo.borrarBicicleta(ej.persona, ids.bici);
        await cola.procesar();
        expect(servidor.de('hab_bici_bicicletas', ej.persona), isEmpty);
        expect(servidor.de('hab_bici_mantenimientos', ej.persona), isEmpty);
        expect(
          servidor.de('hab_bici_salidas', ej.persona).single['bicicleta_id'],
          isNull,
        );
        expect(await repo.mantenimientos(ej.persona), isEmpty);
        expect(
          (await repo.salidas(ej.persona)).single.bicicletaId,
          isNull,
        );
      },
    );

    test('borrar lo que ya no está no es un error (idempotente)', () async {
      await repo.borrarSalida(ej.persona, IdsBici.bicicleta());
      final r = await cola.procesar();
      expect((r.enviados, r.rechazados), (1, 0));
    });
  });

  group('errores del servidor', () {
    Future<void> permanente(String codigo, ErrorHab error) async {
      servidor.fallar('hab_bici_salidas', error);
      await repo.guardarSalida(ej.persona, ej.salida());
      final r = await cola.procesar();
      expect(
        (r.enviados, r.reintentos, r.rechazados),
        (0, 0, 1),
        reason: codigo,
      );
      final fila = await registro(TipoColaBici.salida);
      expect(fila.estado, EstadoPendiente.rechazado);
      expect(fila.ultimoError, contains(codigo));
      expect(await cola.requierenAtencion(), hasLength(1));
      // No se reintenta solo.
      final antes = servidor.peticiones.length;
      ahora = ahora.add(const Duration(days: 1));
      await cola.procesar();
      expect(servidor.peticiones, hasLength(antes));
    }

    test(
      '23514 (regla de la tabla): permanente',
      () => permanente('23514', const ErrorHab('23514', 'check violation')),
    );

    test(
      '42501 (sin permiso o columna del servidor): permanente',
      () => permanente(
        '42501',
        const ErrorHab('42501', 'permission denied', estado: 403),
      ),
    );

    test(
      '54000 (cuota de filas): permanente',
      () => permanente(
        '54000',
        const ErrorHab('54000', 'Se llegó al tope de filas'),
      ),
    );

    test('cuota real de listas de música (el tope del servidor simulado): '
        'permanente', () async {
      servidor.topes['hab_musica_listas'] = 1;
      await repo.guardarListaMusica(ej.persona, ej.lista(nombre: 'Una'));
      await repo.guardarListaMusica(ej.persona, ej.lista(nombre: 'Dos'));
      final r = await cola.procesar();
      expect((r.enviados, r.rechazados), (1, 1));
      expect(
        (await cola.requierenAtencion()).single.ultimoError,
        contains('54000'),
      );
    });

    test(
      '23505 con OTRO id (el mismo día y número): permanente, sin datos en el '
      'mensaje',
      () async {
        // Otro dispositivo (versión vieja) ya subió esa salida con otro id.
        final otro = IdsBici.bicicleta();
        servidor.filas['hab_bici_salidas'] = {
          '${ej.persona}|$otro': {
            'id': otro,
            'fecha': '2026-11-28',
            'n': 1,
            'modificado_en': '2026-11-28T00:00:00Z',
          },
        };
        await repo.guardarSalida(ej.persona, ej.salida());
        final r = await cola.procesar();
        expect((r.enviados, r.reintentos, r.rechazados), (0, 0, 1));
        final fila = await registro(TipoColaBici.salida);
        expect(fila.estado, EstadoPendiente.rechazado);
        expect(fila.ultimoError, contains('23505'));
        expect(fila.ultimoError, isNot(contains(ej.persona)));
      },
    );

    test(
      '23505 con OTRO id (el mismo mantenimiento): permanente',
      () async {
        final b = ej.bicicleta();
        await repo.guardarBicicleta(ej.persona, b);
        final otro = IdsBici.bicicleta();
        servidor.filas['hab_bici_mantenimientos'] = {
          '${ej.persona}|$otro': {
            'id': otro,
            'bicicleta_id': b.id,
            'tarea': 'lubricar_cadena',
            'fecha': '2026-11-28',
            'modificado_en': '2026-11-28T00:00:00Z',
          },
        };
        await repo.guardarMantenimiento(
          ej.persona,
          ej.mantenimiento(bicicletaId: b.id),
        );
        final r = await cola.procesar();
        expect((r.enviados, r.rechazados), (1, 1));
        expect(
          (await registro(TipoColaBici.mantenimiento)).ultimoError,
          contains('23505'),
        );
      },
    );

    test(
      '23503 (falta la bicicleta de la salida): se reintenta; no requiere '
      'atención y no detiene la ronda',
      () async {
        // La salida se encola sola, sin su bicicleta (otro equipo la sube).
        final b = IdsBici.bicicleta();
        await repo.guardarSalida(ej.persona, ej.salida(bicicletaId: b));
        await repo.guardarListaMusica(ej.persona, ej.lista());
        final r = await cola.procesar();
        expect((r.enviados, r.reintentos, r.rechazados), (1, 1, 0));
        final s = await registro(TipoColaBici.salida);
        expect(s.estado, EstadoPendiente.pendiente);
        expect(s.ultimoError, contains('23503'));
        expect(await cola.requierenAtencion(), isEmpty);

        // Llega la bicicleta (otro equipo) y, pasada la espera, la salida sube.
        servidor.filas['hab_bici_bicicletas'] = {
          '${ej.persona}|$b': {'id': b, 'modificado_en': '2026-11-28T00:00:00Z'},
        };
        ahora = ahora.add(const Duration(minutes: 1));
        final r2 = await cola.procesar();
        expect((r2.enviados, r2.restantes), (1, 0));
      },
    );

    test(
      '23503 (el bloque de la agenda aún no existe): se reintenta y luego sube',
      () async {
        final bloque = IdsBici.bicicleta();
        await repo.guardarSalida(ej.persona, ej.salida(bloqueId: bloque));
        await cola.procesar();
        expect(
          (await registro(TipoColaBici.salida)).estado,
          EstadoPendiente.pendiente,
        );
        servidor.bloques.add(bloque);
        ahora = ahora.add(const Duration(minutes: 1));
        await cola.procesar();
        expect(servidor.de('hab_bici_salidas', ej.persona), hasLength(1));
        expect(
          (await registro(TipoColaBici.salida)).estado,
          EstadoPendiente.enviado,
        );
      },
    );

    test(
      'un servidor caído (503) se reintenta con espera creciente, nunca se '
      'rechaza',
      () async {
        await repo.guardarSalida(ej.persona, ej.salida());
        servidor.caido = true;
        for (var i = 0; i < 5; i++) {
          await cola.procesar();
          ahora = ahora.add(const Duration(hours: 1));
        }
        expect(await cola.requierenAtencion(), isEmpty);
        expect(
          (await registro(TipoColaBici.salida)).estado,
          EstadoPendiente.pendiente,
        );
      },
    );
  });

  group('la tablet pública no sube lo personal solo con el nombre (D14)', () {
    test('los tipos habitos.bici_* y habitos.musica_lista son personales',
        () async {
      for (final tipo in TipoColaBici.todos) {
        await expectLater(
          () => cola.encolar(
            tipo: tipo,
            carga: const {'id': 'x'},
            personaId: ej.persona,
            origen: OrigenRegistro.tabletCasa,
          ),
          throwsArgumentError,
          reason: tipo,
        );
      }
    });
  });

  group('caso malo: nada se escribe directo con upsert', () {
    test('sin cola, el repositorio solo guarda en el equipo y el servidor no '
        'recibe nada', () async {
      final solo = RepositorioBici(base, reloj: () => ahora);
      await solo.guardarSalida(ej.persona, ej.salida());
      await solo.guardarBicicleta(ej.persona, ej.bicicleta());
      expect(await solo.salidas(ej.persona), hasLength(1));
      await cola.procesar();
      expect(servidor.peticiones, isEmpty);
    });

    test('con cola, el servidor no recibe nada hasta que la cola procesa', () async {
      await repo.guardarSalida(ej.persona, ej.salida());
      await repo.guardarBicicleta(ej.persona, ej.bicicleta());
      expect(servidor.peticiones, isEmpty);
      await cola.procesar();
      expect(servidor.peticiones, isNotEmpty);
    });
  });

  group('sin sesión no se envía nada', () {
    test('sin sesión del servidor, el enviador espera y no cuenta intentos',
        () async {
      final sinSesion = SupabaseClient(servidor.url, 'llave-publica-de-prueba');
      addTearDown(sinSesion.dispose);
      final c = ColaSinConexion(
        base: base,
        enviador: enviador(sinSesion),
        reloj: () => ahora,
      );
      addTearDown(c.cerrar);
      await repo.guardarSalida(ej.persona, ej.salida());
      await c.procesar();
      expect(servidor.peticiones, isEmpty);
      expect((await registro(TipoColaBici.salida)).intentos, 0);
    });
  });
}
