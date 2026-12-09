import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/diseno/diseno.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/papa/modo_papa.dart';

import 'ayuda_estilos.dart';
import 'ayuda_pruebas.dart';

/// La persona frente a la pantalla, que la prueba puede cambiar.
class _Persona extends Notifier<String?> {
  @override
  String? build() => 'ana';

  void cambiar(String? id) => state = id;
}

final _personaFalsa = NotifierProvider<_Persona, String?>(_Persona.new);

ProviderContainer _contenedor([AlmacenApariencia? almacen]) {
  final c = ProviderContainer(
    overrides: [
      personaEnPantallaProvider.overrideWith((ref) => ref.watch(_personaFalsa)),
      if (almacen != null) almacenAparienciaProvider.overrideWithValue(almacen),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

final _ana = personaEnPantallaProvider.overrideWithValue('ana');

const _finanzas = DestinoPersonalidad(Modulo.finanzas);
const _habitos = DestinoPersonalidad(Modulo.habitos);
const _bici = DestinoPersonalidad(Modulo.habitos, Submodulo.bici);

/// Valores de diseño de [destino] tal como los vería una pantalla dentro de su
/// `TemaModulo`, sin pasar por la red de seguridad de contraste.
ValoresDiseno _sinRed(
  Estilo estilo,
  DestinoPersonalidad destino,
  Brightness b,
) {
  final p = PersonalidadModulo.resolver(
    destino.modulo,
    submodulo: destino.submodulo,
    opcion: OpcionPersonalidad.otroEstilo,
  );
  return p.aplicar(estilo.valores(p.brilloEfectivo(b)));
}

void main() {
  group('Contraste: ningún estilo ni combinación baja el mínimo', () {
    for (final estilo in estilosIncluidos) {
      for (final brillo in Brightness.values) {
        test('${estilo.nombre} ${brillo.name}: el estilo solo cumple', () {
          expect(
            fallosDeContraste(estilo.valores(brillo)),
            isEmpty,
            reason: 'Contraste de ${estilo.nombre} ${brillo.name}',
          );
        });

        test('${estilo.nombre} ${brillo.name}: con cada personalidad de la '
            'sección 5 cumple sin necesitar la red de seguridad', () {
          for (final p in PersonalidadModulo.todas) {
            final efectivo = p.brilloEfectivo(brillo);
            final v = p.aplicar(estilo.valores(efectivo));
            expect(
              fallosDeContraste(v),
              isEmpty,
              reason: '${estilo.nombre} $efectivo con ${p.nombre}',
            );
            // `valoresPara` no tuvo que cambiar nada.
            final final_ = valoresPara(
              estilo: estilo,
              brillo: brillo,
              personalidad: p,
            );
            expect(final_.altoContraste, p.altoContraste);
            expect(final_.acento, v.acento);
          }
        });
      }
    }

    test('el estilo incluido de cada módulo cumple 4.5:1 (o 7:1 en las '
        'excepciones por función)', () {
      for (final destino in DestinoPersonalidad.todos) {
        for (final estilo in estilosIncluidos) {
          for (final brillo in Brightness.values) {
            final v = _sinRed(estilo, destino, brillo);
            expect(
              fallosDeContraste(v),
              isEmpty,
              reason: '${destino.id} con ${estilo.nombre} ${brillo.name}',
            );
            if (destino.automatica.altoContraste) {
              expect(v.altoContraste, isTrue, reason: destino.id);
              expect(
                razonContraste(v.texto, v.fondo),
                greaterThanOrEqualTo(contrasteMinimoAlto),
                reason: '${destino.id} ${estilo.nombre} ${brillo.name}',
              );
            }
          }
        }
      }
    });

    test('la red de seguridad: un estilo que no cumple pasa a alto contraste '
        'en el módulo', () {
      final malo = Estilo(
        id: 'malo',
        nombre: 'Malo',
        dia: futuristaDia.copyWith(textoTenue: const Color(0xFFBBBBBB)),
        noche: futuristaNoche.copyWith(textoTenue: const Color(0xFF333333)),
      );
      expect(estiloCumpleContraste(malo), isFalse);
      expect(fallosDeContraste(malo.dia), isNotEmpty);
      for (final brillo in Brightness.values) {
        final v = valoresPara(estilo: malo, brillo: brillo);
        expect(v.altoContraste, isTrue);
        expect(fallosDeContraste(v), isEmpty);
        expect(
          razonContraste(v.textoTenue, v.fondo),
          greaterThanOrEqualTo(contrasteMinimoAlto),
        );
      }
    });

    test('los estilos que se ofrecen a un módulo son todos los incluidos', () {
      final c = _contenedor();
      expect(
        c.read(estilosParaModulosProvider).map((e) => e.id),
        c.read(estilosDisponiblesProvider).map((e) => e.id),
      );
      expect(estilosIncluidos.every(estiloCumpleContraste), isTrue);
    });
  });

  group('Bento en el teléfono: sin efectos pesados', () {
    test('no esmerila ni usa vidrio, de día y de noche', () {
      for (final v in [bentoDia, bentoNoche]) {
        expect(v.esmerilado, 0);
        expect(v.panelTranslucido, isNull);
        expect(v.fondoFin, isNull);
      }
      for (final brillo in Brightness.values) {
        final telefono = valoresPara(
          estilo: estiloBento,
          brillo: brillo,
          densidadBase: Densidad.comoda,
          esmerilar: false,
        );
        expect(telefono.esmerilado, 0);
        expect(telefono.densidad, Densidad.comoda);
      }
    });
  });

  group('Destinos y elecciones', () {
    test('un destino por módulo y submódulo, con id estable y único', () {
      expect(
        DestinoPersonalidad.todos.length,
        Modulo.values.length + Submodulo.values.length,
      );
      final ids = DestinoPersonalidad.todos.map((d) => d.id).toSet();
      expect(ids.length, DestinoPersonalidad.todos.length);
      expect(_finanzas.id, 'finanzas');
      expect(_bici.id, 'habitos.bici');
      expect(_bici.automatica, PersonalidadModulo.sport);
    });

    test('"otro estilo" conserva las excepciones por función', () {
      final bici = PersonalidadModulo.resolver(
        Modulo.habitos,
        submodulo: Submodulo.bici,
        opcion: OpcionPersonalidad.otroEstilo,
      );
      expect(bici.altoContraste, isTrue);
      final cuidados = PersonalidadModulo.resolver(
        Modulo.cuidados,
        opcion: OpcionPersonalidad.otroEstilo,
      );
      expect(cuidados.altoContraste, isTrue);
      expect(cuidados.siempreClaro, isTrue);
      expect(cuidados.sinDecoracion, isTrue);
      // Sin excepciones, no lleva acento ni ritmo propios.
      expect(
        PersonalidadModulo.resolver(
          Modulo.finanzas,
          opcion: OpcionPersonalidad.otroEstilo,
        ),
        PersonalidadModulo.igualAlEstilo,
      );
    });

    test('se guarda por persona en el almacén de apariencia', () {
      final almacen = AlmacenAparienciaMemoria();
      final c = _contenedor(almacen);
      expect(
        c
            .read(opcionesPersonalidadProvider.notifier)
            .fijar(
              Modulo.finanzas,
              OpcionPersonalidad.otroEstilo,
              estiloId: 'bento',
            ),
        isTrue,
      );
      c
          .read(opcionesPersonalidadProvider.notifier)
          .fijar(
            Modulo.habitos,
            OpcionPersonalidad.igualAlEstilo,
            submodulo: Submodulo.ingles,
          );
      expect(almacen.leer('ana', 'personalidad.finanzas'), 'otro:bento');
      expect(almacen.leer('ana', 'personalidad.habitos.ingles'), 'igual');

      // Otro contenedor con el mismo almacén lo recupera.
      final otro = _contenedor(almacen);
      expect(
        otro.read(opcionesPersonalidadProvider)[_finanzas],
        const EleccionModulo(OpcionPersonalidad.otroEstilo, estiloId: 'bento'),
      );
      expect(otro.read(estiloDestinoProvider(_finanzas)), estiloBento);
      expect(otro.read(estiloDestinoProvider(_habitos)), estiloPorDefecto);

      // Otra persona no ve nada de esto; la automática no ocupa lugar.
      otro.read(_personaFalsa.notifier).cambiar('beto');
      expect(otro.read(opcionesPersonalidadProvider), isEmpty);
      expect(otro.read(estiloDestinoProvider(_finanzas)), estiloPorDefecto);
      otro.read(_personaFalsa.notifier).cambiar('ana');
      c
          .read(opcionesPersonalidadProvider.notifier)
          .fijar(Modulo.finanzas, OpcionPersonalidad.automatica);
      expect(almacen.leer('ana', 'personalidad.finanzas'), isNull);
    });

    test('no guarda nada sensible: solo opción e id de estilo', () {
      final almacen = AlmacenAparienciaMemoria();
      final c = _contenedor(almacen);
      c
          .read(opcionesPersonalidadProvider.notifier)
          .fijar(
            Modulo.alimentacion,
            OpcionPersonalidad.otroEstilo,
            estiloId: 'glass',
          );
      expect(almacen.leer('ana', 'personalidad.alimentacion'), 'otro:glass');
    });

    test('rechaza un estilo que no existe, uno que falta y GRAVITY', () {
      final c = _contenedor();
      final n = c.read(opcionesPersonalidadProvider.notifier);
      expect(
        n.fijar(Modulo.finanzas, OpcionPersonalidad.otroEstilo, estiloId: 'x'),
        isFalse,
      );
      expect(n.fijar(Modulo.finanzas, OpcionPersonalidad.otroEstilo), isFalse);
      expect(
        n.fijar(
          Modulo.gravity,
          OpcionPersonalidad.otroEstilo,
          estiloId: 'bento',
        ),
        isFalse,
      );
      expect(c.read(opcionesPersonalidadProvider), isEmpty);
    });

    test('un valor guardado que no se entiende o un estilo que ya no está '
        'regresa al estilo global', () {
      final almacen = AlmacenAparienciaMemoria()
        ..guardar('ana', 'personalidad.finanzas', 'raro')
        ..guardar('ana', 'personalidad.casa', 'otro:swagger')
        ..guardar('ana', 'personalidad.ajustes', 'otro:');
      final c = _contenedor(almacen);
      final m = c.read(opcionesPersonalidadProvider);
      expect(m[_finanzas], isNull);
      expect(
        m[const DestinoPersonalidad(Modulo.casa)],
        EleccionModulo.igualAlEstilo,
      );
      expect(m[const DestinoPersonalidad(Modulo.ajustes)], isNull);
      expect(
        c.read(estiloDestinoProvider(const DestinoPersonalidad(Modulo.casa))),
        estiloPorDefecto,
      );
    });

    test('un submódulo hereda la elección de su módulo y la propia manda', () {
      final c = _contenedor();
      final n = c.read(opcionesPersonalidadProvider.notifier);
      n.fijar(Modulo.habitos, OpcionPersonalidad.otroEstilo, estiloId: 'glass');
      expect(c.read(estiloDestinoProvider(_bici)), estiloGlass);
      expect(
        c.read(personalidadSubmoduloProvider(Submodulo.bici)).altoContraste,
        isTrue,
      );
      n.fijar(
        Modulo.habitos,
        OpcionPersonalidad.otroEstilo,
        submodulo: Submodulo.bici,
        estiloId: 'bento',
      );
      expect(c.read(estiloDestinoProvider(_bici)), estiloBento);
      expect(c.read(estiloDestinoProvider(_habitos)), estiloGlass);
      n.fijar(
        Modulo.habitos,
        OpcionPersonalidad.automatica,
        submodulo: Submodulo.bici,
      );
      expect(c.read(estiloDestinoProvider(_bici)), estiloPorDefecto);
    });

    test('quien tenía Bento guardado como estilo global lo conserva', () {
      final almacen = AlmacenAparienciaMemoria()
        ..guardar('ana', CampoApariencia.estilo, 'bento');
      expect(_contenedor(almacen).read(estiloProvider), estiloBento);
    });
  });

  group('TemaModulo con otro estilo', () {
    ValoresDiseno? capturado;

    Widget sonda(Modulo modulo, [Submodulo? submodulo]) => TemaModulo(
      modulo: modulo,
      submodulo: submodulo,
      child: Builder(
        builder: (context) {
          capturado = ValoresDiseno.de(context);
          return const SizedBox();
        },
      ),
    );

    testWidgets('Finanzas con Bento mientras lo demás sigue en Futurista, '
        'en vivo', (tester) async {
      await montar(tester, sonda(Modulo.finanzas), overrides: [_ana]);
      final c = contenedorDe(tester, find.byType(TemaModulo));
      expect(capturado!.fuenteTitulos, FuentesGravity.titulos);
      expect(capturado!.acento, PersonalidadModulo.precisa.acentoNoche);

      c
          .read(opcionesPersonalidadProvider.notifier)
          .fijar(
            Modulo.finanzas,
            OpcionPersonalidad.otroEstilo,
            estiloId: 'bento',
          );
      await tester.pump();
      await tester.pump(duracionCambioTema);
      expect(capturado!.fuenteTitulos, FuentesBento.familia);
      expect(capturado!.cuadricula, isTrue);
      expect(capturado!.radioMediano, bentoNoche.radioMediano);
      // Sin el acento de la personalidad: el del estilo elegido.
      expect(capturado!.acento, bentoNoche.acento);
      // El estilo global no cambió.
      expect(c.read(estiloProvider), estiloFuturista);
      expect(fallosDeContraste(capturado!), isEmpty);

      // Y de día.
      c
          .read(preferenciaClaroOscuroProvider.notifier)
          .cambiarModo(ModoClaroOscuro.claro);
      await tester.pump();
      await tester.pump(duracionCambioTema);
      expect(capturado!.brillo, Brightness.light);
      expect(capturado!.acento, bentoDia.acento);
      expect(fallosDeContraste(capturado!), isEmpty);
    });

    testWidgets('la bici conserva el alto contraste con cualquier estilo', (
      tester,
    ) async {
      await montar(
        tester,
        sonda(Modulo.habitos, Submodulo.bici),
        overrides: [_ana],
      );
      final c = contenedorDe(tester, find.byType(TemaModulo));
      for (final estilo in estilosIncluidos) {
        for (final modo in [ModoClaroOscuro.oscuro, ModoClaroOscuro.claro]) {
          c
              .read(opcionesPersonalidadProvider.notifier)
              .fijar(
                Modulo.habitos,
                OpcionPersonalidad.otroEstilo,
                submodulo: Submodulo.bici,
                estiloId: estilo.id,
              );
          c.read(preferenciaClaroOscuroProvider.notifier).cambiarModo(modo);
          await tester.pump();
          await tester.pump(duracionCambioTema);
          final v = capturado!;
          expect(v.altoContraste, isTrue, reason: estilo.id);
          expect(v.esmerilado, 0, reason: estilo.id);
          expect(v.panelTranslucido, isNull, reason: estilo.id);
          expect(v.fuenteTitulos, estilo.noche.fuenteTitulos);
          for (final fondo in [v.fondo, v.panel]) {
            for (final color in [v.texto, v.textoTenue, v.etiqueta]) {
              expect(
                razonContraste(color, fondo),
                greaterThanOrEqualTo(contrasteMinimoAlto),
                reason: '${estilo.id} ${modo.name}',
              );
            }
          }
        }
      }
    });

    testWidgets('Cuidados sigue claro, en alto contraste y sin decoración '
        'aunque se le dé otro estilo', (tester) async {
      await montar(tester, sonda(Modulo.cuidados), overrides: [_ana]);
      final c = contenedorDe(tester, find.byType(TemaModulo));
      c
          .read(opcionesPersonalidadProvider.notifier)
          .fijar(
            Modulo.cuidados,
            OpcionPersonalidad.otroEstilo,
            estiloId: 'glass',
          );
      await tester.pump();
      await tester.pump(duracionCambioTema);
      // La app va de noche y Cuidados, claro.
      expect(capturado!.brillo, Brightness.light);
      expect(capturado!.altoContraste, isTrue);
      expect(capturado!.decoracion, isFalse);
      expect(capturado!.esmerilado, 0);
      expect(capturado!.panelTranslucido, isNull);
      expect(capturado!.fuenteTitulos, FuentesGlass.texto);
    });
  });

  group('Pantalla «Estilo por módulo»', () {
    const pantalla = Scaffold(
      body: SingleChildScrollView(
        padding: EdgeInsets.all(16),
        child: SeccionEstiloPorModulo(),
      ),
    );

    testWidgets(
      'una fila por módulo y submódulo de la sección 5, sin GRAVITY',
      (tester) async {
        fijarVentana(tester, const Size(500, 6000));
        await montar(tester, pantalla, overrides: [_ana]);
        for (final destino in DestinoPersonalidad.todos) {
          final buscada = destino.modulo == Modulo.gravity
              ? findsNothing
              : findsOneWidget;
          expect(
            find.byKey(ValueKey('fila-${destino.id}')),
            buscada,
            reason: destino.id,
          );
        }
        expect(find.text('Hábitos › Bici'), findsOneWidget);
        expect(find.text('Ajustes › Desarrollador'), findsOneWidget);
        expect(
          find.text('Sport · siempre en alto contraste'),
          findsNWidgets(2),
        );
      },
    );

    testWidgets('Cuidados no aparece mientras Papá esté desconectado (D32)', (
      tester,
    ) async {
      fijarVentana(tester, const Size(500, 6000));
      await montar(
        tester,
        pantalla,
        overrides: [
          _ana,
          almacenModoPapaProvider.overrideWithValue(
            AlmacenModoPapaMemoria(conectado: false),
          ),
        ],
      );
      expect(find.byKey(const ValueKey('fila-cuidados')), findsNothing);
      expect(find.text('Cuidados'), findsNothing);
      expect(find.byKey(const ValueKey('fila-casa')), findsOneWidget);

      contenedorDe(
        tester,
        find.byType(SeccionEstiloPorModulo),
      ).read(modoPapaConectadoProvider.notifier).fijar(true);
      await tester.pump();
      expect(find.byKey(const ValueKey('fila-cuidados')), findsOneWidget);
      expect(
        find.text('Clara y cálida · siempre en alto contraste'),
        findsOneWidget,
      );
    });

    testWidgets('la tablet de la casa no muestra la pantalla ni su entrada', (
      tester,
    ) async {
      fijarVentana(tester, const Size(500, 3000));
      // Sin persona en pantalla: es la tablet pública.
      await montar(
        tester,
        const Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [SeccionApariencia(), SeccionEstiloPorModulo()],
            ),
          ),
        ),
      );
      expect(
        contenedorDe(
          tester,
          find.byType(SeccionApariencia),
        ).read(claveAparienciaProvider),
        claveHogar,
      );
      expect(
        find.byKey(const ValueKey('abrir-estilo-por-modulo')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('fila-finanzas')), findsNothing);
      expect(find.byType(DropdownButton<OpcionPersonalidad>), findsNothing);
      expect(find.byKey(const ValueKey('estilo-modulo-hogar')), findsOneWidget);
    });

    testWidgets('las tres opciones: «Elegir otro estilo» muestra los estilos '
        'y se aplica en vivo', (tester) async {
      fijarVentana(tester, const Size(500, 6000));
      await montar(
        tester,
        Column(
          children: [
            const Expanded(child: pantalla),
            // Una pantalla de Finanzas con su tema, para ver el cambio.
            TemaModulo(
              modulo: Modulo.finanzas,
              child: Builder(
                builder: (context) => Text(
                  'f',
                  key: const ValueKey('sonda-finanzas'),
                  style: TextStyle(
                    fontFamily: ValoresDiseno.de(context).fuenteTitulos,
                  ),
                ),
              ),
            ),
          ],
        ),
        overrides: [_ana],
      );
      final c = contenedorDe(tester, find.byType(SeccionEstiloPorModulo));
      // Antes de elegir, no hay chips de estilo.
      expect(
        find.byKey(const ValueKey('estilo-modulo-finanzas-bento')),
        findsNothing,
      );

      await tester.ensureVisible(
        find.byKey(const ValueKey('personalidad-finanzas')),
      );
      await tester.tap(find.byKey(const ValueKey('personalidad-finanzas')));
      await tester.pumpAndSettle();
      // Las tres opciones.
      expect(find.text('Automática'), findsWidgets);
      expect(find.text('Igual al estilo'), findsWidgets);
      expect(find.text('Elegir otro estilo'), findsWidgets);
      await tester.tap(find.text('Elegir otro estilo').last);
      await tester.pumpAndSettle();

      // Empieza por el estilo global (Futurista) y ofrece los tres.
      for (final id in ['futurista', 'glass', 'bento']) {
        expect(
          find.byKey(ValueKey('estilo-modulo-finanzas-$id')),
          findsOneWidget,
        );
      }
      expect(
        c.read(opcionesPersonalidadProvider)[_finanzas],
        const EleccionModulo(
          OpcionPersonalidad.otroEstilo,
          estiloId: 'futurista',
        ),
      );

      await tester.tap(
        find.byKey(const ValueKey('estilo-modulo-finanzas-glass')),
      );
      await tester.pump();
      await tester.pump(duracionCambioTema);
      expect(c.read(estiloDestinoProvider(_finanzas)), estiloGlass);
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('sonda-finanzas')))
            .style!
            .fontFamily,
        FuentesGlass.texto,
      );
      expect(c.read(estiloProvider), estiloFuturista);

      // Volver a «Automática» quita los chips y regresa el estilo.
      await tester.tap(find.byKey(const ValueKey('personalidad-finanzas')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Automática').last);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('estilo-modulo-finanzas-glass')),
        findsNothing,
      );
      expect(c.read(estiloDestinoProvider(_finanzas)), estiloFuturista);
    });

    for (final brillo in Brightness.values) {
      testWidgets(
        'con estilos elegidos y letra al doble en el teléfono no se desborda '
        'y cumple las guías (${brillo.name})',
        (tester) async {
          fijarVentana(tester, const Size(360, 800));
          fijarEscalaDeLetra(tester, 2.0);
          final handle = tester.ensureSemantics();
          final desbordes = await recolectarDesbordes(() async {
            await montarConEstilo(
              tester,
              pantalla,
              estilo: estiloFuturista,
              brillo: brillo,
              densidad: Densidad.comoda,
              overrides: [_ana],
            );
            final n = contenedorDe(
              tester,
              find.byType(SeccionEstiloPorModulo),
            ).read(opcionesPersonalidadProvider.notifier);
            n.fijar(
              Modulo.finanzas,
              OpcionPersonalidad.otroEstilo,
              estiloId: 'bento',
            );
            n.fijar(
              Modulo.habitos,
              OpcionPersonalidad.otroEstilo,
              submodulo: Submodulo.bici,
              estiloId: 'glass',
            );
            await tester.pump();
            await tester.pump(const Duration(seconds: 1));
          });
          expect(desbordes, isEmpty);
          expect(tester.takeException(), isNull);
          expect(
            find.byKey(const ValueKey('estilo-modulo-finanzas-bento')),
            findsOneWidget,
          );
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          handle.dispose();
        },
      );
    }

    testWidgets('la bici avisa que sigue en alto contraste con otro estilo', (
      tester,
    ) async {
      fijarVentana(tester, const Size(500, 6000));
      await montar(tester, pantalla, overrides: [_ana]);
      expect(
        find.byKey(const ValueKey('excepcion-habitos.bici')),
        findsNothing,
      );
      contenedorDe(tester, find.byType(SeccionEstiloPorModulo))
          .read(opcionesPersonalidadProvider.notifier)
          .fijar(
            Modulo.habitos,
            OpcionPersonalidad.otroEstilo,
            submodulo: Submodulo.bici,
            estiloId: 'bento',
          );
      await tester.pump();
      expect(
        find.byKey(const ValueKey('excepcion-habitos.bici')),
        findsOneWidget,
      );
    });
  });

  group('Ajustes › Apariencia con Bento', () {
    testWidgets('elegir Bento cambia el tema en vivo y se guarda para la '
        'persona', (tester) async {
      fijarVentana(tester, const Size(1000, 1400));
      await montar(
        tester,
        const Scaffold(body: SingleChildScrollView(child: SeccionApariencia())),
        overrides: [_ana],
      );
      ValoresDiseno valores() =>
          ValoresDiseno.de(tester.element(find.byType(SeccionApariencia)));
      await tester.tap(find.byKey(const ValueKey('estilo-bento')));
      await tester.pump();
      await tester.pump(duracionCambioTema);
      expect(valores().fuenteTitulos, FuentesBento.familia);
      expect(valores().cuadricula, isTrue);
      expect(
        contenedorDe(
          tester,
          find.byType(SeccionApariencia),
        ).read(almacenAparienciaProvider).leer('ana', CampoApariencia.estilo),
        'bento',
      );
    });

    testWidgets('la vista previa muestra el estilo de día y de noche a la '
        'vez, sea cual sea la hora', (tester) async {
      fijarVentana(tester, const Size(1000, 1400));
      await montarConEstilo(
        tester,
        const Scaffold(body: SingleChildScrollView(child: SeccionApariencia())),
        estilo: estiloBento,
        brillo: Brightness.dark,
      );
      Color fondoDe(String clave) => ValoresDiseno.de(
        tester.element(
          find
              .descendant(
                of: find.byKey(ValueKey(clave)),
                matching: find.byType(TarjetaModulo),
              )
              .first,
        ),
      ).fondo;
      expect(fondoDe('vista-previa-dia'), bentoDia.fondo);
      expect(fondoDe('vista-previa-noche'), bentoNoche.fondo);
    });

    testWidgets('con letra al doble, en el teléfono, no se desborda', (
      tester,
    ) async {
      fijarVentana(tester, const Size(360, 800));
      fijarEscalaDeLetra(tester, 2.0);
      final desbordes = await recolectarDesbordes(() async {
        await montarConEstilo(
          tester,
          const Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: SeccionApariencia(),
            ),
          ),
          estilo: estiloBento,
          brillo: Brightness.light,
          densidad: Densidad.comoda,
          overrides: [_ana],
        );
      });
      expect(desbordes, isEmpty);
      expect(tester.takeException(), isNull);
    });
  });
}
