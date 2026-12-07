// Guardia de la Fase 8, Hábitos · Bicicleta (docs/specs/fase-8-habitos-bicicleta.md,
// 1.4, 7, 7.3, 8 fila B6 y 9, CA-B-27 y CA-B-32; D3, D6, D13): ninguna ruta,
// coordenada, enlace de ruta, contacto de emergencia ni dato de la bici (salidas,
// kilómetros, odómetro, mantenimientos, música) entra al contexto del asistente
// en la nube ni se dice por las bocinas. Ni siquiera el nombre «bicicleta» sale
// del dispositivo: la orden «abre la bici» la resuelve la barra de órdenes, sin
// IA.
//
// Si alguna vez el dueño decide ofrecerle al asistente en la nube que abra la
// pantalla (solo el nombre, nunca datos), esta prueba debe cambiarse a
// propósito: falla para que esa decisión no se tome por accidente. Las pruebas
// «a propósito» del último grupo comprueban que los detectores sí saltan.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/gravity/conversacion/cliente_asistente.dart';
import 'package:gravity/modulos/gravity/conversacion/conversacion.dart';
import 'package:gravity/modulos/gravity/ordenes/catalogo_ordenes.dart';
import 'package:gravity/modulos/gravity/ordenes/orden_bicicleta.dart';
import 'package:gravity/modulos/habitos/casos_uso/servicio_habitos.dart';
import 'package:gravity/modulos/habitos/datos/repositorio.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/herramientas/herramientas.dart';

/// Lo que se vigila en el código y el catálogo que hablan con la nube: el tema de
/// la bici y sus tablas.
final RegExp _tema = RegExp(
  r'(?<![a-záéíóú])bici|ciclis|odometro|odómetro|hab_bici|hab_musica|musica_listas|ubicacion_local',
  caseSensitive: false,
);

/// Claves de la bicicleta que el filtro de D3 (7.3) no deja llegar al
/// asistente: ni como clave de una carga ni como campo de un resultado.
const _clavesDeLaBici = {
  'ruta',
  'lat',
  'lon',
  'traza',
  'contacto',
  'telefono',
  'domicilio',
  'distancia',
  'salida',
  'odometro',
};

/// El único archivo de la función del asistente que puede nombrar la bici: el
/// filtro de D3 que rechaza sus claves (7.3). Función pura, sin importaciones.
const _archivoDelFiltro = 'filtro_d3_privado.ts';

/// Lo que no puede aparecer en el texto de `habitos.resumen_hoy` ni en lo que
/// lo arma (CA-B-27: «sin cifras ni rutas»): solo un conteo.
final RegExp _datosDeLaBici = RegExp(
  r'distancia|odometr|odómetr|kilomet|(?<![a-z])km(?![a-z])|(?<![a-záéíóú])ruta|ubicaci|coordenad|'
  r'contacto|telefono|teléfono|domicilio|traza|mantenimiento|desnivel|'
  r'(?<![a-z])lat(?![a-z])|(?<![a-z])lon(?![a-z])|geo:|maps',
  caseSensitive: false,
);

/// Lo que ninguna fuente de la bici puede usar para hablar con el asistente en
/// la nube (CA-B-27).
final RegExp _hablaConLaNube = RegExp(
  r'cliente_asistente|clienteAsistenteProvider|ClienteAsistente|'
  r'gravity-asistente|modulos/gravity/conversacion|functions\.invoke',
);

/// Archivos de [ruta] (relativa a la raíz del repositorio) con [extension], sin
/// las pruebas.
List<File> _archivos(Directory raiz, String ruta, String extension) {
  final dir = Directory('${raiz.path}/$ruta');
  expect(dir.existsSync(), isTrue, reason: 'No existe $ruta');
  return [
    for (final e in dir.listSync(recursive: true))
      if (e is File &&
          e.path.endsWith(extension) &&
          !e.path.endsWith('_test$extension') &&
          !e.path.contains('/node_modules/'))
        e,
  ];
}

/// Las fuentes de la bicicleta bajo [lib]: carpetas `bicicleta` o `bici` y
/// archivos con «bici» en el nombre, salvo la orden de navegación de GRAVITY
/// (`modulos/gravity/ordenes`), que se vigila aparte.
List<File> _fuentesDeLaBici(Directory lib) {
  if (!lib.existsSync()) return const [];
  return [
    for (final e in lib.listSync(recursive: true))
      if (e is File &&
          e.path.endsWith('.dart') &&
          !e.path.contains('/modulos/gravity/ordenes/') &&
          RegExp(r'/(bicicleta|bici)/|/[^/]*bici[^/]*\.dart$').hasMatch(e.path))
        e,
  ];
}

/// Lo que de cada fuente habla con el asistente en la nube.
List<String> _hablanConLaNube(Iterable<File> fuentes) => [
  for (final f in fuentes)
    if (_hablaConLaNube.hasMatch(f.readAsStringSync())) f.path,
];

/// El código de [texto] sin los comentarios de línea.
String _sinComentarios(String texto) =>
    texto.split('\n').where((l) => !l.trimLeft().startsWith('//')).join('\n');

/// El bloque de `consultaLocalHabitos` (lo que arma `habitos.resumen_hoy`).
String _bloqueResumen(String habitos) {
  final m = RegExp(
    r'final consultaLocalHabitos = FutureProvider<String>\(\(ref\) async \{.*?\n\}\);',
    dotAll: true,
  ).firstMatch(habitos);
  expect(
    m,
    isNotNull,
    reason: 'No encontré consultaLocalHabitos en habitos.dart',
  );
  return _sinComentarios(m!.group(0)!);
}

/// ¿Alguna clave de la bici en [json] (a cualquier profundidad)?
Set<String> _clavesProhibidas(Object? json) {
  final halladas = <String>{};
  void ver(Object? v) {
    if (v is Map) {
      for (final e in v.entries) {
        final k = '${e.key}'.toLowerCase();
        if (_clavesDeLaBici.contains(k)) halladas.add(k);
        ver(e.value);
      }
    } else if (v is List) {
      v.forEach(ver);
    }
  }

  ver(json);
  return halladas;
}

Directory _raiz() {
  var dir = Directory.current.absolute;
  while (true) {
    if (File('${dir.path}/api/openapi.yaml').existsSync()) return dir;
    final padre = dir.parent;
    if (padre.path == dir.path) {
      throw StateError('No encontré la raíz del repositorio');
    }
    dir = padre;
  }
}

/// Cliente falso: guarda todo lo que recibiría el servidor.
final class _ClienteEspia implements ClienteAsistente {
  _ClienteEspia(this.respuesta);

  RespuestaAsistente respuesta;
  final List<
    ({String mensaje, String sesion, List<Map<String, String>> historial})
  >
  enviado = [];

  @override
  Future<RespuestaAsistente> preguntar({
    required String mensaje,
    required String sesion,
    List<TurnoConversacion> historial = const [],
  }) async {
    enviado.add((
      mensaje: mensaje,
      sesion: sesion,
      historial: [for (final t in historial) t.aJson()],
    ));
    return respuesta;
  }

  @override
  Future<Object?> sugerirRecetas(Map<String, Object?> contexto) async =>
      throw UnimplementedError();
}

void main() {
  final raiz = _raiz();

  group('El catálogo y el código del asistente en la nube', () {
    test('catalogo.json (lo único que el modelo puede elegir) no menciona la '
        'bicicleta', () {
      final texto = File(
        '${raiz.path}/supabase/functions/gravity-asistente/catalogo.json',
      ).readAsStringSync();
      expect(
        _tema.hasMatch(texto),
        isFalse,
        reason: _tema.firstMatch(texto)?.group(0),
      );
      final nombres = [
        for (final h in (jsonDecode(texto)['herramientas'] as List))
          (h as Map)['nombre'] as String,
      ];
      expect(nombres, isNot(contains(herramientaAbrirBicicletaHabitos.nombre)));
      // Ninguna clave de la bici en lo que el catálogo le da al modelo (7.3).
      expect(_clavesProhibidas(jsonDecode(texto)), isEmpty);
    });

    test('la función gravity-asistente (contexto, proveedores, herramientas) '
        'no sabe de la bicicleta', () {
      final fuentes = _archivos(
        raiz,
        'supabase/functions/gravity-asistente',
        '.ts',
      );
      expect(fuentes, isNotEmpty);
      // Única excepción, por nombre: el filtro de D3 que RECHAZA las claves de
      // la bici (7.3). Se vigila aparte, en el grupo «El filtro de D3 del
      // servidor».
      expect(
        fuentes.map((f) => f.path.split('/').last),
        contains(_archivoDelFiltro),
      );
      for (final f in fuentes.where(
        (f) => !f.path.endsWith('/$_archivoDelFiltro'),
      )) {
        final texto = f.readAsStringSync();
        expect(
          _tema.hasMatch(texto),
          isFalse,
          reason: '${f.path}: ${_tema.firstMatch(texto)?.group(0)}',
        );
      }
    });

    test('lo que la app manda a la función no sale del cliente de la '
        'conversación y no lleva claves de la bici (7.3)', () {
      final cliente = File(
        '${raiz.path}/app/lib/modulos/gravity/conversacion/cliente_asistente.dart',
      ).readAsStringSync();
      final cuerpos = RegExp(
        r'body:\s*\{([^}]*)\}',
        dotAll: true,
      ).allMatches(cliente).map((m) => m.group(1)!).join('\n');
      for (final clave in ['mensaje', 'sesion', 'historial']) {
        expect(cuerpos, contains("'$clave'"), reason: clave);
      }
      // Las claves literales del cuerpo: ninguna es de la bici.
      final claves = RegExp(r"'([a-z_]+)'\s*:")
          .allMatches(cuerpos)
          .map((m) => m.group(1)!)
          .toSet();
      expect(claves, isNotEmpty);
      expect(claves.intersection(_clavesDeLaBici), isEmpty);
      expect(_tema.hasMatch(cliente), isFalse);
    });

    test('el catálogo que se ofrece al asistente (el del servidor) no incluye '
        'ninguna herramienta que lea o devuelva datos de la bici', () {
      final catalogo =
          (jsonDecode(
                    File(
                      '${raiz.path}/supabase/functions/gravity-asistente/catalogo.json',
                    ).readAsStringSync(),
                  )['herramientas']
                  as List)
              .cast<Map<String, dynamic>>();
      for (final e in catalogo) {
        final texto = '${e['nombre']} ${e['descripcion']}';
        expect(_datosDeLaBici.hasMatch(texto), isFalse, reason: texto);
      }
    });
  });

  group('El filtro de D3 del servidor (7.3)', () {
    late String filtro;
    late String asistente;
    setUpAll(() {
      final dir = '${raiz.path}/supabase/functions/gravity-asistente';
      filtro = File('$dir/$_archivoDelFiltro').readAsStringSync();
      asistente = File('$dir/asistente.ts').readAsStringSync();
    });

    test('es una función pura: sin importaciones, red, Deno ni proveedor (no '
        'puede ser un camino hacia la IA)', () {
      final codigo = _sinComentarios(filtro);
      expect(RegExp(r'^\s*import\b', multiLine: true).hasMatch(codigo), isFalse);
      for (final prohibido in [
        'fetch',
        'Deno',
        'proveedor',
        'generar',
        'XMLHttpRequest',
      ]) {
        expect(codigo, isNot(contains(prohibido)), reason: prohibido);
      }
    });

    test('su lista contiene todas las claves que esta guardia vigila en la '
        'app', () {
      final lista = RegExp(
        r'CLAVES_DE_LA_BICI[^=]*=\s*new Set\(\[(.*?)\]\)',
        dotAll: true,
      ).firstMatch(filtro);
      expect(lista, isNotNull, reason: 'No encontré CLAVES_DE_LA_BICI');
      final claves = RegExp(
        r'"([a-z]+)"',
      ).allMatches(lista!.group(1)!).map((m) => m.group(1)!).toSet();
      expect(claves.containsAll(_clavesDeLaBici), isTrue,
          reason: '${_clavesDeLaBici.difference(claves)}');
    });

    test('responder lo llama antes que cualquier otra cosa: antes de leer la '
        'sesión, de armar contexto y de llamar al proveedor', () {
      final codigo = _sinComentarios(asistente);
      final cuerpo = codigo.substring(
        codigo.indexOf('export async function responder'),
      );
      final llamada = cuerpo.indexOf('tieneClaveDeLaBici(p)');
      expect(llamada, greaterThan(-1));
      for (final despues in [
        'esAccionGoogle(',
        'sugerirRecetas(',
        'd.identidad(',
        'armarContexto(',
        'generar(',
      ]) {
        expect(cuerpo.indexOf(despues), greaterThan(llamada), reason: despues);
      }
    });
  });

  group('El código de la app que habla con la IA', () {
    test('la conversación no importa ni nombra nada de la bicicleta', () {
      final prohibido = RegExp(
        r"""import\s+['"][^'"]*(modulos/habitos|habitos_dominio|bicicleta|datos/bici|orden_bicicleta)[^'"]*['"]""",
      );
      final fuentes = _archivos(
        raiz,
        'app/lib/modulos/gravity/conversacion',
        '.dart',
      );
      expect(fuentes, isNotEmpty);
      for (final f in fuentes) {
        final texto = f.readAsStringSync();
        expect(prohibido.hasMatch(texto), isFalse, reason: f.path);
        expect(
          _tema.hasMatch(texto),
          isFalse,
          reason: '${f.path}: ${_tema.firstMatch(texto)?.group(0)}',
        );
      }
    });

    test('la orden de la bici solo depende de los contratos y de las '
        'herramientas: ni el cliente de la IA, ni Supabase, ni los datos', () {
      final texto = File(
        '${raiz.path}/app/lib/modulos/gravity/ordenes/orden_bicicleta.dart',
      ).readAsStringSync();
      final imports = RegExp(
        r"^import\s+'([^']+)';",
        multiLine: true,
      ).allMatches(texto).map((m) => m.group(1)!).toSet();
      expect(imports, {
        '../../../nucleo/contratos/roles.dart',
        '../../../nucleo/contratos/rutas.dart',
        '../../../nucleo/herramientas/herramientas.dart',
      });
      final codigo = _sinComentarios(texto);
      for (final prohibido in ['supabase', 'http', 'cliente_asistente']) {
        expect(codigo, isNot(contains(prohibido)), reason: prohibido);
      }
    });

    test('el intérprete y la barra de órdenes no usan el cliente de la IA '
        'ni a Supabase (la bici se resuelve sin IA)', () {
      for (final nombre in [
        'interprete_ordenes.dart',
        'barra_ordenes.dart',
        'texto_ordenes.dart',
        'catalogo_ordenes.dart',
      ]) {
        final texto = File(
          '${raiz.path}/app/lib/modulos/gravity/ordenes/$nombre',
        ).readAsStringSync();
        final codigo = _sinComentarios(texto);
        expect(codigo, isNot(contains('cliente_asistente')), reason: nombre);
        expect(
          codigo,
          isNot(contains('clienteAsistenteProvider')),
          reason: nombre,
        );
        expect(codigo, isNot(contains('supabase')), reason: nombre);
      }
    });

    test('CA-B-27: ningún archivo de la bicicleta importa el cliente del '
        'asistente ni llama a gravity-asistente', () {
      // Hoy puede no haber ninguno (la pantalla la construyen habitos y
      // plataforma); cuando existan, esta prueba los revisa sin cambios.
      final fuentes = _fuentesDeLaBici(Directory('${raiz.path}/app/lib'));
      expect(_hablanConLaNube(fuentes), isEmpty);
    });
  });

  group('habitos.resumen_hoy: solo un conteo, sin cifras de la bici', () {
    test('el bloque que arma el resumen no toca datos de la bici (solo el '
        'conteo)', () {
      final habitos = File('${raiz.path}/app/lib/modulos/habitos/habitos.dart')
          .readAsStringSync();
      final bloque = _bloqueResumen(habitos);
      expect(
        _datosDeLaBici.hasMatch(bloque),
        isFalse,
        reason:
            'el resumen suma la bici como un elemento más (extraTotal y '
            'extraHechos), nunca kilómetros, rutas, ubicación ni contacto: '
            '${_datosDeLaBici.firstMatch(bloque)?.group(0)}',
      );
      expect(bloque, contains('resumenHoy'));
    });

    test('con la bici sumada como un elemento más, el texto sigue siendo solo '
        '«Hoy llevas X de Y.»', () async {
      final ahora = DateTime.utc(2026, 11, 21, 9); // sábado
      final s = ServicioHabitos(
        RepositorioHabitosEnMemoria(),
        ahora: () => ahora,
      );
      final forma = RegExp(r'^Hoy llevas \d+ de \d+\.$');
      for (final (total, hechos) in [(1, 0), (1, 1), (2, 1)]) {
        final t = await s.resumenHoy(extraTotal: total, extraHechos: hechos);
        expect(forma.hasMatch(t), isTrue, reason: t);
        expect(_datosDeLaBici.hasMatch(t), isFalse, reason: t);
      }
    });

    test('la herramienta del resumen sigue siendo solo local y su resultado '
        'no va a la IA, con o sin bici', () async {
      final registro = registroDeOrdenes();
      for (final texto in ['Hoy llevas 1 de 2.', 'Hoy llevas 0 de 1.']) {
        final r = await registro.ejecutar(
          'habitos.resumen_hoy',
          const {},
          ContextoHerramienta(
            rol: Rol.familiar,
            navegar: (_) {},
            consultaLocal: (n) async => texto,
          ),
        );
        expect(r.contenido, texto);
        expect(r.soloLocal, isTrue);
        expect(r.paraIa, isNull);
      }
    });
  });

  group('Lo que viaja en una conversación', () {
    test('si el asistente elige la orden de la bici, se ejecuta en el '
        'dispositivo y nada de ella se manda al servidor después', () async {
      final cliente = _ClienteEspia(
        // Un modelo que, aun sin tenerla en su catálogo, nombra la herramienta.
        const RespuestaAsistente(
          texto: 'Abriendo.',
          herramienta: 'habitos.abrir_bicicleta',
        ),
      );
      final c = ProviderContainer(
        overrides: [clienteAsistenteProvider.overrideWithValue(cliente)],
      );
      addTearDown(c.dispose);
      final registro = registroDeOrdenes();
      final abiertas = <String>[];
      final consultas = <String>[];
      final resultados = <ResultadoHerramienta>[];

      await c
          .read(conversacionAsistenteProvider.notifier)
          .enviar(
            'qué toca el sábado',
            ejecutar: (herramienta) async {
              final r = await registro.ejecutar(
                herramienta,
                const {},
                ContextoHerramienta(
                  rol: Rol.familiar,
                  navegar: abiertas.add,
                  consultaLocal: (n) async {
                    consultas.add(n);
                    return 'Llevas 470 km, ruta del cerro (texto local)';
                  },
                ),
              );
              resultados.add(r);
              return r.contenido;
            },
          );
      cliente.respuesta = const RespuestaAsistente(texto: 'Listo.');
      await c.read(conversacionAsistenteProvider.notifier).enviar('gracias');

      expect(abiertas, [destinoBicicleta]);
      expect(consultas, isEmpty, reason: 'no se leyó nada de la bici');
      expect(resultados.single.paraIa, isNull);
      expect(resultados.single.soloLocal, isTrue);

      // Lo que vio el servidor: solo lo que dijo la persona y el asistente.
      expect(cliente.enviado, hasLength(2));
      final visto = jsonEncode([
        for (final e in cliente.enviado) ...[e.mensaje, e.historial],
      ]);
      expect(visto, contains('qué toca el sábado'));
      expect(visto, contains('Abriendo.'));
      expect(visto, isNot(contains('470')));
      expect(visto, isNot(contains('km')));
      expect(visto, isNot(contains('ruta')));
      expect(visto, isNot(contains('local')));
      expect(cliente.enviado[1].historial.map((t) => t['texto']), [
        'qué toca el sábado',
        'Abriendo.',
      ]);
      // El texto que dejó la herramienta sí está, pero solo en pantalla.
      expect(
        c.read(conversacionAsistenteProvider).mensajes.map((m) => m.autor),
        contains(AutorMensaje.local),
      );
    });

    test('un mensaje de la persona va tal cual: lo que ella escribe no se '
        'completa con datos de la bici', () async {
      final cliente = _ClienteEspia(const RespuestaAsistente(texto: 'Hola.'));
      final c = ProviderContainer(
        overrides: [clienteAsistenteProvider.overrideWithValue(cliente)],
      );
      addTearDown(c.dispose);
      await c.read(conversacionAsistenteProvider.notifier).enviar('hola');
      expect(cliente.enviado.single.mensaje, 'hola');
      expect(cliente.enviado.single.historial, isEmpty);
    });
  });

  group('Toda herramienta de la bici es solo local', () {
    test('las que traiga cualquier catálogo (el de la barra y el '
        'registrado) cumplen D3 y D13, para todos los roles', () async {
      final todas = {
        for (final h in [...catalogoDeOrdenes(), ...registroDeGravity().todas])
          if (_tema.hasMatch(h.nombre) || _tema.hasMatch(h.descripcion))
            h.nombre: h,
      };
      expect(todas, contains(herramientaAbrirBicicletaHabitos.nombre));
      for (final h in todas.values) {
        expect(h.modulo, Modulo.habitos, reason: h.nombre);
        expect(h.soloLocal, isTrue, reason: h.nombre);
        expect(h.escribe, isFalse, reason: h.nombre);
        expect(h.guardaEnHistorial, isFalse, reason: h.nombre);
        // Ninguna lee salidas, kilómetros ni rutas: solo navega.
        expect(
          h is HerramientaNavegacion && !h.consulta && h.hoja == null,
          isTrue,
          reason: h.nombre,
        );
        for (final rol in h.roles) {
          final r = await RegistroHerramientas([h]).ejecutar(
            h.nombre,
            const {},
            ContextoHerramienta(rol: rol, navegar: (_) {}),
          );
          expect(r.paraIa, isNull, reason: '${h.nombre} / ${rol.name}');
        }
      }
    });

    test('ninguna herramienta registrada o de la barra devuelve rutas, '
        'contacto, distancias ni kilometraje (CA-B-32)', () {
      for (final h in [...catalogoDeOrdenes(), ...registroDeGravity().todas]) {
        if (h.nombre == 'habitos.resumen_hoy') continue; // solo el conteo
        final etiqueta = h is HerramientaNavegacion ? h.etiqueta : '';
        final texto = '${h.nombre} $etiqueta ${h.descripcion}';
        // La propia orden de la bici dice que NO lee estos datos.
        if (h.nombre == herramientaAbrirBicicletaHabitos.nombre) continue;
        expect(_datosDeLaBici.hasMatch(texto), isFalse, reason: texto);
      }
    });
  });

  group('Los detectores saltan (la guardia falla a propósito si alguien abre '
      'la bici a la nube)', () {
    test('un catálogo del servidor con la herramienta de la bici, o con una '
        'descripción que nombra la bici, se detecta', () {
      const abierto = '''
{"version":1,"herramientas":[
 {"nombre":"habitos.abrir_bicicleta","modulo":"habitos","roles":["dueno"],"descripcion":"Abre la pantalla."}
]}''';
      expect(_tema.hasMatch(abierto), isTrue);
      const conDato = '''
{"herramientas":[
 {"nombre":"habitos.abrir","modulo":"habitos","roles":["dueno"],"descripcion":"Muestra la distancia de la ruta del sábado."}
]}''';
      expect(_datosDeLaBici.hasMatch(conDato), isTrue);
    });

    test('una carga con claves de la bici (ruta, lat, lon, traza, contacto, '
        'telefono, domicilio, distancia, salida, odometro) se detecta', () {
      for (final clave in _clavesDeLaBici) {
        expect(
          _clavesProhibidas({
            'mensaje': 'hola',
            'contexto': [
              {'x': 1, clave: 'algo'},
            ],
          }),
          {clave},
          reason: clave,
        );
      }
      expect(
        _clavesProhibidas({
          'mensaje': 'hola',
          'sesion': 'abc',
          'historial': const [],
        }),
        isEmpty,
      );
    });

    test('un archivo de la bici que importa el cliente del asistente se '
        'detecta; uno limpio no', () {
      final tmp = Directory.systemTemp.createTempSync('gravity_bici_');
      addTearDown(() => tmp.deleteSync(recursive: true));
      Directory('${tmp.path}/modulos/habitos/bicicleta')
          .createSync(recursive: true);
      final malo = File('${tmp.path}/modulos/habitos/bicicleta/salida.dart')
        ..writeAsStringSync(
          "import '../../gravity/conversacion/cliente_asistente.dart';\n",
        );
      final limpio = File('${tmp.path}/modulos/habitos/bicicleta/hoy.dart')
        ..writeAsStringSync("import 'dart:math';\n");
      final otro = File('${tmp.path}/modulos/habitos/bici_perfil.dart')
        ..writeAsStringSync("final x = 'gravity-asistente';\n");
      final fuera = File('${tmp.path}/modulos/finanzas/gasto.dart')
        ..createSync(recursive: true)
        ..writeAsStringSync("import 'cliente_asistente.dart';\n");
      final fuentes = _fuentesDeLaBici(tmp);
      expect(
        fuentes.map((f) => f.path),
        containsAll([malo.path, limpio.path, otro.path]),
      );
      expect(fuentes.map((f) => f.path), isNot(contains(fuera.path)));
      expect(
        _hablanConLaNube(fuentes),
        unorderedEquals([malo.path, otro.path]),
      );
    });

    test('un resumen con kilómetros o una ruta se detecta; el conteo no', () {
      for (final malo in [
        'Hoy llevas 1 de 2. Rodaste 62 km.',
        'Hoy toca la ruta del cerro.',
        'Tu odómetro marca 470.',
        'Mantenimiento de la cadena.',
      ]) {
        expect(_datosDeLaBici.hasMatch(malo), isTrue, reason: malo);
      }
      expect(_datosDeLaBici.hasMatch('Hoy llevas 1 de 2.'), isFalse);
    });
  });
}
