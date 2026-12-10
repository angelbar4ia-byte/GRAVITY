// Guardias de «Bicicleta» en Hábitos (B5; spec 1.4, 7, 9.1 y 9.3): tono sin
// culpa y sin contenido médico en los textos de las pantallas (CA-B-01, CA-B-08),
// sin paquetes ni permisos nuevos (CA-B-26), sin IA ni peticiones propias
// (CA-B-27) y sin ubicación fuera del equipo (CA-B-18, CA-B-25).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/habitos/bicicleta/casos_uso/servicio_bicicleta.dart'
    show SalidaCaptura;
import 'package:gravity/modulos/habitos/bicicleta/pantallas/textos_habitos_bici.dart';
import 'package:gravity/nucleo/bici/ubicacion_local.dart';
import 'package:habitos_dominio/habitos_dominio.dart';

import 'ayuda_bici_app.dart';

const marcaDeRuta = 'ZZ-RUTA-SECRETA-5521';
const marcaDeContacto = 'ZZ-CONTACTO-SECRETO-7340';
const telefonoDeEjemplo = '+52 55 5555 0177';
const idDeRuta = 'ZZ-RUTA-ID-3391';

List<File> fuentesDeLaBici() => [
  for (final e in Directory('lib/modulos/habitos/bicicleta').listSync(recursive: true))
    if (e is File && e.path.endsWith('.dart')) e,
];

String sinComentarios(String t) =>
    t.split('\n').where((l) => !l.trimLeft().startsWith('//')).join('\n');

/// Todo lo que hay en la base local (drift): cada fila de cada tabla.
Future<String> volcarBase(MundoBici m) async {
  final nombres = await m.base
      .customSelect(
        "select name from sqlite_master where type = 'table' "
        "and name not like 'sqlite_%'",
      )
      .get();
  final b = StringBuffer();
  for (final f in nombres) {
    final tabla = f.read<String>('name');
    final filas = await m.base.customSelect('select * from "$tabla"').get();
    for (final r in filas) {
      b.writeln('$tabla: ${jsonEncode(r.data.map((k, v) => MapEntry(k, '$v')))}');
    }
  }
  return b.toString();
}

void main() {
  late MundoBici m;

  group('tono y contenido de los textos de las pantallas', () {
    test('ningún texto culpa ni lleva signos de exclamación (CA-B-08)', () {
      for (final t in TextosHabitosBici.todos) {
        for (final p in MensajesHabitos.prohibidas) {
          expect(t.toLowerCase(), isNot(contains(p)), reason: '"$t" → $p');
        }
      }
    });

    test('ningún texto lleva diagnóstico, medicamento, dosis, litros, gramos '
        'ni calorías (CA-B-01)', () {
      expect(validarContenidoBici(TextosHabitosBici.todos), isEmpty);
      // El caso malo: el detector sí salta.
      expect(validarContenidoBici(['Tómate 500 ml o un infarto']), isNotEmpty);
    });

    test('los textos fijos que el dominio y el diseño ya revisaron siguen '
        'siendo los que se muestran', () {
      expect(validarContenidoBici(MensajesBici.todos), isEmpty);
    });
  });

  group('sin paquetes ni permisos nuevos (CA-B-26)', () {
    test('el pubspec no trae GPS, mapas, pantalla encendida, Health Connect, '
        'Spotify ni Bluetooth', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      for (final p in [
        'geolocator',
        'flutter_foreground_task',
        'wakelock_plus',
        'flutter_map',
        'latlong2',
        'maplibre_gl',
        'gpx',
        'health:',
        'spotify_sdk',
        'flutter_blue_plus',
        'flutter_background_geolocation',
      ]) {
        expect(pubspec, isNot(contains(p)), reason: p);
      }
    });

    test('el manifiesto no pide ubicación, servicio en primer plano, Bluetooth, '
        'SMS, contactos ni llamadas', () {
      final manifiesto = File(
        'android/app/src/main/AndroidManifest.xml',
      ).readAsStringSync();
      for (final p in [
        'ACCESS_FINE_LOCATION',
        'ACCESS_COARSE_LOCATION',
        'ACCESS_BACKGROUND_LOCATION',
        'FOREGROUND_SERVICE',
        'BLUETOOTH',
        'SEND_SMS',
        'READ_CONTACTS',
        'CALL_PHONE',
        'health.',
      ]) {
        expect(manifiesto, isNot(contains(p)), reason: p);
      }
    });

    test('el código de la bicicleta no importa nada de ubicación, mapas, '
        'sensores ni red propia', () {
      final prohibido = RegExp(
        r"import\s+'package:(geolocator|location|flutter_map|latlong2|maplibre|"
        r"wakelock|health|http|dio|flutter_blue)[^']*'",
      );
      for (final f in fuentesDeLaBici()) {
        expect(prohibido.hasMatch(f.readAsStringSync()), isFalse, reason: f.path);
      }
    });
  });

  group('sin IA y sin peticiones propias (CA-B-27)', () {
    test('ningún archivo de la bicicleta habla con el asistente en la nube',
        () {
      final nube = RegExp(
        r'cliente_asistente|clienteAsistenteProvider|ClienteAsistente|'
        r'gravity-asistente|modulos/gravity/conversacion|functions\.invoke',
      );
      for (final f in fuentesDeLaBici()) {
        expect(nube.hasMatch(f.readAsStringSync()), isFalse, reason: f.path);
      }
    });

    test('solo el lector toca a Supabase, y solo para leer', () {
      for (final f in fuentesDeLaBici()) {
        final codigo = sinComentarios(f.readAsStringSync());
        final usaSupabase = codigo.contains('supabase_flutter');
        expect(
          usaSupabase,
          f.path.endsWith('datos/lector_bici.dart'),
          reason: f.path,
        );
      }
    });

    test('no hay GPS, mapa ni lugar: ni una coordenada en el código', () {
      final coordenadas = RegExp(
        r'\b(latitud|longitud|latitude|longitude|geolocat|LatLng)\b',
        caseSensitive: false,
      );
      for (final f in fuentesDeLaBici()) {
        expect(
          coordenadas.hasMatch(sinComentarios(f.readAsStringSync())),
          isFalse,
          reason: f.path,
        );
      }
    });
  });

  group('la ubicación se queda en el equipo (CA-B-18, CA-B-25)', () {
    test('una ruta, su enlace y el contacto no están en la base local, ni en '
        'la cola, ni en la copia local, ni en nada que se envíe', () async {
      m = MundoBici(ahora: sabado28);
      addTearDown(m.cerrar);
      await m.listaParaSalir();
      await m.ubicacion.guardarRuta(
        const RutaLocal(
          id: idDeRuta,
          nombre: marcaDeRuta,
          superficie: 'mixta',
          enlace: 'https://mapa.ejemplo.test/r/$marcaDeRuta',
          nota: marcaDeRuta,
        ),
      );
      await m.ubicacion.guardarContacto(
        const ContactoLocal(
          nombre: marcaDeContacto,
          telefono: telefonoDeEjemplo,
        ),
      );
      await m.servicio.guardarSalida(
        SalidaCaptura(
          fecha: DateTime.utc(2026, 11, 28),
          inicioMin: 480,
          duracionMin: 240,
          distanciaM: 62400,
          rutaId: idDeRuta,
        ),
      );
      await m.servicio.elegirRuta(DateTime.utc(2026, 11, 28), idDeRuta);
      await m.servicio.guardarClima(
        DateTime.utc(2026, 11, 28),
        ClimaSalida.despejado,
      );
      await m.servicio.pasarRevisionAMasTarde(await m.servicio.planDe());

      // Lo que va a la cola (y, por ella, al servidor).
      final enCola = jsonEncode([
        for (final r in await m.cola.registros()) {'tipo': r.tipo, 'carga': r.carga},
      ]);
      // Lo que queda en la base local.
      final enBase = await volcarBase(m);
      // La copia local del equipo (cronómetro, marcas…): en claro.
      final enCopia = jsonEncode(m.almacen.datos);
      for (final marca in [marcaDeRuta, marcaDeContacto, '5555 0177', idDeRuta]) {
        expect(enCola, isNot(contains(marca)), reason: 'cola: $marca');
        expect(enBase, isNot(contains(marca)), reason: 'base: $marca');
      }
      for (final marca in [marcaDeRuta, marcaDeContacto, '5555 0177']) {
        // El almacén seguro solo guarda sobres cifrados y la copia local.
        expect(enCopia, isNot(contains(marca)), reason: 'copia: $marca');
      }
      // Pero sí se leen desde el almacén cifrado de este equipo.
      final l = await m.ubicacion.leer();
      expect(l.rutas.single.nombre, marcaDeRuta);
      expect(l.contacto!.nombre, marcaDeContacto);
      expect(l.rutaDeLaSalida(l.rutaDeSalida.keys.single), isNotNull);
    });

    test('las salidas que suben no tienen ruta, lugar ni contacto (PB-04)',
        () async {
      m = MundoBici(ahora: sabado28);
      addTearDown(m.cerrar);
      await m.listaParaSalir();
      final r = await m.servicio.guardarSalida(
        SalidaCaptura(
          fecha: DateTime.utc(2026, 11, 28),
          inicioMin: 480,
          duracionMin: 240,
          rutaId: idDeRuta,
        ),
      );
      final fila = r.salida.aJson();
      for (final k in fila.keys) {
        expect(
          RegExp(r'ruta|lat|lon|traza|contacto|telefono|domicilio|enlace')
              .hasMatch(k),
          isFalse,
          reason: k,
        );
      }
    });
  });

  group('modo pareja o equipo (decisión del dueño, 25/nov/2026)', () {
    test('sin modo pareja nada de la bicicleta se comparte: el código no toca '
        'ninguna tabla ni función de pareja', () {
      final pareja = RegExp(
        r'hab_pareja|hab_vinculo|hab_comparti|ing_pareja|modo_pareja|'
        r'compartir_con|realtime|channel\(',
        caseSensitive: false,
      );
      for (final f in fuentesDeLaBici()) {
        expect(
          pareja.hasMatch(sinComentarios(f.readAsStringSync())),
          isFalse,
          reason: f.path,
        );
      }
    });
  });
}
