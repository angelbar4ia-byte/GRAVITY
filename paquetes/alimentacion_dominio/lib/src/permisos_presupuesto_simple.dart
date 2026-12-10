/// Quién puede qué en el presupuesto de comida simple. Espejo de lo que el
/// servidor debe aplicar (`ali_puede7`, RLS): sirve para ocultar lo que no
/// corresponde y para las pruebas; la verdad está en el servidor (D5).
///
/// Referencias: D5 (roles), D14 (tablet pública), D23, D28 (Casa solo ve el
/// menú del día de Papá y el plan familiar) y D32 (con el módulo de Papá y
/// Cuidados desconectado, el familiar no ve Alimentación).
library;

import 'presupuesto_simple.dart';

/// Cuenta de Alimentación de quien consulta (misma idea que `ali_cuenta_de`).
enum CuentaAlimentacion {
  dueno,

  /// Coadministrador sin la marca de cuenta maestra.
  pareja,

  /// Coadministrador con la marca de cuenta maestra (solo lectura, D19).
  maestra,
  familiar,
  cuidador,

  /// Cuenta de la tablet pública («Hogar»).
  casa,
}

class PermisosPresupuestoSimple {
  const PermisosPresupuestoSimple(this.cuenta, {this.papaConectado = false});

  final CuentaAlimentacion cuenta;

  /// Valor de `modoPapaConectadoProvider`. Apagado (el de la app real hoy), el
  /// familiar no tiene Alimentación.
  final bool papaConectado;

  bool get _llevaLaLista =>
      cuenta == CuentaAlimentacion.dueno || cuenta == CuentaAlimentacion.pareja;

  bool get _familiarConAcceso =>
      cuenta == CuentaAlimentacion.familiar && papaConectado;

  /// Ve la lista (nombres, cantidades y precios).
  bool get puedeVerLista =>
      _llevaLaLista ||
      cuenta == CuentaAlimentacion.maestra ||
      _familiarConAcceso;

  /// Ve el monto semanal, lo gastado y lo que queda en cifras.
  bool get puedeVerCifras =>
      _llevaLaLista || cuenta == CuentaAlimentacion.maestra;

  /// Ve la lista pero del presupuesto solo el indicador, sin cifras
  /// (el familiar).
  bool get veSoloIndicador => puedeVerLista && !puedeVerCifras;

  bool get puedeFijarMonto => _llevaLaLista;

  /// Ve el monto y el resumen **de una persona** ([personaId]): la cuenta
  /// maestra, de cualquiera (solo lectura, D19); dueño y pareja, solo el
  /// propio ([quien]). El familiar, la cuidadora y Casa, nunca: el familiar
  /// pregunta solo por el hogar y sin cifras.
  bool puedeVerMontoDePersona(String personaId, String quien) =>
      cuenta == CuentaAlimentacion.maestra ||
      (_llevaLaLista && personaId.isNotEmpty && personaId == quien);

  /// Fija o quita el monto **propio**: solo dueño y pareja, y solo el suyo
  /// (el servidor: «el monto de una persona solo lo fija ella»).
  bool puedeFijarMontoDePersona(String personaId, String quien) =>
      _llevaLaLista && personaId.isNotEmpty && personaId == quien;

  /// Elige o cambia el libro de la casa donde se registra la compra
  /// (`ali_ajustes.libro_casa_id`): el dueño y la pareja, en cualquier momento,
  /// con `ali_fijar_libro_casa` (migración `20261174`; la escritura directa de
  /// la tabla sigue siendo solo del dueño). Los demás, y la cuenta maestra
  /// (solo lectura), reciben `42501`.
  bool get puedeElegirLibroDeLaCasa => _llevaLaLista;

  bool get puedeAgregar => _llevaLaLista || _familiarConAcceso;

  /// Marca un producto como comprado (y lo regresa a pendiente).
  bool get puedeMarcarComprado => _llevaLaLista;

  bool get puedeRegresarComprado => _llevaLaLista;

  /// Edita un producto: dueño y pareja cualquier pendiente; el familiar solo
  /// los pendientes que él agregó. Un comprado no se edita.
  bool puedeEditar(ItemLista item, String personaId) =>
      !item.comprado &&
      (_llevaLaLista ||
          (_familiarConAcceso && item.agregadoPorId == personaId));

  /// Borra un pendiente: misma regla que [puedeEditar].
  bool puedeBorrar(ItemLista item, String personaId) =>
      puedeEditar(item, personaId);

  /// Ve el aviso «pasa del monto» en cifras al agregar: solo quien ve cifras.
  /// El familiar ve el indicador, no el monto que sobra.
  bool get puedeVerAvisoConCifras => puedeVerCifras;

  /// Ve algo del presupuesto en la tablet pública en modo Casa: nunca.
  static const bool veEnModoCasa = false;
}
