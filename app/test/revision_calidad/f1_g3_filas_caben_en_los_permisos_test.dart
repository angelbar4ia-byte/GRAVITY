// Guardia de la revisión de calidad de la Fase 1: TODAS las filas que arma la
// app (`filas.dart`) usan solo columnas con permiso de INSERT para
// `authenticated` según las migraciones (`grant insert (...)`). La prueba de la
// cola (`cola/contrato_servidor_test.dart`) lo revisa para 6 tablas; las demás
// (libros, miembros, categorías, ingresos, vigencias, compromisos, sobres,
// deudas, días inhábiles, semanas, partidas, abonos, ocurrencias y parámetros)
// se guardan por `upsert` directo y una columna de más da 42501 en el
// proyecto real sin que ninguna prueba lo vea. Hoy PASA.
import 'dart:io';

import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/finanzas/datos/demostracion.dart';
import 'package:gravity/modulos/finanzas/datos/filas.dart';
import 'package:gravity/modulos/finanzas/datos/filas_fase2.dart';

Directory _migraciones() => [
  Directory('../supabase/migrations'),
  Directory('supabase/migrations'),
].firstWhere((d) => d.existsSync());

Map<String, Set<String>> _conInsert(String sql) {
  // Los grants se SUMAN entre migraciones (p. ej. `comercio` en fin_movimientos,
  // migración 20261146, se agrega sin quitar lo anterior).
  final r = <String, Set<String>>{};
  for (final m in RegExp(
    r'grant insert \(([^)]*)\)(.*?)on public\.(fin_\w+)',
    dotAll: true,
  ).allMatches(sql)) {
    (r[m[3]!] ??= {}).addAll({
      for (final c in m[1]!.split(',')) c.trim().replaceAll('"', ''),
    });
  }
  return r;
}

void main() {
  test('cada fila de la app cabe en los permisos de INSERT de su tabla', () {
    final archivos =
        _migraciones()
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.sql'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    final sql = archivos
        .map((f) => f.readAsStringSync())
        .join('\n')
        .replaceAll(RegExp(r'--[^\n]*'), '');
    final permisos = _conInsert(sql);
    expect(permisos.length, greaterThanOrEqualTo(21));

    final d = datosDeDemostracion(hoy: Fecha(2026, 10, 20));
    const h = 'hogar';
    final filas = <String, List<Map<String, Object?>>>{
      'fin_libros': [for (final l in d.libros) filaLibro(l, hogarId: h)],
      'fin_libro_miembros': [
        for (final l in d.libros)
          for (final m in l.miembros) filaMiembro(l.id, m, hogarId: h, id: 'x'),
      ],
      'fin_categorias': [
        for (final c in d.categorias) filaCategoria(c, hogarId: h),
      ],
      'fin_cuentas': [for (final c in d.cuentas) filaCuenta(c, hogarId: h)],
      'fin_parametros': [
        for (final p in d.parametros) filaParametros(p, hogarId: h),
      ],
      'fin_movimientos': [
        for (final m in d.movimientos) filaMovimiento(m, hogarId: h),
      ],
      'fin_ingresos': [for (final i in d.ingresos) filaIngreso(i, hogarId: h)],
      'fin_vigencias_ingreso': [
        for (final i in d.ingresos)
          for (final v in i.vigencias)
            filaVigencia(v, hogarId: h, libroId: i.libroId),
      ],
      'fin_compromisos': [
        for (final c in d.compromisos) filaCompromiso(c, hogarId: h),
      ],
      'fin_sobres': [for (final s in d.sobres) filaSobre(s, hogarId: h)],
      'fin_deudas': [for (final x in d.deudas) filaDeuda(x, hogarId: h)],
      'fin_dias_inhabiles': [
        for (final x in festivosOficialesMexico(2026))
          filaDiaInhabil(x, hogarId: h, id: 'x'),
      ],
      'fin_semanas': [for (final s in d.semanas) filaSemana(s, hogarId: h)],
      'fin_partidas_semana': [
        for (final s in d.semanas)
          for (final p in s.partidas)
            filaPartidaSemana(p, hogarId: h, libroId: s.libroId),
      ],
      'fin_abonos_semana': [
        for (final s in d.semanas)
          for (final p in s.abonos)
            filaAbonoSemana(p, hogarId: h, libroId: s.libroId),
      ],
      'fin_ocurrencias': [
        filaOcurrencia(
          Ocurrencia(
            id: 'o1',
            libroId: 'l1',
            origen: OrigenOcurrencia.ingreso,
            origenId: 'i1',
            fechaProgramada: Fecha(2026, 11, 1),
            fechaAjustada: Fecha(2026, 11, 2),
            montoEsperado: 320000,
            estado: EstadoOcurrencia.esperada,
            movimientoId: null,
          ),
          hogarId: h,
        ),
      ],
    };

    // Fase 2 y conciliación con el estado de cuenta (migraciones 20261160,
    // 20261161 y 20261163): las filas de MSI, estados de cuenta, vínculos y
    // cortes caben en el `grant insert` de su tabla.
    final hora = DateTime.utc(2026, 12, 9, 14);
    for (final via in ViaMsi.values) {
      (filas['fin_msi'] ??= []).add(
        filaMsi(
          Msi(
            id: 'ms1',
            libroId: 'l1',
            deudaId: 'd1',
            tarjetaDeudaId: 't1',
            cuentaPasivoId: 'c1',
            comercio: 'Tienda de ejemplo',
            fechaCompra: Fecha(2026, 12, 1),
            montoTotal: 600000,
            mensualidades: 12,
            via: via,
            pagadasAlCrear: via == ViaMsi.manual ? 0 : 2,
          ),
          hogarId: h,
        ),
      );
    }
    (filas['fin_estados_cuenta'] ??= []).addAll([
      for (final e in [
        EstadoDeCuenta(
          id: 'e1',
          libroId: 'l1',
          deudaId: 'd1',
          fechaCorte: Fecha(2026, 11, 10),
          fechaLimitePago: Fecha(2026, 11, 30),
          saldoAlCorte: 100000,
          pagoMinimo: 10000,
          pagoSinIntereses: 90000,
          registradoEn: hora,
        ),
        EstadoDeCuenta(
          id: 'e2',
          libroId: 'l1',
          deudaId: 'd1',
          fechaCorte: Fecha(2026, 11, 10),
          fechaLimitePago: Fecha(2026, 11, 30),
          saldoAlCorte: 100000,
          pagoMinimo: 10000,
          pagoSinIntereses: 90000,
          limiteDisponible: -12000,
          limiteDisponibleOrigen: OrigenLimiteDisponible.manual,
          rectificaA: 'e1',
          limiteCredito: 5000000,
          via: ViaEstadoCuenta.pdf,
          registradoEn: hora,
        ),
      ])
        filaEstadoDeCuenta(e, hogarId: h),
    ]);
    filas['fin_vinculos_estado_cuenta'] = [
      for (final como in ComoVinculo.values)
        filaVinculoEstadoCuenta(
          // `difiere` solo existe para una compra a meses (`msi_id`).
          como == ComoVinculo.difiere
              ? VinculoEstadoCuenta.deMsi(
                  id: 'v-${como.clave}',
                  libroId: 'l1',
                  deudaId: 'd1',
                  fechaCorte: Fecha(2026, 11, 10),
                  msiId: 'msi1',
                  resultado: ResultadoVinculo.conciliado,
                  como: como,
                  registradoPor: 'p1',
                  registradoEn: hora,
                )
              : VinculoEstadoCuenta(
                  id: 'v-${como.clave}',
                  libroId: 'l1',
                  deudaId: 'd1',
                  fechaCorte: Fecha(2026, 11, 10),
                  movimientoId: 'm1',
                  resultado: ResultadoVinculo.conciliado,
                  como: como,
                  registradoPor: 'p1',
                  registradoEn: hora,
                ),
          hogarId: h,
        ),
    ];
    filas['fin_cortes_conciliados'] = [
      filaCorteConciliado(
        CorteConciliado(
          id: 'k1',
          libroId: 'l1',
          deudaId: 'd1',
          fechaCorte: Fecha(2026, 11, 10),
          via: ViaConciliacion.pdf,
          comparables: 8,
          lineasSinCapturar: 1,
          registradoPor: 'p1',
          registradoEn: hora,
        ),
        hogarId: h,
      ),
    ];

    final problemas = <String>[];
    for (final MapEntry(key: tabla, value: lista) in filas.entries) {
      final permitidas = permisos[tabla];
      if (permitidas == null) {
        problemas.add('$tabla: sin "grant insert" en las migraciones');
        continue;
      }
      expect(lista, isNotEmpty, reason: 'sin filas de prueba para $tabla');
      for (final fila in lista) {
        final demas = fila.keys.toSet().difference(permitidas);
        if (demas.isNotEmpty) problemas.add('$tabla manda $demas');
      }
    }
    expect(problemas, isEmpty);
  });
}
