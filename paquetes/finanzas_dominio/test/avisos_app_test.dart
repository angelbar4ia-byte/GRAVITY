// Avisos que emite la app (flujo negativo y abono bajo el mínimo): discretos,
// sin dinero, con clave estable (Fase 4, E16).
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

import 'hogar_ejemplo.dart';

void main() {
  final semana = Semana.de(Fecha(2026, 10, 26));

  test('flujo negativo: un aviso por libro y semana, con clave estable', () {
    final v = vistaSemana(
      hogarEjemplo(),
      casa,
      semana,
      hoy: Fecha(2026, 10, 26),
    );
    final avisos = avisosPorEmitir(v);
    final flujo = avisos
        .where((a) => a.tipo == TipoAlerta.flujoNegativo)
        .toList();
    expect(flujo, hasLength(1));
    expect(flujo.single.objetoTipo, 'libro');
    expect(flujo.single.objetoId, casa);
    expect(flujo.single.clave, 'flujo_negativo:$casa:2026-10-26');
    // Calcular otra vez da la misma clave (idempotencia del servidor).
    expect(
      avisosPorEmitir(
        vistaSemana(hogarEjemplo(), casa, semana, hoy: Fecha(2026, 10, 27)),
      ).where((a) => a.tipo == TipoAlerta.flujoNegativo).single.clave,
      flujo.single.clave,
    );
  });

  test(
    'una deuda con calendario y pago de cero no rompe el flujo ni la vista',
    () {
      // Tarjeta importada sin pago mínimo: abono y mínimo en cero, pero con día de pago.
      final base = hogarEjemplo();
      final d = base.copiar(
        deudas: [
          for (final x in base.deudas)
            x.id == 'deuda-tarjeta'
                ? Deuda(
                    id: x.id,
                    libroId: x.libroId,
                    nombre: x.nombre,
                    tipo: x.tipo,
                    cuentaPasivoId: x.cuentaPasivoId,
                    abono: 0,
                    minimo: 0,
                    frecuencia: x.frecuencia,
                    calendario: x.calendario,
                    tasaAnualPuntosBase: x.tasaAnualPuntosBase,
                  )
                : x,
        ],
      );
      final v = vistaSemana(d, casa, semana, hoy: Fecha(2026, 10, 26));
      expect(v.flujo, isNotNull);
    },
  );

  test('abono bajo el mínimo: uno por deuda, objeto deuda', () {
    final base = hogarEjemplo(
      movimientos: [
        gasto('mucho', Fecha(2026, 10, 27), 5000000, 'g-alimentacion'),
      ],
    );
    // La tarjeta exige un mínimo semanal alto que el sobregasto no deja pagar.
    final d = base.copiar(
      deudas: [
        for (final x in base.deudas)
          x.id == 'deuda-tarjeta'
              ? Deuda(
                  id: x.id,
                  libroId: x.libroId,
                  nombre: x.nombre,
                  tipo: x.tipo,
                  cuentaPasivoId: x.cuentaPasivoId,
                  abono: x.abono,
                  minimo: 120000,
                  frecuencia: x.frecuencia,
                  calendario: x.calendario,
                  tasaAnualPuntosBase: x.tasaAnualPuntosBase,
                )
              : x,
      ],
    );
    final v = vistaSemana(d, casa, semana, hoy: Fecha(2026, 10, 30));
    final bajos = v.real.abonosBajoMinimo;
    expect(bajos, isNotEmpty, reason: 'el escenario debe dejar un abono bajo');
    final avisos = avisosPorEmitir(v)
        .where((a) => a.tipo == TipoAlerta.abonoBajoMinimo)
        .toList();
    expect(avisos.length, bajos.length);
    for (final a in avisos) {
      expect(a.objetoTipo, 'deuda');
      expect(a.clave, startsWith('abono_bajo_minimo:'));
      expect(a.clave, endsWith(':2026-10-26'));
    }
  });

  test('las claves cumplen lo que exige el servidor y los títulos son del '
      'catálogo sin dinero', () {
    final v = vistaSemana(
      hogarEjemplo(),
      casa,
      semana,
      hoy: Fecha(2026, 10, 26),
    );
    for (final a in avisosPorEmitir(v)) {
      expect(a.clave, matches(RegExp(r'^[a-z0-9_:.\-]+$')));
      expect(a.clave.length, lessThanOrEqualTo(120));
      expect(TextoAviso.esDiscreto(a.tipo.titulo), isTrue);
      expect(a.tipo.origen, OrigenAlerta.app);
    }
    expect(
      claveDeAviso(TipoAlerta.flujoNegativo, 'ABC dé', '2026-10-26'),
      'flujo_negativo:abc-d-:2026-10-26',
    );
    expect(
      claveDeAviso(TipoAlerta.flujoNegativo, 'x' * 300, '2026-10-26').length,
      120,
    );
  });

  group('avisos de partida (80 % y 100 %)', () {
    test('tipoAvisoDePartida: bordes exactos y disponible en cero', () {
      expect(tipoAvisoDePartida(0, 1000), isNull);
      expect(tipoAvisoDePartida(799, 1000), isNull);
      expect(tipoAvisoDePartida(800, 1000), TipoAlerta.partida80);
      expect(tipoAvisoDePartida(999, 1000), TipoAlerta.partida80);
      expect(tipoAvisoDePartida(1000, 1000), TipoAlerta.partida100);
      expect(tipoAvisoDePartida(1500, 1000), TipoAlerta.partida100);
      expect(tipoAvisoDePartida(1, 0), TipoAlerta.partida100);
      expect(tipoAvisoDePartida(0, 0), isNull);
      // Umbral ámbar editable (70 %).
      expect(
        tipoAvisoDePartida(700, 1000, ambarDesde: 7000),
        TipoAlerta.partida80,
      );
    });

    test(
      'un sobre al 100 % emite partida_100 con clave sin cifras ni nombre',
      () {
        final d = hogarEjemplo(
          movimientos: [
            gasto('tope', Fecha(2026, 10, 27), 150000, 'g-alimentacion'),
          ],
        );
        final v = vistaSemana(d, casa, semana, hoy: Fecha(2026, 10, 28));
        final p = avisosPorEmitir(v)
            .where((a) => a.tipo == TipoAlerta.partida100)
            .toList();
        expect(p, hasLength(1));
        expect(p.single.objetoTipo, 'libro');
        expect(p.single.objetoId, casa);
        expect(p.single.clave, startsWith('partida_100:'));
        expect(p.single.clave, endsWith(':2026-10-26'));
        expect(p.single.clave, isNot(contains('1500')));
        expect(p.single.clave, matches(RegExp(r'^[a-z0-9_:.\-]+$')));
        expect(
          avisosPorEmitir(v).where((a) => a.tipo == TipoAlerta.partida80),
          isEmpty,
          reason: 'solo el aviso más alto por partida',
        );
      },
    );

    test('un sobre al 80 % emite partida_80; por debajo no emite', () {
      final al80 = hogarEjemplo(
        movimientos: [
          gasto('ochenta', Fecha(2026, 10, 27), 120000, 'g-alimentacion'),
        ],
      );
      final v = vistaSemana(al80, casa, semana, hoy: Fecha(2026, 10, 28));
      expect(
        avisosPorEmitir(v).where((a) => a.tipo == TipoAlerta.partida80),
        hasLength(1),
      );
      final bajo = hogarEjemplo(
        movimientos: [
          gasto('poco', Fecha(2026, 10, 27), 100000, 'g-alimentacion'),
        ],
      );
      final vb = vistaSemana(bajo, casa, semana, hoy: Fecha(2026, 10, 28));
      expect(
        avisosPorEmitir(vb).where(
          (a) =>
              a.tipo == TipoAlerta.partida80 || a.tipo == TipoAlerta.partida100,
        ),
        isEmpty,
      );
    });
  });
}
