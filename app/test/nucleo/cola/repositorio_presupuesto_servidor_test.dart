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
import 'package:gravity/modulos/alimentacion/datos/libro_casa.dart'
    show ErrorLibroCasaPorElegir;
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

  group('monto por persona y umbral «Ya casi» (decisión del 11/dic/2026)', () {
    Future<void> personas() async {
      servidor.tablas['personas'] = [
        {'id': 'ana', 'nombre_visible': 'Ana'},
        {'id': 'bea', 'nombre_visible': 'Bea'},
      ];
    }

    Iterable<(String, Map<String, Object?>)> fijados() => servidor.llamadas
        .where((l) => l.$1 == 'ali_fijar_monto_semanal');

    test('el monto propio y el umbral suben por la cola con p_persona_id y '
        'p_umbral_cerca_pb; el del hogar no los lleva', () async {
      final b = await telefono('ana', 'dueno');
      await b.servicio.fijarMonto(lunes, 150000);
      await b.servicio.fijarMonto(
        lunes,
        50000,
        personaId: 'ana',
        umbralCercaPuntosBase: 2500,
      );
      expect(await b.cola.contarPendientes(), 0, reason: 'todo subió');
      expect(servidor.montos, hasLength(2));
      final hogar = servidor.montos.firstWhere((m) => m['persona_id'] == null);
      final propio = servidor.montos.firstWhere((m) => m['persona_id'] == 'ana');
      expect(hogar['monto_centavos'], 150000);
      expect(hogar['umbral_cerca_pb'], 1000, reason: '10 % por omisión');
      expect(propio['monto_centavos'], 50000);
      expect(propio['umbral_cerca_pb'], 2500);
      final llamadas = fijados().toList();
      expect(llamadas.first.$2.keys, {
        'p_hogar_id',
        'p_semana',
        'p_monto_centavos',
      });
      expect(llamadas.last.$2['p_persona_id'], 'ana');
      expect(llamadas.last.$2['p_umbral_cerca_pb'], 2500);
    });

    test('el hogar y la persona se leen por separado', () async {
      final b = await telefono('ana', 'dueno');
      await b.servicio.fijarMonto(lunes, 150000);
      await b.servicio.fijarMonto(lunes, 50000, personaId: 'ana');
      final hogar = await b.repo.montos();
      expect(hogar, hasLength(1));
      expect(hogar.single.centavos, 150000);
      final propios = await b.repo.montos(personaId: 'ana');
      expect(propios.single.centavos, 50000);
      expect(propios.single.personaId, 'ana');
      expect(await b.repo.personasConMonto(), {'ana'});
    });

    test('el resumen de una persona solo cuenta lo que ella agregó y manda '
        'p_persona_id; el del hogar sigue contando todo', () async {
      final ana = await telefono('ana', 'dueno');
      final bea = await telefono('bea', 'pareja');
      await ana.servicio.fijarMonto(lunes, 150000);
      await ana.servicio.fijarMonto(lunes, 50000, personaId: 'ana');
      await agregar(ana, 'leche', 'Leche', 2000, 2850);
      await agregar(bea, 'jitomate', 'Jitomate', 1000, 2400);

      final propio = await ana.repo.resumen(lunes, personaId: 'ana');
      expect(propio.personaId, 'ana');
      expect(propio.lista.montoCentavos, 50000);
      expect(propio.comprometidoCentavos, 5700);
      expect(propio.restanteCentavos, 44300);
      expect(propio.estado, dom.EstadoPresupuesto.dentro);
      final hogar = await ana.repo.resumen(lunes);
      expect(hogar.lista.montoCentavos, 150000);
      expect(hogar.comprometidoCentavos, 8100);
      final llamadas = servidor.llamadas
          .where((l) => l.$1 == 'ali_resumen_presupuesto_simple')
          .toList();
      expect(llamadas.first.$2['p_persona_id'], 'ana');
      expect(llamadas.last.$2.containsKey('p_persona_id'), isFalse);

      // Bea todavía no tiene monto propio: no hereda el del hogar.
      final deBea = await bea.repo.resumen(lunes, personaId: 'bea');
      expect(deBea.lista.montoCentavos, isNull);
      expect(deBea.estado, dom.EstadoPresupuesto.sinMonto);
      expect(deBea.comprometidoCentavos, 2400);
      expect(
        await ana.repo.estado(lunes, personaId: 'ana'),
        dom.EstadoPresupuesto.dentro,
      );
    });

    test('el umbral editable cambia el indicador y se hereda con el monto',
        () async {
      final b = await telefono('ana', 'dueno');
      await b.servicio.fijarMonto(lunes, 10000);
      await agregar(b, 'despensa', 'Despensa', 1000, 8500);
      // Quedan 15 %: con 10 % «Cabe».
      expect(await b.repo.estado(lunes), dom.EstadoPresupuesto.dentro);
      await b.servicio.fijarMonto(lunes, 10000, umbralCercaPuntosBase: 2000);
      expect(await b.repo.estado(lunes), dom.EstadoPresupuesto.cerca);
      final r = await b.repo.resumen(lunes);
      expect(r.umbralCercaPuntosBase, 2000);
      // Otra semana sin umbral: el servidor hereda el 20 %.
      final sig = DateTime.utc(2026, 12, 14);
      await b.servicio.fijarMonto(sig, 12000);
      final fila = servidor.montos.firstWhere(
        (m) => m['semana'] == '2026-12-14',
      );
      expect(fila['umbral_cerca_pb'], 2000);
      expect((await b.repo.resumen(sig)).umbralCercaPuntosBase, 2000);
    });

    test('sin señal: el monto propio y el umbral se ven al instante y suben '
        'solos al volver', () async {
      final b = await telefono('ana', 'dueno');
      await b.servicio.fijarMonto(lunes, 150000);
      await b.repo.montos(); // con señal: la copia recuerda los montos
      servidor.caido = true;
      await b.servicio.fijarMonto(
        lunes,
        50000,
        personaId: 'ana',
        umbralCercaPuntosBase: 3000,
      );
      expect(await b.cola.contarPendientes(), 1);
      final propios = await b.repo.montos(personaId: 'ana');
      expect(propios.single.centavos, 50000);
      expect(propios.single.umbralCercaPuntosBase, 3000);
      final r = await b.repo.resumen(lunes, personaId: 'ana');
      expect(r.lista.montoCentavos, 50000);
      expect(r.umbralCercaPuntosBase, 3000);
      // El del hogar sigue igual.
      expect((await b.repo.resumen(lunes)).lista.montoCentavos, 150000);
      expect(servidor.montos.where((m) => m['persona_id'] != null), isEmpty);

      servidor.caido = false;
      ahora = ahora.add(const Duration(minutes: 1));
      await b.cola.procesar();
      expect(await b.cola.contarPendientes(), 0);
      final propio = servidor.montos.firstWhere((m) => m['persona_id'] == 'ana');
      expect(propio['umbral_cerca_pb'], 3000);
      await b.cola.procesar();
      expect(servidor.montos, hasLength(2), reason: 'no se duplica');
    });

    test('quitar el monto propio no toca el del hogar', () async {
      final b = await telefono('ana', 'dueno');
      await b.servicio.fijarMonto(lunes, 150000);
      await b.servicio.fijarMonto(lunes, 50000, personaId: 'ana');
      expect(await b.servicio.quitarMonto(lunes, personaId: 'ana'), isTrue);
      expect(servidor.montos.single['persona_id'], isNull);
      final quitar = servidor.llamadas.where(
        (l) => l.$1 == 'ali_quitar_monto_semanal',
      );
      expect(quitar.single.$2['p_persona_id'], 'ana');
      expect(await b.servicio.quitarMonto(lunes, personaId: 'ana'), isFalse);
    });

    test('la copia guarda aparte el resumen de cada monto y se lee sin señal',
        () async {
      final b = await telefono('ana', 'dueno');
      await b.servicio.fijarMonto(lunes, 150000);
      await b.servicio.fijarMonto(lunes, 50000, personaId: 'ana');
      await agregar(b, 'leche', 'Leche', 2000, 2850);
      await b.repo.items();
      await b.repo.resumen(lunes);
      await b.repo.resumen(lunes, personaId: 'ana');
      await b.repo.estado(lunes, personaId: 'ana');
      final copia = jsonDecode(
        (await b.almacen.leer('alimentacion.copia.ana'))!,
      ) as Map;
      expect((copia['resumenes'] as Map).keys, containsAll([
        '2026-12-07',
        '2026-12-07@ana',
      ]));
      servidor.caido = true;
      final r = await b.repo.resumen(lunes, personaId: 'ana');
      expect(r.lista.montoCentavos, 50000);
      expect(r.restanteCentavos, 50000 - 5700);
      expect(
        await b.repo.estado(lunes, personaId: 'ana'),
        dom.EstadoPresupuesto.dentro,
      );
    });

    test('la cuenta maestra lee el monto de cada persona, no fija ninguno',
        () async {
      await personas();
      final ana = await telefono('ana', 'dueno');
      final bea = await telefono('bea', 'pareja');
      await ana.servicio.fijarMonto(lunes, 50000, personaId: 'ana');
      await bea.servicio.fijarMonto(lunes, 20000, personaId: 'bea');
      final mae = await telefono('mae', 'maestra');
      expect(await mae.repo.personasConMonto(), {'ana', 'bea'});
      expect(
        (await mae.repo.montos(personaId: 'bea')).single.centavos,
        20000,
      );
      expect([for (final a in await mae.servicio.ambitos()) a.etiqueta], [
        'Del hogar',
        'Ana',
        'Bea',
      ]);
      final v = await mae.servicio.vista(lunes, personaId: 'bea');
      expect(v.resumen!.montoCentavos, 20000);
      expect(v.puedeFijarMontoAqui, isFalse);
      await expectLater(
        mae.servicio.fijarMonto(lunes, 1000, personaId: 'bea'),
        throwsA(isA<PermisoDenegado>()),
      );
    });

    test('el servidor no deja que dueño y pareja vean ni fijen el monto del '
        'otro, ni un umbral fuera de 0 a 5000', () async {
      final ana = await telefono('ana', 'dueno');
      final bea = await telefono('bea', 'pareja');
      await bea.servicio.fijarMonto(lunes, 20000, personaId: 'bea');
      // La RLS no le entrega la fila.
      expect(await ana.repo.montos(personaId: 'bea'), isEmpty);
      expect(await ana.repo.personasConMonto(), isEmpty);
      await expectLater(
        ana.servicio.vista(lunes, personaId: 'bea'),
        throwsA(isA<PermisoDenegado>()),
      );
      // Y si lo pidiera directo, el servidor lo rechaza.
      await expectLater(
        () => ana.cliente.rpc('ali_resumen_presupuesto_simple', params: {
          'p_hogar_id': 'hogar-1',
          'p_semana': '2026-12-07',
          'p_persona_id': 'bea',
        }),
        throwsA(isA<PostgrestException>()),
      );
      await expectLater(
        () => ana.cliente.rpc('ali_fijar_monto_semanal', params: {
          'p_hogar_id': 'hogar-1',
          'p_semana': '2026-12-07',
          'p_monto_centavos': 1000,
          'p_persona_id': 'bea',
        }),
        throwsA(
          isA<PostgrestException>().having((e) => e.code, 'code', '42501'),
        ),
      );
      await expectLater(
        () => ana.cliente.rpc('ali_fijar_monto_semanal', params: {
          'p_hogar_id': 'hogar-1',
          'p_semana': '2026-12-07',
          'p_monto_centavos': 1000,
          'p_umbral_cerca_pb': 5001,
        }),
        throwsA(
          isA<PostgrestException>().having((e) => e.code, 'code', '22023'),
        ),
      );
    });

    test('el familiar con Papá solo pregunta el indicador del hogar: nada de '
        'personas ni cifras', () async {
      final ana = await telefono('ana', 'dueno');
      await ana.servicio.fijarMonto(lunes, 150000);
      await ana.servicio.fijarMonto(lunes, 50000, personaId: 'ana');
      final fam = await telefono('abu', 'familiar', papa: true);
      expect(await fam.repo.estado(lunes), dom.EstadoPresupuesto.dentro);
      expect(await fam.repo.montos(personaId: 'ana'), isEmpty);
      await expectLater(
        fam.servicio.vista(lunes, personaId: 'ana'),
        throwsA(isA<PermisoDenegado>()),
      );
      await expectLater(
        () => fam.cliente.rpc('ali_estado_presupuesto_simple', params: {
          'p_hogar_id': 'hogar-1',
          'p_semana': '2026-12-07',
          'p_persona_id': 'ana',
        }),
        throwsA(isA<PostgrestException>()),
      );
      // El indicador que recibe es solo una palabra, sin cifras.
      final r = await fam.cliente.rpc('ali_estado_presupuesto_simple', params: {
        'p_hogar_id': 'hogar-1',
        'p_semana': '2026-12-07',
      });
      expect(r, isA<String>());
      expect(['dentro', 'cerca', 'pasado', 'sin_monto'], contains(r));
    });

    test('Casa/tablet y cuidadora no leen montos ni preguntan el indicador',
        () async {
      final ana = await telefono('ana', 'dueno');
      await ana.servicio.fijarMonto(lunes, 150000);
      final casa = await telefono('tablet', 'casa');
      expect(await casa.repo.montos(), isEmpty);
      await expectLater(
        () => casa.cliente.rpc('ali_estado_presupuesto_simple', params: {
          'p_hogar_id': 'hogar-1',
          'p_semana': '2026-12-07',
        }),
        throwsA(isA<PostgrestException>()),
      );
      final cuidadora = await telefono('cui', 'cuidador');
      expect(await cuidadora.repo.montos(), isEmpty);
      expect(await cuidadora.repo.items(), isEmpty);
    });
  });

  group('libro de la casa del cierre (servidor simulado)', () {
    Future<_Banco> conCompra(String persona, String cuenta) async {
      final b = await telefono(persona, cuenta);
      await agregar(b, 'leche', 'Leche', 2000, 2850);
      await b.repo.marcar('leche', compradoEn: ahora);
      return b;
    }

    Future<ResultadoRegistroLote> cerrar(
      _Banco b, {
      required String cuenta,
      String? libroId,
      ErrorLibroCasaPorElegir? reintento,
    }) async => b.servicio.registrarCompraEnFinanzas(
      semana: lunes,
      cuentaPagoId: cuenta,
      confirmado: (await b.servicio.vista(lunes)).lote,
      libroId: libroId,
      reintento: reintento,
    );

    /// Las peticiones a `ali_fijar_libro_casa` (la app ya no escribe
    /// `ali_ajustes` directo).
    List<int> guardados() => [
      for (var i = 0; i < servidor.peticiones.length; i++)
        if (servidor.peticiones[i].tabla == 'ali_fijar_libro_casa') i,
    ];

    List<int> escriturasDirectas() => [
      for (var i = 0; i < servidor.peticiones.length; i++)
        if (servidor.peticiones[i].tabla == 'ali_ajustes' &&
            servidor.peticiones[i].metodo != 'GET')
          i,
    ];

    String? libroGuardado() => [
      ...?servidor.tablas['ali_ajustes'],
    ].map((a) => a['libro_casa_id']).whereType<String>().firstOrNull;

    test('ya guardado: se lee con su nombre y no se guarda otra vez', () async {
      final b = await conCompra('ana', 'dueno');
      final sit = await b.servicio.libroCasa.situacion();
      expect(sit.estado.name, 'elegido');
      expect(sit.libro!.nombre, 'Casa');
      expect([for (final l in sit.opciones) l.id], ['libro-casa']);
      await cerrar(b, cuenta: 'caja');
      expect(guardados(), isEmpty);
      expect(servidor.movimientos, hasLength(1));
    });

    test('un único libro compartido: se usa solo y se guarda ANTES del cierre '
        '(el servidor lo exige guardado)', () async {
      servidor.sembrarLibroDeLaCasa(guardado: false);
      final b = await conCompra('ana', 'dueno');
      final o = await b.servicio.opcionesDeCierre();
      expect(o.situacion!.estado.name, 'unicoSinGuardar');
      expect(o.libro!.id, 'libro-casa');
      expect(o.cuentas.map((c) => c.id), ['caja']);
      expect(libroGuardado(), isNull, reason: 'solo se guarda al confirmar');
      await cerrar(b, cuenta: 'caja');
      expect(libroGuardado(), 'libro-casa');
      final i = guardados().single;
      final j = servidor.peticiones.indexWhere(
        (p) => p.tabla == 'ali_registrar_lote_simple',
      );
      expect(i, lessThan(j));
      expect(servidor.movimientos.values.single['libro_origen_id'], 'libro-casa');
      expect(escriturasDirectas(), isEmpty, reason: 'solo por la función');
      // La segunda compra ya no guarda nada.
      await agregar(b, 'pan', 'Pan', 1000, 1500);
      await b.repo.marcar('pan', compradoEn: ahora);
      await cerrar(b, cuenta: 'caja');
      expect(guardados(), hasLength(1));
    });

    test('varios libros compartidos: se elige, se registra en ese y queda '
        'guardado', () async {
      servidor.sembrarLibroDeLaCasa(
        guardado: false,
        otrosLibros: [
          {'id': 'libro-viaje', 'nombre': 'Viaje'},
        ],
      );
      final b = await conCompra('ana', 'dueno');
      final o = await b.servicio.opcionesDeCierre();
      expect(o.hayQueElegirLibro, isTrue);
      expect([for (final l in o.librosPorElegir) l.nombre], ['Casa', 'Viaje']);
      await expectLater(
        cerrar(b, cuenta: 'caja-libro-viaje'),
        throwsA(isA<dom.ErrorPresupuestoSimple>()),
      );
      expect(guardados(), isEmpty);
      expect(servidor.movimientos, isEmpty);
      expect(
        (await b.servicio.cuentasDeLibro('libro-viaje')).map((c) => c.id),
        ['caja-libro-viaje'],
      );
      await cerrar(b, cuenta: 'caja-libro-viaje', libroId: 'libro-viaje');
      expect(libroGuardado(), 'libro-viaje');
      expect(
        servidor.movimientos.values.single['libro_origen_id'],
        'libro-viaje',
      );
    });

    test('la pareja también deja guardado el libro (ali_fijar_libro_casa) y '
        'cierra; la escritura directa de ali_ajustes sigue siendo del dueño',
        () async {
      servidor.sembrarLibroDeLaCasa(guardado: false);
      final b = await conCompra('bea', 'pareja');
      final o = await b.servicio.opcionesDeCierre();
      expect(o.puedeGuardarLibro, isTrue);
      final r = await cerrar(b, cuenta: 'caja');
      expect(r.productos, 1);
      expect(libroGuardado(), 'libro-casa');
      expect(guardados(), hasLength(1));
      expect(escriturasDirectas(), isEmpty);
      expect(servidor.movimientos.values.single['libro_origen_id'], 'libro-casa');
      // Aunque la app lo intentara directo, la RLS de la tabla lo rechaza.
      await expectLater(
        b.cliente.from('ali_ajustes').upsert([
          {'hogar_id': 'hogar-1', 'libro_casa_id': 'libro-casa'},
        ], onConflict: 'hogar_id'),
        throwsA(
          isA<PostgrestException>().having((e) => e.code, 'code', '42501'),
        ),
      );
    });

    test('la pareja con varios libros compartidos elige y se guarda con la '
        'función', () async {
      servidor.sembrarLibroDeLaCasa(
        guardado: false,
        otrosLibros: [
          {'id': 'libro-viaje', 'nombre': 'Viaje'},
        ],
      );
      final b = await conCompra('bea', 'pareja');
      final o = await b.servicio.opcionesDeCierre();
      expect(o.hayQueElegirLibro, isTrue);
      await cerrar(b, cuenta: 'caja-libro-viaje', libroId: 'libro-viaje');
      expect(libroGuardado(), 'libro-viaje');
      expect(guardados(), hasLength(1));
      expect(escriturasDirectas(), isEmpty);
    });

    test('el dueño y la pareja cambian el libro en cualquier momento, y repetir '
        'el mismo no escribe nada (ya_estaba)', () async {
      servidor.sembrarLibroDeLaCasa(
        otrosLibros: [
          {'id': 'libro-viaje', 'nombre': 'Viaje'},
        ],
      );
      for (final (persona, cuenta) in [('ana', 'dueno'), ('bea', 'pareja')]) {
        final b = await telefono(persona, cuenta);
        expect((await b.servicio.libroCasa.cambiar('libro-viaje')).id,
            'libro-viaje');
        expect(libroGuardado(), 'libro-viaje');
        await b.servicio.libroCasa.cambiar('libro-casa');
        expect(libroGuardado(), 'libro-casa');
        final antes = guardados().length;
        final r = await b.cliente.rpc('ali_fijar_libro_casa', params: {
          'p_hogar_id': 'hogar-1',
          'p_libro_id': 'libro-casa',
        });
        expect(r, {'libro_casa_id': 'libro-casa', 'ya_estaba': true});
        expect(guardados().length, antes + 1);
        servidor.tablas['ali_ajustes'] = [];
      }
      expect(escriturasDirectas(), isEmpty);
    });

    test('familiar (con Papá conectado o no), cuidadora, Casa y cuenta maestra '
        'no fijan el libro: 42501 traducido, sin texto del servidor y sin '
        'cambiar nada', () async {
      for (final (persona, cuenta, papa) in [
        ('abu', 'familiar', true),
        ('abu2', 'familiar', false),
        ('cui', 'cuidador', false),
        ('tablet', 'casa', false),
        ('marta', 'maestra', false),
      ]) {
        final b = await telefono(persona, cuenta, papa: papa);
        await expectLater(
          b.repo.libros.elegir('libro-casa'),
          throwsA(
            isA<dom.ErrorPresupuestoSimple>().having(
              (e) => e.mensaje,
              'mensaje',
              allOf(
                equals('Solo el dueño o la pareja eligen el libro de la casa.'),
                isNot(contains('Tu cuenta')),
              ),
            ),
          ),
          reason: cuenta,
        );
        // Y el servicio ni siquiera lo intenta.
        final antes = guardados().length;
        await expectLater(
          b.servicio.libroCasa.cambiar('libro-casa'),
          throwsA(isA<dom.ErrorPresupuestoSimple>()),
          reason: cuenta,
        );
        expect(guardados().length, antes, reason: cuenta);
      }
      expect(libroGuardado(), 'libro-casa', reason: 'el seed ya lo tenía');
      servidor.tablas['ali_ajustes'] = [];
      final f = await telefono('abu', 'familiar', papa: true);
      await expectLater(
        f.repo.libros.elegir('libro-casa'),
        throwsA(isA<dom.ErrorPresupuestoSimple>()),
      );
      expect(libroGuardado(), isNull);
    });

    test('un libro que no es compartido activo del hogar da 22023 traducido; '
        'sin sesión de dueño o pareja, no', () async {
      servidor.sembrarLibroDeLaCasa(
        otrosLibros: [
          {'id': 'libro-mio', 'nombre': 'Mío', 'tipo': 'personal'},
          {'id': 'libro-viejo', 'nombre': 'Viejo', 'activo': false},
        ],
      );
      final b = await telefono('bea', 'pareja');
      for (final id in ['libro-mio', 'libro-viejo', 'inventado']) {
        await expectLater(
          b.repo.libros.elegir(id),
          throwsA(
            isA<dom.ErrorPresupuestoSimple>().having(
              (e) => e.mensaje,
              'mensaje',
              equals('Ese libro no es un libro compartido activo del hogar.'),
            ),
          ),
          reason: id,
        );
      }
      expect(libroGuardado(), 'libro-casa');
    });

    test('AL007 al cerrar: se muestra la elección, se guarda con la función y '
        'el cierre se repite con el MISMO movimiento (la pareja también)',
        () async {
      servidor.sembrarLibroDeLaCasa(
        otrosLibros: [
          {'id': 'libro-viaje', 'nombre': 'Viaje'},
        ],
      );
      final b = await conCompra('bea', 'pareja');
      // Otro equipo deja el servidor sin libro guardado justo antes del cierre.
      servidor.alRecibirCierre = () => servidor.tablas['ali_ajustes'] = [];
      late ErrorLibroCasaPorElegir e;
      try {
        await cerrar(b, cuenta: 'caja');
        fail('debía pedir el libro (AL007)');
      } on ErrorLibroCasaPorElegir catch (x) {
        e = x;
      }
      expect([for (final l in e.opciones) l.nombre], ['Casa', 'Viaje']);
      expect(e.mensaje, isNot(contains('AL007')));
      expect(servidor.movimientos, isEmpty);
      expect(libroGuardado(), isNull);
      expect(guardados(), isEmpty);
      final primero = [
        for (final r in await b.cola.registros())
          if (r.id == e.movimientoId) r,
      ].single;
      expect(primero.estado, EstadoPendiente.rechazado);
      expect(primero.ultimoError, motivoLoteLibroSinElegir);
      // Sin elegir libro no se reintenta.
      await expectLater(
        cerrar(b, cuenta: 'caja', reintento: e),
        throwsA(isA<dom.ErrorPresupuestoSimple>()),
      );
      expect(servidor.movimientos, isEmpty);
      // Elige el libro: se guarda con la función y se cierra con el mismo id.
      final r = await cerrar(
        b,
        cuenta: 'caja',
        libroId: 'libro-casa',
        reintento: e,
      );
      expect(r.movimientoId, e.movimientoId);
      expect(libroGuardado(), 'libro-casa');
      expect(guardados(), hasLength(1));
      expect(escriturasDirectas(), isEmpty);
      expect(servidor.movimientos.keys.single, e.movimientoId);
      expect(servidor.movimientos.values.single['libro_origen_id'],
          'libro-casa');
      final enviados = [
        for (final l in servidor.llamadas)
          if (l.$1 == 'ali_registrar_lote_simple') l.$2['p_movimiento_id'],
      ];
      expect(enviados, hasLength(2));
      expect(enviados.toSet(), {e.movimientoId}, reason: 'mismo id');
      expect(
        [
          for (final r in await b.cola.registros())
            if (r.tipo == TipoColaPresupuesto.registrarLote) r.estado,
        ],
        [EstadoPendiente.enviado],
        reason: 'un solo registro del cierre, no se duplicó',
      );
    });

    test('AL007 y la persona elige otro libro (otra cuenta): el intento '
        'anterior se deja de intentar y el cierre lleva un movimiento nuevo',
        () async {
      servidor.sembrarLibroDeLaCasa(
        otrosLibros: [
          {'id': 'libro-viaje', 'nombre': 'Viaje'},
        ],
      );
      final b = await conCompra('ana', 'dueno');
      servidor.alRecibirCierre = () => servidor.tablas['ali_ajustes'] = [];
      late ErrorLibroCasaPorElegir e;
      try {
        await cerrar(b, cuenta: 'caja');
        fail('debía pedir el libro (AL007)');
      } on ErrorLibroCasaPorElegir catch (x) {
        e = x;
      }
      final r = await cerrar(
        b,
        cuenta: 'caja-libro-viaje',
        libroId: 'libro-viaje',
        reintento: e,
      );
      expect(r.movimientoId, isNot(e.movimientoId));
      expect(libroGuardado(), 'libro-viaje');
      expect(servidor.movimientos.keys.single, r.movimientoId);
      final viejo = [
        for (final x in await b.cola.registros())
          if (x.id == e.movimientoId) x,
      ].single;
      expect(viejo.estado, EstadoPendiente.descartado);
    });

    test('AL007 sin señal para elegir: avisa que hace falta conexión, no '
        'guarda ni cierra, y al volver la señal se completa con el mismo '
        'movimiento', () async {
      servidor.sembrarLibroDeLaCasa(
        otrosLibros: [
          {'id': 'libro-viaje', 'nombre': 'Viaje'},
        ],
      );
      final b = await conCompra('ana', 'dueno');
      servidor.alRecibirCierre = () => servidor.tablas['ali_ajustes'] = [];
      late ErrorLibroCasaPorElegir e;
      try {
        await cerrar(b, cuenta: 'caja');
        fail('debía pedir el libro (AL007)');
      } on ErrorLibroCasaPorElegir catch (x) {
        e = x;
      }
      final lote = (await b.servicio.vista(lunes)).lote;
      servidor.caido = true;
      await expectLater(
        b.servicio.registrarCompraEnFinanzas(
          semana: lunes,
          cuentaPagoId: 'caja',
          confirmado: lote,
          libroId: 'libro-casa',
          reintento: e,
        ),
        throwsA(
          isA<dom.ErrorPresupuestoSimple>().having(
            (x) => x.mensaje,
            'mensaje',
            contains('Sin conexión'),
          ),
        ),
      );
      servidor.caido = false;
      expect(libroGuardado(), isNull);
      expect(servidor.movimientos, isEmpty);
      // No hay un tipo nuevo de cola para elegir el libro: nada quedó pendiente
      // de subir (el cierre rechazado sigue en «Por revisar»).
      expect(await b.cola.contarPendientes(), 0);
      final r = await cerrar(
        b,
        cuenta: 'caja',
        libroId: 'libro-casa',
        reintento: e,
      );
      expect(r.movimientoId, e.movimientoId);
      expect(libroGuardado(), 'libro-casa');
    });

    test('con el libro ya guardado por el dueño, la pareja sí cierra',
        () async {
      final b = await conCompra('bea', 'pareja');
      final r = await cerrar(b, cuenta: 'caja');
      expect(r.productos, 1);
      expect(servidor.movimientos, hasLength(1));
    });

    test('solo cuentan los libros compartidos y activos', () async {
      servidor.sembrarLibroDeLaCasa(
        guardado: false,
        otrosLibros: [
          {'id': 'libro-mio', 'nombre': 'Mío', 'tipo': 'personal'},
          {'id': 'libro-viejo', 'nombre': 'Viejo', 'activo': false},
        ],
      );
      final b = await telefono('ana', 'dueno');
      expect([for (final l in await b.repo.libros.compartidos()) l.id], [
        'libro-casa',
      ]);
      await expectLater(
        b.repo.libros.elegir('libro-viejo'),
        throwsA(
          isA<dom.ErrorPresupuestoSimple>().having(
            (e) => e.mensaje,
            'mensaje',
            contains('compartido activo'),
          ),
        ),
      );
      await expectLater(
        b.servicio.libroCasa.cambiar('libro-mio'),
        throwsA(isA<dom.ErrorPresupuestoSimple>()),
      );
      expect(libroGuardado(), isNull);
    });

    test('sin ningún libro compartido avisa con el motivo', () async {
      servidor.sembrarLibroDeLaCasa(guardado: false, conLibroCasa: false);
      final b = await conCompra('ana', 'dueno');
      final o = await b.servicio.opcionesDeCierre();
      expect(o.situacion!.estado.name, 'sinLibros');
      await expectLater(
        cerrar(b, cuenta: 'caja'),
        throwsA(
          isA<dom.ErrorPresupuestoSimple>().having(
            (e) => e.mensaje,
            'mensaje',
            contains('Todavía no hay un libro de la casa'),
          ),
        ),
      );
      expect(servidor.movimientos, isEmpty);
    });

    test('el dueño cambia el libro de la casa (Ajustes de Finanzas) entre los '
        'compartidos; sin señal avisa y no guarda', () async {
      servidor.sembrarLibroDeLaCasa(
        otrosLibros: [
          {'id': 'libro-viaje', 'nombre': 'Viaje'},
        ],
      );
      final b = await telefono('ana', 'dueno');
      final libro = await b.servicio.libroCasa.cambiar('libro-viaje');
      expect(libro.nombre, 'Viaje');
      expect(libroGuardado(), 'libro-viaje');
      expect((await b.repo.libroDeLaCasa())!.id, 'libro-viaje');
      servidor.caido = true;
      await expectLater(
        b.repo.libros.elegir('libro-casa'),
        throwsA(
          isA<dom.ErrorPresupuestoSimple>().having(
            (e) => e.mensaje,
            'mensaje',
            contains('Sin conexión'),
          ),
        ),
      );
      servidor.caido = false;
      expect(libroGuardado(), 'libro-viaje');
    });
  });
}
