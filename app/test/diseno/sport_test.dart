import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/diseno/diseno.dart';
import 'package:gravity/nucleo/contratos/roles.dart';

import 'ayuda_estilos.dart';
import 'ayuda_pruebas.dart';

/// Estilo Sport (D33, fase 8, 9/dic/2026): opción A del spec, con las fuentes
/// que ya están en el proyecto. Las pruebas no relajan ninguna expectativa de
/// contraste: texto y semáforo a 4.5:1 sobre cada superficie, de día y de
/// noche, con todas las personalidades y sin que actúe la red de seguridad.
const _neon = Color(0xFFC6FF00);
const _verdeOscuro = Color(0xFF356000);

final _ana = personaEnPantallaProvider.overrideWithValue('ana');

ProviderContainer _contenedor([AlmacenApariencia? almacen]) {
  final c = ProviderContainer(
    overrides: [
      personaEnPantallaProvider.overrideWithValue('ana'),
      if (almacen != null) almacenAparienciaProvider.overrideWithValue(almacen),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

/// Todas las superficies donde puede haber texto, con su nombre.
Iterable<MapEntry<String, Color>> _superficies(ValoresDiseno v) =>
    v.superficiesConTexto.entries;

void main() {
  group('Sport: catálogo', () {
    test('se ofrece con día y noche, junto a Futurista, Glass y Bento', () {
      expect(estilosIncluidos.map((e) => e.id), [
        'futurista',
        'glass',
        'bento',
        'sport',
      ]);
      expect(estiloPorId('sport'), estiloSport);
      expect(estiloSport.nombre, 'Sport');
      expect(estiloSport.descripcion, isNotEmpty);
      expect(estiloSport.dia.brillo, Brightness.light);
      expect(estiloSport.noche.brillo, Brightness.dark);
      expect(estiloSport.valores(Brightness.light), sportDia);
      expect(estiloSport.valores(Brightness.dark), sportNoche);
      // Sigue sin cambiar el estilo por defecto.
      expect(estiloPorDefecto, estiloFuturista);
    });

    test('no es Swagger: no se restauró nada de lo eliminado en D27', () {
      expect(estilosIncluidos.map((e) => e.id), isNot(contains('swagger')));
      expect(estiloPorId('swagger'), estiloFuturista);
      expect(File('lib/diseno/estilos/swagger.dart').existsSync(), isFalse);
      expect(Directory('assets/fonts/Anton').existsSync(), isFalse);
      expect(licenciasFuentes.keys, isNot(contains('Anton')));
      expect(File('pubspec.yaml').readAsStringSync(), isNot(contains('Anton')));
    });

    test('quien tuviera guardado un id desconocido vuelve a Futurista', () {
      for (final id in ['swagger', 'sport-viejo', '', 'SPORT']) {
        expect(estiloPorId(id), estiloFuturista, reason: '"$id"');
        final almacen = AlmacenAparienciaMemoria()
          ..guardar('ana', CampoApariencia.estilo, id);
        expect(
          _contenedor(almacen).read(estiloProvider),
          estiloFuturista,
          reason: '"$id" como estilo global',
        );
      }
      // Y quien tiene Sport lo conserva.
      final almacen = AlmacenAparienciaMemoria()
        ..guardar('ana', CampoApariencia.estilo, 'sport');
      expect(_contenedor(almacen).read(estiloProvider), estiloSport);
    });

    test('también se ofrece a cada módulo en «Elegir otro estilo»', () {
      final c = _contenedor();
      expect(
        c.read(estilosParaModulosProvider).map((e) => e.id),
        contains('sport'),
      );
      expect(estiloCumpleContraste(estiloSport), isTrue);
    });
  });

  group('Sport: valores', () {
    test('fondo negro de noche y blanco de día, sin adornos', () {
      expect(sportNoche.fondo, const Color(0xFF000000));
      expect(sportDia.fondo, const Color(0xFFFFFFFF));
      for (final v in [sportDia, sportNoche]) {
        expect(v.marcasEsquina, isFalse);
        expect(v.cuadricula, isFalse);
        expect(v.panelTranslucido, isNull);
        expect(v.fondoFin, isNull);
        expect(v.esmerilado, 0);
        expect(
          v.altoContraste,
          isFalse,
          reason: 'es un estilo, no la variante',
        );
      }
    });

    test('bordes marcados: el doble de grueso que el de los demás estilos', () {
      for (final v in [sportDia, sportNoche]) {
        expect(v.grosorBorde, 2);
        expect(v.grosorBorde, greaterThan(futuristaDia.grosorBorde));
        // El borde se ve: 3:1 o más contra el fondo y el panel.
        for (final fondo in [v.fondo, v.panel]) {
          expect(
            razonContraste(v.borde, fondo),
            greaterThanOrEqualTo(contrasteMinimoGrande),
          );
        }
      }
    });

    test('letra: Chakra Petch en títulos y cifras, Inter en lectura; ninguna '
        'fuente nueva', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      for (final v in [sportDia, sportNoche]) {
        expect(v.fuenteTitulos, 'ChakraPetch');
        expect(v.fuenteNumeros, 'ChakraPetch');
        expect(v.fuenteLectura, 'Inter');
        for (final familia in {
          v.fuenteTitulos,
          v.fuenteNumeros,
          v.fuenteLectura,
        }) {
          expect(pubspec, contains('family: $familia'), reason: familia);
        }
        expect(
          v.numero().fontFeatures,
          contains(const FontFeature.tabularFigures()),
        );
      }
      expect(licenciasFuentes.keys, containsAll(['Chakra Petch', 'Inter']));
      for (final ruta in [
        'Chakra Petch',
        'Inter',
      ].map((f) => licenciasFuentes[f]!)) {
        expect(File(ruta).existsSync(), isTrue, reason: ruta);
      }
      // Las mismas cinco familias de antes: este estilo no sumó ninguna.
      final familias = RegExp(r'- family: (\w+)')
          .allMatches(pubspec)
          .map((m) => m.group(1))
          .toSet();
      expect(familias, {
        'ChakraPetch',
        'IBMPlexSans',
        'IBMPlexMono',
        'Inter',
        'PlusJakartaSans',
      });
    });

    test('formas poco redondeadas y animación breve', () {
      for (final v in [sportDia, sportNoche]) {
        expect(v.radioMediano, lessThanOrEqualTo(8));
        expect(v.duracionAnimacion, const Duration(milliseconds: 150));
      }
    });
  });

  group('Sport: el neón (regla 5.1 del spec)', () {
    test('de noche el neón es el acento: texto o relleno sobre negro', () {
      expect(sportNoche.acento, _neon);
      expect(razonContraste(_neon, sportNoche.fondo), greaterThan(17));
      expect(razonContraste(_neon, sportNoche.panel), greaterThan(16));
      // El texto sobre el relleno de neón es negro.
      expect(sportNoche.sobreAcento, const Color(0xFF000000));
      expect(
        razonContraste(sportNoche.sobreAcento, sportNoche.acento),
        greaterThan(17),
      );
    });

    test('de día el neón nunca es texto: el acento es el verde oscuro', () {
      // El neón sobre blanco es ilegible: por eso no es el acento de día.
      expect(razonContraste(_neon, sportDia.fondo), lessThan(1.5));
      expect(sportDia.acento, _verdeOscuro);
      expect(
        razonContraste(sportDia.acento, sportDia.fondo),
        greaterThanOrEqualTo(contrasteMinimoAlto),
      );
      expect(
        razonContraste(sportDia.sobreAcento, sportDia.acento),
        greaterThanOrEqualTo(contrasteMinimoAlto),
      );
      // Ningún color de texto de día se parece al neón.
      for (final color in [
        sportDia.texto,
        sportDia.textoFuerte,
        sportDia.textoTenue,
        sportDia.etiqueta,
        sportDia.acento,
        sportDia.exito,
        sportDia.alerta,
        sportDia.peligro,
      ]) {
        expect(color, isNot(_neon));
        expect(
          razonContraste(color, sportDia.fondo),
          greaterThanOrEqualTo(contrasteMinimoTexto),
        );
      }
    });
  });

  group('Sport: contraste (sin relajar nada)', () {
    for (final brillo in Brightness.values) {
      final v = estiloSport.valores(brillo);
      final nombre = 'Sport ${brillo.name}';

      test('$nombre: fallosDeContraste vacío', () {
        expect(fallosDeContraste(v), isEmpty);
      });

      test('$nombre: todos los textos a 4.5:1 sobre cada superficie', () {
        for (final MapEntry(key: donde, value: superficie) in _superficies(v)) {
          for (final (que, color) in [
            ('texto', v.texto),
            ('textoFuerte', v.textoFuerte),
            ('textoTenue', v.textoTenue),
            ('etiqueta', v.etiqueta),
          ]) {
            expect(
              razonContraste(color, superficie),
              greaterThanOrEqualTo(contrasteMinimoTexto),
              reason: '$nombre $que/$donde ${hex(color)}/${hex(superficie)}',
            );
          }
          expect(
            razonContraste(v.acentoParaTextoSobre(superficie), superficie),
            greaterThanOrEqualTo(contrasteMinimoTexto),
            reason: '$nombre acento ajustado/$donde',
          );
        }
      });

      test('$nombre: semáforo a 4.5:1 como texto sobre cada superficie y a '
          '3:1 como barra contra su pista y su panel', () {
        for (final MapEntry(key: donde, value: superficie)
            in v.superficiesConSemaforo.entries) {
          for (final (que, color) in [
            ('exito', v.exito),
            ('alerta', v.alerta),
            ('peligro', v.peligro),
          ]) {
            expect(
              razonContraste(color, superficie),
              greaterThanOrEqualTo(contrasteMinimoTexto),
              reason: '$nombre $que/$donde',
            );
          }
        }
        for (final (que, color) in [
          ('acento', v.acento),
          ('exito', v.exito),
          ('alerta', v.alerta),
          ('peligro', v.peligro),
        ]) {
          for (final (contra, fondo) in [
            ('pista', v.pista),
            ('panel', v.panel),
            ('planeado', v.rellenoPlaneado(color)),
          ]) {
            expect(
              razonContraste(color, fondo),
              greaterThanOrEqualTo(contrasteMinimoGrande),
              reason: '$nombre $que/$contra',
            );
          }
        }
      });

      test('$nombre: acento a 4.5:1 sobre el panel y a 3:1 sobre el fondo, y '
          'el texto sobre el acento a 4.5:1', () {
        expect(
          razonContraste(v.acento, v.panel),
          greaterThanOrEqualTo(contrasteMinimoTexto),
        );
        expect(
          razonContraste(v.acento, v.fondo),
          greaterThanOrEqualTo(contrasteMinimoGrande),
        );
        expect(
          razonContraste(v.sobreAcento, v.acento),
          greaterThanOrEqualTo(contrasteMinimoTexto),
        );
      });

      test('$nombre: con cada personalidad cumple sin la red de seguridad', () {
        for (final p in PersonalidadModulo.todas) {
          final efectivo = p.brilloEfectivo(brillo);
          final con = p.aplicar(estiloSport.valores(efectivo));
          expect(
            fallosDeContraste(con),
            isEmpty,
            reason: 'Sport $efectivo con ${p.nombre}',
          );
          // La barra y el semáforo se distinguen de su pista con cualquiera.
          for (final (que, color) in [
            ('acento', con.acento),
            ('exito', con.exito),
            ('alerta', con.alerta),
            ('peligro', con.peligro),
          ]) {
            expect(
              razonContraste(color, con.pista),
              greaterThanOrEqualTo(contrasteMinimoGrande),
              reason: 'Sport $efectivo ${p.nombre} $que/pista',
            );
          }
          // `valoresPara` no tuvo que cambiar nada.
          final final_ = valoresPara(
            estilo: estiloSport,
            brillo: brillo,
            personalidad: p,
          );
          expect(final_.altoContraste, p.altoContraste, reason: p.nombre);
          expect(final_.acento, con.acento, reason: p.nombre);
          expect(final_.texto, con.texto, reason: p.nombre);
        }
      });
    }
  });

  group('Sport: alto contraste', () {
    test('el modo alto global llega a 7:1 con todas las personalidades', () {
      for (final brillo in Brightness.values) {
        for (final p in PersonalidadModulo.todas) {
          final v = valoresPara(
            estilo: estiloSport,
            brillo: p.brilloEfectivo(brillo),
            personalidad: p,
            altoContrasteGlobal: true,
          );
          expect(v.altoContraste, isTrue, reason: p.nombre);
          expect(v.decoracion, isFalse, reason: p.nombre);
          for (final fondo in [v.fondo, v.panel]) {
            for (final (que, color) in [
              ('texto', v.texto),
              ('textoFuerte', v.textoFuerte),
              ('textoTenue', v.textoTenue),
              ('etiqueta', v.etiqueta),
              ('acento', v.acento),
              ('exito', v.exito),
              ('alerta', v.alerta),
              ('peligro', v.peligro),
            ]) {
              expect(
                razonContraste(color, fondo),
                greaterThanOrEqualTo(contrasteMinimoAlto),
                reason:
                    '${p.nombre} ${brillo.name} $que ${hex(color)}/'
                    '${hex(fondo)}',
              );
            }
          }
          expect(
            razonContraste(v.sobreAcento, v.acento),
            greaterThanOrEqualTo(contrasteMinimoAlto),
            reason: '${p.nombre} ${brillo.name} sobreAcento',
          );
        }
      }
    });

    test('bici, entrenamiento y Cuidados siguen a 7:1 con Sport, tanto con '
        'su personalidad como con «Elegir otro estilo»', () {
      const destinos = [
        DestinoPersonalidad(Modulo.habitos, Submodulo.bici),
        DestinoPersonalidad(Modulo.habitos, Submodulo.entrenamiento),
        DestinoPersonalidad(Modulo.cuidados),
      ];
      for (final destino in destinos) {
        for (final opcion in [
          OpcionPersonalidad.automatica,
          OpcionPersonalidad.otroEstilo,
        ]) {
          final p = PersonalidadModulo.resolver(
            destino.modulo,
            submodulo: destino.submodulo,
            opcion: opcion,
          );
          expect(
            p.altoContraste,
            isTrue,
            reason: '${destino.id} ${opcion.name}',
          );
          for (final brillo in Brightness.values) {
            final efectivo = p.brilloEfectivo(brillo);
            // Sin la red de seguridad: lo que dibuja la personalidad sola.
            final v = p.aplicar(estiloSport.valores(efectivo));
            final porque = '${destino.id} ${opcion.name} ${efectivo.name}';
            expect(v.altoContraste, isTrue, reason: porque);
            expect(fallosDeContraste(v), isEmpty, reason: porque);
            for (final fondo in [v.fondo, v.panel]) {
              for (final (que, color) in [
                ('texto', v.texto),
                ('textoFuerte', v.textoFuerte),
                ('textoTenue', v.textoTenue),
                ('etiqueta', v.etiqueta),
                ('exito', v.exito),
                ('alerta', v.alerta),
                ('peligro', v.peligro),
              ]) {
                expect(
                  razonContraste(color, fondo),
                  greaterThanOrEqualTo(contrasteMinimoAlto),
                  reason: '$porque $que',
                );
              }
            }
            expect(v.esmerilado, 0, reason: porque);
            // La tipografía sigue siendo la del estilo.
            expect(v.fuenteTitulos, 'ChakraPetch', reason: porque);
          }
        }
      }
      // Cuidados, además, siempre claro y sin decoración.
      final cuidados = PersonalidadModulo.resolver(
        Modulo.cuidados,
        opcion: OpcionPersonalidad.otroEstilo,
      );
      expect(cuidados.siempreClaro, isTrue);
      expect(cuidados.sinDecoracion, isTrue);
      expect(
        valoresPara(
          estilo: estiloSport,
          brillo: Brightness.dark,
          personalidad: cuidados,
        ).brillo,
        Brightness.light,
      );
    });

    test('la bici con Sport usa el neón de noche y el verde oscuro de día', () {
      final noche = valoresPara(
        estilo: estiloSport,
        brillo: Brightness.dark,
        personalidad: PersonalidadModulo.sport,
      );
      final dia = valoresPara(
        estilo: estiloSport,
        brillo: Brightness.light,
        personalidad: PersonalidadModulo.sport,
      );
      expect(noche.acento, _neon);
      expect(dia.acento, _verdeOscuro);
      expect(
        razonContraste(noche.sobreAcento, noche.acento),
        greaterThanOrEqualTo(contrasteMinimoAlto),
      );
      expect(
        razonContraste(dia.sobreAcento, dia.acento),
        greaterThanOrEqualTo(contrasteMinimoAlto),
      );
    });
  });

  group('Sport: sin efectos pesados', () {
    test('no esmerila en ningún equipo, ni con la bandera de esmerilar', () {
      for (final brillo in Brightness.values) {
        for (final densidad in Densidad.values) {
          for (final esmerilar in [true, false]) {
            final v = valoresPara(
              estilo: estiloSport,
              brillo: brillo,
              densidadBase: densidad,
              esmerilar: esmerilar,
            );
            expect(v.esmerilado, 0, reason: '$brillo $densidad $esmerilar');
            expect(v.panelTranslucido, isNull);
            expect(v.fondoFin, isNull);
          }
        }
      }
    });

    test('el código del estilo no declara sombras ni filtros', () {
      final codigo = File('lib/diseno/estilos/sport.dart').readAsLinesSync();
      for (final linea in codigo) {
        final l = linea.trimLeft();
        if (l.startsWith('//') || l.startsWith('///')) continue;
        expect(l, isNot(contains('BoxShadow')));
        expect(l, isNot(contains('ImageFilter')));
        expect(l, isNot(contains('BackdropFilter')));
      }
    });
  });

  group('Sport en Ajustes', () {
    const apariencia = Scaffold(
      body: SingleChildScrollView(
        padding: EdgeInsets.all(16),
        child: SeccionApariencia(),
      ),
    );

    testWidgets('se ofrece en Apariencia y se elige sin reiniciar', (
      tester,
    ) async {
      fijarVentana(tester, const Size(1000, 1600));
      await montar(tester, apariencia, overrides: [_ana]);
      ValoresDiseno valores() =>
          ValoresDiseno.de(tester.element(find.byType(SeccionApariencia)));
      expect(find.byKey(const ValueKey('estilo-sport')), findsOneWidget);
      expect(find.text('Sport'), findsOneWidget);
      expect(valores().fondo, futuristaNoche.fondo);

      await tester.tap(find.byKey(const ValueKey('estilo-sport')));
      await tester.pump();
      await tester.pump(duracionCambioTema);
      expect(
        contenedorDe(
          tester,
          find.byType(SeccionApariencia),
        ).read(estiloProvider),
        estiloSport,
      );
      expect(valores().fondo, sportNoche.fondo);
      expect(valores().acento, _neon);
      expect(valores().grosorBorde, 2);
      expect(find.text(estiloSport.descripcion), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Y de día, con el verde oscuro.
      await tester.tap(find.byKey(const ValueKey('modo-claro')));
      await tester.pump();
      await tester.pump(duracionCambioTema);
      expect(valores().fondo, sportDia.fondo);
      expect(valores().acento, _verdeOscuro);
    });

    testWidgets('la vista previa muestra Sport de día y de noche a la vez', (
      tester,
    ) async {
      fijarVentana(tester, const Size(1000, 1600));
      await montar(tester, apariencia, overrides: [_ana]);
      await tester.tap(find.byKey(const ValueKey('estilo-sport')));
      await tester.pump();
      await tester.pump(duracionCambioTema);
      await tester.pump(const Duration(seconds: 1));

      ValoresDiseno de(String clave) => ValoresDiseno.de(
        tester.element(
          find
              .descendant(
                of: find.byKey(ValueKey(clave)),
                matching: find.byType(TarjetaModulo),
              )
              .first,
        ),
      );
      final dia = de('vista-previa-dia');
      final noche = de('vista-previa-noche');
      expect(dia.brillo, Brightness.light);
      expect(dia.fondo, sportDia.fondo);
      expect(dia.acento, _verdeOscuro);
      expect(noche.brillo, Brightness.dark);
      expect(noche.fondo, sportNoche.fondo);
      expect(noche.acento, _neon);
    });

    testWidgets('«Elegir otro estilo» ofrece Sport en cada módulo', (
      tester,
    ) async {
      fijarVentana(tester, const Size(500, 6000));
      await montar(
        tester,
        const Scaffold(
          body: SingleChildScrollView(
            padding: EdgeInsets.all(16),
            child: SeccionEstiloPorModulo(),
          ),
        ),
        overrides: [_ana],
      );
      final c = contenedorDe(tester, find.byType(SeccionEstiloPorModulo));
      c
          .read(opcionesPersonalidadProvider.notifier)
          .fijar(
            Modulo.finanzas,
            OpcionPersonalidad.otroEstilo,
            estiloId: 'futurista',
          );
      await tester.pump();
      final chip = find.byKey(const ValueKey('estilo-modulo-finanzas-sport'));
      expect(chip, findsOneWidget);
      await tester.tap(chip);
      await tester.pump();
      await tester.pump(duracionCambioTema);
      const finanzas = DestinoPersonalidad(Modulo.finanzas);
      expect(c.read(estiloDestinoProvider(finanzas)), estiloSport);
      expect(
        c.read(opcionesPersonalidadProvider)[finanzas],
        const EleccionModulo(OpcionPersonalidad.otroEstilo, estiloId: 'sport'),
      );
      // El estilo global no cambió.
      expect(c.read(estiloProvider), estiloFuturista);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Finanzas con Sport mientras lo demás sigue en Futurista, en '
        'vivo y sin el acento de su personalidad', (tester) async {
      ValoresDiseno? capturado;
      await montar(
        tester,
        TemaModulo(
          modulo: Modulo.finanzas,
          child: Builder(
            builder: (context) {
              capturado = ValoresDiseno.de(context);
              return const SizedBox();
            },
          ),
        ),
        overrides: [_ana],
      );
      final c = contenedorDe(tester, find.byType(TemaModulo));
      expect(capturado!.acento, PersonalidadModulo.precisa.acentoNoche);
      c
          .read(opcionesPersonalidadProvider.notifier)
          .fijar(
            Modulo.finanzas,
            OpcionPersonalidad.otroEstilo,
            estiloId: 'sport',
          );
      await tester.pump();
      await tester.pump(duracionCambioTema);
      expect(capturado!.fuenteTitulos, 'ChakraPetch');
      expect(capturado!.fondo, sportNoche.fondo);
      expect(capturado!.acento, _neon);
      expect(capturado!.esmerilado, 0);
      expect(fallosDeContraste(capturado!), isEmpty);
      c
          .read(preferenciaClaroOscuroProvider.notifier)
          .cambiarModo(ModoClaroOscuro.claro);
      await tester.pump();
      await tester.pump(duracionCambioTema);
      expect(capturado!.fondo, sportDia.fondo);
      expect(capturado!.acento, _verdeOscuro);
      expect(fallosDeContraste(capturado!), isEmpty);
    });
  });

  group('Sport: letra al doble con cifras grandes', () {
    for (final brillo in Brightness.values) {
      for (final ancho in const [360.0, 900.0]) {
        testWidgets('cifras grandes de ${ancho.toInt()} dp con letra 2.0 sin '
            'desbordes (${brillo.name})', (tester) async {
          fijarVentana(tester, Size(ancho, 900));
          fijarEscalaDeLetra(tester, 2.0);
          final desbordes = await recolectarDesbordes(() async {
            await montarConEstilo(
              tester,
              Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Builder(
                    builder: (context) {
                      final v = ValoresDiseno.de(context);
                      return TarjetaModulo(
                        titulo: 'Velocidad',
                        // Una cifra enorme que escala con la letra y se
                        // achica antes de cortarse.
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            '1,234.50',
                            style: v.numero(
                              tamano: 64,
                              peso: FontWeight.w700,
                              color: v.textoFuerte,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              estilo: estiloSport,
              brillo: brillo,
              overrides: [_ana],
            );
          });
          expect(desbordes, isEmpty);
          expect(tester.takeException(), isNull);
          // La cifra escala con la letra (más grande que a 1.0) pero cabe: el
          // FittedBox la achica antes de cortarla.
          expect(
            tester.getSize(find.byType(FittedBox)).width,
            lessThanOrEqualTo(ancho),
          );
          expect(
            tester.getSize(find.text('1,234.50')).height,
            greaterThan(64 * 1.5),
          );
        });
      }
    }
  });
}
