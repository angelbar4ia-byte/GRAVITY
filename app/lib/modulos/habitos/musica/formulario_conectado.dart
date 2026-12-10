/// El formulario de una lista conectado al servicio (M2): validación honesta del
/// enlace con el dominio, varias actividades (la primera es la principal),
/// errores sin culpa y «sin conexión» (se guarda en este equipo y se sube
/// después).
///
/// Lo usan la pantalla *Agregar una lista* y la hoja de *Editar*.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../diseno/musica/musica.dart';
import '../../../nucleo/conectividad/conectividad.dart' show hayRedProvider;
import '../../../nucleo/musica/actividades_musica.dart';
import '../../../nucleo/musica/contrato_musica.dart';
import 'casos_uso/servicio_musica.dart';
import 'estado/proveedores_habitos_musica.dart';
import 'vistas_musica.dart';

class FormularioListaConectado extends ConsumerStatefulWidget {
  const FormularioListaConectado({
    super.key,
    this.lista,
    this.actividadInicial,
    required this.alTerminar,
    required this.alCancelar,
  });

  /// La lista que se edita; sin ella se agrega una nueva.
  final ListaDeMusica? lista;

  /// La actividad que preselecciona el botón que llevó aquí (solo en altas).
  final ActividadDeMusica? actividadInicial;

  /// Se guardó: recibe la lista guardada.
  final ValueChanged<ListaDeMusica> alTerminar;
  final VoidCallback alCancelar;

  @override
  ConsumerState<FormularioListaConectado> createState() => _Estado();
}

class _Estado extends ConsumerState<FormularioListaConectado> {
  bool _guardando = false;
  String? _error;

  Future<void> _guardar(DatosListaMusica datos) async {
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      final guardada = await ref
          .read(servicioMusicaProvider)
          .guardar(datos, id: widget.lista?.id);
      if (!mounted) return;
      widget.alTerminar(guardada);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _error = mensajeDeErrorDeMusica(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final servicio = ref.watch(servicioMusicaProvider);
    final l = widget.lista;
    final inicial = l != null
        ? [for (final a in l.actividades) vistaDeActividad(a)]
        : [
            if (widget.actividadInicial != null)
              vistaDeActividad(widget.actividadInicial!),
          ];
    return FormularioListaMusica(
      key: ValueKey(l?.id ?? 'nueva'),
      edicion: l != null,
      nombreInicial: l?.nombre ?? '',
      enlaceInicial: l?.enlace ?? '',
      actividadesIniciales: inicial,
      validarEnlace: servicio.mensajeDelEnlace,
      servicioDeEnlace: servicio.servicioDelEnlace,
      errorAlGuardar: _error,
      guardando: _guardando,
      sinConexion: !ref.watch(hayRedProvider),
      alGuardar: _guardar,
      alCancelar: widget.alCancelar,
    );
  }
}
