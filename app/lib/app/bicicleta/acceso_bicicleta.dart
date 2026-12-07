/// Acceso a «Bicicleta» (Fase 8, B3; spec `fase-8-habitos-bicicleta.md` 6.1 y
/// 7): destinos, rutas y qué ve cada equipo. **Puro** (sin widgets): lo usa el
/// router para decidir y las pruebas.
///
/// Las pantallas B1 a B9 viven **dentro de Hábitos** (`/habitos/bicicleta/…`) y
/// por eso heredan la regla de Hábitos: solo dueño, coadministrador y familiar
/// (cada quien lo **suyo**); cuidador, Hogar (Casa) y la cuenta maestra no ven
/// nada (`puedeUsarHabitos`, que ya aplica el router, CA-B-28).
///
/// Encima, [biciDisponibleEn] recorta por **equipo** (matriz de 6.1; lo de
/// ubicación sale de `visibilidadBici` del dominio):
///
/// | | teléfono | laptop | tablet personal | tablet pública |
/// |---|---|---|---|---|
/// | B1 Hoy (entrada) | sí | sí | sí | sí (con nombre y PIN, sin ruta ni contacto) |
/// | B2, B3, B4, B5, B7, B9 | sí | sí | sí | no |
/// | B6 Rutas guardadas | sí (solo donde se escribieron) | **no** | solo este equipo | **nunca** |
/// | B8 Seguridad y contacto | sí (el contacto solo aquí) | solo los textos | solo este equipo | **nunca** |
///
/// B10 (en vivo) y B11 (resumen con mapa) son la V2, **no aprobada**: no tienen
/// ruta.
library;

import '../../nucleo/avisos/repositorio_avisos.dart' show TipoEquipoAvisos;
import '../../nucleo/bici/ubicacion_local.dart';
import '../../nucleo/contratos/rutas.dart';

/// Las nueve pantallas de la V1 (6.1).
enum DestinoBici {
  /// B1 · «Bicicleta»: la entrada (tarjeta de Hoy, viernes y sábado).
  hoy('bicicleta', 'Bicicleta', 'B1'),

  /// B2 · Planear la salida.
  planear('bicicleta/planear', 'Planear la salida', 'B2'),

  /// B3 · Preparación (viernes y antes de salir).
  preparacion('bicicleta/preparacion', 'Preparación', 'B3'),

  /// B4 · Registro de la salida y cronómetro.
  salida('bicicleta/salida', 'Registro de la salida', 'B4'),

  /// B5 · Historial.
  historial('bicicleta/historial', 'Historial', 'B5'),

  /// B6 · Rutas guardadas a mano (solo en este equipo; FLAG_SECURE y modo
  /// privado).
  rutas('bicicleta/rutas', 'Rutas guardadas', 'B6'),

  /// B7 · Mi bici y mantenimiento.
  miBici('bicicleta/mi-bici', 'Mi bici y mantenimiento', 'B7'),

  /// B8 · Seguridad y contacto (el contacto solo en este equipo; FLAG_SECURE y
  /// modo privado).
  seguridad('bicicleta/seguridad', 'Seguridad y contacto', 'B8'),

  /// B9 · Ajustes de la bicicleta.
  ajustes('bicicleta/ajustes', 'Ajustes de la bicicleta', 'B9');

  const DestinoBici(this.rutaRelativa, this.titulo, this.codigo);

  /// Ruta relativa a `/habitos` (como `rutasHabitos`).
  final String rutaRelativa;
  final String titulo;

  /// B1 … B9 (el número de la pantalla en la especificación).
  final String codigo;

  /// Ruta completa (`/habitos/bicicleta/…`).
  String get ruta => '${Rutas.habitos}/$rutaRelativa';

  /// ¿Muestra rutas o el contacto de emergencia (ubicación)? Lleva FLAG_SECURE y
  /// se oculta en modo privado.
  bool get llevaUbicacion => this == rutas || this == seguridad;

  /// ¿Va con `FLAG_SECURE` (sin capturas ni vista previa en «recientes») y se
  /// oculta en modo privado? Además de B6 y B8, **Planear (B2)**, que muestra el
  /// nombre de la ruta elegida, y **Ajustes (B9)**, que muestra y deja editar
  /// los enlaces de mapa y de clima (pueden llevar coordenadas). Decisión del
  /// dueño (7/dic/2026, revisión B7-M4). No cambia dónde existe cada pantalla
  /// ni lo que hace la tablet de la casa: eso sigue con [llevaUbicacion].
  bool get protegeCaptura => llevaUbicacion || this == planear || this == ajustes;
}

/// Rutas con nombre, para quien navega (Hoy, GRAVITY, B5).
abstract final class RutasBicicleta {
  static String get hoy => DestinoBici.hoy.ruta;
  static String get rutas => DestinoBici.rutas.ruta;
  static String get seguridad => DestinoBici.seguridad.ruta;
}

/// El destino de [ubicacion] (ruta completa, con o sin barra final), o `null`
/// si no es una pantalla de «Bicicleta».
DestinoBici? destinoBiciDeRuta(String ubicacion) {
  final limpia = ubicacion.length > 1 && ubicacion.endsWith('/')
      ? ubicacion.substring(0, ubicacion.length - 1)
      : ubicacion;
  for (final d in DestinoBici.values) {
    if (d.ruta == limpia) return d;
  }
  return null;
}

/// `true` si [ubicacion] es una pantalla con rutas, contacto o enlaces de mapa
/// (B2, B6, B8 o B9): sin capturas y oculta en modo privado.
bool esRutaDeUbicacionBici(String ubicacion) =>
    destinoBiciDeRuta(ubicacion)?.protegeCaptura ?? false;

/// ¿Esa pantalla existe en ese equipo? (matriz de 6.1; ver la cabecera).
bool biciDisponibleEn(DestinoBici destino, TipoEquipoAvisos equipo) {
  final publica = equipo == TipoEquipoAvisos.tabletPublica;
  return switch (destino) {
    // La entrada está en todos (la tarjeta de Hoy, sin ruta ni contacto en la
    // tablet pública).
    DestinoBici.hoy => true,
    // Las rutas solo donde hay llave local de la persona: no en la laptop ni en
    // la tablet pública.
    DestinoBici.rutas => equipoAdmiteUbicacion(equipo),
    // Planear, registrar después, revisar y ajustar: no en la tablet pública.
    // En la laptop, Seguridad solo muestra los textos (sin contacto).
    DestinoBici.planear ||
    DestinoBici.preparacion ||
    DestinoBici.salida ||
    DestinoBici.historial ||
    DestinoBici.miBici ||
    DestinoBici.seguridad ||
    DestinoBici.ajustes => !publica,
  };
}

/// En la laptop, B8 muestra **solo los textos** de seguridad (el contacto y el
/// número de la persona no están en ese equipo).
bool biciSoloTextosEn(DestinoBici destino, TipoEquipoAvisos equipo) =>
    destino == DestinoBici.seguridad && !equipoAdmiteUbicacion(equipo);
