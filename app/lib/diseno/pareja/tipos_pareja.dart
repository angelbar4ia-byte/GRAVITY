/// Tipos de **presentación** del modo pareja: datos ya calculados que la
/// pantalla entrega a los componentes. No importan la plataforma ni el
/// dominio: quien arma la pantalla convierte `ModoPareja`, `OfertaPareja` y
/// `SalidaDeLaPareja` a estos tipos simples.
library;

import 'package:flutter/foundation.dart';

import '../formato.dart';

/// En qué fase está el modo pareja en este equipo. Son las mismas seis fases
/// de `FaseModoPareja` (plataforma), con el mismo nombre y significado.
enum FasePareja {
  /// Este equipo no muestra el modo pareja: **no se dibuja nada**.
  noDisponible,

  /// No se pudo consultar: se dice sin suponer nada.
  sinConexion,

  /// Sin consentimiento de nadie: la salida se queda para mí.
  apagado,

  /// Yo ya acepté; falta que la otra persona acepte.
  esperando,

  /// Alguien me ofreció y yo aún no acepto.
  conOferta,

  /// Las dos aceptaron: se comparte mi salida planeada y veo la de mi pareja.
  activo,
}

/// Una persona que me ofreció compartir (o a quien yo puedo ofrecer): solo
/// `id` y `nombre`. El nombre de la **pareja vigente** viaja aparte
/// (`nombreDeLaPareja`) y solo existe con el vínculo vigente.
@immutable
class OfertaParejaVista {
  const OfertaParejaVista({required this.id, required this.nombre});

  final String id;
  final String nombre;

  @override
  bool operator ==(Object other) =>
      other is OfertaParejaVista && other.id == id && other.nombre == nombre;

  @override
  int get hashCode => Object.hash(id, nombre);
}

/// Una salida planeada compartida: la de mi pareja (solo lectura) o la mía
/// ([porCompartir] si aún no pudo subirse por falta de señal). **Solo** día,
/// hora de inicio y duración prevista: no hay campo para ruta, lugar,
/// distancia, bicicleta ni contacto.
@immutable
class SalidaParejaVista {
  const SalidaParejaVista({
    required this.fecha,
    required this.inicioMin,
    required this.duracionMin,
    this.nombre,
    this.porCompartir = false,
  });

  /// Día de la salida (sin hora).
  final DateTime fecha;

  /// Hora de inicio, en minutos desde la medianoche (8:00 = 480).
  final int inicioMin;

  /// Duración prevista, en minutos.
  final int duracionMin;

  /// Quién sale: el nombre de la pareja **vigente**; `null` en la mía.
  final String? nombre;

  /// Solo en mi salida: se planeó sin poder confirmar el vínculo y aún no se
  /// envió. Se manda sola al volver la señal.
  final bool porCompartir;

  /// «8:00» (sin cero a la izquierda en la hora).
  String get horaTexto => textoHoraPareja(inicioMin);

  /// «unas 4 h», «unas 2 h 30 min», «unos 90 min».
  String get duracionTexto => textoDuracionPareja(duracionMin);

  /// «hoy», «mañana», «el sábado» (dentro de la semana) o «el sábado 12 de
  /// diciembre» (más lejos), visto desde [hoy].
  String cuando(DateTime hoy) => textoCuandoPareja(fecha, hoy);
}

/// «8:00», «13:05»: la hora de inicio como la lee una persona.
String textoHoraPareja(int minutosDesdeMedianoche) {
  final h = (minutosDesdeMedianoche ~/ 60) % 24;
  final m = minutosDesdeMedianoche % 60;
  return '$h:${m.toString().padLeft(2, '0')}';
}

/// «unas 4 h», «unas 2 h 30 min», «unos 90 min» (de 120 min para arriba va en
/// horas; antes, en minutos, para no decir «unas 1 h»).
String textoDuracionPareja(int minutos) {
  if (minutos < 120) return 'unos $minutos min';
  final h = minutos ~/ 60;
  final m = minutos % 60;
  return m == 0 ? 'unas $h h' : 'unas $h h $m min';
}

/// «hoy», «mañana», «el sábado» o «el sábado 12 de diciembre».
String textoCuandoPareja(DateTime fecha, DateTime hoy) {
  final dia = DateTime(fecha.year, fecha.month, fecha.day);
  final base = DateTime(hoy.year, hoy.month, hoy.day);
  final dias = dia.difference(base).inDays;
  if (dias == 0) return 'hoy';
  if (dias == 1) return 'mañana';
  final larga = fechaLarga(dia);
  final nombreDia = larga.substring(0, larga.indexOf(' ')).toLowerCase();
  if (dias > 1 && dias < 7) return 'el $nombreDia';
  final resto = larga.substring(larga.indexOf(' ') + 1);
  return 'el $nombreDia $resto';
}
