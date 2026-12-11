// Servidor simulado de `public.fin_proponer_transferencia` (migración
// 20261179): un servidor HTTP real que habla lo mínimo de PostgREST.
//
// - **Firma real:** los nombres de parámetros salen de la migración; uno que no
//   existe, o uno sin valor por omisión que falta, da `PGRST202` como PostgREST.
// - **Reglas:** `42501` si la cuenta no es de la persona, `22023` por monto,
//   nota o subcuenta, y **idempotencia por `p_id`**: mismo id, misma persona y
//   mismo contenido devuelve el id sin duplicar (aunque se haya respondido);
//   otro contenido, `23505`.
// - Errores forzados, respuestas perdidas (el servidor guardó, el cliente no lo
//   supo) y servidor caído.
// - `GET fin_transferencias`: el estado real de cada propuesta.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'firmas_presupuesto.dart' show FirmaSql, Parametro, migracion;
import 'postgrest_simulado.dart'
    show ErrorForzado, PeticionRecibida, sesionJson;

const archivoDeProponer =
    '20261179000000_finanzas_proponer_transferencia_idempotente.sql';

/// La firma de `fin_proponer_transferencia` tal como la deja la migración.
FirmaSql firmaDeProponer() {
  final m = RegExp(
    r'create\s+or\s+replace\s+function\s+public\.fin_proponer_transferencia\s*\(([^)]*)\)\s*returns',
    dotAll: true,
  ).firstMatch(migracion(archivoDeProponer))!;
  final parametros = <Parametro>[];
  for (final p in m[1]!.trim().split(',')) {
    final partes = p.trim().split(RegExp(r'\s+'));
    parametros.add(
      Parametro(
        partes[0],
        partes[1],
        partes.map((x) => x.toLowerCase()).contains('default'),
      ),
    );
  }
  return FirmaSql('fin_proponer_transferencia', parametros);
}

class ServidorTransferenciasSimulado {
  ServidorTransferenciasSimulado._(this._servidor) : firma = firmaDeProponer() {
    _servidor.listen(_atender);
  }

  static Future<ServidorTransferenciasSimulado> iniciar() async =>
      ServidorTransferenciasSimulado._(
        await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
      );

  final HttpServer _servidor;
  final FirmaSql firma;

  String get url => 'http://127.0.0.1:${_servidor.port}';

  /// Cuentas de cada persona (`sub` del JWT → ids de sus cuentas de dinero).
  final Map<String, Set<String>> cuentasDe = {};

  /// Subcuentas activas de la casa.
  final Set<String> subcuentas = {'sub-luz'};

  /// Las propuestas guardadas (id → fila), con su estado.
  final Map<String, Map<String, Object?>> propuestas = {};

  /// Cada llamada a la función, en orden (los parámetros tal como llegaron).
  final List<Map<String, Object?>> llamadas = [];

  final List<ErrorForzado> _errores = [];

  /// Cuántas de las siguientes llamadas se atienden pero la respuesta se pierde.
  int perderRespuestas = 0;

  /// `true`: responde 503 sin cuerpo de PostgREST (sin señal o servidor caído).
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

  /// La siguiente llamada a la función recibe [error] (una por cada uno).
  void fallar(ErrorForzado error, {int veces = 1}) {
    _errores.addAll([for (var i = 0; i < veces; i++) error]);
  }

  Future<void> _atender(HttpRequest peticion) async {
    final texto = await utf8.decodeStream(peticion);
    final encabezados = <String, String>{};
    peticion.headers.forEach((n, v) => encabezados[n] = v.join(','));
    final recibida = PeticionRecibida(
      peticion.method,
      peticion.uri,
      encabezados,
      texto.isEmpty ? null : jsonDecode(texto),
    );
    Future<void> responder(int estado, [Object? json]) async {
      peticion.response.statusCode = estado;
      if (json != null) {
        peticion.response.headers.contentType = ContentType.json;
        peticion.response.write(jsonEncode(json));
      }
      await peticion.response.close();
    }

    Future<void> error(String codigo, String mensaje, [int estado = 400]) =>
        responder(estado, {
          'code': codigo,
          'message': mensaje,
          'details': null,
          'hint': null,
        });

    if (caido) {
      peticion.response.statusCode = HttpStatus.serviceUnavailable;
      peticion.response.write('Service Unavailable');
      await peticion.response.close();
      return;
    }
    if (peticion.method == 'GET') {
      return responder(200, [...propuestas.values]);
    }
    final cuerpo = (recibida.cuerpo as Map).cast<String, Object?>();
    llamadas.add(cuerpo);
    if (_errores.isNotEmpty) {
      final e = _errores.removeAt(0);
      return error(e.codigo, e.mensaje, e.estado);
    }
    // PostgREST: la firma tiene que coincidir.
    final sobran = cuerpo.keys.toSet().difference(firma.nombres);
    final faltan = firma.sinDefault.difference(cuerpo.keys.toSet());
    if (sobran.isNotEmpty || faltan.isNotEmpty) {
      return error('PGRST202', 'No encuentra la función', 404);
    }
    final yo = recibida.sujeto;
    final id = '${cuerpo['p_id']}';
    final cuenta = '${cuerpo['p_cuenta_origen']}';
    final monto = (cuerpo['p_monto_centavos'] as num?)?.toInt() ?? 0;
    final nota = cuerpo['p_nota'] as String?;
    final destino = cuerpo['p_destino_persona'] as String?;
    final subcuenta = cuerpo['p_subcuenta'] as String?;
    final fecha = '${cuerpo['p_fecha'] ?? 'HOY-DEL-SERVIDOR'}';
    if (!(cuentasDe[yo] ?? const {}).contains(cuenta)) {
      return error('42501', 'Sin permiso sobre esa cuenta.', 403);
    }
    // Idempotencia ANTES de las demás revisiones (20261179).
    final previa = propuestas[id];
    if (previa != null) {
      if (previa['persona_origen_id'] == yo &&
          previa['cuenta_origen_id'] == cuenta &&
          previa['persona_destino_id'] == destino &&
          previa['subcuenta_id'] == subcuenta &&
          previa['monto_centavos'] == monto &&
          previa['fecha'] == fecha &&
          previa['nota'] == nota) {
        return _responderId(peticion, id);
      }
      return error('23505', 'Ya existe otra con ese identificador.', 409);
    }
    if (monto <= 0 || (nota != null && nota.length > 200)) {
      return error('22023', 'Dato inválido.');
    }
    if (destino == null
        ? (subcuenta == null || !subcuentas.contains(subcuenta))
        : subcuenta != null) {
      return error('22023', 'La subcuenta no corresponde.');
    }
    propuestas[id] = {
      'id': id,
      'persona_origen_id': yo,
      'cuenta_origen_id': cuenta,
      'persona_destino_id': destino,
      'subcuenta_id': subcuenta,
      'monto_centavos': monto,
      'fecha': fecha,
      'nota': nota,
      'estado': 'pendiente',
      'ruta': destino == null ? 'dueno_a_casa' : 'pareja_a_dueno',
      'origen_id': yo,
      'receptor_id': destino ?? 'otro',
      'creado_en': '2026-12-11T10:00:00Z',
    };
    if (perderRespuestas > 0) {
      perderRespuestas--;
      final socket = await peticion.response.detachSocket(writeHeaders: false);
      socket.destroy();
      return;
    }
    return _responderId(peticion, id);
  }

  Future<void> _responderId(HttpRequest peticion, String id) async {
    peticion.response.statusCode = 200;
    peticion.response.headers.contentType = ContentType.json;
    peticion.response.write(jsonEncode(id));
    await peticion.response.close();
  }
}
