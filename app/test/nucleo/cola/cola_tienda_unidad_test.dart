// Tienda y unidad opcionales de la lista simple por la cola sin conexión
// (migración 20261175; especificación, sección 19), contra el servidor simulado
// que replica las reglas nuevas:
//
// - los cuerpos VIEJOS (sin `p_comercio` ni `p_unidad`) que ya estén en la cola
//   siguen valiendo y se pueden mezclar con los nuevos;
// - `null`/omitido = «no lo digo»; texto vacío o solo espacios = `22023`;
// - `p_quitar_*` vacía el campo; poner y quitar lo mismo a la vez = `22023`;
// - un renglón comprado no cambia de tienda ni de unidad (`22023`), pero
//   repetir los mismos datos es idempotente;
// - «Bodega» y «bodega» son tiendas distintas para el servidor;
// - los motivos de rechazo salen en español, sin lo escrito ni el texto del
//   servidor.
import 'package:alimentacion_dominio/alimentacion_dominio.dart' as dom;
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_supabase.dart';
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/cola/cola_sin_conexion.dart';
import 'package:gravity/nucleo/cola/contrato_alimentacion.dart';
import 'package:gravity/nucleo/cola/enviador_supabase.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'firmas_presupuesto.dart';
import 'servidor_presupuesto_simulado.dart';

void main() {
  late ServidorPresupuestoSimulado servidor;
  late SupabaseClient cliente;
  late BaseLocal base;
  late DateTime ahora;
  late ColaSinConexion cola;

  const hogar = 'hogar-1';
  const persona = 'ana';

  setUp(() async {
    ahora = DateTime(2026, 12, 10, 9);
    servidor = await ServidorPresupuestoSimulado.iniciar(ahora: () => ahora);
    servidor.cuentas[persona] = 'dueno';
    servidor.sembrarLibroDeLaCasa();
    cliente = await servidor.cliente(persona);
    base = BaseLocal.enMemoria();
    cola = ColaSinConexion(
      base: base,
      enviador: EnviadorSupabase(
        cliente,
        tablas: tablasDeLaColaFinanzas,
        rpcs: rpcsDePresupuesto,
      ),
      reloj: () => ahora,
    );
  });

  tearDown(() async {
    await cliente.dispose();
    await base.close();
    await servidor.cerrar();
  });

  Map<String, Object?> agregar(
    String id, {
    Map<String, Object?> extra = const {},
    String nombre = 'Frijol',
  }) => {
    'p_hogar_id': hogar,
    'p_id': id,
    'p_nombre': nombre,
    'p_cantidad_milesimas': 1000,
    'p_precio_unitario_centavos': 3800,
    'p_semana': '2026-12-07',
    'p_agregado_en': ahora.toUtc().toIso8601String(),
    ...extra,
  };

  Future<void> encolar(String tipo, Map<String, Object?> carga, String id) =>
      cola.encolar(tipo: tipo, carga: carga, id: id, personaId: persona);

  Future<RegistroPendiente> registro(String id) async =>
      (await cola.registros()).singleWhere((r) => r.id == id);

  Map<String, Object?> fila(String id) =>
      servidor.lista.singleWhere((f) => f['id'] == id);

  Future<void> subirAgregar(String id, [Map<String, Object?> extra = const {}]) async {
    await encolar(TipoColaPresupuesto.agregarItem, agregar(id, extra: extra), id);
    await cola.procesar();
  }

  group('contrato con la migración', () {
    test('la migración agrega las dos columnas y las firmas traen los '
        'parámetros nuevos al final', () {
      final sql = migracion(archivoDeComercioUnidad);
      expect(sql, matches(RegExp(r'add column comercio\s+text')));
      expect(sql, matches(RegExp(r'add column unidad\s+text')));
      final firmas = firmasDelPresupuesto();
      expect(firmas['ali_agregar_item_simple']!.nombres, containsAll([
        'p_comercio',
        'p_unidad',
      ]));
      expect(firmas['ali_editar_item_simple']!.nombres, containsAll([
        'p_comercio',
        'p_unidad',
        'p_quitar_comercio',
        'p_quitar_unidad',
      ]));
      expect(firmas['ali_marcar_item_simple']!.nombres, containsAll([
        'p_comercio',
        'p_unidad',
        'p_quitar_comercio',
        'p_quitar_unidad',
      ]));
      // Todos con valor por omisión: los cuerpos viejos siguen valiendo.
      for (final f in ['ali_agregar_item_simple', 'ali_editar_item_simple', 'ali_marcar_item_simple']) {
        for (final p in firmas[f]!.parametros.where(
          (p) => p.nombre.contains('comercio') || p.nombre.contains('unidad'),
        )) {
          expect(p.tieneDefault, isTrue, reason: '${p.nombre} de $f');
        }
      }
    });
  });

  group('cuerpos viejos y nuevos', () {
    test('un cuerpo viejo (sin tienda ni unidad) sigue valiendo', () async {
      await subirAgregar('v1');
      expect(servidor.llamadas.single.$2.keys, isNot(contains('p_comercio')));
      expect(fila('v1')['comercio'], isNull);
      expect(fila('v1')['unidad'], isNull);
      await encolar(TipoColaPresupuesto.marcarItem, {
        'p_id': 'v1',
        'p_precio_unitario_centavos': 4000,
        'p_cantidad_milesimas': 2000,
        'p_comprado_en': ahora.toUtc().toIso8601String(),
      }, 'm-v1');
      await cola.procesar();
      expect((await registro('m-v1')).estado, EstadoPendiente.enviado);
      expect(fila('v1')['comprado'], isTrue);
      expect(fila('v1')['comercio'], isNull);
    });

    test('un cuerpo viejo de editar conserva la tienda y la unidad que había',
        () async {
      await subirAgregar('v2', {'p_comercio': 'Bodega', 'p_unidad': 'kg'});
      await encolar(TipoColaPresupuesto.editarItem, {
        'p_id': 'v2',
        'p_nombre': 'Frijol negro',
      }, 'e-v2');
      await cola.procesar();
      expect(fila('v2')['nombre'], 'Frijol negro');
      expect(fila('v2')['comercio'], 'Bodega');
      expect(fila('v2')['unidad'], 'kg');
    });

    test('viejos y nuevos en la misma cola suben en orden', () async {
      await encolar(TipoColaPresupuesto.agregarItem, agregar('a'), 'a');
      await encolar(
        TipoColaPresupuesto.agregarItem,
        agregar('b', extra: {'p_comercio': 'Mercado', 'p_unidad': 'kg'}),
        'b',
      );
      await encolar(TipoColaPresupuesto.marcarItem, {
        'p_id': 'a',
        'p_comprado_en': ahora.toUtc().toIso8601String(),
        'p_comercio': 'Bodega',
        'p_unidad': 'kg',
      }, 'ma');
      final r = await cola.procesar();
      expect((r.enviados, r.rechazados), (3, 0));
      expect(fila('a')['comercio'], 'Bodega');
      expect(fila('a')['comprado'], isTrue);
      expect(fila('b')['comercio'], 'Mercado');
      expect(fila('b')['unidad'], 'kg');
    });

    test('agregar con tienda y unidad: el servidor las guarda (la unidad en '
        'minúsculas y recortada) y las devuelve', () async {
      await subirAgregar('n1', {'p_comercio': '  Súper   Norte ', 'p_unidad': ' KG '});
      expect(fila('n1')['comercio'], 'Súper Norte');
      expect(fila('n1')['unidad'], 'kg');
    });

    test('una de las dos, o ninguna, también vale', () async {
      await subirAgregar('s1', {'p_comercio': 'Bodega'});
      await subirAgregar('s2', {'p_unidad': 'pieza'});
      expect(fila('s1')['unidad'], isNull);
      expect(fila('s2')['comercio'], isNull);
    });

    test('las trece unidades valen', () async {
      for (final u in [
        'kg',
        'g',
        'l',
        'ml',
        'pieza',
        'paquete',
        'caja',
        'botella',
        'lata',
        'docena',
        'manojo',
        'bolsa',
        'rollo',
      ]) {
        await subirAgregar('u-$u', {'p_unidad': u});
        expect(fila('u-$u')['unidad'], u);
      }
    });

    test('el emulador y el dominio aceptan lo mismo que la migración 20261176',
        () async {
      final sql = migracion(archivoDeUnidadesNuevas);
      final check = RegExp(r'unidad in \(([^)]*)\)').firstMatch(sql)!;
      final codigos = RegExp("'([a-z]+)'")
          .allMatches(check[1]!)
          .map((m) => m[1]!)
          .toList();
      expect(codigos, hasLength(13));
      expect(dom.UnidadCompra.values.map((u) => u.codigo), codigos);
      for (final u in codigos) {
        await subirAgregar('m-$u', {'p_unidad': u});
        expect(fila('m-$u')['unidad'], u);
      }
    });

    test('el emulador da el mismo mensaje fijo que la migración 20261176',
        () async {
      final sql = migracion(archivoDeUnidadesNuevas);
      final mensaje = RegExp(r"message = '(La unidad debe ser[^']*)'")
          .firstMatch(sql)!
          .group(1)!;
      expect(
        mensaje,
        'La unidad debe ser kg, g, l, ml, pieza, paquete, caja, botella, lata, '
        'docena, manojo, bolsa o rollo.',
      );
      Object? error;
      try {
        await cliente.rpc(
          'ali_agregar_item_simple',
          params: agregar('msg', extra: {'p_unidad': 'libra'}),
        );
      } on PostgrestException catch (e) {
        error = e;
        expect(e.code, '22023');
        expect(e.message, mensaje);
      }
      expect(error, isNotNull);
    });

    test('manojo, bolsa y rollo: mayúsculas y espacios se normalizan; '
        'plurales y signos no', () async {
      await subirAgregar('n1', {'p_unidad': '  MANOJO '});
      expect(fila('n1')['unidad'], 'manojo');
      await subirAgregar('n2', {'p_unidad': 'Bolsa'});
      expect(fila('n2')['unidad'], 'bolsa');
    });
  });

  group('rechazos 22023', () {
    Future<void> rechaza(
      String id,
      Map<String, Object?> extra,
      String fragmentoDelMotivo,
    ) async {
      await encolar(TipoColaPresupuesto.agregarItem, agregar(id, extra: extra), id);
      final r = await cola.procesar();
      expect(r.rechazados, 1, reason: '$extra');
      final rg = await registro(id);
      expect(rg.estado, EstadoPendiente.rechazado);
      expect(rg.ultimoError, contains(fragmentoDelMotivo));
      // Ni lo escrito ni el texto del servidor llegan a la pantalla.
      for (final v in extra.values) {
        if (v is String && v.trim().length > 3) {
          expect(rg.ultimoError, isNot(contains(v.trim())));
        }
      }
      expect(rg.ultimoError, isNot(contains('Escribe el nombre')));
      expect(servidor.lista.where((f) => f['id'] == id), isEmpty);
    }

    test('tienda vacía o solo espacios NO es nula', () async {
      await rechaza('x1', {'p_comercio': ''}, 'tienda');
      await rechaza('x2', {'p_comercio': '   '}, 'tienda');
    });

    test('tienda de 61 caracteres; 60 sí', () async {
      await rechaza('x3', {'p_comercio': 'T' * 61}, 'tienda');
      await subirAgregar('ok60', {'p_comercio': 'T' * 60});
      expect(fila('ok60')['comercio'], 'T' * 60);
    });

    test('tienda con control o invisibles', () async {
      await rechaza('x4', {'p_comercio': 'Bo\u0007dega'}, 'tienda');
      await rechaza('x5', {'p_comercio': 'Bo​dega'}, 'tienda');
      await rechaza('x6', {'p_comercio': 'Bo\u202Edega'}, 'tienda');
    });

    test('unidad fuera del conjunto, vacía o con texto de ataque', () async {
      await rechaza('x7', {'p_unidad': 'libra'}, 'unidad');
      await rechaza('x8', {'p_unidad': ''}, 'unidad');
      await rechaza('x8a', {'p_unidad': 'manojos'}, 'unidad');
      await rechaza('x8b', {'p_unidad': 'Rollo!'}, 'unidad');
      await rechaza('x8c', {'p_unidad': 'bolsas'}, 'unidad');
      await rechaza('x9', {'p_unidad': "kg'; drop table x; --"}, 'unidad');
    });

    test('poner y quitar lo mismo a la vez', () async {
      await subirAgregar('q1', {'p_comercio': 'Bodega', 'p_unidad': 'kg'});
      await encolar(TipoColaPresupuesto.editarItem, {
        'p_id': 'q1',
        'p_comercio': 'Otra',
        'p_quitar_comercio': true,
      }, 'eq1');
      await encolar(TipoColaPresupuesto.marcarItem, {
        'p_id': 'q1',
        'p_unidad': 'g',
        'p_quitar_unidad': true,
      }, 'mq1');
      await cola.procesar();
      for (final id in ['eq1', 'mq1']) {
        final rg = await registro(id);
        expect(rg.estado, EstadoPendiente.rechazado, reason: id);
        expect(rg.ultimoError, contains('al mismo tiempo'));
      }
      // Nada cambió.
      expect(fila('q1')['comercio'], 'Bodega');
      expect(fila('q1')['unidad'], 'kg');
      expect(fila('q1')['comprado'], isFalse);
    });
  });

  group('editar, quitar y marcar', () {
    test('editar cambia, conserva con null y quita con p_quitar_*', () async {
      await subirAgregar('e1', {'p_comercio': 'Bodega', 'p_unidad': 'kg'});
      await encolar(TipoColaPresupuesto.editarItem, {
        'p_id': 'e1',
        'p_comercio': 'Mercado',
      }, 'e1a');
      await cola.procesar();
      expect(fila('e1')['comercio'], 'Mercado');
      expect(fila('e1')['unidad'], 'kg');
      await encolar(TipoColaPresupuesto.editarItem, {
        'p_id': 'e1',
        'p_quitar_comercio': true,
        'p_quitar_unidad': true,
      }, 'e1b');
      await cola.procesar();
      expect(fila('e1')['comercio'], isNull);
      expect(fila('e1')['unidad'], isNull);
    });

    test('marcar guarda la tienda y la unidad reales del ticket (cambian lo '
        'planeado)', () async {
      await subirAgregar('m1', {'p_comercio': 'Bodega', 'p_unidad': 'kg'});
      await encolar(TipoColaPresupuesto.marcarItem, {
        'p_id': 'm1',
        'p_precio_unitario_centavos': 4000,
        'p_comprado_en': ahora.toUtc().toIso8601String(),
        'p_comercio': 'Mercado',
        'p_unidad': 'g',
      }, 'mm1');
      await cola.procesar();
      expect(fila('m1')['comprado'], isTrue);
      expect(fila('m1')['comercio'], 'Mercado');
      expect(fila('m1')['unidad'], 'g');
    });

    test('marcar con p_quitar_* deja el comprado sin tienda ni unidad',
        () async {
      await subirAgregar('m2', {'p_comercio': 'Bodega', 'p_unidad': 'kg'});
      await encolar(TipoColaPresupuesto.marcarItem, {
        'p_id': 'm2',
        'p_comprado_en': ahora.toUtc().toIso8601String(),
        'p_quitar_comercio': true,
        'p_quitar_unidad': true,
      }, 'mm2');
      await cola.procesar();
      expect(fila('m2')['comprado'], isTrue);
      expect(fila('m2')['comercio'], isNull);
      expect(fila('m2')['unidad'], isNull);
    });

    test('«Bodega» y «bodega» son tiendas distintas para el servidor (la app '
        'normaliza al comparar)', () async {
      await subirAgregar('c1', {'p_comercio': 'Bodega'});
      await subirAgregar('c2', {'p_comercio': 'bodega'});
      expect(fila('c1')['comercio'], 'Bodega');
      expect(fila('c2')['comercio'], 'bodega');
    });
  });

  group('un comprado no cambia', () {
    Future<void> comprar(String id, Map<String, Object?> extra) async {
      await subirAgregar(id, {'p_comercio': 'Bodega', 'p_unidad': 'kg'});
      await encolar(TipoColaPresupuesto.marcarItem, {
        'p_id': id,
        'p_precio_unitario_centavos': 4000,
        'p_comprado_en': ahora.toUtc().toIso8601String(),
        ...extra,
      }, 'compra-$id');
      await cola.procesar();
    }

    test('marcar otra vez con otra tienda o unidad: 22023 «ya está comprado»',
        () async {
      await comprar('k1', {});
      await encolar(TipoColaPresupuesto.marcarItem, {
        'p_id': 'k1',
        'p_precio_unitario_centavos': 4000,
        'p_comprado_en': ahora.toUtc().toIso8601String(),
        'p_comercio': 'Mercado',
      }, 'otra-tienda');
      await encolar(TipoColaPresupuesto.marcarItem, {
        'p_id': 'k1',
        'p_precio_unitario_centavos': 4000,
        'p_comprado_en': ahora.toUtc().toIso8601String(),
        'p_unidad': 'g',
      }, 'otra-unidad');
      await cola.procesar();
      for (final id in ['otra-tienda', 'otra-unidad']) {
        final rg = await registro(id);
        expect(rg.estado, EstadoPendiente.rechazado, reason: id);
        expect(rg.ultimoError, contains('ya estaba comprado'));
      }
      expect(fila('k1')['comercio'], 'Bodega');
      expect(fila('k1')['unidad'], 'kg');
    });

    test('repetir los mismos datos es idempotente (reintento tras respuesta '
        'perdida)', () async {
      await comprar('k2', {});
      await encolar(TipoColaPresupuesto.marcarItem, {
        'p_id': 'k2',
        'p_precio_unitario_centavos': 4000,
        'p_comprado_en': ahora.toUtc().toIso8601String(),
        'p_comercio': 'Bodega',
        'p_unidad': 'kg',
      }, 'repetido');
      await cola.procesar();
      expect((await registro('repetido')).estado, EstadoPendiente.enviado);
      // Sin repetir la tienda tampoco cambia nada: conserva.
      await encolar(TipoColaPresupuesto.marcarItem, {
        'p_id': 'k2',
        'p_precio_unitario_centavos': 4000,
        'p_comprado_en': ahora.toUtc().toIso8601String(),
      }, 'repetido-2');
      await cola.procesar();
      expect((await registro('repetido-2')).estado, EstadoPendiente.enviado);
    });

    test('editar un comprado, aunque sea la tienda: 22023', () async {
      await comprar('k3', {});
      await encolar(TipoColaPresupuesto.editarItem, {
        'p_id': 'k3',
        'p_comercio': 'Mercado',
      }, 'edita-comprado');
      await cola.procesar();
      final rg = await registro('edita-comprado');
      expect(rg.estado, EstadoPendiente.rechazado);
      expect(rg.ultimoError, contains('comprado'));
      expect(fila('k3')['comercio'], 'Bodega');
    });

    test('regresar a pendiente conserva la tienda y la unidad', () async {
      await comprar('k4', {'p_comercio': 'Mercado', 'p_unidad': 'g'});
      await encolar(TipoColaPresupuesto.regresarItem, {'p_id': 'k4'}, 'regresa');
      await cola.procesar();
      expect(fila('k4')['comprado'], isFalse);
      expect(fila('k4')['comercio'], 'Mercado');
      expect(fila('k4')['unidad'], 'g');
    });
  });

  group('reintento de agregar', () {
    test('el mismo id no pisa la tienda del primero', () async {
      await subirAgregar('d1', {'p_comercio': 'Bodega'});
      await encolar(
        TipoColaPresupuesto.agregarItem,
        agregar('d1', extra: {'p_comercio': 'Otra'}),
        'd1-otra',
      );
      await cola.procesar();
      expect(fila('d1')['comercio'], 'Bodega');
      expect(servidor.lista.where((f) => f['id'] == 'd1'), hasLength(1));
    });
  });

  group('traducción del error', () {
    TraduccionDeError traducir(String funcion, String mensaje) =>
        traducirErrorDePresupuesto(
          funcion: funcion,
          codigo: '22023',
          mensaje: mensaje,
          clasificarReintento: (_) => false,
        );

    test('cada mensaje fijo del servidor tiene su motivo en español', () {
      const mensajes = {
        'La tienda es de hasta 60 caracteres.': 'tienda',
        'Escribe el nombre de la tienda o déjalo sin indicar.': 'tienda',
        'La tienda no lleva caracteres de control ni invisibles.': 'tienda',
        'La unidad debe ser kg, g, l, ml, pieza, paquete, caja, botella, lata, docena, manojo, bolsa o rollo.':
            'unidad',
        'Indica la tienda o la unidad, o quítalas; no las dos cosas.': 'al mismo tiempo',
      };
      for (final f in [
        'ali_agregar_item_simple',
        'ali_editar_item_simple',
        'ali_marcar_item_simple',
      ]) {
        for (final e in mensajes.entries) {
          final t = traducir(f, e.key);
          expect(t.destino, DestinoDeError.rechazo);
          expect(t.motivo, contains(e.value), reason: '$f · ${e.key}');
          expect(t.motivo, isNot(contains(e.key)));
        }
      }
    });
  });
}
