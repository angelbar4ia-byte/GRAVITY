// Servidor simulado del presupuesto de comida simple (migraciones 20261168 a
// 20261170, 20261172, 20261174 y 20261175 -tienda y unidad opcionales de la lista-): un servidor HTTP real (`dart:io`) que habla lo mínimo de PostgREST
// y aplica las reglas de las funciones del servidor.
//
// - **Contrato real:** las firmas (nombre de función, de parámetros y cuáles
//   tienen valor por omisión) se sacan de las migraciones. Una función que no
//   existe o un parámetro de más o de menos da `PGRST202`, como PostgREST.
// - **Reglas de las funciones:** permisos por cuenta (`ali_puede_simple`),
//   validaciones (`22023`), idempotencia (`ya_estaba`), `P0002` si el producto no
//   existe, `23505` si el id es de otra persona, vínculo con el movimiento (suma
//   exacta, un solo movimiento). Los mensajes son los de las migraciones.
// - **Cerrar la compra** (`ali_registrar_lote_simple`, 20261172): gasto y vínculo
//   en una sola operación (todo o nada), idempotente por `p_movimiento_id`
//   (`ya_estaba`), con `p_monto_esperado` (`AL001`) y los códigos estables
//   `AL001` a `AL010` con la clave de la migración en `message`. `FN001` y
//   `AL010` (que dependen de otra sesión) se fuerzan con [fallar].
// - **Lecturas:** las tablas por `GET` (la RLS: sin permiso, ninguna fila) y el
//   resumen con el dominio.
// - Errores forzados por función, respuestas perdidas y servidor caído.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:alimentacion_dominio/alimentacion_dominio.dart' as dom;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'firmas_presupuesto.dart';
import 'postgrest_simulado.dart' show ErrorForzado, PeticionRecibida, sesionJson;

class _Error implements Exception {
  _Error(this.codigo, this.mensaje, {this.estado = 400});
  final String codigo;
  final String mensaje;
  final int estado;
}

class ServidorPresupuestoSimulado {
  ServidorPresupuestoSimulado._(this._servidor, this.hogarId, this.ahora)
    : firmas = firmasDelPresupuesto() {
    _servidor.listen(_atender);
  }

  static Future<ServidorPresupuestoSimulado> iniciar({
    String hogarId = 'hogar-1',
    DateTime Function()? ahora,
  }) async => ServidorPresupuestoSimulado._(
    await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    hogarId,
    ahora ?? DateTime.now,
  );

  final HttpServer _servidor;
  final String hogarId;
  final DateTime Function() ahora;
  final Map<String, FirmaSql> firmas;

  String get url => 'http://127.0.0.1:${_servidor.port}';

  /// Cuenta de Alimentación de cada persona (por el `sub` del JWT):
  /// `dueno`, `pareja`, `maestra`, `familiar`, `cuidador` o `casa`.
  final Map<String, String> cuentas = {};

  /// Bandera del servidor `hogar_conexion_papa` (D32).
  bool papaConectado = false;

  /// Personas que NO escriben en el libro de la casa (la pareja puede no ser
  /// miembro de ese libro): `ali_registrar_lote_simple` les da `42501`.
  final Set<String> sinEscribirEnElLibro = {};

  /// Las filas de `ali_lista_simple` y de `ali_presupuesto_semanal`.
  final List<Map<String, Object?>> lista = [];
  final List<Map<String, Object?>> montos = [];

  /// Otras tablas que la app lee (`ali_ajustes`, `fin_libros`, `fin_cuentas`,
  /// `fin_categorias`, `personas`, `ali_compras`, `ali_ingredientes`).
  final Map<String, List<Map<String, Object?>>> tablas = {};

  /// Gastos que la app escribió en `fin_movimientos` (id → fila).
  final Map<String, Map<String, Object?>> movimientos = {};

  /// Lo que el menú por ingrediente aporta al resumen (centavos).
  int menuGastado = 0;
  int menuPorComprar = 0;

  /// Se ejecuta una sola vez justo antes de atender el próximo cierre de la
  /// compra (`ali_registrar_lote_simple`): sirve para cambiar el servidor en
  /// medio (otro equipo, un libro nuevo) y provocar `AL007`.
  void Function()? alRecibirCierre;

  /// Todas las peticiones que llegaron, en orden.
  final List<PeticionRecibida> peticiones = [];

  /// Llamadas a funciones, en orden: `(función, parámetros)`.
  final List<(String, Map<String, Object?>)> llamadas = [];

  final Map<String, List<ErrorForzado>> _errores = {};

  /// Cuántas de las siguientes peticiones se atienden pero la respuesta se
  /// pierde (el servidor guardó, el cliente no lo supo).
  int perderRespuestas = 0;

  /// `true`: responde 503 sin cuerpo de PostgREST (servidor caído).
  bool caido = false;

  Future<void> cerrar() => _servidor.close(force: true);

  Future<SupabaseClient> cliente(String uid) async {
    final c = SupabaseClient(
      url,
      'llave-publica-de-prueba',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    await c.auth.recoverSession(sesionJson(uid));
    return c;
  }

  /// La siguiente petición a [nombre] (función o tabla) recibe [error].
  void fallar(String nombre, ErrorForzado error, {int veces = 1}) {
    (_errores[nombre] ??= []).addAll([for (var i = 0; i < veces; i++) error]);
  }

  List<String> get funcionesLlamadas => [for (final l in llamadas) l.$1];

  /// Lo mínimo del libro de la casa para cerrar una compra: el libro elegido,
  /// una cuenta de efectivo y la cuenta de gasto de la categoría «Alimentación».
  ///
  /// [guardado] `false` deja `ali_ajustes` sin `libro_casa_id` (todavía no se
  /// elige). [otrosLibros] agrega más libros: `{id, nombre, tipo, activo}`
  /// (`tipo` `compartido` por omisión), cada uno con su cuenta de efectivo
  /// `caja-<id>`.
  void sembrarLibroDeLaCasa({
    bool guardado = true,
    List<Map<String, Object?>> otrosLibros = const [],
    bool conLibroCasa = true,
  }) {
    tablas['ali_ajustes'] = [
      if (guardado) {'hogar_id': hogarId, 'libro_casa_id': 'libro-casa'},
    ];
    tablas['fin_libros'] = [
      if (conLibroCasa)
        {
          'id': 'libro-casa',
          'nombre': 'Casa',
          'tipo': 'compartido',
          'activo': true,
        },
      for (final l in otrosLibros)
        {'tipo': 'compartido', 'activo': true, ...l},
    ];
    tablas['fin_cuentas'] = [
      if (conLibroCasa)
        {
          'id': 'caja',
          'libro_id': 'libro-casa',
          'nombre': 'Efectivo',
          'tipo': 'efectivo',
          'estado': 'activa',
          'clase': 'activo',
        },
      for (final l in otrosLibros)
        {
          'id': 'caja-${l['id']}',
          'libro_id': l['id'],
          'nombre': 'Efectivo ${l['nombre']}',
          'tipo': 'efectivo',
          'estado': 'activa',
          'clase': 'activo',
        },
    ];
    tablas['fin_categorias'] = [
      {
        'id': 'cat-ali',
        'nivel': 1,
        'es_del_sistema': true,
        'nombre': 'Alimentación',
        'cuenta_gasto_id': 'gasto-ali',
      },
    ];
  }

  // ------------------------------------------------------------- servidor

  Future<void> _atender(HttpRequest peticion) async {
    final texto = await utf8.decodeStream(peticion);
    final encabezados = <String, String>{};
    peticion.headers.forEach((n, v) => encabezados[n] = v.join(','));
    final cuerpo = texto.isEmpty ? null : jsonDecode(texto);
    final recibida = PeticionRecibida(
      peticion.method,
      peticion.uri,
      encabezados,
      cuerpo,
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
    final nombre = recibida.tabla;
    final forzados = _errores[nombre];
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
      final resultado = peticion.uri.path.contains('/rpc/')
          ? _funcion(recibida)
          : peticion.method == 'GET'
          ? (HttpStatus.ok, _leer(recibida))
          : _escribir(recibida);
      if (perderRespuestas > 0) {
        perderRespuestas--;
        final socket = await peticion.response.detachSocket(
          writeHeaders: false,
        );
        socket.destroy();
        return;
      }
      await responder(resultado.$1, resultado.$2);
    } on _Error catch (e) {
      await responder(e.estado, {
        'code': e.codigo,
        'message': e.mensaje,
        'details': null,
        'hint': null,
      });
    }
  }

  // ---------------------------------------------------------------- lecturas

  List<Object?> _leer(PeticionRecibida p) {
    final quien = p.sujeto;
    switch (p.tabla) {
      case 'ali_lista_simple':
        return puede(quien, 'ver_lista') ? [...lista] : [];
      case 'ali_presupuesto_semanal':
        // La RLS: dueño y pareja leen el del hogar y el propio; la maestra, los
        // de todas las personas; el familiar, la cuidadora y Casa, ninguno.
        final cuenta = cuentas[quien];
        return puede(quien, 'ver_cifras')
            ? [
                for (final m in montos)
                  if (m['persona_id'] == null ||
                      cuenta == 'maestra' ||
                      m['persona_id'] == quien)
                    m,
              ]
            : [];
      default:
        return [...?tablas[p.tabla]];
    }
  }

  (int, Object?) _escribir(PeticionRecibida p) {
    if (p.tabla == 'fin_movimientos' && p.metodo == 'POST') {
      final fila = (p.cuerpo as Map).cast<String, Object?>();
      final id = '${fila['id']}';
      if (!movimientos.containsKey(id)) {
        // Lo que pone el servidor: el libro de la cuenta de origen.
        final cuenta = [
          ...?tablas['fin_cuentas'],
        ].where((c) => c['id'] == fila['cuenta_origen_id']).firstOrNull;
        movimientos[id] = {...fila, 'libro_origen_id': cuenta?['libro_id']};
      }
      return (201, null);
    }
    if (p.tabla == 'ali_ajustes' && p.metodo == 'POST') {
      // `ali_ajustes`: la RLS de escritura es solo del dueño y el trigger
      // `ali_ajustes_validar` pide un libro compartido y activo.
      if (cuentas[p.sujeto] != 'dueno') {
        throw _Error(
          '42501',
          'new row violates row-level security policy for table "ali_ajustes"',
          estado: 403,
        );
      }
      final filas = p.cuerpo is List
          ? [for (final f in p.cuerpo as List) (f as Map).cast<String, Object?>()]
          : [(p.cuerpo as Map).cast<String, Object?>()];
      for (final f in filas) {
        final libro = [...?tablas['fin_libros']]
            .where((l) => l['id'] == f['libro_casa_id'])
            .firstOrNull;
        if (libro == null ||
            libro['tipo'] != 'compartido' ||
            libro['activo'] == false) {
          throw _Error(
            '22023',
            'El libro de la casa debe ser un libro compartido activo del hogar.',
          );
        }
        tablas['ali_ajustes'] = [
          for (final a in [...?tablas['ali_ajustes']])
            if (a['hogar_id'] != f['hogar_id']) a,
          {'hogar_id': f['hogar_id'], 'libro_casa_id': f['libro_casa_id']},
        ];
      }
      return (201, null);
    }
    throw _Error('42501', 'Sin permiso para escribir ${p.tabla}.', estado: 403);
  }

  // ---------------------------------------------------------------- permisos

  /// `ali_puede_simple`: la tabla de la sección 5 de la especificación.
  bool puede(String persona, String accion) {
    final q = cuentas[persona];
    if (q == null) return false;
    final fam = q == 'familiar' && papaConectado;
    const tres = {'dueno', 'pareja', 'maestra'};
    return switch (accion) {
      'ver_lista' || 'ver_indicador' => tres.contains(q) || fam,
      'ver_cifras' => tres.contains(q),
      'fijar_monto' || 'marcar' => q == 'dueno' || q == 'pareja',
      'agregar' => q == 'dueno' || q == 'pareja' || fam,
      _ => false,
    };
  }

  // --------------------------------------------------------------- funciones

  (int, Object?) _funcion(PeticionRecibida p) {
    final nombre = p.tabla;
    final params = ((p.cuerpo as Map?) ?? const {}).cast<String, Object?>();
    final firma = firmas[nombre];
    // PostgREST busca la función por su nombre y los NOMBRES de los parámetros
    // que llegan: de más, de menos o inexistente da PGRST202.
    if (firma == null ||
        !firma.nombres.containsAll(params.keys) ||
        !params.keys.toSet().containsAll(firma.sinDefault)) {
      throw _Error(
        'PGRST202',
        'Could not find the function public.$nombre(${params.keys.join(', ')}) in the schema cache',
        estado: 404,
      );
    }
    llamadas.add((nombre, params));
    final quien = p.sujeto;
    return (HttpStatus.ok, switch (nombre) {
      'ali_fijar_monto_semanal' => _fijar(quien, params),
      'ali_quitar_monto_semanal' => _quitar(quien, params),
      'ali_agregar_item_simple' => _agregar(quien, params),
      'ali_editar_item_simple' => _editar(quien, params),
      'ali_borrar_item_simple' => _borrar(quien, params),
      'ali_marcar_item_simple' => _marcar(quien, params),
      'ali_regresar_item_simple' => _regresar(quien, params),
      'ali_vincular_lote_simple' => _vincular(quien, params),
      'ali_registrar_lote_simple' => _registrarLote(quien, params),
      'ali_fijar_libro_casa' => _fijarLibroCasa(quien, params),
      'ali_resumen_presupuesto_simple' => _resumen(quien, params),
      'ali_estado_presupuesto_simple' =>
        _resumen(quien, params, indicador: true)['estado'],
      _ => throw _Error('PGRST202', 'No existe $nombre', estado: 404),
    });
  }

  Never _rechazar(String codigo, String mensaje) =>
      throw _Error(codigo, mensaje, estado: codigo == '42501' ? 403 : 400);

  DateTime get _hoy => dom.soloDia(ahora());

  DateTime _fecha(Object? v) => dom.soloDia(DateTime.parse('$v'));

  String _fechaSql(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  void _exigir(String quien, String accion, String mensaje) {
    if (!puede(quien, accion)) _rechazar('42501', mensaje);
  }

  Map<String, Object?> _fijar(String quien, Map<String, Object?> p) {
    _exigir(quien, 'fijar_monto', 'Tu cuenta no fija el monto de comida.');
    final persona = p['p_persona_id'] as String?;
    if (persona != null && persona != quien) {
      _rechazar('42501', 'El monto de una persona solo lo fija ella.');
    }
    final semana = _fecha(p['p_semana']);
    if (!dom.esLunes(semana)) {
      _rechazar('22023', 'La semana empieza en lunes.');
    }
    if (semana.isBefore(_hoy.subtract(const Duration(days: 1100))) ||
        semana.isAfter(_hoy.add(const Duration(days: 1100)))) {
      _rechazar(
        '22023',
        'La semana está fuera de lo permitido (unos tres años alrededor de hoy).',
      );
    }
    final monto = p['p_monto_centavos'];
    if (monto is! int || monto < 1 || monto > 100000000) {
      _rechazar(
        '22023',
        'El monto semanal va en centavos, mayor que cero y de hasta \$1,000,000.00.',
      );
    }
    final umbralPedido = p['p_umbral_cerca_pb'];
    if (umbralPedido != null &&
        (umbralPedido is! int || umbralPedido < 0 || umbralPedido > 5000)) {
      _rechazar(
        '22023',
        'El umbral de «Ya casi» va de 0 a 5000 puntos base del monto (1000 = 10 %).',
      );
    }
    // El umbral se hereda con el monto: el de esa semana, si no el del último
    // monto anterior del mismo ámbito, si no 10 %.
    final heredado = ([
      for (final m in montos)
        if (m['persona_id'] == persona &&
            (m['semana']! as String).compareTo(_fechaSql(semana)) <= 0)
          m,
    ]..sort((a, b) => '${b['semana']}'.compareTo('${a['semana']}')))
        .firstOrNull?['umbral_cerca_pb'];
    montos.removeWhere(
      (m) => m['persona_id'] == persona && m['semana'] == _fechaSql(semana),
    );
    final fila = <String, Object?>{
      'id': 'monto-${montos.length + 1}',
      'hogar_id': hogarId,
      'persona_id': persona,
      'semana': _fechaSql(semana),
      'monto_centavos': monto,
      'umbral_cerca_pb': umbralPedido ?? heredado ?? 1000,
    };
    montos.add(fila);
    return fila;
  }

  Map<String, Object?> _quitar(String quien, Map<String, Object?> p) {
    _exigir(quien, 'fijar_monto', 'Tu cuenta no quita el monto de comida.');
    final persona = p['p_persona_id'] as String?;
    if (persona != null && persona != quien) {
      _rechazar('42501', 'El monto de una persona solo lo quita ella.');
    }
    final semana = _fecha(p['p_semana']);
    if (!dom.esLunes(semana)) {
      _rechazar('22023', 'La semana empieza en lunes.');
    }
    if (semana.isBefore(dom.lunesDe(_hoy))) {
      _rechazar(
        '22023',
        'El monto de una semana pasada no se quita: ya se vio y cambiaría lo que se definió. Fija otro si hace falta.',
      );
    }
    final antes = montos.length;
    montos.removeWhere(
      (m) => m['persona_id'] == persona && m['semana'] == _fechaSql(semana),
    );
    return {
      'quitado': montos.length != antes,
      'semana': _fechaSql(semana),
      'persona_id': persona,
    };
  }

  String _validarItem(String? nombre, Object? cantidad, Object? precio) {
    final limpio = (nombre ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (limpio.isEmpty) {
      _rechazar('22023', 'Escribe el nombre del producto.');
    }
    if (limpio.length > 80) {
      _rechazar('22023', 'El nombre del producto es de hasta 80 caracteres.');
    }
    if (cantidad is! int || cantidad < 1 || cantidad > 9999999) {
      _rechazar(
        '22023',
        'La cantidad es mayor que cero y de hasta 9,999.999.',
      );
    }
    if (precio != null && (precio is! int || precio < 1 || precio > 10000000)) {
      _rechazar(
        '22023',
        'El precio va en centavos, mayor que cero y de hasta \$100,000.00. Sin precio, déjalo vacío.',
      );
    }
    return limpio;
  }

  /// `ali8s_normalizar_comercio` (20261175): nulo se queda nulo; recorta y junta
  /// espacios; 1 a 60 caracteres; sin control ni invisibles. Vacío o solo
  /// espacios NO es nulo: `22023`. No adivina mayúsculas: «Bodega» y «bodega»
  /// son tiendas distintas.
  String? _comercio(Object? crudo) {
    if (crudo == null) return null;
    final c = crudo is String ? crudo : '$crudo';
    final limpio = c.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (limpio.isEmpty) {
      _rechazar(
        '22023',
        'Escribe el nombre de la tienda o déjalo sin indicar.',
      );
    }
    if (limpio.length > 60) {
      _rechazar('22023', 'La tienda es de hasta 60 caracteres.');
    }
    if (RegExp(
      '[\\u0000-\\u001F\\u007F-\\u009F\\u200B-\\u200F\\u2028-\\u202E'
      '\\u2060-\\u2064\\uFEFF]',
    ).hasMatch(limpio)) {
      _rechazar('22023', 'La tienda no lleva caracteres de control ni invisibles.');
    }
    return limpio;
  }

  static const _unidades = {
    'kg',
    'g',
    'l',
    'ml',
    'pieza',
    'paquete',
    'caja',
    'botella',
    'lata',
    'docena',
    'manojo',
    'bolsa',
    'rollo',
  };

  /// `ali8s_normalizar_unidad` (20261175): conjunto cerrado; minúsculas y
  /// recortada; nulo se queda nulo; lo demás (también vacío) es `22023`.
  String? _unidad(Object? crudo) {
    if (crudo == null) return null;
    final u = '$crudo'.trim().toLowerCase();
    if (!_unidades.contains(u)) {
      _rechazar(
        '22023',
        'La unidad debe ser kg, g, l, ml, pieza, paquete, caja, botella, lata, docena, manojo, bolsa o rollo.',
      );
    }
    return u;
  }

  /// Poner y quitar lo mismo en la misma llamada: `22023`.
  void _exigirUnaCosa(Map<String, Object?> p) {
    if ((p['p_quitar_comercio'] == true && p['p_comercio'] != null) ||
        (p['p_quitar_unidad'] == true && p['p_unidad'] != null)) {
      _rechazar(
        '22023',
        'Indica la tienda o la unidad, o quítalas; no las dos cosas.',
      );
    }
  }

  DateTime _momento(Object? en) {
    if (en == null) return ahora();
    final t = DateTime.parse('$en');
    if (t.isAfter(ahora().add(const Duration(days: 1))) ||
        t.isBefore(ahora().subtract(const Duration(days: 90)))) {
      _rechazar(
        '22023',
        'La fecha del producto está fuera de lo permitido (hasta 90 días atrás).',
      );
    }
    return t;
  }

  Map<String, Object?>? _fila(Object? id) =>
      lista.where((f) => f['id'] == id).firstOrNull;

  Map<String, Object?> _conTotal(Map<String, Object?> f) {
    final precio = f['precio_unitario_centavos'] as int?;
    f['total_centavos'] = precio == null
        ? null
        : dom.totalDeRenglon(precio, f['cantidad_milesimas']! as int);
    return f;
  }

  Map<String, Object?> _agregar(String quien, Map<String, Object?> p) {
    _exigir(quien, 'agregar', 'Tu cuenta no agrega productos a la lista.');
    final nombre = _validarItem(
      p['p_nombre'] as String?,
      p['p_cantidad_milesimas'],
      p['p_precio_unitario_centavos'],
    );
    final comercio = _comercio(p['p_comercio']);
    final unidad = _unidad(p['p_unidad']);
    final en = _momento(p['p_agregado_en']);
    final semana = p['p_semana'] == null
        ? dom.lunesDe(en.toLocal())
        : _fecha(p['p_semana']);
    if (!dom.esLunes(semana)) {
      _rechazar('22023', 'La semana empieza en lunes.');
    }
    final previo = _fila(p['p_id']);
    if (previo != null) {
      if (previo['hogar_id'] != p['p_hogar_id'] ||
          previo['agregado_por'] != quien) {
        _rechazar('23505', 'El identificador del producto ya está en uso.');
      }
      return {...previo, 'ya_estaba': true};
    }
    final fila = _conTotal({
      'id': p['p_id'],
      'hogar_id': p['p_hogar_id'],
      'semana': _fechaSql(semana),
      'nombre': nombre,
      'cantidad_milesimas': p['p_cantidad_milesimas'],
      'precio_unitario_centavos': p['p_precio_unitario_centavos'],
      'agregado_por': quien,
      'agregado_en': en.toUtc().toIso8601String(),
      'comercio': comercio,
      'unidad': unidad,
      'comprado': false,
      'comprado_en': null,
      'comprado_por': null,
      'movimiento_id': null,
    });
    lista.add(fila);
    return {...fila, 'ya_estaba': false};
  }

  Map<String, Object?> _existente(String quien, Object? id) {
    final f = _fila(id);
    if (f == null || !puede(quien, 'ver_lista')) {
      _rechazar('P0002', 'El producto no existe.');
    }
    return f;
  }

  Map<String, Object?> _editar(String quien, Map<String, Object?> p) {
    final f = _existente(quien, p['p_id']);
    if (!(puede(quien, 'marcar') ||
        (puede(quien, 'agregar') && f['agregado_por'] == quien))) {
      _rechazar('42501', 'Tu cuenta solo edita los productos que agregó.');
    }
    if (f['comprado'] == true) {
      _rechazar(
        '22023',
        'Un producto comprado no se edita: regrésalo a pendiente primero.',
      );
    }
    if (p['p_quitar_precio'] == true && p['p_precio_unitario_centavos'] != null) {
      _rechazar('22023', 'Indica un precio o quítalo, no las dos cosas.');
    }
    _exigirUnaCosa(p);
    final cantidad = p['p_cantidad_milesimas'] ?? f['cantidad_milesimas'];
    final precio = p['p_quitar_precio'] == true
        ? null
        : (p['p_precio_unitario_centavos'] ?? f['precio_unitario_centavos']);
    final nombre = _validarItem(
      (p['p_nombre'] ?? f['nombre']) as String?,
      cantidad,
      precio,
    );
    final comercio = p['p_quitar_comercio'] == true
        ? null
        : (_comercio(p['p_comercio']) ?? f['comercio']);
    final unidad = p['p_quitar_unidad'] == true
        ? null
        : (_unidad(p['p_unidad']) ?? f['unidad']);
    f
      ..['nombre'] = nombre
      ..['cantidad_milesimas'] = cantidad
      ..['precio_unitario_centavos'] = precio
      ..['comercio'] = comercio
      ..['unidad'] = unidad;
    return _conTotal(f);
  }

  Object? _borrar(String quien, Map<String, Object?> p) {
    final f = _fila(p['p_id']);
    if (f == null || !puede(quien, 'ver_lista')) return false;
    if (!(puede(quien, 'marcar') ||
        (puede(quien, 'agregar') && f['agregado_por'] == quien))) {
      _rechazar('42501', 'Tu cuenta solo quita los productos que agregó.');
    }
    if (f['comprado'] == true) {
      _rechazar(
        '22023',
        'Un producto comprado no se quita: regrésalo a pendiente primero.',
      );
    }
    lista.remove(f);
    return true;
  }

  Map<String, Object?> _marcar(String quien, Map<String, Object?> p) {
    final f = _existente(quien, p['p_id']);
    _exigir(quien, 'marcar', 'Tu cuenta no marca productos como comprados.');
    _exigirUnaCosa(p);
    final precio = p['p_precio_unitario_centavos'] ?? f['precio_unitario_centavos'];
    final cantidad = p['p_cantidad_milesimas'] ?? f['cantidad_milesimas'];
    _validarItem('${f['nombre']}', cantidad, precio);
    final comercio = p['p_quitar_comercio'] == true
        ? null
        : (_comercio(p['p_comercio']) ?? f['comercio']);
    final unidad = p['p_quitar_unidad'] == true
        ? null
        : (_unidad(p['p_unidad']) ?? f['unidad']);
    if (f['comprado'] == true) {
      final mismoMomento =
          p['p_comprado_en'] == null ||
          DateTime.parse('${p['p_comprado_en']}').toUtc() ==
              DateTime.parse('${f['comprado_en']}').toUtc();
      if (f['comprado_por'] == quien &&
          precio == f['precio_unitario_centavos'] &&
          cantidad == f['cantidad_milesimas'] &&
          comercio == f['comercio'] &&
          unidad == f['unidad'] &&
          mismoMomento) {
        return {...f, 'ya_estaba': true};
      }
      _rechazar('22023', 'El producto ya está comprado.');
    }
    final en = _momento(p['p_comprado_en']);
    if (en.isBefore(
      DateTime.parse('${f['agregado_en']}').subtract(const Duration(days: 1)),
    )) {
      _rechazar(
        '22023',
        'No se puede comprar un producto antes de haberlo agregado.',
      );
    }
    f
      ..['comprado'] = true
      ..['comprado_en'] = en.toUtc().toIso8601String()
      ..['comprado_por'] = quien
      ..['precio_unitario_centavos'] = precio
      ..['cantidad_milesimas'] = cantidad
      ..['comercio'] = comercio
      ..['unidad'] = unidad;
    _conTotal(f);
    return {...f, 'ya_estaba': false};
  }

  Map<String, Object?> _regresar(String quien, Map<String, Object?> p) {
    final f = _existente(quien, p['p_id']);
    _exigir(quien, 'marcar', 'Tu cuenta no regresa productos a pendiente.');
    if (f['comprado'] != true) return {...f, 'ya_estaba': true};
    if (f['movimiento_id'] != null) {
      _rechazar(
        '22023',
        'Esta compra ya está en Finanzas: se corrige allá con una anulación.',
      );
    }
    f
      ..['comprado'] = false
      ..['comprado_en'] = null
      ..['comprado_por'] = null;
    return {...f, 'ya_estaba': false};
  }

  Map<String, Object?> _vincular(String quien, Map<String, Object?> p) {
    _exigir(quien, 'marcar', 'Tu cuenta no liga compras con Finanzas.');
    final ids = (p['p_ids'] as List).cast<String>();
    if (ids.isEmpty || ids.length > 200 || ids.toSet().length != ids.length) {
      _rechazar('22023', 'Indica de 1 a 200 productos distintos.');
    }
    final libro = [
      ...?tablas['ali_ajustes'],
    ].map((a) => a['libro_casa_id']).whereType<String>().firstOrNull;
    if (libro == null) {
      _rechazar(
        '22023',
        'El dueño aún no elige el libro compartido de las compras de la casa.',
      );
    }
    final mov = movimientos['${p['p_movimiento_id']}'];
    if (mov == null) _rechazar('P0002', 'El movimiento no existe.');
    if (mov['tipo'] != 'gasto' || mov['libro_origen_id'] != libro) {
      _rechazar(
        '22023',
        'El movimiento debe ser un gasto del libro compartido de la casa.',
      );
    }
    final filas = [for (final id in ids) _fila(id)];
    if (filas.any((f) => f == null)) {
      _rechazar('P0002', 'Algún producto no existe.');
    }
    final sel = filas.cast<Map<String, Object?>>();
    if (sel.any((f) => f['comprado'] != true || f['total_centavos'] == null)) {
      _rechazar('22023', 'Solo se ligan productos comprados y con precio.');
    }
    if (sel.any(
      (f) => f['movimiento_id'] != null && f['movimiento_id'] != mov['id'],
    )) {
      _rechazar('22023', 'Algún producto ya está en otro movimiento de Finanzas.');
    }
    final total = sel.fold<int>(0, (s, f) => s + (f['total_centavos']! as int));
    if (total != mov['monto_centavos']) {
      _rechazar(
        '22023',
        'La suma de los productos no es el monto del movimiento: es un solo movimiento por toda la compra.',
      );
    }
    final ligados = sel.where((f) => f['movimiento_id'] == mov['id']).length;
    for (final f in sel) {
      f['movimiento_id'] = mov['id'];
    }
    return {
      'movimiento_id': mov['id'],
      'productos': sel.length,
      'ya_estaba': ligados == sel.length,
    };
  }

  /// Los códigos estables del cierre de la compra: `message` es la clave y el
  /// `hint` una frase sin datos (aquí solo importa el código y la clave).
  Never _rechazarLote(String codigo, String clave) =>
      throw _Error(codigo, clave, estado: 400);

  /// `ali_fijar_libro_casa(p_hogar_id, p_libro_id)` (20261174): el dueño y la
  /// pareja fijan el libro compartido y activo del hogar; nadie más (`42501`
  /// uniforme). Un libro que no es compartido activo del hogar, o nulo, da
  /// `22023`. Idempotente: `{libro_casa_id, ya_estaba}`.
  Map<String, Object?> _fijarLibroCasa(String quien, Map<String, Object?> p) {
    final q = cuentas[quien];
    if (p['p_hogar_id'] != hogarId || (q != 'dueno' && q != 'pareja')) {
      _rechazar(
        '42501',
        'Tu cuenta no elige el libro de las compras de la casa.',
      );
    }
    final libro = [...?tablas['fin_libros']]
        .where((l) => l['id'] == p['p_libro_id'])
        .firstOrNull;
    if (p['p_libro_id'] == null) {
      _rechazar('22023', 'Indica el libro compartido de la casa.');
    }
    if (libro == null ||
        libro['tipo'] != 'compartido' ||
        libro['activo'] == false) {
      _rechazar(
        '22023',
        'El libro de la casa debe ser un libro compartido activo del hogar.',
      );
    }
    final actual = [
      ...?tablas['ali_ajustes'],
    ].map((a) => a['libro_casa_id']).whereType<String>().firstOrNull;
    final ya = actual == p['p_libro_id'];
    if (!ya) {
      tablas['ali_ajustes'] = [
        {'hogar_id': hogarId, 'libro_casa_id': p['p_libro_id']},
      ];
    }
    return {'libro_casa_id': p['p_libro_id'], 'ya_estaba': ya};
  }

  /// `ali_registrar_lote_simple` (20261172 y 20261174): todo o nada, también el
  /// libro que el cierre guarda al usar el único compartido.
  Map<String, Object?> _registrarLote(String quien, Map<String, Object?> p) {
    final gancho = alRecibirCierre;
    alRecibirCierre = null;
    gancho?.call();
    final antes = [...?tablas['ali_ajustes']];
    try {
      return _registrarLoteInterno(quien, p);
    } catch (_) {
      tablas['ali_ajustes'] = antes;
      rethrow;
    }
  }

  /// Lo que falla antes de escribir no deja nada; el gasto y el vínculo se
  /// escriben juntos al final.
  Map<String, Object?> _registrarLoteInterno(
    String quien,
    Map<String, Object?> p,
  ) {
    if (!puede(quien, 'marcar')) {
      _rechazar('42501', 'Tu cuenta no cierra compras de la lista.');
    }
    final movimientoId = p['p_movimiento_id'];
    final cuentaId = p['p_cuenta_origen_id'];
    if (movimientoId == null || cuentaId == null) {
      _rechazar('22023', 'Faltan el movimiento o la cuenta de pago.');
    }
    final ids = ((p['p_ids'] as List?) ?? const []).cast<String>();
    if (ids.isEmpty || ids.length > 200 || ids.toSet().length != ids.length) {
      _rechazar('22023', 'Indica de 1 a 200 productos distintos.');
    }
    final esperado = p['p_monto_esperado'];
    if (esperado != null && (esperado is! int || esperado <= 0)) {
      _rechazar(
        '22023',
        'El importe esperado va en centavos y es mayor que cero.',
      );
    }
    if (p['p_fecha'] != null) {
      final f = _fecha(p['p_fecha']);
      if (f.isAfter(_hoy.add(const Duration(days: 1))) ||
          f.isBefore(_hoy.subtract(const Duration(days: 90)))) {
        _rechazar(
          '22023',
          'La fecha de la compra está fuera de lo permitido (hasta 90 días atrás).',
        );
      }
    }
    final nota = ((p['p_nota'] as String?) ?? '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (nota.length > 200) {
      _rechazar(
        '22023',
        'La nota es de hasta 200 caracteres y sin caracteres de control.',
      );
    }
    // El libro guardado o, si no hay, el ÚNICO compartido activo del hogar
    // (20261174), que se guarda aquí mismo. Cero o varios: AL007.
    var libro = [
      ...?tablas['ali_ajustes'],
    ].map((a) => a['libro_casa_id']).whereType<String>().firstOrNull;
    final guardado = libro != null;
    if (!guardado) {
      final compartidos = [
        for (final l in [...?tablas['fin_libros']])
          if (l['tipo'] == 'compartido' && l['activo'] != false) '${l['id']}',
      ];
      if (compartidos.length == 1) libro = compartidos.single;
    }
    if (libro == null) _rechazarLote('AL007', 'lote_libro_casa_sin_elegir');
    if (sinEscribirEnElLibro.contains(quien)) {
      _rechazar('42501', 'No escribes en el libro de la casa.');
    }
    if (!guardado) {
      tablas['ali_ajustes'] = [
        {'hogar_id': hogarId, 'libro_casa_id': libro},
      ];
    }
    final categoria = [...?tablas['fin_categorias']].where(
      (k) =>
          k['nivel'] == 1 &&
          k['es_del_sistema'] == true &&
          k['nombre'] == 'Alimentación' &&
          k['cuenta_gasto_id'] != null,
    ).firstOrNull;
    if (categoria == null) _rechazarLote('AL009', 'lote_categoria_faltante');
    final destino = '${categoria['cuenta_gasto_id']}';

    final previo = movimientos['$movimientoId'];
    if (previo != null &&
        (previo['tipo'] != 'gasto' ||
            previo['libro_origen_id'] != libro ||
            previo['cuenta_origen_id'] != cuentaId ||
            previo['cuenta_destino_id'] != destino ||
            previo['anulado'] == true)) {
      _rechazarLote('AL006', 'lote_movimiento_otro');
    }

    final filas = [for (final id in ids) _fila(id)];
    if (filas.any((f) => f == null) || !puede(quien, 'ver_lista')) {
      _rechazarLote('AL005', 'lote_renglon_inexistente');
    }
    final sel = filas.cast<Map<String, Object?>>();
    if (sel.any((f) => f['comprado'] != true)) {
      _rechazarLote('AL003', 'lote_no_comprado');
    }
    if (sel.any((f) => f['total_centavos'] == null)) {
      _rechazarLote('AL002', 'lote_sin_precio');
    }
    if (sel.any(
      (f) => f['movimiento_id'] != null && f['movimiento_id'] != movimientoId,
    )) {
      _rechazarLote('AL004', 'lote_ya_ligado');
    }
    final total = sel.fold<int>(0, (s, f) => s + (f['total_centavos']! as int));
    if (esperado != null && esperado != total) {
      _rechazarLote('AL001', 'lote_monto_cambio');
    }
    if (total <= 0) {
      _rechazar('22023', 'El importe de la compra debe ser mayor que cero.');
    }
    final ligados = sel.where((f) => f['movimiento_id'] == movimientoId).length;
    if (previo != null) {
      if (previo['monto_centavos'] != total) {
        _rechazarLote('AL006', 'lote_movimiento_otro');
      }
      if (ligados == sel.length) {
        return {
          'movimiento_id': movimientoId,
          'productos': sel.length,
          'monto_centavos': total,
          'ya_estaba': true,
        };
      }
    } else {
      final cuenta = [
        ...?tablas['fin_cuentas'],
      ].where((c) => c['id'] == cuentaId && c['libro_id'] == libro).firstOrNull;
      if (cuenta == null) _rechazarLote('AL008', 'lote_cuenta_invalida');
      if ((cuenta['estado'] ?? 'activa') != 'activa') {
        _rechazar('55000', 'La cuenta no está activa.');
      }
      movimientos['$movimientoId'] = {
        'id': movimientoId,
        'hogar_id': hogarId,
        'tipo': 'gasto',
        'libro_origen_id': libro,
        'cuenta_origen_id': cuentaId,
        'cuenta_destino_id': destino,
        'monto_centavos': total,
        'categoria_id': categoria['id'],
        'nota': nota.isEmpty ? null : nota,
        'fecha': p['p_fecha'],
        'via': 'manual',
      };
    }
    for (final f in sel) {
      f['movimiento_id'] = movimientoId;
    }
    return {
      'movimiento_id': movimientoId,
      'productos': sel.length,
      'monto_centavos': total,
      'ya_estaba': false,
    };
  }

  Map<String, Object?> _resumen(
    String quien,
    Map<String, Object?> p, {
    bool indicador = false,
  }) {
    if (!puede(quien, indicador ? 'ver_indicador' : 'ver_cifras')) {
      _rechazar(
        '42501',
        indicador || !puede(quien, 'ver_indicador')
            ? 'Tu cuenta no ve el presupuesto de comida.'
            : 'Tu cuenta ve solo el indicador del presupuesto, no las cifras.',
      );
    }
    final semana = p['p_semana'] == null
        ? dom.lunesDe(_hoy)
        : _fecha(p['p_semana']);
    if (!dom.esLunes(semana)) {
      _rechazar('22023', 'La semana empieza en lunes.');
    }
    final persona = p['p_persona_id'] as String?;
    if (persona != null) {
      final q = cuentas[quien];
      if (!(q == 'maestra' ||
          (persona == quien && (q == 'dueno' || q == 'pareja')))) {
        _rechazar('42501', 'El presupuesto de otra persona no se ve.');
      }
    }
    final items = <dom.ItemLista>[
      for (final f in lista)
        if (persona == null || f['agregado_por'] == persona)
          dom.ItemLista(
          id: '${f['id']}',
          nombre: '${f['nombre']}',
          cantidadMilesimas: f['cantidad_milesimas']! as int,
          precioUnitarioCentavos: f['precio_unitario_centavos'] as int?,
          semana: _fecha(f['semana']),
          agregadoPorId: '${f['agregado_por']}',
          agregadoEn: DateTime.parse('${f['agregado_en']}').toLocal(),
          comprado: f['comprado'] == true,
          compradoEn: f['comprado_en'] == null
              ? null
              : DateTime.parse('${f['comprado_en']}').toLocal(),
          compradoPorId: f['comprado_por'] as String?,
          movimientoId: f['movimiento_id'] as String?,
        ),
    ];
    final montosDom = <dom.MontoSemanal>[
      for (final m in montos)
        if (m['persona_id'] == persona)
          dom.MontoSemanal(
            semana: _fecha(m['semana']),
            centavos: m['monto_centavos']! as int,
            personaId: persona,
            umbralCercaPuntosBase: (m['umbral_cerca_pb'] ?? 1000) as int,
          ),
    ];
    final r = dom.resumenDeSemana(
      items: items,
      montos: montosDom,
      semana: semana,
      hoy: ahora(),
      personaId: persona,
    );
    // El menú por ingrediente de una persona no se simula: solo el del hogar.
    final mGastado = persona == null ? menuGastado : 0;
    final mPorComprar = persona == null ? menuPorComprar : 0;
    final comprometido =
        r.gastadoCentavos + r.porComprarCentavos + mGastado + mPorComprar;
    final monto = r.montoCentavos;
    final restante = monto == null ? null : monto - comprometido;
    final estado = dom.estadoDe(
      montoCentavos: monto,
      restanteCentavos: restante,
      umbralCercaPuntosBase: r.umbralCercaPuntosBase,
    );
    return {
      'semana': _fechaSql(semana),
      'persona_id': persona,
      'monto_centavos': monto,
      'umbral_cerca_pb': r.umbralCercaPuntosBase,
      'gastado_centavos': r.gastadoCentavos,
      'por_comprar_centavos': r.porComprarCentavos,
      'menu_gastado_centavos': mGastado,
      'menu_por_comprar_centavos': mPorComprar,
      'comprometido_centavos': comprometido,
      'restante_centavos': restante,
      'sobregiro_centavos': restante != null && restante < 0 ? -restante : 0,
      'productos': r.productos,
      'comprados': r.comprados,
      'sin_precio': r.sinPrecio,
      'menu_sin_precio': 0,
      'menu_con_precio_supuesto': 0,
      'estado': switch (estado) {
        dom.EstadoPresupuesto.sinMonto => 'sin_monto',
        dom.EstadoPresupuesto.dentro => 'dentro',
        dom.EstadoPresupuesto.cerca => 'cerca',
        dom.EstadoPresupuesto.pasado => 'pasado',
      },
    };
  }
}
