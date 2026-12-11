// Editar, pausar y dar de baja compromisos, ingresos y sobres, y aplicar los
// recortes propuestos. La baja cierra la vigencia y no borra (5.6 bis, punto 8).
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

import 'hogar_ejemplo.dart';

void main() {
  // Lunes 26/oct/2026.
  final semana = Semana.de(Fecha(2026, 10, 26));
  final hoy = Fecha(2026, 10, 28);

  Compromiso renta() =>
      compromisosEjemplo.firstWhere((c) => c.nombre.toLowerCase() == 'renta');

  int semanalDePlan(DatosFinanzas d) =>
      armarPlanDelLibro(d, casa, semana).plan.presupuesto;

  group('ultimoDiaDeBaja', () {
    test('semana activada: rige desde la siguiente (domingo de esta)', () {
      expect(ultimoDiaDeBaja(semana, semanaActivada: true), Fecha(2026, 11, 1));
    });
    test('semana sin activar: rige desde esta (domingo anterior)', () {
      expect(
        ultimoDiaDeBaja(semana, semanaActivada: false),
        Fecha(2026, 10, 25),
      );
    });
  });

  group('compromisos', () {
    test('editar el monto cambia el equivalente semanal del plan', () {
      final base = hogarEjemplo();
      final r = renta();
      final editado = base.copiar(
        compromisos: [
          for (final c in base.compromisos)
            c.id == r.id ? c.copiar(monto: r.monto * 2) : c,
        ],
      );
      expect(semanalDePlan(editado), greaterThan(semanalDePlan(base)));
    });

    test('dar de baja cierra la vigencia: sale del plan después, no antes', () {
      final r = renta();
      final baja = compromisoDadoDeBaja(r, Fecha(2026, 11, 1));
      expect(baja.hasta, Fecha(2026, 11, 1));
      expect(baja.activo, isTrue, reason: 'no se borra ni se desactiva');
      expect(baja.vigenteEn(semana), isTrue);
      expect(baja.vigenteEn(semana.siguiente), isFalse);
      // La fila y su historial siguen: mismo id, mismo monto.
      expect(baja.id, r.id);
      expect(baja.monto, r.monto);
      expect(
        estadoDeCompromiso(baja, hoy),
        EstadoDeConfiguracion.terminaPronto,
      );
      expect(
        estadoDeCompromiso(baja, Fecha(2026, 11, 2)),
        EstadoDeConfiguracion.deBaja,
      );
    });

    test('dar de baja baja el plan de las semanas siguientes', () {
      final base = hogarEjemplo();
      final r = renta();
      final conBaja = base.copiar(
        compromisos: [
          for (final c in base.compromisos)
            c.id == r.id ? compromisoDadoDeBaja(c, Fecha(2026, 11, 1)) : c,
        ],
      );
      final antes = armarPlanDelLibro(base, casa, semana.siguiente);
      final despues = armarPlanDelLibro(conBaja, casa, semana.siguiente);
      expect(despues.plan.presupuesto, lessThan(antes.plan.presupuesto));
      // Esta semana (con la vigencia abierta hasta el domingo) no cambia.
      expect(
        armarPlanDelLibro(conBaja, casa, semana).plan.presupuesto,
        armarPlanDelLibro(base, casa, semana).plan.presupuesto,
      );
    });

    test('un compromiso que nunca rigió se cierra en su desde y se apaga', () {
      final nuevo = renta().copiar(desde: Fecha(2026, 10, 26));
      final baja = compromisoDadoDeBaja(nuevo, Fecha(2026, 10, 25));
      expect(baja.hasta, Fecha(2026, 10, 26));
      expect(baja.activo, isFalse);
      expect(
        baja.hasta!.antesDe(baja.desde!),
        isFalse,
        reason: 'hasta >= desde',
      );
      expect(estadoDeCompromiso(baja, hoy), EstadoDeConfiguracion.deBaja);
    });

    test('pausar y reanudar son reversibles', () {
      final r = renta();
      final p = compromisoPausado(r);
      expect(estadoDeCompromiso(p, hoy), EstadoDeConfiguracion.pausado);
      expect(p.vigenteEn(semana), isFalse);
      final v = compromisoReanudado(compromisoDadoDeBaja(p, Fecha(2026, 11, 1)));
      expect(v.activo, isTrue);
      expect(v.hasta, isNull);
      expect(estadoDeCompromiso(v, hoy), EstadoDeConfiguracion.vigente);
    });

    test('cambiar frecuencia y fecha con el calendario nuevo', () {
      final r = renta();
      final c = r.copiar(
        calendario: const CalendarioConfig.quincenal(),
        frecuencia: Frecuencia.quincenal,
      );
      c.validar();
      expect(c.frecuencia, Frecuencia.quincenal);
      expect(c.id, r.id);
    });
  });

  group('ingresos', () {
    Ingreso sueldo() => ingresosEjemplo.firstWhere((i) => i.id == 'ing-ana');

    test('dar de baja cierra la vigencia abierta y conserva el historial', () {
      final i = sueldo();
      final baja = i.conBaja(Fecha(2026, 11, 1));
      expect(baja.vigenciaActual, isNull);
      expect(baja.vigencias.length, i.vigencias.length);
      expect(baja.vigencias.last.hasta, Fecha(2026, 11, 1));
      expect(baja.vigencias.last.montoNeto, i.vigencias.last.montoNeto);
      expect(baja.planEn(semana), isNotNull);
      expect(baja.planEn(semana.siguiente), isNull);
      expect(estadoDeIngreso(baja, hoy), EstadoDeConfiguracion.terminaPronto);
      expect(
        estadoDeIngreso(baja, Fecha(2026, 11, 2)),
        EstadoDeConfiguracion.deBaja,
      );
    });

    test('baja de un ingreso que nunca rigió: hasta = desde e inactivo', () {
      final i = sueldo().conNuevaVigencia(
        id: 'v-nueva',
        montoNeto: 950000,
        calendario: const CalendarioConfig.quincenal(),
        desde: Fecha(2026, 10, 26),
      );
      final baja = i.conBaja(Fecha(2026, 10, 25));
      final v = baja.vigencias.last;
      expect(v.hasta, Fecha(2026, 10, 26));
      expect(v.hasta!.antesDe(v.desde), isFalse);
      expect(baja.activo, isFalse);
    });

    test('corregir en su lugar no crea otra vigencia', () {
      final i = sueldo();
      final c = i.conVigenciaCorregida(
        montoNeto: 111100,
        calendario: const CalendarioConfig.quincenal(),
      );
      expect(c.vigencias.length, i.vigencias.length);
      expect(c.vigenciaActual!.montoNeto, 111100);
      expect(c.vigenciaActual!.desde, i.vigenciaActual!.desde);
      expect(
        () => i.conVigenciaCorregida(
          montoNeto: 0,
          calendario: const CalendarioConfig.quincenal(),
        ),
        throwsArgumentError,
      );
    });

    test('pausar y reanudar; reanudar una baja abre una vigencia nueva', () {
      final i = sueldo();
      final pausado = i.copiar(activo: false);
      expect(estadoDeIngreso(pausado, hoy), EstadoDeConfiguracion.pausado);
      expect(pausado.planEn(semana), isNull);
      expect(pausado.reanudar(vigenciaId: 'x', desde: hoy).activo, isTrue);

      final baja = i.conBaja(Fecha(2026, 10, 25));
      final vuelta = baja.reanudar(vigenciaId: 'v2', desde: Fecha(2026, 11, 2));
      expect(vuelta.vigenciaActual, isNotNull);
      expect(vuelta.vigenciaActual!.desde, Fecha(2026, 11, 2));
      expect(vuelta.vigenciaActual!.montoNeto, i.vigenciaActual!.montoNeto);
      expect(vuelta.vigencias.length, i.vigencias.length + 1);
      // Si se pide antes de que terminó la anterior, empieza al día siguiente.
      final temprano = baja.reanudar(
        vigenciaId: 'v3',
        desde: Fecha(2026, 10, 1),
      );
      expect(temprano.vigenciaActual!.desde, Fecha(2026, 10, 26));
    });
  });

  group('recortes aplicables', () {
    PartidaPlan p(Sobre s) => s.partida;
    final alim = sobresEjemplo.firstWhere((s) => s.id == 'alimentacion');
    final entre = sobresEjemplo.firstWhere((s) => s.id == 'entretenimiento');

    test('baja el monto del sobre, nunca bajo el piso mínimo', () {
      final conPiso = entre.copiar(pisoMinimo: 20000); // monto 25 000
      final prop = PropuestaRecortes([Recorte(p(conPiso), 15000)], 0);
      final r = recortesAplicables(prop, [conPiso]);
      expect(r.cambios, hasLength(1));
      expect(r.cambios.single.recorte, 5000, reason: 'solo hasta el piso');
      expect(r.cambios.single.montoNuevo, 20000);
      expect(r.cambios.single.despues.pisoMinimo, 20000);
      expect(r.total, 5000);
    });

    test('lo que no es un sobre activo y sin protección queda a mano', () {
      final fijo = renta();
      final protegido = alim.copiar(protegida: true);
      final normal = sobresEjemplo.firstWhere((s) => s.id == 'salud');
      final inactivo = entre.copiar(activo: false);
      final prop = PropuestaRecortes([
        Recorte(fijo.partida, 1000),
        Recorte(protegido.partida, 1000),
        Recorte(inactivo.partida, 1000),
        Recorte(p(normal), 1000),
      ], 0);
      final r = recortesAplicables(prop, [
        protegido,
        inactivo,
        normal,
      ]);
      expect(r.cambios.map((c) => c.antes.id), [normal.id]);
      expect(r.aMano, hasLength(3));
    });

    test('deshacer: el sobre «antes» es exactamente el de partida', () {
      final prop = PropuestaRecortes([Recorte(p(entre), 10000)], 0);
      final r = recortesAplicables(prop, [entre]);
      final c = r.cambios.single;
      expect(c.despues.montoSemanal, entre.montoSemanal - 10000);
      expect(c.antes.montoSemanal, entre.montoSemanal);
      expect(c.antes.id, c.despues.id);
    });

    test('con recortes propuestos por el motor, el plan cabe en el techo', () {
      // Un exceso real: se sube un sobre discrecional y se aplica la propuesta.
      final base = hogarEjemplo();
      final inflado = base.copiar(
        sobres: [
          for (final s in base.sobres)
            s.id == 'entretenimiento' ? s.copiar(montoSemanal: 600000) : s,
        ],
      );
      final plan = armarPlanDelLibro(inflado, casa, semana).plan;
      final exceso = plan.presupuesto - plan.techo;
      expect(exceso, greaterThan(0), reason: 'el escenario debe pasarse');
      final prop = proponerRecortes(exceso, [
        for (final r in plan.partidas)
          (partida: r.origen, disponible: r.semanal, gastado: 0),
      ]);
      final ap = recortesAplicables(prop, inflado.sobres);
      final despues = inflado.copiar(
        sobres: [
          for (final s in inflado.sobres)
            ap.cambios.any((c) => c.antes.id == s.id)
                ? ap.cambios.firstWhere((c) => c.antes.id == s.id).despues
                : s,
        ],
      );
      final nuevo = armarPlanDelLibro(despues, casa, semana).plan;
      expect(
        nuevo.presupuesto,
        plan.presupuesto - ap.total,
        reason: 'baja exactamente lo recortado, al centavo',
      );
      if (prop.faltante == 0 && ap.aMano.isEmpty) {
        expect(nuevo.presupuesto, lessThanOrEqualTo(nuevo.techo));
      }
    });
  });
}
