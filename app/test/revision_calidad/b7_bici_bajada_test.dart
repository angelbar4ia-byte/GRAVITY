// B7 · Revisión de cierre de la bicicleta V1: la BAJADA del servidor
// (`bajarDelServidor` → `fusionarDelServidor`) contra lo que la persona borró o
// cambió sin señal y aún espera en la cola (CA-B-24: «lo hecho no se pierde»).
//
// El servidor (lo que ya subió) puede ir un paso atrás de lo local mientras la
// cola no procesa: lo que la persona acaba de borrar sigue existiendo allá. Al
// abrir Bicicleta se baja el servidor y se fusiona con lo local; un borrado
// pendiente no debe deshacerse.
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/habitos/bicicleta/casos_uso/servicio_bicicleta.dart';
import 'package:gravity/modulos/habitos/bicicleta/datos/lector_bici.dart';
import 'package:gravity/nucleo/bici/repositorio_bici.dart';
import 'package:habitos_dominio/habitos_dominio.dart';

import '../modulos/habitos/bicicleta/ayuda_bici_app.dart';

class _ServidorFalso {
  final Map<String, List<Map<String, Object?>>> tablas = {};

  LectorBici get lector => LectorBiciDeTablas(
    (tabla, desde, a) async => desde == 0 ? (tablas[tabla] ?? const []) : const [],
  );
}

void main() {
  late _ServidorFalso servidor;
  late MundoBici m;

  setUp(() {
    servidor = _ServidorFalso();
    m = MundoBici(
      ahora: sabado28.add(const Duration(hours: 5)),
      lector: servidor.lector,
    );
  });
  tearDown(() async => m.cerrar());

  test(
    'control: lo que trae el servidor y no está en el equipo se agrega y no se encola',
    () async {
      await m.listaParaSalir();
      await m.servicio.guardarSalida(
        SalidaCaptura(fecha: DateTime(2026, 11, 21), inicioMin: 480, duracionMin: 200),
      );
      final remoto = (await m.repo.salidas(persona)).single.aMapaServidor();
      // Otro equipo: base vacía del mismo usuario.
      final otro = MundoBici(
        ahora: sabado28.add(const Duration(hours: 5)),
        lector: (servidor..tablas['hab_bici_salidas'] = [remoto]).lector,
      );
      addTearDown(otro.cerrar);
      expect(await otro.servicio.bajarDelServidor(), isTrue);
      expect(await otro.repo.salidas(persona), hasLength(1));
      expect(await otro.cola.registros(), isEmpty);
    },
  );

  test(
    'B7-M8 · una salida que se deshizo (borrado pendiente en la cola) no '
    'resucita al bajar del servidor',
    () async {
      await m.listaParaSalir();
      await m.servicio.guardarSalida(
        SalidaCaptura(fecha: DateTime(2026, 11, 28), inicioMin: 480, duracionMin: 200, distanciaM: 62000),
      );
      // La salida ya había subido: el servidor la tiene.
      servidor.tablas['hab_bici_salidas'] = [
        (await m.repo.salidas(persona)).single.aMapaServidor(),
      ];
      // Sin señal, la persona la deshace: se borra del equipo y el borrado espera.
      await m.servicio.deshacerSalida();
      expect(await m.repo.salidas(persona), isEmpty);
      final pendientes = [for (final x in await m.cola.registros()) x.tipo];
      expect(pendientes, contains('habitos.bici_salida_borrar'));
      // Al abrir Bicicleta se baja el servidor (que aún la tiene).
      await m.servicio.bajarDelServidor();
      final d = await m.servicio.cargar();
      expect(
        d.salidas,
        isEmpty,
        reason:
            'la salida resucitó: sumó ${(d.salidas.firstOrNull?.distanciaM ?? 0) ~/ 1000} km '
            'al odómetro y el borrado del servidor ya no la quita del equipo',
      );
    },
    tags: 'hallazgo',
  );

  test(
    'B7-M8b · lo mismo con una bicicleta quitada y un mantenimiento deshecho',
    () async {
      await m.listaParaSalir();
      final d = await m.servicio.cargar();
      final r = await m.servicio.marcarMantenimiento(d, TareaMantenimiento.lubricarCadena);
      servidor.tablas['hab_bici_mantenimientos'] = [
        {
          ...r.aJson(),
          'modificado_en': DateTime.utc(2026, 11, 28, 12, 30).toIso8601String(),
        },
      ];
      await m.servicio.deshacerMantenimiento(r.id);
      expect(await m.repo.mantenimientos(persona), isEmpty);
      await m.servicio.bajarDelServidor();
      expect(
        await m.repo.mantenimientos(persona),
        isEmpty,
        reason: 'el mantenimiento deshecho reapareció',
      );
    },
    tags: 'hallazgo',
  );

  test('último cambio gana: un cambio local más nuevo no lo pisa el servidor', () async {
    await m.listaParaSalir();
    await m.servicio.guardarSalida(
      SalidaCaptura(fecha: DateTime(2026, 11, 28), inicioMin: 480, duracionMin: 200),
    );
    final viejo = {
      ...(await m.repo.salidas(persona)).single.aMapaServidor(),
      'duracion_min': 30,
      'modificado_en': DateTime.utc(2026, 11, 1).toIso8601String(),
    };
    servidor.tablas['hab_bici_salidas'] = [viejo];
    await m.servicio.bajarDelServidor();
    expect((await m.repo.salidas(persona)).single.duracionMin, 200);
  });

  test(
    'B7-B2 · aMapaServidor() de perfil y de mantenimiento devuelve la FUNCIÓN '
    'del dominio en lugar del número (nombre sombreado)',
    () async {
      await m.listaParaSalir();
      final d = await m.servicio.cargar();
      await m.servicio.marcarMantenimiento(d, TareaMantenimiento.lubricarCadena);
      final mant = (await m.repo.mantenimientos(persona)).single.aMapaServidor();
      final perfil = (await m.repo.perfil(persona))!.aMapaServidor();
      expect(mant['odometro_m'], isA<int>(), reason: 'odometro_m = ${mant['odometro_m'].runtimeType}');
      expect(perfil['duracion_prevista_min'], isA<int>(),
          reason: 'duracion_prevista_min = ${perfil['duracion_prevista_min'].runtimeType}');
    },
    tags: 'hallazgo',
  );
}
