import 'dart:io';

import 'package:flutter/foundation.dart' show LicenseRegistry;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/diseno/diseno.dart';

import 'ayuda_estilos.dart';
import 'ayuda_pruebas.dart';

/// Hallazgo M-3 de la revisión de la Fase 8: la pantalla de licencias debe
/// mostrar, además de las fuentes (OFL), el aviso de PDFium (con su texto
/// Apache-2.0 y BSD) y el del envoltorio `pdfrx_engine` (MIT), que ya van en la
/// app. Los textos son los reales de los paquetes, no inventados.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<Map<String, String>> licenciasRegistradas() async {
    final porPaquete = <String, StringBuffer>{};
    await for (final entrada in LicenseRegistry.licenses) {
      final texto = entrada.paragraphs.map((p) => p.text).join('\n');
      for (final paquete in entrada.packages) {
        porPaquete.putIfAbsent(paquete, StringBuffer.new).writeln(texto);
      }
    }
    return {for (final e in porPaquete.entries) e.key: e.value.toString()};
  }

  group('registro de licencias', () {
    setUpAll(registrarLicenciasFuentes);

    test('cada texto declarado existe y es el real', () {
      for (final ruta in licenciasNativas.values) {
        final archivo = File(ruta);
        expect(archivo.existsSync(), isTrue, reason: ruta);
        expect(archivo.readAsStringSync().trim(), isNotEmpty, reason: ruta);
      }
      final pubspec = File('pubspec.yaml').readAsStringSync();
      for (final ruta in licenciasNativas.values) {
        expect(pubspec, contains('- $ruta'), reason: '$ruta sin declarar');
      }
      expect(
        File(licenciasNativas['pdfrx_engine']!).readAsStringSync(),
        allOf(contains('The MIT License'), contains('espresso3389')),
      );
      final pdfium = File(licenciasNativas['PDFium']!).readAsStringSync();
      expect(pdfium, contains('The PDFium Authors'));
      expect(pdfium, contains('Apache License'));
      expect(pdfium, contains('Version 2.0'));
    });

    test('aparecen PDFium y pdfrx_engine junto a las fuentes', () async {
      final registradas = await licenciasRegistradas();
      expect(
        registradas.keys,
        containsAll([
          ...licenciasFuentes.keys,
          'PDFium',
          'pdfium-binaries',
          'pdfrx_engine',
          'pdfium_dart',
        ]),
      );
      expect(registradas['PDFium'], contains('Apache License'));
      expect(registradas['PDFium'], contains('The PDFium Authors'));
      expect(registradas['pdfrx_engine'], contains('The MIT License'));
      expect(registradas['pdfium-binaries'], contains('Benoit Blanchon'));
      expect(registradas['Inter'], contains('SIL Open Font License'));
    });

    test('llamarla otra vez no duplica entradas', () async {
      final antes = (await licenciasRegistradas())['PDFium']!;
      registrarLicenciasFuentes();
      final despues = (await licenciasRegistradas())['PDFium']!;
      expect(despues, antes);
    });
  });

  for (final estilo in estilosIncluidos) {
    for (final brillo in Brightness.values) {
      testWidgets(
        '${estilo.id} ${brillo.name} · pantalla de licencias · 360 dp con '
        'letra 2.0',
        (tester) async {
          registrarLicenciasFuentes();
          fijarVentana(tester, const Size(360, 800));
          fijarEscalaDeLetra(tester, 2.0);
          final handle = tester.ensureSemantics();
          final desbordes = await recolectarDesbordes(() async {
            await montarConEstilo(
              tester,
              const LicensePage(applicationName: 'GRAVITY'),
              estilo: estilo,
              brillo: brillo,
              densidad: Densidad.comoda,
            );
            // Las licencias se cargan de los recursos de forma asíncrona.
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 300)),
            );
            await tester.pump(const Duration(milliseconds: 300));
            await tester.pump(const Duration(milliseconds: 300));
          });
          expect(desbordes, isEmpty);
          expect(tester.takeException(), isNull);

          // PDFium y pdfrx_engine se ven en la lista (desplazando si hace
          // falta) y su texto se abre sin desbordes.
          for (final paquete in ['PDFium', 'pdfrx_engine']) {
            final fila = find.text(paquete);
            await tester.scrollUntilVisible(
              fila,
              200,
              scrollable: find.byType(Scrollable).first,
            );
            expect(fila, findsOneWidget, reason: paquete);
            await tester.ensureVisible(fila);
            await tester.pump(const Duration(milliseconds: 300));
            await expectLater(
              tester,
              meetsGuideline(androidTapTargetGuideline),
            );
            await expectLater(tester, meetsGuideline(textContrastGuideline));
            final desbordesDetalle = await recolectarDesbordes(() async {
              await tester.tap(fila);
              await tester.pump(const Duration(milliseconds: 400));
              await tester.pump(const Duration(milliseconds: 400));
              await tester.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 100)),
              );
              await tester.pump(const Duration(milliseconds: 400));
            });
            expect(desbordesDetalle, isEmpty, reason: paquete);
            expect(tester.takeException(), isNull, reason: paquete);
            expect(
              find.textContaining(
                paquete == 'PDFium' ? 'PDFium Authors' : 'MIT License',
                findRichText: true,
              ),
              findsWidgets,
              reason: 'texto de $paquete',
            );
            await expectLater(tester, meetsGuideline(textContrastGuideline));
            await tester.pageBack();
            await tester.pump(const Duration(milliseconds: 400));
            await tester.pump(const Duration(milliseconds: 400));
          }
          handle.dispose();
        },
      );
    }
  }
}
