// Corrección del hallazgo A-B3: la tienda de la lista de compras rechaza los
// invisibles sin glifo y los nombres sin nada visible, con la misma lista que
// la migración 20261186 del servidor.
import 'package:alimentacion_dominio/alimentacion_dominio.dart';
import 'package:test/test.dart';

const _sinNada = 'Escribe el nombre de la tienda o déjalo sin indicar.';
const _invis = 'La tienda no lleva caracteres de control ni invisibles.';

void main() {
  const invisibles = {
    'U+2800 braille en blanco': '⠀',
    'U+061C marca de letra árabe': '؜',
    'U+034F unión de grafemas': '͏',
    'U+180B selector mongol': '᠋',
    'U+206A formato obsoleto': '⁪',
    'U+FE0E selector de variación 15': '︎',
    'U+E0041 carácter de etiqueta': '\u{E0041}',
    'U+FFF9 ancla interlineal': '￹',
    'U+00AD guion suave': '­',
    'U+115F relleno': 'ᅟ',
    'U+1160 relleno': 'ᅠ',
    'U+17B4': '឴',
    'U+3164': 'ㅤ',
    'U+FFA0': 'ﾠ',
    'U+1BCA0': '\u{1BCA0}',
    'U+1D173': '\u{1D173}',
    'U+E0001': '\u{E0001}',
    'U+E0100': '\u{E0100}',
    'U+200B': '​',
    'U+FEFF': '﻿',
  };

  test('una tienda hecha solo de un invisible se rechaza', () {
    for (final e in invisibles.entries) {
      expect(
        () => validarComercio(e.value),
        throwsA(isA<ErrorPresupuestoSimple>()),
        reason: e.key,
      );
    }
  });

  test('un invisible en cualquier posición se rechaza con su mensaje', () {
    for (final e in invisibles.entries) {
      for (final t in [
        'Tienda${e.value}',
        '${e.value}Tienda',
        'Ti${e.value}enda',
      ]) {
        expect(
          () => validarComercio(t),
          throwsA(
            isA<ErrorPresupuestoSimple>().having(
              (x) => x.mensaje,
              'mensaje',
              _invis,
            ),
          ),
          reason: e.key,
        );
      }
    }
  });

  test('sin nada visible: espacios y marcas solas dan el mensaje de vacío', () {
    for (final t in ['   ', ' ', '　 ', '́', '́̂', ' ⃐ ', '︠']) {
      expect(
        () => validarComercio(t),
        throwsA(
          isA<ErrorPresupuestoSimple>().having(
            (x) => x.mensaje,
            'mensaje',
            _sinNada,
          ),
        ),
        reason: t.runes.map((r) => r.toRadixString(16)).join(' '),
      );
    }
  });

  test('siguen siendo válidas las tiendas legítimas', () {
    expect(validarComercio('Bodega Aurrerá'), 'Bodega Aurrerá');
    expect(validarComercio('Mercado Ñandú'), 'Mercado Ñandú');
    expect(validarComercio('Café'), 'Café'); // marca tras letra
    expect(validarComercio('\u{1F6D2}'), '\u{1F6D2}'); // emoji sin selector
    expect(validarComercio('スーパー'), 'スーパー');
    expect(validarComercio('متجر'), 'متجر');
    expect(validarComercio('Магазин'), 'Магазин');
    expect(validarComercio('7'), '7');
    expect(
      validarComercio('Casa Ley'),
      'Casa Ley',
    ); // espacio duro entre letras
    expect(validarComercio('　Tienda　'), 'Tienda'); // se recorta
  });

  test('la clave de tienda ignora mayúsculas, acentos y marcas', () {
    expect(claveDeTienda('Café'), claveDeTienda('café'));
    expect(claveDeTienda('Bodega'), claveDeTienda('BODEGA '));
  });

  group('nombre del producto', () {
    ItemLista item(String n) => ItemLista(
      id: 'i1',
      nombre: n,
      cantidadMilesimas: 1000,
      agregadoPorId: 'p1',
      agregadoEn: DateTime.utc(2026, 12, 14),
    );

    test('sin nada visible da «Escribe el nombre del producto.»', () {
      for (final n in ['', ' ', '​', ' 　', '́', '⠀']) {
        expect(
          () => item(n),
          throwsA(
            isA<ErrorPresupuestoSimple>().having(
              (x) => x.mensaje,
              'mensaje',
              'Escribe el nombre del producto.',
            ),
          ),
          reason: n.runes.map((r) => r.toRadixString(16)).join(' '),
        );
      }
    });

    test('un invisible en medio no lo invalida (emoji con U+200D)', () {
      final n = '\u{1F468}‍\u{1F469}';
      expect(item(n).nombre, n);
    });

    test('un control sí se rechaza', () {
      expect(() => item('Le\u0007che'), throwsA(isA<ErrorPresupuestoSimple>()));
    });
  });
}
