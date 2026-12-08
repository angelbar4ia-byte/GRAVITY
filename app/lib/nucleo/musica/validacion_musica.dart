/// Validación de una fila de `hab_musica_listas` **antes** de guardarla y
/// encolarla: las mismas reglas que las restricciones del servidor (migraciones
/// `20261153…`, `20261155…`, `20261156…` y `20261158…`), para que lo que el
/// servidor rechazaría con 23514 (permanente: quedaría en «requiere atención»)
/// ni siquiera entre a la cola (spec `fase-8-musica.md` 4.4, 5.2 y 5.4; CA-M-15).
///
/// Reglas (todas del servidor):
///
/// - `id` UUID; `nombre` de 1 a 60 caracteres sin contar espacios a los lados;
/// - `actividades`: **de 1 a 10 ids sin repetir**, cada uno de los diez
///   ([ActividadDeMusica]); `actividad` es **la primera** de `actividades`
///   (si se contradicen el servidor da 23514);
/// - `app`: `spotify`, `amazon_music` u `otra`;
/// - `enlace`: 10 a 300 caracteres, `https://` exacto, sin espacios ni
///   caracteres de control, **anfitrión exacto de los 27 permitidos**
///   (`esEnlaceDeMusica` del dominio: la misma lista que el servidor) y **sin
///   coordenadas** (un enlace con coordenadas es una ruta y vive solo en el
///   equipo, PB-15);
/// - `orden`: de 1 a 20;
/// - ninguna columna fuera de las que la app puede mandar y **ninguna que hable
///   de historial, cuenta o token** (5.3, CA-M-13).
///
/// Los errores dicen **qué campo** falló (y un motivo corto para el enlace),
/// nunca su valor.
library;

import 'package:habitos_dominio/habitos_dominio.dart'
    show enlaceLlevaUbicacion, esEnlaceDeMusica;

import '../cola/contrato_musica.dart';
import 'actividades_musica.dart';

/// Una fila no cumple las reglas de `hab_musica_listas`.
class FilaMusicaInvalida extends ArgumentError {
  FilaMusicaInvalida(this.campo, {this.motivo})
    : super('Dato inválido en $tablaListasDeMusica: $campo.');

  /// `id`, `nombre`, `actividad`, `actividades`, `app`, `enlace`, `orden`,
  /// `modificado_en` o el nombre de una columna que no debería estar.
  final String campo;

  /// Para `enlace`: `forma`, `ubicacion` o `servicio`. Para `actividades`:
  /// `vacia`, `repetida`, `muchas`, `desconocida`, `principal`. `null` si no hay.
  final String? motivo;
}

final _uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
);
final _enlaceHttps = RegExp(r'^https://[^\s\x00-\x1f\x7f]+$');

const _apps = {'spotify', 'amazon_music', 'otra'};

/// Verifica [fila] (con **todas** las columnas de la tabla que la app manda)
/// contra las reglas del servidor. Lanza [FilaMusicaInvalida].
void validarFilaMusica(Map<String, Object?> fila) {
  Never mal(String campo, [String? motivo]) =>
      throw FilaMusicaInvalida(campo, motivo: motivo);

  for (final k in fila.keys) {
    if (claveHablaDeHistorialMusica(k)) mal(k, 'prohibida');
    if (!columnasQueSeMandanMusica.contains(k)) mal(k, 'columna');
  }

  final id = fila['id'];
  if (id is! String || !_uuid.hasMatch(id)) mal('id');

  final nombre = fila['nombre'];
  if (nombre is! String) mal('nombre');
  final recortado = nombre.trim();
  if (recortado.isEmpty || recortado.runes.length > 60) mal('nombre');

  // Actividades: de 1 a 10, sin repetir, de las diez; la principal es la
  // primera.
  final crudas = fila['actividades'];
  if (crudas is! List) mal('actividades', 'vacia');
  if (crudas.isEmpty) mal('actividades', 'vacia');
  if (crudas.length > maximoActividadesPorLista) mal('actividades', 'muchas');
  final vistas = <String>{};
  for (final a in crudas) {
    if (a is! String || ActividadDeMusica.porId(a) == null) {
      mal('actividades', 'desconocida');
    }
    if (!vistas.add(a)) mal('actividades', 'repetida');
  }
  final actividad = fila['actividad'];
  if (actividad is! String || ActividadDeMusica.porId(actividad) == null) {
    mal('actividad');
  }
  if (actividad != crudas.first) mal('actividad', 'principal');

  final app = fila['app'];
  if (app is! String || !_apps.contains(app)) mal('app');

  final enlace = fila['enlace'];
  if (enlace is! String ||
      enlace.length < 10 ||
      enlace.length > 300 ||
      !_enlaceHttps.hasMatch(enlace)) {
    mal('enlace', 'forma');
  }
  // Una ruta (coordenadas) va solo al equipo: no es una lista de música.
  if (enlaceLlevaUbicacion(enlace)) mal('enlace', 'ubicacion');
  // Solo anfitriones exactos de la lista cerrada de 27 (la del servidor).
  if (!esEnlaceDeMusica(enlace)) mal('enlace', 'servicio');

  final orden = fila['orden'];
  if (orden is! int ||
      orden < ordenMinimoDeMusica ||
      orden > ordenMaximoDeMusica) {
    mal('orden');
  }

  final modificado = fila['modificado_en'];
  if (modificado is! String || DateTime.tryParse(modificado) == null) {
    mal('modificado_en');
  }
}
