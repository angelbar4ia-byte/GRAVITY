library;

import 'package:habitos_dominio/habitos_dominio.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../nucleo/cola/contrato_habitos.dart' show onConflictDeHabitos;
import 'modelos.dart';

abstract interface class RepositorioHabitos {
  Future<List<ObjetivoHab>> objetivos();
  Future<void> guardarObjetivo(ObjetivoHab o);
  Future<List<RegistroHab>> registros(DateTime desde, DateTime hasta);
  Future<void> guardarRegistro(RegistroHab r);
}

/// Lo que un repositorio de Hábitos puede **borrar** (solo para «Borrar mis
/// datos › bicicleta»: el objetivo «Bicicleta» y lo suyo). Es una interfaz
/// aparte para no obligar a los demás repositorios (ni a los de las pruebas) a
/// implementarla. Cada persona borra solo lo suyo (RLS).
abstract interface class RepositorioHabitosBorrable {
  /// Borra el objetivo [id] y, en cascada, sus registros por fecha. Idempotente.
  Future<void> borrarObjetivo(String id);

  /// Borra los registros del bloque [bloqueId]. Idempotente.
  Future<void> borrarRegistrosDeBloque(String bloqueId);
}

/// Repositorio en memoria (pruebas, demostración y sin sesión).
class RepositorioHabitosEnMemoria
    implements RepositorioHabitos, RepositorioHabitosBorrable {
  final Map<String, ObjetivoHab> _objetivos = {};
  final Map<String, RegistroHab> _registros = {};

  @override
  Future<List<ObjetivoHab>> objetivos() async => _objetivos.values.toList();

  @override
  Future<void> guardarObjetivo(ObjetivoHab o) async {
    final v = _objetivos[o.id];
    if (v != null && v.modificadoEn.isAfter(o.modificadoEn)) {
      return; // último gana
    }
    _objetivos[o.id] = o;
  }

  @override
  Future<List<RegistroHab>> registros(DateTime desde, DateTime hasta) async => [
    for (final r in _registros.values)
      if (!r.fecha.isBefore(soloDia(desde)) && !r.fecha.isAfter(soloDia(hasta)))
        r,
  ];

  @override
  Future<void> guardarRegistro(RegistroHab r) async {
    final v = _registros[r.id];
    if (v != null && v.modificadoEn.isAfter(r.modificadoEn)) return;
    _registros[r.id] = r;
  }

  @override
  Future<void> borrarObjetivo(String id) async {
    _objetivos.remove(id);
    _registros.removeWhere((_, r) => r.objetivoId == id);
  }

  @override
  Future<void> borrarRegistrosDeBloque(String bloqueId) async =>
      _registros.removeWhere((_, r) => r.bloqueId == bloqueId);
}

/// Repositorio con Supabase (RLS: cada persona lee lo suyo). `persona_id` y
/// `hogar_id` los pone el servidor; el último cambio gana por `modificado_en`.
class RepositorioHabitosSupabase
    implements RepositorioHabitos, RepositorioHabitosBorrable {
  RepositorioHabitosSupabase(this._cliente);
  final SupabaseClient Function() _cliente;

  @override
  Future<List<ObjetivoHab>> objetivos() async => [
    for (final f in await _cliente().from('hab_objetivos').select())
      ObjetivoHab.deFila(f),
  ];

  @override
  Future<void> guardarObjetivo(ObjetivoHab o) async =>
      // Llave primaria (persona_id, id): sin `on_conflict` explícito PostgREST
      // la toma del esquema, pero así no depende de eso (migración 20261155).
      _cliente()
          .from('hab_objetivos')
          .upsert(
            o.aFila(),
            onConflict: onConflictDeHabitos['hab_objetivos'],
          );

  @override
  Future<List<RegistroHab>> registros(DateTime desde, DateTime hasta) async => [
    for (final f
        in await _cliente()
            .from('hab_registros')
            .select()
            .gte('fecha', desde.toIso8601String().substring(0, 10))
            .lte('fecha', hasta.toIso8601String().substring(0, 10)))
      RegistroHab.deFila(f),
  ];

  @override
  Future<void> guardarRegistro(RegistroHab r) async =>
      _cliente()
          .from('hab_registros')
          .upsert(
            r.aFila(),
            onConflict: onConflictDeHabitos['hab_registros'],
          );

  @override
  Future<void> borrarObjetivo(String id) async =>
      // Los registros por fecha se van en cascada (`on delete cascade`).
      _cliente().from('hab_objetivos').delete().eq('id', id);

  @override
  Future<void> borrarRegistrosDeBloque(String bloqueId) async =>
      _cliente().from('hab_registros').delete().eq('bloque_id', bloqueId);
}
