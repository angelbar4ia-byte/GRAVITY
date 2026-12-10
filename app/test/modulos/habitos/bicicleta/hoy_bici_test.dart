// La integración con Hoy de Hábitos (B5, spec 6.2, 8 fila B5 y 9.3): la tarjeta
// de la bici el sábado, *Salí* en un toque, el objetivo «Bicicleta» que no sale
// como un hábito más, `habitos.resumen_hoy` con solo un conteo y los avisos
// propios de la bici que no se duplican cuando hay bloques en la agenda.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:gravity/app/avisos/con_avisos.dart'
    show tipoEquipoAvisosProvider;
import 'package:gravity/app/bicicleta/proveedores_bicicleta.dart'
    show hayBloquesDeBiciProvider, ubicacionLocalProvider;
import 'package:gravity/app/dispositivo.dart' show tipoDispositivoProvider;
import 'package:gravity/app/gimnasio/proveedores_gimnasio.dart'
    show personaEnPantallaProvider;
import 'package:gravity/app/sesion_efectiva.dart' show sesionEfectivaProvider;
import 'package:gravity/diseno/diseno.dart' show FilaHabito;
import 'package:gravity/diseno/proveedores.dart' show RelojFijo, relojProvider;
import 'package:gravity/modulos/habitos/bicicleta/estado/proveedores_bici.dart'
    show servicioBicicletaProvider, versionBiciProvider;
import 'package:gravity/modulos/habitos/casos_uso/servicio_habitos.dart';
import 'package:gravity/modulos/habitos/estado/proveedores.dart'
    show
        repositorioAgendaProvider,
        repositorioHabitosProvider,
        revisionPendienteProvider,
        servicioHabitosProvider,
        versionHabitosProvider;
import 'package:gravity/modulos/habitos/gimnasio/estado/proveedores_gimnasio.dart'
    show servicioGimnasioProvider;
import 'package:gravity/modulos/habitos/habitos.dart'
    show consultaLocalHabitos, sobrescriturasHabitos;
import 'package:gravity/modulos/habitos/pantallas/hoy.dart';
import 'package:gravity/nucleo/avisos/repositorio_avisos.dart'
    show TipoEquipoAvisos;
import 'package:gravity/nucleo/bici/recordatorios_bici.dart';
import 'package:gravity/nucleo/contratos/dispositivo.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/seguridad/proveedores_seguridad.dart'
    show almacenSeguroProvider;
import 'package:gravity/nucleo/sesion/proveedores_sesion.dart';
import 'package:gravity/nucleo/sesion/servicio_sesion_demostracion.dart'
    show sesionDeEjemplo;
import 'package:gravity/nucleo/sesion/servicio_sesion_falso.dart';
import 'package:habitos_dominio/habitos_dominio.dart' show MensajesHabitos;

import 'ayuda_bici_app.dart';

void main() {
  late MundoBici m;
  tearDown(() async => m.cerrar());

  List<Override> overrides(MundoBici m) => [
    servicioSesionProvider.overrideWithValue(ServicioSesionFalso()),
    tipoDispositivoProvider.overrideWithValue(TipoDispositivo.telefono),
    tipoEquipoAvisosProvider.overrideWithValue(TipoEquipoAvisos.telefono),
    personaEnPantallaProvider.overrideWithValue(persona),
    repositorioAgendaProvider.overrideWithValue(m.agenda),
    repositorioHabitosProvider.overrideWithValue(m.registros),
    servicioHabitosProvider.overrideWithValue(
      ServicioHabitos(m.registros, ahora: () => m.ahoraActual),
    ),
    almacenSeguroProvider.overrideWithValue(m.almacen),
    relojProvider.overrideWithValue(RelojFijo(m.ahoraActual)),
    servicioGimnasioProvider.overrideWithValue(null),
    servicioBicicletaProvider.overrideWith((ref) => m.servicio),
    ubicacionLocalProvider.overrideWithValue(m.ubicacion),
  ];

  Future<ProviderContainer> contenedor(MundoBici m) async {
    final c = ProviderContainer(
      overrides: overrides(m),
    );
    addTearDown(c.dispose);
    return c;
  }

  group('habitos.resumen_hoy: solo un conteo (CA-B-27)', () {
    test('el sábado la bici cuenta como un elemento más; el resto de la '
        'semana, nada', () async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      final c = await contenedor(m);
      expect(await c.read(consultaLocalHabitos.future), 'Hoy llevas 0 de 1.');
      await m.servicio.marcarSali();
      c.read(versionBiciProvider.notifier).state++;
      expect(await c.read(consultaLocalHabitos.future), 'Hoy llevas 1 de 1.');
    });

    test('un día sin bici no suma nada y el texto es el de siempre', () async {
      m = MundoBici(ahora: miercoles25);
      await m.listaParaSalir();
      final c = await contenedor(m);
      expect(
        await c.read(consultaLocalHabitos.future),
        MensajesHabitos.diaLibre,
      );
    });

    test('el objetivo «Bicicleta» no se cuenta dos veces', () async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await m.servicio.ponerEnMiAgenda();
      expect((await m.registros.objetivos()), isNotEmpty);
      final c = await contenedor(m);
      expect(await c.read(consultaLocalHabitos.future), 'Hoy llevas 0 de 1.');
    });

  });

  group('Hoy de Hábitos', () {
    Future<void> montarHoy(WidgetTester t, MundoBici m) async {
      t.view.physicalSize = const Size(400, 3000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const PantallaHoyHabitos()),
          GoRoute(
            path: '/habitos/bicicleta',
            builder: (_, _) => const Scaffold(body: Text('B1')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await t.pumpWidget(
        ProviderScope(
          overrides: overrides(m),
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await t.pumpAndSettle();
    }

    testWidgets('el sábado muestra la tarjeta de la bici y Salí es un toque; '
        'el objetivo no sale como un hábito más', (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await m.servicio.ponerEnMiAgenda();
      await montarHoy(t, m);
      expect(find.byKey(const ValueKey('bici-hoy-titulo')), findsOneWidget);
      expect(find.byType(FilaHabito), findsNothing);
      // La entrada a Bicicleta está en la lista.
      expect(find.widgetWithText(ListTile, 'Bicicleta'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('bici-sali')));
      await t.pumpAndSettle();
      expect((await m.servicio.cargar()).salidas, hasLength(1));
      expect(find.text('Guardado'), findsOneWidget);
    });

    testWidgets('entre semana la tarjeta no ocupa lugar', (t) async {
      m = MundoBici(ahora: miercoles25);
      await m.listaParaSalir();
      await montarHoy(t, m);
      expect(find.byKey(const ValueKey('bici-hoy-titulo')), findsNothing);
      expect(find.widgetWithText(ListTile, 'Bicicleta'), findsOneWidget);
    });

    testWidgets('sin haber visto la guía la tarjeta no aparece en Hoy',
        (t) async {
      m = MundoBici(ahora: sabado28);
      await montarHoy(t, m);
      expect(find.byKey(const ValueKey('bici-hoy-titulo')), findsNothing);
    });

    testWidgets('el viernes por la noche Hoy dice «Prepara tu salida»',
        (t) async {
      m = MundoBici(ahora: viernes27);
      await m.listaParaSalir();
      await montarHoy(t, m);
      expect(find.byKey(const ValueKey('bici-preparar')), findsOneWidget);
    });
  });

  group('la revisión pasada a más tarde (4.7)', () {
    test('el aviso de Hoy espera hasta esa hora y la hora de Ajustes no '
        'cambia', () async {
      m = MundoBici(ahora: DateTime(2026, 11, 28, 14, 20));
      await m.listaParaSalir();
      var c = await contenedor(m);
      expect(await c.read(revisionPendienteProvider.future), isTrue);
      // La persona la pasa a las 15:00 (un toque suyo; nunca sola).
      await m.local.pasarRevisionA(DateTime.utc(2026, 11, 28), 15 * 60);
      c.read(versionHabitosProvider.notifier).state++;
      expect(await c.read(revisionPendienteProvider.future), isFalse);
      expect((await m.agenda.ajustes()).revisionHoraMin, 14 * 60 + 30);
      // Pasada esa hora, el aviso vuelve.
      m.ahoraActual = DateTime(2026, 11, 28, 15, 5);
      c = await contenedor(m);
      expect(await c.read(revisionPendienteProvider.future), isTrue);
    });
  });

  group('los avisos propios de la bici no se duplican', () {
    test('el override de Hábitos mira la agenda: sin bloques, falso; con los '
        'bloques de la bici, verdadero', () async {
      final quien = sesionDeEjemplo(Rol.dueno).persona.id;
      m = MundoBici(ahora: miercoles25, quien: quien);
      await m.listaParaSalir();
      final c = ProviderContainer(
        overrides: [
          ...overrides(m),
          sesionEfectivaProvider.overrideWithValue(sesionDeEjemplo(Rol.dueno)),
          ...sobrescriturasHabitos,
        ],
      );
      addTearDown(c.dispose);
      final hay = c.read(hayBloquesDeBiciProvider);
      expect(await hay(), isFalse);
      await m.servicio.ponerEnMiAgenda();
      expect(await hay(), isTrue);
    });

    test('sin bloques en la agenda, la fuente de la bici sí programa los '
        'dos avisos (el respaldo de 4.12); con bloques, no agrega nada',
        () async {
      m = MundoBici(ahora: miercoles25);
      await m.listaParaSalir();
      final sin = FuenteDeRecordatoriosBici(
        () => m.repo,
        persona: () => persona,
        hayBloquesDeBici: () async => false,
      );
      expect(await sin.proximos(desde: miercoles25, dias: 7), hasLength(2));
      final con = FuenteDeRecordatoriosBici(
        () => m.repo,
        persona: () => persona,
        hayBloquesDeBici: () async => true,
      );
      expect(await con.proximos(desde: miercoles25, dias: 7), isEmpty);
    });
  });
}
