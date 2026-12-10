// El botón «Música» compartido y su lugar en cada módulo (Fase 8, M5; CA-M-05,
// 17, 18, 20 y 26): bici, gimnasio (fuerza y regenerativo), Alimentación,
// lector (leer), devocional y oración, y la entrada en Hoy de Hábitos.
//
// Reglas que se prueban:
// - con lista de esa actividad: un toque la abre; nada se abre solo;
// - sin lista de esa actividad: «Agrega una lista» y NUNCA una de otra
//   actividad;
// - donde no hay música (tablet pública, cuidador, Hogar, maestra) no se dibuja
//   y NO se consulta nada;
// - nada se guarda de lo abierto.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/musica/proveedores_musica.dart';
import 'package:gravity/app/avisos/con_avisos.dart'
    show tipoEquipoAvisosProvider;
import 'package:gravity/app/dispositivo.dart' show tipoDispositivoProvider;
import 'package:gravity/app/sesion_efectiva.dart';
import 'package:gravity/diseno/musica/musica.dart';
import 'package:gravity/modulos/alimentacion/datos/repositorio.dart';
import 'package:gravity/modulos/alimentacion/estado/proveedores.dart';
import 'package:gravity/modulos/alimentacion/pantallas/despensa_platillos.dart';
import 'package:gravity/modulos/alimentacion/pantallas/menu.dart';
import 'package:gravity/modulos/habitos/datos/biblia.dart';
import 'package:gravity/modulos/habitos/datos/repositorio_agenda.dart';
import 'package:gravity/modulos/habitos/casos_uso/servicio_habitos.dart';
import 'package:gravity/modulos/habitos/datos/repositorio.dart';
import 'package:gravity/modulos/habitos/estado/proveedores.dart';
import 'package:gravity/modulos/habitos/gimnasio/pantallas/comun.dart'
    show TextosHabitosGimnasio;
import 'package:gravity/modulos/habitos/pantallas/espiritual.dart';
import 'package:gravity/modulos/habitos/pantallas/hoy.dart';
import 'package:gravity/modulos/habitos/pantallas/lector.dart';
import 'package:gravity/app/gimnasio/acceso_gimnasio.dart';
import 'package:gravity/app/bicicleta/acceso_bicicleta.dart';
import 'package:gravity/app/sensibles/puerta_reservada.dart'
    show ReservadoAbierto, reservadoAbiertoProvider;
import 'package:gravity/nucleo/avisos/repositorio_avisos.dart'
    show TipoEquipoAvisos;
import 'package:gravity/nucleo/cola/proveedores_cola.dart'
    show baseLocalProvider, colaSinConexionProvider;
import 'package:gravity/nucleo/contratos/dispositivo.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/musica/repositorio_musica.dart';
import 'package:gravity/nucleo/seguridad/almacen_seguro.dart';
import 'package:gravity/nucleo/seguridad/proveedores_seguridad.dart'
    show almacenSeguroProvider;
import 'package:gravity/nucleo/sesion/proveedores_sesion.dart';
import 'package:gravity/nucleo/sesion/servicio_sesion_falso.dart';
import 'package:gravity/nucleo/sesion/sesion.dart';
import 'package:habitos_dominio/habitos_dominio.dart' show canon;

import '../bicicleta/ayuda_bici_app.dart' as b;
import '../gimnasio/ayuda_gimnasio_app.dart' as g;
import 'ayuda_musica_app.dart';

Finder clave(String k) => find.byKey(ValueKey(k));

/// Solo lo de música (los demás módulos ponen el resto de sus proveedores).
List<Override> soloMusica(
  AccesoMusica acceso,
  RepositorioMusica repositorio,
) => [
  accesoMusicaProvider.overrideWithValue(acceso),
  repositorioMusicaProvider.overrideWithValue(repositorio),
];

void main() {
  // --------------------------------------------------------------- el botón
  group('BotonMusicaPara', () {
    late MundoMusica m;
    setUp(() => m = MundoMusica());
    tearDown(() => m.cerrar());

    testWidgets('sin lista de esa actividad: «Agrega una lista» lleva a agregar con la actividad',
        (t) async {
      final montaje = await montarMusica(
        t,
        m,
        inicial: '/origen',
        origen: origenConBoton(ActividadDeMusica.cocinar),
      );
      expect(clave('musica-boton-agregar'), findsOneWidget);
      expect(find.text(TextosMusica.agregaUnaLista), findsOneWidget);
      await t.tap(clave('musica-boton-agregar'));
      await t.pumpAndSettle();
      expect(montaje.ubicacion, '/habitos/musica/agregar?actividad=cocinar');
      expect(m.abridor.abiertos, isEmpty);
    });

    testWidgets('CASO MALO: con listas de OTRAS actividades no sugiere ninguna', (t) async {
      await m.lista('Pesas', spotify, [ActividadDeMusica.fuerza]);
      await m.lista('Rodada', amazon, [ActividadDeMusica.bicicleta]);
      await montarMusica(
        t,
        m,
        inicial: '/origen',
        origen: origenConBoton(ActividadDeMusica.cocinar),
      );
      expect(clave('musica-boton-agregar'), findsOneWidget);
      expect(clave('musica-boton-abrir'), findsNothing);
      expect(find.textContaining('Pesas'), findsNothing);
      expect(find.textContaining('Rodada'), findsNothing);
      expect(m.abridor.abiertos, isEmpty);
    });

    testWidgets('con lista: «Música · nombre»; un toque la abre y nada se abre solo', (t) async {
      await m.lista('Cocina tranquila', amazon, [ActividadDeMusica.cocinar]);
      final colaAntes = await m.enCola();
      await montarMusica(
        t,
        m,
        inicial: '/origen',
        origen: origenConBoton(ActividadDeMusica.cocinar),
      );
      expect(find.text('Música · Cocina tranquila'), findsOneWidget);
      expect(clave('musica-boton-elegir'), findsNothing, reason: 'con una sola lista no hay flecha');
      expect(m.abridor.abiertos, isEmpty, reason: 'nada se abre solo');
      await t.tap(clave('musica-boton-abrir'));
      await t.pumpAndSettle();
      expect(m.abridor.abiertos.single.toString(), amazon);
      // 1 toque; no se guardó que se abrió.
      expect(await m.enCola(), colaAntes);
    });

    testWidgets('una lista de varias actividades es la sugerida en cada una', (t) async {
      await m.lista('Tranquila', spotify, [
        ActividadDeMusica.cocinar,
        ActividadDeMusica.leer,
      ]);
      for (final a in [ActividadDeMusica.cocinar, ActividadDeMusica.leer]) {
        await montarMusica(t, m, inicial: '/origen', origen: origenConBoton(a));
        expect(find.text('Música · Tranquila'), findsOneWidget, reason: a.id);
      }
      // Y en una actividad que no incluye, nada.
      await montarMusica(
        t,
        m,
        inicial: '/origen',
        origen: origenConBoton(ActividadDeMusica.devocional),
      );
      expect(find.text('Música · Tranquila'), findsNothing);
      expect(clave('musica-boton-agregar'), findsOneWidget);
    });

    testWidgets('con varias listas: flecha, hoja con la sugerida arriba y un toque abre la elegida',
        (t) async {
      await m.lista('Primera', spotify, [ActividadDeMusica.cocinar]);
      final otra = await m.lista('Segunda', amazon, [ActividadDeMusica.cocinar]);
      await montarMusica(
        t,
        m,
        inicial: '/origen',
        origen: origenConBoton(ActividadDeMusica.cocinar),
      );
      expect(find.text('Música · Primera'), findsOneWidget);
      await t.tap(clave('musica-boton-elegir'));
      await t.pumpAndSettle();
      expect(find.text('Música para cocinar'), findsOneWidget);
      expect(find.text('Primera'), findsWidgets);
      expect(find.text('Sugerida'), findsOneWidget);
      expect(m.abridor.abiertos, isEmpty);
      await t.tap(find.text(otra.nombre));
      await t.pumpAndSettle();
      expect(m.abridor.abiertos.single.toString(), amazon);
      // La hoja se cierra al abrir.
      expect(find.text('Música para cocinar'), findsNothing);
    });

    testWidgets('la hoja ofrece Agregar una lista, con la actividad', (t) async {
      await m.lista('Primera', spotify, [ActividadDeMusica.cocinar]);
      await m.lista('Segunda', amazon, [ActividadDeMusica.cocinar]);
      final montaje = await montarMusica(
        t,
        m,
        inicial: '/origen',
        origen: origenConBoton(ActividadDeMusica.cocinar),
      );
      await t.tap(clave('musica-boton-elegir'));
      await t.pumpAndSettle();
      await t.tap(clave('musica-hoja-agregar'));
      await t.pumpAndSettle();
      expect(montaje.ubicacion, '/habitos/musica/agregar?actividad=cocinar');
    });

    testWidgets('si no se pudo abrir: aviso sin culpa, Copiar el enlace y nada se rompe', (t) async {
      await m.lista('Cocina', spotify, [ActividadDeMusica.cocinar]);
      m.abridor.puede = false;
      final montaje = await montarMusica(
        t,
        m,
        inicial: '/origen',
        origen: origenConBoton(ActividadDeMusica.cocinar),
      );
      await t.tap(clave('musica-boton-abrir'));
      await t.pumpAndSettle();
      expect(find.textContaining(TextosMusica.noSePudoAbrir), findsWidgets);
      await t.tap(clave('musica-copiar-enlace'));
      await t.pumpAndSettle();
      expect(montaje.portapapeles, [spotify]);
      expect(t.takeException(), isNull);
    });

    testWidgets('si el sistema lanza al abrir, no se rompe', (t) async {
      await m.lista('Cocina', spotify, [ActividadDeMusica.cocinar]);
      m.abridor.lanza = true;
      await montarMusica(
        t,
        m,
        inicial: '/origen',
        origen: origenConBoton(ActividadDeMusica.cocinar),
      );
      await t.tap(clave('musica-boton-abrir'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.textContaining(TextosMusica.noSePudoAbrir), findsWidgets);
    });

    testWidgets('se refresca solo al agregar una lista de esa actividad', (t) async {
      await montarMusica(
        t,
        m,
        inicial: '/origen',
        origen: origenConBoton(ActividadDeMusica.leer),
      );
      expect(clave('musica-boton-agregar'), findsOneWidget);
      await t.runAsync(() => m.lista('Para leer', spotify, [ActividadDeMusica.leer]));
      await t.pumpAndSettle();
      expect(find.text('Música · Para leer'), findsOneWidget);
    });

    testWidgets('si no se puede buscar la lista: error sin culpa y Reintentar', (t) async {
      final roto = _SugeridaQueFalla();
      await montarMusica(
        t,
        m,
        inicial: '/origen',
        origen: origenConBoton(ActividadDeMusica.leer),
        reemplazo: m.overrides(repositorio: roto),
      );
      expect(find.text(TextosMusica.errorBoton), findsOneWidget);
      roto.falla = false;
      await t.tap(clave('musica-boton-reintentar'));
      await t.pumpAndSettle();
      expect(find.text(TextosMusica.errorBoton), findsNothing);
      expect(clave('musica-boton-agregar'), findsOneWidget);
    });

    testWidgets('tamaños: 48 dp compacto y 64 dp grande, también con letra al doble en 360 dp',
        (t) async {
      await m.lista('Una lista con un nombre muy largo para ver cómo se acomoda', spotify, [
        ActividadDeMusica.bicicleta,
      ]);
      await m.lista('Otra', amazon, [ActividadDeMusica.bicicleta]);
      await montarMusica(
        t,
        m,
        inicial: '/origen',
        origen: origenConBoton(
          ActividadDeMusica.bicicleta,
          tamano: TamanoBotonMusica.grande,
        ),
        tamano: const Size(360, 800),
        letra: 2.0,
      );
      expect(t.takeException(), isNull);
      expect(t.getSize(clave('musica-boton-abrir')).height, greaterThanOrEqualTo(64));
      expect(t.getSize(clave('musica-boton-elegir')).height, greaterThanOrEqualTo(64));
      expect(t.getRect(clave('musica-boton-abrir')).right, lessThanOrEqualTo(360));
    });

    testWidgets('CASO MALO: donde no hay música no se dibuja y NO se consulta nada', (t) async {
      for (final acceso in [
        AccesoMusica.tabletPublica,
        AccesoMusica.noUsaHabitos,
        AccesoMusica.sinSesion,
      ]) {
        final espia = RepositorioEspia(esDisponible: false);
        await montarMusica(
          t,
          m,
          inicial: '/origen',
          origen: origenConBoton(ActividadDeMusica.cocinar),
          reemplazo: m.overrides(acceso: acceso, repositorio: espia),
        );
        expect(clave('musica-boton-agregar'), findsNothing, reason: acceso.motivo);
        expect(clave('musica-boton-abrir'), findsNothing, reason: acceso.motivo);
        expect(find.byType(BotonMusica), findsNothing, reason: acceso.motivo);
        expect(espia.llamadas, isEmpty, reason: '${acceso.motivo}: ${espia.llamadas}');
      }
    });

    testWidgets('con la cadena real: la tablet pública no ve el botón aunque tenga listas',
        (t) async {
      await m.lista('Cocina', spotify, [ActividadDeMusica.cocinar]);
      for (final (equipo, ve) in [
        (TipoEquipoAvisos.tabletPublica, false),
        (TipoEquipoAvisos.tabletPersonal, true),
        (TipoEquipoAvisos.telefono, true),
        (TipoEquipoAvisos.laptop, true),
      ]) {
        await montarMusica(
          t,
          m,
          inicial: '/origen',
          origen: origenConBoton(ActividadDeMusica.cocinar),
          reemplazo: cadenaReal(m, Rol.familiar, equipo),
        );
        expect(find.text('Música · Cocina'), ve ? findsOneWidget : findsNothing, reason: '$equipo');
      }
    });

    testWidgets('con la cadena real: cuidador, Hogar y la cuenta maestra no lo ven', (t) async {
      await m.lista('Cocina', spotify, [ActividadDeMusica.cocinar]);
      for (final (rol, maestra) in [
        (Rol.cuidador, false),
        (Rol.casa, false),
        (Rol.dueno, true),
      ]) {
        await montarMusica(
          t,
          m,
          inicial: '/origen',
          origen: origenConBoton(ActividadDeMusica.cocinar),
          reemplazo: cadenaReal(m, rol, TipoEquipoAvisos.telefono, maestra: maestra),
        );
        expect(find.byType(BotonMusica), findsNothing, reason: '$rol $maestra');
      }
    });
  });

  // ------------------------------------------------------------------- bici
  group('Bicicleta · Planear', () {
    testWidgets('el botón «Música» (bicicleta) reemplaza a «Abrir mi lista» y ve listas de varias actividades',
        (t) async {
      final mb = b.MundoBici(ahora: b.sabado28);
      addTearDown(mb.cerrar);
      await mb.listaParaSalir();
      final repo = RepositorioMusicaLocal(mb.base, persona: b.persona, cola: mb.cola);
      addTearDown(repo.cerrar);
      // Una lista de gimnasio que también sirve a la bici, y una solo de leer.
      await repo.guardar(
        nombre: 'Rodada y pesas',
        enlace: spotify,
        actividades: [ActividadDeMusica.fuerza, ActividadDeMusica.bicicleta],
      );
      await repo.guardar(
        nombre: 'Solo leer',
        enlace: amazon,
        actividades: [ActividadDeMusica.leer],
      );
      final montaje = await b.montarBici(
        t,
        mb,
        DestinoBici.planear,
        tamano: const Size(400, 4200),
        extras: soloMusica(AccesoMusica.si, repo),
      );
      expect(find.text('Música · Rodada y pesas'), findsOneWidget);
      expect(find.text('Abrir mi lista'), findsNothing);
      expect(find.textContaining('Solo leer'), findsNothing);
      expect(montaje.abridor.abiertos, isEmpty, reason: 'nada se abre solo');
      await t.ensureVisible(clave('musica-boton-abrir'));
      await t.pumpAndSettle();
      expect(t.getSize(clave('musica-boton-abrir')).height, greaterThanOrEqualTo(64));
      await t.tap(clave('musica-boton-abrir'));
      await t.pumpAndSettle();
      expect(montaje.abridor.abiertos.single.toString(), spotify);
    });

    testWidgets('las listas que ya se crearon en la bici siguen sirviendo', (t) async {
      final mb = b.MundoBici(ahora: b.sabado28);
      addTearDown(mb.cerrar);
      await mb.listaParaSalir();
      await mb.sembrarLista(nombre: 'Para pedalear', enlace: spotify);
      final repo = RepositorioMusicaLocal(mb.base, persona: b.persona, cola: mb.cola);
      addTearDown(repo.cerrar);
      await b.montarBici(
        t,
        mb,
        DestinoBici.planear,
        tamano: const Size(400, 4200),
        extras: soloMusica(AccesoMusica.si, repo),
      );
      expect(find.text('Música · Para pedalear'), findsOneWidget);
    });

    testWidgets('sin lista de bicicleta dice «Agrega una lista» (no una de otra actividad)', (t) async {
      final mb = b.MundoBici(ahora: b.sabado28);
      addTearDown(mb.cerrar);
      await mb.listaParaSalir();
      final repo = RepositorioMusicaLocal(mb.base, persona: b.persona, cola: mb.cola);
      addTearDown(repo.cerrar);
      await repo.guardar(
        nombre: 'Para el gimnasio',
        enlace: spotify,
        actividades: [ActividadDeMusica.fuerza],
      );
      await b.montarBici(
        t,
        mb,
        DestinoBici.planear,
        tamano: const Size(400, 4200),
        extras: soloMusica(AccesoMusica.si, repo),
      );
      expect(clave('musica-boton-agregar'), findsOneWidget);
      expect(find.textContaining('Para el gimnasio'), findsNothing);
    });

    testWidgets('sin música en el equipo no hay botón ni se consulta; queda «Abrir mi lista»', (t) async {
      final mb = b.MundoBici(ahora: b.sabado28);
      addTearDown(mb.cerrar);
      await mb.listaParaSalir();
      await mb.sembrarLista(nombre: 'Para pedalear', enlace: spotify);
      final espia = RepositorioEspia(esDisponible: false);
      await b.montarBici(
        t,
        mb,
        DestinoBici.planear,
        tamano: const Size(400, 4200),
        extras: soloMusica(AccesoMusica.tabletPublica, espia),
      );
      expect(find.byType(BotonMusica), findsNothing);
      expect(find.text('Abrir mi lista'), findsOneWidget);
      expect(espia.llamadas, isEmpty);
    });
  });

  group('Bicicleta · Ajustes', () {
    testWidgets('sin tarjeta de música, con o sin Música en el equipo (11/dic/2026)', (t) async {
      for (final acceso in [AccesoMusica.si, AccesoMusica.tabletPublica]) {
        final mb = b.MundoBici(ahora: b.sabado28);
        addTearDown(mb.cerrar);
        await mb.listaParaSalir();
        await b.montarBici(
          t,
          mb,
          DestinoBici.ajustes,
          tamano: const Size(400, 4200),
          extras: soloMusica(
            acceso,
            acceso.puedeUsar
                ? RepositorioEspia()
                : RepositorioEspia(esDisponible: false),
          ),
        );
        expect(clave('bici-ir-a-musica'), findsNothing, reason: acceso.motivo);
        expect(clave('bici-lista-agregar'), findsNothing, reason: acceso.motivo);
        expect(find.text('Mis listas de música'), findsNothing, reason: acceso.motivo);
        expect(find.byType(BotonMusica), findsNothing, reason: acceso.motivo);
      }
    });
  });

  // -------------------------------------------------------------- gimnasio
  group('Gimnasio', () {
    late g.Mundo gm;
    late RepositorioMusicaLocal repo;
    setUp(() async {
      gm = g.Mundo();
      await gm.servicio.aceptarAviso();
      repo = RepositorioMusicaLocal(gm.base, persona: g.persona);
      await repo.guardar(
        nombre: 'Pesas fuertes',
        enlace: spotify,
        actividades: [ActividadDeMusica.fuerza],
      );
      await repo.guardar(
        nombre: 'Calma para recuperar',
        enlace: amazon,
        actividades: [ActividadDeMusica.regenerativo],
      );
    });
    tearDown(() async {
      await repo.cerrar();
      await gm.cerrar();
    });

    Future<void> terminar(WidgetTester t) async {
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(milliseconds: 50));
    }

    testWidgets('E4 · sesión de hoy: fuerza ofrece la lista de fuerza; la regenerativa, la regenerativa',
        (t) async {
      final montaje = await g.montarPantalla(
        t,
        gm,
        DestinoGimnasio.sesion,
        extras: soloMusica(AccesoMusica.si, repo),
      );
      expect(find.text('Música · Pesas fuertes'), findsOneWidget);
      expect(find.textContaining('Calma para recuperar'), findsNothing);
      // Con «Cansado» se propone la regenerativa y el botón cambia de actividad.
      await t.tap(find.text(TextosHabitosGimnasio.cansado));
      await t.pumpAndSettle();
      await t.tap(clave('ver-regenerativa'));
      await t.pumpAndSettle();
      expect(find.text('Música · Calma para recuperar'), findsOneWidget);
      expect(find.textContaining('Pesas fuertes'), findsNothing);
      expect(t.getSize(clave('musica-boton-abrir')).height, greaterThanOrEqualTo(64));
      await t.tap(clave('musica-boton-abrir'));
      await t.pumpAndSettle();
      expect(montaje.pantallaEncendida.pedidos, 0);
      await terminar(t);
    });

    testWidgets('E4 · sin lista de esa actividad dice «Agrega una lista»', (t) async {
      final vacio = RepositorioMusicaLocal(gm.base, persona: 'uid-otra');
      addTearDown(vacio.cerrar);
      await g.montarPantalla(
        t,
        gm,
        DestinoGimnasio.sesion,
        extras: soloMusica(AccesoMusica.si, vacio),
      );
      expect(clave('musica-boton-agregar'), findsOneWidget);
      expect(find.textContaining('Pesas fuertes'), findsNothing);
    });

    testWidgets('E5 · sesión en curso (fuerza): un toque abre la lista y el ✓ no sale de la pantalla con letra al 200 %',
        (t) async {
      t.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final montaje = await g.montarPantalla(
        t,
        gm,
        DestinoGimnasio.sesionEnCurso,
        tamano: const Size(360, 800),
        extras: soloMusica(AccesoMusica.si, repo),
      );
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('Música · Pesas fuertes'), findsOneWidget);
      await t.tap(clave('musica-boton-abrir'));
      await t.pump(const Duration(milliseconds: 100));
      expect(montaje.pantallaEncendida.vigentes, 1, reason: 'la sesión sigue reteniendo la pantalla');
      await t.tap(clave('calentamiento-listo'));
      await t.pump();
      expect(t.takeException(), isNull);
      final hecha = clave('boton-serie-hecha');
      expect(t.getRect(hecha).bottom, lessThanOrEqualTo(800));
      expect(t.getSize(hecha).height, greaterThanOrEqualTo(64));
      await terminar(t);
    });

    testWidgets('E5 · sesión regenerativa (R1): ofrece la lista regenerativa', (t) async {
      await g.montarPantalla(
        t,
        gm,
        DestinoGimnasio.sesionEnCurso,
        ruta: 'tipo=R1',
        extras: soloMusica(AccesoMusica.si, repo),
      );
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('Música · Calma para recuperar'), findsOneWidget);
      expect(find.textContaining('Pesas fuertes'), findsNothing);
      await terminar(t);
    });

    testWidgets('CASO MALO: en la tablet pública no hay botón y no se consulta nada', (t) async {
      final espia = RepositorioEspia(esDisponible: false);
      await g.montarPantalla(
        t,
        gm,
        DestinoGimnasio.sesion,
        equipo: TipoEquipoAvisos.tabletPublica,
        extras: soloMusica(AccesoMusica.tabletPublica, espia),
      );
      expect(find.byType(BotonMusica), findsNothing);
      expect(espia.llamadas, isEmpty);
      await g.montarPantalla(
        t,
        gm,
        DestinoGimnasio.sesionEnCurso,
        equipo: TipoEquipoAvisos.tabletPublica,
        extras: soloMusica(AccesoMusica.tabletPublica, espia),
      );
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byType(BotonMusica), findsNothing);
      expect(espia.llamadas, isEmpty);
      await terminar(t);
    });
  });

  // ----------------------------------------------------------- Alimentación
  group('Alimentación · cocinar', () {
    late MundoMusica m;
    setUp(() => m = MundoMusica());
    tearDown(() => m.cerrar());

    Widget app(Widget pantalla, List<Override> musica, {Rol rol = Rol.dueno}) =>
        ProviderScope(
          overrides: [
            servicioSesionProvider.overrideWithValue(ServicioSesionFalso()),
            almacenSeguroProvider.overrideWithValue(AlmacenSeguroEnMemoria()),
            sesionEfectivaProvider.overrideWithValue(
              Sesion(
                persona: const Persona(id: persona, nombre: 'Ejemplo'),
                rol: rol,
              ),
            ),
            repositorioAlimentacionProvider.overrideWithValue(
              RepositorioAlimentacionEnMemoria(conEjemplo: false),
            ),
            abridorDeEnlacesProvider.overrideWithValue(m.abridor),
            ...musica,
          ],
          child: MaterialApp(home: pantalla),
        );

    Future<void> alto(WidgetTester t) async {
      await t.binding.setSurfaceSize(const Size(400, 6000));
      addTearDown(() => t.binding.setSurfaceSize(null));
    }

    testWidgets('el menú ofrece la lista de cocinar, en el menú de Papá y en el de pareja',
        (t) async {
      await alto(t);
      await m.lista('Cocina tranquila', amazon, [ActividadDeMusica.cocinar]);
      await m.lista('Para leer', spotify, [ActividadDeMusica.leer]);
      await t.pumpWidget(
        app(const PantallaMenuSemana(), soloMusica(AccesoMusica.si, m.repo)),
      );
      await t.pumpAndSettle();
      expect(find.text('Música · Cocina tranquila'), findsOneWidget);
      expect(find.textContaining('Para leer'), findsNothing);
      await t.tap(find.text('Pareja y dueño'));
      await t.pumpAndSettle();
      expect(find.text('Música · Cocina tranquila'), findsOneWidget);
      await t.tap(clave('musica-boton-abrir'));
      await t.pumpAndSettle();
      expect(m.abridor.abiertos.single.toString(), amazon);
    });

    testWidgets('la vista de solo lectura (la de la cuidadora) no lo tiene', (t) async {
      await alto(t);
      final espia = RepositorioEspia();
      await t.pumpWidget(
        app(
          const Scaffold(body: MenuDePapaSoloLectura()),
          soloMusica(AccesoMusica.si, espia),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byType(BotonMusica), findsNothing);
      expect(espia.llamadas, isEmpty);
    });

    testWidgets('Cocinar con la despensa también lo tiene', (t) async {
      await alto(t);
      await m.lista('Cocina tranquila', amazon, [ActividadDeMusica.cocinar]);
      await t.pumpWidget(
        app(
          const PantallaDespensaPlatillos(),
          soloMusica(AccesoMusica.si, m.repo),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Música · Cocina tranquila'), findsOneWidget);
    });

    testWidgets('CASO MALO: sin música (tablet pública, cuidador) no hay botón ni consulta ni hueco',
        (t) async {
      await alto(t);
      final espia = RepositorioEspia(esDisponible: false);
      await t.pumpWidget(
        app(
          const PantallaMenuSemana(),
          soloMusica(AccesoMusica.tabletPublica, espia),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byType(BotonMusica), findsNothing);
      expect(espia.llamadas, isEmpty);
      await t.pumpWidget(
        app(
          const PantallaDespensaPlatillos(),
          soloMusica(AccesoMusica.noUsaHabitos, espia),
          rol: Rol.cuidador,
        ),
      );
      await t.pumpAndSettle();
      expect(find.byType(BotonMusica), findsNothing);
      expect(espia.llamadas, isEmpty);
    });
  });

  // ------------------------------------------------- lector, devocional, oración
  group('Hábitos · lector, devocional y oración', () {
    late MundoMusica m;
    setUp(() => m = MundoMusica());
    tearDown(() => m.cerrar());

    BibliaJson biblia() => BibliaJson.deMapa({
      'formato': 'gravity-biblia-v1',
      'version': 'prueba',
      'nombre': 'Prueba',
      'licencia': 'ficticia',
      'origen': 'ficticio',
      'libros': [
        for (var i = 0; i < 66; i++)
          [
            for (var c = 0; c < canon[i].capitulos; c++)
              ['versículo uno de ${i + 1}:${c + 1}', 'versículo dos'],
          ],
      ],
    });

    Widget lector(List<Override> musica) => ProviderScope(
      overrides: [
        servicioSesionProvider.overrideWithValue(ServicioSesionFalso()),
        repositorioAgendaProvider.overrideWithValue(RepositorioAgendaEnMemoria()),
        bibliasProvider.overrideWith((ref) async => [biblia()]),
        ...musica,
      ],
      child: const MaterialApp(home: PantallaLector()),
    );

    testWidgets('el lector ofrece la lista de leer (la Biblia y los libros)', (t) async {
      await m.lista('Para leer en calma', spotify, [ActividadDeMusica.leer]);
      await m.lista('Cocina', amazon, [ActividadDeMusica.cocinar]);
      await t.pumpWidget(lector(soloMusica(AccesoMusica.si, m.repo)));
      await t.pumpAndSettle();
      expect(find.text('Música · Para leer en calma'), findsOneWidget);
      expect(find.textContaining('Cocina'), findsNothing);
    });

    testWidgets('CASO MALO: sin música el lector no dibuja ni consulta nada', (t) async {
      final espia = RepositorioEspia(esDisponible: false);
      await t.pumpWidget(lector(soloMusica(AccesoMusica.tabletPublica, espia)));
      await t.pumpAndSettle();
      expect(find.byType(BotonMusica), findsNothing);
      expect(espia.llamadas, isEmpty);
    });

    Widget reservada(Widget pantalla, List<Override> musica) => ProviderScope(
      overrides: [
        servicioSesionProvider.overrideWithValue(ServicioSesionFalso()),
        almacenSeguroProvider.overrideWithValue(AlmacenSeguroEnMemoria()),
        reservadoAbiertoProvider.overrideWith(_Abierto.new),
        ...musica,
      ],
      child: MaterialApp(home: pantalla),
    );

    testWidgets('el devocional y la oración (reservados) ofrecen la lista de orar', (t) async {
      await m.lista('Para orar', spotify, [ActividadDeMusica.devocional]);
      await m.lista('Para leer', amazon, [ActividadDeMusica.leer]);
      for (final pantalla in const [PantallaDevocional(), PantallaOracion()]) {
        await t.pumpWidget(
          reservada(pantalla, soloMusica(AccesoMusica.si, m.repo)),
        );
        await t.pumpAndSettle();
        expect(find.text('Música · Para orar'), findsOneWidget, reason: '$pantalla');
        expect(find.textContaining('Para leer'), findsNothing);
      }
    });

    testWidgets('CASO MALO: sin música, el devocional y la oración no dibujan ni consultan nada',
        (t) async {
      final espia = RepositorioEspia(esDisponible: false);
      for (final pantalla in const [PantallaDevocional(), PantallaOracion()]) {
        await t.pumpWidget(
          reservada(pantalla, soloMusica(AccesoMusica.sinSesion, espia)),
        );
        await t.pumpAndSettle();
        expect(find.byType(BotonMusica), findsNothing);
      }
      expect(espia.llamadas, isEmpty);
    });
  });

  // ------------------------------------------------------------------- Hoy
  group('Hoy de Hábitos', () {
    Widget hoy(List<Override> musica) {
      final repo = RepositorioHabitosEnMemoria();
      return ProviderScope(
        overrides: [
          servicioSesionProvider.overrideWithValue(ServicioSesionFalso()),
          repositorioHabitosProvider.overrideWithValue(repo),
          servicioHabitosProvider.overrideWithValue(ServicioHabitos(repo)),
          ...musica,
        ],
        child: const MaterialApp(home: PantallaHoyHabitos()),
      );
    }

    testWidgets('la entrada «Música» sale solo si hay música', (t) async {
      await t.binding.setSurfaceSize(const Size(400, 2400));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        hoy(soloMusica(AccesoMusica.si, RepositorioEspia())),
      );
      await t.pumpAndSettle();
      expect(clave('hoy-musica'), findsOneWidget);
      expect(find.text('Música'), findsOneWidget);

      for (final acceso in [
        AccesoMusica.tabletPublica,
        AccesoMusica.noUsaHabitos,
        AccesoMusica.sinSesion,
      ]) {
        await t.pumpWidget(
          hoy(soloMusica(acceso, RepositorioEspia(esDisponible: false))),
        );
        await t.pumpAndSettle();
        expect(clave('hoy-musica'), findsNothing, reason: acceso.motivo);
      }
    });
  });
}

/// Las listas fallan al buscar la sugerida hasta que [falla] pasa a `false`.
class _SugeridaQueFalla extends RepositorioEspia {
  bool falla = true;

  @override
  Future<ListaDeMusica?> sugerida(ActividadDeMusica actividad) async {
    if (falla) throw StateError('no se pudo leer');
    return super.sugerida(actividad);
  }
}

class _Abierto extends ReservadoAbierto {
  @override
  bool build() => true;
}

/// Sesión y equipo reales, con la base y la cola del mundo de la prueba.
List<Override> cadenaReal(
  MundoMusica m,
  Rol rol,
  TipoEquipoAvisos equipo, {
  bool maestra = false,
}) => [
  servicioSesionProvider.overrideWithValue(ServicioSesionFalso()),
  tipoDispositivoProvider.overrideWithValue(TipoDispositivo.telefono),
  sesionEfectivaProvider.overrideWithValue(
    Sesion(
      persona: Persona(id: m.quien, nombre: 'Ana (ejemplo)'),
      rol: rol,
      esMaestra: maestra,
    ),
  ),
  tipoEquipoAvisosProvider.overrideWithValue(equipo),
  baseLocalProvider.overrideWithValue(m.base),
  colaSinConexionProvider.overrideWithValue(m.cola),
  abridorDeEnlacesProvider.overrideWithValue(m.abridor),
  bajarMusicaProvider.overrideWithValue(() async => 0),
];
