/// El botón **«Música»** conectado (Fase 8, M5; spec `fase-8-musica.md` 4.3, 6.3 y
/// 9.3): cualquier pantalla lo pone con su actividad y, con **un toque**, abre la
/// lista sugerida de **esa** actividad en la app de música de la persona.
///
/// - **Oculto y sin consultar nada** donde no hay música (`musicaDisponibleProvider`
///   en falso: tablet pública, cuidador, Hogar, cuenta maestra, nadie en sesión).
/// - **Con lista:** «Música · Cocina tranquila» y, si hay más de una lista de esa
///   actividad, una flecha que abre la hoja «Música para…» para elegir otra.
/// - **Sin lista de esa actividad:** «Agrega una lista», que lleva a *Agregar una
///   lista* con la actividad preseleccionada. **Nunca** ofrece una lista de otra
///   actividad.
/// - **No se pudo abrir:** avisa sin culpa y ofrece *Copiar el enlace*. Nada se
///   rompe y no hay reintentos automáticos.
///
/// **Nada se abre solo y nada se guarda:** el enlace solo se abre al tocar; no se
/// guarda qué lista se abrió ni cuándo (PM-04). Sin IA y sin bocinas.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/musica/proveedores_musica.dart';
import '../../../diseno/musica/musica.dart';
import 'casos_uso/servicio_musica.dart';
import 'estado/proveedores_habitos_musica.dart';
import 'vistas_musica.dart';

/// Copia [enlace] al portapapeles y lo dice. Es lo único que se hace con el
/// enlace además de abrirlo.
Future<void> copiarEnlaceDeMusica(BuildContext context, String enlace) async {
  await Clipboard.setData(ClipboardData(text: enlace));
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(const SnackBar(content: Text(textoEnlaceCopiado)));
}

class BotonMusicaPara extends ConsumerStatefulWidget {
  const BotonMusicaPara({
    super.key,
    required this.actividad,
    this.tamano = TamanoBotonMusica.compacto,
    this.margen = EdgeInsets.zero,
  });

  /// Para qué actividad es el botón («cocinar», «leer», «bicicleta»…).
  final ActividadDeMusica actividad;

  /// 64 dp en las pantallas en movimiento (bici y gimnasio); 48 dp en el resto.
  final TamanoBotonMusica tamano;

  /// Espacio alrededor del botón; **solo se aplica si el botón se dibuja** (sin
  /// Música no queda ningún hueco).
  final EdgeInsetsGeometry margen;

  @override
  ConsumerState<BotonMusicaPara> createState() => _EstadoBoton();
}

class _EstadoBoton extends ConsumerState<BotonMusicaPara> {
  /// El `id` de la lista que no se pudo abrir en el último toque.
  String? _idNoSePudoAbrir;

  Future<void> _abrir(ListaDeMusica lista) async {
    final r = await ref.read(servicioMusicaProvider).abrir(lista);
    if (!mounted) return;
    setState(() => _idNoSePudoAbrir = r.seAbrio ? null : lista.id);
  }

  Future<void> _elegirOtra() => mostrarHojaMusica<void>(
    context,
    builder: (_) => HojaMusicaParaConectada(actividad: widget.actividad),
  );

  @override
  Widget build(BuildContext context) {
    // Sin música en este equipo o para esta persona: no se dibuja ni se
    // consulta nada.
    if (!ref.watch(musicaDisponibleProvider)) return const SizedBox.shrink();
    return Padding(padding: widget.margen, child: _boton(context));
  }

  Widget _boton(BuildContext context) {
    final vista = vistaDeActividad(widget.actividad);
    final sugerida = ref.watch(listaSugeridaMusicaProvider(widget.actividad));
    final todas = ref.watch(listasMusicaProvider).value ?? const [];
    final hayMas = listasDeActividad(todas, widget.actividad).length > 1;

    if (sugerida.hasError) {
      return BotonMusica(
        estado: EstadoBotonMusica.error,
        actividad: vista,
        tamano: widget.tamano,
        alReintentar: () =>
            ref.invalidate(listaSugeridaMusicaProvider(widget.actividad)),
      );
    }
    if (!sugerida.hasValue) {
      return BotonMusica(
        estado: EstadoBotonMusica.cargando,
        actividad: vista,
        tamano: widget.tamano,
      );
    }
    final lista = sugerida.requireValue;
    if (lista == null) {
      return BotonMusica(
        estado: EstadoBotonMusica.sinLista,
        actividad: vista,
        tamano: widget.tamano,
        alAgregar: () =>
            context.push(RutasMusica.agregarPara(widget.actividad.id)),
      );
    }
    final fallo = _idNoSePudoAbrir == lista.id;
    return BotonMusica(
      estado: fallo
          ? EstadoBotonMusica.noSePudoAbrir
          : EstadoBotonMusica.conLista,
      actividad: vista,
      tamano: widget.tamano,
      nombreDeLaLista: lista.nombre,
      servicioTexto: lista.servicioTexto,
      hayMasListas: hayMas,
      alAbrir: () => _abrir(lista),
      alElegirOtra: _elegirOtra,
      alCopiarEnlace: () => copiarEnlaceDeMusica(context, lista.enlace),
    );
  }
}

/// El contenido de la hoja **«Música para…»**: las listas de la actividad (la
/// sugerida arriba), un toque en una fila la abre y *Agregar una lista* al final.
class HojaMusicaParaConectada extends ConsumerStatefulWidget {
  const HojaMusicaParaConectada({super.key, required this.actividad});

  final ActividadDeMusica actividad;

  @override
  ConsumerState<HojaMusicaParaConectada> createState() => _EstadoHoja();
}

class _EstadoHoja extends ConsumerState<HojaMusicaParaConectada> {
  String? _idNoSePudoAbrir;

  Future<void> _abrir(ListaDeMusica lista) async {
    final navegador = Navigator.of(context);
    final r = await ref.read(servicioMusicaProvider).abrir(lista);
    if (!mounted) return;
    if (r.seAbrio) {
      navegador.pop();
    } else {
      setState(() => _idNoSePudoAbrir = lista.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final listas = ref.watch(listasMusicaProvider);
    final delGrupo = listasDeActividad(listas.value ?? const [], widget.actividad);
    final estado = listas.hasError
        ? EstadoVistaMusica.error
        : !listas.hasValue
        ? EstadoVistaMusica.cargando
        : EstadoVistaMusica.listo;
    final noSePudo = delGrupo.where((l) => l.id == _idNoSePudoAbrir).firstOrNull;
    return HojaMusicaPara(
      actividad: vistaDeActividad(widget.actividad),
      listas: [for (final l in delGrupo) vistaDeLista(l)],
      estado: estado,
      idNoSePudoAbrir: _idNoSePudoAbrir,
      alAbrir: (id) {
        final l = delGrupo.where((x) => x.id == id).firstOrNull;
        if (l != null) _abrir(l);
      },
      alAgregar: () {
        final router = GoRouter.of(context);
        Navigator.of(context).pop();
        router.push(RutasMusica.agregarPara(widget.actividad.id));
      },
      alCopiarEnlace: noSePudo == null
          ? null
          : () => copiarEnlaceDeMusica(context, noSePudo.enlace),
      alCerrar: () => Navigator.of(context).pop(),
      alReintentar: () => ref.invalidate(listasMusicaProvider),
    );
  }
}
