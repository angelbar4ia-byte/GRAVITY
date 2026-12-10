import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show LicenseRegistry;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/diseno/diseno.dart';

import 'ayuda_estilos.dart';
import 'ayuda_pruebas.dart';

/// Hallazgo M-3 de la revisión de la Fase 8: la pantalla de licencias debe
/// mostrar, además de las fuentes (OFL), el aviso de PDFium (con su texto
/// Apache-2.0 y BSD) y el de `pdfium-binaries` (MIT), que ya van en la app. Los
/// de `pdfrx_engine` y `pdfium_dart` los agrega Flutter solo. Los textos son los reales de los paquetes, no inventados.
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
      final pdfium = File(licenciasNativas['PDFium']!).readAsStringSync();
      expect(pdfium, contains('The PDFium Authors'));
      expect(pdfium, contains('Apache License'));
      expect(pdfium, contains('Version 2.0'));
    });

    test('aparecen PDFium y pdfium-binaries junto a las fuentes', () async {
      final registradas = await licenciasRegistradas();
      expect(
        registradas.keys,
        containsAll([...licenciasFuentes.keys, 'PDFium', 'pdfium-binaries']),
      );
      expect(registradas['PDFium'], contains('Apache License'));
      expect(registradas['PDFium'], contains('The PDFium Authors'));
      expect(registradas['pdfium-binaries'], contains('Benoit Blanchon'));
      expect(registradas['Inter'], contains('SIL Open Font License'));
    });

    // Flutter agrega solo el LICENSE de cada paquete al NOTICES de la app; si
    // también se registraran aquí, saldrían duplicados en la lista. Esta prueba
    // cuida que el aviso siga llegando por esa vía (que el LICENSE exista).
    test('pdfrx_engine y pdfium_dart: su LICENSE lo agrega Flutter, no el '
        'registro propio', () {
      expect(
        licenciasNativas.keys,
        isNot(anyOf(contains('pdfrx_engine'), contains('pdfium_dart'))),
      );
      final config = jsonDecode(
        File('.dart_tool/package_config.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final paquetes = {
        for (final p in config['packages'] as List<dynamic>)
          (p as Map<String, dynamic>)['name'] as String: p['rootUri'] as String,
      };
      for (final nombre in ['pdfrx_engine', 'pdfium_dart']) {
        expect(paquetes, contains(nombre));
        final raiz = Uri.parse(
          paquetes[nombre]!.endsWith('/')
              ? paquetes[nombre]!
              : '${paquetes[nombre]!}/',
        );
        final licencia = File.fromUri(
          Uri.directory(
            File('.dart_tool/package_config.json').absolute.parent.path,
          ).resolveUri(raiz).resolve('LICENSE'),
        );
        expect(licencia.existsSync(), isTrue, reason: '$nombre sin LICENSE');
        expect(
          licencia.readAsStringSync(),
          allOf(contains('The MIT License'), contains('espresso3389')),
          reason: nombre,
        );
      }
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
      // `null` es la lista de paquetes; los demás abren el texto de ese paquete.
      for (final paquete in <String?>[null, 'PDFium', 'pdfium-binaries']) {
        testWidgets('${estilo.id} ${brillo.name} · pantalla de licencias · '
            '${paquete ?? 'lista'} · 360 dp con letra 2.0', (tester) async {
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
            // Las licencias se cargan de los recursos de forma asíncrona:
            // espera a que aparezca la lista.
            for (var i = 0; i < 100; i++) {
              if (find.byType(Scrollable).evaluate().isNotEmpty) break;
              await tester.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 50)),
              );
              await tester.pump(const Duration(milliseconds: 50));
            }
            await tester.pump(const Duration(milliseconds: 300));
            if (paquete != null) {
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
              await tester.tap(fila);
              await tester.pump(const Duration(milliseconds: 400));
              await tester.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 100)),
              );
              await tester.pump(const Duration(milliseconds: 400));
              await tester.pump(const Duration(milliseconds: 400));
            }
          });
          expect(desbordes, isEmpty);
          expect(tester.takeException(), isNull);
          if (paquete != null) {
            expect(
              find.textContaining(
                paquete == 'PDFium' ? 'PDFium Authors' : 'Benoit Blanchon',
                findRichText: true,
              ),
              findsWidgets,
              reason: 'texto de $paquete',
            );
          } else {
            expect(find.byType(Scrollable), findsWidgets);
            expect(find.text('GRAVITY'), findsWidgets);
          }
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          handle.dispose();
        });
      }
    }
  }
}
