// La bandera «Papá conectado» (hogar_conexion_papa, migración 20261164) sube por
// la cola sin conexión: se fija con «actualizar y, si no existe, crear», nunca
// manda lo que pone el servidor, no sale de la tablet sin PIN y no se pierde
// sin señal.
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/cola/cola_sin_conexion.dart';
import 'package:gravity/nucleo/cola/contrato_hogar.dart';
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
    servidor = await PostgrestSimulado.iniciar();
    cliente = await servidor.cliente('uid-dueno');
    base = BaseLocal.enMemoria();
    ahora = DateTime(2026, 12, 10, 9);
    cola = ColaSinConexion(
      base: base,
      enviador: EnviadorSupabase(cliente, tablas: const {}),
      reloj: () => ahora,
    );
  });

  tearDown(() async {
    await cliente.dispose();
    await base.close();
    await servidor.cerrar();
  });

  Future<void> poner(bool conectado, {String hogar = 'h1'}) => cola.encolar(
    tipo: TipoColaHogar.conexionPapa,
    carga: {'hogar_id': hogar, 'conectado': conectado},
  );

  Object? valorEnServidor([String hogar = 'h1']) =>
      servidor.filas[tablaConexionPapa]?[hogar]?['conectado'];

  test('sin fila: actualiza (0 filas) y la crea con solo hogar_id y conectado',
      () async {
    await poner(true);
    final r = await cola.procesar();
    expect((r.enviados, r.rechazados), (1, 0));
    expect(valorEnServidor(), isTrue);
    expect(servidor.filas[tablaConexionPapa]!['h1']!.keys.toSet(), {
      'hogar_id',
      'conectado',
    });
    // Orden de las peticiones: PATCH (no había), POST (ignorar duplicados) y
    // PATCH (por si otro equipo la creó con otro valor).
    expect([for (final p in servidor.peticiones) p.metodo], [
      'PATCH',
      'POST',
      'PATCH',
    ]);
    // Nunca manda las columnas que pone el servidor.
    for (final p in servidor.peticiones.where((p) => p.metodo == 'POST')) {
      expect(p.columnas, {'hogar_id', 'conectado'});
    }
  });

  test('con fila: solo actualiza `conectado`', () async {
    servidor.sembrar(tablaConexionPapa, {'id': 'h1', 'hogar_id': 'h1', 'conectado': true});
    await poner(false);
    await cola.procesar();
    expect(valorEnServidor(), isFalse);
    expect([for (final p in servidor.peticiones) p.metodo], ['PATCH']);
    expect(servidor.peticiones.single.columnas, {'conectado'});
  });

  test('es idempotente: repetir el mismo valor no cambia nada ni falla',
      () async {
    await poner(true);
    await poner(true);
    final r = await cola.procesar();
    expect((r.enviados, r.rechazados), (2, 0));
    expect(valorEnServidor(), isTrue);
  });

  test('varios cambios sin señal suben en orden y gana el último', () async {
    servidor.caido = true;
    await poner(true);
    ahora = ahora.add(const Duration(seconds: 1));
    await poner(false);
    ahora = ahora.add(const Duration(seconds: 1));
    await poner(true);
    ahora = ahora.add(const Duration(seconds: 1));
    await poner(false);
    var r = await cola.procesar();
    expect(r.enviados, 0);
    expect(await cola.contarPendientes(), 4, reason: 'nada se pierde');
    servidor.caido = false;
    ahora = ahora.add(const Duration(minutes: 31));
    r = await cola.procesar();
    expect((r.enviados, r.rechazados), (4, 0));
    expect(valorEnServidor(), isFalse);
  });

  test('sin permiso (no es el dueño): pasa a "Por revisar", no se reintenta',
      () async {
    servidor.fallar(
      tablaConexionPapa,
      const ErrorForzado('42501', 'permission denied', estado: 403),
    );
    await poner(true);
    final r = await cola.procesar();
    expect((r.enviados, r.rechazados), (0, 1));
    expect(await cola.requierenAtencion(), hasLength(1));
  });

  test('una carga sin hogar o sin valor no se manda', () async {
    await cola.encolar(
      tipo: TipoColaHogar.conexionPapa,
      carga: {'conectado': true},
    );
    final r = await cola.procesar();
    expect(r.rechazados, 1);
    expect(servidor.peticiones, isEmpty);
  });

  test('desde la tablet de la casa (solo el nombre) no sube', () async {
    await cola.encolar(
      tipo: TipoColaHogar.conexionPapa,
      carga: {'hogar_id': 'h1', 'conectado': true},
      personaId: 'p1',
      origen: OrigenRegistro.tabletCasa,
    );
    final r = await cola.procesar();
    expect(r.rechazados, 1);
    expect(servidor.peticiones, isEmpty);
  });

  test('el enviador la sube en el nivel 0', () {
    final e = EnviadorSupabase(cliente, tablas: const {});
    expect(e.nivelDeSubida(TipoColaHogar.conexionPapa), 0);
  });
}
