// Las pantallas de Música (Fase 8, M5): M1 (listas por actividad), M2 (agregar,
// con varias actividades), la hoja de editar y M4 (ajustes). Con casos malos
// (CA-M-15, 17, 26): enlace de ruta rechazado, sin actividades, sin conexión,
// «No se pudo abrir», deshacer, nada se guarda de lo escuchado.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/musica/proveedores_musica.dart';
import 'package:gravity/diseno/musica/musica.dart';
import 'package:gravity/modulos/habitos/musica/pantallas/ajustes_musica.dart';
import 'package:habitos_dominio/habitos_dominio.dart'
    show mensajeEnlaceDeMusicaNoPermitido;

import 'ayuda_musica_app.dart';

void main() {
  late MundoMusica m;
  setUp(() => m = MundoMusica());
  tearDown(() => m.cerrar());

  Finder clave(String k) => find.byKey(ValueKey(k));

  Future<void> escribirForm(
    WidgetTester t, {
    String? nombre,
    String? enlace,
  }) async {
    if (nombre != null) await t.enterText(clave('musica-nombre'), nombre);
    if (enlace != null) await t.enterText(clave('musica-enlace'), enlace);
    await t.pump();
  }

  group('M1 · Música', () {
    testWidgets('baja lo del servidor al abrirse, una vez', (t) async {
      await montarMusica(t, m);
      expect(m.bajadas, 1);
    });

    testWidgets('sin listas: estado vacío con Agregar una lista, sin culpa', (t) async {
      await montarMusica(t, m);
      expect(find.text(TextosMusica.vacio), findsOneWidget);
      expect(find.text(TextosMusica.introduccion), findsOneWidget);
      expect(find.textContaining('!'), findsNothing);
    });

    testWidgets('las listas aparecen por actividad; una de varias actividades, en cada una',
        (t) async {
      final tranquila = await m.lista('Tranquila', spotify, [
        ActividadDeMusica.cocinar,
        ActividadDeMusica.leer,
      ]);
      await m.lista('Pesas', amazon, [ActividadDeMusica.fuerza]);
      await montarMusica(t, m);
      expect(find.text('Cocinar'), findsWidgets);
      expect(find.text('Leer'), findsWidgets);
      expect(find.text('Gimnasio · fuerza'), findsWidgets);
      // Una sola fila de datos, dibujada en los dos grupos.
      expect(find.text('Tranquila'), findsNWidgets(2));
      expect(clave('musica-abrir-${tranquila.id}'), findsNWidgets(2));
      expect(find.text('Spotify'), findsNWidgets(2));
      expect(find.text('Amazon Music'), findsOneWidget);
      // En las demás actividades no hay nada.
      expect(find.text('Bicicleta'), findsNothing);
    });

    testWidgets('?actividad= solo preselecciona: sube el grupo y no abre nada', (t) async {
      await m.lista('Pesas', amazon, [ActividadDeMusica.fuerza]);
      await m.lista('Tranquila', spotify, [ActividadDeMusica.cocinar]);
      await montarMusica(t, m, inicial: '/habitos/musica?actividad=cocinar');
      expect(
        t.getTopLeft(find.text('Tranquila')).dy,
        lessThan(t.getTopLeft(find.text('Pesas')).dy),
      );
      expect(m.abridor.abiertos, isEmpty);
    });

    testWidgets('Abrir es un toque: abre el enlace y no escribe nada', (t) async {
      final l = await m.lista('Cocina', spotify, [ActividadDeMusica.cocinar]);
      final colaAntes = await m.enCola();
      await montarMusica(t, m);
      expect(m.abridor.abiertos, isEmpty, reason: 'nada se abre solo');
      await t.tap(clave('musica-abrir-${l.id}'));
      await t.pumpAndSettle();
      expect(m.abridor.abiertos.single.toString(), spotify);
      expect(find.text(TextosMusica.noSePudoAbrir), findsNothing);
      // Ni historial ni cola: lo mismo que antes.
      expect(await m.enCola(), colaAntes);
      expect(await m.repo.listas(), [l]);
    });

    testWidgets('si no hay app: «No se pudo abrir», Copiar el enlace y nada se rompe', (t) async {
      final l = await m.lista('Cocina', spotify, [ActividadDeMusica.cocinar]);
      m.abridor.puede = false;
      final montaje = await montarMusica(t, m);
      await t.tap(clave('musica-abrir-${l.id}'));
      await t.pumpAndSettle();
      expect(find.textContaining(TextosMusica.noSePudoAbrir), findsWidgets);
      await t.tap(clave('musica-copiar-enlace'));
      await t.pumpAndSettle();
      expect(montaje.portapapeles, [spotify]);
      expect(find.text('Enlace copiado.'), findsOneWidget);
      expect(await m.repo.listas(), [l]);
    });

    testWidgets('si el sistema falla al abrir, no lanza y lo dice igual', (t) async {
      final l = await m.lista('Cocina', spotify, [ActividadDeMusica.cocinar]);
      m.abridor.lanza = true;
      await montarMusica(t, m);
      await t.tap(clave('musica-abrir-${l.id}'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.textContaining(TextosMusica.noSePudoAbrir), findsWidgets);
    });

    testWidgets('Quitar avisa con Deshacer y Deshacer devuelve la misma lista', (t) async {
      final a = await m.lista('Una', spotify, [ActividadDeMusica.cocinar]);
      await m.lista('Dos', amazon, [ActividadDeMusica.cocinar]);
      await montarMusica(t, m);
      await t.tap(clave('musica-menu-${a.id}'));
      await t.pumpAndSettle();
      await t.tap(find.text(TextosMusica.quitar));
      await t.pumpAndSettle();
      expect(find.text('Una'), findsNothing);
      expect((await m.repo.listas()).map((l) => l.nombre), ['Dos']);
      expect(find.text('Quitada: Una.'), findsOneWidget);
      await t.tap(find.text('Deshacer'));
      await t.pumpAndSettle();
      expect((await m.repo.listas()).map((l) => l.id), contains(a.id));
      expect(find.text('Una'), findsOneWidget);
    });

    testWidgets('Poner primero cambia el orden de ese grupo', (t) async {
      await m.lista('Una', spotify, [ActividadDeMusica.cocinar]);
      final dos = await m.lista('Dos', amazon, [ActividadDeMusica.cocinar]);
      await montarMusica(t, m);
      expect(
        t.getTopLeft(find.text('Una')).dy,
        lessThan(t.getTopLeft(find.text('Dos')).dy),
      );
      await t.tap(clave('musica-primero-${dos.id}'));
      await t.pumpAndSettle();
      expect(
        t.getTopLeft(find.text('Dos')).dy,
        lessThan(t.getTopLeft(find.text('Una')).dy),
      );
      expect((await m.repo.sugerida(ActividadDeMusica.cocinar))!.id, dos.id);
    });

    testWidgets('Editar abre una hoja con la lista, cambia sus actividades y guarda', (t) async {
      final a = await m.lista('Cocina', spotify, [ActividadDeMusica.cocinar]);
      await montarMusica(t, m);
      await t.tap(clave('musica-menu-${a.id}'));
      await t.pumpAndSettle();
      await t.tap(find.text(TextosMusica.editar));
      await t.pumpAndSettle();
      expect(find.text(TextosMusica.editarTitulo), findsOneWidget);
      await escribirForm(t, nombre: 'Cocina y lectura');
      await tocar(t, find.text('Leer').last);
      await tocar(t, clave('musica-guardar'));
      final guardada = (await m.repo.listas()).single;
      expect(guardada.id, a.id);
      expect(guardada.nombre, 'Cocina y lectura');
      expect(guardada.actividades, [ActividadDeMusica.cocinar, ActividadDeMusica.leer]);
      expect(find.text(TextosMusica.editarTitulo), findsNothing);
    });

    testWidgets('sin conexión: sigue mostrando y abriendo lo guardado en este equipo', (t) async {
      final l = await m.lista('Cocina', spotify, [ActividadDeMusica.cocinar]);
      final reemplazo = m.overrides(hayRed: false);
      await montarMusica(t, m, reemplazo: reemplazo);
      expect(find.text(TextosMusica.sinConexionGenerico), findsOneWidget);
      expect(find.text('Cocina'), findsOneWidget);
      await t.tap(clave('musica-abrir-${l.id}'));
      await t.pumpAndSettle();
      expect(m.abridor.abiertos, hasLength(1));
    });

    testWidgets('si no se pueden leer las listas: error sin culpa y Reintentar', (t) async {
      final roto = _RepositorioQueFalla();
      await montarMusica(t, m, reemplazo: m.overrides(repositorio: roto));
      expect(find.text(TextosMusica.errorGenerico), findsOneWidget);
      expect(find.text(TextosMusica.reintentar), findsOneWidget);
      roto.falla = false;
      await t.tap(find.text(TextosMusica.reintentar));
      await t.pumpAndSettle();
      expect(find.text(TextosMusica.errorGenerico), findsNothing);
    });

    testWidgets('Agregar una lista lleva a M2 con la actividad del grupo vacío', (t) async {
      await m.lista('Pesas', amazon, [ActividadDeMusica.fuerza]);
      final montaje = await montarMusica(
        t,
        m,
        inicial: '/habitos/musica?actividad=leer',
      );
      await t.tap(clave('musica-agregar-leer'));
      await t.pumpAndSettle();
      expect(montaje.ubicacion, '/habitos/musica/agregar?actividad=leer');
      expect(find.text(TextosMusica.agregarTitulo), findsWidgets);
    });

    testWidgets('accesibilidad: letra al doble en 360 dp sin desbordes y controles de 48 dp o más',
        (t) async {
      final l = await m.lista('Una lista con un nombre bastante largo', spotify, [
        ActividadDeMusica.cocinar,
        ActividadDeMusica.leer,
        ActividadDeMusica.devocional,
      ]);
      await m.lista('Otra', amazon, [ActividadDeMusica.cocinar]);
      await montarMusica(t, m, tamano: const Size(360, 800), letra: 2.0);
      expect(t.takeException(), isNull);
      final abrir = clave('musica-abrir-${l.id}').first;
      await t.ensureVisible(abrir);
      expect(t.getSize(abrir).height, greaterThanOrEqualTo(48));
      expect(t.getSize(abrir).width, greaterThanOrEqualTo(48));
      // Quitar y editar están en el menú de la fila (48 dp).
      expect(t.getSize(clave('musica-menu-${l.id}').first).height, greaterThanOrEqualTo(48));
    });

    testWidgets('en la laptop (ancho) no se desborda', (t) async {
      await m.lista('Cocina', spotify, [ActividadDeMusica.cocinar]);
      await montarMusica(t, m, tamano: const Size(1280, 800));
      expect(t.takeException(), isNull);
      expect(find.text('Cocina'), findsOneWidget);
    });

    testWidgets('sin música en este equipo la pantalla lo dice y no consulta nada', (t) async {
      final espia = RepositorioEspia(esDisponible: false);
      await montarMusica(
        t,
        m,
        reemplazo: m.overrides(acceso: AccesoMusica.tabletPublica, repositorio: espia),
      );
      expect(find.text('La música no está disponible en este equipo.'), findsOneWidget);
      expect(espia.llamadas, isEmpty, reason: espia.llamadas.join(', '));
    });
  });

  group('M2 · Agregar una lista', () {
    testWidgets('guarda con varias actividades, muestra el servicio y vuelve a Música', (t) async {
      final montaje = await montarMusica(t, m, inicial: '/habitos/musica/agregar');
      await escribirForm(t, nombre: 'Cocina tranquila', enlace: amazon);
      expect(find.text('Servicio: Amazon Music'), findsOneWidget);
      await tocar(t, find.text('Cocinar'));
      await tocar(t, find.text('Leer'));
      await tocar(t, clave('musica-guardar'));
      final l = (await m.repo.listas()).single;
      expect(l.nombre, 'Cocina tranquila');
      expect(l.actividades, [ActividadDeMusica.cocinar, ActividadDeMusica.leer]);
      expect(l.app, 'amazon_music');
      expect(montaje.ubicacion, '/habitos/musica');
      // Se ve en las dos actividades.
      expect(find.text('Cocina tranquila'), findsNWidgets(2));
      expect(await m.enCola(), 1);
    });

    testWidgets('?actividad= preselecciona la actividad del botón que llevó aquí', (t) async {
      await montarMusica(t, m, inicial: '/habitos/musica/agregar?actividad=cocinar');
      expect(find.text('ELEGIDAS, EN ORDEN'), findsOneWidget);
      await escribirForm(t, nombre: 'Cocina', enlace: spotify);
      await tocar(t, clave('musica-guardar'));
      expect((await m.repo.listas()).single.actividades, [ActividadDeMusica.cocinar]);
    });

    testWidgets('CASO MALO: una actividad desconocida en la ruta se ignora', (t) async {
      await montarMusica(t, m, inicial: '/habitos/musica/agregar?actividad=spotify');
      expect(find.text('ELEGIDAS, EN ORDEN'), findsNothing);
    });

    testWidgets('CASO MALO: un enlace de mapa o de ruta dice «solo listas de música» y no guarda',
        (t) async {
      await montarMusica(t, m, inicial: '/habitos/musica/agregar?actividad=bicicleta');
      for (final malo in [googleMaps, strava, osm]) {
        await escribirForm(t, nombre: 'Mi ruta', enlace: malo);
        expect(
          find.text(mensajeEnlaceDeMusicaNoPermitido),
          findsOneWidget,
          reason: malo,
        );
        await tocar(t, clave('musica-guardar'));
      }
      expect(await m.repo.listas(), isEmpty);
      expect(await m.enCola(), 0);
    });

    testWidgets('CASO MALO: sin actividades dice qué falta y no guarda', (t) async {
      await montarMusica(t, m, inicial: '/habitos/musica/agregar');
      await escribirForm(t, nombre: 'Sin rumbo', enlace: spotify);
      await tocar(t, clave('musica-guardar'));
      expect(find.text(TextosMusica.errorActividades), findsOneWidget);
      expect(await m.repo.listas(), isEmpty);
    });

    testWidgets('CASO MALO: sin nombre ni enlace pide completarlos', (t) async {
      await montarMusica(t, m, inicial: '/habitos/musica/agregar?actividad=leer');
      await tocar(t, clave('musica-guardar'));
      expect(find.text(TextosMusica.errorNombreVacio), findsOneWidget);
      expect(find.text(TextosMusica.errorEnlaceVacio), findsOneWidget);
      expect(await m.repo.listas(), isEmpty);
    });

    testWidgets('la lista 21 de una actividad: avisa sin culpa y no guarda', (t) async {
      for (var i = 0; i < 20; i++) {
        await m.lista('Lista $i', spotify, [ActividadDeMusica.cocinar]);
      }
      await montarMusica(t, m, inicial: '/habitos/musica/agregar?actividad=cocinar');
      await escribirForm(t, nombre: 'Una más', enlace: amazon);
      await tocar(t, clave('musica-guardar'));
      expect(find.text('Ya tienes 20 listas para esto; quita una.'), findsOneWidget);
      expect(await m.repo.listas(), hasLength(20));
    });

    testWidgets('sin conexión avisa que se guarda en este equipo y se guarda igual', (t) async {
      await montarMusica(
        t,
        m,
        inicial: '/habitos/musica/agregar?actividad=cocinar',
        reemplazo: m.overrides(hayRed: false),
      );
      expect(find.text(TextosMusica.guardadoSinConexion), findsOneWidget);
      await escribirForm(t, nombre: 'Cocina', enlace: spotify);
      await tocar(t, clave('musica-guardar'));
      expect(await m.repo.listas(), hasLength(1));
      expect(await m.enCola(), 1);
    });

    testWidgets('Cancelar vuelve sin guardar', (t) async {
      final montaje = await montarMusica(t, m, inicial: '/habitos/musica/agregar');
      await escribirForm(t, nombre: 'Algo', enlace: spotify);
      await tocar(t, clave('musica-cancelar'));
      expect(montaje.ubicacion, '/habitos/musica');
      expect(await m.repo.listas(), isEmpty);
    });

    testWidgets('con letra al doble en 360 dp no se desborda', (t) async {
      await montarMusica(
        t,
        m,
        inicial: '/habitos/musica/agregar?actividad=cocinar',
        tamano: const Size(360, 800),
        letra: 2.0,
      );
      await escribirForm(t, nombre: 'Cocina', enlace: googleMaps);
      expect(t.takeException(), isNull);
      expect(find.text(mensajeEnlaceDeMusicaNoPermitido), findsOneWidget);
    });
  });

  group('M4 · Ajustes de la música', () {
    testWidgets('dice qué se guarda, qué no y que nada va a la IA ni a las bocinas', (t) async {
      await montarMusica(t, m, inicial: '/habitos/musica/ajustes');
      for (final texto in TextosAjustesMusica.todos) {
        expect(find.text(texto), findsOneWidget, reason: texto);
      }
      expect(t.takeException(), isNull);
    });
  });
}

/// Un repositorio cuyas listas fallan hasta que [falla] pasa a `false`.
class _RepositorioQueFalla extends RepositorioEspia {
  bool falla = true;

  @override
  Future<List<ListaDeMusica>> listas({ActividadDeMusica? actividad}) async {
    if (falla) throw StateError('no se pudo leer');
    return super.listas(actividad: actividad);
  }
}
