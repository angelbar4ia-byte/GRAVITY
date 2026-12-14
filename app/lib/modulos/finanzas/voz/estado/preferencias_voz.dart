/// Preferencias locales de «Registrar por voz» (por equipo; nada sensible).
///
/// El aviso «lo que digas aquí lo puede oír quien esté cerca» sale completo la
/// primera vez; después queda un icono discreto. En el ajuste «Voz» de
/// Finanzas se puede volver a ver completo siempre (respuesta del dueño,
/// 11/dic/2026). Solo guarda dos casillas; nunca texto dictado ni cifras.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../app/sesion_efectiva.dart';

/// Las casillas son **por persona** (varias personas comparten una tablet o un
/// equipo): cada una ve el aviso completo la primera vez.
abstract interface class AlmacenPreferenciasVoz {
  Future<bool> leerVisto(String personaId);
  Future<void> guardarVisto(String personaId, bool valor);
  Future<bool> leerSiempre(String personaId);
  Future<void> guardarSiempre(String personaId, bool valor);
}

class AlmacenPreferenciasVozMemoria implements AlmacenPreferenciasVoz {
  AlmacenPreferenciasVozMemoria({
    Set<String> vistoPor = const {},
    Set<String> siemprePor = const {},
  }) : vistoPor = {...vistoPor},
       siemprePor = {...siemprePor};
  final Set<String> vistoPor;
  final Set<String> siemprePor;

  @override
  Future<bool> leerVisto(String personaId) async =>
      vistoPor.contains(personaId);
  @override
  Future<void> guardarVisto(String personaId, bool valor) async =>
      valor ? vistoPor.add(personaId) : vistoPor.remove(personaId);
  @override
  Future<bool> leerSiempre(String personaId) async =>
      siemprePor.contains(personaId);
  @override
  Future<void> guardarSiempre(String personaId, bool valor) async =>
      valor ? siemprePor.add(personaId) : siemprePor.remove(personaId);
}

class AlmacenPreferenciasVozPersistente implements AlmacenPreferenciasVoz {
  static const llaveVisto = 'finanzas_voz/aviso_oido_visto';
  static const llaveSiempre = 'finanzas_voz/aviso_oido_siempre';

  Future<bool> _leer(String llave) async {
    try {
      return (await SharedPreferences.getInstance()).getBool(llave) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _guardar(String llave, bool valor) async {
    try {
      await (await SharedPreferences.getInstance()).setBool(llave, valor);
    } catch (_) {}
  }

  /// `finanzas_voz/aviso_oido_visto/<personaId>`: solo el id de la persona y
  /// una casilla; nada sensible.
  @override
  Future<bool> leerVisto(String personaId) => _leer('$llaveVisto/$personaId');
  @override
  Future<void> guardarVisto(String personaId, bool valor) =>
      _guardar('$llaveVisto/$personaId', valor);
  @override
  Future<bool> leerSiempre(String personaId) =>
      _leer('$llaveSiempre/$personaId');
  @override
  Future<void> guardarSiempre(String personaId, bool valor) =>
      _guardar('$llaveSiempre/$personaId', valor);
}

final almacenPreferenciasVozProvider = Provider<AlmacenPreferenciasVoz>(
  (ref) => AlmacenPreferenciasVozPersistente(),
);

class PreferenciasVoz {
  const PreferenciasVoz({
    this.cargado = false,
    this.visto = false,
    this.siempre = false,
  });
  final bool cargado;
  final bool visto;
  final bool siempre;

  /// El aviso va completo: la primera vez o si la persona lo pidió siempre.
  /// Mientras no se haya leído lo guardado no se muestra completo.
  bool get avisoCompleto => cargado && (!visto || siempre);
}

class PreferenciasVozNotifier extends Notifier<PreferenciasVoz> {
  PreferenciasVozNotifier(this.personaId);

  final String personaId;

  @override
  PreferenciasVoz build() {
    _cargar();
    return const PreferenciasVoz();
  }

  Future<void> _cargar() async {
    final a = ref.read(almacenPreferenciasVozProvider);
    final visto = await a.leerVisto(personaId);
    final siempre = await a.leerSiempre(personaId);
    state = PreferenciasVoz(cargado: true, visto: visto, siempre: siempre);
  }

  /// Se llama cuando el aviso completo ya se mostró.
  void marcarVisto() {
    if (!state.cargado || state.visto) return;
    state = PreferenciasVoz(cargado: true, visto: true, siempre: state.siempre);
    ref.read(almacenPreferenciasVozProvider).guardarVisto(personaId, true);
  }

  void fijarSiempre(bool valor) {
    state = PreferenciasVoz(
      cargado: true,
      visto: state.visto,
      siempre: valor,
    );
    ref.read(almacenPreferenciasVozProvider).guardarSiempre(personaId, valor);
  }
}

/// Por persona (el id de la persona de la sesión).
final preferenciasVozProvider =
    NotifierProvider.family<PreferenciasVozNotifier, PreferenciasVoz, String>(
      PreferenciasVozNotifier.new,
    );

/// La persona de la sesión efectiva (en la tablet, la que entró con su PIN).
/// Sin sesión no hay aviso que recordar: la llave queda vacía.
final personaDeLaVozProvider = Provider<String>(
  (ref) => ref.watch(sesionEfectivaProvider)?.persona.id ?? '',
);

/// Preferencias de la persona de la sesión.
final preferenciasDeLaPersonaProvider = Provider<PreferenciasVoz>(
  (ref) => ref.watch(preferenciasVozProvider(ref.watch(personaDeLaVozProvider))),
);
