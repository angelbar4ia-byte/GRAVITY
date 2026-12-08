// Ayudas de las pruebas de los componentes del modo pareja. No es una prueba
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

/// Monta [hijo] con la personalidad de Hábitos y el estilo pedido.
/// [reducirMovimiento] simula la opción del sistema.
Future<void> montarPareja(
  WidgetTester tester,
  Widget hijo, {
  Estilo? estilo,
  Brightness brillo = Brightness.dark,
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

/// Lo que **nunca** se comparte (D31): ninguna pantalla lo ofrece como dato.
const loQueNuncaSeComparte = [
  'ruta',
  'ubicación',
  'distancia',
  'bicicleta',
  'contacto',
];
