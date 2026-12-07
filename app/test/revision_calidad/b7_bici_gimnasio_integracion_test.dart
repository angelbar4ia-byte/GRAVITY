// B7 · Revisión de cierre de la bicicleta V1: «Mover C al martes» de extremo a
// extremo contra el plan REAL del gimnasio (4.6, CA-B-04; spec 18: «falta
// probarlo de extremo a extremo»).
//
// Recorre las tres variantes del plan (C el jueves, C el viernes y el de 3
// días) con servicio del gimnasio, agenda y registros reales en memoria, y
// comprueba después del cambio: el plan guardado, las 48 horas de todos los
// pares, la sesión que genera el gimnasio cada día y que el aviso de la
// bicicleta desaparece.
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/habitos/bicicleta/casos_uso/servicio_bicicleta.dart';
import 'package:gravity/modulos/habitos/gimnasio/datos/modelos_gimnasio.dart'
    show DiaDelPlan;
import 'package:habitos_dominio/habitos_dominio.dart';

import '../modulos/habitos/bicicleta/ayuda_bici_app.dart';
import '../modulos/habitos/gimnasio/ayuda_gimnasio_app.dart' as g;

/// Un plan de gimnasio con la ruta del sábado, dos mundos (gimnasio y bici)
/// que comparten la misma agenda y los mismos registros de Hábitos.
class Semana {
  Semana(this.variante) {
    mg = g.Mundo(ahora: DateTime(2026, 11, 30, 19));
    mb = MundoBici(
      ahora: DateTime(2026, 11, 30, 19),
      agendaPropia: mg.agenda,
      registrosPropios: mg.registros,
    );
  }

  final PlanSemana variante;
  late final g.Mundo mg;
  late final MundoBici mb;

  ServicioBicicleta get bici => ServicioBicicleta(
    repo: mb.repo,
    persona: persona,
    agenda: mg.agenda,
    registros: mg.registros,
    local: mb.local,
    cola: mb.cola,
    gimnasio: mg.servicio,
    ahora: () => mb.ahoraActual,
  );

  Future<void> preparar() async {
    await mg.diaTipoDelDiseno();
    await mg.servicio.aceptarAviso();
    await mb.listaParaSalir();
    for (var d = 1; d <= 7; d++) {
      await mg.servicio.guardarDiaDelPlan(
        DiaDelPlan(diaSemana: d, tipo: variante.dia(d)),
      );
    }
  }

  Future<void> cerrar() async {
    await mg.cerrar();
    await mb.cerrar();
  }
}

/// Las sesiones de la semana del 30/nov/2026 tal como las ve la bicicleta.
Future<List<SesionProgramada>> sesionesDeLaSemana(Semana s) async {
  final dg = await s.mg.servicio.cargar();
  final lunes = DateTime(2026, 11, 30);
  final r = <SesionProgramada>[];
  for (final dia in dg.dias) {
    final f = lunes.add(Duration(days: dia.diaSemana - 1));
    if (dia.esFuerza) {
      final h = await s.mg.servicio.entrenamientoDe(f, datos: dg);
      expect(h.inicioMin, isNotNull, reason: '${dia.tipo} del día ${dia.diaSemana}');
      r.add(
        SesionProgramada(
          dia.tipo,
          DateTime.utc(f.year, f.month, f.day, h.inicioMin! ~/ 60, h.inicioMin! % 60),
        ),
      );
    } else if (dia.tipo == TipoDia.bici) {
      r.add(SesionProgramada(TipoDia.bici, DateTime.utc(f.year, f.month, f.day, 8)));
    }
  }
  return r;
}

void main() {
  final variantes = <String, PlanSemana>{
    'C el jueves, 5 días': planSemanal(5, cEnJueves: true),
    'C el jueves, 4 días': planSemanal(4, cEnJueves: true),
    'C el jueves, 3 días': planSemanal(3, cEnJueves: true),
    'C el viernes, 5 días': planSemanal(5, cEnViernes: true),
    'C el viernes, 3 días': planSemanal(3, cEnViernes: true),
  };

  for (final e in variantes.entries) {
    test('«Mover C al martes» con «${e.key}»', () async {
      final s = Semana(e.value);
      addTearDown(s.cerrar);
      await s.preparar();

      // Antes: la ruta queda cerca de C y avisa (4.6).
      final d0 = await s.bici.cargar();
      final plan = await s.bici.planDe(datos: d0);
      final antes = await s.bici.piernas(d0, plan);
      expect(antes, isNotNull);
      expect(antes!.mostrar, isTrue, reason: 'antes del cambio debe avisar');
      final aviso = antes.aviso!;
      expect(aviso.intervaloMin, lessThan(47 * 60));
      expect(aviso.faltanMin, 47 * 60 - aviso.intervaloMin);

      // El plan guardado antes del cambio.
      final planAntes = (await s.mg.servicio.cargar()).dias;
      final diaDeC = planAntes.firstWhere((x) => x.tipo == TipoDia.c);
      final deMartes = planAntes[DateTime.tuesday - 1];

      expect(await s.bici.moverCAlMartes(), isTrue);

      // Después: C el martes; lo que había en el martes ocupa el día de C; el
      // resto del plan no cambió; siguen siete días y una sola C.
      final dg = await s.mg.servicio.cargar();
      expect(dg.dias, hasLength(7));
      expect(dg.dias[DateTime.tuesday - 1].tipo, TipoDia.c);
      expect(dg.dias[diaDeC.diaSemana - 1].tipo, deMartes.tipo);
      expect(dg.dias.where((x) => x.tipo == TipoDia.c), hasLength(1));
      for (final x in dg.dias) {
        if (x.diaSemana == DateTime.tuesday || x.diaSemana == diaDeC.diaSemana) continue;
        expect(x.tipo, planAntes[x.diaSemana - 1].tipo, reason: 'día ${x.diaSemana}');
      }
      expect(
        [for (final x in dg.dias) x.tipo].where(TipoDia.fuerza.contains).toSet(),
        {TipoDia.a, TipoDia.b, TipoDia.c},
        reason: 'siguen las tres sesiones de fuerza',
      );

      // El gimnasio genera sesión cada día de fuerza y regenerativo sin error.
      final sesiones = await sesionesDeLaSemana(s);
      final avisos = revisarSemana(sesiones, s.mg.servicio.catalogo);
      expect(
        avisos,
        isEmpty,
        reason:
            'ningún par de sesiones de la semana viola las 48 h: '
            '${[for (final a in avisos) '${a.a.tipo}→${a.b.tipo} ${a.intervaloMin}']}',
      );

      // Y la bicicleta ya no avisa.
      final d1 = await s.bici.cargar();
      final despues = await s.bici.piernas(d1, await s.bici.planDe(datos: d1));
      expect(despues!.mostrar, isFalse);
      // Repetirlo no cambia nada (C ya está el martes).
      expect(await s.bici.moverCAlMartes(), isFalse);
    });
  }

  test('con C el jueves a las 19:15 el aviso dice 36 h 45 min y faltan 615', () async {
    final s = Semana(planSemanal(5, cEnJueves: true));
    addTearDown(s.cerrar);
    await s.preparar();
    final d = await s.bici.cargar();
    final v = await s.bici.piernas(d, await s.bici.planDe(datos: d));
    final a = v!.aviso!;
    expect(a.sesionC.inicio, DateTime.utc(2026, 12, 3, 19, 15));
    expect(a.intervaloMin, 2205);
    expect(a.faltanMin, 615);
  });

  test('con C el martes (por omisión) la ruta queda a 84 h 45 min y no avisa', () async {
    final s = Semana(planSemanal(5));
    addTearDown(s.cerrar);
    await s.preparar();
    final sesiones = await sesionesDeLaSemana(s);
    final c = sesiones.firstWhere((x) => x.tipo == TipoDia.c);
    final ruta = sesiones.firstWhere((x) => x.tipo == TipoDia.bici);
    expect(ruta.inicio.difference(c.inicio).inMinutes, 5085); // 84 h 45 min
    expect(revisarSemana(sesiones, s.mg.servicio.catalogo), isEmpty);
    final d = await s.bici.cargar();
    final v = await s.bici.piernas(d, await s.bici.planDe(datos: d));
    expect(v!.mostrar, isFalse);
  });
}
