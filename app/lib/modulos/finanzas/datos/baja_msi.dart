/// Mensajes de «Dar de baja el MSI» (P-C12, migración 20261167): lo que dice la
/// app cuando el servidor rechaza la baja. **Nunca** muestra el código ni el
/// texto del servidor.
///
/// El servidor responde:
/// - `42501`: no administra el libro de ese MSI (o el MSI no existe: el mismo
///   error, sin oráculo);
/// - `23514`: el motivo no tiene 3 caracteres visibles, o el guardián de
///   `fin_msi` (desactivar sin contraasiento, reactivar una baja);
/// - `22023`: el MSI tiene **pagos o ajustes vivos** («anúlalos primero»), el
///   motivo pasa de 200 caracteres o falta el id del contraasiento;
/// - `55000`: el libro está archivado;
/// - `23505`: ese id de contraasiento ya es de otro movimiento.
library;

/// Motivo mínimo y máximo (caracteres) de la baja.
const int motivoBajaMsiMinimo = 3;
const int motivoBajaMsiMaximo = 200;

/// Mientras el dueño no decida otra cosa (10/dic/2026): la baja con pagos vivos
/// **se rechaza** hasta anular los pagos; la baja nunca anula pagos por su cuenta.
const String mensajeBajaMsiConPagos =
    'Esta compra a meses tiene pagos o ajustes registrados. Primero anula los '
    'pagos del MSI y vuelve a darla de baja.';

const String mensajeBajaMsiSinPermiso =
    'No puedes dar de baja compras a meses de este libro. Solo quien '
    'administra el libro puede hacerlo.';

const String mensajeBajaMsiMotivo =
    'Escribe un motivo de 3 a 200 caracteres.';

const String mensajeBajaMsiArchivado =
    'El libro está archivado: no admite cambios nuevos.';

const String mensajeBajaMsiIdRepetido =
    'Esa baja ya se usó para otra cosa. Cierra la ventana, ábrela de nuevo e '
    'inténtalo otra vez.';

const String mensajeBajaMsiGenerico =
    'No se pudo dar de baja la compra a meses. Inténtalo de nuevo; si sigue '
    'igual, revisa que no tenga pagos sin anular.';

const String mensajeBajaMsiGuardian =
    'Una compra a meses se da de baja con su motivo desde «Dar de baja el MSI»; '
    'no se puede desactivar ni reactivar de otra forma.';

/// El mensaje en español para el rechazo [codigo] del servidor ([mensaje] es su
/// texto, solo para distinguir los casos de un mismo código; no se muestra).
String mensajeDeBajaDeMsi(String? codigo, String? mensaje) {
  final texto = (mensaje ?? '').toLowerCase();
  switch (codigo) {
    case '42501':
      return mensajeBajaMsiSinPermiso;
    case '23514':
      if (texto.contains('motivo')) return mensajeBajaMsiMotivo;
      if (texto.contains('dar de baja') || texto.contains('reactiva')) {
        return mensajeBajaMsiGuardian;
      }
      return mensajeBajaMsiGenerico;
    case '22023':
      if (texto.contains('anúlalos') ||
          texto.contains('anulalos') ||
          texto.contains('movimientos')) {
        return mensajeBajaMsiConPagos;
      }
      if (texto.contains('motivo')) return mensajeBajaMsiMotivo;
      return mensajeBajaMsiGenerico;
    case '55000':
      return mensajeBajaMsiArchivado;
    case '23505':
      return mensajeBajaMsiIdRepetido;
    default:
      return mensajeBajaMsiGenerico;
  }
}
