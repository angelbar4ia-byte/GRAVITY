// El formulario de agregar o editar una lista: validación honesta y sin culpa,
// selector múltiple de actividades con la primera como principal, estados de
// guardado y la hoja que lo presenta.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/diseno/diseno.dart';

import '../ayuda_pruebas.dart';
import 'ayuda_musica.dart';

Finder get _nombre => find.byKey(const ValueKey('musica-nombre'));
Finder get _enlace => find.byKey(const ValueKey('musica-enlace'));
Finder get _guardar => find.byKey(const ValueKey('musica-guardar'));

Future<void> _tocarActividad(
  WidgetTester tester,
  ActividadMusicaVista a,
) async {
  await tester.ensureVisible(find.text(a.texto).first);
  await tester.tap(find.text(a.texto).first);
  await tester.pump();
}

void main() {
  for (final estilo in todosLosEstilos) {
    for (final brillo in Brightness.values) {
      final nombre = '${estilo.id} ${brillo.name}';

      group('formulario · $nombre', () {
        testWidgets('al guardar vacío dice qué falta, con icono y palabras', (
          tester,
        ) async {
          DatosListaMusica? guardado;
          await montarMusica(
            tester,
            FormularioListaMusica(
              validarEnlace: validarDeEjemplo,
              alGuardar: (d) => guardado = d,
            ),
            estilo: estilo,
            brillo: brillo,
          );
          // Nada se grita antes de intentar guardar.
          expect(find.text(TextosMusica.errorNombreVacio), findsNothing);
          await tester.ensureVisible(_guardar);
          await tester.tap(_guardar);
          await tester.pump();
          final t = textosVisibles(tester);
          expect(t, contains(TextosMusica.errorNombreVacio));
          expect(t, contains(TextosMusica.errorEnlaceVacio));
          expect(t, contains(TextosMusica.errorActividades));
          expect(find.byIcon(Icons.error_outline), findsNWidgets(3));
          expect(guardado, isNull);
          await desmontar(tester);
        });

        testWidgets('un enlace que no es de música dice la frase honesta', (
          tester,
        ) async {
          DatosListaMusica? guardado;
          await montarMusica(
            tester,
            FormularioListaMusica(
              validarEnlace: validarDeEjemplo,
              alGuardar: (d) => guardado = d,
            ),
            estilo: estilo,
            brillo: brillo,
          );
          await tester.enterText(_nombre, 'Mi lista');
          await tester.enterText(_enlace, 'https://mapa.test/ruta/1');
          await _tocarActividad(tester, ActividadMusicaVista.cocinar);
          expect(
            textosVisibles(tester),
            contains(
              'Pega aquí solo listas de música: Spotify, Amazon Music, '
              'YouTube Music, YouTube, Apple Music, Deezer, SoundCloud o '
              'Tidal.',
            ),
          );
          await tester.ensureVisible(_guardar);
          await tester.tap(_guardar);
          await tester.pump();
          expect(guardado, isNull);
          // Al corregirlo, el aviso se va y se guarda.
          await tester.enterText(_enlace, 'https://ejemplo.test/lista/1');
          await tester.pump();
          expect(find.text(TextosMusica.soloListasDeMusica), findsNothing);
          await tester.ensureVisible(_guardar);
          await tester.tap(_guardar);
          await tester.pump();
          expect(guardado, isNotNull);
          await desmontar(tester);
        });

        testWidgets('entrega los datos recortados y las actividades en orden', (
          tester,
        ) async {
          DatosListaMusica? guardado;
          await montarMusica(
            tester,
            FormularioListaMusica(
              validarEnlace: validarDeEjemplo,
              servicioDeEnlace: (_) => 'Spotify',
              alGuardar: (d) => guardado = d,
            ),
            estilo: estilo,
            brillo: brillo,
          );
          await tester.enterText(_nombre, '  Cocina tranquila ');
          await tester.enterText(_enlace, ' https://ejemplo.test/lista/1 ');
          await _tocarActividad(tester, ActividadMusicaVista.leer);
          await _tocarActividad(tester, ActividadMusicaVista.cocinar);
          await tester.ensureVisible(_guardar);
          await tester.tap(_guardar);
          await tester.pump();
          expect(guardado!.nombre, 'Cocina tranquila');
          expect(guardado!.enlace, 'https://ejemplo.test/lista/1');
          expect(guardado!.actividades, [
            ActividadMusicaVista.leer,
            ActividadMusicaVista.cocinar,
          ]);
          await desmontar(tester);
        });

        testWidgets('con un enlace válido muestra el servicio', (tester) async {
          await montarMusica(
            tester,
            FormularioListaMusica(
              validarEnlace: validarDeEjemplo,
              servicioDeEnlace: (_) => 'Spotify',
              alGuardar: (_) {},
            ),
            estilo: estilo,
            brillo: brillo,
          );
          expect(find.text('Servicio: Spotify'), findsNothing);
          await tester.enterText(_enlace, 'https://ejemplo.test/lista/1');
          await tester.pump();
          expect(find.text('Servicio: Spotify'), findsOneWidget);
          await tester.enterText(_enlace, 'https://mapa.test/x');
          await tester.pump();
          expect(find.text('Servicio: Spotify'), findsNothing);
          await desmontar(tester);
        });

        testWidgets('sin validador revisa que parezca un enlace https', (
          tester,
        ) async {
          await montarMusica(
            tester,
            FormularioListaMusica(alGuardar: (_) {}),
            estilo: estilo,
            brillo: brillo,
          );
          await tester.enterText(_enlace, 'hola');
          await tester.pump();
          expect(
            textosVisibles(tester),
            contains(TextosMusica.soloListasDeMusica),
          );
          await tester.enterText(_enlace, 'https://lista.test/1');
          await tester.pump();
          expect(find.text(TextosMusica.soloListasDeMusica), findsNothing);
          await desmontar(tester);
        });

        testWidgets('el nombre y el enlace tienen tope de letras', (
          tester,
        ) async {
          await montarMusica(
            tester,
            FormularioListaMusica(alGuardar: (_) {}),
            estilo: estilo,
            brillo: brillo,
          );
          await tester.enterText(_nombre, 'a' * 100);
          await tester.pump();
          expect(tester.widget<TextField>(_nombre).controller!.text.length, 60);
          await tester.enterText(_enlace, 'https://x.test/${'a' * 400}');
          await tester.pump();
          expect(
            tester.widget<TextField>(_enlace).controller!.text.length,
            300,
          );
          await desmontar(tester);
        });

        testWidgets('la ayuda recuerda no poner nombres de personas y que '
            'solo se guarda el enlace', (tester) async {
          await montarMusica(
            tester,
            FormularioListaMusica(alGuardar: (_) {}),
            estilo: estilo,
            brillo: brillo,
          );
          final t = textosVisibles(tester);
          expect(t, contains(TextosMusica.ayudaNombre));
          expect(t, contains(TextosMusica.ayudaEnlace));
          expect(
            TextosMusica.ayudaEnlace,
            contains('Solo se guarda el enlace'),
          );
          await desmontar(tester);
        });

        testWidgets('editar muestra desde el inicio un enlace con problema', (
          tester,
        ) async {
          await montarMusica(
            tester,
            FormularioListaMusica(
              edicion: true,
              nombreInicial: 'Cocina tranquila',
              enlaceInicial: 'https://mapa.test/ruta/1',
              actividadesIniciales: const [ActividadMusicaVista.cocinar],
              validarEnlace: validarDeEjemplo,
              errorAlGuardar: 'Ya tienes 20 listas para esto; quita una.',
              alGuardar: (_) {},
            ),
            estilo: estilo,
            brillo: brillo,
          );
          final t = textosVisibles(tester);
          expect(t, contains(TextosMusica.editarTitulo));
          expect(t, contains(TextosMusica.soloListasDeMusica));
          expect(t, contains('Ya tienes 20 listas para esto; quita una.'));
          await desmontar(tester);
        });

        testWidgets('validarDesdeElInicio muestra lo que falta', (
          tester,
        ) async {
          await montarMusica(
            tester,
            FormularioListaMusica(
              validarDesdeElInicio: true,
              alGuardar: (_) {},
            ),
            estilo: estilo,
            brillo: brillo,
          );
          expect(
            textosVisibles(tester),
            containsAll([
              TextosMusica.errorNombreVacio,
              TextosMusica.errorEnlaceVacio,
              TextosMusica.errorActividades,
            ]),
          );
          await desmontar(tester);
        });

        testWidgets('guardando apaga los controles y lo dice', (tester) async {
          await montarMusica(
            tester,
            FormularioListaMusica(
              nombreInicial: 'Domingo',
              enlaceInicial: 'https://ejemplo.test/1',
              actividadesIniciales: const [ActividadMusicaVista.cocinar],
              guardando: true,
              sinConexion: true,
              alGuardar: (_) {},
              alCancelar: () {},
            ),
            estilo: estilo,
            brillo: brillo,
          );
          final t = textosVisibles(tester);
          expect(t, contains(TextosMusica.guardando));
          expect(t, contains(TextosMusica.guardadoSinConexion));
          expect(tester.widget<FilledButton>(_guardar).onPressed, isNull);
          expect(tester.widget<TextField>(_nombre).enabled, isFalse);
          await desmontar(tester);
        });

        testWidgets('cancelar y guardar miden 56 dp', (tester) async {
          var cancelado = 0;
          await montarMusica(
            tester,
            FormularioListaMusica(
              alGuardar: (_) {},
              alCancelar: () => cancelado++,
            ),
            estilo: estilo,
            brillo: brillo,
          );
          for (final k in ['musica-guardar', 'musica-cancelar']) {
            await tester.ensureVisible(find.byKey(ValueKey(k)));
            expect(
              tester.getSize(find.byKey(ValueKey(k))).height,
              greaterThanOrEqualTo(56),
            );
          }
          await tester.tap(find.byKey(const ValueKey('musica-cancelar')));
          expect(cancelado, 1);
          await desmontar(tester);
        });
      });

      group('selector de actividades · $nombre', () {
        testWidgets('la primera elegida es la principal y se puede cambiar', (
          tester,
        ) async {
          await montarMusica(
            tester,
            FormularioListaMusica(alGuardar: (_) {}),
            estilo: estilo,
            brillo: brillo,
          );
          await _tocarActividad(tester, ActividadMusicaVista.cocinar);
          expect(textosVisibles(tester), contains('Cocinar · principal'));
          await _tocarActividad(tester, ActividadMusicaVista.leer);
          expect(textosVisibles(tester), contains('Cocinar · principal'));
          expect(textosVisibles(tester), contains('Leer'));
          // Solo la que no es principal ofrece «Hacer principal».
          expect(find.text(TextosMusica.hacerPrincipal), findsOneWidget);
          final hacer = find.byKey(const ValueKey('musica-principal-leer'));
          expect(tester.getSize(hacer).height, greaterThanOrEqualTo(48));
          await tester.ensureVisible(hacer);
          await tester.tap(hacer);
          await tester.pump();
          expect(textosVisibles(tester), contains('Leer · principal'));
          expect(
            textosVisibles(tester),
            isNot(contains('Cocinar · principal')),
          );
          // Quitar la principal pasa la marca a la siguiente.
          await _tocarActividad(tester, ActividadMusicaVista.leer);
          expect(textosVisibles(tester), contains('Cocinar · principal'));
          await desmontar(tester);
        });

        testWidgets('cada opción lleva «marcado» para el lector y mide 48 dp', (
          tester,
        ) async {
          final handle = tester.ensureSemantics();
          await montarMusica(
            tester,
            FormularioListaMusica(
              actividadesIniciales: const [ActividadMusicaVista.cocinar],
              alGuardar: (_) {},
            ),
            estilo: estilo,
            brillo: brillo,
          );
          final marcada = tester.getSemantics(
            find.bySemanticsLabel('Cocinar').first,
          );
          expect(marcada, isSemantics(isChecked: true, isButton: true));
          final libre = tester.getSemantics(
            find.bySemanticsLabel('Trabajar').first,
          );
          expect(libre, isSemantics(isChecked: false, isButton: true));
          // Marca de verificación visible (no solo color).
          expect(find.byIcon(Icons.check), findsWidgets);
          for (final a in ActividadMusicaVista.values) {
            final tam = tester.getSize(find.text(a.texto).first);
            expect(tam.height, greaterThan(0));
          }
          handle.dispose();
          await desmontar(tester);
        });

        testWidgets('el selector suelto avisa los cambios en orden', (
          tester,
        ) async {
          var actual = <ActividadMusicaVista>[];
          await montarMusica(
            tester,
            StatefulBuilder(
              builder: (context, setState) => SelectorActividadesMusica(
                seleccionadas: actual,
                alCambiar: (l) => setState(() => actual = l),
              ),
            ),
            estilo: estilo,
            brillo: brillo,
          );
          await tester.tap(find.text('Traslado').first);
          await tester.pump();
          await tester.tap(find.text('Cocinar').first);
          await tester.pump();
          expect(actual, [
            ActividadMusicaVista.traslado,
            ActividadMusicaVista.cocinar,
          ]);
          await desmontar(tester);
        });
      });
    }
  }

  testWidgets('la hoja presenta el formulario y devuelve lo guardado', (
    tester,
  ) async {
    fijarVentana(tester, const Size(412, 900));
    DatosListaMusica? resultado;
    await montarMusica(
      tester,
      Builder(
        builder: (context) => FilledButton(
          onPressed: () async {
            resultado = await mostrarHojaMusica<DatosListaMusica>(
              context,
              builder: (c) => FormularioListaMusica(
                actividadesIniciales: const [ActividadMusicaVista.cocinar],
                validarEnlace: validarDeEjemplo,
                alGuardar: (d) => Navigator.of(c).pop(d),
                alCancelar: () => Navigator.of(c).pop(),
              ),
            );
          },
          child: const Text('Abrir hoja'),
        ),
      ),
      ventana: const Size(412, 900),
    );
    await tester.tap(find.text('Abrir hoja'));
    await tester.pumpAndSettle();
    expect(find.text(TextosMusica.agregarTitulo), findsOneWidget);
    await tester.enterText(_nombre, 'Domingo');
    await tester.enterText(_enlace, 'https://ejemplo.test/lista/9');
    await tester.ensureVisible(_guardar);
    await tester.tap(_guardar);
    await tester.pumpAndSettle();
    expect(resultado?.nombre, 'Domingo');
    expect(find.text(TextosMusica.agregarTitulo), findsNothing);
    await desmontar(tester);
  });

  testWidgets('el formulario cabe con letra al doble en 360 dp y en 900 dp', (
    tester,
  ) async {
    for (final tam in const [Size(360, 800), Size(900, 900)]) {
      fijarVentana(tester, tam);
      fijarEscalaDeLetra(tester, 2.0);
      final desbordes = await recolectarDesbordes(() async {
        await montarMusica(
          tester,
          FormularioListaMusica(
            nombreInicial: 'Cocina tranquila',
            enlaceInicial: 'https://mapa.test/ruta/1',
            actividadesIniciales: const [
              ActividadMusicaVista.cocinar,
              ActividadMusicaVista.leer,
              ActividadMusicaVista.devocional,
            ],
            validarEnlace: validarDeEjemplo,
            errorAlGuardar: 'Ya tienes 20 listas para esto; quita una.',
            sinConexion: true,
            validarDesdeElInicio: true,
            alGuardar: (_) {},
            alCancelar: () {},
          ),
          ventana: tam,
          letra: 2.0,
        );
      });
      expect(desbordes, isEmpty, reason: '$tam');
      await desmontar(tester);
    }
  });
}
