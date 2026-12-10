/// Ayuda para las pruebas de los casos de uso y las pantallas de «Bicicleta»
/// (B5): todo en memoria, reloj fijo y un abridor de enlaces espía. Todos los
/// datos son inventados.
library;

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:gravity/app/avisos/con_avisos.dart'
    show tipoEquipoAvisosProvider;
import 'package:gravity/app/bicicleta/acceso_bicicleta.dart';
import 'package:gravity/app/bicicleta/proteger_ubicacion.dart';
import 'package:gravity/app/bicicleta/proveedores_bicicleta.dart'
    show abridorDeEnlacesProvider, ubicacionLocalProvider;
import 'package:gravity/app/dispositivo.dart' show tipoDispositivoProvider;
import 'package:gravity/app/gimnasio/proveedores_gimnasio.dart'
    show personaEnPantallaProvider;
import 'package:gravity/diseno/proveedores.dart' show RelojFijo, relojProvider;
import 'package:gravity/modulos/habitos/bicicleta/casos_uso/copia_local_bici.dart';
import 'package:gravity/modulos/habitos/bicicleta/casos_uso/puente_pareja_bici.dart';
import 'package:gravity/modulos/habitos/bicicleta/casos_uso/servicio_bicicleta.dart';
import 'package:gravity/modulos/habitos/bicicleta/datos/lector_bici.dart';
import 'package:gravity/modulos/habitos/bicicleta/estado/proveedores_bici.dart'
    show servicioBicicletaProvider;
import 'package:gravity/modulos/habitos/bicicleta/pantallas_bicicleta.dart';
import 'package:gravity/modulos/habitos/datos/modelos.dart';
import 'package:gravity/modulos/habitos/datos/modelos_agenda.dart';
import 'package:gravity/modulos/habitos/datos/repositorio.dart';
import 'package:gravity/modulos/habitos/datos/repositorio_agenda.dart';
import 'package:gravity/modulos/habitos/estado/proveedores.dart'
    show repositorioAgendaProvider, repositorioHabitosProvider;
import 'package:gravity/modulos/habitos/gimnasio/casos_uso/modo_foco.dart';
import 'package:gravity/modulos/habitos/gimnasio/estado/proveedores_gimnasio.dart'
    show servicioGimnasioProvider;
import 'package:gravity/nucleo/avisos/repositorio_avisos.dart'
    show TipoEquipoAvisos;
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/bici/enlaces_externos.dart';
import 'package:gravity/nucleo/bici/ids_bici.dart';
import 'package:gravity/nucleo/bici/ubicacion_local.dart';
import 'package:gravity/nucleo/cola/cola_sin_conexion.dart';
import 'package:gravity/nucleo/contratos/dispositivo.dart';
import 'package:gravity/nucleo/seguridad/almacen_seguro.dart';
import 'package:gravity/nucleo/seguridad/proveedores_seguridad.dart'
    show almacenSeguroProvider;
import 'package:gravity/nucleo/sensibles/llaves_habitos.dart';
import 'package:gravity/nucleo/sensibles/sobres.dart';
import 'package:gravity/nucleo/sensibles/subida_diferida.dart';
import 'package:gravity/nucleo/sesion/proveedores_sesion.dart';
import 'package:gravity/nucleo/sesion/servicio_sesion_falso.dart';
import 'package:gravity/nucleo/bici/repositorio_bici.dart';
import 'package:habitos_dominio/habitos_dominio.dart'
    show ActividadMusica, AppMusica, ListaMusica;

const persona = 'uid-ana';

/// Miércoles 25 de noviembre de 2026, 10:00 (un día sin bicicleta).
final miercoles25 = DateTime(2026, 11, 25, 10);

/// Viernes 27 de noviembre de 2026, 19:45 (la víspera).
final viernes27 = DateTime(2026, 11, 27, 19, 45);

/// Sábado 28 de noviembre de 2026, 7:30 (antes de salir).
final sabado28 = DateTime(2026, 11, 28, 7, 30);

/// Un enviador que no envía nada (la cola solo guarda).
class EnviadorMudo implements Enviador {
  @override
  Future<ResultadoEnvio> enviar(PeticionEnvio peticion) async =>
      ResultadoEnvio.sinSesion;
}

/// Una agenda que no se puede leer ni escribir: sin señal.
class AgendaSinSenal extends RepositorioAgendaEnMemoria {
  @override
  Future<List<BloqueHab>> bloques() async => throw Exception('sin señal');

  @override
  Future<AjustesHab> ajustes() async => throw Exception('sin señal');

  @override
  Future<void> guardarBloque(BloqueHab b) async =>
      throw Exception('sin señal');
}

/// Registros de Hábitos que no se pueden escribir: sin señal.
class RegistrosSinSenal extends RepositorioHabitosEnMemoria {
  @override
  Future<void> guardarRegistro(RegistroHab r) async =>
      throw Exception('sin señal');

  @override
  Future<void> guardarObjetivo(ObjetivoHab o) async =>
      throw Exception('sin señal');

  @override
  Future<List<ObjetivoHab>> objetivos() async => throw Exception('sin señal');
}

/// Cuenta lo que se abrió con otra app.
class AbridorEspia implements AbridorDeEnlaces {
  AbridorEspia({this.puede = true});

  final bool puede;
  final List<Uri> abiertos = [];

  @override
  Future<bool> abrir(Uri uri) async {
    abiertos.add(uri);
    return puede;
  }
}

/// Todo en memoria: base local con cola, agenda, registros de Hábitos, almacén
/// seguro y las rutas y el contacto de este equipo.
class MundoBici {
  MundoBici({
    DateTime? ahora,
    this.equipo = TipoEquipoAvisos.telefono,
    ModoFocoActivo? foco,
    RepositorioAgenda? agendaPropia,
    RepositorioHabitos? registrosPropios,
    this.lector = const LectorBiciNulo(),
    String? quien,
    this.puenteDe,
  }) : quien = quien ?? persona,
       ahoraActual = ahora ?? sabado28,
       foco = foco ?? const SinModoFoco() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    base = BaseLocal.enMemoria();
    cola = ColaSinConexion(
      base: base,
      enviador: EnviadorMudo(),
      reloj: () => ahoraActual,
    );
    repo = RepositorioBici(base, cola: cola, reloj: () => ahoraActual);
    agenda = agendaPropia ?? RepositorioAgendaEnMemoria();
    registros = registrosPropios ?? RepositorioHabitosEnMemoria();
    almacen = AlmacenSeguroEnMemoria();
    ubicacion = UbicacionLocal(
      llaves: LlavesHabitos(almacen),
      sobres: AlmacenDeSobres(almacen),
      modos: ModosLocales(almacen),
      persona: this.quien,
      equipoLaAdmite: () => equipoAdmiteUbicacion(equipo),
      ahora: () => ahoraActual.toUtc(),
    );
    local = CopiaLocalBici(almacen, this.quien);
  }

  DateTime ahoraActual;
  final TipoEquipoAvisos equipo;
  final ModoFocoActivo foco;
  final LectorBici lector;
  /// La persona de la que es todo esto.
  final String quien;

  /// El puente al modo pareja (D31) con el que se arma el servicio: por omisión,
  /// ninguno (nada se comparte). Las pruebas del modo pareja le dan uno espía o
  /// el de verdad (`puenteParejaBici`, que usa los proveedores de la plataforma).
  final PuenteParejaBici? Function(Ref ref)? puenteDe;
  late final BaseLocal base;
  late final ColaSinConexion cola;
  late final RepositorioBici repo;
  late final RepositorioAgenda agenda;
  late final RepositorioHabitos registros;
  late final AlmacenSeguroEnMemoria almacen;
  late final UbicacionLocal ubicacion;
  late final CopiaLocalBici local;

  /// Cuántas veces se pidió reprogramar los avisos.
  int reprogramaciones = 0;

  ServicioBicicleta get servicio => servicioCon(null);

  /// El servicio con [pareja] como puente al modo pareja.
  ServicioBicicleta servicioCon(PuenteParejaBici? pareja) => ServicioBicicleta(
    repo: repo,
    persona: quien,
    agenda: agenda,
    registros: registros,
    local: local,
    ubicacion: equipoAdmiteUbicacion(equipo) ? ubicacion : null,
    cola: cola,
    base: base,
    lector: lector,
    reprogramar: () async => reprogramaciones++,
    equipo: equipo,
    pareja: pareja,
    foco: () async => foco,
    ahora: () => ahoraActual,
  );

  Future<void> cerrar() async {
    await cola.cerrar();
    await base.close();
  }

  /// La persona ya tocó «Entendido» y tiene su bicicleta (350 km, ejemplo).
  Future<void> listaParaSalir({int odometroM = 350000}) async {
    final s = servicio;
    await s.aceptarAviso();
    await s.crearBicicleta(nombre: 'Mi bici (ejemplo)', odometroInicialM: odometroM);
    reprogramaciones = 0;
  }

  /// Deja una lista de música de la bicicleta ya hecha (como si la hubiera creado
  /// el módulo Música). La bicicleta no crea listas (decisión del dueño,
  /// 11/dic/2026); esto solo **siembra** el dato directo en el repositorio, que
  /// aplica las mismas reglas del servidor (rechaza enlaces que no son de música).
  Future<void> sembrarLista({
    required String nombre,
    required String enlace,
    int orden = 1,
  }) => repo.guardarListaMusica(
    quien,
    ListaMusica(
      id: IdsBici.listaMusica(),
      nombre: nombre.trim(),
      actividad: ActividadMusica.bicicleta,
      app: AppMusica.otra,
      enlace: enlace.trim(),
      orden: orden,
    ),
  );

  /// El día tipo del diseño: trabajo de 9:00 a 18:00 de lunes a viernes.
  Future<void> diaTipo() async {
    await agenda.guardarBloque(
      BloqueHab(
        id: 'trabajo',
        titulo: 'Trabajo',
        area: 'laboral',
        tipo: 'trabajo',
        inicioMin: 9 * 60,
        duracionMin: 9 * 60,
        dias: 31,
        desde: DateTime.utc(2026, 11, 1),
        modificadoEn: DateTime.utc(2026, 11, 1),
      ),
    );
  }
}

// ------------------------------------------------------------- pantallas

class Montaje {
  Montaje({required this.rutas, required this.abridor});

  /// Las ubicaciones a las que navegó la pantalla, en orden.
  final List<String> rutas;
  final AbridorEspia abridor;
}

Future<Montaje> montarBici(
  WidgetTester t,
  MundoBici m,
  DestinoBici destino, {
  Size tamano = const Size(400, 1400),
  List<Override> extras = const [],
  AbridorEspia? abridor,
  Widget Function(Widget)? alrededor,
}) async {
  t.view.physicalSize = tamano;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final rutas = <String>[];
  final espia = abridor ?? AbridorEspia();
  final router = GoRouter(
    initialLocation: destino.ruta,
    routes: [
      for (final d in DestinoBici.values)
        GoRoute(
          path: d.ruta,
          builder: (_, estado) {
            rutas.add(estado.uri.toString());
            return ProtegerUbicacion(
              destino: d,
              child: pantallaDeBicicleta(d),
            );
          },
        ),
      GoRoute(
        path: '/ajustes',
        builder: (_, _) => const Scaffold(body: Text('Ajustes')),
      ),
      GoRoute(
        path: '/habitos',
        builder: (_, _) => const Scaffold(body: Text('Hábitos')),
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
      overrides: [
        servicioSesionProvider.overrideWithValue(ServicioSesionFalso()),
        tipoDispositivoProvider.overrideWithValue(
          m.equipo == TipoEquipoAvisos.laptop
              ? TipoDispositivo.laptop
              : TipoDispositivo.telefono,
        ),
        tipoEquipoAvisosProvider.overrideWithValue(m.equipo),
        personaEnPantallaProvider.overrideWithValue(persona),
        repositorioAgendaProvider.overrideWithValue(m.agenda),
        repositorioHabitosProvider.overrideWithValue(m.registros),
        relojProvider.overrideWithValue(RelojFijo(m.ahoraActual)),
        servicioBicicletaProvider.overrideWith(
          (ref) => m.servicioCon(m.puenteDe?.call(ref)),
        ),
        ubicacionLocalProvider.overrideWithValue(m.ubicacion),
        abridorDeEnlacesProvider.overrideWithValue(espia),
        almacenSeguroProvider.overrideWithValue(m.almacen),
        servicioGimnasioProvider.overrideWithValue(null),
        ...extras,
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await t.pumpAndSettle();
  return Montaje(rutas: rutas, abridor: espia);
}
