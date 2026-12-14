/// «Registrar por voz» (spec fase-8 registro por voz, 3): pantalla completa con
/// una línea de tiempo que se arma mientras la persona habla (una tarjeta por
/// movimiento, tarjeta de ticket para varios rubros), preguntas solo de lo que
/// falta y un «Guardar todo» que **siempre** pide un toque.
///
/// Complementa, no sustituye, las hojas manuales de Gasto, Ingreso extra y
/// recibo (3.1): arriba hay «Registro manual». Sin micrófono (Windows, tablet
/// pública, sin permiso, sin modelo sin conexión o sin aprobar la prueba V0)
/// la pantalla funciona escribiendo la frase, con el mismo intérprete.
///
/// Privacidad: la pantalla no usa el asistente ni su historial (S5), no
/// registra nada (S2), no guarda audio (S1) y se marca sin capturas desde donde
/// se abre (`PantallaSegura`).
library;

import 'package:finanzas_dominio/finanzas_dominio.dart'
    hide
        Semaforo,
        formatearCentavos,
        TipoLibro,
        VisibilidadLibro,
        puntosBaseEnCien;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../diseno/diseno.dart';
import '../../../../nucleo/contratos/roles.dart';
import '../../estado/proveedores.dart';
import '../../pantallas/comunes.dart' show avisarError;
import '../../pantallas/registro/hoja_gasto.dart'
    show HojaRegistrarGasto, mensajeGuardado;
import '../estado/proveedores_voz.dart' show esTabletPublicaProvider;
import '../estado/avisos_app_voz.dart';
import '../estado/preferencias_voz.dart';
import '../estado/sesion_voz.dart';
import '../reconocedor/reconocedor_voz.dart';
import 'dock_voz.dart';
import 'editar_campo_voz.dart';
import 'tarjeta_traspaso_voz.dart';
import 'tarjeta_voz.dart';
import 'textos_voz.dart';

class PantallaRegistrarPorVoz extends ConsumerStatefulWidget {
  const PantallaRegistrarPorVoz({super.key});

  @override
  ConsumerState<PantallaRegistrarPorVoz> createState() => _EstadoPantalla();
}

class _EstadoPantalla extends ConsumerState<PantallaRegistrarPorVoz>
    with WidgetsBindingObserver {
  final _campo = TextEditingController();
  final _desplazamiento = ScrollController();
  final _focoGuardar = FocusNode(debugLabel: 'voz-guardar-todo');
  final _focoConfirmar = FocusNode(debugLabel: 'voz-confirmar-traspaso');
  final _focoDeshacer = FocusNode(debugLabel: 'voz-deshacer-lote');
  bool _iniciado = false;
  int _elementos = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _campo.dispose();
    _desplazamiento.dispose();
    _focoGuardar.dispose();
    _focoConfirmar.dispose();
    _focoDeshacer.dispose();
    super.dispose();
  }

  /// Al volver a la pantalla (por ejemplo tras instalar el modelo) se vuelve a
  /// comprobar la puerta; no pide permisos.
  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    // V-A2: al irse a segundo plano el micrófono se apaga y NO se reanuda
    // solo: volver a escuchar exige un toque en el micrófono.
    if (estado == AppLifecycleState.paused ||
        estado == AppLifecycleState.inactive ||
        estado == AppLifecycleState.hidden ||
        estado == AppLifecycleState.detached) {
      ref.read(sesionVozProvider.notifier).detenerPorSegundoPlano();
      return;
    }
    final c = ref.read(contextoFinanzasProvider).value;
    if (estado == AppLifecycleState.resumed && c != null) {
      ref.read(sesionVozProvider.notifier).iniciar(c);
    }
  }

  void _enviar() {
    final t = _campo.text;
    if (t.trim().isEmpty) return;
    _campo.clear();
    ref.read(sesionVozProvider.notifier).decir(t);
  }

  Future<void> _editar(
    ContextoFinanzas c,
    ContextoDeVoz ctx,
    CampoTarjeta campo,
    BorradorMovimiento b,
  ) async {
    final cambio = await elegirCampoDeVoz(
      context,
      campo: campo,
      b: b,
      ctx: ctx,
      datos: c.datos,
    );
    if (cambio != null && mounted) {
      ref.read(sesionVozProvider.notifier).editar(b.id, cambio);
    }
  }

  @override
  Widget build(BuildContext context) {
    final asincrono = ref.watch(contextoFinanzasProvider);
    final c = asincrono.value;
    if (c != null && !_iniciado) {
      _iniciado = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(sesionVozProvider.notifier).iniciar(c);
      });
    }
    ref.listen(sesionVozProvider.select((s) => s.guardados), (antes, ahora) {
      final lote = ref.read(sesionVozProvider).loteGuardado;
      if (lote != null && ahora > (antes ?? 0)) {
        // Deshacer pasa por la sesión: además de anular, deja pendiente el pago
        // fijo que se hubiera vinculado.
        mostrarAvisoDeshacer(
          context,
          mensaje: mensajeGuardado(lote),
          alDeshacer: () async {
            await ref.read(sesionVozProvider.notifier).deshacer();
          },
        );
      }
    });
    // «Guardar» dicho en voz: el foco va al botón; el guardado exige el toque.
    ref.listen(sesionVozProvider.select((s) => s.pedidosDeToqueGuardar), (
      antes,
      ahora,
    ) {
      if (ahora > (antes ?? 0)) _focoGuardar.requestFocus();
    });
    ref.listen(sesionVozProvider.select((s) => s.pedidosDeToqueConfirmar), (
      antes,
      ahora,
    ) {
      if (ahora > (antes ?? 0)) _focoConfirmar.requestFocus();
    });
    // «Deshacer» dicho: el foco va al botón; el contraasiento exige el toque.
    ref.listen(sesionVozProvider.select((s) => s.pedidosDeToqueDeshacer), (
      antes,
      ahora,
    ) {
      if (ahora > (antes ?? 0)) _focoDeshacer.requestFocus();
    });
    ref.listen(sesionVozProvider.select((s) => s.errores), (antes, ahora) {
      final e = ref.read(sesionVozProvider).error;
      if (e != null && ahora > (antes ?? 0)) avisarError(context, e);
    });
    final s = ref.watch(sesionVozProvider);
    final prefs = ref.watch(preferenciasDeLaPersonaProvider);
    final ocultos = ref.watch(montosOcultosProvider);
    // Sigue el final de la lista mientras la persona no la mueva.
    if (s.items.length + (s.parcial.isEmpty ? 0 : 1) != _elementos) {
      _elementos = s.items.length + (s.parcial.isEmpty ? 0 : 1);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_desplazamiento.hasClients) {
          _desplazamiento.animateTo(
            _desplazamiento.position.maxScrollExtent,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
          );
        }
      });
    }
    final conv = s.conversacion;
    final conMicrofono =
        s.puerta?.ofreceMicrofono == true && !s.sinLibro && c != null;
    final tarjetas = conv?.tarjetas ?? const [];
    final fechasPendientes = conv == null || c == null
        ? const <String>[]
        : borradoresConFechaPorConfirmar(
            c.datos,
            conv.borradores,
            c.hoy,
            confirmadas: s.fechasConfirmadas,
            pasadasAHoy: s.fechasDichas.keys.toSet(),
          );
    final puedeGuardar =
        conv?.puedeGuardar == true && !s.ocupado && fechasPendientes.isEmpty;
    return TemaModulo(
      modulo: Modulo.finanzas,
      child: Builder(
        builder: (contexto) => Scaffold(
          appBar: AppBar(
            title: const Text(tituloRegistrarPorVoz),
            actions: [
              if (conMicrofono)
                IconButton(
                  key: const ValueKey('voz-alternar-escribir'),
                  tooltip: s.escribiendo
                      ? 'Hablar en vez de escribir'
                      : 'Escribir en vez de hablar',
                  constraints: const BoxConstraints(
                    minWidth: zonaTactilMinima,
                    minHeight: zonaTactilMinima,
                  ),
                  icon: Icon(
                    s.escribiendo ? Icons.mic_none : Icons.keyboard_outlined,
                  ),
                  onPressed: ref.read(sesionVozProvider.notifier).alternarEscribir,
                ),
              if (conMicrofono &&
                  prefs.cargado &&
                  !(prefs.avisoCompleto || s.avisoMostrado))
                IconButton(
                  key: const ValueKey('voz-oido-icono'),
                  tooltip: avisoOidoCercano,
                  constraints: const BoxConstraints(
                    minWidth: zonaTactilMinima,
                    minHeight: zonaTactilMinima,
                  ),
                  icon: const Icon(Icons.hearing_outlined),
                  onPressed: () => ScaffoldMessenger.of(contexto)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      const SnackBar(content: Text(avisoOidoCercano)),
                    ),
                ),
              IconButton(
                key: const ValueKey('voz-ajustes'),
                tooltip: 'Ajustes de voz',
                constraints: const BoxConstraints(
                  minWidth: zonaTactilMinima,
                  minHeight: zonaTactilMinima,
                ),
                icon: const Icon(Icons.tune),
                onPressed: () => showModalBottomSheet<void>(
                  context: contexto,
                  showDragHandle: true,
                  builder: (_) => const SafeArea(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: AjusteVozFinanzas(),
                    ),
                  ),
                ),
              ),
              IconButton(
                key: const ValueKey('voz-registro-manual'),
                tooltip: 'Registro manual',
                constraints: const BoxConstraints(
                  minWidth: zonaTactilMinima,
                  minHeight: zonaTactilMinima,
                ),
                icon: const Icon(Icons.edit_note),
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  showDragHandle: true,
                  builder: (_) => const HojaRegistrarGasto(),
                ),
              ),
            ],
          ),
          body: c == null
              ? Center(
                  child: asincrono.hasError
                      ? const Text('No se pudo abrir Finanzas.')
                      : const CircularProgressIndicator(),
                )
              : Column(
                  children: [
                    Expanded(
                      child: _Linea(
                        s: s,
                        c: c,
                        ocultos: ocultos,
                        tarjetas: tarjetas,
                        controlador: _desplazamiento,
                        focoConfirmar: _focoConfirmar,
                        alEditar: (ctx, campo, b) => _editar(c, ctx, campo, b),
                      ),
                    ),
                    if (s.loteGuardado != null &&
                        s.items.whereType<ItemGuardado>().lastOrNull?.deshecho ==
                            false)
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: TextButton.icon(
                            key: const ValueKey('voz-deshacer'),
                            focusNode: _focoDeshacer,
                            style: TextButton.styleFrom(
                              minimumSize: const Size(48, 48),
                            ),
                            onPressed: s.ocupado
                                ? null
                                : () => ref
                                      .read(sesionVozProvider.notifier)
                                      .deshacer(),
                            icon: const Icon(Icons.undo),
                            label: const Text('Deshacer lo último'),
                          ),
                        ),
                      ),
                    DockVoz(
                      estado: _textoDeEstado(s, ocultos),
                      conMicrofono: conMicrofono,
                      escuchando: s.fase == FaseVoz.escuchando,
                      ocupado: s.ocupado,
                      alTocarMicrofono: ref
                          .read(sesionVozProvider.notifier)
                          .tocarMicrofono,
                      escribiendo: s.escribiendo && !s.sinLibro,
                      campo: _campo,
                      alEnviar: _enviar,
                      cantidadParaGuardar: tarjetas.fold<int>(
                        0,
                        (n, t) => n + t.length,
                      ),
                      focoGuardar: _focoGuardar,
                      alGuardar: puedeGuardar
                          ? ref.read(sesionVozProvider.notifier).guardar
                          : null,
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  String _textoDeEstado(EstadoSesionVoz s, bool ocultos) {
    final conv = s.conversacion;
    switch (s.fase) {
      case FaseVoz.sinComprobar:
        return textoRevisandoMicrofono;
      case FaseVoz.pidiendoPermiso:
        return 'Pidiendo permiso del micrófono…';
      case FaseVoz.guardando:
        return 'Guardando…';
      case FaseVoz.escuchando:
        return s.parcial.isEmpty || ocultos || s.ocultarLoDicho
            ? 'Te escucho…'
            : 'Entendiendo…';
      case FaseVoz.procesando:
        return 'Entendiendo…';
      case FaseVoz.reposo:
        break;
    }
    if (s.sinLibro) return textoSinLibro;
    if (conv != null && conv.borradores.isNotEmpty) {
      if (conv.siguientePregunta != null) return 'Contesta la pregunta.';
      return conv.puedeGuardar
          ? 'Revisa y guarda.'
          : 'Revisa lo que está en rojo o en amarillo.';
    }
    return s.puerta?.ofreceMicrofono == true
        ? 'Toca el micrófono y habla.'
        : 'Escribe una frase.';
  }
}

class _Linea extends ConsumerWidget {
  const _Linea({
    required this.s,
    required this.c,
    required this.ocultos,
    required this.tarjetas,
    required this.controlador,
    required this.alEditar,
    this.focoConfirmar,
  });

  final FocusNode? focoConfirmar;
  final EstadoSesionVoz s;
  final ContextoFinanzas c;
  final bool ocultos;
  final List<List<BorradorMovimiento>> tarjetas;
  final ScrollController controlador;
  final void Function(ContextoDeVoz, CampoTarjeta, BorradorMovimiento)
  alEditar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sesion = ref.read(sesionVozProvider.notifier);
    final conv = s.conversacion;
    final hijos = <Widget>[];
    final v = ValoresDiseno.de(context);

    hijos.add(_Encabezado(s: s));
    if (conv != null) {
      final nombres = NombresVoz(conv.ctx);
      final primeroListo = conv.traspasos
          .where((t) => conv.puedeConfirmarTraspaso(t.id))
          .firstOrNull
          ?.id;
      for (var i = 0; i < s.items.length; i++) {
        final item = s.items[i];
        final ultimo = i == s.items.length - 1;
        switch (item) {
          case ItemTu(:final texto):
            if (!s.ocultarLoDicho && !ocultos) {
              hijos.add(_Burbuja(texto: texto, esMia: true));
            }
          case ItemAviso(:final aviso):
            hijos.add(
              _Burbuja(
                texto: textoDeAviso(aviso),
                esMia: false,
                acciones: ultimo &&
                        (aviso == AvisoDeTurno.noEntendi ||
                            aviso == AvisoDeTurno.respuestaNoEntendida) &&
                        s.puerta?.ofreceMicrofono == true
                    ? [
                        TextButton(
                          key: const ValueKey('voz-reintentar'),
                          style: _estiloBoton(),
                          onPressed: sesion.tocarMicrofono,
                          child: const Text('Reintentar'),
                        ),
                        TextButton(
                          key: const ValueKey('voz-escribir'),
                          style: _estiloBoton(),
                          onPressed: sesion.alternarEscribir,
                          child: const Text('Escribir'),
                        ),
                      ]
                    : const [],
              ),
            );
          case ItemErrorVoz(:final codigo):
            hijos.add(_Burbuja(texto: textoDeError(codigo), esMia: false));
          case ItemSilencio():
            hijos.add(
              const _Burbuja(
                texto: 'Dejé de escuchar porque no dijiste nada. Toca el micrófono.',
                esMia: false,
              ),
            );
          case ItemTarjetas(:final ids):
            for (final t in tarjetas) {
              if (!ids.contains(t.first.id)) continue;
              hijos.add(
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: TarjetaVoz(
                    key: ValueKey('tarjeta-${t.first.id}'),
                    lineas: t,
                    nombres: nombres,
                    ocultos: ocultos,
                    mostrarLibro: conv.ctx.libros.length > 1,
                    avisos: [
                      for (final a in conv.avisos)
                        if (t.any((l) => l.id == a.borradorId)) a,
                    ],
                    alEditar: (campo, b) => alEditar(conv.ctx, campo, b),
                    alQuitar: () => sesion.quitar(t.first.id),
                    alReconocer: (b, t) => sesion.reconocer(b.id, t),
                  ),
                ),
              );
              {
                final pagos = pagosFijosQueCoinciden(c.datos, t, c.hoy);
                for (final p in pagos) {
                  hijos.add(
                    _RenglonPagoFijo(
                      pago: p,
                      vinculado: s.vincular.contains(p.borradorId),
                      alAlternar: () => sesion.alternarVincular(p.borradorId),
                    ),
                  );
                }
                final primera = t.first;
                final libroId = primera.libro.valor;
                final fechaDeLaTarjeta = fechaDelBorrador(primera, c.hoy);
                final dicha = s.fechasDichas[primera.id];
                final cerrada =
                    libroId != null &&
                    semanaCerradaDe(c.datos, libroId, fechaDeLaTarjeta);
                if (dicha != null || cerrada) {
                  final estado = dicha != null
                      ? EleccionDeFecha.conFechaDeHoy
                      : (s.fechasConfirmadas[primera.id] == fechaDeLaTarjeta
                            ? EleccionDeFecha.conFechaDicha
                            : EleccionDeFecha.pendiente);
                  hijos.add(
                    _RenglonSemana(
                      id: primera.id,
                      fechaDicha: dicha ?? fechaDeLaTarjeta,
                      estado: estado,
                      alGuardarConLaDicha: () {
                        for (final l in t) {
                          sesion.confirmarFechaDicha(l.id);
                        }
                      },
                      alRegistrarHoy: () {
                        for (final l in t) {
                          sesion.registrarEnEstaSemana(l.id);
                        }
                      },
                      alCambiar: () {
                        for (final l in t) {
                          sesion.cambiarEleccionDeFecha(l.id);
                        }
                      },
                    ),
                  );
                }
              }
            }
          case ItemTarjetasTraspaso(:final ids):
            for (final t in conv.traspasos) {
              if (!ids.contains(t.id)) continue;
              hijos.add(
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: TarjetaTraspasoVoz(
                    borrador: t,
                    conv: conv,
                    ocultos: ocultos,
                    focoConfirmar: t.id == primeroListo ? focoConfirmar : null,
                    alElegir: (p, o) => sesion.elegirTraspaso(t.id, p, o),
                    alConfirmar: () => sesion.confirmarTraspaso(t.id),
                    alQuitar: () => sesion.quitarTraspaso(t.id),
                    alReconocer: (tipo) => sesion.reconocer(t.id, tipo),
                  ),
                ),
              );
            }
          case ItemPropuestaEnviada():
            hijos.add(
              const _Burbuja(texto: textoPropuestaEnviada, esMia: false),
            );
          case ItemPropuestaEnCola():
            hijos.add(
              const _Burbuja(texto: textoPropuestaEnCola, esMia: false),
            );
          case ItemCrearLibro():
            hijos.add(
              _PreguntaCrearLibro(
                propuesta: propuestaDeLibroNuevo(c, item.nombre),
                alCrear: () => sesion.crearLibroNuevo(item),
                alNo: sesion.descartarPreguntaDeLibro,
              ),
            );
          case ItemLibroNuevo(
            :final resultado,
            :final nombre,
            :final parejaNombre,
          ):
            hijos.add(
              _LineaLibroNuevo(
                resultado: resultado,
                nombre: nombre,
                parejaNombre: parejaNombre,
              ),
            );
          case ItemGuardado(
            :final cantidad,
            :final enCola,
            :final deshecho,
            :final vinculados,
            :final sinVincular,
          ):
            hijos.add(
              _LineaGuardado(
                cantidad: cantidad,
                enCola: enCola,
                deshecho: deshecho,
                vinculados: vinculados,
                sinVincular: sinVincular,
              ),
            );
        }
      }
      final pregunta = conv.siguientePregunta;
      if (pregunta != null) {
        hijos.add(
          _Pregunta(
            pregunta: pregunta,
            ocultos: ocultos,
            alElegir: (id) => _elegir(context, ref, conv, pregunta, id),
          ),
        );
      }
      final porAnular = s.anulacionPropuesta;
      if (porAnular != null) {
        hijos.add(
          _TarjetaAnular(
            movimiento: c.datos.movimientos
                .where((m) => m.id == porAnular)
                .firstOrNull,
            nombres: nombres,
            ocultos: ocultos,
            alAnular: sesion.anularPropuesta,
            alDejar: sesion.dejarLaAnulacion,
          ),
        );
      }
    }
    if (s.parcial.isNotEmpty && !s.ocultarLoDicho && !ocultos) {
      hijos.add(_Burbuja(texto: s.parcial, esMia: true, parcial: true));
    }
    if (conv != null && s.items.isNotEmpty && !ocultos) {
      hijos.add(
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton(
            key: const ValueKey('voz-ocultar-dicho'),
            style: _estiloBoton(),
            onPressed: sesion.alternarOcultarLoDicho,
            child: Text(
              s.ocultarLoDicho ? 'Mostrar lo que dije' : 'Ocultar lo que dije',
              style: v.lectura(tamano: 13, color: v.textoTenue),
            ),
          ),
        ),
      );
    }
    return ListView(
      key: const ValueKey('voz-linea'),
      controller: controlador,
      padding: const EdgeInsets.all(16),
      children: hijos,
    );
  }

  Future<void> _elegir(
    BuildContext context,
    WidgetRef ref,
    Conversacion conv,
    PreguntaPendiente p,
    String opcionId,
  ) async {
    final sesion = ref.read(sesionVozProvider.notifier);
    final base = conv.borradores.where((b) => p.borradorIds.contains(b.id));
    if (opcionId == OpcionDeRespuesta.otra && base.isNotEmpty) {
      final campo = switch (p.tipo) {
        TipoPreguntaVoz.cuenta => CampoTarjeta.cuenta,
        TipoPreguntaVoz.categoria => CampoTarjeta.categoria,
        TipoPreguntaVoz.libro => CampoTarjeta.libro,
        TipoPreguntaVoz.quienPago => CampoTarjeta.quienPago,
        _ => null,
      };
      if (campo == null) return;
      final cambio = await elegirCampoDeVoz(
        context,
        campo: campo,
        b: base.first,
        ctx: conv.ctx,
        datos: c.datos,
      );
      if (cambio != null) {
        for (final id in p.borradorIds) {
          sesion.editar(id, cambio);
        }
      }
      return;
    }
    if (opcionId == OpcionDeRespuesta.otroDia && base.isNotEmpty) {
      final cambio = await elegirCampoDeVoz(
        context,
        campo: CampoTarjeta.fecha,
        b: base.first,
        ctx: conv.ctx,
        datos: c.datos,
      );
      if (cambio != null) {
        for (final id in p.borradorIds) {
          sesion.editar(id, cambio);
        }
      }
      return;
    }
    sesion.elegir(p, opcionId);
  }
}

ButtonStyle _estiloBoton() => TextButton.styleFrom(
  minimumSize: const Size(zonaTactilMinima, zonaTactilMinima),
);

/// Lo primero de la lista, según la puerta (3.2).
class _Encabezado extends ConsumerWidget {
  const _Encabezado({required this.s});
  final EstadoSesionVoz s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ValoresDiseno.de(context);
    final puerta = s.puerta;
    if (s.fase == FaseVoz.sinComprobar && puerta == null) {
      return _Bloque(
        llave: 'voz-revisando',
        icono: Icons.hourglass_empty,
        titulo: textoRevisandoMicrofono,
      );
    }
    if (s.sinLibro) {
      return const _Bloque(
        llave: 'voz-sin-libro',
        icono: Icons.lock_outline,
        titulo: textoSinLibro,
        detalle: 'Usa el registro manual de arriba.',
      );
    }
    final bloques = <Widget>[];
    switch (puerta?.puerta) {
      case PuertaVoz.sinPermiso:
        bloques.add(
          const _Bloque(
            llave: 'voz-sin-microfono',
            icono: Icons.mic_off_outlined,
            titulo: textoSinPermiso,
            detalle: pasosSinPermiso,
            alerta: true,
          ),
        );
      case PuertaVoz.sinModeloLocal:
        bloques.add(
          _Bloque(
            llave: 'voz-sin-modelo',
            icono: Icons.download_for_offline_outlined,
            titulo: textoDeSinModelo(puerta!.motivo),
            detalle: pasosSinModelo,
            alerta: true,
          ),
        );
      case PuertaVoz.noDisponibleAqui:
        bloques.add(
          _Bloque(
            llave: 'voz-solo-escribir',
            icono: Icons.keyboard_outlined,
            titulo: ref.watch(esTabletPublicaProvider)
                ? textoTabletPublica
                : textoSoloEscribir,
          ),
        );
      case PuertaVoz.apagadoPorPrueba:
        bloques.add(
          const _Bloque(
            llave: 'voz-apagado',
            icono: Icons.keyboard_outlined,
            titulo: textoApagadoPorPrueba,
          ),
        );
      default:
        break;
    }
    if (s.items.isEmpty && !s.sinLibro) {
      final conMic = puerta?.ofreceMicrofono == true;
      final prefs = ref.watch(preferenciasDeLaPersonaProvider);
      final completo = prefs.cargado && (prefs.avisoCompleto || s.avisoMostrado);
      if (conMic && completo && !s.avisoMostrado) {
        // Se queda completo en esta sesión; la próxima vez solo el icono.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!context.mounted) return;
          ref.read(sesionVozProvider.notifier).marcarAvisoMostrado();
          ref
              .read(
                preferenciasVozProvider(ref.read(personaDeLaVozProvider)).notifier,
              )
              .marcarVisto();
        });
      }
      bloques.add(
        _Bloque(
          llave: 'voz-bienvenida',
          icono: Icons.record_voice_over_outlined,
          titulo: conMic ? ejemploDeVoz : ejemploDeEscribir,
          detalle: conMic && completo ? avisoOidoCercano : null,
        ),
      );
    }
    if (bloques.isEmpty) return SizedBox(height: v.espacio);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [for (final b in bloques) ...[b, const SizedBox(height: 8)]],
    );
  }
}

class _Bloque extends StatelessWidget {
  const _Bloque({
    required this.llave,
    required this.icono,
    required this.titulo,
    this.detalle,
    this.alerta = false,
  });
  final String llave;
  final IconData icono;
  final String titulo;
  final String? detalle;
  final bool alerta;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    return Semantics(
      container: true,
      child: DecoratedBox(
        key: ValueKey(llave),
        decoration: BoxDecoration(
          color: v.panel,
          border: Border.all(color: alerta ? v.alerta : v.borde, width: 1.5),
          borderRadius: BorderRadius.circular(v.radioMediano),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icono, color: alerta ? v.alerta : v.acento),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titulo,
                      style: v.lectura(
                        tamano: 15,
                        peso: FontWeight.w600,
                        color: v.textoFuerte,
                      ),
                    ),
                    if (detalle != null)
                      Text(
                        detalle!,
                        style: v.lectura(tamano: 13, color: v.textoTenue),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Burbuja extends StatelessWidget {
  const _Burbuja({
    required this.texto,
    required this.esMia,
    this.parcial = false,
    this.acciones = const [],
  });
  final String texto;
  final bool esMia;
  final bool parcial;
  final List<Widget> acciones;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    return Align(
      alignment: esMia
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.85,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: v.panel,
              border: Border.all(color: v.borde),
              borderRadius: BorderRadius.circular(v.radioMediano),
            ),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    esMia ? 'Tú' : 'La app',
                    style: v.lectura(tamano: 12, color: v.textoTenue),
                  ),
                  Text(
                    texto,
                    style: v.lectura(
                      tamano: 15,
                      color: parcial ? v.textoTenue : v.texto,
                    ),
                  ),
                  if (acciones.isNotEmpty)
                    Wrap(spacing: 4, children: acciones),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Pregunta extends StatelessWidget {
  const _Pregunta({
    required this.pregunta,
    required this.ocultos,
    required this.alElegir,
  });
  final PreguntaPendiente pregunta;
  final bool ocultos;
  final void Function(String opcionId) alElegir;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final escala = MediaQuery.textScalerOf(context).scale(14) / 14;
    final texto = textoDePregunta(
      pregunta.tipo,
      varias: pregunta.borradorIds.length > 1,
    );
    return Semantics(
      container: true,
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: DecoratedBox(
          key: const ValueKey('voz-pregunta'),
          decoration: BoxDecoration(
            color: v.panel,
            border: Border.all(color: v.acento, width: 1.5),
            borderRadius: BorderRadius.circular(v.radioMediano),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'La app',
                  style: v.lectura(tamano: 12, color: v.textoTenue),
                ),
                Text(
                  texto,
                  style: v.lectura(
                    tamano: 16,
                    peso: FontWeight.w600,
                    color: v.textoFuerte,
                  ),
                ),
                const SizedBox(height: 8),
                // A letra grande los botones bajan a una columna (3.7).
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final o in pregunta.opciones)
                      SizedBox(
                        width: escala > 1.3 ? double.infinity : null,
                        child: OutlinedButton(
                          key: ValueKey('respuesta-${o.id}'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(
                              zonaTactilMinima,
                              zonaTactilMinima,
                            ),
                          ),
                          onPressed: () => alElegir(o.id),
                          child: Text(
                            ocultos && o.centavos != null ? montoOculto : o.etiqueta,
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LineaGuardado extends StatelessWidget {
  const _LineaGuardado({
    required this.cantidad,
    required this.enCola,
    required this.deshecho,
    this.vinculados = 0,
    this.sinVincular = 0,
  });
  final int cantidad;
  final bool enCola;
  final bool deshecho;
  final int vinculados;
  final int sinVincular;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final texto = deshecho
        ? 'Se deshizo: $cantidad ${cantidad == 1 ? 'movimiento anulado' : 'movimientos anulados'}.'
        : enCola
        ? 'Guardado en el teléfono ($cantidad); se sube al volver la señal.'
        : 'Guardado ($cantidad).';
    final extra = deshecho
        ? ''
        : [
            if (vinculados > 0) ' Pago fijo marcado como cumplido.',
            if (sinVincular > 0)
              enCola
                  ? ' El pago fijo no se vinculó: hazlo cuando se suba.'
                  : ' No se pudo vincular el pago fijo; el gasto sí se guardó.',
          ].join();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(
            deshecho ? Icons.undo : Icons.check_circle_outline,
            color: v.exito,
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '$texto$extra',
              key: const ValueKey('voz-linea-guardado'),
              style: v.lectura(tamano: 14, color: v.texto),
            ),
          ),
        ],
      ),
    );
  }
}

class _TarjetaAnular extends StatelessWidget {
  const _TarjetaAnular({
    required this.movimiento,
    required this.nombres,
    required this.ocultos,
    required this.alAnular,
    required this.alDejar,
  });
  final Movimiento? movimiento;
  final NombresVoz nombres;
  final bool ocultos;
  final VoidCallback alAnular;
  final VoidCallback alDejar;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final m = movimiento;
    return DecoratedBox(
      key: const ValueKey('voz-anular'),
      decoration: BoxDecoration(
        color: v.panel,
        border: Border.all(color: v.alerta, width: 2),
        borderRadius: BorderRadius.circular(v.radioMediano),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: v.alerta),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '¿Anular el último movimiento de esta sesión?',
                    style: v.lectura(
                      tamano: 15,
                      peso: FontWeight.w700,
                      color: v.textoFuerte,
                    ),
                  ),
                ),
              ],
            ),
            if (m != null)
              Text(
                '${ocultos ? montoOculto : formatearCentavos(m.monto)} · '
                '${nombres.categoria(m.categoriaId)}',
                style: v.lectura(tamano: 14, color: v.texto),
              ),
            Wrap(
              spacing: 8,
              children: [
                FilledButton(
                  key: const ValueKey('voz-anular-confirmar'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(zonaTactilMinima, zonaTactilMinima),
                  ),
                  onPressed: alAnular,
                  child: const Text('Anular'),
                ),
                TextButton(
                  key: const ValueKey('voz-anular-dejar'),
                  style: _estiloBoton(),
                  onPressed: alDejar,
                  child: const Text('Dejarlo'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}


/// «Es tu pago fijo de …, ¿vincular?»: solo con un toque de la persona.
class _RenglonPagoFijo extends StatelessWidget {
  const _RenglonPagoFijo({
    required this.pago,
    required this.vinculado,
    required this.alAlternar,
  });
  final PagoFijoCoincide pago;
  final bool vinculado;
  final VoidCallback alAlternar;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final texto = vinculado
        ? 'Se marcará como cumplido tu pago fijo de ${pago.nombre}.'
        : 'Es tu pago fijo de ${pago.nombre}, ¿vincular?';
    return Semantics(
      container: true,
      label: 'Aviso. $texto',
      child: DecoratedBox(
        key: ValueKey('pago-fijo-${pago.borradorId}'),
        decoration: BoxDecoration(
          color: v.panel,
          border: Border.all(color: v.alerta, width: 2),
          borderRadius: BorderRadius.circular(v.radioMediano),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.event_repeat, color: v.alerta),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      texto,
                      style: v.lectura(
                        tamano: 15,
                        peso: FontWeight.w700,
                        color: v.textoFuerte,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: vinculado
                    ? TextButton(
                        key: ValueKey('pago-fijo-no-${pago.borradorId}'),
                        style: _estiloBoton(),
                        onPressed: alAlternar,
                        child: const Text('No vincular'),
                      )
                    : FilledButton(
                        key: ValueKey('pago-fijo-vincular-${pago.borradorId}'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(
                            zonaTactilMinima,
                            zonaTactilMinima,
                          ),
                        ),
                        onPressed: alAlternar,
                        child: const Text('Vincular'),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum EleccionDeFecha { pendiente, conFechaDicha, conFechaDeHoy }

/// La fecha cae en una semana cerrada: la app **pide confirmar la fecha**
/// (respuesta del dueño) y no deja guardar hasta que la persona elige:
/// «Guardar con la fecha dicha» o «Registrar con fecha de hoy» (con la fecha
/// dicha en la nota). Nada se elige por omisión.
class _RenglonSemana extends StatelessWidget {
  const _RenglonSemana({
    required this.id,
    required this.fechaDicha,
    required this.estado,
    required this.alGuardarConLaDicha,
    required this.alRegistrarHoy,
    required this.alCambiar,
  });
  final String id;
  final Fecha fechaDicha;
  final EleccionDeFecha estado;
  final VoidCallback alGuardarConLaDicha;
  final VoidCallback alRegistrarHoy;
  final VoidCallback alCambiar;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final texto = switch (estado) {
      EleccionDeFecha.pendiente => textoSemanaCerrada,
      EleccionDeFecha.conFechaDicha =>
        'Se guardará con la fecha dicha, en la semana ya cerrada.',
      EleccionDeFecha.conFechaDeHoy =>
        'Se registrará con la fecha de hoy. En la nota quedará: '
            '${notaFechaDicha(fechaDicha)}.',
    };
    final estilo = FilledButton.styleFrom(
      minimumSize: const Size(zonaTactilMinima, zonaTactilMinima),
    );
    return Semantics(
      container: true,
      label: 'Aviso. $texto',
      child: DecoratedBox(
        key: ValueKey('semana-cerrada-$id'),
        decoration: BoxDecoration(
          color: v.panel,
          border: Border.all(
            color: estado == EleccionDeFecha.pendiente ? v.peligro : v.alerta,
            width: 2,
          ),
          borderRadius: BorderRadius.circular(v.radioMediano),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.lock_clock,
                    color: estado == EleccionDeFecha.pendiente
                        ? v.peligro
                        : v.alerta,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      estado == EleccionDeFecha.pendiente
                          ? 'Falta confirmar la fecha. $texto'
                          : texto,
                      style: v.lectura(
                        tamano: 15,
                        peso: FontWeight.w700,
                        color: v.textoFuerte,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (estado == EleccionDeFecha.pendiente)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton(
                      key: ValueKey('semana-cerrada-dicha-$id'),
                      style: estilo,
                      onPressed: alGuardarConLaDicha,
                      child: const Text('Guardar con la fecha dicha'),
                    ),
                    FilledButton.tonal(
                      key: ValueKey('semana-cerrada-aqui-$id'),
                      style: estilo,
                      onPressed: alRegistrarHoy,
                      child: Text(
                        'Registrar con fecha de hoy (nota: '
                        '${notaFechaDicha(fechaDicha)})',
                      ),
                    ),
                  ],
                )
              else
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    key: ValueKey('semana-cerrada-cambiar-$id'),
                    style: _estiloBoton(),
                    onPressed: alCambiar,
                    child: const Text('Cambiar la fecha elegida'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// «¿Quieres crear ese libro?»: la frase nombró un libro que no existe. Se
/// propone un libro **compartido con la pareja** y solo se crea con el toque
/// de «Crear». No se guarda la frase; el nombre sale de lo dictado, limpio.
class _PreguntaCrearLibro extends StatelessWidget {
  const _PreguntaCrearLibro({
    required this.propuesta,
    required this.alCrear,
    required this.alNo,
  });
  final PropuestaLibroNuevo propuesta;
  final VoidCallback alCrear;
  final VoidCallback alNo;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final bloqueo = propuesta.bloqueo;
    final confirmacion = propuesta.sePuedeCrear
        ? 'Crear el libro compartido «${propuesta.nombre}» con '
              '${propuesta.parejaNombre}'
        : null;
    final explicacion = switch (bloqueo) {
      BloqueoLibroNuevo.soloLectura => textoCrearLibroSoloLectura,
      BloqueoLibroNuevo.sinPareja => textoCrearLibroSinPareja,
      BloqueoLibroNuevo.variasPersonas => textoCrearLibroVariasPersonas,
      BloqueoLibroNuevo.yaExiste => textoCrearLibroYaExiste,
      null => confirmacion!,
    };
    return Semantics(
      container: true,
      label: 'Pregunta. $textoCrearLibro. $explicacion',
      child: DecoratedBox(
        key: const ValueKey('voz-crear-libro'),
        decoration: BoxDecoration(
          color: v.panel,
          border: Border.all(color: v.alerta, width: 2),
          borderRadius: BorderRadius.circular(v.radioMediano),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.menu_book_outlined, color: v.alerta),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      textoCrearLibro,
                      style: v.lectura(
                        tamano: 15,
                        peso: FontWeight.w700,
                        color: v.textoFuerte,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                explicacion,
                key: const ValueKey('voz-crear-libro-explicacion'),
                style: v.lectura(tamano: 14, color: v.texto),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  if (bloqueo != BloqueoLibroNuevo.soloLectura)
                    FilledButton(
                      key: const ValueKey('voz-crear-libro-crear'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(
                          zonaTactilMinima,
                          zonaTactilMinima,
                        ),
                      ),
                      onPressed: propuesta.sePuedeCrear ? alCrear : null,
                      child: const Text('Crear'),
                    ),
                  OutlinedButton(
                    key: const ValueKey('voz-crear-libro-no'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(
                        zonaTactilMinima,
                        zonaTactilMinima,
                      ),
                    ),
                    onPressed: alNo,
                    child: const Text('No'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Resultado de «Crear»: se creó, no había señal o no se pudo (sin detalles).
class _LineaLibroNuevo extends StatelessWidget {
  const _LineaLibroNuevo({
    required this.resultado,
    required this.nombre,
    required this.parejaNombre,
  });
  final ResultadoLibroNuevo resultado;
  final String nombre;
  final String? parejaNombre;

  @override
  Widget build(BuildContext context) {
    final v = ValoresDiseno.de(context);
    final ok = resultado == ResultadoLibroNuevo.creado;
    final texto = switch (resultado) {
      ResultadoLibroNuevo.creado =>
        'Se creó el libro compartido «$nombre» con $parejaNombre. $textoLibroSinCuentas',
      ResultadoLibroNuevo.sinConexion =>
        'No hay señal: el libro no se creó (no se deja en espera). Inténtalo '
            'cuando vuelva.',
      ResultadoLibroNuevo.fallo =>
        'No se pudo crear el libro. No se creó nada.',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Semantics(
        container: true,
        label: texto,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              ok ? Icons.check_circle_outline : Icons.error_outline,
              color: ok ? v.exito : v.peligro,
              size: 20,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                texto,
                key: const ValueKey('voz-libro-nuevo-resultado'),
                style: v.lectura(tamano: 14, color: v.texto),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ajuste «Voz» de Finanzas: volver a ver siempre el aviso completo de que lo
/// dicho lo puede oír quien esté cerca. Se guarda en este equipo.
class AjusteVozFinanzas extends ConsumerWidget {
  const AjusteVozFinanzas({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final persona = ref.watch(personaDeLaVozProvider);
    final prefs = ref.watch(preferenciasDeLaPersonaProvider);
    return SwitchListTile(
      key: const ValueKey('voz-ajuste-aviso-siempre'),
      contentPadding: EdgeInsets.zero,
      title: const Text('Voz: mostrar siempre el aviso completo'),
      subtitle: const Text(
        'Recuerda que lo que digas puede oírlo quien esté cerca. Se guarda '
        'solo en este equipo.',
      ),
      value: prefs.siempre,
      onChanged: ref.read(preferenciasVozProvider(persona).notifier).fijarSiempre,
    );
  }
}
