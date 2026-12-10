/// La puerta de cuadre del estado de cuenta (Fase 8, sección 7, R9).
///
/// Se comparan **enteros en centavos, sin tolerancia**. Un cuadre cuyos datos
/// no se pudieron leer es [EstadoDeCuadre.noEvaluable] y **no cuenta como
/// cumplido**: bloquea igual que uno que no cuadra.
///
/// Notación: `ant` saldo anterior, `pag` pagos, `aju` ajustes, `com` compras,
/// `ret` retiros, `mens` mensualidades, `sub` subtotal, `cms` comisiones,
/// `int` intereses ordinarios, `iva`, `sal` saldo total, `tot` total a pagar,
/// `lim` límite, `disp` límite disponible, `util` saldo utilizado, `rest`
/// saldo restante de compras a meses (B1), `cargos = int + cms + iva`.
///
/// **Fase 1 (aquí):** C1, C2, C3, C7 y C8. C4 (movimientos, F3), C5 y C6
/// (tabla de meses, F2) existen como ids pero no se evalúan hasta su fase:
/// `EstadoCuentaLeido` todavía no trae esos bloques. Punto de extensión: al
/// llegar F2/F3 se agregan los datos al modelo y su rama en
/// [cuadrarEstadoCuenta], sin tocar C1 a C3, C7 y C8.
library;

import 'errores.dart';
import 'estado_cuenta_leido.dart';

enum IdCuadre {
  c1('C1', 'El total a pagar es capital + intereses + comisiones + IVA', true),
  c2('C2', 'El saldo total es capital + comisiones + intereses + IVA', true),
  c3(
    'C3',
    'El subtotal es saldo anterior − pagos − ajustes + compras + retiros + mensualidades',
    true,
  ),
  c4('C4', 'Los movimientos listados suman lo que cambió el saldo', false),
  c5(
    'C5',
    'Las mensualidades de la tabla de meses suman lo del resumen',
    false,
  ),
  c6(
    'C6',
    'Los saldos restantes de la tabla de meses suman lo del límite',
    false,
  ),
  c7(
    'C7',
    'El saldo utilizado es el saldo del periodo + compras a meses por pagar + cargos',
    true,
  ),
  c8('C8', 'El límite disponible es el límite − el saldo utilizado', true);

  /// `C1` … `C8`.
  final String codigo;

  /// El cuadre en palabras, para la vista previa.
  final String descripcion;

  /// Si se evalúa en la Fase 1.
  final bool enFase1;

  const IdCuadre(this.codigo, this.descripcion, this.enFase1);
}

/// Los cuadres de la Fase 1, en orden.
const List<IdCuadre> cuadresDeFase1 = [
  IdCuadre.c1,
  IdCuadre.c2,
  IdCuadre.c3,
  IdCuadre.c7,
  IdCuadre.c8,
];

enum EstadoDeCuadre { cumple, noCumple, noEvaluable }

/// El resultado de un cuadre: las dos cifras comparadas (para decir en la
/// vista previa «qué dos cifras se compararon») y el veredicto.
class CuadreEstadoCuenta {
  final IdCuadre id;
  final EstadoDeCuadre estado;

  /// Lo que el PDF dice (`null` si no se pudo leer).
  final int? impreso;

  /// Lo que sale de sumar los demás datos (`null` si falta alguno).
  final int? calculado;

  const CuadreEstadoCuenta(
    this.id,
    this.estado, {
    this.impreso,
    this.calculado,
  });

  bool get cumple => estado == EstadoDeCuadre.cumple;

  /// El error que bloquea la importación (`null` si cumple).
  ErrorEstadoCuenta? get bloqueo => switch (estado) {
    EstadoDeCuadre.cumple => null,
    EstadoDeCuadre.noCumple => ErrorEstadoCuenta(
      CodigosEstadoCuenta.noCuadra,
      id.codigo,
    ),
    EstadoDeCuadre.noEvaluable => ErrorEstadoCuenta(
      CodigosEstadoCuenta.cuadreNoEvaluable,
      id.codigo,
    ),
  };

  /// Sin cifras (R6).
  @override
  String toString() => 'CuadreEstadoCuenta(${id.codigo}, ${estado.name})';
}

typedef SaldoDelPeriodo = int? Function(EstadoCuentaLeido estado);

int? _subtotal(EstadoCuentaLeido e) => e.subtotal;

/// Lo que depende de la plantilla en los cuadres (sección 7, último párrafo):
/// qué es «el saldo del periodo» de C7. Cada lector lo fija en su ficha.
class FormaDeCuadre {
  final SaldoDelPeriodo saldoDelPeriodo;

  const FormaDeCuadre(this.saldoDelPeriodo);

  /// El saldo del periodo es el **subtotal** de B2 (la forma de la plantilla
  /// ficticia «Banco Ejemplo», sección 10.1).
  const FormaDeCuadre.subtotal() : saldoDelPeriodo = _subtotal;
}

/// Todos los cuadres evaluados de un estado.
class EvaluacionDeCuadres {
  final List<CuadreEstadoCuenta> cuadres;

  EvaluacionDeCuadres(List<CuadreEstadoCuenta> cuadres)
    : cuadres = List.unmodifiable(cuadres);

  bool get cumpleTodos => cuadres.every((c) => c.cumple);

  List<CuadreEstadoCuenta> get fallidos =>
      cuadres.where((c) => c.estado == EstadoDeCuadre.noCumple).toList();

  List<CuadreEstadoCuenta> get noEvaluables =>
      cuadres.where((c) => c.estado == EstadoDeCuadre.noEvaluable).toList();

  CuadreEstadoCuenta? cuadre(IdCuadre id) {
    for (final c in cuadres) {
      if (c.id == id) return c;
    }
    return null;
  }

  /// Un bloqueo por cada cuadre que no cumple o no se pudo evaluar.
  List<ErrorEstadoCuenta> get bloqueos => [for (final c in cuadres) ?c.bloqueo];
}

/// Evalúa los cuadres de [estado]. Por omisión, los de la Fase 1
/// ([cuadresDeFase1]); un id que todavía no tiene datos (C4 a C6) sale
/// [EstadoDeCuadre.noEvaluable].
EvaluacionDeCuadres cuadrarEstadoCuenta(
  EstadoCuentaLeido e, {
  FormaDeCuadre forma = const FormaDeCuadre.subtotal(),
  List<IdCuadre> ids = cuadresDeFase1,
}) {
  final cargos = _suma([e.interesesOrdinarios, e.comisiones, e.iva]);
  CuadreEstadoCuenta comparar(IdCuadre id, int? impreso, int? calculado) =>
      CuadreEstadoCuenta(
        id,
        impreso == null || calculado == null
            ? EstadoDeCuadre.noEvaluable
            : impreso == calculado
            ? EstadoDeCuadre.cumple
            : EstadoDeCuadre.noCumple,
        impreso: impreso,
        calculado: calculado,
      );

  return EvaluacionDeCuadres([
    for (final id in ids)
      switch (id) {
        // C1: tot = sub + int + cms + iva
        IdCuadre.c1 => comparar(id, e.totalAPagar, _suma([e.subtotal, cargos])),
        // C2: sal = sub + cms + int + iva
        IdCuadre.c2 => comparar(id, e.saldoTotal, _suma([e.subtotal, cargos])),
        // C3: sub = ant − pag − aju + com + ret + mens
        IdCuadre.c3 => comparar(
          id,
          e.subtotal,
          _suma([
            e.saldoAnterior,
            _negado(e.pagos),
            _negado(e.ajustes),
            e.compras,
            e.retiros,
            e.mensualidades,
          ]),
        ),
        // C7: util = saldo del periodo + rest + cargos
        IdCuadre.c7 => comparar(
          id,
          e.saldoUtilizado,
          _suma([forma.saldoDelPeriodo(e), e.comprasAMesesSaldo, cargos]),
        ),
        // C8: disp = lim − util (puede ser negativo)
        IdCuadre.c8 => comparar(
          id,
          e.limiteDisponible,
          _suma([e.limiteCredito, _negado(e.saldoUtilizado)]),
        ),
        // F2 y F3: sin datos todavía.
        IdCuadre.c4 ||
        IdCuadre.c5 ||
        IdCuadre.c6 => CuadreEstadoCuenta(id, EstadoDeCuadre.noEvaluable),
      },
  ]);
}

int? _negado(int? v) => v == null ? null : -v;

/// Suma exacta; `null` si falta algún sumando.
int? _suma(List<int?> sumandos) {
  var total = 0;
  for (final s in sumandos) {
    if (s == null) return null;
    total += s;
  }
  return total;
}
