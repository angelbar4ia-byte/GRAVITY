// El presupuesto de comida simple sube por la cola sin conexión con las funciones
// del servidor (migraciones 20261168 a 20261170), contra un servidor HTTP
// simulado que toma las firmas de las propias migraciones:
//
// - ids del teléfono: reenviar tras una respuesta perdida no duplica;
// - nombres de parámetros exactos (el simulador da PGRST202 si no coinciden);
// - el vínculo con el gasto sube DESPUÉS del gasto (reparación de un gasto que ya
//   existe) y el cierre normal de la compra es UNA sola función
//   (`ali_registrar_lote_simple`, 20261172): gasto y vínculo juntos, idempotente
//   por el id del movimiento, siempre con el total confirmado;
// - los errores del servidor se traducen a español sin su texto ni cifras;
// - un rechazo permanente pasa a «Por revisar» sin perder lo escrito;
// - P0002 (aún no existe el producto) se reintenta ~24 h antes de rendirse;
// - cierre de la compra: AL001 y AL010 se reintentan con el mismo id (y pasan a
//   «Por revisar»), FN001 con su política de 24 h, y AL002 a AL009, 42501, 22023
//   y 55000 son rechazos permanentes con motivo en español.
import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/finanzas/datos/filas.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_supabase.dart';
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/cola/cola_sin_conexion.dart';
import 'package:gravity/nucleo/cola/contrato_alimentacion.dart';
import 'package:gravity/nucleo/cola/enviador_supabase.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'postgrest_simulado.dart' show ErrorForzado;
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

  // ------------------------------------------------------------ cargas

  Map<String, Object?> agregar(
    String id, {
    String nombre = 'Leche',
    int cantidad = 2000,
    int? precio = 2850,
  }) => {
    'p_hogar_id': hogar,
    'p_id': id,
    'p_nombre': nombre,
    'p_cantidad_milesimas': cantidad,
    'p_precio_unitario_centavos': ?precio,
    'p_semana': '2026-12-07',
    'p_agregado_en': ahora.toUtc().toIso8601String(),
  };

  Future<void> encolar(
    String tipo,
    Map<String, Object?> carga, {
    required String id,
  }) async {
    await cola.encolar(tipo: tipo, carga: carga, id: id, personaId: persona);
  }

  Future<RegistroPendiente> registro(String id) async =>
      (await cola.registros()).singleWhere((r) => r.id == id);

  /// Pasa el reloj para que venza la espera del siguiente reintento.
  void esperar([Duration d = const Duration(minutes: 31)]) {
    ahora = ahora.add(d);
  }

  test('agregar: sube con los parámetros exactos y deja el producto en el '
      'servidor', () async {
    await encolar(TipoColaPresupuesto.agregarItem, agregar('p1'), id: 'p1');
    final r = await cola.procesar();
    expect((r.enviados, r.reintentos, r.rechazados), (1, 0, 0));
    expect(servidor.funcionesLlamadas, ['ali_agregar_item_simple']);
    expect(servidor.llamadas.single.$2.keys.toSet(), {
      'p_hogar_id',
      'p_id',
      'p_nombre',
      'p_cantidad_milesimas',
      'p_precio_unitario_centavos',
      'p_semana',
      'p_agregado_en',
    });
    expect(servidor.lista.single, containsPair('nombre', 'Leche'));
    expect(servidor.lista.single, containsPair('total_centavos', 5700));
    expect((await registro('p1')).estado, EstadoPendiente.enviado);
  });

  test('el mismo producto dos veces en la cola es un solo registro', () async {
    await encolar(TipoColaPresupuesto.agregarItem, agregar('p1'), id: 'p1');
    await encolar(TipoColaPresupuesto.agregarItem, agregar('p1'), id: 'p1');
    expect(await cola.registros(), hasLength(1));
    await cola.procesar();
    expect(servidor.lista, hasLength(1));
  });

  test('respuesta perdida: el servidor guardó y el teléfono no lo supo; el '
      'reenvío no duplica', () async {
    await encolar(TipoColaPresupuesto.agregarItem, agregar('p1'), id: 'p1');
    servidor.perderRespuestas = 1;
    var r = await cola.procesar();
    expect((r.enviados, r.reintentos), (0, 1));
    expect(servidor.lista, hasLength(1), reason: 'el servidor sí guardó');
    expect((await registro('p1')).estado, EstadoPendiente.pendiente);

    esperar(const Duration(minutes: 1));
    r = await cola.procesar();
    expect((r.enviados, r.reintentos), (1, 0));
    expect(servidor.lista, hasLength(1), reason: 'sin duplicar');
    expect(servidor.funcionesLlamadas, hasLength(2));
  });

  test('marcar tras una respuesta perdida es idempotente (ya_estaba)', () async {
    await encolar(TipoColaPresupuesto.agregarItem, agregar('p1'), id: 'p1');
    await cola.procesar();
    await encolar(TipoColaPresupuesto.marcarItem, {
      'p_id': 'p1',
      'p_precio_unitario_centavos': 3000,
      'p_comprado_en': ahora.toUtc().toIso8601String(),
    }, id: 'm1');
    servidor.perderRespuestas = 1;
    await cola.procesar();
    esperar(const Duration(minutes: 1));
    final r = await cola.procesar();
    expect(r.enviados, 1);
    expect(servidor.lista.single, containsPair('comprado', true));
    expect(servidor.lista.single, containsPair('total_centavos', 6000));
  });

  test('el flujo completo: agregar, editar, marcar, regresar y borrar, en el '
      'orden en que se hicieron', () async {
    await encolar(TipoColaPresupuesto.agregarItem, agregar('p1'), id: 'p1');
    await encolar(TipoColaPresupuesto.editarItem, {
      'p_id': 'p1',
      'p_nombre': 'Leche entera',
      'p_cantidad_milesimas': 3000,
    }, id: 'e1');
    await encolar(TipoColaPresupuesto.marcarItem, {
      'p_id': 'p1',
      'p_precio_unitario_centavos': 3000,
      'p_comprado_en': ahora.toUtc().toIso8601String(),
    }, id: 'm1');
    await encolar(TipoColaPresupuesto.regresarItem, {'p_id': 'p1'}, id: 'r1');
    await encolar(TipoColaPresupuesto.editarItem, {
      'p_id': 'p1',
      'p_quitar_precio': true,
    }, id: 'e2');
    await encolar(TipoColaPresupuesto.borrarItem, {'p_id': 'p1'}, id: 'b1');
    final r = await cola.procesar();
    expect((r.enviados, r.reintentos, r.rechazados), (6, 0, 0));
    expect(servidor.funcionesLlamadas, [
      'ali_agregar_item_simple',
      'ali_editar_item_simple',
      'ali_marcar_item_simple',
      'ali_regresar_item_simple',
      'ali_editar_item_simple',
      'ali_borrar_item_simple',
    ]);
    expect(servidor.lista, isEmpty);
  });

  test('fijar y quitar el monto de la semana', () async {
    await encolar(TipoColaPresupuesto.fijarMonto, {
      'p_hogar_id': hogar,
      'p_semana': '2026-12-07',
      'p_monto_centavos': 150000,
    }, id: 'f1');
    await cola.procesar();
    expect(servidor.montos.single, containsPair('monto_centavos', 150000));
    await encolar(TipoColaPresupuesto.quitarMonto, {
      'p_hogar_id': hogar,
      'p_semana': '2026-12-07',
    }, id: 'q1');
    await cola.procesar();
    expect(servidor.montos, isEmpty);
  });

  test('el vínculo con el gasto sube después del gasto, aunque se haya '
      'encolado antes', () async {
    await encolar(TipoColaPresupuesto.agregarItem, agregar('p1'), id: 'p1');
    await encolar(TipoColaPresupuesto.marcarItem, {
      'p_id': 'p1',
      'p_precio_unitario_centavos': 3000,
      'p_comprado_en': ahora.toUtc().toIso8601String(),
    }, id: 'm1');
    // El vínculo llega primero a la cola...
    await encolar(TipoColaPresupuesto.vincularLote, {
      'p_hogar_id': hogar,
      'p_movimiento_id': 'mov1',
      'p_ids': ['p1'],
    }, id: 'v1');
    // ...y el gasto, después.
    final gasto = Movimiento(
      id: 'mov1',
      tipo: TipoMovimiento.gasto,
      fecha: Fecha.deDateTime(ahora),
      registradoEn: ahora,
      cuentaOrigenId: 'caja',
      cuentaDestinoId: 'gasto-ali',
      monto: 6000,
      realizadoPor: persona,
      registradoPor: persona,
      via: ViaCaptura.manual,
      categoriaId: 'cat-ali',
    );
    await encolar(
      TiposCola.movimiento,
      filaMovimiento(gasto, hogarId: hogar),
      id: 'mov1',
    );
    final r = await cola.procesar();
    expect((r.enviados, r.reintentos, r.rechazados), (4, 0, 0));
    final orden = [
      for (final p in servidor.peticiones)
        if (p.metodo == 'POST') p.tabla,
    ];
    expect(orden.indexOf('fin_movimientos'), lessThan(orden.indexOf('ali_vincular_lote_simple')));
    expect(servidor.lista.single, containsPair('movimiento_id', 'mov1'));
  });

  // ------------------------------------------- cierre de la compra (20261172)

  /// Un renglón comprado del servidor (como lo deja `ali_marcar_item_simple`).
  Map<String, Object?> comprado(
    String id, {
    int? total = 5700,
    String? movimiento,
    bool marcado = true,
  }) => {
    'id': id,
    'hogar_id': hogar,
    'semana': '2026-12-07',
    'nombre': 'Producto $id',
    'cantidad_milesimas': 1000,
    'precio_unitario_centavos': total,
    'agregado_por': persona,
    'agregado_en': ahora.toUtc().toIso8601String(),
    'comprado': marcado,
    'comprado_en': marcado ? ahora.toUtc().toIso8601String() : null,
    'comprado_por': marcado ? persona : null,
    'movimiento_id': movimiento,
    'total_centavos': total,
  };

  Map<String, Object?> cierre({
    String movimiento = 'mov1',
    List<String> ids = const ['p1', 'p2'],
    int? monto = 8100,
    String cuenta = 'caja',
    Map<String, Object?> extra = const {},
  }) => {
    'p_hogar_id': hogar,
    'p_movimiento_id': movimiento,
    'p_cuenta_origen_id': cuenta,
    'p_ids': ids,
    'p_nota': 'Compra de la lista (${ids.length} productos)',
    'p_fecha': '2026-12-10',
    'p_monto_esperado': ?monto,
    ...extra,
  };

  void sembrarLote() => servidor.lista
    ..add(comprado('p1', total: 5700))
    ..add(comprado('p2', total: 2400));

  Future<RegistroPendiente> procesarCierre(
    Map<String, Object?> carga, {
    String? id,
  }) async {
    final registroId = id ?? '${carga['p_movimiento_id']}';
    await encolar(TipoColaPresupuesto.registrarLote, carga, id: registroId);
    await cola.procesar();
    return registro(registroId);
  }

  group('cerrar la compra: una sola función del servidor', () {
    test('sube gasto y vínculo en UNA llamada, con los parámetros exactos y '
        'sin tocar la cola ni la tabla de Finanzas', () async {
      sembrarLote();
      final rg = await procesarCierre(cierre());
      expect(rg.estado, EstadoPendiente.enviado);
      expect(servidor.funcionesLlamadas, ['ali_registrar_lote_simple']);
      expect(servidor.llamadas.single.$2.keys.toSet(), {
        'p_hogar_id',
        'p_movimiento_id',
        'p_cuenta_origen_id',
        'p_ids',
        'p_nota',
        'p_fecha',
        'p_monto_esperado',
      });
      expect(servidor.llamadas.single.$2['p_monto_esperado'], 8100);
      // Ninguna escritura directa en fin_movimientos ni vínculo aparte.
      expect(
        [
          for (final p in servidor.peticiones)
            if (p.metodo == 'POST') p.tabla,
        ],
        ['ali_registrar_lote_simple'],
      );
      expect(servidor.movimientos.keys, ['mov1']);
      expect(servidor.movimientos['mov1'], containsPair('monto_centavos', 8100));
      expect(servidor.lista.map((f) => f['movimiento_id']), ['mov1', 'mov1']);
    });

    test('va en el nivel 0: el cierre sube DESPUÉS de marcar los productos '
        'que se hicieron antes, en la misma ronda', () async {
      await encolar(TipoColaPresupuesto.agregarItem, agregar('p1'), id: 'p1');
      await encolar(TipoColaPresupuesto.marcarItem, {
        'p_id': 'p1',
        'p_comprado_en': ahora.toUtc().toIso8601String(),
      }, id: 'm1');
      await encolar(
        TipoColaPresupuesto.registrarLote,
        cierre(ids: ['p1'], monto: 5700),
        id: 'mov1',
      );
      final r = await cola.procesar();
      expect((r.enviados, r.reintentos, r.rechazados), (3, 0, 0));
      expect(servidor.funcionesLlamadas, [
        'ali_agregar_item_simple',
        'ali_marcar_item_simple',
        'ali_registrar_lote_simple',
      ]);
      expect(servidor.lista.single, containsPair('movimiento_id', 'mov1'));
    });

    test('el mismo cierre dos veces en la cola es un solo registro y no '
        'duplica el gasto', () async {
      sembrarLote();
      await encolar(TipoColaPresupuesto.registrarLote, cierre(), id: 'mov1');
      await encolar(TipoColaPresupuesto.registrarLote, cierre(), id: 'mov1');
      expect(await cola.registros(), hasLength(1));
      await cola.procesar();
      expect(servidor.movimientos, hasLength(1));
    });

    test('respuesta perdida: el reenvío con el mismo id devuelve ya_estaba, '
        'sin segundo gasto ni segundo vínculo', () async {
      sembrarLote();
      servidor.perderRespuestas = 1;
      await encolar(TipoColaPresupuesto.registrarLote, cierre(), id: 'mov1');
      var r = await cola.procesar();
      expect((r.enviados, r.reintentos), (0, 1));
      expect((await registro('mov1')).estado, EstadoPendiente.pendiente);
      // El servidor sí lo guardó.
      expect(servidor.movimientos, hasLength(1));
      esperar(const Duration(minutes: 1));
      r = await cola.procesar();
      expect(r.enviados, 1);
      expect(servidor.funcionesLlamadas, hasLength(2));
      expect(servidor.movimientos, hasLength(1));
      expect((await registro('mov1')).estado, EstadoPendiente.enviado);
    });

    test('sin p_monto_esperado no se sube: «Por revisar» sin llamar al '
        'servidor', () async {
      sembrarLote();
      final rg = await procesarCierre(cierre(monto: null));
      expect(rg.estado, EstadoPendiente.rechazado);
      expect(rg.ultimoError, contains('p_monto_esperado'));
      expect(servidor.llamadas, isEmpty);
      expect(servidor.movimientos, isEmpty);
    });

    test('una carga con un parámetro que el servidor no conoce se rechaza '
        'sin llamarlo', () async {
      sembrarLote();
      final rg = await procesarCierre(
        cierre(extra: {'p_importe_centavos': 8100}),
      );
      expect(rg.estado, EstadoPendiente.rechazado);
      expect(rg.ultimoError, contains('p_importe_centavos'));
      expect(servidor.llamadas, isEmpty);
    });

    test('AL001 (un precio cambió): no deja nada, se reintenta con el MISMO '
        'id y entra cuando el total vuelve a coincidir', () async {
      sembrarLote();
      servidor.lista.first['total_centavos'] = 6000; // otro equipo cambió
      var rg = await procesarCierre(cierre());
      expect(rg.estado, EstadoPendiente.pendiente);
      expect(rg.ultimoError, motivoLoteMontoCambio);
      expect(servidor.movimientos, isEmpty);
      expect(servidor.lista.every((f) => f['movimiento_id'] == null), isTrue);
      servidor.lista.first['total_centavos'] = 5700;
      esperar(const Duration(minutes: 1));
      await cola.procesar();
      rg = await registro('mov1');
      expect(rg.estado, EstadoPendiente.enviado);
      expect(servidor.movimientos.keys, ['mov1']);
      expect(
        {for (final l in servidor.llamadas) l.$2['p_movimiento_id']},
        {'mov1'},
      );
    });

    test('AL001 que persiste: tras el plazo pasa a «Por revisar» con el motivo '
        'legible y lo escrito intacto', () async {
      sembrarLote();
      servidor.lista.first['total_centavos'] = 6000;
      await encolar(TipoColaPresupuesto.registrarLote, cierre(), id: 'mov1');
      var vueltas = 0;
      while ((await registro('mov1')).estado == EstadoPendiente.pendiente) {
        await cola.procesar();
        esperar(const Duration(minutes: 1));
        if (++vueltas > 200) fail('nunca se rindió');
      }
      final rg = await registro('mov1');
      expect(rg.estado, EstadoPendiente.rechazado);
      expect(
        rg.intentos,
        const PoliticaReintentos().intentosParaAcumular(plazoLoteCambiado),
      );
      expect(rg.intentos, lessThan(15));
      expect(rg.ultimoError, motivoLoteMontoCambio);
      expect(rg.ultimoError, isNot(contains('Falló')));
      // Lo escrito sigue ahí para reintentar o descartar.
      final carga = jsonDecode(rg.carga) as Map;
      expect(carga['p_ids'], ['p1', 'p2']);
      expect(carga['p_monto_esperado'], 8100);
      expect(servidor.movimientos, isEmpty);
    });

    test('AL010 (el lote cambió en medio): se reintenta con el mismo id y '
        'después entra', () async {
      sembrarLote();
      servidor.fallar(
        'ali_registrar_lote_simple',
        const ErrorForzado('AL010', 'lote_cambio_en_curso'),
      );
      var rg = await procesarCierre(cierre());
      expect(rg.estado, EstadoPendiente.pendiente);
      expect(rg.ultimoError, motivoLoteCambioEnCurso);
      esperar(const Duration(minutes: 1));
      await cola.procesar();
      rg = await registro('mov1');
      expect(rg.estado, EstadoPendiente.enviado);
      expect(servidor.movimientos, hasLength(1));
    });

    test('AL010 que persiste pasa a «Por revisar» con su motivo', () async {
      sembrarLote();
      servidor.fallar(
        'ali_registrar_lote_simple',
        const ErrorForzado('AL010', 'lote_cambio_en_curso'),
        veces: 200,
      );
      await encolar(TipoColaPresupuesto.registrarLote, cierre(), id: 'mov1');
      var vueltas = 0;
      while ((await registro('mov1')).estado == EstadoPendiente.pendiente) {
        await cola.procesar();
        esperar(const Duration(minutes: 1));
        if (++vueltas > 200) fail('nunca se rindió');
      }
      final rg = await registro('mov1');
      expect(rg.estado, EstadoPendiente.rechazado);
      expect(rg.ultimoError, motivoLoteCambioEnCurso);
    });

    test('FN001 (límite de la tarjeta): se reintenta con la política de 24 h '
        'ya existente y luego pasa a «Por revisar»', () async {
      sembrarLote();
      servidor.fallar(
        'ali_registrar_lote_simple',
        const ErrorForzado('FN001', 'limite_tarjeta_excedido'),
        veces: 200,
      );
      await encolar(TipoColaPresupuesto.registrarLote, cierre(), id: 'mov1');
      var vueltas = 0;
      while ((await registro('mov1')).estado == EstadoPendiente.pendiente) {
        await cola.procesar();
        esperar();
        if (++vueltas > 200) fail('nunca se rindió');
      }
      final rg = await registro('mov1');
      expect(rg.estado, EstadoPendiente.rechazado);
      expect(rg.intentos, 57);
      expect(rg.ultimoError, motivoLimiteTarjetaExcedido);
      expect(servidor.movimientos, isEmpty);
    });

    test('FN001 que se resuelve (un abono subió): el reintento con el mismo id '
        'entra', () async {
      sembrarLote();
      servidor.fallar(
        'ali_registrar_lote_simple',
        const ErrorForzado('FN001', 'limite_tarjeta_excedido'),
      );
      var rg = await procesarCierre(cierre());
      expect(rg.estado, EstadoPendiente.pendiente);
      expect(rg.ultimoError, motivoLimiteTarjetaExcedido);
      esperar(const Duration(minutes: 1));
      await cola.procesar();
      expect((await registro('mov1')).estado, EstadoPendiente.enviado);
      expect(servidor.movimientos, hasLength(1));
    });

    test('los rechazos permanentes (AL002 a AL009, 42501, 22023, 55000, '
        '23503) pasan a «Por revisar» al primer intento, con un motivo en '
        'español sin el texto del servidor ni cifras', () async {
      final casos = <(String, String, String)>[
        ('AL002', 'lote_sin_precio', motivoLoteSinPrecio),
        ('AL003', 'lote_no_comprado', motivoLoteNoComprado),
        ('AL004', 'lote_ya_ligado', motivoLoteYaLigado),
        ('AL005', 'lote_renglon_inexistente', motivoLoteRenglonInexistente),
        ('AL006', 'lote_movimiento_otro', motivoLoteMovimientoOtro),
        ('AL007', 'lote_libro_casa_sin_elegir', motivoLoteLibroSinElegir),
        ('AL008', 'lote_cuenta_invalida', motivoLoteCuentaInvalida),
        ('AL009', 'lote_categoria_faltante', motivoLoteCategoriaFaltante),
        ('42501', 'No escribes en el libro de la casa.', motivoLoteSinPermiso),
        ('22023', 'Indica de 1 a 200 productos distintos.', motivoLoteDatos),
        (
          '22023',
          'La fecha de la compra está fuera de lo permitido (hasta 90 días atrás).',
          motivoLoteFecha,
        ),
        ('55000', 'La cuenta no está activa.', motivoLoteCuentaInvalida),
        ('23503', 'Key (cuenta_origen_id)=(caja) is not present', motivoLoteCuentaInvalida),
      ];
      var n = 0;
      for (final (codigo, mensaje, motivo) in casos) {
        final id = 'mov-${n++}';
        servidor.fallar(
          'ali_registrar_lote_simple',
          ErrorForzado(codigo, '$mensaje SECRETO-DEL-SERVIDOR 98765'),
        );
        final rg = await procesarCierre(cierre(movimiento: id));
        expect(rg.estado, EstadoPendiente.rechazado, reason: codigo);
        expect(rg.intentos, 1, reason: codigo);
        expect(rg.ultimoError, motivo, reason: codigo);
        expect(rg.ultimoError, isNot(contains('SECRETO')), reason: codigo);
        expect(rg.ultimoError, isNot(contains(RegExp(r'\d'))), reason: codigo);
        expect(rg.ultimoError, isNot(contains(codigo)), reason: codigo);
        // Lo escrito sigue intacto.
        expect((jsonDecode(rg.carga) as Map)['p_ids'], ['p1', 'p2']);
      }
    });

    test('los motivos del cierre no llevan códigos, cifras ni dinero', () {
      for (final m in [
        motivoLoteMontoCambio,
        motivoLoteCambioEnCurso,
        motivoLoteSinPrecio,
        motivoLoteNoComprado,
        motivoLoteYaLigado,
        motivoLoteRenglonInexistente,
        motivoLoteMovimientoOtro,
        motivoLoteLibroSinElegir,
        motivoLoteCuentaInvalida,
        motivoLoteCategoriaFaltante,
        motivoLoteSinPermiso,
        motivoLoteFecha,
        motivoLoteDatos,
      ]) {
        expect(m, isNot(contains(RegExp(r'\d|\$|AL0|FN0'))), reason: m);
        expect(m.trim(), isNotEmpty);
      }
    });

    test('rechazos que decide el servidor de verdad: producto regresado, sin '
        'precio, ya ligado a otro gasto y producto inexistente', () async {
      servidor.lista
        ..add(comprado('pendiente', marcado: false, total: null))
        ..add(comprado('sin-precio', total: null))
        ..add(comprado('ligado', movimiento: 'otro-mov'))
        ..add(comprado('libre', total: 1000));
      final casos = <String, (List<String>, String)>{
        'a': (['pendiente'], motivoLoteNoComprado),
        'b': (['sin-precio'], motivoLoteSinPrecio),
        'c': (['ligado'], motivoLoteYaLigado),
        'd': (['no-existe'], motivoLoteRenglonInexistente),
      };
      for (final MapEntry(key: id, value: (ids, motivo)) in casos.entries) {
        final rg = await procesarCierre(
          cierre(movimiento: 'mov-$id', ids: ids, monto: 1000),
        );
        expect(rg.estado, EstadoPendiente.rechazado, reason: id);
        expect(rg.ultimoError, motivo, reason: id);
      }
      expect(servidor.movimientos, isEmpty);
      expect(servidor.lista.last['movimiento_id'], isNull);
    });

    test('sin libro de la casa (AL007), sin cuenta del libro (AL008) y sin '
        'categoría (AL009)', () async {
      sembrarLote();
      servidor.tablas['fin_categorias'] = [];
      var rg = await procesarCierre(cierre(movimiento: 'a'));
      expect(rg.ultimoError, motivoLoteCategoriaFaltante);
      servidor.sembrarLibroDeLaCasa();
      rg = await procesarCierre(cierre(movimiento: 'b', cuenta: 'de-otro'));
      expect(rg.ultimoError, motivoLoteCuentaInvalida);
      // Con UN solo libro compartido el servidor lo usa y lo guarda (20261174);
      // AL007 es: ninguno guardado y cero o varios compartidos activos.
      servidor.tablas['ali_ajustes'] = [
        {'hogar_id': hogar, 'libro_casa_id': null},
      ];
      servidor.tablas['fin_libros']!.add({
        'id': 'libro-viaje',
        'nombre': 'Viaje',
        'tipo': 'compartido',
        'activo': true,
      });
      rg = await procesarCierre(cierre(movimiento: 'c'));
      expect(rg.ultimoError, motivoLoteLibroSinElegir);
      expect(rg.ultimoError, isNot(contains('dueño')));
      expect(servidor.movimientos, isEmpty);
    });

    test('quien no cierra compras (42501): la pareja sin el libro de la casa y '
        'el familiar', () async {
      sembrarLote();
      servidor.sinEscribirEnElLibro.add(persona);
      var rg = await procesarCierre(cierre(movimiento: 'a'));
      expect(rg.estado, EstadoPendiente.rechazado);
      expect(rg.ultimoError, motivoLoteSinPermiso);
      servidor.cuentas[persona] = 'familiar';
      rg = await procesarCierre(cierre(movimiento: 'b'));
      expect(rg.ultimoError, motivoLoteSinPermiso);
      expect(servidor.movimientos, isEmpty);
    });

    test('un rechazo permanente se puede reintentar tras corregir la lista y '
        'sube con el mismo id', () async {
      sembrarLote();
      servidor.lista.last['comprado'] = false;
      var rg = await procesarCierre(cierre());
      expect(rg.estado, EstadoPendiente.rechazado);
      expect(rg.ultimoError, motivoLoteNoComprado);
      servidor.lista.last['comprado'] = true;
      await cola.reintentar('mov1');
      await cola.procesar();
      rg = await registro('mov1');
      expect(rg.estado, EstadoPendiente.enviado);
      expect(servidor.movimientos.keys, ['mov1']);
    });

    test('es personal: nunca con el origen «tablet de la casa» (D14, D28)',
        () async {
      expect(
        () => cola.encolar(
          tipo: TipoColaPresupuesto.registrarLote,
          carga: cierre(),
          id: 'mov1',
          personaId: persona,
          origen: OrigenRegistro.tabletCasa,
        ),
        throwsArgumentError,
      );
      expect(await cola.registros(), isEmpty);
      // Y un registro viejo con ese origen no sube ni llama al servidor.
      final enviador = EnviadorSupabase(
        cliente,
        tablas: const {},
        rpcs: rpcsDePresupuesto,
      );
      await expectLater(
        enviador.enviar(
          PeticionEnvio(
            id: 'mov1',
            tipo: TipoColaPresupuesto.registrarLote,
            carga: cierre(),
            creadoEn: ahora,
            intento: 1,
            personaId: persona,
            origen: OrigenRegistro.tabletCasa,
          ),
        ),
        throwsA(isA<RechazoEnvio>()),
      );
      expect(servidor.llamadas, isEmpty);
    });

    test('«Por revisar» lo nombra sin dinero ni nombres', () {
      final d = descripcionPresupuesto(
        TipoColaPresupuesto.registrarLote,
        jsonEncode(cierre()),
      )!;
      expect(d, 'Presupuesto de comida · Cerrar la compra de la lista');
      expect(d, isNot(contains('8100')));
    });

    test('ali_vincular_lote_simple sigue sirviendo para reparar un gasto que '
        'ya existe', () async {
      servidor.lista.add(comprado('p1', total: 5700));
      servidor.movimientos['mov-a-mano'] = {
        'id': 'mov-a-mano',
        'tipo': 'gasto',
        'libro_origen_id': 'libro-casa',
        'monto_centavos': 5700,
      };
      await encolar(TipoColaPresupuesto.vincularLote, {
        'p_hogar_id': hogar,
        'p_movimiento_id': 'mov-a-mano',
        'p_ids': ['p1'],
      }, id: 'rep1');
      await cola.procesar();
      expect((await registro('rep1')).estado, EstadoPendiente.enviado);
      expect(servidor.lista.single, containsPair('movimiento_id', 'mov-a-mano'));
    });
  });

  group('errores del servidor', () {
    test('un rechazo permanente pasa a «Por revisar» sin perder lo escrito y '
        'sin el texto del servidor', () async {
      servidor.fallar(
        'ali_agregar_item_simple',
        const ErrorForzado(
          '22023',
          'El precio va en centavos, mayor que cero y de hasta \$100,000.00. '
              'Recibido \$12,345.67 de Leche.',
        ),
      );
      await encolar(
        TipoColaPresupuesto.agregarItem,
        agregar('p1', nombre: 'Leche', precio: 1234567),
        id: 'p1',
      );
      final r = await cola.procesar();
      expect((r.enviados, r.reintentos, r.rechazados), (0, 0, 1));
      final rg = await registro('p1');
      expect(rg.estado, EstadoPendiente.rechazado);
      expect(rg.ultimoError, isNot(contains('12,345')));
      expect(rg.ultimoError, isNot(contains('Recibido')));
      expect(rg.ultimoError, isNot(contains('22023')));
      expect(rg.ultimoError, contains('cumplen las reglas'));
      // Lo escrito se conserva tal cual para revisarlo o reintentarlo.
      final carga = jsonDecode(rg.carga) as Map;
      expect(carga['p_nombre'], 'Leche');
      expect(carga['p_precio_unitario_centavos'], 1234567);
      expect(await cola.requierenAtencion(personaId: persona), hasLength(1));
      // Reintentarlo lo manda otra vez (ahora sin el error forzado).
      await cola.reintentar('p1');
      await cola.procesar();
      expect((await registro('p1')).estado, EstadoPendiente.enviado);
    });

    test('sin permiso (42501): motivo en español y a «Por revisar»', () async {
      servidor.cuentas['maestra'] = 'maestra';
      final c = await servidor.cliente('maestra');
      final otraCola = ColaSinConexion(
        base: base,
        enviador: EnviadorSupabase(c, tablas: const {}, rpcs: rpcsDePresupuesto),
        reloj: () => ahora,
      );
      await otraCola.encolar(
        tipo: TipoColaPresupuesto.agregarItem,
        carga: agregar('p9'),
        id: 'p9',
        personaId: 'maestra',
      );
      final r = await otraCola.procesar();
      expect(r.rechazados, 1);
      final rg = (await otraCola.registros()).single;
      expect(rg.ultimoError, motivoPresupuestoSinPermiso);
      expect(servidor.lista, isEmpty);
      await c.dispose();
    });

    test('la función no existe en el servidor (PGRST202): motivo de '
        'versiones, sin perder lo escrito', () async {
      servidor.fallar(
        'ali_borrar_item_simple',
        const ErrorForzado(
          'PGRST202',
          'Could not find the function public.ali_borrar_item_simple(p_id)',
          estado: 404,
        ),
      );
      await encolar(TipoColaPresupuesto.borrarItem, {'p_id': 'p1'}, id: 'b1');
      await cola.procesar();
      final rg = await registro('b1');
      expect(rg.estado, EstadoPendiente.rechazado);
      expect(rg.ultimoError, motivoPresupuestoVersiones);
      expect(jsonDecode(rg.carga), {'p_id': 'p1'});
    });

    test('una carga con un parámetro de más se rechaza sin mostrar valores y '
        'sin llamar al servidor', () async {
      await encolar(TipoColaPresupuesto.agregarItem, {
        ...agregar('p1'),
        'p_precio_total': 987654,
      }, id: 'p1');
      await cola.procesar();
      final rg = await registro('p1');
      expect(rg.estado, EstadoPendiente.rechazado);
      expect(rg.ultimoError, contains('p_precio_total'));
      expect(rg.ultimoError, isNot(contains('987654')));
      expect(servidor.llamadas, isEmpty);
    });

    test('una carga sin un parámetro obligatorio se rechaza sin llamar al '
        'servidor', () async {
      await encolar(TipoColaPresupuesto.fijarMonto, {
        'p_hogar_id': hogar,
        'p_semana': '2026-12-07',
      }, id: 'f1');
      await cola.procesar();
      final rg = await registro('f1');
      expect(rg.estado, EstadoPendiente.rechazado);
      expect(rg.ultimoError, contains('p_monto_centavos'));
      expect(servidor.llamadas, isEmpty);
    });

    test('servidor caído: se reintenta, no se rechaza ni se pierde', () async {
      servidor.caido = true;
      await encolar(TipoColaPresupuesto.agregarItem, agregar('p1'), id: 'p1');
      var r = await cola.procesar();
      expect((r.enviados, r.reintentos, r.rechazados), (0, 1, 0));
      expect((await registro('p1')).estado, EstadoPendiente.pendiente);
      servidor.caido = false;
      esperar(const Duration(minutes: 1));
      r = await cola.procesar();
      expect(r.enviados, 1);
      expect(servidor.lista, hasLength(1));
    });

    test('P0002 (el producto aún no existe): se reintenta 24 horas y después '
        'pasa a «Por revisar» con un motivo legible', () async {
      await encolar(TipoColaPresupuesto.marcarItem, {
        'p_id': 'p-fantasma',
        'p_precio_unitario_centavos': 3000,
        'p_comprado_en': ahora.toUtc().toIso8601String(),
      }, id: 'm1');
      var r = await cola.procesar();
      expect((r.reintentos, r.rechazados), (1, 0));
      var rg = await registro('m1');
      expect(rg.estado, EstadoPendiente.pendiente);
      // Si el alta aparece (otro equipo la sube), el cambio entra.
      servidor.lista.add({
        'id': 'p-fantasma',
        'hogar_id': hogar,
        'semana': '2026-12-07',
        'nombre': 'Pan',
        'cantidad_milesimas': 1000,
        'precio_unitario_centavos': null,
        'agregado_por': persona,
        'agregado_en': ahora.toUtc().toIso8601String(),
        'comprado': false,
        'comprado_en': null,
        'comprado_por': null,
        'movimiento_id': null,
        'total_centavos': null,
      });
      esperar();
      r = await cola.procesar();
      expect(r.enviados, 1);
      expect(servidor.lista.single, containsPair('comprado', true));
    });

    test('P0002 que nunca se resuelve: tras unos 57 intentos (24 h) queda en '
        '«Por revisar» con el motivo ya redactado', () async {
      await encolar(TipoColaPresupuesto.regresarItem, {'p_id': 'nada'}, id: 'r1');
      var vueltas = 0;
      while ((await registro('r1')).estado == EstadoPendiente.pendiente) {
        await cola.procesar();
        esperar();
        if (++vueltas > 200) fail('nunca se rindió');
      }
      final rg = await registro('r1');
      expect(rg.estado, EstadoPendiente.rechazado);
      expect(rg.intentos, 57);
      expect(rg.ultimoError, motivoPresupuestoAusente);
      expect(rg.ultimoError, isNot(contains('Falló')));
    });

    test('el 23505 (id de otra persona) y el tope (54000) tienen su motivo',
        () async {
      servidor
        ..fallar(
          'ali_agregar_item_simple',
          const ErrorForzado('23505', 'El identificador del producto ya está en uso.'),
        )
        ..fallar(
          'ali_agregar_item_simple',
          const ErrorForzado('54000', 'Llegaste al tope de 2000 productos.'),
        );
      await encolar(TipoColaPresupuesto.agregarItem, agregar('p1'), id: 'p1');
      await encolar(TipoColaPresupuesto.agregarItem, agregar('p2', nombre: 'Pan'), id: 'p2');
      await cola.procesar();
      expect((await registro('p1')).ultimoError, motivoPresupuestoIdEnUso);
      expect((await registro('p2')).ultimoError, motivoPresupuestoTope);
    });

    test('vincular: cada mensaje del servidor tiene su motivo, ninguno copia '
        'el texto ni las cifras', () async {
      final casos = <String, String>{
        'La suma de los productos no es el monto del movimiento: 5700 contra 9999.':
            'ya no es el monto del gasto',
        'El dueño aún no elige el libro compartido de las compras de la casa.':
            'Falta elegir el libro',
        'Algún producto ya está en otro movimiento de Finanzas.':
            'ya está ligado a otro gasto',
      };
      var n = 0;
      for (final MapEntry(key: mensaje, value: esperado) in casos.entries) {
        servidor.fallar(
          'ali_vincular_lote_simple',
          ErrorForzado('22023', mensaje),
        );
        final id = 'v${n++}';
        await encolar(TipoColaPresupuesto.vincularLote, {
          'p_hogar_id': hogar,
          'p_movimiento_id': 'mov-$id',
          'p_ids': ['p1'],
        }, id: id);
        await cola.procesar();
        final rg = await registro(id);
        expect(rg.estado, EstadoPendiente.rechazado);
        expect(rg.ultimoError, contains(esperado));
        expect(rg.ultimoError, isNot(contains('5700')));
        expect(rg.ultimoError, isNot(contains('9999')));
      }
    });
  });

  test('lo del presupuesto nunca se registra con el origen «tablet de la '
      'casa» (D14, D28)', () async {
    expect(
      () => cola.encolar(
        tipo: TipoColaPresupuesto.agregarItem,
        carga: agregar('p1'),
        id: 'p1',
        personaId: persona,
        origen: OrigenRegistro.tabletCasa,
      ),
      throwsArgumentError,
    );
    expect(await cola.registros(), isEmpty);
  });

  test('un registro viejo de la tablet de la casa no sube ni toca el '
      'servidor', () async {
    await base
        .into(base.pendientes)
        .insert(
          PendientesCompanion.insert(
            id: 'viejo',
            tipo: TipoColaPresupuesto.agregarItem,
            carga: jsonEncode(agregar('viejo')),
            creadoEn: ahora,
            estado: EstadoPendiente.pendiente,
            personaId: const Value(persona),
            origen: const Value(OrigenRegistro.tabletCasa),
          ),
        );
    final enviador = EnviadorSupabase(cliente, tablas: const {}, rpcs: rpcsDePresupuesto);
    expect(
      () => enviador.enviar(
        PeticionEnvio(
          id: 'viejo',
          tipo: TipoColaPresupuesto.agregarItem,
          carga: agregar('viejo'),
          creadoEn: ahora,
          intento: 1,
          personaId: persona,
          origen: OrigenRegistro.tabletCasa,
        ),
      ),
      throwsA(isA<RechazoEnvio>()),
    );
    expect(servidor.llamadas, isEmpty);
  });
}
