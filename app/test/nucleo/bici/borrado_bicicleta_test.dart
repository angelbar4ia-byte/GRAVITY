// «Borrar mis datos › bicicleta» (7/dic/2026, B7-B1, B7-B6, B7-M6): además de las
// tablas y la cola de la bicicleta, se van las claves `bici_*` de la copia
// local (también la revisión pasada a más tarde) y el rastro de la bicicleta en
// la agenda de Hábitos (objetivo «Bicicleta», registros por fecha y bloques),
// en el servidor (por RLS) y en el equipo; la música, el gimnasio y `todo` no
// pasan por ese camino.
import 'dart:convert';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/bici/rastro_en_agenda.dart';
import 'package:gravity/nucleo/cola/cola_sin_conexion.dart';
import 'package:gravity/nucleo/cola/contrato_bici.dart';
import 'package:gravity/nucleo/cola/contrato_gimnasio.dart';
import 'package:gravity/nucleo/cola/contrato_habitos.dart';
import 'package:gravity/nucleo/cola/contrato_rastro_bici.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/seguridad/almacen_seguro.dart';
import 'package:gravity/nucleo/seguridad/limpieza_local.dart';
import 'package:gravity/nucleo/sensibles/llaves_habitos.dart';
import 'package:gravity/nucleo/sensibles/mis_datos.dart';
import 'package:gravity/nucleo/sensibles/sobres.dart';
import 'package:gravity/nucleo/sensibles/subida_diferida.dart' show ModosLocales;

import '../../modulos/habitos/bicicleta/ayuda_bici_app.dart' show MundoBici, sabado28;
import 'ayuda_bici.dart' as ej;

class _Mudo implements Enviador {
  @override
  Future<ResultadoEnvio> enviar(PeticionEnvio peticion) async =>
      ResultadoEnvio.sinSesion;
}

const _objetivo = 'obj-bici';
const _bloqueSalida = 'blq-salida';
const _bloquePrepara = 'blq-prepara';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AlmacenSeguroEnMemoria almacen;
  late BaseLocal base;
  late ColaSinConexion cola;
  late String clave;

  setUp(() {
    almacen = AlmacenSeguroEnMemoria();
    base = BaseLocal.enMemoria();
    cola = ColaSinConexion(base: base, enviador: _Mudo());
    clave = claveCopiaLocal(Modulo.habitos, ej.persona);
  });

  tearDown(() async {
    await cola.cerrar();
    await base.close();
  });

  BorradoDeMisDatos borrado({
    Future<void> Function(String)? rastro,
    List<(String, bool)>? bici,
  }) => BorradoDeMisDatos(
    sobres: AlmacenDeSobres(almacen),
    llaves: LlavesHabitos(almacen),
    modos: ModosLocales(almacen),
    almacen: almacen,
    cola: cola,
    alBorrarBicicleta: bici == null
        ? null
        : (p, {required incluirMusica}) async => bici.add((p, incluirMusica)),
    alBorrarRastroBicicletaEnAgenda: rastro,
  );

  Future<Map<String, Object?>> copia([String? c]) async {
    final t = await almacen.leer(c ?? clave);
    return t == null ? {} : (jsonDecode(t) as Map).cast<String, Object?>();
  }

  group('la copia local de Hábitos (B7-B1, B7-B6)', () {
    Future<void> sembrar() => almacen.escribir(
      clave,
      jsonEncode({
        'bici_crono': {'inicio': '2026-11-28T14:00:00Z'},
        'bici_marcas': {'sabado': '2026-11-28', 'viernes': ['casco']},
        'bici_clima': {'sabado': '2026-11-28', 'clima': 'calor'},
        // La revisión pasada a más tarde vive solo aquí: se va con la bici.
        'bici_revision': {'dia': '2026-11-28', 'hasta_min': 930},
        'bici_hora_min': 360,
        'bici_duracion': {'sabado': '2026-11-28', 'min': 180},
        'bici_emergencias': '112',
        'bici_piernas_ok': '2026-11-23',
        // Lo de otros módulos de la misma copia no se toca.
        'foco_activo': true,
        'aviso_banco': '2026-11-20',
      }),
    );

    for (final alcance in [AlcanceDeBorrado.bicicleta, AlcanceDeBorrado.todo]) {
      test('«${alcance.valor}» quita todas las claves bici_* y deja las demás',
          () async {
        await sembrar();
        await borrado().borrar(ej.persona, alcance);
        final resto = await copia();
        expect(resto.keys.where((k) => k.startsWith('bici_')), isEmpty);
        expect(resto, {'foco_activo': true, 'aviso_banco': '2026-11-20'});
      });
    }

    test('si solo había claves de la bici, la copia entera se borra', () async {
      await almacen.escribir(clave, jsonEncode({'bici_crono': {'inicio': 'x'}}));
      await borrado().borrar(ej.persona, AlcanceDeBorrado.bicicleta);
      expect(await almacen.leer(clave), isNull);
    });

    test('una copia ilegible se borra (mejor perderla que dejar lo de la bici)',
        () async {
      await almacen.escribir(clave, '{no es json');
      await borrado().borrar(ej.persona, AlcanceDeBorrado.bicicleta);
      expect(await almacen.leer(clave), isNull);
    });

    test('sin copia no pasa nada, y la de otra persona no se toca', () async {
      final otra = claveCopiaLocal(Modulo.habitos, ej.otraPersona);
      await almacen.escribir(otra, jsonEncode({'bici_crono': 1}));
      await borrado().borrar(ej.persona, AlcanceDeBorrado.bicicleta);
      expect(await almacen.leer(clave), isNull);
      expect(await copia(otra), {'bici_crono': 1});
    });

    test('los otros alcances no tocan lo de la bici de la copia local', () async {
      await sembrar();
      final b = borrado();
      await b.borrar(ej.persona, AlcanceDeBorrado.sensibles);
      await b.borrar(ej.persona, AlcanceDeBorrado.diario);
      await b.borrar(ej.persona, AlcanceDeBorrado.entrenamiento);
      expect((await copia()).keys, contains('bici_revision'));
      expect((await copia()).length, 10);
    });
  });

  group('el rastro en la agenda: solo con el alcance bicicleta', () {
    test('el alcance lo dice', () {
      for (final a in AlcanceDeBorrado.values) {
        expect(
          a.borraRastroEnAgenda,
          a == AlcanceDeBorrado.bicicleta,
          reason: a.valor,
        );
      }
    });

    test('«bicicleta» lo llama una vez; los demás alcances, nunca', () async {
      final llamadas = <String>[];
      final b = borrado(rastro: (p) async => llamadas.add(p));
      for (final a in AlcanceDeBorrado.values) {
        await b.borrar(ej.persona, a);
      }
      expect(llamadas, [ej.persona]);
    });

    test('se llama después de borrar la bici y sin tocar la música', () async {
      final orden = <String>[];
      final bici = <(String, bool)>[];
      await BorradoDeMisDatos(
        sobres: AlmacenDeSobres(almacen),
        llaves: LlavesHabitos(almacen),
        modos: ModosLocales(almacen),
        almacen: almacen,
        cola: cola,
        alBorrarBicicleta: (p, {required incluirMusica}) async {
          orden.add('bici');
          bici.add((p, incluirMusica));
        },
        alBorrarRastroBicicletaEnAgenda: (p) async => orden.add('rastro'),
      ).borrar(ej.persona, AlcanceDeBorrado.bicicleta);
      expect(orden, ['bici', 'rastro']);
      expect(bici, [(ej.persona, false)]);
    });

    test(
      'si el rastro falla, lo demás sigue (se encola el borrado de la nube) y '
      'el error se avisa al final',
      () async {
        await almacen.escribir(clave, jsonEncode({'bici_crono': 1}));
        await expectLater(
          borrado(rastro: (_) async => throw Exception('sin red'))
              .borrar(ej.persona, AlcanceDeBorrado.bicicleta),
          throwsException,
        );
        expect(await almacen.leer(clave), isNull);
        final r = (await cola.registros()).single;
        expect(r.tipo, tipoColaBorrado);
        expect(jsonDecode(r.carga), {'p_alcance': 'bicicleta'});
      },
    );

    test('sin la conexión (null) no hace nada y no falla', () async {
      await borrado().borrar(ej.persona, AlcanceDeBorrado.bicicleta);
      expect((await cola.registros()).single.tipo, tipoColaBorrado);
    });
  });

  group('encolarBorradoDelRastroBici (sin señal)', () {
    Future<void> encolarPendientes() async {
      Future<void> poner(String tipo, Map<String, Object?> carga, String p) =>
          cola.encolar(tipo: tipo, carga: carga, personaId: p);
      // Lo que la bici dejó esperando subir (M3): objetivo y registros.
      await poner(TipoColaHabitos.objetivo, {'id': _objetivo}, ej.persona);
      await poner(TipoColaHabitos.registro, {
        'id': 'r1',
        'objetivo_id': _objetivo,
      }, ej.persona);
      await poner(TipoColaHabitos.registro, {
        'id': 'r2',
        'bloque_id': _bloqueSalida,
      }, ej.persona);
      // Lo que NO es de la bici: otro objetivo (p. ej. el gimnasio), su registro
      // y lo de otra persona con los mismos ids.
      await poner(TipoColaHabitos.objetivo, {'id': 'obj-gimnasio'}, ej.persona);
      await poner(TipoColaHabitos.registro, {
        'id': 'r3',
        'objetivo_id': 'obj-gimnasio',
      }, ej.persona);
      await poner(TipoColaHabitos.objetivo, {'id': _objetivo}, ej.otraPersona);
      // Lo de la música y la bici de verdad no se toca aquí.
      await poner(TipoColaBici.musica, {'id': 'm1'}, ej.persona);
    }

    Future<void> encolar({DateTime? ahora}) => encolarBorradoDelRastroBici(
      base: base,
      cola: cola,
      persona: ej.persona,
      objetivoId: _objetivo,
      bloqueIds: [_bloqueSalida, _bloquePrepara],
      ahora: ahora,
    );

    test('deja un borrado del objetivo y uno por bloque', () async {
      await encolar();
      final borrados = [
        for (final r in await cola.registros())
          if (TipoColaRastroBici.todos.contains(r.tipo))
            (r.tipo, (jsonDecode(r.carga) as Map)['id'], r.personaId),
      ];
      expect(borrados, [
        (TipoColaRastroBici.objetivoBorrar, _objetivo, ej.persona),
        (TipoColaRastroBici.bloqueBorrar, _bloqueSalida, ej.persona),
        (TipoColaRastroBici.bloqueBorrar, _bloquePrepara, ej.persona),
      ]);
    });

    test('quita lo que esperaba subir de la bici y deja lo demás', () async {
      await encolarPendientes();
      await encolar();
      final quedan = {
        for (final r in await cola.registros())
          if (!TipoColaRastroBici.todos.contains(r.tipo))
            '${r.tipo}|${r.personaId}|${(jsonDecode(r.carga) as Map)['id']}',
      };
      expect(quedan, {
        'habitos.objetivo|${ej.persona}|obj-gimnasio',
        'habitos.registro|${ej.persona}|r3',
        'habitos.objetivo|${ej.otraPersona}|$_objetivo',
        'habitos.musica_lista|${ej.persona}|m1',
      });
    });

    test('un segundo borrado (otra vez con bici) se vuelve a encolar', () async {
      await encolar(ahora: DateTime(2026, 12, 7, 10));
      await encolar(ahora: DateTime(2026, 12, 14, 10));
      final n = (await cola.registros())
          .where((r) => r.tipo == TipoColaRastroBici.objetivoBorrar)
          .length;
      expect(n, 2);
    });

    test('son personales, los sube el enviador y van al final', () {
      for (final t in TipoColaRastroBici.todos) {
        expect(esTipoPersonal(t), isTrue);
        expect(t.startsWith(TipoColaBici.prefijoBici), isFalse,
            reason: 'el barrido del borrado de la bici no se los lleva');
        expect(borradosDeLaApp[t], isNotNull);
      }
      expect(borradosDeLaApp[TipoColaRastroBici.objetivoBorrar], 'hab_objetivos');
      expect(borradosDeLaApp[TipoColaRastroBici.bloqueBorrar], 'hab_bloques');
      final maximoBici = nivelesDeSubidaBici.values.reduce((a, b) => a > b ? a : b);
      for (final tabla in borradosRastroBici.values) {
        final nivel = nivelesDeSubidaDeLaApp[claveDeBorrado(tabla)]!;
        expect(nivel, greaterThan(maximoBici));
        expect(nivel, greaterThan(nivelesDeSubidaDeLaApp[tabla] ?? 0));
      }
    });
  });

  group('con el servicio real de la bicicleta de Hábitos', () {
    test('implementa el puerto y deja en la cola el borrado del rastro', () async {
      final m = MundoBici(ahora: sabado28);
      addTearDown(m.cerrar);
      await m.listaParaSalir();
      await m.servicio.marcarSali();
      expect(m.servicio, isA<BorradorDeRastroBiciEnAgenda>());
      await BorradoDeMisDatos(
        sobres: m.ubicacion.sobres,
        llaves: m.ubicacion.llaves,
        modos: m.ubicacion.modos,
        almacen: m.almacen,
        cola: m.cola,
        alBorrarBicicleta: (p, {required incluirMusica}) =>
            m.repo.borrarSegunAlcance(p, incluirMusica: incluirMusica),
        alBorrarRastroBicicletaEnAgenda: (_) =>
            m.servicio.borrarRastroEnAgenda(),
      ).borrar(ej.persona, AlcanceDeBorrado.bicicleta);
      final tipos = [for (final r in await m.cola.registros()) r.tipo];
      expect(tipos, contains(TipoColaRastroBici.objetivoBorrar));
      expect(
        tipos.where((t) => t == TipoColaRastroBici.bloqueBorrar),
        hasLength(2),
      );
      expect(tipos, contains(tipoColaBorrado));
      // Nada de la bicicleta queda esperando subir.
      expect(tipos.where((t) => t.startsWith('habitos.bici_')), isEmpty);
      expect(tipos, isNot(contains(TipoColaHabitos.objetivo)));
      expect(tipos, isNot(contains(TipoColaHabitos.registro)));
    });
  });
}
