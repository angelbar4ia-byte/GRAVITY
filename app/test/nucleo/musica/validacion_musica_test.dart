// Validación de una fila de `hab_musica_listas` antes de la cola: las mismas
// reglas que el servidor (23514 / 23502). Casos malos de CA-M-01, CA-M-02 y
// CA-M-13: actividades vacías, repetidas o de más; la principal contradice a la
// primera; enlaces de ruta, de otro host o con usuario; columnas de historial.
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/nucleo/musica/validacion_musica.dart';

Map<String, Object?> fila({
  Object? id = '9f1b2c34-5d6e-4f70-8a91-b2c3d4e5f607',
  Object? nombre = 'Cocina tranquila',
  Object? actividad = 'cocinar',
  Object? actividades = const ['cocinar'],
  Object? app = 'spotify',
  Object? enlace = 'https://open.spotify.com/playlist/abc123',
  Object? orden = 1,
  Object? modificadoEn = '2026-12-08T10:00:00.000Z',
}) => {
  'id': id,
  'nombre': nombre,
  'actividad': actividad,
  'actividades': actividades,
  'app': app,
  'enlace': enlace,
  'orden': orden,
  'modificado_en': modificadoEn,
};

void mala(Map<String, Object?> f, String campo, {String? motivo}) => expect(
  () => validarFilaMusica(f),
  throwsA(
    isA<FilaMusicaInvalida>()
        .having((e) => e.campo, 'campo', campo)
        .having((e) => e.motivo, 'motivo', motivo ?? anything),
  ),
);

void main() {
  test('una fila buena pasa; también con las diez actividades', () {
    validarFilaMusica(fila());
    final diez = [
      'cocinar',
      'bicicleta',
      'fuerza',
      'regenerativo',
      'traslado',
      'devocional',
      'leer',
      'trabajar',
      'descansar',
      'otra',
    ];
    validarFilaMusica(fila(actividades: diez));
  });

  group('actividades', () {
    test('vacías: 23514', () {
      mala(fila(actividades: <String>[]), 'actividades', motivo: 'vacia');
      mala(fila(actividades: null), 'actividades', motivo: 'vacia');
      mala(fila(actividades: 'cocinar'), 'actividades', motivo: 'vacia');
    });

    test('repetidas: 23514', () {
      mala(
        fila(actividades: ['cocinar', 'leer', 'cocinar']),
        'actividades',
        motivo: 'repetida',
      );
    });

    test('once (diez y una repetida): 23514', () {
      final once = [
        'cocinar',
        'bicicleta',
        'fuerza',
        'regenerativo',
        'traslado',
        'devocional',
        'leer',
        'trabajar',
        'descansar',
        'otra',
        'cocinar',
      ];
      expect(once, hasLength(11));
      mala(fila(actividades: once), 'actividades', motivo: 'muchas');
    });

    test('un id fuera de las diez (o con mayúscula): 23514', () {
      mala(fila(actividades: ['cocinar', 'spotify']), 'actividades',
          motivo: 'desconocida');
      mala(fila(actividades: ['Cocinar']), 'actividades', motivo: 'desconocida');
      mala(fila(actividades: ['cocinar', null]), 'actividades',
          motivo: 'desconocida');
      mala(fila(actividades: ['cocinar', 3]), 'actividades',
          motivo: 'desconocida');
    });

    test('la principal debe ser la primera: si se contradicen, 23514', () {
      mala(
        fila(actividad: 'leer', actividades: ['cocinar', 'leer']),
        'actividad',
        motivo: 'principal',
      );
      mala(fila(actividad: 'musica'), 'actividad');
      mala(fila(actividad: null), 'actividad');
    });
  });

  group('enlace', () {
    test('de ruta o de mapa, de otro host o con usuario: se rechaza', () {
      mala(fila(enlace: 'https://www.strava.com/routes/1'), 'enlace',
          motivo: 'servicio');
      mala(fila(enlace: 'https://www.komoot.com/tour/1'), 'enlace',
          motivo: 'servicio');
      mala(fila(enlace: 'https://maps.google.com/?q=19.4326,-99.1332'), 'enlace',
          motivo: 'ubicacion');
      mala(fila(enlace: 'https://m.youtube.com/playlist?list=PL1'), 'enlace',
          motivo: 'servicio');
      mala(fila(enlace: 'https://usuario@open.spotify.com/x'), 'enlace',
          motivo: 'servicio');
      mala(fila(enlace: 'https://open.spotify.com:443/x'), 'enlace',
          motivo: 'servicio');
      mala(fila(enlace: 'https://open.spotify.com./x'), 'enlace',
          motivo: 'servicio');
    });

    test('http, otro esquema, espacios, muy corto o muy largo', () {
      mala(fila(enlace: 'http://open.spotify.com/x'), 'enlace', motivo: 'forma');
      mala(fila(enlace: 'javascript:alert(1)'), 'enlace', motivo: 'forma');
      mala(fila(enlace: 'https://open.spotify.com/a b'), 'enlace',
          motivo: 'forma');
      mala(fila(enlace: 'https://a'), 'enlace', motivo: 'forma');
      mala(fila(enlace: 'https://open.spotify.com/${'x' * 300}'), 'enlace',
          motivo: 'forma');
      mala(fila(enlace: null), 'enlace', motivo: 'forma');
    });
  });

  group('lo demás', () {
    test('nombre de 1 a 60 sin contar espacios', () {
      mala(fila(nombre: ''), 'nombre');
      mala(fila(nombre: '   '), 'nombre');
      mala(fila(nombre: 'a' * 61), 'nombre');
      mala(fila(nombre: 7), 'nombre');
      validarFilaMusica(fila(nombre: 'a' * 60));
      validarFilaMusica(fila(nombre: '  ${'a' * 60}  '));
    });

    test('orden de 1 a 20; app de la lista; id uuid; hora', () {
      mala(fila(orden: 0), 'orden');
      mala(fila(orden: 21), 'orden');
      mala(fila(orden: '1'), 'orden');
      validarFilaMusica(fila(orden: 20));
      mala(fila(app: 'youtube'), 'app');
      mala(fila(id: 'no-es-uuid'), 'id');
      mala(fila(modificadoEn: 'ayer'), 'modificado_en');
    });

    test('caso malo: ninguna columna de historial, cuenta o token, ni de más', () {
      for (final c in [
        'ultima_vez',
        'veces',
        'escuchado',
        'reproducida_en',
        'sesion_id',
        'token',
        'cuenta',
        'usuario',
        'perfil_id',
        'abierta_en',
      ]) {
        final f = fila()..[c] = 1;
        mala(f, c, motivo: 'prohibida');
      }
      mala(fila()..['persona_id'] = 'x', 'persona_id', motivo: 'columna');
      mala(fila()..['hogar_id'] = 'x', 'hogar_id', motivo: 'columna');
    });
  });
}
