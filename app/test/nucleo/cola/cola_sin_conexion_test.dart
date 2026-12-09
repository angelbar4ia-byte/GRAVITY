import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/cola/cola_sin_conexion.dart';
import 'package:gravity/nucleo/cola/enviador_supabase.dart';

/// Servidor simulado: falla mientras [conSenal] es `false` y guarda por id
/// (como `ON CONFLICT (id) DO NOTHING`).
class EnviadorFalso implements Enviador {
  bool conSenal = false;
  bool lanzarExcepcion = false;
  final Set<String> rechazarTipos = {};

  /// Tipos a los que "les falta algo de lo que dependen" (23503).
  final Set<String> faltaDependencia = {};
  final Map<String, Map<String, Object?>> servidor = {};
  final List<String> intentos = [];
  Completer<void>? pausa;

  @override
  Future<ResultadoEnvio> enviar(PeticionEnvio peticion) async {
    intentos.add(peticion.id);
    if (pausa != null) await pausa!.future;
    if (lanzarExcepcion) throw StateError('sin red');
    if (!conSenal) return ResultadoEnvio.reintentar;
    if (faltaDependencia.contains(peticion.tipo)) {
      throw const FaltaDependenciaEnvio('Falta la cuenta c1');
    }
    if (rechazarTipos.contains(peticion.tipo)) return ResultadoEnvio.rechazado;
    servidor.putIfAbsent(peticion.id, () => peticion.carga);
    return ResultadoEnvio.enviado;
  }
}

void main() {
  late BaseLocal base;
  late EnviadorFalso enviador;
  late DateTime ahora;
  late ColaSinConexion cola;
  var siguienteId = 0;

  setUp(() {
    base = BaseLocal.enMemoria();
    enviador = EnviadorFalso();
    ahora = DateTime(2026, 10, 20, 8);
    siguienteId = 0;
    cola = ColaSinConexion(
      base: base,
      enviador: enviador,
      reloj: () => ahora,
      generarId: () => 'id-${siguienteId++}',
    );
  });

  tearDown(() => base.close());

  test(
    'encolar guarda con UUID, tipo, carga JSON y estado pendiente',
    () async {
      final real = ColaSinConexion(base: base, enviador: enviador);
      final id = await real.encolar(
        tipo: 'finanzas.gasto',
        carga: {'monto_centavos': 12550, 'nota': 'súper'},
      );
      expect(
        id,
        matches(
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
          ),
        ),
      );
      final registros = await real.registros();
      expect(registros, hasLength(1));
      expect(registros.single.tipo, 'finanzas.gasto');
      expect(registros.single.carga, '{"monto_centavos":12550,"nota":"súper"}');
      expect(registros.single.estado, EstadoPendiente.pendiente);
      expect(registros.single.intentos, 0);
    },
  );

  test(
    'sin señal falla, y al volver la señal se sube (servidor simulado)',
    () async {
      await cola.encolar(tipo: 'habitos.marca', carga: {'hecho': true});

      final sinSenal = await cola.procesar();
      expect(sinSenal.enviados, 0);
      expect(sinSenal.reintentos, 1);
      expect(sinSenal.restantes, 1);
      expect(enviador.servidor, isEmpty);

      // Vuelve la señal, pero aún no pasa la espera: no se intenta.
      enviador.conSenal = true;
      final antes = await cola.procesar();
      expect(antes.enviados, 0);
      expect(enviador.intentos, hasLength(1));

      ahora = ahora.add(const Duration(seconds: 5));
      final despues = await cola.procesar();
      expect(despues.enviados, 1);
      expect(despues.restantes, 0);
      expect(enviador.servidor.keys, ['id-0']);
      final registro = (await cola.registros()).single;
      expect(registro.estado, EstadoPendiente.enviado);
      expect(registro.intentos, 2);
      expect(registro.ultimoError, isNull);
    },
  );

  test('la espera crece con cada intento fallido', () async {
    await cola.encolar(tipo: 't', carga: {});
    for (final espera in const [5, 10, 20, 40]) {
      await cola.procesar();
      final registro = (await cola.registros()).single;
      expect(
        registro.siguienteIntento,
        ahora.add(Duration(seconds: espera)),
        reason: 'intento ${registro.intentos}',
      );
      ahora = registro.siguienteIntento!;
    }
    expect((await cola.registros()).single.intentos, 4);
  });

  test('PoliticaReintentos tiene tope', () {
    const politica = PoliticaReintentos(
      esperaInicial: Duration(seconds: 5),
      esperaMaxima: Duration(minutes: 1),
    );
    expect(politica.esperaTras(1), const Duration(seconds: 5));
    expect(politica.esperaTras(2), const Duration(seconds: 10));
    expect(politica.esperaTras(5), const Duration(seconds: 60));
    expect(politica.esperaTras(30), const Duration(minutes: 1));
  });

  test(
    'PoliticaReintentos.intentosParaAcumular convierte un plazo en intentos',
    () {
      // Política por omisión: 5 s, ×2, tope de 30 min. Las esperas 1 a 9 suman
      // 2,555 s y de la 10 en adelante son de 1,800 s.
      const politica = PoliticaReintentos();
      Duration antesDelIntento(int k) =>
          [for (var n = 1; n < k; n++) politica.esperaTras(n)]
              .fold(Duration.zero, (a, b) => a + b);
      expect(
        antesDelIntento(56),
        const Duration(hours: 23, minutes: 42, seconds: 35),
      );
      expect(
        antesDelIntento(57),
        const Duration(hours: 24, minutes: 12, seconds: 35),
      );

      // 24 h: el primer intento que llega a las 24 h o más es el 57.
      expect(politica.intentosParaAcumular(const Duration(hours: 24)), 57);
      // Frontera: el intento 57 llega a las 24 h 12 min 35 s; con ese plazo
      // exacto es el 57, y un segundo más es el 58.
      expect(
        politica.intentosParaAcumular(
          const Duration(hours: 24, minutes: 12, seconds: 35),
        ),
        57,
      );
      expect(
        politica.intentosParaAcumular(
          const Duration(hours: 24, minutes: 12, seconds: 36),
        ),
        58,
      );
      // Plazos nulos o negativos: al primer intento.
      expect(politica.intentosParaAcumular(Duration.zero), 1);
      expect(politica.intentosParaAcumular(const Duration(seconds: -5)), 1);
      // Una espera de 5 s alcanza 5 s en el 2.º intento.
      expect(politica.intentosParaAcumular(const Duration(seconds: 5)), 2);
      // Sin espera nunca llega al plazo: devuelve el tope.
      const sinEspera = PoliticaReintentos(
        esperaInicial: Duration.zero,
        esperaMaxima: Duration.zero,
      );
      expect(
        sinEspera.intentosParaAcumular(
          const Duration(hours: 1),
          topeDeIntentos: 50,
        ),
        50,
      );
    },
  );

  test('idempotencia: el mismo id no se duplica ni se reenvía', () async {
    enviador.conSenal = true;
    await cola.encolar(tipo: 't', carga: {'v': 1}, id: 'uuid-fijo');
    await cola.encolar(tipo: 't', carga: {'v': 2}, id: 'uuid-fijo');
    expect(await cola.registros(), hasLength(1));
    expect(await cola.contarPendientes(), 1);

    await cola.procesar();
    await cola.procesar();
    expect(enviador.intentos, ['uuid-fijo']);
    expect(enviador.servidor['uuid-fijo'], {'v': 1});

    // Encolar de nuevo un id ya enviado tampoco lo revive.
    await cola.encolar(tipo: 't', carga: {'v': 3}, id: 'uuid-fijo');
    await cola.procesar();
    expect(enviador.intentos, ['uuid-fijo']);
  });

  test(
    'envía en orden de creación y detiene la ronda si falla la red',
    () async {
      for (var i = 0; i < 3; i++) {
        await cola.encolar(tipo: 't', carga: {'n': i});
      }
      final resumen = await cola.procesar();
      expect(enviador.intentos, ['id-0']);
      expect(resumen.restantes, 3);

      enviador.conSenal = true;
      ahora = ahora.add(const Duration(minutes: 1));
      final segundo = await cola.procesar();
      expect(segundo.enviados, 3);
      expect(enviador.intentos, ['id-0', 'id-0', 'id-1', 'id-2']);
    },
  );

  test('una excepción del enviador cuenta como reintento', () async {
    enviador.lanzarExcepcion = true;
    await cola.encolar(tipo: 't', carga: {});
    final resumen = await cola.procesar();
    expect(resumen.reintentos, 1);
    final registro = (await cola.registros()).single;
    expect(registro.estado, EstadoPendiente.pendiente);
    expect(registro.ultimoError, contains('sin red'));
  });

  test('lo rechazado no se reintenta y no detiene a los demás', () async {
    enviador
      ..conSenal = true
      ..rechazarTipos.add('malo');
    await cola.encolar(tipo: 'malo', carga: {});
    await cola.encolar(tipo: 'bueno', carga: {});
    final resumen = await cola.procesar();
    expect(resumen.rechazados, 1);
    expect(resumen.enviados, 1);
    expect(resumen.restantes, 0);
    final estados = [for (final r in await cola.registros()) r.estado];
    expect(estados, [EstadoPendiente.rechazado, EstadoPendiente.enviado]);
    await cola.procesar();
    expect(enviador.intentos, hasLength(2));
  });

  test('dos llamadas a procesar comparten la misma ronda', () async {
    enviador
      ..conSenal = true
      ..pausa = Completer<void>();
    await cola.encolar(tipo: 't', carga: {});
    final primera = cola.procesar();
    final segunda = cola.procesar();
    expect(identical(primera, segunda), isTrue);
    enviador.pausa!.complete();
    await primera;
    expect(enviador.intentos, ['id-0']);
  });

  test('vigilarPendientes avisa cuántos faltan', () async {
    final valores = <int>[];
    final suscripcion = cola.vigilarPendientes().listen(valores.add);
    await pumpEventQueue();
    await cola.encolar(tipo: 't', carga: {});
    await pumpEventQueue();
    enviador.conSenal = true;
    await cola.procesar();
    await pumpEventQueue();
    await suscripcion.cancel();
    expect(valores.first, 0);
    expect(valores, contains(1));
    expect(valores.last, 0);
  });

  test('limpiarEnviados borra solo lo enviado y viejo', () async {
    enviador.conSenal = true;
    await cola.encolar(tipo: 't', carga: {});
    await cola.procesar();
    enviador.conSenal = false;
    await cola.encolar(tipo: 't', carga: {});
    ahora = ahora.add(const Duration(days: 8));
    expect(await cola.limpiarEnviados(), 1);
    expect(await cola.registros(), hasLength(1));
  });

  test('clasificarErrorPostgrest', () {
    // Contrato del servidor: 23503 se reintenta; el resto de lo que valida el
    // servidor es permanente (requiere atención).
    expect(clasificarErrorPostgrest('23503'), ResultadoEnvio.reintentar);
    for (final codigo in ['23505', '23514', '22023', '55000', '42501']) {
      expect(
        clasificarErrorPostgrest(codigo),
        ResultadoEnvio.rechazado,
        reason: codigo,
      );
    }
    expect(clasificarErrorPostgrest('22P02'), ResultadoEnvio.rechazado);
    expect(clasificarErrorPostgrest('PGRST301'), ResultadoEnvio.reintentar);
    expect(clasificarErrorPostgrest(null), ResultadoEnvio.reintentar);
    // Pasajeros: servidor caído u ocupado, conexión con la base, tiempo.
    for (final codigo in [
      '503',
      '502',
      '429',
      'PGRST000',
      '57014',
      '57P01',
      '40001',
      '40P01',
      '08006',
      '53300',
    ]) {
      expect(
        clasificarErrorPostgrest(codigo),
        ResultadoEnvio.reintentar,
        reason: codigo,
      );
    }
    // Permanentes: requieren atención (no se reintentan sin fin, M16).
    for (final codigo in ['PGRST204', '42703', '42P01', 'P0001', '400']) {
      expect(
        clasificarErrorPostgrest(codigo),
        ResultadoEnvio.rechazado,
        reason: codigo,
      );
    }
  });

  group('falta de dependencia y orden de subida', () {
    test('FaltaDependenciaEnvio se reintenta y no detiene la ronda', () async {
      enviador
        ..conSenal = true
        ..faltaDependencia.add('depende');
      await cola.encolar(tipo: 'depende', carga: {});
      await cola.encolar(tipo: 'independiente', carga: {});
      final resumen = await cola.procesar();
      expect(resumen.reintentos, 1);
      expect(resumen.enviados, 1);
      expect(resumen.rechazados, 0);
      final registros = await cola.registros();
      expect(registros.first.estado, EstadoPendiente.pendiente);
      expect(registros.first.ultimoError, 'Falta la cuenta c1');
      expect(
        registros.first.siguienteIntento,
        ahora.add(const Duration(seconds: 5)),
      );
      expect(registros.last.estado, EstadoPendiente.enviado);
    });

    test(
      'un fallo de red sí detiene la ronda (a diferencia de la dependencia)',
      () async {
        enviador.lanzarExcepcion = true;
        await cola.encolar(tipo: 'a', carga: {});
        await cola.encolar(tipo: 'b', carga: {});
        await cola.procesar();
        expect(enviador.intentos, ['id-0']);
      },
    );

    test('la dependencia tiene su propio límite de intentos', () async {
      final limitada = ColaSinConexion(
        base: base,
        enviador: enviador,
        reloj: () => ahora,
        intentosMaximos: 2,
        intentosMaximosPorDependencia: 4,
      );
      enviador
        ..conSenal = true
        ..faltaDependencia.add('depende');
      await limitada.encolar(tipo: 'depende', carga: {});
      for (var i = 0; i < 3; i++) {
        await limitada.procesar();
        ahora = ahora.add(const Duration(hours: 1));
      }
      expect(
        (await limitada.registros()).single.estado,
        EstadoPendiente.pendiente,
      );
      await limitada.procesar();
      final registro = (await limitada.registros()).single;
      expect(registro.estado, EstadoPendiente.rechazado);
      expect(registro.ultimoError, contains('Falló 4 veces'));
      expect(registro.ultimoError, contains('Falta la cuenta c1'));
    });

    test(
      'sube primero el nivel menor y, dentro del nivel, por creación',
      () async {
        final ordenada = ColaSinConexion(
          base: base,
          enviador: enviador,
          reloj: () => ahora,
          generarId: () => 'id-${siguienteId++}',
          nivelDeSubida: (tipo) =>
              const {'cuenta': 0, 'movimiento': 1, 'conciliacion': 2}[tipo] ??
              0,
        );
        enviador.conSenal = true;
        await ordenada.encolar(tipo: 'conciliacion', carga: {}); // id-0
        await ordenada.encolar(tipo: 'movimiento', carga: {}); // id-1
        await ordenada.encolar(tipo: 'cuenta', carga: {}); // id-2
        await ordenada.encolar(tipo: 'movimiento', carga: {}); // id-3
        await ordenada.encolar(tipo: 'cuenta', carga: {}); // id-4
        await ordenada.procesar();
        expect(enviador.intentos, ['id-2', 'id-4', 'id-1', 'id-3', 'id-0']);
      },
    );

    test('el nivel sale del enviador si es un EnviadorOrdenado', () async {
      final conNiveles = EnviadorConNiveles({'b': 0, 'a': 1});
      final ordenada = ColaSinConexion(
        base: base,
        enviador: conNiveles,
        reloj: () => ahora,
        generarId: () => 'id-${siguienteId++}',
      );
      await ordenada.encolar(tipo: 'a', carga: {}); // id-0
      await ordenada.encolar(tipo: 'b', carga: {}); // id-1
      await ordenada.encolar(tipo: 'sin_nivel', carga: {}); // id-2 (nivel 0)
      await ordenada.procesar();
      expect(conNiveles.enviados, ['id-1', 'id-2', 'id-0']);
    });

    test('sin niveles, el orden de creación de siempre', () async {
      enviador.conSenal = true;
      for (final tipo in ['z', 'a', 'm']) {
        await cola.encolar(tipo: tipo, carga: {});
      }
      await cola.procesar();
      expect(enviador.intentos, ['id-0', 'id-1', 'id-2']);
    });
  });

  group('I4: ligada a la persona y a la sesión', () {
    String? conSesion;
    String? registra;
    late ColaSinConexion ligada;

    setUp(() {
      conSesion = null;
      registra = 'persona-a';
      ligada = ColaSinConexion(
        base: base,
        enviador: enviador,
        reloj: () => ahora,
        generarId: () => 'id-${siguienteId++}',
        personaQueRegistra: () => registra,
        personaConSesion: () => conSesion,
      );
      enviador.conSenal = true;
    });

    test('cada registro guarda quién lo hizo', () async {
      await ligada.encolar(tipo: 't', carga: {});
      await ligada.encolar(tipo: 't', carga: {}, personaId: 'persona-b');
      expect(
        [for (final r in await ligada.registros()) r.personaId],
        ['persona-a', 'persona-b'],
      );
    });

    test('sin sesión no envía nada ni cuenta intentos', () async {
      await ligada.encolar(tipo: 't', carga: {});
      final resumen = await ligada.procesar();
      expect(resumen.enviados, 0);
      expect(resumen.restantes, 1);
      expect(enviador.intentos, isEmpty);
      final registro = (await ligada.registros()).single;
      expect(registro.estado, EstadoPendiente.pendiente);
      expect(registro.intentos, 0);
    });

    test('con sesión solo envía lo de esa persona', () async {
      await ligada.encolar(tipo: 't', carga: {}); // persona-a
      registra = 'persona-b';
      await ligada.encolar(tipo: 't', carga: {});
      conSesion = 'persona-b';
      expect((await ligada.procesar()).enviados, 1);
      expect(enviador.intentos, ['id-1']);
      conSesion = 'persona-a';
      expect((await ligada.procesar()).enviados, 1);
      expect(enviador.intentos, ['id-1', 'id-0']);
    });

    test('"sin sesión" del enviador espera sin contar el intento', () async {
      final sinSesion = ColaSinConexion(
        base: base,
        enviador: const EnviadorSinSesion(),
        reloj: () => ahora,
      );
      await sinSesion.encolar(tipo: 't', carga: {});
      await sinSesion.procesar();
      final registro = (await sinSesion.registros()).single;
      expect(registro.estado, EstadoPendiente.pendiente);
      expect(registro.intentos, 0);
      expect(registro.siguienteIntento, isNull);
    });

    test(
      'lo rechazado requiere atención: se ve, se reintenta o se descarta',
      () async {
        conSesion = 'persona-a';
        enviador.rechazarTipos.add('malo');
        await ligada.encolar(tipo: 'malo', carga: {'descripcion': 'Despensa'});
        await ligada.encolar(tipo: 'malo', carga: {}, personaId: 'persona-b');
        final avisos = <int>[];
        final suscripcion = ligada
            .vigilarAtencion(personaId: 'persona-a')
            .listen((lista) => avisos.add(lista.length));
        await pumpEventQueue();
        await ligada.procesar();
        await pumpEventQueue();
        expect(avisos.last, 1);
        // Cada quien ve solo lo suyo (D5).
        final deA = await ligada.requierenAtencion(personaId: 'persona-a');
        expect(deA.single.id, 'id-0');
        expect(deA.single.ultimoError, isNotNull);

        // Reintentar: vuelve a la cola y, si el servidor ya lo acepta, sube.
        enviador.rechazarTipos.clear();
        await ligada.reintentar('id-0');
        await ligada.procesar();
        expect(enviador.servidor.keys, contains('id-0'));
        await pumpEventQueue();
        expect(avisos.last, 0);

        // Descartar: deja de requerir atención y no se sube.
        registra = 'persona-a';
        enviador.rechazarTipos.add('malo');
        await ligada.encolar(tipo: 'malo', carga: {});
        await ligada.procesar();
        await ligada.descartar('id-2');
        expect(await ligada.requierenAtencion(personaId: 'persona-a'), isEmpty);
        expect(
          (await ligada.registros()).firstWhere((r) => r.id == 'id-2').estado,
          EstadoPendiente.descartado,
        );
        await suscripcion.cancel();
      },
    );

    test(
      'M16: tras muchos fallos sin respuesta clara, requiere atención',
      () async {
        final limitada = ColaSinConexion(
          base: base,
          enviador: enviador,
          reloj: () => ahora,
          intentosMaximos: 3,
        );
        enviador.lanzarExcepcion = true;
        await limitada.encolar(tipo: 't', carga: {});
        for (var i = 0; i < 3; i++) {
          await limitada.procesar();
          ahora = ahora.add(const Duration(hours: 1));
        }
        final registro = (await limitada.registros()).single;
        expect(registro.estado, EstadoPendiente.rechazado);
        expect(registro.ultimoError, contains('Falló 3 veces'));
      },
    );

    test('un enviador puede rechazar diciendo por qué', () async {
      final conMotivo = ColaSinConexion(
        base: base,
        enviador: const EnviadorQueRechaza(),
        reloj: () => ahora,
      );
      await conMotivo.encolar(tipo: 't', carga: {});
      await conMotivo.procesar();
      final registro = (await conMotivo.registros()).single;
      expect(registro.estado, EstadoPendiente.rechazado);
      expect(registro.ultimoError, 'Sin permiso para guardarlo (42501).');
    });
  });

  // L1 (revisión de la Fase 1b): lo que dejó sin subir una persona quitada de la
  // tablet no se queda para siempre en la base local en claro.
  group('lo de personas quitadas se borra a los 7 días', () {
    Future<void> registrar(String id, String persona) => cola.encolar(
      tipo: 'finanzas.gasto',
      carga: const {'monto_centavos': 18500, 'descripcion': 'Despensa'},
      id: id,
      personaId: persona,
    );

    test('pasa a "requiere atención" con el plazo y el motivo', () async {
      await registrar('a', 'ana');
      await registrar('b', 'beto');
      expect(await cola.rechazarPendientesDe('ana', motivoPersonaQuitada), 1);

      final ana = (await cola.registros()).firstWhere((r) => r.id == 'a');
      expect(ana.estado, EstadoPendiente.rechazado);
      expect(ana.ultimoError, motivoPersonaQuitada);
      expect(ana.ultimoError, contains('7 días'));
      expect(ana.siguienteIntento, ahora.add(const Duration(days: 7)));
      // Lo de los demás no se toca.
      final beto = (await cola.registros()).firstWhere((r) => r.id == 'b');
      expect(beto.estado, EstadoPendiente.pendiente);
    });

    test(
      'antes del plazo se conserva, y la persona que vuelve lo puede revisar',
      () async {
        await registrar('a', 'ana');
        await cola.rechazarPendientesDe('ana', motivoPersonaQuitada);
        ahora = ahora.add(const Duration(days: 6, hours: 23));
        await cola.procesar();
        expect(await cola.requierenAtencion(personaId: 'ana'), hasLength(1));
        expect(await cola.purgarLoDeQuitados(), 0);

        // Reintentar lo saca de la cuenta regresiva: sigue su camino normal.
        await cola.reintentar('a');
        final r = (await cola.registros()).single;
        expect(r.estado, EstadoPendiente.pendiente);
        expect(r.siguienteIntento, isNull);
        ahora = ahora.add(const Duration(days: 30));
        await cola.procesar();
        expect(
          await cola.registros(),
          hasLength(1),
          reason: 'ya no es de los quitados',
        );
      },
    );

    test(
      'al cumplirse el plazo se borra de la base local, con y sin sesión',
      () async {
        await registrar('a', 'ana');
        await registrar('b', 'ana');
        await cola.rechazarPendientesDe('ana', motivoPersonaQuitada);
        ahora = ahora.add(const Duration(days: 7, minutes: 1));
        await cola.procesar();
        expect(await cola.registros(), isEmpty);
        expect(await cola.purgaProgramada(), isNull);

        final sinSesion = ColaSinConexion(
          base: base,
          enviador: enviador,
          reloj: () => ahora,
          personaConSesion: () => null,
        );
        await registrar('c', 'ana');
        await cola.rechazarPendientesDe('ana', motivoPersonaQuitada);
        ahora = ahora.add(const Duration(days: 8));
        await sinSesion.procesar();
        expect(
          await cola.registros(),
          isEmpty,
          reason: 'la purga no necesita sesión',
        );
      },
    );

    test(
      'solo se borra lo de quitados: lo demás que requiere atención se queda',
      () async {
        await registrar('a', 'ana');
        await registrar('b', 'ana');
        await cola.rechazarPendientesDe('ana', 'Falló 20 veces: sin respuesta');
        // Uno de ellos sí es de una persona quitada.
        await registrar('c', 'ana');
        await cola.rechazarPendientesDe('ana', motivoPersonaQuitada);
        ahora = ahora.add(const Duration(days: 30));
        await cola.procesar();
        final ids = [for (final r in await cola.registros()) r.id];
        expect(ids, unorderedEquals(['a', 'b']));
      },
    );

    test('lo ya enviado de una persona quitada no se toca', () async {
      await registrar('a', 'ana');
      enviador.conSenal = true;
      await cola.procesar();
      await cola.rechazarPendientesDe('ana', motivoPersonaQuitada);
      expect((await cola.registros()).single.estado, EstadoPendiente.enviado);
    });

    test(
      'el aviso dice cuántos son y cuándo se borra el primero (sin montos)',
      () async {
        expect(await cola.purgaProgramada(), isNull);
        await registrar('a', 'ana');
        await cola.rechazarPendientesDe('ana', motivoPersonaQuitada);
        ahora = ahora.add(const Duration(days: 2));
        await registrar('b', 'beto');
        await cola.rechazarPendientesDe('beto', motivoPersonaQuitada);

        final aviso = (await cola.purgaProgramada())!;
        expect(aviso.cuantos, 2);
        expect(aviso.primeraEl, DateTime(2026, 10, 27, 8));
        expect(await cola.vigilarPurga().first, isNotNull);
      },
    );

    test('el plazo se puede cambiar', () async {
      final corta = ColaSinConexion(
        base: base,
        enviador: enviador,
        reloj: () => ahora,
        conservarQuitados: const Duration(days: 1),
      );
      await corta.encolar(
        tipo: 'finanzas.gasto',
        carga: const {},
        id: 'z',
        personaId: 'ana',
      );
      await corta.rechazarPendientesDe('ana', motivoPersonaQuitada);
      ahora = ahora.add(const Duration(days: 1, minutes: 1));
      await corta.procesar();
      expect(await corta.registros(), isEmpty);
    });
  });

  // L1 (revisión de la Fase 1b): lo enviado y lo descartado no se quedan en claro
  // en la base local.
  group('lo enviado y lo descartado se borran de la base local', () {
    Future<void> registrar(String id, {String persona = 'ana'}) => cola.encolar(
      tipo: 'finanzas.gasto',
      carga: const {'monto_centavos': 18500, 'descripcion': 'Despensa'},
      id: id,
      personaId: persona,
    );

    test('lo enviado se borra tras 1 día, no antes', () async {
      await registrar('a');
      enviador.conSenal = true;
      await cola.procesar();
      expect((await cola.registros()).single.estado, EstadoPendiente.enviado);

      ahora = ahora.add(const Duration(hours: 23));
      await cola.procesar();
      expect(
        await cola.registros(),
        hasLength(1),
        reason: 'aún no pasa el día',
      );

      ahora = ahora.add(const Duration(hours: 2));
      await cola.procesar();
      expect(await cola.registros(), isEmpty);
    });

    test('lo descartado se borra a los 7 días, no antes', () async {
      await registrar('a');
      await cola.rechazarPendientesDe('ana', 'Falló 20 veces: sin respuesta');
      await cola.descartar('a');
      final r = (await cola.registros()).single;
      expect(r.estado, EstadoPendiente.descartado);
      expect(r.siguienteIntento, ahora.add(const Duration(days: 7)));

      ahora = ahora.add(const Duration(days: 6, hours: 23));
      await cola.procesar();
      expect(await cola.registros(), hasLength(1));

      ahora = ahora.add(const Duration(hours: 2));
      await cola.procesar();
      expect(await cola.registros(), isEmpty);
    });

    test('un descartado de antes de este cambio (sin fecha) cuenta desde su '
        'creación: no hace falta migrar', () async {
      await registrar('viejo');
      await cola.rechazarPendientesDe('ana', 'x');
      // Como quedaba antes: descartado y sin fecha de borrado.
      await (base.update(
        base.pendientes,
      )..where((t) => t.id.equals('viejo'))).write(
        const PendientesCompanion(
          estado: Value(EstadoPendiente.descartado),
          siguienteIntento: Value(null),
        ),
      );
      ahora = ahora.add(const Duration(days: 6));
      await cola.procesar();
      expect(await cola.registros(), hasLength(1));
      ahora = ahora.add(const Duration(days: 2));
      await cola.procesar();
      expect(await cola.registros(), isEmpty);
    });

    test('no toca lo pendiente, ni lo que requiere atención por caducidad, ni '
        'la cuenta regresiva de los quitados', () async {
      await registrar('pendiente');
      await registrar('rechazado');
      await registrar('caducado');
      await registrar('quitado');
      // 'rechazado' (error) y 'caducado' (bandeja) siguen mucho tiempo.
      await (base.update(
        base.pendientes,
      )..where((t) => t.id.equals('rechazado'))).write(
        const PendientesCompanion(
          estado: Value(EstadoPendiente.rechazado),
          ultimoError: Value('Falló 20 veces: sin respuesta'),
        ),
      );
      await (base.update(
        base.pendientes,
      )..where((t) => t.id.equals('caducado'))).write(
        const PendientesCompanion(
          estado: Value(EstadoPendiente.rechazado),
          ultimoError: Value(motivoBandejaCaducada),
        ),
      );
      await (base.update(
        base.pendientes,
      )..where((t) => t.id.equals('quitado'))).write(
        PendientesCompanion(
          estado: const Value(EstadoPendiente.rechazado),
          ultimoError: const Value(motivoPersonaQuitada),
          siguienteIntento: Value(ahora.add(const Duration(days: 7))),
        ),
      );
      ahora = ahora.add(const Duration(days: 3));
      await cola.procesar();
      final ids = [for (final r in await cola.registros()) r.id];
      expect(
        ids,
        unorderedEquals(['pendiente', 'rechazado', 'caducado', 'quitado']),
      );
    });

    test('corre también sin sesión y se puede llamar a mano', () async {
      await registrar('a');
      enviador.conSenal = true;
      await cola.procesar();
      ahora = ahora.add(const Duration(days: 2));
      final sinSesion = ColaSinConexion(
        base: base,
        enviador: enviador,
        reloj: () => ahora,
        personaConSesion: () => null,
      );
      await sinSesion.procesar();
      expect(await cola.registros(), isEmpty);

      await registrar('b');
      await cola.procesar();
      ahora = ahora.add(const Duration(days: 2));
      expect(await cola.purgarEnviadosYDescartados(), 1);
    });

    test('los plazos se pueden cambiar', () async {
      final corta = ColaSinConexion(
        base: base,
        enviador: enviador,
        reloj: () => ahora,
        conservarEnviados: const Duration(minutes: 5),
        conservarDescartados: const Duration(minutes: 5),
      );
      await corta.encolar(
        tipo: 'finanzas.gasto',
        carga: const {},
        id: 'e',
        personaId: 'ana',
      );
      enviador.conSenal = true;
      await corta.procesar();
      ahora = ahora.add(const Duration(minutes: 6));
      await corta.procesar();
      expect(await corta.registros(), isEmpty);
    });
  });
}

class EnviadorSinSesion implements Enviador {
  const EnviadorSinSesion();

  @override
  Future<ResultadoEnvio> enviar(PeticionEnvio peticion) async =>
      ResultadoEnvio.sinSesion;
}

class EnviadorQueRechaza implements Enviador {
  const EnviadorQueRechaza();

  @override
  Future<ResultadoEnvio> enviar(PeticionEnvio peticion) async =>
      throw const RechazoEnvio('Sin permiso para guardarlo (42501).');
}

class EnviadorConNiveles implements EnviadorOrdenado {
  EnviadorConNiveles(this.niveles);

  final Map<String, int> niveles;
  final List<String> enviados = [];

  @override
  int nivelDeSubida(String tipo) => niveles[tipo] ?? 0;

  @override
  Future<ResultadoEnvio> enviar(PeticionEnvio peticion) async {
    enviados.add(peticion.id);
    return ResultadoEnvio.enviado;
  }
}
