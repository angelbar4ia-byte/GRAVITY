/// Sincronía del interruptor «Módulo de Papá y Cuidados» con la bandera del
/// servidor `hogar_conexion_papa` (migración `20261164000000`; D32 y D36: «el
/// servidor no genera avisos del libro de Papá mientras Papá esté desconectado»).
///
/// - **Quién escribe:** solo el dueño del hogar (rol `dueno`). Los demás
///   equipos **leen** la bandera y la adoptan: el interruptor deja de ser una
///   decisión aislada de cada teléfono.
/// - **Al cambiar el interruptor** (Ajustes), el dueño sube el valor por la
///   **cola sin conexión** (`hogar.conexion_papa`): sin señal queda guardado en
///   el equipo y sube solo; nada se pierde. Si el dueño cambia el interruptor
///   varias veces sin señal, suben todas en orden y gana la última.
/// - **Al abrir la app y al entrar una persona** se lee la bandera:
///   - con un cambio **propio sin subir** en la cola, gana lo local (ya va en
///     camino al servidor);
///   - con fila en el servidor, gana el servidor (y se guarda en el equipo);
///   - **sin fila** el servidor dice «desconectado»: el dueño que lo tenía
///     conectado lo **sube** (para que el servidor sepa), y quien no es el dueño
///     lo deja desconectado.
/// - Nada de esto cambia permisos ni borra datos. Sin servidor (demostración)
///   y en pruebas sin cola, no hace nada.
library;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../base_local/base_local.dart' show EstadoPendiente;
import '../cola/contrato_hogar.dart';
import '../cola/proveedores_cola.dart';
import '../contratos/roles.dart';
import '../sesion/proveedores_sesion.dart';
import 'modo_papa.dart';

/// Lee la bandera del servidor.
abstract interface class FuenteConexionPapa {
  /// Valor de la bandera del [hogarId], o `null` si no hay fila (= desconectado).
  /// Lanza si no se pudo leer (sin señal): quien llama lo ignora y lo reintenta
  /// en la siguiente apertura.
  Future<bool?> leer(String hogarId);
}

/// Lectura con Supabase, con el cliente de la persona activa en cada llamada.
class FuenteConexionPapaSupabase implements FuenteConexionPapa {
  FuenteConexionPapaSupabase(this._cliente);

  final SupabaseClient Function() _cliente;

  @override
  Future<bool?> leer(String hogarId) async {
    final fila = await _cliente()
        .from(tablaConexionPapa)
        .select(columnaDeLaBandera)
        .eq('hogar_id', hogarId)
        .maybeSingle();
    if (fila == null) return null;
    return fila[columnaDeLaBandera] == true;
  }
}

/// Fuente para las pruebas: una respuesta fija o un fallo.
class FuenteConexionPapaEnMemoria implements FuenteConexionPapa {
  FuenteConexionPapaEnMemoria({this.valor, this.sinSenal = false});

  /// Lo que dice el servidor (`null`: no hay fila).
  bool? valor;
  bool sinSenal;
  int lecturas = 0;

  @override
  Future<bool?> leer(String hogarId) async {
    lecturas++;
    if (sinSenal) throw StateError('sin señal');
    return valor;
  }
}

/// La fuente de lectura. El arranque la conecta con Supabase; sin ella (pruebas
/// y demostración) la sincronía no lee nada.
final fuenteConexionPapaProvider = Provider<FuenteConexionPapa?>((ref) => null);

final sincroniaModoPapaProvider = Provider<SincroniaModoPapa>(
  SincroniaModoPapa.new,
);

class SincroniaModoPapa {
  SincroniaModoPapa(this._ref);

  final Ref _ref;

  /// El dueño del hogar con sesión de servidor: `(hogarId, personaId)`, o `null`
  /// si esta sesión no puede escribir la bandera (otro rol, sin hogar, o
  /// demostración).
  ({String hogarId, String personaId})? _dueno() {
    final sesion = _ref.read(sesionActualProvider);
    final hogar = sesion?.hogarId;
    if (sesion == null || hogar == null || sesion.rol != Rol.dueno) return null;
    if (_ref.read(servicioSesionProvider).esDemostracion) return null;
    return (hogarId: hogar, personaId: sesion.persona.id);
  }

  /// Sube [conectado] por la cola si esta sesión es la del dueño del hogar. No
  /// lanza nunca: el interruptor local ya cambió y eso no depende de la red.
  Future<void> subir(bool conectado) async {
    try {
      final dueno = _dueno();
      if (dueno == null) return;
      final cola = _ref.read(colaSinConexionProvider);
      await cola.encolar(
        tipo: TipoColaHogar.conexionPapa,
        carga: {'hogar_id': dueno.hogarId, columnaDeLaBandera: conectado},
        personaId: dueno.personaId,
      );
      await cola.procesar();
    } catch (error) {
      // La cola reintenta sola; si no hay cola (pruebas), no pasa nada.
      debugPrint('Conexión de Papá: no se pudo subir ahora (${error.runtimeType})');
    }
  }

  /// `true` si hay un cambio propio de la bandera esperando en la cola.
  Future<bool> _hayCambioSinSubir() async {
    final registros = await _ref.read(colaSinConexionProvider).registros();
    return registros.any(
      (r) =>
          r.tipo == TipoColaHogar.conexionPapa &&
          r.estado == EstadoPendiente.pendiente,
    );
  }

  /// Lee la bandera del servidor y la adopta (ver la cabecera). No lanza nunca.
  Future<void> sincronizar() async {
    try {
      final sesion = _ref.read(sesionActualProvider);
      final hogar = sesion?.hogarId;
      final fuente = _ref.read(fuenteConexionPapaProvider);
      if (sesion == null || hogar == null || fuente == null) return;
      if (_ref.read(servicioSesionProvider).esDemostracion) return;
      if (await _hayCambioSinSubir()) return;
      final servidor = await fuente.leer(hogar);
      final local = _ref.read(modoPapaConectadoProvider);
      final notificador = _ref.read(modoPapaConectadoProvider.notifier);
      if (servidor != null) {
        if (servidor != local) notificador.adoptarDelServidor(servidor);
        return;
      }
      // Sin fila el servidor dice «desconectado».
      if (!local) return;
      if (_dueno() != null) {
        await subir(true);
      } else {
        notificador.adoptarDelServidor(false);
      }
    } catch (error) {
      debugPrint('Conexión de Papá: no se pudo leer ahora (${error.runtimeType})');
    }
  }
}
