// El repositorio del presupuesto de comida contra el servidor simulado (que toma
// las firmas de las migraciones) y la cola sin conexión: lo que se escribe se ve
// al instante aunque no haya señal, sube solo al volver sin duplicar, y cada
// cuenta ve y hace solo lo que le toca (D5).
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
    String nombre,
    int milesimas,
    int? precio,
  ) => b.repo
      .agregar(
        id: id,
        nombre: nombre,
        cantidadMilesimas: milesimas,
        precioUnitarioCentavos: precio,
        semana: lunes,
        agregadoEn: ahora,
      )
      .then((_) {});

  /// La lista de ejemplo de la especificación (criterio 2): 28088 comprometidos
  /// y un producto sin precio.
  Future<void> listaDeEjemplo(_Banco b) async {
    await agregar(b, 'leche', 'Leche', 2000, 2850);
    await agregar(b, 'jitomate', 'Jitomate', 1000, 2400);
    await agregar(b, 'pollo', 'Pollo', 1000, 11238);
    await agregar(b, 'tortillas', 'Tortillas', 1000, 2400);
    await agregar(b, 'arroz', 'Arroz', 1000, 6350);
    await agregar(b, 'pan', 'Pan', 1000, null);
  }

  group('lectura', () {
    test('la lista de ejemplo suma 28088 y deja 121912; «dentro»', () async {
      final b = await telefono('ana', 'dueno');
      await b.repo.fijarMonto(lunes, 150000);
      await listaDeEjemplo(b);
      expect(await b.cola.contarPendientes(), 0, reason: 'todo subió');
      final r = await b.repo.resumen(lunes);
      expect(r.comprometidoCentavos, 28088);
      expect(r.restanteCentavos, 121912);
      expect(r.sinPrecio, 1);
      expect(r.estado, dom.EstadoPresupuesto.dentro);
      expect(servidor.funcionesLlamadas, contains('ali_resumen_presupuesto_simple'));
      expect(await b.repo.items(), hasLength(6));
    });

    test('el resumen sabe del menú por ingrediente (lo calcula el servidor)',
        () async {
      final b = await telefono('ana', 'dueno');
      await b.repo.fijarMonto(lunes, 150000);
      await agregar(b, 'leche', 'Leche', 2000, 2850);
      servidor
        ..menuGastado = 1000
        ..menuPorComprar = 2000;
      final r = await b.repo.resumen(lunes);
      expect(r.comprometidoCentavos, 5700 + 3000);
      expect(r.restanteCentavos, 150000 - 8700);
    });

    test('el familiar con Papá conectado ve la lista y solo el indicador',
        () async {
      final dueno = await telefono('ana', 'dueno');
      await dueno.repo.fijarMonto(lunes, 150000);
      await listaDeEjemplo(dueno);
      final fam = await telefono('abu', 'familiar', papa: true);
      expect(await fam.repo.items(), hasLength(6));
      expect(await fam.repo.estado(lunes), dom.EstadoPresupuesto.dentro);
      // Las cifras no son suyas: ni el servicio las pide ni el servidor las da.
      final vista = await fam.servicio.vista(lunes);
      expect(vista.resumen, isNull);
      await expectLater(
        () => fam.cliente.rpc('ali_resumen_presupuesto_simple', params: {
          'p_hogar_id': 'hogar-1',
          'p_semana': '2026-12-07',
        }),
        throwsA(isA<PostgrestException>()),
      );
    });

    test('sin Papá conectado el familiar no ve nada', () async {
      final dueno = await telefono('ana', 'dueno');
      await agregar(dueno, 'leche', 'Leche', 1000, 2850);
      final fam = await telefono('abu', 'familiar');
      expect(await fam.repo.items(), isEmpty);
    });

    test('la cuenta maestra lee todo y no escribe: su cambio queda en «Por '
        'revisar» y no toca el servidor', () async {
      final dueno = await telefono('ana', 'dueno');
      await agregar(dueno, 'leche', 'Leche', 1000, 2850);
      final maestra = await telefono('mae', 'maestra');
      expect(await maestra.repo.items(), hasLength(1));
      expect((await maestra.repo.resumen(lunes)).comprometidoCentavos, 2850);
      await agregar(maestra, 'x', 'Pan', 1000, 1000);
      final atencion = await maestra.cola.requierenAtencion(personaId: 'mae');
      expect(atencion, hasLength(1));
      expect(atencion.single.ultimoError, motivoPresupuestoSinPermiso);
      expect(servidor.lista, hasLength(1));
    });

    test('lo del otro hogar no se lee ni se mezcla', () async {
      final b = await telefono('ana', 'dueno');
      await agregar(b, 'leche', 'Leche', 1000, 2850);
      // El resumen y las escrituras llevan siempre el hogar propio.
      for (final (_, p) in servidor.llamadas) {
        if (p.containsKey('p_hogar_id')) expect(p['p_hogar_id'], 'hogar-1');
      }
    });
  });

  group('escritura y cola', () {
    test('agregar sin señal se ve al instante, suma y sube solo al volver, '
        'sin duplicar', () async {
      final b = await telefono('ana', 'dueno');
      await b.repo.fijarMonto(lunes, 150000);
      await agregar(b, 'leche', 'Leche', 2000, 2850);
      await b.repo.items(); // con señal: la copia recuerda la lista
      servidor.caido = true;
      await agregar(b, 'pan', 'Pan', 1000, 1500);
      // Sin señal: se ve en la lista y cuenta en el resumen.
      final items = await b.repo.items();
      expect(items.map((i) => i.nombre), containsAll(['Leche', 'Pan']));
      final r = await b.repo.resumen(lunes);
      expect(r.comprometidoCentavos, 5700 + 1500);
      expect(r.restanteCentavos, 150000 - 7200);
      expect(await b.cola.contarPendientes(), 1);
      expect(servidor.lista, hasLength(1));

      servidor.caido = false;
      ahora = ahora.add(const Duration(minutes: 1));
      await b.cola.procesar();
      expect(await b.cola.contarPendientes(), 0);
      expect(servidor.lista, hasLength(2));
      // Procesar otra vez no duplica nada.
      await b.cola.procesar();
      expect(servidor.lista, hasLength(2));
      expect((await b.repo.items()), hasLength(2));
    });

    test('marcar comprado, regresar, editar y borrar', () async {
      final b = await telefono('ana', 'dueno');
      await agregar(b, 'leche', 'Leche', 2000, 2850);
      await b.repo.marcar('leche', precioUnitarioCentavos: 3000, compradoEn: ahora);
      expect(servidor.lista.single, containsPair('comprado', true));
      expect(servidor.lista.single, containsPair('total_centavos', 6000));
      await b.repo.regresar('leche');
      expect(servidor.lista.single, containsPair('comprado', false));
      await b.repo.editar('leche', nombre: 'Leche light', quitarPrecio: true);
      expect(servidor.lista.single, containsPair('nombre', 'Leche light'));
      expect(servidor.lista.single, containsPair('precio_unitario_centavos', null));
      expect(await b.repo.borrar('leche'), isTrue);
      expect(servidor.lista, isEmpty);
      expect(await b.repo.borrar('leche'), isFalse);
    });

    test('las reglas del dominio se aplican antes de guardar nada en la cola',
        () async {
      final b = await telefono('ana', 'dueno');
      await expectLater(
        () => agregar(b, 'x', '   ', 1000, 100),
        throwsA(isA<dom.ErrorPresupuestoSimple>()),
      );
      await expectLater(
        () => b.repo.marcar('no-existe', compradoEn: ahora),
        throwsA(isA<dom.ErrorPresupuestoSimple>()),
      );
      expect(await b.cola.registros(), isEmpty);
    });

    test('quitar el monto: avisa si lo había; una semana pasada no se quita',
        () async {
      final b = await telefono('ana', 'dueno');
      await b.repo.fijarMonto(lunes, 150000);
      expect(await b.repo.quitarMonto(lunes), isTrue);
      expect(servidor.montos, isEmpty);
      expect(await b.repo.quitarMonto(lunes), isFalse);
      await expectLater(
        () => b.repo.quitarMonto(DateTime.utc(2026, 11, 30)),
        throwsA(isA<dom.ErrorPresupuestoSimple>()),
      );
    });

    test('un cambio que el servidor rechaza queda en «Por revisar» con lo '
        'escrito; reintentarlo lo sube', () async {
      final b = await telefono('ana', 'dueno');
      servidor.fallar(
        'ali_agregar_item_simple',
        const ErrorForzado('22023', 'La cantidad es mayor que cero y de hasta 9,999.999.'),
      );
      await agregar(b, 'leche', 'Leche', 2000, 2850);
      final atencion = await b.cola.requierenAtencion(personaId: 'ana');
      expect(atencion, hasLength(1));
      expect(
        (jsonDecode(atencion.single.carga) as Map)['p_nombre'],
        'Leche',
      );
      expect(atencion.single.ultimoError, isNot(contains('9,999')));
      await b.cola.reintentar('leche');
      await b.cola.procesar();
      expect(servidor.lista, hasLength(1));
    });

    test('el cambio de otra persona no se ve en mi lista sin subir', () async {
      final ana = await telefono('ana', 'dueno');
      servidor.caido = true;
      await agregar(ana, 'leche', 'Leche', 1000, 2850);
      servidor.caido = false;
      // Un segundo teléfono (otra persona, misma base local compartida por la
      // tablet) no ve lo pendiente de Ana.
      final bea = await telefono('bea', 'pareja', baseExistente: ana.base);
      expect(await bea.repo.items(), isEmpty);
      expect(await ana.repo.items(), hasLength(1));
    });
  });

  group('sin señal', () {
    test('con copia local se ve lo último que se supo, más lo pendiente',
        () async {
      final b = await telefono('ana', 'dueno');
      await b.repo.fijarMonto(lunes, 150000);
      await listaDeEjemplo(b);
      await b.repo.items(); // con señal: la copia recuerda la lista
      await b.repo.resumen(lunes);
      await b.repo.estado(lunes);
      servidor.caido = true;
      expect(await b.repo.items(), hasLength(6));
      final r = await b.repo.resumen(lunes);
      expect(r.restanteCentavos, 121912);
      expect(await b.repo.estado(lunes), dom.EstadoPresupuesto.dentro);
    });

    test('sin copia y sin señal: un aviso honesto, no una lista vacía',
        () async {
      final b = await telefono('ana', 'dueno');
      servidor.caido = true;
      await expectLater(
        () => b.repo.items(),
        throwsA(
          isA<dom.ErrorPresupuestoSimple>().having(
            (e) => e.mensaje,
            'mensaje',
            contains('conexión'),
          ),
        ),
      );
    });

    test('la copia local está en el almacén seguro por persona y nunca en la '
        'base de la cola', () async {
      final b = await telefono('ana', 'dueno');
      await agregar(b, 'leche', 'Leche', 1000, 2850);
      await b.repo.items();
      final claves = await b.almacen.claves();
      expect(claves, contains('alimentacion.copia.ana'));
      final otraPersona = await telefono('bea', 'pareja');
      expect(
        await otraPersona.almacen.leer('alimentacion.copia.ana'),
        isNull,
        reason: 'cada teléfono guarda lo suyo',
      );
    });

    test('los errores de lectura no muestran el texto del servidor', () async {
      final b = await telefono('ana', 'dueno');
      servidor.fallar(
        'ali_lista_simple',
        const ErrorForzado('XX000', 'Detalle interno: tabla con \$99,999.99'),
      );
      Object? error;
      try {
        await b.repo.items();
      } catch (e) {
        error = e;
      }
      expect(error, isA<dom.ErrorPresupuestoSimple>());
      final mensaje = (error! as dom.ErrorPresupuestoSimple).mensaje;
      expect(mensaje, isNot(contains('99,999')));
      expect(mensaje, isNot(contains('XX000')));
    });
  });

  group('cierre de la compra', () {
    Future<_Banco> conCompra() async {
      final b = await telefono('ana', 'dueno');
      await agregar(b, 'leche', 'Leche', 2000, 2850);
      await agregar(b, 'pollo', 'Pollo', 1000, 11238);
      await b.repo.marcar('leche', compradoEn: ahora);
      await b.repo.marcar('pollo', compradoEn: ahora);
      return b;
    }

    /// Lo que hace la hoja de confirmación: toma el lote que se ve y lo cierra.
    Future<ResultadoRegistroLote> cerrar(
      _Banco b, {
      String cuenta = 'caja',
    }) async => b.servicio.registrarCompraEnFinanzas(
      semana: lunes,
      cuentaPagoId: cuenta,
      confirmado: (await b.servicio.vista(lunes)).lote,
    );

    List<(String, Map<String, Object?>)> cierres() => [
      for (final l in servidor.llamadas)
        if (l.$1 == 'ali_registrar_lote_simple') l,
    ];

    test('registra UN gasto y liga los productos con UNA sola función, de '
        'punta a punta', () async {
      final b = await conCompra();
      final opciones = await b.servicio.opcionesDeCierre();
      expect(opciones.libro!.id, 'libro-casa');
      expect(opciones.cuentas.single.id, 'caja');
      final r = await cerrar(b);
      expect(r.productos, 2);
      expect(r.totalCentavos, 5700 + 11238);
      expect(r.pendienteDeSubir, isFalse);
      expect(servidor.movimientos, hasLength(1));
      final mov = servidor.movimientos.values.single;
      expect(mov['monto_centavos'], 16938);
      expect(mov['cuenta_destino_id'], 'gasto-ali');
      expect(mov['tipo'], 'gasto');
      expect(servidor.lista.every((f) => f['movimiento_id'] == mov['id']), isTrue);
      // Una sola llamada de cierre, con el id del teléfono y el total
      // confirmado; nada por la cola de Finanzas ni un vínculo aparte.
      final c = cierres().single.$2;
      expect(c['p_movimiento_id'], r.movimientoId);
      expect(mov['id'], r.movimientoId);
      expect(c['p_monto_esperado'], 16938);
      expect(c['p_cuenta_origen_id'], 'caja');
      expect(c['p_ids'], unorderedEquals(['leche', 'pollo']));
      expect(c['p_fecha'], '2026-12-10');
      expect(servidor.funcionesLlamadas, isNot(contains('ali_vincular_lote_simple')));
      expect(
        [
          for (final p in servidor.peticiones)
            if (p.metodo == 'POST' && p.tabla == 'fin_movimientos') p,
        ],
        isEmpty,
      );
      expect(
        [
          for (final x in await b.cola.registros())
            if (x.tipo == TiposCola.movimiento) x,
        ],
        isEmpty,
      );
      // Ya ligados: no hay otro lote por registrar.
      final vista = await b.servicio.vista(lunes);
      expect(vista.lote.productos, 0);
    });

    test('sin señal al cerrar: avisa que necesita señal y no deja nada a '
        'medias en la cola', () async {
      final b = await conCompra();
      final confirmado = (await b.servicio.vista(lunes)).lote;
      servidor.caido = true;
      await expectLater(
        () => b.servicio.registrarCompraEnFinanzas(
          semana: lunes,
          cuentaPagoId: 'caja',
          confirmado: confirmado,
        ),
        throwsA(
          isA<dom.ErrorPresupuestoSimple>().having(
            (e) => e.mensaje,
            'mensaje',
            contains('señal'),
          ),
        ),
      );
      servidor.caido = false;
      expect(servidor.movimientos, isEmpty);
      final cierre = [
        for (final r in await b.cola.registros())
          if (r.tipo == TiposCola.movimiento ||
              r.tipo == TipoColaPresupuesto.vincularLote ||
              r.tipo == TipoColaPresupuesto.registrarLote)
            r,
      ];
      expect(cierre, isEmpty);
    });

    test('si la señal se va justo al enviar, queda guardado (pendiente) y al '
        'volver sube con el MISMO id: un gasto, un vínculo', () async {
      final b = await conCompra();
      servidor.fallar(
        'ali_registrar_lote_simple',
        const ErrorForzado('PGRST000', 'sin conexión con la base', estado: 503),
      );
      final r = await cerrar(b);
      expect(r.pendienteDeSubir, isTrue);
      expect(r.productos, 2);
      expect(servidor.movimientos, isEmpty);
      final registro = (await b.cola.registros()).singleWhere(
        (x) => x.tipo == TipoColaPresupuesto.registrarLote,
      );
      expect(registro.id, r.movimientoId);
      expect(registro.estado, EstadoPendiente.pendiente);
      // Mientras tanto, la lista ya los ve ligados (no se ofrece otro cierre).
      final items = await b.repo.items();
      expect(items.where((i) => i.movimientoId != null), hasLength(2));
      expect((await b.servicio.vista(lunes)).lote.productos, 0);
      ahora = ahora.add(const Duration(minutes: 2));
      await b.cola.procesar();
      expect(servidor.movimientos.keys, [r.movimientoId]);
      expect(servidor.lista.every((f) => f['movimiento_id'] == r.movimientoId), isTrue);
      expect(await b.cola.contarPendientes(), 0);
      expect(
        {for (final c in cierres()) c.$2['p_movimiento_id']},
        {r.movimientoId},
      );
    });

    test('si otro equipo cambió un precio entre lo confirmado y lo que hay, no '
        'se registra nada y se pide revisar (sin llamar al servidor)', () async {
      final b = await conCompra();
      final confirmado = (await b.servicio.vista(lunes)).lote;
      servidor.lista.first['precio_unitario_centavos'] = 3000;
      servidor.lista.first['total_centavos'] = 6000;
      await expectLater(
        () => b.servicio.registrarCompraEnFinanzas(
          semana: lunes,
          cuentaPagoId: 'caja',
          confirmado: confirmado,
        ),
        throwsA(
          isA<dom.ErrorPresupuestoSimple>().having(
            (e) => e.mensaje,
            'mensaje',
            allOf(contains('cambió'), isNot(contains('6000'))),
          ),
        ),
      );
      expect(cierres(), isEmpty);
      expect(servidor.movimientos, isEmpty);
      expect(
        [
          for (final x in await b.cola.registros())
            if (x.tipo == TipoColaPresupuesto.registrarLote) x,
        ],
        isEmpty,
      );
    });

    test('AL001 en el servidor (el precio cambió justo en medio): queda para '
        'reintentar con el mismo id y entra cuando el total coincide',
        () async {
      final b = await conCompra();
      servidor.fallar(
        'ali_registrar_lote_simple',
        const ErrorForzado('AL001', 'lote_monto_cambio'),
      );
      final r = await cerrar(b);
      expect(r.pendienteDeSubir, isTrue);
      final registro = (await b.cola.registros()).singleWhere(
        (x) => x.tipo == TipoColaPresupuesto.registrarLote,
      );
      expect(registro.estado, EstadoPendiente.pendiente);
      expect(registro.ultimoError, motivoLoteMontoCambio);
      expect(servidor.movimientos, isEmpty);
      ahora = ahora.add(const Duration(minutes: 1));
      await b.cola.procesar();
      expect(servidor.movimientos.keys, [r.movimientoId]);
      expect({for (final c in cierres()) c.$2['p_movimiento_id']}, {r.movimientoId});
    });

    test('un rechazo permanente del servidor se avisa AL MOMENTO con su motivo, '
        'queda en «Por revisar» con lo escrito, y se puede cerrar de nuevo con '
        'otro id', () async {
      final b = await conCompra();
      servidor.fallar(
        'ali_registrar_lote_simple',
        const ErrorForzado('AL003', 'lote_no_comprado SECRETO 16938'),
      );
      Object? error;
      try {
        await cerrar(b);
      } catch (e) {
        error = e;
      }
      expect(error, isA<dom.ErrorPresupuestoSimple>());
      final mensaje = (error! as dom.ErrorPresupuestoSimple).mensaje;
      expect(mensaje, motivoLoteNoComprado);
      expect(mensaje, isNot(contains('SECRETO')));
      expect(mensaje, isNot(contains('16938')));
      expect(servidor.movimientos, isEmpty);
      final rechazado = (await b.cola.registros()).singleWhere(
        (x) => x.tipo == TipoColaPresupuesto.registrarLote,
      );
      expect(rechazado.estado, EstadoPendiente.rechazado);
      final carga = jsonDecode(rechazado.carga) as Map;
      expect(carga['p_ids'], unorderedEquals(['leche', 'pollo']));
      expect(carga['p_monto_esperado'], 16938);
      // La lista NO se ve ligada por un cierre rechazado.
      expect((await b.servicio.vista(lunes)).lote.productos, 2);
      // Otro intento (ya sin el problema) usa otro id y entra: un solo gasto.
      final r = await cerrar(b);
      expect(r.movimientoId, isNot(rechazado.id));
      expect(servidor.movimientos.keys, [r.movimientoId]);
    });

    test('con cambios de esos productos sin subir, no cierra: espera a que '
        'suban (si no, el servidor los vería sin comprar)', () async {
      final b = await conCompra();
      await agregar(b, 'pan', 'Pan', 1000, 2400);
      servidor.fallar(
        'ali_marcar_item_simple',
        const ErrorForzado('PGRST000', 'sin conexión con la base', estado: 503),
      );
      await b.repo.marcar('pan', compradoEn: ahora);
      expect(
        (await b.cola.registros()).any(
          (x) =>
              x.tipo == TipoColaPresupuesto.marcarItem &&
              x.estado == EstadoPendiente.pendiente,
        ),
        isTrue,
      );
      await expectLater(
        () => cerrar(b),
        throwsA(
          isA<dom.ErrorPresupuestoSimple>().having(
            (e) => e.mensaje,
            'mensaje',
            contains('sin subir'),
          ),
        ),
      );
      expect(cierres(), isEmpty);
      // Cuando suben, el cierre pasa con los tres.
      ahora = ahora.add(const Duration(minutes: 2));
      await b.cola.procesar();
      final r = await cerrar(b);
      expect(r.productos, 3);
      expect(servidor.movimientos.values.single['monto_centavos'], 16938 + 2400);
    });

    test('pedir el vínculo de reparación dos veces no lo duplica en la cola',
        () async {
      final b = await conCompra();
      // Un gasto que ya existe (hecho antes o a mano) y que no se ligó.
      servidor.movimientos['mov-a'] = {
        'id': 'mov-a',
        'tipo': 'gasto',
        'libro_origen_id': 'libro-casa',
        'monto_centavos': 16938,
      };
      await b.repo.vincularLote('mov-a', ['leche', 'pollo']);
      await b.repo.vincularLote('mov-a', ['leche', 'pollo']);
      final vinculos = [
        for (final r in await b.cola.registros())
          if (r.tipo == TipoColaPresupuesto.vincularLote) r,
      ];
      expect(vinculos, hasLength(1));
      expect(
        servidor.funcionesLlamadas.where((f) => f == 'ali_vincular_lote_simple'),
        hasLength(1),
      );
      expect(servidor.lista.every((f) => f['movimiento_id'] == 'mov-a'), isTrue);
    });

    test('la cuenta de pago tiene que ser del libro de la casa', () async {
      final b = await conCompra();
      await expectLater(
        () => cerrar(b, cuenta: 'cuenta-ajena'),
        throwsA(isA<dom.ErrorPresupuestoSimple>()),
      );
      expect(servidor.movimientos, isEmpty);
      expect(cierres(), isEmpty);
    });

    test('quien no cierra compras (familiar) no llega a la cola', () async {
      await conCompra();
      final f = await telefono('luis', 'familiar', papa: true);
      await expectLater(
        () => f.servicio.registrarCompraEnFinanzas(
          semana: lunes,
          cuentaPagoId: 'caja',
          confirmado: const dom.LotePorRegistrar(
            ids: ['leche'],
            totalCentavos: 5700,
            sinPrecio: 0,
          ),
        ),
        throwsA(isA<PermisoDenegado>()),
      );
      expect(cierres(), isEmpty);
    });
  });
}
