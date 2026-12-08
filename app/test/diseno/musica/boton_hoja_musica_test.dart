// El botón «Música» compartido (cuatro estados más cargando y error, compacto
// y grande) y la hoja «Música para…».
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/diseno/diseno.dart';

import '../ayuda_pruebas.dart';
import 'ayuda_musica.dart';

BotonMusica _boton(
  EstadoBotonMusica estado, {
  TamanoBotonMusica tamano = TamanoBotonMusica.compacto,
  bool masListas = false,
  VoidCallback? alAbrir,
  VoidCallback? alElegir,
  VoidCallback? alAgregar,
  VoidCallback? alCopiar,
  VoidCallback? alReintentar,
}) => BotonMusica(
  estado: estado,
  actividad: ActividadMusicaVista.cocinar,
  nombreDeLaLista: 'Cocina tranquila',
  servicioTexto: 'Amazon Music',
  tamano: tamano,
  hayMasListas: masListas,
  alAbrir: alAbrir,
  alElegirOtra: alElegir,
  alAgregar: alAgregar,
  alCopiarEnlace: alCopiar,
  alReintentar: alReintentar,
);

final _abrir = find.byKey(const ValueKey('musica-boton-abrir'));
final _elegir = find.byKey(const ValueKey('musica-boton-elegir'));
final _agregar = find.byKey(const ValueKey('musica-boton-agregar'));

void main() {
  test('el tamaño compacto mide 48 dp y el grande 64 dp', () {
    expect(TamanoBotonMusica.compacto.alto, 48);
    expect(TamanoBotonMusica.grande.alto, 64);
  });

  for (final estilo in todosLosEstilos) {
    for (final brillo in Brightness.values) {
      final nombre = '${estilo.id} ${brillo.name}';

      group('botón Música · $nombre', () {
        testWidgets('oculto no dibuja nada', (tester) async {
          await montarMusica(
            tester,
            _boton(EstadoBotonMusica.oculto),
            estilo: estilo,
            brillo: brillo,
          );
          expect(tester.getSize(find.byType(BotonMusica)), Size.zero);
          expect(textosVisibles(tester), isEmpty);
          expect(find.byType(OutlinedButton), findsNothing);
          await desmontar(tester);
        });

        testWidgets('con lista: «Música · nombre» y un toque la abre', (
          tester,
        ) async {
          var veces = 0;
          await montarMusica(
            tester,
            _boton(EstadoBotonMusica.conLista, alAbrir: () => veces++),
            estilo: estilo,
            brillo: brillo,
          );
          expect(textosVisibles(tester), contains('Música · Cocina tranquila'));
          expect(_elegir, findsNothing);
          await tester.tap(_abrir);
          expect(veces, 1);
          await desmontar(tester);
        });

        testWidgets('con más listas ofrece la flecha para elegir otra', (
          tester,
        ) async {
          var elegidas = 0;
          await montarMusica(
            tester,
            _boton(
              EstadoBotonMusica.conLista,
              masListas: true,
              alAbrir: () {},
              alElegir: () => elegidas++,
            ),
            estilo: estilo,
            brillo: brillo,
          );
          final tam = tester.getSize(_elegir);
          expect(tam.width, greaterThanOrEqualTo(48));
          expect(tam.height, greaterThanOrEqualTo(48));
          await tester.tap(_elegir);
          expect(elegidas, 1);
          await desmontar(tester);
        });

        testWidgets('sin lista de esa actividad dice «Agrega una lista»', (
          tester,
        ) async {
          var veces = 0;
          final handle = tester.ensureSemantics();
          await montarMusica(
            tester,
            _boton(EstadoBotonMusica.sinLista, alAgregar: () => veces++),
            estilo: estilo,
            brillo: brillo,
          );
          expect(textosVisibles(tester), contains('Agrega una lista'));
          // No cae en una lista de otra actividad: no hay botón de abrir.
          expect(_abrir, findsNothing);
          expect(
            etiquetasAccesibles(tester),
            contains('Agrega una lista de música para cocinar'),
          );
          await tester.tap(_agregar);
          expect(veces, 1);
          handle.dispose();
          await desmontar(tester);
        });

        testWidgets('no se pudo abrir: avisa y deja copiar el enlace', (
          tester,
        ) async {
          var copiado = 0;
          await montarMusica(
            tester,
            _boton(
              EstadoBotonMusica.noSePudoAbrir,
              alAbrir: () {},
              alCopiar: () => copiado++,
            ),
            estilo: estilo,
            brillo: brillo,
          );
          expect(
            textosVisibles(tester),
            contains('Aviso: ${TextosMusica.noSePudoAbrir}'),
          );
          expect(_abrir, findsOneWidget);
          await tester.tap(find.byKey(const ValueKey('musica-copiar-enlace')));
          expect(copiado, 1);
          await desmontar(tester);
        });

        testWidgets('cargando y error, con Reintentar', (tester) async {
          await montarMusica(
            tester,
            _boton(EstadoBotonMusica.cargando),
            estilo: estilo,
            brillo: brillo,
          );
          expect(textosVisibles(tester), contains(TextosMusica.cargandoBoton));
          var veces = 0;
          await montarMusica(
            tester,
            _boton(EstadoBotonMusica.error, alReintentar: () => veces++),
            estilo: estilo,
            brillo: brillo,
          );
          expect(textosVisibles(tester), contains(TextosMusica.errorBoton));
          await tester.tap(
            find.byKey(const ValueKey('musica-boton-reintentar')),
          );
          expect(veces, 1);
          await desmontar(tester);
        });

        testWidgets('reducir movimiento detiene el indicador de carga', (
          tester,
        ) async {
          await montarMusica(
            tester,
            _boton(EstadoBotonMusica.cargando),
            estilo: estilo,
            brillo: brillo,
            reducirMovimiento: true,
          );
          expect(
            tester
                .widget<CircularProgressIndicator>(
                  find.byType(CircularProgressIndicator),
                )
                .value,
            isNotNull,
          );
          await desmontar(tester);
        });

        for (final tam in TamanoBotonMusica.values) {
          testWidgets('${tam.name}: mide ${tam.alto.toInt()} dp o más, también '
              'con letra al doble', (tester) async {
            fijarVentana(tester, const Size(360, 800));
            final desbordes = await recolectarDesbordes(() async {
              await montarMusica(
                tester,
                _boton(
                  EstadoBotonMusica.conLista,
                  tamano: tam,
                  masListas: true,
                  alAbrir: () {},
                  alElegir: () {},
                ),
                estilo: estilo,
                brillo: brillo,
                sport: tam == TamanoBotonMusica.grande,
                ventana: const Size(360, 800),
                letra: 2.0,
              );
            });
            expect(desbordes, isEmpty);
            expect(
              tester.getSize(_abrir).height,
              greaterThanOrEqualTo(tam.alto),
            );
            expect(
              tester.getSize(_elegir).height,
              greaterThanOrEqualTo(tam.alto),
            );
            expect(
              tester.getSize(_elegir).width,
              greaterThanOrEqualTo(tam.alto),
            );
            await desmontar(tester);
          });
        }

        testWidgets('el botón se lee con nombre, servicio y «se abre en otra '
            'app»', (tester) async {
          final handle = tester.ensureSemantics();
          await montarMusica(
            tester,
            _boton(
              EstadoBotonMusica.conLista,
              masListas: true,
              alAbrir: () {},
              alElegir: () {},
            ),
            estilo: estilo,
            brillo: brillo,
          );
          final e = etiquetasAccesibles(tester);
          expect(
            e,
            contains(
              'Abrir música, Cocina tranquila, de Amazon Music, Se abre en '
              'otra app',
            ),
          );
          expect(e, contains('Elegir otra lista de música para cocinar'));
          handle.dispose();
          await desmontar(tester);
        });
      });

      group('hoja «Música para…» · $nombre', () {
        testWidgets('la sugerida va primero con su marca y un toque abre', (
          tester,
        ) async {
          final abiertas = <String>[];
          await montarMusica(
            tester,
            HojaMusicaPara(
              actividad: ActividadMusicaVista.cocinar,
              listas: const [cocinaTranquila, domingo],
              alAbrir: abiertas.add,
              alAgregar: () {},
            ),
            estilo: estilo,
            brillo: brillo,
          );
          final t = textosVisibles(tester);
          expect(t, contains('Música para cocinar'));
          expect(find.text(TextosMusica.sugerida), findsOneWidget);
          expect(
            tester.getTopLeft(find.text('Cocina tranquila')).dy,
            lessThan(tester.getTopLeft(find.text('Domingo')).dy),
          );
          await tester.tap(find.text('Domingo'));
          expect(abiertas, ['lista-domingo']);
          await desmontar(tester);
        });

        testWidgets('sin listas dice «Aún no tienes música para…» y deja '
            'agregar', (tester) async {
          var veces = 0;
          await montarMusica(
            tester,
            HojaMusicaPara(
              actividad: ActividadMusicaVista.trabajar,
              listas: const [],
              alAgregar: () => veces++,
            ),
            estilo: estilo,
            brillo: brillo,
          );
          expect(
            textosVisibles(tester),
            contains('Aún no tienes música para trabajar.'),
          );
          await tester.tap(find.text(TextosMusica.agregaUnaLista));
          expect(veces, 1);
          await desmontar(tester);
        });

        testWidgets('estados: cargando, error y no se pudo abrir', (
          tester,
        ) async {
          await montarMusica(
            tester,
            const HojaMusicaPara(
              actividad: ActividadMusicaVista.leer,
              listas: [],
              estado: EstadoVistaMusica.cargando,
            ),
            estilo: estilo,
            brillo: brillo,
          );
          expect(textosVisibles(tester), contains(TextosMusica.cargando));
          await montarMusica(
            tester,
            HojaMusicaPara(
              actividad: ActividadMusicaVista.cocinar,
              listas: const [domingo],
              idNoSePudoAbrir: 'lista-domingo',
              alAbrir: (_) {},
              alCopiarEnlace: () {},
            ),
            estilo: estilo,
            brillo: brillo,
          );
          expect(
            textosVisibles(tester),
            contains('Aviso: ${TextosMusica.noSePudoAbrir}'),
          );
          await desmontar(tester);
        });

        testWidgets('cada fila mide 56 dp o más y se lee como botón', (
          tester,
        ) async {
          final handle = tester.ensureSemantics();
          await montarMusica(
            tester,
            HojaMusicaPara(
              actividad: ActividadMusicaVista.cocinar,
              listas: const [cocinaTranquila, domingo],
              alAbrir: (_) {},
              alAgregar: () {},
              alCerrar: () {},
            ),
            estilo: estilo,
            brillo: brillo,
          );
          for (final n in ['Cocina tranquila', 'Domingo']) {
            final fila = find.ancestor(
              of: find.text(n),
              matching: find.byType(InkWell),
            );
            expect(tester.getSize(fila.first).height, greaterThanOrEqualTo(56));
          }
          expect(
            etiquetasAccesibles(tester),
            contains(
              'Abrir lista Cocina tranquila, de Amazon Music. Se abre en otra '
              'app. Sugerida para Cocinar',
            ),
          );
          handle.dispose();
          await desmontar(tester);
        });
      });
    }
  }
}
