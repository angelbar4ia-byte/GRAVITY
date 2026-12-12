// Fase 8, etapa 5: los pagos grandes entran al plan semanal que se activa y al
// cierre (sin contarse dos veces en la cascada de Armar). Repositorios en
// memoria; datos inventados.
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/finanzas/casos_uso/servicio_finanzas.dart';
import 'package:gravity/modulos/finanzas/casos_uso/servicio_prevision.dart';
import 'package:gravity/modulos/finanzas/datos/demostracion.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_memoria.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_prevision.dart';
import 'package:gravity/modulos/finanzas/estado/presupuesto_armar.dart';
import 'package:gravity/modulos/finanzas/estado/presupuesto_prevision.dart';
import 'package:gravity/nucleo/contratos/roles.dart';

import 'ayuda_finanzas.dart';

const _casa = IdsDemostracion.libroCasa;

void main() {
  late ServicioFinanzas finanzas;
  late ServicioPrevision prevision;
  late RepositorioPrevisionEnMemoria repoPrev;
  late RepositorioFinanzasEnMemoria repo;
  late String cuentaTramites;
  final semana = Semana.de(hoyDePrueba);

  Future<void> crear(String id, String nombre, int monto, Fecha vence) async {
    await prevision.crear(
      gastoId: '00000000-0000-4000-8000-00000000c$id',
      libroId: _casa,
      nombre: nombre,
      cuentaGastoId: cuentaTramites,
      monto: monto,
      primerVencimiento: vence,
      cicloMeses: 12,
    );
  }

  Future<void> loCuatro() async {
    await crear('001', 'Predial', 156000, Fecha(2027, 1, 6));
    await crear('002', 'Agua', 78000, Fecha(2026, 12, 9));
    await crear('003', 'Refrendo', 130000, Fecha(2027, 3, 3));
    await crear('004', 'Seguro', 624000, Fecha(2027, 5, 12));
  }

  setUp(() {
    final sesion = sesionDe(Rol.dueno);
    // Sin semanas activadas ni cierres: la de hoy se activa aquí.
    final completo = repositorioDe(sesion);
    repo = RepositorioFinanzasEnMemoria(
      datos: completo.datos.copiar(semanas: const [], cierres: const []),
      personaId: sesion.persona.id,
      personas: personasDeDemostracion(),
      adultosConFinanzas: adultosDeEjemplo,
      reloj: () => ahoraDePrueba,
    );
    completo.cerrar();
    repoPrev = RepositorioPrevisionEnMemoria(datosDeFinanzas: () => repo.datos);
    // El servicio une los pagos grandes a lo de Finanzas, como la app.
    finanzas = ServicioFinanzas(
      repositorio: repo,
      personaId: sesion.persona.id,
      hogarId: sesion.hogarId ?? '',
      esDueno: true,
      reloj: () => ahoraDePrueba,
      prevision: () => repoPrev.actuales,
    );
    prevision = ServicioPrevision(finanzas: finanzas, repositorio: repoPrev);
    cuentaTramites = repo.datos.arbol
        .buscar('Seguros, impuestos y trámites')!
        .cuentaGastoId!;
  });
  tearDown(() => repoPrev.cerrar());

  List<PartidaSemana> deSobres(DatosFinanzas d, Semana s) => [
    for (final p in d.semanaGuardada(_casa, s)!.partidas)
      if (p.origen == OrigenPartida.prevision) p,
  ];

  test(
    'P1 y P3: activar la semana guarda una partida prevision por sobre',
    () async {
      await loCuatro();
      final foto = await finanzas.activarSemana(_casa, semana);
      final p = foto.partidas.where((x) => x.origen == OrigenPartida.prevision);
      expect(p, hasLength(4));
      expect(p.every((x) => x.tipo == TipoPartida.reserva), isTrue);
      expect(p.fold<int>(0, (t, x) => t + x.asignado), 50050); // \$500.50
      expect(
        {for (final x in p) x.asignado},
        {13000, 9750, 6500, 20800}, // \$130.00, \$97.50, \$65.00, \$208.00
      );
      // Lo guardado es lo que lee el repositorio (lo que subiría al servidor).
      expect(deSobres(repo.datos, semana), hasLength(4));
      expect(
        foto.presupuesto,
        finanzas.datos.semanaGuardada(_casa, semana)!.presupuesto,
      );
    },
  );

  test('Armar: la cascada cuenta los pagos grandes una sola vez', () async {
    final base = resumenDeArmar(repo.datos, _casa, hoyDePrueba);
    await loCuatro();
    final p = PrevisionDelLibro.de(repoPrev.actuales, _casa);
    // Con datos sueltos (sin unir) y con datos ya unidos da lo mismo.
    final suelto = resumenDeArmar(repo.datos, _casa, hoyDePrueba, prevision: p);
    final unido = resumenDeArmar(
      finanzas.datos,
      _casa,
      hoyDePrueba,
      prevision: p,
    );
    for (final r in [suelto, unido]) {
      expect(r.cascada.aportacion, 50050);
      expect(
        r.cascada.presupuesto,
        base.cascada.plan.presupuesto + 50050,
        reason: 'no se suma otra vez',
      );
      expect(r.cascada.remanente, base.cascada.plan.remanente - 50050);
      expect(r.cascada.presupuesto, r.cascada.plan.presupuesto);
    }
  });

  test(
    'el cierre ya no libera la aportación al remanente y el apartado crece',
    () async {
      final sinPrevision = servicioDe(repo, sesionDe(Rol.dueno));
      final base = sinPrevision.vista(_casa, semana).real.remanenteReal;

      await loCuatro();
      await finanzas.activarSemana(_casa, semana);
      final v = finanzas.vista(_casa, semana);
      final deLosSobres = v.real.partidas.where(
        (c) => v.plan.info(c.partida.id).origen == OrigenPartida.prevision,
      );
      expect(deLosSobres, hasLength(4));
      for (final c in deLosSobres) {
        expect(c.alRemanente, 0, reason: 'lo apartado no vuelve al remanente');
        expect(c.arrastreSiguiente, 0);
        expect(c.gastado, c.asignado);
      }
      // El remanente real es el de antes menos lo que se apartó.
      expect(v.real.remanenteReal, base - 50050);

      // Antes de cerrar, el saldo apartado aún no crece (se aparta al vivir la
      // semana); al cerrar suma la aportación de cada sobre.
      final predial = repoPrev.actuales.sobres.firstWhere(
        (s) => s.objetivo == 156000,
      );
      expect(repoPrev.apartadoDe(predial.id), 0);
      final cierre = await finanzas.cerrarSemana(_casa, semana);
      expect(
        cierre.partidas
            .where(
              (x) => v.plan.info(x.partidaId).origen == OrigenPartida.prevision,
            )
            .every((x) => x.alRemanente == 0),
        isTrue,
      );
      expect(repoPrev.apartadoDe(predial.id), 13000);
      // La semana siguiente pide lo que falta ÷ las semanas que quedan.
      final siguiente = armarPlanDelLibro(
        finanzas.datos,
        _casa,
        semana.siguiente,
      );
      expect(siguiente.plan.asignadoA(predial.id), techoDeDivision(143000, 11));
    },
  );

  test('P6: el aviso «no alcanza» sale del plan guardado', () async {
    // El seguro sube \$600 a 10 semanas con 20 × \$208.00 ya apartados.
    await prevision.crear(
      gastoId: '00000000-0000-4000-8000-00000000c0a1',
      libroId: _casa,
      nombre: 'Seguro',
      cuentaGastoId: cuentaTramites,
      monto: 624000,
      primerVencimiento: Fecha(2026, 12, 21), // 10 semanas con la de hoy
      cicloMeses: 12,
      apartadoInicial: 416000,
    );
    final sobre = repoPrev.actuales.sobres.single;
    await prevision.ajustar(sobreId: sobre.id, objetivo: 684000);
    final foto = await finanzas.activarSemana(_casa, semana);
    final p = foto.partidas.singleWhere(
      (x) => x.origen == OrigenPartida.prevision,
    );
    // (684,000 − 416,000) ÷ 10 = \$268.00 (antes \$208.00: +\$60.00).
    expect(p.asignado, 26800);
  });
}
