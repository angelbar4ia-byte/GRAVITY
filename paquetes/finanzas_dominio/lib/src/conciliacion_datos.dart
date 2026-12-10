/// Datos guardados de la conciliación del libro con el estado de cuenta
/// (`docs/specs/fase-8-finanzas-conciliacion-estado-cuenta.md`, sección 5.1).
///
/// Todo es **solo agregar**. No hay columnas para descripciones, comercios,
/// importes de la línea, números de fila, texto ni nombre de archivo (R19 del
/// lector): el importe y la fecha ya están en el movimiento del libro, y lo
/// que el estado de cuenta dice **nunca** se guarda (D3, D6).
library;

import 'fecha.dart';

/// Qué pasó con un movimiento frente a un corte (`fin_vinculos_estado_cuenta
/// .resultado`).
enum ResultadoVinculo {
  /// Salió en el estado de cuenta (o se da por salido).
  conciliado('conciliado'),

  /// Todavía no tiene por qué salir.
  enEspera('en_espera'),

  /// Debía salir y no salió: es lo único que alerta.
  fuera('fuera'),

  /// La persona lo cerró (ya apareció, error mío, revisado).
  resuelto('resuelto');

  const ResultadoVinculo(this.clave);
  final String clave;

  static ResultadoVinculo? deClave(Object? clave) {
    for (final r in values) {
      if (r.clave == clave) return r;
    }
    return null;
  }
}

/// Cómo se llegó al resultado (`fin_vinculos_estado_cuenta.como`).
enum ComoVinculo {
  exacto('exacto'),
  tolerancia('tolerancia'),
  debil('debil'),
  manual('manual'),
  desdeEstadoCuenta('desde_estado_cuenta'),
  marcadoPorPersona('marcado_por_persona'),
  yaAparecio('ya_aparecio'),
  errorAnulado('error_anulado'),
  revisadoOk('revisado_ok'),

  /// El emparejamiento automático no encontró pareja (solo con las líneas del
  /// lector de PDF, E4). **Propuesta**: no está en la lista cerrada de la
  /// sección 5.1 de la especificación; backend debe aceptarla.
  sinPareja('sin_pareja'),

  /// Una compra a meses (MSI) que sale en el estado de cuenta con **otro saldo
  /// restante** (P-C13, aprobada el 10/dic/2026; migración 20261165). Solo vale
  /// con `resultado = conciliado` y un vínculo de MSI: nunca es un error y nunca
  /// avisa al teléfono; se ve en «Revisar».
  difiere('difiere');

  const ComoVinculo(this.clave);
  final String clave;

  static ComoVinculo? deClave(Object? clave) {
    for (final c in values) {
      if (c.clave == clave) return c;
    }
    return null;
  }
}

/// Tope de la nota de un vínculo (`revisado_ok`, `error_anulado`).
const int notaVinculoMaxima = 120;

/// Un vínculo: qué pasó con un movimiento (o con una compra a meses, MSI)
/// frente a un corte. El **vigente** de un objeto frente a un corte es el más
/// reciente (`registradoEn`, luego `id`).
///
/// **Movimiento o MSI (exactamente uno):** [movimientoId] guarda el id del
/// objeto vinculado, que es un movimiento del libro o, si [esDeMsi], una compra
/// a meses (`fin_msi.id`). Los ids son UUID, así que nunca chocan y toda la
/// lógica que agrupa por id sirve igual para los dos. En el servidor son dos
/// columnas excluyentes (`movimiento_id` y `msi_id`, migración 20261165); la
/// fila de la app escribe solo la que corresponde. [ComoVinculo.difiere] solo
/// vale con un MSI y `resultado = conciliado`.
class VinculoEstadoCuenta {
  final String id;
  final String libroId;
  final String deudaId;

  /// El corte (no el id del registro del estado): una rectificación del estado
  /// no deja vínculos huérfanos.
  final Fecha fechaCorte;
  final String movimientoId;
  final ResultadoVinculo resultado;
  final ComoVinculo como;

  /// Solo con `revisado_ok` o `error_anulado`; hasta [notaVinculoMaxima]
  /// caracteres. No se manda a ningún aviso.
  final String? nota;
  final String registradoPor;
  final DateTime registradoEn;

  /// `true` si el vínculo es de una compra a meses ([movimientoId] es entonces
  /// el `fin_msi.id`).
  final bool esDeMsi;

  const VinculoEstadoCuenta({
    required this.id,
    required this.libroId,
    required this.deudaId,
    required this.fechaCorte,
    required this.movimientoId,
    required this.resultado,
    required this.como,
    this.nota,
    required this.registradoPor,
    required this.registradoEn,
    this.esDeMsi = false,
  }) : assert(
         como != ComoVinculo.difiere ||
             (esDeMsi && resultado == ResultadoVinculo.conciliado),
         'difiere solo vale con un MSI conciliado',
       );

  /// Un vínculo de una compra a meses (MSI): [msiId] va en `msi_id`.
  const VinculoEstadoCuenta.deMsi({
    required this.id,
    required this.libroId,
    required this.deudaId,
    required this.fechaCorte,
    required String msiId,
    required this.resultado,
    required this.como,
    this.nota,
    required this.registradoPor,
    required this.registradoEn,
  }) : movimientoId = msiId,
       esDeMsi = true,
       assert(
         como != ComoVinculo.difiere || resultado == ResultadoVinculo.conciliado,
         'difiere solo vale con un MSI conciliado',
       );

  /// El `fin_msi.id` si el vínculo es de una compra a meses.
  String? get msiId => esDeMsi ? movimientoId : null;

  /// `true` si [this] es más reciente que [otro].
  bool masRecienteQue(VinculoEstadoCuenta otro) {
    final r = registradoEn.compareTo(otro.registradoEn);
    return r != 0 ? r > 0 : id.compareTo(otro.id) > 0;
  }
}

/// De dónde vino la conciliación de un corte.
enum ViaConciliacion {
  /// La lista manual («Todo lo demás sí sale»).
  manual('manual'),

  /// Las líneas del lector de PDF (F3 del lector, E4).
  pdf('pdf');

  const ViaConciliacion(this.clave);
  final String clave;

  static ViaConciliacion deClave(Object? clave) =>
      clave == 'pdf' ? pdf : manual;
}

/// El resumen **sin cifras** de una conciliación de un corte
/// (`fin_cortes_conciliados`, **propuesta para backend**, solo agregar): cuándo
/// se concilió, cuántos movimientos se compararon y cuántas líneas del estado
/// no estaban capturadas. Lo necesita el servidor para (a) saber desde cuándo
/// corre la ventana del aviso, (b) la regla de «no parece confiable» y (c) el
/// aviso de la línea que el banco cobró y no está capturada (P-C3: las líneas
/// no se guardan, solo cuántas faltan). El vigente de un corte es el más
/// reciente.
class CorteConciliado {
  final String id;
  final String libroId;
  final String deudaId;
  final Fecha fechaCorte;
  final ViaConciliacion via;

  /// Movimientos comparados en esta conciliación.
  final int comparables;

  /// Líneas del estado que no estaban en el libro y siguen sin capturar.
  final int lineasSinCapturar;
  final String registradoPor;
  final DateTime registradoEn;

  const CorteConciliado({
    required this.id,
    required this.libroId,
    required this.deudaId,
    required this.fechaCorte,
    this.via = ViaConciliacion.manual,
    required this.comparables,
    this.lineasSinCapturar = 0,
    required this.registradoPor,
    required this.registradoEn,
  });

  bool masRecienteQue(CorteConciliado otro) {
    final r = registradoEn.compareTo(otro.registradoEn);
    return r != 0 ? r > 0 : id.compareTo(otro.id) > 0;
  }
}
