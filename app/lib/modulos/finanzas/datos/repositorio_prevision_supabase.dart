/// Repositorio de los pagos grandes con Supabase (Fase 8, etapa 5; migraciones
/// `20261181` a `20261185`).
///
/// - **Leer:** `fin_gastos_previsibles` y `fin_sobres_prevision` (la RLS deja
///   leer a quien lee el libro). El **saldo apartado** se pide por libro
///   a `fin_prevision_apartados` y **no se guarda**: vive en memoria.
/// - **Escribir:** solo por las RPC `fin_prevision_crear`,
///   `fin_prevision_ajustar`, `fin_prevision_vincular_pago`,
///   `fin_prevision_deshacer_pago` y `fin_prevision_dar_de_baja`, todas
///   idempotentes. Ninguna tabla admite `insert` directo, así que nada pasa por
///   la cola: sin señal se lanza `ErrorFinanzas.conexion`.
library;

import 'dart:async';

import 'package:finanzas_dominio/finanzas_dominio.dart';

import 'filas.dart';
import 'fuente_tablas.dart';
import 'repositorio.dart' show ErrorFinanzas;
import 'repositorio_prevision.dart';

abstract final class TablasPrevision {
  static const gastos = 'fin_gastos_previsibles';
  static const sobres = 'fin_sobres_prevision';

  static const crear = 'fin_prevision_crear';
  static const ajustar = 'fin_prevision_ajustar';
  static const vincularPago = 'fin_prevision_vincular_pago';
  static const deshacerPago = 'fin_prevision_deshacer_pago';
  static const darDeBaja = 'fin_prevision_dar_de_baja';
  static const apartados = 'fin_prevision_apartados';
}

GastoPrevisible gastoPrevisibleDeFila(Map<String, dynamic> f) =>
    GastoPrevisible(
      id: '${f['id']}',
      libroId: '${f['libro_id']}',
      nombre: '${f['nombre']}',
      cuentaGastoId: '${f['cuenta_gasto_id']}',
      categoriaId: texto(f['categoria_id']),
      montoEstimado: entero(f['monto_estimado_centavos']),
      cicloMeses: enteroONulo(f['ciclo_meses']),
      primerVencimiento: fechaReq(f['primer_vencimiento']),
      regla:
          enumONulo(ReglaDiaInhabil.values, f['regla_inhabil']) ??
          ReglaDiaInhabil.siguienteDiaHabil,
      prioridad:
          enumONulo(Prioridad.values, f['prioridad']) ?? Prioridad.necesario,
      protegida: booleano(f['protegida']),
      sobranteA: DestinoDelSobrante.deClave(texto(f['sobrante_a'])),
      bienId: texto(f['bien_id']),
      activo: booleano(f['activo'], true),
    );

SobrePrevision sobrePrevisionDeFila(Map<String, dynamic> f) => SobrePrevision(
  id: '${f['id']}',
  gastoId: '${f['gasto_id']}',
  ciclo: entero(f['ciclo'], 1),
  vencimiento: fechaReq(f['vencimiento']),
  objetivo: entero(f['objetivo_centavos']),
  apartadoInicial: entero(f['apartado_inicial_centavos']),
  cuentaDestinoId: texto(f['cuenta_destino_id']),
  estado: EstadoDelSobre.deClave(texto(f['estado'])),
  pagoMovimientoId: texto(f['pago_movimiento_id']),
  pagadoEl: fechaDe(f['pagado_el']),
);

class RepositorioPrevisionSupabase implements RepositorioPrevision {
  RepositorioPrevisionSupabase({required this.fuente});

  final FuenteTablas fuente;

  DatosPrevision _datos = DatosPrevision.vacio;
  final _cambios = StreamController<DatosPrevision>.broadcast();

  @override
  DatosPrevision get actuales => _datos;

  @override
  Stream<DatosPrevision> get cambios => _cambios.stream;

  void cerrar() => _cambios.close();

  void _publicar(DatosPrevision d) {
    _datos = d;
    if (!_cambios.isClosed) _cambios.add(d);
  }

  @override
  Future<void> cargar() async {
    final gastos = await fuente.leer(TablasPrevision.gastos);
    final sobres = await fuente.leer(TablasPrevision.sobres);
    final lista = [for (final f in sobres) sobrePrevisionDeFila(f)];
    _publicar(
      DatosPrevision(
        gastos: [for (final f in gastos) gastoPrevisibleDeFila(f)],
        sobres: lista,
        apartados: await _pedirApartados(lista, [
          for (final f in gastos) gastoPrevisibleDeFila(f),
        ]),
      ),
    );
  }

  /// El saldo apartado de cada sobre abierto, calculado por el servidor: una
  /// sola llamada por libro (`fin_prevision_apartados`), no una por sobre
  /// (H-R1). Un fallo (sin señal, libro que ya no se ve) deja esos sobres sin
  /// dato y la pantalla los calcula con el dominio: nunca se inventa.
  Future<Map<String, int>> _pedirApartados(
    List<SobrePrevision> sobres,
    List<GastoPrevisible> gastos,
  ) async {
    final abiertos = {
      for (final s in sobres)
        if (s.abierto) s.gastoId,
    };
    final libros = {
      for (final g in gastos)
        if (abiertos.contains(g.id)) g.libroId,
    };
    final r = <String, int>{};
    for (final libro in libros) {
      try {
        final v = await fuente.rpc(TablasPrevision.apartados, {
          'p_libro': libro,
        });
        if (v is List) {
          for (final fila in v) {
            if (fila is! Map) continue;
            final id = fila['sobre_id'];
            if (id is String) r[id] = entero(fila['apartado_centavos']);
          }
        }
      } on ErrorFinanzas catch (e) {
        if (e.sinConexion) rethrow;
      }
    }
    return r;
  }

  Future<void> _refrescar() async {
    try {
      await cargar();
    } on ErrorFinanzas {
      // Lo escrito ya está en el servidor; la próxima carga lo trae.
    }
  }

  @override
  Future<String> crear({
    required String gastoId,
    required String libroId,
    required String nombre,
    required String cuentaGastoId,
    required int monto,
    required Fecha primerVencimiento,
    String? categoriaId,
    int? cicloMeses,
    ReglaDiaInhabil regla = ReglaDiaInhabil.siguienteDiaHabil,
    String? bienId,
    int apartadoInicial = 0,
    String? cuentaDestinoId,
    Prioridad prioridad = Prioridad.necesario,
    bool protegida = false,
  }) async {
    final r = await fuente.rpc(TablasPrevision.crear, {
      'p_id': gastoId,
      'p_libro': libroId,
      'p_nombre': nombre,
      'p_cuenta_gasto': cuentaGastoId,
      'p_monto': monto,
      'p_primer_vencimiento': fechaIso(primerVencimiento),
      'p_categoria': categoriaId,
      'p_ciclo_meses': cicloMeses,
      'p_regla': nombreEnum(regla),
      'p_bien': bienId,
      'p_apartado_inicial': apartadoInicial,
      'p_cuenta_destino': cuentaDestinoId,
      'p_prioridad': nombreEnum(prioridad),
      'p_protegida': protegida,
    });
    await _refrescar();
    return '$r';
  }

  @override
  Future<void> ajustar({
    required String sobreId,
    int? objetivo,
    Fecha? vencimiento,
    AlcanceDelAjuste alcance = AlcanceDelAjuste.soloEste,
  }) async {
    await fuente.rpc(TablasPrevision.ajustar, {
      'p_sobre': sobreId,
      'p_objetivo': objetivo,
      'p_vencimiento': vencimiento == null ? null : fechaIso(vencimiento),
      'p_alcance': alcance.clave,
    });
    await _refrescar();
  }

  @override
  Future<String?> vincularPago({
    required String sobreId,
    required String movimientoId,
  }) async {
    final r = await fuente.rpc(TablasPrevision.vincularPago, {
      'p_sobre': sobreId,
      'p_movimiento': movimientoId,
    });
    await _refrescar();
    return r == null ? null : '$r';
  }

  @override
  Future<void> deshacerPago(String sobreId) async {
    await fuente.rpc(TablasPrevision.deshacerPago, {'p_sobre': sobreId});
    await _refrescar();
  }

  @override
  Future<void> darDeBaja(String gastoId) async {
    await fuente.rpc(TablasPrevision.darDeBaja, {'p_gasto': gastoId});
    await _refrescar();
  }
}
