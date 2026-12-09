// Conciliación con el estado de cuenta (Fase 8): las filas que viajan al
// servidor y los repositorios (memoria y Supabase) detrás de la misma interfaz.
// Todo inventado. Las filas de vínculos y cortes no llevan importes ni texto
// del banco; solo el estado de cuenta lleva el límite disponible.
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/finanzas/datos/filas.dart';
import 'package:gravity/modulos/finanzas/datos/filas_fase2.dart';
import 'package:gravity/modulos/finanzas/datos/fuente_tablas.dart';
import 'package:gravity/modulos/finanzas/datos/ids.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_supabase.dart';
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/cola/cola_sin_conexion.dart';

import 'ayuda_finanzas.dart';

class _Enviador implements Enviador {
  @override
  Future<ResultadoEnvio> enviar(PeticionEnvio peticion) async =>
      ResultadoEnvio.enviado;
}

VinculoEstadoCuenta _vinculo(
  String id, {
  ResultadoVinculo r = ResultadoVinculo.enEspera,
  String? nota,
}) => VinculoEstadoCuenta(
  id: id,
  libroId: 'libro-1',
  deudaId: 'deuda-1',
  fechaCorte: Fecha(2026, 10, 15),
  movimientoId: 'mov-1',
  resultado: r,
  como: ComoVinculo.marcadoPorPersona,
  nota: nota,
  registradoPor: 'persona-1',
  registradoEn: DateTime.utc(2026, 10, 20, 15),
);

final _estado = EstadoDeCuenta(
  id: 'estado-1',
  libroId: 'libro-1',
  deudaId: 'deuda-1',
  fechaCorte: Fecha(2026, 10, 15),
  fechaLimitePago: Fecha(2026, 11, 4),
  saldoAlCorte: 95000,
  pagoMinimo: 15000,
  pagoSinIntereses: 90000,
  limiteDisponible: -3000,
  limiteDisponibleOrigen: OrigenLimiteDisponible.manual,
  registradoEn: DateTime.utc(2026, 10, 16),
);

void main() {
  group('Filas', () {
    test('el estado rectificado conserva signo, origen y rectifica_a', () {
      final nuevo = _estado.rectificado(
        id: 'estado-2',
        limiteDisponible: 4500,
        registradoEn: DateTime.utc(2026, 10, 21),
      );
      final fila = filaEstadoDeCuenta(nuevo, hogarId: 'hogar-1');
      expect(fila['limite_disponible_centavos'], 4500);
      expect(fila['limite_disponible_origen'], 'manual');
      expect(fila['rectifica_a'], 'estado-1');
      final vuelta = estadoDeCuentaDeFila(fila);
      expect(vuelta.limiteDisponible, 4500);
      expect(vuelta.rectificaA, 'estado-1');
      // Negativo viaja con su signo.
      final neg = filaEstadoDeCuenta(_estado, hogarId: 'hogar-1');
      expect(estadoDeCuentaDeFila(neg).limiteDisponible, -3000);
    });

    test('un estado sin límite disponible no manda esas columnas', () {
      final sin = EstadoDeCuenta(
        id: 'e',
        libroId: 'l',
        deudaId: 'd',
        fechaCorte: Fecha(2026, 10, 15),
        fechaLimitePago: Fecha(2026, 11, 4),
        saldoAlCorte: 1,
        pagoMinimo: 1,
        pagoSinIntereses: 1,
        registradoEn: DateTime.utc(2026, 10, 16),
      );
      final fila = filaEstadoDeCuenta(sin, hogarId: 'h');
      expect(fila.containsKey('limite_disponible_centavos'), isFalse);
      expect(fila.containsKey('rectifica_a'), isFalse);
    });

    test('el vínculo y el corte no llevan importes ni comercios', () {
      final fila = filaVinculoEstadoCuenta(
        _vinculo('v1', r: ResultadoVinculo.resuelto, nota: 'Lo revisé'),
        hogarId: 'hogar-1',
      );
      expect(
        fila.keys.toSet(),
        containsAll(['id', 'libro_id', 'deuda_id', 'movimiento_id']),
      );
      for (final k in fila.keys) {
        expect(
          k.contains('monto') ||
              k.contains('importe') ||
              k.contains('centavos'),
          isFalse,
          reason: k,
        );
      }
      expect(
        vinculoEstadoCuentaDeFila(fila).resultado,
        ResultadoVinculo.resuelto,
      );
      expect(vinculoEstadoCuentaDeFila(fila).nota, 'Lo revisé');

      final corte = CorteConciliado(
        id: 'c1',
        libroId: 'libro-1',
        deudaId: 'deuda-1',
        fechaCorte: Fecha(2026, 10, 15),
        comparables: 7,
        lineasSinCapturar: 2,
        registradoPor: 'persona-1',
        registradoEn: DateTime.utc(2026, 10, 20),
      );
      final fc = filaCorteConciliado(corte, hogarId: 'hogar-1');
      expect(
        fc.keys.any((k) => k.contains('centavos') || k.contains('texto')),
        isFalse,
      );
      final vuelta = corteConciliadoDeFila(fc);
      expect(vuelta.comparables, 7);
      expect(vuelta.lineasSinCapturar, 2);
    });

    test('ids estables: lo mismo da el mismo id; otro estado, otro id', () {
      String id(int lde) => idEstable(
        ClavesId.estadoCuentaRectificado('d', '2026-10-15', 'e1', lde),
      );
      expect(id(5), id(5));
      expect(id(5), isNot(id(6)));
    });
  });

  group('Memoria', () {
    test('agregar vínculos y cortes es idempotente por id', () async {
      final repo = repositorioVacio();
      addTearDown(repo.cerrar);
      await repo.cargar();
      await repo.agregarVinculosEstadoCuenta([_vinculo('v1')]);
      await repo.agregarVinculosEstadoCuenta([_vinculo('v1'), _vinculo('v2')]);
      expect(repo.datos.vinculosEstadoCuenta.map((v) => v.id), ['v1', 'v2']);
    });
  });

  group('Supabase en memoria', () {
    late FuenteTablasEnMemoria fuente;
    late RepositorioFinanzasSupabase repo;

    setUp(() async {
      fuente = FuenteTablasEnMemoria();
      final base = BaseLocal.enMemoria();
      repo = RepositorioFinanzasSupabase(
        fuente: fuente,
        cola: ColaSinConexion(base: base, enviador: _Enviador()),
        hogarId: 'hogar-1',
        personaId: 'persona-1',
      );
      addTearDown(base.close);
      addTearDown(repo.cerrar);
      await repo.cargar();
    });

    test(
      'guarda vínculos en su tabla sin duplicar y los lee al recargar',
      () async {
        await repo.agregarVinculosEstadoCuenta([_vinculo('v1')]);
        await repo.agregarVinculosEstadoCuenta([_vinculo('v1')]);
        expect(fuente.tabla(TablasFinanzas.vinculosEstadoCuenta), hasLength(1));
        final carga = await repo.cargar();
        expect(carga.datos.vinculosEstadoCuenta.single.id, 'v1');
      },
    );

    test('guarda el corte conciliado (resumen sin cifras)', () async {
      await repo.agregarCorteConciliado(
        CorteConciliado(
          id: 'c1',
          libroId: 'libro-1',
          deudaId: 'deuda-1',
          fechaCorte: Fecha(2026, 10, 15),
          comparables: 3,
          registradoPor: 'persona-1',
          registradoEn: DateTime.utc(2026, 10, 20),
        ),
      );
      expect(fuente.tabla(TablasFinanzas.cortesConciliados), hasLength(1));
    });
  });
}
