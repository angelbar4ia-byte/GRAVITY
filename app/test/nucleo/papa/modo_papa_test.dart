// Interruptor «Módulo de Papá y Cuidados» (decisión del dueño, 9/dic/2026):
// apagado por omisión, local por equipo y persistente; con él apagado, las
// piezas puras (navegación, redirecciones, herramientas, resumen de Hoy y
// avisos) dejan de reconocer todo lo de Papá y de Cuidados. Nada se borra:
// la guardia al final vigila que el código, las tablas y las pruebas sigan.
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/arranque.dart';
import 'package:gravity/app/navegacion.dart';
import 'package:gravity/modulos/gravity/ordenes/interprete_ordenes.dart';
import 'package:gravity/modulos/gravity/pantalla/resumen_gravity.dart';
import 'package:gravity/nucleo/avisos/aviso.dart';
import 'package:gravity/nucleo/avisos/catalogo_avisos.dart';
import 'package:gravity/nucleo/avisos/fuente_push.dart';
import 'package:gravity/nucleo/avisos/notificador.dart';
import 'package:gravity/nucleo/avisos/repositorio_avisos.dart';
import 'package:gravity/nucleo/avisos/servicio_avisos.dart';
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/cola/proveedores_cola.dart';
import 'package:gravity/nucleo/configuracion/configuracion_entorno.dart';
import 'package:gravity/nucleo/contratos/dispositivo.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/contratos/rutas.dart';
import 'package:gravity/nucleo/herramientas/herramientas.dart';
import 'package:gravity/nucleo/papa/modo_papa.dart';
import 'package:gravity/nucleo/permisos/permisos.dart';
import 'package:gravity/nucleo/seguridad/almacen_seguro.dart';
import 'package:shared_preferences/shared_preferences.dart';

ProviderContainer _contenedor(AlmacenModoPapa almacen) {
  final c = ProviderContainer(
    overrides: [almacenModoPapaProvider.overrideWithValue(almacen)],
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('el interruptor', () {
    test(
      'la app real parte DESCONECTADA (almacén persistente vacío)',
      () async {
        final almacen = await AlmacenModoPapaPersistente.abrir();
        expect(almacen.leer(), isFalse);
        final c = _contenedor(almacen);
        expect(c.read(modoPapaConectadoProvider), isFalse);
      },
    );

    test('el almacén en memoria sin valor explícito hereda el del arnés; con '
        'conectado: false es la configuración real', () {
      // El arnés de pruebas enciende el módulo para las pruebas anteriores al
      // interruptor (test/flutter_test_config.dart).
      expect(
        AlmacenModoPapaMemoria().leer(),
        AlmacenModoPapaMemoria.conectadoPorOmision,
      );
      expect(AlmacenModoPapaMemoria(conectado: false).leer(), isFalse);
      expect(AlmacenModoPapaMemoria(conectado: true).leer(), isTrue);
    });

    test('encender y apagar cambia el estado y se recuerda', () async {
      final almacen = AlmacenModoPapaMemoria(conectado: false);
      final c = _contenedor(almacen);
      final cambios = <bool>[];
      c.listen(modoPapaConectadoProvider, (_, nuevo) => cambios.add(nuevo));
      c.read(modoPapaConectadoProvider.notifier).fijar(true);
      expect(c.read(modoPapaConectadoProvider), isTrue);
      expect(almacen.leer(), isTrue);
      c.read(modoPapaConectadoProvider.notifier).fijar(true); // sin cambio
      c.read(modoPapaConectadoProvider.notifier).fijar(false);
      expect(almacen.leer(), isFalse);
      expect(cambios, [true, false]);
    });

    test('la opción persiste entre arranques (shared_preferences)', () async {
      final primero = await AlmacenModoPapaPersistente.abrir();
      _contenedor(primero).read(modoPapaConectadoProvider.notifier).fijar(true);
      await Future<void>.delayed(Duration.zero);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(AlmacenModoPapaPersistente.llave), isTrue);

      // «Otro arranque»: preferencias nuevas con lo ya guardado.
      SharedPreferences.setMockInitialValues({
        AlmacenModoPapaPersistente.llave: true,
      });
      SharedPreferences.resetStatic();
      final despues = await AlmacenModoPapaPersistente.abrir();
      expect(despues.leer(), isTrue);
      expect(
        _contenedor(despues).read(modoPapaConectadoProvider),
        isTrue,
        reason: 'al volver a abrir la app sigue conectado',
      );
    });

    test('el arranque real conecta el almacén persistente (apagado por '
        'omisión; encendido si así quedó)', () async {
      Future<bool> arrancar() async {
        final overrides = await prepararArranque(
          configuracion: const ConfiguracionEntorno(
            dispositivoForzado: 'telefono',
          ),
          abrirBase: BaseLocal.enMemoria,
        );
        final c = ProviderContainer(overrides: overrides);
        addTearDown(() async {
          await c.read(baseLocalProvider).close();
          c.dispose();
        });
        return c.read(modoPapaConectadoProvider);
      }

      expect(await arrancar(), isFalse);
      SharedPreferences.setMockInitialValues({
        AlmacenModoPapaPersistente.llave: true,
      });
      SharedPreferences.resetStatic();
      expect(await arrancar(), isTrue);
    });
  });

  group('navegación con el interruptor apagado', () {
    test(
      'ningún rol tiene pestañas ni entrada de Cuidados ni «Solicitudes»',
      () {
        for (final rol in Rol.values) {
          final destinos = destinosDe(rol, papaConectado: false);
          for (final d in destinos) {
            expect(
              d.modulo,
              isNot(Modulo.cuidados),
              reason: '${rol.name} ${d.etiqueta}',
            );
            expect(d.ruta, isNot(RutasApp.solicitudes));
            expect(d.ruta ?? '', isNot(startsWith(Rutas.cuidados)));
          }
          expect(
            modulosNavegables(rol, papaConectado: false),
            isNot(contains(Modulo.cuidados)),
          );
          expect(
            modulosEnMas(rol, papaConectado: false),
            isNot(contains(Modulo.cuidados)),
          );
        }
        // La cuidadora se queda sin nada que mostrar.
        expect(destinosDe(Rol.cuidador, papaConectado: false), isEmpty);
      },
    );

    test('con el interruptor encendido todo sigue como antes', () {
      expect(destinosDe(Rol.cuidador).map((d) => d.etiqueta), [
        'Mi turno',
        'Solicitudes',
        'Medicamentos',
        'Comidas',
        'Bitácora',
      ]);
      expect(modulosNavegables(Rol.dueno), contains(Modulo.cuidados));
      expect(inicioDe(Rol.cuidador), Rutas.cuidados);
    });

    test('el familiar pierde Alimentación (solo era el menú de Papá)', () {
      expect(modulosNavegables(Rol.familiar), contains(Modulo.alimentacion));
      expect(
        modulosNavegables(Rol.familiar, papaConectado: false),
        isNot(contains(Modulo.alimentacion)),
      );
      // La pareja y el dueño conservan Alimentación.
      for (final rol in [Rol.dueno, Rol.coadministrador]) {
        expect(
          modulosNavegables(rol, papaConectado: false),
          contains(Modulo.alimentacion),
        );
      }
    });

    test('rutas de Cuidados y de Papá redirigen; la cuidadora va a la pantalla '
        'neutra', () {
      String? ir(
        String ubicacion,
        Rol rol, {
        bool papa = false,
        TipoDispositivo dispositivo = TipoDispositivo.telefono,
      }) => calcularRedireccion(
        ubicacion: ubicacion,
        rol: rol,
        dispositivo: dispositivo,
        papaConectado: papa,
      );
      final rutasDePapa = [
        Rutas.cuidados,
        RutasApp.cuidadosMedicamentos,
        RutasApp.cuidadosComidas,
        RutasApp.cuidadosBitacora,
        RutasApp.cuidadosInstrucciones,
        RutasApp.cuidadosConsentimientos,
        RutasApp.cuidadosResumenDia,
        '${Rutas.cuidados}/lo-que-sea/mas',
        RutasApp.solicitudes,
        RutasApp.vistaPapa,
      ];
      for (final ruta in rutasDePapa) {
        expect(ir(ruta, Rol.dueno), Rutas.inicio, reason: ruta);
        expect(ir(ruta, Rol.coadministrador), Rutas.inicio, reason: ruta);
        expect(ir(ruta, Rol.familiar), Rutas.inicio, reason: ruta);
        expect(ir(ruta, Rol.cuidador), RutasApp.cuentaInactiva, reason: ruta);
        expect(
          ir(ruta, Rol.dueno, dispositivo: TipoDispositivo.laptop),
          Rutas.inicio,
          reason: ruta,
        );
      }
      // Alimentación del familiar (solo el menú de Papá).
      expect(ir(Rutas.alimentacion, Rol.familiar), Rutas.inicio);
      expect(ir(Rutas.alimentacion, Rol.dueno), isNull);
      // La cuidadora, a donde vaya (también al entrar o a Ajustes).
      expect(ir(Rutas.entrar, Rol.cuidador), RutasApp.cuentaInactiva);
      expect(ir(Rutas.inicio, Rol.cuidador), RutasApp.cuentaInactiva);
      expect(ir(Rutas.ajustes, Rol.cuidador), RutasApp.cuentaInactiva);
      expect(ir(RutasApp.cuentaInactiva, Rol.cuidador), isNull);
      // Quien no es la cuidadora no ve la pantalla neutra.
      expect(ir(RutasApp.cuentaInactiva, Rol.dueno), Rutas.inicio);

      // Encendido: como siempre.
      expect(
        ir(RutasApp.cuidadosMedicamentos, Rol.cuidador, papa: true),
        isNull,
      );
      expect(ir(Rutas.cuidados, Rol.dueno, papa: true), isNull);
      expect(ir(RutasApp.vistaPapa, Rol.familiar, papa: true), isNull);
      expect(
        ir(RutasApp.cuentaInactiva, Rol.cuidador, papa: true),
        Rutas.cuidados,
      );
      // Y sin el parámetro vale lo de siempre (las pruebas anteriores).
      expect(
        calcularRedireccion(
          ubicacion: Rutas.cuidados,
          rol: Rol.cuidador,
          dispositivo: TipoDispositivo.telefono,
        ),
        isNull,
      );
    });

    test('la matriz de permisos del servidor no cambia con el interruptor', () {
      expect(puedeAbrir(Rol.cuidador, Modulo.cuidados), isTrue);
      expect(puedeAbrir(Rol.dueno, Modulo.cuidados), isTrue);
      expect(
        permisoDe(Rol.familiar, Modulo.alimentacion).alcance,
        Alcance.restringido,
      );
    });
  });

  group('herramientas y órdenes de GRAVITY', () {
    final registro = registroDeGravity();

    test('con el módulo encendido, existen (como siempre)', () {
      expect(
        registro.disponibles(rol: Rol.dueno).map((h) => h.nombre),
        contains('cuidados.abrir'),
      );
      expect(
        registro.disponibles(rol: Rol.cuidador).map((h) => h.nombre),
        contains('gravity.abrir_solicitudes'),
      );
    });

    test('con el módulo apagado no se reconocen: ni las de Cuidados ni la '
        'bandeja de la cuidadora', () async {
      for (final rol in Rol.values) {
        final nombres = registro
            .disponibles(rol: rol, papaConectado: false)
            .map((h) => h.nombre)
            .toList();
        expect(nombres, isNot(contains('cuidados.abrir')), reason: rol.name);
        expect(nombres, isNot(contains('gravity.abrir_solicitudes')));
        expect(
          registro.buscar('cuidados.abrir', rol: rol, papaConectado: false),
          isNull,
        );
      }
      expect(
        registro.disponibles(rol: Rol.cuidador, papaConectado: false),
        isEmpty,
        reason: 'la cuidadora no tiene nada que hacer con GRAVITY',
      );
      await expectLater(
        registro.ejecutar(
          'cuidados.abrir',
          const {},
          const ContextoHerramienta(rol: Rol.dueno, papaConectado: false),
        ),
        throwsA(isA<HerramientaNoDisponible>()),
      );
      // Confirmar un contexto no pierde el interruptor.
      expect(
        const ContextoHerramienta(
          rol: Rol.dueno,
          papaConectado: false,
        ).confirmar().papaConectado,
        isFalse,
      );
      // Lo demás (Finanzas, Hábitos, Alimentación…) sigue existiendo.
      final dueno = registro
          .disponibles(rol: Rol.dueno, papaConectado: false)
          .map((h) => h.nombre);
      expect(dueno, contains('finanzas.abrir'));
      expect(dueno, contains('habitos.abrir'));
      // La orden del dueño en la barra tampoco se reconoce.
      final barra = InterpreteOrdenes(
        rol: Rol.dueno,
        dispositivo: TipoDispositivo.laptop,
        papaConectado: false,
      );
      expect(
        barra.destinos.map((d) => d.nombre),
        isNot(contains('cuidados.abrir')),
      );
      expect(
        InterpreteOrdenes(
          rol: Rol.dueno,
          dispositivo: TipoDispositivo.laptop,
        ).destinos.map((d) => d.nombre),
        contains('cuidados.abrir'),
      );
      expect(
        InterpreteOrdenes(
          rol: Rol.cuidador,
          dispositivo: TipoDispositivo.telefono,
          papaConectado: false,
        ).destinos,
        isEmpty,
      );
    });
  });

  group('«Hoy» no menciona a Papá', () {
    test('el resumen de ejemplo trae Cuidados; apagado, ni la tarjeta ni su '
        'aviso', () {
      expect(ResumenGravity.ejemplo.paraRol(Rol.dueno).cuidados, isNotNull);
      final r = ResumenGravity.ejemplo.paraRol(Rol.dueno, papaConectado: false);
      expect(r.cuidados, isNull);
      expect(r.avisos.where((a) => a.modulo == Modulo.cuidados), isEmpty);
      expect(r.agenda.where((a) => a.modulo == Modulo.cuidados), isEmpty);
      expect(
        ResumenGravity.ejemplo.paraRol(Rol.casa, papaConectado: false).cuidados,
        isNull,
        reason: 'ni los recordatorios genéricos de la cuenta Casa',
      );
      expect(
        modulosDeLaBarra(Rol.dueno, papaConectado: false),
        isNot(contains(Modulo.cuidados)),
      );
      expect(modulosDeLaBarra(Rol.dueno), contains(Modulo.cuidados));
    });
  });

  group('avisos de Papá y de Cuidados', () {
    const idAviso = '3f2b8a52-6f0e-4b1b-9c52-1d7d5a2b9e10';

    test('el conjunto cubre Cuidados, la compra de Papá, la vista de Papá y '
        'las salidas de su libro', () {
      expect(
        avisosDePapa,
        containsAll([
          'recordatorio_toma',
          'recordatorio_comida',
          'entrega_turno',
          'cambio_urgente_cuidados',
          'compra_papa_albacea',
          'solicitud_vista',
          'salida_libro_representado',
        ]),
      );
      expect(avisosDePapa, isNot(contains('pago_proximo')));
    });

    Future<NotificadorEnMemoria> recibir(
      String tipo, {
      required bool papa,
    }) async {
      final notificador = NotificadorEnMemoria();
      final repo = RepositorioAvisosEnMemoria()
        ..agregar(
          Aviso(
            id: idAviso,
            tipo: tipo,
            clave: '$tipo:o1:2026-11-12:1',
            estado: EstadoAviso.pendiente,
            creadoEn: DateTime.utc(2026, 11, 1),
          ),
        );
      final servicio = ServicioAvisos(
        notificador: notificador,
        fuentePush: FuentePushFalsa(),
        repositorio: () => repo,
        almacen: AlmacenSeguroEnMemoria(),
        contexto: () => ContextoAvisos(
          tipo: TipoEquipoAvisos.telefono,
          personaId: 'ana',
          recibeCuidados: papa,
          papaConectado: papa,
        ),
        reloj: (_) =>
            (fecha: DateTime(2026, 11, 3), hora: const HoraDelDia(12)),
      );
      await servicio.alRecibirPush(const MensajePush(idAviso));
      return notificador;
    }

    test('apagado: el push de esos tipos se ignora en el cliente', () async {
      for (final tipo in avisosDePapa) {
        final n = await recibir(tipo, papa: false);
        expect(n.historial, isEmpty, reason: tipo);
      }
    });

    test(
      'apagado: lo demás sigue llegando; encendido, también lo de Papá',
      () async {
        expect(
          (await recibir('pago_proximo', papa: false)).historial.single.titulo,
          'Tienes un pago próximo',
        );
        expect(
          (await recibir('recordatorio_toma', papa: true)).historial,
          hasLength(1),
        );
      },
    );
  });

  group('guardia: no se borró nada (solo se ocultó)', () {
    // Las pruebas corren en `app/`; el repositorio está un nivel arriba.
    final raiz = Directory.current.path.endsWith('app')
        ? Directory.current.parent.path
        : Directory.current.path;

    test('el código, las pruebas y las especificaciones de Cuidados y de Papá '
        'siguen en su lugar', () {
      for (final ruta in [
        'app/lib/modulos/cuidados/cuidados.dart',
        'app/lib/modulos/cuidados/pantallas/mi_turno.dart',
        'app/lib/modulos/cuidados/pantallas/menu_papa.dart',
        'app/lib/modulos/cuidados/datos/repositorio_supabase.dart',
        'app/lib/nucleo/cuidados/turnos.dart',
        'app/lib/nucleo/cuidados/servicio_recordatorios_cuidados.dart',
        'app/lib/modulos/finanzas/pantallas/vista_papa/vista_temporal_papa.dart',
        'app/lib/modulos/finanzas/pantallas/vista_papa/pedir_vista_papa.dart',
        'app/lib/modulos/finanzas/pantallas/vista_papa/tarjeta_vista_papa_dueno.dart',
        'app/lib/modulos/alimentacion/pantallas/solicitudes_papa.dart',
        'app/lib/modulos/alimentacion/pantallas/menu_del_dia_papa.dart',
        'app/test/modulos/cuidados/cuidados_test.dart',
        'app/test/modulos/cuidados/menu_papa_test.dart',
        'app/test/modulos/finanzas/vista_papa_test.dart',
        'app/test/app/cuidadora_solicitudes_test.dart',
        'app/test/app/recordatorios_cuidados_test.dart',
        'docs/specs',
      ]) {
        expect(
          FileSystemEntity.typeSync('$raiz/$ruta') !=
              FileSystemEntityType.notFound,
          isTrue,
          reason: '$ruta no debe faltar',
        );
      }
    });

    test('las migraciones y las tablas de Cuidados siguen en el servidor', () {
      final migraciones = Directory('$raiz/supabase/migrations');
      if (!migraciones.existsSync()) {
        markTestSkipped('sin supabase/migrations en este entorno');
        return;
      }
      final sql = migraciones
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.sql'))
          .map((f) => f.readAsStringSync())
          .join('\n');
      expect(sql, contains('cui_'), reason: 'tablas y funciones de Cuidados');
      expect(sql, contains('fin_pedir_vista_papa'));
      expect(sql, contains('representado'));
    });

    test(
      'el módulo de Cuidados sigue montado en el router (solo se redirige)',
      () {
        // Si alguien borrara las rutas, el interruptor no podría volver a
        // encenderlas: Cuidados exporta sus rutas.
        final fuente = File('$raiz/app/lib/app/router.dart').readAsStringSync();
        expect(fuente, contains('rutasCuidados()'));
      },
    );
  });
}
