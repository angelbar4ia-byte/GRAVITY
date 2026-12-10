// Los proveedores del modo pareja o equipo de la bicicleta (la API que usa la
// pantalla): modoParejaProvider, parejaEstadoProvider, salidaDeMiParejaProvider,
// misSalidasCompartidasProvider, candidatasParejaProvider y accionesParejaProvider.
//
// - Se consulta al abrir (cada proveedor al crearse) y se refresca tras conceder,
//   revocar o rechazar; sin Realtime ni aviso.
// - Por equipo: teléfono y tablet personal activan y comparten; la laptop ve y
//   revoca; la tablet pública no ve nada (ni siquiera consulta).
// - Quien no usa Hábitos (cuenta maestra, cuidador, Hogar): nada.
// - Sin vínculo no hay nombre de pareja.
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/avisos/con_avisos.dart'
    show tipoEquipoAvisosProvider;
import 'package:gravity/app/bicicleta/proveedores_pareja.dart';
import 'package:gravity/app/sesion_efectiva.dart';
import 'package:gravity/nucleo/avisos/repositorio_avisos.dart'
    show TipoEquipoAvisos;
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/bici/pareja/cliente_pareja.dart';
import 'package:gravity/nucleo/bici/pareja/lector_salida_pareja.dart';
import 'package:gravity/nucleo/cola/cola_sin_conexion.dart';
import 'package:gravity/nucleo/cola/contrato_pareja_bici.dart';
import 'package:gravity/nucleo/cola/proveedores_cola.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/sesion/sesion.dart';

const _ana = Persona(id: 'uid-ana', nombre: 'Ana', correo: 'ana@ejemplo.test');
const _beto = PersonaPareja(id: 'uid-beto', nombre: 'Beto');
const _cris = PersonaPareja(id: 'uid-cris', nombre: 'Cris');

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late BaseLocal base;
  late ClienteParejaFalso cliente;
  late List<Map<String, Object?>>? filasDeLaPareja;
  late int lecturas;
  late List<String> desdes;
  late ColaSinConexion cola;

  setUp(() {
    base = BaseLocal.enMemoria();
    cola = ColaSinConexion(base: base, enviador: const EnviadorSinServidor());
    cliente = ClienteParejaFalso(candidatasActuales: const [_beto, _cris]);
    filasDeLaPareja = [];
    lecturas = 0;
    desdes = [];
  });

  tearDown(() async {
    await cola.cerrar();
    await base.close();
  });

  ProviderContainer contenedor({
    Rol rol = Rol.dueno,
    bool esMaestra = false,
    TipoEquipoAvisos equipo = TipoEquipoAvisos.telefono,
    bool conSesion = true,
  }) {
    final c = ProviderContainer(
      overrides: [
        baseLocalProvider.overrideWithValue(base),
        colaSinConexionProvider.overrideWithValue(cola),
        sesionEfectivaProvider.overrideWithValue(
          conSesion
              ? Sesion(persona: _ana, rol: rol, esMaestra: esMaestra)
              : null,
        ),
        tipoEquipoAvisosProvider.overrideWithValue(equipo),
        clienteParejaProvider.overrideWithValue(cliente),
        lectorSalidaParejaProvider.overrideWithValue(
          LectorSalidaParejaDeFunciones((pareja, desde) async {
            lecturas++;
            desdes.add(desde);
            return filasDeLaPareja;
          }),
        ),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  EstadoPareja vigente() => const EstadoPareja(
    vigente: true,
    pareja: _beto,
    miConcesion: ConcesionPropia(persona: _beto),
  );

  Map<String, Object?> fila(String fecha, String inicio, int dur) => {
    'persona_id': 'uid-beto',
    'fecha': fecha,
    'inicio': inicio,
    'duracion_prevista_min': dur,
    'modificado_en': '2026-12-08T10:00:00Z',
  };

  group('modoParejaProvider', () {
    test('apagado: puede activar; se consulta el estado al abrir', () async {
      final c = contenedor();
      final m = await c.read(modoParejaProvider.future);
      expect(m.fase, FaseModoPareja.apagado);
      expect(m.puedeActivar, isTrue);
      expect(cliente.cuantas('estado'), 1);
    });

    test(
      'con vínculo vigente: nombre de la pareja y qué se comparte',
      () async {
        cliente.estadoActual = vigente();
        final c = contenedor();
        final m = await c.read(modoParejaProvider.future);
        expect(m.fase, FaseModoPareja.activo);
        expect(m.nombreDeLaPareja, 'Beto');
        expect(m.seComparteMiSalida, isTrue);
        expect(m.veLaSalidaDeLaPareja, isTrue);
      },
    );

    test('sin conexión: sinConexion, no supone nada', () async {
      cliente.sinConexion = true;
      final c = contenedor();
      final m = await c.read(modoParejaProvider.future);
      expect(m.fase, FaseModoPareja.sinConexion);
      expect(m.nombreDeLaPareja, isNull);
      expect(await c.read(parejaEstadoProvider.future), isNull);
    });

    test('las ofertas se ven al abrir (sin aviso ni Realtime)', () async {
      cliente.estadoActual = const EstadoPareja(
        vigente: false,
        ofertas: [OfertaPareja(persona: _cris)],
      );
      final c = contenedor();
      final m = await c.read(modoParejaProvider.future);
      expect(m.fase, FaseModoPareja.conOferta);
      expect(m.ofertas.single.nombre, 'Cris');
    });

    test('tablet pública: no disponible y ni siquiera se consulta', () async {
      cliente.estadoActual = vigente();
      final c = contenedor(equipo: TipoEquipoAvisos.tabletPublica);
      final m = await c.read(modoParejaProvider.future);
      expect(m.fase, FaseModoPareja.noDisponible);
      expect(m.nombreDeLaPareja, isNull);
      expect(await c.read(parejaEstadoProvider.future), isNull);
      expect(await c.read(salidaDeMiParejaProvider.future), isNull);
      expect(cliente.llamadas, isEmpty);
      expect(lecturas, 0);
    });

    test('laptop: ve, no activa', () async {
      cliente.estadoActual = vigente();
      final c = contenedor(equipo: TipoEquipoAvisos.laptop);
      final m = await c.read(modoParejaProvider.future);
      expect(m.fase, FaseModoPareja.activo);
      expect(m.puedeActivar, isFalse);
      expect(m.veLaSalidaDeLaPareja, isTrue);
      expect(m.seComparteMiSalida, isFalse);
    });

    for (final (rol, maestra) in [
      (Rol.cuidador, false),
      (Rol.casa, false),
      (Rol.dueno, true),
    ]) {
      test(
        '${rol.name}${maestra ? ' (cuenta maestra)' : ''}: no usa Hábitos, nada',
        () async {
          cliente.estadoActual = vigente();
          final c = contenedor(rol: rol, esMaestra: maestra);
          expect(
            (await c.read(modoParejaProvider.future)).fase,
            FaseModoPareja.noDisponible,
          );
          expect(cliente.llamadas, isEmpty);
        },
      );
    }

    test('coadministrador y familiar sí', () async {
      for (final rol in [Rol.coadministrador, Rol.familiar]) {
        final c = contenedor(rol: rol);
        expect(
          (await c.read(modoParejaProvider.future)).fase,
          FaseModoPareja.apagado,
          reason: rol.name,
        );
      }
    });

    test('sin nadie en pantalla: nada', () async {
      final c = contenedor(conSesion: false);
      expect(
        (await c.read(modoParejaProvider.future)).fase,
        FaseModoPareja.noDisponible,
      );
      expect(await c.read(parejaEstadoProvider.future), isNull);
      expect(await c.read(misSalidasCompartidasProvider.future), isEmpty);
    });
  });

  group('salidaDeMiParejaProvider', () {
    test('la más cercana de hoy en adelante, con vínculo vigente', () async {
      cliente.estadoActual = vigente();
      filasDeLaPareja = [
        fila('2026-12-12', '08:00:00', 240),
        fila('2026-12-19', '07:30:00', 180),
      ];
      final c = contenedor();
      c.listen(salidaDeMiParejaProvider, (_, _) {});
      final s = await c.read(salidaDeMiParejaProvider.future);
      expect(s!.fecha, DateTime(2026, 12, 12));
      expect(s.inicio, '08:00');
      expect(s.duracionMin, 240);
      expect(s.nombreDeLaPareja, 'Beto');
      expect((await c.read(salidasDeMiParejaProvider.future))!, hasLength(2));
      expect(desdes, isNotEmpty);
      expect(desdes.last, matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
    });

    test('sin vínculo: nada, y el lector ni se llama', () async {
      final c = contenedor();
      expect(await c.read(salidaDeMiParejaProvider.future), isNull);
      expect(await c.read(salidasDeMiParejaProvider.future), isEmpty);
      expect(lecturas, 0);
    });

    test('sin conexión: nulo', () async {
      cliente.estadoActual = vigente();
      filasDeLaPareja = null;
      final c = contenedor();
      expect(await c.read(salidaDeMiParejaProvider.future), isNull);
      expect(await c.read(salidasDeMiParejaProvider.future), isNull);
    });

    test('ignora filas de otra persona o que no cumplen las reglas', () async {
      cliente.estadoActual = vigente();
      filasDeLaPareja = [
        {...fila('2026-12-12', '08:00:00', 240), 'persona_id': 'uid-cris'},
        fila('2026-12-13', '08:00:00', 10),
        fila('2026-12-14', '25:00:00', 120),
        fila('mañana', '08:00:00', 120),
        fila('2026-12-15', '06:00:00', 120),
      ];
      final c = contenedor();
      final s = await c.read(salidasDeMiParejaProvider.future);
      expect([for (final x in s!) x.fecha.day], [15]);
    });
  });

  group('accionesParejaProvider', () {
    test('conceder refresca el estado y avisa cuándo ya es vínculo', () async {
      cliente.estadoActual = const EstadoPareja(
        vigente: false,
        ofertas: [OfertaPareja(persona: _beto)],
      );
      final c = contenedor();
      c.listen(modoParejaProvider, (_, _) {});
      expect(
        (await c.read(modoParejaProvider.future)).fase,
        FaseModoPareja.conOferta,
      );
      final e = await c.read(accionesParejaProvider).conceder('uid-beto');
      expect(e!.vigente, isTrue);
      final m = await c.read(modoParejaProvider.future);
      expect(m.fase, FaseModoPareja.activo);
      expect(m.nombreDeLaPareja, 'Beto');
      expect(cliente.llamadas, contains('conceder:uid-beto'));
    });

    test(
      'revocar refresca y deja el modo apagado; sin nombre de pareja',
      () async {
        cliente.estadoActual = vigente();
        final c = contenedor();
        c.listen(modoParejaProvider, (_, _) {});
        expect((await c.read(modoParejaProvider.future)).activo, isTrue);
        expect(
          await c.read(accionesParejaProvider).revocar(),
          ResultadoRevocar.hecha,
        );
        final m = await c.read(modoParejaProvider.future);
        expect(m.fase, FaseModoPareja.apagado);
        expect(m.nombreDeLaPareja, isNull);
      },
    );

    test('revocar sin señal queda en la cola y lo dice', () async {
      cliente.estadoActual = vigente();
      final c = contenedor();
      cliente.sinConexion = true;
      expect(
        await c.read(accionesParejaProvider).revocar(),
        ResultadoRevocar.enCola,
      );
      expect(
        [for (final r in await cola.registros()) r.tipo],
        [TipoColaPareja.revocar],
      );
    });

    test('rechazar refresca; los errores llegan con su texto', () async {
      cliente.estadoActual = const EstadoPareja(
        vigente: false,
        ofertas: [OfertaPareja(persona: _cris)],
      );
      final c = contenedor();
      c.listen(modoParejaProvider, (_, _) {});
      await c.read(modoParejaProvider.future);
      await c.read(accionesParejaProvider).rechazar('uid-cris');
      expect(
        (await c.read(modoParejaProvider.future)).fase,
        FaseModoPareja.apagado,
      );

      cliente.falloSiguiente = const ErrorPareja(
        TipoErrorPareja.parejaInvalida,
        'Esa persona no puede ser tu pareja en Hábitos.',
      );
      await expectLater(
        c.read(accionesParejaProvider).conceder('uid-x'),
        throwsA(
          isA<ErrorPareja>().having(
            (e) => e.mensaje,
            'mensaje',
            contains('pareja'),
          ),
        ),
      );
    });

    test(
      'compartir mi salida: con vínculo queda guardada y en la cola',
      () async {
        cliente.estadoActual = vigente();
        final c = contenedor();
        final d = await c
            .read(accionesParejaProvider)
            .compartirMiSalida(
              fecha: DateTime(2026, 12, 12),
              inicioMin: 480,
              duracionMin: 240,
            );
        expect(d, DestinoDeMiSalida.compartida);
        final mias = await c.read(misSalidasCompartidasProvider.future);
        expect(mias.single.inicio, '08:00');
        expect(
          [for (final r in await cola.registros()) r.tipo],
          [TipoColaPareja.salidaCompartida],
        );
        await c
            .read(accionesParejaProvider)
            .quitarMiSalida(DateTime(2026, 12, 12));
        expect(await c.read(misSalidasCompartidasProvider.future), isEmpty);
      },
    );

    test(
      'sin sesión: las acciones fallan con sinSesion y no tocan nada',
      () async {
        final c = contenedor(conSesion: false);
        await expectLater(
          c.read(accionesParejaProvider).revocar(),
          throwsA(
            isA<ErrorPareja>().having(
              (e) => e.tipo,
              'tipo',
              TipoErrorPareja.sinSesion,
            ),
          ),
        );
        expect(cliente.llamadas, isEmpty);
      },
    );

    test('en la tablet pública, conceder y revocar se niegan', () async {
      final c = contenedor(equipo: TipoEquipoAvisos.tabletPublica);
      for (final accion in [
        () => c.read(accionesParejaProvider).conceder('uid-beto'),
        () => c.read(accionesParejaProvider).revocar(),
        () => c.read(accionesParejaProvider).rechazar('uid-beto'),
      ]) {
        await expectLater(accion(), throwsA(isA<ErrorPareja>()));
      }
      expect(cliente.llamadas, isEmpty);
    });
  });

  group('candidatasParejaProvider', () {
    test(
      'teléfono: las personas del hogar; laptop y tablet pública: nulo',
      () async {
        expect(
          [
            for (final p in (await contenedor().read(
              candidatasParejaProvider.future,
            ))!)
              p.nombre,
          ],
          ['Beto', 'Cris'],
        );
        expect(
          await contenedor(equipo: TipoEquipoAvisos.laptop)
              .read(candidatasParejaProvider.future),
          isNull,
        );
        expect(
          await contenedor(equipo: TipoEquipoAvisos.tabletPublica)
              .read(candidatasParejaProvider.future),
          isNull,
        );
      },
    );

    test('sin conexión: nulo', () async {
      cliente.sinConexion = true;
      expect(await contenedor().read(candidatasParejaProvider.future), isNull);
    });
  });
}
