/// Validación de las filas de la bicicleta y de la música **antes** de
/// guardarlas y encolarlas: las mismas reglas que las restricciones de la
/// migración `20261153000000_habitos_bicicleta.sql` y de sus validadores
/// (`hab_bici_validar_perfil` y `hab_bici_validar_bicicleta`). Así una fila que
/// el servidor rechazaría con 23514 (permanente: queda en «requiere atención»)
/// ni siquiera entra a la cola.
///
/// Dos reglas **propias de la app** (el servidor no puede verlas):
///
/// - Ninguna clave de una fila habla de ubicación, rutas ni contacto
///   ([claveHablaDeUbicacion], CA-B-18 y CA-B-25).
/// - Un **enlace de música con coordenadas** se rechaza: es una ruta y vive
///   solo en el equipo (`enlaceLlevaUbicacion` del dominio). Y el enlace debe
///   ser de un servicio de música de la lista cerrada (`esEnlaceDeMusica`).
///
/// Los errores dicen **qué campo** falló, nunca su valor (R6).
library;

import 'dart:convert';

import 'package:habitos_dominio/habitos_dominio.dart' show enlaceLlevaUbicacion, esEnlaceDeMusica;

import '../cola/contrato_bici.dart';
import '../musica/actividades_musica.dart';

/// Una fila no cumple las reglas de su tabla. El mensaje nombra la tabla y el
/// campo, no el valor.
class FilaBiciInvalida extends ArgumentError {
  FilaBiciInvalida(this.tabla, this.campo)
    : super('Dato inválido en $tabla: $campo.');

  final String tabla;
  final String campo;
}

final _fecha = RegExp(r'^\d{4}-\d{2}-\d{2}$');
final _hora = RegExp(r'^([01]\d|2[0-3]):[0-5]\d(:[0-5]\d)?$');
final _uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
);
final _idPunto = RegExp(r'^[a-z][a-z0-9_]{0,39}$');
final _control = RegExp(r'[\x00-\x1f\x7f]');
final _enlaceHttps = RegExp(r'^https://[^\s\x00-\x1f\x7f]+$');

const _tareasConIntervalo = {
  'lubricar_cadena',
  'limpiar_transmision',
  'revisar_frenos_llantas',
  'revision_general',
};
const _tareas = {..._tareasConIntervalo, 'lectura_odometro', 'otra'};

/// ¿Es una fecha `AAAA-MM-DD` real?
bool esFechaIsoBici(Object? v) {
  if (v is! String || !_fecha.hasMatch(v)) return false;
  final d = DateTime.tryParse(v);
  return d != null && d.toIso8601String().startsWith(v);
}

/// Los bytes que ocuparía [v] como texto de `jsonb` (con `": "` y `", "`),
/// que es lo que miden `octet_length(preparacion::text)` y
/// `octet_length(intervalos::text)`. Es una cota: el orden de las claves no
/// cambia el largo.
int bytesComoJsonb(Object? v) => utf8.encode(_comoJsonb(v)).length;

String _comoJsonb(Object? v) {
  if (v is Map) {
    return '{${[for (final e in v.entries) '${jsonEncode('${e.key}')}: ${_comoJsonb(e.value)}'].join(', ')}}';
  }
  if (v is List) return '[${v.map(_comoJsonb).join(', ')}]';
  return jsonEncode(v);
}

/// Verifica [fila] (ya normalizada, con **todas** las columnas de la tabla)
/// contra las reglas de [tabla]. Lanza [FilaBiciInvalida].
void validarFilaBici(String tabla, Map<String, Object?> fila) {
  final permitidas = columnasQueSeMandanBici[tabla];
  if (permitidas == null) throw FilaBiciInvalida(tabla, 'tabla');
  Never mal(String c) => throw FilaBiciInvalida(tabla, c);

  for (final k in fila.keys) {
    if (!permitidas.contains(k)) mal(k);
    // Ninguna columna habla de ubicación, rutas ni contacto (CA-B-18).
    if (claveHablaDeUbicacion(k)) mal(k);
  }

  void entero(String c, int min, int max, {bool nulo = false}) {
    final v = fila[c];
    if (v == null) {
      if (!nulo) mal(c);
      return;
    }
    if (v is! int || v < min || v > max) mal(c);
  }

  void unoDe(String c, Set<String> validos, {bool nulo = false}) {
    final v = fila[c];
    if (v == null) {
      if (!nulo) mal(c);
      return;
    }
    if (v is! String || !validos.contains(v)) mal(c);
  }

  void patron(String c, RegExp re, {bool nulo = false}) {
    final v = fila[c];
    if (v == null) {
      if (!nulo) mal(c);
      return;
    }
    if (v is! String || !re.hasMatch(v)) mal(c);
  }

  void fecha(String c) {
    if (!esFechaIsoBici(fila[c])) mal(c);
  }

  void instante(String c, {bool nulo = false}) {
    final v = fila[c];
    if (v == null) {
      if (!nulo) mal(c);
      return;
    }
    if (v is! String || DateTime.tryParse(v) == null) mal(c);
  }

  void booleano(String c) {
    if (fila[c] is! bool) mal(c);
  }

  void textoRecortado(String c, int max) {
    final v = fila[c];
    if (v is! String) mal(c);
    final t = v.trim();
    if (t.isEmpty || t.runes.length > max) mal(c);
  }

  instante('modificado_en');

  switch (tabla) {
    case 'hab_bici_perfil':
      patron('bicicleta_activa_id', _uuid, nulo: true);
      entero('duracion_prevista_min', 30, 720);
      entero('margen_revision_min', 0, 240);
      unoDe('carga_piernas', {'normal', 'ligera', 'por_esfuerzo'});
      entero('tope_aumento_pct', 5, 50);
      entero('intervalo_agua_min', 10, 120, nulo: true);
      entero('intervalo_comida_min', 10, 120, nulo: true);
      instante('aviso_visto_en', nulo: true);
      _validarPreparacion(tabla, fila['preparacion']);
    case 'hab_bici_bicicletas':
      patron('id', _uuid);
      textoRecortado('nombre', 40);
      unoDe('tipo', {
        'montana',
        'ruta',
        'gravel',
        'urbana',
        'otra',
      }, nulo: true);
      entero('odometro_inicial_m', 0, odometroMaximoM);
      _validarIntervalos(tabla, fila['intervalos']);
      booleano('activa');
    case 'hab_bici_mantenimientos':
      patron('id', _uuid);
      patron('bicicleta_id', _uuid);
      unoDe('tarea', _tareas);
      fecha('fecha');
      entero('odometro_m', 0, odometroMaximoM, nulo: true);
      if (fila['tarea'] == 'lectura_odometro' && fila['odometro_m'] == null) {
        mal('odometro_m');
      }
      final nota = fila['nota'];
      if (nota != null && (nota is! String || nota.runes.length > 120)) {
        mal('nota');
      }
    case 'hab_bici_salidas':
      patron('id', _uuid);
      fecha('fecha');
      entero('n', 1, 3);
      patron('bloque_id', _uuid, nulo: true);
      patron('bicicleta_id', _uuid, nulo: true);
      patron('inicio', _hora, nulo: true);
      entero('duracion_min', 1, 1440, nulo: true);
      entero('distancia_m', 0, 1000000, nulo: true);
      entero('desnivel_m', 0, 20000, nulo: true);
      unoDe('superficie', {'calle', 'terreno', 'mixta'}, nulo: true);
      entero('esfuerzo', 1, 5, nulo: true);
      unoDe('clima', {
        'despejado',
        'nublado',
        'lluvia',
        'calor',
        'frio',
      }, nulo: true);
      booleano('acompanado');
      unoDe('estado', {'hecha', 'parcial', 'omitida'});
      unoDe('motivo', {'clima', 'seguridad', 'otra'}, nulo: true);
      if (fila['motivo'] != null && fila['estado'] != 'omitida') mal('motivo');
    case 'hab_musica_listas':
      patron('id', _uuid);
      textoRecortado('nombre', 60);
      // Las diez actividades de la música (spec `fase-8-musica.md` 4.1; migración
      // 20261158): `actividad` es la principal de la lista.
      unoDe('actividad', {...ActividadDeMusica.ids});
      unoDe('app', {'spotify', 'amazon_music', 'otra'});
      final enlace = fila['enlace'];
      if (enlace is! String ||
          enlace.length < 10 ||
          enlace.length > 300 ||
          !_enlaceHttps.hasMatch(enlace)) {
        mal('enlace');
      }
      // Un enlace con coordenadas es una ruta: va solo al equipo (PB-15).
      if (enlaceLlevaUbicacion(enlace)) mal('enlace');
      // Solo servicios de música: la misma lista exacta de 27 anfitriones que
      // el servidor (migración 20261156); si no, daría 23514 y no entra.
      if (!esEnlaceDeMusica(enlace)) mal('enlace');
      entero('orden', 1, 20);
    default:
      mal('tabla');
  }
}

/// `hab_bici_validar_perfil`: lista de hasta 40 puntos, de hasta 4 KB; cada
/// uno del catálogo (`{id, activo}`) o propio (`{texto, activo?}`, hasta 10).
void _validarPreparacion(String tabla, Object? v) {
  Never mal() => throw FilaBiciInvalida(tabla, 'preparacion');
  if (v is! List || v.length > 40 || bytesComoJsonb(v) > 4096) mal();
  var propios = 0;
  for (final e in v) {
    if (e is! Map) mal();
    if (e.containsKey('id')) {
      if (e.keys.any((k) => k != 'id' && k != 'activo')) mal();
      final id = e['id'];
      if (id is! String || !_idPunto.hasMatch(id)) mal();
      if (e['activo'] is! bool) mal();
    } else if (e.containsKey('texto')) {
      if (e.keys.any((k) => k != 'texto' && k != 'activo')) mal();
      final t = e['texto'];
      if (t is! String ||
          t.trim().isEmpty ||
          t.trim().runes.length > 60 ||
          _control.hasMatch(t)) {
        mal();
      }
      if (e.containsKey('activo') && e['activo'] is! bool) mal();
      propios++;
      if (propios > 10) mal();
    } else {
      mal();
    }
  }
}

/// `hab_bici_validar_bicicleta`: nulo o `{tarea: {km, semanas}}` de las cuatro
/// tareas del catálogo; cada valor, nulo o un entero de 1 a 100 000 (km) o de
/// 1 a 520 (semanas); hasta 1 KB.
void _validarIntervalos(String tabla, Object? v) {
  Never mal() => throw FilaBiciInvalida(tabla, 'intervalos');
  if (v == null) return;
  if (v is! Map || bytesComoJsonb(v) > 1024) mal();
  for (final e in v.entries) {
    if (!_tareasConIntervalo.contains(e.key)) mal();
    final t = e.value;
    if (t is! Map) mal();
    for (final c in t.entries) {
      if (c.key != 'km' && c.key != 'semanas') mal();
      final x = c.value;
      if (x == null) continue;
      if (x is! int || x < 1 || x > (c.key == 'km' ? 100000 : 520)) mal();
    }
  }
}

/// Lo que el servidor guarda como `odometro_*` (200 000 km en metros).
const odometroMaximoM = 200000000;
