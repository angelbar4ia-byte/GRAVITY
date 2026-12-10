/// Lo que la cola sabe de las banderas del **hogar** (no son de un módulo):
/// por ahora, la bandera «Papá conectado» (`hogar_conexion_papa`, migración
/// `20261164000000`, D32 y D36).
///
/// - **Una fila por hogar** (llave `hogar_id`, sin `id`); sin fila = desconectado.
/// - **Solo la dueña o el dueño del hogar escribe** (RLS y privilegio por
///   columna: `INSERT (hogar_id, conectado)` y `UPDATE (conectado)`); no hay
///   `DELETE`. Lo demás (`cambiado_por`, `cambiado_en`) lo pone el servidor.
/// - **Sube por la cola** con el tipo [TipoColaHogar.conexionPapa]: sin señal se
///   queda en el equipo y nada se pierde. El enviador la fija con
///   «actualizar y, si no existe, crear» (no con un `upsert` de PostgREST, que
///   intentaría actualizar también `hogar_id` y no tiene permiso de columna).
/// - **Nivel 0:** solo depende del hogar, que ya existe.
///
/// La prueba `test/nucleo/cola/contrato_hogar_test.dart` lee la migración y
/// falla si cualquiera de estas constantes deja de coincidir con el servidor.
library;

/// Tipos de la cola que son una bandera del hogar.
abstract final class TipoColaHogar {
  /// «Módulo de Papá y Cuidados conectado» del hogar.
  static const conexionPapa = 'hogar.conexion_papa';
}

/// Tabla de la bandera «Papá conectado».
const String tablaConexionPapa = 'hogar_conexion_papa';

/// Tipo → tabla de las banderas por hogar (fila única por `hogar_id`, se fija
/// con «actualizar y, si no existe, crear»; ver `EnviadorSupabase`).
const Map<String, String> banderasPorHogar = {
  TipoColaHogar.conexionPapa: tablaConexionPapa,
};

/// Columnas que la app puede mandar en la bandera (las del `GRANT INSERT`).
const Map<String, Set<String>> columnasQueSeMandanBanderas = {
  tablaConexionPapa: {'hogar_id', 'conectado'},
};

/// Columna que la app cambia en una bandera ya creada (el `GRANT UPDATE`).
const String columnaDeLaBandera = 'conectado';

/// Nivel de subida por tabla.
const Map<String, int> nivelesDeSubidaHogar = {tablaConexionPapa: 0};

/// Columnas que pone el servidor (sin `GRANT INSERT`): quién y cuándo.
const Map<String, Set<String>> columnasQuePoneElServidorHogar = {
  tablaConexionPapa: {'cambiado_por', 'cambiado_en'},
};
