// PRUEBA DE PISO (Fase 8, F0) del adaptador de la librería de PDF
// (`pdfrx_engine` + PDFium): con PDFs **inventados** generados en memoria, la
// librería entrega fragmentos **con posición** y el lector del dominio lee el
// estado ficticio completo (sección 10.1). También las variantes hostiles de la
// sección 10 (contraseña, cifrado, elementos activos, muchas páginas, árbol
// circular, «bomba» de descompresión…) y que **nada se escribe a disco**.
//
// ESTA PRUEBA NECESITA LA LIBRERÍA NATIVA (PDFium). `flutter test` la baja al
// compilar (gancho de compilación de `pdfium_dart`, desde GitHub: necesita red
// la primera vez). Donde no esté disponible la prueba **falla con un mensaje
// claro** (no se omite en silencio). Para omitirla a propósito, por ejemplo en
// un entorno sin red: `GRAVITY_OMITIR_PDFIUM=1 flutter test ...`; el resultado
// de esa corrida NO cuenta como comprobación de la librería: hay que correrla
// en la laptop del dueño (Windows) y en el CI.
@Tags(['pdfium'])
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/finanzas/importacion_pdf/errores_pdf.dart';
import 'package:gravity/modulos/finanzas/importacion_pdf/extractor_pdfrx.dart';
import 'package:gravity/modulos/finanzas/importacion_pdf/extractor_texto_pdf.dart';
import 'package:gravity/modulos/finanzas/importacion_pdf/topes_pdf.dart';

import 'ayuda_pdf_ficticio.dart';
import 'generador_pdf.dart';

final bool _omitir = Platform.environment['GRAVITY_OMITIR_PDFIUM'] == '1';

const _extractor = ExtractorPdfrx();

/// El texto de un documento: solo para comparar en las pruebas.
String _todo(DocumentoDeTexto d) =>
    d.lineas.map((l) => l.texto).join('\n');

Future<DocumentoDeTexto> _leer(Uint8List bytes) => _extractor.extraer(bytes);

Future<ErrorLecturaPdf> _falla(Uint8List bytes) async {
  try {
    await _leer(bytes);
  } on ErrorLecturaPdf catch (e) {
    return e;
  }
  fail('Debía fallar y no falló.');
}

void main() {
  setUpAll(() {
    if (_omitir) {
      // ignore: avoid_print
      print(
        'AVISO: GRAVITY_OMITIR_PDFIUM=1: las pruebas de PDFium se OMITEN. '
        'Esto NO comprueba la librería.',
      );
    }
  });

  group('Prueba de piso: la librería entrega texto con posición', () {
    for (final comprimido in [false, true]) {
      test('fragmentos con x, y y ancho '
          '(${comprimido ? 'flujos comprimidos' : 'sin comprimir'})', () async {
        final pdf = generarPdf([
          PaginaDePrueba([
            const TextoColocado('Total a pagar', 40, 100),
            const TextoColocado('8,980.00', 400, 100),
            const TextoColocado('Fecha de corte', 40, 140),
            const TextoColocado('14-ENE-2027', 40, 156),
            const TextoColocado('Límite de crédito', 40, 200),
            const TextoColocado('Español: acentos ñ', 300, 200),
          ]),
        ], comprimido: comprimido);
        final doc = await _leer(pdf);

        expect(doc.paginas, hasLength(1));
        final frag = {
          for (final l in doc.lineas)
            for (final f in l.fragmentos) f.texto: (f, l),
        };
        // Cada texto es su propio fragmento (hay huecos de columna).
        for (final t in [
          'Total a pagar',
          '8,980.00',
          'Fecha de corte',
          '14-ENE-2027',
          'Límite de crédito',
        ]) {
          expect(frag.containsKey(t), isTrue, reason: 'falta un fragmento');
        }
        final etiqueta = frag['Total a pagar']!.$1;
        final valor = frag['8,980.00']!.$1;
        // La x de cada uno es la que se pidió (± 2 pt).
        expect(etiqueta.x, closeTo(40, 2));
        expect(valor.x, closeTo(400, 2));
        // y crece hacia ABAJO: el de 156 queda debajo del de 140.
        expect(
          frag['14-ENE-2027']!.$1.y,
          greaterThan(frag['Fecha de corte']!.$1.y),
        );
        // Mismo renglón: etiqueta y valor caen en la misma línea del dominio.
        expect(frag['Total a pagar']!.$2.indice, frag['8,980.00']!.$2.indice);
        // Cada fragmento tiene ancho propio (de la librería, no estimado).
        expect(etiqueta.ancho, greaterThan(30));
        expect(etiqueta.ancho, lessThan(120));
        // y está cerca de lo pedido (centro del renglón, no la línea base).
        expect(etiqueta.y, closeTo(100, 8));
        // Los acentos y la eñe llegan bien.
        expect(_todo(doc), contains('Español: acentos ñ'));
      }, skip: _omitir ? 'GRAVITY_OMITIR_PDFIUM' : false);
    }

    test(
      'EL ESTADO FICTICIO COMPLETO se lee de punta a punta con la librería '
      '(EC3, EC4, EC11) y puede guardarse',
      () async {
        for (final barajar in [false, true]) {
          final doc = await _leer(pdfDelFicticio(barajar: barajar));
          final a = RegistroDeLectores.predeterminado().analizar(doc);
          expect(a.error, isNull, reason: 'error: ${a.error?.codigoCompleto}');
          expect(
            a.bloqueos,
            isEmpty,
            reason: '${a.bloqueos.map((b) => b.codigoCompleto)}',
          );
          expect(a.puedeGuardar, isTrue);
          final e = a.estado!;
          expect(e.plantilla, 'banco_ejemplo/tarjeta@1');
          expect(e.terminacion, '0000');
          expect(e.fechaCorte, Fecha(2027, 1, 14));
          expect(e.fechaLimitePago, Fecha(2027, 2, 3));
          expect(e.totalAPagar, 898000);
          expect(e.pagoMinimo, 45000);
          expect(e.saldoTotal, 898000);
          expect(e.limiteCredito, 3000000);
          expect(e.limiteDisponible, 1442000);
          expect(e.catPb, 7840);
          expect(e.tasaOrdinariaPb, 5200);
        }
      },
      skip: _omitir ? 'GRAVITY_OMITIR_PDFIUM' : false,
    );

    test('un PDF sin texto (solo un rectángulo) no trae texto: «imagen»',
        () async {
      final pdf = generarPdf(const [PaginaDePrueba([])], sinTexto: true);
      final doc = await _leer(pdf);
      expect(doc.parecePdfImagen, isTrue);
      final a = RegistroDeLectores.predeterminado().analizar(doc);
      expect(a.error?.codigo, CodigosEstadoCuenta.sinTexto);
    }, skip: _omitir ? 'GRAVITY_OMITIR_PDFIUM' : false);
  });

  group('Entrada hostil con la librería (EC16, EC17, EC19)', () {
    final base = generarPdf([
      PaginaDePrueba(const [TextoColocado('Total a pagar', 40, 100)]),
    ]);

    test('truncado: error corto', () async {
      final e = await _falla(truncado(base));
      expect(e.codigo, anyOf(CodigosPdf.danado, CodigosPdf.noSePudoAbrir));
    }, skip: _omitir ? 'GRAVITY_OMITIR_PDFIUM' : false);

    test('con contraseña: se rechaza sin pedirla (EC19)', () async {
      final e = await _falla(
        generarPdf([
          PaginaDePrueba(const [TextoColocado('Total a pagar', 40, 100)]),
        ], contrasena: 'secreto-inventado'),
      );
      expect(e.codigo, CodigosPdf.conContrasena);
      expect(e.mensaje, isNot(contains('secreto')));
    }, skip: _omitir ? 'GRAVITY_OMITIR_PDFIUM' : false);

    test('cifrado con clave vacía: se rechaza (decisión del encargo)',
        () async {
      final pdf = generarPdf([
        PaginaDePrueba(const [TextoColocado('Total a pagar', 40, 100)]),
      ], contrasena: '');
      final e = await _falla(pdf);
      expect(e.codigo, CodigosPdf.cifrado);
      // Con la constante cambiada sí lo lee (para el caso de que el real así
      // venga).
      final doc = await const ExtractorPdfrx(
        configuracion: ConfiguracionDelExtractor(
          aceptarCifradoConClaveVacia: true,
        ),
      ).extraer(pdf);
      expect(_todo(doc), contains('Total a pagar'));
    }, skip: _omitir ? 'GRAVITY_OMITIR_PDFIUM' : false);

    test('elementos activos: se rechazan antes de abrir la librería',
        () async {
      for (final p in [
        generarPdf(const [PaginaDePrueba([])], conJavaScript: true),
        generarPdf(const [PaginaDePrueba([])], conLanzar: true),
      ]) {
        expect((await _falla(p)).codigo, CodigosPdf.conElementosActivos);
      }
      // Un archivo adjunto no ejecuta nada: tiene su propio código.
      expect(
        (await _falla(
          generarPdf(const [PaginaDePrueba([])], conArchivoIncrustado: true),
        )).codigo,
        CodigosPdf.conArchivoAdjunto,
      );
    }, skip: _omitir ? 'GRAVITY_OMITIR_PDFIUM' : false);

    test('31 páginas: demasiadas (antes de extraer)', () async {
      final pdf = generarPdf([
        for (var i = 0; i < 31; i++)
          PaginaDePrueba([TextoColocado('Pagina $i', 40, 100)]),
      ]);
      await expectLater(
        _leer(pdf),
        throwsA(
          isA<ErrorEstadoCuenta>().having(
            (e) => e.codigo,
            'codigo',
            CodigosEstadoCuenta.demasiadasPaginas,
          ),
        ),
      );
    }, skip: _omitir ? 'GRAVITY_OMITIR_PDFIUM' : false);

    test('30 páginas: caben', () async {
      final pdf = generarPdf([
        for (var i = 0; i < 30; i++)
          PaginaDePrueba([TextoColocado('Pagina $i', 40, 100)]),
      ]);
      final doc = await _leer(pdf);
      expect(doc.paginas, hasLength(30));
    }, skip: _omitir ? 'GRAVITY_OMITIR_PDFIUM' : false);

    test('árbol de páginas circular: termina pronto y sin colgarse', () async {
      final pdf = generarPdf([
        PaginaDePrueba(const [TextoColocado('Total a pagar', 40, 100)]),
      ], arbolCircular: true);
      final reloj = Stopwatch()..start();
      try {
        await _leer(pdf);
      } on ErrorLecturaPdf {
        // Rechazarlo es válido.
      } on ErrorEstadoCuenta {
        // También.
      }
      expect(reloj.elapsed, lessThan(TopesDePdf.tiempoDeExtraccion));
    }, skip: _omitir ? 'GRAVITY_OMITIR_PDFIUM' : false);

    test('«bomba» de descompresión (32 MiB de espacios en pocos KB): no se '
        'cuelga ni revienta la memoria', () async {
      final pdf = generarPdf([
        PaginaDePrueba(const [TextoColocado('Total a pagar', 40, 100)]),
      ], bombaDeMegas: 32);
      expect(pdf.length, lessThan(TopesDePdf.bytes), reason: 'es pequeña');
      final reloj = Stopwatch()..start();
      try {
        final doc = await _leer(pdf);
        // Si la lee, el texto sigue acotado por los topes del dominio.
        expect(doc.totalCaracteres, lessThan(TopesDeTexto.caracteresTotales));
      } on ErrorLecturaPdf {
        // Rechazarla es válido.
      } on ErrorEstadoCuenta {
        // También.
      }
      expect(reloj.elapsed, lessThan(TopesDePdf.tiempoDeExtraccion));
    }, skip: _omitir ? 'GRAVITY_OMITIR_PDFIUM' : false);

    test('páginas giradas: se rechazan con un mensaje claro', () async {
      final e = await _falla(
        generarPdf([
          PaginaDePrueba(const [TextoColocado('Total a pagar', 40, 100)], giro: 90),
        ]),
      );
      expect(e.codigo, CodigosPdf.paginasGiradas);
    }, skip: _omitir ? 'GRAVITY_OMITIR_PDFIUM' : false);

    test('cancelar desde la pantalla corta la lectura', () async {
      final cancelacion = Cancelacion()..cancelar();
      await expectLater(
        _extractor.extraer(base, cancelacion: cancelacion),
        throwsA(
          isA<ErrorLecturaPdf>().having((e) => e.fueCancelado, 'cancelado', true),
        ),
      );
    }, skip: _omitir ? 'GRAVITY_OMITIR_PDFIUM' : false);

    test('tiempo máximo: pasado el tiempo se corta con un código corto',
        () async {
      final lento = const ExtractorPdfrx(
        configuracion: ConfiguracionDelExtractor(
          tiempoMaximo: Duration(microseconds: 1),
        ),
      );
      await expectLater(
        lento.extraer(base),
        throwsA(
          isA<ErrorLecturaPdf>().having(
            (e) => e.codigo,
            'codigo',
            CodigosPdf.demasiadoTiempo,
          ),
        ),
      );
    }, skip: _omitir ? 'GRAVITY_OMITIR_PDFIUM' : false);
  });

  group('Nada se escribe a disco (R4, EC14)', () {
    test('leer un PDF no deja archivos nuevos en el directorio temporal',
        () async {
      final temporal = Directory.systemTemp;
      // Solo lo que huele a PDF o a la librería: otros procesos (otras pruebas)
      // escriben en el mismo directorio temporal.
      Set<String> listar() => {
        for (final e in temporal.listSync(followLinks: false))
          if (RegExp(r'pdf|%PDF|pdfrx|memoria', caseSensitive: false)
              .hasMatch(e.path.split(Platform.pathSeparator).last))
            e.path,
      };
      // Se inicializa la librería una vez (puede crear lo suyo al arrancar).
      await _leer(pdfDelFicticio());
      final antes = listar();
      for (final comprimido in [false, true]) {
        await _leer(pdfDelFicticio(comprimido: comprimido));
      }
      final despues = listar();
      expect(despues.difference(antes), isEmpty);
      // Ni en el directorio de trabajo.
      final aqui = Directory.current
          .listSync(followLinks: false)
          .where((e) => e.path.toLowerCase().endsWith('.pdf'));
      expect(aqui, isEmpty);
    }, skip: _omitir ? 'GRAVITY_OMITIR_PDFIUM' : false);
  });
}
