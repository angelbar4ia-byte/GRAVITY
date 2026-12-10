/// Casos de uso del lector de PDF: la tarjeta, la vista previa y guardar.
/// Todo con el estado de cuenta **ficticio** «Banco Ejemplo» (cifras
/// inventadas) y el hogar de ejemplo en memoria; sin librería de PDF.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/finanzas/casos_uso/servicio_finanzas.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio.dart'
    show ErrorFinanzas;
import 'package:gravity/modulos/finanzas/datos/repositorio_memoria.dart';
import 'package:gravity/modulos/finanzas/importacion_pdf/claves_id_pdf.dart';
import 'package:gravity/modulos/finanzas/importacion_pdf/servicio_estado_cuenta_pdf.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/sesion/sesion.dart';

import '../ayuda_finanzas.dart';
// ignore: avoid_relative_lib_imports
import '../../../../../paquetes/finanzas_dominio/test/ayuda_estado_cuenta.dart'
    as dominio;

AnalisisDeEstadoCuenta _analisis({
  Map<String, int> importes = const {},
  Map<String, String> textos = const {},
}) => RegistroDeLectores.predeterminado().analizar(
  dominio.armarEstadoFicticio(importes: importes, textos: textos),
);

class _Montaje {
  _Montaje(this.sesion, {bool conRed = true}) {
    repo = repositorioDe(sesion);
    base = servicioDe(repo, sesion);
    servicio = ServicioEstadoCuentaPdf(base, hayRed: () => conRed);
  }

  final Sesion sesion;
  late final RepositorioFinanzasEnMemoria repo;
  late final ServicioFinanzas base;
  late final ServicioEstadoCuentaPdf servicio;

  Deuda get tarjeta =>
      repo.datos.deudas.firstWhere((d) => d.nombre == 'Tarjeta de crédito');
  int get estados => repo.datos.estadosDeCuenta.length;
  int get movimientos => repo.datos.movimientos.length;
}

void main() {
  late _Montaje m;
  setUp(() => m = _Montaje(sesionDe(Rol.dueno)));
  tearDown(() => m.repo.cerrar());

  test('el estado ficticio cuadra y se puede guardar (punto de partida)', () {
    final a = _analisis();
    expect(a.error, isNull);
    expect(a.puedeGuardar, isTrue, reason: '${a.bloqueos}');
  });

  group('tarjetas', () {
    test('quien escribe en el libro de la tarjeta la ve y se preselecciona '
        'la única', () {
      final a = _analisis();
      final candidatas = m.servicio.tarjetas(a.estado);
      expect(candidatas.map((t) => t.deuda.id), contains(m.tarjeta.id));
      final elegida = m.servicio.preseleccion(candidatas);
      expect(elegida?.deuda.id, m.tarjeta.id);
    });

    test('sin estado leído se ofrecen las mismas tarjetas, ninguna sugerida',
        () {
      final candidatas = m.servicio.tarjetas(null);
      expect(candidatas, isNotEmpty);
      expect(candidatas.where((t) => t.sugerida), isEmpty);
    });

    test('la cuenta maestra solo lee: no hay dónde guardar (EC2)', () {
      final maestra = _Montaje(sesionDe(Rol.coadministrador, maestra: true));
      addTearDown(maestra.repo.cerrar);
      expect(maestra.servicio.tarjetas(_analisis().estado), isEmpty);
    });
  });

  group('vista previa', () {
    test('no escribe nada y trae los cargos del banco y el aviso de tasa',
        () {
      final a = _analisis();
      final e = a.estado!;
      final antes = (m.estados, m.movimientos);
      final vista = m.servicio.vistaPrevia(e, m.tarjeta.id);
      expect((m.estados, m.movimientos), antes);
      expect(vista.yaGuardado, isFalse);
      expect(vista.cargos.map((c) => c.concepto), [
        'intereses',
        'comisiones',
        'iva',
      ]);
      expect(vista.totalDeCargos, 20000 + 30000 + 8000);
      // La tasa del PDF (52 %) no es la de la deuda del ejemplo (48 %).
      expect(vista.requiereConfirmarTasa, isTrue);
      expect(
        vista.avisos.map((x) => x.id),
        contains(IdAvisoPdf.tasaDistinta),
      );
      // El id es el UUID v5 de la huella canónica: no depende del azar.
      expect(vista.estadoId, matches(RegExp(r'^[0-9a-f-]{36}$')));
      expect(
        m.servicio.vistaPrevia(e, m.tarjeta.id).estadoId,
        vista.estadoId,
      );
    });

    test('un límite disponible negativo se conserva y se avisa con su cifra',
        () {
      final a = _analisis(
        importes: {'rest': 2107000, 'util': 3005000, 'disp': -5000},
      );
      expect(a.puedeGuardar, isTrue, reason: '${a.bloqueos}');
      expect(a.estado!.limiteDisponible, -5000);
      final vista = m.servicio.vistaPrevia(a.estado!, m.tarjeta.id);
      final sobregiro = vista.avisos.firstWhere(
        (x) => x.id == IdAvisoPdf.sobregiro,
      );
      expect(sobregiro.cifras.single.centavos, -5000);
    });

    test('una tarjeta que no es tarjeta se rechaza con frase fija', () {
      final prestamo = m.repo.datos.deudas.firstWhere(
        (d) => d.nombre == 'Préstamo familiar',
      );
      expect(
        () => m.servicio.vistaPrevia(_analisis().estado!, prestamo.id),
        throwsA(isA<ErrorFinanzas>()),
      );
    });
  });

  group('guardar', () {
    test('guarda con via pdf, id derivado y sin crear cargos por omisión',
        () async {
      final a = _analisis();
      final e = a.estado!;
      final r = await m.servicio.guardar(
        analisis: a,
        deudaId: m.tarjeta.id,
        confirmoTasa: true,
      );
      expect(r.yaEstaba, isFalse);
      expect(r.cargosCreados, 0);
      expect(r.estado.via, ViaEstadoCuenta.pdf);
      expect(r.estado.limiteDisponibleOrigen, OrigenLimiteDisponible.pdf);
      expect(r.estado.limiteDisponible, 1442000);
      expect(r.estado.limiteCredito, 3000000);
      expect(r.estado.saldoAlCorte, 898000);
      expect(r.estado.pagoMinimo, 45000);
      expect(
        r.estado.id,
        idDeEstadoCuentaPdf(
          deudaId: m.tarjeta.id,
          fechaCorte: '${e.fechaCorte}',
          huellaCanonica: e.huellaCanonica,
        ),
      );
      expect(m.repo.datos.estadosDeCuenta.any((x) => x.id == r.estado.id),
          isTrue);
    });

    test('sin la casilla de cargos no se crea ningún movimiento (R14)',
        () async {
      final antes = m.movimientos;
      await m.servicio.guardar(
        analisis: _analisis(),
        deudaId: m.tarjeta.id,
        confirmoTasa: true,
      );
      expect(m.movimientos, antes);
    });

    test('reimportar el mismo PDF no duplica nada', () async {
      final a = _analisis();
      final primera = await m.servicio.guardar(
        analisis: a,
        deudaId: m.tarjeta.id,
        confirmoTasa: true,
        registrarCargos: true,
      );
      final estados = m.estados;
      final movs = m.movimientos;
      final segunda = await m.servicio.guardar(
        analisis: _analisis(),
        deudaId: m.tarjeta.id,
        confirmoTasa: true,
        registrarCargos: true,
      );
      expect(segunda.yaEstaba, isTrue);
      expect(segunda.estado.id, primera.estado.id);
      expect(segunda.cargosCreados, 0);
      expect(m.estados, estados);
      expect(m.movimientos, movs);
      expect(
        m.servicio.vistaPrevia(a.estado!, m.tarjeta.id).yaGuardado,
        isTrue,
      );
    });

    test('con la casilla crea intereses, comisiones e IVA como gasto', () async {
      final antes = m.movimientos;
      final r = await m.servicio.guardar(
        analisis: _analisis(),
        deudaId: m.tarjeta.id,
        confirmoTasa: true,
        registrarCargos: true,
      );
      expect(r.cargosCreados, 3);
      expect(m.movimientos, antes + 3);
      final nuevos = m.repo.datos.movimientos
          .where((x) => x.via == ViaCaptura.importacion)
          .toList();
      expect(nuevos, hasLength(3));
      expect(nuevos.map((x) => x.monto).toSet(), {20000, 30000, 8000});
      for (final x in nuevos) {
        expect(x.tipo, TipoMovimiento.gasto);
        expect(x.cuentaOrigenId, m.tarjeta.cuentaPasivoId);
        expect(x.fecha, leido(_analisis()).fechaCorte);
      }
      // Los ids se derivan del estado: no cambian entre corridas.
      final ids = nuevos.map((x) => x.id).toSet();
      expect(ids, {
        for (final c in ['intereses', 'comisiones', 'iva'])
          idDeCargoDelBanco(r.estado.id, c),
      });
    });

    test('si los cargos ya estaban, la casilla no los repite', () async {
      await m.servicio.guardar(
        analisis: _analisis(),
        deudaId: m.tarjeta.id,
        confirmoTasa: true,
        registrarCargos: true,
      );
      final vista = m.servicio.vistaPrevia(
        leido(_analisis()),
        m.tarjeta.id,
      );
      expect(vista.cargosYaRegistrados, isTrue);
    });

    test('con una tasa distinta pide confirmar y no guarda sin confirmar',
        () async {
      final antes = (m.estados, m.movimientos);
      await expectLater(
        m.servicio.guardar(analisis: _analisis(), deudaId: m.tarjeta.id),
        throwsA(isA<ErrorFinanzas>()),
      );
      expect((m.estados, m.movimientos), antes);
    });

    test('si las cifras no cuadran no se guarda nada', () async {
      final mala = _analisis(importes: {'saldo_total': 1});
      expect(mala.puedeGuardar, isFalse);
      final antes = (m.estados, m.movimientos);
      await expectLater(
        m.servicio.guardar(
          analisis: mala,
          deudaId: m.tarjeta.id,
          confirmoTasa: true,
        ),
        throwsA(isA<ErrorFinanzas>()),
      );
      expect((m.estados, m.movimientos), antes);
    });

    test('un PDF no reconocido no se guarda', () async {
      final nada = RegistroDeLectores.predeterminado().analizar(
        DocumentoDeTexto.desdeFragmentos([
          [FragmentoDeTexto('Otro documento', x: 10, y: 10, ancho: 70)],
        ]),
      );
      expect(nada.estado, isNull);
      await expectLater(
        m.servicio.guardar(analisis: nada, deudaId: m.tarjeta.id),
        throwsA(isA<ErrorFinanzas>()),
      );
    });

    test('sin señal no se guarda (como la captura a mano)', () async {
      final sinRed = _Montaje(sesionDe(Rol.dueno), conRed: false);
      addTearDown(sinRed.repo.cerrar);
      final antes = sinRed.estados;
      await expectLater(
        sinRed.servicio.guardar(
          analisis: _analisis(),
          deudaId: sinRed.tarjeta.id,
          confirmoTasa: true,
        ),
        throwsA(ErrorFinanzas.necesitaConexion),
      );
      expect(sinRed.estados, antes);
    });

    test('quien solo lee no guarda', () async {
      final maestra = _Montaje(sesionDe(Rol.coadministrador, maestra: true));
      addTearDown(maestra.repo.cerrar);
      final tarjeta = m.tarjeta.id;
      await expectLater(
        maestra.servicio.guardar(
          analisis: _analisis(),
          deudaId: tarjeta,
          confirmoTasa: true,
        ),
        throwsA(isA<ErrorFinanzas>()),
      );
    });

    test('una versión corregida del mismo corte entra como la más reciente',
        () async {
      final primera = await m.servicio.guardar(
        analisis: _analisis(),
        deudaId: m.tarjeta.id,
        confirmoTasa: true,
      );
      // Otro pago mínimo en el mismo corte: otra huella, otro registro.
      final corregida = _analisis(importes: {'pago_minimo': 46000});
      expect(corregida.puedeGuardar, isTrue, reason: '${corregida.bloqueos}');
      final segunda = await m.servicio.guardar(
        analisis: corregida,
        deudaId: m.tarjeta.id,
        confirmoTasa: true,
      );
      expect(segunda.estado.id, isNot(primera.estado.id));
      expect(segunda.yaEstaba, isFalse);
      final vigente = estadoVigenteDelCorte(
        m.repo.datos.estadosDeCuenta,
        m.tarjeta.id,
        corregida.estado!.fechaCorte!,
      );
      expect(vigente?.id, segunda.estado.id);
      expect(vigente?.pagoMinimo, 46000);
    });

    test('el sobregiro se guarda tal cual, sin recortarse a cero', () async {
      final a = _analisis(
        importes: {'rest': 2107000, 'util': 3005000, 'disp': -5000},
      );
      final r = await m.servicio.guardar(
        analisis: a,
        deudaId: m.tarjeta.id,
        confirmoTasa: true,
      );
      expect(r.estado.limiteDisponible, -5000);
    });
  });
}

EstadoCuentaLeido leido(AnalisisDeEstadoCuenta a) => a.estado!;
