import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/navegacion.dart' show RutasApp, TipoRegistro;
import 'package:gravity/app/pantallas/registro_rapido.dart' show llaveRegistro;
import 'package:gravity/app/sesion_efectiva.dart';
import 'package:gravity/modulos/gravity/ordenes/barra_ordenes.dart';
import 'package:gravity/nucleo/contratos/dispositivo.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/contratos/rutas.dart';
import 'package:gravity/nucleo/herramientas/herramientas.dart';

void _sinNavegar(String ruta) {}

/// La barra abajo, como en la pantalla principal de la laptop. La marca de
/// cuenta maestra sale de la sesión ([esCuentaMaestraProvider]) salvo que la
/// barra la reciba en [esMaestraDelWidget].
Widget _app(
  Rol rol,
  List<String> rutas, {
  TipoDispositivo? dispositivo = TipoDispositivo.laptop,
  bool esMaestraEnSesion = false,
  bool? esMaestraDelWidget,
  void Function(HojaDeRegistro hoja)? onAbrirHoja,
}) => ProviderScope(
  overrides: [esCuentaMaestraProvider.overrideWithValue(esMaestraEnSesion)],
  child: MaterialApp(
    home: Scaffold(
      body: Column(
        children: [
          const Expanded(child: Center(child: Text('Núcleo'))),
          Padding(
            padding: const EdgeInsets.all(16),
            child: BarraOrdenes(
              rol: rol,
              onNavegar: rutas.add,
              dispositivo: dispositivo,
              esMaestra: esMaestraDelWidget,
              onAbrirHoja: onAbrirHoja,
            ),
          ),
        ],
      ),
    ),
  ),
);

String? _ayuda(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField)).decoration!.hintText;

Future<void> _escribir(WidgetTester tester, String texto) async {
  await tester.tap(find.byType(TextField));
  await tester.pump();
  await tester.enterText(find.byType(TextField), texto);
  await tester.pump();
}

Future<void> _enviar(WidgetTester tester) async {
  await tester.testTextInput.receiveAction(TextInputAction.go);
  await tester.pump();
}

String _textoDelCampo(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField)).controller!.text;

void main() {
  test('constructor del contrato', () {
    // Si cambia la firma, esto deja de compilar.
    const barra = BarraOrdenes(rol: Rol.dueno, onNavegar: _sinNavegar);
    expect(barra.rol, Rol.dueno);
  });

  testWidgets('"abre presupuesto" + Enter abre Presupuesto y limpia la barra', (
    tester,
  ) async {
    final rutas = <String>[];
    await tester.pumpWidget(_app(Rol.dueno, rutas));
    await _escribir(tester, 'abre presupuesto');
    await _enviar(tester);
    expect(rutas, [RutasDeHerramientas.presupuestoFinanzas]);
    expect(_textoDelCampo(tester), isEmpty);
  });

  testWidgets('sugiere mientras se escribe y abre al tocar', (tester) async {
    final rutas = <String>[];
    await tester.pumpWidget(_app(Rol.dueno, rutas));
    await _escribir(tester, 'abre pre');
    expect(find.text('Abrir Presupuesto'), findsOneWidget);
    expect(find.text('«presupuesto» → Presupuesto'), findsOneWidget);
    // El panel se abre hacia arriba: la barra está abajo.
    expect(
      tester.getTopLeft(find.text('Abrir Presupuesto')).dy,
      lessThan(tester.getTopLeft(find.byType(TextField)).dy),
    );
    await tester.tap(find.text('Abrir Presupuesto'));
    await tester.pump();
    expect(rutas, [RutasDeHerramientas.presupuestoFinanzas]);
    expect(find.text('Abrir Presupuesto'), findsNothing);
  });

  testWidgets('"¿Quisiste decir…?" con un error de dedo', (tester) async {
    final rutas = <String>[];
    await tester.pumpWidget(_app(Rol.dueno, rutas));
    await _escribir(tester, 'abre presupusto');
    await _enviar(tester);
    expect(rutas, isEmpty);
    expect(find.text('¿Quisiste decir…?'), findsOneWidget);
    await tester.tap(find.text('Abrir Presupuesto'));
    await tester.pump();
    expect(rutas, [RutasDeHerramientas.presupuestoFinanzas]);
  });

  testWidgets('si no entiende, ofrece lo que el rol puede abrir', (
    tester,
  ) async {
    final rutas = <String>[];
    await tester.pumpWidget(_app(Rol.familiar, rutas));
    await _escribir(tester, 'abre finanzas');
    await _enviar(tester);
    expect(rutas, isEmpty);
    expect(find.textContaining('No entendí «abre finanzas»'), findsOneWidget);
    expect(find.text('Abrir Hábitos'), findsOneWidget);
    expect(find.text('Abrir Finanzas'), findsNothing);
  });

  testWidgets('familiar: no sugiere Finanzas ni Desarrollador', (tester) async {
    await tester.pumpWidget(_app(Rol.familiar, []));
    for (final texto in ['fin', 'pre', 'din', 'des', 'abre ']) {
      await _escribir(tester, texto);
      expect(find.text('Abrir Finanzas'), findsNothing, reason: texto);
      expect(find.text('Abrir Desarrollador'), findsNothing, reason: texto);
    }
  });

  testWidgets('dueño: "desarrollador" abre Ajustes › Desarrollador', (
    tester,
  ) async {
    final rutas = <String>[];
    await tester.pumpWidget(_app(Rol.dueno, rutas));
    await _escribir(tester, 'desarrollador');
    await _enviar(tester);
    expect(rutas, [Rutas.desarrollador]);
  });

  testWidgets('fuera de la laptop no ofrece Desarrollador (D16, M6)', (
    tester,
  ) async {
    for (final dispositivo in [
      TipoDispositivo.telefono,
      TipoDispositivo.tablet,
      null,
    ]) {
      final rutas = <String>[];
      await tester.pumpWidget(_app(Rol.dueno, rutas, dispositivo: dispositivo));
      await _escribir(tester, 'desa');
      expect(find.text('Abrir Desarrollador'), findsNothing);
      await _escribir(tester, 'desarrollador');
      await _enviar(tester);
      expect(rutas, isEmpty, reason: '$dispositivo');
      expect(find.text('Abrir Desarrollador'), findsNothing);
    }
  });

  testWidgets('la ayuda nombra un destino que el rol sí ve (M6)', (
    tester,
  ) async {
    await tester.pumpWidget(_app(Rol.dueno, []));
    expect(_ayuda(tester), contains('«abre presupuesto»'));
    await tester.pumpWidget(_app(Rol.familiar, []));
    await tester.pump();
    expect(_ayuda(tester), contains('«abre hábitos»'));
    expect(_ayuda(tester), isNot(contains('presupuesto')));
    await tester.pumpWidget(_app(Rol.cuidador, []));
    await tester.pump();
    expect(_ayuda(tester), contains('«abre solicitudes»'));
  });

  testWidgets('flechas para elegir y Enter para abrir', (tester) async {
    final rutas = <String>[];
    await tester.pumpWidget(_app(Rol.dueno, rutas));
    await _escribir(tester, 'abre ');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await _enviar(tester);
    // Sugerencias en orden: Inicio, Finanzas, …
    expect(rutas, [Rutas.finanzas]);
  });

  testWidgets('Esc cierra y limpia', (tester) async {
    await tester.pumpWidget(_app(Rol.dueno, []));
    await _escribir(tester, 'abre pre');
    expect(find.text('Abrir Presupuesto'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.text('Abrir Presupuesto'), findsNothing);
    expect(_textoDelCampo(tester), isEmpty);
  });

  testWidgets('Ctrl+K enfoca la barra', (tester) async {
    await tester.pumpWidget(_app(Rol.dueno, []));
    final campo = tester.widget<TextField>(find.byType(TextField));
    expect(campo.focusNode!.hasFocus, isFalse);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(campo.focusNode!.hasFocus, isTrue);
  });

  testWidgets('al cambiar de rol se actualizan los destinos', (tester) async {
    await tester.pumpWidget(_app(Rol.dueno, []));
    await _escribir(tester, 'fin');
    expect(find.text('Abrir Finanzas'), findsOneWidget);
    await tester.pumpWidget(_app(Rol.familiar, []));
    await tester.pump();
    expect(find.text('Abrir Finanzas'), findsNothing);
  });

  group('Finanzas (Fase 1)', () {
    testWidgets('"registrar gasto" abre la hoja: no navega ni guarda nada', (
      tester,
    ) async {
      final rutas = <String>[];
      final hojas = <HojaDeRegistro>[];
      await tester.pumpWidget(
        _app(Rol.coadministrador, rutas, onAbrirHoja: hojas.add),
      );
      await _escribir(tester, 'registrar gasto');
      await _enviar(tester);
      expect(hojas, [HojaDeRegistro.gasto]);
      expect(rutas, isEmpty);
      expect(_textoDelCampo(tester), isEmpty);
    });

    testWidgets('sin hoja conectada, en la laptop abre el registro rápido en '
        'un diálogo (como Ctrl + N)', (tester) async {
      final rutas = <String>[];
      await tester.pumpWidget(_app(Rol.dueno, rutas));
      await _escribir(tester, 'registrar gasto');
      await _enviar(tester);
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.byKey(llaveRegistro(TipoRegistro.gasto)), findsOneWidget);
      expect(rutas, isEmpty);
    });

    testWidgets('en el teléfono abre el registro rápido en una hoja inferior', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(Rol.dueno, [], dispositivo: TipoDispositivo.telefono),
      );
      await _escribir(tester, 'registra un gasto');
      await _enviar(tester);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.byKey(llaveRegistro(TipoRegistro.gasto)), findsOneWidget);
    });

    testWidgets('el gasto exige el verbo: "gasto" suelto, "nuevo gasto" y '
        '"anota gasto" no abren la hoja (23/oct)', (tester) async {
      final rutas = <String>[];
      final hojas = <HojaDeRegistro>[];
      await tester.pumpWidget(_app(Rol.dueno, rutas, onAbrirHoja: hojas.add));
      for (final orden in ['gasto', 'nuevo gasto', 'anota gasto']) {
        await _escribir(tester, orden);
        await _enviar(tester);
        expect(hojas, isEmpty, reason: orden);
        expect(rutas, isEmpty, reason: orden);
        // A lo más sugiere, y nada se abre sin que la persona lo elija.
        expect(find.text('¿Quisiste decir…?'), findsOneWidget, reason: orden);
      }
      // Con el verbo, sí.
      await _escribir(tester, 'registrar gasto');
      await _enviar(tester);
      expect(hojas, [HojaDeRegistro.gasto]);
    });

    testWidgets('"mi semana" abre la semana de Finanzas', (tester) async {
      final rutas = <String>[];
      await tester.pumpWidget(_app(Rol.dueno, rutas));
      await _escribir(tester, 'mi semana');
      await _enviar(tester);
      expect(rutas, [RutasDeHerramientas.semanaFinanzas]);
    });

    testWidgets('sugiere "Registrar gasto" y "Presupuesto de la semana"', (
      tester,
    ) async {
      await tester.pumpWidget(_app(Rol.dueno, []));
      await _escribir(tester, 'regis');
      expect(find.text('Registrar gasto'), findsOneWidget);
      await _escribir(tester, 'mi sem');
      expect(find.text('Abrir Presupuesto de la semana'), findsOneWidget);
    });
  });

  group('Cuidadora (D18)', () {
    testWidgets('solo le ofrece su bandeja de solicitudes', (tester) async {
      final rutas = <String>[];
      await tester.pumpWidget(_app(Rol.cuidador, rutas));
      await _escribir(tester, 'abre ');
      expect(find.text('Abrir Solicitudes'), findsOneWidget);
      expect(find.byType(ListTile), findsOneWidget);
      await _escribir(tester, 'abre presupuesto');
      await _enviar(tester);
      expect(rutas, isEmpty);
      expect(
        find.textContaining('No entendí «abre presupuesto»'),
        findsOneWidget,
      );
      expect(find.text('Abrir Finanzas'), findsNothing);
      await tester.tap(find.text('Abrir Solicitudes'));
      await tester.pump();
      expect(rutas, [RutasApp.solicitudes]);
    });
  });

  group('Cuenta maestra (D19)', () {
    testWidgets('con login propio (coadministrador) es de solo lectura: '
        '"registrar gasto" no abre ninguna hoja; Finanzas y su semana sí', (
      tester,
    ) async {
      final rutas = <String>[];
      final hojas = <HojaDeRegistro>[];
      await tester.pumpWidget(
        _app(
          Rol.coadministrador,
          rutas,
          esMaestraEnSesion: true,
          onAbrirHoja: hojas.add,
        ),
      );
      await _escribir(tester, 'regis');
      expect(find.text('Registrar gasto'), findsNothing);
      await _escribir(tester, 'registrar gasto');
      await _enviar(tester);
      expect(hojas, isEmpty);
      expect(rutas, isEmpty);
      expect(find.text('Registrar gasto'), findsNothing);
      await _escribir(tester, 'mi semana');
      await _enviar(tester);
      expect(rutas, [RutasDeHerramientas.semanaFinanzas]);
      await _escribir(tester, 'abre presupuesto');
      await _enviar(tester);
      expect(rutas, [
        RutasDeHerramientas.semanaFinanzas,
        RutasDeHerramientas.presupuestoFinanzas,
      ]);
      expect(hojas, isEmpty);
    });

    testWidgets('el dueño que además es maestro conserva la hoja de su '
        'gasto', (tester) async {
      final hojas = <HojaDeRegistro>[];
      await tester.pumpWidget(
        _app(Rol.dueno, [], esMaestraEnSesion: true, onAbrirHoja: hojas.add),
      );
      await _escribir(tester, 'registrar gasto');
      await _enviar(tester);
      expect(hojas, [HojaDeRegistro.gasto]);
    });

    testWidgets('lee la marca de la sesión: sin Desarrollador', (tester) async {
      final rutas = <String>[];
      await tester.pumpWidget(_app(Rol.dueno, rutas, esMaestraEnSesion: true));
      await _escribir(tester, 'desa');
      expect(find.text('Abrir Desarrollador'), findsNothing);
      await _escribir(tester, 'desarrollador');
      await _enviar(tester);
      expect(rutas, isEmpty);
      // Lo suyo sigue igual.
      await _escribir(tester, 'abre presupuesto');
      await _enviar(tester);
      expect(rutas, [RutasDeHerramientas.presupuestoFinanzas]);
    });

    testWidgets('la marca del widget manda sobre la de la sesión', (
      tester,
    ) async {
      final rutas = <String>[];
      await tester.pumpWidget(_app(Rol.dueno, rutas, esMaestraDelWidget: true));
      await _escribir(tester, 'desarrollador');
      await _enviar(tester);
      expect(rutas, isEmpty);
      await tester.pumpWidget(
        _app(Rol.dueno, rutas, esMaestraDelWidget: false),
      );
      await tester.pump();
      await _escribir(tester, 'desarrollador');
      await _enviar(tester);
      expect(rutas, [Rutas.desarrollador]);
    });
  });
}
