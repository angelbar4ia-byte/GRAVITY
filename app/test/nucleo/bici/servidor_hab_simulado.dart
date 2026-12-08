/// PostgREST simulado de las tablas `hab_*` que sube la cola desde la
/// migración de llaves por persona (`20261154…` y `20261155…`): el gimnasio
/// (`hab_ent_*`), la bicicleta (`hab_bici_*`), los enlaces de música
/// (`hab_musica_listas`) y lo de Hábitos que la app escribe por upsert
/// (`hab_objetivos`, `hab_bloques`, `hab_registros`, `hab_marcas_biblia` y
/// `hab_revisiones`).
///
/// Aplica lo que importa a la cola:
///
/// - `POST /rest/v1/<tabla>?on_conflict=<llave>`: la llave debe ser **la llave
///   primaria vigente** de la tabla (`persona_id,id` en las tablas por persona
///   con `id`); `on_conflict=id` solo → **42P10** (ya no hay llave única que lo
///   respalde). Con `Prefer: resolution=merge-duplicates` es un upsert
///   (**último gana** por `modificado_en`); con `ignore-duplicates`, «insertar
///   y no pisar».
/// - **La llave es por persona:** el mismo `id` de dos personas son **dos
///   filas** y nunca chocan.
/// - Columnas que pone el servidor (`persona_id`, `hogar_id`,
///   `actualizado_en`) → 42501.
/// - Únicos naturales con **otro id** (el mismo día y número de salida, el mismo
///   mantenimiento, la misma sesión o serie) → 23505.
/// - Llaves foráneas (bicicleta, bloque, sesión, banda) → 23503.
/// - `hab_bici_perfil.preparacion` debe ser **una lista** (la forma que valida
///   `hab_bici_validar_perfil`) → 23514.
/// - `DELETE …?id=eq.X` con las cascadas de la migración.
/// - Cuota de filas (54000), errores forzados, respuestas perdidas y caída.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:gravity/nucleo/cola/contrato_bici.dart';
import 'package:gravity/nucleo/cola/contrato_gimnasio.dart';
import 'package:gravity/nucleo/cola/contrato_pareja_bici.dart'
    show tablaSalidaCompartida;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../cola/postgrest_simulado.dart' show sesionJson;
import 'pareja_simulada.dart';

class PeticionHab {
  PeticionHab(this.metodo, this.uri, this.encabezados, this.cuerpo);

  final String metodo;
  final Uri uri;
  final Map<String, String> encabezados;
  final Object? cuerpo;

  String get tabla => uri.pathSegments.last;
  String? get onConflict => uri.queryParameters['on_conflict'];
  String get prefer => encabezados['prefer'] ?? '';
  Map<String, Object?> get fila => (cuerpo as Map).cast<String, Object?>();

  String get sujeto {
    final partes = (encabezados['authorization'] ?? '')
        .replaceFirst('Bearer ', '')
        .split('.');
    if (partes.length != 3) return '';
    final carga = utf8.decode(base64Url.decode(base64Url.normalize(partes[1])));
    return (jsonDecode(carga) as Map)['sub'] as String;
  }
}

class ErrorHab {
  const ErrorHab(this.codigo, this.mensaje, {this.estado = 400});
  final String codigo;
  final String mensaje;
  final int estado;
}

class ServidorHabSimulado {
  ServidorHabSimulado._(this._http) {
    _http.listen(_atender);
  }

  static Future<ServidorHabSimulado> iniciar() async => ServidorHabSimulado._(
    await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
  );

  final HttpServer _http;
  String get url => 'http://127.0.0.1:${_http.port}';

  /// tabla → (persona|llave) → fila guardada.
  final Map<String, Map<String, Map<String, Object?>>> filas = {};

  /// Todo lo que llegó, en orden.
  final List<PeticionHab> peticiones = [];

  /// El modo pareja o equipo: las funciones `hab_pareja_*` y la tabla
  /// `hab_bici_salida_compartida` (ver `pareja_simulada.dart`).
  final ParejaSimulada pareja = ParejaSimulada();

  /// Bloques de Hábitos que existen (para `bloque_id`).
  final Set<String> bloques = {};

  /// Tope de filas por tabla y persona (54000 al pasarlo).
  final Map<String, int> topes = {};

  final Map<String, List<ErrorHab>> _errores = {};
  int perderRespuestas = 0;
  bool caido = false;

  Future<void> cerrar() => _http.close(force: true);

  Future<SupabaseClient> cliente(String uid) async {
    final c = SupabaseClient(
      url,
      'llave-publica-de-prueba',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    await c.auth.recoverSession(sesionJson(uid));
    return c;
  }

  void fallar(String tabla, ErrorHab error, {int veces = 1}) =>
      (_errores[tabla] ??= []).addAll([for (var i = 0; i < veces; i++) error]);

  /// Filas de [tabla] de [persona].
  List<Map<String, Object?>> de(String tabla, String persona) =>
      tabla == tablaSalidaCompartida
      ? pareja.deLaPersona(persona)
      : [
          for (final e in (filas[tabla] ?? {}).entries)
            if (e.key.startsWith('$persona|')) e.value,
        ];

  /// Cuántas veces llegó un POST a [tabla].
  List<PeticionHab> posts(String tabla) => [
    for (final p in peticiones)
      if (p.metodo == 'POST' && p.tabla == tabla) p,
  ];

  /// Tablas de los POST y DELETE que llegaron, en orden, sin repetir seguidas.
  List<String> get ordenDeTablas {
    final orden = <String>[];
    for (final p in peticiones) {
      final etiqueta = p.metodo == 'POST' ? p.tabla : '${p.tabla}#${p.metodo}';
      if (orden.isEmpty || orden.last != etiqueta) orden.add(etiqueta);
    }
    return orden;
  }

  Future<void> _atender(HttpRequest peticion) async {
    final texto = await utf8.decodeStream(peticion);
    final encabezados = <String, String>{};
    peticion.headers.forEach((n, v) => encabezados[n] = v.join(','));
    final recibida = PeticionHab(
      peticion.method,
      peticion.uri,
      encabezados,
      texto.isEmpty ? null : jsonDecode(texto),
    );
    peticiones.add(recibida);

    Future<void> responder(int estado, [Object? json]) async {
      peticion.response.statusCode = estado;
      if (json != null) {
        peticion.response.headers.contentType = ContentType.json;
        peticion.response.write(jsonEncode(json));
      }
      await peticion.response.close();
    }

    if (caido) {
      peticion.response.statusCode = HttpStatus.serviceUnavailable;
      peticion.response.write('Service Unavailable');
      await peticion.response.close();
      return;
    }
    final forzados = _errores[recibida.tabla];
    if (forzados != null && forzados.isNotEmpty) {
      final e = forzados.removeAt(0);
      return responder(e.estado, {
        'code': e.codigo,
        'message': e.mensaje,
        'details': null,
        'hint': null,
      });
    }
    try {
      final resultado = recibida.uri.pathSegments.contains('rpc')
          ? pareja.rpc(
              recibida.tabla,
              recibida.sujeto,
              recibida.cuerpo is Map
                  ? (recibida.cuerpo! as Map).cast<String, Object?>()
                  : const {},
            )
          : recibida.tabla == tablaSalidaCompartida
          ? _tablaCompartida(recibida)
          : switch (recibida.metodo) {
              'POST' => _upsert(recibida),
              'DELETE' => _borrar(recibida),
              _ => (HttpStatus.methodNotAllowed, null),
            };
      if (perderRespuestas > 0) {
        perderRespuestas--;
        final socket = await peticion.response.detachSocket(
          writeHeaders: false,
        );
        socket.destroy();
        return;
      }
      await responder(resultado.$1, resultado.$2);
    } on _ErrorServidor catch (e) {
      await responder(e.estado, {
        'code': e.codigo,
        'message': e.mensaje,
        'details': null,
        'hint': null,
      });
    } on ErrorParejaSimulado catch (e) {
      await responder(e.estado, {
        'code': e.codigo,
        'message': e.mensaje,
        'details': null,
        'hint': null,
      });
    }
  }

  /// `hab_bici_salida_compartida`: subir, leer y borrar (ver `pareja_simulada`).
  (int, Object?) _tablaCompartida(PeticionHab p) => switch (p.metodo) {
    'POST' => pareja.subir(
      yo: p.sujeto,
      onConflict: p.onConflict,
      prefer: p.prefer,
      fila: p.fila,
    ),
    'GET' => pareja.leer(yo: p.sujeto, consulta: p.uri.queryParameters),
    'DELETE' => pareja.borrar(yo: p.sujeto, consulta: p.uri.queryParameters),
    _ => (HttpStatus.methodNotAllowed, null),
  };

  /// La llave primaria vigente de cada tabla (`persona_id,id` desde
  /// 20261154 y 20261155).
  static const llaves = {
    'hab_ent_perfil': ['persona_id'],
    'hab_ent_plan_dias': ['persona_id', 'dia_semana'],
    'hab_ent_inventario': ['persona_id', 'item_id'],
    'hab_ent_bandas': ['persona_id', 'id'],
    'hab_ent_sesiones': ['persona_id', 'id'],
    'hab_ent_series': ['persona_id', 'id'],
    'hab_bici_perfil': ['persona_id'],
    'hab_bici_bicicletas': ['persona_id', 'id'],
    'hab_bici_mantenimientos': ['persona_id', 'id'],
    'hab_bici_salidas': ['persona_id', 'id'],
    'hab_musica_listas': ['persona_id', 'id'],
    'hab_objetivos': ['persona_id', 'id'],
    'hab_bloques': ['persona_id', 'id'],
    'hab_registros': ['persona_id', 'id'],
    'hab_marcas_biblia': ['persona_id', 'id'],
    // Una revisión por semana y persona: la app resuelve por el único natural
    // (la llave primaria también es (persona_id, id), pero no se usa).
    'hab_revisiones': ['persona_id', 'semana'],
  };

  static const _delServidor = {'persona_id', 'hogar_id', 'actualizado_en'};

  Set<String>? _permitidas(String tabla) =>
      columnasQueSeMandanGimnasio[tabla] ?? columnasQueSeMandanBici[tabla];

  (int, Object?) _upsert(PeticionHab p) {
    final tabla = p.tabla;
    if (!llaves.containsKey(tabla)) {
      throw _ErrorServidor('42P01', 'No existe $tabla.');
    }
    final fusionar = p.prefer.contains('resolution=merge-duplicates');
    final ignorar = p.prefer.contains('resolution=ignore-duplicates');
    if (!fusionar && !ignorar) {
      throw _ErrorServidor(
        '23505',
        'Se esperaba un upsert (merge o ignore-duplicates).',
        estado: 409,
      );
    }
    final esperadas = llaves[tabla]!.join(',');
    if (p.onConflict != esperadas) {
      throw _ErrorServidor(
        '42P10',
        'there is no unique or exclusion constraint matching the '
            'ON CONFLICT specification (${p.onConflict} no es la llave de '
            '$tabla; es $esperadas)',
      );
    }
    final fila = p.fila;
    final permitidas = _permitidas(tabla);
    final prohibidas = fila.keys
        .where(
          (k) => permitidas == null
              ? _delServidor.contains(k)
              : !permitidas.contains(k),
        )
        .toList();
    if (prohibidas.isNotEmpty) {
      throw _ErrorServidor(
        '42501',
        'permission denied for table $tabla (${prohibidas.join(', ')})',
        estado: 403,
      );
    }
    _reglasDeLaTabla(tabla, fila);

    final persona = p.sujeto;
    final llave = llaves[tabla]!
        .map((c) => c == 'persona_id' ? persona : '${fila[c]}')
        .join('|');
    final clave = '$persona|$llave';
    final propias = filas[tabla] ??= {};
    final existente = propias[clave];

    _unicosNaturales(tabla, persona, fila, propias);
    _llavesForaneas(tabla, persona, fila);

    if (existente != null) {
      if (ignorar) return (HttpStatus.created, null); // DO NOTHING
      final nuevo = DateTime.parse(fila['modificado_en']! as String);
      final viejo = DateTime.parse(existente['modificado_en']! as String);
      if (nuevo.isBefore(viejo)) return (HttpStatus.created, null);
      propias[clave] = {...existente, ...fila};
      return (HttpStatus.created, null);
    }
    final tope = topes[tabla];
    if (tope != null && de(tabla, persona).length >= tope) {
      throw _ErrorServidor(
        '54000',
        'Se llegó al tope de $tope filas en $tabla.',
      );
    }
    propias[clave] = {...fila};
    return (HttpStatus.created, null);
  }

  /// Lo que validan los `check` y los triggers de las tablas (lo mínimo que
  /// importa a la cola).
  void _reglasDeLaTabla(String tabla, Map<String, Object?> f) {
    Never mal(String m) => throw _ErrorServidor('23514', m);
    if (tabla == 'hab_ent_series' && f['motivo_cambio'] == 'molestia') {
      mal('motivo_cambio no admite molestia.');
    }
    if (tabla == 'hab_bici_perfil') {
      // `hab_bici_validar_perfil`: una lista de puntos, nunca un objeto.
      final prep = f['preparacion'];
      if (prep is! List) {
        mal('La preparación es una lista de hasta 40 puntos.');
      }
      if (prep.length > 40) mal('La preparación es una lista de hasta 40 puntos.');
      var propios = 0;
      for (final e in prep) {
        if (e is! Map) mal('Cada punto de la preparación es un objeto.');
        if (e.containsKey('id')) {
          if (e.keys.any((k) => k != 'id' && k != 'activo') ||
              e['activo'] is! bool) {
            mal('Un punto del catálogo solo admite id y activo.');
          }
        } else if (e.containsKey('texto')) {
          propios++;
          if (propios > 10) mal('Hasta 10 puntos propios en la preparación.');
        } else {
          mal('Cada punto lleva id (catálogo) o texto (propio).');
        }
      }
    }
    if (tabla == 'hab_bici_salidas') {
      if (!{'hecha', 'parcial', 'omitida'}.contains(f['estado'])) {
        mal('estado fuera de la lista');
      }
      if (f['motivo'] != null && f['estado'] != 'omitida') {
        mal('motivo solo con estado omitida');
      }
    }
    if (tabla == 'hab_musica_listas') {
      final enlace = f['enlace'];
      if (enlace is! String ||
          enlace.length < 10 ||
          enlace.length > 300 ||
          !RegExp(r'^https://\S+$').hasMatch(enlace)) {
        mal('enlace https de 10 a 300 caracteres');
      }
    }
  }

  void _unicosNaturales(
    String tabla,
    String persona,
    Map<String, Object?> fila,
    Map<String, Map<String, Object?>> propias,
  ) {
    Never duplicado(String restriccion) => throw _ErrorServidor(
      '23505',
      'duplicate key value violates unique constraint "$restriccion"',
      estado: 409,
    );
    for (final e in propias.entries) {
      if (!e.key.startsWith('$persona|') || e.value['id'] == fila['id']) {
        continue;
      }
      final v = e.value;
      switch (tabla) {
        case 'hab_ent_sesiones':
          if (v['fecha'] == fila['fecha'] &&
              v['plantilla'] == fila['plantilla']) {
            duplicado('hab_ent_sesiones_dia_plantilla');
          }
        case 'hab_ent_series':
          if (v['sesion_id'] == fila['sesion_id'] &&
              v['ejercicio_id'] == fila['ejercicio_id'] &&
              v['n'] == fila['n'] &&
              (v['lado'] ?? '') == (fila['lado'] ?? '')) {
            duplicado('hab_ent_series_natural');
          }
        case 'hab_bici_salidas':
          if (v['fecha'] == fila['fecha'] && v['n'] == fila['n']) {
            duplicado('hab_bici_salidas_dia_n');
          }
        case 'hab_bici_mantenimientos':
          if (v['bicicleta_id'] == fila['bicicleta_id'] &&
              v['tarea'] == fila['tarea'] &&
              v['fecha'] == fila['fecha']) {
            duplicado('hab_bici_mantenimientos_natural');
          }
      }
    }
  }

  void _llavesForaneas(String tabla, String persona, Map<String, Object?> f) {
    Never falta(String m) => throw _ErrorServidor('23503', m, estado: 409);
    bool hay(String t, Object? id) =>
        de(t, persona).any((x) => x['id'] == id);
    switch (tabla) {
      case 'hab_ent_series':
        if (!hay('hab_ent_sesiones', f['sesion_id'])) {
          falta('Falta la sesión de la serie.');
        }
        if (f['banda_id'] != null && !hay('hab_ent_bandas', f['banda_id'])) {
          falta('Falta la banda de la serie.');
        }
      case 'hab_ent_sesiones':
        if (f['bloque_id'] != null && !bloques.contains(f['bloque_id'])) {
          falta('Falta el bloque de la sesión.');
        }
      case 'hab_bici_perfil':
        if (f['bicicleta_activa_id'] != null &&
            !hay('hab_bici_bicicletas', f['bicicleta_activa_id'])) {
          falta('Falta la bicicleta activa del perfil.');
        }
      case 'hab_bici_mantenimientos':
        if (!hay('hab_bici_bicicletas', f['bicicleta_id'])) {
          falta('Falta la bicicleta del mantenimiento.');
        }
      case 'hab_bici_salidas':
        if (f['bicicleta_id'] != null &&
            !hay('hab_bici_bicicletas', f['bicicleta_id'])) {
          falta('Falta la bicicleta de la salida.');
        }
        if (f['bloque_id'] != null && !bloques.contains(f['bloque_id'])) {
          falta('Falta el bloque de la salida.');
        }
    }
  }

  (int, Object?) _borrar(PeticionHab p) {
    final filtro = p.uri.queryParameters['id'];
    if (filtro == null || !filtro.startsWith('eq.')) {
      throw _ErrorServidor('22023', 'Falta el filtro id.');
    }
    final id = filtro.substring(3);
    final persona = p.sujeto;
    void quitar(String tabla, bool Function(Map<String, Object?>) donde) =>
        filas[tabla]?.removeWhere(
          (k, v) => k.startsWith('$persona|') && donde(v),
        );
    quitar(p.tabla, (v) => v['id'] == id);
    switch (p.tabla) {
      case 'hab_ent_sesiones':
        quitar('hab_ent_series', (v) => v['sesion_id'] == id);
      case 'hab_bici_bicicletas':
        // on delete cascade (mantenimientos) y set null (salidas y perfil).
        quitar('hab_bici_mantenimientos', (v) => v['bicicleta_id'] == id);
        for (final t in ['hab_bici_salidas']) {
          for (final e in (filas[t] ?? {}).entries) {
            if (e.key.startsWith('$persona|') && e.value['bicicleta_id'] == id) {
              e.value['bicicleta_id'] = null;
            }
          }
        }
        for (final e in (filas['hab_bici_perfil'] ?? {}).entries) {
          if (e.key.startsWith('$persona|') &&
              e.value['bicicleta_activa_id'] == id) {
            e.value['bicicleta_activa_id'] = null;
          }
        }
    }
    return (HttpStatus.noContent, null);
  }
}

class _ErrorServidor implements Exception {
  _ErrorServidor(this.codigo, this.mensaje, {this.estado = 400});
  final String codigo;
  final String mensaje;
  final int estado;
}
