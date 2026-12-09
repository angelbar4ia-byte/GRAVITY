// Totales de deudas en pantalla (decisión del dueño, 10/dic/2026;
// docs/specs/fase-8-finanzas-limite-y-totales.md, parte B): arriba el total
// general y cuánto debe cada persona o libro compartido; cada deuda con su
// total, de quién es y a quién se le debe; con los permisos por libro (D19) y
// sin Papá mientras esté desconectado (D32). Datos de ejemplo inventados.
import 'package:finanzas_dominio/finanzas_dominio.dart'
    show
        CalendarioConfig,
        Cuenta,
        Deuda,
        Frecuencia,
        Movimiento,
        ReglaDiaInhabil,
        TipoCuenta,
        TipoDeuda,
        TipoMovimiento,
        DatosFinanzas,
        saldoDeDeuda;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/app_gravity.dart';
import 'package:gravity/diseno/diseno.dart' show montosVisiblesProvider;
import 'package:gravity/modulos/finanzas/datos/demostracion.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_memoria.dart';
import 'package:gravity/modulos/finanzas/estado/proveedores.dart';
import 'package:gravity/modulos/finanzas/finanzas.dart' show SeccionFinanzas;
import 'package:gravity/modulos/finanzas/pantallas/fase2/totales_deudas.dart'
    show librosParaTotales, librosSinConsulta;
import 'package:gravity/nucleo/contratos/dispositivo.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/sesion/servicio_sesion_demostracion.dart';
import 'package:gravity/nucleo/sesion/sesion.dart';

import '../../app/ayuda_plataforma.dart';
import '../../revision_calidad/ayuda_calidad.dart';
import 'ayuda_finanzas.dart';

const _telefono = Size(360, 800);
const _laptop = Size(900, 800);

/// Agrega a [d] una deuda de [saldo] en [libroId] (con su cuenta y su
/// apertura), como si ya estuviera capturada.
DatosFinanzas _conDeuda(
  DatosFinanzas d, {
  required String libroId,
  required String clave,
  required String nombre,
  required int saldo,
  String? acreedor,
}) {
  final cuenta = Cuenta(
    id: 'cuenta-$clave',
    nombre: nombre,
    tipo: TipoCuenta.prestamo,
    libroId: libroId,
  );
  final apertura = d
      .cuentasDe(libroId)
      .firstWhere((c) => c.tipo == TipoCuenta.apertura);
  return d.copiar(
    cuentas: [...d.cuentas, cuenta],
    deudas: [
      ...d.deudas,
      Deuda(
        id: 'deuda-$clave',
        libroId: libroId,
        nombre: nombre,
        tipo: TipoDeuda.familiar,
        cuentaPasivoId: cuenta.id,
        abono: 10000,
        frecuencia: Frecuencia.mensual,
        calendario: const CalendarioConfig.mensual([
          25,
        ], regla: ReglaDiaInhabil.sinCambio),
        acreedor: acreedor,
      ),
    ],
    movimientos: [
      ...d.movimientos,
      Movimiento(
        id: 'apertura-$clave',
        tipo: TipoMovimiento.apertura,
        fecha: hoyDePrueba,
        registradoEn: ahoraDePrueba,
        cuentaOrigenId: cuenta.id,
        cuentaDestinoId: apertura.id,
        monto: saldo,
        realizadoPor: IdsDemostracion.dueno,
      ),
    ],
  );
}

/// El hogar de ejemplo con deudas en el libro del dueño, en el de la pareja y
/// en el de Papá, además de las de la casa.
DatosFinanzas _hogar() {
  var d = datosDeDemostracion(hoy: hoyDePrueba);
  d = _conDeuda(
    d,
    libroId: IdsDemostracion.libroDueno,
    clave: 'dueno-1',
    nombre: 'Préstamo de ejemplo',
    saldo: 200000,
    acreedor: 'Banco de ejemplo',
  );
  d = _conDeuda(
    d,
    libroId: IdsDemostracion.libroDueno,
    clave: 'dueno-2',
    nombre: 'Deuda sin acreedor',
    saldo: 50000,
  );
  d = _conDeuda(
    d,
    libroId: IdsDemostracion.libroPareja,
    clave: 'pareja-1',
    nombre: 'Préstamo de la pareja',
    saldo: 700000,
    acreedor: 'Cooperativa de ejemplo',
  );
  d = _conDeuda(
    d,
    libroId: IdsDemostracion.libroPapa,
    clave: 'papa-1',
    nombre: 'Deuda del libro representado',
    saldo: 999900,
    acreedor: 'Acreedor de ejemplo',
  );
  return d;
}

/// El saldo de las deudas de la casa del ejemplo (libro compartido).
int _casa(DatosFinanzas d) =>
    [for (final x in d.deudasDe(IdsDemostracion.libroCasa)) ?saldoDeDeuda(d, x)]
        .fold(0, (s, x) => s + (x > 0 ? x : 0));

Future<RepositorioFinanzasEnMemoria> _montar(
  WidgetTester tester,
  Sesion sesion, {
  required TipoDispositivo dispositivo,
  required Size tamano,
  bool papaConectado = false,
  bool verMontos = true,
  double letra = 1.0,
  DatosFinanzas? todo,
}) async {
  final repo = RepositorioFinanzasEnMemoria(
    datos: filtrarParaPersona(
      todo ?? _hogar(),
      sesion.persona.id,
      hoy: hoyDePrueba,
      esMaestra: sesion.esMaestra,
    ),
    personaId: sesion.persona.id,
    personas: {
      ...personasDeDemostracion(),
      personaMaestra.id: personaMaestra.nombre,
    },
    esMaestra: sesion.esMaestra,
    cuentaMaestra: sesion.esMaestra ? null : 'Cuenta maestra de ejemplo',
    adultosConFinanzas: adultosDeEjemplo,
    reloj: () => ahoraDePrueba,
  );
  addTearDown(repo.cerrar);
  tester.platformDispatcher.textScaleFactorTestValue = letra;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await montarApp(
    tester,
    dispositivo: dispositivo,
    sesion: ServicioSesionDemostracion(inicial: sesion),
    papaConectado: papaConectado,
    extras: [repositorioFinanzasProvider.overrideWithValue(repo)],
  );
  tester.view.physicalSize = tamano;
  await tester.pump();
  await avanzar(tester);
  if (verMontos) {
    ProviderScope.containerOf(tester.element(find.byType(AppGravity)))
        .read(montosVisiblesProvider.notifier)
        .fijar(true);
    await tester.pump();
  }
  await irA(tester, SeccionFinanzas.deudas.ruta);
  return repo;
}

String _pesos(int centavos) {
  final enteros = centavos ~/ 100;
  final cent = (centavos % 100).toString().padLeft(2, '0');
  final miles = enteros.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return '\$$miles.$cent';
}

/// El texto de la cifra del [Monto] que cuelga de la llave [llave].
String _cifra(WidgetTester tester, Key llave) => tester
    .widget<Text>(
      find.descendant(of: find.byKey(llave), matching: find.byType(Text)).last,
    )
    .data!;

Finder _texto(String t) => find.text(t);

void main() {
  final dueno = IdsDemostracion.dueno;
  final pareja = IdsDemostracion.pareja;

  group('Totales de deudas', () {
    testWidgets('el total general y cuánto debe cada quien suman exacto; Papá '
        'desconectado no aparece (T1, T7)', (tester) async {
      final todo = _hogar();
      await _montar(
        tester,
        sesionDe(Rol.dueno),
        dispositivo: TipoDispositivo.laptop,
        tamano: _laptop,
        todo: todo,
      );
      final casa = _casa(todo);
      final propio = 200000 + 50000;
      expect(
        _cifra(tester, const ValueKey('deudas-total')),
        _pesos(propio + casa),
      );
      // Una fila por persona y una por libro compartido.
      expect(
        _cifra(tester, ValueKey('deudas-grupo-persona-$dueno')),
        _pesos(propio),
      );
      expect(
        _cifra(
          tester,
          const ValueKey(
            'deudas-grupo-libroCompartido-${IdsDemostracion.libroCasa}',
          ),
        ),
        _pesos(casa),
      );
      expect(_texto('Tú'), findsOneWidget);
      expect(
        _texto('Libro compartido: Gastos de la casa'),
        findsWidgets,
        reason: 'la fila del libro compartido',
      );
      // Sin Papá (D32): ni fila ni suma.
      expect(
        find.byKey(
          const ValueKey(
            'deudas-grupo-libroRepresentado-${IdsDemostracion.libroPapa}',
          ),
        ),
        findsNothing,
      );
      expect(find.textContaining(_pesos(999900)), findsNothing);
      // Nada de la pareja: su libro es personal (D19).
      expect(find.textContaining(_pesos(700000)), findsNothing);
    });

    testWidgets('con Papá conectado entra como libro representado (T7)', (
      tester,
    ) async {
      final todo = _hogar();
      await _montar(
        tester,
        sesionDe(Rol.dueno),
        dispositivo: TipoDispositivo.laptop,
        tamano: _laptop,
        papaConectado: true,
        todo: todo,
      );
      final llave = ValueKey(
        'deudas-grupo-libroRepresentado-${IdsDemostracion.libroPapa}',
      );
      expect(_cifra(tester, llave), _pesos(999900));
      expect(
        _cifra(tester, const ValueKey('deudas-total')),
        _pesos(200000 + 50000 + _casa(todo) + 999900),
      );
    });

    testWidgets('cada quien ve lo suyo: la pareja no suma el libro del dueño '
        'ni al revés; el compartido suma para ambos (T4)', (tester) async {
      final todo = _hogar();
      await _montar(
        tester,
        sesionDe(Rol.coadministrador),
        dispositivo: TipoDispositivo.laptop,
        tamano: _laptop,
        todo: todo,
      );
      final casa = _casa(todo);
      expect(
        _cifra(tester, const ValueKey('deudas-total')),
        _pesos(700000 + casa),
      );
      expect(
        _cifra(tester, ValueKey('deudas-grupo-persona-$pareja')),
        _pesos(700000),
      );
      expect(find.byKey(ValueKey('deudas-grupo-persona-$dueno')), findsNothing);
      expect(find.textContaining(_pesos(200000)), findsNothing);
      expect(find.textContaining(_pesos(999900)), findsNothing);
    });

    testWidgets('cada deuda muestra su total, de quién es y a quién se le debe '
        '(T8)', (tester) async {
      await _montar(
        tester,
        sesionDe(Rol.dueno),
        dispositivo: TipoDispositivo.laptop,
        tamano: _laptop,
      );
      for (final llave in [
        'deuda-de-deuda-dueno-1',
        'deuda-acreedor-deuda-dueno-1',
        'deuda-acreedor-deuda-dueno-2',
        'deuda-datos-deuda-dueno-1',
      ]) {
        await tester.scrollUntilVisible(
          find.byKey(ValueKey(llave)),
          200,
          scrollable: find
              .descendant(
                of: find.byKey(const ValueKey('deudas-lista')),
                matching: find.byType(Scrollable),
              )
              .first,
        );
      }
      Text dato(String llave) =>
          tester.widget<Text>(find.byKey(ValueKey(llave)));
      expect(dato('deuda-de-deuda-dueno-1').data, 'De: Tú');
      expect(
        dato('deuda-acreedor-deuda-dueno-1').data,
        'Se le debe a: Banco de ejemplo',
      );
      expect(
        dato('deuda-acreedor-deuda-dueno-2').data,
        'Se le debe a: Acreedor sin capturar',
      );
      final datos = find.byKey(const ValueKey('deuda-datos-deuda-dueno-1'));
      expect(
        find.descendant(of: datos, matching: _texto(_pesos(200000))),
        findsOneWidget,
      );
      expect(
        find.descendant(of: datos, matching: _texto('Total de esta deuda: ')),
        findsOneWidget,
      );
    });

    testWidgets('con los montos ocultos no se ve ninguna cifra (T9)', (
      tester,
    ) async {
      await _montar(
        tester,
        sesionDe(Rol.dueno),
        dispositivo: TipoDispositivo.laptop,
        tamano: _laptop,
        verMontos: false,
      );
      expect(_cifra(tester, const ValueKey('deudas-total')), '••••');
      expect(_cifra(tester, ValueKey('deudas-grupo-persona-$dueno')), '••••');
      final tarjeta = find.byKey(const ValueKey('deudas-totales'));
      expect(
        find.descendant(of: tarjeta, matching: find.textContaining(r'$')),
        findsNothing,
      );
    });

    testWidgets('la cuenta maestra no suma un libro ajeno sin consulta '
        'registrada (T6)', (tester) async {
      await _montar(
        tester,
        sesionDe(Rol.coadministrador, maestra: true),
        dispositivo: TipoDispositivo.laptop,
        tamano: _laptop,
      );
      final c = ProviderScope.containerOf(
        tester.element(find.byType(AppGravity)),
      ).read(contextoFinanzasProvider).value!;
      final sumados = librosParaTotales(c, papaConectado: true);
      expect(
        sumados.every((l) => l.id == c.libro?.id),
        isTrue,
        reason: 'solo el libro abierto (con consulta registrada) suma',
      );
      // Los demás libros que lee se nombran sin cifras.
      expect(
        librosSinConsulta(c, papaConectado: true) + sumados.length,
        c.libros.where((l) => c.permisoEn(l).leer).length,
      );
      // Sin abrir ningún libro no hay nada que sumar: los tres se nombran sin
      // cifras (la tarjeta del total no se pinta sin un libro abierto).
      expect(sumados, isEmpty);
      expect(librosSinConsulta(c, papaConectado: true), 3);
    });
  });

  group('Totales de deudas con letra grande (T10)', () {
    testWidgets('teléfono 360 dp con letra 2.0 sin desbordes', (tester) async {
      final errores = await recolectar(
        () => _montar(
          tester,
          sesionDe(Rol.dueno),
          dispositivo: TipoDispositivo.telefono,
          tamano: _telefono,
          papaConectado: true,
          letra: 2.0,
        ),
      );
      expect(errores.desbordes, isEmpty, reason: errores.desbordes.join('\n'));
      expect(find.byKey(const ValueKey('deudas-totales')), findsOneWidget);
    });

    testWidgets('laptop 900 dp con letra 1.5 sin desbordes', (tester) async {
      final errores = await recolectar(
        () => _montar(
          tester,
          sesionDe(Rol.dueno),
          dispositivo: TipoDispositivo.laptop,
          tamano: _laptop,
          papaConectado: true,
          letra: 1.5,
        ),
      );
      expect(errores.desbordes, isEmpty, reason: errores.desbordes.join('\n'));
      expect(find.byKey(const ValueKey('deudas-totales')), findsOneWidget);
    });
  });
}
