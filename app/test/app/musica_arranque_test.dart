// Lo que el arranque conecta de la música (Fase 8, M3):
//
// - «Borrar mis datos» con el alcance `musica` borra las listas de este equipo y
//   lo suyo que esperaba en la cola, y encola el borrado de la nube; `bicicleta`
//   y `entrenamiento` NO las tocan; `todo` sí;
// - el abridor de enlaces es `url_launcher` (neutral: lo usa también la bici).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/arranque.dart';
import 'package:gravity/app/musica/proveedores_musica.dart'
    show AbridorUrlLauncher, abridorDeEnlacesProvider;
import 'package:gravity/app/sensibles/sensibles.dart'
    show alBorrarMusicaProvider, borradoDeMisDatosProvider;
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/bici/repositorio_bici.dart';
import 'package:gravity/nucleo/cola/contrato_musica.dart';
import 'package:gravity/nucleo/cola/proveedores_cola.dart';
import 'package:gravity/nucleo/configuracion/configuracion_entorno.dart';
import 'package:gravity/nucleo/musica/actividades_musica.dart';
import 'package:gravity/nucleo/musica/repositorio_musica.dart';
import 'package:gravity/nucleo/sensibles/mis_datos.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../nucleo/bici/ayuda_bici.dart' as bici;

const persona = 'uid-ana';
const otra = 'uid-beto';
const spotify = 'https://open.spotify.com/playlist/abc123';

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

  Future<RepositorioMusicaLocal> llenar(ProviderContainer c, String p) async {
    final repo = RepositorioMusicaLocal(
      c.read(baseLocalProvider),
      persona: p,
      cola: c.read(colaSinConexionProvider),
    );
    addTearDown(repo.cerrar);
    await repo.guardar(
      nombre: 'Cocina',
      enlace: spotify,
      actividades: [ActividadDeMusica.cocinar],
    );
    return repo;
  }

  test('el arranque conecta el borrado de la música y el abridor es url_launcher', () async {
    final c = await arrancar();
    expect(c.read(alBorrarMusicaProvider), isNotNull);
    expect(c.read(abridorDeEnlacesProvider), isA<AbridorUrlLauncher>());
  });

  test('«Borrar mis datos»: musica y todo borran las listas y lo pendiente; sensibles, diario y entrenamiento, no', () async {
    final c = await arrancar();
    final borrado = c.read(borradoDeMisDatosProvider);
    final cola = c.read(colaSinConexionProvider);

    for (final (alcance, borra) in [
      (AlcanceDeBorrado.sensibles, false),
      (AlcanceDeBorrado.diario, false),
      (AlcanceDeBorrado.entrenamiento, false),
      (AlcanceDeBorrado.musica, true),
      (AlcanceDeBorrado.todo, true),
    ]) {
      final repo = await llenar(c, persona);
      await borrado.borrar(persona, alcance);
      expect(
        await repo.listas(),
        borra ? isEmpty : isNotEmpty,
        reason: alcance.valor,
      );
      expect(
        (await cola.registros()).where(
          (r) => r.tipo.startsWith(TipoColaMusica.prefijo) && r.personaId == persona,
        ),
        borra ? isEmpty : isNotEmpty,
        reason: alcance.valor,
      );
      await repo.borrarTodoDe();
    }
  });

  test('«musica»: lo de otra persona y la bicicleta se quedan, y el borrado de la nube se encola', () async {
    final c = await arrancar();
    final deOtra = await llenar(c, otra);
    await llenar(c, persona);
    final repoBici = c.read(baseLocalProvider);
    await RepositorioBici(repoBici).guardarBicicleta(persona, bici.bicicleta());

    await c.read(borradoDeMisDatosProvider).borrar(persona, AlcanceDeBorrado.musica);

    expect(await deOtra.listas(), hasLength(1));
    expect(await RepositorioBici(repoBici).bicicletas(persona), hasLength(1));
    final nube = (await c.read(colaSinConexionProvider).registros()).where(
      (r) => r.tipo == tipoColaBorrado,
    );
    expect(nube, hasLength(1));
    expect(nube.single.carga, contains('musica'));
  });
}
