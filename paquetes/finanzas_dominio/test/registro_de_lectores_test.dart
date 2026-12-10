import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

import 'ayuda_estado_cuenta.dart';

ErrorEstadoCuenta? errorDe(RegistroDeLectores r, DocumentoDeTexto doc) =>
    r.analizar(doc).error;

void main() {
  final r1 = RegistroDeLectores.predeterminado();

  group('Detector de plantilla (R7, R8, EC9)', () {
    test('el ficticio se reconoce como banco_ejemplo/tarjeta@1', () {
      final doc = armarEstadoFicticio();
      expect(r1.detectar(doc).id, 'banco_ejemplo/tarjeta@1');
      expect(lectorBancoEjemploTarjeta1.reconoce(doc), isTrue);
      expect(lectorBancoEjemploTarjeta1.emisor, 'banco_ejemplo');
      expect(lectorBancoEjemploTarjeta1.version, 1);
    });

    for (final ancla in ['a_emisor', 'a_producto', 'h_b1', 'h_b2', 'h_b5']) {
      test('una frase ancla obligatoria renombrada: $ancla', () {
        final doc = armarEstadoFicticio(
          renombres: {ancla: 'Texto cambiado del banco'},
        );
        expect(lectorBancoEjemploTarjeta1.reconoce(doc), isFalse);
        expect(
          errorDe(r1, doc),
          const ErrorEstadoCuenta('plantilla_no_reconocida'),
        );
        expect(() => r1.detectar(doc), throwsA(isA<ErrorEstadoCuenta>()));
        expect(
          () => lectorBancoEjemploTarjeta1.leer(doc),
          throwsA(const ErrorEstadoCuenta('plantilla_no_reconocida')),
        );
      });

      test('una frase ancla obligatoria ausente: $ancla', () {
        final doc = armarEstadoFicticio(sinFila: {ancla});
        expect(errorDe(r1, doc)?.codigo, 'plantilla_no_reconocida');
      });
    }

    test('falta una sola frase: no se reconoce aunque todo lo demás esté', () {
      final analisis = r1.analizar(
        armarEstadoFicticio(renombres: {'h_b5': 'Datos generales'}),
      );
      expect(analisis.estado, isNull);
      expect(analisis.puedeGuardar, isFalse);
      expect(
        analisis.error!.mensaje,
        'No reconozco este formato de estado de cuenta.',
      );
    });

    test('los encabezados opcionales (B3, B4) pueden faltar', () {
      final doc = armarEstadoFicticio(
        renombres: {'h_b3': 'Otra cosa', 'h_b4': 'Otra más'},
      );
      expect(r1.analizar(doc).puedeGuardar, isTrue);
    });

    test('un PDF de otro banco con texto de sobra no se reconoce', () {
      final doc = DocumentoDeTexto.desdeFragmentos([
        [
          for (var i = 0; i < 20; i++)
            FragmentoDeTexto(
              'Banco Otro, resumen del mes número $i con texto de relleno',
              x: 40,
              y: 20.0 * i,
            ),
        ],
      ]);
      expect(doc.parecePdfImagen, isFalse);
      expect(errorDe(r1, doc)?.codigo, 'plantilla_no_reconocida');
    });

    test(
      'sin lectores registrados nada se reconoce: no hay lector genérico',
      () {
        final vacio = RegistroDeLectores([]);
        expect(
          errorDe(vacio, armarEstadoFicticio())?.codigo,
          'plantilla_no_reconocida',
        );
      },
    );

    test('dos lectores que reconocen el mismo PDF: no se adivina', () {
      const copia = FichaDePlantilla(
        emisor: 'banco_ejemplo',
        producto: 'tarjeta',
        version: 9,
        anclas: [FraseAncla('emisor', 'Banco Ejemplo')],
        bloques: [
          EncabezadoDeBloque('b1', 'Resumen de pago y línea de crédito'),
        ],
        campos: [],
        etiquetasDeCuenta: [],
      );
      final ambiguo = RegistroDeLectores([
        lectorBancoEjemploTarjeta1,
        const LectorPorFicha(copia),
      ]);
      final doc = armarEstadoFicticio();
      expect(ambiguo.lectores.where((l) => l.reconoce(doc)), hasLength(2));
      expect(errorDe(ambiguo, doc)?.codigo, 'plantilla_no_reconocida');
    });

    test('el orden de los lectores no cambia el resultado', () {
      final a = RegistroDeLectores([
        lectorBancoEjemploTarjeta1,
        lectorBancoEjemploTarjeta2(),
      ]);
      final b = RegistroDeLectores([
        lectorBancoEjemploTarjeta2(),
        lectorBancoEjemploTarjeta1,
      ]);
      final doc = armarEstadoFicticio();
      expect(a.detectar(doc).id, b.detectar(doc).id);
    });

    test('un registro no admite dos lectores con el mismo id', () {
      expect(
        () => RegistroDeLectores([
          lectorBancoEjemploTarjeta1,
          lectorBancoEjemploTarjeta1,
        ]),
        throwsArgumentError,
      );
    });

    test('porId', () {
      expect(r1.porId('banco_ejemplo/tarjeta@1'), isNotNull);
      expect(r1.porId('banco_ejemplo/tarjeta@2'), isNull);
    });
  });

  group('Versionado: @1 y @2 conviven (R7, EC10)', () {
    final ambos = RegistroDeLectores([
      lectorBancoEjemploTarjeta1,
      lectorBancoEjemploTarjeta2(),
    ]);
    final docUno = armarEstadoFicticio();
    final docDos = armarEstadoFicticio(
      renombres: {'a_producto': frase2DeProducto},
    );

    test('cada PDF se lee con su plantilla y el registro la guarda', () {
      final uno = ambos.analizar(docUno);
      expect(uno.puedeGuardar, isTrue);
      expect(uno.estado!.plantilla, 'banco_ejemplo/tarjeta@1');
      expect(uno.reporte.plantilla, 'banco_ejemplo/tarjeta@1');

      final dos = ambos.analizar(docDos);
      expect(dos.puedeGuardar, isTrue);
      expect(dos.estado!.plantilla, 'banco_ejemplo/tarjeta@2');
    });

    test('agregar @2 no rompe la lectura de los estados de @1', () {
      final soloUno = r1.analizar(docUno).estado!;
      final conDos = ambos.analizar(docUno).estado!;
      expect(conDos.toMapa(), soloUno.toMapa());
      expect(conDos.plantilla, soloUno.plantilla);
    });

    test('un registro que solo conoce @1 no lee el formato de @2', () {
      expect(errorDe(r1, docDos)?.codigo, 'plantilla_no_reconocida');
    });
  });

  group('Sin texto (EC20, sección 8.3)', () {
    test('un PDF con menos de 200 caracteres es una imagen, no se adivina', () {
      final doc = DocumentoDeTexto.desdeFragmentos([
        [FragmentoDeTexto('Banco Ejemplo', x: 40, y: 40)],
      ]);
      final a = r1.analizar(doc);
      expect(a.error, const ErrorEstadoCuenta('sin_texto'));
      expect(a.error!.mensaje, 'Este PDF parece una imagen, no trae texto.');
      expect(a.estado, isNull);
      expect(a.puedeGuardar, isFalse);
    });

    test('un PDF vacío también', () {
      final doc = DocumentoDeTexto.desdeFragmentos([[]]);
      expect(errorDe(r1, doc)?.codigo, 'sin_texto');
    });
  });

  group('Análisis completo', () {
    test('el ficticio: sin error, sin bloqueos, con la evidencia de MSI', () {
      final a = r1.analizar(armarEstadoFicticio());
      expect(a.error, isNull);
      expect(a.bloqueos, isEmpty);
      expect(a.puedeGuardar, isTrue);
      expect(a.cuadres!.cumpleTodos, isTrue);
      expect(a.validaciones, isEmpty);
      expect(a.advertencias, [AdvertenciaEstadoCuenta.msiOcupanLimite]);
    });

    test(
      'analizar es puro: el mismo documento da lo mismo y no cambia nada',
      () {
        final doc = armarEstadoFicticio();
        final a = r1.analizar(doc);
        final b = r1.analizar(doc);
        expect(a.estado!.toMapa(), b.estado!.toMapa());
        expect(a.reporte.aTexto(), b.reporte.aTexto());
      },
    );

    test('un PDF raro no lanza: el error sale en el análisis', () {
      expect(
        () => r1.analizar(
          armarEstadoFicticio(cuentaPaginaDos: '4321 8765 1098 7777'),
        ),
        returnsNormally,
      );
    });

    test('los errores tienen mensaje fijo en español y código corto (R6)', () {
      for (final codigo in [
        CodigosEstadoCuenta.plantillaNoReconocida,
        CodigosEstadoCuenta.sinTexto,
        CodigosEstadoCuenta.noCuadra,
        CodigosEstadoCuenta.cuadreNoEvaluable,
        CodigosEstadoCuenta.formaInvalida,
        CodigosEstadoCuenta.campoNoEncontrado,
        CodigosEstadoCuenta.importeInvalido,
        CodigosEstadoCuenta.fechaInvalida,
        CodigosEstadoCuenta.fechaFueraDePeriodo,
        CodigosEstadoCuenta.porcentajeInvalido,
        CodigosEstadoCuenta.valorInvalido,
        CodigosEstadoCuenta.variasCuentas,
        CodigosEstadoCuenta.monedaNoAdmitida,
        CodigosEstadoCuenta.demasiadasPaginas,
        CodigosEstadoCuenta.textoDemasiadoGrande,
        CodigosEstadoCuenta.textoInvalido,
      ]) {
        final e = ErrorEstadoCuenta(codigo, 'C2');
        expect(
          e.mensaje,
          isNot('No pude leer este estado de cuenta.'),
          reason: codigo,
        );
        expect(e.mensaje, isNot(matches(RegExp(r'\d'))));
        expect(e.codigoCompleto, '$codigo:C2');
        expect(e.toString(), 'ErrorEstadoCuenta($codigo:C2)');
      }
      expect(
        const ErrorEstadoCuenta('otro').mensaje,
        'No pude leer este estado de cuenta.',
      );
    });
  });
}
