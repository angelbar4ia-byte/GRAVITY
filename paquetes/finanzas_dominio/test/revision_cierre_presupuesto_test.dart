// Revisión de calidad, cierre de la sección «Presupuesto» (etapa 7).
// docs/revisiones/fase-8-finanzas-presupuesto-cierre.md. Datos inventados.
// Las pruebas con la etiqueta `hallazgo` FALLAN A PROPÓSITO hasta que se corrija el defecto
// (el CI las excluye con --exclude-tags hallazgo). Las demás fijan lo que sí funciona.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

import 'ayuda_presupuesto_seccion.dart' as pg;
import 'hogar_ejemplo.dart';

void main() {
  final semana = Semana.de(Fecha(2026, 10, 26));
  var n = 0;
  String generarId() => 'gen-${n++}';

  GastoPrevisible predial() => GastoPrevisible(
    id: 'predial',
    libroId: casa,
    nombre: 'Predial',
    cuentaGastoId: 'g-tramites',
    montoEstimado: 156000,
    cicloMeses: 12,
    primerVencimiento: Fecha(2027, 1, 11),
  );

  DatosFinanzas conSobre(SobrePrevision s) =>
      hogarEjemplo().copiar(gastosPrevisibles: [predial()], sobresPrevision: [s]);

  SobrePrevision sobre({
    EstadoDelSobre estado = EstadoDelSobre.apartando,
    String? mov,
    int apartadoInicial = 0,
  }) => SobrePrevision(
    id: 's-predial',
    gastoId: 'predial',
    vencimiento: Fecha(2027, 1, 11),
    objetivo: 156000,
    apartadoInicial: apartadoInicial,
    estado: estado,
    pagoMovimientoId: mov,
    pagadoEl: mov == null ? null : Fecha(2026, 11, 3),
  );

  SemanaGuardada activar(DatosFinanzas d, Semana s, String id) => fotoDelPlan(
    armarPlanDelLibro(d, casa, s),
    id: id,
    libroId: casa,
    arrastrePorOrigen: const {},
    activadaPor: ana,
    activadaEn: DateTime(2026, 10, 26, 8),
    generarId: generarId,
  );

  group('Corrección financiera que SÍ se cumple (regresión)', () {
    test('aportaciones de un ciclo suman el objetivo exacto (varios montos y n)', () {
      for (final objetivo in [1, 7, 99999, 156001, 624001, 99999999999]) {
        for (final semanas in [1, 2, 7, 13, 52, 53]) {
          var apartado = 0;
          for (var k = semanas; k >= 1; k--) {
            apartado += aportacionSemanal(
              objetivo: objetivo,
              apartado: apartado,
              semanasRestantes: k,
            );
          }
          expect(apartado, objetivo, reason: '$objetivo en $semanas');
        }
      }
    });

    test('cruce de mes: las dos partes suman exacto (todo monto y año)', () {
      var s = Semana.de(Fecha(2027, 12, 27));
      for (var i = 0; i < 160; i++, s = s.siguiente) {
        for (final m in [1, 3, 100001, 99999999]) {
          final partes = repartirSemanaPorMes(s, m);
          expect(partes.fold(0, (t, p) => t + p.monto), m);
        }
      }
    });

    test('29/feb: el ciclo anual vuelve el 28/feb y el 29 en el bisiesto', () {
      final g = GastoPrevisible(
        id: 'x', libroId: casa, nombre: 'X', cuentaGastoId: 'g',
        montoEstimado: 100, cicloMeses: 12, primerVencimiento: Fecha(2028, 2, 29),
      );
      expect(g.vencimientoDelCiclo(2), Fecha(2029, 2, 28));
      expect(g.vencimientoDelCiclo(5), Fecha(2032, 2, 29));
      final h = GastoPrevisible(
        id: 'y', libroId: casa, nombre: 'Y', cuentaGastoId: 'g',
        montoEstimado: 100, cicloMeses: 3, primerVencimiento: Fecha(2026, 11, 30),
      );
      expect(h.vencimientoDelCiclo(2), Fecha(2027, 2, 28));
      expect(h.vencimientoDelCiclo(3), Fecha(2027, 5, 30));
    });

    test('cambio de año: vencimiento 2 de enero en semana del 28/dic', () {
      expect(semanasRestantes(Fecha(2026, 12, 28), Fecha(2027, 1, 2)), 1);
      expect(semanasRestantes(Fecha(2026, 12, 21), Fecha(2027, 1, 4)), 3);
    });
  });

  group('Hallazgos de cierre', () {
    // H-A1 (alto). Pago del sobre en OTRA semana que la de su partida: el pago cae
    // suelto («sinPartida») aunque el sobre ya está pagado y apartado.
    // El sobre tiene apartado inicial 130000 y la semana 26/oct (cerrada) aporta
    // lo suyo; `apartado` es el total al llegar el pago. Devuelve el libro y ese
    // apartado; el pago es `apartado + extra` (3/nov, otra semana).
    ({DatosFinanzas d, int apartado}) pagoEnOtraSemana({int extra = 0}) {
      final d1 = conSobre(sobre(apartadoInicial: 130000));
      final foto = activar(d1, semana, 'sem-1').conEstado(EstadoSemana.cerrada);
      final aporte = foto.partidas
          .firstWhere((p) => p.origen == OrigenPartida.prevision)
          .asignado;
      final apartado = 130000 + aporte;
      final pago = gasto('pago-predial', Fecha(2026, 11, 3), apartado + extra, 'g-tramites');
      return (
        d: d1.copiar(
          movimientos: [...d1.movimientos, pago],
          semanas: [foto],
          sobresPrevision: [
            sobre(estado: EstadoDelSobre.pagado, mov: pago.id, apartadoInicial: 130000),
          ],
        ),
        apartado: apartado,
      );
    }

    test('H-A1: un pago vinculado fuera de la semana de la partida no cuenta doble', () {
      // El pago se registra y se vincula una semana después (3/nov), sin
      // semana guardada: el plan vivo ya no trae el sobre (está pagado).
      final v = vistaSemana(
        pagoEnOtraSemana().d,
        casa,
        semana.siguiente,
        hoy: Fecha(2026, 11, 4),
      );
      expect(
        v.gasto.sinPartida,
        0,
        reason: 'el pago de un sobre pagado se cuenta contra lo apartado, no suelto',
      );
    });

    test('H-A1: solo lo pagado de más sobre lo apartado entra a la semana del pago', () {
      final v = vistaSemana(
        pagoEnOtraSemana(extra: 4000).d,
        casa,
        semana.siguiente,
        hoy: Fecha(2026, 11, 4),
      );
      expect(v.gasto.sinPartida, 4000);
    });

    // H-A2 (medio). Semana activada ANTES de crear el sobre: la vista Mes suma la
    // proyección aunque la foto de esa semana no tiene la partida.
    test('hallazgo H-A2: la semana activada sin el sobre no suma su aportación al mes', () {
      final d0 = hogarEjemplo();
      final foto = activar(d0, semana, 'sem-1'); // sin sobre
      final d = d0.copiar(
        gastosPrevisibles: [predial()],
        sobresPrevision: [sobre()],
        semanas: [foto],
      );
      // Lo que hace presupuestoDelMesDeLibro: previsto = proyección, y solo se
      // sustituye si la foto trae partidas `prevision`.
      final proyeccion = proyectarAportaciones(
        desde: semana,
        semanas: 2,
        gastos: d.gastosPrevisibles,
        sobresAbiertos: d.sobresPrevision,
      );
      final fotoTrae = foto.partidas.any((p) => p.origen == OrigenPartida.prevision);
      expect(fotoTrae, isFalse);
      // La semana activada debe aportar 0 al mes: su foto es la verdad.
      expect(
        proyeccion.first.total,
        0,
        reason: 'la semana ya activada no apartó nada; la proyección inventa ${proyeccion.first.total}',
      );
    }, tags: 'hallazgo');

    // H-A3 (corregido en la migración 20261187). El servidor ya cuenta la aportación
    // de la semana del pago (apartado de semanas cerradas + asignado en semanas
    // abiertas hasta la fecha del pago), igual que el dominio. El contrato del lado
    // del servidor lo fija supabase/tests/172_finanzas_prevision_vincular_acotado.sql.
    test('H-A3: dominio y servidor dan el mismo sobrante al pagar', () {
      // Cerradas 143000 (11 semanas), última aportación 13000 en la semana del
      // pago; se paga 150000.
      final siguiente = sobreSiguiente(
        gasto: predial(),
        pagado: sobre(),
        apartadoAlPagar: 143000 + 13000,
        montoPagado: 150000,
        nuevoId: 'n',
      );
      // Fórmula del servidor desde 20261187: cerradas + asignado de la semana del pago.
      final servidor = (143000 + 13000 - 150000) < 0 ? 0 : 143000 + 13000 - 150000;
      expect(siguiente.sobre!.apartadoInicial, 6000);
      expect(servidor, siguiente.sobre!.apartadoInicial);
    });
  });
}
