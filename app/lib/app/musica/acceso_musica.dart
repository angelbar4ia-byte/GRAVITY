/// Acceso a «Música» (Fase 8, M3; spec `fase-8-musica.md` 6.1, 7.2, PM-01 y PM-09;
/// CA-M-20): destinos, rutas y **quién y en qué equipo** la ve. **Puro** (sin
/// widgets ni proveedores): lo usa el router para decidir y las pruebas.
///
/// Música vive **dentro de Hábitos** (`/habitos/musica…`): hereda la regla de
/// Hábitos (`puedeUsarHabitos`): solo dueño, coadministrador y familiar, cada
/// quien con lo **suyo**; cuidador, Hogar (Casa) y la cuenta maestra no ven nada.
///
/// Encima, [musicaDisponibleEn] recorta por **equipo**:
///
/// | | teléfono | laptop | tablet personal | tablet pública |
/// |---|---|---|---|---|
/// | M1 Música, M2 agregar, M3 hoja, M4 ajustes, M5 botón | sí | sí (principal) | sí | **no** |
///
/// **La tablet pública no tiene música: ni con nombre y PIN** (las listas son
/// personales y el equipo es compartido). Para ese equipo, [AccesoMusica] dice
/// que no: nada se consulta ni se muestra.
library;

import '../../nucleo/avisos/repositorio_avisos.dart' show TipoEquipoAvisos;
import '../../nucleo/contratos/roles.dart';
import '../../nucleo/contratos/rutas.dart';
import '../../nucleo/permisos/permisos.dart' show puedeUsarHabitos;

/// Las pantallas de la V1 que tienen ruta (M3, la hoja, y M5, el botón, viven
/// dentro de otras pantallas).
enum DestinoMusica {
  /// M1 · «Música»: las listas por actividad.
  lista('musica', 'Música', 'M1'),

  /// M2 · Agregar o editar una lista. El parámetro `?actividad=` solo
  /// **preselecciona** la actividad.
  agregar('musica/agregar', 'Agregar una lista', 'M2'),

  /// M4 · Ajustes › Música.
  ajustes('musica/ajustes', 'Ajustes de la música', 'M4');

  const DestinoMusica(this.rutaRelativa, this.titulo, this.codigo);

  /// Ruta relativa a `/habitos` (como `rutasHabitos`).
  final String rutaRelativa;
  final String titulo;

  /// M1, M2 o M4 (el número de la pantalla en la especificación).
  final String codigo;

  /// Ruta completa (`/habitos/musica…`).
  String get ruta => '${Rutas.habitos}/$rutaRelativa';
}

/// Rutas con nombre, para quien navega (botón, GRAVITY, Ajustes de la bici).
abstract final class RutasMusica {
  static String get lista => DestinoMusica.lista.ruta;
  static String get agregar => DestinoMusica.agregar.ruta;
  static String get ajustes => DestinoMusica.ajustes.ruta;

  /// `/habitos/musica?actividad=cocinar`: la pantalla Música con la actividad
  /// preseleccionada (solo preselecciona; no abre nada).
  static String listaDe(String actividadId) =>
      Uri(path: lista, queryParameters: {'actividad': actividadId}).toString();

  /// `/habitos/musica/agregar?actividad=cocinar`: «Agregar una lista» con la
  /// actividad preseleccionada (el botón «Agregar música para cocinar»).
  static String agregarPara(String actividadId) =>
      Uri(path: agregar, queryParameters: {'actividad': actividadId}).toString();
}

/// El destino de [ubicacion] (ruta completa, con o sin barra final), o `null` si
/// no es una pantalla de «Música».
DestinoMusica? destinoMusicaDeRuta(String ubicacion) {
  final limpia = ubicacion.length > 1 && ubicacion.endsWith('/')
      ? ubicacion.substring(0, ubicacion.length - 1)
      : ubicacion;
  for (final d in DestinoMusica.values) {
    if (d.ruta == limpia) return d;
  }
  return null;
}

/// ¿Este **equipo** tiene música? Teléfono, laptop y tablet personal sí; la
/// tablet pública **no**, ni con nombre y PIN.
bool musicaDisponibleEn(TipoEquipoAvisos equipo) =>
    equipo != TipoEquipoAvisos.tabletPublica;

/// Qué puede hacer **esta persona** en **este equipo** con la música.
class AccesoMusica {
  const AccesoMusica._(this.puedeUsar, this.motivo);

  /// Música disponible: se consulta, se muestra el botón y las pantallas existen.
  static const si = AccesoMusica._(true, null);

  /// Quien no usa Hábitos (cuenta maestra, cuidador, Hogar) o nadie en sesión.
  static const noUsaHabitos = AccesoMusica._(false, 'sin_habitos');

  /// La tablet pública: nada de música.
  static const tabletPublica = AccesoMusica._(false, 'tablet_publica');

  /// Nadie ha entrado.
  static const sinSesion = AccesoMusica._(false, 'sin_sesion');

  /// ¿Se consulta y se muestra?
  final bool puedeUsar;

  /// Por qué no (`sin_habitos`, `tablet_publica` o `sin_sesion`); `null` si sí.
  final String? motivo;

  /// El acceso de [rol] (o `null` si nadie ha entrado) en [equipo].
  factory AccesoMusica.de({
    required Rol? rol,
    required bool esMaestra,
    required TipoEquipoAvisos equipo,
  }) {
    if (rol == null) return sinSesion;
    if (!puedeUsarHabitos(rol, esMaestra: esMaestra)) return noUsaHabitos;
    if (!musicaDisponibleEn(equipo)) return tabletPublica;
    return si;
  }
}
