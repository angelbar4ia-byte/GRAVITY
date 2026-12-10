/// Estado de la pantalla Música de Hábitos: el servicio de casos de uso con el
/// repositorio de quien está en pantalla (nulo donde no hay música) y el abridor
/// de listas. Nada de esto guarda qué se abrió ni cuándo.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/musica/proveedores_musica.dart';
import '../casos_uso/servicio_musica.dart';

/// Los casos de uso de Música de la persona en pantalla.
final servicioMusicaProvider = Provider<ServicioMusica>(
  (ref) => ServicioMusica(
    repositorio: ref.watch(repositorioMusicaProvider),
    abridor: ref.watch(abridorDeMusicaProvider),
  ),
);
