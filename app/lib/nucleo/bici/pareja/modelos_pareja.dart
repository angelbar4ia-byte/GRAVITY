/// Los tipos del **modo pareja o equipo de la bicicleta** (Fase 8, decisión D31;
/// migración `20261157000000_habitos_bici_pareja.sql`).
///
/// Se comparte **solo la salida planeada**: día, hora de inicio y duración
/// prevista, con el consentimiento de las dos personas y revocable. **Nunca**
/// ruta, lugar, distancia, desnivel, bicicleta ni contacto: ninguno de estos
/// tipos tiene un campo para eso y los errores no cargan datos.
library;

import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../sesion/errores_red.dart';

// ----------------------------------------------------------------- personas

/// Una persona del hogar con Hábitos: candidata a pareja o pareja vigente.
class PersonaPareja {
  const PersonaPareja({required this.id, required this.nombre});

  final String id;
  final String nombre;

  static PersonaPareja? desdeJson(Object? json) {
    if (json is! Map) return null;
    final id = json['persona_id'];
    final nombre = json['nombre'];
    if (id is! String || id.isEmpty) return null;
    return PersonaPareja(id: id, nombre: nombre is String ? nombre : '');
  }

  @override
  bool operator ==(Object other) =>
      other is PersonaPareja && other.id == id && other.nombre == nombre;

  @override
  int get hashCode => Object.hash(id, nombre);
}

/// Alguien que me concedió el permiso y aún no es mi pareja (esperando que yo
/// acepte). Se ve **al abrir** la bici: no hay aviso ni Realtime.
class OfertaPareja {
  const OfertaPareja({required this.persona, this.desde});

  final PersonaPareja persona;
  final DateTime? desde;

  String get id => persona.id;
  String get nombre => persona.nombre;
}

/// A quién le concedí yo el permiso (vigente, o esperando que acepte).
class ConcesionPropia {
  const ConcesionPropia({required this.persona, this.desde});

  final PersonaPareja persona;
  final DateTime? desde;

  String get id => persona.id;
  String get nombre => persona.nombre;
}

/// Mi estado del permiso `bici_salida` (`hab_pareja_estado`).
///
/// - [vigente]: las dos personas aceptaron y siguen con Hábitos.
/// - [pareja]: quién es, **solo si [vigente]**. Sin vínculo vigente no hay
///   nombre de pareja en ninguna parte.
/// - [miConcesion]: a quién se lo concedí (vigente o esperando).
/// - [ofertas]: quienes me lo concedieron y aún no son mi pareja.
class EstadoPareja {
  const EstadoPareja({
    required this.vigente,
    this.pareja,
    this.miConcesion,
    this.ofertas = const [],
  });

  /// Sin consentimiento de nadie.
  static const sinVinculo = EstadoPareja(vigente: false);

  final bool vigente;
  final PersonaPareja? pareja;
  final ConcesionPropia? miConcesion;
  final List<OfertaPareja> ofertas;

  /// Yo ya acepté, falta que la otra persona acepte.
  bool get esperandoALaOtraPersona => !vigente && miConcesion != null;

  /// Lee la respuesta de `hab_pareja_estado`. Lanza [FormatException] si no es
  /// un objeto (el servidor no debería mandar otra cosa).
  factory EstadoPareja.desdeJson(Object? json) {
    if (json is! Map) {
      throw const FormatException('La respuesta del estado no es válida.');
    }
    DateTime? fecha(Object? v) => v is String ? DateTime.tryParse(v) : null;
    final vigente = json['vigente'] == true;
    final pareja = vigente ? PersonaPareja.desdeJson(json['pareja']) : null;
    final mia = PersonaPareja.desdeJson(json['mi_concesion']);
    final ofertas = <OfertaPareja>[];
    final lista = json['ofertas'];
    if (lista is List) {
      for (final o in lista) {
        final p = PersonaPareja.desdeJson(o);
        if (p != null) {
          ofertas.add(
            OfertaPareja(persona: p, desde: fecha((o as Map)['desde'])),
          );
        }
      }
    }
    return EstadoPareja(
      // Un vínculo «vigente» sin saber quién es no sirve para nada.
      vigente: vigente && pareja != null,
      pareja: pareja,
      miConcesion: mia == null
          ? null
          : ConcesionPropia(
              persona: mia,
              desde: fecha((json['mi_concesion'] as Map)['desde']),
            ),
      ofertas: ofertas,
    );
  }
}

// ----------------------------------------------------------------- salidas

/// La salida planeada que **mi pareja** comparte conmigo (solo lectura). Solo
/// existe con el vínculo vigente; no se guarda en este equipo.
class SalidaDeLaPareja {
  const SalidaDeLaPareja({
    required this.fecha,
    required this.inicioMin,
    required this.duracionMin,
    required this.nombreDeLaPareja,
  });

  /// Día de la salida (sin hora).
  final DateTime fecha;

  /// Hora de inicio, en minutos desde la medianoche.
  final int inicioMin;

  /// Duración prevista, de 30 a 720 minutos.
  final int duracionMin;

  /// El nombre de la pareja **vigente** (la de este vínculo).
  final String nombreDeLaPareja;

  /// `HH:MM`.
  String get inicio => formatoHora(inicioMin);
}

/// La salida planeada que **yo** comparto (guardada en este equipo).
class SalidaCompartidaMia {
  const SalidaCompartidaMia({
    required this.fecha,
    required this.inicioMin,
    required this.duracionMin,
    required this.porCompartir,
  });

  final DateTime fecha;
  final int inicioMin;
  final int duracionMin;

  /// `true`: se planeó sin poder confirmar el vínculo; aún no se subió.
  final bool porCompartir;

  String get inicio => formatoHora(inicioMin);
}

/// `HH:MM` de [minutos] desde la medianoche.
String formatoHora(int minutos) =>
    '${(minutos ~/ 60).toString().padLeft(2, '0')}:'
    '${(minutos % 60).toString().padLeft(2, '0')}';

/// Minutos desde la medianoche de un `HH:MM` o `HH:MM:SS`; `null` si no es una
/// hora.
int? minutosDeHora(Object? v) {
  if (v is! String) return null;
  final m = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)(:[0-5]\d)?$').firstMatch(v);
  if (m == null) return null;
  return int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!);
}

/// `AAAA-MM-DD` de [f].
String fechaIsoPareja(DateTime f) =>
    '${f.year.toString().padLeft(4, '0')}-'
    '${f.month.toString().padLeft(2, '0')}-'
    '${f.day.toString().padLeft(2, '0')}';

// ------------------------------------------------------------------ errores

/// Qué salió mal con el modo pareja (los códigos son los del servidor).
enum TipoErrorPareja {
  /// Sin señal o sin respuesta del servidor.
  sinConexion,

  /// No hay sesión con el servidor (demostración, sesión cerrada).
  sinSesion,

  /// 42501: sin Hábitos en este hogar.
  sinPermiso,

  /// 22023: esa persona no puede ser tu pareja (o el permiso no es válido).
  parejaInvalida,

  /// 55000: falta el consentimiento de los dos («Activa el modo pareja»).
  noActivado,

  /// Cualquier otro error del servidor.
  otro,
}

/// Un error del modo pareja con un texto para la persona. Nunca carga datos
/// (ni nombres ni ids).
class ErrorPareja implements Exception {
  const ErrorPareja(this.tipo, this.mensaje, {this.codigo});

  final TipoErrorPareja tipo;
  final String mensaje;

  /// El código de PostgreSQL o PostgREST, si lo hubo.
  final String? codigo;

  static const sinSesion = ErrorPareja(
    TipoErrorPareja.sinSesion,
    'Entra con tu cuenta para usar el modo pareja.',
  );

  /// Traduce un error del cliente de Supabase.
  factory ErrorPareja.desde(Object error) {
    if (error is ErrorPareja) return error;
    if (error is PostgrestException) {
      return switch (error.code) {
        '42501' => const ErrorPareja(
          TipoErrorPareja.sinPermiso,
          'Tu cuenta no usa Hábitos en este hogar.',
          codigo: '42501',
        ),
        '22023' => const ErrorPareja(
          TipoErrorPareja.parejaInvalida,
          'Esa persona no puede ser tu pareja en Hábitos.',
          codigo: '22023',
        ),
        '55000' => const ErrorPareja(
          TipoErrorPareja.noActivado,
          'Activa el modo pareja: falta el consentimiento de los dos.',
          codigo: '55000',
        ),
        final codigo when _esDeRedPostgrest(codigo) => const ErrorPareja(
          TipoErrorPareja.sinConexion,
          'Sin conexión. Inténtalo con señal.',
        ),
        final codigo => ErrorPareja(
          TipoErrorPareja.otro,
          'El servidor no pudo atenderlo (${codigo ?? 'sin código'}).',
          codigo: codigo,
        ),
      };
    }
    if (esErrorDeRed(error) ||
        error is SocketException ||
        error is TimeoutException ||
        error is http.ClientException) {
      return const ErrorPareja(
        TipoErrorPareja.sinConexion,
        'Sin conexión. Inténtalo con señal.',
      );
    }
    return const ErrorPareja(
      TipoErrorPareja.otro,
      'No se pudo completar. Inténtalo otra vez.',
    );
  }

  static bool _esDeRedPostgrest(String? codigo) {
    if (codigo == null) return false;
    if (codigo.startsWith('PGRST0') || codigo.startsWith('PGRST3')) return true;
    final http = codigo.length == 3 ? int.tryParse(codigo) : null;
    return http != null && (http >= 500 || http == 408 || http == 429);
  }

  @override
  String toString() => 'ErrorPareja(${tipo.name}): $mensaje';
}
