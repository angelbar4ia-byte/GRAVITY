// Fase 8, etapa 6: Presupuesto en el teléfono (decisión del dueño, 12/dic/2026).
// Tarjeta «Hoy» de solo lectura; crear y editar compromisos; editar el monto de
// una partida. Sin baja ni sobres de pagos grandes. Permisos por rol (D5),
// sin señal, tablet de la casa, 48 dp, letra 2.0 a 360 dp y los cuatro
// estilos de día y de noche. Datos de ejemplo inventados.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/app_gravity.dart';
import 'package:gravity/diseno/diseno.dart';
import 'package:gravity/modulos/finanzas/datos/demostracion.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio.dart'
    show CargaFinanzas, PermisoServidor;
import 'package:gravity/modulos/finanzas/datos/repositorio_memoria.dart';
import 'package:gravity/modulos/finanzas/estado/proveedores.dart';
import 'package:gravity/nucleo/contratos/dispositivo.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/sesion/servicio_sesion_demostracion.dart';

import '../../app/ayuda_plataforma.dart';
import '../../diseno/ayuda_pruebas.dart' as ayuda;
import '../../diseno/bici/ayuda_bici.dart' show todosLosEstilos;
import '../../revision_calidad/ayuda_calidad.dart';
import 'ayuda_finanzas.dart';

const _casa = IdsDemostracion.libroCasa;
const _telefono = Size(360, 800);

ProviderContainer _c(WidgetTester t) =>
    ProviderScope.containerOf(t.element(find.byType(AppGravity)));
Finder _k(String k) => find.byKey(ValueKey(k));
String _camino(WidgetTester t) =>
    routerDe(t).routerDelegate.currentConfiguration.uri.path;

/// Repositorio con lo que dice el servidor sobre el libro de la casa: sin
/// señal (copia local) o con permisos más cortos que los del hogar de ejemplo.
class _RepoAjustado extends RepositorioFinanzasEnMemoria {
  _RepoAjustado({
    super.datos,
    super.personaId,
    this.sinSenal = false,
    this.permiso,
  });

  final bool sinSenal;
  final PermisoServidor? permiso;

  @override
  Future<CargaFinanzas> cargar() async {
    final c = await super.cargar();
    return c.copiar(
      desdeCopia: sinSenal ? true : c.desdeCopia,
      permisosServidor: permiso == null
          ? c.permisosServidor
          : {...c.permisosServidor, _casa: permiso!},
    );
  }
}

Future<void> _montar(
  WidgetTester tester, {
  Rol rol = Rol.dueno,
  TipoDispositivo dispositivo = TipoDispositivo.telefono,
  Size tamano = _telefono,
  double letra = 1.0,
  String? libro = _casa,
  bool sinSenal = false,
  PermisoServidor? permiso,
  Estilo? estilo,
  Brightness brillo = Brightness.light,
  bool maestra = false,
}) async {
  final sesion = sesionDe(rol, maestra: maestra);
  final base = repositorioDe(sesion);
  final ajustar = sinSenal || permiso != null;
  final RepositorioFinanzasEnMemoria repo = ajustar
      ? _RepoAjustado(
          datos: base.datos,
          personaId: sesion.persona.id,
          sinSenal: sinSenal,
          permiso: permiso,
        )
      : base;
  addTearDown(repo.cerrar);
  if (ajustar) addTearDown(base.cerrar);
  tester.platformDispatcher.textScaleFactorTestValue = letra;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await montarApp(
    tester,
    dispositivo: dispositivo,
    sesion: ServicioSesionDemostracion(inicial: sesion),
    reloj: RelojFijo(ahoraDePrueba),
    extras: [repositorioFinanzasProvider.overrideWithValue(repo)],
  );
  tester.view.physicalSize = tamano;
  await tester.pump();
  await avanzar(tester);
  if (estilo != null) {
    final c = _c(tester);
    c.read(estiloProvider.notifier).elegir(estilo);
    c
        .read(preferenciaClaroOscuroProvider.notifier)
        .cambiarModo(
          brillo == Brightness.dark
              ? ModoClaroOscuro.oscuro
              : ModoClaroOscuro.claro,
        );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }
  await irA(tester, '/finanzas');
  if (libro != null) {
    _c(tester).read(libroElegidoProvider.notifier).elegir(libro);
    await avanzar(tester);
  }
}

/// Desplaza hasta que [f] se vea (las listas arman sus filas al desplazar).
Future<void> _ver(WidgetTester tester, Finder f) async {
  await tester.scrollUntilVisible(
    f,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pump();
}

Future<void> _tocar(WidgetTester tester, Finder f) async {
  await _ver(tester, f);
  await tester.tap(f);
  await avanzar(tester);
}

Future<void> _abrirPresupuesto(WidgetTester tester) async {
  await irA(tester, '/finanzas/presupuesto');
}

String _idCompromiso(WidgetTester t, String nombre) => _c(t)
    .read(contextoFinanzasProvider)
    .value!
    .datos
    .compromisosDe(_casa)
    .firstWhere((x) => x.nombre == nombre)
    .id;

void main() {
  group('Tarjeta «Hoy» en la Semana del teléfono', () {
    testWidgets('el dueño ve qué cae hoy y cuánto queda, sin editar', (
      tester,
    ) async {
      // El libro de la casa del ejemplo ya tiene su semana activada.
      await _montar(tester);
      expect(_k('telefono-hoy'), findsOneWidget);
      expect(_k('telefono-hoy-queda'), findsOneWidget);
      expect(find.textContaining('Te queda de la semana'), findsOneWidget);
      // Solo lectura: nada de editar ni de baja en la tarjeta.
      expect(_k('telefono-compromiso-nuevo'), findsNothing);
      expect(find.text('Dar de baja'), findsNothing);
    });

    testWidgets('con la semana sin activar lo dice y manda a la laptop', (
      tester,
    ) async {
      await _montar(tester, libro: IdsDemostracion.libroDueno);
      await _ver(tester, _k('telefono-hoy-sin-activar'));
      expect(_k('telefono-hoy-sin-activar'), findsOneWidget);
      expect(find.textContaining('se arma en la laptop'), findsOneWidget);
    });

    testWidgets('«Ver el presupuesto» abre la pantalla del teléfono', (
      tester,
    ) async {
      await _montar(tester);
      final boton = _k('telefono-hoy-abrir');
      await _ver(tester, boton);
      expect(tester.getSize(boton).height, greaterThanOrEqualTo(48));
      await _tocar(tester, boton);
      expect(_camino(tester), '/finanzas/presupuesto');
      expect(_k('presupuesto-telefono'), findsOneWidget);
    });
  });

  group('Crear y editar en el teléfono', () {
    testWidgets('sin baja, sin pagos grandes y sin ingresos', (tester) async {
      await _montar(tester);
      await _abrirPresupuesto(tester);
      expect(_k('telefono-compromisos'), findsOneWidget);
      await _ver(tester, _k('telefono-compromiso-nuevo'));
      expect(_k('telefono-compromiso-nuevo'), findsOneWidget);
      await _ver(tester, _k('telefono-partidas'));
      expect(_k('telefono-partidas'), findsOneWidget);
      expect(_k('presupuesto-solo-lectura'), findsNothing);
      for (final t in [
        'Dar de baja',
        'Pausar',
        'Reanudar',
        'Nuevo sobre',
        'Nueva partida',
        'Nuevo pago grande',
        'Convertir',
      ]) {
        expect(find.text(t), findsNothing, reason: t);
      }
      await _ver(tester, _k('telefono-nota-laptop'));
      expect(_k('telefono-nota-laptop'), findsOneWidget);
    });

    testWidgets('editar un compromiso: guarda el monto y no ofrece la baja', (
      tester,
    ) async {
      await _montar(tester);
      await _abrirPresupuesto(tester);
      final id = _idCompromiso(tester, 'Renta');
      final fila = _k('telefono-compromiso-$id');
      await _ver(tester, fila);
      expect(tester.getSize(fila).height, greaterThanOrEqualTo(48));
      await _tocar(tester, fila);
      expect(find.text('Cambiar compromiso'), findsOneWidget);
      expect(_k('compromiso-baja'), findsNothing);
      expect(_k('compromiso-pausar'), findsNothing);
      await tester.enterText(_k('compromiso-monto'), '1234.56');
      await tester.tap(_k('dialogo-guardar'));
      await avanzar(tester);
      final d = _c(tester).read(contextoFinanzasProvider).value!.datos;
      expect(d.compromisosDe(_casa).firstWhere((x) => x.id == id).monto, 123456);
    });

    testWidgets('un compromiso nuevo se crea con el mismo diálogo', (
      tester,
    ) async {
      await _montar(tester);
      await _abrirPresupuesto(tester);
      final antes = _c(tester)
          .read(contextoFinanzasProvider)
          .value!
          .datos
          .compromisosDe(_casa)
          .length;
      await _tocar(tester, _k('telefono-compromiso-nuevo'));
      expect(find.text('Nuevo compromiso'), findsWidgets);
      expect(_k('compromiso-baja'), findsNothing);
      await tester.enterText(_k('compromiso-nombre'), 'Internet de ejemplo');
      await tester.enterText(_k('compromiso-monto'), '600');
      final datos = _c(tester).read(contextoFinanzasProvider).value!.datos;
      // La primera de la lista del menú que tiene cuenta de gasto.
      final cat =
          ([
            for (final x in datos.arbol.todas)
              if (x.visible) x,
          ]..sort((a, b) => datos.arbol.ruta(a.id).compareTo(datos.arbol.ruta(b.id))))
              .firstWhere((x) => datos.arbol.cuentaGastoDe(x.id) != null);
      // El menú desplegable se maneja por su callback: lo que se prueba es
      // el guardado y los permisos, no el widget de la plataforma.
      tester
          .widget<DropdownButtonFormField<String>>(_k('campo-categoria'))
          .onChanged!(cat.id);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(_k('dialogo-guardar'));
      await avanzar(tester);
      final despues = _c(tester)
          .read(contextoFinanzasProvider)
          .value!
          .datos
          .compromisosDe(_casa);
      expect(despues.length, antes + 1);
      expect(
        despues.firstWhere((x) => x.nombre == 'Internet de ejemplo').monto,
        60000,
      );
    });

    testWidgets('editar el monto de una partida: solo el monto, sin baja', (
      tester,
    ) async {
      await _montar(tester);
      await _abrirPresupuesto(tester);
      final datos = _c(tester).read(contextoFinanzasProvider).value!.datos;
      final s = datos.sobresDe(_casa).firstWhere((x) => x.activo);
      final fila = _k('telefono-partida-${s.id}');
      await _ver(tester, fila);
      expect(tester.getSize(fila).height, greaterThanOrEqualTo(48));
      await _tocar(tester, fila);
      expect(find.text('Cambiar monto'), findsOneWidget);
      expect(_k('sobre-nombre-fijo'), findsOneWidget);
      expect(_k('sobre-baja'), findsNothing);
      expect(_k('sobre-nombre'), findsNothing);
      await tester.enterText(_k('sobre-monto'), '999');
      await tester.tap(_k('dialogo-guardar'));
      await avanzar(tester);
      final nuevo = _c(tester)
          .read(contextoFinanzasProvider)
          .value!
          .datos
          .sobresDe(_casa)
          .firstWhere((x) => x.id == s.id);
      expect(nuevo.montoSemanal, 99900);
      // Lo demás de la partida se conserva.
      expect(nuevo.nombre, s.nombre);
      expect(nuevo.prioridad, s.prioridad);
      expect(nuevo.modoArrastre, s.modoArrastre);
      expect(nuevo.activo, isTrue);
    });

    testWidgets('un piso mayor que el nuevo monto se rechaza en español', (
      tester,
    ) async {
      await _montar(tester);
      await _abrirPresupuesto(tester);
      final servicio = _c(tester).read(servicioFinanzasProvider);
      final datos = _c(tester).read(contextoFinanzasProvider).value!.datos;
      final s = datos.sobresDe(_casa).firstWhere((x) => x.activo);
      await servicio.guardarSobre(s.copiar(montoSemanal: 50000, pisoMinimo: 40000));
      await avanzar(tester);
      await _tocar(tester, _k('telefono-partida-${s.id}'));
      await tester.enterText(_k('sobre-monto'), '100');
      await tester.tap(_k('dialogo-guardar'));
      await avanzar(tester);
      expect(find.textContaining('piso mínimo'), findsWidgets);
    });
  });

  group('Permisos y roles', () {
    for (final (nombre, permiso) in [
      (
        'quien solo escribe',
        const PermisoServidor(escribir: true, administrar: false),
      ),
      (
        'quien solo lee',
        const PermisoServidor(escribir: false, administrar: false),
      ),
    ]) {
      testWidgets('$nombre lo ve en solo lectura, sin botones', (
        tester,
      ) async {
        await _montar(tester, rol: Rol.coadministrador, permiso: permiso);
        await _abrirPresupuesto(tester);
        final c = _c(tester).read(contextoFinanzasProvider).value!;
        expect(c.puedeAdministrar, isFalse);
        expect(_k('presupuesto-solo-lectura'), findsOneWidget);
        expect(_k('telefono-hoy'), findsOneWidget);
        await _ver(tester, _k('telefono-compromisos'));
        expect(_k('telefono-compromiso-nuevo'), findsNothing);
        final id = _idCompromiso(tester, 'Renta');
        await _tocar(tester, _k('telefono-compromiso-$id'));
        expect(find.text('Cambiar compromiso'), findsNothing);
        expect(find.byIcon(Icons.edit_outlined), findsNothing);
      });

      testWidgets('$nombre ve la tarjeta «Hoy» en la Semana', (tester) async {
        await _montar(tester, rol: Rol.coadministrador, permiso: permiso);
        expect(_k('telefono-hoy'), findsOneWidget);
        expect(_k('telefono-hoy-abrir'), findsOneWidget);
      });
    }

    testWidgets('la pareja administra su propio libro', (tester) async {
      await _montar(
        tester,
        rol: Rol.coadministrador,
        libro: IdsDemostracion.libroPareja,
      );
      await _abrirPresupuesto(tester);
      expect(_k('telefono-compromiso-nuevo'), findsOneWidget);
      expect(_k('presupuesto-solo-lectura'), findsNothing);
    });

    testWidgets('sin señal: sin botones y con la razón escrita', (
      tester,
    ) async {
      await _montar(tester, sinSenal: true);
      await _abrirPresupuesto(tester);
      expect(_k('presupuesto-sin-conexion'), findsOneWidget);
      expect(
        find.textContaining('para cambiar el presupuesto necesitas conexión'),
        findsOneWidget,
      );
      expect(_k('telefono-compromiso-nuevo'), findsNothing);
      // Se ve la copia local en lectura.
      await _ver(tester, _k('telefono-compromisos'));
      expect(_k('telefono-compromisos'), findsOneWidget);
    });

    testWidgets('la cuenta maestra no ve la tarjeta de un libro ajeno', (
      tester,
    ) async {
      await _montar(tester, maestra: true, libro: null, rol: Rol.coadministrador);
      expect(_k('telefono-hoy'), findsNothing);
      await irA(tester, '/finanzas/presupuesto');
      expect(_k('telefono-compromiso-nuevo'), findsNothing);
      expect(_k('telefono-hoy'), findsNothing);
    });

    for (final rol in [Rol.cuidador, Rol.familiar, Rol.casa]) {
      testWidgets('${rol.name}: no ve el presupuesto en el teléfono', (
        tester,
      ) async {
        await _montar(tester, rol: rol, libro: null);
        await irA(tester, '/finanzas/presupuesto');
        expect(_k('presupuesto-telefono'), findsNothing);
        expect(_k('telefono-hoy'), findsNothing);
        expect(_k('telefono-compromiso-nuevo'), findsNothing);
      });
    }

    testWidgets('la tablet de la casa no ve la tarjeta ni la pantalla', (
      tester,
    ) async {
      await _montar(
        tester,
        dispositivo: TipoDispositivo.tablet,
        tamano: const Size(1000, 700),
      );
      expect(_k('telefono-hoy'), findsNothing);
      await irA(tester, '/finanzas/presupuesto');
      expect(_camino(tester), isNot('/finanzas/presupuesto'));
      expect(_k('presupuesto-telefono'), findsNothing);
    });

    testWidgets('las demás secciones de la laptop siguen sin ruta', (
      tester,
    ) async {
      await _montar(tester);
      for (final r in [
        '/finanzas/compromisos',
        '/finanzas/ingresos',
        '/finanzas/presupuesto?pestana=armar',
      ]) {
        await irA(tester, r);
        // El teléfono nunca arma la semana ni lleva la tabla de compromisos
        // con baja y sobres; las rutas solo-laptop regresan al inicio.
        expect(_k('armar-resumen'), findsNothing, reason: r);
        expect(_k('compromisos-nuevo-sobre'), findsNothing, reason: r);
      }
      expect(find.text('Nuevo sobre'), findsNothing);
    });
  });

  group('Accesibilidad', () {
    testWidgets('las filas llevan etiqueta para el lector de pantalla', (
      tester,
    ) async {
      final manejador = tester.ensureSemantics();
      await _montar(tester);
      await _abrirPresupuesto(tester);
      final id = _idCompromiso(tester, 'Renta');
      await _ver(tester, _k('telefono-compromiso-$id'));
      final semantica = tester.getSemantics(_k('telefono-compromiso-$id'));
      final datos = semantica.getSemanticsData();
      expect(datos.flagsCollection.isButton, isTrue);
      expect(datos.label, contains('Cambiar compromiso Renta'));
      manejador.dispose();
    });

    for (final estilo in todosLosEstilos) {
      for (final brillo in Brightness.values) {
        testWidgets(
          '${estilo.id} ${brillo.name}: 360 dp y letra 2.0 sin desbordes',
          (tester) async {
            final desbordes = await ayuda.recolectarDesbordes(() async {
              await _montar(
                tester,
                letra: 2.0,
                estilo: estilo,
                brillo: brillo,
              );
              await _abrirPresupuesto(tester);
              expect(_k('presupuesto-telefono'), findsOneWidget);
              // El diálogo de un compromiso (el más largo) y el de partida.
              final id = _idCompromiso(tester, 'Renta');
              await _tocar(tester, _k('telefono-compromiso-$id'));
              expect(_k('dialogo-guardar'), findsOneWidget);
              await tester.tap(find.text('Cancelar'));
              await avanzar(tester);
              final datos = _c(tester)
                  .read(contextoFinanzasProvider)
                  .value!
                  .datos;
              final s = datos.sobresDe(_casa).firstWhere((x) => x.activo);
              await _tocar(tester, _k('telefono-partida-${s.id}'));
              expect(_k('sobre-monto'), findsOneWidget);
              await tester.tap(find.text('Cancelar'));
              await avanzar(tester);
              // La Semana con la tarjeta «Hoy».
              await irA(tester, '/finanzas');
              await _ver(tester, _k('telefono-hoy'));
              expect(_k('telefono-hoy'), findsOneWidget);
            });
            expect(desbordes, isEmpty, reason: desbordes.join('\n'));
          },
        );
      }
    }
  });
}
