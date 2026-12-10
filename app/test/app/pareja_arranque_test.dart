// Lo que el arranque conecta del modo pareja o equipo de la bicicleta (D31):
//
// - «Borrar mis datos» (bicicleta o todo) borra lo que la persona compartió con
//   su pareja, en el equipo y en la cola, y deja encolado el DELETE del servidor;
//   solo `todo` además encola la revocación; sensibles, diario y entrenamiento no
//   tocan nada de eso.
// - Sin servidor (demostración) no se supone ningún vínculo: lo planeado queda en
//   el equipo sin subir.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/arranque.dart';
import 'package:gravity/app/bicicleta/proveedores_pareja.dart';
import 'package:gravity/app/sensibles/sensibles.dart'
    show alBorrarSalidaCompartidaProvider, borradoDeMisDatosProvider;
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/cola/contrato_pareja_bici.dart';
import 'package:gravity/nucleo/cola/proveedores_cola.dart';
import 'package:gravity/nucleo/configuracion/configuracion_entorno.dart';
import 'package:gravity/nucleo/sensibles/mis_datos.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _persona = 'uid-ana';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<ProviderContainer> arrancar() async {
    final overrides = await prepararArranque(
      configuracion: const ConfiguracionEntorno(dispositivoForzado: 'telefono'),
      abrirBase: BaseLocal.enMemoria,
    );
    final c = ProviderContainer(overrides: overrides);
    addTearDown(() async {
      await c.read(baseLocalProvider).close();
      c.dispose();
    });
    return c;
  }

  /// Lo que la persona ya había compartido (la fila local, como si hubiera subido).
  Future<void> planear(ProviderContainer c, {String persona = _persona}) => c
      .read(baseLocalProvider)
      .into(c.read(baseLocalProvider).biciSalidaCompartida)
      .insert(
        BiciSalidaCompartidaCompanion.insert(
          personaId: persona,
          fecha: '2026-12-12',
          inicio: '08:00',
          duracionPrevistaMin: 240,
          modificadoEn: DateTime(2026, 12, 8, 10),
        ),
      );

  Future<List<String>> tiposEnCola(ProviderContainer c) async => [
    for (final r in await c.read(colaSinConexionProvider).registros()) r.tipo,
  ];

  test('el arranque conecta el borrado de lo compartido', () async {
    final c = await arrancar();
    expect(c.read(alBorrarSalidaCompartidaProvider), isNotNull);
  });

  test('sin sesión ni servidor no se comparte nada ni se encola', () async {
    final c = await arrancar();
    final d = await c
        .read(repositorioSalidaCompartidaProvider)
        .compartirMiSalida(
          _persona,
          fecha: DateTime(2026, 12, 12),
          inicioMin: 480,
          duracionMin: 240,
        );
    expect(d, DestinoDeMiSalida.equipoNoAdmite);
    expect(
      await c
          .read(repositorioSalidaCompartidaProvider)
          .misSalidasCompartidas(_persona),
      isEmpty,
    );
    expect(await tiposEnCola(c), isEmpty);
  });

  test(
    'bicicleta: borra lo compartido y encola el DELETE; no revoca',
    () async {
      final c = await arrancar();
      await planear(c);
      await c
          .read(borradoDeMisDatosProvider)
          .borrar(_persona, AlcanceDeBorrado.bicicleta);
      expect(
        await c
            .read(repositorioSalidaCompartidaProvider)
            .misSalidasCompartidas(_persona),
        isEmpty,
      );
      final tipos = await tiposEnCola(c);
      expect(tipos, contains(TipoColaPareja.salidaCompartidaBorrar));
      expect(tipos, isNot(contains(TipoColaPareja.revocar)));
      expect(tipos, contains(tipoColaBorrado));
    },
  );

  test('todo: además encola la revocación', () async {
    final c = await arrancar();
    await planear(c);
    await c
        .read(borradoDeMisDatosProvider)
        .borrar(_persona, AlcanceDeBorrado.todo);
    final tipos = await tiposEnCola(c);
    expect(tipos, contains(TipoColaPareja.salidaCompartidaBorrar));
    expect(tipos, contains(TipoColaPareja.revocar));
  });

  test('sensibles, diario y entrenamiento no tocan lo compartido', () async {
    final c = await arrancar();
    await planear(c);
    for (final a in [
      AlcanceDeBorrado.sensibles,
      AlcanceDeBorrado.diario,
      AlcanceDeBorrado.entrenamiento,
    ]) {
      await c.read(borradoDeMisDatosProvider).borrar(_persona, a);
    }
    expect(
      await c
          .read(repositorioSalidaCompartidaProvider)
          .misSalidasCompartidas(_persona),
      hasLength(1),
    );
    final tipos = await tiposEnCola(c);
    expect(tipos, isNot(contains(TipoColaPareja.salidaCompartidaBorrar)));
    expect(tipos, isNot(contains(TipoColaPareja.revocar)));
  });

  test('lo de otra persona del mismo equipo no se borra', () async {
    final c = await arrancar();
    await planear(c);
    await planear(c, persona: 'uid-beto');
    await c
        .read(borradoDeMisDatosProvider)
        .borrar(_persona, AlcanceDeBorrado.bicicleta);
    final repo = c.read(repositorioSalidaCompartidaProvider);
    expect(await repo.misSalidasCompartidas(_persona), isEmpty);
    expect(await repo.misSalidasCompartidas('uid-beto'), hasLength(1));
  });
}
