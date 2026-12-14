// Privacidad de la voz (pruebas 33 a 35 y 39, S1 a S4 de la sección 7): la frase
// dictada, el texto reconocido, los montos y los comercios no aparecen en
// ningún `toString`, error, aviso ni salida impresa. Se inyecta una frase
// centinela y se busca en todo lo capturable.
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

import 'hogar_voz.dart';

const centinela = 'centinela quinientos pesos soriana';

/// Lo que no debe aparecer en ningún texto del paquete de voz.
final prohibidos = [
  'centinela',
  'soriana',
  'quinientos',
  '500',
  '50000',
  'Soriana',
];

void buscarProhibidos(String texto, String donde) {
  final bajo = texto.toLowerCase();
  for (final p in prohibidos) {
    expect(bajo.contains(p.toLowerCase()), isFalse, reason: '«$p» en $donde');
  }
}

void main() {
  group('prueba 33: frase centinela en todo el recorrido', () {
    test('reconocer → interpretar → preguntar → guardar: nada se imprime', () {
      final impreso = <String>[];
      final textos = <String>[];
      runZoned(
        () {
          final ctx = contextoDeAna(
            ultima: null,
            comercios: const [ComercioVisto(nombre: 'Soriana')],
          );
          // Interpretar.
          final r = InterpreteDeVoz(ctx).interpretar(centinela);
          textos
            ..add(r.toString())
            ..addAll(r.borradores.map((b) => b.toString()))
            ..addAll(r.borradores.map((b) => b.monto.toString()))
            ..addAll(r.borradores.map((b) => b.categoria.toString()))
            ..addAll(r.borradores.map((b) => b.comercio.toString()))
            ..addAll(r.borradores.map((b) => b.cuenta.toString()))
            ..addAll(r.preguntas.map((p) => p.toString()))
            ..addAll([
              for (final p in r.preguntas)
                ...p.opciones.map((o) => o.toString()),
            ])
            ..addAll(r.avisos.map((a) => a.toString()))
            ..add(ctx.toString())
            ..add(ctx.diccionario.toString());
          // Conversar: preguntar, responder, comandos, guardar, error.
          var t = Conversacion.nueva(ctx).decir(centinela);
          textos.add(t.toString());
          textos.add(t.estado.toString());
          t = t.estado.decir('con la Nu centinela');
          textos.add(t.toString());
          t = t.estado.decir('quiero guardar centinela soriana');
          textos.add(t.toString());
          t = t.estado.decir('cancelar');
          textos.add(t.toString());
          t = Conversacion.nueva(ctx)
              .decir('$centinela y cien de pan')
              .estado
              .decir('guardar');
          textos.add(t.toString());
          // Revisión del lote.
          final avisos = revisarLote(
            datos: DatosFinanzas(
              libros: librosVoz,
              cuentas: cuentasVoz(limiteNu: 100),
              categorias: categoriasVoz,
            ),
            borradores: InterpreteDeVoz(contextoDeAna())
                .interpretar('$centinela con la Nu')
                .borradores,
            hoy: hoy,
            ahora: DateTime.utc(2026, 12, 11),
            personaId: 'ana',
          );
          textos.addAll(avisos.map((a) => a.toString()));
          // Errores: son códigos.
          for (final c in CodigoErrorVoz.values) {
            textos.add(ErrorVoz(c).toString());
          }
          textos.add(
            codigoDeErrorDelReconocedor('error_network $centinela').toString(),
          );
          // Alias y diccionario.
          textos.add(
            derivarAlias(centinela, const RangoTokens(0, 4)).toString(),
          );
          // Tokens y posiciones.
          textos.addAll(tokenizarVoz(centinela).map((x) => x.toString()));
          textos.add(const RangoTokens(0, 3).toString());
        },
        zoneSpecification: ZoneSpecification(
          print: (self, parent, zone, linea) => impreso.add(linea),
        ),
      );
      expect(impreso, isEmpty, reason: 'ni print ni debugPrint');
      expect(textos, isNotEmpty);
      for (final t in textos) {
        buscarProhibidos(t, 'toString');
      }
    });

    test('fuzz: ninguna entrada lanza ni deja texto en los toString', () {
      final azar = Random(7);
      const alfabeto = 'abcdeñáé0123456789 ,.:\$-¿?¡!yconlosmilcienmedio\n\t😀';
      final ctx = contextoDeAna(ultima: null);
      for (var i = 0; i < 400; i++) {
        final largo = azar.nextInt(60);
        final frase = String.fromCharCodes([
          for (var k = 0; k < largo; k++)
            alfabeto.runes.elementAt(azar.nextInt(alfabeto.runes.length)),
        ]);
        final marca = 'zzmarcazz${azar.nextInt(1000)}';
        final entrada = '$frase $marca';
        final t = Conversacion.nueva(ctx).decir(entrada);
        final s = [
          t.toString(),
          t.estado.toString(),
          for (final b in t.estado.borradores) ...[
            b.toString(),
            b.monto.toString(),
            b.comercio.toString(),
          ],
          for (final p in t.estado.preguntas) p.toString(),
        ].join(' ');
        expect(s.contains('zzmarca'), isFalse);
      }
    });
  });

  group('prueba 34 (S2 y S4): fuentes de voz/ sin print, red, disco ni reloj', () {
    final archivos = Directory('lib/src/voz')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();

    test('hay archivos que revisar', () {
      expect(archivos.length, greaterThanOrEqualTo(15));
    });

    test(
      'solo importa archivos del propio paquete (sin red, disco ni audio)',
      () {
        final importa = RegExp(
          r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''',
          multiLine: true,
        );
        for (final f in archivos) {
          for (final m in importa.allMatches(f.readAsStringSync())) {
            final ruta = m.group(1)!;
            expect(
              !ruta.contains(':') && !ruta.startsWith('/'),
              isTrue,
              reason: '${f.path} importa «$ruta»',
            );
          }
        }
      },
    );

    test('sin print, debugPrint, stdout, stderr, log ni reloj', () {
      for (final f in archivos) {
        final codigo = f
            .readAsLinesSync()
            .where((l) => !l.trimLeft().startsWith('//'))
            .join('\n');
        expect(
          RegExp(
            r'\bprint\(|debugPrint|stdout|stderr|\blog\(|DateTime\.now|dart:io|dart:html',
          ).hasMatch(codigo),
          isFalse,
          reason: f.path,
        );
      }
    });

    test('el dinero no usa double', () {
      for (final f in archivos) {
        final codigo = f
            .readAsLinesSync()
            .where((l) => !l.trimLeft().startsWith('//'))
            .join('\n');
        expect(RegExp(r'\bdouble\b').hasMatch(codigo), isFalse, reason: f.path);
      }
    });

    test('ninguna clase de voz imprime su contenido en toString', () {
      // Cada toString de las clases con datos es constante o solo cuenta/enum.
      for (final f in archivos) {
        final texto = f.readAsStringSync();
        for (final m in RegExp(
          r'String toString\(\)[^;]*;',
          dotAll: true,
        ).allMatches(texto)) {
          final cuerpo = m.group(0)!;
          expect(
            RegExp(
              r'\$\{?(valor|monto|nombre|etiqueta|texto|n|o|alias|centavos|comercio)\b',
            ).hasMatch(cuerpo),
            isFalse,
            reason: '${f.path}: $cuerpo',
          );
        }
      }
    });
  });

  group('prueba 35: errores del reconocedor → códigos', () {
    const tabla = {
      'error_permission': CodigoErrorVoz.sinPermiso,
      'error_insufficient_permissions': CodigoErrorVoz.sinPermiso,
      'error_network': CodigoErrorVoz.sinModeloLocal,
      'error_network_timeout': CodigoErrorVoz.sinModeloLocal,
      'error_server': CodigoErrorVoz.sinModeloLocal,
      'error_language_unavailable': CodigoErrorVoz.sinModeloLocal,
      'error_language_not_supported': CodigoErrorVoz.sinModeloLocal,
      'error_recognizer_busy': CodigoErrorVoz.ocupado,
      'error_busy': CodigoErrorVoz.ocupado,
      'error_audio_error': CodigoErrorVoz.sinAudio,
      'error_no_match': CodigoErrorVoz.noEntendi,
      'error_speech_timeout': CodigoErrorVoz.noEntendi,
      'error_timeout': CodigoErrorVoz.tiempo,
      'error_client': CodigoErrorVoz.sinReconocedor,
      'error_algo_nuevo': CodigoErrorVoz.desconocido,
      '': CodigoErrorVoz.desconocido,
    };
    tabla.forEach((clave, codigo) {
      test('«$clave» → ${codigo.name}', () {
        expect(codigoDeErrorDelReconocedor(clave), codigo);
      });
    });

    test('el texto crudo con una frase no cambia el código ni se conserva', () {
      expect(
        codigoDeErrorDelReconocedor('error_no_match: $centinela'),
        CodigoErrorVoz.desconocido,
      );
      for (final c in CodigoErrorVoz.values) {
        expect(ErrorVoz(c).toString(), 'ErrorVoz(${c.name})');
      }
    });

    test('el conjunto de códigos está cerrado (7.3)', () {
      expect(CodigoErrorVoz.values.map((c) => c.name), [
        'sinPermiso',
        'sinModeloLocal',
        'sinReconocedor',
        'ocupado',
        'sinAudio',
        'noEntendi',
        'tiempo',
        'desconocido',
      ]);
    });
  });

  group('prueba 39: la voz de salida solo dice frases fijas', () {
    test('son las 15 de 5.3, más 1 de «guardar» por toque y 7 de traspasos', () {
      // 15 de 5.3 + `tocaGuardar` (decisión del dueño, 11/dic/2026: la voz no
      // guarda) + 7 de depósitos, retiros, transferencias y pagos de tarjeta
      // (voz total, 7): todas fijas, sin cifras ni nombres.
      expect(FraseFija.values.length, 23);
    });

    test('ninguna lleva dígitos, números en palabras ni \$', () {
      for (final f in FraseFija.values) {
        expect(RegExp(r'[\d$]').hasMatch(f.texto), isFalse, reason: f.name);
        for (final t in tokenizarVoz(f.texto)) {
          expect(esPalabraDeNumero(t.n), isFalse, reason: '${f.name}: ${t.n}');
          expect(
            const {'un', 'uno', 'una', 'cero', 'medio', 'media'}.contains(t.n),
            isFalse,
            reason: '${f.name}: ${t.n}',
          );
        }
      }
    });

    test('la función de voz recibe un enum, no un texto', () {
      // Garantía por construcción: el tipo es un enum cerrado.
      expect(FraseFija.values, isA<List<Enum>>());
      for (final tipo in TipoPreguntaVoz.values) {
        final f = fraseDePregunta(tipo);
        expect(f == null || FraseFija.values.contains(f), isTrue);
      }
      expect(fraseDePregunta(TipoPreguntaVoz.monto), FraseFija.preguntaMonto);
      expect(fraseDePregunta(TipoPreguntaVoz.motivo), isNull);
    });

    test('solo guardado, sinSenal y propuestaEnviada anuncian el resultado', () {
      expect(
        [
          for (final f in FraseFija.values)
            if (f.anunciaResultado) f,
        ],
        unorderedEquals([
          FraseFija.guardado,
          FraseFija.sinSenal,
          FraseFija.propuestaEnviada,
        ]),
      );
    });

    test('lo que dice la voz no depende de los datos del turno', () {
      final ctx = contextoDeAna();
      final a = Conversacion.nueva(ctx)
          .decir('ciento cincuenta de gasolina con la Nu');
      final b = Conversacion.nueva(ctx).decir('ochenta de tortillas');
      expect(a.frase, b.frase);
      expect(a.frase!.texto, FraseFija.reviseYGuarda.texto);
    });
  });
}
