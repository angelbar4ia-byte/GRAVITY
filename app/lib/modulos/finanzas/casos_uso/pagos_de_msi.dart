/// Los pagos y ajustes **vivos** de una compra a meses (MSI): lo que impide
/// darla de baja (`fin_msi_dar_de_baja`, migración 20261167). Es el mismo
/// criterio del servidor: un movimiento de la cuenta del MSI que no es la
/// apertura ni una anulación y que no tiene contraasiento.
///
/// Sirve para decirle a la persona **cuáles** pagos debe anular primero (cada
/// uno con su contraasiento y su motivo) y llevarla directo a ellos. La baja
/// nunca anula pagos por su cuenta (decisión del dueño, 10/dic/2026).
library;

import 'package:finanzas_dominio/finanzas_dominio.dart'
    show DatosFinanzas, Movimiento, Msi, TipoMovimiento;

/// Los movimientos vivos de la cuenta de [msi], del más reciente al más
/// antiguo. Vacío si no hay nada que anular antes de la baja.
List<Movimiento> pagosVivosDeMsi(DatosFinanzas datos, Msi msi) {
  final vista = datos.vista(msi.libroId);
  final vivos = <Movimiento>[
    for (final m in datos.movimientos)
      if ((m.cuentaOrigenId == msi.cuentaPasivoId ||
              m.cuentaDestinoId == msi.cuentaPasivoId) &&
          m.tipo != TipoMovimiento.apertura &&
          m.tipo != TipoMovimiento.anulacion &&
          vista.contraasientoDe(m.id) == null)
        m,
  ];
  vivos.sort((a, b) {
    final f = b.fecha.compareTo(a.fecha);
    return f != 0 ? f : b.registradoEn.compareTo(a.registradoEn);
  });
  return vivos;
}
