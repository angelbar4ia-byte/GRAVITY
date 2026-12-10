// Ajustes de Finanzas: elegir el libro de la casa para las compras de comida
// (decisión del dueño del 11/dic/2026). Datos de ejemplo inventados.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/app_gravity.dart';
import 'package:gravity/app/router.dart';
import 'package:gravity/diseno/diseno.dart' show montosVisiblesProvider;
import 'package:gravity/modulos/finanzas/datos/demostracion.dart';
import 'package:gravity/modulos/finanzas/datos/fuente_tablas.dart';
import 'package:gravity/modulos/finanzas/datos/libro_casa_alimentacion.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_memoria.dart';
import 'package:gravity/modulos/finanzas/estado/proveedores.dart';
import 'package:gravity/modulos/finanzas/estado/proveedores_libro_casa.dart';
import 'package:gravity/modulos/finanzas/pantallas/laptop/marco_laptop.dart';
import 'package:gravity/nucleo/contratos/dispositivo.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/sesion/servicio_sesion_demostracion.dart';
import 'package:gravity/nucleo/sesion/sesion.dart';

import '../../app/ayuda_plataforma.dart';
import 'ayuda_finanzas.dart';

ProviderContainer _contenedor(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(AppGravity)));

Finder _clave(String c) => find.byKey(ValueKey(c));

Future<RepositorioFinanzasEnMemoria> _montar(
  WidgetTester tester,
  Sesion sesion, {
  List<Override> extras = const [],
}) async {
  final repo = repositorioDe(sesion);
  addTearDown(repo.cerrar);
  await montarApp(
    tester,
    dispositivo: TipoDispositivo.laptop,
    sesion: ServicioSesionDemostracion(inicial: sesion),
    extras: [repositorioFinanzasProvider.overrideWithValue(repo), ...extras],
  );
  tester.view.physicalSize = const Size(1440, 4000);
  _contenedor(tester).read(montosVisiblesProvider.notifier).fijar(true);
  await tester.pump();
  _contenedor(tester).read(routerProvider).go(SeccionFinanzas.ajustes.ruta);
  await tester.pumpAndSettle();
  return repo;
}

String? _elegido(WidgetTester tester) =>
    _contenedor(tester).read(libroCasaAlimentacionProvider).value;

void main() {
  final dueno = sesionDe(Rol.dueno);
  final pareja = sesionDe(Rol.coadministrador);
  final maestra = sesionDe(Rol.coadministrador, maestra: true);
  const casa = IdsDemostracion.libroCasa;

  group('repositorio (servidor simulado)', () {
    test('lee y escribe la fila del hogar en ali_ajustes', () async {
      final fuente = FuenteTablasEnMemoria();
      final repo = RepositorioLibroCasaAlimentacionSupabase(
        fuente,
        hogarId: 'hogar-1',
      );
      expect(await repo.libroElegidoId(), isNull);
      await repo.elegir(casa);
      expect(await repo.libroElegidoId(), casa);
      // Una sola fila por hogar (llave: hogar_id) y solo las dos columnas que
      // el servidor deja escribir.
      expect(fuente.tabla('ali_ajustes'), hasLength(1));
      expect(fuente.tabla('ali_ajustes').single.keys.toSet(), {
        'hogar_id',
        'libro_casa_id',
      });
      await repo.elegir('otro-libro');
      expect(fuente.tabla('ali_ajustes'), hasLength(1));
      expect(await repo.libroElegidoId(), 'otro-libro');
      // Quitar la elección deja la fila con el libro en nulo.
      await repo.elegir(null);
      expect(await repo.libroElegidoId(), isNull);
      expect(fuente.tabla('ali_ajustes'), hasLength(1));
    });

    test('no lee la fila de otro hogar', () async {
      final fuente = FuenteTablasEnMemoria()
        ..tabla('ali_ajustes').add({
          'hogar_id': 'otro-hogar',
          'libro_casa_id': casa,
        });
      final repo = RepositorioLibroCasaAlimentacionSupabase(
        fuente,
        hogarId: 'hogar-1',
      );
      expect(await repo.libroElegidoId(), isNull);
    });

    test('sin señal lanza el error de conexión y no cambia nada', () async {
      final fuente = FuenteTablasEnMemoria()..sinSenal = true;
      final repo = RepositorioLibroCasaAlimentacionSupabase(
        fuente,
        hogarId: 'hogar-1',
      );
      await expectLater(repo.elegir(casa), throwsA(isA<ErrorFinanzas>()));
      expect(fuente.tabla('ali_ajustes'), isEmpty);
    });

    test('la memoria imita al servidor: solo el dueño y solo compartidos', () {
      final r = RepositorioLibroCasaAlimentacionEnMemoria(
        librosCompartidos: () => {casa},
        puedeEscribir: () => false,
      );
      expect(r.elegir(casa), throwsA(isA<ErrorFinanzas>()));
      final s = RepositorioLibroCasaAlimentacionEnMemoria(
        librosCompartidos: () => {casa},
      );
      expect(s.elegir('un-libro-personal'), throwsA(isA<ErrorFinanzas>()));
      expect(s.escrituras, 0);
    });
  });

  group('tarjeta en Ajustes de Finanzas', () {
    testWidgets('el dueño elige el libro compartido y queda guardado', (
      tester,
    ) async {
      await _montar(tester, dueno);
      expect(_clave('ajustes-libro-casa-alimentacion'), findsOneWidget);
      expect(find.text('Todavía no hay un libro elegido.'), findsOneWidget);
      // Solo los compartidos: ni el libro personal ni el de Papá.
      expect(_clave('libro-casa-$casa'), findsOneWidget);
      expect(_clave('libro-casa-${IdsDemostracion.libroDueno}'), findsNothing);
      expect(_clave('libro-casa-${IdsDemostracion.libroPapa}'), findsNothing);
      expect(_clave('libro-casa-ninguno'), findsNothing);

      await tester.ensureVisible(_clave('libro-casa-$casa'));
      await tester.tap(_clave('libro-casa-$casa'));
      await tester.pumpAndSettle();
      expect(_elegido(tester), casa);
      expect(find.text('Libro elegido: Gastos de la casa.'), findsOneWidget);
      expect(find.textContaining('Listo.'), findsOneWidget);
      // Ya elegido: aparece «Sin elegir».
      expect(_clave('libro-casa-ninguno'), findsOneWidget);
    });

    testWidgets('el dueño puede dejarlo sin elegir otra vez', (tester) async {
      await _montar(tester, dueno);
      await tester.ensureVisible(_clave('libro-casa-$casa'));
      await tester.tap(_clave('libro-casa-$casa'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(_clave('libro-casa-ninguno'));
      await tester.tap(_clave('libro-casa-ninguno'));
      await tester.pumpAndSettle();
      expect(_elegido(tester), isNull);
      expect(find.text('Todavía no hay un libro elegido.'), findsOneWidget);
      expect(find.textContaining('te preguntará'), findsOneWidget);
    });

    testWidgets('si el servidor rechaza, lo dice y queda lo anterior', (
      tester,
    ) async {
      await _montar(
        tester,
        dueno,
        extras: [
          repositorioLibroCasaAlimentacionProvider.overrideWithValue(
            RepositorioLibroCasaAlimentacionEnMemoria(
              librosCompartidos: () => {casa},
              puedeEscribir: () => false,
            ),
          ),
        ],
      );
      await tester.ensureVisible(_clave('libro-casa-$casa'));
      await tester.tap(_clave('libro-casa-$casa'));
      await tester.pumpAndSettle();
      expect(_elegido(tester), isNull);
      expect(find.textContaining('No tienes permiso'), findsOneWidget);
      expect(find.text('Todavía no hay un libro elegido.'), findsOneWidget);
    });

    testWidgets('la pareja lo ve pero no lo cambia', (tester) async {
      await _montar(tester, pareja);
      expect(_clave('ajustes-libro-casa-alimentacion'), findsOneWidget);
      expect(find.text('Solo lectura: lo cambia el dueño.'), findsOneWidget);
      await tester.ensureVisible(_clave('libro-casa-$casa'));
      await tester.tap(_clave('libro-casa-$casa'));
      await tester.pumpAndSettle();
      expect(_elegido(tester), isNull);
    });

    testWidgets('la cuenta maestra no lo cambia', (tester) async {
      await _montar(tester, maestra);
      if (_clave('ajustes-libro-casa-alimentacion').evaluate().isEmpty) return;
      expect(find.text('Solo lectura: lo cambia el dueño.'), findsOneWidget);
      expect(
        tester.widget<ListTile>(find.descendant(
          of: _clave('ajustes-libro-casa-alimentacion'),
          matching: find.byType(ListTile),
        ).first).onTap,
        isNull,
      );
    });

    testWidgets('lo elegido en el servidor se ve al abrir Ajustes', (
      tester,
    ) async {
      await _montar(
        tester,
        dueno,
        extras: [
          repositorioLibroCasaAlimentacionProvider.overrideWithValue(
            RepositorioLibroCasaAlimentacionEnMemoria(
              librosCompartidos: () => {casa},
              inicial: casa,
            ),
          ),
        ],
      );
      expect(find.text('Libro elegido: Gastos de la casa.'), findsOneWidget);
      expect(_clave('libro-casa-ninguno'), findsOneWidget);
    });

    testWidgets('un libro elegido que ya no se ve se dice sin romper', (
      tester,
    ) async {
      await _montar(
        tester,
        dueno,
        extras: [
          repositorioLibroCasaAlimentacionProvider.overrideWithValue(
            RepositorioLibroCasaAlimentacionEnMemoria(
              librosCompartidos: () => {casa},
              inicial: 'libro-que-ya-no-esta',
            ),
          ),
        ],
      );
      expect(find.textContaining('ya no está disponible'), findsOneWidget);
      expect(_clave('libro-casa-$casa'), findsOneWidget);
    });
  });
}
