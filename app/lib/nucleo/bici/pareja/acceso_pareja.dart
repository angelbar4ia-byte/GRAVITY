/// Qué puede hacer cada **equipo** con el modo pareja o equipo de la bicicleta
/// (decisión D31; `visibilidadBici` del dominio).
///
/// | | teléfono | tablet personal | laptop | tablet pública |
/// |---|---|---|---|---|
/// | Ver la salida de la pareja y el estado | sí | sí | sí | **no** |
/// | Activar el modo pareja y compartir mi salida | sí | sí | no | **no** |
/// | Revocar (cerrar el vínculo) | sí | sí | sí | **no** |
///
/// La **tablet pública** (modo Casa, de todos) no muestra ni sabe nada del modo
/// pareja: ni el nombre de la pareja ni su salida. La **laptop** puede ver pero
/// no activa ni comparte (decisión del dueño: solo teléfono y tablet personal);
/// revocar sí, porque cerrar un vínculo siempre protege.
library;

import '../../avisos/repositorio_avisos.dart' show TipoEquipoAvisos;
import '../ubicacion_local.dart' show equipoAdmiteUbicacion, equipoBiciDe;

import 'package:habitos_dominio/habitos_dominio.dart' show visibilidadBici;

class AccesoPareja {
  const AccesoPareja({
    required this.puedeVer,
    required this.puedeCompartir,
    required this.puedeRevocar,
  });

  /// Ni ver, ni compartir, ni revocar (tablet pública, o quien no usa Hábitos).
  static const ninguno = AccesoPareja(
    puedeVer: false,
    puedeCompartir: false,
    puedeRevocar: false,
  );

  /// Todo (para pruebas del servicio sin equipo).
  static const completo = AccesoPareja(
    puedeVer: true,
    puedeCompartir: true,
    puedeRevocar: true,
  );

  factory AccesoPareja.deEquipo(TipoEquipoAvisos equipo) {
    // La tablet pública es la única que no recibe recordatorios de la bicicleta
    // (`visibilidadBici`): es el modo Casa, de todos.
    final personal = visibilidadBici(equipoBiciDe(equipo)).recibeRecordatorios;
    if (!personal) return ninguno;
    return AccesoPareja(
      puedeVer: true,
      // Teléfono y tablet personal: donde la persona tiene su llave local y
      // sentido de salir (la laptop no).
      puedeCompartir: equipoAdmiteUbicacion(equipo),
      puedeRevocar: true,
    );
  }

  /// Ver la salida de la pareja y el estado del vínculo.
  final bool puedeVer;

  /// Activar el modo pareja (conceder, rechazar) y subir mi salida planeada.
  final bool puedeCompartir;

  /// Cerrar el vínculo.
  final bool puedeRevocar;

  /// Alias: conceder y rechazar van con compartir.
  bool get puedeConceder => puedeCompartir;
}
