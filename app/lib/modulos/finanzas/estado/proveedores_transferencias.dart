/// Estado de las transferencias y del periodo de la aportación (Fase 8).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/sesion_efectiva.dart';
import '../../../diseno/proveedores.dart' show relojProvider;
import '../../../nucleo/contratos/roles.dart';
import '../../../nucleo/cola/proveedores_cola.dart';
import '../../../nucleo/papa/modo_papa.dart';
import '../../../nucleo/sesion/proveedores_sesion.dart';
import '../../../nucleo/sesion/servicio_sesion_supabase.dart';
import 'package:finanzas_dominio/finanzas_dominio.dart'
    show Cuenta, TipoCuenta, TipoLibro;

import '../datos/demostracion.dart';
import '../datos/fuente_tablas.dart';
import '../datos/transferencias.dart';
import 'proveedores.dart' show cargaFinanzasProvider, hoyFinanzasProvider;

/// Repositorio según la sesión (Supabase, o memoria en demostración).
final repositorioTransferenciasProvider = Provider<RepositorioTransferencias>((
  ref,
) {
  final sesion = ref.watch(sesionEfectivaProvider);
  final servicio = ref.watch(servicioSesionProvider);
  if (servicio is ServicioSesionSupabase && sesion?.hogarId != null) {
    return RepositorioTransferenciasSupabase(
      FuenteTablasSupabase(() => servicio.clienteActivo),
      cola: ref.watch(colaSinConexionProvider),
      personaId: sesion!.persona.id,
      hoy: () => ref.read(hoyFinanzasProvider),
    );
  }
  return RepositorioTransferenciasEnMemoria(
    personaId: sesion?.persona.id ?? '',
    duenoId: IdsDemostracion.dueno,
    parejaId: IdsDemostracion.pareja,
    reloj: ref.read(relojProvider).ahora,
  );
});

/// Qué parte es la persona activa frente a las rutas.
final parteTransferenciaProvider = Provider<ParteTransferencia>((ref) {
  final rol = ref.watch(sesionEfectivaProvider)?.rol;
  return switch (rol) {
    Rol.dueno => ParteTransferencia.dueno,
    Rol.coadministrador => ParteTransferencia.pareja,
    _ => ParteTransferencia.otra,
  };
});

/// Cuentas de dinero (efectivo o banco) del libro **personal** de la persona
/// activa: las únicas de las que el servidor admite una propuesta.
final cuentasParaProponerProvider = Provider<List<Cuenta>>((ref) {
  final carga = ref.watch(cargaFinanzasProvider).value;
  final yo = ref.watch(sesionEfectivaProvider)?.persona.id;
  if (carga == null || yo == null) return const [];
  final propios = {
    for (final l in carga.datos.libros)
      if (l.tipo == TipoLibro.personal && l.titularId == yo && l.activo) l.id,
  };
  return [
    for (final c in carga.datos.cuentas)
      if (c.libroId != null &&
          propios.contains(c.libroId) &&
          (c.tipo == TipoCuenta.efectivo || c.tipo == TipoCuenta.banco))
        c,
  ];
});

/// La persona que recibe en «pareja → dueño»: el único otro adulto con
/// Finanzas. Nulo si no hay una sola.
final duenoQueRecibeProvider = Provider<String?>((ref) {
  final carga = ref.watch(cargaFinanzasProvider).value;
  final yo = ref.watch(sesionEfectivaProvider)?.persona.id;
  if (carga == null || yo == null) return null;
  final otros = {...carga.adultosConFinanzas}..remove(yo);
  return otros.length == 1 ? otros.first : null;
});

/// Subcuentas de la casa (destino de las transferencias a la casa).
final subcuentasCasaProvider = FutureProvider<List<SubcuentaCasa>>(
  (ref) => ref.watch(repositorioTransferenciasProvider).subcuentas(),
);

final transferenciasProvider =
    AsyncNotifierProvider<TransferenciasNotifier, List<Transferencia>>(
      TransferenciasNotifier.new,
    );

class TransferenciasNotifier extends AsyncNotifier<List<Transferencia>> {
  RepositorioTransferencias get _repo =>
      ref.read(repositorioTransferenciasProvider);

  /// Con el módulo de Papá y Cuidados desconectado no se muestran los
  /// reembolsos de Papá (`Papá → persona`); siguen en el servidor.
  Future<List<Transferencia>> _lista() async {
    final todas = await _repo.listar();
    if (ref.read(modoPapaConectadoProvider)) return todas;
    return [
      for (final t in todas)
        if (t.ruta != RutaTransferencia.papaAPersona) t,
    ];
  }

  @override
  Future<List<Transferencia>> build() {
    ref.watch(repositorioTransferenciasProvider);
    ref.watch(modoPapaConectadoProvider);
    // Cuando la cola sube lo pendiente (una propuesta hecha sin señal), se lee
    // otra vez el estado real desde el servidor.
    try {
      ref.watch(pendientesPorSubirProvider);
    } catch (_) {
      // Sin cola configurada (demostración, pruebas): nada que vigilar.
    }
    return _lista();
  }

  Future<void> refrescar() async {
    try {
      state = AsyncData(await _lista());
    } catch (e, st) {
      if (!state.hasValue) state = AsyncError(e, st);
    }
  }

  Future<ResultadoPropuesta> proponer({
    required RutaTransferencia ruta,
    required int montoCentavos,
    String nota = '',
    String? subcuentaId,
    String? cuentaOrigenId,
    String? destinoPersonaId,
  }) async {
    final resultado = await _repo.enviarPropuesta(
      PropuestaTransferencia(
        ruta: ruta,
        cuentaOrigenId: cuentaOrigenId ?? '',
        destinoPersonaId: destinoPersonaId,
        montoCentavos: montoCentavos,
        fecha: ref.read(hoyFinanzasProvider),
        nota: nota,
        subcuentaId: subcuentaId,
      ),
    );
    await refrescar();
    return resultado;
  }

  /// Confirmar, rechazar o cancelar: siempre por un botón de la persona.
  Future<void> responder(String id, AccionTransferencia accion) async {
    await _repo.responder(id, accion);
    await refrescar();
  }
}

final periodoAportacionProvider =
    AsyncNotifierProvider<PeriodoAportacionNotifier, PeriodoAportacion>(
      PeriodoAportacionNotifier.new,
    );

class PeriodoAportacionNotifier extends AsyncNotifier<PeriodoAportacion> {
  @override
  Future<PeriodoAportacion> build() {
    ref.watch(repositorioTransferenciasProvider);
    return ref.read(repositorioTransferenciasProvider).periodo();
  }

  Future<void> fijar(PeriodoAportacion periodo) async {
    await ref.read(repositorioTransferenciasProvider).fijarPeriodo(periodo);
    state = AsyncData(periodo);
  }
}
