// La tarjeta del modo pareja (D31): las seis fases, el interruptor, la oferta,
// la confirmación de dejar de compartir, los estados y el tamaño de los
// controles, en los cuatro estilos del catálogo.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/diseno/diseno.dart';

import '../ayuda_pruebas.dart';
import 'ayuda_pareja.dart';

const _marina = OfertaParejaVista(id: 'persona-1', nombre: 'Marina');
const _lucia = OfertaParejaVista(id: 'persona-2', nombre: 'Lucía');

Finder get _interruptor => find.byKey(const ValueKey('pareja-interruptor'));

bool? _interruptorActivo(WidgetTester t) =>
    t.widget<SwitchListTile>(_interruptor).onChanged == null ? null : true;

void main() {
  test('hay cuatro estilos en el catálogo real', () {
    expect(todosLosEstilos.map((e) => e.id).toSet(), hasLength(4));
  });

  group('fase noDisponible', () {
    testWidgets('no dibuja nada (tablet pública)', (tester) async {
      await montarPareja(
        tester,
        const TarjetaModoPareja(
          fase: FasePareja.noDisponible,
          nombreDeLaPareja: 'Marina',
          ofertas: [_marina],
        ),
      );
      expect(find.byType(TarjetaModulo), findsNothing);
      expect(find.byType(Switch), findsNothing);
      expect(find.text('Marina'), findsNothing);
      expect(textosVisibles(tester), isEmpty);
      expect(tester.getSize(find.byType(TarjetaModoPareja)), Size.zero);
      await desmontar(tester);
    });

    testWidgets('tampoco con un estado de error o cargando', (tester) async {
      await montarPareja(
        tester,
        const TarjetaModoPareja(
          fase: FasePareja.noDisponible,
          estado: EstadoVistaPareja.error,
        ),
      );
      expect(textosVisibles(tester), isEmpty);
      await desmontar(tester);
    });
  });

  for (final estilo in todosLosEstilos) {
    for (final brillo in Brightness.values) {
      final nombre = '${estilo.id} ${brillo.name}';

      group('apagado · $nombre', () {
        testWidgets('dice qué se compartiría y qué nunca, sin nombres', (
          tester,
        ) async {
          await montarPareja(
            tester,
            TarjetaModoPareja(
              fase: FasePareja.apagado,
              // Un nombre que no debe verse: sin vínculo no hay pareja.
              nombreDeLaPareja: 'Marina',
              candidatas: const [_marina],
              alConceder: (_) {},
            ),
            estilo: estilo,
            brillo: brillo,
          );
          final t = textosVisibles(tester);
          expect(t, contains(TextosPareja.interruptor));
          expect(t, contains(TextosPareja.estadoApagado));
          expect(t, contains(TextosPareja.seCompartiria));
          expect(t, contains(TextosPareja.nuncaSeComparte));
          expect(t, contains(TextosPareja.dosAceptan));
          for (final p in ['día', 'hora', 'duración prevista']) {
            expect(TextosPareja.seCompartiria, contains(p));
          }
          for (final p in loQueNuncaSeComparte) {
            expect(TextosPareja.nuncaSeComparte, contains(p));
          }
          expect(t.any((x) => x.contains('Marina')), isFalse);
          await desmontar(tester);
        });

        testWidgets('con una candidata, el interruptor la ofrece', (
          tester,
        ) async {
          final ids = <String>[];
          await montarPareja(
            tester,
            TarjetaModoPareja(
              fase: FasePareja.apagado,
              candidatas: const [_marina],
              alConceder: ids.add,
            ),
            estilo: estilo,
            brillo: brillo,
          );
          expect(_interruptorActivo(tester), isTrue);
          await tester.tap(_interruptor);
          await tester.pump();
          expect(ids, ['persona-1']);
          await desmontar(tester);
        });

        testWidgets('con varias, hay que elegir primero', (tester) async {
          final ids = <String>[];
          await montarPareja(
            tester,
            TarjetaModoPareja(
              fase: FasePareja.apagado,
              candidatas: const [_marina, _lucia],
              alConceder: ids.add,
            ),
            estilo: estilo,
            brillo: brillo,
          );
          expect(_interruptorActivo(tester), isNull);
          expect(
            textosVisibles(tester),
            contains(TextosPareja.elegirParejaAyuda),
          );
          await tester.tap(find.text('Lucía'));
          await tester.pump();
          expect(_interruptorActivo(tester), isTrue);
          expect(
            textosVisibles(tester),
            isNot(contains(TextosPareja.elegirParejaAyuda)),
          );
          await tester.tap(_interruptor);
          await tester.pump();
          expect(ids, ['persona-2']);
          await desmontar(tester);
        });

        testWidgets('la opción elegida lo dice con palabras, no solo color', (
          tester,
        ) async {
          final handle = tester.ensureSemantics();
          await montarPareja(
            tester,
            TarjetaModoPareja(
              fase: FasePareja.apagado,
              candidatas: const [_marina, _lucia],
              alConceder: (_) {},
            ),
            estilo: estilo,
            brillo: brillo,
          );
          await tester.tap(find.text('Marina'));
          await tester.pump();
          expect(find.byIcon(Icons.check), findsOneWidget);
          final nodo = tester.getSemantics(
            find.bySemanticsLabel(FrasesPareja.elegirA('Marina')),
          );
          expect(nodo, isSemantics(isSelected: true));
          handle.dispose();
          await desmontar(tester);
        });

        testWidgets('sin otra persona en el hogar lo dice y no se activa', (
          tester,
        ) async {
          await montarPareja(
            tester,
            TarjetaModoPareja(fase: FasePareja.apagado, alConceder: (_) {}),
            estilo: estilo,
            brillo: brillo,
          );
          expect(_interruptorActivo(tester), isNull);
          expect(textosVisibles(tester), contains(TextosPareja.sinCandidatas));
          await desmontar(tester);
        });

        testWidgets('en la laptop solo ve: no se activa y lo explica', (
          tester,
        ) async {
          await montarPareja(
            tester,
            TarjetaModoPareja(
              fase: FasePareja.apagado,
              candidatas: const [_marina],
              puedeActivar: false,
              alConceder: (_) {},
            ),
            estilo: estilo,
            brillo: brillo,
          );
          expect(_interruptorActivo(tester), isNull);
          expect(
            textosVisibles(tester),
            contains(TextosPareja.soloVerDesdeLaptop),
          );
          await desmontar(tester);
        });
      });

      group('esperando · $nombre', () {
        testWidgets('dice «Esperando a que acepte» y que aún no hay nada', (
          tester,
        ) async {
          await montarPareja(
            tester,
            TarjetaModoPareja(
              fase: FasePareja.esperando,
              invitadaA: 'Marina',
              alRevocar: () {},
            ),
            estilo: estilo,
            brillo: brillo,
          );
          final t = textosVisibles(tester);
          expect(t, contains('Esperando a que acepte'));
          expect(t, contains(TextosPareja.esperandoDetalle));
          expect(t, contains(FrasesPareja.seLoOfreciste('Marina')));
          expect(t, contains(TextosPareja.retirarOferta));
          expect(tester.widget<SwitchListTile>(_interruptor).value, isTrue);
          await desmontar(tester);
        });

        testWidgets('retirar pide confirmación y no borra nada que no hay', (
          tester,
        ) async {
          var revocado = 0;
          await montarPareja(
            tester,
            TarjetaModoPareja(
              fase: FasePareja.esperando,
              alRevocar: () => revocado++,
            ),
            estilo: estilo,
            brillo: brillo,
          );
          await tester.tap(find.byKey(const ValueKey('pareja-retirar')));
          await tester.pumpAndSettle();
          expect(
            find.text(TextosPareja.confirmaCuerpoEsperando),
            findsOneWidget,
          );
          expect(revocado, 0);
          await tester.tap(find.text(TextosPareja.confirmaMantener));
          await tester.pumpAndSettle();
          expect(revocado, 0);
          await tester.tap(find.byKey(const ValueKey('pareja-retirar')));
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(const ValueKey('pareja-confirmar-dejar')),
          );
          await tester.pumpAndSettle();
          expect(revocado, 1);
          await desmontar(tester);
        });
      });

      group('con oferta · $nombre', () {
        testWidgets('aceptar y rechazar llevan el id de quien ofreció', (
          tester,
        ) async {
          final aceptadas = <String>[];
          final rechazadas = <String>[];
          await montarPareja(
            tester,
            TarjetaModoPareja(
              fase: FasePareja.conOferta,
              ofertas: const [_marina, _lucia],
              alConceder: aceptadas.add,
              alRechazar: rechazadas.add,
            ),
            estilo: estilo,
            brillo: brillo,
          );
          final t = textosVisibles(tester);
          expect(t, contains(FrasesPareja.ofertaDe('Marina')));
          expect(t, contains(FrasesPareja.ofertaDe('Lucía')));
          expect(t, contains(TextosPareja.aunNoSeComparteNada));
          await tester.tap(
            find.byKey(const ValueKey('pareja-aceptar-persona-2')),
          );
          await tester.tap(
            find.byKey(const ValueKey('pareja-rechazar-persona-1')),
          );
          await tester.pump();
          expect(aceptadas, ['persona-2']);
          expect(rechazadas, ['persona-1']);
          await desmontar(tester);
        });

        testWidgets('en la laptop no se acepta, pero se puede rechazar', (
          tester,
        ) async {
          final rechazadas = <String>[];
          await montarPareja(
            tester,
            TarjetaModoPareja(
              fase: FasePareja.conOferta,
              ofertas: const [_marina],
              puedeActivar: false,
              alConceder: (_) {},
              alRechazar: rechazadas.add,
            ),
            estilo: estilo,
            brillo: brillo,
          );
          expect(
            tester
                .widget<FilledButton>(
                  find.byKey(const ValueKey('pareja-aceptar-persona-1')),
                )
                .onPressed,
            isNull,
          );
          expect(
            textosVisibles(tester),
            contains(TextosPareja.necesitasElTelefono),
          );
          await tester.tap(
            find.byKey(const ValueKey('pareja-rechazar-persona-1')),
          );
          expect(rechazadas, ['persona-1']);
          await desmontar(tester);
        });

        testWidgets('los botones tienen etiqueta con el nombre', (
          tester,
        ) async {
          final handle = tester.ensureSemantics();
          await montarPareja(
            tester,
            TarjetaModoPareja(
              fase: FasePareja.conOferta,
              ofertas: const [_marina],
              alConceder: (_) {},
              alRechazar: (_) {},
            ),
            estilo: estilo,
            brillo: brillo,
          );
          final e = etiquetasAccesibles(tester);
          expect(e, contains(FrasesPareja.aceptarOfertaDe('Marina')));
          expect(e, contains(FrasesPareja.rechazarOfertaDe('Marina')));
          handle.dispose();
          await desmontar(tester);
        });
      });

      group('activo · $nombre', () {
        testWidgets('dice con quién, qué se comparte y qué nunca', (
          tester,
        ) async {
          await montarPareja(
            tester,
            TarjetaModoPareja(
              fase: FasePareja.activo,
              nombreDeLaPareja: 'Marina',
              alRevocar: () {},
            ),
            estilo: estilo,
            brillo: brillo,
          );
          final t = textosVisibles(tester);
          expect(t, contains('Compartiendo con Marina'));
          expect(t, contains(TextosPareja.seComparte));
          expect(t, contains(TextosPareja.nuncaSeComparte));
          expect(t, contains(TextosPareja.dejarDeCompartir));
          await desmontar(tester);
        });

        testWidgets('sin nombre dice «tu pareja»', (tester) async {
          await montarPareja(
            tester,
            TarjetaModoPareja(fase: FasePareja.activo, alRevocar: () {}),
            estilo: estilo,
            brillo: brillo,
          );
          expect(
            textosVisibles(tester),
            contains('Compartiendo con tu pareja'),
          );
          await desmontar(tester);
        });

        testWidgets('dejar de compartir explica y pide confirmación', (
          tester,
        ) async {
          var revocado = 0;
          await montarPareja(
            tester,
            TarjetaModoPareja(
              fase: FasePareja.activo,
              nombreDeLaPareja: 'Marina',
              alRevocar: () => revocado++,
            ),
            estilo: estilo,
            brillo: brillo,
          );
          await tester.tap(find.byKey(const ValueKey('pareja-dejar')));
          await tester.pumpAndSettle();
          expect(revocado, 0);
          expect(find.text('¿Dejar de compartir con Marina?'), findsOneWidget);
          expect(find.text(TextosPareja.confirmaCuerpoActivo), findsOneWidget);
          expect(TextosPareja.confirmaCuerpoActivo, contains('para las dos'));
          expect(TextosPareja.confirmaCuerpoActivo, contains('se borra'));
          // «Seguir compartiendo» no cambia nada.
          await tester.tap(find.text(TextosPareja.confirmaSeguir));
          await tester.pumpAndSettle();
          expect(revocado, 0);
          expect(find.text(TextosPareja.confirmaCuerpoActivo), findsNothing);
          // Confirmar sí.
          await tester.tap(find.byKey(const ValueKey('pareja-dejar')));
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(const ValueKey('pareja-confirmar-dejar')),
          );
          await tester.pumpAndSettle();
          expect(revocado, 1);
          await desmontar(tester);
        });

        testWidgets('apagar el interruptor también pide confirmación', (
          tester,
        ) async {
          var revocado = 0;
          await montarPareja(
            tester,
            TarjetaModoPareja(
              fase: FasePareja.activo,
              nombreDeLaPareja: 'Marina',
              alRevocar: () => revocado++,
            ),
            estilo: estilo,
            brillo: brillo,
          );
          await tester.tap(_interruptor);
          await tester.pumpAndSettle();
          expect(revocado, 0);
          expect(find.text(TextosPareja.confirmaCuerpoActivo), findsOneWidget);
          // Tocar fuera del diálogo no revoca.
          await tester.tapAt(const Offset(2, 2));
          await tester.pumpAndSettle();
          expect(revocado, 0);
          await desmontar(tester);
        });

        testWidgets('sin permiso para revocar no hay botón ni interruptor', (
          tester,
        ) async {
          await montarPareja(
            tester,
            const TarjetaModoPareja(
              fase: FasePareja.activo,
              nombreDeLaPareja: 'Marina',
              puedeRevocar: false,
            ),
            estilo: estilo,
            brillo: brillo,
          );
          expect(find.byKey(const ValueKey('pareja-dejar')), findsNothing);
          expect(_interruptorActivo(tester), isNull);
          await desmontar(tester);
        });
      });

      group('estados · $nombre', () {
        testWidgets('sin conexión: no supone nada y deja reintentar', (
          tester,
        ) async {
          var veces = 0;
          await montarPareja(
            tester,
            TarjetaModoPareja(
              fase: FasePareja.sinConexion,
              alReintentar: () => veces++,
            ),
            estilo: estilo,
            brillo: brillo,
          );
          expect(textosVisibles(tester), contains(TextosPareja.sinConexion));
          expect(find.byType(Switch), findsNothing);
          await tester.tap(find.text(TextosPareja.reintentar));
          expect(veces, 1);
          await desmontar(tester);
        });

        testWidgets('cargando y error reemplazan el cuerpo', (tester) async {
          await montarPareja(
            tester,
            const TarjetaModoPareja(
              fase: FasePareja.apagado,
              estado: EstadoVistaPareja.cargando,
            ),
            estilo: estilo,
            brillo: brillo,
          );
          expect(textosVisibles(tester), contains(TextosPareja.cargando));
          expect(find.byType(Switch), findsNothing);
          var veces = 0;
          await montarPareja(
            tester,
            TarjetaModoPareja(
              fase: FasePareja.activo,
              estado: EstadoVistaPareja.error,
              alReintentar: () => veces++,
            ),
            estilo: estilo,
            brillo: brillo,
          );
          expect(textosVisibles(tester), contains(TextosPareja.errorGenerico));
          await tester.tap(find.text(TextosPareja.reintentar));
          expect(veces, 1);
          await desmontar(tester);
        });

        testWidgets('reducir movimiento detiene el indicador de carga', (
          tester,
        ) async {
          await montarPareja(
            tester,
            const TarjetaModoPareja(
              fase: FasePareja.apagado,
              estado: EstadoVistaPareja.cargando,
            ),
            estilo: estilo,
            brillo: brillo,
            reducirMovimiento: true,
          );
          final indicador = tester.widget<CircularProgressIndicator>(
            find.byType(CircularProgressIndicator),
          );
          expect(indicador.value, isNotNull);
          await desmontar(tester);
        });
      });

      testWidgets('los botones miden 48 dp o más · $nombre', (tester) async {
        await montarPareja(
          tester,
          TarjetaModoPareja(
            fase: FasePareja.conOferta,
            ofertas: const [_marina],
            alConceder: (_) {},
            alRechazar: (_) {},
          ),
          estilo: estilo,
          brillo: brillo,
        );
        for (final b in [
          ...tester.widgetList(find.byType(FilledButton)),
          ...tester.widgetList(find.byType(OutlinedButton)),
        ]) {
          final tam = tester.getSize(find.byWidget(b));
          expect(tam.height, greaterThanOrEqualTo(48));
          expect(tam.width, greaterThanOrEqualTo(48));
        }
        await montarPareja(
          tester,
          TarjetaModoPareja(
            fase: FasePareja.activo,
            nombreDeLaPareja: 'Marina',
            alRevocar: () {},
          ),
          estilo: estilo,
          brillo: brillo,
        );
        expect(
          tester.getSize(find.byKey(const ValueKey('pareja-dejar'))).height,
          greaterThanOrEqualTo(48),
        );
        expect(tester.getSize(_interruptor).height, greaterThanOrEqualTo(48));
        await desmontar(tester);
      });
    }
  }

  testWidgets('el diálogo cabe con letra al doble en 360 dp', (tester) async {
    fijarVentana(tester, const Size(360, 800));
    fijarEscalaDeLetra(tester, 2.0);
    final desbordes = await recolectarDesbordes(() async {
      await montarPareja(
        tester,
        TarjetaModoPareja(
          fase: FasePareja.activo,
          nombreDeLaPareja: 'Marina',
          alRevocar: () {},
        ),
        ventana: const Size(360, 800),
        letra: 2.0,
      );
      await tester.ensureVisible(find.byKey(const ValueKey('pareja-dejar')));
      await tester.tap(find.byKey(const ValueKey('pareja-dejar')));
      await tester.pumpAndSettle();
    });
    expect(desbordes, isEmpty);
    expect(find.text(TextosPareja.confirmaCuerpoActivo), findsOneWidget);
    await desmontar(tester);
  });

  testWidgets('el contenido de la confirmación se lee de corrido', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await montarPareja(
      tester,
      ConfirmacionDejarDeCompartir(
        nombre: 'Marina',
        alConfirmar: () {},
        alCancelar: () {},
      ),
    );
    final e = etiquetasAccesibles(tester);
    expect(e.any((x) => x.contains('¿Dejar de compartir con Marina?')), isTrue);
    expect(e.any((x) => x.contains('Se cierra para las dos')), isTrue);
    handle.dispose();
    await desmontar(tester);
  });
}
