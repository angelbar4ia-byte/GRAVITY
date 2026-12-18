// Revisión de cierre de «Presupuesto» (docs/revisiones/fase-8-finanzas-presupuesto-cierre.md).
// H-R1 corregido: ya no lleva etiqueta `hallazgo`. Datos inventados.
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/finanzas/datos/fuente_tablas.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_prevision_supabase.dart';

class _Fuente implements FuenteTablas {
  _Fuente(this.nSobres);
  final int nSobres;
  int rpcs = 0;

  @override
  Future<List<Map<String, dynamic>>> leer(
    String tabla, {
    String columnas = '*',
  }) async {
    if (tabla == TablasPrevision.gastos) {
      return [for (var i = 0; i < nSobres; i++) _gasto(i)];
    }
    return [for (var i = 0; i < nSobres; i++) _sobre(i)];
  }

  Map<String, dynamic> _gasto(int i) => {
    'id': 'g$i',
    'libro_id': 'l',
    'nombre': 'Gasto $i',
    'cuenta_gasto_id': 'c',
    'monto_estimado_centavos': 1000,
    'ciclo_meses': 12,
    'primer_vencimiento': '2027-03-01',
    'regla_inhabil': 'siguiente_dia_habil',
    'prioridad': 'necesario',
    'protegida': false,
    'sobrante_a': 'siguiente_ciclo',
    'activo': true,
  };
  Map<String, dynamic> _sobre(int i) => {
    'id': 's$i',
    'gasto_id': 'g$i',
    'ciclo': 1,
    'vencimiento': '2027-03-01',
    'objetivo_centavos': 1000,
    'apartado_inicial_centavos': 0,
    'estado': 'apartando',
  };

  @override
  Future<Object?> rpc(String funcion, Map<String, Object?> parametros) async {
    rpcs++;
    return [
      for (var i = 0; i < nSobres; i++)
        {'sobre_id': 's$i', 'apartado_centavos': 100 + i},
    ];
  }

  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError();
}

void main() {
  test('hallazgo H-R1: cargar los pagos grandes no hace una llamada al servidor por sobre', () async {
    final f = _Fuente(40);
    final repo = RepositorioPrevisionSupabase(fuente: f);
    await repo.cargar();
    expect(
      f.rpcs,
      lessThanOrEqualTo(1),
      reason: '40 sobres abiertos = ${f.rpcs} RPC en serie en cada recarga',
    );
    expect(repo.actuales.apartados['s0'], 100);
    expect(repo.actuales.apartados['s39'], 139);
  });
}
