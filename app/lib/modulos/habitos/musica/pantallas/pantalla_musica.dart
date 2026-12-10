/// M1 · **Música** (Fase 8, M5; spec `fase-8-musica.md` 6.4): tus listas por
/// actividad, cada una con *Abrir*. Una lista puede servir a **varias**
/// actividades y aparece en cada una (decisión del dueño, 8/dic/2026).
///
/// - Al abrirse **baja** las listas del servidor y las fusiona con lo local; sin
///   señal sigue con lo guardado en este equipo y lo dice.
/// - *Abrir* es un toque y nada se abre solo; si no se puede, dice «No se pudo
///   abrir» y ofrece *Copiar el enlace*.
/// - *Poner primero*, *Editar* y *Quitar* (con *Deshacer*).
/// - **No guarda qué lista se abrió ni cuándo.** Sin IA y sin bocinas.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/musica/proveedores_musica.dart';
import '../../../../app/pantallas/marco_pantalla.dart';
import '../../../../diseno/componentes/aviso_deshacer.dart';
import '../../../../diseno/musica/musica.dart';
import '../../../../diseno/tema_modulo.dart';
import '../../../../nucleo/conectividad/conectividad.dart' show hayRedProvider;
import '../../../../nucleo/contratos/roles.dart';
import '../../../../nucleo/contratos/rutas.dart';
import '../boton_musica_para.dart';
import '../casos_uso/servicio_musica.dart';
import '../estado/proveedores_habitos_musica.dart';
import '../formulario_conectado.dart';
import '../vistas_musica.dart';

/// Texto de la hoja cuando la música no existe en este equipo (el router ya
/// redirige; esto es por si se llega por otro camino).
const textoMusicaNoDisponible = 'La música no está disponible en este equipo.';

class PantallaMusica extends ConsumerStatefulWidget {
  const PantallaMusica({super.key, this.actividadId});

  /// `?actividad=`: solo **preselecciona** (pone ese grupo arriba); no abre
  /// nada.
  final String? actividadId;

  @override
  ConsumerState<PantallaMusica> createState() => _EstadoPantallaMusica();
}

class _EstadoPantallaMusica extends ConsumerState<PantallaMusica> {
  String? _idNoSePudoAbrir;

  @override
  void initState() {
    super.initState();
    // Baja lo del servidor una vez al abrir (no hay Realtime). Si no se puede,
    // la pantalla sigue con lo local.
    if (ref.read(musicaDisponibleProvider)) unawaited(_bajar());
  }

  Future<void> _bajar() async {
    try {
      await ref.read(bajarMusicaProvider)();
    } on Object {
      // Sin señal o sin servidor: se queda con lo guardado en este equipo.
    }
  }

  ActividadDeMusica? get _preseleccionada =>
      ActividadDeMusica.porId(widget.actividadId);

  ListaDeMusica? _lista(List<ListaDeMusica> todas, String id) =>
      todas.where((l) => l.id == id).firstOrNull;

  Future<void> _abrir(List<ListaDeMusica> todas, String id) async {
    final l = _lista(todas, id);
    if (l == null) return;
    final r = await ref.read(servicioMusicaProvider).abrir(l);
    if (!mounted) return;
    setState(() => _idNoSePudoAbrir = r.seAbrio ? null : l.id);
  }

  Future<void> _ponerPrimero(String id, ActividadMusicaVista a) async {
    try {
      await ref.read(servicioMusicaProvider).ponerPrimero(id, a);
    } on Object catch (e) {
      _avisar(mensajeDeErrorDeMusica(e));
    }
  }

  Future<void> _quitar(List<ListaDeMusica> todas, String id) async {
    final l = _lista(todas, id);
    if (l == null) return;
    final servicio = ref.read(servicioMusicaProvider);
    try {
      await servicio.quitar(l);
    } on Object catch (e) {
      _avisar(mensajeDeErrorDeMusica(e));
      return;
    }
    if (!mounted) return;
    mostrarAvisoDeshacer(
      context,
      mensaje: 'Quitada: ${l.nombre}.',
      alDeshacer: () async {
        try {
          await servicio.deshacerQuitar(l);
        } on Object catch (e) {
          _avisar(mensajeDeErrorDeMusica(e));
        }
      },
    );
  }

  Future<void> _editar(List<ListaDeMusica> todas, String id) async {
    final l = _lista(todas, id);
    if (l == null) return;
    await mostrarHojaMusica<void>(
      context,
      builder: (contexto) => FormularioListaConectado(
        lista: l,
        alTerminar: (_) => Navigator.of(contexto).pop(),
        alCancelar: () => Navigator.of(contexto).pop(),
      ),
    );
  }

  void _agregar(ActividadMusicaVista? a) {
    final id = a?.id ?? _preseleccionada?.id;
    context.push(id == null ? RutasMusica.agregar : RutasMusica.agregarPara(id));
  }

  void _avisar(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(texto)));
  }

  @override
  Widget build(BuildContext context) {
    final disponible = ref.watch(musicaDisponibleProvider);
    return TemaModulo(
      modulo: Modulo.habitos,
      child: MarcoPantalla(
        titulo: DestinoMusica.lista.titulo,
        rutaAnterior: Rutas.habitos,
        acciones: [
          IconButton(
            key: const ValueKey('musica-ajustes'),
            tooltip: DestinoMusica.ajustes.titulo,
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.go(RutasMusica.ajustes),
          ),
        ],
        cuerpo: disponible
            ? _Cuerpo(estado: this)
            : const Padding(
                padding: EdgeInsets.all(16),
                child: Text(textoMusicaNoDisponible),
              ),
      ),
    );
  }
}

class _Cuerpo extends ConsumerWidget {
  const _Cuerpo({required this.estado});

  final _EstadoPantallaMusica estado;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final listas = ref.watch(listasMusicaProvider);
    final hayRed = ref.watch(hayRedProvider);
    final todas = listas.value ?? const <ListaDeMusica>[];
    final EstadoVistaMusica vista = listas.hasError
        ? EstadoVistaMusica.error
        : !listas.hasValue
        ? EstadoVistaMusica.cargando
        : hayRed
        ? EstadoVistaMusica.listo
        : EstadoVistaMusica.sinConexion;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ListaMusicaPorActividad(
              grupos: gruposDeMusica(todas, primero: estado._preseleccionada),
              estado: vista,
              idNoSePudoAbrir: estado._idNoSePudoAbrir,
              alAbrir: (id) => estado._abrir(todas, id),
              alEditar: (id) => estado._editar(todas, id),
              alPonerPrimero: estado._ponerPrimero,
              alQuitar: (id) => estado._quitar(todas, id),
              alCopiarEnlace: (id) {
                final l = estado._lista(todas, id);
                if (l != null) copiarEnlaceDeMusica(context, l.enlace);
              },
              alAgregar: estado._agregar,
              alReintentar: () => ref.invalidate(listasMusicaProvider),
            ),
          ],
        ),
      ),
    );
  }
}
