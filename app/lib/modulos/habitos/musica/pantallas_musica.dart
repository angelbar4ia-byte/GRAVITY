/// Las pantallas reales de **Música** (Fase 8, M5): sustituyen a las maquetas
/// provisionales que M3 dejó en `pantallaMusicaProvider`.
///
/// El router (`rutasMusica`) pide cada pantalla a `pantallaMusicaProvider` con el
/// destino y la ruta (`?actividad=` solo preselecciona); aquí se sobrescribe con
/// M1 (Música), M2 (Agregar una lista) y M4 (Ajustes). El acceso por rol y por
/// equipo (la tablet pública no la tiene) lo decide el router.
library;

import 'package:flutter/material.dart';

import '../../../app/musica/proveedores_musica.dart';
import 'pantallas/agregar_lista.dart';
import 'pantallas/ajustes_musica.dart';
import 'pantallas/pantalla_musica.dart';

export 'boton_musica_para.dart' show BotonMusicaPara, HojaMusicaParaConectada;

/// La pantalla real de cada destino.
Widget pantallaDeMusica(DestinoMusica destino, Uri uri) {
  final actividad = uri.queryParameters['actividad'];
  return switch (destino) {
    DestinoMusica.lista => PantallaMusica(actividadId: actividad),
    DestinoMusica.agregar => PantallaAgregarLista(actividadId: actividad),
    DestinoMusica.ajustes => const PantallaAjustesMusica(),
  };
}
