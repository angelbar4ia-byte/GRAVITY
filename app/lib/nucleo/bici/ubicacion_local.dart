/// **Ubicación de la bicicleta: solo en el dispositivo** (spec
/// `fase-8-habitos-bicicleta.md` 5.1, 7, 7.1 y 7.2; decisión D-B, CA-B-18,
/// CA-B-25, CA-B-33 y CA-B-46).
///
/// Las **rutas guardadas a mano**, sus **enlaces**, el **contacto de
/// emergencia**, los enlaces de mapa y de clima y el **vínculo salida↔ruta** (y,
/// en la V2, los trazos) son el cuarto tipo sensible,
/// [TipoSensible.ubicacionLocal]:
///
/// - Se guardan en el almacén de sobres de Hábitos, cifrados con la **llave
///   local** de la persona (nunca la maestra), sin modo y sin nube. El servidor
///   tampoco lo admite (`hab_sobres.tipo`, `supabase/tests/131`).
/// - **Nada los envía:** no hay cola, subida diferida, tabla ni función del
///   servidor para ellos; la salida del servidor **no se enlaza con ninguna
///   ruta** (PB-04). Activar la nube de `habitos_sensibles` o `diario_oracion`
///   no los toca ([TipoSensible.enNube]).
/// - **Solo donde hay una llave local de la persona y sentido de salir:** el
///   teléfono y la tablet personal ([equipoAdmiteUbicacion], que sale de
///   `visibilidadBici` del dominio). La **laptop** («tus rutas y tu contacto
///   están solo en tu teléfono») y la **tablet pública** ni las muestran ni las
///   guardan.
/// - **Se pueden borrar** una por una ([quitarRuta]) o todas ([borrarTodo], que
///   usa «Borrar mis datos» con los alcances `bicicleta` y `todo`). Al quitar
///   una ruta se quitan también sus vínculos; no queda tumba con datos.
/// - Ningún error ni registro lleva el contenido (R6): las excepciones de este
///   archivo no cargan datos.
/// - **No lee la libreta de contactos ni envía nada:** guardar un contacto es
///   escribir su nombre y su número a mano.
library;

import 'dart:typed_data';

import 'package:habitos_dominio/habitos_dominio.dart';

import '../avisos/repositorio_avisos.dart' show TipoEquipoAvisos;
import '../sensibles/llaves_habitos.dart';
import '../sensibles/sobres.dart';
import '../sensibles/subida_diferida.dart' show ModosLocales;

/// Clave del documento con las rutas, el contacto y los enlaces de una persona.
const claveDocumentoUbicacion = 'ubicacion';

/// Clave del documento con los vínculos salida↔ruta (aparte, porque crecen con
/// las salidas y un sobre cifrado tiene tope de 64 KB).
const claveDocumentoVinculos = 'vinculos';

/// Clase de cada elemento del documento.
const claseRuta = 'ruta';
const claseContacto = 'contacto';
const claseEnlaces = 'enlaces';
const claseSalidaRuta = 'salida_ruta';

/// Id fijo de los elementos únicos.
const _idContacto = 'contacto';
const _idEnlaces = 'enlaces';

/// Hasta cuántas rutas guarda un equipo (un sobre cifrado pasa de 64 KB con
/// muchas más).
const maximoRutasLocales = 50;

/// Hasta cuántos vínculos salida↔ruta se recuerdan; al pasarlos se olvidan los
/// más viejos.
const maximoVinculosLocales = 200;

/// Hasta cuántos tramos lleva una ruta (7.1).
const maximoTramosPorRuta = 12;

/// El equipo de la bicicleta que corresponde a una clase de equipo de avisos.
EquipoBici equipoBiciDe(TipoEquipoAvisos tipo) => switch (tipo) {
  TipoEquipoAvisos.telefono => EquipoBici.celular,
  TipoEquipoAvisos.tabletPersonal => EquipoBici.tabletPersonal,
  TipoEquipoAvisos.laptop => EquipoBici.laptop,
  TipoEquipoAvisos.tabletPublica => EquipoBici.tabletPublica,
};

/// ¿Este equipo guarda y muestra rutas y contacto? Teléfono y tablet personal
/// (donde la persona tiene su llave local); **no** la laptop ni la tablet
/// pública. Es lo que dice `visibilidadBici` del dominio (6.1, 7.1).
bool equipoAdmiteUbicacion(TipoEquipoAvisos tipo) {
  final v = visibilidadBici(equipoBiciDe(tipo));
  return v.rutas && v.contacto;
}

/// Este equipo no admite rutas ni contacto (laptop o tablet pública). No lleva
/// datos.
class UbicacionNoDisponible implements Exception {
  const UbicacionNoDisponible();

  @override
  String toString() => 'Las rutas y el contacto están solo en tu teléfono.';
}

/// La ruta, el contacto o los enlaces no cumplen las reglas. Dice qué campo,
/// nunca su valor.
class UbicacionInvalida implements Exception {
  const UbicacionInvalida(this.campo);

  final String campo;

  @override
  String toString() => 'Dato de ubicación no válido: $campo.';
}

/// Se llegó al tope de rutas de este equipo.
class UbicacionLlena implements Exception {
  const UbicacionLlena();

  @override
  String toString() => 'Ya hay $maximoRutasLocales rutas guardadas.';
}

// ---------------------------------------------------------------- modelos

/// Superficie de un tramo.
const superficiesDeTramo = {'calle', 'ciclovia', 'terreno'};

/// Superficie de la ruta completa.
const superficiesDeRuta = {'calle', 'terreno', 'mixta'};

class TramoRuta {
  const TramoRuta({required this.superficie, required this.metros});

  final String superficie;
  final int metros;

  Map<String, Object?> aMapa() => {'superficie': superficie, 'metros': metros};
}

/// Una ruta guardada a mano (7.1, F-B6). Solo el nombre es obligatorio.
class RutaLocal {
  const RutaLocal({
    required this.id,
    required this.nombre,
    this.superficie,
    this.distanciaM,
    this.desnivelM,
    this.tiempoEstMin,
    this.dificultad,
    this.tramos = const [],
    this.enlace,
    this.favorita = false,
    this.nota,
  });

  final String id;

  /// De 1 a 60 caracteres.
  final String nombre;

  /// `calle`, `terreno` o `mixta`.
  final String? superficie;

  /// Metros (0 a 1 000 000) que escribe la persona.
  final int? distanciaM;
  final int? desnivelM;
  final int? tiempoEstMin;

  /// 1 a 5.
  final int? dificultad;
  final List<TramoRuta> tramos;

  /// Un enlace `https` (hasta 500) a la ruta en la app de mapas de la persona.
  /// Puede llevar coordenadas: por eso vive solo en el equipo.
  final String? enlace;
  final bool favorita;

  /// Hasta 200 caracteres.
  final String? nota;

  /// Los campos que no cumplen las reglas (vacío = válida). Solo nombres.
  List<String> errores() {
    final e = <String>[];
    if (id.isEmpty) e.add('id');
    if (nombre.trim().isEmpty || nombre.length > 60) e.add('nombre');
    if (superficie != null && !superficiesDeRuta.contains(superficie)) {
      e.add('superficie');
    }
    bool fuera(int? v, int min, int max) => v != null && (v < min || v > max);
    if (fuera(distanciaM, 0, 1000000)) e.add('distancia_m');
    if (fuera(desnivelM, 0, 20000)) e.add('desnivel_m');
    if (fuera(tiempoEstMin, 1, 1440)) e.add('tiempo_est_min');
    if (fuera(dificultad, 1, 5)) e.add('dificultad');
    if (tramos.length > maximoTramosPorRuta) e.add('tramos');
    for (final t in tramos) {
      if (!superficiesDeTramo.contains(t.superficie) ||
          t.metros < 0 ||
          t.metros > 1000000) {
        e.add('tramos');
        break;
      }
    }
    if (enlace != null && !_enlaceHttps(enlace!, 500)) e.add('enlace');
    if (nota != null && nota!.length > 200) e.add('nota');
    return e;
  }

  bool get valida => errores().isEmpty;

  /// Lo que va dentro del elemento cifrado.
  Map<String, Object?> aMapaLocal() => {
    'nombre': nombre,
    'superficie': superficie,
    'distancia_m': distanciaM,
    'desnivel_m': desnivelM,
    'tiempo_est_min': tiempoEstMin,
    'dificultad': dificultad,
    'tramos': [for (final t in tramos) t.aMapa()],
    'enlace': enlace,
    'favorita': favorita,
    'nota': nota,
  };

  static RutaLocal deMapaLocal(String id, Map<String, Object?> m) => RutaLocal(
    id: id,
    nombre: m['nombre']! as String,
    superficie: m['superficie'] as String?,
    distanciaM: m['distancia_m'] as int?,
    desnivelM: m['desnivel_m'] as int?,
    tiempoEstMin: m['tiempo_est_min'] as int?,
    dificultad: m['dificultad'] as int?,
    tramos: [
      for (final t in (m['tramos'] as List? ?? const []))
        TramoRuta(
          superficie: (t as Map)['superficie']! as String,
          metros: t['metros']! as int,
        ),
    ],
    enlace: m['enlace'] as String?,
    favorita: (m['favorita'] as bool?) ?? false,
    nota: m['nota'] as String?,
  );
}

/// El contacto de confianza (7.2). **Solo se usa con un toque** de la persona
/// para llamar o abrir un mensaje; la app no envía nada por sí sola.
class ContactoLocal {
  const ContactoLocal({
    required this.nombre,
    required this.telefono,
    this.mensaje,
  });

  /// De 1 a 60 caracteres.
  final String nombre;

  /// De 3 a 20 caracteres: dígitos, `+`, espacios, guiones y paréntesis.
  final String telefono;

  /// Plantilla propia del mensaje (hasta 200). Si falta, se usa el del
  /// dominio (`TextoAvisoBici.avisoRegreso`).
  final String? mensaje;

  List<String> errores() => [
    if (nombre.trim().isEmpty || nombre.length > 60) 'nombre',
    if (!telefonoValido(telefono)) 'telefono',
    if (mensaje != null && mensaje!.length > 200) 'mensaje',
  ];

  bool get valido => errores().isEmpty;

  Map<String, Object?> aMapaLocal() => {
    'nombre': nombre,
    'telefono': telefono,
    'mensaje': mensaje,
  };

  static ContactoLocal deMapaLocal(Map<String, Object?> m) => ContactoLocal(
    nombre: m['nombre']! as String,
    telefono: m['telefono']! as String,
    mensaje: m['mensaje'] as String?,
  );
}

final _telefono = RegExp(r'^\+?[0-9 ()./-]{3,20}$');

/// ¿Es un número que se puede marcar? De 3 a 20 caracteres de teléfono y al
/// menos 3 dígitos.
bool telefonoValido(String t) =>
    _telefono.hasMatch(t.trim()) &&
    RegExp(r'\d').allMatches(t).length >= 3 &&
    t.trim().length <= 20;

/// Los enlaces de mapa y de clima de la persona (`https`).
class EnlacesLocales {
  const EnlacesLocales({this.clima, this.mapa});

  final String? clima;
  final String? mapa;

  bool get vacio => clima == null && mapa == null;

  List<String> errores() => [
    if (clima != null && !_enlaceHttps(clima!, 500)) 'clima',
    if (mapa != null && !_enlaceHttps(mapa!, 500)) 'mapa',
  ];

  Map<String, Object?> aMapaLocal() => {'clima': clima, 'mapa': mapa};

  static EnlacesLocales deMapaLocal(Map<String, Object?> m) =>
      EnlacesLocales(clima: m['clima'] as String?, mapa: m['mapa'] as String?);
}

bool _enlaceHttps(String t, int maximo) => validarEnlace(
  t,
  permitidos: const {EsquemaEnlace.https},
  maxLargo: maximo,
).valido;

/// Qué se pudo leer de la ubicación en este equipo.
class LecturaUbicacion {
  const LecturaUbicacion({
    this.rutas = const [],
    this.contacto,
    this.enlaces = const EnlacesLocales(),
    this.rutaDeSalida = const {},
    this.enEsteEquipo = true,
    this.bloqueada = false,
  });

  final List<RutaLocal> rutas;
  final ContactoLocal? contacto;
  final EnlacesLocales enlaces;

  /// `salida_id → ruta_id`.
  final Map<String, String> rutaDeSalida;

  /// `false` si este equipo no las admite (laptop o tablet pública): la
  /// pantalla dice «Tus rutas y tu contacto están solo en tu teléfono».
  final bool enEsteEquipo;

  /// `true` si hay llave pero aún no se abre (tablet personal sin el PIN).
  final bool bloqueada;

  RutaLocal? rutaPorId(String id) {
    for (final r in rutas) {
      if (r.id == id) return r;
    }
    return null;
  }

  /// La ruta con la que se registró [salidaId], si se recuerda.
  RutaLocal? rutaDeLaSalida(String salidaId) {
    final id = rutaDeSalida[salidaId];
    return id == null ? null : rutaPorId(id);
  }
}

// --------------------------------------------------------------- servicio

class UbicacionLocal {
  UbicacionLocal({
    required this.llaves,
    required this.sobres,
    required this.modos,
    required this.persona,
    required this.equipoLaAdmite,
    DateTime Function()? ahora,
  }) : _ahora = ahora ?? DateTime.now;

  final LlavesHabitos llaves;
  final AlmacenDeSobres sobres;
  final ModosLocales modos;
  final String persona;

  /// ¿Este equipo admite ubicación? ([equipoAdmiteUbicacion])
  final bool Function() equipoLaAdmite;
  final DateTime Function() _ahora;

  static const _tipo = TipoSensible.ubicacionLocal;

  /// Las llaves de este tipo: siempre las locales.
  Future<(Uint8List, Uint8List)?> _llaves() async {
    final modo = await modos.modo(persona, _tipo);
    final tipo = await llaves.llaveDeTipo(persona, _tipo, modo);
    final ids = await llaves.llaveDeIds(persona, modo);
    return tipo == null || ids == null ? null : (tipo, ids);
  }

  Future<(Sobre, DocumentoSensible)?> _abrir(
    Uint8List llaveTipo,
    String id,
  ) async {
    final sobre = await sobres.leer(persona, id);
    if (sobre == null) return null;
    final m = descifrarDocumento(
      llaveDeTipo: llaveTipo,
      persona: persona,
      sobre: sobre,
    );
    if (m == null) return null;
    return (
      sobre,
      DocumentoSensible.deJson((m['doc']! as Map).cast<String, Object?>()),
    );
  }

  /// Lee la ubicación. En un equipo que no la admite, o con la llave aún
  /// bloqueada, devuelve la lectura vacía con su motivo (no lanza).
  Future<LecturaUbicacion> leer() async {
    if (!equipoLaAdmite()) return const LecturaUbicacion(enEsteEquipo: false);
    final Uint8List llaveTipo;
    final Uint8List llaveIds;
    try {
      final k = await _llaves();
      if (k == null) return const LecturaUbicacion();
      (llaveTipo, llaveIds) = k;
    } on LlaveBloqueada {
      return const LecturaUbicacion(bloqueada: true);
    } on LlaveNoPermitida {
      return const LecturaUbicacion(enEsteEquipo: false);
    }
    final principal = await _abrir(
      llaveTipo,
      LlavesHabitos.idOpaco(llaveIds, _tipo, claveDocumentoUbicacion),
    );
    final vinculos = await _abrir(
      llaveTipo,
      LlavesHabitos.idOpaco(llaveIds, _tipo, claveDocumentoVinculos),
    );
    final rutas = <RutaLocal>[];
    ContactoLocal? contacto;
    var enlaces = const EnlacesLocales();
    for (final e in principal?.$2.elementos.values ?? <ElementoDoc>[]) {
      if (e.eliminado) continue;
      try {
        switch (e.clase) {
          case claseRuta:
            rutas.add(RutaLocal.deMapaLocal(e.id, e.datos));
          case claseContacto:
            contacto = ContactoLocal.deMapaLocal(e.datos);
          case claseEnlaces:
            enlaces = EnlacesLocales.deMapaLocal(e.datos);
        }
      } catch (_) {
        // Un elemento dañado se omite; no rompe la lectura.
      }
    }
    rutas.sort((a, b) {
      if (a.favorita != b.favorita) return a.favorita ? -1 : 1;
      return a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase());
    });
    return LecturaUbicacion(
      rutas: rutas,
      contacto: contacto,
      enlaces: enlaces,
      rutaDeSalida: {
        for (final e in vinculos?.$2.elementos.values ?? <ElementoDoc>[])
          if (!e.eliminado && e.clase == claseSalidaRuta)
            e.datos['salida_id']! as String: e.datos['ruta_id']! as String,
      },
    );
  }

  void _exigirEquipo() {
    if (!equipoLaAdmite()) throw const UbicacionNoDisponible();
  }

  // ------------------------------------------------------------------ rutas

  /// Agrega o reemplaza una ruta. Lanza [UbicacionNoDisponible] en un equipo
  /// que no las admite, [UbicacionInvalida] si no cumple las reglas y
  /// [UbicacionLlena] al pasar de [maximoRutasLocales].
  Future<void> guardarRuta(RutaLocal ruta) async {
    _exigirEquipo();
    final errores = ruta.errores();
    if (errores.isNotEmpty) throw UbicacionInvalida(errores.first);
    await _modificar(claveDocumentoUbicacion, (doc) {
      final existe = doc.containsKey(ruta.id);
      final cuantas = doc.values.where((e) => e.clase == claseRuta).length;
      if (!existe && cuantas >= maximoRutasLocales) throw const UbicacionLlena();
      doc[ruta.id] = _elemento(ruta.id, claseRuta, ruta.aMapaLocal());
    });
  }

  /// Quita una ruta (sin tumba) y los vínculos que la usan.
  Future<void> quitarRuta(String id) async {
    _exigirEquipo();
    await _modificar(claveDocumentoUbicacion, (doc) {
      if (doc[id]?.clase == claseRuta) doc.remove(id);
    });
    await _modificar(claveDocumentoVinculos, (doc) {
      doc.removeWhere(
        (_, e) => e.clase == claseSalidaRuta && e.datos['ruta_id'] == id,
      );
    });
  }

  // --------------------------------------------------------------- contacto

  Future<void> guardarContacto(ContactoLocal contacto) async {
    _exigirEquipo();
    final errores = contacto.errores();
    if (errores.isNotEmpty) throw UbicacionInvalida(errores.first);
    await _modificar(claveDocumentoUbicacion, (doc) {
      doc[_idContacto] = _elemento(
        _idContacto,
        claseContacto,
        contacto.aMapaLocal(),
      );
    });
  }

  Future<void> quitarContacto() async {
    _exigirEquipo();
    await _modificar(claveDocumentoUbicacion, (doc) => doc.remove(_idContacto));
  }

  // --------------------------------------------------------------- enlaces

  /// Guarda los enlaces de mapa y de clima; con ambos vacíos los quita.
  Future<void> guardarEnlaces(EnlacesLocales enlaces) async {
    _exigirEquipo();
    final errores = enlaces.errores();
    if (errores.isNotEmpty) throw UbicacionInvalida(errores.first);
    await _modificar(claveDocumentoUbicacion, (doc) {
      if (enlaces.vacio) {
        doc.remove(_idEnlaces);
      } else {
        doc[_idEnlaces] = _elemento(
          _idEnlaces,
          claseEnlaces,
          enlaces.aMapaLocal(),
        );
      }
    });
  }

  // --------------------------------------------------------------- vínculos

  /// Recuerda con qué ruta se hizo [salidaId] (solo en este equipo, PB-04).
  /// Pasados [maximoVinculosLocales] se olvidan los más viejos.
  Future<void> vincularSalida(String salidaId, String rutaId) async {
    _exigirEquipo();
    if (salidaId.isEmpty || rutaId.isEmpty) {
      throw const UbicacionInvalida('vinculo');
    }
    await _modificar(claveDocumentoVinculos, (doc) {
      final id = 'sr:$salidaId';
      doc[id] = _elemento(id, claseSalidaRuta, {
        'salida_id': salidaId,
        'ruta_id': rutaId,
      });
      if (doc.length > maximoVinculosLocales) {
        final porEdad = doc.values.toList()
          ..sort((a, b) => a.modificadoEn.compareTo(b.modificadoEn));
        for (final e in porEdad.take(doc.length - maximoVinculosLocales)) {
          doc.remove(e.id);
        }
      }
    });
  }

  Future<void> desvincularSalida(String salidaId) async {
    _exigirEquipo();
    await _modificar(
      claveDocumentoVinculos,
      (doc) => doc.remove('sr:$salidaId'),
    );
  }

  /// Borra **toda** la ubicación de este equipo (Mis datos › borrar). Funciona
  /// en cualquier equipo: no necesita llave.
  Future<int> borrarTodo() => sobres.borrar(persona, tipo: _tipo);

  // ---------------------------------------------------------------- interno

  ElementoDoc _elemento(String id, String clase, Map<String, Object?> datos) =>
      ElementoDoc(
        id: id,
        clase: clase,
        modificadoEn: _ahora().millisecondsSinceEpoch,
        datos: datos,
      );

  /// Lee el documento [clave], aplica [cambio] sobre sus elementos y lo vuelve
  /// a guardar cifrado. Es local: no hay otro equipo con quien fusionar, así
  /// que lo quitado se quita de verdad (sin tumba).
  Future<void> _modificar(
    String clave,
    void Function(Map<String, ElementoDoc> elementos) cambio,
  ) async {
    final k = await _llaves();
    if (k == null) throw StateError('Sin llave en este equipo.');
    final (llaveTipo, llaveIds) = k;
    final id = LlavesHabitos.idOpaco(llaveIds, _tipo, clave);
    final actual = await _abrir(llaveTipo, id);
    final elementos = {
      for (final e in actual?.$2.elementos.values ?? <ElementoDoc>[])
        if (!e.eliminado) e.id: e,
    };
    cambio(elementos);
    final doc = DocumentoSensible(elementos);
    final sobre = cifrarDocumento(
      llaveDeTipo: llaveTipo,
      llaveDeIds: llaveIds,
      persona: persona,
      tipo: _tipo,
      claveDoc: clave,
      documento: {'clave': clave, 'doc': doc.aJson()},
      revisionAnterior: actual?.$1.revision ?? 0,
    );
    await sobres.guardar(persona, sobre);
  }
}
