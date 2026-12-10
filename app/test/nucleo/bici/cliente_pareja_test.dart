// El cliente de las funciones del servidor del modo pareja (hab_pareja_*)
// contra un PostgREST simulado con las reglas de la migración 20261157:
// candidatas, estado, conceder, revocar, rechazar y actual; los errores con
// su texto (22023, 42501) y la falta de señal o de sesión.
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/nucleo/bici/pareja/cliente_pareja.dart';
import 'package:gravity/nucleo/bici/pareja/modelos_pareja.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'ayuda_pareja.dart';

void main() {
  late MundoPareja mundo;
  late ClienteParejaSupabase deAna;
  late ClienteParejaSupabase deBeto;
  late SupabaseClient supaAna;
  late SupabaseClient supaBeto;

  setUp(() async {
    mundo = await MundoPareja.crear();
    supaAna = await mundo.servidor.cliente(ana);
    supaBeto = await mundo.servidor.cliente(beto);
    deAna = ClienteParejaSupabase(() => supaAna);
    deBeto = ClienteParejaSupabase(() => supaBeto);
  });

  tearDown(() async {
    await supaAna.dispose();
    await supaBeto.dispose();
    await mundo.cerrar();
  });

  test(
    'candidatas: las demás personas con Hábitos, por nombre, sin mí',
    () async {
      mundo.servidor.pareja.persona(
        'uid-cuidadora',
        'Cuidadora',
        habitos: false,
      );
      final c = await deAna.candidatas();
      expect([for (final p in c) p.nombre], ['Beto', 'Cris']);
      expect([for (final p in c) p.id], [beto, cris]);
    },
  );

  test('estado sin consentimiento de nadie: sin vínculo', () async {
    final e = await deAna.estado();
    expect(e.vigente, isFalse);
    expect(e.pareja, isNull);
    expect(e.miConcesion, isNull);
    expect(e.ofertas, isEmpty);
    expect(e.esperandoALaOtraPersona, isFalse);
  });

  test(
    'el consentimiento de una sola parte no abre nada: esperando y oferta',
    () async {
      await deAna.conceder(beto);
      final deLaQueOfrece = await deAna.estado();
      expect(deLaQueOfrece.vigente, isFalse);
      expect(deLaQueOfrece.pareja, isNull, reason: 'sin vínculo no hay pareja');
      expect(deLaQueOfrece.miConcesion!.nombre, 'Beto');
      expect(deLaQueOfrece.esperandoALaOtraPersona, isTrue);
      expect(await deAna.actual(), isNull);

      final delQueRecibe = await deBeto.estado();
      expect(delQueRecibe.vigente, isFalse);
      expect(delQueRecibe.pareja, isNull);
      expect(delQueRecibe.ofertas.single.nombre, 'Ana');
      expect(delQueRecibe.ofertas.single.id, ana);
      expect(await deBeto.actual(), isNull);
    },
  );

  test('las dos aceptan: vínculo vigente con nombre y sin ofertas', () async {
    await deAna.conceder(beto);
    await deBeto.conceder(ana);
    final a = await deAna.estado();
    expect(a.vigente, isTrue);
    expect(a.pareja!.nombre, 'Beto');
    expect(a.pareja!.id, beto);
    expect(a.ofertas, isEmpty);
    final b = await deBeto.estado();
    expect(b.vigente, isTrue);
    expect(b.pareja!.id, ana);
    expect(await deAna.actual(), beto);
    expect(await deBeto.actual(), ana);
  });

  test('conceder dos veces lo mismo no cambia nada', () async {
    await deAna.conceder(beto);
    await deAna.conceder(beto);
    expect((await deAna.estado()).miConcesion!.id, beto);
  });

  test(
    'revocar cierra el vínculo para las dos y vuelve a pedir el sí de los dos',
    () async {
      await deAna.conceder(beto);
      await deBeto.conceder(ana);
      await deAna.revocar();
      expect((await deAna.estado()).vigente, isFalse);
      expect((await deBeto.estado()).vigente, isFalse);
      // Nada se reactiva solo: Beto sigue sin oferta vigente de Ana.
      expect((await deBeto.estado()).ofertas, isEmpty);
      // Revocar otra vez es idempotente.
      await deAna.revocar();
    },
  );

  test('rechazar una oferta la cierra para las dos', () async {
    await deAna.conceder(beto);
    await deBeto.rechazar(ana);
    expect((await deBeto.estado()).ofertas, isEmpty);
    expect((await deAna.estado()).miConcesion, isNull);
    // Rechazar a quien no ofreció no hace nada ni falla.
    await deBeto.rechazar(cris);
  });

  test('cambiar de pareja cierra el vínculo anterior', () async {
    await deAna.conceder(beto);
    await deBeto.conceder(ana);
    await deAna.conceder(cris);
    expect((await deBeto.estado()).vigente, isFalse);
    expect((await deAna.estado()).vigente, isFalse);
    expect((await deAna.estado()).miConcesion!.id, cris);
  });

  test('22023: a mí, a quien no existe o no tiene Hábitos', () async {
    mundo.servidor.pareja.persona('uid-cuidadora', 'Cuidadora', habitos: false);
    for (final id in [ana, 'uid-fantasma', 'uid-cuidadora']) {
      await expectLater(
        deAna.conceder(id),
        throwsA(
          isA<ErrorPareja>()
              .having((e) => e.tipo, 'tipo', TipoErrorPareja.parejaInvalida)
              .having((e) => e.mensaje, 'mensaje', isNot(contains(id))),
        ),
        reason: id,
      );
    }
  });

  test('42501: quien no usa Hábitos no consulta nada', () async {
    mundo.servidor.pareja.conHabitos.remove(ana);
    for (final llamar in [
      () => deAna.estado(),
      () => deAna.candidatas(),
      () => deAna.conceder(beto),
      () => deAna.revocar(),
    ]) {
      await expectLater(
        llamar(),
        throwsA(
          isA<ErrorPareja>().having(
            (e) => e.tipo,
            'tipo',
            TipoErrorPareja.sinPermiso,
          ),
        ),
      );
    }
  });

  test('sin señal: sinConexion; sin sesión: sinSesion', () async {
    mundo.servidor.caido = true;
    await expectLater(
      deAna.estado(),
      throwsA(
        isA<ErrorPareja>().having(
          (e) => e.tipo,
          'tipo',
          TipoErrorPareja.sinConexion,
        ),
      ),
    );
    mundo.servidor.caido = false;
    final sinSesion = SupabaseClient(
      mundo.servidor.url,
      'llave-publica-de-prueba',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(sinSesion.dispose);
    await expectLater(
      ClienteParejaSupabase(() => sinSesion).estado(),
      throwsA(
        isA<ErrorPareja>().having(
          (e) => e.tipo,
          'tipo',
          TipoErrorPareja.sinSesion,
        ),
      ),
    );
  });

  test('el permiso y los parámetros que viajan son los del servidor', () async {
    await deAna.conceder(beto);
    await deAna.estado();
    await deAna.revocar();
    final cuerpos = {
      for (final p in mundo.servidor.peticiones)
        if (p.uri.pathSegments.contains('rpc')) p.tabla: p.cuerpo as Map?,
    };
    expect(cuerpos['hab_pareja_conceder'], {
      'p_permiso': 'bici_salida',
      'p_con_persona': beto,
    });
    expect(cuerpos['hab_pareja_revocar'], {'p_permiso': 'bici_salida'});
    expect(cuerpos['hab_pareja_estado'], {'p_permiso': 'bici_salida'});
  });

  group('el falso (para pantallas y pruebas)', () {
    test('una oferta más mi sí = vínculo; revocar lo apaga', () async {
      final f = ClienteParejaFalso(
        candidatasActuales: const [PersonaPareja(id: beto, nombre: 'Beto')],
        estadoActual: const EstadoPareja(
          vigente: false,
          ofertas: [
            OfertaPareja(
              persona: PersonaPareja(id: beto, nombre: 'Beto'),
            ),
          ],
        ),
      );
      await f.conceder(beto);
      expect((await f.estado()).vigente, isTrue);
      expect(await f.actual(), beto);
      await f.revocar();
      expect((await f.estado()).vigente, isFalse);
      expect(f.llamadas.first, 'conceder:$beto');
    });

    test('sin conexión y fallos forzados', () async {
      final f = ClienteParejaFalso()..sinConexion = true;
      await expectLater(f.estado(), throwsA(isA<ErrorPareja>()));
      f.sinConexion = false;
      f.falloSiguiente = ErrorPareja.sinSesion;
      await expectLater(f.estado(), throwsA(isA<ErrorPareja>()));
      expect((await f.estado()).vigente, isFalse);
    });

    test('el nulo siempre dice que no hay sesión', () async {
      const n = ClienteParejaNulo();
      await expectLater(n.estado(), throwsA(isA<ErrorPareja>()));
      await expectLater(n.candidatas(), throwsA(isA<ErrorPareja>()));
    });
  });

  group('EstadoPareja.desdeJson', () {
    test('un vínculo «vigente» sin pareja no cuenta', () {
      final e = EstadoPareja.desdeJson({'vigente': true, 'pareja': null});
      expect(e.vigente, isFalse);
    });

    test('ignora basura y no inventa nombres', () {
      final e = EstadoPareja.desdeJson({
        'vigente': false,
        'pareja': {'persona_id': 'x', 'nombre': 'Nombre que no debe salir'},
        'ofertas': [
          7,
          {'nombre': 'sin id'},
          {
            'persona_id': 'ok',
            'nombre': 'Bea',
            'desde': '2026-12-01T10:00:00Z',
          },
        ],
      });
      expect(e.pareja, isNull, reason: 'sin vínculo vigente no hay pareja');
      expect(e.ofertas.map((o) => o.nombre), ['Bea']);
      expect(() => EstadoPareja.desdeJson('no'), throwsFormatException);
    });
  });
}
