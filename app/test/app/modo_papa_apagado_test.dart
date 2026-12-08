// Interruptor «Módulo de Papá y Cuidados» (decisión del dueño, 9/dic/2026):
// con él APAGADO (la configuración real de la app) la app no muestra nada de
// Papá ni de Cuidados: sin rutas, sin pestañas, sin accesos, sin textos «de
// Papá» en Finanzas ni en Alimentación, sin recordatorios, sin «Algo de
// Cuidados» en la tablet de la casa; la cuenta de la cuidadora ve «Esta cuenta
// no está activa por ahora». El interruptor de Ajustes lo vuelve a encender y
// entonces todo reaparece. Nada se borró: es solo lo que se muestra.
import 'package:finanzas_dominio/finanzas_dominio.dart' show TipoLibro;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/app_gravity.dart';
import 'package:gravity/app/avisos/con_avisos.dart';
import 'package:gravity/app/navegacion.dart';
import 'package:gravity/app/router.dart';
import 'package:gravity/diseno/proveedores.dart' show montosVisiblesProvider;
import 'package:gravity/app/sesion_efectiva.dart';
import 'package:gravity/modulos/ajustes/papa/opcion_modo_papa.dart';
import 'package:gravity/modulos/gravity/ordenes/barra_ordenes.dart';
import 'package:gravity/modulos/alimentacion/estado/proveedores.dart'
    show menuElegidoProvider, servicioAlimentacionProvider;
import 'package:gravity/modulos/alimentacion/datos/modelos.dart' show MenuId;
import 'package:gravity/modulos/finanzas/datos/demostracion.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_memoria.dart';
import 'package:gravity/modulos/finanzas/estado/proveedores.dart';
import 'package:gravity/modulos/finanzas/finanzas.dart' show SeccionFinanzas;
import 'package:gravity/modulos/finanzas/pantallas/vista_papa/tarjeta_vista_papa_dueno.dart';
import 'package:gravity/nucleo/avisos/notificador.dart';
import 'package:gravity/nucleo/avisos/proveedores_avisos.dart';
import 'package:gravity/nucleo/contratos/dispositivo.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/contratos/rutas.dart';
import 'package:gravity/nucleo/herramientas/herramientas.dart'
    show registroDeGravity;
import 'package:gravity/nucleo/papa/modo_papa.dart';
import 'package:gravity/nucleo/sesion/servicio_sesion_demostracion.dart';
import 'package:gravity/nucleo/tablet/controlador_tablet.dart';

import '../modulos/finanzas/ayuda_finanzas.dart' as fin;
import 'ayuda_plataforma.dart';
import 'tablet_tipos_test.dart' show id, montarPublica;

ProviderContainer _c(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(AppGravity)));

String _ubicacion(WidgetTester tester) =>
    _c(tester)
        .read(routerProvider)
        .routerDelegate
        .currentConfiguration
        .uri
        .path;

Future<void> _ir(WidgetTester tester, String ruta) async {
  _c(tester).read(routerProvider).go(ruta);
  await tester.pumpAndSettle();
}

Finder _pestana(String etiqueta) => find.descendant(
  of: find.byType(NavigationBar),
  matching: find.text(etiqueta),
);

/// Todo lo de Papá y de Cuidados que no debe verse (en minúsculas).
const _prohibidoVer = [
  'cuidados',
  'mi turno',
  'medicamento',
  'instrucciones',
  'consentimientos',
  'entrega de turno',
  'de papá',
  'menú de papá',
  'pedir ver finanzas',
];

void _sinNadaDePapa(WidgetTester tester, {List<String> permitido = const []}) {
  // Los accesos de «Más» y de la franja de la laptop, por su título exacto.
  expect(find.text('Resumen del día'), findsNothing);
  final texto = textoVisible(tester);
  for (final prohibido in _prohibidoVer) {
    if (permitido.contains(prohibido)) continue;
    expect(texto, isNot(contains(prohibido)), reason: prohibido);
  }
  expect(find.byKey(const ValueKey('tarjeta-cuidados')), findsNothing);
  expect(find.byKey(const ValueKey('panel-cuidados')), findsNothing);
}

Future<void> _montarAportacion(
  WidgetTester tester, {
  required bool papa,
}) async {
  final sesion = fin.sesionDe(Rol.dueno);
  final repo = fin.repositorioDe(sesion);
  addTearDown(repo.cerrar);
  await montarApp(
    tester,
    dispositivo: TipoDispositivo.laptop,
    sesion: ServicioSesionDemostracion(inicial: sesion),
    papaConectado: papa,
    extras: [repositorioFinanzasProvider.overrideWithValue(repo)],
  );
  tester.view.physicalSize = const Size(1440, 4000);
  _c(tester).read(montosVisiblesProvider.notifier).fijar(true);
  await _ir(tester, SeccionFinanzas.aportacion.ruta);
}

/// La barra de órdenes de GRAVITY (laptop) con el interruptor en [papa].
Future<List<String>> _ordenarEnLaBarra(
  WidgetTester tester,
  String orden, {
  required bool papa,
  Rol rol = Rol.dueno,
}) async {
  final rutas = <String>[];
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        esCuentaMaestraProvider.overrideWithValue(false),
        almacenModoPapaProvider.overrideWithValue(
          AlmacenModoPapaMemoria(conectado: papa),
        ),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: BarraOrdenes(
            rol: rol,
            onNavegar: rutas.add,
            dispositivo: TipoDispositivo.laptop,
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byType(TextField));
  await tester.pump();
  await tester.enterText(find.byType(TextField), orden);
  await tester.pump();
  await tester.testTextInput.receiveAction(TextInputAction.go);
  await tester.pump();
  return rutas;
}

void main() {
  group('con el interruptor APAGADO', () {
    for (final dispositivo in [
      TipoDispositivo.telefono,
      TipoDispositivo.laptop,
    ]) {
      testWidgets('dueño en ${dispositivo.name}: ni Cuidados ni lo de Papá en '
          'Hoy; sus rutas lo regresan al inicio', (tester) async {
        await montarApp(
          tester,
          dispositivo: dispositivo,
          sesion: sesionCon(Rol.dueno),
          papaConectado: false,
        );
        await construirTodo(tester);
        _sinNadaDePapa(tester);
        expect(find.byType(TarjetaVistaPapaDueno), findsNothing);
        for (final ruta in [
          Rutas.cuidados,
          RutasApp.cuidadosMedicamentos,
          RutasApp.cuidadosInstrucciones,
          RutasApp.cuidadosConsentimientos,
          RutasApp.cuidadosResumenDia,
          RutasApp.solicitudes,
          RutasApp.vistaPapa,
        ]) {
          await _ir(tester, ruta);
          expect(_ubicacion(tester), Rutas.inicio, reason: ruta);
        }
      });
    }

    testWidgets('dueño en el teléfono: «Más» sin Cuidados, sin instrucciones, '
        'consentimientos ni resumen del día', (tester) async {
      await montarApp(
        tester,
        dispositivo: TipoDispositivo.telefono,
        sesion: sesionCon(Rol.dueno),
        papaConectado: false,
      );
      await tester.tap(find.text('Más'));
      await tester.pumpAndSettle();
      expect(_ubicacion(tester), RutasApp.mas);
      _sinNadaDePapa(tester);
      // Lo demás sigue ahí.
      expect(find.text('Alimentación'), findsOneWidget);
      expect(find.text('Ajustes'), findsOneWidget);
    });

    testWidgets('el familiar no ve «Pedir ver finanzas de Papá» ni '
        'Alimentación (solo era el menú de Papá)', (tester) async {
      await montarApp(
        tester,
        dispositivo: TipoDispositivo.telefono,
        sesion: sesionCon(Rol.familiar),
        papaConectado: false,
      );
      await tester.tap(find.text('Más'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('acceso-pedir-vista-papa')),
        findsNothing,
      );
      expect(find.text('Alimentación'), findsNothing);
      _sinNadaDePapa(tester);
      for (final ruta in [RutasApp.vistaPapa, Rutas.alimentacion]) {
        await _ir(tester, ruta);
        expect(_ubicacion(tester), Rutas.inicio, reason: ruta);
      }
    });

    {
      testWidgets('la cuenta de la cuidadora en el teléfono: «Esta '
          'cuenta no está activa por ahora», sin datos', (tester) async {
        await montarApp(
          tester,
          dispositivo: TipoDispositivo.telefono,
          sesion: sesionCon(Rol.cuidador),
          papaConectado: false,
        );
        expect(find.text(textoCuentaNoActiva), findsOneWidget);
        expect(_ubicacion(tester), RutasApp.cuentaInactiva);
        expect(find.byType(NavigationBar), findsNothing);
        expect(find.byType(NavigationRail), findsNothing);
        final texto = textoVisible(tester);
        for (final prohibido in [
          'turno',
          'medicamento',
          'comida',
          'bitácora',
          'solicitudes',
        ]) {
          expect(texto, isNot(contains(prohibido)), reason: prohibido);
        }
        // Sus rutas de siempre no la sacan de ahí.
        for (final ruta in [
          Rutas.cuidados,
          RutasApp.cuidadosMedicamentos,
          RutasApp.solicitudes,
          Rutas.ajustes,
          Rutas.inicio,
        ]) {
          await _ir(tester, ruta);
          expect(_ubicacion(tester), RutasApp.cuentaInactiva, reason: ruta);
          expect(find.text(textoCuentaNoActiva), findsOneWidget);
        }
        expect(
          find.byKey(const ValueKey('cuenta-inactiva-salir')),
          findsOneWidget,
        );
      });
    }

    testWidgets('la cuidadora sin el interruptor encendido no puede entrar '
        'con PIN a la tablet de la casa (ni aparece en la lista)', (
      tester,
    ) async {
      await montarApp(
        tester,
        dispositivo: TipoDispositivo.tablet,
        sesion: sesionCon(Rol.casa),
        almacen: await almacenConPersonas({
          Rol.dueno: '246813',
          Rol.cuidador: '4444',
        }),
        papaConectado: false,
      );
      expect(find.text('Dueño de ejemplo'), findsOneWidget);
      expect(find.text('Cuidadora de ejemplo'), findsNothing);
      // Aunque alguien llame al controlador directamente.
      final resultado = await _c(tester)
          .read(controladorTabletProvider.notifier)
          .desbloquearConPin(id(Rol.cuidador), '4444');
      expect(resultado, ResultadoDesbloqueo.noPermitida);
    });

    testWidgets('la tablet de la casa: sin «Algo de Cuidados», sin contexto '
        'de Cuidados ni «Turno de cuidados»', (tester) async {
      await montarApp(
        tester,
        dispositivo: TipoDispositivo.tablet,
        sesion: sesionCon(Rol.casa),
        almacen: await almacenConPersonas({
          Rol.dueno: '246813',
          Rol.cuidador: '4444',
        }),
        papaConectado: false,
      );
      expect(find.widgetWithText(ChoiceChip, 'Cuidados'), findsNothing);
      expect(find.text('Turno de cuidados'), findsNothing);
      expect(find.widgetWithText(ChoiceChip, 'Cocina'), findsOneWidget);
      // Aunque el contexto guardado fuera el de Cuidados, se muestra el general.
      await tester.tap(find.byKey(const ValueKey('registrar-tablet-casa')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('casa-personal-cuidados')),
        findsNothing,
      );
      expect(find.text('Algo de Cuidados'), findsNothing);
      // Lo demás de «Registrar» sigue.
      expect(find.byKey(const ValueKey('casa-personal-gasto')), findsOneWidget);
    });

    testWidgets('Alimentación del dueño: el menú por omisión es el de la '
        'pareja y el dueño; nada de Papá', (tester) async {
      await montarApp(
        tester,
        dispositivo: TipoDispositivo.telefono,
        sesion: sesionCon(Rol.dueno),
        papaConectado: false,
      );
      await _ir(tester, Rutas.alimentacion);
      expect(_ubicacion(tester), Rutas.alimentacion);
      expect(_c(tester).read(menuElegidoProvider), MenuId.pareja);
      expect(_c(tester).read(servicioAlimentacionProvider).menusVisibles, [
        MenuId.pareja,
      ]);
      expect(find.text('Papá'), findsNothing);
      expect(find.byType(SegmentedButton<MenuId>), findsNothing);
      _sinNadaDePapa(tester);
      // La lista de compras tampoco ofrece lo de Papá.
      await _ir(tester, '${Rutas.alimentacion}/compras');
      expect(find.byKey(const Key('solicitudes_papa')), findsNothing);
      _sinNadaDePapa(tester);
    });

    testWidgets('Finanzas del dueño: sin el libro de Papá, sin albaceas ni '
        'textos «de Papá»; su dinero no cambia', (tester) async {
      final sesion = fin.sesionDe(Rol.dueno);
      final repo = fin.repositorioDe(sesion);
      addTearDown(repo.cerrar);
      await montarApp(
        tester,
        dispositivo: TipoDispositivo.laptop,
        sesion: ServicioSesionDemostracion(inicial: sesion),
        papaConectado: false,
        extras: [repositorioFinanzasProvider.overrideWithValue(repo)],
      );
      tester.view.physicalSize = const Size(1440, 4000);
      _c(tester).read(montosVisiblesProvider.notifier).fijar(true);
      await _ir(tester, SeccionFinanzas.ajustes.ruta);
      final c = _c(tester).read(contextoFinanzasProvider).requireValue;
      expect(c.libros.where((l) => l.tipo == TipoLibro.representado), isEmpty);
      expect(
        c.datos.libros.where((l) => l.tipo == TipoLibro.representado),
        isEmpty,
      );
      // Su libro y el de la casa siguen.
      expect(
        c.libros.where((l) => l.tipo != TipoLibro.representado),
        isNotEmpty,
      );
      expect(find.byKey(const ValueKey('ajustes-libros')), findsOneWidget);
      expect(textoVisible(tester), contains('libros'));
      expect(textoVisible(tester), isNot(contains('albaceas')));
      expect(
        find.byKey(const ValueKey('ajustes-nuevo-representado')),
        findsNothing,
      );
      final texto = textoVisible(tester);
      for (final prohibido in ['papá', 'albacea', 'representado']) {
        expect(texto, isNot(contains(prohibido)), reason: prohibido);
      }
      // Los datos siguen en el repositorio (el servidor): no se borró nada.
      expect(
        repo.datos.libros.any((l) => l.tipo == TipoLibro.representado),
        isTrue,
      );
      expect(IdsDemostracion.libroDueno, isNotEmpty);
    });

    testWidgets('la aportación a la casa no muestra la parte de Papá; las del '
        'dueño y la pareja no cambian', (tester) async {
      await _montarAportacion(tester, papa: false);
      expect(find.byKey(const ValueKey('aporte-tarjeta')), findsOneWidget);
      expect(find.byKey(const ValueKey('aporte-dueno')), findsOneWidget);
      expect(find.byKey(const ValueKey('aporte-pareja')), findsOneWidget);
      expect(find.byKey(const ValueKey('aporte-papa')), findsNothing);
      expect(textoVisible(tester), isNot(contains('papá')));
    });

    testWidgets('la barra de órdenes de GRAVITY no reconoce «abre cuidados» '
        'ni «papá»; las demás órdenes siguen', (tester) async {
      for (final orden in ['abre cuidados', 'abre papá', 'cuidados']) {
        expect(
          await _ordenarEnLaBarra(tester, orden, papa: false),
          isEmpty,
          reason: orden,
        );
        expect(
          find.textContaining('Abrir Cuidados'),
          findsNothing,
          reason: orden,
        );
      }
      expect(await _ordenarEnLaBarra(tester, 'abre presupuesto', papa: false), [
        Rutas.finanzas,
      ]);
    });

    testWidgets('la herramienta de conversación «cuidados.abrir» no existe '
        'para GRAVITY', (tester) async {
      // El panel de conversación usa el mismo registro con el interruptor.
      final registro = registroDeGravity();
      expect(
        registro.buscar('cuidados.abrir', rol: Rol.dueno, papaConectado: false),
        isNull,
      );
      expect(registro.buscar('cuidados.abrir', rol: Rol.dueno), isNotNull);
    });

    testWidgets('el resumen de Hoy no menciona nada de Papá ni de Cuidados', (
      tester,
    ) async {
      await montarApp(
        tester,
        dispositivo: TipoDispositivo.telefono,
        sesion: sesionCon(Rol.dueno),
        papaConectado: false,
      );
      await construirTodo(tester);
      expect(find.byKey(const ValueKey('tarjeta-cuidados')), findsNothing);
      expect(textoVisible(tester), isNot(contains('cuidados')));
      expect(textoVisible(tester), isNot(contains('papá')));
    });

    testWidgets('no se programa ningún recordatorio de Cuidados; los ya '
        'programados se cancelan al apagarse y vuelven al encenderse', (
      tester,
    ) async {
      final notificador = NotificadorEnMemoria();
      // Encendido: la cuidadora de turno recibe sus recordatorios de comida.
      Future<void> montar({required bool papa}) => montarApp(
        tester,
        dispositivo: TipoDispositivo.telefono,
        sesion: sesionCon(Rol.cuidador),
        papaConectado: papa,
        extras: [notificadorProvider.overrideWithValue(notificador)],
      );
      // Solo lo de Cuidados (los recordatorios de Finanzas siguen donde están).
      const deCuidados = {
        'Hora de la comida',
        'Es hora de dejar tus notas',
        'Hora de un recordatorio de cuidado',
      };
      Iterable<String> titulos() => notificador.programadas.values
          .map((p) => p.notificacion.titulo)
          .where(deCuidados.contains);

      await montar(papa: true);
      await tester.pumpAndSettle();
      expect(titulos(), isNotEmpty, reason: 'con el módulo, se programan');

      // Apagar el módulo cancela lo programado.
      _c(tester).read(modoPapaConectadoProvider.notifier).fijar(false);
      await tester.pumpAndSettle();
      expect(titulos(), isEmpty);
      expect(_ubicacion(tester), RutasApp.cuentaInactiva);

      // Y encenderlo lo vuelve a programar.
      _c(tester).read(modoPapaConectadoProvider.notifier).fijar(true);
      await tester.pumpAndSettle();
      expect(titulos(), isNotEmpty);
      expect(_ubicacion(tester), Rutas.cuidados);
    });

    testWidgets('apagado desde el inicio no programa nada', (tester) async {
      final notificador = NotificadorEnMemoria();
      await montarApp(
        tester,
        dispositivo: TipoDispositivo.telefono,
        sesion: sesionCon(Rol.cuidador),
        papaConectado: false,
        extras: [notificadorProvider.overrideWithValue(notificador)],
      );
      await tester.pumpAndSettle();
      expect(
        notificador.programadas.values.map((p) => p.notificacion.titulo),
        isNot(
          anyOf(
            contains('Hora de la comida'),
            contains('Es hora de dejar tus notas'),
          ),
        ),
      );
      expect(
        _c(tester).read(contextoAvisosProvider).recibeCuidados,
        isFalse,
        reason: 'ni recibe avisos de Cuidados',
      );
      expect(_c(tester).read(contextoAvisosProvider).papaConectado, isFalse);
    });
  });

  group('la opción de Ajustes', () {
    testWidgets('está apagada, dice la verdad y solo la ve quien administra', (
      tester,
    ) async {
      await montarApp(
        tester,
        dispositivo: TipoDispositivo.telefono,
        sesion: sesionCon(Rol.dueno),
        papaConectado: false,
      );
      await _ir(tester, Rutas.ajustes);
      await construirTodo(tester);
      final opcion = find.byKey(const ValueKey('ajustes-modo-papa'));
      await tester.ensureVisible(opcion);
      expect(find.text('Módulo de Papá y Cuidados'), findsOneWidget);
      expect(find.text(textoModoPapaDesconectado), findsOneWidget);
      expect(tester.widget<SwitchListTile>(opcion).value, isFalse);
      expect(puedeCambiarModoPapa(Rol.dueno), isTrue);
      expect(puedeCambiarModoPapa(Rol.coadministrador), isFalse);
      expect(puedeCambiarModoPapa(Rol.familiar), isFalse);
      expect(puedeCambiarModoPapa(Rol.dueno, esMaestra: true), isTrue);
      expect(
        puedeCambiarModoPapa(Rol.coadministrador, esMaestra: true),
        isFalse,
      );
    });

    testWidgets('la pareja no ve la opción', (tester) async {
      await montarApp(
        tester,
        dispositivo: TipoDispositivo.telefono,
        sesion: sesionCon(Rol.coadministrador),
        papaConectado: false,
      );
      await _ir(tester, Rutas.ajustes);
      expect(find.byKey(const ValueKey('ajustes-modo-papa')), findsNothing);
    });

    testWidgets('encenderla pide confirmación; cancelar la deja apagada', (
      tester,
    ) async {
      final almacen = AlmacenModoPapaMemoria(conectado: false);
      await montarApp(
        tester,
        dispositivo: TipoDispositivo.telefono,
        sesion: sesionCon(Rol.dueno),
        papaConectado: false,
        almacenPapa: almacen,
      );
      await _ir(tester, Rutas.ajustes);
      await construirTodo(tester);
      final opcion = find.byKey(const ValueKey('ajustes-modo-papa'));
      await tester.ensureVisible(opcion);
      await tester.tap(opcion);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('confirmar-modo-papa')), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(_c(tester).read(modoPapaConectadoProvider), isFalse);
      expect(almacen.leer(), isFalse);
    });

    testWidgets('confirmarla lo enciende, se recuerda y todo reaparece', (
      tester,
    ) async {
      final almacen = AlmacenModoPapaMemoria(conectado: false);
      await montarApp(
        tester,
        dispositivo: TipoDispositivo.telefono,
        sesion: sesionCon(Rol.dueno),
        papaConectado: false,
        almacenPapa: almacen,
      );
      // Apagado: Cuidados no existe.
      await _ir(tester, Rutas.cuidados);
      expect(_ubicacion(tester), Rutas.inicio);

      await _ir(tester, Rutas.ajustes);
      await construirTodo(tester);
      final opcion = find.byKey(const ValueKey('ajustes-modo-papa'));
      await tester.ensureVisible(opcion);
      await tester.tap(opcion);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirmar-modo-papa-si')));
      await tester.pumpAndSettle();

      expect(_c(tester).read(modoPapaConectadoProvider), isTrue);
      expect(almacen.leer(), isTrue, reason: 'se recuerda en el equipo');
      expect(find.text(textoModoPapaConectado), findsOneWidget);

      // Todo reaparece: la ruta, «Más» y lo de Alimentación.
      await _ir(tester, Rutas.cuidados);
      expect(_ubicacion(tester), Rutas.cuidados);
      await _ir(tester, RutasApp.mas);
      expect(find.text('Cuidados'), findsWidgets);
      expect(
        _c(tester).read(servicioAlimentacionProvider).menusVisibles,
        contains(MenuId.papa),
      );

      // Y se puede volver a apagar sin confirmación.
      await _ir(tester, Rutas.ajustes);
      await construirTodo(tester);
      await tester.ensureVisible(opcion);
      await tester.tap(opcion);
      await tester.pumpAndSettle();
      expect(_c(tester).read(modoPapaConectadoProvider), isFalse);
      expect(almacen.leer(), isFalse);
      expect(_ubicacion(tester), Rutas.ajustes);
      await _ir(tester, Rutas.cuidados);
      expect(_ubicacion(tester), Rutas.inicio);
    });
  });

  group('con el interruptor ENCENDIDO todo está como antes', () {
    testWidgets('el dueño ve Cuidados en «Más» y entra a sus rutas', (
      tester,
    ) async {
      await montarApp(
        tester,
        dispositivo: TipoDispositivo.telefono,
        sesion: sesionCon(Rol.dueno),
      );
      await tester.tap(find.text('Más'));
      await tester.pumpAndSettle();
      expect(find.text('Cuidados'), findsWidgets);
      await _ir(tester, Rutas.cuidados);
      expect(_ubicacion(tester), Rutas.cuidados);
    });

    testWidgets('la cuidadora tiene su turno y sus pestañas', (tester) async {
      await montarApp(
        tester,
        dispositivo: TipoDispositivo.telefono,
        sesion: sesionCon(Rol.cuidador),
      );
      expect(_ubicacion(tester), Rutas.cuidados);
      expect(_pestana('Mi turno'), findsOneWidget);
      expect(find.text(textoCuentaNoActiva), findsNothing);
    });

    testWidgets('Finanzas del dueño ve el libro de Papá y sus albaceas', (
      tester,
    ) async {
      final sesion = fin.sesionDe(Rol.dueno);
      final repo = fin.repositorioDe(sesion);
      addTearDown(repo.cerrar);
      await montarApp(
        tester,
        dispositivo: TipoDispositivo.laptop,
        sesion: ServicioSesionDemostracion(inicial: sesion),
        extras: [repositorioFinanzasProvider.overrideWithValue(repo)],
      );
      tester.view.physicalSize = const Size(1440, 4000);
      _c(tester).read(montosVisiblesProvider.notifier).fijar(true);
      await _ir(tester, SeccionFinanzas.ajustes.ruta);
      final c = _c(tester).read(contextoFinanzasProvider).requireValue;
      expect(
        c.libros.where((l) => l.tipo == TipoLibro.representado),
        isNotEmpty,
      );
      expect(textoVisible(tester), contains('albacea'));
    });

    testWidgets('la barra de órdenes reconoce «abre cuidados»', (tester) async {
      expect(await _ordenarEnLaBarra(tester, 'abre cuidados', papa: true), [
        Rutas.cuidados,
      ]);
    });

    testWidgets('la aportación a la casa muestra a Papá', (tester) async {
      await _montarAportacion(tester, papa: true);
      expect(find.byKey(const ValueKey('aporte-papa')), findsOneWidget);
      expect(textoVisible(tester), contains('papá'));
    });

    testWidgets('la tablet de la casa ofrece «Algo de Cuidados»', (
      tester,
    ) async {
      await montarPublica(tester);
      expect(find.widgetWithText(ChoiceChip, 'Cuidados'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('registrar-tablet-casa')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('casa-personal-cuidados')),
        findsOneWidget,
      );
    });
  });

  test('los datos que ven los recordatorios locales de Finanzas pierden el '
      'libro de Papá con el módulo apagado', () {
    final repo = fin.repositorioDe(fin.sesionDe(Rol.dueno));
    addTearDown(repo.cerrar);
    final datos = repo.datos;
    expect(datos.libros.any((l) => l.tipo == TipoLibro.representado), isTrue);
    final sin = datosSinLibroDePapa(datos);
    expect(sin.libros.any((l) => l.tipo == TipoLibro.representado), isFalse);
    expect(sin.libros.length, datos.libros.length - 1);
    // Lo demás no se toca.
    expect(sin.cuentas.length, datos.cuentas.length);
    expect(sin.ingresos.length, datos.ingresos.length);
  });

  test('guardia: el módulo conserva el reflejo de la matriz (D5)', () {
    // Apagar el interruptor no toca los permisos: solo oculta.
    expect(rutaDeModulo(Modulo.cuidados), Rutas.cuidados);
    expect(
      reprogramarCuidadosDeEsteEquipo,
      isNotNull,
      reason: 'el programador de recordatorios sigue en su lugar',
    );
    expect(RepositorioFinanzasEnMemoria, isNotNull);
  });
}
