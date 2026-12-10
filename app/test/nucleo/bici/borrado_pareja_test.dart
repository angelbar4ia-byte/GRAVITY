// «Borrar mis datos» y el modo pareja (decisión D31):
//
// - «Borrar bicicleta» borra lo que la persona compartió con su pareja (local,
//   cola y servidor) y NO su consentimiento;
// - «Borrar todo» además revoca (el vínculo se cierra para las dos);
// - sensibles, diario y entrenamiento no tocan lo compartido;
// - el barrido de la cola de la bicicleta no se lleva el borrado de lo compartido.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/nucleo/bici/repositorio_bici.dart';
import 'package:gravity/nucleo/cola/contrato_pareja_bici.dart';
import 'package:gravity/nucleo/seguridad/almacen_seguro.dart';
import 'package:gravity/nucleo/sensibles/llaves_habitos.dart';
import 'package:gravity/nucleo/sensibles/mis_datos.dart';
import 'package:gravity/nucleo/sensibles/sobres.dart';
import 'package:gravity/nucleo/sensibles/subida_diferida.dart'
    show ModosLocales;

import 'ayuda_bici.dart' as ej;
import 'ayuda_pareja.dart';

void main() {
  late MundoPareja mundo;
  late EquipoPareja deAna;
  late EquipoPareja deBeto;
  late AlmacenSeguroEnMemoria almacen;

  setUp(() async {
    mundo = await MundoPareja.crear();
    deAna = await mundo.equipo(ana);
    deBeto = await mundo.equipo(beto);
    almacen = AlmacenSeguroEnMemoria();
    await deAna.clientePareja.conceder(beto);
    await deBeto.clientePareja.conceder(ana);
  });

  tearDown(() => mundo.cerrar());

  BorradoDeMisDatos borrado({List<(String, bool)>? llamadas}) =>
      BorradoDeMisDatos(
        sobres: AlmacenDeSobres(almacen),
        llaves: LlavesHabitos(almacen),
        modos: ModosLocales(almacen),
        almacen: almacen,
        cola: deAna.cola,
        alBorrarBicicleta: (p, {required incluirMusica}) => RepositorioBici(
          deAna.base,
          cola: deAna.cola,
        ).borrarSegunAlcance(p, incluirMusica: incluirMusica),
        alBorrarSalidaCompartida: (p, {required revocar}) async {
          llamadas?.add((p, revocar));
          await deAna.repo.alBorrarMisDatos(p, revocar: revocar);
        },
      );

  Future<void> compartirYSubir() async {
    await deAna.repo.compartirMiSalida(
      ana,
      fecha: sabado12,
      inicioMin: 480,
      duracionMin: 240,
    );
    await deBeto.repo.compartirMiSalida(
      beto,
      fecha: sabado12,
      inicioMin: 540,
      duracionMin: 120,
    );
    await deAna.cola.procesar();
    await deBeto.cola.procesar();
  }

  group('los alcances', () {
    test('solo bicicleta y todo borran lo compartido; solo todo revoca', () {
      for (final a in AlcanceDeBorrado.values) {
        expect(
          a.borraLoCompartidoConLaPareja,
          a == AlcanceDeBorrado.bicicleta || a == AlcanceDeBorrado.todo,
          reason: a.valor,
        );
        expect(
          a.retiraElModoPareja,
          a == AlcanceDeBorrado.todo,
          reason: a.valor,
        );
      }
    });

    test('sensibles, diario y entrenamiento no tocan lo compartido', () async {
      await compartirYSubir();
      final llamadas = <(String, bool)>[];
      for (final a in [
        AlcanceDeBorrado.sensibles,
        AlcanceDeBorrado.diario,
        AlcanceDeBorrado.entrenamiento,
      ]) {
        await borrado(llamadas: llamadas).borrar(ana, a);
      }
      expect(llamadas, isEmpty);
      expect(await deAna.repo.misSalidasCompartidas(ana), hasLength(1));
      expect(mundo.servidor.de(tablaSalidaCompartida, ana), hasLength(1));
      expect(
        await deAna.pendientes(TipoColaPareja.salidaCompartidaBorrar),
        isEmpty,
      );
    });
  });

  group('con BorradoDeMisDatos', () {
    test('bicicleta: borra lo compartido y deja el consentimiento y la pareja', () async {
      await compartirYSubir();
      final llamadas = <(String, bool)>[];
      await borrado(llamadas: llamadas).borrar(ana, AlcanceDeBorrado.bicicleta);
      expect(llamadas, [(ana, false)]);
      expect(await deAna.repo.misSalidasCompartidas(ana), isEmpty);
      // La orden de borrar en la nube y el DELETE de lo compartido esperan.
      expect([
        for (final r in await deAna.cola.registros()) r.tipo,
      ], containsAll([tipoColaBorrado, TipoColaPareja.salidaCompartidaBorrar]));
      expect(await deAna.pendientes(TipoColaPareja.revocar), isEmpty);
      // Con señal: se borra lo de Ana, se queda lo de Beto y el vínculo sigue.
      final r = await deAna.cola.procesar();
      expect(
        r.rechazados,
        0,
        reason: '${await deAna.cola.requierenAtencion()}',
      );
      expect(mundo.servidor.de(tablaSalidaCompartida, ana), isEmpty);
      expect(mundo.servidor.de(tablaSalidaCompartida, beto), hasLength(1));
      expect(mundo.servidor.pareja.parejaDe(ana), beto);
    });

    test('todo: borra lo compartido y revoca', () async {
      await compartirYSubir();
      final llamadas = <(String, bool)>[];
      await borrado(llamadas: llamadas).borrar(ana, AlcanceDeBorrado.todo);
      expect(llamadas, [(ana, true)]);
      expect(await deAna.pendientes(TipoColaPareja.revocar), hasLength(1));
      await deAna.cola.procesar();
      expect(mundo.servidor.pareja.tieneConsentimiento(ana), isFalse);
      expect(mundo.servidor.pareja.parejaDe(beto), isNull);
      expect(mundo.servidor.de(tablaSalidaCompartida, beto), isEmpty);
    });

    test('el barrido de la bicicleta no se lleva el DELETE de lo compartido (ni al revés)', () async {
      await compartirYSubir();
      final bici = RepositorioBici(deAna.base, cola: deAna.cola);
      await bici.guardarBicicleta(ana, ej.bicicleta());
      await deAna.repo.compartirMiSalida(
        ana,
        fecha: sabado19,
        inicioMin: 480,
        duracionMin: 240,
      );
      // Primero el borrado de lo compartido; luego el barrido de la bici.
      await deAna.repo.alBorrarMisDatos(ana, revocar: false);
      await bici.borrarSegunAlcance(ana, incluirMusica: false);
      final tipos = [for (final r in await deAna.cola.registros()) r.tipo];
      expect(
        tipos.where((t) => t.startsWith('habitos.bici_bicicleta')),
        isEmpty,
      );
      expect(tipos, contains(TipoColaPareja.salidaCompartidaBorrar));
      expect(
        tipos.where((t) => t == TipoColaPareja.salidaCompartida),
        isEmpty,
        reason: 'lo que esperaba subir ya se borró',
      );
      final r = await deAna.cola.procesar();
      expect(r.rechazados, 0);
      expect(mundo.servidor.de(tablaSalidaCompartida, ana), isEmpty);
    });

    test('sin cola (pruebas de lo local) solo borra lo del equipo', () async {
      final sinCola = await mundo.equipo(ana, conCola: false);
      await sinCola.repo.compartirMiSalida(
        ana,
        fecha: sabado12,
        inicioMin: 480,
        duracionMin: 240,
      );
      expect(await sinCola.repo.misSalidasCompartidas(ana), hasLength(1));
      await sinCola.repo.alBorrarMisDatos(ana, revocar: true);
      expect(await sinCola.repo.misSalidasCompartidas(ana), isEmpty);
      expect(await sinCola.pendientes(), isEmpty);
    });

    test('lo de otra persona en la misma cola no se toca', () async {
      await deAna.cola.encolar(
        tipo: TipoColaPareja.salidaCompartida,
        personaId: beto,
        carga: {
          'fecha': '2026-12-12',
          'inicio': '09:00',
          'duracion_prevista_min': 120,
          'modificado_en': '2026-12-08T10:00:00Z',
        },
      );
      await deAna.repo.alBorrarMisDatos(ana, revocar: true);
      final de = await deAna.pendientes(TipoColaPareja.salidaCompartida);
      expect(de, hasLength(1));
      expect(de.single.personaId, beto);
      final borrados = await deAna.pendientes(
        TipoColaPareja.salidaCompartidaBorrar,
      );
      expect(borrados.map((b) => (jsonDecode(b.carga) as Map)['todas']), [
        true,
      ]);
      expect(borrados.single.personaId, ana);
    });
  });
}
