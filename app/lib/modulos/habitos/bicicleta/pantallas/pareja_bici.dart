/// El **modo pareja o equipo** dentro de «Bicicleta» (decisión D31, 8/dic/2026;
/// spec `fase-8-habitos-bicicleta.md`, 7.4, 16, 18 y 21).
///
/// Se comparte **solo la salida planeada** (día, hora y duración prevista), con el
/// consentimiento de las dos personas y revocable. Si sale solo, se queda para
/// él. Nunca la ruta, la ubicación, la distancia, la bicicleta ni el contacto: ni
/// los componentes de diseño ni el puente de la bici ([PuenteParejaBici]) tienen
/// dónde ponerlos.
///
/// Aquí viven las tres piezas que arma Hábitos con los componentes de
/// `diseno/pareja` y los datos de la plataforma (`proveedores_pareja.dart`):
///
/// - [TarjetaParejaBici]: la tarjeta «Salgo con mi pareja» de Ajustes (B9), con
///   las seis fases de [FaseModoPareja]. Dejar de compartir pide confirmación y
///   los errores salen con el mensaje de [ErrorPareja], nunca una excepción cruda.
/// - [FilasParejaBici]: en Planear (B2) y en la entrada (B1), **solo con el modo
///   activo**: «Mi pareja sale el sábado a las 8:00, unas 4 h» (solo lectura) y
///   la mía («Tu pareja ve tu salida…» o «Por compartir»).
/// - [AvisoPorRevisarPareja]: el texto amable de «Por revisar» para un 55000.
///
/// **Equipos:** teléfono y tablet personal ven, activan y revocan; la laptop ve y
/// revoca, pero no activa; la tablet pública no ve nada (ni siquiera consulta);
/// quien no usa Hábitos (cuidador, Hogar, cuenta maestra) tampoco.
///
/// Nada de lo compartido se guarda aquí, ni en la copia local de la bici, ni va a
/// un registro, ni a la IA: solo se dibuja.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/bicicleta/acceso_bicicleta.dart';
import '../../../../app/bicicleta/proveedores_pareja.dart';
import '../../../../diseno/pareja/pareja.dart' as ui;
import '../../../../diseno/proveedores.dart' show relojProvider;
import '../../../../diseno/valores_diseno.dart';
import '../../../../nucleo/base_local/base_local.dart' show RegistroPendiente;
import '../../../../nucleo/cola/contrato_pareja_bici.dart' show TipoColaPareja;
import '../casos_uso/servicio_bicicleta.dart';
import 'comun_bici.dart';
import 'textos_habitos_bici.dart';

// ------------------------------------------------------------------ conversión

/// Las seis fases de la plataforma, con los nombres del diseño.
ui.FasePareja fasePareja(FaseModoPareja f) => switch (f) {
  FaseModoPareja.noDisponible => ui.FasePareja.noDisponible,
  FaseModoPareja.sinConexion => ui.FasePareja.sinConexion,
  FaseModoPareja.apagado => ui.FasePareja.apagado,
  FaseModoPareja.esperando => ui.FasePareja.esperando,
  FaseModoPareja.conOferta => ui.FasePareja.conOferta,
  FaseModoPareja.activo => ui.FasePareja.activo,
};

/// La salida de mi pareja como la dibuja el diseño (**solo** día, hora y
/// duración; con el nombre de la pareja vigente).
ui.SalidaParejaVista vistaDeSalidaDeLaPareja(SalidaDeLaPareja s) =>
    ui.SalidaParejaVista(
      fecha: s.fecha,
      inicioMin: s.inicioMin,
      duracionMin: s.duracionMin,
      nombre: s.nombreDeLaPareja,
    );

/// La mía, con la marca «Por compartir» si aún no pudo enviarse.
ui.SalidaParejaVista vistaDeMiSalida(SalidaCompartidaMia s) =>
    ui.SalidaParejaVista(
      fecha: s.fecha,
      inicioMin: s.inicioMin,
      duracionMin: s.duracionMin,
      porCompartir: s.porCompartir,
    );

/// Lo que dice la pantalla tras intentar compartir la salida planeada.
String textoDeDestino(DestinoDeMiSalida? d) => switch (d) {
  DestinoDeMiSalida.compartida => TextosHabitosBici.compartidaOk,
  DestinoDeMiSalida.sinSenal => TextosHabitosBici.compartidaSinSenal,
  DestinoDeMiSalida.sinVinculo => TextosHabitosBici.compartidaSinVinculo,
  DestinoDeMiSalida.equipoNoAdmite => TextosHabitosBici.compartidaOtroEquipo,
  DestinoDeMiSalida.revocacionPendiente =>
    TextosHabitosBici.compartidaRevocando,
  null => TextosHabitosBici.compartidaNoSePudo,
};

/// El mensaje de un fallo del modo pareja: el de [ErrorPareja] (que nunca carga
/// nombres ni ids) o uno genérico. Nunca el texto de una excepción cruda.
String mensajeDeErrorPareja(Object error) =>
    error is ErrorPareja ? error.mensaje : TextosHabitosBici.parejaNoSePudo;

// --------------------------------------------------------------------- tarjeta

/// La tarjeta «Salgo con mi pareja» (Ajustes, B9). Con la fase `noDisponible`
/// (tablet pública, quien no usa Hábitos) **no dibuja nada** y no consulta nada.
/// Cuando dibuja, deja un espacio **arriba** (el de entre tarjetas): así, sin ella,
/// no queda un hueco.
class TarjetaParejaBici extends ConsumerStatefulWidget {
  const TarjetaParejaBici({super.key});

  @override
  ConsumerState<TarjetaParejaBici> createState() => _EstadoTarjetaParejaBici();
}

class _EstadoTarjetaParejaBici extends ConsumerState<TarjetaParejaBici> {
  /// Un toque a la vez: mientras una acción espera al servidor, no se acepta otra.
  bool _ocupada = false;

  Future<void> _hacer(
    Future<String> Function(AccionesPareja acciones) accion,
  ) async {
    if (_ocupada) return;
    _ocupada = true;
    String texto;
    try {
      texto = await accion(ref.read(accionesParejaProvider));
    } on ErrorPareja catch (e) {
      texto = e.mensaje;
    } catch (_) {
      texto = TextosHabitosBici.parejaNoSePudo;
    } finally {
      _ocupada = false;
    }
    if (mounted) avisarBici(context, texto);
  }

  Future<void> _conceder(String id) => _hacer((a) async {
    final e = await a.conceder(id);
    return e != null && e.vigente
        ? TextosHabitosBici.parejaYaCompartes
        : TextosHabitosBici.parejaPidioAceptar;
  });

  Future<void> _rechazar(String id) => _hacer((a) async {
    await a.rechazar(id);
    return TextosHabitosBici.parejaRechazada;
  });

  Future<void> _revocar() => _hacer((a) async {
    final r = await a.revocar();
    return r == ResultadoRevocar.enCola
        ? TextosHabitosBici.parejaRevocadaEnCola
        : TextosHabitosBici.parejaRevocada;
  });

  void _reintentar() => ref.read(accionesParejaProvider).refrescar();

  @override
  Widget build(BuildContext context) {
    // La tablet pública y quien no usa Hábitos no ven nada, y ni se consulta.
    if (!ref.watch(accesoParejaProvider).puedeVer) {
      return const SizedBox.shrink();
    }
    final v = ValoresDiseno.de(context);
    // Al volver a consultar tras una acción se queda la tarjeta de antes (sin
    // parpadeo de «Cargando»).
    final tarjeta = ref
        .watch(modoParejaProvider)
        .when(
          skipLoadingOnReload: true,
          loading: () => const ui.TarjetaModoPareja(
            fase: ui.FasePareja.apagado,
            estado: ui.EstadoVistaPareja.cargando,
          ),
          error: (_, _) => ui.TarjetaModoPareja(
            fase: ui.FasePareja.apagado,
            estado: ui.EstadoVistaPareja.error,
            alReintentar: _reintentar,
          ),
          data: _tarjeta,
        );
    if (tarjeta is SizedBox) return tarjeta;
    return Padding(
      padding: EdgeInsets.only(top: v.espacio * 1.5),
      child: tarjeta,
    );
  }

  Widget _tarjeta(ModoPareja modo) {
    final fase = fasePareja(modo.fase);
    if (fase == ui.FasePareja.noDisponible) return const SizedBox.shrink();
    if (fase == ui.FasePareja.sinConexion) {
      return ui.TarjetaModoPareja(
        fase: fase,
        alReintentar: _reintentar,
      );
    }
    // Solo se pide quién puede ser mi pareja cuando se va a elegir.
    var candidatas = const <ui.OfertaParejaVista>[];
    if (modo.fase == FaseModoPareja.apagado && modo.puedeActivar) {
      final c = ref.watch(candidatasParejaProvider);
      if (c.isLoading && !c.hasValue) {
        return ui.TarjetaModoPareja(
          fase: fase,
          estado: ui.EstadoVistaPareja.cargando,
        );
      }
      final lista = c.value;
      if (lista == null) {
        return ui.TarjetaModoPareja(
          fase: ui.FasePareja.sinConexion,
          alReintentar: _reintentar,
        );
      }
      candidatas = [
        for (final p in lista)
          ui.OfertaParejaVista(id: p.id, nombre: p.nombre),
      ];
    }
    return ui.TarjetaModoPareja(
      key: const ValueKey('bici-pareja'),
      fase: fase,
      nombreDeLaPareja: modo.nombreDeLaPareja,
      invitadaA: modo.invitadaA?.nombre,
      ofertas: [
        for (final o in modo.ofertas)
          ui.OfertaParejaVista(id: o.id, nombre: o.nombre),
      ],
      candidatas: candidatas,
      puedeActivar: modo.puedeActivar,
      puedeRevocar: modo.puedeRevocar,
      alConceder: _conceder,
      alRechazar: _rechazar,
      alRevocar: _revocar,
      alReintentar: _reintentar,
    );
  }
}

// ----------------------------------------------------------------------- filas

/// Las filas de salida compartida de Planear (B2) y de la entrada (B1): la de mi
/// pareja (solo lectura) y la mía. **Solo con el modo activo**; con cualquier otra
/// fase, en la tablet pública o sin Hábitos, no dibujan nada.
///
/// Con [servicio], si el modo está activo en este equipo y aún no hay una salida
/// mía compartida, ofrece *Compartir mi salida del sábado* (un toque).
class FilasParejaBici extends ConsumerWidget {
  const FilasParejaBici({super.key, this.servicio});

  final ServicioBicicleta? servicio;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(accesoParejaProvider).puedeVer) {
      return const SizedBox.shrink();
    }
    final modo = ref.watch(modoParejaProvider).value;
    if (modo == null || !modo.activo) return const SizedBox.shrink();
    final v = ValoresDiseno.de(context);
    final gap = SizedBox(height: v.espacio * 1.5);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        gap,
        if (modo.veLaSalidaDeLaPareja) const _FilaDeLaPareja(),
        if (modo.veLaSalidaDeLaPareja && modo.seComparteMiSalida) gap,
        if (modo.seComparteMiSalida) _FilaMia(servicio: servicio),
      ],
    );
  }
}

class _FilaDeLaPareja extends ConsumerWidget {
  const _FilaDeLaPareja();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hoy = ref.watch(relojProvider).ahora();
    final salidas = ref.watch(salidasDeMiParejaProvider);
    const mensajes = ui.MensajesEstadoPareja(
      sinConexion: 'Sin conexión. No se pudo ver la salida de tu pareja.',
    );
    return salidas.when(
      skipLoadingOnReload: true,
      loading: () => const ui.FilaSalidaDeLaPareja(
        estado: ui.EstadoVistaPareja.cargando,
        mensajes: mensajes,
      ),
      error: (_, _) => ui.FilaSalidaDeLaPareja(
        estado: ui.EstadoVistaPareja.error,
        mensajes: mensajes,
        alReintentar: () => ref.read(accionesParejaProvider).refrescar(),
      ),
      data: (lista) {
        if (lista == null) {
          return ui.FilaSalidaDeLaPareja(
            estado: ui.EstadoVistaPareja.sinConexion,
            mensajes: mensajes,
            alReintentar: () => ref.read(accionesParejaProvider).refrescar(),
          );
        }
        return ui.FilaSalidaDeLaPareja(
          key: const ValueKey('bici-pareja-sale'),
          salida: lista.isEmpty ? null : vistaDeSalidaDeLaPareja(lista.first),
          hoy: hoy,
          mensajes: mensajes,
        );
      },
    );
  }
}

class _FilaMia extends ConsumerStatefulWidget {
  const _FilaMia({required this.servicio});

  final ServicioBicicleta? servicio;

  @override
  ConsumerState<_FilaMia> createState() => _EstadoFilaMia();
}

class _EstadoFilaMia extends ConsumerState<_FilaMia> {
  bool _ocupada = false;

  Future<void> _compartir() async {
    final s = widget.servicio;
    if (s == null || _ocupada) return;
    _ocupada = true;
    DestinoDeMiSalida? destino;
    try {
      destino = await s.compartirSalidaPlaneada();
    } finally {
      _ocupada = false;
    }
    if (mounted) avisarBici(context, textoDeDestino(destino));
  }

  @override
  Widget build(BuildContext context) {
    final reloj = ref.watch(relojProvider).ahora();
    final hoy = DateTime(reloj.year, reloj.month, reloj.day);
    final mias = ref.watch(misSalidasCompartidasProvider);
    final lista = mias.value;
    SalidaCompartidaMia? proxima;
    for (final s in lista ?? const <SalidaCompartidaMia>[]) {
      if (!s.fecha.isBefore(hoy)) {
        proxima = s;
        break;
      }
    }
    final fila = mias.isLoading && !mias.hasValue
        ? const ui.FilaMiSalidaCompartida(estado: ui.EstadoVistaPareja.cargando)
        : ui.FilaMiSalidaCompartida(
            key: const ValueKey('bici-pareja-mia'),
            salida: proxima == null ? null : vistaDeMiSalida(proxima),
            hoy: hoy,
          );
    final puedeOfrecer = widget.servicio != null && proxima == null && lista != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        fila,
        if (puedeOfrecer) ...[
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              key: const ValueKey('bici-compartir-mi-salida'),
              onPressed: _compartir,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(ui.zonaTactilPareja, 56),
              ),
              icon: const Icon(Icons.share_outlined, size: 20),
              label: const Text(TextosHabitosBici.compartirMiSalida),
            ),
          ),
        ],
      ],
    );
  }
}

// ----------------------------------------------------------------- por revisar

/// El aviso amable de «Por revisar» para una salida compartida que el servidor no
/// aceptó con 55000 (falta el consentimiento de los dos): «Activa el modo pareja»
/// y un botón que lleva a la tarjeta del modo pareja (Ajustes de la bici). En la
/// laptop dice que se activa desde el teléfono.
class AvisoPorRevisarPareja extends ConsumerWidget {
  const AvisoPorRevisarPareja({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => ui.AvisoActivaModoPareja(
    puedeActivar: ref.watch(accesoParejaProvider).puedeConceder,
    alIrAlModo: () => context.go(DestinoBici.ajustes.ruta),
  );
}

/// ¿Este registro de «Por revisar» es una salida compartida que el servidor negó
/// por falta de consentimiento (55000)?
bool esSalidaCompartidaSinConsentimiento(RegistroPendiente r) =>
    r.tipo == TipoColaPareja.salidaCompartida &&
    (r.ultimoError ?? '').contains('55000');

/// Lo que «Por revisar» (plataforma) pide a Hábitos para explicar un registro
/// con palabras amables: el aviso del modo pareja para un 55000; `null` para
/// cualquier otro registro (la plataforma muestra lo suyo).
Widget? explicacionDeRegistroDeHabitos(
  BuildContext context,
  RegistroPendiente r,
) => esSalidaCompartidaSinConsentimiento(r)
    ? const AvisoPorRevisarPareja()
    : null;
