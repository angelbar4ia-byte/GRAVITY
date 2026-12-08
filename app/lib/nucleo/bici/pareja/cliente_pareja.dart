/// El cliente de las funciones del servidor del **modo pareja** (Fase 8, decisión
/// D31; migración `20261157000000_habitos_bici_pareja.sql`): quiénes pueden ser
/// mi pareja, mi estado, conceder, revocar, rechazar y quién es mi pareja vigente.
///
/// Es un **puerto** ([ClientePareja]) con tres implementaciones:
///
/// - [ClienteParejaSupabase]: las funciones RPC del servidor, con la sesión de
///   quien está en pantalla. Solo `authenticated`; adentro exigen Hábitos.
/// - [ClienteParejaFalso]: en memoria, para pruebas y para armar pantallas sin
///   servidor.
/// - [ClienteParejaNulo]: sin servidor (demostración, sin sesión): todo falla con
///   [ErrorPareja.sinSesion] y la app sigue con lo local.
///
/// **Nada de esto escribe la salida compartida** (eso es de la cola) ni lee la de
/// la pareja (eso es del lector). Los errores no cargan nombres ni ids.
library;

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../cola/contrato_pareja_bici.dart' show permisoBiciSalida;
import 'modelos_pareja.dart';

abstract interface class ClientePareja {
  /// Las demás personas del hogar con Hábitos (candidatas a pareja).
  Future<List<PersonaPareja>> candidatas();

  /// Mi estado: vigente, pareja, a quién le concedí y quién me ofreció.
  Future<EstadoPareja> estado();

  /// Concedo mi permiso a [conPersonaId]. Solo abre algo cuando la otra persona
  /// también me lo concede. Conceder a **otra** persona cierra el vínculo
  /// anterior y borra lo compartido.
  Future<void> conceder(String conPersonaId);

  /// Retiro mi consentimiento: el vínculo se acaba **para las dos** y se borra
  /// lo compartido de las dos. Idempotente.
  Future<void> revocar();

  /// Rechazo la oferta de [dePersonaId]: se cierra para las dos y se borra lo
  /// compartido. Sin oferta, no hace nada.
  Future<void> rechazar(String dePersonaId);

  /// El id de mi pareja vigente, o `null`.
  Future<String?> actual();
}

/// Las funciones RPC del servidor. [cliente] se pide en cada llamada (en la
/// tablet es el de la persona que entró con su PIN).
class ClienteParejaSupabase implements ClientePareja {
  ClienteParejaSupabase(this._cliente);

  final SupabaseClient Function() _cliente;

  Future<Object?> _rpc(String funcion, [Map<String, Object?>? params]) async {
    final c = _cliente();
    if (c.auth.currentSession == null) throw ErrorPareja.sinSesion;
    try {
      return await c.rpc(funcion, params: params);
    } catch (e) {
      throw ErrorPareja.desde(e);
    }
  }

  @override
  Future<List<PersonaPareja>> candidatas() async {
    final r = await _rpc('hab_pareja_candidatas');
    if (r is! List) return const [];
    return [
      for (final f in r) ?PersonaPareja.desdeJson(f),
    ];
  }

  @override
  Future<EstadoPareja> estado() async {
    final r = await _rpc('hab_pareja_estado', {'p_permiso': permisoBiciSalida});
    try {
      return EstadoPareja.desdeJson(r);
    } on FormatException {
      throw const ErrorPareja(
        TipoErrorPareja.otro,
        'El servidor respondió algo que no se entiende.',
      );
    }
  }

  @override
  Future<void> conceder(String conPersonaId) async {
    await _rpc('hab_pareja_conceder', {
      'p_permiso': permisoBiciSalida,
      'p_con_persona': conPersonaId,
    });
  }

  @override
  Future<void> revocar() async {
    await _rpc('hab_pareja_revocar', {'p_permiso': permisoBiciSalida});
  }

  @override
  Future<void> rechazar(String dePersonaId) async {
    await _rpc('hab_pareja_rechazar', {
      'p_permiso': permisoBiciSalida,
      'p_de_persona': dePersonaId,
    });
  }

  @override
  Future<String?> actual() async {
    final r = await _rpc('hab_pareja_actual', {'p_permiso': permisoBiciSalida});
    return r is String && r.isNotEmpty ? r : null;
  }
}

/// Sin servidor: nada se puede consultar ni cambiar.
class ClienteParejaNulo implements ClientePareja {
  const ClienteParejaNulo();

  @override
  Future<List<PersonaPareja>> candidatas() async => throw ErrorPareja.sinSesion;

  @override
  Future<EstadoPareja> estado() async => throw ErrorPareja.sinSesion;

  @override
  Future<void> conceder(String conPersonaId) async =>
      throw ErrorPareja.sinSesion;

  @override
  Future<void> revocar() async => throw ErrorPareja.sinSesion;

  @override
  Future<void> rechazar(String dePersonaId) async =>
      throw ErrorPareja.sinSesion;

  @override
  Future<String?> actual() async => throw ErrorPareja.sinSesion;
}

/// En memoria, para pruebas y demostraciones. Se le dice cómo está el servidor
/// ([estadoActual], [candidatasActuales]) y registra lo que se le pidió
/// ([llamadas]). [sinConexion] hace fallar todo como si no hubiera señal.
class ClienteParejaFalso implements ClientePareja {
  ClienteParejaFalso({
    this.estadoActual = EstadoPareja.sinVinculo,
    this.candidatasActuales = const [],
  });

  EstadoPareja estadoActual;
  List<PersonaPareja> candidatasActuales;

  /// Si es `true`, todo falla con [TipoErrorPareja.sinConexion].
  bool sinConexion = false;

  /// Si no es nulo, la siguiente llamada falla con este error (y se limpia).
  ErrorPareja? falloSiguiente;

  /// Lo pedido, en orden: `estado`, `candidatas`, `conceder:<id>`, `revocar`,
  /// `rechazar:<id>`, `actual`.
  final List<String> llamadas = [];

  void _entrar(String llamada) {
    llamadas.add(llamada);
    if (sinConexion) {
      throw const ErrorPareja(
        TipoErrorPareja.sinConexion,
        'Sin conexión. Inténtalo con señal.',
      );
    }
    final f = falloSiguiente;
    if (f != null) {
      falloSiguiente = null;
      throw f;
    }
  }

  int cuantas(String prefijo) =>
      llamadas.where((l) => l.startsWith(prefijo)).length;

  @override
  Future<List<PersonaPareja>> candidatas() async {
    _entrar('candidatas');
    return candidatasActuales;
  }

  @override
  Future<EstadoPareja> estado() async {
    _entrar('estado');
    return estadoActual;
  }

  @override
  Future<void> conceder(String conPersonaId) async {
    _entrar('conceder:$conPersonaId');
    final persona = candidatasActuales.firstWhere(
      (p) => p.id == conPersonaId,
      orElse: () => throw const ErrorPareja(
        TipoErrorPareja.parejaInvalida,
        'Esa persona no puede ser tu pareja en Hábitos.',
        codigo: '22023',
      ),
    );
    final oferta = estadoActual.ofertas.where((o) => o.id == conPersonaId);
    estadoActual = EstadoPareja(
      vigente: oferta.isNotEmpty,
      pareja: oferta.isNotEmpty ? persona : null,
      miConcesion: ConcesionPropia(persona: persona),
      ofertas: [
        for (final o in estadoActual.ofertas)
          if (o.id != conPersonaId) o,
      ],
    );
  }

  @override
  Future<void> revocar() async {
    _entrar('revocar');
    estadoActual = EstadoPareja.sinVinculo;
  }

  @override
  Future<void> rechazar(String dePersonaId) async {
    _entrar('rechazar:$dePersonaId');
    estadoActual = EstadoPareja(
      vigente: false,
      ofertas: [
        for (final o in estadoActual.ofertas)
          if (o.id != dePersonaId) o,
      ],
    );
  }

  @override
  Future<String?> actual() async {
    _entrar('actual');
    return estadoActual.vigente ? estadoActual.pareja?.id : null;
  }
}
