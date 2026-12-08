// Quién ve la música y en qué equipo (CA-M-20, PM-09) y lo que se entrega a los
// demás módulos (PM-06, C-M7):
//
// - dueño, coadministrador y familiar la ven; cuidador, Hogar y la cuenta
//   maestra, no;
// - teléfono, laptop y tablet personal sí; la TABLET PÚBLICA NO, ni con nombre y
//   PIN: no se consulta nada ni se muestra;
// - un cuidador (o la tablet pública) que abre /habitos/musica es redirigido;
// - el contrato neutral: el proveedor da el repositorio de quien está en pantalla,
//   la lista sugerida de una actividad (sin caer en otra) y «abrir» con un toque.
import 'dart:async';

import 'package:drift/drift.dart'
    show
        ApplyInterceptor,
        DatabaseConnection,
        QueryExecutor,
        QueryInterceptor;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:gravity/app/avisos/con_avisos.dart' show tipoEquipoAvisosProvider;
import 'package:gravity/app/bicicleta/proveedores_bicicleta.dart' as de_bici;
import 'package:gravity/app/musica/acceso_musica.dart';
import 'package:gravity/app/musica/proveedores_musica.dart';
import 'package:gravity/app/musica/rutas_musica.dart';
import 'package:gravity/app/navegacion.dart';
import 'package:gravity/app/sesion_efectiva.dart';
import 'package:gravity/nucleo/avisos/repositorio_avisos.dart' show TipoEquipoAvisos;
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/cola/cola_sin_conexion.dart';
import 'package:gravity/nucleo/cola/proveedores_cola.dart';
import 'package:gravity/nucleo/contratos/dispositivo.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/contratos/rutas.dart';
import 'package:gravity/nucleo/musica/repositorio_musica.dart';
import 'package:gravity/nucleo/sesion/sesion.dart';

const spotify = 'https://open.spotify.com/playlist/abc123';

/// Cuenta lo que le piden a la base: la música no debe tocarla donde no hay.
class _Espia extends QueryInterceptor {
  final sentencias = <String>[];

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor ejecutor,
    String sentencia,
    List<Object?> args,
  ) {
    sentencias.add(sentencia);
    return ejecutor.runSelect(sentencia, args);
  }

  @override
  Future<int> runInsert(QueryExecutor e, String s, List<Object?> a) {
    sentencias.add(s);
    return e.runInsert(s, a);
  }

  @override
  Future<int> runUpdate(QueryExecutor e, String s, List<Object?> a) {
    sentencias.add(s);
    return e.runUpdate(s, a);
  }

  @override
  Future<int> runDelete(QueryExecutor e, String s, List<Object?> a) {
    sentencias.add(s);
    return e.runDelete(s, a);
  }

  @override
  Future<void> runCustom(QueryExecutor e, String s, List<Object?> a) {
    sentencias.add(s);
    return e.runCustom(s, a);
  }

  int get deMusica =>
      sentencias.where((s) => s.toLowerCase().contains('musica_listas')).length;
}

class _AbridorEspia implements AbridorDeEnlaces {
  _AbridorEspia({this.resultado = true, this.lanza = false});
  final bool resultado;
  final bool lanza;
  final abiertos = <Uri>[];

  @override
  Future<bool> abrir(Uri uri) async {
    abiertos.add(uri);
    if (lanza) throw StateError('el sistema falló');
    return resultado;
  }
}

Sesion sesion(Rol rol, {String id = 'uid-ana', bool maestra = false}) => Sesion(
  persona: Persona(id: id, nombre: 'Ana (ejemplo)'),
  rol: rol,
  esMaestra: maestra,
);

void main() {
  group('acceso por rol y por equipo (puro)', () {
    const conHabitos = [Rol.dueno, Rol.coadministrador, Rol.familiar];
    const sinHabitos = [Rol.cuidador, Rol.casa];

    test('dueño, coadministrador y familiar la ven en teléfono, laptop y tablet personal', () {
      for (final rol in conHabitos) {
        for (final eq in [
          TipoEquipoAvisos.telefono,
          TipoEquipoAvisos.laptop,
          TipoEquipoAvisos.tabletPersonal,
        ]) {
          final a = AccesoMusica.de(rol: rol, esMaestra: false, equipo: eq);
          expect(a.puedeUsar, isTrue, reason: '$rol $eq');
          expect(a.motivo, isNull);
        }
      }
    });

    test('caso malo: la tablet pública no tiene música, con ningún rol', () {
      for (final rol in Rol.values) {
        final a = AccesoMusica.de(
          rol: rol,
          esMaestra: false,
          equipo: TipoEquipoAvisos.tabletPublica,
        );
        expect(a.puedeUsar, isFalse, reason: '$rol');
      }
      expect(musicaDisponibleEn(TipoEquipoAvisos.tabletPublica), isFalse);
      expect(musicaDisponibleEn(TipoEquipoAvisos.tabletPersonal), isTrue);
    });

    test('cuidador, Hogar, la cuenta maestra y nadie en sesión no la ven', () {
      for (final eq in TipoEquipoAvisos.values) {
        for (final rol in sinHabitos) {
          expect(
            AccesoMusica.de(rol: rol, esMaestra: false, equipo: eq).puedeUsar,
            isFalse,
            reason: '$rol $eq',
          );
        }
        expect(
          AccesoMusica.de(rol: Rol.dueno, esMaestra: true, equipo: eq).puedeUsar,
          isFalse,
          reason: 'maestra $eq',
        );
        expect(
          AccesoMusica.de(rol: null, esMaestra: false, equipo: eq).motivo,
          'sin_sesion',
        );
      }
    });

    test('el motivo dice por qué no', () {
      expect(
        AccesoMusica.de(rol: Rol.cuidador, esMaestra: false, equipo: TipoEquipoAvisos.telefono).motivo,
        'sin_habitos',
      );
      expect(
        AccesoMusica.de(rol: Rol.dueno, esMaestra: false, equipo: TipoEquipoAvisos.tabletPublica).motivo,
        'tablet_publica',
      );
    });
  });

  group('rutas y redirecciones', () {
    test('los destinos y los enlaces con la actividad preseleccionada', () {
      expect(RutasMusica.lista, '/habitos/musica');
      expect(RutasMusica.agregar, '/habitos/musica/agregar');
      expect(RutasMusica.ajustes, '/habitos/musica/ajustes');
      expect(RutasMusica.listaDe('cocinar'), '/habitos/musica?actividad=cocinar');
      expect(RutasMusica.agregarPara('leer'), '/habitos/musica/agregar?actividad=leer');
      for (final d in DestinoMusica.values) {
        expect(destinoMusicaDeRuta(d.ruta), d);
        expect(destinoMusicaDeRuta('${d.ruta}/'), d);
      }
      expect(destinoMusicaDeRuta('/habitos/bicicleta'), isNull);
      expect(destinoMusicaDeRuta('/habitos/musical'), isNull);
    });

    test('las rutas cuelgan de `musica` con agregar y ajustes', () {
      final r = rutasMusica().single as GoRoute;
      expect(r.path, 'musica');
      expect([for (final s in r.routes) (s as GoRoute).path], ['agregar', 'ajustes']);
    });

    String? ir(
      String ruta,
      Rol? rol, {
      TipoEquipoAvisos? equipo,
      TipoDispositivo dispositivo = TipoDispositivo.telefono,
      bool maestra = false,
      bool enAccion = false,
    }) => calcularRedireccion(
      ubicacion: ruta,
      rol: rol,
      dispositivo: dispositivo,
      esMaestra: maestra,
      enAccionDeTabletCasa: enAccion,
      equipo: equipo,
    );

    test('dueño, coadministrador y familiar entran en teléfono, laptop y tablet personal', () {
      for (final d in DestinoMusica.values) {
        for (final rol in [Rol.dueno, Rol.coadministrador, Rol.familiar]) {
          expect(ir(d.ruta, rol, equipo: TipoEquipoAvisos.telefono), isNull);
          expect(
            ir(d.ruta, rol, equipo: TipoEquipoAvisos.laptop, dispositivo: TipoDispositivo.laptop),
            isNull,
          );
          expect(
            ir(d.ruta, rol, equipo: TipoEquipoAvisos.tabletPersonal, dispositivo: TipoDispositivo.tablet),
            isNull,
          );
        }
      }
    });

    test('caso malo: un cuidador que abre /habitos/musica es redirigido; Hogar y la maestra también', () {
      for (final d in DestinoMusica.values) {
        expect(ir(d.ruta, Rol.cuidador, equipo: TipoEquipoAvisos.telefono), isNotNull);
        expect(ir(d.ruta, Rol.casa, equipo: TipoEquipoAvisos.tabletPublica, dispositivo: TipoDispositivo.tablet), isNotNull);
        expect(ir(d.ruta, Rol.dueno, maestra: true, equipo: TipoEquipoAvisos.telefono), isNotNull);
        expect(ir(d.ruta, null), Rutas.entrar);
      }
    });

    test('la tablet pública vuelve a Hábitos, ni con nombre y PIN', () {
      for (final d in DestinoMusica.values) {
        expect(
          ir(d.ruta, Rol.dueno,
              equipo: TipoEquipoAvisos.tabletPublica,
              dispositivo: TipoDispositivo.tablet),
          Rutas.habitos,
          reason: d.ruta,
        );
        // Alguien entró con su PIN solo para una acción.
        expect(
          ir(d.ruta, Rol.dueno,
              equipo: TipoEquipoAvisos.tabletPublica,
              dispositivo: TipoDispositivo.tablet,
              enAccion: true),
          Rutas.habitos,
        );
        expect(
          ir(d.ruta, Rol.dueno, dispositivo: TipoDispositivo.tablet, enAccion: true),
          Rutas.habitos,
        );
      }
      // Y Hábitos en sí sigue como estaba.
      expect(
        ir(Rutas.habitos, Rol.dueno, equipo: TipoEquipoAvisos.tabletPublica, dispositivo: TipoDispositivo.tablet),
        isNull,
      );
    });
  });

  group('los proveedores', () {
    late _Espia espia;
    late BaseLocal base;
    late ColaSinConexion cola;

    setUp(() {
      espia = _Espia();
      base = BaseLocal(
        DatabaseConnection(NativeDatabase.memory().interceptWith(espia)),
      );
      cola = ColaSinConexion(base: base, enviador: _EnviadorMudo());
    });
    tearDown(() async {
      await cola.cerrar();
      await base.close();
    });

    ProviderContainer contenedor(
      Sesion? s,
      TipoEquipoAvisos equipo, {
      AbridorDeEnlaces? abridor,
    }) {
      final c = ProviderContainer(
        overrides: [
          sesionEfectivaProvider.overrideWithValue(s),
          tipoEquipoAvisosProvider.overrideWithValue(equipo),
          baseLocalProvider.overrideWithValue(base),
          colaSinConexionProvider.overrideWithValue(cola),
          if (abridor != null) abridorDeEnlacesProvider.overrideWithValue(abridor),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('la tablet pública, con alguien que entró con su PIN: repositorio nulo y NADA se consulta', () async {
      // Abre la base y limpia lo de la creación.
      await base.customSelect('select 1').get();
      espia.sentencias.clear();
      final c = contenedor(sesion(Rol.dueno), TipoEquipoAvisos.tabletPublica);
      expect(c.read(accesoMusicaProvider).puedeUsar, isFalse);
      expect(c.read(musicaDisponibleProvider), isFalse);
      final repo = c.read(repositorioMusicaProvider);
      expect(repo, isA<RepositorioMusicaNulo>());
      expect(repo.disponible, isFalse);
      expect(await repo.listas(), isEmpty);
      expect(await repo.sugerida(ActividadDeMusica.cocinar), isNull);
      expect(await c.read(listasMusicaProvider.future), isEmpty);
      expect(await c.read(listaSugeridaMusicaProvider(ActividadDeMusica.cocinar).future), isNull);
      expect(await c.read(bajarMusicaProvider)(), 0);
      expect(espia.deMusica, 0, reason: espia.sentencias.join('\n'));
      // Y no se puede escribir nada.
      await expectLater(
        repo.guardar(nombre: 'x', enlace: spotify, actividades: [ActividadDeMusica.cocinar]),
        throwsA(isA<MusicaNoDisponible>()),
      );
      await expectLater(repo.quitar('x'), throwsA(isA<MusicaNoDisponible>()));
      expect(await cola.registros(), isEmpty);
      expect(espia.deMusica, 0);
    });

    test('cuidador, Hogar, maestra y nadie: nulo y sin consultar', () async {
      await base.customSelect('select 1').get();
      espia.sentencias.clear();
      for (final s in [
        sesion(Rol.cuidador),
        sesion(Rol.casa),
        sesion(Rol.dueno, maestra: true),
        null,
      ]) {
        final c = contenedor(s, TipoEquipoAvisos.telefono);
        expect(c.read(repositorioMusicaProvider), isA<RepositorioMusicaNulo>());
        expect(await c.read(listaSugeridaMusicaProvider(ActividadDeMusica.leer).future), isNull);
      }
      expect(espia.deMusica, 0);
    });

    test('teléfono, laptop y tablet personal: el repositorio es el de la persona', () async {
      for (final eq in [
        TipoEquipoAvisos.telefono,
        TipoEquipoAvisos.laptop,
        TipoEquipoAvisos.tabletPersonal,
      ]) {
        final c = contenedor(sesion(Rol.familiar, id: 'uid-$eq'), eq);
        final repo = c.read(repositorioMusicaProvider);
        expect(repo, isA<RepositorioMusicaLocal>());
        expect(repo.disponible, isTrue);
        expect((repo as RepositorioMusicaLocal).persona, 'uid-$eq');
      }
    });

    test('la sugerida de una actividad se refresca sola al guardar, sin caer en otra', () async {
      final c = contenedor(sesion(Rol.dueno), TipoEquipoAvisos.telefono);
      final cocinar = listaSugeridaMusicaProvider(ActividadDeMusica.cocinar);
      final leer = listaSugeridaMusicaProvider(ActividadDeMusica.leer);
      final sub1 = c.listen(cocinar, (_, _) {});
      final sub2 = c.listen(leer, (_, _) {});
      addTearDown(sub1.close);
      addTearDown(sub2.close);
      expect(await c.read(cocinar.future), isNull);

      final repo = c.read(repositorioMusicaProvider);
      await repo.guardar(
        nombre: 'Solo leer',
        enlace: spotify,
        actividades: [ActividadDeMusica.leer],
      );
      await Future<void>.delayed(Duration.zero);
      // Para cocinar sigue sin haber: NO cae en la de leer.
      expect(await c.read(cocinar.future), isNull);
      expect((await c.read(leer.future))!.nombre, 'Solo leer');

      await repo.guardar(
        nombre: 'Para las dos',
        enlace: spotify,
        actividades: [ActividadDeMusica.cocinar, ActividadDeMusica.leer],
      );
      await Future<void>.delayed(Duration.zero);
      expect((await c.read(cocinar.future))!.nombre, 'Para las dos');
      // En leer manda el orden: la primera que se guardó.
      expect((await c.read(leer.future))!.nombre, 'Solo leer');
      expect(await c.read(listasMusicaProvider.future), hasLength(2));
    });

    test('abrir: un toque, solo servicios de música, sin tocar el repositorio ni la cola', () async {
      final abridor = _AbridorEspia();
      final c = contenedor(sesion(Rol.dueno), TipoEquipoAvisos.telefono, abridor: abridor);
      final repo = c.read(repositorioMusicaProvider);
      final l = await repo.guardar(
        nombre: 'Cocina',
        enlace: spotify,
        actividades: [ActividadDeMusica.cocinar],
      );
      final registrosAntes = (await cola.registros()).length;
      espia.sentencias.clear();

      final abrir = c.read(abridorDeMusicaProvider);
      expect(await abrir.abrir(l), ResultadoDeAbrirMusica.abierta);
      expect(abridor.abiertos.single.toString(), spotify);
      // No guarda que se abrió: ni una sentencia, ni un registro nuevo.
      expect(espia.sentencias, isEmpty, reason: espia.sentencias.join('\n'));
      expect((await cola.registros()).length, registrosAntes);
    });

    test('caso malo: javascript:, http, mapas y servicios que no son de música no llaman al sistema', () async {
      final abridor = _AbridorEspia();
      final c = contenedor(sesion(Rol.dueno), TipoEquipoAvisos.telefono, abridor: abridor);
      final abrir = c.read(abridorDeMusicaProvider);
      for (final malo in [
        'javascript:alert(1)',
        'http://open.spotify.com/playlist/x',
        'https://www.google.com/maps/@19.4326,-99.1332,15z',
        'https://www.strava.com/routes/1',
        'https://m.youtube.com/playlist?list=PL1',
        'tel:+520000000000',
        'intent://x#Intent;end',
        '',
      ]) {
        expect(await abrir.abrirEnlace(malo), ResultadoDeAbrirMusica.noSePudoAbrir, reason: malo);
      }
      expect(abridor.abiertos, isEmpty);
    });

    test('«No se pudo abrir»: si el sistema dice que no o lanza, no se rompe', () async {
      for (final a in [_AbridorEspia(resultado: false), _AbridorEspia(lanza: true)]) {
        final c = contenedor(sesion(Rol.dueno), TipoEquipoAvisos.telefono, abridor: a);
        expect(
          await c.read(abridorDeMusicaProvider).abrirEnlace(spotify),
          ResultadoDeAbrirMusica.noSePudoAbrir,
        );
        expect(a.abiertos, hasLength(1));
      }
    });

    test('el abridor es neutral: la bicicleta re-exporta EL MISMO proveedor', () {
      expect(identical(de_bici.abridorDeEnlacesProvider, abridorDeEnlacesProvider), isTrue);
      expect(identical(de_bici.enlacesExternosProvider, enlacesExternosProvider), isTrue);
    });
  });
}

class _EnviadorMudo implements Enviador {
  @override
  Future<ResultadoEnvio> enviar(PeticionEnvio peticion) async =>
      ResultadoEnvio.sinSesion;
}
