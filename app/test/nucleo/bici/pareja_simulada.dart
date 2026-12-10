/// PostgREST simulado del **modo pareja o equipo de la bicicleta** (migración
/// `20261157000000_habitos_bici_pareja.sql`): las funciones `hab_pareja_*` y la
/// tabla `hab_bici_salida_compartida`, con las reglas del servidor que importan a
/// la app:
///
/// - **Consentimiento de los dos:** una fila por persona (`concedido` a otra
///   persona del hogar); el vínculo es vigente solo si las dos se apuntan, ninguna
///   está revocada y las dos tienen Hábitos ([sinHabitos]).
/// - **Escribir** (`POST ?on_conflict=persona_id,fecha`, `merge-duplicates`):
///   - `on_conflict` distinto de `persona_id,fecha` → **42P10**;
///   - `persona_id`, `hogar_id`, `pareja_persona_id` o `actualizado_en` →
///     **42501**; una columna que no existe (`ruta`, `lat`…) → **42703**;
///   - sin Hábitos → 42501; **sin vínculo vigente → 55000**
///     («Falta el consentimiento de los dos…»);
///   - falta un campo → **23502**; duración fuera de 30 a 720 → **23514**;
///     más de 400 filas → **54000**;
///   - la llave es **persona y día**: el mismo día de dos personas **no choca**;
///     el último gana por `modificado_en`.
/// - **Leer** (`GET`): solo las filas de la propia persona con su pareja vigente
///   y las de su pareja vigente (RLS); sin vínculo, lista vacía. Las horas vuelven
///   como `HH:MM:SS`, como PostgreSQL.
/// - **Borrar** (`DELETE`): solo lo propio, **con filtro** (sin filtro: 21000,
///   como `safeupdate`).
/// - **Revocar, rechazar y cambiar de pareja** cierran el vínculo y **borran lo
///   compartido de las dos**.
library;

import 'dart:io';

import 'package:gravity/nucleo/cola/contrato_pareja_bici.dart';

/// Una respuesta del simulador: estado HTTP y cuerpo JSON (o `null`).
typedef RespuestaParejaSimulada = (int, Object?);

class ErrorParejaSimulado implements Exception {
  ErrorParejaSimulado(this.codigo, this.mensaje, {this.estado = 400});
  final String codigo;
  final String mensaje;
  final int estado;
}

class _Consentimiento {
  _Consentimiento(this.con);
  String con;
  bool revocado = false;
  DateTime desde = DateTime.utc(2026, 12, 8, 9);
}

class ParejaSimulada {
  /// Nombre visible de cada persona (todas son del mismo hogar).
  final Map<String, String> nombres = {};

  /// Personas con Hábitos y membresía vigente. Las demás (cuenta maestra,
  /// cuidador, Hogar, baja) reciben 42501.
  final Set<String> conHabitos = {};

  final Map<String, _Consentimiento> _consentimientos = {};

  /// `persona|fecha` → fila (con `persona_id`, `pareja_persona_id`…).
  final Map<String, Map<String, Object?>> salidas = {};

  /// Tope de filas por persona (400 en el servidor).
  int tope = 400;

  /// Da de alta una persona del hogar con Hábitos.
  void persona(String id, String nombre, {bool habitos = true}) {
    nombres[id] = nombre;
    if (habitos) conHabitos.add(id);
  }

  /// Un consentimiento que **ya existe** en el servidor (para armar casos).
  void consentir(String persona, String con) {
    _consentimientos[persona] = _Consentimiento(con);
  }

  bool tieneConsentimiento(String persona) =>
      _consentimientos[persona] != null && !_consentimientos[persona]!.revocado;

  /// A quién concedió [persona] (vigente), o `null`.
  String? concedidoA(String persona) =>
      tieneConsentimiento(persona) ? _consentimientos[persona]!.con : null;

  /// La pareja **vigente** de [persona] (las dos se apuntan, ninguna revocada,
  /// las dos con Hábitos), o `null`.
  String? parejaDe(String persona) {
    final a = _consentimientos[persona];
    if (a == null || a.revocado) return null;
    final b = _consentimientos[a.con];
    if (b == null || b.revocado || b.con != persona) return null;
    if (!conHabitos.contains(persona) || !conHabitos.contains(a.con)) {
      return null;
    }
    return a.con;
  }

  /// Filas compartidas por [persona] (en el servidor).
  List<Map<String, Object?>> deLaPersona(String persona) => [
    for (final f in salidas.values)
      if (f['persona_id'] == persona) f,
  ];

  void _cerrar(String a, String b) {
    for (final p in [a, b]) {
      final c = _consentimientos[p];
      final otro = p == a ? b : a;
      if (c != null && !c.revocado && c.con == otro) c.revocado = true;
    }
    salidas.removeWhere(
      (_, f) =>
          (f['persona_id'] == a && f['pareja_persona_id'] == b) ||
          (f['persona_id'] == b && f['pareja_persona_id'] == a),
    );
  }

  void _exigirHabitos(String yo) {
    if (!conHabitos.contains(yo)) {
      throw ErrorParejaSimulado(
        '42501',
        'Sin Hábitos en este hogar.',
        estado: 403,
      );
    }
  }

  void _exigirPermiso(Object? permiso) {
    if (permiso != 'bici_salida') {
      throw ErrorParejaSimulado('22023', 'El permiso es bici_salida.');
    }
  }

  // ------------------------------------------------------------------- RPC

  RespuestaParejaSimulada rpc(
    String funcion,
    String yo,
    Map<String, Object?> p,
  ) {
    switch (funcion) {
      case 'hab_pareja_candidatas':
        _exigirHabitos(yo);
        final ids = conHabitos.where((i) => i != yo).toList()
          ..sort((a, b) => nombres[a]!.compareTo(nombres[b]!));
        return (
          HttpStatus.ok,
          [
            for (final i in ids) {'persona_id': i, 'nombre': nombres[i]},
          ],
        );
      case 'hab_pareja_estado':
        _exigirHabitos(yo);
        _exigirPermiso(p['p_permiso'] ?? 'bici_salida');
        final pareja = parejaDe(yo);
        final mia = _consentimientos[yo];
        return (
          HttpStatus.ok,
          {
            'permiso': 'bici_salida',
            'vigente': pareja != null,
            'pareja': pareja == null
                ? null
                : {'persona_id': pareja, 'nombre': nombres[pareja]},
            'mi_concesion': mia == null || mia.revocado
                ? null
                : {
                    'persona_id': mia.con,
                    'nombre': nombres[mia.con],
                    'desde': mia.desde.toIso8601String(),
                  },
            'ofertas': [
              for (final e in _consentimientos.entries)
                if (e.value.con == yo &&
                    !e.value.revocado &&
                    e.key != pareja &&
                    conHabitos.contains(e.key))
                  {
                    'persona_id': e.key,
                    'nombre': nombres[e.key],
                    'desde': e.value.desde.toIso8601String(),
                  },
            ],
          },
        );
      case 'hab_pareja_conceder':
        _exigirHabitos(yo);
        _exigirPermiso(p['p_permiso']);
        final con = p['p_con_persona'];
        if (con is! String || con == yo || !conHabitos.contains(con)) {
          throw ErrorParejaSimulado(
            '22023',
            'Esa persona no puede ser tu pareja en Hábitos.',
          );
        }
        final ant = _consentimientos[yo];
        if (ant != null && !ant.revocado && ant.con == con) {
          return (HttpStatus.noContent, null); // idempotente
        }
        if (ant != null && !ant.revocado) _cerrar(yo, ant.con);
        salidas.removeWhere((_, f) => f['persona_id'] == yo);
        _consentimientos[yo] = _Consentimiento(con);
        return (HttpStatus.noContent, null);
      case 'hab_pareja_revocar':
        _exigirHabitos(yo);
        _exigirPermiso(p['p_permiso']);
        final c = _consentimientos[yo];
        if (c != null) _cerrar(yo, c.con);
        salidas.removeWhere((_, f) => f['persona_id'] == yo);
        return (HttpStatus.noContent, null);
      case 'hab_pareja_rechazar':
        _exigirHabitos(yo);
        _exigirPermiso(p['p_permiso']);
        final de = p['p_de_persona'];
        if (de is String && de != yo) _cerrar(yo, de);
        return (HttpStatus.noContent, null);
      case 'hab_borrar_mis_datos':
        // Solo lo del modo pareja (`hab_borrar_datos_de`): `bicicleta` borra lo
        // que la persona compartió y deja su consentimiento; `todo` además borra
        // sus consentimientos, los que le concedieron y lo que otros compartieron
        // con ella.
        _exigirHabitos(yo);
        final alcance = p['p_alcance'];
        if (alcance == 'bicicleta' || alcance == 'todo') {
          salidas.removeWhere((_, f) => f['persona_id'] == yo);
        }
        if (alcance == 'todo') {
          salidas.removeWhere((_, f) => f['pareja_persona_id'] == yo);
          _consentimientos.removeWhere((k, v) => k == yo || v.con == yo);
        }
        return (HttpStatus.noContent, null);
      case 'hab_pareja_actual':
        return (HttpStatus.ok, parejaDe(yo));
      default:
        throw ErrorParejaSimulado('42883', 'No existe la función $funcion.');
    }
  }

  // ----------------------------------------------------------------- tabla

  static const _grantInsert = {
    'fecha',
    'inicio',
    'duracion_prevista_min',
    'modificado_en',
  };
  static const _delServidor = {
    'persona_id',
    'hogar_id',
    'pareja_persona_id',
    'actualizado_en',
  };

  /// `POST ?on_conflict=…` con `Prefer: resolution=merge-duplicates`.
  RespuestaParejaSimulada subir({
    required String yo,
    required String? onConflict,
    required String prefer,
    required Map<String, Object?> fila,
  }) {
    if (!prefer.contains('resolution=merge-duplicates')) {
      throw ErrorParejaSimulado(
        '23505',
        'Se esperaba un upsert (merge-duplicates).',
        estado: 409,
      );
    }
    if (onConflict != 'persona_id,fecha') {
      throw ErrorParejaSimulado(
        '42P10',
        'there is no unique or exclusion constraint matching the ON CONFLICT '
            'specification ($onConflict no es la llave de '
            '$tablaSalidaCompartida; es persona_id,fecha)',
      );
    }
    for (final k in fila.keys) {
      if (_grantInsert.contains(k)) continue;
      if (_delServidor.contains(k)) {
        throw ErrorParejaSimulado(
          '42501',
          'permission denied for table $tablaSalidaCompartida ($k)',
          estado: 403,
        );
      }
      throw ErrorParejaSimulado(
        '42703',
        'column "$k" of relation "$tablaSalidaCompartida" does not exist',
      );
    }
    _exigirHabitos(yo);
    final pareja = parejaDe(yo);
    if (pareja == null) {
      throw ErrorParejaSimulado(
        '55000',
        'Falta el consentimiento de los dos para compartir tu salida con tu '
            'pareja.',
        estado: 409,
      );
    }
    for (final c in [
      'fecha',
      'inicio',
      'duracion_prevista_min',
      'modificado_en',
    ]) {
      if (fila[c] == null) {
        throw ErrorParejaSimulado(
          '23502',
          'null value in column "$c" of relation "$tablaSalidaCompartida" '
              'violates not-null constraint',
        );
      }
    }
    final dur = fila['duracion_prevista_min'];
    if (dur is! int || dur < 30 || dur > 720) {
      throw ErrorParejaSimulado(
        '23514',
        'new row violates check constraint '
            '"hab_bici_salida_compartida_duracion_prevista_min_check"',
        estado: 409,
      );
    }
    final clave = '$yo|${fila['fecha']}';
    final existente = salidas[clave];
    if (existente != null) {
      final nuevo = DateTime.parse(fila['modificado_en']! as String);
      final viejo = DateTime.parse(existente['modificado_en']! as String);
      if (nuevo.isBefore(viejo)) return (HttpStatus.created, null);
    } else if (deLaPersona(yo).length >= tope) {
      throw ErrorParejaSimulado(
        '54000',
        'Se llegó al tope de $tope filas en $tablaSalidaCompartida.',
      );
    }
    salidas[clave] = {
      'persona_id': yo,
      'pareja_persona_id': pareja,
      'fecha': fila['fecha'],
      // PostgreSQL devuelve `time` con segundos.
      'inicio': _conSegundos(fila['inicio']! as String),
      'duracion_prevista_min': fila['duracion_prevista_min'],
      'modificado_en': fila['modificado_en'],
    };
    return (HttpStatus.created, null);
  }

  static String _conSegundos(String hora) =>
      RegExp(r'^\d\d:\d\d$').hasMatch(hora) ? '$hora:00' : hora;

  /// `GET` con filtros `persona_id=eq.`, `fecha=gte.|eq.|lte.`, `select`, `order`
  /// y `limit`. Lo que ve cada quien lo decide la regla de lectura (RLS).
  RespuestaParejaSimulada leer({
    required String yo,
    required Map<String, String> consulta,
  }) {
    _exigirHabitos(yo);
    final miPareja = parejaDe(yo);
    var filas = [
      for (final f in salidas.values)
        if (miPareja != null &&
            ((f['persona_id'] == yo && f['pareja_persona_id'] == miPareja) ||
                (f['persona_id'] == miPareja && f['pareja_persona_id'] == yo)))
          f,
    ];
    consulta.forEach((k, v) {
      if (k == 'select' || k == 'order' || k == 'limit') return;
      final i = v.indexOf('.');
      final op = v.substring(0, i);
      final valor = v.substring(i + 1);
      filas = [
        for (final f in filas)
          if (switch (op) {
            'eq' => '${f[k]}' == valor,
            'gte' => '${f[k]}'.compareTo(valor) >= 0,
            'lte' => '${f[k]}'.compareTo(valor) <= 0,
            _ => throw ErrorParejaSimulado('PGRST100', 'Operador $op.'),
          })
            f,
      ];
    });
    filas.sort((a, b) => '${a['fecha']}'.compareTo('${b['fecha']}'));
    final limite = int.tryParse(consulta['limit'] ?? '');
    if (limite != null && filas.length > limite) {
      filas = filas.sublist(0, limite);
    }
    final columnas = consulta['select']?.split(',');
    return (
      HttpStatus.ok,
      [
        for (final f in filas)
          if (columnas == null || columnas.contains('*'))
            {...f}
          else
            {for (final c in columnas) c: f[c]},
      ],
    );
  }

  /// `DELETE` con filtro (`fecha=eq.` o `persona_id=eq.`): solo lo propio.
  RespuestaParejaSimulada borrar({
    required String yo,
    required Map<String, String> consulta,
  }) {
    final filtros = {
      for (final e in consulta.entries)
        if (e.key == 'fecha' || e.key == 'persona_id') e.key: e.value,
    };
    if (filtros.isEmpty) {
      throw ErrorParejaSimulado('21000', 'DELETE requires a WHERE clause');
    }
    salidas.removeWhere((_, f) {
      if (f['persona_id'] != yo) return false; // la política de borrado
      return filtros.entries.every((e) {
        final valor = e.value.startsWith('eq.')
            ? e.value.substring(3)
            : e.value;
        return '${f[e.key]}' == valor;
      });
    });
    return (HttpStatus.noContent, null);
  }
}
