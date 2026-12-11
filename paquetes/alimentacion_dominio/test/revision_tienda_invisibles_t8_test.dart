// Revisión de calidad · tienda de la lista de compras: invisibles que la
// migración 20261178 y su espejo en el dominio todavía dejan pasar
// (docs/revisiones/fase-8-traspasos-cola-ci.md, hallazgo A-B3).
//
// La etiqueta `hallazgo` marca pruebas que fallan A PROPÓSITO (se excluyen del
// CI). Correr: dart test -t hallazgo test/revision_tienda_invisibles_t8_test.dart
import 'package:alimentacion_dominio/alimentacion_dominio.dart';
import 'package:test/test.dart';

void main() {
  test('control: los invisibles que 20261178 ya cubre se rechazan', () {
    for (final c in ['­', 'ᅟ', '᠎', '⁦', 'ㅤ', '️', '​']) {
      expect(() => validarComercio('Tienda$c'), throwsA(isA<ErrorPresupuestoSimple>()),
          reason: 'U+${c.codeUnitAt(0).toRadixString(16)}');
    }
  });

  test(
    'HALLAZGO A-B3 una tienda hecha solo de invisibles (braille en blanco, '
    'marca de letra árabe, selectores de variación, caracteres de etiqueta) '
    'no debe ser válida',
    () {
      const invisibles = {
        'U+2800 braille en blanco': '⠀',
        'U+061C marca de letra árabe': '؜',
        'U+034F unión de grafemas': '͏',
        'U+180B selector mongol': '᠋',
        'U+206A formato obsoleto': '⁪',
        'U+FE0E selector de variación 15': '︎',
        'U+E0041 carácter de etiqueta': '\u{E0041}',
        'U+FFF9 ancla interlineal': '￹',
      };
      final aceptadas = [
        for (final e in invisibles.entries)
          if (_acepta(e.value)) e.key,
      ];
      expect(aceptadas, isEmpty, reason: 'se aceptó como tienda: $aceptadas');
    },
    tags: 'hallazgo',
  );
}

bool _acepta(String texto) {
  try {
    final r = validarComercio(texto);
    return r != null && r.isNotEmpty;
  } on ErrorPresupuestoSimple {
    return false;
  }
}
