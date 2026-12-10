// Las actividades, la fila de una lista y la pantalla Música por actividad:
// etiquetas con icono y palabra, marca de la principal, sugerida, orden,
// botón Abrir de 48 dp, estados y etiquetas de accesibilidad.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/diseno/diseno.dart';

import 'ayuda_musica.dart';

const _grupoCocinar = GrupoMusicaVista(
  actividad: ActividadMusicaVista.cocinar,
  listas: [cocinaTranquila, domingo],
);

void main() {
  group('actividades', () {
    test('son las diez del dueño, con id, texto, frase e icono', () {
      expect(ActividadMusicaVista.values, hasLength(10));
      expect(ActividadMusicaVista.values.map((a) => a.id), [
        'bicicleta',
        'fuerza',
        'regenerativo',
        'traslado',
        'devocional',
        'cocinar',
        'leer',
        'trabajar',
        'descansar',
        'otra',
      ]);
      expect(
        ActividadMusicaVista.values.map((a) => a.texto).toSet(),
        hasLength(10),
      );
      expect(
        ActividadMusicaVista.values.map((a) => a.icono).toSet(),
        hasLength(10),
        reason: 'cada actividad tiene su icono: nunca solo color',
      );
      for (final a in ActividadMusicaVista.values) {
        expect(a.paraTexto, startsWith('para '));
      }
      expect(
        ActividadMusicaVista.porId('cocinar'),
        ActividadMusicaVista.cocinar,
      );
      expect(ActividadMusicaVista.porId('Cocinar'), isNull);
      expect(ActividadMusicaVista.porId('spotify'), isNull);
    });

    test('«orar» conserva el id devocional', () {
      expect(ActividadMusicaVista.devocional.id, 'devocional');
      expect(ActividadMusicaVista.devocional.texto, 'Orar y devocional');
    });

    test('las actividades de una lista se leen en frase', () {
      expect(cocinaTranquila.actividadesTexto, 'Cocinar y Leer');
      expect(rodada.actividadesTexto, 'Bicicleta');
      const tres = ListaMusicaVista(
        id: 'x',
        nombre: 'x',
        servicioTexto: 'x',
        actividades: [
          ActividadMusicaVista.cocinar,
          ActividadMusicaVista.leer,
          ActividadMusicaVista.trabajar,
        ],
      );
      expect(tres.actividadesTexto, 'Cocinar, Leer y Trabajar');
      expect(tres.principal, ActividadMusicaVista.cocinar);
    });
  });

  for (final estilo in todosLosEstilos) {
    for (final brillo in Brightness.values) {
      final nombre = '${estilo.id} ${brillo.name}';

      group('fila de una lista · $nombre', () {
        testWidgets('nombre, servicio y actividades con icono y palabra', (
          tester,
        ) async {
          await montarMusica(
            tester,
            FilaListaMusica(
              lista: cocinaTranquila,
              actividadDelGrupo: ActividadMusicaVista.cocinar,
              posicion: 1,
              total: 2,
              alAbrir: () {},
            ),
            estilo: estilo,
            brillo: brillo,
          );
          final t = textosVisibles(tester);
          expect(t, contains('Cocina tranquila'));
          expect(t, contains('Amazon Music'));
          // La principal lleva la palabra; la otra, solo su nombre.
          expect(t, contains('Cocinar · principal'));
          expect(t, contains('Leer'));
          expect(t, contains(TextosMusica.sugerida));
          expect(find.byIcon(ActividadMusicaVista.cocinar.icono), findsWidgets);
          expect(find.byIcon(ActividadMusicaVista.leer.icono), findsWidgets);
          expect(find.byIcon(Icons.star_outline), findsOneWidget);
          await desmontar(tester);
        });

        testWidgets('una lista de una sola actividad no marca «principal»', (
          tester,
        ) async {
          await montarMusica(
            tester,
            const FilaListaMusica(
              lista: rodada,
              actividadDelGrupo: ActividadMusicaVista.bicicleta,
              posicion: 1,
              total: 1,
            ),
            estilo: estilo,
            brillo: brillo,
          );
          final t = textosVisibles(tester);
          expect(t.any((x) => x.contains('principal')), isFalse);
          // Sin hermanas, tampoco número de posición.
          expect(t, isNot(contains('1')));
          await desmontar(tester);
        });

        testWidgets('la sugerida es solo la primera del grupo', (tester) async {
          await montarMusica(
            tester,
            const FilaListaMusica(
              lista: domingo,
              actividadDelGrupo: ActividadMusicaVista.cocinar,
              posicion: 2,
              total: 2,
            ),
            estilo: estilo,
            brillo: brillo,
          );
          expect(find.text(TextosMusica.sugerida), findsNothing);
          expect(textosVisibles(tester), contains('2'));
          await desmontar(tester);
        });

        testWidgets('Abrir mide 48 dp o más y llama a alAbrir', (tester) async {
          var veces = 0;
          await montarMusica(
            tester,
            FilaListaMusica(
              lista: domingo,
              actividadDelGrupo: ActividadMusicaVista.cocinar,
              posicion: 1,
              total: 1,
              alAbrir: () => veces++,
            ),
            estilo: estilo,
            brillo: brillo,
          );
          final boton = find.byKey(
            const ValueKey('musica-abrir-lista-domingo'),
          );
          final tam = tester.getSize(boton);
          expect(tam.height, greaterThanOrEqualTo(48));
          expect(tam.width, greaterThanOrEqualTo(48));
          await tester.tap(boton);
          expect(veces, 1);
          await desmontar(tester);
        });

        testWidgets('Poner primero solo si no es la primera', (tester) async {
          var veces = 0;
          await montarMusica(
            tester,
            FilaListaMusica(
              lista: domingo,
              actividadDelGrupo: ActividadMusicaVista.cocinar,
              posicion: 2,
              total: 2,
              alPonerPrimero: () => veces++,
            ),
            estilo: estilo,
            brillo: brillo,
          );
          final boton = find.byKey(
            const ValueKey('musica-primero-lista-domingo'),
          );
          expect(tester.getSize(boton).height, greaterThanOrEqualTo(48));
          await tester.tap(boton);
          expect(veces, 1);
          await montarMusica(
            tester,
            FilaListaMusica(
              lista: domingo,
              actividadDelGrupo: ActividadMusicaVista.cocinar,
              posicion: 1,
              total: 2,
              alPonerPrimero: () {},
            ),
            estilo: estilo,
            brillo: brillo,
          );
          expect(find.text(TextosMusica.ponerPrimero), findsNothing);
          await desmontar(tester);
        });

        testWidgets('el menú ofrece Editar y Quitar', (tester) async {
          final acciones = <String>[];
          await montarMusica(
            tester,
            FilaListaMusica(
              lista: domingo,
              actividadDelGrupo: ActividadMusicaVista.cocinar,
              posicion: 1,
              total: 1,
              alEditar: () => acciones.add('editar'),
              alQuitar: () => acciones.add('quitar'),
            ),
            estilo: estilo,
            brillo: brillo,
          );
          final menu = find.byKey(const ValueKey('musica-menu-lista-domingo'));
          expect(tester.getSize(menu).height, greaterThanOrEqualTo(48));
          expect(tester.getSize(menu).width, greaterThanOrEqualTo(48));
          await tester.tap(menu);
          await tester.pumpAndSettle();
          expect(find.text('Editar'), findsOneWidget);
          expect(find.text('Quitar'), findsOneWidget);
          await tester.tap(find.text('Quitar'));
          await tester.pumpAndSettle();
          await tester.tap(menu);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Editar'));
          await tester.pumpAndSettle();
          expect(acciones, ['quitar', 'editar']);
          await desmontar(tester);
        });

        testWidgets('sin acciones no hay menú', (tester) async {
          await montarMusica(
            tester,
            const FilaListaMusica(
              lista: domingo,
              actividadDelGrupo: ActividadMusicaVista.cocinar,
              posicion: 1,
              total: 1,
            ),
            estilo: estilo,
            brillo: brillo,
          );
          expect(find.byIcon(Icons.more_vert), findsNothing);
          await desmontar(tester);
        });

        testWidgets('anuncia una sola frase y el botón por separado', (
          tester,
        ) async {
          final handle = tester.ensureSemantics();
          await montarMusica(
            tester,
            FilaListaMusica(
              lista: cocinaTranquila,
              actividadDelGrupo: ActividadMusicaVista.cocinar,
              posicion: 1,
              total: 2,
              alAbrir: () {},
            ),
            estilo: estilo,
            brillo: brillo,
          );
          final e = etiquetasAccesibles(tester);
          expect(
            e,
            contains(
              'Lista Cocina tranquila, de Amazon Music, para Cocinar y Leer, '
              'principal: Cocinar, posición 1 de 2, sugerida para Cocinar',
            ),
          );
          expect(
            e,
            contains(
              'Abrir lista Cocina tranquila, de Amazon Music. Se abre en otra '
              'app',
            ),
          );
          handle.dispose();
          await desmontar(tester);
        });

        testWidgets('si no se pudo abrir, avisa y deja copiar el enlace', (
          tester,
        ) async {
          var copiado = 0;
          await montarMusica(
            tester,
            FilaListaMusica(
              lista: domingo,
              actividadDelGrupo: ActividadMusicaVista.cocinar,
              posicion: 1,
              total: 1,
              noSePudoAbrir: true,
              alAbrir: () {},
              alCopiarEnlace: () => copiado++,
            ),
            estilo: estilo,
            brillo: brillo,
          );
          expect(
            textosVisibles(tester),
            contains('Aviso: ${TextosMusica.noSePudoAbrir}'),
          );
          final copiar = find.byKey(const ValueKey('musica-copiar-enlace'));
          expect(tester.getSize(copiar).height, greaterThanOrEqualTo(48));
          await tester.tap(copiar);
          expect(copiado, 1);
          await desmontar(tester);
        });
      });

      group('pantalla Música · $nombre', () {
        testWidgets('línea honesta, grupos y botón para agregar', (
          tester,
        ) async {
          final agregadas = <ActividadMusicaVista?>[];
          await montarMusica(
            tester,
            ListaMusicaPorActividad(
              grupos: const [
                GrupoMusicaVista(
                  actividad: ActividadMusicaVista.bicicleta,
                  listas: [rodada],
                ),
                _grupoCocinar,
                GrupoMusicaVista(actividad: ActividadMusicaVista.trabajar),
              ],
              alAbrir: (_) {},
              alAgregar: agregadas.add,
            ),
            estilo: estilo,
            brillo: brillo,
          );
          final t = textosVisibles(tester);
          expect(t, contains(TextosMusica.introduccion));
          expect(t, contains('Bicicleta'));
          expect(t, contains('Cocinar'));
          expect(t, contains('Aún no tienes música para trabajar.'));
          // «Agregar una lista» del grupo vacío y el de abajo.
          await tester.tap(
            find.byKey(const ValueKey('musica-agregar-trabajar')),
          );
          await tester.tap(find.byKey(const ValueKey('musica-agregar')));
          expect(agregadas, [ActividadMusicaVista.trabajar, null]);
          await desmontar(tester);
        });

        testWidgets('los callbacks llevan el id de la lista y la actividad', (
          tester,
        ) async {
          final abiertas = <String>[];
          final primeras = <String>[];
          final quitadas = <String>[];
          await montarMusica(
            tester,
            ListaMusicaPorActividad(
              grupos: const [_grupoCocinar],
              alAbrir: abiertas.add,
              alPonerPrimero: (id, a) => primeras.add('$id/${a.id}'),
              alQuitar: quitadas.add,
            ),
            estilo: estilo,
            brillo: brillo,
          );
          await tester.tap(
            find.byKey(const ValueKey('musica-abrir-lista-domingo')),
          );
          await tester.tap(
            find.byKey(const ValueKey('musica-primero-lista-domingo')),
          );
          expect(abiertas, ['lista-domingo']);
          expect(primeras, ['lista-domingo/cocinar']);
          // La primera del grupo no ofrece «Poner primero».
          expect(
            find.byKey(const ValueKey('musica-primero-lista-cocina')),
            findsNothing,
          );
          await desmontar(tester);
        });

        testWidgets('una lista de varias actividades aparece en cada grupo', (
          tester,
        ) async {
          await montarMusica(
            tester,
            ListaMusicaPorActividad(
              grupos: const [
                _grupoCocinar,
                GrupoMusicaVista(
                  actividad: ActividadMusicaVista.leer,
                  listas: [cocinaTranquila],
                ),
              ],
              alAbrir: (_) {},
            ),
            estilo: estilo,
            brillo: brillo,
          );
          expect(find.text('Cocina tranquila'), findsNWidgets(2));
          await desmontar(tester);
        });

        testWidgets('solo la lista que no abrió muestra el aviso', (
          tester,
        ) async {
          await montarMusica(
            tester,
            ListaMusicaPorActividad(
              grupos: const [_grupoCocinar],
              idNoSePudoAbrir: 'lista-domingo',
              alAbrir: (_) {},
              alCopiarEnlace: (_) {},
            ),
            estilo: estilo,
            brillo: brillo,
          );
          expect(
            find.text('Aviso: ${TextosMusica.noSePudoAbrir}'),
            findsOneWidget,
          );
          await desmontar(tester);
        });

        testWidgets('vacío: dice cómo empezar y agrega con un toque', (
          tester,
        ) async {
          final agregadas = <ActividadMusicaVista?>[];
          await montarMusica(
            tester,
            ListaMusicaPorActividad(
              grupos: const [],
              estado: EstadoVistaMusica.vacio,
              alAgregar: agregadas.add,
            ),
            estilo: estilo,
            brillo: brillo,
          );
          final t = textosVisibles(tester);
          expect(t, contains(TextosMusica.vacio));
          expect(t, contains(TextosMusica.vacioDetalle));
          await tester.tap(find.text(TextosMusica.agregarUnaLista));
          expect(agregadas, [null]);
          await desmontar(tester);
        });

        testWidgets('todos los grupos sin listas también es vacío', (
          tester,
        ) async {
          await montarMusica(
            tester,
            ListaMusicaPorActividad(
              grupos: const [
                GrupoMusicaVista(actividad: ActividadMusicaVista.cocinar),
              ],
              alAgregar: (_) {},
            ),
            estilo: estilo,
            brillo: brillo,
          );
          expect(textosVisibles(tester), contains(TextosMusica.vacio));
          await desmontar(tester);
        });

        testWidgets('cargando y error reemplazan las listas', (tester) async {
          await montarMusica(
            tester,
            const ListaMusicaPorActividad(
              grupos: [_grupoCocinar],
              estado: EstadoVistaMusica.cargando,
            ),
            estilo: estilo,
            brillo: brillo,
          );
          expect(textosVisibles(tester), contains(TextosMusica.cargando));
          expect(find.text('Domingo'), findsNothing);
          var veces = 0;
          await montarMusica(
            tester,
            ListaMusicaPorActividad(
              grupos: const [_grupoCocinar],
              estado: EstadoVistaMusica.error,
              alReintentar: () => veces++,
            ),
            estilo: estilo,
            brillo: brillo,
          );
          expect(textosVisibles(tester), contains(TextosMusica.errorGenerico));
          expect(find.text('Domingo'), findsNothing);
          await tester.tap(find.text(TextosMusica.reintentar));
          expect(veces, 1);
          await desmontar(tester);
        });

        testWidgets('sin conexión se siguen viendo las listas guardadas', (
          tester,
        ) async {
          await montarMusica(
            tester,
            ListaMusicaPorActividad(
              grupos: const [_grupoCocinar],
              estado: EstadoVistaMusica.sinConexion,
              alAbrir: (_) {},
            ),
            estilo: estilo,
            brillo: brillo,
          );
          expect(
            textosVisibles(tester),
            contains(TextosMusica.sinConexionGenerico),
          );
          expect(find.text('Domingo'), findsOneWidget);
          await desmontar(tester);
        });

        testWidgets('sin conexión y sin listas, lo dice y deja reintentar', (
          tester,
        ) async {
          await montarMusica(
            tester,
            ListaMusicaPorActividad(
              grupos: const [],
              estado: EstadoVistaMusica.sinConexion,
              alReintentar: () {},
            ),
            estilo: estilo,
            brillo: brillo,
          );
          expect(
            textosVisibles(tester),
            contains(TextosMusica.sinConexionGenerico),
          );
          expect(find.text(TextosMusica.reintentar), findsOneWidget);
          await desmontar(tester);
        });

        testWidgets('el título de cada grupo es un encabezado accesible', (
          tester,
        ) async {
          final handle = tester.ensureSemantics();
          await montarMusica(
            tester,
            ListaMusicaPorActividad(
              grupos: const [
                _grupoCocinar,
                GrupoMusicaVista(actividad: ActividadMusicaVista.trabajar),
              ],
              alAbrir: (_) {},
            ),
            estilo: estilo,
            brillo: brillo,
          );
          final e = etiquetasAccesibles(tester);
          expect(e, contains('Cocinar, 2 listas'));
          expect(e, contains('Trabajar, sin listas'));
          handle.dispose();
          await desmontar(tester);
        });
      });
    }
  }
}
