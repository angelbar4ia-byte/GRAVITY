/// Respaldo local cifrado, exportar y borrar mis datos de Hábitos (Fase 3,
/// reglas 95 y 96, 4.3 punto 8). Son archivos propios de la persona y se
/// tratan como entrada hostil al importar (20 MB, texto plano, esquema fijo).
library;

import 'dart:convert';

import '../cola/cola_sin_conexion.dart';
import '../contratos/roles.dart' show Modulo;
import '../seguridad/almacen_seguro.dart';
import '../seguridad/limpieza_local.dart' show claveCopiaLocal;
import 'cripto.dart';
import 'llaves_habitos.dart';
import 'sobres.dart';
import 'subida_diferida.dart';

/// Límite de un archivo de respaldo o de exportación al importarlo.
const maximoBytesDeArchivo = 20 * 1024 * 1024;

// ------------------------------------------------------------------ respaldo

/// Respaldo local cifrado del modo `solo_telefono`: los sobres tal cual (ya
/// cifrados con la llave local) dentro de un archivo cifrado con una llave
/// derivada de la frase. El respaldo automático de Android no incluye el
/// almacén sensible; este archivo es la única copia fuera del teléfono.
abstract final class RespaldoLocal {
  static const formato = 'gravity-habitos-respaldo';
  static const version = 1;

  static List<int> _aad() => utf8.encode('gravity-hab-respaldo-v$version');

  /// El archivo (JSON) con [sobres] y la llave local [llaveLocal], cifrado con
  /// [frase]. La llave local va dentro: sin ella los sobres no se abren en otro
  /// teléfono.
  static Future<String> exportar({
    required List<Sobre> sobres,
    required List<int> llaveLocal,
    required List<String> frase,
    int vueltas = LlaveEnvuelta.vueltasPorOmision,
  }) async {
    final envoltura = await LlaveEnvuelta.envolver(
      llaveLocal,
      frase,
      vueltas: vueltas,
    );
    final cuerpo = jsonEncode({
      'sobres': [for (final s in sobres) s.aJson()],
    });
    final sal = desdeBase64Url(envoltura.sal);
    final llave = await pbkdf2EnAislado(
      LlaveEnvuelta.bytesDeFrase(frase),
      sal,
      vueltas,
    );
    final cifrado = SobreAes.cifrar(
      llave,
      utf8.encode(cuerpo),
      datosAsociados: _aad(),
    );
    llave.fillRange(0, llave.length, 0);
    return jsonEncode({
      'formato': formato,
      'v': version,
      'kdf': LlaveEnvuelta.kdfPbkdf2,
      'vueltas': vueltas,
      'sal': envoltura.sal,
      'llave_local': envoltura.llaveEnvuelta,
      'cifrado': cifrado,
    });
  }

  /// Lee un respaldo. Lanza [FormatException] con un motivo para mostrar si no
  /// es un respaldo válido, es muy grande o la frase no corresponde.
  static Future<({List<Sobre> sobres, List<int> llaveLocal})> importar(
    String texto,
    List<String> frase, {
    int minimoVueltas = LlaveEnvuelta.vueltasMinimas,
  }) async {
    if (utf8.encode(texto).length > maximoBytesDeArchivo) {
      throw const FormatException('El archivo pasa de 20 MB.');
    }
    final Map<String, Object?> json;
    try {
      json = (jsonDecode(texto) as Map).cast<String, Object?>();
    } catch (_) {
      throw const FormatException('No es un respaldo de GRAVITY.');
    }
    if (json['formato'] != formato || json['v'] != version) {
      throw const FormatException(
        'No es un respaldo de GRAVITY (o es de otra versión).',
      );
    }
    final vueltas = json['vueltas'];
    final sal = json['sal'];
    final llaveLocal = json['llave_local'];
    final cifrado = json['cifrado'];
    if (vueltas is! int ||
        !LlaveEnvuelta.vueltasEnRango(vueltas, minimo: minimoVueltas) ||
        sal is! String ||
        llaveLocal is! String ||
        cifrado is! String) {
      throw const FormatException('El respaldo está incompleto.');
    }
    final envoltura = LlaveEnvuelta(
      version: 1,
      kdf: LlaveEnvuelta.kdfPbkdf2,
      vueltas: vueltas,
      sal: sal,
      llaveEnvuelta: llaveLocal,
    );
    final local = await envoltura.desenvolver(frase, minimo: minimoVueltas);
    if (local == null) {
      throw const FormatException('La frase no corresponde a este respaldo.');
    }
    final llave = await pbkdf2EnAislado(
      LlaveEnvuelta.bytesDeFrase(frase),
      desdeBase64Url(sal),
      vueltas,
    );
    final claro = SobreAes.descifrar(llave, cifrado, datosAsociados: _aad());
    llave.fillRange(0, llave.length, 0);
    if (claro == null) {
      throw const FormatException('El respaldo está dañado.');
    }
    try {
      final cuerpo = (jsonDecode(utf8.decode(claro)) as Map)
          .cast<String, Object?>();
      final sobres = [
        for (final s in cuerpo['sobres']! as List)
          Sobre.desdeJson((s as Map).cast<String, Object?>()) ??
              (throw const FormatException(
                'Un sobre del respaldo no es válido.',
              )),
      ];
      return (sobres: sobres, llaveLocal: local);
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('El respaldo está dañado.');
    }
  }
}

// ---------------------------------------------------------------- exportar

/// Aviso que se muestra antes de compartir un archivo con datos sensibles.
const avisoDeArchivoSensible =
    'Este archivo contiene datos de salud, de oración y de ubicación; guárdalo '
    'en un lugar seguro y no lo envíes por mensajería.';

/// Lo que Hábitos entrega para exportar. Lo implementa el módulo de Hábitos
/// (descifra en memoria; esta capa nunca ve la forma de los datos).
abstract interface class FuenteDeDatosHabitos {
  /// Los datos no sensibles (objetivos, agenda, cumplimiento…).
  Future<Map<String, Object?>> datosEnClaro();

  /// Los datos de un tipo sensible, ya descifrados (solo en memoria).
  Future<Map<String, Object?>> datosSensibles(TipoSensible tipo);
}

abstract final class ExportacionHabitos {
  static const esquema = 'gravity-habitos';
  static const version = 1;

  /// El archivo `.json` con esquema propio. Los tipos sensibles de
  /// [incluirSensibles] van en una sección aparte, que con [frase] se cifra
  /// (la misma frase de recuperación) para que el archivo en claro no los lleve.
  static Future<String> generar({
    required FuenteDeDatosHabitos fuente,
    required DateTime ahora,
    Set<TipoSensible> incluirSensibles = const {},
    List<String>? frase,
    int vueltas = LlaveEnvuelta.vueltasPorOmision,
  }) async {
    // Decisión del dueño (F3-13): lo reservado solo sale cifrado con la frase.
    // Sin frase, el archivo lleva únicamente lo no sensible.
    final sensibles = <String, Object?>{
      if (frase != null)
        for (final tipo in incluirSensibles)
          tipo.valor: await fuente.datosSensibles(tipo),
    };
    final salida = <String, Object?>{
      'esquema': esquema,
      'v': version,
      'generado_en': ahora.toUtc().toIso8601String(),
      'datos': await fuente.datosEnClaro(),
    };
    if (sensibles.isNotEmpty) {
      {
        final sal = bytesAleatorios(16);
        final llave = await pbkdf2EnAislado(
          LlaveEnvuelta.bytesDeFrase(frase!),
          sal,
          vueltas,
        );
        salida['sensibles_protegidos'] = {
          'kdf': LlaveEnvuelta.kdfPbkdf2,
          'vueltas': vueltas,
          'sal': aBase64Url(sal),
          'cifrado': SobreAes.cifrar(
            llave,
            utf8.encode(jsonEncode(sensibles)),
            datosAsociados: utf8.encode(
              'gravity-habitos-exportacion-v$version',
            ),
          ),
        };
        llave.fillRange(0, llave.length, 0);
      }
      salida['aviso'] = avisoDeArchivoSensible;
    }
    return const JsonEncoder.withIndent('  ').convert(salida);
  }
}

// ------------------------------------------------------------------- borrar

/// Qué se borra (`hab_borrar_mis_datos(p_alcance)`).
enum AlcanceDeBorrado {
  sensibles('sensibles'),
  diario('diario'),

  /// Fase 8, «Mi gimnasio»: las seis tablas `hab_ent_*` del servidor y, en
  /// este equipo, las molestias (`salud_local`) y la copia local del
  /// entrenamiento. No toca sobres ni modos de la nube.
  entrenamiento('entrenamiento'),

  /// Fase 8, «Bicicleta»: las cuatro tablas `hab_bici_*` del servidor y, en este
  /// equipo, las rutas y el contacto (`ubicacion_local`) y la copia local de la
  /// bicicleta (tablas, cola y las claves `bici_*` de la copia local: cronómetro,
  /// marcas, clima, revisión pasada a más tarde, hora de salida, número de
  /// emergencias). **Además** (decisión del dueño, 7/dic/2026) el objetivo
  /// «Bicicleta», sus registros por fecha y los bloques de la agenda (preparación
  /// del viernes y salida del sábado), en el servidor y en el equipo
  /// ([borraRastroEnAgenda]). **No toca los enlaces de música** (decisión del
  /// dueño del 25/nov/2026: serán un módulo propio) **ni el gimnasio**; solo
  /// `todo` borra la música. **También lo que la persona compartió con su
  /// pareja** (la salida planeada, modo pareja o equipo, D31) en el servidor, el
  /// equipo y la cola, pero **no su consentimiento** (solo `todo` lo revoca).
  bicicleta('bicicleta'),

  /// Fase 8, «Música» (decisión del dueño del 8/dic/2026; PM-08): **solo** las
  /// listas de música: la tabla `hab_musica_listas` del servidor y, en este
  /// equipo, la tabla local y lo suyo que esperaba en la cola
  /// (`habitos.musica_*`). **No toca** sobres, modos, llaves, época de la nube,
  /// la bicicleta ni el gimnasio. `bicicleta` y `entrenamiento` **no** la tocan;
  /// `todo` sí.
  musica('musica'),
  todo('todo');

  const AlcanceDeBorrado(this.valor);

  final String valor;

  Set<TipoSensible> get tipos => switch (this) {
    sensibles => {TipoSensible.habitosSensibles},
    diario => {TipoSensible.diarioOracion},
    // Las molestias solo existen en el equipo: se borran de aquí.
    entrenamiento => {TipoSensible.saludLocal},
    // Las rutas y el contacto solo existen en el equipo: se borran de aquí.
    bicicleta => {TipoSensible.ubicacionLocal},
    // Las listas de música no son sobres: no hay nada cifrado que borrar.
    musica => <TipoSensible>{},
    todo => TipoSensible.values.toSet(),
  };

  /// ¿Incluye lo del entrenamiento (tablas del servidor y copia local)?
  bool get incluyeEntrenamiento => this == entrenamiento || this == todo;

  /// ¿Incluye lo de la bicicleta (cuatro tablas del servidor y copia local)?
  bool get incluyeBicicleta => this == bicicleta || this == todo;

  /// ¿Incluye los enlaces de música? `musica` y `todo`. **`bicicleta` y
  /// `entrenamiento` no** (decisión del dueño, 25/nov/2026).
  bool get incluyeMusica => this == musica || this == todo;

  /// ¿Borra lo que la persona compartió con su pareja (la salida planeada,
  /// modo pareja o equipo; decisión D31)? `bicicleta` y `todo`, en el servidor
  /// (`hab_bici_salida_compartida`), en el equipo y en lo que esperaba en la
  /// cola. **No retira el consentimiento** con `bicicleta`: eso es solo de
  /// [retiraElModoPareja].
  bool get borraLoCompartidoConLaPareja => incluyeBicicleta;

  /// ¿Retira además el consentimiento del modo pareja (`hab_pareja_revocar`)?
  /// **Solo `todo`**: «Borrar bicicleta» borra lo compartido pero deja el modo
  /// pareja como estaba.
  bool get retiraElModoPareja => this == todo;

  /// ¿Borra **solo** lo de la música (alcance `musica`)? El borrado local lo
  /// hace [BorradoDeMisDatos.alBorrarMusica].
  bool get esSoloMusica => this == musica;

  /// ¿Borra además el rastro de la bicicleta en la agenda de Hábitos (objetivo
  /// «Bicicleta», sus registros por fecha y los dos bloques)? **Solo
  /// `bicicleta`**: `todo` ya borra objetivos, bloques y registros enteros en el
  /// servidor (`hab_borrar_datos_de`) y el gimnasio y la música no se tocan.
  bool get borraRastroEnAgenda => this == bicicleta;
}

/// Prefijo de las claves de la bicicleta dentro de la copia local de Hábitos
/// (`habitos.copia.<persona>`): cronómetro, marcas de la lista de preparación,
/// clima, revisión pasada a más tarde, hora de salida, duración de la semana,
/// número de emergencias y «Dejarlo así» del aviso de piernas. Ver
/// `CopiaLocalBici`. **Todas** empiezan con esto y solo las borra la bicicleta
/// (el modo foco y el aviso del banco del gimnasio viven en las mismas copia, con
/// otras claves, y no se tocan).
const prefijoClavesBiciEnCopiaLocal = 'bici_';

/// Palabra que hay que escribir para confirmar el borrado.
const palabraDeConfirmacion = 'BORRAR';

/// La parte del servidor del borrado.
abstract interface class NubeDeHabitos {
  Future<void> borrarMisDatos(AlcanceDeBorrado alcance);
}

/// Tipo de la cola para borrar en la nube y la función del servidor que atiende
/// (`hab_borrar_mis_datos(p_alcance)`, idempotente).
const tipoColaBorrado = 'habitos.borrar';
const funcionBorrarMisDatos = 'hab_borrar_mis_datos';

class BorradoDeMisDatos {
  BorradoDeMisDatos({
    required this.sobres,
    required this.llaves,
    required this.modos,
    required this.almacen,
    this.nube,
    this.cola,
    this.alBorrarEntrenamiento,
    this.alBorrarBicicleta,
    this.alBorrarRastroBicicletaEnAgenda,
    this.alBorrarSalidaCompartida,
    this.alBorrarMusica,
  });

  final AlmacenDeSobres sobres;
  final LlavesHabitos llaves;
  final ModosLocales modos;
  final AlmacenSeguro almacen;
  final NubeDeHabitos? nube;

  /// Si hay cola, el borrado en la nube **se encola** y se reintenta solo hasta
  /// que el servidor responde (sin señal no se pierde ni hay que repetirlo).
  final ColaSinConexion? cola;

  /// Borra la copia local del entrenamiento de la persona (tablas locales y lo
  /// que de eso espera en la cola). Se llama con `entrenamiento` y con `todo`.
  final Future<void> Function(String persona)? alBorrarEntrenamiento;

  /// Borra la copia local de la bicicleta de la persona (tablas locales y lo que
  /// de eso espera en la cola). Se llama con `bicicleta` y con `todo`;
  /// [incluirMusica] es verdadero **solo con `todo`**: con `bicicleta` los
  /// enlaces de música se quedan.
  final Future<void> Function(String persona, {required bool incluirMusica})?
  alBorrarBicicleta;

  /// Borra el rastro de la bicicleta en la agenda de Hábitos (objetivo
  /// «Bicicleta», sus registros por fecha y los bloques de la preparación y la
  /// salida), en el equipo y en el servidor; sin señal lo deja en la cola como
  /// los demás borrados. Solo con el alcance `bicicleta`
  /// ([AlcanceDeBorrado.borraRastroEnAgenda]); **nunca** con `todo`, el
  /// entrenamiento ni la música.
  final Future<void> Function(String persona)? alBorrarRastroBicicletaEnAgenda;

  /// Borra lo que la persona compartió con su pareja (la salida planeada): en el
  /// equipo, en la cola y con un `DELETE` encolado en el servidor. Se llama con
  /// `bicicleta` y con `todo`; [revocar] es verdadero **solo con `todo`** (con
  /// `bicicleta` el consentimiento se queda).
  final Future<void> Function(String persona, {required bool revocar})?
  alBorrarSalidaCompartida;

  /// Borra la copia local de la música de la persona (las listas y lo que de
  /// eso espera en la cola). Se llama con `musica` y con `todo` (con `todo` las
  /// listas también las borra [alBorrarBicicleta] con `incluirMusica`; borrar dos
  /// veces no hace daño). **Nunca** con `bicicleta`, `entrenamiento`, `sensibles`
  /// ni `diario`. El borrado en la nube es `hab_borrar_mis_datos('musica')`,
  /// encolado como los demás.
  final Future<void> Function(String persona)? alBorrarMusica;

  /// ¿La persona escribió la palabra de confirmación?
  static bool confirma(String texto) => texto.trim() == palabraDeConfirmacion;

  /// Borra en el equipo (sobres, y con `todo` también llaves y modos) y en la
  /// nube (`hab_borrar_mis_datos`). El PIN y la palabra los pide la pantalla
  /// antes. Lo local se borra al instante. Con [cola], lo de la nube queda
  /// encolado (persistente, con reintentos); sin ella se llama directo y, si
  /// falla, se lanza el error.
  Future<void> borrar(String persona, AlcanceDeBorrado alcance) async {
    for (final tipo in alcance.tipos) {
      await sobres.borrar(persona, tipo: tipo);
    }
    if (alcance.incluyeEntrenamiento) {
      await alBorrarEntrenamiento?.call(persona);
    }
    Object? falloRastro;
    StackTrace? pilaRastro;
    if (alcance.incluyeBicicleta) {
      await alBorrarBicicleta?.call(
        persona,
        incluirMusica: alcance.incluyeMusica,
      );
      await _borrarClavesBiciDeLaCopiaLocal(persona);
    }
    if (alcance.incluyeMusica) {
      await alBorrarMusica?.call(persona);
    }
    if (alcance.borraLoCompartidoConLaPareja) {
      await alBorrarSalidaCompartida?.call(
        persona,
        revocar: alcance.retiraElModoPareja,
      );
    }
    if (alcance.borraRastroEnAgenda) {
      try {
        await alBorrarRastroBicicletaEnAgenda?.call(persona);
      } catch (e, pila) {
        // Lo demás del borrado sigue (y se encola); el error se avisa al final.
        falloRastro = e;
        pilaRastro = pila;
      }
    }
    if (alcance == AlcanceDeBorrado.todo) {
      await llaves.borrar(persona);
      await modos.borrar(persona);
      await sobres.olvidarEncolados(persona);
    }
    final c = cola;
    if (c != null) {
      await c.encolar(
        tipo: tipoColaBorrado,
        personaId: persona,
        carga: {'p_alcance': alcance.valor},
      );
    } else {
      await nube?.borrarMisDatos(alcance);
    }
    if (falloRastro != null) {
      Error.throwWithStackTrace(falloRastro, pilaRastro!);
    }
  }

  /// Quita de la copia local de Hábitos de [persona] las claves de la bicicleta
  /// ([prefijoClavesBiciEnCopiaLocal]) y deja las demás (B7-B1). Incluye la
  /// revisión pasada a más tarde (`bici_revision`, B7-B6): vive **solo** en este
  /// equipo, nunca sube, y se va con lo demás de la bicicleta. Si la copia no se
  /// puede leer, se borra entera: es mejor perderla que dejar lo de la bicicleta.
  Future<void> _borrarClavesBiciDeLaCopiaLocal(String persona) async {
    final clave = claveCopiaLocal(Modulo.habitos, persona);
    final String? texto;
    try {
      texto = await almacen.leer(clave);
    } catch (_) {
      await almacen.borrar(clave);
      return;
    }
    if (texto == null) return;
    Map<String, Object?> copia;
    try {
      copia = (jsonDecode(texto) as Map).cast<String, Object?>();
    } catch (_) {
      await almacen.borrar(clave);
      return;
    }
    final antes = copia.length;
    copia.removeWhere((k, _) => k.startsWith(prefijoClavesBiciEnCopiaLocal));
    if (copia.length == antes) return;
    if (copia.isEmpty) {
      await almacen.borrar(clave);
    } else {
      await almacen.escribir(clave, jsonEncode(copia));
    }
  }
}
