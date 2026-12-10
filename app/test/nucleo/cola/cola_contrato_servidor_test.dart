// La cola sin conexión cumple el contrato del servidor de Finanzas
// (supabase/README.md, «Contrato para la app»), probada contra un PostgREST
// simulado (postgrest_simulado.dart) que aplica las reglas del servidor:
//
// - 23503 (falta algo de lo que depende) se REINTENTA; no va a "requiere
//   atención" y no detiene al resto de la ronda.
// - 23505 con el mismo id y otro contenido es un duplicado real (requiere
//   atención); el mismo id con el mismo contenido no hace nada y no falla.
// - 23514, 22023, 55000 y 42501 son permanentes (requieren atención).
// - Orden de subida por dependencia: cuentas antes que movimientos; el ajuste
//   antes que su conciliación; el cierre (con sus partidas y abonos) antes de
//   marcar la semana cerrada.
// - La carga nunca lleva columnas que pone el servidor.
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/finanzas/datos/filas_fase2.dart';
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/cola/cola_sin_conexion.dart';
import 'package:gravity/nucleo/cola/contrato_servidor.dart';
import 'package:gravity/nucleo/cola/enviador_supabase.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'postgrest_simulado.dart';

const _tablas = {
  'finanzas.cuenta': 'fin_cuentas',
  'finanzas.movimiento': 'fin_movimientos',
  'finanzas.conciliacion': 'fin_conciliaciones',
  'finanzas.cierre': 'fin_cierres',
  'finanzas.cierre_partida': 'fin_cierre_partidas',
  'finanzas.cierre_abono': 'fin_cierre_abonos',
  'finanzas.importacion': 'fin_importaciones',
  // Hoy la ficha del MSI se guarda directo (necesita señal); la cola, si algún
  // día la sube, ya la trata igual que a un movimiento (spec 13.8, punto 4).
  'finanzas.msi': 'fin_msi',
};
const _actualizaciones = {'finanzas.semana_cerrada': 'fin_semanas'};

// ---------------------------------------------------------------- filas

Map<String, Object?> cuenta(String id) => {
  'id': id,
  'hogar_id': 'h1',
  'libro_id': 'l1',
  'nombre': 'Cuenta $id',
  'tipo': 'banco',
  'estado': 'activa',
};

Map<String, Object?> mov(
  String id, {
  String origen = 'c1',
  String destino = 'c2',
  int monto = 18500,
  String? anulaA,
  String? tipo,
}) => {
  'id': id,
  'hogar_id': 'h1',
  'tipo': tipo ?? (anulaA == null ? 'gasto' : 'anulacion'),
  'fecha': '2026-10-22',
  'registrado_en': '2026-10-22T14:00:00.000Z',
  'cuenta_origen_id': origen,
  'cuenta_destino_id': destino,
  'monto_centavos': monto,
  'realizado_por': 'p1',
  'registrado_por': 'p1',
  'via': 'manual',
  'anula_a': anulaA,
};

Map<String, Object?> conciliacion(String id, {String? ajuste}) => {
  'id': id,
  'hogar_id': 'h1',
  'libro_id': 'l1',
  'cuenta_id': 'c1',
  'fecha': '2026-10-22',
  'saldo_declarado': 1000,
  'saldo_calculado': 900,
  'ajuste_movimiento_id': ajuste,
  'persona_id': 'p1',
  'creado_en': '2026-10-22T14:00:00.000Z',
};

Map<String, Object?> importacion(String id) => {
  'id': id,
  'hogar_id': 'h1',
  'archivo': 'presupuesto.xlsx',
  'hoja': 'Hoja 1',
  'filas_leidas': 10,
  'filas_creadas': 9,
  'filas_omitidas': 1,
  'persona_id': 'p1',
  'creado_en': '2026-10-22T14:00:00.000Z',
};

Map<String, Object?> cierre(
  String id, {
  String semana = 's1',
  String hora = '14',
}) => {
  'id': id,
  'hogar_id': 'h1',
  'libro_id': 'l1',
  'semana_id': semana,
  'version': 1,
  'ingreso_real': 100,
  'cerrado_en': '2026-10-22T$hora:00:00.000Z',
};

Map<String, Object?> cierrePartida(String id, String cierreId) => {
  'id': id,
  'hogar_id': 'h1',
  'libro_id': 'l1',
  'cierre_id': cierreId,
  'partida_id': 'pt1',
  'gastado': 100,
};

Map<String, Object?> cierreAbono(String id, String cierreId) => {
  'id': id,
  'hogar_id': 'h1',
  'libro_id': 'l1',
  'cierre_id': cierreId,
  'deuda_id': 'd1',
  'planeado': 100,
  'real': 100,
  'minimo': 50,
};

Map<String, Object?> semana(String id, {String estado = 'por_cerrar'}) => {
  'id': id,
  'hogar_id': 'h1',
  'libro_id': 'l1',
  'estado': estado,
};

void main() {
  late PostgrestSimulado servidor;
  late SupabaseClient cliente;
  late BaseLocal base;
  late DateTime ahora;
  late ColaSinConexion cola;

  ColaSinConexion colaCon(
    EnviadorSupabase enviador, {
    int intentosMaximos = 20,
    int intentosMaximosPorDependencia = 100,
  }) => ColaSinConexion(
    base: base,
    enviador: enviador,
    reloj: () => ahora,
    intentosMaximos: intentosMaximos,
    intentosMaximosPorDependencia: intentosMaximosPorDependencia,
  );

  EnviadorSupabase enviadorNormal() => EnviadorSupabase(
    cliente,
    tablas: _tablas,
    actualizaciones: _actualizaciones,
  );

  setUp(() async {
    servidor = await PostgrestSimulado.iniciar();
    cliente = await servidor.cliente('uid-ana');
    base = BaseLocal.enMemoria();
    ahora = DateTime(2026, 10, 22, 14);
    cola = colaCon(enviadorNormal());
  });

  tearDown(() async {
    await cliente.dispose();
    await base.close();
    await servidor.cerrar();
  });

  /// Encola [fila] (su `id` es el del registro).
  Future<void> poner(String tipo, Map<String, Object?> fila) =>
      cola.encolar(tipo: tipo, carga: fila, id: fila['id']! as String);

  Future<RegistroPendiente> registro(String id) async =>
      (await cola.registros()).singleWhere((r) => r.id == id);

  void sembrarCuentas() {
    servidor
      ..sembrar('fin_cuentas', cuenta('c1'))
      ..sembrar('fin_cuentas', cuenta('c2'));
  }

  List<String> idsEnviados(String tabla) => [
    for (final p in servidor.peticiones)
      if (p.metodo == 'POST' && p.tabla == tabla) p.id!,
  ];

  group('23503: falta algo de lo que depende', () {
    test('se reintenta, no requiere atención y la ronda sigue', () async {
      await poner('finanzas.movimiento', mov('m1')); // c1 y c2 aún no existen
      await poner('finanzas.importacion', importacion('i1')); // no depende

      final r = await cola.procesar();
      expect((r.enviados, r.reintentos, r.rechazados), (1, 1, 0));
      expect(servidor.idsDe('fin_importaciones'), ['i1']);

      final m1 = await registro('m1');
      expect(m1.estado, EstadoPendiente.pendiente);
      expect(m1.intentos, 1);
      expect(m1.siguienteIntento, ahora.add(const Duration(seconds: 5)));
      expect(m1.ultimoError, allOf(contains('23503'), contains('c1')));
      expect(await cola.requierenAtencion(), isEmpty);

      // Lo que faltaba llega (otro dispositivo): aún no pasa la espera.
      sembrarCuentas();
      final antes = servidor.peticiones.length;
      await cola.procesar();
      expect(servidor.peticiones, hasLength(antes));

      ahora = ahora.add(const Duration(seconds: 5));
      expect((await cola.procesar()).enviados, 1);
      expect(servidor.idsDe('fin_movimientos'), ['m1']);
      expect((await registro('m1')).estado, EstadoPendiente.enviado);
    });

    test('la espera crece con cada reintento', () async {
      await poner('finanzas.movimiento', mov('m1'));
      for (final segundos in const [5, 10, 20, 40]) {
        await cola.procesar();
        final m1 = await registro('m1');
        expect(
          m1.siguienteIntento,
          ahora.add(Duration(seconds: segundos)),
          reason: 'intento ${m1.intentos}',
        );
        ahora = m1.siguienteIntento!;
      }
    });

    test(
      'no cuenta contra el límite de fallos de red; tiene el suyo',
      () async {
        await poner('finanzas.movimiento', mov('m1'));
        for (var i = 0; i < 25; i++) {
          await cola.procesar();
          ahora = ahora.add(const Duration(hours: 1));
        }
        final m1 = await registro('m1');
        expect(m1.estado, EstadoPendiente.pendiente);
        expect(m1.intentos, 25);
        expect(await cola.requierenAtencion(), isEmpty);

        // Con su propio límite, pasado el cual lo ve la persona.
        final corta = colaCon(
          enviadorNormal(),
          intentosMaximosPorDependencia: 27,
        );
        await corta.procesar();
        ahora = ahora.add(const Duration(hours: 1));
        await corta.procesar();
        final fin = await registro('m1');
        expect(fin.estado, EstadoPendiente.rechazado);
        expect(
          fin.ultimoError,
          allOf(contains('Falló 27 veces'), contains('23503')),
        );
      },
    );
  });

  group('FN001: compra que excede el límite de la tarjeta (D36)', () {
    // c1 es la tarjeta (origen de la compra); c2 es el comercio/destino.
    // Un abono sale de c3 (banco) hacia la tarjeta c1.
    void sembrarConTarjeta(int disponible) {
      servidor
        ..sembrar('fin_cuentas', cuenta('c1'))
        ..sembrar('fin_cuentas', cuenta('c2'))
        ..sembrar('fin_cuentas', cuenta('c3'))
        ..disponiblePorTarjeta['c1'] = disponible;
    }

    Map<String, Object?> abono(String id, int monto) =>
        mov(id, origen: 'c3', destino: 'c1', monto: monto, tipo: 'pago');

    test(
      'se reintenta como dependencia: no es rechazo y la ronda sigue',
      () async {
        sembrarConTarjeta(10000);
        await poner('finanzas.movimiento', mov('m1', monto: 18500)); // excede
        await poner('finanzas.importacion', importacion('i1')); // no depende

        final r = await cola.procesar();
        expect((r.enviados, r.reintentos, r.rechazados), (1, 1, 0));
        expect(servidor.idsDe('fin_importaciones'), ['i1']);
        expect(servidor.idsDe('fin_movimientos'), isEmpty);

        final m1 = await registro('m1');
        expect(m1.estado, EstadoPendiente.pendiente);
        expect(m1.intentos, 1);
        expect(m1.siguienteIntento, ahora.add(const Duration(seconds: 5)));
        expect(await cola.requierenAtencion(), isEmpty);
        // Lo guardado para mostrar no es el texto crudo del servidor.
        expect(m1.ultimoError, motivoLimiteTarjetaExcedido);
        expect(m1.ultimoError, isNot(contains('FN001')));
        expect(m1.ultimoError, isNot(contains('limite_tarjeta_excedido')));
      },
    );

    test('tras un abono que sube lo disponible, la compra pasa', () async {
      sembrarConTarjeta(10000);
      await poner('finanzas.movimiento', mov('m1', monto: 18500));
      await cola.procesar();
      expect((await registro('m1')).estado, EstadoPendiente.pendiente);

      // El abono llega después (de otro dispositivo o encolado más tarde).
      await poner('finanzas.movimiento', abono('a1', 10000));
      ahora = ahora.add(const Duration(seconds: 5));
      // Misma ronda: la compra (creada antes) se reintenta primero y aún no
      // cabe; el abono sube y deja lugar.
      final r = await cola.procesar();
      expect((r.enviados, r.reintentos, r.rechazados), (1, 1, 0));
      expect(servidor.idsDe('fin_movimientos'), ['a1']);
      expect((await registro('m1')).intentos, 2);

      ahora = ahora.add(const Duration(seconds: 10));
      expect((await cola.procesar()).enviados, 1);
      expect(servidor.idsDe('fin_movimientos'), containsAll(['m1', 'a1']));
      expect(servidor.idsDe('fin_movimientos'), hasLength(2));
      expect((await registro('m1')).estado, EstadoPendiente.enviado);
      expect((await registro('m1')).ultimoError, isNull);
      expect(await cola.requierenAtencion(), isEmpty);
    });

    // CAMBIO DE COMPORTAMIENTO (decisión del dueño, 10/dic/2026): antes `FN001`
    // compartía el límite de las demás dependencias
    // (`intentosMaximosPorDependencia`: 100 intentos, unos dos días). Ahora pasa
    // a «Por revisar» a las 24 horas aproximadamente, con límite propio. Las dos
    // pruebas que fijaban lo anterior («agota los intentos» con
    // `intentosMaximosPorDependencia: 3` y «con límite por omisión sigue en la
    // cola» tras 25 h) se reemplazan por estas, con el reloj simulado.

    /// Reintenta la compra `m1` cada vez que le toca (siguiendo su
    /// `siguienteIntento`, como lo haría el temporizador de la app) hasta que
    /// deja de estar pendiente. Devuelve el tiempo transcurrido desde el primer
    /// intento y el registro final.
    Future<({Duration transcurrido, RegistroPendiente fin})> hastaQueSeResuelva(
      ColaSinConexion c, {
      int maximoDeRondas = 500,
    }) async {
      final inicio = ahora;
      for (var ronda = 0; ronda < maximoDeRondas; ronda++) {
        await c.procesar();
        final r = await registro('m1');
        if (r.estado != EstadoPendiente.pendiente) {
          return (transcurrido: ahora.difference(inicio), fin: r);
        }
        ahora = r.siguienteIntento!;
      }
      throw StateError('No se resolvió en $maximoDeRondas rondas');
    }

    test('pasa a Por revisar a las ~24 h (57 intentos con la espera por '
        'omisión), con su motivo y sin perderse ni duplicarse', () async {
      sembrarConTarjeta(10000);
      await poner('finanzas.movimiento', mov('m1', monto: 18500));

      // A las 23 h 42 min 35 s (intento 56) todavía sigue en la cola.
      final inicio = ahora;
      for (var i = 0; i < 56; i++) {
        await cola.procesar();
        final r = await registro('m1');
        expect(r.estado, EstadoPendiente.pendiente, reason: 'intento ${i + 1}');
        expect(r.intentos, i + 1);
        ahora = r.siguienteIntento!;
      }
      expect(
        ahora.difference(inicio),
        const Duration(hours: 23, minutes: 42, seconds: 35) +
            const Duration(minutes: 30), // el 57.º intento
        reason: 'el intento 57 le toca 24 h 12 min 35 s después del primero',
      );
      expect(await cola.requierenAtencion(), isEmpty);

      // El intento 57 (24 h 12 min 35 s después del primero) lo manda a revisar.
      await cola.procesar();
      final fin = await registro('m1');
      expect(fin.estado, EstadoPendiente.rechazado);
      expect(fin.intentos, 57);
      expect(
        ahora.difference(inicio),
        const Duration(hours: 24, minutes: 12, seconds: 35),
      );
      expect(fin.ultimoError, motivoLimiteTarjetaExcedido);
      expect(fin.ultimoError, isNot(contains('Falló')));
      expect(fin.ultimoError, isNot(contains('FN001')));
      expect(fin.ultimoError, isNot(contains('limite_tarjeta_excedido')));
      expect(await cola.requierenAtencion(), hasLength(1));
      // No se perdió (sigue en la base local) ni subió al servidor.
      expect(await cola.registros(), hasLength(1));
      expect(servidor.idsDe('fin_movimientos'), isEmpty);

      // No se reintenta solo: ninguna petición más.
      final antes = servidor.peticiones.length;
      ahora = ahora.add(const Duration(days: 1));
      await cola.procesar();
      expect(servidor.peticiones, hasLength(antes));
    });

    test(
      'el plazo es de 24 h y no de las 25 h ni de los dos días de antes',
      () async {
        sembrarConTarjeta(10000);
        await poner('finanzas.movimiento', mov('m1', monto: 18500));
        final r = await hastaQueSeResuelva(cola);
        expect(r.fin.estado, EstadoPendiente.rechazado);
        expect(
          r.transcurrido,
          greaterThanOrEqualTo(plazoLimiteTarjetaExcedido),
        );
        // Como mucho, una espera máxima (30 min) por encima de las 24 h.
        expect(
          r.transcurrido,
          lessThanOrEqualTo(
            plazoLimiteTarjetaExcedido +
                const PoliticaReintentos().esperaMaxima,
          ),
        );
      },
    );

    test('un abono que sube antes de las 24 h salva la compra', () async {
      sembrarConTarjeta(10000);
      await poner('finanzas.movimiento', mov('m1', monto: 18500));
      // Pasan unas 20 horas rechazada por el límite.
      final inicio = ahora;
      while (ahora.difference(inicio) < const Duration(hours: 20)) {
        await cola.procesar();
        ahora = (await registro('m1')).siguienteIntento!;
      }
      expect((await registro('m1')).estado, EstadoPendiente.pendiente);
      // Llega el abono (otro dispositivo): sube el disponible.
      servidor.disponiblePorTarjeta['c1'] = 20000;
      await cola.procesar();
      expect((await registro('m1')).estado, EstadoPendiente.enviado);
      expect(servidor.idsDe('fin_movimientos'), ['m1']);
      expect(await cola.requierenAtencion(), isEmpty);
    });

    test('el límite de FN001 es propio: intentosMaximosPorDependencia no lo '
        'acorta ni lo alarga', () async {
      sembrarConTarjeta(10000);
      final conTope = colaCon(
        enviadorNormal(),
        intentosMaximosPorDependencia: 3,
      );
      await conTope.encolar(
        tipo: 'finanzas.movimiento',
        carga: mov('m1', monto: 18500),
        id: 'm1',
      );
      for (var i = 0; i < 10; i++) {
        await conTope.procesar();
        ahora = (await registro('m1')).siguienteIntento!;
      }
      final r = await registro('m1');
      expect(r.estado, EstadoPendiente.pendiente);
      expect(r.intentos, 10);
    });

    test(
      'las demás dependencias (23503) siguen con intentosMaximosPorDependencia '
      'aunque haya una compra rechazada por el límite',
      () async {
        sembrarConTarjeta(10000);
        final conTope = colaCon(
          enviadorNormal(),
          intentosMaximosPorDependencia: 3,
        );
        // m1: FN001 (cuentas c1 y c2 existen, excede el disponible).
        await conTope.encolar(
          tipo: 'finanzas.movimiento',
          carga: mov('m1', monto: 18500),
          id: 'm1',
        );
        // m2: 23503 (su cuenta de origen no existe en el servidor).
        await conTope.encolar(
          tipo: 'finanzas.movimiento',
          carga: mov('m2', origen: 'no-existe', destino: 'c2'),
          id: 'm2',
        );
        for (var i = 0; i < 3; i++) {
          await conTope.procesar();
          ahora = ahora.add(const Duration(hours: 1));
        }
        final m1 = (await conTope.registros()).singleWhere((r) => r.id == 'm1');
        final m2 = (await conTope.registros()).singleWhere((r) => r.id == 'm2');
        expect(m1.estado, EstadoPendiente.pendiente, reason: 'FN001: ~24 h');
        expect(
          m2.estado,
          EstadoPendiente.rechazado,
          reason: '23503: 3 intentos',
        );
        expect(
          m2.ultimoError,
          allOf(contains('Falló 3 veces'), contains('23503')),
        );
      },
    );

    test(
      'el plazo sigue la política de espera de la cola (no un número fijo)',
      () async {
        sembrarConTarjeta(10000);
        // Espera de 1 hora fija: 24 h = 25 intentos (el 25.º llega a las 24 h).
        final fija = ColaSinConexion(
          base: base,
          enviador: enviadorNormal(),
          reloj: () => ahora,
          politica: const PoliticaReintentos(
            esperaInicial: Duration(hours: 1),
            factor: 1,
            esperaMaxima: Duration(hours: 1),
          ),
        );
        await fija.encolar(
          tipo: 'finanzas.movimiento',
          carga: mov('m1', monto: 18500),
          id: 'm1',
        );
        final r = await hastaQueSeResuelva(fija);
        expect(r.fin.estado, EstadoPendiente.rechazado);
        expect(r.fin.intentos, 25);
        expect(r.transcurrido, const Duration(hours: 24));
      },
    );

    test('un reenvío tras una respuesta perdida no duplica ni se reevalúa '
        'contra su propio monto', () async {
      sembrarConTarjeta(10000);
      await poner('finanzas.movimiento', mov('m1', monto: 10000)); // cabe justo
      servidor.perderRespuestas = 1; // guardó, pero el cliente no lo supo
      await cola.procesar();
      expect((await registro('m1')).estado, EstadoPendiente.pendiente);
      expect(servidor.idsDe('fin_movimientos'), ['m1']);

      ahora = ahora.add(const Duration(hours: 1));
      final r = await cola.procesar();
      expect((r.enviados, r.rechazados), (1, 0));
      expect(servidor.idsDe('fin_movimientos'), ['m1']); // una sola fila
      expect((await registro('m1')).estado, EstadoPendiente.enviado);
      expect(servidor.disponiblePorTarjeta['c1'], 0); // consumió una vez
    });

    test('FN001 forzado por el servidor tampoco detiene al resto', () async {
      sembrarCuentas();
      servidor.fallar(
        'fin_movimientos',
        const ErrorForzado('FN001', 'limite_tarjeta_excedido'),
      );
      await poner('finanzas.movimiento', mov('m1'));
      await poner('finanzas.movimiento', mov('m2'));
      final r = await cola.procesar();
      expect((r.enviados, r.reintentos, r.rechazados), (1, 1, 0));
      expect(servidor.idsDe('fin_movimientos'), ['m2']);
      expect((await registro('m1')).estado, EstadoPendiente.pendiente);
    });

    test(
      'el enviador lanza FaltaDependenciaEnvio con motivo legible',
      () async {
        sembrarCuentas();
        servidor.fallar(
          'fin_movimientos',
          const ErrorForzado('FN001', 'limite_tarjeta_excedido'),
        );
        await expectLater(
          enviadorNormal().enviar(
            PeticionEnvio(
              id: 'm1',
              tipo: 'finanzas.movimiento',
              carga: mov('m1'),
              creadoEn: ahora,
              intento: 1,
            ),
          ),
          throwsA(
            isA<FaltaDependenciaEnvio>()
                .having((e) => e.motivo, 'motivo', motivoLimiteTarjetaExcedido)
                .having((e) => e.motivoLegible, 'motivoLegible', isTrue),
          ),
        );
      },
    );

    test('el enviador de un MSI completo lanza FaltaDependenciaEnvio con el '
        'mismo motivo legible cuando fin_msi_crear da FN001', () async {
      servidor.fallar(
        'fin_msi_crear',
        const ErrorForzado('FN001', 'limite_tarjeta_excedido'),
      );
      await expectLater(
        enviadorNormal().enviar(
          PeticionEnvio(
            id: 'msi1',
            tipo: 'finanzas.msi',
            carga: {
              'hogar_id': 'h1',
              'libro_id': 'l1',
              'deuda_id': 'd-msi1',
              'cuenta_pasivo_id': 'cp-msi1',
              claveFilasAntes: [
                {
                  'tabla': 'fin_cuentas',
                  'fila': {'id': 'cp-msi1', 'hogar_id': 'h1'},
                },
                {
                  'tabla': 'fin_deudas',
                  'fila': {'id': 'd-msi1', 'hogar_id': 'h1'},
                },
              ],
            },
            creadoEn: ahora,
            intento: 1,
          ),
        ),
        throwsA(
          isA<FaltaDependenciaEnvio>()
              .having((e) => e.motivo, 'motivo', motivoLimiteTarjetaExcedido)
              .having((e) => e.motivoLegible, 'motivoLegible', isTrue)
              .having(
                (e) => e.plazoMaximo,
                'plazo',
                plazoLimiteTarjetaExcedido,
              ),
        ),
      );
      expect(servidor.peticiones.map((p) => p.tabla), ['fin_msi_crear']);
    });

    test(
      'el resto de la clasificación no cambia (400/42P10, 23514…)',
      () async {
        sembrarCuentas();
        for (final codigo in ['42P10', '23514', '22023', '42501']) {
          servidor.fallar(
            'fin_movimientos',
            ErrorForzado(codigo, 'texto del servidor'),
          );
        }
        for (final id in ['m1', 'm2', 'm3', 'm4']) {
          await poner('finanzas.movimiento', mov(id));
        }
        final r = await cola.procesar();
        expect((r.enviados, r.reintentos, r.rechazados), (0, 0, 4));
        for (final id in ['m1', 'm2', 'm3', 'm4']) {
          final m = await registro(id);
          expect(m.estado, EstadoPendiente.rechazado);
          expect(m.ultimoError, isNot(motivoLimiteTarjetaExcedido));
        }
        expect(clasificarErrorPostgrest('42P10'), ResultadoEnvio.rechazado);
      },
    );
  });

  group(
    'FN001: ficha de un MSI nuevo que no cabe en la tarjeta (D36, CE41)',
    () {
      Msi msi({
        String id = 'msi1',
        int total = 600000,
        ViaMsi via = ViaMsi.manual,
        int pagadas = 0,
      }) => Msi(
        id: id,
        libroId: 'l1',
        deudaId: 'd-$id',
        tarjetaDeudaId: 'tarjeta1',
        cuentaPasivoId: 'cp-$id',
        fechaCompra: Fecha(2026, 10, 1),
        montoTotal: total,
        mensualidades: 12,
        via: via,
        pagadasAlCrear: pagadas,
      );

      Future<void> ponerMsi(Msi m) =>
          poner('finanzas.msi', filaMsi(m, hogarId: 'h1'));

      test('se reintenta como dependencia con el motivo legible, sin detener '
          'la ronda', () async {
        servidor.disponiblePorTarjetaDeuda['tarjeta1'] = 100000;
        await ponerMsi(msi());
        await poner('finanzas.importacion', importacion('i1'));
        final r = await cola.procesar();
        expect((r.enviados, r.reintentos, r.rechazados), (1, 1, 0));
        expect(servidor.idsDe('fin_msi'), isEmpty);
        final m = await registro('msi1');
        expect(m.estado, EstadoPendiente.pendiente);
        expect(m.ultimoError, motivoLimiteTarjetaExcedido);
        expect(m.ultimoError, isNot(contains('FN001')));
        expect(await cola.requierenAtencion(), isEmpty);
      });

      test('pasa a Por revisar a las ~24 h (57 intentos), igual que un '
          'movimiento', () async {
        servidor.disponiblePorTarjetaDeuda['tarjeta1'] = 100000;
        await ponerMsi(msi());
        final inicio = ahora;
        for (var i = 0; i < 56; i++) {
          await cola.procesar();
          final r = await registro('msi1');
          expect(
            r.estado,
            EstadoPendiente.pendiente,
            reason: 'intento ${i + 1}',
          );
          ahora = r.siguienteIntento!;
        }
        await cola.procesar();
        final fin = await registro('msi1');
        expect(fin.estado, EstadoPendiente.rechazado);
        expect(fin.intentos, 57);
        expect(
          ahora.difference(inicio),
          const Duration(hours: 24, minutes: 12, seconds: 35),
        );
        expect(fin.ultimoError, motivoLimiteTarjetaExcedido);
        expect(servidor.idsDe('fin_msi'), isEmpty);
      });

      test('un MSI importado o en curso pasa aunque no quepa; sin las dos '
          'columnas el servidor lo rechaza (lo más estricto)', () async {
        servidor.disponiblePorTarjetaDeuda['tarjeta1'] = 100000;
        await ponerMsi(msi(id: 'a', via: ViaMsi.importacion));
        await ponerMsi(msi(id: 'b', pagadas: 3));
        // La fila sin `via` ni `pagadas_al_crear` (la app anterior a 20261163).
        final vieja =
            filaMsi(
                msi(id: 'c', via: ViaMsi.importacion),
                hogarId: 'h1',
              )
              ..remove('via')
              ..remove('pagadas_al_crear');
        await poner('finanzas.msi', vieja);
        final r = await cola.procesar();
        expect((r.enviados, r.reintentos, r.rechazados), (2, 1, 0));
        expect(servidor.idsDe('fin_msi'), unorderedEquals(['a', 'b']));
        expect((await registro('c')).estado, EstadoPendiente.pendiente);
      });

      test('un MSI que cabe justo pasa; con un abono posterior pasa el que '
          'no cabía', () async {
        servidor.disponiblePorTarjetaDeuda['tarjeta1'] = 600000;
        await ponerMsi(msi());
        expect((await cola.procesar()).enviados, 1);
        expect(servidor.idsDe('fin_msi'), ['msi1']);

        await ponerMsi(msi(id: 'msi2'));
        await cola.procesar();
        expect((await registro('msi2')).estado, EstadoPendiente.pendiente);
        servidor.disponiblePorTarjetaDeuda['tarjeta1'] =
            600000; // llegó un abono
        ahora = ahora.add(const Duration(hours: 1));
        await cola.procesar();
        expect((await registro('msi2')).estado, EstadoPendiente.enviado);
      });

      test('la fila del MSI no lleva columnas del servidor y cabe en el '
          'contrato', () {
        final fila = filaMsi(msi(), hogarId: 'h1');
        expect(
          fila.keys.where(
            (c) => (columnasQuePoneElServidor['fin_msi'] ?? {}).contains(c),
          ),
          isEmpty,
        );
        expect(fila['via'], 'manual');
        expect(fila['pagadas_al_crear'], 0);
      });
    },
  );

  group('23505: mismo id', () {
    test(
      'con otro contenido es un duplicado real: requiere atención',
      () async {
        servidor.sembrar('fin_movimientos', mov('m1', monto: 100));
        await poner('finanzas.movimiento', mov('m1', monto: 200));

        final r = await cola.procesar();
        expect((r.enviados, r.reintentos, r.rechazados), (0, 0, 1));
        final m1 = await registro('m1');
        expect(m1.estado, EstadoPendiente.rechazado);
        expect(
          m1.ultimoError,
          allOf(
            contains('23505'),
            contains('otro contenido'),
            contains('duplicado'),
          ),
        );
        expect(await cola.requierenAtencion(), hasLength(1));
        // Lo que ya estaba no se pisa.
        expect(
          servidor.filas['fin_movimientos']!['m1']!['monto_centavos'],
          100,
        );

        // No se reintenta solo.
        ahora = ahora.add(const Duration(days: 1));
        final antes = servidor.peticiones.length;
        await cola.procesar();
        expect(servidor.peticiones, hasLength(antes));
      },
    );

    test('con el mismo contenido no hace nada y no falla', () async {
      servidor.sembrar('fin_movimientos', {
        ...mov('m1'),
        // Lo que puso el servidor: no se compara.
        'recibido_en': '2026-10-21T00:00:00Z',
        'libro_origen_id': 'l1',
      });
      await poner('finanzas.movimiento', mov('m1'));

      final r = await cola.procesar();
      expect((r.enviados, r.reintentos, r.rechazados), (1, 0, 0));
      expect(servidor.idsDe('fin_movimientos'), ['m1']);
      expect(
        servidor.filas['fin_movimientos']!['m1']!['recibido_en'],
        '2026-10-21T00:00:00Z',
      );
      expect(await cola.requierenAtencion(), isEmpty);
    });

    test(
      'la hora de cierre del dispositivo no cuenta como otro contenido',
      () async {
        servidor.sembrar('fin_cierres', cierre('z1', hora: '10'));
        await poner('finanzas.cierre', cierre('z1', hora: '14'));
        final r = await cola.procesar();
        expect((r.enviados, r.rechazados), (1, 0));
      },
    );

    test(
      'tras una respuesta perdida, el reenvío no duplica ni falla',
      () async {
        sembrarCuentas();
        await poner('finanzas.movimiento', mov('m1'));
        servidor.perderRespuestas = 1;

        // El servidor guardó, pero el teléfono no lo supo.
        expect((await cola.procesar()).reintentos, 1);
        expect(servidor.idsDe('fin_movimientos'), ['m1']);
        expect((await registro('m1')).estado, EstadoPendiente.pendiente);

        ahora = ahora.add(const Duration(seconds: 5));
        final r = await cola.procesar();
        expect((r.enviados, r.reintentos, r.rechazados), (1, 0, 0));
        expect(servidor.idsDe('fin_movimientos'), ['m1']);
        expect(idsEnviados('fin_movimientos'), ['m1', 'm1']);
      },
    );
  });

  group('permanentes: requieren atención y no se reintentan solos', () {
    for (final (codigo, texto, estado) in [
      ('23514', 'regla de la tabla', 400),
      ('22023', 'combinación', 400),
      ('55000', 'estado actual', 400),
      ('42501', 'Sin permiso', 403),
    ]) {
      test(codigo, () async {
        sembrarCuentas();
        servidor.fallar(
          'fin_movimientos',
          ErrorForzado(codigo, 'Mensaje del servidor $codigo', estado: estado),
        );
        await poner('finanzas.movimiento', mov('m1'));
        await poner('finanzas.importacion', importacion('i1'));

        final r = await cola.procesar();
        // Lo permanente no detiene al resto de la ronda.
        expect((r.enviados, r.reintentos, r.rechazados), (1, 0, 1));
        final m1 = await registro('m1');
        expect(m1.estado, EstadoPendiente.rechazado);
        expect(m1.ultimoError, allOf(contains(codigo), contains(texto)));
        expect(await cola.requierenAtencion(), hasLength(1));

        final antes = servidor.peticiones.length;
        ahora = ahora.add(const Duration(days: 1));
        await cola.procesar();
        expect(servidor.peticiones, hasLength(antes));

        // La persona decide reintentar (ya se corrigió) y sube.
        await cola.reintentar('m1');
        expect((await cola.procesar()).enviados, 1);
        expect(servidor.idsDe('fin_movimientos'), ['m1']);
      });
    }
  });

  test('servidor caído (503): se reintenta y se detiene la ronda', () async {
    servidor.caido = true;
    await poner('finanzas.movimiento', mov('m1'));
    await poner('finanzas.importacion', importacion('i1'));

    final r = await cola.procesar();
    expect((r.enviados, r.reintentos, r.rechazados), (0, 1, 0));
    expect(servidor.peticiones, hasLength(1));
    expect((await registro('m1')).estado, EstadoPendiente.pendiente);
    expect(await cola.requierenAtencion(), isEmpty);
  });

  group('orden de subida por dependencia', () {
    test(
      'cuentas antes que movimientos, aunque el movimiento se creó primero',
      () async {
        await poner('finanzas.movimiento', mov('m1'));
        await poner('finanzas.cuenta', cuenta('c1'));
        await poner('finanzas.cuenta', cuenta('c2'));

        final r = await cola.procesar();
        expect((r.enviados, r.reintentos, r.rechazados), (3, 0, 0));
        expect(servidor.ordenDeTablas, ['fin_cuentas', 'fin_movimientos']);
        expect(servidor.peticiones, hasLength(3)); // sin un solo 23503
        expect(idsEnviados('fin_cuentas'), ['c1', 'c2']);
      },
    );

    test('el ajuste antes que su conciliación', () async {
      sembrarCuentas();
      await poner('finanzas.conciliacion', conciliacion('k1', ajuste: 'aj1'));
      await poner('finanzas.movimiento', mov('aj1'));

      final r = await cola.procesar();
      expect((r.enviados, r.reintentos, r.rechazados), (2, 0, 0));
      expect(servidor.ordenDeTablas, ['fin_movimientos', 'fin_conciliaciones']);
    });

    test(
      'el cierre con sus partidas y abonos antes de marcar la semana cerrada',
      () async {
        servidor.sembrar('fin_semanas', semana('s1'));
        await poner('finanzas.semana_cerrada', {
          'id': 's1',
          'estado': 'cerrada',
        });
        await poner('finanzas.cierre_abono', cierreAbono('za1', 'z1'));
        await poner('finanzas.cierre_partida', cierrePartida('zp1', 'z1'));
        await poner('finanzas.cierre', cierre('z1'));

        final r = await cola.procesar();
        expect((r.enviados, r.reintentos, r.rechazados), (4, 0, 0));
        expect(servidor.ordenDeTablas, [
          'fin_cierres',
          'fin_cierre_abonos',
          'fin_cierre_partidas',
          'fin_semanas#PATCH',
        ]);
        expect(servidor.filas['fin_semanas']!['s1']!['estado'], 'cerrada');
      },
    );

    test('sin orden, la semana se marca antes del cierre y el servidor la '
        'rechaza (55000)', () async {
      servidor.sembrar('fin_semanas', semana('s1'));
      // Sin niveles (todo de nivel 0): solo cuenta el orden de creación.
      cola = colaCon(
        EnviadorSupabase(
          cliente,
          tablas: _tablas,
          actualizaciones: _actualizaciones,
          niveles: const {},
        ),
      );
      await poner('finanzas.semana_cerrada', {'id': 's1', 'estado': 'cerrada'});
      await poner('finanzas.cierre', cierre('z1'));

      final r = await cola.procesar();
      expect(r.rechazados, 1);
      final cerrar = await registro('s1');
      expect(cerrar.estado, EstadoPendiente.rechazado);
      expect(cerrar.ultimoError, contains('55000'));
    });

    test('dentro de un mismo nivel se conserva el orden de creación', () async {
      await poner('finanzas.movimiento', mov('m1'));
      await poner('finanzas.movimiento', mov('m2', anulaA: 'm1'));
      await poner('finanzas.movimiento', mov('m3', monto: 500));
      await poner('finanzas.cuenta', cuenta('c1'));
      await poner('finanzas.cuenta', cuenta('c2'));

      final r = await cola.procesar();
      expect((r.enviados, r.reintentos, r.rechazados), (5, 0, 0));
      // La anulación sube después del movimiento que anula, sin 23503.
      expect(idsEnviados('fin_movimientos'), ['m1', 'm2', 'm3']);
    });

    test('lo que no sabe de niveles sube en el orden de siempre', () async {
      sembrarCuentas();
      await poner('otro.tipo', {'id': 'x1'});
      await poner('finanzas.movimiento', mov('m1'));
      cola = colaCon(
        EnviadorSupabase(
          cliente,
          tablas: {..._tablas, 'otro.tipo': 'tabla_de_otro_modulo'},
        ),
      );
      await cola.procesar();
      // Nivel 0 (sin conocer): antes que los movimientos.
      expect(servidor.ordenDeTablas, [
        'tabla_de_otro_modulo',
        'fin_movimientos',
      ]);
    });
  });

  group('cambio de estado de la semana (idempotente)', () {
    setUp(() {
      servidor
        ..sembrar('fin_semanas', semana('s1'))
        ..sembrar('fin_cierres', cierre('z1'));
    });

    test('tras una respuesta perdida, el reenvío no da 55000', () async {
      await poner('finanzas.semana_cerrada', {'id': 's1', 'estado': 'cerrada'});
      servidor.perderRespuestas = 1;

      expect((await cola.procesar()).reintentos, 1);
      expect(servidor.filas['fin_semanas']!['s1']!['estado'], 'cerrada');

      ahora = ahora.add(const Duration(seconds: 5));
      final r = await cola.procesar();
      expect((r.enviados, r.reintentos, r.rechazados), (1, 0, 0));
      expect(await cola.requierenAtencion(), isEmpty);
    });

    test('si la semana aún no existe en el servidor, se reintenta', () async {
      servidor.filas['fin_semanas']!.clear();
      await poner('finanzas.semana_cerrada', {'id': 's1', 'estado': 'cerrada'});
      await poner('finanzas.importacion', importacion('i1'));

      final r = await cola.procesar();
      expect((r.enviados, r.reintentos, r.rechazados), (1, 1, 0));
      final cerrar = await registro('s1');
      expect(cerrar.estado, EstadoPendiente.pendiente);
      expect(cerrar.ultimoError, contains('aún no existe'));

      servidor.sembrar('fin_semanas', semana('s1'));
      ahora = ahora.add(const Duration(seconds: 5));
      expect((await cola.procesar()).enviados, 1);
      expect(servidor.filas['fin_semanas']!['s1']!['estado'], 'cerrada');
    });

    test('sin cierre en el servidor, el servidor lo rechaza (55000)', () async {
      servidor.filas['fin_cierres']!.clear();
      await poner('finanzas.semana_cerrada', {'id': 's1', 'estado': 'cerrada'});
      final r = await cola.procesar();
      expect(r.rechazados, 1);
      expect((await registro('s1')).ultimoError, contains('55000'));
    });
  });

  group('columnas que pone el servidor', () {
    test('la carga nunca las lleva', () async {
      servidor
        ..sembrar('fin_cierres', cierre('z1'))
        ..sembrar('fin_semanas', semana('s1'));
      // Como si quien encola hubiera copiado una fila leída del servidor.
      await poner('finanzas.cuenta', {
        ...cuenta('c1'),
        'clase': 'activo',
        'liquida': true,
        'creada_en': '2026-10-01T00:00:00Z',
      });
      await poner('finanzas.cuenta', cuenta('c2'));
      await poner('finanzas.movimiento', {
        ...mov('m1'),
        'recibido_en': '2026-10-22T14:00:01Z',
        'libro_origen_id': 'l1',
        'libro_destino_id': 'l1',
      });
      await poner('finanzas.conciliacion', {
        ...conciliacion('k1'),
        'diferencia': 100,
      });
      await poner('finanzas.cierre_abono', {
        ...cierreAbono('za1', 'z1'),
        'diferido': 0,
      });
      await poner('finanzas.semana_cerrada', {
        'id': 's1',
        'estado': 'cerrada',
        'reaperturas': 3,
      });

      final r = await cola.procesar();
      expect((r.enviados, r.reintentos, r.rechazados), (6, 0, 0));
      for (final p in servidor.peticiones) {
        final prohibidas = columnasQuePoneElServidor[p.tabla] ?? const {};
        expect(
          p.columnas.where(prohibidas.contains),
          isEmpty,
          reason: '${p.metodo} ${p.tabla} lleva columnas del servidor',
        );
      }
      // Y lo demás sí viaja.
      final movimiento = servidor.peticiones.firstWhere(
        (p) => p.tabla == 'fin_movimientos',
      );
      expect(
        movimiento.columnas,
        containsAll(['id', 'monto_centavos', 'registrado_en']),
      );
      expect(
        servidor.peticiones.firstWhere((p) => p.metodo == 'PATCH').columnas,
        {'estado'},
      );
    });

    test('el servidor simulado sí rechaza (42501) lo que las lleva', () async {
      // Sin la protección del enviador, esta carga se rechazaría para siempre.
      await expectLater(
        cliente
            .from('fin_movimientos')
            .upsert(
              {...mov('m1'), 'recibido_en': '2026-10-22T14:00:01Z'},
              onConflict: 'id',
              ignoreDuplicates: true,
            ),
        throwsA(
          isA<PostgrestException>().having((e) => e.code, 'código', '42501'),
        ),
      );
    });

    test('registrado_en: si falta, sube la hora del dispositivo, siempre la '
        'misma', () async {
      sembrarCuentas();
      final registrada = ahora.toUtc().toIso8601String();
      final sin = mov('m1')..remove('registrado_en');
      await poner('finanzas.movimiento', sin);
      servidor.perderRespuestas = 1;

      await cola.procesar();
      ahora = ahora.add(const Duration(seconds: 5));
      final r = await cola.procesar();
      // Si cambiara entre reintentos, el reenvío sería "otro contenido" (23505).
      expect((r.enviados, r.rechazados), (1, 0));
      final horas = [
        for (final p in servidor.peticiones)
          if (p.metodo == 'POST') (p.cuerpo! as Map)['registrado_en'],
      ];
      expect(horas, hasLength(2));
      expect(horas.toSet(), {registrada});
    });
  });
}
