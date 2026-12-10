/// Las pantallas reales de «Bicicleta» (B5, Fase 8): sustituyen a las maquetas
/// de B4 que el router de B3 deja como provisionales.
///
/// El router (`rutasBicicleta`) pide cada pantalla a `pantallaBicicletaProvider`;
/// aquí se sobrescribe con la B1 a la B9 reales. Rutas y contacto siempre las
/// envuelve `ProtegerUbicacion` (FLAG_SECURE, modo privado y equipos que no las
/// admiten), las construya quien las construya.
library;

import 'package:flutter/material.dart';

import '../../../app/bicicleta/acceso_bicicleta.dart';
import 'pantallas/ajustes.dart';
import 'pantallas/historial.dart';
import 'pantallas/hoy_bici.dart';
import 'pantallas/mi_bici.dart';
import 'pantallas/planear.dart';
import 'pantallas/preparacion.dart';
import 'pantallas/rutas.dart';
import 'pantallas/salida.dart';
import 'pantallas/seguridad.dart';

export 'pantallas/hoy_bici.dart' show TarjetaBiciHoyConectada;

/// La pantalla real de cada destino.
Widget pantallaDeBicicleta(DestinoBici destino) => switch (destino) {
  DestinoBici.hoy => const PantallaBicicletaHoy(),
  DestinoBici.planear => const PantallaPlanear(),
  DestinoBici.preparacion => const PantallaPreparacion(),
  DestinoBici.salida => const PantallaSalida(),
  DestinoBici.historial => const PantallaHistorial(),
  DestinoBici.rutas => const PantallaRutas(),
  DestinoBici.miBici => const PantallaMiBici(),
  DestinoBici.seguridad => const PantallaSeguridad(),
  DestinoBici.ajustes => const PantallaAjustesBici(),
};
