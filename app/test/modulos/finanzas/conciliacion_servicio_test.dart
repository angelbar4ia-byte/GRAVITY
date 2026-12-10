// Conciliación con el estado de cuenta (Fase 8, E1 a E3): casos de uso con el
// repositorio en memoria. Todas las cifras son inventadas; ninguna sale de un
// estado de cuenta real. Pruebas CE1 a CE3 (rectificar), CE4 (cuadre), CE13 y
// CE14 (pendientes y límite), CE16 (lista manual), CE20 (resolver) y CE23
// (permisos) de docs/specs/fase-8-finanzas-conciliacion-estado-cuenta.md.
import 'package:finanzas_dominio/finanzas_dominio.dart'
    show
        CalendarioConfig,
        ClaseDeuda,
        Deuda,
        EstadoConciliacion,
        EstadoDeCuenta,
        Fecha,
        Frecuencia,
        LineaEstado,
        OrigenLimiteDisponible,
        ReglaDiaInhabil,
        ResultadoVinculo,
        SalidaDeAlerta,
        TipoCuenta,
        TipoDeuda,
        TipoMovimiento,
        disponibleDeTarjeta;
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/finanzas/casos_uso/servicio_conciliacion.dart';
import 'package:gravity/modulos/finanzas/casos_uso/servicio_finanzas.dart';
import 'package:gravity/modulos/finanzas/datos/demostracion.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_memoria.dart';
import 'package:gravity/nucleo/contratos/roles.dart';

import 'ayuda_finanzas.dart';

const _libro = IdsDemostracion.libroDueno;
final _corte = Fecha(2026, 10, 15);

class _Mundo {
  _Mundo(this.repo, this.base, this.servicio, this.deuda, this.estado);

  final RepositorioFinanzasEnMemoria repo;
  final ServicioFinanzas base;
  final ServicioConciliacionEstado servicio;
  final Deuda deuda;
  final EstadoDeCuenta estado;

  /// El disponible de D35 de la tarjeta (nunca debe moverlo una rectificación).
  int? get disponibleD35 =>
      disponibleDeTarjeta(repo.datos, deuda.cuentaPasivoId!)?.disponible;
}

/// Una tarjeta con límite $1,000.00 y saldo $950.00 (disponible $50.00), con un
/// estado de cuenta del 15/oct/2026 que dice límite disponible $60.00.
Future<_Mundo> _mundo({
  Rol rol = Rol.dueno,
  bool hayRed = true,
  int? limiteCredito,
  int? uso,
  String libroDeLaTarjeta = _libro,
}) async {
  final sesion = sesionDe(Rol.dueno);
  final repo = repositorioDe(sesion);
  final baseDueno = servicioDe(repo, sesion);
  final cuenta = await baseDueno.crearCuenta(
    libroId: libroDeLaTarjeta,
    nombre: 'Tarjeta de ejemplo',
    tipo: TipoCuenta.tarjeta,
    saldoInicial: 95000,
    limiteCentavos: 100000,
  );
  final deuda = Deuda(
    id: baseDueno.nuevoId(),
    libroId: libroDeLaTarjeta,
    nombre: 'Tarjeta de ejemplo',
    tipo: TipoDeuda.conCosto,
    clase: ClaseDeuda.tarjeta,
    cuentaPasivoId: cuenta.id,
    abono: 50000,
    minimo: 15000,
    frecuencia: Frecuencia.mensual,
    calendario: const CalendarioConfig.mensual([
      25,
    ], regla: ReglaDiaInhabil.sinCambio),
    tasaAnualPuntosBase: 4500,
  );
  await baseDueno.guardarDeuda(deuda);
  final estado = EstadoDeCuenta(
    id: 'estado-ejemplo-1',
    libroId: libroDeLaTarjeta,
    deudaId: deuda.id,
    fechaCorte: _corte,
    fechaLimitePago: Fecha(2026, 11, 4),
    saldoAlCorte: 95000,
    pagoMinimo: 15000,
    pagoSinIntereses: 90000,
    limiteDisponible: 6000,
    limiteDisponibleOrigen: OrigenLimiteDisponible.manual,
    limiteCredito: limiteCredito,
    usoDeLaLinea: uso,
    registradoEn: DateTime(2026, 10, 16),
  );
  await repo.agregarEstadoDeCuenta(estado);
  final base = rol == Rol.dueno ? baseDueno : servicioDe(repo, sesionDe(rol));
  return _Mundo(
    repo,
    base,
    ServicioConciliacionEstado(base, hayRed: () => hayRed),
    deuda,
    estado,
  );
}

void main() {
  group('E1 · rectificar el límite disponible', () {
    test(
      'CE1 agrega un registro con rectifica_a y no toca el anterior',
      () async {
        final m = await _mundo();
        final antes = m.disponibleD35;
        final nuevo = await m.servicio.rectificarLimiteDisponible(
          deudaId: m.deuda.id,
          limiteDisponible: 5500,
        );
        final estados = m.repo.datos.estadosDeCuenta
            .where((e) => e.deudaId == m.deuda.id)
            .toList();
        expect(estados, hasLength(2));
        expect(nuevo.rectificaA, m.estado.id);
        expect(nuevo.limiteDisponible, 5500);
        expect(nuevo.limiteDisponibleOrigen, OrigenLimiteDisponible.manual);
        // El anterior sigue igual (solo agregar).
        expect(
          estados.firstWhere((e) => e.id == m.estado.id).limiteDisponible,
          6000,
        );
        expect(m.repo.datos.ultimoEstadoDeCuenta(m.deuda.id)!.id, nuevo.id);
        // CE2: es referencia; el disponible de D35 no se mueve.
        expect(m.disponibleD35, antes);
        expect(m.disponibleD35, 5000);
      },
    );

    test(
      'CE2 acepta un límite disponible negativo (sobre el límite)',
      () async {
        final m = await _mundo();
        final nuevo = await m.servicio.rectificarLimiteDisponible(
          deudaId: m.deuda.id,
          limiteDisponible: -3000,
        );
        expect(nuevo.limiteDisponible, -3000);
        expect(m.disponibleD35, 5000);
      },
    );

    test('mismo valor: no agrega nada; repetirlo es idempotente', () async {
      final m = await _mundo();
      await m.servicio.rectificarLimiteDisponible(
        deudaId: m.deuda.id,
        limiteDisponible: 6000,
      );
      expect(m.repo.datos.estadosDeCuenta, hasLength(1));
      await m.servicio.rectificarLimiteDisponible(
        deudaId: m.deuda.id,
        limiteDisponible: 5500,
      );
      await m.servicio.rectificarLimiteDisponible(
        deudaId: m.deuda.id,
        limiteDisponible: 5500,
      );
      expect(m.repo.datos.estadosDeCuenta, hasLength(2));
    });

    test('CE4 si no cuadra con límite − uso pide confirmar', () async {
      final m = await _mundo(limiteCredito: 100000, uso: 40000);
      await expectLater(
        m.servicio.rectificarLimiteDisponible(
          deudaId: m.deuda.id,
          limiteDisponible: 5500,
        ),
        throwsA(isA<ErrorFinanzas>()),
      );
      expect(m.repo.datos.estadosDeCuenta, hasLength(1));
      await m.servicio.rectificarLimiteDisponible(
        deudaId: m.deuda.id,
        limiteDisponible: 5500,
        confirmoCuadre: true,
      );
      expect(m.repo.datos.estadosDeCuenta, hasLength(2));
    });

    test('sin señal no guarda nada', () async {
      final m = await _mundo(hayRed: false);
      await expectLater(
        m.servicio.rectificarLimiteDisponible(
          deudaId: m.deuda.id,
          limiteDisponible: 5500,
        ),
        throwsA(
          isA<ErrorFinanzas>().having(
            (e) => e.sinConexion,
            'sinConexion',
            true,
          ),
        ),
      );
      expect(m.repo.datos.estadosDeCuenta, hasLength(1));
    });

    test('sin estado de cuenta pide capturarlo primero', () async {
      final m = await _mundo();
      final otra = await m.base.crearCuenta(
        libroId: _libro,
        nombre: 'Otra tarjeta',
        tipo: TipoCuenta.tarjeta,
        saldoInicial: 0,
        limiteCentavos: 100000,
      );
      final deuda = Deuda(
        id: m.base.nuevoId(),
        libroId: _libro,
        nombre: 'Otra tarjeta',
        tipo: TipoDeuda.conCosto,
        clase: ClaseDeuda.tarjeta,
        cuentaPasivoId: otra.id,
        abono: 1000,
        minimo: 1000,
        frecuencia: Frecuencia.mensual,
        calendario: const CalendarioConfig.mensual([
          25,
        ], regla: ReglaDiaInhabil.sinCambio),
        tasaAnualPuntosBase: 4500,
      );
      await m.base.guardarDeuda(deuda);
      await expectLater(
        m.servicio.rectificarLimiteDisponible(
          deudaId: deuda.id,
          limiteDisponible: 100,
        ),
        throwsA(isA<ErrorFinanzas>()),
      );
    });
  });

  group('E2 · pendientes de aparecer y lista manual', () {
    test('CE13 un pendiente pasa por el límite de D35 sin excepción', () async {
      final m = await _mundo();
      final r = await m.servicio.agregarMovimientoQueAunNoSale(
        deudaId: m.deuda.id,
        corte: _corte,
        lineas: [LineaGasto(monto: 2000)],
        fecha: Fecha(2026, 10, 14),
        comercio: 'Comercio de ejemplo',
      );
      expect(r.vinculo?.resultado, ResultadoVinculo.enEspera);
      expect(m.disponibleD35, 3000);
      final p = m.servicio.resumen(m.deuda.id).panorama;
      expect(p.de(EstadoConciliacion.enEspera), hasLength(1));

      // Más de lo disponible: no crea movimiento ni vínculo.
      final movs = m.repo.datos.movimientos.length;
      final vincs = m.repo.datos.vinculosEstadoCuenta.length;
      await expectLater(
        m.servicio.agregarMovimientoQueAunNoSale(
          deudaId: m.deuda.id,
          corte: _corte,
          lineas: [LineaGasto(monto: 3001)],
          fecha: Fecha(2026, 10, 14),
        ),
        throwsA(isA<ErrorLimiteTarjeta>()),
      );
      expect(m.repo.datos.movimientos, hasLength(movs));
      expect(m.repo.datos.vinculosEstadoCuenta, hasLength(vincs));
      // Exactamente lo disponible sí pasa.
      await m.servicio.agregarMovimientoQueAunNoSale(
        deudaId: m.deuda.id,
        corte: _corte,
        lineas: [LineaGasto(monto: 3000)],
        fecha: Fecha(2026, 10, 14),
      );
      expect(m.disponibleD35, 0);
    });

    test('CE16 «Todo lo demás sí sale»: lo marcado queda en espera', () async {
      final m = await _mundo();
      final a = await m.base.registrarGasto(
        libroId: _libro,
        cuentaOrigenId: m.deuda.cuentaPasivoId!,
        lineas: [LineaGasto(monto: 1000)],
        fecha: Fecha(2026, 10, 10),
        comercio: 'Tienda uno',
      );
      final b = await m.base.registrarGasto(
        libroId: _libro,
        cuentaOrigenId: m.deuda.cuentaPasivoId!,
        lineas: [LineaGasto(monto: 1500)],
        fecha: Fecha(2026, 10, 14),
        comercio: 'Tienda dos',
      );
      final c = await m.base.registrarGasto(
        libroId: _libro,
        cuentaOrigenId: m.deuda.cuentaPasivoId!,
        lineas: [LineaGasto(monto: 500)],
        fecha: Fecha(2026, 10, 11),
        comercio: 'Tienda tres',
      );
      final idC = c.movimientos.single.id;
      final idA = a.movimientos.single.id;
      final idB = b.movimientos.single.id;
      // Primer estado de la tarjeta: sin periodo, no se concilia.
      expect(m.servicio.listaManual(m.deuda.id, _corte), isEmpty);
      final lista = m.servicio.listaManual(
        m.deuda.id,
        _corte,
        desdeManual: Fecha(2026, 10, 1),
      );
      expect(lista.map((s) => s.movimientoId), containsAll([idA, idB]));

      await m.servicio.conciliarManual(
        deudaId: m.deuda.id,
        corte: _corte,
        noSalen: {idB, idC},
        desdeManual: Fecha(2026, 10, 1),
      );
      final p = m.servicio.resumen(m.deuda.id).panorama;
      expect(
        p.situaciones.firstWhere((s) => s.movimientoId == idA).estado,
        EstadoConciliacion.conciliado,
      );
      expect(
        p.situaciones.firstWhere((s) => s.movimientoId == idB).estado,
        EstadoConciliacion.enEspera, // dentro de la gracia de 3 días
      );
      expect(
        p.situaciones.firstWhere((s) => s.movimientoId == idC).estado,
        EstadoConciliacion.fuera, // marcado y fuera de la gracia
      );
      // Repetirlo no duplica nada.
      final n = m.repo.datos.vinculosEstadoCuenta.length;
      await m.servicio.conciliarManual(
        deudaId: m.deuda.id,
        corte: _corte,
        noSalen: {idB},
        desdeManual: Fecha(2026, 10, 1),
      );
      expect(m.repo.datos.vinculosEstadoCuenta, hasLength(n));
      // Nada de esto mueve D35.
      expect(m.disponibleD35, 2000);
    });
  });

  group('E3 · resolver la alerta de fuera del estado', () {
    Future<(_Mundo, String)> fuera() async {
      final m = await _mundo();
      final r = await m.base.registrarGasto(
        libroId: _libro,
        cuentaOrigenId: m.deuda.cuentaPasivoId!,
        lineas: [LineaGasto(monto: 1200)],
        fecha: Fecha(2026, 9, 20),
        comercio: 'Comercio de ejemplo',
      );
      final id = r.movimientos.single.id;
      final e = m.servicio.emparejar(
        deudaId: m.deuda.id,
        corte: _corte,
        desdeManual: Fecha(2026, 9, 1),
        lineas: [
          LineaEstado(id: 'x1', fecha: Fecha(2026, 10, 2), importe: 777),
        ],
      );
      await m.servicio.guardarConciliacionConLineas(
        deudaId: m.deuda.id,
        corte: _corte,
        lista: e.lista,
        resultado: e.resultado,
      );
      return (m, id);
    }

    test('el movimiento sin pareja queda fuera y se puede resolver', () async {
      final (m, id) = await fuera();
      final s = m.servicio
          .resumen(m.deuda.id)
          .panorama
          .situaciones
          .firstWhere((s) => s.movimientoId == id);
      expect(s.estado, EstadoConciliacion.fuera);
      expect(m.servicio.resumen(m.deuda.id).porRevisar, greaterThan(0));
      await m.servicio.resolver(
        deudaId: m.deuda.id,
        movimientoId: id,
        salida: SalidaDeAlerta.revisadoOk,
        nota: 'Lo revisé',
      );
      final despues = m.servicio
          .resumen(m.deuda.id)
          .panorama
          .situaciones
          .firstWhere((s) => s.movimientoId == id);
      expect(despues.estado, EstadoConciliacion.resuelto);
    });

    test('CE20 error mío: motivo de 2 letras se rechaza; con motivo anula con '
        'contraasiento', () async {
      final (m, id) = await fuera();
      final n = m.repo.datos.movimientos.length;
      await expectLater(
        m.servicio.resolver(
          deudaId: m.deuda.id,
          movimientoId: id,
          salida: SalidaDeAlerta.errorMio,
          motivo: 'ab',
        ),
        throwsA(isA<ErrorFinanzas>()),
      );
      expect(m.repo.datos.movimientos, hasLength(n));
      await m.servicio.resolver(
        deudaId: m.deuda.id,
        movimientoId: id,
        salida: SalidaDeAlerta.errorMio,
      );
      expect(m.repo.datos.movimientos, hasLength(n + 1));
      expect(m.repo.datos.movimientos.last.tipo, isNot(TipoMovimiento.gasto));
    });
  });

  group('P-C6 · a quién llega el aviso de la conciliación', () {
    test('en el libro compartido llega a todos los que escriben, no solo a quien registró', () async {
      final m = await _mundo(libroDeLaTarjeta: IdsDemostracion.libroCasa);
      final esperado = [IdsDemostracion.dueno, IdsDemostracion.pareja]..sort();
      // La tarjeta la maneja el dueño, pero la pareja también escribe en el
      // libro compartido y recibe el aviso.
      expect(m.servicio.destinatariosDeAvisos(m.deuda.id), esperado);
    });

    test('en el libro personal llega solo a su titular (D19)', () async {
      final m = await _mundo();
      expect(m.servicio.destinatariosDeAvisos(m.deuda.id), [
        IdsDemostracion.dueno,
      ]);
    });

    test(
      'la cuenta maestra que no es la dueña no se cuenta aunque sea miembro',
      () async {
        final m = await _mundo(libroDeLaTarjeta: IdsDemostracion.libroCasa);
        final pareja = sesionParejaMaestra();
        final servicio = ServicioConciliacionEstado(servicioDe(m.repo, pareja));
        expect(servicio.destinatariosDeAvisos(m.deuda.id), [
          IdsDemostracion.dueno,
        ]);
      },
    );

    test('no es una tarjeta: se rechaza con frase fija', () async {
      final m = await _mundo();
      expect(
        () => m.servicio.destinatariosDeAvisos('no-existe'),
        throwsA(isA<ErrorFinanzas>()),
      );
    });
  });

  group('CE23 · permisos por libro (D19)', () {
    test(
      'la pareja no ve la conciliación del libro personal del dueño',
      () async {
        final m = await _mundo();
        final sesion = sesionDe(Rol.coadministrador);
        final repoPareja = repositorioDe(sesion);
        final servicio = ServicioConciliacionEstado(
          servicioDe(repoPareja, sesion),
        );
        expect(servicio.puedeVer(m.deuda.id), isFalse);
      },
    );

    test('la cuenta maestra solo lee: no rectifica ni agrega', () async {
      final m = await _mundo();
      final maestra = sesionParejaMaestra();
      final servicio = ServicioConciliacionEstado(servicioDe(m.repo, maestra));
      await expectLater(
        servicio.rectificarLimiteDisponible(
          deudaId: m.deuda.id,
          limiteDisponible: 100,
        ),
        throwsA(isA<ErrorFinanzas>()),
      );
      expect(m.repo.datos.estadosDeCuenta, hasLength(1));
    });
  });
}
