/// Ids estables (UUID v5) del lector de estados de cuenta en PDF (Fase 8, R11).
///
/// Reimportar el mismo corte con los mismos valores da el mismo id: el servidor
/// no hace nada (`ON CONFLICT (id) DO NOTHING`) y la pantalla dice «Este corte
/// ya estaba guardado». El mismo corte con valores distintos da otro id: es una
/// **corrección** que entra como el registro más reciente (regla 12 de la
/// Fase 2).
///
/// **Propuesta al arquitecto:** estas claves viven aquí porque el encargo limita
/// los archivos que toca el agente a su carpeta; la especificación (R11) pide
/// agregarlas a `ClavesId` (`datos/ids.dart`) con su prueba de formato. Moverlas
/// es cortar y pegar: las cadenas no cambian.
library;

import 'package:crypto/crypto.dart' show sha256;

import '../datos/ids.dart' show idEstable;

abstract final class ClavesIdPdf {
  /// Resumen (SHA-256 en hexadecimal) de los **campos aceptados**
  /// (`EstadoCuentaLeido.huellaCanonica`): no es del PDF ni de su texto (R4).
  static String huella(String canonico) =>
      sha256.convert(canonico.codeUnits).toString();

  /// El estado de cuenta leído de un PDF:
  /// `estado-cuenta:<deudaId>:<fechaCorte>:<huella>`.
  static String estadoCuenta(String deudaId, String fechaCorte, String huella) =>
      'estado-cuenta:$deudaId:$fechaCorte:$huella';

  /// Un cargo del banco (intereses, comisiones o IVA) que nace de un estado de
  /// cuenta: derivado del id del estado y del concepto.
  static String cargoDelBanco(String estadoCuentaId, String concepto) =>
      'estado-cuenta-cargo:$estadoCuentaId:$concepto';
}

/// UUID v5 del estado de cuenta de [deudaId] con ese corte y esa huella.
String idDeEstadoCuentaPdf({
  required String deudaId,
  required String fechaCorte,
  required String huellaCanonica,
}) => idEstable(
  ClavesIdPdf.estadoCuenta(
    deudaId,
    fechaCorte,
    ClavesIdPdf.huella(huellaCanonica),
  ),
);

/// UUID v5 de un cargo del banco de ese estado de cuenta.
String idDeCargoDelBanco(String estadoCuentaId, String concepto) =>
    idEstable(ClavesIdPdf.cargoDelBanco(estadoCuentaId, concepto));
