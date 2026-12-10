/// El segundo acceso al lector de estados de cuenta en PDF: «Leer estado de
/// cuenta en PDF» en la ficha de la deuda de clase tarjeta (Deudas), junto a
/// «Estado de cuenta» (Fase 8, EC1 y decisión del dueño D-2, 10/dic/2026).
/// Solo laptop, solo para quien escribe en el libro de la tarjeta, y llega con
/// esa tarjeta ya propuesta. Datos de ejemplo inventados.
library;

import 'dart:convert';
import 'dart:typed_data' show Uint8List;

import 'package:finanzas_dominio/finanzas_dominio.dart'
    show
        CalendarioConfig,
        ClaseDeuda,
        DocumentoDeTexto,
        Deuda,
        Frecuencia,
        ReglaDiaInhabil,
        TipoCuenta,
        TipoDeuda;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/app_gravity.dart';
import 'package:gravity/app/dispositivo.dart' show tipoDispositivoProvider;
import 'package:gravity/app/router.dart';
import 'package:gravity/diseno/diseno.dart' show montosVisiblesProvider;
import 'package:gravity/modulos/finanzas/datos/demostracion.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_memoria.dart';
import 'package:gravity/modulos/finanzas/estado/proveedores.dart';
import 'package:gravity/modulos/finanzas/importacion_pdf/extractor_texto_pdf.dart';
import 'package:gravity/modulos/finanzas/importacion_pdf/proveedores_importacion_pdf.dart';
import 'package:gravity/modulos/finanzas/importacion_pdf/ruta_importar_estado_cuenta_pdf.dart';
import 'package:gravity/modulos/finanzas/pantallas/laptop/marco_laptop.dart';
import 'package:gravity/nucleo/contratos/dispositivo.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/sesion/servicio_sesion_demostracion.dart';
import 'package:gravity/nucleo/sesion/sesion.dart';

import '../../../app/ayuda_plataforma.dart';
import '../../../diseno/ayuda_estilos.dart';
import '../../../diseno/ayuda_pruebas.dart' as ayuda;
import '../../../diseno/bici/ayuda_bici.dart' show todosLosEstilos;
import '../ayuda_finanzas.dart';
// ignore: avoid_relative_lib_imports
import '../../../../../paquetes/finanzas_dominio/test/ayuda_estado_cuenta.dart'
    as dominio;

final Uint8List _bytes = Uint8List.fromList(latin1.encode('%PDF-1.4\n%%EOF\n'));

class _Extractor implements ExtractorDeTextoPdf {
  _Extractor(this.documento);

  final DocumentoDeTexto documento;

  @override
  Future<DocumentoDeTexto> extraer(
    Uint8List bytes, {
    Cancelacion? cancelacion,
  }) async => documento;
}

/// Una tarjeta de crédito (cuenta y deuda de clase tarjeta) en [libroId].
Future<Deuda> _sembrarTarjeta(
  RepositorioFinanzasEnMemoria repo,
  Sesion sesion,
  String libroId,
  String nombre, {
  String? acreedor,
}) async {
  final base = servicioDe(repo, sesion);
  final cuenta = await base.crearCuenta(
    libroId: libroId,
    nombre: nombre,
    tipo: TipoCuenta.tarjeta,
    saldoInicial: 500000,
    limiteCentavos: 1000000,
  );
  final deuda = Deuda(
    id: base.nuevoId(),
    libroId: libroId,
    nombre: nombre,
    acreedor: acreedor,
    tipo: TipoDeuda.conCosto,
    clase: ClaseDeuda.tarjeta,
    cuentaPasivoId: cuenta.id,
    abono: 50000,
    minimo: 15000,
    frecuencia: Frecuencia.mensual,
    calendario: const CalendarioConfig.mensual([
      25,
    ], regla: ReglaDiaInhabil.sinCambio),
    tasaAnualPuntosBase: 4500,
  );
  await base.guardarDeuda(deuda);
  return deuda;
}

ProviderContainer _contenedor(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(AppGravity)));

Future<RepositorioFinanzasEnMemoria> _montar(
  WidgetTester tester, {
  TipoDispositivo dispositivo = TipoDispositivo.laptop,
  Sesion? sesion,
  Size? tamano,
}) async {
  final s = sesion ?? sesionDe(Rol.dueno);
  final repo = repositorioDe(s);
  addTearDown(repo.cerrar);
  await montarApp(
    tester,
    dispositivo: dispositivo,
    sesion: ServicioSesionDemostracion(inicial: s),
    extras: <Override>[
      repositorioFinanzasProvider.overrideWithValue(repo),
      extractorPdfProvider.overrideWithValue(
        _Extractor(dominio.armarEstadoFicticio()),
      ),
      selectorDePdfProvider.overrideWithValue(() async => _bytes),
    ],
  );
  tester.view.physicalSize = tamano ?? const Size(1280, 4000);
  _contenedor(tester).read(montosVisiblesProvider.notifier).fijar(true);
  await tester.pump();
  return repo;
}

Future<void> _irADeudas(WidgetTester tester) async {
  _contenedor(tester).read(routerProvider).go(SeccionFinanzas.deudas.ruta);
  await tester.pumpAndSettle();
}

Uri _ubicacion(WidgetTester tester) =>
    _contenedor(tester).read(routerProvider).routeInformationProvider.value.uri;

Finder _clave(String c) => find.byKey(ValueKey(c));

void main() {
  const libro = IdsDemostracion.libroDueno;

  group('Deudas › tarjeta › «Leer estado de cuenta en PDF»', () {
    testWidgets('aparece en la laptop para quien escribe, junto a «Estado de '
        'cuenta», con 48 dp', (tester) async {
      final repo = await _montar(tester);
      final t = await _sembrarTarjeta(
        repo,
        sesionDe(Rol.dueno),
        libro,
        'Tarjeta de ejemplo',
      );
      await _irADeudas(tester);
      expect(_clave('estado-${t.id}'), findsOneWidget);
      expect(_clave('leer-estado-pdf-${t.id}'), findsOneWidget);
      expect(find.text('Leer estado de cuenta en PDF'), findsOneWidget);
      expect(
        tester.getSize(_clave('leer-estado-pdf-${t.id}')).height,
        greaterThanOrEqualTo(48),
      );
      expect(
        tester.getSize(_clave('leer-estado-pdf-${t.id}')).width,
        greaterThanOrEqualTo(48),
      );
    });

    testWidgets('no aparece en deudas que no son de clase tarjeta', (
      tester,
    ) async {
      await _montar(tester);
      await _irADeudas(tester);
      // El hogar de ejemplo trae un préstamo familiar y la tarjeta de la casa
      // (clase por omisión): ninguna es de clase tarjeta.
      expect(find.text('Leer estado de cuenta en PDF'), findsNothing);
    });

    testWidgets('no aparece en el teléfono', (tester) async {
      final repo = await _montar(
        tester,
        dispositivo: TipoDispositivo.telefono,
        tamano: const Size(360, 4000),
      );
      final t = await _sembrarTarjeta(
        repo,
        sesionDe(Rol.dueno),
        libro,
        'Tarjeta de ejemplo',
      );
      await _irADeudas(tester);
      // La ficha sí se dibuja (el botón de pago del teléfono lo prueba).
      expect(_clave('deuda-${t.id}'), findsOneWidget);
      expect(find.text('Estado de cuenta'), findsNothing);
      expect(find.text('Leer estado de cuenta en PDF'), findsNothing);
      expect(_clave('leer-estado-pdf-${t.id}'), findsNothing);
    });

    for (final d in [TipoDispositivo.telefono, TipoDispositivo.tablet]) {
      testWidgets('el botón no se dibuja en ${d.name}', (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [tipoDispositivoProvider.overrideWithValue(d)],
            child: const MaterialApp(
              home: Scaffold(body: BotonLeerEstadoCuentaPdf(deudaId: 'x')),
            ),
          ),
        );
        expect(_clave('leer-estado-pdf-x'), findsNothing);
      });
    }

    testWidgets('no aparece sin permiso de escribir (cuenta maestra)', (
      tester,
    ) async {
      final maestra = sesionParejaMaestra();
      final repo = await _montar(tester, sesion: maestra);
      final t = await _sembrarTarjeta(
        repo,
        sesionDe(Rol.coadministrador),
        IdsDemostracion.libroPareja,
        'Tarjeta de la pareja',
      );
      await _irADeudas(tester);
      expect(_clave('deuda-${t.id}'), findsOneWidget);
      expect(_clave('leer-estado-pdf-${t.id}'), findsNothing);
      expect(_clave('estado-${t.id}'), findsNothing);
    });

    testWidgets('la pareja que escribe en su libro lo ve y entra'
        '', (tester) async {
      final sesion = sesionDe(Rol.coadministrador);
      final repo = await _montar(tester, sesion: sesion);
      final t = await _sembrarTarjeta(
        repo,
        sesion,
        IdsDemostracion.libroPareja,
        'Tarjeta de la pareja',
      );
      await _irADeudas(tester);
      expect(_clave('leer-estado-pdf-${t.id}'), findsOneWidget);
      await tester.tap(_clave('leer-estado-pdf-${t.id}'));
      await tester.pumpAndSettle();
      expect(_ubicacion(tester).path, rutaImportarEstadoCuentaPdf);
      expect(_clave('pdf-elegir'), findsOneWidget);
    });

    testWidgets('navega con la tarjeta preseleccionada, aunque otra coincida '
        'con el emisor del PDF', (tester) async {
      final repo = await _montar(tester);
      final dueno = sesionDe(Rol.dueno);
      // Esta coincide con el emisor del PDF ficticio («Banco Ejemplo»)…
      final sugerida = await _sembrarTarjeta(
        repo,
        dueno,
        libro,
        'Tarjeta A',
        acreedor: 'Banco Ejemplo',
      );
      // …pero se llega desde la ficha de esta otra.
      final elegida = await _sembrarTarjeta(
        repo,
        dueno,
        libro,
        'Tarjeta B',
        acreedor: 'Otro banco',
      );
      await _irADeudas(tester);
      await tester.tap(_clave('leer-estado-pdf-${elegida.id}'));
      await tester.pumpAndSettle();

      final uri = _ubicacion(tester);
      expect(uri.path, rutaImportarEstadoCuentaPdf);
      expect(uri.queryParameters['tarjeta'], elegida.id);
      // Antes de elegir el PDF ya se ve la tarjeta propuesta.
      expect(_clave('pdf-tarjeta-propuesta'), findsOneWidget);
      expect(find.textContaining('Otro banco'), findsOneWidget);

      await tester.tap(_clave('pdf-elegir'));
      await tester.pumpAndSettle();
      final selector = tester.widget<DropdownButton<String>>(
        _clave('pdf-tarjeta'),
      );
      expect(selector.value, elegida.id);
      expect(selector.value, isNot(sugerida.id));
      // Cambiarla sigue siendo posible.
      expect(selector.onChanged, isNotNull);
    });

    testWidgets('una tarjeta que no es candidata se ignora y la ruta sigue '
        'funcionando', (tester) async {
      await _montar(tester);
      _contenedor(tester)
          .read(routerProvider)
          .go(rutaImportarEstadoCuentaPdfDeTarjeta('no-existe'));
      await tester.pumpAndSettle();
      expect(_clave('pdf-elegir'), findsOneWidget);
      expect(_clave('pdf-tarjeta-propuesta'), findsNothing);
    });

    testWidgets('sin el parámetro, la ruta de Importar sigue igual', (
      tester,
    ) async {
      await _montar(tester);
      _contenedor(tester).read(routerProvider).go(rutaImportarEstadoCuentaPdf);
      await tester.pumpAndSettle();
      expect(_clave('pdf-elegir'), findsOneWidget);
      expect(_clave('pdf-tarjeta-propuesta'), findsNothing);
    });
  });

  group('los cuatro estilos, 360 dp, letra 2.0', () {
    for (final estilo in todosLosEstilos) {
      for (final brillo in Brightness.values) {
        testWidgets('${estilo.id} ${brillo.name}: sin desbordes y de 48 dp', (
          tester,
        ) async {
          ayuda.fijarVentana(tester, const Size(360, 800));
          ayuda.fijarEscalaDeLetra(tester, 2.0);
          final desbordes = await ayuda.recolectarDesbordes(() async {
            await montarConEstilo(
              tester,
              const Scaffold(
                body: Padding(
                  padding: EdgeInsets.all(16),
                  child: Wrap(
                    spacing: 8,
                    children: [
                      BotonLeerEstadoCuentaPdf(deudaId: 'ejemplo'),
                      TextButton(
                        onPressed: null,
                        child: Text('Estado de cuenta'),
                      ),
                    ],
                  ),
                ),
              ),
              estilo: estilo,
              brillo: brillo,
              overrides: [
                tipoDispositivoProvider.overrideWithValue(
                  TipoDispositivo.laptop,
                ),
              ],
            );
          });
          expect(desbordes, isEmpty, reason: desbordes.join('\n'));
          expect(tester.takeException(), isNull);
          final tamano = tester.getSize(_clave('leer-estado-pdf-ejemplo'));
          expect(tamano.height, greaterThanOrEqualTo(48));
          expect(tamano.width, lessThanOrEqualTo(360 - 32));
        });
      }
    }
  });
}
