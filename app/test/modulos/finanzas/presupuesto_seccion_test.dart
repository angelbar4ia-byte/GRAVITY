// Fase 8, etapa 4: la sección Presupuesto de la laptop (Hoy, Armar, Primera
// vez, Mes), permisos, estados y accesibilidad. Datos de ejemplo inventados.
import 'package:finanzas_dominio/finanzas_dominio.dart'
    show GrupoCompromiso, Semana;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/app_gravity.dart';
import 'package:gravity/diseno/diseno.dart';
import 'package:gravity/modulos/finanzas/datos/demostracion.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_memoria.dart';
import 'package:gravity/modulos/finanzas/estado/presupuesto_armar.dart';
import 'package:gravity/modulos/finanzas/estado/proveedores.dart';
import 'package:gravity/nucleo/contratos/dispositivo.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/herramientas/navegacion.dart'
    show RutasDeHerramientas;
import 'package:gravity/nucleo/sesion/servicio_sesion_demostracion.dart';

import '../../app/ayuda_plataforma.dart';
import '../../revision_calidad/ayuda_calidad.dart';
import 'ayuda_finanzas.dart';

const _laptop = Size(1440, 900);
const _casa = IdsDemostracion.libroCasa;
const _dueno = IdsDemostracion.libroDueno;

String _camino(WidgetTester t) =>
    routerDe(t).routerDelegate.currentConfiguration.uri.path;
String _ruta(WidgetTester t) =>
    routerDe(t).routerDelegate.currentConfiguration.uri.toString();
ProviderContainer _c(WidgetTester t) =>
    ProviderScope.containerOf(t.element(find.byType(AppGravity)));

Future<void> _montar(
  WidgetTester tester, {
  Size tamano = _laptop,
  double letra = 1.0,
  Rol rol = Rol.dueno,
  bool libroCasa = true,
  String libro = _casa,
  DateTime? ahora,
}) async {
  await montarFinanzasConTamano(
    tester,
    dispositivo: TipoDispositivo.laptop,
    tamano: tamano,
    escalaDeLetra: letra,
    rol: rol,
    reloj: ahora == null ? null : RelojFijo(ahora),
  );
  // Ventana muy alta: las listas perezosas arman todo y todo se alcanza.
  tester.view.physicalSize = Size(tamano.width, 4000);
  await tester.pump();
  if (libroCasa) {
    _c(tester).read(libroElegidoProvider.notifier).elegir(libro);
    await avanzar(tester);
  }
}

Future<void> _tab(WidgetTester tester, String pestana) async {
  await irA(tester, '/finanzas/presupuesto?pestana=$pestana');
}

Finder _k(String k) => find.byKey(ValueKey(k));

void main() {
  test('el reloj de Presupuesto: sugerencia de grupo por categoría', () {
    expect(
      grupoSugeridoParaCategoria('Streaming y suscripciones'),
      GrupoCompromiso.suscripciones,
    );
    expect(grupoSugeridoParaCategoria('Renta o hipoteca'),
        GrupoCompromiso.vivienda);
    expect(grupoSugeridoParaCategoria('Luz'), GrupoCompromiso.servicios);
    expect(grupoSugeridoParaCategoria('Seguros de auto'),
        GrupoCompromiso.seguros);
    expect(grupoSugeridoParaCategoria('Despensa'), isNull);
    expect(grupoSugeridoParaCategoria(null), isNull);
  });

  testWidgets('menú: Presupuesto sigue a Semana, mide 48 dp y arranque sale', (
    tester,
  ) async {
    await _montar(tester, libroCasa: false);
    await irA(tester, '/finanzas');
    final semana = _k('finanzas-seccion-semana');
    final pre = _k('finanzas-seccion-presupuesto');
    expect(pre, findsOneWidget);
    expect(tester.getSize(pre).height, greaterThanOrEqualTo(48));
    expect(
      tester.getTopLeft(pre).dy - tester.getTopLeft(semana).dy,
      tester.getSize(semana).height,
    );
    expect(_k('finanzas-seccion-arranque'), findsNothing);
    await tester.tap(pre);
    await avanzar(tester);
    expect(_camino(tester), '/finanzas/presupuesto');
    expect(_k('presupuesto-pestanas'), findsOneWidget);
  });

  testWidgets('/finanzas/arranque abre Primera vez con el asistente', (
    tester,
  ) async {
    await _montar(tester);
    await irA(tester, '/finanzas/arranque');
    expect(_ruta(tester), RutasDeHerramientas.primeraVezFinanzas);
    expect(_k('arranque-pasos'), findsOneWidget);
    expect(_k('arranque-resumen'), findsOneWidget);
  });

  testWidgets('sin pestaña: Armar si la semana no está activada, Hoy si sí', (
    tester,
  ) async {
    await _montar(tester, libro: _dueno);
    await irA(tester, '/finanzas/presupuesto');
    expect(_k('armar-resumen'), findsOneWidget);
    final servicio = _c(tester).read(servicioFinanzasProvider);
    await servicio.activarSemana(_dueno, Semana.de(hoyDePrueba));
    await avanzar(tester);
    await irA(tester, '/finanzas/presupuesto');
    expect(_k('hoy-dia'), findsOneWidget);
  });

  group('Armar', () {
    testWidgets('los seis pasos con su estado; el 3 es opcional', (
      tester,
    ) async {
      await _montar(tester);
      await _tab(tester, 'armar');
      for (final p in ClavePaso.values) {
        expect(_k('armar-paso-${p.name}'), findsOneWidget, reason: p.name);
        expect(_k('armar-chip-${p.name}'), findsOneWidget);
      }
      // El paso 3 ya no es «Próximamente»: es opcional y vive aquí.
      expect(find.text('Próximamente'), findsNothing);
      expect(_k('sobres-nuevo'), findsOneWidget);
      expect(
        find.descendant(
          of: _k('armar-chip-sobres'),
          matching: find.text('Opcional'),
        ),
        findsOneWidget,
      );
      // Cascada fija a la derecha en una ventana ancha.
      expect(_k('armar-cascada-fija'), findsOneWidget);
    });

    testWidgets('compromisos: grupos con sus tres cifras; los que ya existían '
        'están en Otro y se pide revisarlos', (tester) async {
      await _montar(tester);
      await _tab(tester, 'armar');
      expect(_k('grupo-otro'), findsOneWidget);
      expect(_k('grupo-vivienda'), findsNothing);
      expect(find.text('Cada semana: '), findsWidgets);
      expect(find.text('Al mes (promedio): '), findsWidgets);
      expect(find.text('En octubre: '), findsWidgets);
      expect(_k('armar-nota-compromisos'), findsOneWidget);
      expect(find.textContaining('en Otro'), findsWidgets);
      // La sugerencia se confirma: nada cambia solo.
      expect(_k('armar-sugerencia-usar-${_idDe(tester, 'Renta')}'),
          findsOneWidget);
    });

    testWidgets('usar una sugerencia mueve el compromiso de grupo sin cambiar '
        'el presupuesto', (tester) async {
      await _montar(tester);
      await _tab(tester, 'armar');
      final antes = resumenDeArmar(
        _c(tester).read(contextoFinanzasProvider).value!.datos,
        _casa,
        hoyDePrueba,
      ).plan.presupuesto;
      final id = _idDe(tester, 'Renta');
      final boton = _k('armar-sugerencia-usar-$id');
      await tester.ensureVisible(boton);
      await tester.tap(boton);
      await avanzar(tester);
      final d = _c(tester).read(contextoFinanzasProvider).value!.datos;
      expect(
        d.compromisosDe(_casa).firstWhere((x) => x.id == id).grupo,
        GrupoCompromiso.vivienda,
      );
      expect(resumenDeArmar(d, _casa, hoyDePrueba).plan.presupuesto, antes);
      expect(_k('grupo-vivienda'), findsOneWidget);
    });

    testWidgets('partidas variables con semáforo en icono y texto', (
      tester,
    ) async {
      await _montar(tester);
      await _tab(tester, 'armar');
      expect(find.textContaining('Bien'), findsWidgets);
      expect(find.byIcon(Icons.check_circle_outline), findsWidgets);
      expect(_k('imprevistos-inactivo'), findsOneWidget);
      expect(_k('armar-sugerir-techo'), findsWidgets);
    });

    testWidgets('Activar semana guarda la foto', (tester) async {
      await _montar(tester, libro: _dueno);
      await _tab(tester, 'armar');
      final b = _k('armar-activar');
      await tester.ensureVisible(b);
      await tester.tap(b);
      await avanzar(tester);
      final d = _c(tester).read(contextoFinanzasProvider).value!.datos;
      expect(d.semanaGuardada(_dueno, Semana.de(hoyDePrueba)), isNotNull);
      expect(_k('armar-semana-activada'), findsOneWidget);
    });

    testWidgets('a 1100 dp o con letra 1.5 la cascada pasa arriba y se pliega', (
      tester,
    ) async {
      await _montar(tester, tamano: const Size(1100, 900), letra: 1.5);
      await _tab(tester, 'armar');
      expect(_k('armar-cascada-plegable'), findsOneWidget);
      expect(_k('armar-cascada-fija'), findsNothing);
    });
  });

  testWidgets('libro vacío: «Lo que falta» en orden y sin ceros engañosos', (
    tester,
  ) async {
    final sesion = sesionDe(Rol.dueno);
    final base = repositorioDe(sesion).datos;
    final repo = RepositorioFinanzasEnMemoria(
      datos: base.copiar(
        ingresos: const [],
        compromisos: const [],
        sobres: const [],
        deudas: const [],
        semanas: const [],
        movimientos: const [],
      ),
      personaId: sesion.persona.id,
      personas: personasDeDemostracion(),
      adultosConFinanzas: adultosDeEjemplo,
      reloj: () => ahoraDePrueba,
    );
    addTearDown(repo.cerrar);
    await montarApp(
      tester,
      dispositivo: TipoDispositivo.laptop,
      sesion: ServicioSesionDemostracion(inicial: sesion),
      reloj: RelojFijo(ahoraDePrueba),
      extras: [repositorioFinanzasProvider.overrideWithValue(repo)],
    );
    tester.view.physicalSize = const Size(1440, 4000);
    await avanzar(tester);
    await irA(tester, '/finanzas/presupuesto?pestana=armar');
    expect(_k('armar-falta-sin-ingresos'), findsOneWidget);
    expect(_k('armar-falta-sin-compromisos'), findsOneWidget);
    expect(_k('armar-falta-sin-variables'), findsOneWidget);
    expect(_k('armar-falta-semana-sin-activar'), findsNothing);
    final y = [
      for (final k in ['sin-ingresos', 'sin-compromisos', 'sin-variables'])
        tester.getTopLeft(_k('armar-falta-$k')).dy,
    ];
    expect(y, [...y]..sort());
    expect(_k('armar-cascada-vacia'), findsOneWidget);
    expect(find.text('Agrega un ingreso para ver tu plan.'), findsWidgets);
    expect(tester.widget<ButtonStyleButton>(_k('armar-activar')).onPressed, isNull);
    await _tab(tester, 'mes');
    expect(_k('mes-sin-ingresos'), findsOneWidget);
  });

  group('Hoy', () {
    testWidgets('con el reloj de prueba: día, semana y mes', (tester) async {
      await _montar(tester, libro: _dueno);
      await _tab(tester, 'hoy');
      expect(find.textContaining('MARTES 20 DE OCTUBRE'), findsOneWidget);
      expect(_k('hoy-semana-sin-activar'), findsOneWidget);
      expect(_k('hoy-activar'), findsOneWidget);
      expect(_k('hoy-mes'), findsOneWidget);
      expect(find.textContaining('OCTUBRE 2026'), findsOneWidget);
      // Ritmo sugerido: martes quedan 6 días; es guía, no límite.
      expect(_k('hoy-ritmo-nota'), findsOneWidget);
      expect(find.textContaining('quedan 6 días'), findsWidgets);
    });

    testWidgets('al cruzar la medianoche cambia el día', (tester) async {
      await _montar(tester);
      await _tab(tester, 'hoy');
      expect(find.textContaining('MARTES 20 DE OCTUBRE'), findsOneWidget);
      await _montar(
        tester,
        ahora: DateTime(2026, 10, 21, 0, 5),
      );
      await _tab(tester, 'hoy');
      expect(find.textContaining('MIÉRCOLES 21 DE OCTUBRE'), findsOneWidget);
    });
  });

  group('Mes', () {
    testWidgets('octubre, noviembre y diciembre con su ingreso real', (
      tester,
    ) async {
      await _montar(tester);
      await _tab(tester, 'mes');
      expect(_k('mes-cascada'), findsOneWidget);
      expect(find.text('octubre 2026'), findsOneWidget);
      expect(find.textContaining('Promedio'), findsWidgets);
      await tester.tap(_k('mes-siguiente'));
      await avanzar(tester);
      expect(find.text('noviembre 2026'), findsOneWidget);
      await tester.tap(_k('mes-siguiente'));
      await avanzar(tester);
      expect(find.text('diciembre 2026'), findsOneWidget);
      await tester.tap(_k('mes-hoy'));
      await avanzar(tester);
      expect(find.text('octubre 2026'), findsOneWidget);
    });

    testWidgets('octubre cruza de mes: nota de la semana del 26', (
      tester,
    ) async {
      await _montar(tester);
      await _tab(tester, 'mes');
      expect(_k('mes-cruces'), findsOneWidget);
      expect(
        find.textContaining('6 días en octubre, 1 día en noviembre'),
        findsOneWidget,
      );
    });

    testWidgets('selector Semanal lista las semanas del mes', (tester) async {
      await _montar(tester);
      await _tab(tester, 'mes');
      await tester.tap(find.text('Semanal'));
      await avanzar(tester);
      expect(_k('mes-semanas'), findsOneWidget);
      expect(_k('mes-semana-2026-10-26'), findsOneWidget);
    });
  });

  group('Permisos y estados', () {
    testWidgets('quien administra edita: ve los botones', (tester) async {
      await _montar(tester);
      await _tab(tester, 'armar');
      expect(_k('presupuesto-solo-lectura'), findsNothing);
      expect(_k('armar-ingreso-nuevo'), findsOneWidget);
      expect(_k('armar-compromiso-nuevo'), findsOneWidget);
    });

    testWidgets('quien solo lee ve todo sin botones y con su nota', (
      tester,
    ) async {
      final sesion = sesionDe(Rol.coadministrador, maestra: true);
      final repo = repositorioDe(sesion);
      addTearDown(repo.cerrar);
      await montarApp(
        tester,
        dispositivo: TipoDispositivo.laptop,
        sesion: ServicioSesionDemostracion(inicial: sesion),
        reloj: RelojFijo(ahoraDePrueba),
        extras: [repositorioFinanzasProvider.overrideWithValue(repo)],
      );
      tester.view.physicalSize = _laptop;
      await avanzar(tester);
      await irA(tester, '/finanzas');
      await tester.tap(
        _k('finanzas-portada-libro-${IdsDemostracion.libroDueno}'),
      );
      await avanzar(tester);
      await _tab(tester, 'armar');
      expect(_k('presupuesto-solo-lectura'), findsOneWidget);
      expect(_k('armar-ingreso-nuevo'), findsNothing);
      expect(_k('armar-compromiso-nuevo'), findsNothing);
      expect(_k('armar-activar'), findsNothing);
      await _tab(tester, 'primera-vez');
      expect(_k('presupuesto-primera-vez-sin-permiso'), findsOneWidget);
    });

    testWidgets('Calendario muestra 13 semanas y no rompe', (tester) async {
      await _montar(tester);
      await _tab(tester, 'calendario');
      expect(_k('presupuesto-calendario'), findsOneWidget);
      expect(find.textContaining('próximamente'), findsNothing);
      expect(find.textContaining('Semana '), findsWidgets);
    });

    testWidgets('el teléfono no arma ni lleva el asistente de arranque', (
      tester,
    ) async {
      await montarFinanzasConTamano(
        tester,
        dispositivo: TipoDispositivo.telefono,
        tamano: const Size(360, 800),
      );
      // Etapa 6: el teléfono sí tiene su Presupuesto acotado (ver
      // presupuesto_telefono_test.dart); el asistente sigue solo en la laptop.
      for (final r in [
        '/finanzas/arranque',
        RutasDeHerramientas.primeraVezFinanzas,
      ]) {
        await irA(tester, r);
        expect(_camino(tester), '/finanzas', reason: r);
      }
      await irA(tester, '/finanzas/presupuesto');
      expect(_k('presupuesto-telefono'), findsOneWidget);
      expect(_k('presupuesto-pestanas'), findsNothing);
    });

    testWidgets('la tablet de la casa no ve Presupuesto', (tester) async {
      await montarFinanzasConTamano(
        tester,
        dispositivo: TipoDispositivo.tablet,
        tamano: const Size(1000, 700),
      );
      await irA(tester, '/finanzas/presupuesto');
      expect(_camino(tester), isNot('/finanzas/presupuesto'));
    });

    testWidgets('la cuidadora no ve Presupuesto', (tester) async {
      await montarFinanzasConTamano(
        tester,
        dispositivo: TipoDispositivo.telefono,
        tamano: const Size(360, 800),
        rol: Rol.cuidador,
      );
      await irA(tester, '/finanzas/presupuesto');
      expect(_camino(tester), isNot('/finanzas/presupuesto'));
    });
  });

  group('Compromiso con grupo', () {
    testWidgets('el diálogo ofrece el grupo y sugiere según la categoría', (
      tester,
    ) async {
      await _montar(tester);
      await _tab(tester, 'armar');
      final id = _idDe(tester, 'Renta');
      final fila = _k('grupo-compromiso-$id');
      await tester.ensureVisible(fila);
      await tester.tap(fila);
      await avanzar(tester);
      expect(_k('compromiso-grupo'), findsOneWidget);
      expect(_k('compromiso-grupo-sugerencia'), findsOneWidget);
      await tester.tap(_k('compromiso-grupo-usar'));
      await avanzar(tester);
      await tester.tap(_k('dialogo-guardar'));
      await avanzar(tester);
      final d = _c(tester).read(contextoFinanzasProvider).value!.datos;
      expect(
        d.compromisosDe(_casa).firstWhere((x) => x.id == id).grupo,
        GrupoCompromiso.vivienda,
      );
    });
  });

  for (final estilo in estilosIncluidos) {
    testWidgets('cada pestaña a 360 dp con letra 2.0 sin desbordes · '
        '${estilo.id}', (tester) async {
      await _montar(
        tester,
        tamano: const Size(360, 800),
        letra: 2.0,
      );
      _c(tester).read(estiloProvider.notifier).elegir(estilo);
      await avanzar(tester);
      for (final p in ['hoy', 'armar', 'primera-vez', 'mes', 'calendario']) {
        final r = await recolectar(() => _tab(tester, p));
        expect(r.desbordes, isEmpty, reason: '${estilo.id} $p');
      }
    });
  }

  testWidgets('los objetivos de las pestañas y botones miden 48 dp', (
    tester,
  ) async {
    await _montar(tester);
    await _tab(tester, 'armar');
    for (final p in ['hoy', 'armar', 'primera-vez', 'mes', 'calendario']) {
      expect(
        tester.getSize(_k('presupuesto-pestana-$p')).height,
        greaterThanOrEqualTo(48),
      );
    }
    for (final k in ['armar-ingreso-nuevo', 'armar-compromiso-nuevo']) {
      final b = _k(k);
      await tester.ensureVisible(b);
      expect(tester.getSize(b).height, greaterThanOrEqualTo(48));
    }
  });
}

String _idDe(WidgetTester tester, String nombre) => _c(tester)
    .read(contextoFinanzasProvider)
    .value!
    .datos
    .compromisosDe(_casa)
    .firstWhere((x) => x.nombre == nombre)
    .id;
