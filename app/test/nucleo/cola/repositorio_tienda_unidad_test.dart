// Tienda y unidad opcionales de la lista simple, de punta a punta (servicio,
// repositorio, cola y servidor simulado; migración 20261175, especificación,
// sección 19): lo que se manda (null u omitido, nunca ''), la tienda que se
// reutiliza sin partirse por una mayúscula, editar y quitar, sin señal, la
// comparación «por tienda» y «por kilo», rol por rol y que la tienda no llega a
// Finanzas ni a «Por revisar».
import 'dart:convert';

import 'package:alimentacion_dominio/alimentacion_dominio.dart' as dom;
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/alimentacion/copia_presupuesto.dart';
import 'package:gravity/app/alimentacion/repositorio_presupuesto_servidor.dart';
import 'package:gravity/modulos/alimentacion/casos_uso/servicio_alimentacion.dart'
    show PermisoDenegado;
import 'package:gravity/modulos/alimentacion/casos_uso/servicio_presupuesto_simple.dart';
import 'package:gravity/modulos/finanzas/datos/fuente_tablas.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_supabase.dart';
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/cola/cola_sin_conexion.dart';
import 'package:gravity/nucleo/cola/contrato_alimentacion.dart';
import 'package:gravity/nucleo/cola/enviador_supabase.dart';
import 'package:gravity/nucleo/seguridad/almacen_seguro.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'postgrest_simulado.dart' show ErrorForzado;
import 'servidor_presupuesto_simulado.dart';

class _Banco {
  _Banco(
    this.servidor,
    this.cliente,
    this.base,
    this.almacen,
    this.cola,
    this.repo,
    this.servicio,
  );

  final ServidorPresupuestoSimulado servidor;
  final SupabaseClient cliente;
  final BaseLocal base;
  final AlmacenSeguroEnMemoria almacen;
  final ColaSinConexion cola;
  final RepositorioPresupuestoSimpleServidor repo;
  final ServicioPresupuestoSimple servicio;
}

void main() {
  late ServidorPresupuestoSimulado servidor;
  late DateTime ahora;
  final abiertos = <_Banco>[];
  var secuencia = 0;

  final lunes = DateTime.utc(2026, 12, 7);

  setUp(() async {
    ahora = DateTime(2026, 12, 10, 9);
    servidor = await ServidorPresupuestoSimulado.iniciar(ahora: () => ahora);
    servidor.sembrarLibroDeLaCasa();
    secuencia = 0;
  });

  tearDown(() async {
    for (final b in abiertos) {
      await b.cliente.dispose();
      await b.base.close();
    }
    abiertos.clear();
    await servidor.cerrar();
  });

  /// Un teléfono de [persona] con la cuenta [cuenta].
  Future<_Banco> telefono(
    String persona,
    String cuenta, {
    bool papa = false,
    AlmacenSeguroEnMemoria? almacen,
    BaseLocal? baseExistente,
  }) async {
    servidor.cuentas[persona] = cuenta;
    servidor.papaConectado = papa;
    final cliente = await servidor.cliente(persona);
    final base = baseExistente ?? BaseLocal.enMemoria();
    final cola = ColaSinConexion(
      base: base,
      enviador: EnviadorSupabase(
        cliente,
        tablas: tablasDeLaColaFinanzas,
        rpcs: rpcsDePresupuesto,
      ),
      reloj: () => ahora,
    );
    final alm = almacen ?? AlmacenSeguroEnMemoria();
    final repo = RepositorioPresupuestoSimpleServidor(
      fuente: FuenteTablasSupabase(() => cliente),
      cola: cola,
      copia: CopiaLocalPresupuesto(
        alm,
        personaId: persona,
        hogarId: 'hogar-1',
        ahora: () => ahora,
      ),
      hogarId: 'hogar-1',
      personaId: persona,
      nombre: persona,
      ahora: () => ahora,
      nuevoId: () => 'id-${++secuencia}',
      esperaSubida: const Duration(seconds: 5),
    );
    final servicio = ServicioPresupuestoSimple(
      repo,
      permisos: dom.PermisosPresupuestoSimple(
        switch (cuenta) {
          'dueno' => dom.CuentaAlimentacion.dueno,
          'pareja' => dom.CuentaAlimentacion.pareja,
          'maestra' => dom.CuentaAlimentacion.maestra,
          'familiar' => dom.CuentaAlimentacion.familiar,
          _ => dom.CuentaAlimentacion.casa,
        },
        papaConectado: papa,
      ),
      personaId: persona,
      ahora: () => ahora,
      nuevoId: () => 'id-${++secuencia}',
    );
    final b = _Banco(servidor, cliente, base, alm, cola, repo, servicio);
    abiertos.add(b);
    return b;
  }

  Future<void> agregar(
    _Banco b,
    String id,
    String nombre, {
    String? comercio,
    dom.UnidadCompra? unidad,
    int precio = 3800,
  }) => b.repo
      .agregar(
        id: id,
        nombre: nombre,
        cantidadMilesimas: 1000,
        precioUnitarioCentavos: precio,
        semana: lunes,
        agregadoEn: ahora,
        comercio: comercio,
        unidad: unidad,
      )
      .then((_) {});

  Map<String, Object?> fila(String id) =>
      servidor.lista.singleWhere((f) => f['id'] == id);

  /// Ningún valor que viaje al servidor es un texto vacío.
  void sinTextoVacio() {
    for (final (f, p) in servidor.llamadas) {
      for (final e in p.entries) {
        expect(e.value, isNot(''), reason: '$f · ${e.key} viaja vacío');
      }
    }
  }

  group('lo que se manda', () {
    test('sin tienda ni unidad el cuerpo es el de antes (nada de vacío)',
        () async {
      final b = await telefono('ana', 'dueno');
      await b.servicio.agregar(
        nombre: 'Leche',
        cantidadMilesimas: 1000,
        comercio: '',
        semanaVista: lunes,
      );
      await b.servicio.agregar(
        nombre: 'Pan',
        cantidadMilesimas: 1000,
        comercio: '   ',
        semanaVista: lunes,
      );
      final llamadas = [
        for (final l in servidor.llamadas)
          if (l.$1 == 'ali_agregar_item_simple') l.$2,
      ];
      expect(llamadas, hasLength(2));
      for (final c in llamadas) {
        expect(c.keys, isNot(contains('p_comercio')));
        expect(c.keys, isNot(contains('p_unidad')));
      }
      sinTextoVacio();
      expect(servidor.lista.every((f) => f['comercio'] == null), isTrue);
    });

    test('con tienda y unidad viajan p_comercio y p_unidad (el código de la '
        'unidad, en minúsculas)', () async {
      final b = await telefono('ana', 'dueno');
      await b.servicio.agregar(
        nombre: 'Frijol',
        cantidadMilesimas: 1000,
        comercio: '  Súper   Norte ',
        unidad: dom.UnidadCompra.kg,
        semanaVista: lunes,
      );
      final c = servidor.llamadas.single.$2;
      expect(c['p_comercio'], 'Súper Norte');
      expect(c['p_unidad'], 'kg');
      expect(servidor.lista.single['comercio'], 'Súper Norte');
      expect(servidor.lista.single['unidad'], 'kg');
      sinTextoVacio();
    });

    test('una tienda inválida se rechaza antes de la cola, sin guardar nada',
        () async {
      final b = await telefono('ana', 'dueno');
      for (final malo in ['T' * 61, 'Bo\u0007dega', 'Bo​dega']) {
        await expectLater(
          () => b.servicio.agregar(
            nombre: 'Frijol',
            cantidadMilesimas: 1000,
            comercio: malo,
            semanaVista: lunes,
          ),
          throwsA(isA<dom.ErrorPresupuestoSimple>()),
        );
      }
      expect(await b.cola.contarPendientes(), 0);
      expect(servidor.llamadas, isEmpty);
    });
  });

  group('una tienda no se parte por una mayúscula', () {
    test('«bodega» se manda como «Bodega» si ya se usó así', () async {
      final b = await telefono('ana', 'dueno');
      await agregar(b, 'f1', 'Frijol', comercio: 'Bodega');
      await b.servicio.agregar(
        nombre: 'Arroz',
        cantidadMilesimas: 1000,
        comercio: ' BODEGA ',
        semanaVista: lunes,
      );
      final arroz = servidor.lista.singleWhere((f) => f['nombre'] == 'Arroz');
      expect(arroz['comercio'], 'Bodega');
      expect(await b.servicio.tiendasUsadas(), ['Bodega']);
    });

    test('sin tienda parecida, queda como se escribió', () async {
      final b = await telefono('ana', 'dueno');
      await agregar(b, 'f1', 'Frijol', comercio: 'Bodega');
      await b.servicio.agregar(
        nombre: 'Arroz',
        cantidadMilesimas: 1000,
        comercio: 'mercado del barrio',
        semanaVista: lunes,
      );
      expect(await b.servicio.tiendasUsadas(), [
        'mercado del barrio',
        'Bodega',
      ]);
    });
  });

  group('marcar comprado con la tienda y la unidad del ticket', () {
    test('se guardan, se ven y entran al historial por tienda y por kilo',
        () async {
      final b = await telefono('ana', 'dueno');
      await agregar(b, 'f1', 'Frijol');
      await agregar(b, 'f2', 'Frijol');
      await b.servicio.marcarComprado(
        'f1',
        precioUnitarioCentavos: 4200,
        comercio: 'Bodega',
        unidad: dom.UnidadCompra.kg,
      );
      ahora = ahora.add(const Duration(days: 1));
      // Otra tienda, pesado en gramos: 4 centavos el gramo = $40 el kilo.
      await b.servicio.marcarComprado(
        'f2',
        precioUnitarioCentavos: 4,
        cantidadMilesimas: 500000,
        comercio: 'Mercado',
        unidad: dom.UnidadCompra.g,
      );
      expect(fila('f1')['comercio'], 'Bodega');
      expect(fila('f2')['unidad'], 'g');
      final h = (await b.servicio.historialDeProductos()).single;
      final g = h.grupos.single;
      expect(g.base, dom.BaseDeComparacion.porKilo);
      expect(g.tiendaMasBarata!.nombre, 'Mercado');
      expect(g.diferenciaEntreTiendasCentavos, 200);
      sinTextoVacio();
    });

    test('lo planeado en la lista se ofrece y se puede quitar al comprar',
        () async {
      final b = await telefono('ana', 'dueno');
      await agregar(b, 'f1', 'Frijol', comercio: 'Bodega', unidad: dom.UnidadCompra.kg);
      await b.servicio.marcarComprado(
        'f1',
        quitarComercio: true,
        quitarUnidad: true,
      );
      expect(fila('f1')['comprado'], isTrue);
      expect(fila('f1')['comercio'], isNull);
      expect(fila('f1')['unidad'], isNull);
    });

    test('marcar sin decir tienda conserva la planeada', () async {
      final b = await telefono('ana', 'dueno');
      await agregar(b, 'f1', 'Frijol', comercio: 'Bodega', unidad: dom.UnidadCompra.kg);
      await b.servicio.marcarComprado('f1', precioUnitarioCentavos: 3900);
      expect(fila('f1')['comercio'], 'Bodega');
      expect(fila('f1')['unidad'], 'kg');
    });

    test('un comprado no cambia de tienda: el dominio lo rechaza antes de '
        'la cola', () async {
      final b = await telefono('ana', 'dueno');
      await agregar(b, 'f1', 'Frijol', comercio: 'Bodega');
      await b.servicio.marcarComprado('f1');
      final llamadas = servidor.llamadas.length;
      await expectLater(
        () => b.servicio.marcarComprado('f1', comercio: 'Mercado'),
        throwsA(isA<dom.ErrorPresupuestoSimple>()),
      );
      // Un comprado ya no se edita: el permiso del servicio lo corta antes.
      await expectLater(
        () => b.servicio.editar('f1', comercio: 'Mercado'),
        throwsA(isA<PermisoDenegado>()),
      );
      expect(servidor.llamadas.length, llamadas);
      expect(fila('f1')['comercio'], 'Bodega');
    });

    test('sin señal: se ve al instante (con tienda y unidad) y sube solo al '
        'volver', () async {
      final b = await telefono('ana', 'dueno');
      await agregar(b, 'f1', 'Frijol');
      await b.repo.items(); // con señal: la copia recuerda la lista
      servidor.caido = true;
      await b.servicio.marcarComprado(
        'f1',
        precioUnitarioCentavos: 4100,
        comercio: 'Mercado',
        unidad: dom.UnidadCompra.kg,
      );
      final i = (await b.repo.items()).single;
      expect(i.comprado, isTrue);
      expect(i.comercio, 'Mercado');
      expect(i.unidad, dom.UnidadCompra.kg);
      expect(await b.cola.contarPendientes(), 1);
      expect(fila('f1')['comprado'], isFalse);

      servidor.caido = false;
      ahora = ahora.add(const Duration(minutes: 1));
      await b.cola.procesar();
      expect(await b.cola.contarPendientes(), 0);
      expect(fila('f1')['comercio'], 'Mercado');
      expect(fila('f1')['unidad'], 'kg');
    });

    test('un cuerpo viejo ya encolado (sin tienda ni unidad) se ve y sube '
        'igual', () async {
      final b = await telefono('ana', 'dueno');
      await agregar(b, 'f1', 'Frijol');
      await b.repo.items();
      servidor.caido = true;
      // Lo que encolaba la versión anterior de la app.
      await b.cola.encolar(
        tipo: TipoColaPresupuesto.marcarItem,
        carga: {
          'p_id': 'f1',
          'p_precio_unitario_centavos': 4000,
          'p_cantidad_milesimas': 1000,
          'p_comprado_en': ahora.toUtc().toIso8601String(),
        },
        id: 'viejo-1',
        personaId: 'ana',
      );
      final i = (await b.repo.items()).single;
      expect(i.comprado, isTrue);
      expect(i.comercio, isNull);
      expect(i.unidad, isNull);
      servidor.caido = false;
      ahora = ahora.add(const Duration(minutes: 1));
      await b.cola.procesar();
      expect(fila('f1')['comprado'], isTrue);
    });
  });

  group('editar un pendiente', () {
    test('cambia y quita la tienda y la unidad con p_quitar_*', () async {
      final b = await telefono('ana', 'dueno');
      await agregar(b, 'f1', 'Frijol', comercio: 'Bodega', unidad: dom.UnidadCompra.kg);
      await b.servicio.editar('f1', comercio: 'Mercado');
      expect(fila('f1')['comercio'], 'Mercado');
      expect(fila('f1')['unidad'], 'kg');
      await b.servicio.editar('f1', quitarComercio: true, quitarUnidad: true);
      expect(fila('f1')['comercio'], isNull);
      expect(fila('f1')['unidad'], isNull);
      final ediciones = [
        for (final l in servidor.llamadas)
          if (l.$1 == 'ali_editar_item_simple') l.$2,
      ];
      expect(ediciones.last['p_quitar_comercio'], true);
      expect(ediciones.last.keys, isNot(contains('p_comercio')));
      sinTextoVacio();
    });

    test('poner y quitar lo mismo a la vez se rechaza', () async {
      final b = await telefono('ana', 'dueno');
      await agregar(b, 'f1', 'Frijol', comercio: 'Bodega');
      await expectLater(
        () => b.servicio.editar('f1', comercio: 'Otra', quitarComercio: true),
        throwsA(isA<dom.ErrorPresupuestoSimple>()),
      );
    });
  });

  group('rol por rol', () {
    test('dueño y pareja agregan, editan, marcan y comparan con tienda',
        () async {
      for (final cuenta in ['dueno', 'pareja']) {
        final id = 'x-$cuenta';
        final b = await telefono('p-$cuenta', cuenta);
        await b.servicio.agregar(
          nombre: 'Leche $cuenta',
          cantidadMilesimas: 1000,
          precioUnitarioCentavos: 2800,
          comercio: 'Bodega',
          unidad: dom.UnidadCompra.l,
          semanaVista: lunes,
        );
        final item = (await b.repo.items()).singleWhere(
          (i) => i.nombre == 'Leche $cuenta',
        );
        await b.servicio.editar(item.id, comercio: 'Mercado');
        await b.servicio.marcarComprado(item.id, comercio: 'Super');
        expect(
          (await b.servicio.historialDeProductos()).any(
            (h) => h.compras.any((c) => c.comercio == 'Super'),
          ),
          isTrue,
          reason: id,
        );
      }
    });

    test('familiar con Papá conectado: agrega con tienda y edita lo suyo; no '
        'marca ni edita lo ajeno', () async {
      final dueno = await telefono('ana', 'dueno');
      await agregar(dueno, 'ajeno', 'Pan', comercio: 'Panadería');
      final f = await telefono('abu', 'familiar', papa: true);
      await f.servicio.agregar(
        nombre: 'Tortillas',
        cantidadMilesimas: 1000,
        comercio: 'Tortillería',
        semanaVista: lunes,
      );
      final suyo = servidor.lista.singleWhere(
        (x) => x['nombre'] == 'Tortillas',
      );
      expect(suyo['comercio'], 'Tortillería');
      await f.servicio.editar('${suyo['id']}', comercio: 'Otra');
      expect(
        servidor.lista.singleWhere((x) => x['nombre'] == 'Tortillas')['comercio'],
        'Otra',
      );
      await expectLater(
        () => f.servicio.editar('ajeno', comercio: 'X'),
        throwsA(isA<PermisoDenegado>()),
      );
      await expectLater(
        () => f.servicio.marcarComprado('ajeno', comercio: 'X'),
        throwsA(isA<PermisoDenegado>()),
      );
      // Ve las tiendas (ve la lista con sus precios).
      expect(await f.servicio.tiendasUsadas(), isNotEmpty);
    });

    test('familiar con Papá desconectado, cuidadora y Casa: nada de tiendas',
        () async {
      final dueno = await telefono('ana', 'dueno');
      await agregar(dueno, 'a', 'Pan', comercio: 'Panadería');
      for (final (persona, cuenta, papa) in [
        ('abu', 'familiar', false),
        ('cui', 'cuidadora', true),
        ('casa', 'casa', true),
      ]) {
        final b = await telefono(persona, cuenta, papa: papa);
        await expectLater(
          () => b.servicio.tiendasUsadas(),
          throwsA(isA<PermisoDenegado>()),
          reason: cuenta,
        );
        await expectLater(
          () => b.servicio.historialDeProductos(),
          throwsA(isA<PermisoDenegado>()),
          reason: cuenta,
        );
        await expectLater(
          () => b.servicio.agregar(
            nombre: 'X',
            cantidadMilesimas: 1000,
            comercio: 'Z',
            semanaVista: lunes,
          ),
          throwsA(isA<PermisoDenegado>()),
          reason: cuenta,
        );
        expect(await b.repo.items(), isEmpty, reason: '$cuenta no lee la lista');
      }
    });

    test('cuenta maestra: ve las tiendas y los precios; no escribe', () async {
      final dueno = await telefono('ana', 'dueno');
      await agregar(dueno, 'a', 'Pan', comercio: 'Panadería');
      final m = await telefono('mae', 'maestra');
      expect(await m.servicio.tiendasUsadas(), ['Panadería']);
      await expectLater(
        () => m.servicio.marcarComprado('a', comercio: 'X'),
        throwsA(isA<PermisoDenegado>()),
      );
      await expectLater(
        () => m.servicio.agregar(
          nombre: 'X',
          cantidadMilesimas: 1000,
          comercio: 'Z',
          semanaVista: lunes,
        ),
        throwsA(isA<PermisoDenegado>()),
      );
      expect(fila('a')['comprado'], isFalse);
    });
  });

  group('privacidad (D3, D6)', () {
    test('la tienda no pasa al gasto de Finanzas al cerrar la compra', () async {
      final b = await telefono('ana', 'dueno');
      await agregar(b, 'f1', 'Frijol', comercio: 'Bodega Secreta');
      await b.servicio.marcarComprado(
        'f1',
        precioUnitarioCentavos: 4000,
        comercio: 'Bodega Secreta',
        unidad: dom.UnidadCompra.kg,
      );
      final r = await b.servicio.registrarCompraEnFinanzas(
        semana: lunes,
        cuentaPagoId: 'caja',
        confirmado: (await b.servicio.vista(lunes)).lote,
      );
      expect(r.pendienteDeSubir, isFalse);
      final mov = servidor.movimientos.values.single;
      expect(jsonEncode(mov).toLowerCase(), isNot(contains('bodega')));
      final cierre = servidor.llamadas.singleWhere(
        (l) => l.$1 == 'ali_registrar_lote_simple',
      );
      expect(jsonEncode(cierre.$2).toLowerCase(), isNot(contains('bodega')));
      expect(cierre.$2.keys, isNot(contains('p_comercio')));
    });

    test('«Por revisar» describe el cambio sin tienda, unidad ni precios', () {
      final carga = jsonEncode({
        'p_nombre': 'Frijol',
        'p_comercio': 'Bodega Secreta',
        'p_unidad': 'kg',
        'p_precio_unitario_centavos': 3800,
      });
      for (final tipo in TipoColaPresupuesto.todos) {
        final texto = descripcionPresupuesto(tipo, carga)!;
        expect(texto.toLowerCase(), isNot(contains('bodega')), reason: tipo);
        expect(texto, isNot(contains('kg')), reason: tipo);
        expect(texto, isNot(contains('3800')), reason: tipo);
      }
    });

    test('un rechazo del servidor por la tienda no repite lo escrito', () async {
      final b = await telefono('ana', 'dueno');
      servidor.fallar(
        'ali_agregar_item_simple',
        const ErrorForzado('22023', 'La tienda es de hasta 60 caracteres. SECRETO-123'),
      );
      await agregar(b, 'f1', 'Frijol', comercio: 'Bodega Secreta');
      final atencion = await b.cola.requierenAtencion(personaId: 'ana');
      expect(atencion, hasLength(1));
      expect(atencion.single.ultimoError, isNot(contains('SECRETO')));
      expect(atencion.single.ultimoError, isNot(contains('Bodega Secreta')));
      expect(atencion.single.ultimoError, contains('tienda'));
    });
  });
}
