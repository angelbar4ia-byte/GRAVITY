// «Borrar mis datos › música» (PM-08, decisión del dueño del 8/dic/2026):
//
// - el alcance `musica` borra SOLO las listas: en el equipo (tabla y cola) y en
//   el servidor (`hab_borrar_mis_datos('musica')`, encolado como los demás);
// - `bicicleta` y `entrenamiento` NO las tocan; `todo` sí;
// - `musica` no toca sobres, modos, la bicicleta ni el gimnasio.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/nucleo/bici/repositorio_bici.dart';
import 'package:gravity/nucleo/cola/contrato_musica.dart';
import 'package:gravity/nucleo/musica/actividades_musica.dart';
import 'package:gravity/nucleo/musica/repositorio_musica.dart';
import 'package:gravity/nucleo/seguridad/almacen_seguro.dart';
import 'package:gravity/nucleo/sensibles/llaves_habitos.dart';
import 'package:gravity/nucleo/sensibles/mis_datos.dart';
import 'package:gravity/nucleo/sensibles/sobres.dart';
import 'package:gravity/nucleo/sensibles/subida_diferida.dart' show ModosLocales;

import '../bici/ayuda_bici.dart' as bici;
import 'ayuda_musica.dart';

const cocinar = ActividadDeMusica.cocinar;

void main() {
  group('el alcance', () {
    test('`musica` solo incluye la música', () {
      const m = AlcanceDeBorrado.musica;
      expect(m.valor, 'musica');
      expect(m.incluyeMusica, isTrue);
      expect(m.esSoloMusica, isTrue);
      expect(m.tipos, isEmpty); // no hay sobres que borrar
      expect(m.incluyeBicicleta, isFalse);
      expect(m.incluyeEntrenamiento, isFalse);
      expect(m.borraLoCompartidoConLaPareja, isFalse);
      expect(m.retiraElModoPareja, isFalse);
      expect(m.borraRastroEnAgenda, isFalse);
    });

    test('solo `musica` y `todo` incluyen la música; bicicleta y entrenamiento NO', () {
      for (final a in AlcanceDeBorrado.values) {
        expect(
          a.incluyeMusica,
          a == AlcanceDeBorrado.musica || a == AlcanceDeBorrado.todo,
          reason: a.valor,
        );
      }
      expect(AlcanceDeBorrado.bicicleta.incluyeMusica, isFalse);
      expect(AlcanceDeBorrado.entrenamiento.incluyeMusica, isFalse);
    });

    test('el valor es el que entiende hab_borrar_mis_datos (22023 con otro)', () {
      expect(AlcanceDeBorrado.values.map((a) => a.valor).toSet(), {
        'sensibles',
        'diario',
        'entrenamiento',
        'bicicleta',
        'musica',
        'todo',
      });
    });
  });

  group('BorradoDeMisDatos', () {
    late EquipoMusica e;
    late AlmacenSeguroEnMemoria almacen;
    late List<String> llamadas;

    setUp(() async {
      e = await EquipoMusica.abrir();
      almacen = AlmacenSeguroEnMemoria();
      llamadas = [];
    });
    tearDown(() => e.cerrar());

    BorradoDeMisDatos borrado({bool conMusica = true}) => BorradoDeMisDatos(
      sobres: AlmacenDeSobres(almacen),
      llaves: LlavesHabitos(almacen),
      modos: ModosLocales(almacen),
      almacen: almacen,
      cola: e.cola,
      alBorrarMusica: conMusica
          ? (p) async {
              llamadas.add('musica:$p');
              await borrarMusicaLocalDe(e.base, p);
            }
          : null,
      alBorrarEntrenamiento: (p) async => llamadas.add('entrenamiento:$p'),
      alBorrarBicicleta: (p, {required incluirMusica}) async {
        llamadas.add('bicicleta:$p:$incluirMusica');
        await RepositorioBici(e.base).borrarSegunAlcance(p, incluirMusica: incluirMusica);
      },
      alBorrarRastroBicicletaEnAgenda: (p) async => llamadas.add('rastro:$p'),
      alBorrarSalidaCompartida: (p, {required revocar}) async =>
          llamadas.add('compartida:$p:$revocar'),
    );

    test('`musica` llama solo a lo de la música y encola el borrado de la nube', () async {
      await borrado().borrar(persona, AlcanceDeBorrado.musica);
      expect(llamadas, ['musica:$persona']);
      final nube = await e.pendientes(tipoColaBorrado);
      expect(nube, hasLength(1));
      expect(jsonDecode(nube.single.carga), {'p_alcance': 'musica'});
    });

    test('caso malo: bicicleta, entrenamiento, sensibles y diario NO llaman a la música', () async {
      for (final a in [
        AlcanceDeBorrado.bicicleta,
        AlcanceDeBorrado.entrenamiento,
        AlcanceDeBorrado.sensibles,
        AlcanceDeBorrado.diario,
      ]) {
        llamadas.clear();
        await borrado().borrar(persona, a);
        expect(llamadas.where((l) => l.startsWith('musica:')), isEmpty, reason: a.valor);
      }
      // Y la bicicleta se lo dice a su repositorio con incluirMusica: false.
      llamadas.clear();
      await borrado().borrar(persona, AlcanceDeBorrado.bicicleta);
      expect(llamadas, contains('bicicleta:$persona:false'));
    });

    test('`todo` sí: la música y, por la bici, incluirMusica: true', () async {
      await borrado().borrar(persona, AlcanceDeBorrado.todo);
      expect(llamadas, contains('musica:$persona'));
      expect(llamadas, contains('bicicleta:$persona:true'));
    });

    test('`musica` no toca la bici ni el gimnasio ni lo compartido', () async {
      await borrado().borrar(persona, AlcanceDeBorrado.musica);
      expect(llamadas.any((l) => l.startsWith('bicicleta')), isFalse);
      expect(llamadas.any((l) => l.startsWith('entrenamiento')), isFalse);
      expect(llamadas.any((l) => l.startsWith('rastro')), isFalse);
      expect(llamadas.any((l) => l.startsWith('compartida')), isFalse);
    });

    test('sin conectar (alBorrarMusica nulo) no falla y la nube igual se encola', () async {
      await borrado(conMusica: false).borrar(persona, AlcanceDeBorrado.musica);
      expect(await e.pendientes(tipoColaBorrado), hasLength(1));
    });

    test('lo local: se van las listas y lo pendiente de música; la bici y otra persona se quedan', () async {
      final repoBici = RepositorioBici(e.base, cola: e.cola, reloj: () => e.ahora);
      await repoBici.guardarBicicleta(persona, bici.bicicleta());
      await e.repo.guardar(nombre: 'A', enlace: spotify, actividades: [cocinar]);
      final deBeto = RepositorioMusicaLocal(e.base, persona: otraPersona, cola: e.cola);
      addTearDown(deBeto.cerrar);
      await deBeto.guardar(nombre: 'De Beto', enlace: amazon, actividades: [cocinar]);

      await borrado().borrar(persona, AlcanceDeBorrado.musica);

      expect(await e.repo.listas(), isEmpty);
      expect(await e.pendientes(TipoColaMusica.lista), hasLength(1)); // la de Beto
      expect((await e.pendientes(TipoColaMusica.lista)).single.personaId, otraPersona);
      expect(await repoBici.bicicletas(persona), hasLength(1));
      expect(
        (await e.pendientes()).where((r) => r.tipo.startsWith('habitos.bici_') && r.personaId == persona),
        hasLength(1),
      );
      expect(await deBeto.listas(), hasLength(1));
    });

    test('en el servidor: `musica` borra las listas y no la bici; `bicicleta` no borra las listas', () async {
      final repoBici = RepositorioBici(e.base, cola: e.cola, reloj: () => e.ahora);
      await repoBici.guardarBicicleta(persona, bici.bicicleta());
      await e.repo.guardar(nombre: 'A', enlace: spotify, actividades: [cocinar]);
      await e.cola.procesar();
      expect(e.servidor.de('hab_musica_listas', persona), hasLength(1));
      expect(e.servidor.de('hab_bici_bicicletas', persona), hasLength(1));

      // `bicicleta` no toca las listas.
      await borrado().borrar(persona, AlcanceDeBorrado.bicicleta);
      e.adelantar(const Duration(hours: 1));
      final r1 = await e.cola.procesar();
      expect(r1.rechazados, 0, reason: '${await e.cola.requierenAtencion()}');
      expect(e.servidor.de('hab_musica_listas', persona), hasLength(1));

      // `musica` borra las listas y deja la bicicleta.
      await borrado().borrar(persona, AlcanceDeBorrado.musica);
      e.adelantar(const Duration(hours: 1));
      final r2 = await e.cola.procesar();
      expect(r2.rechazados, 0, reason: '${await e.cola.requierenAtencion()}');
      expect(e.servidor.de('hab_musica_listas', persona), isEmpty);
      expect(e.servidor.de('hab_bici_bicicletas', persona), hasLength(1));
    });

    test('sin señal: queda en la cola y se borra al volver', () async {
      await e.repo.guardar(nombre: 'A', enlace: spotify, actividades: [cocinar]);
      await e.cola.procesar();
      e.servidor.caido = true;
      await borrado().borrar(persona, AlcanceDeBorrado.musica);
      expect(await e.repo.listas(), isEmpty); // lo local, al instante
      await e.cola.procesar();
      expect(e.servidor.de('hab_musica_listas', persona), hasLength(1));
      e.servidor.caido = false;
      e.adelantar(const Duration(hours: 1));
      await e.cola.procesar();
      expect(e.servidor.de('hab_musica_listas', persona), isEmpty);
    });

    test('el servidor responde 22023 a un alcance desconocido (lo que la app nunca manda)', () async {
      await expectLater(
        e.cliente.rpc('hab_borrar_mis_datos', params: {'p_alcance': 'canciones'}),
        throwsA(
          isA<Object>().having((x) => '$x', 'texto', contains('22023')),
        ),
      );
    });
  });
}
