// Ayudas de las pruebas de los componentes del módulo Música. No es una prueba
// (no termina en _test.dart).

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/diseno/diseno.dart';
import 'package:gravity/nucleo/contratos/roles.dart';

import '../ayuda_estilos.dart';
import '../ayuda_pruebas.dart';

/// Todos los estilos del sistema (los que se ofrecen y los que están en pausa).
List<Estilo> get todosLosEstilos => [...estilosIncluidos, ...estilosEnPausa];

/// Monta [hijo] con la personalidad de Hábitos (o la de la bici, Sport, con
/// [sport]) y el estilo pedido. [reducirMovimiento] simula la opción del
/// sistema.
Future<void> montarMusica(
  WidgetTester tester,
  Widget hijo, {
  Estilo? estilo,
  Brightness brillo = Brightness.dark,
  bool sport = false,
  bool reducirMovimiento = false,
  double ancho = 360,
  Size? ventana,
  double? letra,
}) async {
  fijarVentana(tester, ventana ?? Size(ancho, 2200));
  if (letra != null) fijarEscalaDeLetra(tester, letra);
  final home = Scaffold(
    body: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(disableAnimations: reducirMovimiento),
        child: TemaModulo(
          modulo: Modulo.habitos,
          submodulo: sport ? Submodulo.bici : null,
          child: Builder(
            builder: (context) => ColoredBox(
              color: ValoresDiseno.de(context).fondo,
              child: SingleChildScrollView(
                child: Padding(padding: const EdgeInsets.all(16), child: hijo),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await montarConEstilo(
    tester,
    home,
    estilo: estilo ?? estiloPorDefecto,
    brillo: brillo,
  );
}

/// Quita el árbol para que no queden avisos pendientes al terminar la prueba.
Future<void> desmontar(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
}

/// Todos los textos que se dibujan.
List<String> textosVisibles(WidgetTester tester) {
  final textos = <String>[];
  for (final t in tester.widgetList<Text>(find.byType(Text))) {
    final s = t.data ?? t.textSpan?.toPlainText();
    if (s != null) textos.add(s);
  }
  return textos;
}

/// Las etiquetas de accesibilidad del árbol de semántica.
List<String> etiquetasAccesibles(WidgetTester tester) {
  final etiquetas = <String>[];
  void recorrer(SemanticsNode n) {
    final l = n.label;
    if (l.isNotEmpty) etiquetas.add(l);
    n.visitChildren((h) {
      recorrer(h);
      return true;
    });
  }

  recorrer(tester.getSemantics(find.byType(Scaffold).first));
  return etiquetas;
}

/// Palabras que culpan o prohíben: ninguna debe aparecer.
const palabrasProhibidas = [
  'fallaste',
  'fracaso',
  'perdiste',
  'culpa',
  'castigo',
  'vergüenza',
];

/// Palabras de contenido clínico: ningún texto de Música las usa (no hay
/// contenido clínico en este módulo).
final patronClinico = RegExp(
  r'diagn[oó]stic|tratamiento|medicament|dosis|terapia|s[ií]ntoma|'
  r'enfermedad|trastorno|ansiedad|depresi[oó]n',
  caseSensitive: false,
);

// --- Datos de ejemplo (inventados) --------------------------------------------

const rodada = ListaMusicaVista(
  id: 'lista-rodada',
  nombre: 'Rodada larga',
  servicioTexto: 'Spotify',
  actividades: [ActividadMusicaVista.bicicleta],
);
const cocinaTranquila = ListaMusicaVista(
  id: 'lista-cocina',
  nombre: 'Cocina tranquila',
  servicioTexto: 'Amazon Music',
  actividades: [ActividadMusicaVista.cocinar, ActividadMusicaVista.leer],
);
const domingo = ListaMusicaVista(
  id: 'lista-domingo',
  nombre: 'Domingo',
  servicioTexto: 'Amazon Music',
  actividades: [ActividadMusicaVista.cocinar],
);

/// Validador de ejemplo: acepta solo enlaces `https` con «ejemplo» dentro.
String? validarDeEjemplo(String t) =>
    t.startsWith('https://') && t.contains('ejemplo')
    ? null
    : TextosMusica.soloListasDeMusica;
