// El interruptor «Módulo de Papá y Cuidados» se sincroniza con la bandera del
// servidor `hogar_conexion_papa` (migración 20261164): solo el dueño del hogar
// la escribe, y lo hace por la cola sin conexión; los demás equipos la leen.
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/cola/cola_sin_conexion.dart';
import 'package:gravity/nucleo/cola/contrato_hogar.dart';
import 'package:gravity/nucleo/cola/proveedores_cola.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/papa/modo_papa.dart';
import 'package:gravity/nucleo/papa/sincronia_modo_papa.dart';
import 'package:gravity/nucleo/sesion/proveedores_sesion.dart';
import 'package:gravity/nucleo/sesion/servicio_sesion_demostracion.dart';
import 'package:gravity/nucleo/sesion/servicio_sesion_falso.dart';

class _Montaje {
  _Montaje(Rol rol, {bool? local, bool? servidor, bool demostracion = false})
    : base = BaseLocal.enMemoria(),
      fuente = FuenteConexionPapaEnMemoria(valor: servidor),
      almacen = AlmacenModoPapaMemoria(conectado: local ?? false) {
    final servicio = demostracion
        ? ServicioSesionDemostracion(inicial: sesionDeEjemplo(rol))
        : ServicioSesionFalso(inicial: sesionDeEjemplo(rol));
    c = ProviderContainer(
      overrides: [
        servicioSesionProvider.overrideWithValue(servicio),
        baseLocalProvider.overrideWithValue(base),
        almacenModoPapaProvider.overrideWithValue(almacen),
        fuenteConexionPapaProvider.overrideWithValue(fuente),
      ],
    );
  }

  final BaseLocal base;
  final FuenteConexionPapaEnMemoria fuente;
  final AlmacenModoPapaMemoria almacen;
  late final ProviderContainer c;

  ModoPapaConectado get modo => c.read(modoPapaConectadoProvider.notifier);
  bool get local => c.read(modoPapaConectadoProvider);

  Future<List<RegistroPendiente>> enCola() async => [
    for (final r in await c.read(colaSinConexionProvider).registros())
      if (r.tipo == TipoColaHogar.conexionPapa) r,
  ];

  Future<void> cerrar() async {
    c.dispose();
    await base.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('al cambiar el interruptor', () {
    test('el dueño lo sube por la cola, con su hogar y el valor', () async {
      final m = _Montaje(Rol.dueno, local: false);
      addTearDown(m.cerrar);
      m.modo.fijar(true);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final cola = await m.enCola();
      expect(cola, hasLength(1));
      expect(cola.single.estado, EstadoPendiente.pendiente);
      expect(jsonDecode(cola.single.carga), {
        'hogar_id': hogarDeEjemplo,
        'conectado': true,
      });
      expect(m.almacen.leer(), isTrue);
    });

    test('cada cambio queda en la cola, en orden (nada se pierde)', () async {
      final m = _Montaje(Rol.dueno, local: false);
      addTearDown(m.cerrar);
      m.modo
        ..fijar(true)
        ..fijar(false)
        ..fijar(true);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final valores = [
        for (final r in await m.enCola()) jsonDecode(r.carga)['conectado'],
      ];
      expect(valores, [true, false, true]);
    });

    test('quien no es el dueño cambia lo local y no sube nada', () async {
      for (final rol in [Rol.coadministrador, Rol.familiar, Rol.cuidador]) {
        final m = _Montaje(rol, local: false);
        addTearDown(m.cerrar);
        m.modo.fijar(true);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(m.local, isTrue, reason: '$rol');
        expect(await m.enCola(), isEmpty, reason: '$rol');
      }
    });

    test('sin servidor (demostración) no encola nada', () async {
      final m = _Montaje(Rol.dueno, local: false, demostracion: true);
      addTearDown(m.cerrar);
      m.modo.fijar(true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(m.local, isTrue);
      expect(await m.enCola(), isEmpty);
    });

    test('sin cola ni sesión configuradas, el interruptor local sigue '
        'funcionando', () async {
      final almacen = AlmacenModoPapaMemoria(conectado: false);
      final c = ProviderContainer(
        overrides: [almacenModoPapaProvider.overrideWithValue(almacen)],
      );
      addTearDown(c.dispose);
      c.read(modoPapaConectadoProvider.notifier).fijar(true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(c.read(modoPapaConectadoProvider), isTrue);
      expect(almacen.leer(), isTrue);
    });
  });

  group('al abrir (sincronizar)', () {
    test('con fila en el servidor, gana el servidor y no se vuelve a subir',
        () async {
      final m = _Montaje(Rol.coadministrador, local: true, servidor: false);
      addTearDown(m.cerrar);
      await m.c.read(sincroniaModoPapaProvider).sincronizar();
      expect(m.local, isFalse);
      expect(m.almacen.leer(), isFalse);
      expect(await m.enCola(), isEmpty);
    });

    test('un equipo apagado adopta que el dueño lo conectó', () async {
      final m = _Montaje(Rol.cuidador, local: false, servidor: true);
      addTearDown(m.cerrar);
      await m.c.read(sincroniaModoPapaProvider).sincronizar();
      expect(m.local, isTrue);
      expect(m.almacen.leer(), isTrue);
      expect(await m.enCola(), isEmpty);
    });

    test('sin fila: el dueño que lo tenía conectado lo sube', () async {
      final m = _Montaje(Rol.dueno, local: true, servidor: null);
      addTearDown(m.cerrar);
      await m.c.read(sincroniaModoPapaProvider).sincronizar();
      expect(m.local, isTrue);
      final cola = await m.enCola();
      expect(cola, hasLength(1));
      expect(jsonDecode(cola.single.carga)['conectado'], isTrue);
    });

    test('sin fila: quien no es el dueño lo deja desconectado', () async {
      final m = _Montaje(Rol.coadministrador, local: true, servidor: null);
      addTearDown(m.cerrar);
      await m.c.read(sincroniaModoPapaProvider).sincronizar();
      expect(m.local, isFalse);
      expect(await m.enCola(), isEmpty);
    });

    test('sin fila y desconectado: no pasa nada', () async {
      final m = _Montaje(Rol.dueno, local: false, servidor: null);
      addTearDown(m.cerrar);
      await m.c.read(sincroniaModoPapaProvider).sincronizar();
      expect(m.local, isFalse);
      expect(await m.enCola(), isEmpty);
    });

    test('un cambio propio sin subir gana sobre lo que dice el servidor',
        () async {
      final m = _Montaje(Rol.dueno, local: false, servidor: false);
      addTearDown(m.cerrar);
      m.modo.fijar(true); // queda en la cola (no hay servidor al que subir)
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await m.c.read(sincroniaModoPapaProvider).sincronizar();
      expect(m.local, isTrue, reason: 'ya va en camino al servidor');
      expect(m.fuente.lecturas, 0, reason: 'ni siquiera lo lee');
    });

    test('sin señal para leer, no cambia nada ni lanza', () async {
      final m = _Montaje(Rol.dueno, local: true, servidor: false);
      addTearDown(m.cerrar);
      m.fuente.sinSenal = true;
      await m.c.read(sincroniaModoPapaProvider).sincronizar();
      expect(m.local, isTrue);
    });

    test('en demostración y sin fuente no lee nada', () async {
      final m = _Montaje(Rol.dueno, local: true, demostracion: true);
      addTearDown(m.cerrar);
      await m.c.read(sincroniaModoPapaProvider).sincronizar();
      expect(m.fuente.lecturas, 0);
      expect(m.local, isTrue);
    });
  });
}
