// Las filas de salida compartida (la de mi pareja, solo lectura, y la mía con
// su «por compartir») y el aviso amable del caso 55000.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/diseno/diseno.dart';

import 'ayuda_pareja.dart';

/// Martes 8 de diciembre de 2026.
final _hoy = DateTime(2026, 12, 8);

SalidaParejaVista _sabado({
  int inicio = 480,
  int duracion = 240,
  String? nombre = 'Marina',
  bool porCompartir = false,
}) => SalidaParejaVista(
  fecha: DateTime(2026, 12, 12),
  inicioMin: inicio,
  duracionMin: duracion,
  nombre: nombre,
  porCompartir: porCompartir,
);

void main() {
  group('textos de la salida', () {
    test('la hora se dice sin cero a la izquierda', () {
      expect(textoHoraPareja(480), '8:00');
      expect(textoHoraPareja(785), '13:05');
      expect(textoHoraPareja(0), '0:00');
      expect(textoHoraPareja(30), '0:30');
    });

    test('la duración es «unas N h» o «unos N min»', () {
      expect(textoDuracionPareja(240), 'unas 4 h');
      expect(textoDuracionPareja(150), 'unas 2 h 30 min');
      expect(textoDuracionPareja(120), 'unas 2 h');
      expect(textoDuracionPareja(90), 'unos 90 min');
      expect(textoDuracionPareja(60), 'unos 60 min');
      expect(textoDuracionPareja(30), 'unos 30 min');
    });

    test('el día es hoy, mañana, el sábado o la fecha completa', () {
      expect(textoCuandoPareja(DateTime(2026, 12, 8), _hoy), 'hoy');
      expect(textoCuandoPareja(DateTime(2026, 12, 9), _hoy), 'mañana');
      expect(textoCuandoPareja(DateTime(2026, 12, 12), _hoy), 'el sábado');
      expect(
        textoCuandoPareja(DateTime(2026, 12, 15), _hoy),
        'el martes 15 de diciembre',
      );
      expect(
        textoCuandoPareja(DateTime(2026, 12, 19), _hoy),
        'el sábado 19 de diciembre',
      );
      // Una hora tardía del mismo día sigue siendo hoy.
      expect(
        textoCuandoPareja(DateTime(2026, 12, 8, 23, 59), DateTime(2026, 12, 8)),
        'hoy',
      );
    });
  });

  for (final estilo in todosLosEstilos) {
    for (final brillo in Brightness.values) {
      final nombre = '${estilo.id} ${brillo.name}';

      group('fila de la salida de mi pareja · $nombre', () {
        testWidgets('dice «Mi pareja sale el sábado a las 8:00, unas 4 h»', (
          tester,
        ) async {
          await montarPareja(
            tester,
            FilaSalidaDeLaPareja(salida: _sabado(), hoy: _hoy),
            estilo: estilo,
            brillo: brillo,
          );
          expect(
            textosVisibles(tester),
            contains('Mi pareja sale el sábado a las 8:00, unas 4 h'),
          );
          expect(textosVisibles(tester), contains('Lo comparte Marina'));
          await desmontar(tester);
        });

        testWidgets('es solo lectura: nada que tocar y se lee completa', (
          tester,
        ) async {
          final handle = tester.ensureSemantics();
          await montarPareja(
            tester,
            FilaSalidaDeLaPareja(salida: _sabado(), hoy: _hoy),
            estilo: estilo,
            brillo: brillo,
          );
          expect(find.byType(InkWell), findsNothing);
          expect(find.byType(ButtonStyleButton), findsNothing);
          expect(
            etiquetasAccesibles(tester),
            contains(
              'Mi pareja sale el sábado a las 8:00, unas 4 h. Lo comparte '
              'Marina. Solo lectura',
            ),
          );
          handle.dispose();
          await desmontar(tester);
        });

        testWidgets('sin salida, cargando, sin conexión y error', (
          tester,
        ) async {
          await montarPareja(
            tester,
            const FilaSalidaDeLaPareja(),
            estilo: estilo,
            brillo: brillo,
          );
          expect(
            textosVisibles(tester),
            contains(TextosPareja.sinSalidaDeLaPareja),
          );
          for (final (estado, texto) in [
            (EstadoVistaPareja.cargando, TextosPareja.cargando),
            (EstadoVistaPareja.sinConexion, TextosPareja.sinConexion),
            (EstadoVistaPareja.error, TextosPareja.errorGenerico),
          ]) {
            await montarPareja(
              tester,
              FilaSalidaDeLaPareja(estado: estado, alReintentar: () {}),
              estilo: estilo,
              brillo: brillo,
            );
            expect(textosVisibles(tester), contains(texto));
          }
          await desmontar(tester);
        });
      });

      group('fila de mi salida · $nombre', () {
        testWidgets('compartida: tu pareja la ve', (tester) async {
          await montarPareja(
            tester,
            FilaMiSalidaCompartida(salida: _sabado(nombre: null), hoy: _hoy),
            estilo: estilo,
            brillo: brillo,
          );
          expect(
            textosVisibles(tester),
            contains('Tu pareja ve tu salida: el sábado a las 8:00, unas 4 h'),
          );
          expect(find.text(TextosPareja.porCompartir), findsNothing);
          await desmontar(tester);
        });

        testWidgets('por compartir: icono, palabra y qué pasa sin señal', (
          tester,
        ) async {
          final handle = tester.ensureSemantics();
          await montarPareja(
            tester,
            FilaMiSalidaCompartida(
              salida: _sabado(nombre: null, porCompartir: true),
              hoy: _hoy,
            ),
            estilo: estilo,
            brillo: brillo,
          );
          final t = textosVisibles(tester);
          expect(t, contains(TextosPareja.porCompartir));
          expect(t, contains(TextosPareja.porCompartirDetalle));
          expect(
            t,
            contains(
              'Tu salida, por compartir: el sábado a las 8:00, unas 4 h',
            ),
          );
          expect(find.byIcon(Icons.schedule), findsOneWidget);
          expect(
            etiquetasAccesibles(tester).any(
              (e) =>
                  e.contains('por compartir') && e.contains('sin señal') ||
                  e.contains('Sin señal'),
            ),
            isTrue,
          );
          handle.dispose();
          await desmontar(tester);
        });

        testWidgets('sin salida y en estados', (tester) async {
          await montarPareja(
            tester,
            const FilaMiSalidaCompartida(),
            estilo: estilo,
            brillo: brillo,
          );
          expect(
            textosVisibles(tester),
            contains('Tu salida planeada se queda para ti.'),
          );
          await montarPareja(
            tester,
            const FilaMiSalidaCompartida(estado: EstadoVistaPareja.cargando),
            estilo: estilo,
            brillo: brillo,
          );
          expect(
            textosVisibles(tester),
            contains('Buscando tu salida compartida…'),
          );
          await desmontar(tester);
        });
      });

      group('aviso «Activa el modo pareja» · $nombre', () {
        testWidgets('amable, sin culpa y con botón que lleva al modo', (
          tester,
        ) async {
          var veces = 0;
          await montarPareja(
            tester,
            AvisoActivaModoPareja(alIrAlModo: () => veces++),
            estilo: estilo,
            brillo: brillo,
          );
          final t = textosVisibles(tester);
          expect(t, contains('Aviso: Activa el modo pareja'));
          expect(t, contains(TextosPareja.avisoActivaCuerpo));
          expect(
            tester
                .getSize(find.byKey(const ValueKey('pareja-ir-al-modo')))
                .height,
            greaterThanOrEqualTo(48),
          );
          await tester.tap(find.byKey(const ValueKey('pareja-ir-al-modo')));
          expect(veces, 1);
          await desmontar(tester);
        });

        testWidgets('en la laptop no hay botón y dice dónde activarlo', (
          tester,
        ) async {
          await montarPareja(
            tester,
            AvisoActivaModoPareja(alIrAlModo: () {}, puedeActivar: false),
            estilo: estilo,
            brillo: brillo,
          );
          expect(find.byKey(const ValueKey('pareja-ir-al-modo')), findsNothing);
          expect(
            textosVisibles(tester),
            contains(TextosPareja.avisoActivaLaptop),
          );
          await desmontar(tester);
        });

        testWidgets('se anuncia como aviso al lector de pantalla', (
          tester,
        ) async {
          final handle = tester.ensureSemantics();
          await montarPareja(
            tester,
            AvisoActivaModoPareja(alIrAlModo: () {}),
            estilo: estilo,
            brillo: brillo,
          );
          expect(
            etiquetasAccesibles(tester)
                .any((e) => e.startsWith('Aviso: Activa el modo pareja')),
            isTrue,
          );
          handle.dispose();
          await desmontar(tester);
        });
      });
    }
  }
}
