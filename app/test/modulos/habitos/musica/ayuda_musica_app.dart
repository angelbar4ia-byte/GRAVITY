/// Ayuda para las pruebas de las pantallas y los casos de uso de **Música**
/// (Fase 8, M5): base local en memoria, cola que solo guarda, un abridor de
/// enlaces espía y un repositorio espía. Todos los datos son inventados.
library;

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:gravity/app/dispositivo.dart' show tipoDispositivoProvider;
import 'package:gravity/app/musica/proveedores_musica.dart';
import 'package:gravity/app/musica/rutas_musica.dart';
import 'package:gravity/diseno/musica/musica.dart' show TamanoBotonMusica;
import 'package:gravity/modulos/habitos/musica/pantallas_musica.dart';
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/cola/cola_sin_conexion.dart';
import 'package:gravity/nucleo/conectividad/conectividad.dart'
    show FuenteConectividadFalsa, fuenteConectividadProvider;
import 'package:gravity/nucleo/contratos/dispositivo.dart';
import 'package:gravity/nucleo/musica/repositorio_musica.dart';
import 'package:gravity/nucleo/sesion/proveedores_sesion.dart';
import 'package:gravity/nucleo/sesion/servicio_sesion_falso.dart';

const persona = 'uid-ana';

// Enlaces inventados de servicios de música permitidos.
const spotify = 'https://open.spotify.com/playlist/abc123';
const amazon = 'https://music.amazon.com/playlists/B0EJEMPLO';
const youtubeMusic = 'https://music.youtube.com/playlist?list=PLejemplo';

// Enlaces que NO son listas de música.
const googleMaps = 'https://www.google.com/maps/@19.4326,-99.1332,15z';
const strava = 'https://www.strava.com/routes/123456';
const osm = 'https://www.openstreetmap.org/#map=15/19.4326/-99.1332';

/// Una cola cuyo enviador no envía nada: solo guarda.
class EnviadorMudo implements Enviador {
  @override
  Future<ResultadoEnvio> enviar(PeticionEnvio peticion) async =>
      ResultadoEnvio.sinSesion;
}

/// Cuenta lo que se abrió con otra app (o falla, o lanza).
class AbridorEspia implements AbridorDeEnlaces {
  AbridorEspia({this.puede = true, this.lanza = false});

  bool puede;
  bool lanza;
  final List<Uri> abiertos = [];

  @override
  Future<bool> abrir(Uri uri) async {
    abiertos.add(uri);
    if (lanza) throw StateError('el sistema falló');
    return puede;
  }
}

/// Todo en memoria para una persona.
class MundoMusica {
  MundoMusica({this.quien = persona, DateTime? ahora})
    : ahoraActual = ahora ?? DateTime.utc(2026, 12, 8, 15) {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    base = BaseLocal.enMemoria();
    cola = ColaSinConexion(
      base: base,
      enviador: EnviadorMudo(),
      reloj: () => ahoraActual,
    );
    repo = RepositorioMusicaLocal(
      base,
      persona: quien,
      cola: cola,
      reloj: () => ahoraActual,
    );
  }

  final String quien;
  DateTime ahoraActual;
  late final BaseLocal base;
  late final ColaSinConexion cola;
  late final RepositorioMusicaLocal repo;
  final abridor = AbridorEspia();

  /// Cuántas veces se pidió bajar del servidor (la pantalla lo hace al abrirse).
  int bajadas = 0;

  Future<ListaDeMusica> lista(
    String nombre,
    String enlace,
    List<ActividadDeMusica> actividades,
  ) => repo.guardar(nombre: nombre, enlace: enlace, actividades: actividades);

  /// Cuántos registros hay en la cola de salida.
  Future<int> enCola() async => (await cola.registros()).length;

  Future<void> cerrar() async {
    await repo.cerrar();
    await cola.cerrar();
    await base.close();
  }

  /// Lo que se sobrescribe para que haya música: acceso, repositorio, abridor,
  /// red y la bajada del servidor.
  List<Override> overrides({
    AccesoMusica acceso = AccesoMusica.si,
    bool hayRed = true,
    RepositorioMusica? repositorio,
    bool conPantallas = true,
  }) => [
    servicioSesionProvider.overrideWithValue(ServicioSesionFalso()),
    tipoDispositivoProvider.overrideWithValue(TipoDispositivo.telefono),
    accesoMusicaProvider.overrideWithValue(acceso),
    repositorioMusicaProvider.overrideWithValue(
      repositorio ??
          (acceso.puedeUsar ? repo : const RepositorioMusicaNulo()),
    ),
    abridorDeEnlacesProvider.overrideWithValue(abridor),
    fuenteConectividadProvider.overrideWithValue(
      FuenteConectividadFalsa(hayRed: hayRed),
    ),
    bajarMusicaProvider.overrideWithValue(() async {
      bajadas++;
      return 0;
    }),
    if (conPantallas) pantallaMusicaProvider.overrideWithValue(pantallaDeMusica),
  ];
}

/// Lo que registró el montaje.
class Montaje {
  Montaje(this.router, this.portapapeles, this.visitadas);

  final GoRouter router;

  /// Lo que se copió al portapapeles, en orden.
  final List<String> portapapeles;

  /// Las ubicaciones a las que navegó la pantalla (con `go` o `push`), en orden.
  final List<String> visitadas;

  String get ubicacion => visitadas.last;
}

/// Monta las rutas reales de Música (las de `rutasMusica`) con un origen
/// `/origen` donde se pone [origen] (un botón de otro módulo, por ejemplo).
Future<Montaje> montarMusica(
  WidgetTester t,
  MundoMusica m, {
  String inicial = '/habitos/musica',
  Widget? origen,
  Size tamano = const Size(400, 1200),
  double letra = 1.0,
  List<Override> extras = const [],
  List<Override>? reemplazo,
}) async {
  t.view.physicalSize = tamano;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final copiado = <String>[];
  t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (llamada) async {
      if (llamada.method == 'Clipboard.setData') {
        copiado.add((llamada.arguments as Map)['text'] as String);
      }
      return null;
    },
  );
  addTearDown(
    () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  final visitadas = <String>[];
  final router = GoRouter(
    initialLocation: inicial,
    redirect: (_, estado) {
      visitadas.add(estado.uri.toString());
      return null;
    },
    routes: [
      GoRoute(
        path: '/habitos',
        builder: (_, _) => const Scaffold(body: Text('Hábitos')),
        routes: rutasMusica(),
      ),
      GoRoute(
        path: '/origen',
        builder: (_, _) => Scaffold(body: origen ?? const Text('Origen')),
      ),
      GoRoute(
        path: '/ajustes',
        builder: (_, _) => const Scaffold(body: Text('Ajustes')),
      ),
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(body: Text('Inicio')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await t.pumpWidget(
    ProviderScope(
      overrides: [...(reemplazo ?? m.overrides()), ...extras],
      child: MaterialApp.router(
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(letra)),
          child: child!,
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  return Montaje(router, copiado, visitadas);
}

/// Un origen con el botón «Música» de [actividad] (para probarlo solo).
Widget origenConBoton(
  ActividadDeMusica actividad, {
  TamanoBotonMusica tamano = TamanoBotonMusica.compacto,
}) => Padding(
  padding: const EdgeInsets.all(16),
  child: Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Text('Origen'),
      BotonMusicaPara(actividad: actividad, tamano: tamano),
    ],
  ),
);

/// Un repositorio que **anota** cada llamada y no hace nada: para probar que
/// donde no hay música no se consulta nada y que abrir no escribe.
class RepositorioEspia implements RepositorioMusica {
  RepositorioEspia({this.esDisponible = true, this.listasFijas = const []});

  final bool esDisponible;
  final List<ListaDeMusica> listasFijas;
  final List<String> llamadas = [];

  @override
  bool get disponible => esDisponible;

  @override
  Stream<void> get cambios {
    llamadas.add('cambios');
    return const Stream<void>.empty();
  }

  @override
  Future<List<ListaDeMusica>> listas({ActividadDeMusica? actividad}) async {
    llamadas.add('listas');
    return listasFijas;
  }

  @override
  Future<ListaDeMusica?> sugerida(ActividadDeMusica actividad) async {
    llamadas.add('sugerida');
    return null;
  }

  @override
  Future<ListaDeMusica> guardar({
    String? id,
    required String nombre,
    required String enlace,
    required List<ActividadDeMusica> actividades,
  }) async {
    llamadas.add('guardar');
    throw StateError('no se esperaba guardar');
  }

  @override
  Future<ListaDeMusica> restaurar(ListaDeMusica lista) async {
    llamadas.add('restaurar');
    return lista;
  }

  @override
  Future<void> quitar(String id) async => llamadas.add('quitar');

  @override
  Future<void> ponerPrimero(
    String id, {
    required ActividadDeMusica actividad,
  }) async => llamadas.add('ponerPrimero');
}

/// Desplaza [buscado] hasta verse y lo toca (los formularios son largos).
Future<void> tocar(WidgetTester t, Finder buscado) async {
  await t.ensureVisible(buscado);
  await t.pumpAndSettle();
  await t.tap(buscado);
  await t.pumpAndSettle();
}
