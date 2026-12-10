/// La pantalla del lector de estados de cuenta en PDF (laptop): flujo
/// completo con un extractor falso (sin librería de PDF) y el estado de cuenta
/// **ficticio** «Banco Ejemplo» (cifras inventadas).
library;

import 'dart:convert';
import 'dart:async';

import 'package:finanzas_dominio/finanzas_dominio.dart'
    show DocumentoDeTexto, FragmentoDeTexto, ViaCaptura, ViaEstadoCuenta;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import 'dart:typed_data' show Uint8List;

import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/app_gravity.dart';
import 'package:gravity/app/dispositivo.dart' show tipoDispositivoProvider;
import 'package:gravity/app/router.dart';
import 'package:gravity/diseno/diseno.dart'
    show
        Estilo,
        ModoClaroOscuro,
        duracionCambioTema,
        estiloProvider,
        montosVisiblesProvider,
        preferenciaClaroOscuroProvider;
import 'package:gravity/modulos/finanzas/datos/repositorio_memoria.dart';
import 'package:gravity/modulos/finanzas/estado/proveedores.dart';
import 'package:gravity/modulos/finanzas/importacion_pdf/errores_pdf.dart';
import 'package:gravity/modulos/finanzas/importacion_pdf/extractor_texto_pdf.dart';
import 'package:gravity/modulos/finanzas/importacion_pdf/proveedores_importacion_pdf.dart';
import 'package:gravity/modulos/finanzas/importacion_pdf/ruta_importar_estado_cuenta_pdf.dart';
import 'package:gravity/modulos/finanzas/importacion_pdf/vista_previa_pdf.dart'
    show textoNoViene;
import 'package:gravity/modulos/finanzas/pantallas/laptop/marco_laptop.dart';
import 'package:gravity/nucleo/contratos/dispositivo.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/contratos/rutas.dart';
import 'package:gravity/nucleo/sesion/servicio_sesion_demostracion.dart';
import 'package:gravity/nucleo/sesion/sesion.dart';

import '../../../app/ayuda_plataforma.dart';
import '../../../diseno/bici/ayuda_bici.dart' show todosLosEstilos;
import '../../../revision_calidad/ayuda_calidad.dart' show recolectar;
import '../ayuda_finanzas.dart';
// ignore: avoid_relative_lib_imports
import '../../../../../paquetes/finanzas_dominio/test/ayuda_estado_cuenta.dart'
    as dominio;

/// Bytes que pasan la revisión del archivo (el extractor es falso).
final Uint8List _bytes = Uint8List.fromList(latin1.encode('%PDF-1.4\n%%EOF\n'));

/// Un extractor falso: entrega [documento], lanza [error] o espera [espera].
class _Extractor implements ExtractorDeTextoPdf {
  _Extractor({this.documento, this.error, this.espera});

  final DocumentoDeTexto? documento;
  final ErrorLecturaPdf? error;
  final Future<void>? espera;
  int llamadas = 0;

  @override
  Future<DocumentoDeTexto> extraer(
    Uint8List bytes, {
    Cancelacion? cancelacion,
  }) async {
    llamadas++;
    if (espera != null) await espera;
    if (error != null) throw error!;
    return documento!;
  }
}

DocumentoDeTexto _ficticio({Map<String, int> importes = const {}}) =>
    dominio.armarEstadoFicticio(importes: importes);

final _sobregiro = {'rest': 2107000, 'util': 3005000, 'disp': -5000};

final _sesion = sesionDe(Rol.dueno);

Future<RepositorioFinanzasEnMemoria> _montar(
  WidgetTester tester, {
  TipoDispositivo dispositivo = TipoDispositivo.laptop,
  Sesion? sesion,
  ExtractorDeTextoPdf? extractor,
  Future<Uint8List?> Function()? selector,
  double escala = 1.0,
  Size? tamano,
  bool montosVisibles = true,
}) async {
  final s = sesion ?? _sesion;
  final repo = repositorioDe(s);
  addTearDown(repo.cerrar);
  tester.platformDispatcher.textScaleFactorTestValue = escala;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await montarApp(
    tester,
    dispositivo: dispositivo,
    tamano: tamano,
    sesion: ServicioSesionDemostracion(inicial: s),
    extras: <Override>[
      repositorioFinanzasProvider.overrideWithValue(repo),
      if (extractor != null) extractorPdfProvider.overrideWithValue(extractor),
      selectorDePdfProvider.overrideWithValue(selector ?? () async => _bytes),
    ],
  );
  // Una ventana alta: las listas perezosas arman todo y todo se alcanza.
  if (tamano == null) tester.view.physicalSize = const Size(1280, 4000);
  if (montosVisibles) {
    _contenedor(tester).read(montosVisiblesProvider.notifier).fijar(true);
    await tester.pump();
  }
  return repo;
}

ProviderContainer _contenedor(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(AppGravity)));

Future<void> _ir(WidgetTester tester, String ruta) async {
  _contenedor(tester).read(routerProvider).go(ruta);
  await tester.pumpAndSettle();
}

String _ubicacion(WidgetTester tester) =>
    _contenedor(tester)
        .read(routerProvider)
        .routeInformationProvider
        .value
        .uri
        .path;

/// Abre la pantalla y elige el PDF.
Future<void> _abrirYElegir(WidgetTester tester) async {
  await _ir(tester, rutaImportarEstadoCuentaPdf);
  await tester.tap(find.byKey(const ValueKey('pdf-elegir')));
  await tester.pumpAndSettle();
}

Finder _clave(String c) => find.byKey(ValueKey(c));

bool _casilla(WidgetTester tester, String clave) =>
    tester.widget<CheckboxListTile>(_clave(clave)).value ?? false;

bool _habilitado(WidgetTester tester, String clave) =>
    tester.widget<FilledButton>(_clave(clave)).onPressed != null;

void main() {
  group('entrada y ruta: solo laptop (EC1)', () {
    testWidgets(
      'en la laptop, Importar ofrece el botón y lleva a la pantalla',
      (tester) async {
        await _montar(tester, extractor: _Extractor(documento: _ficticio()));
        await _ir(tester, SeccionFinanzas.importar.ruta);
        expect(_clave('importar-estado-cuenta-pdf'), findsOneWidget);
        await tester.tap(_clave('importar-estado-cuenta-pdf'));
        await tester.pumpAndSettle();
        expect(_ubicacion(tester), rutaImportarEstadoCuentaPdf);
        expect(_clave('pdf-elegir'), findsOneWidget);
      },
    );

    for (final d in [TipoDispositivo.telefono, TipoDispositivo.tablet]) {
      testWidgets('en ${d.name} la ruta regresa al inicio de Finanzas', (
        tester,
      ) async {
        await _montar(tester, dispositivo: d);
        await _ir(tester, rutaImportarEstadoCuentaPdf);
        // La ruta no existe fuera de la laptop: nunca se queda en ella (la
        // tablet, además, pasa por su pantalla de entrada).
        expect(_ubicacion(tester), isNot(rutaImportarEstadoCuentaPdf));
        if (d == TipoDispositivo.telefono) {
          expect(_ubicacion(tester), Rutas.finanzas);
        }
        expect(_clave('pdf-elegir'), findsNothing);
      });
    }

    testWidgets('el botón no se dibuja fuera de la laptop', (tester) async {
      for (final d in TipoDispositivo.values) {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [tipoDispositivoProvider.overrideWithValue(d)],
            child: const MaterialApp(
              home: Scaffold(body: BotonImportarEstadoCuentaPdf()),
            ),
          ),
        );
        expect(
          _clave('importar-estado-cuenta-pdf'),
          d == TipoDispositivo.laptop ? findsOneWidget : findsNothing,
          reason: d.name,
        );
      }
    });

    testWidgets('la cuenta maestra solo consulta: no guarda estados', (
      tester,
    ) async {
      await _montar(
        tester,
        sesion: sesionDe(Rol.coadministrador, maestra: true),
      );
      await _ir(tester, rutaImportarEstadoCuentaPdf);
      expect(_clave('pdf-elegir'), findsNothing);
    });
  });

  group('vista previa y guardar', () {
    testWidgets('lee, muestra los campos y el cuadre con texto, y guarda '
        'solo al confirmar', (tester) async {
      final repo = await _montar(
        tester,
        extractor: _Extractor(documento: _ficticio()),
      );
      final estadosAntes = repo.datos.estadosDeCuenta.length;
      final movimientosAntes = repo.datos.movimientos.length;
      await _abrirYElegir(tester);

      expect(
        find.text(
          'Estado de cuenta de Banco Ejemplo, terminación 0000, corte 14 de '
          'enero de 2027',
        ),
        findsOneWidget,
      );
      expect(_clave('pdf-cuadres'), findsOneWidget);
      expect(find.textContaining('Cuadra'), findsWidgets);
      expect(find.textContaining('No cuadra'), findsNothing);
      expect(find.text(r'$8,980.00'), findsWidgets); // total a pagar inventado
      expect(find.text(textoNoViene), findsWidgets);

      // Los datos personales que imprime el PDF (inventados) no salen en
      // pantalla: solo la terminación de 4 dígitos (EC13).
      for (final dato in [
        dominio.titularInventado,
        dominio.domicilioInventado,
        dominio.rfcInventado,
        dominio.cuentaCompletaInventada,
      ]) {
        expect(find.textContaining(dato), findsNothing, reason: dato);
      }

      // Nada se escribió con solo leer.
      expect(repo.datos.estadosDeCuenta.length, estadosAntes);
      expect(repo.datos.movimientos.length, movimientosAntes);

      // La casilla de cargos sale SIN marcar y Guardar espera la tasa.
      expect(_casilla(tester, 'pdf-casilla-cargos'), isFalse);
      expect(_clave('pdf-aviso-tasaDistinta'), findsOneWidget);
      expect(_habilitado(tester, 'pdf-guardar'), isFalse);
      await tester.tap(_clave('pdf-confirmar-tasa'));
      await tester.pump();
      expect(_habilitado(tester, 'pdf-guardar'), isTrue);

      await tester.tap(_clave('pdf-guardar'));
      await tester.pumpAndSettle();
      expect(_clave('pdf-guardado'), findsOneWidget);
      expect(repo.datos.estadosDeCuenta.length, estadosAntes + 1);
      expect(repo.datos.estadosDeCuenta.last.via, ViaEstadoCuenta.pdf);
      expect(
        repo.datos.movimientos.length,
        movimientosAntes,
        reason: 'sin la casilla no se crean cargos',
      );
    });

    testWidgets('reimportar el mismo PDF dice que ya estaba y no duplica', (
      tester,
    ) async {
      final repo = await _montar(
        tester,
        extractor: _Extractor(documento: _ficticio()),
      );
      for (var i = 0; i < 2; i++) {
        await _abrirYElegir(tester);
        await tester.tap(_clave('pdf-confirmar-tasa'));
        await tester.pump();
        await tester.tap(_clave('pdf-guardar'));
        await tester.pumpAndSettle();
        if (i == 0) await tester.tap(_clave('pdf-otro'));
      }
      expect(find.textContaining('ya estaba guardado'), findsOneWidget);
      expect(
        repo.datos.estadosDeCuenta.where((e) => e.via == ViaEstadoCuenta.pdf),
        hasLength(1),
      );
    });

    testWidgets('los cargos del banco piden la casilla y una confirmación', (
      tester,
    ) async {
      final repo = await _montar(
        tester,
        extractor: _Extractor(documento: _ficticio()),
      );
      final antes = repo.datos.movimientos.length;
      await _abrirYElegir(tester);
      await tester.tap(_clave('pdf-confirmar-tasa'));
      await tester.tap(_clave('pdf-casilla-cargos'));
      await tester.pump();
      expect(_casilla(tester, 'pdf-casilla-cargos'), isTrue);

      // Cancelar la confirmación no guarda nada.
      await tester.tap(_clave('pdf-guardar'));
      await tester.pumpAndSettle();
      expect(_clave('pdf-confirmar-cargos'), findsOneWidget);
      await tester.tap(_clave('pdf-cargos-cancelar'));
      await tester.pumpAndSettle();
      expect(repo.datos.movimientos.length, antes);
      expect(_clave('pdf-guardado'), findsNothing);

      // Aceptar crea los tres cargos como gasto, vía importación.
      await tester.tap(_clave('pdf-guardar'));
      await tester.pumpAndSettle();
      await tester.tap(_clave('pdf-cargos-aceptar'));
      await tester.pumpAndSettle();
      expect(_clave('pdf-guardado'), findsOneWidget);
      expect(
        repo.datos.movimientos
            .where((m) => m.via == ViaCaptura.importacion)
            .length,
        3,
      );
      expect(repo.datos.movimientos.length, antes + 3);
    });

    testWidgets('Descartar no guarda nada y regresa al inicio', (tester) async {
      final repo = await _montar(
        tester,
        extractor: _Extractor(documento: _ficticio()),
      );
      final antes = repo.datos.estadosDeCuenta.length;
      await _abrirYElegir(tester);
      await tester.tap(_clave('pdf-descartar'));
      await tester.pumpAndSettle();
      expect(_clave('pdf-elegir'), findsOneWidget);
      expect(repo.datos.estadosDeCuenta.length, antes);
    });

    testWidgets('los montos abren ocultos: sin cifras hasta que se piden', (
      tester,
    ) async {
      await _montar(
        tester,
        extractor: _Extractor(documento: _ficticio()),
        montosVisibles: false,
      );
      await _abrirYElegir(tester);
      expect(find.text(r'$8,980.00'), findsNothing);
      expect(find.text('••••'), findsWidgets);
    });

    testWidgets(
      'el límite disponible negativo se ve con su signo (sobregiro)',
      (tester) async {
        await _montar(
          tester,
          extractor: _Extractor(documento: _ficticio(importes: _sobregiro)),
        );
        await _abrirYElegir(tester);
        expect(find.text(r'-$50.00'), findsWidgets);
        expect(find.textContaining('Sobregiro'), findsWidgets);
        expect(_clave('pdf-aviso-sobregiro'), findsOneWidget);
      },
    );
  });

  group('cuando no se puede leer o no cuadra', () {
    Future<void> capturaEnBlanco(WidgetTester tester) async {
      await tester.ensureVisible(_clave('pdf-capturar-a-mano'));
      await tester.tap(_clave('pdf-capturar-a-mano'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Estado de cuenta · '), findsOneWidget);
      for (final k in ['ec-saldo', 'ec-minimo', 'ec-sin-intereses']) {
        final texto = tester.widget<EditableText>(
          find.descendant(of: _clave(k), matching: find.byType(EditableText)),
        );
        expect(texto.controller.text, isEmpty, reason: 'debe salir en blanco');
      }
    }

    testWidgets('si no cuadra: avisa con texto, no guarda y la captura sale '
        'en blanco (EC9)', (tester) async {
      final repo = await _montar(
        tester,
        extractor: _Extractor(
          documento: _ficticio(importes: {'saldo_total': 1}),
        ),
      );
      final antes = repo.datos.estadosDeCuenta.length;
      await _abrirYElegir(tester);
      expect(find.textContaining('No cuadra'), findsWidgets);
      expect(find.textContaining('no se puede guardar'), findsOneWidget);
      expect(_habilitado(tester, 'pdf-guardar'), isFalse);
      expect(repo.datos.estadosDeCuenta.length, antes);
      await capturaEnBlanco(tester);
    });

    testWidgets('formato no reconocido: lo dice, ofrece el reporte y la '
        'captura en blanco', (tester) async {
      await _montar(
        tester,
        extractor: _Extractor(
          documento: DocumentoDeTexto.desdeFragmentos([
            [
              FragmentoDeTexto(
                'Otro documento cualquiera',
                x: 10,
                y: 10,
                ancho: 150,
              ),
              FragmentoDeTexto(
                dominio.titularInventado,
                x: 10,
                y: 30,
                ancho: 120,
              ),
              // Texto de sobra (más de 200 caracteres): no es una imagen.
              for (var i = 0; i < 8; i++)
                FragmentoDeTexto(
                  'Línea de relleno número $i sin ningún dato del banco',
                  x: 10,
                  y: 50.0 + i * 12,
                  ancho: 260,
                ),
            ],
          ]),
        ),
      );
      await _abrirYElegir(tester);
      expect(_clave('pdf-no-reconocido'), findsOneWidget);
      expect(find.text('No reconozco este formato'), findsOneWidget);
      // B-1: el aviso manda a leer el reporte en pantalla; no pide copiarlo
      // (Finanzas no usa el portapapeles, D3) y el reporte no se selecciona.
      expect(find.textContaining('léelo en pantalla'), findsOneWidget);
      expect(find.textContaining('copia'), findsNothing);
      expect(find.textContaining('Copia'), findsNothing);
      expect(find.byType(SelectableText), findsNothing);
      // El reporte se lee en pantalla (Finanzas no usa el portapapeles, D3).
      final reporte = tester.widget<Text>(_clave('pdf-reporte-forma')).data!;
      expect(reporte, startsWith('reporte_de_forma'));
      expect(reporte, isNot(contains(dominio.titularInventado)));
      expect(reporte, isNot(contains('Otro documento')));
      await capturaEnBlanco(tester);
    });

    testWidgets('un PDF sin texto dice que parece una imagen', (tester) async {
      await _montar(
        tester,
        extractor: _Extractor(
          documento: DocumentoDeTexto.desdeFragmentos([<FragmentoDeTexto>[]]),
        ),
      );
      await _abrirYElegir(tester);
      expect(_clave('pdf-imagen'), findsOneWidget);
      expect(find.textContaining('parece una imagen'), findsWidgets);
      await capturaEnBlanco(tester);
    });

    testWidgets('un PDF con contraseña se rechaza con mensaje en español', (
      tester,
    ) async {
      await _montar(
        tester,
        extractor: _Extractor(
          error: const ErrorLecturaPdf(CodigosPdf.conContrasena),
        ),
      );
      await _abrirYElegir(tester);
      expect(_clave('pdf-error'), findsOneWidget);
      expect(find.textContaining('contraseña'), findsOneWidget);
      expect(_clave('pdf-guardar'), findsNothing);
    });

    testWidgets('un archivo demasiado grande se explica al elegirlo', (
      tester,
    ) async {
      await _montar(
        tester,
        selector: () async =>
            throw const ErrorLecturaPdf(CodigosPdf.archivoDemasiadoGrande),
      );
      await _abrirYElegir(tester);
      expect(_clave('pdf-error-elegir'), findsOneWidget);
      expect(find.textContaining('5 MB'), findsOneWidget);
      expect(_clave('pdf-elegir'), findsOneWidget, reason: 'puede reintentar');
    });

    testWidgets('cerrar el selector sin elegir no cambia nada', (tester) async {
      await _montar(tester, selector: () async => null);
      await _abrirYElegir(tester);
      expect(_clave('pdf-elegir'), findsOneWidget);
      expect(_clave('pdf-error-elegir'), findsNothing);
    });
  });

  group('cargando y cancelar (EC18)', () {
    testWidgets('mientras lee muestra «Leyendo» y Cancelar vuelve al inicio', (
      tester,
    ) async {
      final espera = Completer<void>();
      final extractor = _Extractor(
        documento: _ficticio(),
        espera: espera.future,
      );
      await _montar(tester, extractor: extractor);
      await _ir(tester, rutaImportarEstadoCuentaPdf);
      await tester.tap(_clave('pdf-elegir'));
      await tester.pump();
      await tester.pump();
      expect(_clave('pdf-leyendo'), findsOneWidget);
      expect(find.textContaining('Leyendo'), findsWidgets);
      await tester.tap(_clave('pdf-cancelar'));
      await tester.pumpAndSettle();
      expect(_clave('pdf-elegir'), findsOneWidget);
      // Aunque la lectura termine después, la pantalla ya no la usa.
      espera.complete();
      await tester.pumpAndSettle();
      expect(_clave('pdf-elegir'), findsOneWidget);
      expect(_clave('pdf-encabezado'), findsNothing);
    });
  });

  group('letra grande (EC23)', () {
    testWidgets('a 200 % en 900 dp no se desborda y Guardar sigue a la vista', (
      tester,
    ) async {
      await _montar(
        tester,
        extractor: _Extractor(documento: _ficticio(importes: _sobregiro)),
        escala: 2.0,
        tamano: const Size(900, 900),
      );
      final recolector = await recolectar(() async {
        await _abrirYElegir(tester);
      });
      expect(recolector.desbordes, isEmpty, reason: '${recolector.desbordes}');
      final guardar = tester.getRect(_clave('pdf-guardar'));
      expect(guardar.bottom, lessThanOrEqualTo(900));
      expect(guardar.top, greaterThanOrEqualTo(0));
      // Y el sobregiro se puede ver completo, sin recortar.
      await tester.scrollUntilVisible(
        find.text(r'-$50.00').first,
        300,
        scrollable: find
            .descendant(
              of: find.byType(ContenidoLaptop),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text(r'-$50.00'), findsWidgets);
    });
  });

  // B-5 (revisión de la Fase 8): la misma pantalla a 360 dp, con letra 2.0, en
  // los cuatro estilos de día y de noche, con zonas táctiles de 48 dp y la guía
  // de contraste de Flutter, en cada estado de la pantalla.
  group('los cuatro estilos, 360 dp, letra 2.0 (B-5)', () {
    Future<void> estilizar(
      WidgetTester tester,
      Estilo estilo,
      Brightness brillo,
    ) async {
      final c = _contenedor(tester);
      c.read(estiloProvider.notifier).elegir(estilo);
      c
          .read(preferenciaClaroOscuroProvider.notifier)
          .cambiarModo(
            brillo == Brightness.dark
                ? ModoClaroOscuro.oscuro
                : ModoClaroOscuro.claro,
          );
      await tester.pump();
      await tester.pump(duracionCambioTema);
      await tester.pump(const Duration(seconds: 1));
    }

    DocumentoDeTexto noReconocido() => DocumentoDeTexto.desdeFragmentos([
      [
        FragmentoDeTexto('Otro documento cualquiera', x: 10, y: 10, ancho: 150),
        for (var i = 0; i < 8; i++)
          FragmentoDeTexto(
            'Línea de relleno número $i sin ningún dato del banco',
            x: 10,
            y: 50.0 + i * 12,
            ancho: 260,
          ),
      ],
    ]);

    // Cada estado: cómo se arma el extractor, qué botones deben verse (todos
    // de 48 dp) y, si lo hay, qué hacer para llegar a él.
    final estados = <String, _EstadoDePantalla>{
      'inicial': _EstadoDePantalla(
        extractor: () => _Extractor(documento: _ficticio()),
        botones: const ['pdf-elegir'],
        elegir: false,
      ),
      'vista previa con sobregiro': _EstadoDePantalla(
        extractor: () => _Extractor(documento: _ficticio(importes: _sobregiro)),
        botones: const ['pdf-guardar', 'pdf-descartar'],
      ),
      'no cuadra': _EstadoDePantalla(
        extractor: () =>
            _Extractor(documento: _ficticio(importes: {'saldo_total': 1})),
        botones: const ['pdf-guardar', 'pdf-descartar', 'pdf-capturar-a-mano'],
      ),
      'formato no reconocido': _EstadoDePantalla(
        extractor: () => _Extractor(documento: noReconocido()),
        botones: const ['pdf-capturar-a-mano', 'pdf-otro'],
      ),
      'parece una imagen': _EstadoDePantalla(
        extractor: () => _Extractor(
          documento: DocumentoDeTexto.desdeFragmentos([<FragmentoDeTexto>[]]),
        ),
        botones: const ['pdf-capturar-a-mano', 'pdf-otro'],
      ),
      'error con contraseña': _EstadoDePantalla(
        extractor: () =>
            _Extractor(error: const ErrorLecturaPdf(CodigosPdf.conContrasena)),
        botones: const ['pdf-otro'],
      ),
      'con archivo adjunto': _EstadoDePantalla(
        extractor: () => _Extractor(
          error: const ErrorLecturaPdf(CodigosPdf.conArchivoAdjunto),
        ),
        botones: const ['pdf-otro'],
      ),
      'leyendo': _EstadoDePantalla(
        extractor: () => _Extractor(
          documento: _ficticio(),
          espera: Completer<void>().future,
        ),
        botones: const ['pdf-cancelar'],
        leyendo: true,
      ),
    };

    for (final estilo in todosLosEstilos) {
      for (final brillo in Brightness.values) {
        for (final e in estados.entries) {
          testWidgets('${estilo.id} ${brillo.name} · ${e.key}', (tester) async {
            final handle = tester.ensureSemantics();
            // Se monta directo a 360 dp con letra 2.0: la pantalla de inicio
            // ya no se desborda ahí.
            await _montar(
              tester,
              extractor: e.value.extractor(),
              escala: 2.0,
              tamano: const Size(360, 800),
            );
            await estilizar(tester, estilo, brillo);
            await _ir(tester, rutaImportarEstadoCuentaPdf);
            final recolector = await recolectar(() async {
              await tester.pump(const Duration(milliseconds: 400));
              if (e.value.leyendo || e.value.elegir) {
                await tester.ensureVisible(_clave('pdf-elegir'));
                await tester.pump();
                await tester.tap(_clave('pdf-elegir'));
                if (e.value.leyendo) {
                  await tester.pump();
                  await tester.pump();
                } else {
                  await tester.pumpAndSettle();
                }
              }
            });
            expect(
              recolector.desbordes,
              isEmpty,
              reason: '${recolector.desbordes}',
            );
            expect(tester.takeException(), isNull);
            for (final k in e.value.botones) {
              final boton = _clave(k);
              // Las listas arman solo lo cercano: se baja hasta el botón.
              if (boton.evaluate().isEmpty) {
                await tester.scrollUntilVisible(
                  boton,
                  300,
                  scrollable: find
                      .descendant(
                        of: find.byType(ContenidoLaptop),
                        matching: find.byType(Scrollable),
                      )
                      .first,
                );
              }
              expect(boton, findsWidgets, reason: k);
              await tester.ensureVisible(boton.first);
              await tester.pump();
              final tam = tester.getSize(boton.first);
              expect(tam.height, greaterThanOrEqualTo(48), reason: k);
              expect(tam.width, greaterThanOrEqualTo(48), reason: k);
              final r = tester.getRect(boton.first);
              expect(r.left, greaterThanOrEqualTo(0), reason: k);
              expect(r.right, lessThanOrEqualTo(360), reason: '$k a 360 dp');
            }
            await expectLater(tester, meetsGuideline(textContrastGuideline));
            await expectLater(
              tester,
              meetsGuideline(androidTapTargetGuideline),
            );
            await expectLater(
              tester,
              meetsGuideline(labeledTapTargetGuideline),
            );
            handle.dispose();
          });
        }
      }
    }
  });
}

class _EstadoDePantalla {
  _EstadoDePantalla({
    required this.extractor,
    required this.botones,
    this.elegir = true,
    this.leyendo = false,
  });

  final _Extractor Function() extractor;
  final List<String> botones;

  /// Si se toca «Elegir PDF» (y se espera a que termine) para llegar al estado.
  final bool elegir;

  /// Se queda en «Leyendo…» (la lectura no termina).
  final bool leyendo;
}
