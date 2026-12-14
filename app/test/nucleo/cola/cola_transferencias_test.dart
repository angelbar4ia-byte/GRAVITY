// Proponer una transferencia entre personas sin señal (decisión del dueño,
// 11/dic/2026; migración 20261179): la propuesta se guarda en la cola sin
// conexión y se envía al volver la red, sin duplicarse.
//
// - Contrato: nombre de función, de parámetros, tipos y cuáles tienen valor por
//   omisión salen de la migración (falla si backend renombra algo).
// - Sin señal: queda en la cola con su `p_id` y su `p_fecha` fijados al encolar.
// - Reintentos: siempre el MISMO `p_id` y la MISMA fecha (aunque cambie el día);
//   una respuesta perdida no duplica.
// - Doble toque: mismo id, una sola propuesta.
// - Rechazo definitivo (23505, 42501, 22023): sale de la cola, no se reintenta y
//   la persona lee un motivo en español sin códigos ni cifras.
// - Tras un reenvío se lee el estado real desde `fin_transferencias`.
import 'dart:convert';

import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/finanzas/datos/fuente_tablas.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio.dart'
    show ErrorFinanzas;
import 'package:gravity/modulos/finanzas/datos/transferencias.dart';
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/cola/cola_sin_conexion.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_supabase.dart' show tablasDeLaColaFinanzas;
import 'package:gravity/nucleo/cola/contrato_servidor.dart';
import 'package:gravity/nucleo/cola/contrato_transferencias.dart';
import 'package:gravity/nucleo/cola/enviador_supabase.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'postgrest_simulado.dart' show ErrorForzado;
import 'servidor_transferencias_simulado.dart';

const _ana = 'ana';
const _cuenta = 'cta-debito';
const _alex = 'alex';

void main() {
  group('contrato con la migración 20261179', () {
    final firma = firmaDeProponer();
    final contrato = rpcsDeTransferencias[TipoColaTransferencias.proponer]!;

    test('la función y sus siete parámetros existen con esos tipos', () {
      expect(contrato.funcion, funcionProponerTransferencia);
      expect(firma.parametros, hasLength(7));
      for (final p in contrato.permitidos) {
        expect(
          firma.tipoDe(p),
          contrato.obligatorios[p] ?? contrato.opcionales[p],
          reason: p,
        );
      }
      expect(firma.nombres, contrato.permitidos);
    });

    test('la app manda todo lo que el servidor exige y exige p_fecha', () {
      expect(contrato.obligatorios.keys.toSet(), firma.sinDefault);
      expect(contrato.nulosPermitidos, {'p_destino_persona'});
      // `p_fecha` tiene valor por omisión (el del servidor), pero la app la
      // manda SIEMPRE: un reenvío al día siguiente sería «otro contenido».
      expect(firma.sinDefault, isNot(contains('p_fecha')));
      expect(contrato.exigidosPorLaApp, {'p_fecha'});
    });

    test('es un tipo personal (dinero): nunca desde la tablet de la casa', () {
      expect(esTipoPersonal(TipoColaTransferencias.proponer), isTrue);
      expect(TipoColaTransferencias.proponer, 'finanzas.transferencia.proponer');
    });

    test('sube después de las cuentas y de las subcuentas de la casa', () {
      expect(nivelProponerTransferencia, greaterThan(nivelesDeSubidaFinanzas['fin_cuentas']!));
      expect(
        nivelProponerTransferencia,
        greaterThanOrEqualTo(nivelesDeSubidaFinanzas['fin_casa_subcuentas']!),
      );
    });

    test('la carga de una propuesta trae exactamente los parámetros', () {
      for (final p in [
        PropuestaTransferencia(
          ruta: RutaTransferencia.duenoACasa,
          cuentaOrigenId: _cuenta,
          montoCentavos: 100,
          fecha: Fecha(2026, 12, 11),
          subcuentaId: 'sub-luz',
        ),
        PropuestaTransferencia(
          ruta: RutaTransferencia.parejaADueno,
          cuentaOrigenId: _cuenta,
          destinoPersonaId: _alex,
          montoCentavos: 100,
          fecha: Fecha(2026, 12, 11),
        ),
      ]) {
        expect(p.error, isNull);
        expect(p.carga.keys.toSet(), contrato.permitidos);
        expect(p.carga['p_fecha'], '2026-12-11');
        expect(p.carga['p_nota'], isNull);
      }
    });

    test('los motivos y el aviso fijo van en español, sin cifras ni códigos', () {
      for (final m in [
        motivoTransferenciaSinPermiso,
        motivoTransferenciaNoAceptada,
        motivoTransferenciaIdEnUso,
        motivoTransferenciaVersiones,
        motivoTransferenciaExpirada,
        avisoTransferenciaSeEnviaConSenal,
      ]) {
        expect(m, isNot(matches(RegExp(r'\d'))), reason: m);
        expect(m, isNot(contains('23505')));
        expect(m, isNot(contains('PGRST')));
      }
      expect(avisoTransferenciaSeEnviaConSenal, 'Se enviará cuando haya señal');
    });
  });

  group('con el servidor simulado', () {
    late ServidorTransferenciasSimulado servidor;
    late SupabaseClient cliente;
    late BaseLocal base;
    late DateTime ahora;
    late ColaSinConexion cola;
    late RepositorioTransferenciasSupabase repo;

    setUp(() async {
      ahora = DateTime(2026, 12, 11, 9);
      servidor = await ServidorTransferenciasSimulado.iniciar();
      servidor.cuentasDe[_ana] = {_cuenta};
      cliente = await servidor.cliente(_ana);
      base = BaseLocal.enMemoria();
      cola = ColaSinConexion(
        base: base,
        enviador: EnviadorSupabase(
          cliente,
          tablas: tablasDeLaColaFinanzas,
          reloj: () => ahora,
        ),
        reloj: () => ahora,
      );
      repo = RepositorioTransferenciasSupabase(
        FuenteTablasSupabase(() => cliente),
        cola: cola,
        personaId: _ana,
        hoy: () => Fecha.deDateTime(ahora),
      );
    });

    tearDown(() async {
      await cliente.dispose();
      await base.close();
      await servidor.cerrar();
    });

    PropuestaTransferencia propuesta({String? id, String? nota}) =>
        PropuestaTransferencia(
          id: id,
          ruta: RutaTransferencia.duenoACasa,
          cuentaOrigenId: _cuenta,
          montoCentavos: 123456,
          fecha: Fecha.deDateTime(ahora),
          subcuentaId: 'sub-luz',
          nota: nota ?? '',
        );

    Future<List<RegistroPendiente>> registros() => cola.registros();

    test('con señal sube de inmediato y lee el estado real del servidor',
        () async {
      final r = await repo.enviarPropuesta(propuesta());
      expect(r.enCola, isFalse);
      expect(r.estado, EstadoTransferencia.pendiente);
      expect(servidor.propuestas, hasLength(1));
      final guardada = servidor.propuestas.values.single;
      expect(guardada['fecha'], '2026-12-11');
      expect(guardada['monto_centavos'], 123456);
      expect((await registros()).single.estado, EstadoPendiente.enviado);
      // El servidor dice lo que pasó después (el receptor ya respondió).
      guardada['estado'] = 'confirmada';
      final otra = await repo.enviarPropuesta(propuesta(id: r.id));
      expect(otra.estado, EstadoTransferencia.confirmada);
    });

    test('sin señal queda en la cola con su id y su fecha fijados al encolar',
        () async {
      servidor.caido = true;
      final p = propuesta();
      final r = await repo.enviarPropuesta(p);
      expect(r.enCola, isTrue);
      expect(r.estado, isNull);
      final reg = (await registros()).single;
      expect(reg.id, p.id, reason: 'el id de la cola es el p_id');
      expect(reg.tipo, TipoColaTransferencias.proponer);
      expect(reg.estado, EstadoPendiente.pendiente);
      final carga = (jsonDecode(reg.carga) as Map).cast<String, Object?>();
      expect(carga['p_id'], p.id);
      expect(carga['p_fecha'], '2026-12-11');
      expect(carga.containsKey('p_destino_persona'), isTrue);
      expect(carga['p_destino_persona'], isNull, reason: 'va a la casa');
      expect(servidor.propuestas, isEmpty);
    });

    test('«intentarYa: false» ni toca la red: queda en la cola y listo',
        () async {
      servidor.caido = true;
      final r = await repo.enviarPropuesta(propuesta(), intentarYa: false);
      expect(r.enCola, isTrue);
      expect(servidor.llamadas, isEmpty);
    });

    test('al volver la red se envía con el MISMO id y la MISMA fecha, aunque '
        'sea otro día', () async {
      servidor.caido = true;
      final p = propuesta();
      await repo.enviarPropuesta(p);
      // Otro día, vuelve la señal, y la cola reintenta.
      ahora = DateTime(2026, 12, 12, 8);
      servidor.caido = false;
      final resumen = await cola.procesar();
      expect(resumen.enviados, 1);
      expect(servidor.llamadas.map((l) => l['p_id']), [p.id]);
      expect(servidor.llamadas.single['p_fecha'], '2026-12-11');
      expect(servidor.propuestas, hasLength(1));
      expect((await registros()).single.estado, EstadoPendiente.enviado);
    });

    test('reintentos tras caídas y una respuesta perdida: siempre el mismo '
        'p_id y una sola propuesta', () async {
      servidor.caido = true;
      final p = propuesta();
      await repo.enviarPropuesta(p);
      ahora = ahora.add(const Duration(hours: 1));
      await cola.procesar(); // sigue caído
      servidor.caido = false;
      servidor.perderRespuestas = 1; // guardó, pero el cliente no lo supo
      ahora = ahora.add(const Duration(hours: 1));
      await cola.procesar();
      expect((await registros()).single.estado, EstadoPendiente.pendiente);
      expect(servidor.propuestas, hasLength(1));
      ahora = ahora.add(const Duration(hours: 1));
      await cola.procesar();
      expect((await registros()).single.estado, EstadoPendiente.enviado);
      expect(servidor.propuestas, hasLength(1), reason: 'sin duplicar');
      expect({for (final l in servidor.llamadas) l['p_id']}, {p.id});
      expect({for (final l in servidor.llamadas) l['p_fecha']}, {'2026-12-11'});
    });

    test('un 5xx también se reintenta con el mismo id', () async {
      servidor.fallar(
        const ErrorForzado('PGRST002', 'Sin conexión con la base', estado: 503),
      );
      final p = propuesta();
      final r = await repo.enviarPropuesta(p);
      expect(r.enCola, isTrue);
      ahora = ahora.add(const Duration(hours: 1));
      await cola.procesar();
      expect(servidor.propuestas.keys, [p.id]);
    });

    test('doble toque: el mismo id no crea otra propuesta', () async {
      final p = propuesta();
      final resultados = await Future.wait([
        repo.enviarPropuesta(p),
        repo.enviarPropuesta(p),
      ]);
      expect({for (final r in resultados) r.id}, {p.id});
      expect(await registros(), hasLength(1));
      expect(servidor.propuestas, hasLength(1));
      // Y uno más tarde, ya enviada: tampoco.
      await repo.enviarPropuesta(p);
      expect(await registros(), hasLength(1));
      expect(servidor.propuestas, hasLength(1));
    });

    test('doble toque sin señal: una sola entrada en la cola', () async {
      servidor.caido = true;
      final p = propuesta();
      await repo.enviarPropuesta(p, intentarYa: false);
      await repo.enviarPropuesta(p, intentarYa: false);
      expect(await registros(), hasLength(1));
    });

    for (final (codigo, motivo) in [
      ('42501', motivoTransferenciaSinPermiso),
      ('22023', motivoTransferenciaNoAceptada),
      ('23505', motivoTransferenciaIdEnUso),
    ]) {
      test('rechazo definitivo $codigo: sale de la cola, no se reintenta y se '
          'avisa en español', () async {
        servidor.fallar(ErrorForzado(codigo, 'Texto del servidor 999'));
        final p = propuesta();
        Object? error;
        try {
          await repo.enviarPropuesta(p);
        } catch (e) {
          error = e;
        }
        expect(error, isA<PropuestaRechazada>());
        final mensaje = (error as ErrorFinanzas).mensaje;
        expect(mensaje, motivo);
        expect(mensaje, isNot(contains(codigo)));
        expect(mensaje, isNot(contains('servidor 999')));
        expect(mensaje, isNot(matches(RegExp(r'\d'))));
        final reg = (await registros()).single;
        expect(reg.estado, EstadoPendiente.descartado);
        // Aunque pase el tiempo, ya no se vuelve a intentar.
        ahora = ahora.add(const Duration(days: 2));
        await cola.procesar();
        expect(servidor.llamadas, hasLength(1));
        expect(servidor.propuestas, isEmpty);
      });
    }

    test('un rechazo en segundo plano queda en «Por revisar» con su motivo, '
        'sin reintentarse', () async {
      servidor.caido = true;
      final p = propuesta();
      await repo.enviarPropuesta(p);
      servidor.caido = false;
      servidor.fallar(const ErrorForzado('42501', 'no'));
      ahora = ahora.add(const Duration(hours: 1));
      final resumen = await cola.procesar();
      expect(resumen.rechazados, 1);
      final reg = (await registros()).single;
      expect(reg.estado, EstadoPendiente.rechazado);
      expect(reg.ultimoError, motivoTransferenciaSinPermiso);
      ahora = ahora.add(const Duration(days: 1));
      await cola.procesar();
      expect(servidor.llamadas, hasLength(1));
    });

    test('una propuesta que no se pudo enviar en una semana no se manda',
        () async {
      servidor.caido = true;
      await repo.enviarPropuesta(propuesta());
      servidor.caido = false;
      ahora = ahora.add(plazoPropuestaTransferencia + const Duration(hours: 1));
      await cola.procesar();
      final reg = (await registros()).single;
      expect(reg.estado, EstadoPendiente.rechazado);
      expect(reg.ultimoError, motivoTransferenciaExpirada);
      expect(servidor.llamadas, isEmpty);
    });

    test('una propuesta inválida nunca entra a la cola', () async {
      expect(
        () => repo.enviarPropuesta(
          PropuestaTransferencia(
            ruta: RutaTransferencia.duenoACasa,
            cuentaOrigenId: _cuenta,
            montoCentavos: 100,
            fecha: Fecha(2026, 12, 11),
          ),
        ),
        throwsA(isA<ErrorFinanzas>()),
        reason: 'a la casa falta la subcuenta',
      );
      expect(
        () => repo.enviarPropuesta(
          PropuestaTransferencia(
            ruta: RutaTransferencia.parejaADueno,
            cuentaOrigenId: '',
            destinoPersonaId: _alex,
            montoCentavos: 100,
            fecha: Fecha(2026, 12, 11),
          ),
        ),
        throwsA(isA<ErrorFinanzas>()),
        reason: 'falta la cuenta',
      );
      expect(await registros(), isEmpty);
    });

    test('a una persona: p_destino_persona va y p_subcuenta no', () async {
      final r = await repo.enviarPropuesta(
        PropuestaTransferencia(
          ruta: RutaTransferencia.parejaADueno,
          cuentaOrigenId: _cuenta,
          destinoPersonaId: _alex,
          montoCentavos: 5000,
          fecha: Fecha(2026, 12, 11),
        ),
      );
      expect(r.enCola, isFalse);
      final l = servidor.llamadas.single;
      expect(l['p_destino_persona'], _alex);
      expect(l['p_subcuenta'], isNull);
    });

    test('toString de la propuesta y del resultado no lleva cifras', () {
      final p = propuesta();
      expect('$p', isNot(matches(RegExp(r'\d'))));
      expect('${const ResultadoPropuesta.enCola('x')}', isNot(contains('123')));
    });
  });
}
