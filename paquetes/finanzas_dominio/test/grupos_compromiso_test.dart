// Grupos del compromiso: CINCO grupos (decisión del dueño, 12/dic/2026).
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

import 'ayuda_presupuesto_seccion.dart';
import 'ejemplo_ana_alex.dart';

Compromiso streaming() => Compromiso(
  id: 'streaming',
  libroId: libroCasa,
  nombre: 'Streaming', // inventado
  cuentaGastoId: 'g-vivienda',
  monto: 19900,
  frecuencia: Frecuencia.mensual,
  grupo: GrupoCompromiso.suscripciones,
);

void main() {
  test('son cinco grupos, en este orden, con su clave guardada', () {
    expect(GrupoCompromiso.values.map((g) => g.clave), [
      'vivienda',
      'servicios',
      'suscripcion',
      'seguro',
      'otro',
    ]);
    expect(GrupoCompromiso.values, hasLength(5));
  });

  test('un compromiso nuevo o ya existente queda en «otro»; no se adivina', () {
    final c = Compromiso(
      id: 'x',
      libroId: libroCasa,
      nombre: 'Seguro del coche', // el nombre NO decide el grupo
      cuentaGastoId: 'g',
      monto: 100,
      frecuencia: Frecuencia.mensual,
    );
    expect(c.grupo, GrupoCompromiso.otro);
    expect(c.copiar(monto: 200).grupo, GrupoCompromiso.otro);
    expect(
      c.copiar(grupo: GrupoCompromiso.seguros).grupo,
      GrupoCompromiso.seguros,
    );
    expect(GrupoCompromiso.deClave(null), GrupoCompromiso.otro);
    expect(GrupoCompromiso.deClave('inventado'), GrupoCompromiso.otro);
    expect(GrupoCompromiso.deClave('seguro'), GrupoCompromiso.seguros);
    expect(GrupoCompromiso.deClave('suscripcion'), GrupoCompromiso.suscripciones);
  });

  group('«Vivienda y servicios» del ejemplo (5.6 bis, punto 5)', () {
    final fijos = [
      for (final c in compromisosEjemplo())
        if (c.tipo == TipoCompromiso.fija) c,
    ];

    test('juntas suman \$2,192.31 por semana y \$9,500.00 al mes', () {
      final t = totalesPorGrupo(fijos);
      final vivienda = t.firstWhere((g) => g.grupo == GrupoCompromiso.vivienda);
      final servicios = t.firstWhere((g) => g.grupo == GrupoCompromiso.servicios);
      expect(vivienda.semanal, 184615); // renta \$1,846.15
      expect(servicios.semanal, 10385 + 6923 + 9231 + 8077); // \$346.16
      expect(vivienda.semanal + servicios.semanal, 219231); // \$2,192.31
      expect(vivienda.mensualPromedio, 800000);
      expect(servicios.mensualPromedio, 45000 + 30000 + 40000 + 35000);
      // \$9,500.00 y no \$9,500.01 como daría «semanal × 52 ÷ 12».
      expect(
        vivienda.mensualPromedio + servicios.mensualPromedio,
        950000,
      );
      expect(
        dividirRedondeando(219231 * 52, 12),
        950001,
        reason: 'la diferencia de un centavo es redondeo',
      );
    });

    test('los grupos vacíos no se dibujan y el orden es el del menú', () {
      final t = totalesPorGrupo(fijos);
      expect(t.map((g) => g.grupo), [
        GrupoCompromiso.vivienda,
        GrupoCompromiso.servicios,
      ]);
    });
  });

  test('Streaming (inventado): \$45.92 por semana y \$199.00 al mes', () {
    final t = totalesPorGrupo([streaming()]).single;
    expect(t.grupo, GrupoCompromiso.suscripciones);
    expect(t.semanal, 4592);
    expect(t.mensualPromedio, 19900);
    expect(equivalenteMensual(streaming()), 19900);
  });

  test('la agrupación no cambia ningún total del plan', () {
    final compromisos = [...compromisosEjemplo(), streaming()];
    final plan = armarPlanSemanal(
      semana: semanaEjemplo,
      ingresos: ingresosEjemplo,
      partidas: [
        for (final c in compromisos) c.partida,
        ...sobresEjemplo().map((s) => s.partida),
      ],
    );
    final semanalPorId = {
      for (final c in compromisos) c.id: plan.asignadoA(c.id),
    };
    final grupos = totalesPorGrupo(compromisos, semanalPorId: semanalPorId);
    final totalDelPlan = compromisos.fold<int>(
      0,
      (t, c) => t + plan.asignadoA(c.id),
    );
    expect(grupos.fold<int>(0, (t, g) => t + g.semanal), totalDelPlan);
    // Cada compromiso está en un solo grupo.
    expect(
      grupos.expand((g) => g.compromisos).map((c) => c.id).toSet(),
      compromisos.map((c) => c.id).toSet(),
    );
  });

  test('sin el plan, los renglones se reparten con el mayor resto (R2)', () {
    final compromisos = [...compromisosEjemplo(), streaming()];
    final t = totalesPorGrupo(compromisos);
    final esperado = semanalesQueSuman([
      for (final c in compromisos.where((c) => c.activo)) c.partida.equivalente,
    ]).fold<int>(0, (a, b) => a + b);
    expect(t.fold<int>(0, (a, g) => a + g.semanal), esperado);
  });

  group('«En {mes}»: lo que cae de verdad', () {
    final luz = compromisosEjemplo().firstWhere((c) => c.id == 'luz');
    // Grupo servicios con un bimestral: \$0.00 un mes y \$900 el otro.
    int enMes(int anio, int mes, List<Compromiso> cs) => totalesPorGrupo(
      cs,
      mes: (anio: anio, mes: mes),
    ).firstWhere((g) => g.grupo == luz.grupo).enElMes!;

    test('un bimestral da \$0.00 un mes y \$900.00 el otro', () {
      expect(enMes(2026, 10, [luz]), 90000);
      expect(enMes(2026, 11, [luz]), 0);
      expect(enMes(2026, 12, [luz]), 90000);
    });

    test('el promedio mensual no cambia aunque el mes real sí', () {
      expect(totalesPorGrupo([luz]).single.mensualPromedio, 45000);
    });

    test('un compromiso sin calendario no suma en el mes y se lista', () {
      final placas = compromisosEjemplo().firstWhere(
        (c) => c.id == 'placas-predial',
      );
      final t = totalesPorGrupo(
        [placas],
        mes: (anio: 2026, mes: 10),
      ).single;
      expect(t.enElMes, 0);
      expect(t.sinFecha, [placas]);
    });

    test('meses de 28 a 31 días: el día 31 cae el último día del mes', () {
      final fin = Compromiso(
        id: 'fin',
        libroId: libroCasa,
        nombre: 'Día 31',
        cuentaGastoId: 'g',
        monto: 1000,
        frecuencia: Frecuencia.mensual,
        calendario: const CalendarioConfig.mensual([31]),
      );
      for (final (anio, mes) in [
        (2027, 2), // 28 días
        (2028, 2), // 29 días
        (2026, 4), // 30 días
        (2026, 12), // 31 días
      ]) {
        expect(
          montoQueCaeEnElMes(fin, anio, mes, CalendarioFijo.vacio),
          1000,
          reason: '$anio-$mes: un solo pago',
        );
      }
    });

    test('sin enlace a un mes no se calcula «en el mes»', () {
      expect(totalesPorGrupo([luz]).single.enElMes, isNull);
    });
  });

  test('«Revisa N compromisos en Otro» cuenta solo los activos en otro', () {
    final cs = [
      ...compromisosEjemplo(), // vivienda, servicios y la reserva en otro
      streaming(),
      streaming().copiar(activo: false, grupo: GrupoCompromiso.otro),
    ];
    expect(compromisosEnOtro(cs), 1);
  });

  group('Imprevistos fuera de los recortes', () {
    test('el rol fuerza el arrastre al remanente', () {
      final s = sobresEjemplo().first;
      final imp = s.copiar(rol: RolSobre.imprevistos);
      expect(imp.esImprevistos, isTrue);
      expect(imp.modoArrastre, ModoArrastre.alRemanente);
      expect(imp.partida.esImprevistos, isTrue);
      expect(s.esImprevistos, isFalse);
      expect(RolSobre.deClave('imprevistos'), RolSobre.imprevistos);
      expect(RolSobre.deClave(null), RolSobre.normal);
    });

    test('proponerRecortes y recortesAplicables lo saltan', () {
      final imp = Sobre(
        id: 'imprevistos',
        libroId: libroCasa,
        cuentaGastoId: 'g-imp',
        nombre: 'Imprevistos',
        montoSemanal: 36923,
        prioridad: Prioridad.discrecional, // el primero en recortarse
        modoArrastre: ModoArrastre.alRemanente,
        rol: RolSobre.imprevistos,
      );
      final otro = sobresEjemplo().firstWhere((s) => s.id == 'vestimenta');
      final propuesta = proponerRecortes(10000, [
        (partida: imp.partida, disponible: 36923, gastado: 0),
        (partida: otro.partida, disponible: 20000, gastado: 0),
      ]);
      expect(propuesta.recortes.map((r) => r.partida.id), ['vestimenta']);
      final aplicables = recortesAplicables(
        PropuestaRecortes([Recorte(imp.partida, 5000)], 0),
        [imp],
      );
      expect(aplicables.cambios, isEmpty);
      expect(aplicables.aMano.single.partida.id, 'imprevistos');
    });
  });
}
