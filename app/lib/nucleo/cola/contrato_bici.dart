/// Lo que la cola sabe del servidor de la **bicicleta** y de los **enlaces de
/// música** (migraciones `20261153000000_habitos_bicicleta.sql`,
/// `20261154000000_habitos_llaves_por_persona.sql` y
/// `20261155000000_habitos_musica_aparte_y_llaves_por_persona_2.sql`; spec
/// `docs/specs/fase-8-habitos-bicicleta.md`, 5.2, 5.4 y 9.3, CA-B-24).
///
/// - **Tipos de la cola** `habitos.bici_*` y `habitos.musica_lista`. Todos
///   llevan el prefijo `habitos.`: son **personales** ([esTipoPersonal]) y nunca
///   salen con el origen «tablet de la casa».
/// - **Subida por upsert** (`INSERT … ON CONFLICT (llave) DO UPDATE`), editable
///   con **último-gana** por `modificado_en`, igual que «Mi gimnasio». La llave
///   de cada tabla es **por persona**: `persona_id,id` (bicicletas,
///   mantenimientos, salidas y listas de música) y `persona_id` (el perfil, una
///   fila por persona). Un `on_conflict=id` solo ya no tiene llave única que lo
///   respalde: Postgres responde 42P10. La app no manda `persona_id`: el trigger
///   `hab_a_propio` lo pone antes de buscar el conflicto.
/// - **Orden de subida** por llaves foráneas: las bicicletas y los enlaces de
///   música no dependen de nada; el perfil (bicicleta activa), los
///   mantenimientos (bicicleta) y las salidas (bicicleta y **bloque de la
///   agenda**, que Hábitos escribe directo en `hab_bloques`) van después, en ese
///   orden. Si el bloque aún no existe, el servidor responde 23503 y **se
///   reintenta**. Los borrados, al final.
/// - **Errores:** 23514 (regla de la tabla o forma de un jsonb), 23505 (el
///   mismo día y número, o el mismo mantenimiento, con **otro id**: duplicado
///   real), 42501 (sin permiso o columna que se pone en el servidor) y 54000
///   (cuota de filas) son **permanentes**: requieren atención y no se
///   reintentan; 23503 (falta la bicicleta, el bloque…) **se reintenta**.
/// - **Sin ubicación, nunca:** ninguna columna ni carga habla de rutas, trazos,
///   latitud, longitud, domicilio, contacto ni teléfono (PB-04, CA-B-18,
///   CA-B-25). La salida **no se enlaza con ninguna ruta**: ese vínculo vive solo
///   en el equipo (`ubicacion_local`).
///
/// La prueba `test/nucleo/bici/contrato_bici_test.dart` lee las migraciones y
/// falla si cualquiera de estas tablas deja de coincidir con ellas.
library;

import 'contrato_gimnasio.dart' show DestinoUpsert, llavePorPersonaConId;

/// Tipos de la cola de la bicicleta y de la música.
abstract final class TipoColaBici {
  static const perfil = 'habitos.bici_perfil';
  static const bicicleta = 'habitos.bici_bicicleta';
  static const mantenimiento = 'habitos.bici_mantenimiento';
  static const salida = 'habitos.bici_salida';

  /// Enlaces de música: **tabla compartida** con el gimnasio (PB-14), pero fuera
  /// del borrado de la bicicleta (decisión del dueño del 25/nov/2026).
  static const musica = 'habitos.musica_lista';

  /// Borrados (quitar una salida, un mantenimiento, una bicicleta o un enlace).
  static const bicicletaBorrar = 'habitos.bici_bicicleta_borrar';
  static const mantenimientoBorrar = 'habitos.bici_mantenimiento_borrar';
  static const salidaBorrar = 'habitos.bici_salida_borrar';
  static const musicaBorrar = 'habitos.musica_lista_borrar';

  static const altas = {perfil, bicicleta, mantenimiento, salida, musica};
  static const borrados = {
    bicicletaBorrar,
    mantenimientoBorrar,
    salidaBorrar,
    musicaBorrar,
  };
  static const todos = {...altas, ...borrados};

  /// Prefijo de los cuatro de la bicicleta (para borrar lo pendiente de una
  /// persona **sin tocar la música**).
  static const prefijoBici = 'habitos.bici_';

  /// Prefijo de los de música.
  static const prefijoMusica = 'habitos.musica_';
}

/// Tipo → destino de las altas y los cambios (upsert).
const Map<String, DestinoUpsert> destinosUpsertBici = {
  TipoColaBici.perfil: DestinoUpsert('hab_bici_perfil', 'persona_id'),
  TipoColaBici.bicicleta: DestinoUpsert(
    'hab_bici_bicicletas',
    llavePorPersonaConId,
    llevaId: true,
  ),
  TipoColaBici.mantenimiento: DestinoUpsert(
    'hab_bici_mantenimientos',
    llavePorPersonaConId,
    llevaId: true,
  ),
  TipoColaBici.salida: DestinoUpsert(
    'hab_bici_salidas',
    llavePorPersonaConId,
    llevaId: true,
  ),
  TipoColaBici.musica: DestinoUpsert(
    'hab_musica_listas',
    llavePorPersonaConId,
    llevaId: true,
  ),
};

/// Tipo → tabla de los borrados por `id` (idempotentes: 0 filas no es error).
const Map<String, String> borradosBici = {
  TipoColaBici.bicicletaBorrar: 'hab_bici_bicicletas',
  TipoColaBici.mantenimientoBorrar: 'hab_bici_mantenimientos',
  TipoColaBici.salidaBorrar: 'hab_bici_salidas',
  TipoColaBici.musicaBorrar: 'hab_musica_listas',
};

/// Nivel de subida por tabla (cada ronda sube primero los de nivel menor) y,
/// con `#borrar`, el de sus borrados. Orden del servidor: `hab_bloques` (lo
/// escribe Hábitos), luego bicicletas, luego perfil, mantenimientos y salidas;
/// la música en cualquier punto.
const Map<String, int> nivelesDeSubidaBici = {
  'hab_bici_bicicletas': 0,
  'hab_musica_listas': 0,
  'hab_bici_perfil': 1,
  'hab_bici_mantenimientos': 1,
  'hab_bici_salidas': 2,
  'hab_bici_salidas#borrar': 3,
  'hab_bici_mantenimientos#borrar': 3,
  'hab_bici_bicicletas#borrar': 3,
  'hab_musica_listas#borrar': 3,
};

const _lasTres = {'persona_id', 'hogar_id', 'actualizado_en'};

/// Columnas que **pone el servidor** en cada tabla: la carga nunca las lleva
/// (mandarlas da 42501).
const Map<String, Set<String>> columnasQuePoneElServidorBici = {
  'hab_bici_perfil': _lasTres,
  'hab_bici_bicicletas': _lasTres,
  'hab_bici_mantenimientos': _lasTres,
  'hab_bici_salidas': _lasTres,
  'hab_musica_listas': _lasTres,
};

/// Columnas que la app **puede mandar** a cada tabla (las del `grant insert`).
/// La carga de cada tipo lleva solo estas, y la prueba las compara con la
/// migración.
const Map<String, Set<String>> columnasQueSeMandanBici = {
  'hab_bici_perfil': {
    'bicicleta_activa_id',
    'duracion_prevista_min',
    'margen_revision_min',
    'carga_piernas',
    'tope_aumento_pct',
    'preparacion',
    'intervalo_agua_min',
    'intervalo_comida_min',
    'aviso_visto_en',
    'modificado_en',
  },
  'hab_bici_bicicletas': {
    'id',
    'nombre',
    'tipo',
    'odometro_inicial_m',
    'intervalos',
    'activa',
    'modificado_en',
  },
  'hab_bici_mantenimientos': {
    'id',
    'bicicleta_id',
    'tarea',
    'fecha',
    'odometro_m',
    'nota',
    'modificado_en',
  },
  'hab_bici_salidas': {
    'id',
    'fecha',
    'n',
    'bloque_id',
    'bicicleta_id',
    'inicio',
    'duracion_min',
    'distancia_m',
    'desnivel_m',
    'superficie',
    'esfuerzo',
    'clima',
    'acompanado',
    'estado',
    'motivo',
    'modificado_en',
  },
  'hab_musica_listas': {
    'id',
    'nombre',
    'actividad',
    'app',
    'enlace',
    'orden',
    'modificado_en',
  },
};

/// Nada de lo que viaja al servidor habla de ubicación (PB-04, CA-B-18,
/// CA-B-25). Se compara con **cada nombre de columna** (igualdad) y con la
/// **raíz** de las palabras largas.
const Set<String> clavesDeUbicacionProhibidas = {
  'lat',
  'lon',
  'lng',
  'ruta',
  'ruta_id',
  'traza',
  'contacto',
  'telefono',
  'domicilio',
  'direccion',
};

/// Raíces de palabras de ubicación que ninguna columna debe contener.
const List<String> raicesDeUbicacionProhibidas = [
  'latitud',
  'longitud',
  'traza',
  'domicilio',
  'contacto',
  'telefono',
  'geo',
  'coordenada',
  'gps',
];

/// `true` si [clave] (nombre de una columna o clave de una carga) habla de
/// ubicación, rutas o contacto.
bool claveHablaDeUbicacion(String clave) {
  final c = clave.toLowerCase();
  return clavesDeUbicacionProhibidas.contains(c) ||
      raicesDeUbicacionProhibidas.any(c.contains) ||
      c.startsWith('ruta_') ||
      c.endsWith('_ruta');
}
