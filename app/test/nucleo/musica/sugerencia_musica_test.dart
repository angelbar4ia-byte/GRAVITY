// CA-M-05 y CA-M-06: la sugerencia por actividad es una función pura y
// determinista: la lista de menor `orden` entre las que INCLUYEN la actividad,
// el empate lo decide el nombre; sin lista de esa actividad no hay sugerida y
// nunca se cae en otra; el resultado no depende del orden de entrada ni de nada
// más. Y el orden por actividad (siguiente, poner primero, topes).
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/nucleo/musica/actividades_musica.dart';
import 'package:gravity/nucleo/musica/contrato_musica.dart';
import 'package:gravity/nucleo/musica/sugerencia_musica.dart';

import 'ayuda_musica.dart' show spotify;

ListaDeMusica l(
  String id,
  String nombre,
  List<ActividadDeMusica> actividades, {
  int orden = 1,
}) => ListaDeMusica(
  id: id,
  nombre: nombre,
  actividades: actividades,
  enlace: spotify,
  orden: orden,
);

const cocinar = ActividadDeMusica.cocinar;
const leer = ActividadDeMusica.leer;
const bici = ActividadDeMusica.bicicleta;

void main() {
  group('la lista sugerida (4.3)', () {
    test('con una sola lista de la actividad, esa', () {
      final a = l('a', 'Cocina', [cocinar]);
      expect(listaSugeridaPara([a], cocinar), a);
    });

    test('gana la de menor orden', () {
      final a = l('a', 'Zeta', [cocinar], orden: 1);
      final b = l('b', 'Alfa', [cocinar], orden: 2);
      expect(listaSugeridaPara([b, a], cocinar), a);
      expect(listaSugeridaPara([a, b], cocinar), a);
    });

    test('el empate de orden lo decide el nombre, sin mayúsculas', () {
      final a = l('a', 'zeta', [cocinar], orden: 3);
      final b = l('b', 'Alfa', [cocinar], orden: 3);
      final c = l('c', 'beta', [cocinar], orden: 3);
      expect(listaSugeridaPara([a, b, c], cocinar), b);
      expect(listaSugeridaPara([c, a, b], cocinar), b);
    });

    test('si aún empatan, el id: nunca depende del orden de llegada', () {
      final a = l('2', 'Igual', [cocinar]);
      final b = l('1', 'Igual', [cocinar]);
      expect(listaSugeridaPara([a, b], cocinar)!.id, '1');
      expect(listaSugeridaPara([b, a], cocinar)!.id, '1');
    });

    test('una lista con varias actividades sirve a cada una', () {
      final tranquila = l('t', 'Tranquila', [cocinar, leer], orden: 2);
      final soloLeer = l('s', 'Solo leer', [leer], orden: 1);
      expect(listaSugeridaPara([tranquila, soloLeer], cocinar), tranquila);
      expect(listaSugeridaPara([tranquila, soloLeer], leer), soloLeer);
    });

    test('la actividad principal NO es la única que cuenta: la secundaria también', () {
      final x = l('x', 'Mezcla', [bici, cocinar], orden: 5);
      expect(listaSugeridaPara([x], cocinar), x);
      expect(listaSugeridaPara([x], bici), x);
    });

    test('caso malo: sin lista de esa actividad no hay sugerida y NO cae en otra', () {
      final soloBici = l('b', 'Pedalear', [bici], orden: 1);
      final soloLeer = l('l', 'Leer', [leer], orden: 1);
      expect(listaSugeridaPara([soloBici, soloLeer], cocinar), isNull);
      expect(listaSugeridaPara(const [], cocinar), isNull);
      // Ni una de «otra» (personalizadas) sirve para cocinar.
      expect(
        listaSugeridaPara([l('o', 'Otra', [ActividadDeMusica.otra])], cocinar),
        isNull,
      );
    });

    test('caso malo: el resultado no cambia con las listas de otra actividad', () {
      final propia = l('p', 'Cocina', [cocinar], orden: 9);
      final ruido = [
        for (var i = 0; i < 12; i++)
          l('r$i', 'Ruido $i', [bici], orden: 1),
      ];
      expect(listaSugeridaPara([propia, ...ruido], cocinar), propia);
      expect(listaSugeridaPara([...ruido, propia], cocinar), propia);
    });

    test('es pura: mismas entradas, misma salida, y no modifica la entrada', () {
      final entrada = [
        l('a', 'B', [cocinar], orden: 2),
        l('b', 'A', [cocinar], orden: 2),
      ];
      final copia = List.of(entrada);
      final r1 = listaSugeridaPara(entrada, cocinar);
      final r2 = listaSugeridaPara(entrada, cocinar);
      expect(r1, r2);
      expect(entrada, copia);
    });
  });

  group('ordenar y agrupar', () {
    test('ordena por orden, nombre y id sin tocar la original', () {
      final a = l('3', 'b', [cocinar], orden: 1);
      final b = l('2', 'A', [cocinar], orden: 1);
      final c = l('1', 'z', [cocinar], orden: 0 + 2);
      final original = [c, a, b];
      expect(ordenarListasDeMusica(original), [b, a, c]);
      expect(original, [c, a, b]);
    });

    test('agrupa por actividad: la lista de varias aparece en cada grupo', () {
      final t = l('t', 'Tranquila', [cocinar, leer], orden: 1);
      final p = l('p', 'Pedalear', [bici], orden: 1);
      final g = agruparListasPorActividad([t, p]);
      expect(g.keys.toList(), [bici, cocinar, leer]); // orden del enum
      expect(g[cocinar], [t]);
      expect(g[leer], [t]);
      expect(g[bici], [p]);
      expect(g.containsKey(ActividadDeMusica.trabajar), isFalse);
    });
  });

  group('orden por actividad (4.4)', () {
    test('la siguiente lista toma el siguiente número DE SU actividad', () {
      final listas = [
        l('a', 'A', [cocinar], orden: 1),
        l('b', 'B', [cocinar], orden: 2),
        l('c', 'C', [bici], orden: 7),
      ];
      expect(siguienteOrdenDeMusica(listas, cocinar), 3);
      expect(siguienteOrdenDeMusica(listas, bici), 8);
      expect(siguienteOrdenDeMusica(listas, leer), 1);
    });

    test('caso malo: dos actividades distintas pueden tener el mismo orden', () {
      final listas = [l('a', 'A', [cocinar], orden: 1)];
      expect(siguienteOrdenDeMusica(listas, leer), 1);
    });

    test('la lista 21 de una actividad se rechaza con su mensaje', () {
      final veinte = [
        for (var i = 1; i <= 20; i++) l('id$i', 'L$i', [cocinar], orden: i),
      ];
      expect(
        () => siguienteOrdenDeMusica(veinte, cocinar),
        throwsA(
          isA<MusicaActividadLlena>().having(
            (e) => e.mensaje,
            'mensaje',
            'Ya tienes 20 listas para esto; quita una.',
          ),
        ),
      );
      // Otra actividad sigue libre.
      expect(siguienteOrdenDeMusica(veinte, leer), 1);
    });

    test('una lista nueva de varias actividades queda al final en cada una', () {
      final listas = [
        l('a', 'A', [cocinar], orden: 1),
        l('b', 'B', [leer], orden: 1),
        l('c', 'C', [leer], orden: 2),
      ];
      expect(siguienteOrdenParaActividades(listas, [cocinar, leer]), 3);
      expect(siguienteOrdenParaActividades(listas, [leer, cocinar]), 3);
      expect(siguienteOrdenParaActividades(listas, [cocinar]), 2);
      expect(siguienteOrdenParaActividades(listas, [bici]), 1);
      // La lista nueva no desplaza a la primera de ninguna de sus actividades.
      final nueva = l('n', 'Aaa', [cocinar, leer], orden: 3);
      expect(listaSugeridaPara([...listas, nueva], cocinar)!.id, 'a');
      expect(listaSugeridaPara([...listas, nueva], leer)!.id, 'b');
    });

    test('caso malo: si alguna de sus actividades ya tiene 20 listas, se rechaza', () {
      final veinte = [
        for (var i = 1; i <= 20; i++) l('id$i', 'L$i', [cocinar], orden: i),
      ];
      expect(
        () => siguienteOrdenParaActividades(veinte, [leer, cocinar]),
        throwsA(isA<MusicaActividadLlena>()),
      );
    });

    test('con huecos, el orden no pasa de 20', () {
      final listas = [l('a', 'A', [cocinar], orden: 20)];
      expect(siguienteOrdenDeMusica(listas, cocinar), 20);
    });

    test('poner primero: la elegida es 1 y las demás se recorren sin repetir', () {
      final a = l('a', 'A', [cocinar], orden: 1);
      final b = l('b', 'B', [cocinar], orden: 2);
      final c = l('c', 'C', [cocinar], orden: 3);
      expect(ordenesAlPonerPrimero([a, b, c], 'c', cocinar), {
        'c': 1,
        'a': 2,
        'b': 3,
      });
      // Si ya está primero y todo en su sitio, no cambia nada.
      expect(ordenesAlPonerPrimero([a, b, c], 'a', cocinar), isEmpty);
    });

    test('poner primero con empates los deshace (nunca dos con el mismo orden)', () {
      final a = l('a', 'A', [cocinar], orden: 1);
      final b = l('b', 'B', [cocinar], orden: 1);
      final cambios = ordenesAlPonerPrimero([a, b], 'b', cocinar);
      expect(cambios, {'a': 2});
    });

    test('poner primero no toca listas de otra actividad', () {
      final a = l('a', 'A', [cocinar], orden: 1);
      final b = l('b', 'B', [cocinar], orden: 2);
      final x = l('x', 'X', [bici], orden: 1);
      expect(ordenesAlPonerPrimero([a, b, x], 'b', cocinar).keys, {'a', 'b'});
    });

    test('caso malo: una lista que no sirve a la actividad no cambia nada', () {
      final a = l('a', 'A', [cocinar], orden: 1);
      expect(ordenesAlPonerPrimero([a], 'a', leer), isEmpty);
      expect(ordenesAlPonerPrimero([a], 'no-existe', cocinar), isEmpty);
    });
  });
}
