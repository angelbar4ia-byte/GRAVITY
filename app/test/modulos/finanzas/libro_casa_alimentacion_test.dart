// Ajustes de Finanzas: elegir el libro de la casa para las compras de comida
// (decisión del dueño del 11/dic/2026), con el servicio que deja Alimentación.
// Datos de ejemplo inventados.
import 'package:alimentacion_dominio/alimentacion_dominio.dart'
    show ErrorPresupuestoSimple;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/app_gravity.dart';
import 'package:gravity/app/router.dart';
import 'package:gravity/diseno/diseno.dart' show montosVisiblesProvider;
import 'package:gravity/modulos/alimentacion/alimentacion.dart'
    show
        LibroCasaAlimentacion,
        ServicioLibroCasa,
        libroCasaProvider,
        servicioLibroCasaProvider;
import 'package:gravity/modulos/alimentacion/datos/libro_casa.dart'
    show RepositorioLibroCasaEnMemoria;
import 'package:gravity/modulos/finanzas/datos/demostracion.dart';
import 'package:gravity/modulos/finanzas/estado/proveedores.dart';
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

const _casa = LibroCasaAlimentacion(
  id: IdsDemostracion.libroCasa,
  nombre: 'Gastos de la casa',
);
const _otro = LibroCasaAlimentacion(
  id: '00000000-0000-4000-8000-0000000000d1',
  nombre: 'Viajes',
);

/// Monta Ajustes de Finanzas con un libro de la casa en memoria.
Future<RepositorioLibroCasaEnMemoria> _montar(
  WidgetTester tester,
  Sesion sesion, {
  LibroCasaAlimentacion? elegido,
  List<LibroCasaAlimentacion> compartidos = const [_casa, _otro],
  bool puedeElegir = true,
  RepositorioLibroCasaEnMemoria? repoLibro,
}) async {
  final repo = repositorioDe(sesion);
  addTearDown(repo.cerrar);
  final RepositorioLibroCasaEnMemoria libro =
      repoLibro ??
      RepositorioLibroCasaEnMemoria(
        libroElegido: elegido,
        compartidosDelHogar: compartidos,
      );
  await montarApp(
    tester,
    dispositivo: TipoDispositivo.laptop,
    sesion: ServicioSesionDemostracion(inicial: sesion),
    extras: <Override>[
      repositorioFinanzasProvider.overrideWithValue(repo),
      servicioLibroCasaProvider.overrideWithValue(
        ServicioLibroCasa(libro, puedeElegir: puedeElegir),
      ),
    ],
  );
  tester.view.physicalSize = const Size(1440, 4000);
  _contenedor(tester).read(montosVisiblesProvider.notifier).fijar(true);
  await tester.pump();
  _contenedor(tester).read(routerProvider).go(SeccionFinanzas.ajustes.ruta);
  await tester.pumpAndSettle();
  return libro;
}

/// Un servidor que rechaza el cambio, con su motivo en español.
class _Rechaza extends RepositorioLibroCasaEnMemoria {
  _Rechaza({super.libroElegido, super.compartidosDelHogar});

  @override
  Future<void> elegir(String libroId) =>
      throw const ErrorPresupuestoSimple('Rechazado de ejemplo.');
}

void main() {
  final dueno = sesionDe(Rol.dueno);
  final pareja = sesionDe(Rol.coadministrador);
  final maestra = sesionDe(Rol.coadministrador, maestra: true);

  testWidgets('el dueño elige entre los libros compartidos y queda guardado', (
    tester,
  ) async {
    final libro = await _montar(tester, dueno, elegido: _casa);
    expect(_clave('ajustes-libro-casa-alimentacion'), findsOneWidget);
    expect(find.text('Libro elegido: Gastos de la casa.'), findsOneWidget);
    // Solo los compartidos: ni el personal ni el de Papá.
    expect(_clave('libro-casa-${_casa.id}'), findsOneWidget);
    expect(_clave('libro-casa-${_otro.id}'), findsOneWidget);
    expect(_clave('libro-casa-${IdsDemostracion.libroDueno}'), findsNothing);
    expect(_clave('libro-casa-${IdsDemostracion.libroPapa}'), findsNothing);

    await tester.ensureVisible(_clave('libro-casa-${_otro.id}'));
    await tester.tap(_clave('libro-casa-${_otro.id}'));
    await tester.pumpAndSettle();
    expect(libro.libroElegido?.id, _otro.id);
    expect(libro.guardados, 1);
    expect(find.text('Libro elegido: Viajes.'), findsOneWidget);
    expect(find.textContaining('Listo.'), findsOneWidget);
    expect(find.textContaining('«Viajes»'), findsWidgets);
  });

  testWidgets(
    'sin libro elegido y con varios, dice que se pregunta al cerrar',
    (tester) async {
      await _montar(tester, dueno);
      expect(find.textContaining('te preguntará'), findsOneWidget);
    },
  );

  testWidgets('con un solo libro compartido dice que se usará ese', (
    tester,
  ) async {
    await _montar(tester, dueno, compartidos: const [_casa]);
    expect(find.textContaining('se usará «Gastos de la casa»'), findsOneWidget);
  });

  testWidgets('sin libros compartidos lo explica', (tester) async {
    await _montar(tester, dueno, compartidos: const []);
    expect(find.textContaining('No hay un libro compartido'), findsOneWidget);
  });

  testWidgets('si el servidor rechaza, lo dice y queda lo anterior', (
    tester,
  ) async {
    final libro = await _montar(
      tester,
      dueno,
      elegido: _casa,
      repoLibro: _Rechaza(
        libroElegido: _casa,
        compartidosDelHogar: const [_casa, _otro],
      ),
    );
    await tester.ensureVisible(_clave('libro-casa-${_otro.id}'));
    await tester.tap(_clave('libro-casa-${_otro.id}'));
    await tester.pumpAndSettle();
    expect(libro.libroElegido?.id, _casa.id);
    expect(find.text('Rechazado de ejemplo.'), findsOneWidget);
    expect(find.textContaining('Listo.'), findsNothing);
    expect(find.text('Libro elegido: Gastos de la casa.'), findsOneWidget);
  });

  testWidgets('si el servicio no deja elegir, las opciones no se tocan', (
    tester,
  ) async {
    final libro = await _montar(
      tester,
      dueno,
      elegido: _casa,
      puedeElegir: false,
    );
    await tester.ensureVisible(_clave('libro-casa-${_otro.id}'));
    await tester.tap(_clave('libro-casa-${_otro.id}'));
    await tester.pumpAndSettle();
    expect(libro.libroElegido?.id, _casa.id);
    expect(libro.guardados, 0);
  });

  testWidgets('la pareja también lo cambia en cualquier momento, sin aviso de '
      'que no puede', (tester) async {
    final libro = await _montar(tester, pareja, elegido: _casa);
    expect(_clave('ajustes-libro-casa-alimentacion'), findsOneWidget);
    expect(find.textContaining('Solo lectura'), findsNothing);
    await tester.ensureVisible(_clave('libro-casa-${_otro.id}'));
    await tester.tap(_clave('libro-casa-${_otro.id}'));
    await tester.pumpAndSettle();
    expect(libro.libroElegido?.id, _otro.id);
    expect(libro.guardados, 1);
    expect(find.text('Libro elegido: Viajes.'), findsOneWidget);
    // Y otra vez al anterior: sin tope de cambios.
    await tester.ensureVisible(_clave('libro-casa-${_casa.id}'));
    await tester.tap(_clave('libro-casa-${_casa.id}'));
    await tester.pumpAndSettle();
    expect(libro.libroElegido?.id, _casa.id);
    expect(libro.guardados, 2);
  });

  testWidgets('quien no puede guardar (servicio sin permiso) lo ve en solo '
      'lectura y no se toca nada', (tester) async {
    final libro = await _montar(
      tester,
      pareja,
      elegido: _casa,
      puedeElegir: false,
    );
    await tester.ensureVisible(_clave('libro-casa-${_otro.id}'));
    await tester.tap(_clave('libro-casa-${_otro.id}'));
    await tester.pumpAndSettle();
    expect(libro.libroElegido?.id, _casa.id);
    expect(libro.guardados, 0);
  });

  testWidgets('cambiar el libro invalida libroCasaProvider (el lector de '
      'Alimentación) y el cierre de la compra lo ve', (tester) async {
    await _montar(tester, dueno, elegido: _casa);
    final c = _contenedor(tester);
    final escucha = c.listen(libroCasaProvider, (_, _) {});
    addTearDown(escucha.close);
    expect((await c.read(libroCasaProvider.future)).libro?.id, _casa.id);
    await tester.ensureVisible(_clave('libro-casa-${_otro.id}'));
    await tester.tap(_clave('libro-casa-${_otro.id}'));
    await tester.pumpAndSettle();
    expect((await c.read(libroCasaProvider.future)).libro?.id, _otro.id);
    expect(
      (await c.read(servicioLibroCasaProvider).situacion()).libro?.nombre,
      'Viajes',
    );
  });

  testWidgets('la cuenta maestra tampoco lo cambia, aunque el servicio dijera '
      'que sí', (tester) async {
    final libro = await _montar(tester, maestra, elegido: _casa);
    if (_clave('ajustes-libro-casa-alimentacion').evaluate().isEmpty) return;
    expect(find.text('Solo lectura: lo cambian el dueño y la pareja.'), findsOneWidget);
    await tester.ensureVisible(_clave('libro-casa-${_otro.id}'));
    await tester.tap(_clave('libro-casa-${_otro.id}'));
    await tester.pumpAndSettle();
    expect(libro.guardados, 0);
  });

  testWidgets('la sesión de demostración sin servidor no se rompe', (
    tester,
  ) async {
    final repo = repositorioDe(dueno);
    addTearDown(repo.cerrar);
    await montarApp(
      tester,
      dispositivo: TipoDispositivo.laptop,
      sesion: ServicioSesionDemostracion(inicial: dueno),
      extras: [repositorioFinanzasProvider.overrideWithValue(repo)],
    );
    tester.view.physicalSize = const Size(1440, 4000);
    _contenedor(tester).read(routerProvider).go(SeccionFinanzas.ajustes.ruta);
    await tester.pumpAndSettle();
    expect(_clave('ajustes-libro-casa-alimentacion'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
