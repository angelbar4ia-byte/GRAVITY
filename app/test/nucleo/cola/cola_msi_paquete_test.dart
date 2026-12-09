// Crear una compra a meses (MSI) contra una tarjeta sube por la cola como UN solo
// registro (la ficha con su cuenta pasivo, su deuda y la apertura) y, si el
// servidor la rechaza por el límite (FN001), no deja nada a medias (D36, cierre).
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

  test('el tipo está en la cola de Finanzas, antes de los movimientos', () {
    expect(tablasDeLaColaFinanzas[TiposCola.msi], 'fin_msi');
    expect(tablasDeLaColaFinanzas[TiposCola.vinculoMsi],
        'fin_vinculos_estado_cuenta');
    expect(nivelesDeSubidaFinanzas['fin_msi']!,
        lessThan(nivelesDeSubidaFinanzas['fin_movimientos']!));
    expect(nivelesDeSubidaFinanzas['fin_vinculos_estado_cuenta']!,
        greaterThan(nivelesDeSubidaFinanzas['fin_msi']!));
  });

  test('cabe: prueba la ficha, crea cuenta y deuda, repite la ficha y deja la '
      'apertura', () async {
    servidor.disponiblePorTarjetaDeuda['tarjeta1'] = 600000;
    await cola.encolar(tipo: TiposCola.msi, carga: carga(), id: 'msi1');
    final r = await cola.procesar();
    expect((r.enviados, r.reintentos, r.rechazados), (1, 0, 0));
    expect([
      for (final p in servidor.peticiones)
        if (p.metodo == 'POST') p.tabla,
    ], ['fin_msi', 'fin_cuentas', 'fin_deudas', 'fin_msi', 'fin_movimientos']);
    expect(servidor.idsDe('fin_msi'), ['msi1']);
    expect(servidor.idsDe('fin_movimientos'), ['ap-msi1']);
    expect(servidor.filas['fin_cuentas']!.containsKey('cuenta-msi1'), isTrue);
    expect(servidor.filas['fin_deudas']!.containsKey('deuda-msi1'), isTrue);
    // Ninguna fila lleva las claves reservadas ni columnas del servidor.
    for (final p in servidor.peticiones.where((p) => p.metodo == 'POST')) {
      expect(p.columnas, isNot(contains(claveFilasAntes)));
      expect(p.columnas, isNot(contains(claveFilasDespues)));
    }
    expect((await registro('msi1')).estado, EstadoPendiente.enviado);
  });

  test('FN001: no se crea NADA (ni cuenta, ni deuda, ni apertura) y se '
      'reintenta', () async {
    servidor.disponiblePorTarjetaDeuda['tarjeta1'] = 100000;
    await cola.encolar(tipo: TiposCola.msi, carga: carga(), id: 'msi1');
    final r = await cola.procesar();
    expect((r.enviados, r.reintentos, r.rechazados), (0, 1, 0));
    expect(servidor.peticiones.where((p) => p.metodo == 'POST'), hasLength(1));
    expect(servidor.idsDe('fin_msi'), isEmpty);
    expect(servidor.idsDe('fin_movimientos'), isEmpty);
    expect(postsA('fin_cuentas'), isEmpty);
    expect(postsA('fin_deudas'), isEmpty);
    expect((await registro('msi1')).estado, EstadoPendiente.pendiente);
    expect(await cola.requierenAtencion(), isEmpty);
  });

  test('FN001 durante ~24 h: pasa a «Por revisar» sin cuenta ni deuda '
      'huérfanas; descartarla tampoco deja nada', () async {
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
    expect(servidor.idsDe('fin_msi'), isEmpty);
    expect(servidor.idsDe('fin_movimientos'), isEmpty);
    expect(servidor.filas['fin_cuentas']!.keys,
        isNot(contains('cuenta-msi1')));
    expect(servidor.filas['fin_deudas']!.keys, isNot(contains('deuda-msi1')));
    await cola.descartar('msi1');
    expect((await registro('msi1')).estado, EstadoPendiente.descartado);
    expect(servidor.filas['fin_deudas']!.keys, isNot(contains('deuda-msi1')));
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

  test('sin la apertura (saldo cero) también sube', () async {
    await cola.encolar(
      tipo: TiposCola.msi,
      carga: carga(conApertura: false),
      id: 'msi1',
    );
    expect((await cola.procesar()).enviados, 1);
    expect(servidor.idsDe('fin_movimientos'), isEmpty);
  });

  test('tarjeta sin límite: una sola ronda con 23503 interno y sin reintentos',
      () async {
    await cola.encolar(tipo: TiposCola.msi, carga: carga(), id: 'msi1');
    final r = await cola.procesar();
    expect((r.enviados, r.reintentos), (1, 0));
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
