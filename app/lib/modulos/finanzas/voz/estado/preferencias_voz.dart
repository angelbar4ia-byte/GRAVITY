/// Preferencias locales de «Registrar por voz» (por equipo; nada sensible).
///
/// El aviso «lo que digas aquí lo puede oír quien esté cerca» sale completo la
/// primera vez; después queda un icono discreto. En el ajuste «Voz» de
/// Finanzas se puede volver a ver completo siempre (respuesta del dueño,
/// 11/dic/2026). Solo guarda dos casillas; nunca texto dictado ni cifras.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract interface class AlmacenPreferenciasVoz {
  Future<bool> leerVisto();
  Future<void> guardarVisto(bool valor);
  Future<bool> leerSiempre();
  Future<void> guardarSiempre(bool valor);
}

class AlmacenPreferenciasVozMemoria implements AlmacenPreferenciasVoz {
  AlmacenPreferenciasVozMemoria({this.visto = false, this.siempre = false});
  bool visto;
  bool siempre;

  @override
  Future<bool> leerVisto() async => visto;
  @override
  Future<void> guardarVisto(bool valor) async => visto = valor;
  @override
  Future<bool> leerSiempre() async => siempre;
  @override
  Future<void> guardarSiempre(bool valor) async => siempre = valor;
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

  @override
  Future<bool> leerVisto() => _leer(llaveVisto);
  @override
  Future<void> guardarVisto(bool valor) => _guardar(llaveVisto, valor);
  @override
  Future<bool> leerSiempre() => _leer(llaveSiempre);
  @override
  Future<void> guardarSiempre(bool valor) => _guardar(llaveSiempre, valor);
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
  @override
  PreferenciasVoz build() {
    _cargar();
    return const PreferenciasVoz();
  }

  Future<void> _cargar() async {
    final a = ref.read(almacenPreferenciasVozProvider);
    final visto = await a.leerVisto();
    final siempre = await a.leerSiempre();
    state = PreferenciasVoz(cargado: true, visto: visto, siempre: siempre);
  }

  /// Se llama cuando el aviso completo ya se mostró.
  void marcarVisto() {
    if (!state.cargado || state.visto) return;
    state = PreferenciasVoz(cargado: true, visto: true, siempre: state.siempre);
    ref.read(almacenPreferenciasVozProvider).guardarVisto(true);
  }

  void fijarSiempre(bool valor) {
    state = PreferenciasVoz(
      cargado: true,
      visto: state.visto,
      siempre: valor,
    );
    ref.read(almacenPreferenciasVozProvider).guardarSiempre(valor);
  }
}

final preferenciasVozProvider =
    NotifierProvider<PreferenciasVozNotifier, PreferenciasVoz>(
      PreferenciasVozNotifier.new,
    );
