// El lector Supabase de las cinco tablas de la bicicleta (B5): lee por tramos,
// solo lee, fusiona con lo local (último cambio gana) y, sin conexión, la app
// sigue con lo suyo sin lanzar nada.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/habitos/bicicleta/casos_uso/servicio_bicicleta.dart'
    show SalidaCaptura;
import 'package:gravity/modulos/habitos/bicicleta/datos/lector_bici.dart';
import 'package:gravity/nucleo/bici/ids_bici.dart';
import 'package:gravity/nucleo/bici/repositorio_bici.dart'
    show preparacionAFilaServidor;
import 'package:habitos_dominio/habitos_dominio.dart';

import 'ayuda_bici_app.dart';

Map<String, Object?> filaSalida(DateTime f, int metros, DateTime modificado) => {
  ...Salida(
    id: IdsBici.salida(persona, f),
    fecha: f,
    inicioMin: 480,
    duracionMin: 240,
    distanciaM: metros,
  ).aJson(),
  'modificado_en': modificado.toUtc().toIso8601String(),
};

void main() {
  late MundoBici m;

  group('lectura por tramos', () {
    test('pide cada tabla de tramo en tramo hasta que un tramo viene corto',
        () async {
      final pedidos = <String>[];
      final lector = LectorBiciDeTablas(
        (tabla, desde, a) async {
          pedidos.add('$tabla:$desde-$a');
          // `hab_bici_salidas` trae 5 filas; las demás, ninguna.
          if (tabla != 'hab_bici_salidas') return const [];
          final todas = [
            for (var i = 0; i < 5; i++)
              filaSalida(DateTime.utc(2026, 11, 1 + i), 1000, DateTime.utc(2026, 11, 2)),
          ];
          return todas.sublist(desde, (a + 1).clamp(0, todas.length));
        },
        tramo: 2,
      );
      final r = await lector.leer();
      expect(r, isNotNull);
      expect(r!.salidas, hasLength(5));
      expect(r.total, 5);
      expect(pedidos.where((p) => p.startsWith('hab_bici_salidas')), [
        'hab_bici_salidas:0-1',
        'hab_bici_salidas:2-3',
        'hab_bici_salidas:4-5',
      ]);
      // Las cinco tablas, y solo esas.
      expect(
        {for (final p in pedidos) p.split(':').first},
        {
          'hab_bici_perfil',
          'hab_bici_bicicletas',
          'hab_bici_mantenimientos',
          'hab_bici_salidas',
          'hab_musica_listas',
        },
      );
    });

    test('sin conexión devuelve null y no lanza', () async {
      final lector = LectorBiciDeTablas(
        (tabla, desde, a) async => throw const SocketException('sin red'),
      );
      expect(await lector.leer(), isNull);
      expect(await const LectorBiciNulo().leer(), isNull);
    });
  });

  group('fusión con lo local (último cambio gana)', () {
    tearDown(() async => m.cerrar());

    test('lo que trae el servidor entra; lo local más reciente se queda',
        () async {
      final bajada = FilasBiciServidor(
        salidas: [
          filaSalida(DateTime.utc(2026, 11, 21), 58000, DateTime.utc(2026, 11, 22)),
          filaSalida(DateTime.utc(2026, 11, 28), 11000, DateTime.utc(2026, 11, 1)),
        ],
        perfil: [
          {
            ...const PerfilBici().aJson(),
            'preparacion': preparacionAFilaServidor(
              const PreparacionPersonal().aJson(),
            ),
            'modificado_en': DateTime.utc(2026, 11, 22).toIso8601String(),
          },
        ],
      );
      m = MundoBici(
        ahora: DateTime(2026, 11, 29, 9),
        lector: _LectorFijo(bajada),
      );
      // Lo local del 28, más reciente que lo del servidor (del 1 de nov).
      await m.listaParaSalir();
      await m.servicio.guardarSalida(
        SalidaCaptura(
          fecha: DateTime.utc(2026, 11, 28),
          inicioMin: 480,
          duracionMin: 240,
          distanciaM: 62400,
        ),
      );
      final ok = await m.servicio.bajarDelServidor();
      expect(ok, isTrue);
      final d = await m.servicio.cargar();
      expect(d.salidaDelDia(DateTime.utc(2026, 11, 21))!.distanciaM, 58000);
      expect(d.salidaDelDia(DateTime.utc(2026, 11, 28))!.distanciaM, 62400);
    });

    test('sin conexión la app sigue con lo local', () async {
      m = MundoBici(
        ahora: DateTime(2026, 11, 29, 9),
        lector: _LectorFijo(null),
      );
      await m.listaParaSalir();
      await m.servicio.marcarSali(fecha: DateTime.utc(2026, 11, 28));
      expect(await m.servicio.bajarDelServidor(), isFalse);
      expect((await m.servicio.cargar()).salidas, hasLength(1));
    });
  });

  test('el lector solo lee: ningún método que escriba en el servidor', () {
    final fuente = File(
      'lib/modulos/habitos/bicicleta/datos/lector_bici.dart',
    ).readAsStringSync();
    final codigo = fuente
        .split('\n')
        .where((l) => !l.trimLeft().startsWith('//'))
        .join('\n');
    for (final escribe in [
      '.insert(',
      '.upsert(',
      '.update(',
      '.delete(',
      '.rpc(',
      '.functions',
    ]) {
      expect(codigo, isNot(contains(escribe)), reason: escribe);
    }
    expect(codigo, contains('.select()'));
  });
}

class _LectorFijo implements LectorBici {
  _LectorFijo(this.filas);
  final FilasBiciServidor? filas;

  @override
  Future<FilasBiciServidor?> leer() async => filas;
}
