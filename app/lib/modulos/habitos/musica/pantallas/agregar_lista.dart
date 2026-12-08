/// M2 · **Agregar una lista** (Fase 8, M5; spec `fase-8-musica.md` 6.1 y 6.5):
/// nombre, enlace pegado y las actividades para las que sirve (varias; la primera
/// es la principal). `?actividad=` solo **preselecciona** la actividad del botón
/// que llevó aquí.
///
/// Al guardar vuelve a donde estaba la persona (el botón «Agrega una lista» de la
/// receta, la bici…); si no hay a dónde volver, a la pantalla Música. Editar una
/// lista existente es una hoja de la pantalla Música.
library;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/musica/proveedores_musica.dart';
import '../../../../app/pantallas/marco_pantalla.dart';
import '../../../../diseno/tema_modulo.dart';
import '../../../../nucleo/contratos/roles.dart';
import '../formulario_conectado.dart';

class PantallaAgregarLista extends StatelessWidget {
  const PantallaAgregarLista({super.key, this.actividadId});

  /// La actividad que preselecciona la ruta (`?actividad=`), si es una de las
  /// diez; cualquier otro valor se ignora.
  final String? actividadId;

  void _volver(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(RutasMusica.lista);
    }
  }

  @override
  Widget build(BuildContext context) => TemaModulo(
    modulo: Modulo.habitos,
    child: MarcoPantalla(
      titulo: DestinoMusica.agregar.titulo,
      rutaAnterior: RutasMusica.lista,
      cuerpo: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              FormularioListaConectado(
                actividadInicial: ActividadDeMusica.porId(actividadId),
                alTerminar: (_) => _volver(context),
                alCancelar: () => _volver(context),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
