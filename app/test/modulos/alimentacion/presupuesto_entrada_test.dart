// Entrada al presupuesto de comida desde Alimentación (orden del dueño,
// 11/dic/2026): con o sin menú, con o sin recetas, y aunque el menú falle.
// Más el historial de precios por producto (sección 18). Datos inventados
// (semana del 7 al 13 de diciembre de 2026, monto de $1,500.00).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/sesion_efectiva.dart';
import 'package:gravity/diseno/diseno.dart';
import 'package:gravity/modulos/alimentacion/casos_uso/servicio_alimentacion.dart';
import 'package:gravity/modulos/alimentacion/datos/modelos.dart';
import 'package:gravity/modulos/alimentacion/estado/proveedores.dart';
import 'package:gravity/modulos/alimentacion/estado/proveedores_presupuesto.dart';
import 'package:gravity/modulos/alimentacion/pantallas/historial_productos.dart';
import 'package:gravity/modulos/alimentacion/pantallas/menu.dart';
import 'package:gravity/modulos/alimentacion/pantallas/presupuesto.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/papa/modo_papa.dart';
import 'package:gravity/nucleo/seguridad/almacen_seguro.dart';
import 'package:gravity/nucleo/seguridad/proveedores_seguridad.dart';
import 'package:gravity/nucleo/sesion/proveedores_sesion.dart';
import 'package:gravity/nucleo/sesion/servicio_sesion_falso.dart';
import 'package:gravity/nucleo/sesion/sesion.dart';

import '../../diseno/ayuda_estilos.dart';
import '../../diseno/ayuda_pruebas.dart';
import 'presupuesto_ayuda.dart';

final _momento = DateTime(2026, 12, 9, 10);

/// Servicio de Alimentación al que no se le ve ningún menú (cuenta sin acceso a
/// menús, o menú que todavía no existe).
class _SinMenus extends ServicioAlimentacion {
  _SinMenus(super.repo, {required super.rol, super.esMaestra});
  @override
  List<MenuId> get menusVisibles => const [];
}

class _Visibles extends MontosVisibles {
  @override
  bool build() => true;
}

List<Override> _base(
  EntornoPresupuesto e,
  Rol rol, {
  bool maestra = false,
  bool papa = false,
  String persona = personaAna,
  bool sinMenus = false,
  bool menuConServidor = false,
}) {
  e.personaActual = persona;
  return [
    almacenSeguroProvider.overrideWithValue(AlmacenSeguroEnMemoria()),
    servicioSesionProvider.overrideWithValue(ServicioSesionFalso()),
    sesionEfectivaProvider.overrideWithValue(
      Sesion(
        persona: Persona(id: persona, nombre: 'Persona'),
        rol: rol,
        esMaestra: maestra,
      ),
    ),
    almacenModoPapaProvider.overrideWithValue(
      AlmacenModoPapaMemoria(conectado: papa),
    ),
    alimentacionSinServidorProvider.overrideWithValue(!menuConServidor),
    repositorioPresupuestoSimpleProvider.overrideWithValue(e.repo),
    if (sinMenus)
      servicioAlimentacionProvider.overrideWith(
        (ref) => _SinMenus(
          ref.watch(repositorioAlimentacionProvider),
          rol: rol,
          esMaestra: maestra,
        ),
      ),
  ];
}

Future<void> _montar(
  WidgetTester tester,
  Widget home,
  EntornoPresupuesto e, {
  Rol rol = Rol.dueno,
  bool maestra = false,
  bool papa = false,
  String persona = personaAna,
  bool sinMenus = false,
  bool menuConServidor = false,
  Size tamano = const Size(400, 2400),
  List<Override> extra = const [],
  bool asentar = true,
}) async {
  fijarVentana(tester, tamano);
  await montar(
    tester,
    home,
    momento: _momento,
    montosVisibles: true,
    overrides: [
      ..._base(
        e,
        rol,
        maestra: maestra,
        papa: papa,
        persona: persona,
        sinMenus: sinMenus,
        menuConServidor: menuConServidor,
      ),
      ...extra,
    ],
  );
  if (asentar) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump();
  }
}

Future<void> _escribir(WidgetTester tester, String llave, String texto) async {
  await tester.enterText(find.byKey(ValueKey(llave)), texto);
  await tester.pump();
}

const _tarjeta = ValueKey('tarjeta-presupuesto');
const _agregarTarjeta = ValueKey('tarjeta-agregar');
const _abrirTarjeta = ValueKey('abrir-presupuesto');
const _accionMenu = ValueKey('menu-abrir-presupuesto');

void main() {
  group('sin menú: el presupuesto sigue a la vista', () {
    testWidgets('el dueño ve la tarjeta, el acceso y «Agregar a la lista»; el '
        'vacío del menú es un renglón secundario', (tester) async {
      final e = EntornoPresupuesto();
      await _montar(tester, const PantallaMenuSemana(), e, sinMenus: true);
      expect(find.byKey(_tarjeta), findsOneWidget);
      expect(find.text('Sin monto todavía'), findsOneWidget);
      expect(find.byKey(_abrirTarjeta), findsOneWidget);
      expect(find.byKey(_agregarTarjeta), findsOneWidget);
      expect(find.byKey(_accionMenu), findsOneWidget);
      expect(find.text('Sin menú todavía'), findsOneWidget);
      expect(find.text('No tienes menús para ver'), findsNothing);
    });

    testWidgets('agregar desde la tarjeta: nombre, cantidad y precio opcional; '
        'la tarjeta se actualiza', (tester) async {
      final e = EntornoPresupuesto();
      await e.servicio().fijarMonto(lunes7, 150000);
      await _montar(tester, const PantallaMenuSemana(), e, sinMenus: true);
      expect(
        find.text('Quedan \$1,500.00 de \$1,500.00 esta semana'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(_agregarTarjeta));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('campo-nombre')), findsOneWidget);
      expect(find.byKey(const ValueKey('campo-cantidad')), findsOneWidget);
      expect(find.byKey(const ValueKey('campo-precio')), findsOneWidget);
      await _escribir(tester, 'campo-nombre', 'Frijol');
      await _escribir(tester, 'campo-precio', '32');
      await tester.tap(find.byKey(const ValueKey('guardar-producto')));
      await tester.pumpAndSettle();
      expect(
        find.text('Quedan \$1,468.00 de \$1,500.00 esta semana'),
        findsOneWidget,
      );
      expect((await e.repo.items()).single.nombre, 'Frijol');
    });

    testWidgets('la pareja ve y agrega igual que el dueño', (tester) async {
      final e = EntornoPresupuesto();
      await _montar(
        tester,
        const PantallaMenuSemana(),
        e,
        rol: Rol.coadministrador,
        persona: personaLuis,
        sinMenus: true,
      );
      expect(find.byKey(_tarjeta), findsOneWidget);
      expect(find.byKey(_agregarTarjeta), findsOneWidget);
      expect(find.byKey(_accionMenu), findsOneWidget);
    });

    testWidgets('la cuenta maestra lee: tarjeta y acceso, sin agregar', (
      tester,
    ) async {
      final e = EntornoPresupuesto();
      await e.servicio().fijarMonto(lunes7, 150000);
      await _montar(
        tester,
        const PantallaMenuSemana(),
        e,
        rol: Rol.coadministrador,
        maestra: true,
        sinMenus: true,
      );
      expect(find.byKey(_tarjeta), findsOneWidget);
      expect(find.textContaining('Quedan'), findsOneWidget);
      expect(find.byKey(_abrirTarjeta), findsOneWidget);
      expect(find.byKey(_agregarTarjeta), findsNothing);
      expect(find.byKey(const ValueKey('tarjeta-fijar-monto')), findsNothing);
    });

    testWidgets('el familiar (módulo conectado) ve solo el indicador y puede '
        'agregar; ninguna cifra', (tester) async {
      final e = EntornoPresupuesto();
      await e.servicio().fijarMonto(lunes7, 150000);
      await _montar(
        tester,
        const PantallaMenuSemana(),
        e,
        rol: Rol.familiar,
        papa: true,
        persona: personaLuis,
        sinMenus: true,
      );
      expect(find.byKey(_tarjeta), findsOneWidget);
      expect(find.text('Cabe'), findsOneWidget);
      expect(find.textContaining('Quedan'), findsNothing);
      expect(find.textContaining('1,500'), findsNothing);
      expect(find.byKey(_agregarTarjeta), findsOneWidget);
    });

    for (final caso in [
      (Rol.familiar, false, 'el familiar con Papá desconectado (D32)'),
      (Rol.cuidador, true, 'la cuidadora'),
      (Rol.casa, true, 'la tablet de la casa'),
    ]) {
      testWidgets('${caso.$3} no ve el presupuesto ni su acceso', (
        tester,
      ) async {
        final e = EntornoPresupuesto();
        await e.servicio().fijarMonto(lunes7, 150000);
        await _montar(
          tester,
          const PantallaMenuSemana(),
          e,
          rol: caso.$1,
          papa: caso.$2,
          sinMenus: true,
        );
        expect(find.byKey(_tarjeta), findsNothing);
        expect(find.byKey(_accionMenu), findsNothing);
        expect(find.byKey(_agregarTarjeta), findsNothing);
        expect(find.textContaining('Quedan'), findsNothing);
        expect(find.textContaining('Papá'), findsNothing);
        expect(find.text('No tienes menús para ver'), findsOneWidget);
      });
    }
  });

  group('con menú que falla o tarda: el presupuesto no se esconde', () {
    testWidgets('si no cargan los platillos, la tarjeta sigue ahí', (
      tester,
    ) async {
      final e = EntornoPresupuesto();
      await e.servicio().fijarMonto(lunes7, 150000);
      await _montar(
        tester,
        const PantallaMenuSemana(),
        e,
        menuConServidor: true,
        extra: [
          platillosProvider.overrideWith(
            (ref) => Future<List<Platillo>>.error(StateError('sin red')),
          ),
        ],
      );
      expect(find.text('No pudimos cargar los platillos.'), findsOneWidget);
      expect(find.byKey(_tarjeta), findsOneWidget);
      expect(find.byKey(_abrirTarjeta), findsOneWidget);
      expect(find.byKey(_agregarTarjeta), findsOneWidget);
    });

    testWidgets('mientras carga el menú, la tarjeta ya se ve', (tester) async {
      final e = EntornoPresupuesto();
      await e.servicio().fijarMonto(lunes7, 150000);
      final espera = Completer<List<Platillo>>();
      await _montar(
        tester,
        const PantallaMenuSemana(),
        e,
        menuConServidor: true,
        asentar: false,
        extra: [platillosProvider.overrideWith((ref) => espera.future)],
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byKey(_tarjeta), findsOneWidget);
      expect(find.byKey(_agregarTarjeta), findsOneWidget);
    });

    testWidgets('con menú normal, la tarjeta sigue arriba (como siempre)', (
      tester,
    ) async {
      final e = EntornoPresupuesto();
      await _montar(tester, const PantallaMenuSemana(), e);
      expect(find.byKey(_tarjeta), findsOneWidget);
      expect(find.byKey(_accionMenu), findsOneWidget);
    });
  });

  group('desde el presupuesto: comprado con precio real y precios', () {
    testWidgets('«Agregar a la lista» y «comprado» a la vista; el precio real '
        'del ticket queda en «Precios de lo que compras»', (tester) async {
      final e = EntornoPresupuesto();
      await e.servicio().fijarMonto(lunes7, 150000);
      await _montar(tester, const PantallaPresupuesto(), e);
      expect(find.byKey(const ValueKey('agregar-producto')), findsOneWidget);
      expect(find.byKey(const ValueKey('abrir-precios')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('agregar-producto')));
      await tester.pumpAndSettle();
      await _escribir(tester, 'campo-nombre', 'Leche');
      await _escribir(tester, 'campo-precio', '28.50');
      await tester.tap(find.byKey(const ValueKey('guardar-producto')));
      await tester.pumpAndSettle();
      final id = (await e.repo.items()).single.id;
      await tester.tap(find.byKey(ValueKey('renglon-$id')));
      await tester.pumpAndSettle();
      await _escribir(tester, 'marcar-precio', '30');
      await tester.tap(find.byKey(const ValueKey('confirmar-comprado')));
      await tester.pumpAndSettle();
      expect(find.text('Comprados · 1'), findsOneWidget);

      await _montar(tester, const PantallaPreciosProductos(), e);
      expect(find.byKey(const ValueKey('precios-leche')), findsOneWidget);
      expect(find.textContaining('Última: \$30.00'), findsOneWidget);
    });

    testWidgets('compara compras del mismo producto: sube, baja, mínimo y '
        'promedio; sin precio y pendientes no entran', (tester) async {
      final e = EntornoPresupuesto();
      final s = e.servicio();
      Future<void> comprar(String nombre, int precio, DateTime cuando) async {
        e.ahora = cuando;
        final i = await s.agregar(
          nombre: nombre,
          cantidadMilesimas: 1000,
          precioUnitarioCentavos: precio,
        );
        await s.marcarComprado(i.id);
      }

      await comprar('Leche', 2800, DateTime(2026, 11, 20, 10));
      await comprar('leche ', 3000, DateTime(2026, 12, 1, 10));
      e.ahora = DateTime(2026, 12, 9, 10);
      await s.agregar(nombre: 'Pan', cantidadMilesimas: 1000);
      await s.agregar(
        nombre: 'Arroz',
        cantidadMilesimas: 1000,
        precioUnitarioCentavos: 6350,
      );
      await _montar(tester, const PantallaPreciosProductos(), e);
      expect(find.byKey(const ValueKey('precios-leche')), findsOneWidget);
      expect(find.byKey(const ValueKey('precios-pan')), findsNothing);
      expect(find.byKey(const ValueKey('precios-arroz')), findsNothing);
      expect(find.textContaining('Subió \$2.00'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('precios-leche')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Más barato \$28.00 · promedio \$29.00'),
        findsOneWidget,
      );
      expect(find.textContaining('01/12/2026 · \$30.00'), findsOneWidget);
      expect(find.textContaining('20/11/2026 · \$28.00'), findsOneWidget);
    });

    testWidgets('sin compras con precio dice «Sin compras con precio»', (
      tester,
    ) async {
      final e = EntornoPresupuesto();
      await _montar(tester, const PantallaPreciosProductos(), e);
      expect(find.text('Sin compras con precio todavía'), findsOneWidget);
    });

    testWidgets('con los montos ocultos no se ve un solo precio', (
      tester,
    ) async {
      final e = EntornoPresupuesto();
      final s = e.servicio();
      final i = await s.agregar(
        nombre: 'Leche',
        cantidadMilesimas: 1000,
        precioUnitarioCentavos: 2850,
      );
      await s.marcarComprado(i.id);
      fijarVentana(tester, const Size(400, 2400));
      await montar(
        tester,
        const PantallaPreciosProductos(),
        momento: _momento,
        overrides: _base(e, Rol.dueno),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('precios-leche')), findsOneWidget);
      expect(find.textContaining('28.50'), findsNothing);
      expect(find.textContaining(montoOculto), findsWidgets);
    });

    for (final caso in [
      (Rol.cuidador, true, 'la cuidadora'),
      (Rol.casa, true, 'la tablet de la casa'),
      (Rol.familiar, false, 'el familiar con Papá desconectado'),
    ]) {
      testWidgets('${caso.$3}: los precios no están disponibles y no se '
          'filtra ninguno', (tester) async {
        final e = EntornoPresupuesto();
        final s = e.servicio();
        final i = await s.agregar(
          nombre: 'Leche',
          cantidadMilesimas: 1000,
          precioUnitarioCentavos: 2850,
        );
        await s.marcarComprado(i.id);
        await _montar(
          tester,
          const PantallaPreciosProductos(),
          e,
          rol: caso.$1,
          papa: caso.$2,
        );
        expect(
          find.text('Esta lista no está disponible para tu cuenta'),
          findsOneWidget,
        );
        expect(find.textContaining('28.50'), findsNothing);
        expect(find.byKey(const ValueKey('precios-leche')), findsNothing);
      });
    }

    for (final caso in [
      (Rol.coadministrador, true, false, 'la cuenta maestra'),
      (Rol.familiar, false, true, 'el familiar con Papá conectado'),
    ]) {
      testWidgets('${caso.$4} lee los precios', (tester) async {
        final e = EntornoPresupuesto();
        final s = e.servicio();
        final i = await s.agregar(
          nombre: 'Leche',
          cantidadMilesimas: 1000,
          precioUnitarioCentavos: 2850,
        );
        await s.marcarComprado(i.id);
        await _montar(
          tester,
          const PantallaPreciosProductos(),
          e,
          rol: caso.$1,
          maestra: caso.$2,
          papa: caso.$3,
          persona: personaLuis,
        );
        expect(find.byKey(const ValueKey('precios-leche')), findsOneWidget);
      });
    }
  });

  group('letra grande y estilos', () {
    final estilos = {
      'Futurista': estiloFuturista,
      'Glass': estiloGlass,
      'Bento': estiloBento,
      'Sport': estiloSport,
    };
    for (final entrada in estilos.entries) {
      for (final brillo in Brightness.values) {
        testWidgets('360 dp con letra 2.0, ${entrada.key} de '
            '${brillo == Brightness.dark ? 'noche' : 'día'}: sin menú, menú '
            'caído y precios, sin desbordes', (tester) async {
          final e = EntornoPresupuesto(hoy: momentoNoche);
          final s = e.servicio();
          await s.fijarMonto(lunesDeLaPrueba(momentoNoche), 150000);
          for (final n in [
            'Pechuga de pollo deshuesada y sin piel, de la carnicería',
            'Aceite de oliva extra virgen',
          ]) {
            for (final precio in [8990, 9500, 8700]) {
              final i = await s.agregar(
                nombre: n,
                cantidadMilesimas: 1250,
                precioUnitarioCentavos: precio,
              );
              await s.marcarComprado(i.id);
            }
          }
          fijarVentana(tester, const Size(360, 800));
          fijarEscalaDeLetra(tester, 2.0);
          final desbordes = await recolectarDesbordes(() async {
            final casos = <(Widget, List<Override>)>[
              (
                const PantallaMenuSemana(key: ValueKey('a')),
                _base(e, Rol.dueno, sinMenus: true),
              ),
              (
                const PantallaMenuSemana(key: ValueKey('b')),
                [
                  ..._base(e, Rol.dueno, menuConServidor: true),
                  platillosProvider.overrideWith(
                    (ref) =>
                        Future<List<Platillo>>.error(StateError('sin red')),
                  ),
                ],
              ),
              (
                const PantallaMenuSemana(key: ValueKey('c')),
                _base(
                  e,
                  Rol.familiar,
                  papa: true,
                  persona: personaLuis,
                  sinMenus: true,
                ),
              ),
              (const PantallaPreciosProductos(), _base(e, Rol.dueno)),
            ];
            for (final (home, overrides) in casos) {
              // Otro conjunto de overrides pide un ProviderScope nuevo.
              await tester.pumpWidget(const SizedBox());
              await montarConEstilo(
                tester,
                home,
                estilo: entrada.value,
                brillo: brillo,
                overrides: [
                  ...overrides,
                  montosVisiblesProvider.overrideWith(_Visibles.new),
                ],
              );
              await tester.pumpAndSettle();
              if (home is PantallaPreciosProductos) {
                await tester.tap(find.byType(ExpansionTile).first);
                await tester.pumpAndSettle();
              } else {
                final f = find.byKey(_agregarTarjeta);
                await tester.ensureVisible(f);
                await tester.tap(f);
                await tester.pumpAndSettle();
                tester
                    .state<NavigatorState>(find.byType(Navigator).first)
                    .pop();
                await tester.pumpAndSettle();
              }
            }
          });
          expect(desbordes, isEmpty, reason: desbordes.join('\n'));
        });
      }
    }
  });
}

DateTime lunesDeLaPrueba(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day - (d.weekday - 1));
