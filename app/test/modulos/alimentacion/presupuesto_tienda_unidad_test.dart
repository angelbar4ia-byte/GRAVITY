// Tienda y unidad opcionales en la lista de compras simple y en «Precios de lo
// que compras» (orden del dueño, 11/dic/2026; especificación, sección 19):
// los campos en «Agregar a la lista» y en «Marcar comprado», las sugerencias
// de tiendas ya usadas, editar y quitar, la comparación por tienda y «por kilo»,
// rol por rol y 360 dp con letra 2.0 en los cuatro estilos. Datos inventados.
import 'package:alimentacion_dominio/alimentacion_dominio.dart' as dom;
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

/// Baja hasta que [f] esté construido y a la vista (la lista es perezosa).
Future<void> _ver(WidgetTester tester, Finder f) async {
  if (f.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      f,
      300,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
}

Future<void> _elegirUnidad(
  WidgetTester tester,
  String llave,
  String nombre,
) async {
  await tester.ensureVisible(find.byKey(ValueKey(llave)));
  await tester.tap(find.byKey(ValueKey(llave)));
  await tester.pumpAndSettle();
  await tester.tap(find.text(nombre).last);
  await tester.pumpAndSettle();
}

Future<EntornoPresupuesto> _conFrijol({
  String? tienda,
  dom.UnidadCompra? unidad,
}) async {
  final e = EntornoPresupuesto();
  await e.servicio().agregar(
    nombre: 'Frijol',
    cantidadMilesimas: 1000,
    precioUnitarioCentavos: 3800,
    comercio: tienda,
    unidad: unidad,
  );
  return e;
}

/// Agrega y marca comprado un producto con su tienda y unidad.
Future<void> _comprar(
  EntornoPresupuesto e,
  String nombre,
  int precio,
  DateTime cuando,
  String? tienda,
  dom.UnidadCompra? unidad, {
  int milesimas = 1000,
}) async {
  final s = e.servicio();
  e.ahora = cuando;
  final i = await s.agregar(
    nombre: nombre,
    cantidadMilesimas: milesimas,
    precioUnitarioCentavos: precio,
  );
  await s.marcarComprado(
    i.id,
    comercio: tienda,
    unidad: unidad,
    cantidadMilesimas: milesimas,
  );
}

/// Compras de frijol en dos tiendas, una pesada en gramos: 4 centavos el gramo
/// son \$40.00 el kilo.
Future<EntornoPresupuesto> _conComparacion() async {
  final e = EntornoPresupuesto();
  Future<void> comprar(
    String nombre,
    int precio,
    DateTime cuando,
    String? tienda,
    dom.UnidadCompra? unidad, {
    int milesimas = 1000,
  }) => _comprar(e, nombre, precio, cuando, tienda, unidad, milesimas: milesimas);

  await comprar('Frijol', 4200, DateTime(2026, 11, 20, 10), 'Bodega', dom.UnidadCompra.kg);
  await comprar('frijol', 4, DateTime(2026, 12, 1, 10), 'Mercado', dom.UnidadCompra.g,
      milesimas: 500000);
  await comprar('Frijol', 3900, DateTime(2026, 12, 5, 10), 'bodega', dom.UnidadCompra.kg);
  await comprar('Huevo', 300, DateTime(2026, 12, 2, 10), null, dom.UnidadCompra.pieza);
  await comprar('Huevo', 4200, DateTime(2026, 12, 3, 10), null, dom.UnidadCompra.docena);
  await comprar('Pan', 1500, DateTime(2026, 12, 4, 10), null, null);
  e.ahora = DateTime(2026, 12, 9, 10);
  return e;
}

/// Cilantro «por manojo» en tres tiendas (Sol con una oferta vieja), y bolsa y
/// rollo aparte. Datos inventados.
Future<EntornoPresupuesto> _conVariasTiendas() async {
  final e = EntornoPresupuesto();
  const m = dom.UnidadCompra.manojo;
  await _comprar(e, 'Cilantro', 300, DateTime(2026, 11, 20, 10), 'Sol', m);
  await _comprar(e, 'Cilantro', 800, DateTime(2026, 12, 8, 10), 'Sol', m);
  await _comprar(e, 'Cilantro', 600, DateTime(2026, 12, 3, 10), 'Luna', m);
  await _comprar(e, 'Cilantro', 900, DateTime(2026, 12, 4, 10), 'Mar', m);
  await _comprar(e, 'Cilantro', 1500, DateTime(2026, 12, 5, 10), 'Sol',
      dom.UnidadCompra.bolsa);
  await _comprar(e, 'Cilantro', 2500, DateTime(2026, 12, 6, 10), 'Sol',
      dom.UnidadCompra.rollo);
  e.ahora = DateTime(2026, 12, 9, 10);
  return e;
}

void main() {
  group('Marcar comprado', () {
    testWidgets('tienda y unidad junto al precio y la cantidad: se guardan',
        (tester) async {
      final e = await _conFrijol();
      await _montar(tester, const PantallaPresupuesto(), e);
      final id = (await e.repo.items()).single.id;
      await tester.tap(find.byKey(ValueKey('renglon-$id')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('marcar-cantidad')), findsOneWidget);
      expect(find.byKey(const ValueKey('marcar-precio')), findsOneWidget);
      expect(find.byKey(const ValueKey('marcar-tienda')), findsOneWidget);
      expect(find.byKey(const ValueKey('marcar-unidad')), findsOneWidget);
      await _escribir(tester, 'marcar-precio', '40');
      await _escribir(tester, 'marcar-tienda', '  Súper   Norte ');
      await _elegirUnidad(tester, 'marcar-unidad', 'Kilo (kg)');
      await tester.ensureVisible(find.byKey(const ValueKey('confirmar-comprado')));
      await tester.tap(find.byKey(const ValueKey('confirmar-comprado')));
      await tester.pumpAndSettle();
      final i = (await e.repo.items()).single;
      expect(i.comprado, isTrue);
      expect(i.comercio, 'Súper Norte');
      expect(i.unidad, dom.UnidadCompra.kg);
      expect(i.precioUnitarioCentavos, 4000);
      expect(e.repo.movimientos, isEmpty);
    });

    testWidgets('el selector ofrece las trece unidades y manojo, bolsa y rollo '
        'se guardan', (tester) async {
      final e = await _conFrijol();
      await _montar(tester, const PantallaPresupuesto(), e);
      final id = (await e.repo.items()).single.id;
      await tester.tap(find.byKey(ValueKey('renglon-$id')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('marcar-unidad')));
      await tester.tap(find.byKey(const ValueKey('marcar-unidad')));
      await tester.pumpAndSettle();
      for (final u in dom.UnidadCompra.values) {
        expect(find.text(u.nombre), findsWidgets, reason: u.codigo);
      }
      expect(dom.UnidadCompra.values, hasLength(13));
      expect(find.text('Manojo'), findsWidgets);
      expect(find.text('Bolsa'), findsWidgets);
      expect(find.text('Rollo'), findsWidgets);
      await tester.tap(find.text('Manojo').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('confirmar-comprado')));
      await tester.tap(find.byKey(const ValueKey('confirmar-comprado')));
      await tester.pumpAndSettle();
      expect((await e.repo.items()).single.unidad, dom.UnidadCompra.manojo);
    });

    testWidgets('sin llenar nada: se manda null (nunca vacío)', (tester) async {
      final e = await _conFrijol();
      await _montar(tester, const PantallaPresupuesto(), e);
      final id = (await e.repo.items()).single.id;
      await tester.tap(find.byKey(ValueKey('renglon-$id')));
      await tester.pumpAndSettle();
      await _escribir(tester, 'marcar-tienda', '   ');
      await tester.ensureVisible(find.byKey(const ValueKey('confirmar-comprado')));
      await tester.tap(find.byKey(const ValueKey('confirmar-comprado')));
      await tester.pumpAndSettle();
      final i = (await e.repo.items()).single;
      expect(i.comprado, isTrue);
      expect(i.comercio, isNull);
      expect(i.unidad, isNull);
    });

    testWidgets('lo planeado sale puesto y se puede quitar al comprar', (
      tester,
    ) async {
      final e = await _conFrijol(tienda: 'Bodega', unidad: dom.UnidadCompra.kg);
      await _montar(tester, const PantallaPresupuesto(), e);
      final id = (await e.repo.items()).single.id;
      expect(find.byKey(ValueKey('tienda-$id')), findsOneWidget);
      expect(find.text('Tienda: Bodega'), findsOneWidget);
      expect(find.textContaining('1 kg × \$38.00'), findsOneWidget);
      await tester.tap(find.byKey(ValueKey('renglon-$id')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byKey(const ValueKey('marcar-tienda'))).controller!.text,
        'Bodega',
      );
      await _escribir(tester, 'marcar-tienda', '');
      await _elegirUnidad(tester, 'marcar-unidad', 'Sin unidad');
      await tester.ensureVisible(find.byKey(const ValueKey('confirmar-comprado')));
      await tester.tap(find.byKey(const ValueKey('confirmar-comprado')));
      await tester.pumpAndSettle();
      final i = (await e.repo.items()).single;
      expect(i.comprado, isTrue);
      expect(i.comercio, isNull);
      expect(i.unidad, isNull);
    });

    testWidgets('sugiere las tiendas ya usadas, normalizadas, y «bodega» se '
        'guarda como «Bodega»', (tester) async {
      final e = EntornoPresupuesto();
      final s = e.servicio();
      for (final t in ['Bodega', 'bodega ', 'Mercado Sol']) {
        await s.agregar(
          nombre: 'Algo $t',
          cantidadMilesimas: 1000,
          comercio: t,
        );
      }
      await s.agregar(nombre: 'Frijol', cantidadMilesimas: 1000);
      await _montar(tester, const PantallaPresupuesto(), e);
      final id = (await e.repo.items()).singleWhere((i) => i.nombre == 'Frijol').id;
      await tester.ensureVisible(find.byKey(ValueKey('renglon-$id')));
      await tester.tap(find.byKey(ValueKey('renglon-$id')));
      await tester.pumpAndSettle();
      // Una sola «Bodega» (no «bodega» aparte) y «Mercado Sol».
      expect(find.byKey(const ValueKey('tienda-sugerida-bodega')), findsOneWidget);
      expect(find.byKey(const ValueKey('tienda-sugerida-mercado sol')), findsOneWidget);
      // Escribir filtra las sugerencias.
      await _escribir(tester, 'marcar-tienda', 'merc');
      expect(find.byKey(const ValueKey('tienda-sugerida-bodega')), findsNothing);
      // Tocar una sugerencia la pone.
      await tester.tap(find.byKey(const ValueKey('tienda-sugerida-mercado sol')));
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byKey(const ValueKey('marcar-tienda'))).controller!.text,
        'Mercado Sol',
      );
      // Y escribir «BODEGA» a mano se guarda con la escritura ya usada.
      await _escribir(tester, 'marcar-tienda', 'BODEGA');
      await tester.ensureVisible(find.byKey(const ValueKey('confirmar-comprado')));
      await tester.tap(find.byKey(const ValueKey('confirmar-comprado')));
      await tester.pumpAndSettle();
      final f = (await e.repo.items()).singleWhere((i) => i.nombre == 'Frijol');
      expect(f.comercio.toString().toLowerCase(), 'bodega');
      expect(
        (await e.repo.items()).where((i) => i.comercio == 'BODEGA'),
        isEmpty,
        reason: 'se reutiliza la escritura ya usada',
      );
    });

    testWidgets('una tienda de más de 60 caracteres no cabe en el campo', (
      tester,
    ) async {
      final e = await _conFrijol();
      await _montar(tester, const PantallaPresupuesto(), e);
      final id = (await e.repo.items()).single.id;
      await tester.tap(find.byKey(ValueKey('renglon-$id')));
      await tester.pumpAndSettle();
      await _escribir(tester, 'marcar-tienda', 'T' * 80);
      expect(
        tester.widget<TextField>(find.byKey(const ValueKey('marcar-tienda'))).controller!.text.length,
        60,
      );
    });
  });

  group('Agregar a la lista y editar', () {
    testWidgets('agregar con tienda y unidad opcionales', (tester) async {
      final e = EntornoPresupuesto();
      await _montar(tester, const PantallaPresupuesto(), e);
      await tester.tap(find.byKey(const ValueKey('agregar-producto')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('campo-tienda')), findsOneWidget);
      expect(find.byKey(const ValueKey('campo-unidad')), findsOneWidget);
      await _escribir(tester, 'campo-nombre', 'Aceite');
      await _escribir(tester, 'campo-tienda', 'Mercado');
      await _elegirUnidad(tester, 'campo-unidad', 'Litro (l)');
      await tester.ensureVisible(find.byKey(const ValueKey('guardar-producto')));
      await tester.tap(find.byKey(const ValueKey('guardar-producto')));
      await tester.pumpAndSettle();
      final i = (await e.repo.items()).single;
      expect(i.comercio, 'Mercado');
      expect(i.unidad, dom.UnidadCompra.l);
    });

    testWidgets('agregar sin tienda ni unidad: como siempre, sin estorbar', (
      tester,
    ) async {
      final e = EntornoPresupuesto();
      await _montar(tester, const PantallaPresupuesto(), e);
      await tester.tap(find.byKey(const ValueKey('agregar-producto')));
      await tester.pumpAndSettle();
      await _escribir(tester, 'campo-nombre', 'Sal');
      await tester.ensureVisible(find.byKey(const ValueKey('guardar-producto')));
      await tester.tap(find.byKey(const ValueKey('guardar-producto')));
      await tester.pumpAndSettle();
      final i = (await e.repo.items()).single;
      expect(i.comercio, isNull);
      expect(i.unidad, isNull);
    });

    testWidgets('editar cambia y quita la tienda y la unidad', (tester) async {
      final e = await _conFrijol(tienda: 'Bodega', unidad: dom.UnidadCompra.kg);
      await _montar(tester, const PantallaPresupuesto(), e);
      final id = (await e.repo.items()).single.id;
      await tester.tap(find.byKey(ValueKey('menu-$id')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byKey(const ValueKey('campo-tienda'))).controller!.text,
        'Bodega',
      );
      await _escribir(tester, 'campo-tienda', 'Mercado');
      await tester.ensureVisible(find.byKey(const ValueKey('guardar-producto')));
      await tester.tap(find.byKey(const ValueKey('guardar-producto')));
      await tester.pumpAndSettle();
      expect((await e.repo.items()).single.comercio, 'Mercado');
      expect((await e.repo.items()).single.unidad, dom.UnidadCompra.kg);

      await tester.tap(find.byKey(ValueKey('menu-$id')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();
      await _escribir(tester, 'campo-tienda', '');
      await _elegirUnidad(tester, 'campo-unidad', 'Sin unidad');
      await tester.ensureVisible(find.byKey(const ValueKey('guardar-producto')));
      await tester.tap(find.byKey(const ValueKey('guardar-producto')));
      await tester.pumpAndSettle();
      expect((await e.repo.items()).single.comercio, isNull);
      expect((await e.repo.items()).single.unidad, isNull);
    });
  });

  group('Precios de lo que compras', () {
    testWidgets('compara entre tiendas y «por kilo»; la más barata a la vista', (
      tester,
    ) async {
      final e = await _conComparacion();
      await _montar(tester, const PantallaPreciosProductos(), e);
      await tester.tap(find.byKey(const ValueKey('precios-frijol')));
      await tester.pumpAndSettle();
      expect(find.text('Por kilo'), findsOneWidget);
      // «Bodega» y «bodega» son una sola tienda.
      expect(find.byKey(const ValueKey('tienda-frijol-porKilo--bodega')), findsOneWidget);
      expect(find.byKey(const ValueKey('tienda-frijol-porKilo--mercado')), findsOneWidget);
      // La más barata es la de menor ÚLTIMO precio: Bodega $39.00 (5/dic)
      // frente a Mercado $40.00 (1/dic), aunque Bodega promedia más alto.
      expect(find.textContaining('Bodega (la más barata)'), findsOneWidget);
      expect(find.textContaining('Mercado (la más barata)'), findsNothing);
      expect(find.textContaining('Último \$39.00 por kilo · 05/12/2026'), findsOneWidget);
      expect(find.textContaining('Visto de \$39.00 a \$42.00 por kilo · 2 compras'), findsOneWidget);
      expect(find.textContaining('Último \$40.00 por kilo · 01/12/2026'), findsOneWidget);
      expect(find.text('1 compra'), findsOneWidget);
      expect(find.textContaining('promedio \$40.50'), findsNothing);
      // Se ordenan de menor a mayor último precio.
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('tienda-frijol-porKilo--bodega'))).dy,
        lessThan(
          tester.getTopLeft(find.byKey(const ValueKey('tienda-frijol-porKilo--mercado'))).dy,
        ),
      );
      expect(
        find.textContaining('comprar en Bodega cuesta \$1.00 por kilo menos'),
        findsOneWidget,
      );
      // La compra en gramos se ve con su equivalente por kilo.
      expect(find.textContaining('(= \$40.00 por kilo)'), findsOneWidget);
      expect(find.textContaining('500 g'), findsOneWidget);
    });

    testWidgets('varias tiendas: todas con su último precio, fecha, mínimo y '
        'máximo; ninguna inventada', (tester) async {
      final e = await _conVariasTiendas();
      await _montar(tester, const PantallaPreciosProductos(), e);
      await tester.tap(find.byKey(const ValueKey('precios-cilantro')));
      await tester.pumpAndSettle();
      expect(find.text('Por manojo (no se convierte a otras unidades)'),
          findsOneWidget);
      final llaves = ['Sol', 'Luna', 'Mar'];
      final ys = [
        for (final t in llaves)
          tester
              .getTopLeft(find.byKey(
                ValueKey('tienda-cilantro-mismaUnidad-manojo-${t.toLowerCase()}'),
              ))
              .dy,
      ];
      // Luna \$6.00 < Sol \$8.00 < Mar \$9.00 (último precio).
      expect(ys[1], lessThan(ys[0]));
      expect(ys[0], lessThan(ys[2]));
      expect(find.textContaining('Luna (la más barata)'), findsOneWidget);
      expect(find.textContaining('Último \$6.00 por manojo · 03/12/2026'),
          findsOneWidget);
      // Sol tuvo una oferta de \$3.00 y hoy cuesta \$8.00: se nota.
      expect(find.textContaining('Visto de \$3.00 a \$8.00 por manojo · 2 compras'),
          findsOneWidget);
      expect(find.textContaining('Último \$8.00 por manojo · 08/12/2026'),
          findsOneWidget);
      expect(find.textContaining('Último \$9.00 por manojo · 04/12/2026'),
          findsOneWidget);
      expect(find.textContaining('cuesta \$3.00 por manojo menos'),
          findsOneWidget);
      // Una tienda sin compras con precio no aparece.
      expect(find.textContaining('Fantasma'), findsNothing);
      // Bolsa y rollo van aparte, sin convertirse.
      expect(find.textContaining('Por bolsa'), findsOneWidget);
      expect(find.textContaining('Por rollo'), findsOneWidget);
    });

    testWidgets('cada tienda se lee como un solo elemento, con la tienda, el '
        'último precio y el rango', (tester) async {
      final handle = tester.ensureSemantics();
      final e = await _conVariasTiendas();
      await _montar(tester, const PantallaPreciosProductos(), e);
      await tester.tap(find.byKey(const ValueKey('precios-cilantro')));
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel(
          RegExp(r'Sol\. Último \$8\.00 por manojo · 08/12/2026\. '
              r'Visto de \$3\.00 a \$8\.00 por manojo · 2 compras\.'),
        ),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('con los montos ocultos no sale ninguna cifra de las tiendas '
        'y se lee «monto oculto»', (tester) async {
      final handle = tester.ensureSemantics();
      final e = await _conVariasTiendas();
      fijarVentana(tester, const Size(400, 2400));
      await montar(
        tester,
        const PantallaPreciosProductos(),
        momento: _momento,
        overrides: _base(e, Rol.dueno),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('precios-cilantro')));
      await tester.pumpAndSettle();
      expect(find.textContaining('\$6.00'), findsNothing);
      expect(find.textContaining('\$9.00'), findsNothing);
      expect(find.textContaining('Luna'), findsWidgets);
      expect(find.bySemanticsLabel(RegExp('monto oculto')), findsWidgets);
      handle.dispose();
    });

    testWidgets('las demás unidades no se convierten: pieza y docena van '
        'aparte', (tester) async {
      final e = await _conComparacion();
      await _montar(tester, const PantallaPreciosProductos(), e);
      await tester.tap(find.byKey(const ValueKey('precios-huevo')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Por docena'), findsOneWidget);
      expect(find.textContaining('Por pieza'), findsOneWidget);
      expect(find.textContaining('no se convierte'), findsWidgets);
      final huevo = find.byKey(const ValueKey('precios-huevo'));
      expect(
        find.descendant(of: huevo, matching: find.textContaining('por kilo')),
        findsNothing,
      );
      expect(
        find.descendant(of: huevo, matching: find.textContaining('(= ')),
        findsNothing,
      );
    });

    testWidgets('sin tienda ni unidad se ve como hoy', (tester) async {
      final e = await _conComparacion();
      await _montar(tester, const PantallaPreciosProductos(), e);
      await tester.tap(find.byKey(const ValueKey('precios-pan')));
      await tester.pumpAndSettle();
      expect(find.textContaining('01/12/2026'), findsNothing);
      expect(find.textContaining('04/12/2026 · \$15.00 × 1'), findsOneWidget);
      expect(find.textContaining('Por tienda'), findsNothing);
      expect(find.textContaining('Por kilo'), findsNothing);
      expect(find.textContaining('Anota la tienda'), findsNothing);
    });

    testWidgets('con los montos ocultos no se ve un precio; la tienda sí', (
      tester,
    ) async {
      final e = await _conComparacion();
      fijarVentana(tester, const Size(400, 2400));
      await montar(
        tester,
        const PantallaPreciosProductos(),
        momento: _momento,
        overrides: _base(e, Rol.dueno),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('precios-frijol')));
      await tester.pumpAndSettle();
      expect(find.textContaining('40.00'), findsNothing);
      expect(find.textContaining('42.00'), findsNothing);
      expect(find.textContaining(montoOculto), findsWidgets);
      expect(find.textContaining('Mercado'), findsWidgets);
    });

    for (final caso in [
      (Rol.dueno, false, false, 'el dueño'),
      (Rol.coadministrador, false, false, 'la pareja'),
      (Rol.coadministrador, true, false, 'la cuenta maestra'),
      (Rol.familiar, false, true, 'el familiar con Papá conectado'),
    ]) {
      testWidgets('${caso.$4} ve la tienda y compara', (tester) async {
        final e = await _conComparacion();
        await _montar(
          tester,
          const PantallaPreciosProductos(),
          e,
          rol: caso.$1,
          maestra: caso.$2,
          papa: caso.$3,
          persona: personaLuis,
        );
        await tester.tap(find.byKey(const ValueKey('precios-frijol')));
        await tester.pumpAndSettle();
        expect(find.textContaining('(la más barata)'), findsOneWidget);
      });
    }

    for (final caso in [
      (Rol.cuidador, true, 'la cuidadora'),
      (Rol.casa, true, 'la tablet de la casa'),
      (Rol.familiar, false, 'el familiar con Papá desconectado'),
    ]) {
      testWidgets('${caso.$3}: ni tiendas ni precios', (tester) async {
        final e = await _conComparacion();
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
        expect(find.textContaining('Mercado'), findsNothing);
        expect(find.textContaining('Bodega'), findsNothing);
        expect(find.byKey(const ValueKey('precios-frijol')), findsNothing);
      });
    }
  });

  group('rol por rol en las hojas', () {
    for (final caso in [
      (Rol.dueno, false, false, 'el dueño'),
      (Rol.coadministrador, false, false, 'la pareja'),
    ]) {
      testWidgets('${caso.$4}: agrega y marca con tienda y unidad', (
        tester,
      ) async {
        final e = await _conFrijol();
        await _montar(
          tester,
          const PantallaPresupuesto(),
          e,
          rol: caso.$1,
          maestra: caso.$2,
          papa: caso.$3,
        );
        final id = (await e.repo.items()).single.id;
        await tester.tap(find.byKey(ValueKey('renglon-$id')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('marcar-tienda')), findsOneWidget);
        expect(find.byKey(const ValueKey('marcar-unidad')), findsOneWidget);
      });
    }

    testWidgets('el familiar con Papá agrega con tienda y unidad, pero no marca',
        (tester) async {
      final e = await _conFrijol();
      await _montar(
        tester,
        const PantallaPresupuesto(),
        e,
        rol: Rol.familiar,
        papa: true,
        persona: personaLuis,
      );
      final id = (await e.repo.items()).single.id;
      await tester.tap(find.byKey(ValueKey('renglon-$id')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('marcar-tienda')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('agregar-producto')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('campo-tienda')), findsOneWidget);
      expect(find.byKey(const ValueKey('campo-unidad')), findsOneWidget);
    });

    testWidgets('la cuenta maestra lee y no escribe: sin «Agregar» ni '
        '«Marcar»', (tester) async {
      final e = await _conFrijol(tienda: 'Bodega');
      await _montar(
        tester,
        const PantallaPresupuesto(),
        e,
        rol: Rol.coadministrador,
        maestra: true,
        persona: personaLuis,
      );
      final id = (await e.repo.items()).single.id;
      expect(find.text('Tienda: Bodega'), findsOneWidget);
      expect(find.byKey(const ValueKey('agregar-producto')), findsNothing);
      await tester.tap(find.byKey(ValueKey('renglon-$id')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('marcar-tienda')), findsNothing);
    });

    for (final caso in [
      (Rol.cuidador, true, 'la cuidadora'),
      (Rol.casa, true, 'la tablet de la casa'),
      (Rol.familiar, false, 'el familiar con Papá desconectado'),
    ]) {
      testWidgets('${caso.$3}: no ve la lista ni sus tiendas', (tester) async {
        final e = await _conFrijol(tienda: 'Bodega Secreta');
        await _montar(
          tester,
          const PantallaPresupuesto(),
          e,
          rol: caso.$1,
          papa: caso.$2,
        );
        expect(find.textContaining('Bodega Secreta'), findsNothing);
        expect(find.byKey(const ValueKey('campo-tienda')), findsNothing);
        expect(find.byKey(const ValueKey('marcar-tienda')), findsNothing);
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
            '${brillo == Brightness.dark ? 'noche' : 'día'}: hojas con tienda '
            'y unidad, lista y precios, sin desbordes', (tester) async {
          final e = await _conComparacion();
          // La pantalla de estilos usa el reloj de la prueba de diseño: los
          // pendientes se agregan «hoy» para que se vean en la lista.
          e.ahora = momentoNoche;
          final s = e.servicio();
          // Tres tiendas de nombre largo para el mismo producto.
          const m = dom.UnidadCompra.manojo;
          await _comprar(e, 'Cilantro', 300, DateTime(2026, 11, 20, 10),
              'Supermercado de la esquina de mi casa con nombre larguísimo', m);
          await _comprar(e, 'Cilantro', 800, DateTime(2026, 12, 8, 10),
              'Supermercado de la esquina de mi casa con nombre larguísimo', m);
          await _comprar(e, 'Cilantro', 600, DateTime(2026, 12, 3, 10),
              'Tienda de abarrotes Doña Mary', m);
          await _comprar(e, 'Cilantro', 900, DateTime(2026, 12, 4, 10), 'Bodega', m);
          e.ahora = momentoNoche;
          // Tiendas de nombre largo y varias sugerencias.
          var n = 0;
          for (final t in [
            'Supermercado de la esquina de mi casa con nombre larguísimo',
            'Bodega',
            'Mercado Sol',
            'Tienda de abarrotes Doña Mary',
          ]) {
            await s.agregar(
              nombre: 'Pechuga de pollo deshuesada y sin piel ${++n}',
              cantidadMilesimas: 1250,
              precioUnitarioCentavos: 8990,
              comercio: t,
              unidad: dom.UnidadCompra.kg,
            );
          }
          fijarVentana(tester, const Size(360, 800));
          fijarEscalaDeLetra(tester, 2.0);
          final desbordes = await recolectarDesbordes(() async {
            for (final home in <Widget>[
              const PantallaPresupuesto(),
              const PantallaPreciosProductos(),
            ]) {
              await tester.pumpWidget(const SizedBox());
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
              if (home is PantallaPreciosProductos) {
                for (final k in ['cilantro', 'frijol', 'huevo', 'pan']) {
                  final f = find.byKey(ValueKey('precios-$k'));
                  if (f.evaluate().isEmpty) {
                    await tester.scrollUntilVisible(
                      f,
                      300,
                      scrollable: find.byType(Scrollable).first,
                    );
                  }
                  await tester.ensureVisible(f);
                  final cabecera = find
                      .descendant(of: f, matching: find.byType(ListTile))
                      .first;
                  expect(tester.getSize(cabecera).height,
                      greaterThanOrEqualTo(48),
                      reason: 'objetivo táctil de $k');
                  await tester.tap(f);
                  await tester.pumpAndSettle();
                }
              } else {
                // Marcar comprado.
                final pendiente = (await e.repo.items()).firstWhere(
                  (i) => !i.comprado && i.comercio != null,
                );
                final r = find.byKey(ValueKey('renglon-${pendiente.id}'));
                await _ver(tester, r);
                // Sube el renglón para que no lo tape la barra de abajo.
                await tester.drag(find.byType(Scrollable).first, const Offset(0, -250));
                await tester.pumpAndSettle();
                await tester.tap(r, warnIfMissed: false);
                await tester.pumpAndSettle();
                await tester.ensureVisible(find.byKey(const ValueKey('marcar-unidad')));
                await tester.pumpAndSettle();
                expect(
                  tester.getSize(find.byKey(const ValueKey('marcar-unidad'))).height,
                  greaterThanOrEqualTo(48),
                );
                expect(
                  tester.getSize(find.byKey(const ValueKey('marcar-tienda'))).height,
                  greaterThanOrEqualTo(48),
                );
                tester.state<NavigatorState>(find.byType(Navigator).first).pop();
                await tester.pumpAndSettle();
                // Agregar con sugerencias de tienda a la vista.
                final a = find.byKey(const ValueKey('agregar-producto'));
                await _ver(tester, a);
                await tester.tap(a);
                await tester.pumpAndSettle();
                await tester.ensureVisible(find.byKey(const ValueKey('campo-unidad')));
                await tester.pumpAndSettle();
                tester.state<NavigatorState>(find.byType(Navigator).first).pop();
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
