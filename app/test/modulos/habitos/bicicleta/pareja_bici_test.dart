// El modo pareja o equipo dentro de «Bicicleta» (decisión D31, 8/dic/2026; spec
// `fase-8-habitos-bicicleta.md`, 7.4, 16, 17, 18 y 21): la tarjeta «Salgo con mi
// pareja» de Ajustes con sus seis fases, las filas de salida de Planear y de la
// entrada, lo que la bici comparte al guardar o cambiar la salida planeada y el
// aviso amable de «Por revisar» para un 55000.
//
// Se comparte SOLO la salida planeada (día, hora y duración prevista), con el
// consentimiento de las dos personas y revocable. Nunca la ruta, la ubicación, la
// distancia, la bicicleta ni el contacto. Todos los datos son inventados.
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:gravity/app/avisos/con_avisos.dart'
    show tipoEquipoAvisosProvider;
import 'package:gravity/app/bicicleta/acceso_bicicleta.dart';
import 'package:gravity/app/bicicleta/proveedores_pareja.dart';
import 'package:gravity/app/dispositivo.dart' show tipoDispositivoProvider;
import 'package:gravity/app/gimnasio/proveedores_gimnasio.dart'
    show personaEnPantallaProvider;
import 'package:gravity/app/pantallas/registros_atencion.dart';
import 'package:gravity/app/sesion_efectiva.dart';
import 'package:gravity/diseno/pareja/pareja.dart' as ui;
import 'package:gravity/diseno/proveedores.dart' show RelojFijo, relojProvider;
import 'package:gravity/app/pantallas_externas.dart' show sobrescriturasHabitos;
import 'package:gravity/modulos/habitos/bicicleta/casos_uso/puente_pareja_bici.dart';
import 'package:gravity/modulos/habitos/bicicleta/casos_uso/servicio_bicicleta.dart';
import 'package:gravity/modulos/habitos/bicicleta/estado/proveedores_bici.dart'
    show puenteParejaBici, servicioBicicletaProvider;
import 'package:gravity/modulos/habitos/bicicleta/pantallas/pareja_bici.dart';
import 'package:gravity/modulos/habitos/bicicleta/pantallas/textos_habitos_bici.dart';
import 'package:gravity/nucleo/avisos/repositorio_avisos.dart'
    show TipoEquipoAvisos;
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/bici/pareja/cliente_pareja.dart';
import 'package:gravity/nucleo/bici/pareja/lector_salida_pareja.dart';
import 'package:gravity/nucleo/bici/ubicacion_local.dart';
import 'package:gravity/nucleo/cola/contrato_pareja_bici.dart';
import 'package:gravity/nucleo/cola/proveedores_cola.dart'
    show
        baseLocalProvider,
        colaSinConexionProvider,
        registrosConAtencionProvider;
import 'package:gravity/nucleo/contratos/dispositivo.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/seguridad/proveedores_seguridad.dart'
    show almacenSeguroProvider;
import 'package:gravity/nucleo/sesion/proveedores_sesion.dart';
import 'package:gravity/nucleo/sesion/servicio_sesion_falso.dart';
import 'package:gravity/nucleo/sesion/sesion.dart';
import 'package:habitos_dominio/habitos_dominio.dart'
    show EstadoSalida, MotivoOmision;

import 'ayuda_bici_app.dart';

const _ana = Persona(id: persona, nombre: 'Ana', correo: 'ana@ejemplo.test');
const _beto = PersonaPareja(id: 'uid-beto', nombre: 'Beto');
const _cris = PersonaPareja(id: 'uid-cris', nombre: 'Cris');

const _marcaDeRuta = 'ZZ-RUTA-SECRETA-5521';
const _marcaDeContacto = 'ZZ-CONTACTO-SECRETO-7340';
const _idDeRuta = 'ZZ-RUTA-ID-3391';
const _marcaDeError = 'ZZ-ERROR-CRUDO-0042';

/// El sábado de la salida de estas pruebas (el próximo desde el miércoles 25).
final _sabado = DateTime.utc(2026, 11, 28);

EstadoPareja _vigente() => const EstadoPareja(
  vigente: true,
  pareja: _beto,
  miConcesion: ConcesionPropia(persona: _beto),
);

/// Una fila de `hab_bici_salida_compartida` de Beto, como la devuelve el servidor.
Map<String, Object?> _filaDeBeto({
  String fecha = '2026-11-28',
  String inicio = '08:00:00',
  int duracion = 240,
}) => {
  'persona_id': 'uid-beto',
  'fecha': fecha,
  'inicio': inicio,
  'duracion_prevista_min': duracion,
  'modificado_en': '2026-11-25T10:00:00Z',
};

/// El «servidor» de las pruebas: el cliente de las funciones y el lector de la
/// salida de la pareja, con un contador de lecturas.
class _Servidor {
  _Servidor({ClienteParejaFalso? cliente})
    : cliente = cliente ?? ClienteParejaFalso();

  final ClienteParejaFalso cliente;
  List<Map<String, Object?>>? filas = [];
  int lecturas = 0;

  LectorSalidaPareja get lector =>
      LectorSalidaParejaDeFunciones((pareja, desde) async {
        lecturas++;
        return filas;
      });
}

/// Lo que se pide a la plataforma en estas pruebas (sin la bici de por medio).
List<Override> _extras(
  MundoBici m,
  _Servidor s, {
  Rol rol = Rol.dueno,
  bool esMaestra = false,
  List<Override> mas = const [],
}) => [
  sesionEfectivaProvider.overrideWithValue(
    Sesion(persona: _ana, rol: rol, esMaestra: esMaestra),
  ),
  baseLocalProvider.overrideWithValue(m.base),
  colaSinConexionProvider.overrideWithValue(m.cola),
  clienteParejaProvider.overrideWithValue(s.cliente),
  lectorSalidaParejaProvider.overrideWithValue(s.lector),
  ...mas,
];

/// El puente espía: anota lo que la bici le pide al modo pareja y puede fallar.
class _PuenteEspia {
  bool comparte = true;
  Object? fallaAlConsultar;
  Object? fallaAlCompartir;
  Object? fallaAlQuitar;
  int consultas = 0;
  final compartidas = <({DateTime fecha, int inicioMin, int duracionMin})>[];
  final quitadas = <DateTime>[];

  PuenteParejaBici get puente => PuenteParejaBici(
    seComparte: () async {
      consultas++;
      if (fallaAlConsultar != null) throw fallaAlConsultar!;
      return comparte;
    },
    compartir: ({required fecha, required inicioMin, required duracionMin}) async {
      if (fallaAlCompartir != null) throw fallaAlCompartir!;
      compartidas.add((
        fecha: fecha,
        inicioMin: inicioMin,
        duracionMin: duracionMin,
      ));
      return DestinoDeMiSalida.compartida;
    },
    quitar: (fecha) async {
      if (fallaAlQuitar != null) throw fallaAlQuitar!;
      quitadas.add(fecha);
    },
  );
}

/// Un cliente que revienta con una excepción cruda (para ver que la pantalla no
/// la enseña).
class _ClienteQueRevienta extends ClienteParejaFalso {
  _ClienteQueRevienta() : super(candidatasActuales: const [_beto]);

  bool revientaElEstado = false;

  @override
  Future<void> conceder(String conPersonaId) async {
    llamadas.add('conceder:$conPersonaId');
    throw StateError('boom $_marcaDeError');
  }

  @override
  Future<EstadoPareja> estado() async {
    llamadas.add('estado');
    if (revientaElEstado) throw StateError('boom $_marcaDeError');
    return estadoActual;
  }
}

/// Un contenedor con la plataforma del modo pareja y el servicio de la bici con el
/// **puente real** (`puenteParejaBici`): sin pantallas.
ProviderContainer _contenedor(MundoBici m, _Servidor s) {
  final c = ProviderContainer(
    overrides: [
      ..._extras(m, s),
      tipoEquipoAvisosProvider.overrideWithValue(m.equipo),
      personaEnPantallaProvider.overrideWithValue(persona),
      servicioBicicletaProvider.overrideWith(
        (ref) => m.servicioCon(puenteParejaBici(ref)),
      ),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

/// Lo de la cola que es del modo pareja (la bici y su perfil también encolan).
Future<List<String>> _tiposEnCola(MundoBici m) async => [
  for (final r in await m.cola.registros())
    if (TipoColaPareja.todos.contains(r.tipo)) r.tipo,
];

Future<int> _filasCompartidasLocales(MundoBici m) async =>
    (await m.base.select(m.base.biciSalidaCompartida).get()).length;

/// Una pieza suelta (la tarjeta, las filas, «Por revisar») dentro de la app
/// mínima: router, mensajes, equipo y plataforma del modo pareja.
Future<ProviderContainer> _montarPieza(
  WidgetTester t,
  MundoBici m,
  _Servidor s,
  Widget cuerpo, {
  Rol rol = Rol.dueno,
  bool esMaestra = false,
  List<Override> mas = const [],
}) async {
  t.view.physicalSize = const Size(420, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final router = GoRouter(
    initialLocation: '/x',
    routes: [
      GoRoute(path: '/x', builder: (_, _) => cuerpo),
      GoRoute(
        path: DestinoBici.ajustes.ruta,
        builder: (_, _) => const Scaffold(body: Text('Ajustes de la bici')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        servicioSesionProvider.overrideWithValue(ServicioSesionFalso()),
        tipoDispositivoProvider.overrideWithValue(
          m.equipo == TipoEquipoAvisos.laptop
              ? TipoDispositivo.laptop
              : TipoDispositivo.telefono,
        ),
        tipoEquipoAvisosProvider.overrideWithValue(m.equipo),
        personaEnPantallaProvider.overrideWithValue(persona),
        relojProvider.overrideWithValue(RelojFijo(m.ahoraActual)),
        almacenSeguroProvider.overrideWithValue(m.almacen),
        servicioBicicletaProvider.overrideWith(
          (ref) => m.servicioCon(puenteParejaBici(ref)),
        ),
        ..._extras(m, s, rol: rol, esMaestra: esMaestra, mas: mas),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await t.pumpAndSettle();
  return ProviderScope.containerOf(t.element(find.byType(MaterialApp)));
}

/// La tarjeta del modo pareja y las dos filas, una sobre otra.
Widget _tarjetaYFilas() => Scaffold(
  body: SingleChildScrollView(
    padding: const EdgeInsets.all(16),
    child: Consumer(
      builder: (context, ref, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const TarjetaParejaBici(),
          FilasParejaBici(servicio: ref.watch(servicioBicicletaProvider)),
        ],
      ),
    ),
  ),
);

const _interruptor = ValueKey('pareja-interruptor');
const _miFila = ValueKey('bici-pareja-mia');
const _filaPareja = ValueKey('bici-pareja-sale');

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late MundoBici m;
  late _Servidor s;
  tearDown(() async => m.cerrar());

  // ------------------------------------------------------------------------
  group('la tarjeta «Salgo con mi pareja» (Ajustes, B9): las seis fases', () {
    testWidgets('apagado: dice qué se compartiría y qué nunca; con una sola '
        'candidata, un toque la activa y queda «esperando»', (t) async {
      m = MundoBici(ahora: miercoles25);
      s = _Servidor(cliente: ClienteParejaFalso(candidatasActuales: [_beto]));
      await _montarPieza(t, m, s, _tarjetaYFilas());
      expect(find.text(ui.TextosPareja.interruptor), findsOneWidget);
      expect(find.text(ui.TextosPareja.estadoApagado), findsOneWidget);
      expect(find.text(ui.TextosPareja.seCompartiria), findsOneWidget);
      expect(find.text(ui.TextosPareja.nuncaSeComparte), findsOneWidget);
      // Apagado: ninguna fila de salida compartida.
      expect(find.byKey(_miFila), findsNothing);
      expect(find.byKey(_filaPareja), findsNothing);

      await t.tap(find.byKey(_interruptor));
      await t.pumpAndSettle();
      expect(s.cliente.llamadas, contains('conceder:uid-beto'));
      expect(find.text(TextosHabitosBici.parejaPidioAceptar), findsOneWidget);
      expect(find.text(ui.TextosPareja.estadoEsperando), findsOneWidget);
      expect(find.text('Se lo ofreciste a Beto.'), findsOneWidget);
      // Todavía no se comparte nada.
      expect(find.byKey(_miFila), findsNothing);
    });

    testWidgets('apagado con varias candidatas: primero se elige a la pareja',
        (t) async {
      m = MundoBici(ahora: miercoles25);
      s = _Servidor(
        cliente: ClienteParejaFalso(candidatasActuales: [_beto, _cris]),
      );
      await _montarPieza(t, m, s, _tarjetaYFilas());
      // Sin elegir, el interruptor no hace nada.
      await t.tap(find.byKey(_interruptor));
      await t.pumpAndSettle();
      expect(s.cliente.cuantas('conceder'), 0);
      await t.tap(find.bySemanticsLabel('Elegir a Cris como mi pareja'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(_interruptor));
      await t.pumpAndSettle();
      expect(s.cliente.llamadas, contains('conceder:uid-cris'));
    });

    testWidgets('esperando: «Retirar mi oferta» pide confirmar y se cierra',
        (t) async {
      m = MundoBici(ahora: miercoles25);
      s = _Servidor(
        cliente: ClienteParejaFalso(
          estadoActual: const EstadoPareja(
            vigente: false,
            miConcesion: ConcesionPropia(persona: _beto),
          ),
          candidatasActuales: [_beto],
        ),
      );
      await _montarPieza(t, m, s, _tarjetaYFilas());
      expect(find.text(ui.TextosPareja.estadoEsperando), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('pareja-retirar')));
      await t.pumpAndSettle();
      expect(find.text(ui.TextosPareja.confirmaCuerpoEsperando), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('pareja-confirmar-dejar')));
      await t.pumpAndSettle();
      expect(s.cliente.llamadas, contains('revocar'));
      expect(find.text(ui.TextosPareja.estadoApagado), findsOneWidget);
    });

    testWidgets('con oferta: Aceptar abre el vínculo; Rechazar no comparte '
        'nada', (t) async {
      m = MundoBici(ahora: miercoles25);
      s = _Servidor(
        cliente: ClienteParejaFalso(
          estadoActual: const EstadoPareja(
            vigente: false,
            ofertas: [OfertaPareja(persona: _cris)],
          ),
          candidatasActuales: [_cris],
        ),
      );
      await _montarPieza(t, m, s, _tarjetaYFilas());
      expect(
        find.text('Cris te ofrece compartir su salida planeada.'),
        findsOneWidget,
      );
      await t.tap(find.byKey(const ValueKey('pareja-aceptar-uid-cris')));
      await t.pumpAndSettle();
      expect(s.cliente.llamadas, contains('conceder:uid-cris'));
      expect(find.text('Compartiendo con Cris'), findsOneWidget);
      expect(find.text(TextosHabitosBici.parejaYaCompartes), findsOneWidget);
    });

    testWidgets('con oferta: Rechazar la cierra y avisa sin culpa', (t) async {
      m = MundoBici(ahora: miercoles25);
      s = _Servidor(
        cliente: ClienteParejaFalso(
          estadoActual: const EstadoPareja(
            vigente: false,
            ofertas: [OfertaPareja(persona: _cris)],
          ),
          candidatasActuales: [_cris],
        ),
      );
      await _montarPieza(t, m, s, _tarjetaYFilas());
      await t.tap(find.byKey(const ValueKey('pareja-rechazar-uid-cris')));
      await t.pumpAndSettle();
      expect(s.cliente.llamadas, contains('rechazar:uid-cris'));
      expect(find.text(TextosHabitosBici.parejaRechazada), findsOneWidget);
      expect(find.text(ui.TextosPareja.estadoApagado), findsOneWidget);
    });

    testWidgets('activo: dice con quién y «Dejar de compartir» pide confirmar; '
        '«Seguir compartiendo» no cambia nada', (t) async {
      m = MundoBici(ahora: miercoles25);
      s = _Servidor(
        cliente: ClienteParejaFalso(
          estadoActual: _vigente(),
          candidatasActuales: [_beto],
        ),
      );
      await _montarPieza(t, m, s, _tarjetaYFilas());
      expect(find.text('Compartiendo con Beto'), findsOneWidget);
      expect(find.text(ui.TextosPareja.seComparte), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('pareja-dejar')));
      await t.pumpAndSettle();
      expect(find.text('¿Dejar de compartir con Beto?'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('pareja-confirmar-seguir')));
      await t.pumpAndSettle();
      expect(s.cliente.cuantas('revocar'), 0);
      expect(find.text('Compartiendo con Beto'), findsOneWidget);
    });

    testWidgets('sin conexión: lo dice sin suponer nada y Reintentar vuelve a '
        'preguntar', (t) async {
      m = MundoBici(ahora: miercoles25);
      s = _Servidor(cliente: ClienteParejaFalso(candidatasActuales: [_beto]));
      s.cliente.sinConexion = true;
      await _montarPieza(t, m, s, _tarjetaYFilas());
      expect(find.text(ui.TextosPareja.sinConexion), findsOneWidget);
      expect(find.byKey(_interruptor), findsNothing);
      s.cliente.sinConexion = false;
      await t.tap(find.text(ui.TextosPareja.reintentar));
      await t.pumpAndSettle();
      expect(find.text(ui.TextosPareja.estadoApagado), findsOneWidget);
    });

    testWidgets('un error del servidor sale con su mensaje, nunca con la '
        'excepción cruda', (t) async {
      m = MundoBici(ahora: miercoles25);
      s = _Servidor(cliente: ClienteParejaFalso(candidatasActuales: [_beto]));
      await _montarPieza(t, m, s, _tarjetaYFilas());
      s.cliente.falloSiguiente = const ErrorPareja(
        TipoErrorPareja.parejaInvalida,
        'Esa persona no puede ser tu pareja en Hábitos.',
        codigo: '22023',
      );
      await t.tap(find.byKey(_interruptor));
      await t.pumpAndSettle();
      expect(
        find.text('Esa persona no puede ser tu pareja en Hábitos.'),
        findsOneWidget,
      );
      // Sigue apagado: no se cambió nada.
      expect(find.text(ui.TextosPareja.estadoApagado), findsOneWidget);
    });

    testWidgets('una excepción que no es del modo pareja sale como un mensaje '
        'genérico, sin su texto', (t) async {
      m = MundoBici(ahora: miercoles25);
      s = _Servidor(cliente: _ClienteQueRevienta());
      await _montarPieza(t, m, s, _tarjetaYFilas());
      await t.tap(find.byKey(_interruptor));
      await t.pumpAndSettle();
      expect(find.text(TextosHabitosBici.parejaNoSePudo), findsOneWidget);
      expect(find.textContaining(_marcaDeError), findsNothing);
      expect(find.textContaining('StateError'), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('si el estado revienta, la tarjeta dice que no pudo cargar y '
        'ofrece Reintentar; sin excepción cruda', (t) async {
      m = MundoBici(ahora: miercoles25);
      final c = _ClienteQueRevienta()..revientaElEstado = true;
      s = _Servidor(cliente: c);
      await _montarPieza(t, m, s, _tarjetaYFilas());
      expect(t.takeException(), isNull);
      // Con un estado que revienta, el proveedor falla y la tarjeta lo dice.
      expect(find.byType(ui.TarjetaModoPareja), findsOneWidget);
      expect(find.text(ui.TextosPareja.errorGenerico), findsOneWidget);
      expect(find.text(ui.TextosPareja.reintentar), findsOneWidget);
      expect(find.textContaining(_marcaDeError), findsNothing);
      // Reintentar vuelve a preguntar (sin reintentos automáticos).
      final antes = c.cuantas('estado');
      c.revientaElEstado = false;
      await t.tap(find.text(ui.TextosPareja.reintentar));
      await t.pumpAndSettle();
      expect(c.cuantas('estado'), greaterThan(antes));
      expect(find.text(ui.TextosPareja.estadoApagado), findsOneWidget);
    });

    testWidgets('un toque a la vez: mientras espera al servidor no se acepta '
        'otro', (t) async {
      m = MundoBici(ahora: miercoles25);
      s = _Servidor(cliente: ClienteParejaFalso(candidatasActuales: [_beto]));
      await _montarPieza(t, m, s, _tarjetaYFilas());
      await t.tap(find.byKey(_interruptor));
      await t.tap(find.byKey(_interruptor), warnIfMissed: false);
      await t.pumpAndSettle();
      expect(s.cliente.cuantas('conceder'), 1);
    });
  });

  // ------------------------------------------------------------------------
  group('equipos y roles', () {
    testWidgets('teléfono y tablet personal ven, activan y revocan', (t) async {
      for (final equipo in [
        TipoEquipoAvisos.telefono,
        TipoEquipoAvisos.tabletPersonal,
      ]) {
        m = MundoBici(ahora: miercoles25, equipo: equipo);
        s = _Servidor(cliente: ClienteParejaFalso(candidatasActuales: [_beto]));
        await _montarPieza(t, m, s, _tarjetaYFilas());
        final sw = t.widget<SwitchListTile>(find.byKey(_interruptor));
        expect(sw.onChanged, isNotNull, reason: equipo.name);
        await t.pumpWidget(const SizedBox());
        await m.cerrar();
      }
      m = MundoBici(ahora: miercoles25);
    });

    testWidgets('la laptop ve y revoca, pero no activa: el interruptor explica '
        'que se activa desde el teléfono', (t) async {
      m = MundoBici(ahora: miercoles25, equipo: TipoEquipoAvisos.laptop);
      s = _Servidor(cliente: ClienteParejaFalso(candidatasActuales: [_beto]));
      await _montarPieza(t, m, s, _tarjetaYFilas());
      expect(find.text(ui.TextosPareja.interruptor), findsOneWidget);
      expect(find.text(ui.TextosPareja.soloVerDesdeLaptop), findsOneWidget);
      final sw = t.widget<SwitchListTile>(find.byKey(_interruptor));
      expect(sw.onChanged, isNull);
      await t.tap(find.byKey(_interruptor), warnIfMissed: false);
      await t.pumpAndSettle();
      expect(s.cliente.cuantas('conceder'), 0);
      // No pregunta quiénes pueden ser su pareja: no activa.
      expect(s.cliente.cuantas('candidatas'), 0);
    });

    testWidgets('la laptop con el vínculo activo ve la salida de su pareja y '
        'puede dejar de compartir; no comparte la suya', (t) async {
      m = MundoBici(ahora: miercoles25, equipo: TipoEquipoAvisos.laptop);
      s = _Servidor(cliente: ClienteParejaFalso(estadoActual: _vigente()));
      s.filas = [_filaDeBeto()];
      await _montarPieza(t, m, s, _tarjetaYFilas());
      expect(find.byKey(_filaPareja), findsOneWidget);
      expect(find.byKey(_miFila), findsNothing);
      expect(find.byKey(const ValueKey('bici-compartir-mi-salida')), findsNothing);
      await t.tap(find.byKey(const ValueKey('pareja-dejar')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('pareja-confirmar-dejar')));
      await t.pumpAndSettle();
      expect(s.cliente.llamadas, contains('revocar'));
      expect(find.byKey(_filaPareja), findsNothing);
    });

    testWidgets('la tablet pública no ve nada: ni la tarjeta ni las filas, y '
        'ni siquiera consulta', (t) async {
      m = MundoBici(ahora: miercoles25, equipo: TipoEquipoAvisos.tabletPublica);
      s = _Servidor(cliente: ClienteParejaFalso(estadoActual: _vigente()));
      s.filas = [_filaDeBeto()];
      await _montarPieza(t, m, s, _tarjetaYFilas());
      expect(find.byType(ui.TarjetaModoPareja), findsNothing);
      expect(find.text(ui.TextosPareja.interruptor), findsNothing);
      expect(find.byKey(_filaPareja), findsNothing);
      expect(find.byKey(_miFila), findsNothing);
      expect(s.cliente.llamadas, isEmpty);
      expect(s.lecturas, 0);
    });

    for (final (nombre, rol, maestra) in [
      ('un cuidador', Rol.cuidador, false),
      ('la cuenta de Hogar', Rol.casa, false),
      ('la cuenta maestra', Rol.dueno, true),
    ]) {
      testWidgets('$nombre no ve nada del modo pareja ni consulta', (t) async {
        m = MundoBici(ahora: miercoles25);
        s = _Servidor(cliente: ClienteParejaFalso(estadoActual: _vigente()));
        s.filas = [_filaDeBeto()];
        await _montarPieza(t, m, s, _tarjetaYFilas(), rol: rol, esMaestra: maestra);
        expect(find.byType(ui.TarjetaModoPareja), findsNothing);
        expect(find.byKey(_filaPareja), findsNothing);
        expect(s.cliente.llamadas, isEmpty);
      });
    }
  });

  // ------------------------------------------------------------------------
  group('las filas de salida (Planear y entrada): solo con el modo activo', () {
    testWidgets('modo apagado: ninguna fila y ni siquiera se lee la salida de '
        'la pareja', (t) async {
      m = MundoBici(ahora: miercoles25);
      s = _Servidor(cliente: ClienteParejaFalso(candidatasActuales: [_beto]));
      s.filas = [_filaDeBeto()];
      await m.listaParaSalir();
      await montarBici(
        t,
        m,
        DestinoBici.planear,
        tamano: const Size(420, 4200),
        extras: _extras(m, s),
      );
      expect(find.byKey(_filaPareja), findsNothing);
      expect(find.byKey(_miFila), findsNothing);
      expect(find.byKey(const ValueKey('bici-compartir-mi-salida')), findsNothing);
      expect(s.lecturas, 0);
    });

    testWidgets('modo activo en Planear: «Mi pareja sale el sábado a las 8:00, '
        'unas 4 h», solo lectura, con su nombre', (t) async {
      m = MundoBici(
        ahora: miercoles25,
        puenteDe: puenteParejaBici,
      );
      s = _Servidor(cliente: ClienteParejaFalso(estadoActual: _vigente()));
      s.filas = [_filaDeBeto(), _filaDeBeto(fecha: '2026-12-05')];
      await m.listaParaSalir();
      await montarBici(
        t,
        m,
        DestinoBici.planear,
        tamano: const Size(420, 4200),
        extras: _extras(m, s),
      );
      expect(
        find.text('Mi pareja sale el sábado a las 8:00, unas 4 h'),
        findsOneWidget,
      );
      expect(find.text('Lo comparte Beto'), findsOneWidget);
      // Solo lectura: la fila no tiene botones.
      expect(
        find.descendant(
          of: find.byKey(_filaPareja),
          matching: find.byType(OutlinedButton),
        ),
        findsNothing,
      );
      // Solo la más cercana.
      expect(find.textContaining('5 de diciembre'), findsNothing);
    });

    testWidgets('activo sin salida de la pareja: lo dice sin culpa; sin '
        'conexión con la pareja, también', (t) async {
      m = MundoBici(ahora: miercoles25, puenteDe: puenteParejaBici);
      s = _Servidor(cliente: ClienteParejaFalso(estadoActual: _vigente()));
      s.filas = [];
      await m.listaParaSalir();
      await montarBici(
        t,
        m,
        DestinoBici.planear,
        tamano: const Size(420, 4200),
        extras: _extras(m, s),
      );
      expect(find.text(ui.TextosPareja.sinSalidaDeLaPareja), findsOneWidget);
    });

    testWidgets('«Compartir mi salida del sábado»: un toque, comparte solo el '
        'día, la hora y la duración y la fila lo dice', (t) async {
      m = MundoBici(ahora: miercoles25, puenteDe: puenteParejaBici);
      s = _Servidor(cliente: ClienteParejaFalso(estadoActual: _vigente()));
      await m.listaParaSalir();
      await montarBici(
        t,
        m,
        DestinoBici.planear,
        tamano: const Size(420, 4200),
        extras: _extras(m, s),
      );
      expect(find.text('Tu salida planeada se queda para ti.'), findsOneWidget);
      await t.ensureVisible(find.byKey(const ValueKey('bici-compartir-mi-salida')));
      await t.tap(find.byKey(const ValueKey('bici-compartir-mi-salida')));
      await t.pumpAndSettle();
      expect(find.text(TextosHabitosBici.compartidaOk), findsOneWidget);
      expect(
        find.text(
          ui.FrasesPareja.tuSalida('el sábado', '8:00', 'unas 4 h'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('bici-compartir-mi-salida')), findsNothing);
      final filas = await m.base.select(m.base.biciSalidaCompartida).get();
      expect(filas.single.fecha, '2026-11-28');
      expect(filas.single.inicio, '08:00');
      expect(filas.single.duracionPrevistaMin, 240);
      expect(await _tiposEnCola(m), [TipoColaPareja.salidaCompartida]);
    });

    testWidgets('mi salida «por compartir» (sin señal) lo dice con icono y '
        'palabra', (t) async {
      m = MundoBici(ahora: miercoles25);
      s = _Servidor(cliente: ClienteParejaFalso(estadoActual: _vigente()));
      await _montarPieza(
        t,
        m,
        s,
        _tarjetaYFilas(),
        mas: [
          misSalidasCompartidasProvider.overrideWith(
            (ref) async => [
              SalidaCompartidaMia(
                fecha: _sabado,
                inicioMin: 480,
                duracionMin: 240,
                porCompartir: true,
              ),
            ],
          ),
        ],
      );
      expect(find.text(ui.TextosPareja.porCompartir), findsOneWidget);
      expect(
        find.text(ui.FrasesPareja.tuSalidaPorCompartir('el sábado', '8:00', 'unas 4 h')),
        findsOneWidget,
      );
    });

    testWidgets('la entrada de la bici (B1) también las muestra, y la tablet '
        'pública no', (t) async {
      m = MundoBici(ahora: miercoles25, puenteDe: puenteParejaBici);
      s = _Servidor(cliente: ClienteParejaFalso(estadoActual: _vigente()));
      s.filas = [_filaDeBeto()];
      await m.listaParaSalir();
      await montarBici(
        t,
        m,
        DestinoBici.hoy,
        tamano: const Size(420, 3000),
        extras: _extras(m, s),
      );
      expect(
        find.text('Mi pareja sale el sábado a las 8:00, unas 4 h'),
        findsOneWidget,
      );
      expect(find.byKey(_miFila), findsOneWidget);
      await m.cerrar();

      m = MundoBici(
        ahora: miercoles25,
        equipo: TipoEquipoAvisos.tabletPublica,
        puenteDe: puenteParejaBici,
      );
      s = _Servidor(cliente: ClienteParejaFalso(estadoActual: _vigente()));
      s.filas = [_filaDeBeto()];
      await t.pumpWidget(const SizedBox());
      await montarBici(
        t,
        m,
        DestinoBici.hoy,
        tamano: const Size(420, 3000),
        extras: _extras(m, s),
      );
      expect(find.byKey(_filaPareja), findsNothing);
      expect(find.byKey(_miFila), findsNothing);
      expect(s.cliente.llamadas, isEmpty);
      expect(s.lecturas, 0);
    });

    testWidgets('al abrir la bici se consulta el modo pareja (sin Realtime): '
        'una oferta pendiente se ve en Ajustes', (t) async {
      m = MundoBici(ahora: miercoles25);
      s = _Servidor(
        cliente: ClienteParejaFalso(
          estadoActual: const EstadoPareja(
            vigente: false,
            ofertas: [OfertaPareja(persona: _cris)],
          ),
          candidatasActuales: [_cris],
        ),
      );
      await m.listaParaSalir();
      await montarBici(
        t,
        m,
        DestinoBici.ajustes,
        tamano: const Size(420, 4200),
        extras: _extras(m, s),
      );
      expect(s.cliente.cuantas('estado'), greaterThanOrEqualTo(1));
      expect(
        find.text('Cris te ofrece compartir su salida planeada.'),
        findsOneWidget,
      );
      expect(find.text('Pendiente de servidor'), findsNothing);
    });

    testWidgets('revocar borra lo compartido y las filas desaparecen',
        (t) async {
      m = MundoBici(ahora: miercoles25, puenteDe: puenteParejaBici);
      s = _Servidor(
        cliente: ClienteParejaFalso(
          estadoActual: _vigente(),
          candidatasActuales: [_beto],
        ),
      );
      s.filas = [_filaDeBeto()];
      await m.listaParaSalir();
      final c = await _montarPieza(t, m, s, _tarjetaYFilas());
      // Comparto mi salida cambiando la hora.
      await c.read(servicioBicicletaProvider)!.cambiarHoraSalida(9 * 60);
      await t.pumpAndSettle();
      expect(find.byKey(_miFila), findsOneWidget);
      expect(find.byKey(_filaPareja), findsOneWidget);
      expect(await _filasCompartidasLocales(m), 1);

      await t.tap(find.byKey(const ValueKey('pareja-dejar')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('pareja-confirmar-dejar')));
      await t.pumpAndSettle();

      expect(s.cliente.llamadas, contains('revocar'));
      expect(find.byKey(_miFila), findsNothing);
      expect(find.byKey(_filaPareja), findsNothing);
      expect(find.text(ui.TextosPareja.estadoApagado), findsOneWidget);
      expect(find.text(TextosHabitosBici.parejaRevocada), findsOneWidget);
      // Lo compartido se borró aquí, y lo que esperaba subir también.
      expect(await _filasCompartidasLocales(m), 0);
      expect(await _tiposEnCola(m), isNot(contains(TipoColaPareja.salidaCompartida)));
    });

    testWidgets('revocar sin señal queda en la cola y lo dice', (t) async {
      m = MundoBici(ahora: miercoles25);
      s = _Servidor(
        cliente: ClienteParejaFalso(
          estadoActual: _vigente(),
          candidatasActuales: [_beto],
        ),
      );
      await _montarPieza(t, m, s, _tarjetaYFilas());
      s.cliente.falloSiguiente = const ErrorPareja(
        TipoErrorPareja.sinConexion,
        'Sin conexión. Inténtalo con señal.',
      );
      await t.tap(find.byKey(const ValueKey('pareja-dejar')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('pareja-confirmar-dejar')));
      await t.pumpAndSettle();
      expect(find.text(TextosHabitosBici.parejaRevocadaEnCola), findsOneWidget);
      expect(await _tiposEnCola(m), contains(TipoColaPareja.revocar));
    });
  });

  // ------------------------------------------------------------------------
  group('qué comparte la bici al guardar o cambiar la salida planeada', () {
    late _PuenteEspia esp;
    late ServicioBicicleta serv;

    Future<void> preparar({DateTime? ahora}) async {
      m = MundoBici(ahora: ahora ?? miercoles25);
      esp = _PuenteEspia();
      await m.listaParaSalir();
      serv = m.servicioCon(esp.puente);
    }

    test('cambiar la hora comparte el día, la hora y la duración prevista, '
        'y nada más', () async {
      await preparar();
      await serv.cambiarHoraSalida(9 * 60);
      final plan = await serv.planDe();
      expect(esp.compartidas, hasLength(1));
      expect(esp.compartidas.single.fecha, _sabado);
      expect(esp.compartidas.single.inicioMin, 9 * 60);
      expect(esp.compartidas.single.duracionMin, plan.duracionMin);
    });

    test('«Poner en mi agenda» comparte lo que quedó en la agenda', () async {
      await preparar();
      await m.diaTipo();
      final r = await serv.ponerEnMiAgenda();
      expect(r.sinSenal, isFalse);
      final plan = await serv.planDe();
      expect(esp.compartidas, hasLength(1));
      expect(esp.compartidas.single.fecha, _sabado);
      expect(esp.compartidas.single.inicioMin, plan.inicioMin);
      expect(esp.compartidas.single.duracionMin, plan.duracionMin);
    });

    test('cambiar la duración prevista de Ajustes comparte la duración nueva; '
        'cambiar otra regla, no', () async {
      await preparar();
      final d = await serv.cargar();
      await serv.guardarReglas(d, margenRevisionMin: 90);
      await serv.guardarReglas(d, topeAumentoPct: 20);
      expect(esp.compartidas, isEmpty);
      await serv.guardarReglas(d, duracionPrevistaMin: 300);
      expect(esp.compartidas, hasLength(1));
      expect(esp.compartidas.single.duracionMin, 300);
    });

    test('acortar la salida y deshacerlo comparten la duración que quedó',
        () async {
      await preparar();
      final d = await serv.cargar();
      await serv.guardarReglas(d, duracionPrevistaMin: 600);
      esp.compartidas.clear();
      final plan = await serv.planDe();
      expect(plan.encaje.cabe, isFalse);
      final antes = await serv.acortarSalida(plan);
      expect(esp.compartidas, hasLength(1));
      expect(esp.compartidas.single.duracionMin, lessThan(600));
      expect(esp.compartidas.single.fecha, _sabado);
      await serv.restaurarDuracion(plan.fecha, antes);
      expect(esp.compartidas, hasLength(2));
      expect(esp.compartidas.last.duracionMin, 600);
    });

    test('elegir una ruta comparte, como mucho, la duración: la ruta, su '
        'nombre y su distancia nunca llegan al puente', () async {
      await preparar();
      await m.ubicacion.guardarRuta(
        const RutaLocal(
          id: _idDeRuta,
          nombre: _marcaDeRuta,
          superficie: 'mixta',
          distanciaM: 62400,
          tiempoEstMin: 180,
        ),
      );
      await serv.elegirRuta(_sabado, _idDeRuta);
      expect(esp.compartidas, hasLength(1));
      expect(esp.compartidas.single.fecha, _sabado);
      expect(esp.compartidas.single.duracionMin, 180);
      // El registro del puente solo tiene tres campos: día, hora y duración.
      expect('${esp.compartidas.single}', isNot(contains(_marcaDeRuta)));
      expect('${esp.compartidas.single}', isNot(contains('62400')));
    });

    test('con el modo apagado NO se comparte nada, en ninguna de las acciones '
        'que cambian la salida planeada (caso malo)', () async {
      await preparar();
      esp.comparte = false;
      await m.diaTipo();
      final d = await serv.cargar();
      await serv.cambiarHoraSalida(9 * 60);
      await serv.ponerEnMiAgenda();
      await serv.guardarReglas(d, duracionPrevistaMin: 300);
      await serv.guardarReglas(d, duracionPrevistaMin: 600);
      await serv.acortarSalida(await serv.planDe());
      await serv.restaurarDuracion(_sabado, 240);
      await m.ubicacion.guardarRuta(
        const RutaLocal(id: _idDeRuta, nombre: _marcaDeRuta, tiempoEstMin: 90),
      );
      await serv.elegirRuta(_sabado, _idDeRuta);
      expect(esp.consultas, greaterThan(0));
      expect(esp.compartidas, isEmpty);
      expect(await serv.compartirSalidaPlaneada(), isNull);
      // Lo local sí se guardó.
      expect((await serv.planDe()).inicioMin, isNot(isNull));
    });

    test('sin puente (quien no tiene modo pareja) nada se comparte ni se '
        'rompe', () async {
      m = MundoBici(ahora: miercoles25);
      await m.listaParaSalir();
      final solo = m.servicio;
      await solo.cambiarHoraSalida(9 * 60);
      expect(await solo.compartirSalidaPlaneada(), isNull);
      expect(await m.local.horaSalidaMin(), 9 * 60);
    });

    test('«Hoy no salí» y deshacer retiran lo compartido de ese día', () async {
      await preparar(ahora: sabado28);
      await serv.omitirSalida(MotivoOmision.clima);
      expect(esp.quitadas, [_sabado]);
      await serv.deshacerSalida();
      expect(esp.quitadas, [_sabado, _sabado]);
      // *Salí* no retira ni comparte nada.
      esp.quitadas.clear();
      await serv.marcarSali();
      expect(esp.quitadas, isEmpty);
      expect(esp.compartidas, isEmpty);
    });

    test('si el puente falla, la salida local se guarda igual y no hay '
        'excepción cruda (G6-A1)', () async {
      await preparar();
      for (final falla in [
        () => esp.fallaAlConsultar = StateError('boom $_marcaDeError'),
        () => esp.fallaAlCompartir = StateError('boom $_marcaDeError'),
      ]) {
        esp
          ..fallaAlConsultar = null
          ..fallaAlCompartir = null;
        falla();
        await serv.cambiarHoraSalida(10 * 60);
        expect(await m.local.horaSalidaMin(), 10 * 60);
        await serv.cambiarHoraSalida(9 * 60);
        expect(await m.local.horaSalidaMin(), 9 * 60);
      }
      // También con un error que no es una Exception.
      esp
        ..fallaAlConsultar = null
        ..fallaAlCompartir = ArgumentError('boom $_marcaDeError');
      await serv.cambiarHoraSalida(8 * 60);
      expect(await m.local.horaSalidaMin(), 8 * 60);
      expect(esp.compartidas, isEmpty);
    });

    test('si falla al quitar, «Hoy no salí» queda guardado igual', () async {
      await preparar(ahora: sabado28);
      esp.fallaAlQuitar = StateError('boom $_marcaDeError');
      final r = await serv.omitirSalida(MotivoOmision.otra);
      expect(r.salida.estado, EstadoSalida.omitida);
      expect((await serv.cargar()).salidas.single.estado, EstadoSalida.omitida);
      await serv.deshacerSalida();
      expect((await serv.cargar()).salidas, isEmpty);
    });
  });

  // ------------------------------------------------------------------------
  group('con la plataforma de verdad (puente real, cliente y cola)', () {
    test('sin modo (sin vínculo): no se comparte ni se guarda ni se encola '
        'nada de la salida', () async {
      m = MundoBici(ahora: miercoles25);
      s = _Servidor(); // sin vínculo
      await m.listaParaSalir();
      final c = _contenedor(m, s);
      final serv = c.read(servicioBicicletaProvider)!;
      await serv.cambiarHoraSalida(9 * 60);
      await serv.compartirSalidaPlaneada();
      expect(await _filasCompartidasLocales(m), 0);
      expect(await _tiposEnCola(m), isNot(contains(TipoColaPareja.salidaCompartida)));
      expect(await m.local.horaSalidaMin(), 9 * 60);
    });

    test('con vínculo: se guarda y se encola solo día, hora y duración '
        'prevista (cuatro columnas)', () async {
      m = MundoBici(ahora: miercoles25);
      s = _Servidor(cliente: ClienteParejaFalso(estadoActual: _vigente()));
      await m.listaParaSalir();
      final c = _contenedor(m, s);
      await c.read(servicioBicicletaProvider)!.cambiarHoraSalida(9 * 60 + 30);
      final filas = await m.base.select(m.base.biciSalidaCompartida).get();
      expect(filas.single.fecha, '2026-11-28');
      expect(filas.single.inicio, '09:30');
      expect(filas.single.duracionPrevistaMin, inInclusiveRange(30, 720));
      final r = (await m.cola.registros()).singleWhere(
        (r) => r.tipo == TipoColaPareja.salidaCompartida,
      );
      final carga = jsonDecode(r.carga) as Map;
      expect(
        carga.keys.toSet(),
        columnasQueSeMandanPareja[tablaSalidaCompartida],
      );
      for (final k in carga.keys) {
        expect(claveProhibidaEnSalidaCompartida('$k'), isFalse, reason: '$k');
      }
    });

    test('una cadena marcada en la ruta, el nombre de la ruta, el contacto o la '
        'distancia no llega a nada compartido', () async {
      m = MundoBici(ahora: miercoles25);
      s = _Servidor(cliente: ClienteParejaFalso(estadoActual: _vigente()));
      await m.listaParaSalir();
      await m.ubicacion.guardarRuta(
        const RutaLocal(
          id: _idDeRuta,
          nombre: _marcaDeRuta,
          superficie: 'mixta',
          distanciaM: 62400,
          desnivelM: 880,
          tiempoEstMin: 200,
          enlace: 'https://mapa.ejemplo.test/r/$_marcaDeRuta',
          nota: _marcaDeRuta,
        ),
      );
      await m.ubicacion.guardarContacto(
        const ContactoLocal(
          nombre: _marcaDeContacto,
          telefono: '+52 55 5555 0177',
        ),
      );
      final c = _contenedor(m, s);
      final serv = c.read(servicioBicicletaProvider)!;
      await serv.guardarSalida(
        SalidaCaptura(
          fecha: DateTime.utc(2026, 11, 21),
          inicioMin: 480,
          duracionMin: 240,
          distanciaM: 62400,
          rutaId: _idDeRuta,
        ),
      );
      await serv.elegirRuta(_sabado, _idDeRuta);
      await serv.cambiarHoraSalida(9 * 60);
      await serv.compartirSalidaPlaneada();

      final base = StringBuffer();
      for (final f in await m.base.select(m.base.biciSalidaCompartida).get()) {
        base.writeln(f.toJson());
      }
      final colaCompartida = jsonEncode([
        for (final r in await m.cola.registros())
          if (TipoColaPareja.todos.contains(r.tipo)) r.carga,
      ]);
      final enElServidor = jsonEncode(s.cliente.llamadas);
      final copia = jsonEncode(m.almacen.datos);
      expect(base.toString(), isNotEmpty);
      // Las marcas de hora (milisegundos, 10 o más dígitos) se quitan antes de
      // comparar: un reloj puede contener «880» o «62400» por pura casualidad y
      // eso no es una fuga (falló así en CI con 1796874488000).
      String sinMarcasDeHora(String t) => t.replaceAll(RegExp(r'\d{10,}'), '');
      final baseSinHora = sinMarcasDeHora(base.toString());
      final colaSinHora = sinMarcasDeHora(colaCompartida);
      final servidorSinHora = sinMarcasDeHora(enElServidor);
      for (final marca in [
        _marcaDeRuta,
        _marcaDeContacto,
        _idDeRuta,
        '62400',
        '880',
        '5555 0177',
      ]) {
        expect(baseSinHora, isNot(contains(marca)), reason: 'base: $marca');
        expect(colaSinHora, isNot(contains(marca)), reason: 'cola: $marca');
        expect(servidorSinHora, isNot(contains(marca)),
            reason: 'cliente: $marca');
      }
      // Ni el nombre de la pareja ni nada compartido está en la copia local de la
      // bici (cronómetro, marcas…): solo vive en la base y en la cola.
      for (final marca in ['uid-beto', 'Beto']) {
        expect(copia, isNot(contains(marca)), reason: 'copia: $marca');
      }
      // La duración compartida sí es la de la ruta (lo único que sale de ella).
      expect(
        (await m.base.select(m.base.biciSalidaCompartida).get()).single
            .duracionPrevistaMin,
        200,
      );
    });

    test('«Hoy no salí» retira lo compartido (local y DELETE en la cola)',
        () async {
      m = MundoBici(ahora: sabado28);
      s = _Servidor(cliente: ClienteParejaFalso(estadoActual: _vigente()));
      await m.listaParaSalir();
      final c = _contenedor(m, s);
      final serv = c.read(servicioBicicletaProvider)!;
      await serv.cambiarHoraSalida(9 * 60);
      expect(await _filasCompartidasLocales(m), 1);
      await serv.omitirSalida(MotivoOmision.clima);
      expect(await _filasCompartidasLocales(m), 0);
      expect(
        await _tiposEnCola(m),
        [TipoColaPareja.salidaCompartidaBorrar],
      );
    });

    test('con el modo apagado, «Hoy no salí» y deshacer no encolan ningún '
        'borrado', () async {
      m = MundoBici(ahora: sabado28);
      s = _Servidor();
      await m.listaParaSalir();
      final c = _contenedor(m, s);
      final serv = c.read(servicioBicicletaProvider)!;
      await serv.omitirSalida(MotivoOmision.clima);
      await serv.deshacerSalida();
      expect(await _tiposEnCola(m), isEmpty);
    });

    test('la laptop no comparte, aunque el vínculo esté activo', () async {
      m = MundoBici(ahora: miercoles25, equipo: TipoEquipoAvisos.laptop);
      s = _Servidor(cliente: ClienteParejaFalso(estadoActual: _vigente()));
      await m.listaParaSalir();
      final c = _contenedor(m, s);
      final serv = c.read(servicioBicicletaProvider)!;
      await serv.cambiarHoraSalida(9 * 60);
      expect(await serv.compartirSalidaPlaneada(), isNull);
      expect(await _filasCompartidasLocales(m), 0);
      expect(await _tiposEnCola(m), isEmpty);
      expect(await m.local.horaSalidaMin(), 9 * 60);
    });

    test('la tablet pública no comparte y ni siquiera pregunta al servidor',
        () async {
      m = MundoBici(ahora: miercoles25, equipo: TipoEquipoAvisos.tabletPublica);
      s = _Servidor(cliente: ClienteParejaFalso(estadoActual: _vigente()));
      await m.listaParaSalir();
      final c = _contenedor(m, s);
      final serv = c.read(servicioBicicletaProvider)!;
      await serv.cambiarHoraSalida(9 * 60);
      expect(s.cliente.llamadas, isEmpty);
      expect(await _filasCompartidasLocales(m), 0);
    });

    test('sin conexión con el servidor no se comparte (no se supone nada) y la '
        'salida local queda', () async {
      m = MundoBici(ahora: miercoles25);
      s = _Servidor(cliente: ClienteParejaFalso(estadoActual: _vigente()));
      s.cliente.sinConexion = true;
      await m.listaParaSalir();
      final c = _contenedor(m, s);
      final serv = c.read(servicioBicicletaProvider)!;
      await serv.cambiarHoraSalida(9 * 60);
      expect(await _filasCompartidasLocales(m), 0);
      expect(await m.local.horaSalidaMin(), 9 * 60);
    });

    test('si el servidor revienta con una excepción cruda, la bici sigue y no '
        'la deja salir', () async {
      m = MundoBici(ahora: miercoles25);
      final cliente = _ClienteQueRevienta()..revientaElEstado = true;
      s = _Servidor(cliente: cliente);
      await m.listaParaSalir();
      final c = _contenedor(m, s);
      final serv = c.read(servicioBicicletaProvider)!;
      await serv.cambiarHoraSalida(9 * 60);
      expect(await m.local.horaSalidaMin(), 9 * 60);
      expect(await _filasCompartidasLocales(m), 0);
    });

    test('Hoy y habitos.resumen_hoy no cambian por el modo pareja: el conteo de '
        'la bici es el mismo compartiendo o no', () async {
      m = MundoBici(ahora: sabado28);
      s = _Servidor(cliente: ClienteParejaFalso(estadoActual: _vigente()));
      await m.listaParaSalir();
      final c = _contenedor(m, s);
      final serv = c.read(servicioBicicletaProvider)!;
      final antes = await serv.conteoDeHoy();
      await serv.cambiarHoraSalida(9 * 60);
      expect(await _filasCompartidasLocales(m), 1);
      expect(await serv.conteoDeHoy(), antes);
      final hoy = await serv.hoyBici();
      expect(hoy.momento, MomentoHoyBici.diaDeSalida);
    });
  });

  // ------------------------------------------------------------------------
  group('«Por revisar»: el texto amable para un 55000', () {
    RegistroPendiente registro(String tipo, String? error, {String id = 'r1'}) =>
        RegistroPendiente(
          id: id,
          tipo: tipo,
          carga: '{}',
          creadoEn: DateTime(2026, 12, 8),
          intentos: 1,
          estado: EstadoPendiente.rechazado,
          ultimoError: error,
          personaId: persona,
        );

    Future<void> montarRevisar(
      WidgetTester t,
      List<RegistroPendiente> registros, {
      TipoEquipoAvisos equipo = TipoEquipoAvisos.telefono,
    }) async {
      m = MundoBici(ahora: miercoles25, equipo: equipo);
      s = _Servidor();
      await _montarPieza(
        t,
        m,
        s,
        const PantallaRegistrosAtencion(),
        mas: [
          registrosConAtencionProvider.overrideWith(
            (ref) => Stream.value(registros),
          ),
          explicacionDeRegistroProvider.overrideWithValue(
            explicacionDeRegistroDeHabitos,
          ),
        ],
      );
    }

    testWidgets('un 55000 de la salida compartida muestra «Activa el modo '
        'pareja» y no el motivo en crudo', (t) async {
      await montarRevisar(t, [
        registro(TipoColaPareja.salidaCompartida, motivoFaltaModoPareja),
      ]);
      expect(find.byType(ui.AvisoActivaModoPareja), findsOneWidget);
      expect(
        find.text('Aviso: ${ui.TextosPareja.avisoActivaTitulo}'),
        findsOneWidget,
      );
      expect(find.text(ui.TextosPareja.avisoActivaCuerpo), findsOneWidget);
      // Nada en crudo: ni el tipo de la cola ni el código del servidor.
      expect(find.textContaining('habitos.bici_salida_compartida'), findsNothing);
      expect(find.textContaining('55000'), findsNothing);
      // Los botones de la pantalla siguen allí.
      expect(find.text('Reintentar'), findsOneWidget);
      expect(find.text('Descartar'), findsOneWidget);
    });

    testWidgets('el botón lleva al modo pareja (Ajustes de la bici)', (t) async {
      await montarRevisar(t, [
        registro(TipoColaPareja.salidaCompartida, motivoFaltaModoPareja),
      ]);
      await t.tap(find.byKey(const ValueKey('pareja-ir-al-modo')));
      await t.pumpAndSettle();
      expect(find.text('Ajustes de la bici'), findsOneWidget);
    });

    testWidgets('en la laptop dice que se activa desde el teléfono y no ofrece '
        'el botón', (t) async {
      await montarRevisar(
        t,
        [registro(TipoColaPareja.salidaCompartida, motivoFaltaModoPareja)],
        equipo: TipoEquipoAvisos.laptop,
      );
      expect(find.text(ui.TextosPareja.avisoActivaLaptop), findsOneWidget);
      expect(find.byKey(const ValueKey('pareja-ir-al-modo')), findsNothing);
    });

    testWidgets('otros registros siguen mostrando su motivo: los de otro tipo y '
        'los errores de la app de la salida compartida', (t) async {
      await montarRevisar(t, [
        registro('finanzas.gasto', 'Sin permiso para guardarlo (42501).', id: 'a'),
        registro(
          TipoColaPareja.salidaCompartida,
          'Error de la app: la llave del conflicto de lo compartido no existe '
          'en el servidor (42P10). Avisa a soporte.',
          id: 'b',
        ),
      ]);
      expect(find.byType(ui.AvisoActivaModoPareja), findsNothing);
      expect(find.text('Sin permiso para guardarlo (42501).'), findsOneWidget);
      expect(find.textContaining('42P10'), findsOneWidget);
    });

    test('Hábitos conecta su explicación en las sobrescrituras de la app', () {
      final c = ProviderContainer(overrides: sobrescriturasHabitos);
      addTearDown(c.dispose);
      final explicar = c.read(explicacionDeRegistroProvider);
      expect(
        explicar(
          _ContextoFalso(),
          registro(TipoColaPareja.salidaCompartida, motivoFaltaModoPareja),
        ),
        isA<AvisoPorRevisarPareja>(),
      );
      expect(explicar(_ContextoFalso(), registro('finanzas.gasto', '42501')), isNull);
    });

    test('la plataforma sola (sin Hábitos) no explica nada: muestra lo de '
        'siempre', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final explicar = c.read(explicacionDeRegistroProvider);
      expect(
        esSalidaCompartidaSinConsentimiento(
          registro(TipoColaPareja.salidaCompartida, motivoFaltaModoPareja),
        ),
        isTrue,
      );
      // Por omisión nadie explica.
      expect(
        explicar(_ContextoFalso(), registro('x', 'y')),
        isNull,
      );
    });
  });

  // ------------------------------------------------------------------------
  group('guardias del código', () {
    String codigo(String ruta) => File(ruta)
        .readAsStringSync()
        .split('\n')
        .where((l) => !l.trimLeft().startsWith('//'))
        .join('\n');

    const raiz = 'lib/modulos/habitos/bicicleta';

    test('el puente solo tiene tres entradas: día, hora y duración prevista; no '
        'hay dónde pasar ruta, distancia, bicicleta ni contacto', () {
      final c = codigo('$raiz/casos_uso/puente_pareja_bici.dart');
      expect(
        RegExp(
          r'required DateTime fecha,\s*required int inicioMin,\s*required int duracionMin,',
        ).allMatches(c).length,
        greaterThanOrEqualTo(2),
      );
      for (final prohibida in [
        'ruta',
        'distancia',
        'desnivel',
        'bicicleta',
        'contacto',
        'telefono',
        'nombre',
      ]) {
        expect(c.toLowerCase(), isNot(contains(prohibida)), reason: prohibida);
      }
    });

    test('el servicio solo le pasa al puente el día, la hora y la duración del '
        'plan', () {
      final c = codigo('$raiz/casos_uso/servicio_bicicleta.dart');
      final llamadas = RegExp(
        r'p\.compartir\(([^)]*)\)',
        dotAll: true,
      ).allMatches(c).toList();
      expect(llamadas, hasLength(1));
      final args = llamadas.single.group(1)!.replaceAll(RegExp(r'\s+'), ' ');
      expect(
        args.trim(),
        'fecha: plan.fecha, inicioMin: plan.inicioMin, duracionMin: plan.duracionMin,',
      );
    });

    test('lo compartido no va a logs, a la copia local de la bici, a la IA ni a '
        'la red por su cuenta', () {
      for (final f in [
        '$raiz/pantallas/pareja_bici.dart',
        '$raiz/casos_uso/puente_pareja_bici.dart',
      ]) {
        final c = codigo(f);
        for (final p in [
          'print(',
          'debugPrint',
          'developer',
          'log(',
          'jsonEncode',
          'CopiaLocalBici',
          'asistente',
          'Asistente',
          'supabase',
          'package:http',
        ]) {
          expect(c, isNot(contains(p)), reason: '$f → $p');
        }
      }
      expect(
        codigo('$raiz/casos_uso/copia_local_bici.dart').toLowerCase(),
        isNot(contains('pareja')),
      );
    });

    test('el pubspec y el manifiesto siguen sin GPS, mapas, contactos ni '
        'permisos nuevos por el modo pareja', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      for (final p in ['geolocator', 'flutter_map', 'contacts', 'share_plus']) {
        expect(pubspec, isNot(contains(p)), reason: p);
      }
    });

    test('la tarjeta, las filas y el aviso usan los componentes del diseño y '
        'los textos fijos, sin colores propios', () {
      final c = codigo('$raiz/pantallas/pareja_bici.dart');
      expect(c, isNot(contains('Color(0x')));
      expect(c, isNot(contains('Colors.')));
    });

    test('los textos nuevos no culpan ni llevan signos de exclamación', () {
      for (final t in [
        TextosHabitosBici.parejaPidioAceptar,
        TextosHabitosBici.parejaYaCompartes,
        TextosHabitosBici.parejaRechazada,
        TextosHabitosBici.parejaRevocada,
        TextosHabitosBici.parejaRevocadaEnCola,
        TextosHabitosBici.parejaNoSePudo,
        TextosHabitosBici.compartirMiSalida,
        TextosHabitosBici.compartidaOk,
        TextosHabitosBici.compartidaSinSenal,
        TextosHabitosBici.compartidaSinVinculo,
        TextosHabitosBici.compartidaOtroEquipo,
        TextosHabitosBici.compartidaRevocando,
        TextosHabitosBici.compartidaNoSePudo,
      ]) {
        for (final p in ['!', 'fallaste', 'fracaso', 'perdiste', 'culpa']) {
          expect(t.toLowerCase(), isNot(contains(p)), reason: t);
        }
      }
    });

    test('la conversión de fases es la misma de las seis', () {
      expect(FaseModoPareja.values.length, ui.FasePareja.values.length);
      for (final f in FaseModoPareja.values) {
        expect(fasePareja(f).name, f.name);
      }
    });

    test('textoDeDestino dice algo distinto para cada destino', () {
      final textos = {
        for (final d in DestinoDeMiSalida.values) textoDeDestino(d),
        textoDeDestino(null),
      };
      expect(textos, hasLength(DestinoDeMiSalida.values.length + 1));
    });

    test('el mensaje de un error es el del ErrorPareja; cualquier otra cosa, '
        'uno genérico sin su texto', () {
      expect(
        mensajeDeErrorPareja(ErrorPareja.sinSesion),
        ErrorPareja.sinSesion.mensaje,
      );
      expect(
        mensajeDeErrorPareja(StateError(_marcaDeError)),
        TextosHabitosBici.parejaNoSePudo,
      );
    });
  });
}

class _ContextoFalso extends Fake implements BuildContext {}
