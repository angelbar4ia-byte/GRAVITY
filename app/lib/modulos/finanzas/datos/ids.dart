/// Ids **estables** (UUID v5) de Finanzas.
///
/// Lo que se guarda en el servidor lleva el id del dispositivo. Cuando una
/// acción se puede repetir (reintentar sin señal, tocar dos veces, volver a
/// importar), el id sale de una clave que describe **qué** es, no de cuándo
/// se hizo: así el reintento llega con el mismo id y el servidor lo ignora
/// (`ON CONFLICT (id) DO NOTHING`, idempotencia de la cola) en lugar de chocar
/// con un único (`anula_a`, `(hogar_id, padre_id, nombre)`,
/// `(semana_id, origen, origen_id)`…) y quedar en "requiere atención".
library;

import 'package:finanzas_dominio/finanzas_dominio.dart'
    show DestinoLinea, LineaDispersion, normalizarNombre;
import 'package:uuid/uuid.dart';

/// Espacio de nombres de los ids estables de Finanzas.
const _espacio = 'gravity:finanzas:';

/// UUID v5 de [clave] (siempre el mismo para la misma clave).
String idEstable(String clave) =>
    const Uuid().v5(Namespace.url.value, '$_espacio$clave');

/// Claves de los ids estables. Cada una nombra lo que identifica.
abstract final class ClavesId {
  /// El movimiento de Finanzas que nace de confirmar un gasto de cuidado
  /// (`cui_gastos.id`): confirmar dos veces o desde dos equipos da el mismo id.
  static String gastoCuidado(String gastoId) => 'gasto-cuidado:$gastoId';

  /// La anulación de un movimiento: hay a lo más una (índice único en
  /// `anula_a`), así que "Deshacer" o "Anular" repetidos dan el mismo id.
  static String anulacion(String movimientoId) => 'anulacion:$movimientoId';

  /// Una categoría o cuenta de gasto importada de la plantilla (la clave del
  /// importador ya dice su ruta en el árbol).
  static String importacion(String hogarId, String clave) => '$hogarId:$clave';

  /// La cuenta de gasto de una categoría principal creada a mano (único
  /// `(hogar_id, libro_id, nombre)` con `libro_id` nulo).
  static String cuentaDeGasto(String hogarId, String nombre) =>
      '$hogarId:cuenta-gasto:${normalizarNombre(nombre)}';

  /// Una cuenta de un libro por su tipo y su nombre (único
  /// `(hogar_id, libro_id, nombre)`).
  static String cuentaDeLibro(String libroId, String tipo, String nombre) =>
      'cuenta:$libroId:$tipo:${normalizarNombre(nombre)}';

  /// La semana activada de un libro (único `(libro_id, semana_inicio)`).
  static String semana(String libroId, String lunes) =>
      'semana:$libroId:$lunes';

  /// El cierre de una semana en su versión (único `(semana_id, version)`).
  static String cierre(String semanaId, int version) =>
      'cierre:$semanaId:v$version';

  /// Un renglón de partida de un cierre (único `(cierre_id, partida_id)`).
  static String cierrePartida(String cierreId, String partidaId) =>
      'cierre-partida:$cierreId:$partidaId';

  /// Un renglón de abono de un cierre (único `(cierre_id, deuda_id)`).
  static String cierreAbono(String cierreId, String deudaId) =>
      'cierre-abono:$cierreId:$deudaId';

  /// Un movimiento del remanente que se aplicó al cerrar (uno por deuda y
  /// uno de ahorro por cierre).
  static String remanente(String cierreId, String destino) =>
      'remanente:$cierreId:$destino';

  /// Una ocurrencia (único `(libro_id, origen, origen_id, fecha_programada)`).
  static String ocurrencia(
    String libroId,
    String origen,
    String origenId,
    String fechaProgramada,
  ) => 'ocurrencia:$libroId:$origen:$origenId:$fechaProgramada';

  /// Una fila de la ficha de deudas por su hoja y su ID (reimportar no
  /// duplica).
  static String ficha(String libroId, String hoja, String idFicha) =>
      'ficha:$libroId:$hoja:${idFicha.trim().toLowerCase()}';

  /// El contraasiento con que se da de baja una compra a meses (MSI). Una baja
  /// por MSI: repetir la llamada (doble clic, reintento sin señal) manda el
  /// mismo id y el servidor responde «ya estaba» en lugar de duplicar.
  static String msiBaja(String msiId) => 'msi-baja:$msiId';

  /// El movimiento de una aportación de ahorro (reintentar no duplica).
  static String aportacion(String bolsaId, String semanaId) =>
      'aportacion:$bolsaId:$semanaId';

  /// La aportación propuesta de una bolsa en una semana (único
  /// `(semana_id, bolsa_id)`).
  static String aportacionFila(String bolsaId, String semanaId) =>
      'aportacion-fila:$bolsaId:$semanaId';

  /// Un registro del estado de cuenta que **rectifica** el límite disponible
  /// (spec de conciliación, 3.2): el corte, el registro que rectifica y el valor
  /// nuevo. Repetir el clic desde el mismo vigente da el mismo id (no hace nada);
  /// otro valor es otra corrección; volver a un valor anterior pasa por otro
  /// registro vigente y por eso tiene otro id.
  static String estadoCuentaRectificado(
    String deudaId,
    String fechaCorte,
    String rectificaA,
    int limiteDisponible,
  ) =>
      'estado-cuenta:$deudaId:$fechaCorte:rectifica:$rectificaA:lde:$limiteDisponible';

  /// Un vínculo del libro con un corte (solo agregar): el movimiento, el corte,
  /// el resultado, cómo se llegó a él y el vínculo vigente que sustituye. El
  /// mismo cambio da el mismo id (reenviar o reimportar no duplica, caso 21 de la
  /// spec); un cambio de opinión posterior parte de otro vínculo y da otro id.
  static String vinculoEstadoCuenta(
    String deudaId,
    String fechaCorte,
    String movimientoId,
    String resultado,
    String como,
    String? previoId,
  ) =>
      'vinculo-ec:$deudaId:$fechaCorte:$movimientoId:$resultado:$como:'
      '${previoId ?? 'inicio'}';

  /// El resumen sin cifras de una conciliación de un corte: la conciliación
  /// vigente que sustituye, de dónde vino y qué contó.
  static String corteConciliado(
    String deudaId,
    String fechaCorte,
    String via,
    int comparables,
    int lineasSinCapturar,
    String? previoId,
  ) =>
      'corte-conciliado:$deudaId:$fechaCorte:$via:$comparables:'
      '$lineasSinCapturar:${previoId ?? 'inicio'}';

  /// El pago grande que nace de convertir una reserva (una conversión por
  /// reserva: repetir el toque o reintentar sin señal no crea otro gasto).
  static String previsionDeReserva(String reservaId) =>
      'prevision-de-reserva:$reservaId';

  /// El sobre de Imprevistos de un libro (uno solo activo por libro).
  static String imprevistos(String libroId) => 'imprevistos:$libroId';

  /// Un día inhábil del hogar (único `(hogar_id, fecha)`).
  static String diaInhabil(String hogarId, String fecha) =>
      '$hogarId:dia-inhabil:$fecha';

  /// Un libro compartido por su nombre: crearlo dos veces no duplica.
  static String libroCompartido(String hogarId, String nombre) =>
      '$hogarId:libro-compartido:${normalizarNombre(nombre)}';

  /// El libro representado de una persona por su nombre.
  static String libroRepresentado(String hogarId, String nombreTitular) =>
      '$hogarId:libro-representado:${normalizarNombre(nombreTitular)}';

  /// Una persona en un libro con su papel (único vigente
  /// `(libro_id, persona_id)`).
  static String miembro(String libroId, String personaId, String papel) =>
      'miembro:$libroId:$personaId:$papel';

  /// Un reparto de ingreso: el movimiento y el número de intento (un reparto
  /// deshecho se anula y el siguiente tiene otro número).
  static String dispersion(String movimientoId, int intento) =>
      'dispersion:$movimientoId:$intento';

  /// El movimiento que crea un renglón del reparto (abono extra por deuda o
  /// ahorro): repetir Aceptar no duplica.
  static String dispersionMovimiento(String dispersionId, String destino) =>
      'dispersion-mov:$dispersionId:$destino';

  /// El reparto nuevo de un cambio (P5): el ingreso, la versión que sustituye
  /// y una firma de lo que la persona edita. Reintentar **el mismo cambio**
  /// (por ejemplo, tras perder la señal) da el mismo id y el servidor no lo
  /// repite; **otro** cambio del mismo reparto (otro dispositivo, otros montos)
  /// da otro id y choca con el control de versión en vez de pisarlo.
  static String cambioDispersion(
    String movimientoId,
    int versionNueva,
    String personaId,
    String firma,
  ) => 'dispersion-cambio:$movimientoId:$versionNueva:$personaId:$firma';

  /// Los asientos de corregir el tipo de un ingreso (anulación, ingreso nuevo
  /// y el grupo que los une): repetir la corrección no duplica.
  static String correccionIngreso(String movimientoId, String parte) =>
      'correccion-ingreso:$movimientoId:$parte';
}

/// Con qué clave se arma el id del movimiento que crea un renglón del reparto
/// (`ClavesId.dispersionMovimiento`): el ahorro es uno por reparto y el abono
/// extra uno por deuda. El servicio y el repositorio de Supabase usan la misma,
/// así el id que viaja a `fin_confirmar_dispersion` es el que el servicio
/// validó.
String claveDeLineaDispersion(LineaDispersion l) =>
    l.destino == DestinoLinea.ahorro ? 'ahorro' : 'extra:${l.referenciaId}';
