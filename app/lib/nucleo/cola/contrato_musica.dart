/// Lo que la cola sabe del servidor de la **música** (migraciones
/// `20261153…` (tabla), `20261155…` (llave por persona), `20261156…` (27
/// anfitriones) y `20261158000000_habitos_musica_actividades.sql` (diez
/// actividades, columna `actividades` y alcance de borrado `musica`); spec
/// `docs/specs/fase-8-musica.md` 5.3, 5.4 y 7; CA-M-09, CA-M-13 y CA-M-15).
///
/// - **Mismos tipos de la cola que la bicicleta** (`habitos.musica_lista` y
///   `habitos.musica_lista_borrar`, ya registrados en `contrato_bici.dart` con su
///   destino, nivel y borrado): este archivo los nombra **sin depender de la
///   bici** y una prueba vigila que sean los mismos. Llevan el prefijo
///   `habitos.`: son **personales** y nunca salen con el origen «tablet de la
///   casa».
/// - **Upsert por `persona_id,id`** (`on_conflict=id` solo da 42P10), último
///   gana por `modificado_en`. La app no manda `persona_id`, `hogar_id` ni
///   `actualizado_en`: los pone el servidor.
/// - **La carga lleva `actividad` y `actividades` coherentes** (la primera de
///   `actividades` es `actividad`): si se contradicen el servidor responde 23514
///   y no se adivina. Las validaciones previas ([validarFilaMusica]) hacen lo
///   mismo antes de encolar, para que una fila que el servidor rechazaría no
///   entre a la cola.
/// - **Errores:** 23514 (regla de la tabla: actividad, actividades, enlace de un
///   anfitrión no permitido), 23502 (falta una columna obligatoria), 42P10
///   (`on_conflict` equivocado), 42501 y 54000 (cuota de 100 listas) son
///   **permanentes**: requieren atención y no se reintentan. 22023: alcance de
///   borrado desconocido.
/// - **Sin historial, cuenta ni token, nunca** (PM-04, RM3): ninguna columna ni
///   carga habla de «última vez», «veces», «escuchado», «sesión», cuenta, usuario
///   o token ([claveHablaDeHistorialMusica]).
library;

import 'contrato_gimnasio.dart' show llavePorPersonaConId;

/// Tipos de la cola de la música.
abstract final class TipoColaMusica {
  /// Alta o cambio de una lista.
  static const lista = 'habitos.musica_lista';

  /// Quitar una lista (por `id`).
  static const listaBorrar = 'habitos.musica_lista_borrar';

  static const todos = {lista, listaBorrar};

  /// Prefijo de los dos (para borrar lo pendiente de una persona).
  static const prefijo = 'habitos.musica_';
}

/// La tabla del servidor.
const String tablaListasDeMusica = 'hab_musica_listas';

/// La llave del `on_conflict`: la llave primaria por persona.
const String onConflictListasDeMusica = llavePorPersonaConId;

/// Columnas que la app **puede mandar** (las del `grant insert` de la migración
/// `20261153…` más `actividades`, de `20261158…`). Una prueba las compara con las
/// migraciones.
const Set<String> columnasQueSeMandanMusica = {
  'id',
  'nombre',
  'actividad',
  'actividades',
  'app',
  'enlace',
  'orden',
  'modificado_en',
};

/// Columnas que **pone el servidor**: la carga nunca las lleva (daría 42501).
const Set<String> columnasQuePoneElServidorMusica = {
  'persona_id',
  'hogar_id',
  'actualizado_en',
};

/// Raíces de palabras que ninguna columna ni carga de la música debe contener:
/// historial de lo que se escucha, cuenta del servicio o token (5.3, CA-M-09 y
/// CA-M-13). Se comparan en minúsculas con `contains`.
const List<String> raicesDeHistorialMusica = [
  'ultima',
  'ultimo',
  'vez',
  'veces',
  'escuch',
  'reprodu',
  'abiert',
  'abrio',
  'historial',
  'sesion',
  'token',
  'cuenta',
  'usuario',
  'perfil',
  'correo',
  'cancion',
  'artista',
  'duracion',
];

/// `true` si [clave] (nombre de columna o clave de una carga) habla de
/// historial de escucha, cuenta o token.
bool claveHablaDeHistorialMusica(String clave) {
  final c = clave.toLowerCase();
  return raicesDeHistorialMusica.any(c.contains);
}

/// Tope de listas por persona (el servidor responde 54000 al pasarlo).
const int maximoListasDeMusica = 100;

/// Tope de listas por actividad (regla de la app, 4.4): «Ya tienes 20 listas
/// para esto; quita una.»
const int maximoListasPorActividad = 20;

/// De 1 a 10 actividades por lista (una por cada una de las diez).
const int maximoActividadesPorLista = 10;

/// `orden`: de 1 a 20 (un solo valor por fila).
const int ordenMinimoDeMusica = 1;
const int ordenMaximoDeMusica = 20;
