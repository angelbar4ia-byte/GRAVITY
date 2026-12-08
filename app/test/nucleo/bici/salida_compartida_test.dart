// El modo pareja o equipo de la bicicleta (decisión D31): se comparte SOLO la
// salida planeada (día, hora y duración prevista) con el consentimiento de las dos
// personas; local primero, cola para subir, lector de solo lectura para la pareja.
// Contra un PostgREST simulado con las reglas de la migración 20261157:
//
// - sin vínculo no sube nada; con el sí de una sola parte, tampoco;
// - sin señal no se cree que hay vínculo (no sube nada; sube sola al confirmarlo);
// - 55000 («Activa el modo pareja») NO es un reintento infinito: queda en atención;
// - 23503 y la red se reintentan; 42P10 es un error de la app, no se descarta;
// - on_conflict exacto (persona_id,fecha) y solo cuatro columnas;
// - el mismo día de dos personas no choca; el último gana;
// - lo ajeno no se lee; revocar borra (local, cola y servidor);
// - «Borrar bicicleta» borra lo compartido y deja el consentimiento; «todo» revoca;
// - ningún dato de ruta, lugar, distancia, bicicleta ni contacto entra en nada.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/nucleo/avisos/repositorio_avisos.dart'
    show TipoEquipoAvisos;
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/bici/pareja/lector_salida_pareja.dart'
    show LectorSalidaParejaNulo;
import 'package:gravity/nucleo/bici/pareja/modelos_pareja.dart';
import 'package:gravity/nucleo/bici/pareja/repositorio_salida_compartida.dart';
import 'package:gravity/nucleo/bici/pareja/servicio_pareja.dart';
import 'package:gravity/nucleo/bici/repositorio_bici.dart';
import 'package:gravity/nucleo/cola/cola_sin_conexion.dart';
import 'package:gravity/nucleo/cola/contrato_gimnasio.dart';
import 'package:gravity/nucleo/cola/contrato_pareja_bici.dart';
import 'package:gravity/nucleo/cola/enviador_supabase.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'ayuda_bici.dart' as ej;
import 'ayuda_pareja.dart';
import 'servidor_hab_simulado.dart';

void main() {
  late MundoPareja mundo;
  late EquipoPareja deAna;
  late EquipoPareja deBeto;

  setUp(() async {
    mundo = await MundoPareja.crear();
    deAna = await mundo.equipo(ana);
    deBeto = await mundo.equipo(beto);
  });

  tearDown(() => mundo.cerrar());

  ServidorHabSimulado servidor() => mundo.servidor;

  Future<ResumenProceso> procesar(EquipoPareja e) => e.cola.procesar();

  /// Las dos personas se aceptan por el camino de las funciones.
  Future<void> vincularConFunciones() async {
    await deAna.clientePareja.conceder(beto);
    await deBeto.clientePareja.conceder(ana);
  }

  Future<DestinoDeMiSalida> compartir(
    EquipoPareja e, {
    DateTime? fecha,
    int inicioMin = 8 * 60,
    int duracionMin = 240,
  }) => e.repo.compartirMiSalida(
    e.persona,
    fecha: fecha ?? sabado12,
    inicioMin: inicioMin,
    duracionMin: duracionMin,
  );

  List<PeticionHab> postsCompartidos() =>
      servidor().posts(tablaSalidaCompartida);

  group('sin vínculo no se comparte nada', () {
    test(
      'sin consentimiento de nadie: no se guarda, no se encola, no sube',
      () async {
        expect(await compartir(deAna), DestinoDeMiSalida.sinVinculo);
        expect(await deAna.repo.misSalidasCompartidas(ana), isEmpty);
        expect(await deAna.pendientes(), isEmpty);
        await procesar(deAna);
        expect(postsCompartidos(), isEmpty);
        expect(servidor().de(tablaSalidaCompartida, ana), isEmpty);
      },
    );

    test('con el sí de una sola parte tampoco: se queda para ella', () async {
      await deAna.clientePareja.conceder(beto);
      expect(await compartir(deAna), DestinoDeMiSalida.sinVinculo);
      expect(await deAna.pendientes(), isEmpty);
      expect(postsCompartidos(), isEmpty);
    });

    test('el sí de la otra persona sin el mío tampoco abre nada', () async {
      await deBeto.clientePareja.conceder(ana);
      expect(await compartir(deAna), DestinoDeMiSalida.sinVinculo);
      expect(await deAna.pendientes(), isEmpty);
    });

    test('si el vínculo se cierra, lo que había guardado para compartir se borra', () async {
      mundo.servidor.pareja.persona(ana, 'Ana');
      mundo.servidor.caido = true;
      expect(await compartir(deAna), DestinoDeMiSalida.sinSenal);
      expect(await deAna.repo.misSalidasCompartidas(ana), hasLength(1));
      mundo.servidor.caido = false;
      // Hay señal y NO hay vínculo: no se comparte y se borra lo que esperaba.
      await deAna.repo.estado(ana, forzar: true);
      expect(await deAna.repo.misSalidasCompartidas(ana), isEmpty);
      expect(await deAna.pendientes(), isEmpty);
      expect(postsCompartidos(), isEmpty);
    });
  });

  group('con vínculo vigente', () {
    setUp(vincularConFunciones);

    test(
      'se guarda en el equipo, se encola y sube con la llave persona y día',
      () async {
        expect(await compartir(deAna), DestinoDeMiSalida.compartida);
        final mia = (await deAna.repo.misSalidasCompartidas(ana)).single;
        expect(mia.inicio, '08:00');
        expect(mia.duracionMin, 240);
        expect(mia.porCompartir, isFalse);
        final cola = await deAna.pendientes(TipoColaPareja.salidaCompartida);
        expect(cola, hasLength(1));
        expect(jsonDecode(cola.single.carga), {
          'fecha': '2026-12-12',
          'inicio': '08:00',
          'duracion_prevista_min': 240,
          'modificado_en': isA<String>(),
        });

        final r = await procesar(deAna);
        expect(
          r.rechazados,
          0,
          reason: '${await deAna.cola.requierenAtencion()}',
        );
        final p = postsCompartidos().single;
        expect(p.onConflict, 'persona_id,fecha', reason: 'on_conflict exacto');
        expect(p.prefer, contains('resolution=merge-duplicates'));
        // SOLO las cuatro columnas: nada de persona, hogar, pareja ni actualizado.
        expect(p.fila.keys.toSet(), {
          'fecha',
          'inicio',
          'duracion_prevista_min',
          'modificado_en',
        });
        final fila = servidor().de(tablaSalidaCompartida, ana).single;
        expect(fila['pareja_persona_id'], beto, reason: 'la pone el servidor');
        expect(fila['fecha'], '2026-12-12');
        expect(fila['duracion_prevista_min'], 240);
      },
    );

    test(
      'mi pareja la lee con un GET de solo lectura y con mi nombre',
      () async {
        await compartir(deAna);
        await procesar(deAna);
        final vistas = (await deBeto.repo.salidasDeMiPareja(beto))!;
        expect(vistas, hasLength(1));
        expect(vistas.single.nombreDeLaPareja, 'Ana');
        expect(vistas.single.inicio, '08:00');
        expect(vistas.single.duracionMin, 240);
        expect(vistas.single.fecha, sabado12);
        final gets = [
          for (final p in servidor().peticiones)
            if (p.metodo == 'GET' && p.tabla == tablaSalidaCompartida) p,
        ];
        expect(gets, isNotEmpty);
        expect(gets.last.uri.queryParameters['persona_id'], 'eq.$ana');
        expect(gets.last.uri.queryParameters['fecha'], 'gte.2026-12-08');
        // Lo de la pareja NO queda en el equipo: ni tabla ni cola.
        expect(await deBeto.repo.misSalidasCompartidas(beto), isEmpty);
        expect(await deBeto.pendientes(), isEmpty);
        expect(
          servidor().peticiones.where(
            (p) =>
                p.tabla == tablaSalidaCompartida &&
                p.metodo != 'GET' &&
                p.sujeto == beto,
          ),
          isEmpty,
          reason: 'leer no escribe nada',
        );
      },
    );

    test(
      'solo las salidas de hoy en adelante, de la más cercana a la más lejana',
      () async {
        mundo.reloj = DateTime(2026, 12, 20, 9);
        await compartir(deAna, fecha: DateTime(2026, 12, 19));
        await compartir(deAna, fecha: DateTime(2026, 12, 26));
        await compartir(deAna, fecha: DateTime(2026, 12, 21));
        await procesar(deAna);
        mundo.reloj = DateTime(2026, 12, 20, 9);
        final v = (await deBeto.repo.salidasDeMiPareja(beto, forzar: true))!;
        expect([for (final s in v) s.fecha.day], [21, 26]);
      },
    );

    test('el mismo día de dos personas no choca', () async {
      await compartir(deAna);
      await compartir(deBeto, inicioMin: 9 * 60, duracionMin: 120);
      await procesar(deAna);
      final r = await procesar(deBeto);
      expect(
        r.rechazados,
        0,
        reason: '${await deBeto.cola.requierenAtencion()}',
      );
      expect(servidor().de(tablaSalidaCompartida, ana), hasLength(1));
      expect(servidor().de(tablaSalidaCompartida, beto), hasLength(1));
      expect(
        servidor().de(tablaSalidaCompartida, ana).single['inicio'],
        '08:00:00',
      );
      expect(
        servidor().de(tablaSalidaCompartida, beto).single['inicio'],
        '09:00:00',
      );
      // Cada quien ve la de la otra.
      expect((await deAna.repo.salidasDeMiPareja(ana))!.single.inicio, '09:00');
      expect(
        (await deBeto.repo.salidasDeMiPareja(beto))!.single.inicio,
        '08:00',
      );
    });

    test('cambiar la hora el mismo día: la última gana y no duplica', () async {
      await compartir(deAna);
      mundo.reloj = mundo.reloj.add(const Duration(minutes: 5));
      await compartir(deAna, inicioMin: 7 * 60 + 30, duracionMin: 180);
      await procesar(deAna);
      final filas = servidor().de(tablaSalidaCompartida, ana);
      expect(filas, hasLength(1));
      expect(filas.single['inicio'], '07:30:00');
      expect(filas.single['duracion_prevista_min'], 180);
      expect(await deAna.repo.misSalidasCompartidas(ana), hasLength(1));
    });

    test(
      'un cambio más viejo llegado tarde no pisa al nuevo (último gana)',
      () async {
        await compartir(deAna);
        mundo.reloj = mundo.reloj.add(const Duration(minutes: 5));
        await compartir(deAna, inicioMin: 7 * 60);
        // Sube primero el nuevo y después el viejo, como si llegaran al revés.
        final entradas = await deAna.pendientes(
          TipoColaPareja.salidaCompartida,
        );
        expect(entradas, hasLength(2));
        final nuevo = entradas.last;
        final viejo = entradas.first;
        await deAna.cola.descartar(viejo.id);
        expect(nuevo.id, isNot(viejo.id));
        await procesar(deAna);
        // Ahora el viejo, a mano, con su modificado_en más viejo.
        final cargaVieja = jsonDecode(viejo.carga) as Map<String, Object?>;
        await deAna.cliente
            .from(tablaSalidaCompartida)
            .upsert(cargaVieja, onConflict: 'persona_id,fecha');
        expect(
          servidor().de(tablaSalidaCompartida, ana).single['inicio'],
          '07:00:00',
        );
      },
    );

    test('un reintento con la respuesta perdida no duplica', () async {
      await compartir(deAna);
      servidor().perderRespuestas = 1;
      await procesar(deAna);
      mundo.reloj = mundo.reloj.add(const Duration(minutes: 10));
      await procesar(deAna);
      expect(servidor().de(tablaSalidaCompartida, ana), hasLength(1));
      expect(await deAna.cola.requierenAtencion(), isEmpty);
    });

    test('lo ajeno no se lee: Cris no ve a Ana ni a Beto', () async {
      final deCris = await mundo.equipo(cris);
      await compartir(deAna);
      await compartir(deBeto);
      await procesar(deAna);
      await procesar(deBeto);
      // Su repositorio: sin vínculo, lista vacía y el lector ni se llama.
      final antes = mundo.lecturas;
      expect(await deCris.repo.salidasDeMiPareja(cris), isEmpty);
      expect(mundo.lecturas, antes);
      // Aunque pregunte por ellas directamente, el servidor (RLS) no entrega nada.
      for (final de in [ana, beto]) {
        final filas = await deCris.cliente
            .from(tablaSalidaCompartida)
            .select()
            .eq('persona_id', de);
        expect(filas, isEmpty, reason: 'Cris no ve la salida de $de');
      }
      final todas = await deCris.cliente.from(tablaSalidaCompartida).select();
      expect(todas, isEmpty);
    });

    test(
      'Cris no puede escribir en el nombre de otro ni sin vínculo (55000)',
      () async {
        final deCris = await mundo.equipo(cris);
        await expectLater(
          deCris.cliente.from(tablaSalidaCompartida).upsert({
            'fecha': '2026-12-12',
            'inicio': '08:00',
            'duracion_prevista_min': 240,
            'modificado_en': mundo.reloj.toUtc().toIso8601String(),
          }, onConflict: 'persona_id,fecha'),
          throwsA(
            isA<PostgrestException>().having((e) => e.code, 'code', '55000'),
          ),
        );
        expect(servidor().de(tablaSalidaCompartida, cris), isEmpty);
      },
    );

    test('quitar un día: borra lo local, lo pendiente y el servidor', () async {
      await compartir(deAna);
      await compartir(deAna, fecha: sabado19);
      await procesar(deAna);
      await deAna.repo.quitarMiSalida(ana, sabado12);
      expect(
        (await deAna.repo.misSalidasCompartidas(ana)).map((s) => s.fecha.day),
        [19],
      );
      await procesar(deAna);
      expect(servidor().de(tablaSalidaCompartida, ana).map((f) => f['fecha']), [
        '2026-12-19',
      ]);
      final borrado = servidor().peticiones.lastWhere(
        (p) => p.metodo == 'DELETE',
      );
      expect(borrado.uri.queryParameters['fecha'], 'eq.2026-12-12');
    });

    test('la salida compartida sube después de la salida local y de la bicicleta', () async {
      final bici = RepositorioBici(
        deAna.base,
        cola: deAna.cola,
        reloj: () => mundo.reloj,
      );
      // Primero lo compartido, luego lo local: la cola lo reordena por niveles.
      await compartir(deAna);
      final b = ej.bicicleta();
      await bici.guardarBicicleta(ana, b);
      await bici.guardarSalida(
        ana,
        ej.salida(p: ana, fecha: sabado12, bicicletaId: b.id),
      );
      final r = await procesar(deAna);
      expect(
        r.rechazados,
        0,
        reason: '${await deAna.cola.requierenAtencion()}',
      );
      expect(
        servidor().ordenDeTablas.where(
          (t) => !t.startsWith('hab_pareja') && !t.endsWith('#GET'),
        ),
        ['hab_bici_bicicletas', 'hab_bici_salidas', tablaSalidaCompartida],
      );
    });

    test(
      'en otro equipo (o al volver a entrar) se trae lo que ya compartí',
      () async {
        await compartir(deAna);
        await compartir(
          deAna,
          fecha: sabado19,
          inicioMin: 7 * 60,
          duracionMin: 180,
        );
        await procesar(deAna);
        final otro = await mundo.equipo(
          ana,
          tipo: TipoEquipoAvisos.tabletPersonal,
        );
        expect(await otro.repo.misSalidasCompartidas(ana), isEmpty);
        await otro.repo.estado(ana);
        final mias = await otro.repo.misSalidasCompartidas(ana);
        expect([for (final m in mias) m.inicio], ['08:00', '07:00']);
        expect(mias.every((m) => !m.porCompartir), isTrue);
        expect(
          await otro.pendientes(),
          isEmpty,
          reason: 'solo lectura: no se vuelve a subir',
        );
      },
    );

    test('salir de la tablet borra la copia local, no la cola; al volver se trae del servidor', () async {
      await compartir(deAna);
      await procesar(deAna);
      await compartir(deAna, fecha: sabado19);
      await RepositorioSalidaCompartida.borrarCopiaLocal(deAna.base, ana);
      expect(await deAna.repo.misSalidasCompartidas(ana), isEmpty);
      expect(
        [
          for (final r in await deAna.pendientes(
            TipoColaPareja.salidaCompartida,
          ))
            if (r.estado == EstadoPendiente.pendiente) r,
        ],
        hasLength(1),
        reason: 'lo que esperaba subir sigue',
      );
      await procesar(deAna);
      deAna.repo.olvidarEstado(ana);
      await deAna.repo.estado(ana);
      expect(await deAna.repo.misSalidasCompartidas(ana), hasLength(2));
    });

    test(
      'lo que espera su borrado en la cola no resucita al traer del servidor',
      () async {
        await compartir(deAna);
        await procesar(deAna);
        mundo.servidor.caido = false;
        await deAna.repo.quitarMiSalida(ana, sabado12);
        await deAna.repo.estado(ana, forzar: true);
        expect(await deAna.repo.misSalidasCompartidas(ana), isEmpty);
        await procesar(deAna);
        expect(servidor().de(tablaSalidaCompartida, ana), isEmpty);
      },
    );

    test('quitar un día antes de que suba: nada sube de ese día', () async {
      await compartir(deAna);
      await deAna.repo.quitarMiSalida(ana, sabado12);
      expect(await deAna.pendientes(TipoColaPareja.salidaCompartida), isEmpty);
      await procesar(deAna);
      expect(servidor().de(tablaSalidaCompartida, ana), isEmpty);
    });
  });

  group('sin señal no se cree que hay vínculo', () {
    test('no sube nada; queda guardado y sube solo al confirmar el vínculo', () async {
      mundo.vincular(ana, beto);
      mundo.servidor.caido = true;
      expect(await compartir(deAna), DestinoDeMiSalida.sinSenal);
      final mia = (await deAna.repo.misSalidasCompartidas(ana)).single;
      expect(mia.porCompartir, isTrue);
      expect(
        await deAna.pendientes(),
        isEmpty,
        reason: 'no se encola sin saber',
      );
      mundo.servidor.caido = false;
      await procesar(deAna);
      expect(postsCompartidos(), isEmpty);

      // Vuelve la señal: el estado confirma el vínculo y entonces sí se encola.
      final e = await deAna.repo.estado(ana, forzar: true);
      expect(e!.vigente, isTrue);
      expect(
        await deAna.pendientes(TipoColaPareja.salidaCompartida),
        hasLength(1),
      );
      expect(
        (await deAna.repo.misSalidasCompartidas(ana)).single.porCompartir,
        isFalse,
      );
      await procesar(deAna);
      expect(servidor().de(tablaSalidaCompartida, ana), hasLength(1));
    });

    test(
      'una respuesta vieja no se usa cuando falla la siguiente consulta',
      () async {
        mundo.vincular(ana, beto);
        final corto = await mundo.equipo(
          ana,
          tipo: TipoEquipoAvisos.tabletPersonal,
          vigenciaDelEstado: const Duration(seconds: 30),
        );
        expect(await compartir(corto), DestinoDeMiSalida.compartida);
        mundo.reloj = mundo.reloj.add(const Duration(seconds: 31));
        mundo.servidor.caido = true;
        // Caducó el estado y no hay señal: no se supone nada.
        expect(
          await compartir(corto, fecha: sabado19),
          DestinoDeMiSalida.sinSenal,
        );
        expect(await corto.repo.estado(ana), isNull);
      },
    );

    test(
      'el estado vale 60 segundos: no se pregunta en cada guardado',
      () async {
        mundo.vincular(ana, beto);
        Future<int> consultas() async => [
          for (final p in servidor().peticiones)
            if (p.tabla == 'hab_pareja_estado') p,
        ].length;
        await compartir(deAna);
        await compartir(deAna, fecha: sabado19);
        expect(await consultas(), 1);
        mundo.reloj = mundo.reloj.add(const Duration(seconds: 61));
        await compartir(deAna, fecha: DateTime(2026, 12, 26));
        expect(await consultas(), 2);
      },
    );

    test(
      'leer a la pareja sin conexión devuelve nulo (no una lista vacía)',
      () async {
        mundo.vincular(ana, beto);
        mundo.servidor.caido = true;
        expect(await deBeto.repo.salidasDeMiPareja(beto), isNull);
        expect(await deBeto.servicio.salidaDeMiPareja(), isNull);
      },
    );

    test(
      'con el estado en caché y la lectura fallando también es nulo',
      () async {
        mundo.vincular(ana, beto);
        await deBeto.repo.estado(beto);
        servidor().fallar(
          tablaSalidaCompartida,
          const ErrorHab('08006', 'conexión perdida', estado: 500),
        );
        expect(await deBeto.repo.salidasDeMiPareja(beto), isNull);
      },
    );

    test('un «no hay vínculo» en caché no le niega el modo pareja a quien acaba de ser aceptada', () async {
      await deAna.servicio.conceder(beto);
      expect(await compartir(deAna), DestinoDeMiSalida.sinVinculo);
      await deBeto.servicio.conceder(ana);
      expect(await compartir(deAna), DestinoDeMiSalida.compartida);
    });
  });

  group('errores del servidor en la cola', () {
    setUp(vincularConFunciones);

    /// Una subida que el servidor va a negar: se encola a mano, como si el
    /// vínculo se hubiera cerrado después de encolar.
    Future<void> encolarCruda(EquipoPareja e, [Map<String, Object?>? carga]) =>
        e.cola
            .encolar(
              tipo: TipoColaPareja.salidaCompartida,
              personaId: e.persona,
              carga:
                  carga ??
                  {
                    'fecha': '2026-12-12',
                    'inicio': '08:00',
                    'duracion_prevista_min': 240,
                    'modificado_en': mundo.reloj.toUtc().toIso8601String(),
                  },
            )
            .then((_) {});

    test(
      '55000: requiere atención con «Activa el modo pareja» y NO se reintenta',
      () async {
        await compartir(deAna);
        // La otra persona revoca antes de que suba.
        await deBeto.clientePareja.revocar();
        mundo.reloj = mundo.reloj.add(const Duration(minutes: 1));
        final r = await procesar(deAna);
        expect(r.rechazados, 1);
        expect(r.reintentos, 0);
        final atencion = await deAna.cola.requierenAtencion(personaId: ana);
        expect(atencion, hasLength(1));
        expect(atencion.single.ultimoError, contains('Activa el modo pareja'));
        expect(atencion.single.ultimoError, contains('55000'));
        expect(atencion.single.intentos, 1);
        // Pasa el tiempo: no vuelve a intentarse.
        mundo.reloj = mundo.reloj.add(const Duration(days: 2));
        await procesar(deAna);
        expect(postsCompartidos(), hasLength(1));
        expect(servidor().de(tablaSalidaCompartida, ana), isEmpty);
      },
    );

    test('23503 y la falta de red se reintentan; no es «atención»', () async {
      await compartir(deAna);
      servidor().fallar(
        tablaSalidaCompartida,
        const ErrorHab('23503', 'falta algo', estado: 409),
      );
      var r = await procesar(deAna);
      expect(r.rechazados, 0);
      expect(r.reintentos, 1);
      expect(await deAna.cola.requierenAtencion(), isEmpty);
      mundo.servidor.caido = true;
      mundo.reloj = mundo.reloj.add(const Duration(hours: 1));
      r = await procesar(deAna);
      expect(r.rechazados, 0);
      expect(r.reintentos, 1);
      mundo.servidor.caido = false;
      mundo.reloj = mundo.reloj.add(const Duration(hours: 2));
      r = await procesar(deAna);
      expect(r.rechazados, 0);
      expect(r.restantes, 0);
      expect(servidor().de(tablaSalidaCompartida, ana), hasLength(1));
    });

    test('42P10 (on_conflict=fecha) es un error de la app: atención, no se descarta', () async {
      final mala = ColaSinConexion(
        base: deAna.base,
        enviador: EnviadorSupabase(
          deAna.cliente,
          tablas: const {},
          upserts: {
            TipoColaPareja.salidaCompartida: const DestinoUpsert(
              tablaSalidaCompartida,
              'fecha',
            ),
          },
        ),
        reloj: () => mundo.reloj,
      );
      addTearDown(mala.cerrar);
      await compartir(deAna);
      final r = await mala.procesar();
      expect(r.rechazados, 1);
      final a = await mala.requierenAtencion();
      expect(a.single.ultimoError, contains('42P10'));
      expect(a.single.ultimoError, contains('Error de la app'));
      expect(
        a.single.estado,
        EstadoPendiente.rechazado,
        reason: 'no se descarta solo',
      );
      expect(servidor().de(tablaSalidaCompartida, ana), isEmpty);
    });

    test('el servidor simulado rechaza on_conflict=fecha y las columnas prohibidas', () async {
      final base = {
        'fecha': '2026-12-12',
        'inicio': '08:00',
        'duracion_prevista_min': 240,
        'modificado_en': mundo.reloj.toUtc().toIso8601String(),
      };
      Future<String?> codigo(
        Map<String, Object?> fila,
        String conflicto,
      ) async {
        try {
          await deAna.cliente
              .from(tablaSalidaCompartida)
              .upsert(fila, onConflict: conflicto);
          return null;
        } on PostgrestException catch (e) {
          return e.code;
        }
      }

      expect(await codigo(base, 'fecha'), '42P10');
      expect(await codigo(base, 'persona_id,id'), '42P10');
      for (final c in [
        'persona_id',
        'hogar_id',
        'pareja_persona_id',
        'actualizado_en',
      ]) {
        expect(
          await codigo({...base, c: 'x'}, 'persona_id,fecha'),
          '42501',
          reason: c,
        );
      }
      for (final c in [
        'ruta',
        'lat',
        'distancia_m',
        'bicicleta_id',
        'contacto',
      ]) {
        expect(
          await codigo({...base, c: 'x'}, 'persona_id,fecha'),
          '42703',
          reason: c,
        );
      }
      expect(
        await codigo({
          ...base,
          'duracion_prevista_min': 29,
        }, 'persona_id,fecha'),
        '23514',
      );
      expect(
        await codigo({
          ...base,
          'duracion_prevista_min': 721,
        }, 'persona_id,fecha'),
        '23514',
      );
      expect(
        await codigo({...base}..remove('inicio'), 'persona_id,fecha'),
        '23502',
      );
      expect(await codigo(base, 'persona_id,fecha'), isNull);
    });

    test('23514, 23502 y 42501 no se reintentan', () async {
      for (final (carga, codigo) in <(Map<String, Object?>, String)>[
        (
          {
            'fecha': '2026-12-12',
            'inicio': '08:00',
            'duracion_prevista_min': 10,
            'modificado_en': '2026-12-08T10:00:00Z',
          },
          '23514',
        ),
        (
          {
            'fecha': '2026-12-12',
            'duracion_prevista_min': 240,
            'modificado_en': '2026-12-08T10:00:00Z',
          },
          '23502',
        ),
      ]) {
        await encolarCruda(deAna, carga);
        final r = await procesar(deAna);
        expect(r.rechazados, 1, reason: codigo);
        expect(
          (await deAna.cola.requierenAtencion()).last.ultimoError,
          contains(codigo),
        );
      }
      expect(await deAna.cola.contarPendientes(), 0);
    });

    test('quien no usa Hábitos: 42501, atención', () async {
      await compartir(deAna);
      mundo.servidor.pareja.conHabitos.remove(ana);
      final r = await procesar(deAna);
      expect(r.rechazados, 1);
      expect(
        (await deAna.cola.requierenAtencion()).single.ultimoError,
        contains('42501'),
      );
    });

    test('54000 (tope de 400): atención', () async {
      await compartir(deAna);
      mundo.servidor.pareja.tope = 0;
      final r = await procesar(deAna);
      expect(r.rechazados, 1);
      expect(
        (await deAna.cola.requierenAtencion()).single.ultimoError,
        contains('54000'),
      );
    });

    test(
      'una clave de ruta, distancia o bicicleta en la carga NO sube nunca',
      () async {
        for (final clave in [
          'ruta',
          'distancia_m',
          'bicicleta_id',
          'contacto',
          'lat',
        ]) {
          await encolarCruda(deAna, {
            'fecha': '2026-12-12',
            'inicio': '08:00',
            'duracion_prevista_min': 240,
            'modificado_en': '2026-12-08T10:00:00Z',
            clave: ej.marcaDeUbicacion,
          });
        }
        // Una clave que pone el servidor se quita antes de subir (no da 42501).
        await encolarCruda(deAna, {
          'fecha': '2026-12-12',
          'inicio': '08:00',
          'duracion_prevista_min': 240,
          'modificado_en': '2026-12-08T10:00:00Z',
          'pareja_persona_id': beto,
        });
        final r = await procesar(deAna);
        expect(r.rechazados, 5);
        expect(r.enviados, 1);
        expect(
          postsCompartidos(),
          hasLength(1),
          reason: 'solo llegó la limpia',
        );
        expect(postsCompartidos().single.fila.keys.toSet(), {
          'fecha',
          'inicio',
          'duracion_prevista_min',
          'modificado_en',
        });
        for (final a in await deAna.cola.requierenAtencion()) {
          expect(a.ultimoError, isNot(contains(ej.marcaDeUbicacion)));
        }
      },
    );
  });

  group('validación previa (como la del servidor)', () {
    setUp(vincularConFunciones);

    test(
      'la duración de 30 a 720 y la hora real; nada llega a la cola',
      () async {
        for (final d in [0, 29, 721, 5000]) {
          await expectLater(
            compartir(deAna, duracionMin: d),
            throwsA(
              isA<SalidaCompartidaInvalida>().having(
                (e) => e.campo,
                'campo',
                'duracion_prevista_min',
              ),
            ),
            reason: '$d',
          );
        }
        for (final h in [-1, 24 * 60]) {
          await expectLater(
            compartir(deAna, inicioMin: h),
            throwsA(
              isA<SalidaCompartidaInvalida>().having(
                (e) => e.campo,
                'campo',
                'inicio',
              ),
            ),
          );
        }
        expect(await deAna.pendientes(), isEmpty);
        expect(await deAna.repo.misSalidasCompartidas(ana), isEmpty);
        // Los extremos sí valen.
        expect(
          await compartir(deAna, duracionMin: 30),
          DestinoDeMiSalida.compartida,
        );
        expect(
          await compartir(
            deAna,
            fecha: sabado19,
            duracionMin: 720,
            inicioMin: 23 * 60 + 59,
          ),
          DestinoDeMiSalida.compartida,
        );
      },
    );
  });

  group('revocar', () {
    setUp(vincularConFunciones);

    test(
      'borra lo compartido: local, cola y servidor, de las dos personas',
      () async {
        await compartir(deAna);
        await compartir(deBeto);
        await procesar(deAna);
        await procesar(deBeto);
        await compartir(deAna, fecha: sabado19); // aún sin subir
        expect(
          await deAna.pendientes(TipoColaPareja.salidaCompartida),
          isNotEmpty,
        );

        expect(await deAna.servicio.revocar(), ResultadoRevocar.hecha);
        // Local y cola de Ana: nada.
        expect(await deAna.repo.misSalidasCompartidas(ana), isEmpty);
        expect(
          await deAna.pendientes(TipoColaPareja.salidaCompartida),
          isEmpty,
        );
        // Servidor: nada de las dos, y el vínculo cerrado para las dos.
        expect(servidor().de(tablaSalidaCompartida, ana), isEmpty);
        expect(servidor().de(tablaSalidaCompartida, beto), isEmpty);
        expect(
          (await deBeto.repo.estado(beto, forzar: true))!.vigente,
          isFalse,
        );
        // Beto ya no ve nada (y su copia local de lo suyo se borra al saberlo).
        expect(await deBeto.repo.salidasDeMiPareja(beto), isEmpty);
        expect(await deBeto.repo.misSalidasCompartidas(beto), isEmpty);
      },
    );

    test(
      'después de revocar no se comparte: hay que aceptar otra vez los dos',
      () async {
        await deAna.servicio.revocar();
        expect(await compartir(deAna), DestinoDeMiSalida.sinVinculo);
        await deAna.servicio.conceder(beto);
        expect(
          await compartir(deAna),
          DestinoDeMiSalida.sinVinculo,
          reason: 'falta que Beto acepte otra vez',
        );
        await deBeto.servicio.conceder(ana);
        expect(await compartir(deAna), DestinoDeMiSalida.compartida);
      },
    );

    test('sin señal: lo local se borra ya y la revocación espera en la cola', () async {
      await compartir(deAna);
      await procesar(deAna);
      await compartir(deAna, fecha: sabado19);
      mundo.servidor.caido = true;
      expect(await deAna.servicio.revocar(), ResultadoRevocar.enCola);
      expect(await deAna.repo.misSalidasCompartidas(ana), isEmpty);
      expect(await deAna.pendientes(TipoColaPareja.salidaCompartida), isEmpty);
      final r = await deAna.pendientes(TipoColaPareja.revocar);
      expect(r, hasLength(1));
      expect(jsonDecode(r.single.carga), {'p_permiso': 'bici_salida'});
      // Mientras espera, no se sube nada aunque el vínculo siga en el servidor.
      mundo.servidor.caido = false;
      expect(
        await compartir(deAna, fecha: DateTime(2026, 12, 26)),
        DestinoDeMiSalida.revocacionPendiente,
      );
      expect(await deAna.pendientes(TipoColaPareja.salidaCompartida), isEmpty);
      // Vuelve la señal: la cola revoca y se borra lo del servidor.
      await procesar(deAna);
      expect(servidor().pareja.tieneConsentimiento(ana), isFalse);
      expect(servidor().de(tablaSalidaCompartida, ana), isEmpty);
      expect(servidor().pareja.parejaDe(beto), isNull);
    });

    test('revocar dos veces sin señal no encola dos', () async {
      mundo.servidor.caido = true;
      await deAna.servicio.revocar();
      await deAna.servicio.revocar();
      expect(await deAna.pendientes(TipoColaPareja.revocar), hasLength(1));
    });

    test('rechazar la oferta de otra persona borra lo compartido', () async {
      await compartir(deBeto);
      await procesar(deBeto);
      await deAna.servicio.rechazar(beto);
      expect(servidor().de(tablaSalidaCompartida, beto), isEmpty);
      expect((await deAna.repo.estado(ana, forzar: true))!.vigente, isFalse);
    });

    test('conceder a otra persona cierra el vínculo anterior y borra lo compartido', () async {
      await compartir(deAna);
      await procesar(deAna);
      await deAna.servicio.conceder(cris);
      expect(servidor().de(tablaSalidaCompartida, ana), isEmpty);
      expect(await deAna.repo.misSalidasCompartidas(ana), isEmpty);
      expect((await deBeto.repo.estado(beto, forzar: true))!.vigente, isFalse);
    });
  });

  group('«Borrar mis datos»', () {
    setUp(vincularConFunciones);

    test('bicicleta: borra lo compartido (local, cola y servidor) y NO el consentimiento', () async {
      await compartir(deAna);
      await compartir(deBeto);
      await procesar(deAna);
      await procesar(deBeto);
      await compartir(deAna, fecha: sabado19);

      await deAna.servicio.alBorrar(revocar: false);
      expect(await deAna.repo.misSalidasCompartidas(ana), isEmpty);
      expect(await deAna.pendientes(TipoColaPareja.salidaCompartida), isEmpty);
      final borrados = await deAna.pendientes(
        TipoColaPareja.salidaCompartidaBorrar,
      );
      expect(borrados, hasLength(1));
      expect(jsonDecode(borrados.single.carga), {'todas': true});
      expect(await deAna.pendientes(TipoColaPareja.revocar), isEmpty);

      final r = await procesar(deAna);
      expect(
        r.rechazados,
        0,
        reason: '${await deAna.cola.requierenAtencion()}',
      );
      expect(servidor().de(tablaSalidaCompartida, ana), isEmpty);
      expect(
        servidor().de(tablaSalidaCompartida, beto),
        hasLength(1),
        reason: 'lo de Beto no se toca',
      );
      final d = servidor().peticiones.lastWhere((p) => p.metodo == 'DELETE');
      expect(d.uri.queryParameters, {
        'persona_id': 'eq.$ana',
      }, reason: 'siempre con filtro');
      // El consentimiento y el vínculo siguen.
      expect(servidor().pareja.concedidoA(ana), beto);
      expect(servidor().pareja.parejaDe(ana), beto);
      expect((await deAna.repo.estado(ana, forzar: true))!.vigente, isTrue);
      // Y se puede volver a compartir sin aceptar de nuevo.
      expect(await compartir(deAna), DestinoDeMiSalida.compartida);
    });

    test('todo: además revoca (el vínculo se cierra para las dos)', () async {
      await compartir(deAna);
      await compartir(deBeto);
      await procesar(deAna);
      await procesar(deBeto);
      await deAna.servicio.alBorrar(revocar: true);
      expect(await deAna.pendientes(TipoColaPareja.revocar), hasLength(1));
      final r = await procesar(deAna);
      expect(
        r.rechazados,
        0,
        reason: '${await deAna.cola.requierenAtencion()}',
      );
      expect(servidor().pareja.tieneConsentimiento(ana), isFalse);
      expect(servidor().pareja.parejaDe(beto), isNull);
      expect(servidor().de(tablaSalidaCompartida, ana), isEmpty);
      expect(servidor().de(tablaSalidaCompartida, beto), isEmpty);
    });

    test('sin señal queda en la cola y sube al volver', () async {
      await compartir(deAna);
      await procesar(deAna);
      mundo.servidor.caido = true;
      await deAna.servicio.alBorrar(revocar: false);
      await procesar(deAna);
      expect(servidor().de(tablaSalidaCompartida, ana), hasLength(1));
      mundo.servidor.caido = false;
      mundo.reloj = mundo.reloj.add(const Duration(hours: 1));
      await procesar(deAna);
      expect(servidor().de(tablaSalidaCompartida, ana), isEmpty);
    });

    test('un DELETE sin filtro lo niega el servidor (safeupdate)', () async {
      await expectLater(
        deAna.cliente.from(tablaSalidaCompartida).delete().neq('fecha', 'x'),
        completes,
        reason: 'con un filtro cualquiera pasa',
      );
      final enviadorSinFiltro = EnviadorSupabase(
        deAna.cliente,
        tablas: const {},
        borrados: borradosDeLaApp,
      );
      await expectLater(
        enviadorSinFiltro.enviar(
          PeticionEnvio(
            id: 'x',
            tipo: TipoColaPareja.salidaCompartidaBorrar,
            carga: const {},
            creadoEn: mundo.reloj,
            intento: 1,
            personaId: ana,
          ),
        ),
        throwsA(isA<RechazoEnvio>()),
        reason: 'la app no manda un DELETE sin decir qué',
      );
    });
  });

  group('lo que NO entra: ruta, lugar, distancia, bicicleta ni contacto', () {
    test(
      'una cadena marcada por toda la base local, la cola y el servidor',
      () async {
        await vincularConFunciones();
        // Todo lo que la bicicleta guarda, con la marca puesta donde cabe.
        final bici = RepositorioBici(
          deAna.base,
          cola: deAna.cola,
          reloj: () => mundo.reloj,
        );
        final b = ej.bicicleta(nombre: ej.marcaDeUbicacion);
        await bici.guardarBicicleta(ana, b);
        await bici.guardarSalida(
          ana,
          ej.salida(
            p: ana,
            fecha: sabado12,
            bicicletaId: b.id,
            distanciaM: 123456,
          ),
        );
        await compartir(deAna);
        await procesar(deAna);

        // 1) Lo compartido: la tabla local, la cola y el servidor.
        final local = await deAna.base
            .select(deAna.base.biciSalidaCompartida)
            .get();
        final colaCompartida = [
          for (final r in await deAna.cola.registros())
            if (TipoColaPareja.todos.contains(r.tipo)) r.carga,
        ];
        final enElServidor = servidor().de(tablaSalidaCompartida, ana);
        final posts = [for (final p in postsCompartidos()) p.cuerpo];
        final rpc = [
          for (final p in servidor().peticiones)
            if (p.uri.pathSegments.contains('rpc')) p.cuerpo,
        ];
        final todo = jsonEncode({
          'local': [for (final f in local) f.toJson()],
          'cola': colaCompartida,
          'servidor': enElServidor,
          'posts': posts,
          'rpc': rpc,
        });
        for (final marca in [
          ej.marcaDeUbicacion,
          ej.marcaDeContacto,
          ej.telefonoDeEjemplo,
          '123456',
          b.id,
          'distancia',
          'bicicleta',
          'ruta',
          'contacto',
        ]) {
          expect(todo, isNot(contains(marca)), reason: marca);
        }
        // 2) Solo cuatro claves en cada cuerpo; en el servidor, las seis de la tabla.
        for (final cuerpo in posts) {
          expect((cuerpo! as Map).keys.toSet(), {
            'fecha',
            'inicio',
            'duracion_prevista_min',
            'modificado_en',
          });
        }
        for (final fila in enElServidor) {
          for (final k in fila.keys) {
            expect(claveProhibidaEnSalidaCompartida(k), isFalse, reason: k);
          }
        }
        // 3) Y las otras tablas SÍ llevan lo suyo (la prueba mira donde debe).
        expect(
          jsonEncode(servidor().de('hab_bici_bicicletas', ana)),
          contains(ej.marcaDeUbicacion),
        );
      },
    );

    test('las columnas de la tabla local son solo las de la salida', () {
      final columnas = {
        for (final c in deAna.base.biciSalidaCompartida.$columns) c.name,
      };
      expect(columnas, {
        'persona_id',
        'fecha',
        'inicio',
        'duracion_prevista_min',
        'por_compartir',
        'modificado_en',
      });
      for (final c in columnas) {
        expect(claveProhibidaEnSalidaCompartida(c), isFalse, reason: c);
      }
    });
  });

  group('equipos', () {
    test('tablet pública: ni ve, ni comparte, ni pregunta nada', () async {
      mundo.vincular(ana, beto);
      final publica = await mundo.equipo(
        ana,
        tipo: TipoEquipoAvisos.tabletPublica,
      );
      final antes = servidor().peticiones.length;
      expect(await publica.repo.estado(ana), isNull);
      expect(await publica.repo.salidasDeMiPareja(ana), isNull);
      expect(await compartir(publica), DestinoDeMiSalida.equipoNoAdmite);
      expect(
        servidor().peticiones.length,
        antes,
        reason: 'no consulta ni escribe',
      );
      expect(await publica.repo.misSalidasCompartidas(ana), isEmpty);
      await expectLater(
        publica.servicio.conceder(beto),
        throwsA(
          isA<ErrorPareja>().having(
            (e) => e.tipo,
            'tipo',
            TipoErrorPareja.sinPermiso,
          ),
        ),
      );
      await expectLater(
        publica.servicio.revocar(),
        throwsA(isA<ErrorPareja>()),
      );
      expect(await publica.servicio.candidatas(), isNull);
    });

    test(
      'laptop: ve la salida de la pareja y revoca, pero no activa ni comparte',
      () async {
        mundo.vincular(ana, beto);
        // Beto comparte desde su teléfono.
        await compartir(deBeto);
        await procesar(deBeto);
        final laptop = await mundo.equipo(ana, tipo: TipoEquipoAvisos.laptop);
        expect((await laptop.repo.estado(ana))!.vigente, isTrue);
        final v = (await laptop.repo.salidasDeMiPareja(ana))!;
        expect(v.single.nombreDeLaPareja, 'Beto');
        expect(await compartir(laptop), DestinoDeMiSalida.equipoNoAdmite);
        expect(await laptop.pendientes(), isEmpty);
        expect(await laptop.servicio.candidatas(), isNull);
        await expectLater(
          laptop.servicio.conceder(cris),
          throwsA(isA<ErrorPareja>()),
        );
        // Pero cerrar el vínculo sí.
        expect(await laptop.servicio.revocar(), ResultadoRevocar.hecha);
        expect(servidor().pareja.parejaDe(beto), isNull);
      },
    );

    for (final tipo in [
      TipoEquipoAvisos.telefono,
      TipoEquipoAvisos.tabletPersonal,
    ]) {
      test('${tipo.name}: comparte y activa', () async {
        mundo.vincular(ana, beto);
        final e = await mundo.equipo(ana, tipo: tipo);
        expect(await compartir(e), DestinoDeMiSalida.compartida);
        expect(await e.servicio.candidatas(), isNotNull);
      });
    }

    test('la tablet personal la comparten dos personas: cada quien lo suyo', () async {
      mundo.vincular(ana, beto);
      final tablet = await mundo.equipo(
        ana,
        tipo: TipoEquipoAvisos.tabletPersonal,
      );
      await compartir(tablet);
      // Beto entra en la misma base local (misma tablet) con su propia sesión.
      final deBetoEnLaTablet = RepositorioSalidaCompartida(
        tablet.base,
        cliente: deBeto.clientePareja,
        lector: const LectorSalidaParejaNulo(),
        acceso: tablet.repo.acceso,
        cola: tablet.cola,
        reloj: () => mundo.reloj,
      );
      expect(await deBetoEnLaTablet.misSalidasCompartidas(beto), isEmpty);
      expect(
        await deBetoEnLaTablet.misSalidasCompartidas(ana),
        hasLength(1),
        reason: 'la tabla es por persona; quien pregunta elige la suya',
      );
      expect(await deBetoEnLaTablet.hayRevocacionPendiente(beto), isFalse);
    });
  });
}
