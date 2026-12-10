import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

FragmentoDeTexto f(String t, double x, double y) =>
    FragmentoDeTexto(t, x: x, y: y);

void main() {
  group('DocumentoDeTexto: líneas por geometría', () {
    test('agrupa por altura con tolerancia y ordena por x', () {
      final doc = DocumentoDeTexto.desdeFragmentos([
        [
          f('derecha', 300, 100.4),
          f('abajo', 40, 130),
          f('izquierda', 40, 100),
          f('centro', 150, 98.9),
        ],
      ]);
      expect(doc.paginas, hasLength(1));
      expect(doc.lineas, hasLength(2));
      expect(doc.lineas[0].fragmentos.map((x) => x.texto), [
        'izquierda',
        'centro',
        'derecha',
      ]);
      expect(doc.lineas[0].texto, 'izquierda centro derecha');
      expect(doc.lineas[1].texto, 'abajo');
      expect(doc.lineas[0].indice, 0);
      expect(doc.lineas[1].indice, 1);
    });

    test('el orden de lectura de entrada no cambia el resultado', () {
      final base = [
        f('A', 10, 10),
        f('B', 60, 10),
        f('C', 10, 40),
        f('D', 60, 40.5),
        f('E', 10, 70),
      ];
      final normal = DocumentoDeTexto.desdeFragmentos([base]);
      final reves = DocumentoDeTexto.desdeFragmentos([base.reversed.toList()]);
      expect(
        reves.lineas.map((l) => l.texto).toList(),
        normal.lineas.map((l) => l.texto).toList(),
      );
      expect(normal.lineas.map((l) => l.texto), ['A B', 'C D', 'E']);
    });

    test('descarta fragmentos en blanco y separa las páginas', () {
      final doc = DocumentoDeTexto.desdeFragmentos([
        [f('uno', 0, 0), f('   ', 50, 0), f(' ', 90, 0)],
        [f('dos', 0, 0)],
      ]);
      expect(doc.paginas, hasLength(2));
      expect(doc.paginas[0].lineas.single.fragmentos, hasLength(1));
      expect(doc.lineas.map((l) => l.pagina), [0, 1]);
      expect(doc.totalCaracteres, 6);
    });

    test('una página sin texto no rompe', () {
      final doc = DocumentoDeTexto.desdeFragmentos([[], []]);
      expect(doc.lineas, isEmpty);
      expect(doc.parecePdfImagen, isTrue);
    });
  });

  group('DocumentoDeTexto: topes (sección 5)', () {
    ErrorEstadoCuenta? error(List<List<FragmentoDeTexto>> paginas) {
      try {
        DocumentoDeTexto.desdeFragmentos(paginas);
        return null;
      } on ErrorEstadoCuenta catch (e) {
        return e;
      }
    }

    test('más de 30 páginas', () {
      expect(
        error(List.generate(31, (_) => [f('x', 0, 0)]))?.codigo,
        CodigosEstadoCuenta.demasiadasPaginas,
      );
      expect(error(List.generate(30, (_) => [f('x', 0, 0)])), isNull);
    });

    test('fragmento de más de 1,000 caracteres', () {
      expect(
        error([
          [f('x' * 1001, 0, 0)],
        ])?.codigo,
        CodigosEstadoCuenta.textoDemasiadoGrande,
      );
      expect(
        error([
          [f('x' * 1000, 0, 0)],
        ]),
        isNull,
      );
    });

    test('más de 20,000 fragmentos en una página', () {
      expect(
        error([
          List.generate(20001, (i) => f('x', 0, i * 10.0)),
        ])?.codigo,
        CodigosEstadoCuenta.textoDemasiadoGrande,
      );
    });

    test('más de 60,000 caracteres en una página', () {
      expect(
        error([
          List.generate(61, (i) => f('x' * 1000, 0, i * 10.0)),
        ])?.codigo,
        CodigosEstadoCuenta.textoDemasiadoGrande,
      );
    });

    test('más de 400,000 caracteres en total', () {
      // 8 páginas de 55,000 = 440,000 (cada página cumple su tope).
      final paginas = List.generate(
        8,
        (_) => List.generate(55, (i) => f('x' * 1000, 0, i * 10.0)),
      );
      expect(error(paginas)?.codigo, CodigosEstadoCuenta.textoDemasiadoGrande);
    });

    test('más de 6,000 líneas en total', () {
      final paginas = List.generate(
        4,
        (_) => List.generate(1501, (i) => f('x', 0, i * 10.0)),
      );
      expect(error(paginas)?.codigo, CodigosEstadoCuenta.textoDemasiadoGrande);
    });

    test('coordenadas que no son números finitos', () {
      expect(
        error([
          [f('x', double.nan, 0)],
        ])?.codigo,
        CodigosEstadoCuenta.textoInvalido,
      );
      expect(
        error([
          [f('x', 0, double.infinity)],
        ])?.codigo,
        CodigosEstadoCuenta.textoInvalido,
      );
    });

    test('menos de 200 caracteres parece una imagen', () {
      final poco = DocumentoDeTexto.desdeFragmentos([
        [f('x' * 199, 0, 0)],
      ]);
      final justo = DocumentoDeTexto.desdeFragmentos([
        [f('x' * 200, 0, 0)],
      ]);
      expect(poco.parecePdfImagen, isTrue);
      expect(justo.parecePdfImagen, isFalse);
    });

    test('toString no imprime texto', () {
      final doc = DocumentoDeTexto.desdeFragmentos([
        [f('secreto 123', 0, 0)],
      ]);
      expect(doc.toString(), isNot(contains('secreto')));
      expect(doc.lineas.single.toString(), isNot(contains('secreto')));
      expect(f('secreto', 0, 0).toString(), isNot(contains('secreto')));
    });
  });
}
