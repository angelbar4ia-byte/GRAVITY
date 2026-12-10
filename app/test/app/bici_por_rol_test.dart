// CA-B-28 y CA-B-29 (la parte de plataforma): «Bicicleta» cuelga de Hábitos
// (/habitos/bicicleta/…) y cada persona ve solo lo suyo (D5): dueño,
// coadministrador y familiar sí; cuidadora, Hogar (Casa) y la cuenta maestra no
// ven nada. Encima, por equipo (spec 6.1 y 7, `visibilidadBici`): la laptop no
// muestra ni conoce rutas ni contacto y lo dice; la tablet pública solo ve la
// tarjeta de Hoy, sin ruta ni contacto; la tablet personal se comporta como el
// teléfono con su propio almacén. Las rutas y el contacto llevan FLAG_SECURE y se
// ocultan en modo privado.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/app_gravity.dart';
import 'package:gravity/app/avisos/con_avisos.dart'
    show tipoEquipoAvisosProvider;
import 'package:gravity/app/bicicleta/acceso_bicicleta.dart';
import 'package:gravity/app/bicicleta/proteger_ubicacion.dart';
import 'package:gravity/app/bicicleta/rutas_bicicleta.dart';
import 'package:gravity/app/navegacion.dart';
import 'package:gravity/app/pantalla_segura.dart';
import 'package:gravity/app/router.dart';
import 'package:gravity/diseno/bici/textos_bici.dart';
import 'package:gravity/diseno/proveedores.dart' show modoPrivadoProvider;
import 'package:gravity/nucleo/avisos/repositorio_avisos.dart'
    show TipoEquipoAvisos;
import 'package:gravity/nucleo/contratos/dispositivo.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/contratos/rutas.dart';
import 'package:gravity/nucleo/seguridad/almacen_seguro.dart';
import 'package:gravity/nucleo/seguridad/pantalla_segura.dart';
import 'package:gravity/nucleo/seguridad/proveedores_seguridad.dart'
    show almacenSeguroProvider;
import 'package:gravity/nucleo/sesion/servicio_sesion_demostracion.dart'
    show sesionDeEjemplo;
import 'package:gravity/nucleo/tablet/usuarios_tablet.dart';
import 'package:habitos_dominio/habitos_dominio.dart'
    show EquipoBici, visibilidadBici;

import '../nucleo/seguridad/pantalla_segura_test.dart'
    show ProtectorRegistrador;
import 'ayuda_plataforma.dart';

const nombreDueno = 'Dueño de ejemplo';

String ubicacion(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(AppGravity)))
        .read(routerProvider)
        .routerDelegate
        .currentConfiguration
        .uri
        .path;

Future<void> irA(WidgetTester tester, String ruta) async {
  ProviderScope.containerOf(tester.element(find.byType(AppGravity)))
      .read(routerProvider)
      .go(ruta);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Finder get provisional => find.byKey(const ValueKey('bici-provisional'));

void main() {
  group('matriz por equipo (6.1)', () {
    // equipo → destinos que SÍ tiene.
    final matriz = <TipoEquipoAvisos, Set<DestinoBici>>{
      TipoEquipoAvisos.telefono: {...DestinoBici.values},
      TipoEquipoAvisos.tabletPersonal: {...DestinoBici.values},
      // La laptop tiene todo menos las rutas; en Seguridad solo los textos.
      TipoEquipoAvisos.laptop: {
        for (final d in DestinoBici.values)
          if (d != DestinoBici.rutas) d,
      },
      // La tablet pública: solo la entrada (la tarjeta de Hoy).
      TipoEquipoAvisos.tabletPublica: {DestinoBici.hoy},
    };

    for (final e in matriz.entries) {
      test('${e.key.name}: tiene ${e.value.length} de 9 pantallas', () {
        for (final d in DestinoBici.values) {
          expect(
            biciDisponibleEn(d, e.key),
            e.value.contains(d),
            reason: '${d.name} en ${e.key.name}',
          );
        }
      });
    }

    test('las rutas NUNCA en la laptop ni en la tablet pública', () {
      expect(
        biciDisponibleEn(DestinoBici.rutas, TipoEquipoAvisos.laptop),
        isFalse,
      );
      expect(
        biciDisponibleEn(DestinoBici.rutas, TipoEquipoAvisos.tabletPublica),
        isFalse,
      );
    });

    test('coincide con visibilidadBici del dominio', () {
      final equipos = {
        TipoEquipoAvisos.telefono: EquipoBici.celular,
        TipoEquipoAvisos.tabletPersonal: EquipoBici.tabletPersonal,
        TipoEquipoAvisos.laptop: EquipoBici.laptop,
        TipoEquipoAvisos.tabletPublica: EquipoBici.tabletPublica,
      };
      for (final e in equipos.entries) {
        final v = visibilidadBici(e.value);
        expect(biciDisponibleEn(DestinoBici.rutas, e.key), v.rutas);
        // La tarjeta de Hoy está en todos.
        expect(biciDisponibleEn(DestinoBici.hoy, e.key), v.tarjetaHoy);
        // Seguridad: los textos, donde la visibilidad los muestra.
        expect(biciDisponibleEn(DestinoBici.seguridad, e.key), v.textosSeguridad);
      }
    });

    test('en la laptop, Seguridad muestra solo los textos', () {
      expect(
        biciSoloTextosEn(DestinoBici.seguridad, TipoEquipoAvisos.laptop),
        isTrue,
      );
      expect(
        biciSoloTextosEn(DestinoBici.seguridad, TipoEquipoAvisos.telefono),
        isFalse,
      );
      expect(
        biciSoloTextosEn(DestinoBici.hoy, TipoEquipoAvisos.laptop),
        isFalse,
      );
    });

    test('las nueve pantallas existen, con rutas únicas bajo /habitos/bicicleta',
        () {
      expect(DestinoBici.values, hasLength(9));
      expect(
        [for (final d in DestinoBici.values) d.codigo],
        ['B1', 'B2', 'B3', 'B4', 'B5', 'B6', 'B7', 'B8', 'B9'],
      );
      final rutas = [for (final d in DestinoBici.values) d.ruta];
      expect(rutas.toSet(), hasLength(9));
      for (final r in rutas) {
        expect(r, startsWith('${Rutas.habitos}/bicicleta'));
        expect(destinoBiciDeRuta(r), isNotNull);
        expect(destinoBiciDeRuta('$r/'), isNotNull, reason: 'con barra final');
      }
      expect(destinoBiciDeRuta('/habitos/objetivos'), isNull);
      expect(destinoBiciDeRuta('/habitos/bicicleta/otra'), isNull);
      expect(destinoBiciDeRuta('/habitos/entrenamiento'), isNull);
      expect(RutasBicicleta.hoy, '/habitos/bicicleta');
      expect(RutasBicicleta.rutas, '/habitos/bicicleta/rutas');
      expect(RutasBicicleta.seguridad, '/habitos/bicicleta/seguridad');
      // Los nombres de la especificación (6.1, navegación).
      expect(
        {for (final d in DestinoBici.values) d.rutaRelativa},
        {
          'bicicleta',
          'bicicleta/planear',
          'bicicleta/preparacion',
          'bicicleta/salida',
          'bicicleta/historial',
          'bicicleta/rutas',
          'bicicleta/mi-bici',
          'bicicleta/seguridad',
          'bicicleta/ajustes',
        },
      );
    });

    test('solo B6 y B8 llevan ubicación', () {
      expect(
        {for (final d in DestinoBici.values) if (d.llevaUbicacion) d},
        {DestinoBici.rutas, DestinoBici.seguridad},
      );
    });

    test('cada destino tiene su maqueta provisional (B1 a B9; B10 y B11 no)',
        () {
      final maquetas = {for (final d in DestinoBici.values) maquetaBiciDe(d)};
      expect(maquetas, hasLength(9));
      expect(maquetas.every((m) => !m.v2), isTrue);
    });
  });

  group('redirecciones por rol y por equipo (función pura)', () {
    String? ir(
      Rol rol,
      String ruta, {
      TipoDispositivo dispositivo = TipoDispositivo.telefono,
      bool esMaestra = false,
      TipoEquipoAvisos? equipo,
      bool enAccion = false,
    }) => calcularRedireccion(
      ubicacion: ruta,
      rol: rol,
      dispositivo: dispositivo,
      esMaestra: esMaestra,
      equipo: equipo,
      enAccionDeTabletCasa: enAccion,
    );

    test('dueño, coadministrador y familiar abren las nueve (CA-B-28)', () {
      for (final rol in [Rol.dueno, Rol.coadministrador, Rol.familiar]) {
        for (final d in DestinoBici.values) {
          expect(
            ir(rol, d.ruta, equipo: TipoEquipoAvisos.telefono),
            isNull,
            reason: '${rol.name} ${d.name}',
          );
        }
      }
    });

    test('cuidadora y Hogar (Casa) no ven nada: vuelven a su inicio', () {
      for (final rol in [Rol.cuidador, Rol.casa]) {
        for (final d in DestinoBici.values) {
          final destino = ir(rol, d.ruta, equipo: TipoEquipoAvisos.telefono);
          expect(destino, isNotNull, reason: '${rol.name} ${d.name}');
          expect(destino, isNot(startsWith('${Rutas.habitos}/')));
        }
      }
    });

    test('la cuenta maestra no tiene Hábitos: nada de Bicicleta', () {
      for (final d in DestinoBici.values) {
        expect(
          ir(
            Rol.dueno,
            d.ruta,
            esMaestra: true,
            equipo: TipoEquipoAvisos.telefono,
          ),
          isNotNull,
          reason: d.name,
        );
      }
    });

    test('laptop: sin rutas; vuelve a la entrada de la bicicleta', () {
      expect(
        ir(
          Rol.dueno,
          RutasBicicleta.rutas,
          dispositivo: TipoDispositivo.laptop,
          equipo: TipoEquipoAvisos.laptop,
        ),
        RutasBicicleta.hoy,
      );
      for (final d in DestinoBici.values.where((d) => d != DestinoBici.rutas)) {
        expect(
          ir(
            Rol.dueno,
            d.ruta,
            dispositivo: TipoDispositivo.laptop,
            equipo: TipoEquipoAvisos.laptop,
          ),
          isNull,
          reason: d.name,
        );
      }
    });

    test('tablet pública: con PIN solo ve la entrada; lo demás vuelve a ella',
        () {
      for (final d in DestinoBici.values) {
        final r = ir(
          Rol.dueno,
          d.ruta,
          dispositivo: TipoDispositivo.tablet,
          equipo: TipoEquipoAvisos.tabletPublica,
        );
        expect(
          r,
          d == DestinoBici.hoy ? isNull : RutasBicicleta.hoy,
          reason: d.name,
        );
      }
    });

    test('tablet personal: como el teléfono, también rutas y contacto (de este '
        'equipo)', () {
      for (final d in DestinoBici.values) {
        expect(
          ir(
            Rol.dueno,
            d.ruta,
            dispositivo: TipoDispositivo.tablet,
            equipo: TipoEquipoAvisos.tabletPersonal,
          ),
          isNull,
          reason: d.name,
        );
      }
    });

    test('caso malo: entrar solo para una acción en la tablet de la casa '
        'tampoco abre rutas ni contacto', () {
      for (final d in [DestinoBici.rutas, DestinoBici.seguridad]) {
        expect(
          ir(
            Rol.dueno,
            d.ruta,
            dispositivo: TipoDispositivo.tablet,
            enAccion: true,
          ),
          RutasBicicleta.hoy,
          reason: d.name,
        );
      }
    });
  });

  group('esPantallaSensible: rutas y contacto, sin capturas', () {
    test('B2, B6, B8 y B9 sí (B7-M4); el resto de la bicicleta se puede capturar', () {
      for (final rol in [Rol.dueno, Rol.coadministrador, Rol.familiar]) {
        for (final d in DestinoBici.values) {
          expect(
            esPantallaSensible(d.ruta, rol),
            d.protegeCaptura,
            reason: '${rol.name} ${d.name}',
          );
        }
      }
    });

    test('quien no abre Hábitos no tiene nada que proteger ahí', () {
      expect(esPantallaSensible(RutasBicicleta.rutas, Rol.cuidador), isFalse);
      expect(esPantallaSensible(RutasBicicleta.rutas, Rol.casa), isFalse);
      expect(esPantallaSensible(RutasBicicleta.rutas, null), isFalse);
    });
  });

  group('rutas montadas en la app', () {
    for (final rol in [Rol.dueno, Rol.coadministrador, Rol.familiar]) {
      testWidgets(
        '${rol.name} en el teléfono: las nueve pantallas reales (B5), ya no '
        'provisionales',
        (tester) async {
          await montarApp(
            tester,
            dispositivo: TipoDispositivo.telefono,
            sesion: sesionCon(rol),
          );
          for (final d in DestinoBici.values) {
            await irA(tester, d.ruta);
            expect(ubicacion(tester), d.ruta, reason: d.name);
            expect(provisional, findsNothing, reason: d.name);
            expect(find.text(d.titulo), findsWidgets, reason: d.name);
            expect(
              find.textContaining(textoPantallaBiciProvisional),
              findsNothing,
              reason: d.name,
            );
          }
        },
      );
    }

    for (final rol in [Rol.cuidador, Rol.casa]) {
      testWidgets(
        '${rol.name}: ninguna pantalla de Bicicleta; vuelve a su inicio',
        (tester) async {
          await montarApp(
            tester,
            dispositivo: rol == Rol.casa
                ? TipoDispositivo.tablet
                : TipoDispositivo.telefono,
            sesion: sesionCon(rol),
          );
          for (final d in DestinoBici.values) {
            await irA(tester, d.ruta);
            expect(
              ubicacion(tester),
              isNot(startsWith('${Rutas.habitos}/')),
              reason: d.name,
            );
            expect(provisional, findsNothing, reason: d.name);
          }
        },
      );
    }

    testWidgets(
      'laptop: planear, historial y mantenimiento sí; las rutas no, y el '
      'contacto no está aquí',
      (tester) async {
        await montarApp(
          tester,
          dispositivo: TipoDispositivo.laptop,
          sesion: sesionCon(Rol.dueno),
        );
        for (final d in [
          DestinoBici.planear,
          DestinoBici.preparacion,
          DestinoBici.historial,
          DestinoBici.miBici,
          DestinoBici.ajustes,
        ]) {
          await irA(tester, d.ruta);
          expect(ubicacion(tester), d.ruta, reason: d.name);
        }
        await irA(tester, RutasBicicleta.rutas);
        expect(ubicacion(tester), RutasBicicleta.hoy);
        expect(
          find.byKey(const ValueKey('bici-ubicacion-otro-equipo')),
          findsNothing,
        );
      },
    );
  });

  group('tablet de la casa (pública) con nombre y PIN', () {
    testWidgets('ve la tarjeta de Hoy; nunca rutas, contacto ni planear', (
      tester,
    ) async {
      await montarApp(
        tester,
        dispositivo: TipoDispositivo.tablet,
        sesion: sesionCon(Rol.casa),
        almacen: await almacenConPersonas({Rol.dueno: '246813'}),
      );
      await tester.tap(find.text(nombreDueno));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('campo-pin')), '246813');
      await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
      await tester.pumpAndSettle();
      await irA(tester, RutasBicicleta.hoy);
      expect(ubicacion(tester), RutasBicicleta.hoy);
      for (final d in DestinoBici.values.where((d) => d != DestinoBici.hoy)) {
        await irA(tester, d.ruta);
        expect(ubicacion(tester), RutasBicicleta.hoy, reason: d.name);
      }
      // Ni siquiera construye las rutas ni el contacto.
      expect(
        find.byKey(const ValueKey('bici-ubicacion-otro-equipo')),
        findsNothing,
      );
    });
  });

  group('tablet personal', () {
    testWidgets('con su PIN el dueño abre también las rutas (de este equipo)',
        (tester) async {
      await montarApp(
        tester,
        dispositivo: TipoDispositivo.tablet,
        sesion: sesionCon(Rol.casa),
        almacen: await almacenConPersonas(
          {Rol.dueno: '246813'},
          configuracion: ConfiguracionTablet(
            tipo: TipoTablet.personal,
            permitidas: {sesionDeEjemplo(Rol.dueno).persona.id},
          ),
        ),
      );
      await tester.tap(find.text(nombreDueno));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('campo-pin')), '246813');
      await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
      await tester.pumpAndSettle();
      await irA(tester, RutasBicicleta.rutas);
      expect(ubicacion(tester), RutasBicicleta.rutas);
      // B5: la pantalla real de rutas (no la maqueta provisional).
      expect(provisional, findsNothing);
      expect(find.text(DestinoBici.rutas.titulo), findsWidgets);
      expect(
        find.byKey(const ValueKey('bici-ubicacion-otro-equipo')),
        findsNothing,
      );
    });
  });

  group('ProtegerUbicacion: FLAG_SECURE, modo privado y otros equipos', () {
    late ProtectorRegistrador protector;

    Future<ProviderContainer> montar(
      WidgetTester tester,
      TipoEquipoAvisos equipo, {
      DestinoBici destino = DestinoBici.rutas,
    }) async {
      protector = ProtectorRegistrador();
      late ProviderContainer contenedor;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tipoEquipoAvisosProvider.overrideWithValue(equipo),
            protectorDePantallaProvider.overrideWithValue(protector),
            almacenSeguroProvider.overrideWithValue(AlmacenSeguroEnMemoria()),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              contenedor = ProviderScope.containerOf(context);
              return MaterialApp(
                home: ProtegerUbicacion(
                  destino: destino,
                  child: const Scaffold(body: Text('PANTALLA DE RUTAS')),
                ),
              );
            },
          ),
        ),
      );
      await tester.pump();
      return contenedor;
    }

    testWidgets(
      'en el teléfono: pide FLAG_SECURE mientras está a la vista y lo suelta '
      'al salir',
      (tester) async {
        final c = await montar(tester, TipoEquipoAvisos.telefono);
        final controlador = c.read(controladorPantallaSeguraProvider);
        await controlador.aplicado;
        expect(find.text('PANTALLA DE RUTAS'), findsOneWidget);
        expect(protector.segura, isTrue);
        await tester.pumpWidget(const SizedBox());
        await controlador.aplicado;
        expect(protector.segura, isFalse);
      },
    );

    testWidgets('también en el contacto de emergencia (B8)', (tester) async {
      final c = await montar(
        tester,
        TipoEquipoAvisos.tabletPersonal,
        destino: DestinoBici.seguridad,
      );
      await c.read(controladorPantallaSeguraProvider).aplicado;
      expect(find.text('PANTALLA DE RUTAS'), findsOneWidget);
      expect(protector.segura, isTrue);
    });

    testWidgets('modo privado: oculta el contenido y se vuelve a ver al quitarlo',
        (tester) async {
      final c = await montar(tester, TipoEquipoAvisos.tabletPersonal);
      expect(find.text('PANTALLA DE RUTAS'), findsOneWidget);
      c.read(modoPrivadoProvider.notifier).fijar(true);
      await tester.pump();
      expect(find.text('PANTALLA DE RUTAS'), findsNothing);
      expect(find.text(textoUbicacionOculta), findsOneWidget);
      c.read(modoPrivadoProvider.notifier).fijar(false);
      await tester.pump();
      expect(find.text('PANTALLA DE RUTAS'), findsOneWidget);
    });

    for (final equipo in [
      TipoEquipoAvisos.tabletPublica,
      TipoEquipoAvisos.laptop,
    ]) {
      testWidgets(
        '${equipo.name}: Rutas no se construye y dice dónde están',
        (tester) async {
          await montar(tester, equipo);
          expect(find.text('PANTALLA DE RUTAS'), findsNothing);
          expect(find.text(TextosBici.rutasSoloEnTelefono), findsOneWidget);
          expect(
            TextosBici.rutasSoloEnTelefono,
            'Tus rutas y tu contacto están solo en tu teléfono.',
          );
          expect(protector.segura, isFalse);
        },
      );
    }

    testWidgets('en la laptop, Seguridad deja pasar los textos (sin contacto)',
        (tester) async {
      await montar(
        tester,
        TipoEquipoAvisos.laptop,
        destino: DestinoBici.seguridad,
      );
      expect(find.text('PANTALLA DE RUTAS'), findsOneWidget);
    });

    testWidgets('con otro destino no protege nada', (tester) async {
      final c = await montar(
        tester,
        TipoEquipoAvisos.telefono,
        destino: DestinoBici.historial,
      );
      await c.read(controladorPantallaSeguraProvider).aplicado;
      expect(find.text('PANTALLA DE RUTAS'), findsOneWidget);
      expect(protector.segura, isFalse);
    });
  });

  group('las rutas y el contacto piden FLAG_SECURE en la app', () {
    testWidgets('dueño en el teléfono: se protege en B2, B6, B8 y B9', (tester) async {
      final protector = ProtectorRegistrador();
      await montarApp(
        tester,
        dispositivo: TipoDispositivo.telefono,
        sesion: sesionCon(Rol.familiar),
        extras: [protectorDePantallaProvider.overrideWithValue(protector)],
      );
      final c = ProviderScope.containerOf(
        tester.element(find.byType(AppGravity)),
      );
      Future<void> aplicado() => c.read(controladorPantallaSeguraProvider).aplicado;
      await irA(tester, DestinoBici.historial.ruta);
      await aplicado();
      expect(protector.segura, isFalse, reason: 'el historial se puede capturar');
      await irA(tester, RutasBicicleta.rutas);
      await aplicado();
      expect(protector.segura, isTrue, reason: 'las rutas, no');
      await irA(tester, DestinoBici.planear.ruta);
      await aplicado();
      expect(protector.segura, isTrue, reason: 'Planear enseña la ruta (B7-M4)');
      await irA(tester, RutasBicicleta.seguridad);
      await aplicado();
      expect(protector.segura, isTrue, reason: 'el contacto, tampoco');
      await irA(tester, DestinoBici.ajustes.ruta);
      await aplicado();
      expect(protector.segura, isTrue, reason: 'Ajustes enseña los enlaces (B7-M4)');
    });
  });
}
