// Presupuesto de comida simple (Fase 8): tarjeta y pantalla `presupuesto`,
// hojas de captura, permisos por cuenta, voz sin culpa, letra grande y
// objetivos táctiles. Datos inventados (semana del 7 al 13 de diciembre de
// 2026, monto de $1,500.00).
import 'package:alimentacion_dominio/alimentacion_dominio.dart' as dom;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/sesion_efectiva.dart';
import 'package:gravity/diseno/diseno.dart';
import 'package:gravity/modulos/alimentacion/estado/proveedores.dart'
    show alimentacionSinServidorProvider;
import 'package:gravity/modulos/alimentacion/datos/presupuesto_simple.dart';
import 'package:gravity/modulos/alimentacion/estado/proveedores_presupuesto.dart';
import 'package:gravity/modulos/alimentacion/pantallas/menu.dart';
import 'package:gravity/modulos/alimentacion/pantallas/presupuesto.dart';
import 'package:gravity/modulos/alimentacion/pantallas/tarjeta_presupuesto.dart';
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

List<Override> _base(
  EntornoPresupuesto e,
  Rol rol, {
  bool maestra = false,
  bool papa = false,
  String persona = personaAna,
  bool conRepo = true,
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
    alimentacionSinServidorProvider.overrideWithValue(true),
    if (conRepo) repositorioPresupuestoSimpleProvider.overrideWithValue(e.repo),
  ];
}

/// Montos que se ven (en la app empiezan ocultos).
class _Visibles extends MontosVisibles {
  @override
  bool build() => true;
}

/// Servidor del presupuesto que solo aporta el menú por ingrediente.
class _MenuFijo implements FuenteMenuPresupuesto {
  const _MenuFijo();
  @override
  Future<MenuEnPresupuesto> deSemana(DateTime lunes) async =>
      const MenuEnPresupuesto(
        gastadoCentavos: 3000,
        porComprarCentavos: 5000,
        sinPrecio: 2,
        conPrecioSupuesto: 1,
        nombres: ['Aguacate'],
      );
}

Future<void> _montar(
  WidgetTester tester,
  Widget home,
  EntornoPresupuesto e, {
  Rol rol = Rol.dueno,
  bool maestra = false,
  bool papa = false,
  String persona = personaAna,
  bool visibles = true,
  Size tamano = const Size(400, 2400),
  double escala = 1.0,
  bool conRepo = true,
  Reloj? reloj,
  List<Override> extra = const [],
}) async {
  fijarVentana(tester, tamano);
  if (escala != 1.0) fijarEscalaDeLetra(tester, escala);
  await montar(
    tester,
    home,
    momento: _momento,
    reloj: reloj,
    montosVisibles: visibles,
    overrides: [
      ..._base(
        e,
        rol,
        maestra: maestra,
        papa: papa,
        persona: persona,
        conRepo: conRepo,
      ),
      ...extra,
    ],
  );
  await tester.pumpAndSettle();
}

Future<EntornoPresupuesto> _conLista({
  Map<String, String>? ids,
  bool conMonto = true,
}) async {
  final e = EntornoPresupuesto();
  final sembrados = await e.sembrar(e.servicio(), conMonto: conMonto);
  ids?.addAll(sembrados);
  return e;
}

Future<void> _escribir(WidgetTester tester, String llave, String texto) async {
  await tester.enterText(find.byKey(ValueKey(llave)), texto);
  await tester.pump();
}

/// Cierra la hoja abierta (como al deslizarla hacia abajo).
Future<void> _cerrarHoja(WidgetTester tester) async {
  tester.state<NavigatorState>(find.byType(Navigator).first).pop();
  await tester.pumpAndSettle();
}

/// Baja hasta que el widget con [llave] se vea.
Future<void> _ver(WidgetTester tester, String llave) async {
  final f = find.byKey(ValueKey(llave));
  if (f.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      f,
      200,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
}

void main() {
  group('tarjeta en la raíz de Alimentación', () {
    testWidgets('sin menú ni receta: «Quedan \$1,219.12 de \$1,500.00 esta '
        'semana», «Cabe» y el menú vacío como renglón secundario', (
      tester,
    ) async {
      final e = await _conLista();
      await _montar(tester, const PantallaMenuSemana(), e);
      expect(
        find.text('Quedan \$1,219.12 de \$1,500.00 esta semana'),
        findsOneWidget,
      );
      expect(find.text('Cabe'), findsOneWidget);
      expect(find.text('Sin menú todavía'), findsOneWidget);
      expect(find.text('Abrir la lista'), findsOneWidget);
    });

    testWidgets('sin monto invita a fijarlo, sin insistir', (tester) async {
      final e = EntornoPresupuesto();
      await _montar(tester, const PantallaMenuSemana(), e);
      expect(find.text('Sin monto todavía'), findsOneWidget);
      expect(
        find.text('Fija un monto semanal para ver cuánto queda.'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('tarjeta-fijar-monto')));
      await tester.pumpAndSettle();
      await _escribir(tester, 'campo-monto', '1500');
      await tester.tap(find.byKey(const ValueKey('guardar-monto')));
      await tester.pumpAndSettle();
      expect(find.text('Quedan \$1,500.00 de \$1,500.00 esta semana'), findsOneWidget);
      expect((await e.repo.montos()).single.centavos, 150000);
    });

    testWidgets('con sesión real y sin repositorio del servidor dice que '
        'todavía no está activo (no inventa nada)', (tester) async {
      final e = EntornoPresupuesto();
      await _montar(
        tester,
        const PantallaMenuSemana(),
        e,
        conRepo: false,
      );
      expect(find.textContaining('Todavía no está activo en tu hogar'), findsOneWidget);
      expect(find.textContaining('Quedan'), findsNothing);
      expect(find.byKey(const ValueKey('abrir-presupuesto')), findsNothing);
    });

    for (final caso in [
      (Rol.cuidador, false, 'la cuidadora'),
      (Rol.casa, false, 'la cuenta Casa (tablet pública)'),
      (Rol.familiar, false, 'el familiar con el módulo de Papá desconectado'),
    ]) {
      testWidgets('${caso.$3} no ve la tarjeta', (tester) async {
        final e = await _conLista();
        await _montar(
          tester,
          const Scaffold(body: TarjetaPresupuestoComida()),
          e,
          rol: caso.$1,
          papa: caso.$2,
        );
        expect(find.byKey(const ValueKey('tarjeta-presupuesto')), findsNothing);
        expect(find.textContaining('Quedan'), findsNothing);
      });
    }

    testWidgets('en la tablet pública, con alguien que entró solo para una '
        'acción, la pantalla sigue en modo Casa: sin tarjeta', (tester) async {
      final e = await _conLista();
      await _montar(
        tester,
        const Scaffold(body: TarjetaPresupuestoComida()),
        e,
        extra: [enAccionDeTabletCasaProvider.overrideWithValue(true)],
      );
      expect(find.byKey(const ValueKey('tarjeta-presupuesto')), findsNothing);
    });

    testWidgets('el familiar (módulo conectado) ve solo el indicador, sin '
        'monto ni restante', (tester) async {
      final e = await _conLista();
      await _montar(
        tester,
        const Scaffold(body: TarjetaPresupuestoComida()),
        e,
        rol: Rol.familiar,
        papa: true,
        persona: personaLuis,
      );
      expect(find.text('Cabe'), findsOneWidget);
      expect(find.textContaining('Quedan'), findsNothing);
      expect(find.textContaining('1,500'), findsNothing);
      expect(find.textContaining('1,219'), findsNothing);
      expect(find.byKey(const ValueKey('tarjeta-fijar-monto')), findsNothing);
    });

    testWidgets('con los montos ocultos la tarjeta no trae una sola cifra', (
      tester,
    ) async {
      final e = await _conLista();
      await _montar(
        tester,
        const Scaffold(body: TarjetaPresupuestoComida()),
        e,
        visibles: false,
      );
      expect(find.textContaining('1,500'), findsNothing);
      expect(find.textContaining('1,219'), findsNothing);
      expect(find.textContaining(montoOculto), findsWidgets);
      expect(find.text(MarcaMontosOcultos.texto), findsOneWidget);
      // El indicador no es una cifra: se ve igual.
      expect(find.text('Cabe'), findsOneWidget);
    });
  });

  group('pantalla «Presupuesto de comida»', () {
    testWidgets('resumen, indicador y la lista: pendientes y comprados', (
      tester,
    ) async {
      final ids = <String, String>{};
      final e = await _conLista(ids: ids);
      await e.servicio().marcarComprado(ids['Leche']!, precioUnitarioCentavos: 3000);
      await _montar(tester, const PantallaPresupuesto(), e);
      expect(find.text('Semana del 7 al 13 de dic'), findsOneWidget);
      expect(find.text('Cabe'), findsOneWidget);
      expect(
        find.text('Quedan \$1,216.12 de \$1,500.00 esta semana'),
        findsOneWidget,
      );
      expect(find.text('Por comprar · 5'), findsOneWidget);
      expect(find.text('Comprados · 1'), findsOneWidget);
      expect(find.text('2 × \$28.50 = \$57.00'), findsNothing,
          reason: 'la leche ya se compró a \$30.00');
      expect(find.text('2 × \$30.00 = \$60.00'), findsOneWidget);
      expect(find.text('0.75 × \$32.00 = \$24.00'), findsOneWidget);
      expect(find.text('1.25 × \$89.90 = \$112.38'), findsOneWidget);
      expect(find.text('1 · Sin precio todavía'), findsOneWidget);
      expect(find.text('Faltan 1 precio; lo que queda puede ser menos.'), findsOneWidget);
      expect(find.byKey(const ValueKey('quien-agrego')), findsOneWidget);
      expect(find.textContaining('Lo agregaste tú'), findsWidgets);
    });

    testWidgets('marcar comprado: toque en el renglón, corrige el precio del '
        'ticket y «Deshacer» a la vista; no registra nada en Finanzas', (
      tester,
    ) async {
      final ids = <String, String>{};
      final e = await _conLista(ids: ids);
      await _montar(tester, const PantallaPresupuesto(), e);
      await tester.tap(find.byKey(ValueKey('renglon-${ids['Leche']}')));
      await tester.pumpAndSettle();
      expect(find.text('Marcar comprado'), findsWidgets);
      await _escribir(tester, 'marcar-precio', '30');
      await tester.tap(find.byKey(const ValueKey('confirmar-comprado')));
      await tester.pumpAndSettle();
      expect(find.text('Comprado: Leche'), findsOneWidget);
      expect(find.text('Deshacer'), findsOneWidget);
      expect(find.text('Comprados · 1'), findsOneWidget);
      expect(e.repo.movimientos, isEmpty);
      await tester.tap(find.text('Deshacer'));
      await tester.pumpAndSettle();
      expect(find.text('Comprados · 1'), findsNothing);
      expect(find.text('Por comprar · 6'), findsOneWidget);
    });

    testWidgets('regresar un comprado desde el menú del renglón, con «Deshacer»',
        (tester) async {
      final ids = <String, String>{};
      final e = await _conLista(ids: ids);
      await e.servicio().marcarComprado(ids['Leche']!);
      await _montar(tester, const PantallaPresupuesto(), e);
      await tester.tap(find.byKey(ValueKey('menu-${ids['Leche']}')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Regresar a pendiente'));
      await tester.pumpAndSettle();
      expect(find.text('Leche volvió a pendiente'), findsOneWidget);
      expect(find.text('Comprados · 1'), findsNothing);
      await tester.tap(find.text('Deshacer'));
      await tester.pumpAndSettle();
      expect(find.text('Comprados · 1'), findsOneWidget);
    });

    testWidgets('agregar: nombre, cantidad y precio opcional, en pocos pasos y '
        'con «Deshacer»', (tester) async {
      final e = await _conLista();
      await _montar(tester, const PantallaPresupuesto(), e);
      await tester.tap(find.byKey(const ValueKey('agregar-producto')));
      await tester.pumpAndSettle();
      expect(find.text('Lo agregas tú. Es gasto del hogar, no de una persona.'), findsOneWidget);
      await _escribir(tester, 'campo-nombre', 'Frijol');
      await _escribir(tester, 'campo-precio', '32');
      expect(find.text('Total del renglón: \$32.00'), findsOneWidget);
      expect(
        find.text('Con esto quedarían \$1,187.12 del monto de la semana.'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('guardar-producto')));
      await tester.pumpAndSettle();
      expect(find.text('Frijol'), findsOneWidget);
      expect(find.text('Agregaste Frijol'), findsOneWidget);
      await tester.tap(find.text('Deshacer'));
      await tester.pumpAndSettle();
      expect(find.text('Frijol'), findsNothing);
    });

    testWidgets('agregar sin precio: «lo pongo después», no suma', (
      tester,
    ) async {
      final e = await _conLista();
      await _montar(tester, const PantallaPresupuesto(), e);
      await tester.tap(find.byKey(const ValueKey('agregar-producto')));
      await tester.pumpAndSettle();
      await _escribir(tester, 'campo-nombre', 'Sal');
      expect(find.text('Sin precio no suma al monto de la semana.'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('guardar-producto')));
      await tester.pumpAndSettle();
      expect(find.text('Faltan 2 precios; lo que queda puede ser menos.'), findsOneWidget);
    });

    testWidgets('si la lista pasa del monto lo dice con dos botones del mismo '
        'peso y nunca bloquea', (tester) async {
      final e = await _conLista();
      await _montar(tester, const PantallaPresupuesto(), e);
      await tester.tap(find.byKey(const ValueKey('agregar-producto')));
      await tester.pumpAndSettle();
      await _escribir(tester, 'campo-nombre', 'Salmón');
      await _escribir(tester, 'campo-precio', '1300');
      expect(
        find.textContaining(
          'Con esto la lista pasa \$80.88 del monto de la semana.',
        ),
        findsOneWidget,
      );
      // Los dos botones, del mismo tipo; sin «Cancelar» ni rojo.
      final todos = find.byKey(const ValueKey('agregar-de-todos-modos'));
      final revisar = find.byKey(const ValueKey('revisar-la-lista'));
      expect(todos, findsOneWidget);
      expect(revisar, findsOneWidget);
      expect(tester.widget(todos).runtimeType, tester.widget(revisar).runtimeType);
      expect(find.text('Cancelar'), findsNothing);
      expect(find.byKey(const ValueKey('guardar-producto')), findsNothing);
      // «Revisar la lista» no agrega nada.
      await tester.tap(revisar);
      await tester.pumpAndSettle();
      expect(find.text('Salmón'), findsNothing);
      // «Agregar de todos modos» sí.
      await tester.tap(find.byKey(const ValueKey('agregar-producto')));
      await tester.pumpAndSettle();
      await _escribir(tester, 'campo-nombre', 'Salmón');
      await _escribir(tester, 'campo-precio', '1300');
      await tester.tap(find.byKey(const ValueKey('agregar-de-todos-modos')));
      await tester.pumpAndSettle();
      expect(find.text('Salmón'), findsOneWidget);
      expect(find.text('Se pasó'), findsOneWidget);
      expect(
        find.text('La lista pasa \$80.88 del monto de esta semana.'),
        findsOneWidget,
      );
      // Tono: nada de culpa.
      for (final palabra in ['te pasaste', 'gastaste de más', 'cuidado', '!']) {
        expect(find.textContaining(palabra), findsNothing, reason: palabra);
      }
    });

    testWidgets('una cantidad o precio que no se entiende se dice en español',
        (tester) async {
      final e = await _conLista();
      await _montar(tester, const PantallaPresupuesto(), e);
      await tester.tap(find.byKey(const ValueKey('agregar-producto')));
      await tester.pumpAndSettle();
      await _escribir(tester, 'campo-nombre', 'Leche');
      await _escribir(tester, 'campo-precio', '12.345');
      expect(
        find.textContaining('Escribe el precio en pesos'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('guardar-producto')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('error-hoja')), findsOneWidget);
    });

    testWidgets('editar un pendiente y quitarlo de la lista', (tester) async {
      final ids = <String, String>{};
      final e = await _conLista(ids: ids);
      await _montar(tester, const PantallaPresupuesto(), e);
      await tester.tap(find.byKey(ValueKey('menu-${ids['Pan']}')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();
      await _escribir(tester, 'campo-precio', '18.50');
      await tester.tap(find.byKey(const ValueKey('guardar-producto')));
      await tester.pumpAndSettle();
      expect(find.text('1 × \$18.50 = \$18.50'), findsOneWidget);
      await tester.tap(find.byKey(ValueKey('menu-${ids['Pan']}')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Quitar de la lista'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('quitar-confirmar')));
      await tester.pumpAndSettle();
      expect(find.text('Pan'), findsNothing);
    });

    testWidgets('fijar, cambiar y quitar el monto semanal', (tester) async {
      final e = await _conLista(conMonto: false);
      await _montar(tester, const PantallaPresupuesto(), e);
      expect(find.text('Sin monto todavía'), findsOneWidget);
      // Sin monto no hay estado de «se pasó».
      expect(find.text('Se pasó'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('fijar-monto')));
      await tester.pumpAndSettle();
      await _escribir(tester, 'campo-monto', '1500');
      await tester.tap(find.byKey(const ValueKey('guardar-monto')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Quedan'), findsOneWidget);
      // Se reemplaza.
      await tester.tap(find.byKey(const ValueKey('fijar-monto')));
      await tester.pumpAndSettle();
      await _escribir(tester, 'campo-monto', '2000');
      await tester.tap(find.byKey(const ValueKey('guardar-monto')));
      await tester.pumpAndSettle();
      expect(find.text('Quedan \$1,719.12 de \$2,000.00 esta semana'), findsOneWidget);
      // Se quita.
      await tester.tap(find.byKey(const ValueKey('fijar-monto')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('quitar-monto')));
      await tester.pumpAndSettle();
      expect(find.text('Sin monto todavía'), findsOneWidget);
    });

    testWidgets('semana nueva: lo no comprado pasa a la semana de hoy «De la '
        'semana pasada» y la semana anterior solo muestra lo comprado', (
      tester,
    ) async {
      final ids = <String, String>{};
      final e = await _conLista(ids: ids);
      await e.servicio().marcarComprado(ids['Leche']!);
      final reloj = RelojMovible(_momento);
      await _montar(
        tester,
        const PantallaPresupuesto(),
        e,
        reloj: reloj,
      );
      // Una semana después.
      reloj.momento = DateTime(2026, 12, 15, 9);
      e.ahora = reloj.momento;
      final c = contenedorDe(tester, find.byType(PantallaPresupuesto));
      c.read(semanaPresupuestoProvider.notifier).state = lunes14;
      await tester.pumpAndSettle();
      expect(find.text('Semana del 14 al 20 de dic'), findsOneWidget);
      expect(find.text('De la semana pasada · Lo agregaste tú'), findsNWidgets(5));
      expect(find.text('Comprados · 1'), findsNothing);
      // Y la semana anterior solo trae lo que se compró en ella.
      await tester.tap(find.byKey(const ValueKey('semana-anterior')));
      await tester.pumpAndSettle();
      expect(find.text('Semana del 7 al 13 de dic'), findsOneWidget);
      expect(find.text('Comprados · 1'), findsOneWidget);
      expect(find.textContaining('Por comprar ·'), findsNothing);
      expect(find.text('Agregar a la lista'), findsNothing,
          reason: 'no se agrega a una semana que ya pasó');
      await tester.tap(find.byKey(const ValueKey('ir-a-hoy')));
      await tester.pumpAndSettle();
      expect(find.text('Semana del 14 al 20 de dic'), findsOneWidget);
    });

    testWidgets('el menú por ingrediente resta del mismo monto y se nota', (
      tester,
    ) async {
      final e = EntornoPresupuesto(menu: const _MenuFijo());
      await e.servicio().fijarMonto(lunes7, 150000);
      await _montar(tester, const PantallaPresupuesto(), e);
      expect(find.text('Del menú de la semana'), findsOneWidget);
      expect(find.text('\$80.00'), findsWidgets);
      expect(
        find.text('Quedan \$1,420.00 de \$1,500.00 esta semana'),
        findsOneWidget,
      );
      expect(find.text('Faltan precios de 2 ingredientes del menú.'), findsOneWidget);
      expect(find.text('Una parte del menú usa precios estimados.'), findsOneWidget);
    });
  });

  group('cierre de la compra', () {
    testWidgets('se ofrece, se confirma con la cuenta de pago y escribe un '
        'solo gasto; con «Ahora no» no escribe nada', (tester) async {
      final ids = <String, String>{};
      final e = await _conLista(ids: ids);
      await e.servicio().marcarComprado(ids['Leche']!);
      await e.servicio().marcarComprado(ids['Tortillas']!);
      await _montar(tester, const PantallaPresupuesto(), e);
      expect(find.byKey(const ValueKey('cierre-compra')), findsOneWidget);
      expect(find.textContaining('2 productos comprados por \$81.00'), findsOneWidget);
      // «Ahora no»: nada.
      await tester.tap(find.byKey(const ValueKey('registrar-en-finanzas')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('por \$81.00 (2 productos). No se registra nada '
            'hasta que lo confirmes.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Ahora no'));
      await tester.pumpAndSettle();
      expect(e.repo.movimientos, isEmpty);
      // Confirmado.
      await tester.tap(find.byKey(const ValueKey('registrar-en-finanzas')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirmar-registro')));
      await tester.pumpAndSettle();
      expect(e.repo.movimientos, hasLength(1));
      expect(e.repo.movimientos.single.centavos, 8100);
      expect(e.repo.movimientos.single.cuentaPagoId, 'cuenta-efectivo');
      expect(find.text('Compra registrada en Finanzas.'), findsOneWidget);
      expect(find.byKey(const ValueKey('cierre-compra')), findsNothing);
    });

    testWidgets('sin libro de la casa lo dice y no hace nada', (tester) async {
      final ids = <String, String>{};
      final e = EntornoPresupuesto(libro: null);
      ids.addAll(await e.sembrar(e.servicio()));
      await e.servicio().marcarComprado(ids['Leche']!);
      await _montar(tester, const PantallaPresupuesto(), e);
      await tester.tap(find.byKey(const ValueKey('registrar-en-finanzas')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Todavía no hay un libro de la casa'), findsOneWidget);
      await tester.tap(find.text('Entendido'));
      await tester.pumpAndSettle();
      expect(e.repo.movimientos, isEmpty);
    });

    testWidgets('si el servidor rechaza el cierre muestra el motivo, no '
        'registra nada y se puede volver a intentar', (tester) async {
      final ids = <String, String>{};
      final e = await _conLista(ids: ids);
      await e.servicio().marcarComprado(ids['Leche']!);
      await _montar(tester, const PantallaPresupuesto(), e);
      e.repo.rechazarProximoCierre =
          'Un precio de la lista cambió después de que confirmaste el total.';
      await tester.tap(find.byKey(const ValueKey('registrar-en-finanzas')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirmar-registro')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Un precio de la lista cambió'), findsOneWidget);
      expect(find.text('Reintentar el vínculo'), findsNothing);
      expect(find.text('Registrar el gasto'), findsOneWidget);
      expect(e.repo.movimientos, isEmpty);
      await tester.tap(find.byKey(const ValueKey('confirmar-registro')));
      await tester.pumpAndSettle();
      expect(e.repo.movimientos, hasLength(1));
      expect(find.text('Compra registrada en Finanzas.'), findsOneWidget);
    });
  });

  group('quién ve y quién hace qué en la pantalla', () {
    testWidgets('la cuenta maestra lee con cifras y no ve botones de escribir',
        (tester) async {
      final ids = <String, String>{};
      final e = await _conLista(ids: ids);
      await e.servicio().marcarComprado(ids['Leche']!);
      await _montar(
        tester,
        const PantallaPresupuesto(),
        e,
        rol: Rol.coadministrador,
        maestra: true,
      );
      expect(find.textContaining('Quedan'), findsOneWidget);
      expect(find.byKey(const ValueKey('agregar-producto')), findsNothing);
      expect(find.byKey(const ValueKey('fijar-monto')), findsNothing);
      expect(find.byKey(const ValueKey('cierre-compra')), findsNothing);
      expect(find.byType(PopupMenuButton<String>), findsNothing);
      // Tocar un renglón no abre nada.
      await tester.tap(find.byKey(ValueKey('renglon-${ids['Pollo']}')));
      await tester.pumpAndSettle();
      expect(find.text('Marcar comprado'), findsNothing);
    });

    testWidgets('el familiar ve los renglones con precio, agrega y edita solo '
        'lo suyo; no ve monto, restante, quién agregó ni el cierre', (
      tester,
    ) async {
      final ids = <String, String>{};
      final e = await _conLista(ids: ids);
      await _montar(
        tester,
        const PantallaPresupuesto(),
        e,
        rol: Rol.familiar,
        papa: true,
        persona: personaLuis,
      );
      expect(find.text('Cabe'), findsOneWidget);
      expect(find.text('2 × \$28.50 = \$57.00'), findsOneWidget);
      expect(find.textContaining('Quedan'), findsNothing);
      expect(find.text('Monto'), findsNothing);
      expect(find.text('Ya gastado'), findsNothing);
      expect(find.byKey(const ValueKey('quien-agrego')), findsNothing);
      expect(find.byKey(const ValueKey('fijar-monto')), findsNothing);
      // No marca comprado.
      await tester.tap(find.byKey(ValueKey('renglon-${ids['Leche']}')));
      await tester.pumpAndSettle();
      expect(find.text('Marcar comprado'), findsNothing);
      // Agrega.
      await tester.tap(find.byKey(const ValueKey('agregar-producto')));
      await tester.pumpAndSettle();
      await _escribir(tester, 'campo-nombre', 'Café');
      await _escribir(tester, 'campo-precio', '5000');
      // Sin aviso en cifras: el familiar no ve cuánto sobra.
      expect(find.byKey(const ValueKey('aviso-restante')), findsNothing);
      expect(find.byKey(const ValueKey('agregar-de-todos-modos')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('guardar-producto')));
      await tester.pumpAndSettle();
      expect(find.text('Café'), findsOneWidget);
      // Solo lo suyo tiene menú de edición.
      expect(find.byType(PopupMenuButton<String>), findsOneWidget);
      expect(find.text('Se pasó'), findsOneWidget);
    });

    for (final caso in [
      (Rol.familiar, false, 'el familiar con el módulo desconectado'),
      (Rol.cuidador, true, 'la cuidadora'),
      (Rol.casa, true, 'la cuenta Casa'),
    ]) {
      testWidgets('${caso.$3}: la pantalla dice que no está disponible', (
        tester,
      ) async {
        final e = await _conLista();
        await _montar(
          tester,
          const PantallaPresupuesto(),
          e,
          rol: caso.$1,
          papa: caso.$2,
        );
        expect(find.text('Esta lista no está disponible para tu cuenta'), findsOneWidget);
        expect(find.byKey(const ValueKey('agregar-producto')), findsNothing);
        expect(find.textContaining('Quedan'), findsNothing);
      });
    }

    testWidgets('sin repositorio del servidor la pantalla es honesta', (
      tester,
    ) async {
      final e = EntornoPresupuesto();
      await _montar(tester, const PantallaPresupuesto(), e, conRepo: false);
      expect(find.text('Todavía no está activo en tu hogar'), findsOneWidget);
      expect(find.byKey(const ValueKey('agregar-producto')), findsNothing);
    });

    testWidgets('ningún texto menciona a Papá, con el módulo apagado o '
        'encendido, ni en las hojas', (tester) async {
      final ids = <String, String>{};
      final e = await _conLista(ids: ids);
      await e.servicio().marcarComprado(ids['Leche']!);
      for (final papa in [false, true]) {
        await _montar(tester, const PantallaPresupuesto(), e, papa: papa);
        expect(find.textContaining('Papá'), findsNothing);
        expect(find.textContaining('Papa '), findsNothing);
        for (final llave in ['agregar-producto', 'fijar-monto']) {
          await tester.tap(find.byKey(ValueKey(llave)));
          await tester.pumpAndSettle();
          expect(find.textContaining('Papá'), findsNothing);
          await _cerrarHoja(tester);
        }
        await tester.tap(find.byKey(const ValueKey('registrar-en-finanzas')));
        await tester.pumpAndSettle();
        expect(find.textContaining('Papá'), findsNothing);
        await _cerrarHoja(tester);
      }
    });
  });

  group('privacidad: montos ocultos', () {
    testWidgets('con los montos ocultos la pantalla no trae una cifra y el '
        'lector de pantalla dice «monto oculto»', (tester) async {
      final ids = <String, String>{};
      final e = await _conLista(ids: ids);
      await e.servicio().marcarComprado(ids['Leche']!);
      await _montar(tester, const PantallaPresupuesto(), e, visibles: false);
      for (final cifra in ['1,500', '1,219', '28.50', '57.00', '112.38', '89.90']) {
        expect(find.textContaining(cifra), findsNothing, reason: cifra);
      }
      expect(find.text(MarcaMontosOcultos.texto), findsOneWidget);
      final ocultos = tester
          .widgetList<Text>(find.byType(Text))
          .where((t) => (t.data ?? '').contains(montoOculto))
          .toList();
      expect(ocultos, isNotEmpty);
      for (final t in ocultos) {
        expect(t.semanticsLabel, contains('monto oculto'), reason: t.data);
        expect(t.semanticsLabel, isNot(contains(montoOculto)));
      }
      // El estado se entiende sin cifras.
      expect(find.text('Cabe'), findsOneWidget);
    });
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
            '${brillo == Brightness.dark ? 'noche' : 'día'}: tarjeta, '
            'pantalla y hojas sin desbordes', (tester) async {
          // Esta ayuda monta con el reloj de los bocetos (20 de octubre).
          final e = EntornoPresupuesto(hoy: momentoNoche);
          final s = e.servicio();
          await s.fijarMonto(dom.lunesDe(momentoNoche), 150000);
          // Nombres largos y una lista que se pasa del monto: el peor caso.
          final ids = <String>[];
          for (final n in [
            'Pechuga de pollo deshuesada y sin piel, de la carnicería',
            'Aceite de oliva extra virgen',
            'Tortillas de maíz hechas a mano',
          ]) {
            ids.add(
              (await s.agregar(
                nombre: n,
                cantidadMilesimas: 1250,
                precioUnitarioCentavos: 8990000,
              )).id,
            );
          }
          await s.marcarComprado(ids.first);
          fijarVentana(tester, const Size(360, 800));
          fijarEscalaDeLetra(tester, 2.0);
          final desbordes = await recolectarDesbordes(() async {
            for (final home in const [
              PantallaMenuSemana(),
              PantallaPresupuesto(),
            ]) {
              await montarConEstilo(
                tester,
                home,
                estilo: entrada.value,
                brillo: brillo,
                overrides: [
                  ..._base(e, Rol.dueno),
                  montosVisiblesProvider.overrideWith(_Visibles.new),
                ],
              );
              await tester.pumpAndSettle();
              if (home is! PantallaPresupuesto) continue;
              Future<void> cerrar() => _cerrarHoja(tester);

              for (final llave in [
                'agregar-producto',
                'fijar-monto',
                'registrar-en-finanzas',
              ]) {
                await _ver(tester, llave);
                await tester.tap(find.byKey(ValueKey(llave)));
                await tester.pumpAndSettle();
                await cerrar();
              }
              // La hoja de agregar con el aviso de «pasa del monto».
              await tester.tap(find.byKey(const ValueKey('agregar-producto')));
              await tester.pumpAndSettle();
              await _escribir(
                tester,
                'campo-nombre',
                'Un producto con un nombre bastante largo para probar la '
                    'letra grande',
              );
              await _escribir(tester, 'campo-precio', '5000');
              await tester.pumpAndSettle();
              await cerrar();
              // Marcar comprado.
              await _ver(tester, 'renglon-${ids[1]}');
              await tester.tap(find.byKey(ValueKey('renglon-${ids[1]}')));
              await tester.pumpAndSettle();
              await cerrar();
            }
          });
          expect(desbordes, isEmpty, reason: desbordes.join('\n'));
        });
      }
    }

    testWidgets('objetivos táctiles de 48 dp o más en botones, menús y '
        'renglones', (tester) async {
      final ids = <String, String>{};
      final e = await _conLista(ids: ids);
      await e.servicio().marcarComprado(ids['Leche']!);
      await _montar(tester, const PantallaPresupuesto(), e);
      void revisar(String donde) {
        final menores = <String>[];
        for (final tipo in <Finder>[
          find.byType(ButtonStyleButton),
          find.byType(IconButton),
          find.byType(PopupMenuButton<String>),
          find.byType(Card),
        ]) {
          for (final w in tipo.evaluate()) {
            final r = tester.getSize(find.byElementPredicate((x) => x == w));
            if (r.height < 47.9 || (w.widget is! Card && r.width < 47.9)) {
              menores.add('${w.widget.runtimeType} ${r.width}x${r.height}');
            }
          }
        }
        expect(menores, isEmpty, reason: '$donde: ${menores.join(', ')}');
      }

      revisar('pantalla');
      await tester.tap(find.byKey(const ValueKey('agregar-producto')));
      await tester.pumpAndSettle();
      revisar('hoja de agregar');
      await _cerrarHoja(tester);
      await tester.tap(find.byKey(const ValueKey('fijar-monto')));
      await tester.pumpAndSettle();
      revisar('hoja del monto');
    });
  });

  group('monto por persona y umbral «Ya casi» en la pantalla', () {
    /// Hogar $1,500.00 y monto propio de Ana de $500.00; Ana agregó leche
    /// (\$57.00) y Luis jitomate (\$24.00).
    Future<EntornoPresupuesto> conMontos() async {
      final e = EntornoPresupuesto();
      final ana = e.servicio();
      await ana.fijarMonto(lunes7, 150000);
      await ana.fijarMonto(lunes7, 50000, personaId: personaAna);
      await ana.agregar(
        nombre: 'Leche',
        cantidadMilesimas: 2000,
        precioUnitarioCentavos: 2850,
      );
      final luis = e.servicio(rol: Rol.coadministrador, persona: personaLuis);
      await luis.agregar(
        nombre: 'Jitomate',
        cantidadMilesimas: 1000,
        precioUnitarioCentavos: 2400,
      );
      return e;
    }

    testWidgets('el dueño elige entre «Del hogar» y «Mío»: el monto propio '
        'solo resta lo que agregó él', (tester) async {
      final e = await conMontos();
      await _montar(tester, const PantallaPresupuesto(), e);
      expect(find.byKey(const ValueKey('ambito-hogar')), findsOneWidget);
      expect(find.byKey(const ValueKey('ambito-$personaAna')), findsOneWidget);
      expect(
        find.text('Quedan \$1,419.00 de \$1,500.00 esta semana'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('ambito-$personaAna')));
      await tester.pumpAndSettle();
      expect(find.text('MI MONTO'), findsOneWidget);
      expect(find.byKey(const ValueKey('nota-monto-persona')), findsOneWidget);
      expect(
        find.text('Quedan \$443.00 de \$500.00 esta semana'),
        findsOneWidget,
      );
      // Lo de Luis no aparece en la vista propia, ni el cierre del hogar.
      expect(find.text('Leche'), findsWidgets);
      expect(find.text('Jitomate'), findsNothing);
      expect(find.byKey(const ValueKey('cierre-compra')), findsNothing);
      // Y se vuelve al hogar.
      await tester.tap(find.byKey(const ValueKey('ambito-hogar')));
      await tester.pumpAndSettle();
      expect(find.text('Jitomate'), findsWidgets);
    });

    testWidgets('fijar el monto propio con su umbral: queda aparte del del '
        'hogar', (tester) async {
      final e = EntornoPresupuesto();
      await e.servicio().fijarMonto(lunes7, 150000);
      await _montar(tester, const PantallaPresupuesto(), e);
      await tester.tap(find.byKey(const ValueKey('ambito-$personaAna')));
      await tester.pumpAndSettle();
      expect(find.text('Sin monto todavía'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('fijar-monto')));
      await tester.pumpAndSettle();
      expect(find.text('Mi monto semanal de comida'), findsOneWidget);
      await _escribir(tester, 'campo-monto', '500');
      await _escribir(tester, 'campo-umbral', '20');
      await tester.tap(find.byKey(const ValueKey('guardar-monto')));
      await tester.pumpAndSettle();
      final propios = await e.repo.montos(personaId: personaAna);
      expect(propios.single.centavos, 50000);
      expect(propios.single.umbralCercaPuntosBase, 2000);
      final hogar = await e.repo.montos();
      expect(hogar.single.centavos, 150000);
      expect(hogar.single.umbralCercaPuntosBase, 1000);
      expect(find.textContaining('queda el 20 %'), findsOneWidget);
      // Quitarlo no toca el del hogar.
      await tester.tap(find.byKey(const ValueKey('fijar-monto')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('quitar-monto')));
      await tester.pumpAndSettle();
      expect(await e.repo.montos(personaId: personaAna), isEmpty);
      expect((await e.repo.montos()).single.centavos, 150000);
    });

    testWidgets('el umbral del hogar se edita (10 % por omisión) y vale en el '
        'indicador', (tester) async {
      final e = EntornoPresupuesto();
      final s = e.servicio();
      await s.fijarMonto(lunes7, 10000);
      await s.agregar(
        nombre: 'Despensa',
        cantidadMilesimas: 1000,
        precioUnitarioCentavos: 8500,
      );
      await _montar(tester, const PantallaPresupuesto(), e);
      expect(find.text('Cabe'), findsOneWidget);
      expect(find.textContaining('queda el 10 %'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('fijar-monto')));
      await tester.pumpAndSettle();
      final campo = tester.widget<TextField>(
        find.byKey(const ValueKey('campo-umbral')),
      );
      expect(campo.controller!.text, '10');
      // Un valor fuera de 0 a 50 % se explica y no guarda nada.
      await _escribir(tester, 'campo-umbral', '80');
      await tester.tap(find.byKey(const ValueKey('guardar-monto')));
      await tester.pumpAndSettle();
      expect(find.textContaining('0 % a 50 %'), findsOneWidget);
      expect((await e.repo.montos()).single.umbralCercaPuntosBase, 1000);
      await _escribir(tester, 'campo-umbral', '20');
      await tester.tap(find.byKey(const ValueKey('guardar-monto')));
      await tester.pumpAndSettle();
      expect(find.text('Ya casi'), findsOneWidget);
      expect(find.text('Cabe'), findsNothing);
      expect(find.textContaining('queda el 20 %'), findsOneWidget);
    });

    testWidgets('la cuenta maestra lee el monto de cada persona, sin poder '
        'fijarlo', (tester) async {
      final e = await conMontos();
      await _montar(
        tester,
        const PantallaPresupuesto(),
        e,
        rol: Rol.coadministrador,
        maestra: true,
        persona: 'persona-mae',
      );
      expect(find.byKey(const ValueKey('ambito-hogar')), findsOneWidget);
      expect(find.text('Ana'), findsOneWidget);
      expect(find.byKey(const ValueKey('fijar-monto')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('ambito-$personaAna')));
      await tester.pumpAndSettle();
      expect(find.text('MONTO DE ANA'), findsOneWidget);
      expect(
        find.text('Quedan \$443.00 de \$500.00 esta semana'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('fijar-monto')), findsNothing);
      expect(find.byKey(const ValueKey('agregar-producto')), findsNothing);
    });

    testWidgets('el familiar con Papá conectado solo ve el indicador: sin '
        'selector, sin cifras, sin monto de personas', (tester) async {
      final e = await conMontos();
      await _montar(
        tester,
        const PantallaPresupuesto(),
        e,
        rol: Rol.familiar,
        papa: true,
        persona: personaLuis,
      );
      expect(find.text('Cabe'), findsOneWidget);
      expect(find.textContaining('Quedan'), findsNothing);
      expect(find.byKey(const ValueKey('ambito-hogar')), findsNothing);
      expect(find.byKey(const ValueKey('ambito-$personaAna')), findsNothing);
      expect(find.byKey(const ValueKey('fijar-monto')), findsNothing);
      expect(find.textContaining('queda el'), findsNothing);
      expect(find.byKey(const ValueKey('campo-umbral')), findsNothing);
    });

    testWidgets('Casa/tablet y cuidadora no tienen la pantalla', (tester) async {
      final e = await conMontos();
      for (final rol in [Rol.casa, Rol.cuidador]) {
        await _montar(
          tester,
          const PantallaPresupuesto(),
          e,
          rol: rol,
          persona: personaLuis,
        );
        expect(find.byKey(const ValueKey('ambito-hogar')), findsNothing);
        expect(find.byKey(const ValueKey('fijar-monto')), findsNothing);
        expect(find.textContaining('Quedan'), findsNothing);
      }
    });

    testWidgets('objetivos de 48 dp o más en el selector de monto',
        (tester) async {
      final e = await conMontos();
      await _montar(tester, const PantallaPresupuesto(), e);
      for (final chip in find.byType(ChoiceChip).evaluate()) {
        final r = tester.getSize(find.byElementPredicate((x) => x == chip));
        expect(r.height, greaterThanOrEqualTo(47.9));
      }
      expect(find.byType(ChoiceChip), findsNWidgets(2));
    });
  });

  group('libro de la casa en el cierre de la compra', () {
    Future<EntornoPresupuesto> conCompra({
      bool guardado = true,
      List<LibroCasaAlimentacion>? compartidos,
    }) async {
      final e = EntornoPresupuesto(
        libro: guardado ? libroGastosCasa : null,
        compartidos: compartidos,
      );
      final ids = await e.sembrar(e.servicio());
      await e.servicio().marcarComprado(ids['Leche']!);
      return e;
    }

    Future<void> abrirCierre(WidgetTester tester) async {
      await _ver(tester, 'registrar-en-finanzas');
      await tester.tap(find.byKey(const ValueKey('registrar-en-finanzas')));
      await tester.pumpAndSettle();
    }

    testWidgets('con un único libro compartido se usa solo y queda guardado',
        (tester) async {
      final e = await conCompra(guardado: false, compartidos: const [libroGastosCasa]);
      await _montar(tester, const PantallaPresupuesto(), e);
      await abrirCierre(tester);
      expect(find.byKey(const ValueKey('libro-de-la-casa')), findsNothing);
      expect(find.byKey(const ValueKey('nota-libro-unico')), findsOneWidget);
      expect(find.textContaining('«Gastos de la casa»'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('confirmar-registro')));
      await tester.pumpAndSettle();
      expect(e.repo.movimientos, hasLength(1));
      expect(e.repo.libros.libroElegido!.id, 'libro-casa');
      expect(find.text('Compra registrada en Finanzas.'), findsOneWidget);
    });

    testWidgets('con varios libros se pregunta, se registra en el elegido y '
        'queda guardado', (tester) async {
      final e = await conCompra(
        guardado: false,
        compartidos: const [libroGastosCasa, libroViaje],
      );
      await _montar(tester, const PantallaPresupuesto(), e);
      await abrirCierre(tester);
      expect(find.byKey(const ValueKey('libro-de-la-casa')), findsOneWidget);
      // Hasta elegir el libro no se pide la cuenta ni se puede registrar.
      expect(find.byKey(const ValueKey('cuenta-de-pago')), findsNothing);
      expect(find.byKey(const ValueKey('confirmar-registro')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('libro-de-la-casa')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Viaje').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('cuenta-de-pago')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('confirmar-registro')));
      await tester.pumpAndSettle();
      expect(e.repo.movimientos, hasLength(1));
      expect(e.repo.libros.libroElegido!.id, 'libro-viaje');
      expect(e.repo.libros.guardados, 1);
    });

    testWidgets('con el libro ya guardado no pregunta nada', (tester) async {
      final e = await conCompra();
      await _montar(tester, const PantallaPresupuesto(), e);
      await abrirCierre(tester);
      expect(find.byKey(const ValueKey('libro-de-la-casa')), findsNothing);
      expect(find.byKey(const ValueKey('nota-libro-unico')), findsNothing);
      expect(find.byKey(const ValueKey('confirmar-registro')), findsOneWidget);
    });

    testWidgets('la pareja, sin libro guardado, también lo deja guardado '
        '(ali_fijar_libro_casa) al cerrar', (tester) async {
      final e = await conCompra(guardado: false, compartidos: const [libroGastosCasa]);
      await _montar(
        tester,
        const PantallaPresupuesto(),
        e,
        rol: Rol.coadministrador,
        persona: personaLuis,
      );
      await abrirCierre(tester);
      expect(find.textContaining('Solo el dueño'), findsNothing);
      expect(find.byKey(const ValueKey('nota-libro-unico')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('confirmar-registro')));
      await tester.pumpAndSettle();
      expect(e.repo.movimientos, hasLength(1));
      expect(e.repo.libros.libroElegido!.id, 'libro-casa');
      expect(e.repo.libros.guardados, 1);
    });

    for (final (rol, nombre) in [
      (Rol.dueno, 'el dueño'),
      (Rol.coadministrador, 'la pareja'),
    ]) {
      testWidgets('AL007 con $nombre: el servidor no tiene libro; se muestra '
          'el selector, se guarda la elección y se cierra con el mismo '
          'movimiento', (tester) async {
        final e = await conCompra(compartidos: const [libroGastosCasa, libroViaje]);
        await _montar(
          tester,
          const PantallaPresupuesto(),
          e,
          rol: rol,
          persona: rol == Rol.dueno ? personaAna : personaLuis,
        );
        await abrirCierre(tester);
        expect(find.byKey(const ValueKey('libro-de-la-casa')), findsNothing);
        e.repo.pedirLibroEnElProximoCierre = true;
        await tester.tap(find.byKey(const ValueKey('confirmar-registro')));
        await tester.pumpAndSettle();
        // El cierre no se hizo y ahora pide el libro.
        expect(e.repo.movimientos, isEmpty);
        expect(
          find.byKey(const ValueKey('aviso-libro-sin-elegir')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('libro-de-la-casa')), findsOneWidget);
        expect(find.byKey(const ValueKey('confirmar-registro')), findsNothing);
        expect(find.textContaining('AL007'), findsNothing);
        await tester.tap(find.byKey(const ValueKey('libro-de-la-casa')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Gastos de la casa').last);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('confirmar-registro')));
        await tester.pumpAndSettle();
        expect(e.repo.movimientos, hasLength(1));
        expect(e.repo.movimientos.single.id, e.repo.cierresPedidos.single);
        expect(e.repo.libros.libroElegido!.id, 'libro-casa');
        expect(e.repo.libros.guardados, 1);
        expect(find.text('Compra registrada en Finanzas.'), findsOneWidget);
      });
    }

    final estilos = {
      'Futurista': estiloFuturista,
      'Glass': estiloGlass,
      'Bento': estiloBento,
      'Sport': estiloSport,
    };
    for (final entrada in estilos.entries) {
      for (final brillo in Brightness.values) {
        testWidgets('360 dp con letra 2.0, ${entrada.key} de '
            '${brillo == Brightness.dark ? 'noche' : 'día'}: monto por '
            'persona, umbral y cierre con varios libros sin desbordes',
            (tester) async {
          final e = EntornoPresupuesto(
            hoy: momentoNoche,
            libro: null,
            compartidos: const [
              LibroCasaAlimentacion(
                id: 'libro-casa',
                nombre: 'Gastos de la casa del barrio con un nombre muy largo',
              ),
              libroViaje,
            ],
          );
          final s = e.servicio();
          final lunes = dom.lunesDe(momentoNoche);
          await s.fijarMonto(lunes, 150000);
          await s.fijarMonto(
            lunes,
            50000,
            personaId: personaAna,
            umbralCercaPuntosBase: 2500,
          );
          final id = (await s.agregar(
            nombre: 'Pechuga de pollo deshuesada y sin piel, de la carnicería',
            cantidadMilesimas: 1250,
            precioUnitarioCentavos: 8990,
          )).id;
          await s.marcarComprado(id);
          fijarVentana(tester, const Size(360, 800));
          fijarEscalaDeLetra(tester, 2.0);
          final desbordes = await recolectarDesbordes(() async {
            await montarConEstilo(
              tester,
              const PantallaPresupuesto(),
              estilo: entrada.value,
              brillo: brillo,
              overrides: [
                ..._base(e, Rol.dueno),
                montosVisiblesProvider.overrideWith(_Visibles.new),
              ],
            );
            await tester.pumpAndSettle();
            // El selector de monto y la vista propia.
            await _ver(tester, 'ambito-$personaAna');
            await tester.tap(find.byKey(const ValueKey('ambito-$personaAna')));
            await tester.pumpAndSettle();
            // La hoja del monto con el umbral.
            await _ver(tester, 'fijar-monto');
            await tester.tap(find.byKey(const ValueKey('fijar-monto')));
            await tester.pumpAndSettle();
            await _escribir(tester, 'campo-umbral', '80');
            await tester.ensureVisible(
              find.byKey(const ValueKey('guardar-monto')),
            );
            await tester.pumpAndSettle();
            await tester.tap(find.byKey(const ValueKey('guardar-monto')));
            await tester.pumpAndSettle();
            expect(find.byKey(const ValueKey('error-hoja')), findsOneWidget);
            await _cerrarHoja(tester);
            // Se sube hasta el selector.
            await tester.drag(
              find.byType(Scrollable).first,
              const Offset(0, 3000),
            );
            await tester.pumpAndSettle();
            await tester.tap(find.byKey(const ValueKey('ambito-hogar')));
            await tester.pumpAndSettle();
            // El cierre con varios libros: elegir y ver la cuenta de pago.
            await _ver(tester, 'registrar-en-finanzas');
            await tester.tap(find.byKey(const ValueKey('registrar-en-finanzas')));
            await tester.pumpAndSettle();
            await tester.ensureVisible(
              find.byKey(const ValueKey('libro-de-la-casa')),
            );
            await tester.pumpAndSettle();
            await tester.tap(find.byKey(const ValueKey('libro-de-la-casa')));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Viaje').last);
            await tester.pumpAndSettle();
            await tester.ensureVisible(
              find.byKey(const ValueKey('confirmar-registro')),
            );
            await tester.pumpAndSettle();
            await _cerrarHoja(tester);
          });
          expect(
            desbordes,
            isEmpty,
            reason: desbordes.join('\n'),
          );
        });

        testWidgets('360 dp con letra 2.0, ${entrada.key} de '
            '${brillo == Brightness.dark ? 'noche' : 'día'}: el selector de '
            'libro tras AL007 sin desbordes', (tester) async {
          final e = EntornoPresupuesto(
            hoy: momentoNoche,
            compartidos: const [
              LibroCasaAlimentacion(
                id: 'libro-casa',
                nombre: 'Gastos de la casa del barrio con un nombre muy largo',
              ),
              libroViaje,
            ],
          );
          final s = e.servicio();
          await s.fijarMonto(dom.lunesDe(momentoNoche), 150000);
          final id = (await s.agregar(
            nombre: 'Pechuga de pollo deshuesada y sin piel, de la carnicería',
            cantidadMilesimas: 1250,
            precioUnitarioCentavos: 8990,
          )).id;
          await s.marcarComprado(id);
          e.repo.pedirLibroEnElProximoCierre = true;
          fijarVentana(tester, const Size(360, 800));
          fijarEscalaDeLetra(tester, 2.0);
          final desbordes = await recolectarDesbordes(() async {
            await montarConEstilo(
              tester,
              const PantallaPresupuesto(),
              estilo: entrada.value,
              brillo: brillo,
              overrides: [
                ..._base(e, Rol.coadministrador, persona: personaLuis),
                montosVisiblesProvider.overrideWith(_Visibles.new),
              ],
            );
            await tester.pumpAndSettle();
            await _ver(tester, 'registrar-en-finanzas');
            await tester.tap(find.byKey(const ValueKey('registrar-en-finanzas')));
            await tester.pumpAndSettle();
            await tester.ensureVisible(
              find.byKey(const ValueKey('confirmar-registro')),
            );
            await tester.pumpAndSettle();
            await tester.tap(find.byKey(const ValueKey('confirmar-registro')));
            await tester.pumpAndSettle();
            // El aviso y el selector (el servidor no tenía libro).
            expect(
              find.byKey(const ValueKey('aviso-libro-sin-elegir')),
              findsOneWidget,
            );
            await tester.ensureVisible(
              find.byKey(const ValueKey('libro-de-la-casa')),
            );
            await tester.pumpAndSettle();
            await tester.tap(find.byKey(const ValueKey('libro-de-la-casa')));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Viaje').last);
            await tester.pumpAndSettle();
            await tester.ensureVisible(
              find.byKey(const ValueKey('confirmar-registro')),
            );
            await tester.pumpAndSettle();
            await _cerrarHoja(tester);
          });
          expect(
            desbordes,
            isEmpty,
            reason: desbordes.join('\n'),
          );
        });
      }
    }
  });
}
