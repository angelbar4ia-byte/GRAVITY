/// Errores del lector de estados de cuenta en PDF (Fase 8, R6).
///
/// **Cero texto en errores:** un error es un código corto de esta lista y,
/// a lo más, un `detalle` que es también un token fijo (un id de cuadre como
/// `C2`, el nombre de un campo de la lista blanca). Nunca lleva texto del PDF
/// ni importes. El mensaje en español es fijo por código.
library;

/// Códigos fijos de error y de problema de lectura.
abstract final class CodigosEstadoCuenta {
  static const plantillaNoReconocida = 'plantilla_no_reconocida';
  static const sinTexto = 'sin_texto';
  static const noCuadra = 'no_cuadra';
  static const cuadreNoEvaluable = 'cuadre_no_evaluable';
  static const formaInvalida = 'forma_invalida';
  static const campoNoEncontrado = 'campo_no_encontrado';
  static const importeInvalido = 'importe_invalido';
  static const fechaInvalida = 'fecha_invalida';
  static const fechaFueraDePeriodo = 'fecha_fuera_de_periodo';
  static const porcentajeInvalido = 'porcentaje_invalido';
  static const valorInvalido = 'valor_invalido';
  static const variasCuentas = 'varias_cuentas';
  static const monedaNoAdmitida = 'moneda_no_admitida';
  static const demasiadasPaginas = 'demasiadas_paginas';
  static const textoDemasiadoGrande = 'texto_demasiado_grande';
  static const textoInvalido = 'texto_invalido';
}

const Map<String, String> _mensajes = {
  CodigosEstadoCuenta.plantillaNoReconocida:
      'No reconozco este formato de estado de cuenta.',
  CodigosEstadoCuenta.sinTexto:
      'Este PDF parece una imagen, no trae texto.',
  CodigosEstadoCuenta.noCuadra:
      'Las cifras de este PDF no cuadran entre sí.',
  CodigosEstadoCuenta.cuadreNoEvaluable:
      'Falta un dato para comprobar que las cifras cuadran.',
  CodigosEstadoCuenta.formaInvalida:
      'Un dato del estado de cuenta no tiene la forma esperada.',
  CodigosEstadoCuenta.campoNoEncontrado:
      'No encontré un dato en el lugar donde debería estar.',
  CodigosEstadoCuenta.importeInvalido: 'Un importe no tiene un formato válido.',
  CodigosEstadoCuenta.fechaInvalida: 'Una fecha no tiene un formato válido.',
  CodigosEstadoCuenta.fechaFueraDePeriodo:
      'Una fecha cae fuera del periodo del estado de cuenta.',
  CodigosEstadoCuenta.porcentajeInvalido:
      'Un porcentaje no tiene un formato válido.',
  CodigosEstadoCuenta.valorInvalido: 'Un dato no tiene un formato válido.',
  CodigosEstadoCuenta.variasCuentas:
      'Este PDF trae más de una cuenta y solo se importa una por archivo.',
  CodigosEstadoCuenta.monedaNoAdmitida:
      'Este estado de cuenta no está en pesos mexicanos.',
  CodigosEstadoCuenta.demasiadasPaginas: 'Este PDF tiene demasiadas páginas.',
  CodigosEstadoCuenta.textoDemasiadoGrande:
      'Este PDF trae demasiado texto para leerlo.',
  CodigosEstadoCuenta.textoInvalido: 'El texto extraído del PDF no es válido.',
};

/// Un error del lector: código fijo más, si hace falta, un token fijo de
/// detalle (`C2`, `total_a_pagar`). Se compara por valor.
class ErrorEstadoCuenta implements Exception {
  final String codigo;
  final String? detalle;

  const ErrorEstadoCuenta(this.codigo, [this.detalle]);

  /// `codigo` o `codigo:detalle` (por ejemplo `no_cuadra:C2`).
  String get codigoCompleto => detalle == null ? codigo : '$codigo:$detalle';

  /// Mensaje fijo en español para la persona (sin datos del PDF).
  String get mensaje =>
      _mensajes[codigo] ?? 'No pude leer este estado de cuenta.';

  @override
  bool operator ==(Object other) =>
      other is ErrorEstadoCuenta &&
      other.codigo == codigo &&
      other.detalle == detalle;

  @override
  int get hashCode => Object.hash(codigo, detalle);

  @override
  String toString() => 'ErrorEstadoCuenta($codigoCompleto)';
}
