// Llaves primarias por persona (migraciones 20261154 y 20261155, hallazgo
// G6-M1): desde entonces `on_conflict=id` solo ya no tiene llave única que lo
// respalde (Postgres responde 42P10). Esta prueba corre la cola y los
// repositorios de Hábitos contra el servidor simulado de `hab_*` (con la llave
// nueva) y comprueba:
//
// - el `on_conflict` EXACTO por tabla (el mapa final);
// - el mismo id de OTRA persona ya no choca (dos filas, ni 23505 ni 42501);
// - la idempotencia propia (el mismo id de la misma persona no duplica);
// - que Finanzas NO cambió (`on_conflict=id` en `fin_*`).
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/pantallas_externas.dart' show tablasColaFinanzas;
import 'package:gravity/modulos/habitos/datos/modelos.dart';
import 'package:gravity/modulos/habitos/datos/modelos_agenda.dart';
import 'package:gravity/modulos/habitos/datos/repositorio.dart';
import 'package:gravity/modulos/habitos/datos/repositorio_agenda.dart';
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/bici/ids_bici.dart';
import 'package:gravity/nucleo/bici/repositorio_bici.dart';
import 'package:gravity/nucleo/cola/cola_sin_conexion.dart';
import 'package:gravity/nucleo/cola/contrato_bici.dart';
import 'package:gravity/nucleo/cola/contrato_gimnasio.dart';
import 'package:gravity/nucleo/cola/contrato_habitos.dart';
import 'package:gravity/nucleo/cola/enviador_supabase.dart';
import 'package:gravity/nucleo/gimnasio/repositorio_gimnasio.dart';
import 'package:habitos_dominio/habitos_dominio.dart'
    show EstadoRevision, PerfilBici, TipoObjetivo;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../bici/ayuda_bici.dart' as bici;
import '../bici/servidor_hab_simulado.dart';
import '../gimnasio/ayuda_gimnasio.dart' as gim;

const ana = 'uid-ana';
const beto = 'uid-beto';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late ServidorHabSimulado servidor;
  late SupabaseClient clienteAna;
  late SupabaseClient clienteBeto;
  late BaseLocal base;
  late DateTime ahora;
  late ColaSinConexion cola;

  EnviadorSupabase enviador(SupabaseClient c) => EnviadorSupabase(
    c,
    tablas: {...tablasInsertarHabitos},
    upserts: destinosUpsertDeLaApp,
    borrados: borradosDeLaApp,
  );

  setUp(() async {
    servidor = await ServidorHabSimulado.iniciar();
    clienteAna = await servidor.cliente(ana);
    clienteBeto = await servidor.cliente(beto);
    base = BaseLocal.enMemoria();
    ahora = DateTime(2026, 11, 28, 12, 30);
    cola = ColaSinConexion(
      base: base,
      enviador: enviador(clienteAna),
      reloj: () => ahora,
    );
  });

  tearDown(() async {
    await cola.cerrar();
    await clienteAna.dispose();
    await clienteBeto.dispose();
    await base.close();
    await servidor.cerrar();
  });

  /// Todo lo que la cola sabe subir con una fila de ejemplo de cada tabla.
  Future<void> sembrarTodo(
    ColaSinConexion c,
    String persona, {
    String ids = 'x',
  }) async {
    final repoGim = RepositorioGimnasio(base, cola: c, reloj: () => ahora);
    final repoBici = RepositorioBici(base, cola: c, reloj: () => ahora);
    final ses = (await repoGim.guardarSesion(
      persona,
      gim.sesion(p: persona),
    )).id;
    await repoGim.guardarSerie(persona, gim.serie(p: persona, sesionId: ses));
    await repoGim.guardarBanda(persona, nombre: 'Verde', orden: 1);
    await repoGim.guardarPerfil(persona, {});
    final b = bici.bicicleta();
    await repoBici.guardarBicicleta(persona, b);
    await repoBici.guardarSalida(
      persona,
      bici.salida(p: persona, bicicletaId: b.id),
    );
    await repoBici.guardarMantenimiento(
      persona,
      bici.mantenimiento(p: persona, bicicletaId: b.id),
    );
    await repoBici.guardarPerfil(persona, const PerfilBici());
    await repoBici.guardarListaMusica(persona, bici.lista());
    await c.encolar(
      tipo: TipoColaHabitos.objetivo,
      id: 'obj-$persona-$ids',
      personaId: persona,
      carga: {
        'titulo': 'Entrenamiento',
        'modificado_en': '2026-11-28T00:00:00Z',
      },
    );
    await c.encolar(
      tipo: TipoColaHabitos.registro,
      id: 'reg-$persona-$ids',
      personaId: persona,
      carga: {
        'id': 'reg-$persona-$ids',
        'fecha': '2026-11-28',
        'estado': 'hecho',
        'modificado_en': '2026-11-28T00:00:00Z',
      },
    );
  }

  group('on_conflict exacto por tabla (el mapa final)', () {
    // tabla → on_conflict que la app manda y que el servidor acepta.
    const esperado = {
      'hab_ent_perfil': 'persona_id',
      'hab_ent_plan_dias': 'persona_id,dia_semana',
      'hab_ent_inventario': 'persona_id,item_id',
      'hab_ent_bandas': 'persona_id,id',
      'hab_ent_sesiones': 'persona_id,id',
      'hab_ent_series': 'persona_id,id',
      'hab_bici_perfil': 'persona_id',
      'hab_bici_bicicletas': 'persona_id,id',
      'hab_bici_mantenimientos': 'persona_id,id',
      'hab_bici_salidas': 'persona_id,id',
      'hab_musica_listas': 'persona_id,id',
      'hab_registros': 'persona_id,id',
      'hab_objetivos': 'persona_id,id',
    };

    test(
      'la cola sube cada tabla con su llave, y el servidor la acepta',
      () async {
        await sembrarTodo(cola, ana);
        final r = await cola.procesar();
        expect(r.rechazados, 0, reason: '${await cola.requierenAtencion()}');
        expect(r.reintentos, 0);
        for (final e in esperado.entries) {
          if (e.key == 'hab_ent_plan_dias' || e.key == 'hab_ent_inventario') {
            continue; // llaves naturales: no cambiaron (las prueba el contrato)
          }
          final posts = servidor.posts(e.key);
          expect(posts, isNotEmpty, reason: e.key);
          for (final p in posts) {
            expect(p.onConflict, e.value, reason: e.key);
          }
        }
      },
    );

    test('el mapa del contrato coincide con el de arriba', () {
      final deLaApp = {
        for (final d in destinosUpsertDeLaApp.values) d.tabla: d.onConflict,
        for (final t in tablasInsertarHabitos.values)
          t: EnviadorSupabase.onConflictDeInsercion(t),
      };
      for (final e in esperado.entries) {
        if (e.key == 'hab_ent_plan_dias' || e.key == 'hab_ent_inventario') {
          expect(deLaApp[e.key], e.value);
          continue;
        }
        expect(deLaApp[e.key], e.value, reason: e.key);
      }
    });

    test('ninguna tabla por persona con id resuelve por `id` solo', () {
      for (final d in destinosUpsertDeLaApp.values) {
        if (d.llevaId) {
          expect(d.onConflict, isNot('id'), reason: d.tabla);
          expect(d.onConflict, 'persona_id,id', reason: d.tabla);
        }
      }
    });

    test('hab_objetivos, hab_bloques, hab_registros y hab_marcas_biblia: '
        'persona_id,id; hab_revisiones se queda en persona_id,semana', () {
      expect(onConflictDeHabitos, {
        'hab_objetivos': 'persona_id,id',
        'hab_bloques': 'persona_id,id',
        'hab_registros': 'persona_id,id',
        'hab_marcas_biblia': 'persona_id,id',
        'hab_revisiones': 'persona_id,semana',
      });
    });

    test('Finanzas NO cambia: sus tablas siguen resolviendo por id', () {
      for (final tabla in tablasColaFinanzas.values) {
        expect(
          EnviadorSupabase.onConflictDeInsercion(tabla),
          'id',
          reason: tabla,
        );
      }
      expect(EnviadorSupabase.onConflictDeInsercion('fin_movimientos'), 'id');
      expect(
        onConflictDeHabitos.keys.any((t) => t.startsWith('fin_')),
        isFalse,
      );
    });

    test('un on_conflict=id solo lo rechaza el servidor (42P10): la prueba '
        'caería si la app volviera a mandarlo', () async {
      for (final tabla in [
        'hab_ent_bandas',
        'hab_ent_sesiones',
        'hab_ent_series',
        'hab_bici_bicicletas',
        'hab_bici_mantenimientos',
        'hab_bici_salidas',
        'hab_musica_listas',
        'hab_objetivos',
        'hab_bloques',
        'hab_registros',
        'hab_marcas_biblia',
      ]) {
        await expectLater(
          clienteAna.from(tabla).upsert({
            'id': 'x',
            'modificado_en': '2026-11-28T00:00:00Z',
          }, onConflict: 'id'),
          throwsA(
            isA<PostgrestException>().having((e) => e.code, 'código', '42P10'),
          ),
          reason: tabla,
        );
      }
    });
  });

  group('el mismo id de otra persona ya no choca', () {
    test('dos personas suben el MISMO id de bicicleta, banda, objetivo y '
        'registro: dos filas, sin 23505 ni 42501', () async {
      final idBici = bici.bicicleta().id;
      final idBanda = bici.bicicleta().id;
      Future<void> subir(SupabaseClient c, String persona, int esfuerzo) async {
        final base2 = BaseLocal.enMemoria();
        addTearDown(base2.close);
        final cola2 = ColaSinConexion(
          base: base2,
          enviador: enviador(c),
          reloj: () => ahora,
        );
        addTearDown(cola2.cerrar);
        await cola2.encolar(
          tipo: TipoColaBici.bicicleta,
          personaId: persona,
          carga: {
            'id': idBici,
            'nombre': 'Bici de $persona',
            'odometro_inicial_m': 0,
            'activa': true,
            'modificado_en': '2026-11-28T10:00:00Z',
          },
        );
        await cola2.encolar(
          tipo: TipoColaGimnasio.banda,
          personaId: persona,
          carga: {
            'id': idBanda,
            'nombre': 'Verde $persona',
            'orden': 1,
            'cantidad': esfuerzo,
            'activa': true,
            'modificado_en': '2026-11-28T10:00:00Z',
          },
        );
        await cola2.encolar(
          tipo: TipoColaHabitos.registro,
          personaId: persona,
          carga: {
            'id': 'mismo-registro',
            'fecha': '2026-11-28',
            'estado': 'hecho',
            'modificado_en': '2026-11-28T10:00:00Z',
          },
        );
        final r = await cola2.procesar();
        expect(r.rechazados, 0, reason: '${await cola2.requierenAtencion()}');
        expect(r.restantes, 0);
      }

      await subir(clienteAna, ana, 2);
      await subir(clienteBeto, beto, 3);

      for (final tabla in [
        'hab_bici_bicicletas',
        'hab_ent_bandas',
        'hab_registros',
      ]) {
        expect(servidor.de(tabla, ana), hasLength(1), reason: tabla);
        expect(servidor.de(tabla, beto), hasLength(1), reason: tabla);
      }
      // Cada quien conserva LO SUYO: subir el id de la otra persona no pisó ni
      // reveló nada.
      expect(
        servidor.de('hab_bici_bicicletas', ana).single['nombre'],
        'Bici de $ana',
      );
      expect(
        servidor.de('hab_bici_bicicletas', beto).single['nombre'],
        'Bici de $beto',
      );
      expect(servidor.de('hab_ent_bandas', ana).single['cantidad'], 2);
      expect(servidor.de('hab_ent_bandas', beto).single['cantidad'], 3);
    });

    test(
      'lo que cambia una persona no toca la fila de la otra con el mismo id',
      () async {
        final id = bici.bicicleta().id;
        Map<String, Object?> carga(String nombre, String t) => {
          'id': id,
          'nombre': nombre,
          'odometro_inicial_m': 0,
          'activa': true,
          'modificado_en': t,
        };
        await cola.encolar(
          tipo: TipoColaBici.bicicleta,
          personaId: ana,
          carga: carga('De Ana', '2026-11-28T10:00:00Z'),
        );
        await cola.procesar();
        final baseBeto = BaseLocal.enMemoria();
        addTearDown(baseBeto.close);
        final colaBeto = ColaSinConexion(
          base: baseBeto,
          enviador: enviador(clienteBeto),
          reloj: () => ahora,
        );
        addTearDown(colaBeto.cerrar);
        await colaBeto.encolar(
          tipo: TipoColaBici.bicicleta,
          personaId: beto,
          carga: carga('De Beto', '2026-11-29T10:00:00Z'), // más nueva
        );
        await colaBeto.procesar();
        expect(
          servidor.de('hab_bici_bicicletas', ana).single['nombre'],
          'De Ana',
        );
        expect(
          servidor.de('hab_bici_bicicletas', beto).single['nombre'],
          'De Beto',
        );
      },
    );

    test(
      'los ids derivados incluyen a la persona, así que tampoco coinciden',
      () {
        expect(
          IdsBici.salida(ana, bici.sabado),
          isNot(IdsBici.salida(beto, bici.sabado)),
        );
      },
    );
  });

  group('idempotencia propia', () {
    test('la misma fila dos veces: una sola; una más vieja no pisa', () async {
      final id = bici.bicicleta().id;
      Future<void> subir(String nombre, String t) async {
        await cola.encolar(
          tipo: TipoColaBici.bicicleta,
          personaId: ana,
          carga: {
            'id': id,
            'nombre': nombre,
            'odometro_inicial_m': 0,
            'activa': true,
            'modificado_en': t,
          },
        );
        await cola.procesar();
      }

      await subir('Primera', '2026-11-28T10:00:00Z');
      await subir('Primera', '2026-11-28T10:00:00Z');
      expect(servidor.de('hab_bici_bicicletas', ana), hasLength(1));
      await subir('Más nueva', '2026-11-29T10:00:00Z');
      await subir('Vieja', '2026-11-20T10:00:00Z'); // último gana: no pisa
      final f = servidor.de('hab_bici_bicicletas', ana).single;
      expect(f['nombre'], 'Más nueva');
      expect(servidor.de('hab_bici_bicicletas', ana), hasLength(1));
    });

    test(
      'hab_objetivos «insertar y no pisar» tampoco duplica ni pisa',
      () async {
        for (final titulo in ['Entrenamiento', 'Otro título']) {
          await cola.encolar(
            tipo: TipoColaHabitos.objetivo,
            id: 'el-mismo-objetivo',
            personaId: ana,
            carga: {'titulo': titulo, 'modificado_en': '2026-11-28T10:00:00Z'},
          );
          await cola.procesar();
        }
        final f = servidor.de('hab_objetivos', ana);
        expect(f, hasLength(1));
        expect(f.single['titulo'], 'Entrenamiento');
        final p = servidor.posts('hab_objetivos').first;
        expect(p.onConflict, 'persona_id,id');
        expect(p.prefer, contains('resolution=ignore-duplicates'));
      },
    );
  });

  group('los repositorios de Hábitos con la llave nueva', () {
    // Hábitos escribe directo (sin cola): el on_conflict debe ser correcto.
    final lunes = DateTime(2026, 11, 23);

    BloqueHab bloque(String id) => BloqueHab(
      id: id,
      titulo: 'Bloque',
      area: 'salud',
      inicioMin: 480,
      duracionMin: 60,
      dias: 127,
      desde: lunes,
      modificadoEn: DateTime.utc(2026, 11, 28, 10),
    );

    test(
      'guardarBloque y guardarMarca: persona_id,id; dos personas, mismo id',
      () async {
        for (final (c, persona) in [(clienteAna, ana), (clienteBeto, beto)]) {
          final repo = RepositorioAgendaSupabase(() => c);
          await repo.guardarBloque(bloque('mismo-bloque'));
          await repo.guardarMarca(
            MarcaBiblia(
              id: 'misma-marca',
              tipo: 'subrayado',
              referencia: '43:3:16',
              color: 'amarillo',
              modificadoEn: DateTime.utc(2026, 11, 28, 10),
            ),
          );
          expect(servidor.de('hab_bloques', persona), hasLength(1));
          expect(servidor.de('hab_marcas_biblia', persona), hasLength(1));
        }
        for (final t in ['hab_bloques', 'hab_marcas_biblia']) {
          for (final p in servidor.posts(t)) {
            expect(p.onConflict, 'persona_id,id', reason: t);
          }
        }
      },
    );

    test('guardarObjetivo y guardarRegistro: persona_id,id', () async {
      final repo = RepositorioHabitosSupabase(() => clienteAna);
      await repo.guardarObjetivo(
        ObjetivoHab(
          id: 'obj-1',
          titulo: 'Leer',
          area: 'espiritual',
          tipo: TipoObjetivo.construir,
          fechaInicio: lunes,
          modificadoEn: DateTime.utc(2026, 11, 28, 10),
        ),
      );
      await repo.guardarRegistro(
        RegistroHab(
          id: 'reg-1',
          objetivoId: 'obj-1',
          fecha: lunes,
          estado: EstadoRegistro.hecho,
          modificadoEn: DateTime.utc(2026, 11, 28, 10),
        ),
      );
      expect(
        servidor.posts('hab_objetivos').single.onConflict,
        'persona_id,id',
      );
      expect(
        servidor.posts('hab_registros').single.onConflict,
        'persona_id,id',
      );
      expect(servidor.de('hab_objetivos', ana), hasLength(1));
    });

    test('guardarRevision sigue en persona_id,semana y converge aunque el id '
        'cambie (el de antes no llevaba a la persona)', () async {
      final repo = RepositorioAgendaSupabase(() => clienteAna);
      RevisionHab rev(String id, DateTime t) => RevisionHab(
        id: id,
        semana: lunes,
        estado: EstadoRevision.pendiente,
        modificadoEn: t,
      );
      await repo.guardarRevision(
        rev('id-viejo', DateTime.utc(2026, 11, 28, 9)),
      );
      await repo.guardarRevision(
        rev('id-nuevo', DateTime.utc(2026, 11, 28, 10)),
      );
      final f = servidor.de('hab_revisiones', ana);
      expect(f, hasLength(1), reason: 'una revisión por semana y persona');
      expect(f.single['id'], 'id-nuevo');
      for (final p in servidor.posts('hab_revisiones')) {
        expect(p.onConflict, 'persona_id,semana');
      }
    });
  });
}
