/// Interruptor local «Módulo de Papá y Cuidados» (decisión del dueño,
/// 9/dic/2026).
///
/// Papá falleció (7/dic/2026) y el dueño decidió dejar todo lo de Papá
/// pendiente y fuera del trabajo. **No se borra nada**: ni código, ni tablas,
/// ni migraciones, ni permisos, ni datos del servidor, ni pruebas. Todo lo que
/// tiene que ver con Papá y con Cuidados se **oculta de la app** y se apagan
/// sus avisos y órdenes mientras este interruptor esté apagado; al encenderlo,
/// todo vuelve como estaba.
///
/// - Es **local por equipo** (`shared_preferences`, como las demás preferencias
///   del equipo): no es una decisión del servidor y **no cambia permisos ni
///   RLS**.
/// - Por omisión está **desconectado** (es la configuración real de la app).
/// - Lo que depende de él lo lee con [modoPapaConectadoProvider]; las
///   funciones puras reciben el valor como parámetro (`papaConectado`).
///
/// Lo que se oculta (todo detrás de este único interruptor): Cuidados completo
/// (navegación, rutas, «Mi turno», solicitudes, instrucciones, consentimientos,
/// resumen del día), el menú, el perfil y las solicitudes de Papá en
/// Alimentación, el libro de Papá, su vista temporal (D24) y sus albaceas en
/// Finanzas, los accesos de la tablet de la casa, las herramientas y órdenes de
/// GRAVITY de Cuidados y de Papá, los recordatorios locales y los avisos push
/// de esos tipos, y lo que «Hoy» diría de Papá.
library;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../contratos/roles.dart';

/// Dónde se guarda el interruptor en el equipo.
abstract interface class AlmacenModoPapa {
  /// Valor guardado (`false`, desconectado, si no hay nada guardado).
  bool leer();

  /// Guarda el valor sin esperar a que termine la escritura.
  void guardar(bool conectado);
}

/// Almacén en memoria: el de las pruebas y el que usa la app mientras no se
/// conecte el persistente.
class AlmacenModoPapaMemoria implements AlmacenModoPapa {
  AlmacenModoPapaMemoria({bool conectado = false}) : _conectado = conectado;

  bool _conectado;

  @override
  bool leer() => _conectado;

  @override
  void guardar(bool conectado) => _conectado = conectado;
}

/// Almacén persistente por equipo, con `shared_preferences`. Lee de una copia
/// ya cargada (la lectura es síncrona) y escribe sin esperar. No guarda nada
/// sensible: es una preferencia del equipo.
class AlmacenModoPapaPersistente implements AlmacenModoPapa {
  AlmacenModoPapaPersistente(this._preferencias);

  /// Abre las preferencias del equipo (se llama una vez en el arranque).
  static Future<AlmacenModoPapaPersistente> abrir() async =>
      AlmacenModoPapaPersistente(await SharedPreferences.getInstance());

  /// Llave en `shared_preferences`.
  static const llave = 'papa/modo_conectado';

  final SharedPreferences _preferencias;

  @override
  bool leer() {
    try {
      return _preferencias.getBool(llave) ?? false;
    } catch (error) {
      debugPrint('Módulo de Papá: $error');
      return false;
    }
  }

  @override
  void guardar(bool conectado) {
    _preferencias.setBool(llave, conectado).catchError((Object error) {
      debugPrint('Módulo de Papá: $error');
      return false;
    });
  }
}

/// El almacén del equipo. El arranque lo conecta con `shared_preferences`; sin
/// conexión (pruebas) es uno en memoria, **desconectado**.
final almacenModoPapaProvider = Provider<AlmacenModoPapa>(
  (ref) => AlmacenModoPapaMemoria(),
);

/// `true` si el módulo de Papá y Cuidados está **conectado** en este equipo.
/// Por omisión, `false`.
final modoPapaConectadoProvider = NotifierProvider<ModoPapaConectado, bool>(
  ModoPapaConectado.new,
);

class ModoPapaConectado extends Notifier<bool> {
  @override
  bool build() => ref.read(almacenModoPapaProvider).leer();

  /// Enciende o apaga el módulo y lo recuerda en este equipo.
  void fijar(bool conectado) {
    if (state == conectado) return;
    state = conectado;
    ref.read(almacenModoPapaProvider).guardar(conectado);
  }
}

/// Texto honesto de la opción de Ajustes.
const String textoModoPapaDesconectado =
    'Está desconectado. Los datos siguen guardados; al reactivarlo vuelven las '
    'pantallas y los avisos.';

/// Texto de la opción de Ajustes con el módulo conectado.
const String textoModoPapaConectado =
    'Está conectado en este equipo: se ven las pantallas y llegan los avisos de '
    'Papá y de Cuidados.';

/// Pantalla neutra que ve quien cae en algo de Cuidados o de Papá con el
/// módulo desconectado (p. ej. la cuenta de la cuidadora al iniciar sesión).
const String textoCuentaNoActiva = 'Esta cuenta no está activa por ahora';

/// `true` si [rol] no tiene nada que hacer en la app con el módulo desconectado:
/// la cuidadora. Su cuenta ve la pantalla neutra [textoCuentaNoActiva] y no
/// aparece con PIN en la tablet.
bool rolInactivoSinPapa(Rol rol) => rol == Rol.cuidador;

/// Módulos activos que se pasan a las herramientas de GRAVITY
/// (`ContextoHerramienta.modulosActivos`, `RegistroHerramientas`,
/// `InterpreteOrdenes`): `null` (todos) con el módulo conectado; sin Cuidados
/// con el módulo desconectado. Así las herramientas y órdenes de Cuidados (y la
/// bandeja de solicitudes de la cuidadora) dejan de reconocerse.
Set<Modulo>? modulosActivosSegunPapa(bool papaConectado) => papaConectado
    ? null
    : {
        for (final modulo in Modulo.values)
          if (modulo != Modulo.cuidados) modulo,
      };

/// [modulosActivosSegunPapa] con el interruptor del equipo.
final modulosActivosHerramientasProvider = Provider<Set<Modulo>?>(
  (ref) => modulosActivosSegunPapa(ref.watch(modoPapaConectadoProvider)),
);
