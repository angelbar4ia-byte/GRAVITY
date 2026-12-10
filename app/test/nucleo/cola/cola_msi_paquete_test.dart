// Crear una compra a meses (MSI) contra una tarjeta sube por la cola como UN solo
// registro (la ficha con su cuenta pasivo, su deuda y la apertura) y con UNA sola
// llamada a `fin_msi_crear` (migración 20261171): el servidor lo crea todo en una
// transacción y, si lo rechaza por el límite (FN001), lo deshace todo: no queda
// nada a medias, ni siquiera si otro equipo consume el límite entre una pieza y
// otra (D36, cierre).
//
// El servidor simulado evalúa el límite ANTES de las llaves foráneas, como
// Postgres (BEFORE INSERT frente a un chequeo de llaves al final).
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/finanzas/datos/filas_fase2.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_supabase.dart';
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/cola/cola_sin_conexion.dart';
import 'package:gravity/nucleo/cola/contrato_servidor.dart';
import 'package:gravity/nucleo/cola/enviador_supabase.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'postgrest_simulado.dart';

void main() {
  late PostgrestSimulado servidor;
  late SupabaseClient cliente;
  late BaseLocal base;
  late DateTime ahora;
  late ColaSinConexion cola;

  setUp(() async {
    servidor = await PostgrestSimulado.iniciar()
      ..exigirDependenciasDeMsi = true;
    cliente = await servidor.cliente('uid-ana');
    base = BaseLocal.enMemoria();
    ahora = DateTime(2026, 12, 10, 9);
    cola = ColaSinConexion(
      base: base,
      enviador: EnviadorSupabase(cliente, tablas: tablasDeLaColaFinanzas),
      reloj: () => ahora,
    );
    servidor
      ..sembrar('fin_cuentas', {'id': 'tarjeta-cuenta', 'hogar_id': 'h1'})
      ..sembrar('fin_deudas', {'id': 'tarjeta1', 'hogar_id': 'h1'})
      ..sembrar('fin_cuentas', {'id': 'apertura', 'hogar_id': 'h1'});
  });

  tearDown(() async {
    await cliente.dispose();
    await base.close();
    await servidor.cerrar();
  });

  Msi msi({int total = 600000, String id = 'msi1'}) => Msi(
    id: id,
    libroId: 'l1',
    deudaId: 'deuda-$id',
    tarjetaDeudaId: 'tarjeta1',
    cuentaPasivoId: 'cuenta-$id',
    comercio: 'Tienda de ejemplo',
    fechaCompra: Fecha(2026, 12, 1),
    montoTotal: total,
    mensualidades: 12,
  );

  Map<String, Object?> carga({String id = 'msi1', bool conApertura = true}) => {
    ...filaMsi(msi(id: id), hogarId: 'h1'),
    claveFilasAntes: [
      {
        'tabla': 'fin_cuentas',
        'fila': {
          'id': 'cuenta-$id',
          'hogar_id': 'h1',
          'libro_id': 'l1',
          'nombre': 'MSI de ejemplo',
          'tipo': 'prestamo',
        },
      },
      {
        'tabla': 'fin_deudas',
        'fila': {
          'id': 'deuda-$id',
          'hogar_id': 'h1',
          'libro_id': 'l1',
          'cuenta_pasivo_id': 'cuenta-$id',
          'clase': 'msi',
        },
      },
    ],
    if (conApertura)
      claveFilasDespues: [
        {
          'tabla': 'fin_movimientos',
          'fila': {
            'id': 'ap-$id',
            'hogar_id': 'h1',
            'tipo': 'apertura',
            'fecha': '2026-12-01',
            'cuenta_origen_id': 'cuenta-$id',
            'cuenta_destino_id': 'apertura',
            'monto_centavos': 600000,
            'realizado_por': 'p1',
            'registrado_por': 'p1',
            'via': 'manual',
          },
        },
      ],
  };

  Future<RegistroPendiente> registro(String id) async =>
      (await cola.registros()).singleWhere((r) => r.id == id);

  List<String> postsA(String tabla) => [
    for (final p in servidor.peticiones)
      if (p.metodo == 'POST' && p.tabla == tabla) p.id!,
  ];

  /// Las llamadas a la función que crea el MSI.
  List<PeticionRecibida> llamadas() => [
    for (final p in servidor.peticiones)
      if (p.metodo == 'POST' && p.tabla == funcionCrearMsi) p,
  ];

  /// Nada de lo que crea un MSI existe en el servidor (sin restos).
  void sinRestos({String id = 'msi1'}) {
    expect(servidor.idsDe('fin_msi'), isEmpty);
    expect(servidor.idsDe('fin_movimientos'), isEmpty);
    expect(servidor.filas['fin_cuentas']!.keys, isNot(contains('cuenta-$id')));
    expect(servidor.filas['fin_deudas']!.keys, isNot(contains('deuda-$id')));
  }

  test('el tipo está en la cola de Finanzas, antes de los movimientos', () {
    expect(tablasDeLaColaFinanzas[TiposCola.msi], 'fin_msi');
    expect(tablasDeLaColaFinanzas[TiposCola.vinculoMsi],
        'fin_vinculos_estado_cuenta');
    expect(nivelesDeSubidaFinanzas['fin_msi']!,
        lessThan(nivelesDeSubidaFinanzas['fin_movimientos']!));
    expect(nivelesDeSubidaFinanzas['fin_vinculos_estado_cuenta']!,
        greaterThan(nivelesDeSubidaFinanzas['fin_msi']!));
  });

  test('cabe: UNA sola llamada a fin_msi_crear crea cuenta, deuda, ficha y '
      'apertura', () async {
    servidor.disponiblePorTarjetaDeuda['tarjeta1'] = 600000;
    await cola.encolar(tipo: TiposCola.msi, carga: carga(), id: 'msi1');
    final r = await cola.procesar();
    expect((r.enviados, r.reintentos, r.rechazados), (1, 0, 0));
    // Una sola petición en total: la función; ninguna a las tablas.
    expect([for (final p in servidor.peticiones) '${p.metodo} ${p.tabla}'],
        ['POST fin_msi_crear']);
    expect(servidor.idsDe('fin_msi'), ['msi1']);
    expect(servidor.idsDe('fin_movimientos'), ['ap-msi1']);
    expect(servidor.filas['fin_cuentas']!.containsKey('cuenta-msi1'), isTrue);
    expect(servidor.filas['fin_deudas']!.containsKey('deuda-msi1'), isTrue);
    expect(servidor.disponiblePorTarjetaDeuda['tarjeta1'], 0);
    expect((await registro('msi1')).estado, EstadoPendiente.enviado);
  });

  test('la llamada lleva las cuatro filas con sus columnas y los ids del '
      'cliente, sin claves reservadas ni columnas del servidor', () async {
    await cola.encolar(tipo: TiposCola.msi, carga: carga(), id: 'msi1');
    await cola.procesar();
    final cuerpo = llamadas().single.cuerpo! as Map;
    expect(cuerpo.keys,
        unorderedEquals([parametroMsiCuenta, parametroMsiDeuda,
          parametroMsiFicha, parametroMsiApertura]));
    final cuenta = cuerpo[parametroMsiCuenta] as Map;
    final deuda = cuerpo[parametroMsiDeuda] as Map;
    final ficha = cuerpo[parametroMsiFicha] as Map;
    final apertura = cuerpo[parametroMsiApertura] as Map;
    expect(cuenta['id'], 'cuenta-msi1');
    expect(deuda['id'], 'deuda-msi1');
    expect(ficha['id'], 'msi1');
    expect(apertura['id'], 'ap-msi1');
    expect(ficha['deuda_id'], 'deuda-msi1');
    expect(ficha['cuenta_pasivo_id'], 'cuenta-msi1');
    for (final fila in [cuenta, deuda, ficha, apertura]) {
      expect(fila.keys, isNot(contains(claveFilasAntes)));
      expect(fila.keys, isNot(contains(claveFilasDespues)));
    }
    // La hora de la apertura es la del dispositivo (un reenvío no es «otro
    // contenido»); `recibido_en` y los libros de origen/destino no van.
    expect(apertura['registrado_en'], isNotNull);
    expect(apertura.keys, isNot(contains('recibido_en')));
  });

  test('lo que pone el servidor se quita de cada pieza antes de llamar',
      () async {
    final c = carga();
    ((c[claveFilasAntes]! as List).first as Map)['fila']['creada_en'] = 'x';
    ((c[claveFilasDespues]! as List).first as Map)['fila']['recibido_en'] = 'x';
    await cola.encolar(tipo: TiposCola.msi, carga: c, id: 'msi1');
    final r = await cola.procesar();
    expect((r.enviados, r.rechazados), (1, 0));
    final cuerpo = llamadas().single.cuerpo! as Map;
    expect((cuerpo[parametroMsiCuenta] as Map).keys, isNot(contains('creada_en')));
    expect((cuerpo[parametroMsiApertura] as Map).keys,
        isNot(contains('recibido_en')));
  });

  test('FN001: se reintenta y no se crea NADA (ni cuenta, ni deuda, ni '
      'apertura)', () async {
    servidor.disponiblePorTarjetaDeuda['tarjeta1'] = 100000;
    await cola.encolar(tipo: TiposCola.msi, carga: carga(), id: 'msi1');
    final r = await cola.procesar();
    expect((r.enviados, r.reintentos, r.rechazados), (0, 1, 0));
    expect(servidor.peticiones.where((p) => p.metodo == 'POST'), hasLength(1));
    expect(llamadas(), hasLength(1));
    sinRestos();
    expect(servidor.disponiblePorTarjetaDeuda['tarjeta1'], 100000);
    final m = await registro('msi1');
    expect(m.estado, EstadoPendiente.pendiente);
    expect(m.ultimoError, motivoLimiteTarjetaExcedido);
    expect(await cola.requierenAtencion(), isEmpty);
  });

  test('FN001 durante ~24 h (57 intentos): pasa a «Por revisar» sin nada que '
      'limpiar en el servidor; descartarla tampoco deja nada', () async {
    servidor.disponiblePorTarjetaDeuda['tarjeta1'] = 100000;
    await cola.encolar(tipo: TiposCola.msi, carga: carga(), id: 'msi1');
    for (var i = 0; i < 56; i++) {
      await cola.procesar();
      final r = await registro('msi1');
      expect(r.estado, EstadoPendiente.pendiente, reason: 'intento ${i + 1}');
      ahora = r.siguienteIntento!;
    }
    await cola.procesar();
    final fin = await registro('msi1');
    expect(fin.estado, EstadoPendiente.rechazado);
    expect(fin.intentos, 57);
    expect(fin.ultimoError, motivoLimiteTarjetaExcedido);
    expect(await cola.requierenAtencion(), hasLength(1));
    // 57 llamadas a la función y ninguna a las tablas.
    expect(llamadas(), hasLength(57));
    expect(servidor.peticiones.where((p) => p.metodo == 'POST'), hasLength(57));
    sinRestos();
    await cola.descartar('msi1');
    expect((await registro('msi1')).estado, EstadoPendiente.descartado);
    sinRestos();
  });

  test('la carrera: otro equipo consume el límite entre la cuenta/deuda y la '
      'ficha → FN001 y se deshace todo (antes quedaban huérfanas)', () async {
    servidor.disponiblePorTarjetaDeuda['tarjeta1'] = 600000;
    // Cabía al llegar; justo antes de la ficha otro equipo gasta el límite.
    servidor.alCrearMsiAntesDeLaFicha = () =>
        servidor.disponiblePorTarjetaDeuda['tarjeta1'] = 100000;
    await cola.encolar(tipo: TiposCola.msi, carga: carga(), id: 'msi1');
    final r = await cola.procesar();
    expect((r.enviados, r.reintentos, r.rechazados), (0, 1, 0));
    sinRestos();
    expect(servidor.escriturasDeMsi, 0);
    expect((await registro('msi1')).ultimoError, motivoLimiteTarjetaExcedido);
    // El otro equipo ya abonó: el reintento sube completo y una sola vez.
    servidor.alCrearMsiAntesDeLaFicha = null;
    servidor.disponiblePorTarjetaDeuda['tarjeta1'] = 600000;
    ahora = ahora.add(const Duration(hours: 1));
    expect((await cola.procesar()).enviados, 1);
    expect(servidor.idsDe('fin_msi'), ['msi1']);
    expect(servidor.idsDe('fin_movimientos'), ['ap-msi1']);
    expect(servidor.escriturasDeMsi, 1);
  });

  test('un abono que llega después deja pasar la compra', () async {
    servidor.disponiblePorTarjetaDeuda['tarjeta1'] = 100000;
    await cola.encolar(tipo: TiposCola.msi, carga: carga(), id: 'msi1');
    await cola.procesar();
    servidor.disponiblePorTarjetaDeuda['tarjeta1'] = 600000;
    ahora = ahora.add(const Duration(hours: 1));
    await cola.procesar();
    expect((await registro('msi1')).estado, EstadoPendiente.enviado);
    expect(servidor.idsDe('fin_msi'), ['msi1']);
    expect(servidor.idsDe('fin_movimientos'), ['ap-msi1']);
  });

  test('respuesta perdida: el reenvío devuelve ya_estaba, no duplica ni se '
      'reevalúa contra su propio monto', () async {
    servidor.disponiblePorTarjetaDeuda['tarjeta1'] = 600000; // cabe justo
    await cola.encolar(tipo: TiposCola.msi, carga: carga(), id: 'msi1');
    servidor.perderRespuestas = 1; // guardó, pero el cliente no lo supo
    expect((await cola.procesar()).reintentos, 1);
    expect(servidor.idsDe('fin_msi'), ['msi1']);
    expect((await registro('msi1')).estado, EstadoPendiente.pendiente);

    ahora = ahora.add(const Duration(hours: 1));
    final r = await cola.procesar();
    expect((r.enviados, r.reintentos, r.rechazados), (1, 0, 0));
    expect(llamadas(), hasLength(2));
    expect(servidor.escriturasDeMsi, 1);
    expect(servidor.idsDe('fin_msi'), ['msi1']);
    expect(servidor.idsDe('fin_movimientos'), ['ap-msi1']);
    expect(servidor.disponiblePorTarjetaDeuda['tarjeta1'], 0); // una vez
    expect((await registro('msi1')).estado, EstadoPendiente.enviado);
  });

  test('ya_estaba es un éxito aunque la tarjeta ya no tenga lugar', () async {
    servidor.disponiblePorTarjetaDeuda['tarjeta1'] = 600000;
    await cola.encolar(tipo: TiposCola.msi, carga: carga(), id: 'msi1');
    await cola.procesar();
    // La misma petición otra vez (otro dispositivo, o la cola tras un fallo
    // local al anotar el envío): la función responde ya_estaba.
    final enviador = EnviadorSupabase(cliente, tablas: tablasDeLaColaFinanzas);
    final c = carga();
    final resultado = await enviador.enviar(
      PeticionEnvio(
        id: 'msi1',
        tipo: TiposCola.msi,
        carga: c,
        creadoEn: ahora,
        intento: 1,
      ),
    );
    expect(resultado, ResultadoEnvio.enviado);
    expect(servidor.escriturasDeMsi, 1);
    expect(servidor.idsDe('fin_msi'), ['msi1']);
    expect(servidor.disponiblePorTarjetaDeuda['tarjeta1'], 0);
  });

  test('sin la apertura (saldo cero) también sube, sin p_apertura', () async {
    await cola.encolar(
      tipo: TiposCola.msi,
      carga: carga(conApertura: false),
      id: 'msi1',
    );
    expect((await cola.procesar()).enviados, 1);
    expect(servidor.idsDe('fin_movimientos'), isEmpty);
    expect((llamadas().single.cuerpo! as Map).keys,
        isNot(contains(parametroMsiApertura)));
  });

  test('tarjeta sin límite: una sola llamada y sin reintentos', () async {
    await cola.encolar(tipo: TiposCola.msi, carga: carga(), id: 'msi1');
    final r = await cola.procesar();
    expect((r.enviados, r.reintentos), (1, 0));
    expect(servidor.peticiones.where((p) => p.metodo == 'POST'), hasLength(1));
  });

  test('falta la cuenta de la apertura (23503): se reintenta y se deshace '
      'todo; cuando ya existe, sube', () async {
    servidor.filas['fin_cuentas']!.remove('apertura');
    await cola.encolar(tipo: TiposCola.msi, carga: carga(), id: 'msi1');
    final r = await cola.procesar();
    expect((r.enviados, r.reintentos, r.rechazados), (0, 1, 0));
    sinRestos();
    expect((await registro('msi1')).estado, EstadoPendiente.pendiente);
    servidor.sembrar('fin_cuentas', {'id': 'apertura', 'hogar_id': 'h1'});
    ahora = ahora.add(const Duration(hours: 1));
    expect((await cola.procesar()).enviados, 1);
    expect(servidor.idsDe('fin_movimientos'), ['ap-msi1']);
  });

  group('rechazos permanentes de la función: motivo en español, sin códigos',
      () {
    final casos = <(String, String, int)>[
      ('42501', motivoMsiSinPermiso, 403),
      ('22023', motivoMsiNoAceptada, 400),
      ('23505', motivoMsiOtroContenido, 409),
      ('23514', motivoMsiReglaDeLaTabla, 400),
      ('55000', motivoMsiEstado, 400),
    ];
    for (final (codigo, motivo, estado) in casos) {
      test(codigo, () async {
        servidor.fallar(
          funcionCrearMsi,
          ErrorForzado(codigo, 'texto técnico del servidor fin_msi $codigo',
              estado: estado),
        );
        await cola.encolar(tipo: TiposCola.msi, carga: carga(), id: 'msi1');
        final r = await cola.procesar();
        expect((r.enviados, r.reintentos, r.rechazados), (0, 0, 1));
        final m = await registro('msi1');
        expect(m.estado, EstadoPendiente.rechazado);
        expect(m.ultimoError, motivo);
        expect(m.ultimoError, isNot(contains(codigo)));
        expect(m.ultimoError, isNot(contains('servidor fin_msi')));
        expect(await cola.requierenAtencion(), hasLength(1));
      });
    }

    test('una columna que pone el servidor en la ficha no llega a la función '
        '(no da 42501)', () async {
      final c = carga()..['recibido_en'] = 'x';
      await cola.encolar(tipo: TiposCola.msi, carga: c, id: 'msi1');
      expect((await cola.procesar()).rechazados, 0);
    });

    test('22023 real: ficha y deuda que no son de la misma cuenta', () async {
      final c = carga();
      c['cuenta_pasivo_id'] = 'otra-cuenta';
      await cola.encolar(tipo: TiposCola.msi, carga: c, id: 'msi1');
      expect((await cola.procesar()).rechazados, 1);
      expect((await registro('msi1')).ultimoError, motivoMsiNoAceptada);
      sinRestos();
    });

    test('23505 real: el mismo id de la ficha con otro contenido no se pisa',
        () async {
      servidor.disponiblePorTarjetaDeuda['tarjeta1'] = 600000;
      await cola.encolar(tipo: TiposCola.msi, carga: carga(), id: 'msi1');
      await cola.procesar();
      // Mismo id con otro contenido: se prueba directo con el enviador.
      final enviador =
          EnviadorSupabase(cliente, tablas: tablasDeLaColaFinanzas);
      await expectLater(
        enviador.enviar(
          PeticionEnvio(
            id: 'msi1',
            tipo: TiposCola.msi,
            carga: {...carga(), 'monto_total_centavos': 700000},
            creadoEn: ahora,
            intento: 1,
          ),
        ),
        throwsA(
          isA<RechazoEnvio>().having(
            (e) => e.motivo,
            'motivo',
            motivoMsiOtroContenido,
          ),
        ),
      );
      expect(servidor.escriturasDeMsi, 1);
    });
  });

  test('una tabla que no es de Finanzas en «antes» se rechaza', () async {
    final mala = carga();
    (mala[claveFilasAntes]! as List).add({
      'tabla': 'personas',
      'fila': {'id': 'x'},
    });
    await cola.encolar(tipo: TiposCola.msi, carga: mala, id: 'msi1');
    final r = await cola.procesar();
    expect(r.rechazados, 1);
    expect(servidor.peticiones, isEmpty);
  });

  test('sin su cuenta o su deuda (o con piezas de más) se rechaza sin llamar',
      () async {
    final sinDeuda = carga()
      ..[claveFilasAntes] = [(carga()[claveFilasAntes]! as List).first];
    await cola.encolar(tipo: TiposCola.msi, carga: sinDeuda, id: 'msi1');
    final deMas = carga(id: 'msi2');
    (deMas[claveFilasDespues]! as List).add({
      'tabla': 'fin_cuentas',
      'fila': {'id': 'x'},
    });
    await cola.encolar(tipo: TiposCola.msi, carga: deMas, id: 'msi2');
    final r = await cola.procesar();
    expect(r.rechazados, 2);
    expect(servidor.peticiones, isEmpty);
    expect((await registro('msi1')).ultimoError, isNot(contains('Exception')));
  });

  test('una ficha suelta (sin «antes» ni «después») sigue subiendo a su tabla',
      () async {
    servidor.exigirDependenciasDeMsi = false;
    final suelta = filaMsi(msi(), hogarId: 'h1');
    await cola.encolar(tipo: TiposCola.msi, carga: suelta, id: 'msi1');
    expect((await cola.procesar()).enviados, 1);
    expect([for (final p in servidor.peticiones) p.tabla], ['fin_msi']);
    expect(llamadas(), isEmpty);
  });

  test('el vínculo de un MSI espera a la ficha (23503) y sube después', () async {
    servidor.disponiblePorTarjetaDeuda['tarjeta1'] = 100000;
    await cola.encolar(tipo: TiposCola.msi, carga: carga(), id: 'msi1');
    final v = filaVinculoEstadoCuenta(
      VinculoEstadoCuenta.deMsi(
        id: 'v1',
        libroId: 'l1',
        deudaId: 'tarjeta1',
        fechaCorte: Fecha(2026, 12, 15),
        msiId: 'msi1',
        resultado: ResultadoVinculo.conciliado,
        como: ComoVinculo.difiere,
        registradoPor: 'p1',
        registradoEn: DateTime.utc(2026, 12, 16),
      ),
      hogarId: 'h1',
    );
    expect(v.containsKey('movimiento_id'), isFalse);
    expect(v['msi_id'], 'msi1');
    expect(v['como'], 'difiere');
    await cola.encolar(tipo: TiposCola.vinculoMsi, carga: v, id: 'v1');
    await cola.procesar();
    expect(servidor.idsDe('fin_vinculos_estado_cuenta'), isEmpty);
    expect((await registro('v1')).estado, EstadoPendiente.pendiente);
    servidor.disponiblePorTarjetaDeuda['tarjeta1'] = 600000;
    ahora = ahora.add(const Duration(hours: 1));
    await cola.procesar();
    expect(servidor.idsDe('fin_vinculos_estado_cuenta'), ['v1']);
  });
}
