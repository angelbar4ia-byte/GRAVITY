/// Registro rápido: abre la hoja de cada opción del botón (+) (teléfono y
/// tablet) y la de Ctrl + N en la laptop. Las hojas las construye cada
/// módulo (`pantallas_externas.dart`); aquí solo se decide cómo se muestran.
library;

import 'package:flutter/material.dart';

import '../navegacion.dart';
import '../pantalla_segura.dart';
import '../pantallas_externas.dart';

/// Llave del contenido de cada registro (para encontrarlo en las pruebas sin
/// depender de lo que dibuje el módulo).
ValueKey<String> llaveRegistro(TipoRegistro tipo) =>
    ValueKey('registro-${tipo.name}');

/// Contenido del registro [tipo] (cada módulo pone el suyo).
Widget contenidoDeRegistro(TipoRegistro tipo) => switch (tipo) {
  TipoRegistro.voz => pantallaRegistrarPorVoz(),
  TipoRegistro.gasto => hojaRegistrarGasto(),
  TipoRegistro.ingresoExtra => hojaIngresoExtra(),
  TipoRegistro.habito => hojaHabito(),
  TipoRegistro.consumo => hojaConsumo(),
  TipoRegistro.sos => hojaSos(),
};

/// Abre el registro de [opcion] en una hoja inferior (teléfono y tablet).
Future<void> abrirRegistro(BuildContext context, OpcionRegistrar opcion) {
  final contenido = contenidoDeRegistro(opcion.tipo);
  if (registroEnPantallaCompleta(opcion.tipo)) {
    // «Registrar por voz»: pantalla completa dentro de PantallaSegura (sin
    // capturas, I11), por encima de la barra de pestañas.
    return Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (contexto) => PantallaSegura(
          activa: true,
          child: KeyedSubtree(
            key: llaveRegistro(opcion.tipo),
            child: contenido,
          ),
        ),
      ),
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    // Un registro (gasto, ingreso…) es personal: la hoja no se puede capturar
    // (I11).
    builder: (contexto) => PantallaSegura(
      activa: true,
      child: KeyedSubtree(key: llaveRegistro(opcion.tipo), child: contenido),
    ),
  );
}

/// Ctrl + Mayús + N en la laptop: «Escribir una frase» (no hay micrófono en
/// Windows hoy). Mismo intérprete, tarjetas y preguntas, en un diálogo de hasta
/// 720 dp de ancho (no los 520 de [abrirRegistroEnDialogo]).
Future<void> abrirRegistroPorVozEnDialogo(BuildContext context) {
  final contenido = contenidoDeRegistro(TipoRegistro.voz);
  return showDialog<void>(
    context: context,
    builder: (contexto) => Dialog(
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720, maxHeight: 760),
        child: Material(
          type: MaterialType.transparency,
          child: PantallaSegura(
            activa: true,
            child: KeyedSubtree(
              key: llaveRegistro(TipoRegistro.voz),
              child: contenido,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Ctrl + N en la laptop: registrar en un diálogo (por omisión un gasto; la
/// barra de órdenes también abre hábito, consumo y SOS).
Future<void> abrirRegistroEnDialogo(
  BuildContext context, {
  TipoRegistro tipo = TipoRegistro.gasto,
}) {
  final contenido = contenidoDeRegistro(tipo);
  return showDialog<void>(
    context: context,
    builder: (contexto) => Dialog(
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Material(
          type: MaterialType.transparency,
          child: PantallaSegura(
            activa: true,
            child: KeyedSubtree(key: llaveRegistro(tipo), child: contenido),
          ),
        ),
      ),
    ),
  );
}
