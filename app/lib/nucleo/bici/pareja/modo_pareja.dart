/// El **modo pareja o equipo** como lo ve la pantalla: una sola fotografía con lo
/// que puede mostrar y hacer en este equipo y con este estado del vínculo
/// (decisión D31).
///
/// **El nombre de la pareja solo existe con el vínculo vigente.** Sin vínculo,
/// la pantalla no recibe ningún nombre de pareja; solo los de quienes me
/// ofrecieron ([ofertas]) o a quien yo le ofrecí ([invitadaA]), que son parte de
/// aceptar o esperar.
library;

import 'acceso_pareja.dart';
import 'modelos_pareja.dart';

enum FaseModoPareja {
  /// Este equipo no muestra el modo pareja (tablet pública) o quien está en
  /// pantalla no usa Hábitos. La pantalla **no dibuja nada** del modo pareja.
  noDisponible,

  /// No se pudo consultar (sin señal). La pantalla dice que no pudo saberlo y no
  /// supone nada.
  sinConexion,

  /// Sin consentimiento de nadie: la salida se queda para mí.
  apagado,

  /// Yo ya acepté; falta que la otra persona acepte ([ModoPareja.invitadaA]).
  esperando,

  /// Alguien me ofreció y yo aún no acepto ([ModoPareja.ofertas]).
  conOferta,

  /// Las dos aceptaron: se comparte mi salida planeada y veo la de mi pareja.
  activo,
}

class ModoPareja {
  const ModoPareja({
    required this.fase,
    required this.acceso,
    this.pareja,
    this.invitadaA,
    this.ofertas = const [],
  });

  /// Sin Hábitos o sin equipo que lo admita.
  static const noDisponible = ModoPareja(
    fase: FaseModoPareja.noDisponible,
    acceso: AccesoPareja.ninguno,
  );

  factory ModoPareja.de({
    required AccesoPareja acceso,
    required EstadoPareja? estado,
  }) {
    if (!acceso.puedeVer) return noDisponible;
    if (estado == null) {
      return ModoPareja(fase: FaseModoPareja.sinConexion, acceso: acceso);
    }
    if (estado.vigente && estado.pareja != null) {
      return ModoPareja(
        fase: FaseModoPareja.activo,
        acceso: acceso,
        pareja: estado.pareja,
        ofertas: estado.ofertas,
      );
    }
    final fase = estado.ofertas.isNotEmpty
        ? FaseModoPareja.conOferta
        : estado.miConcesion != null
        ? FaseModoPareja.esperando
        : FaseModoPareja.apagado;
    return ModoPareja(
      fase: fase,
      acceso: acceso,
      invitadaA: estado.miConcesion?.persona,
      ofertas: estado.ofertas,
    );
  }

  final FaseModoPareja fase;
  final AccesoPareja acceso;

  /// Mi pareja vigente; `null` sin vínculo vigente.
  final PersonaPareja? pareja;

  /// A quien le ofrecí y aún no acepta (solo sin vínculo vigente).
  final PersonaPareja? invitadaA;

  /// Quienes me ofrecieron y aún no acepto.
  final List<OfertaPareja> ofertas;

  bool get activo => fase == FaseModoPareja.activo;

  /// El nombre de la pareja: **solo con el vínculo vigente**.
  String? get nombreDeLaPareja => activo ? pareja?.nombre : null;

  /// ¿Se puede activar el modo pareja (elegir pareja) o aceptar una oferta aquí?
  bool get puedeActivar =>
      acceso.puedeConceder &&
      (fase == FaseModoPareja.apagado ||
          fase == FaseModoPareja.esperando ||
          fase == FaseModoPareja.conOferta);

  /// ¿Hay algo que revocar (un vínculo o un consentimiento mío)? Una oferta que
  /// aún no acepto no se revoca: se rechaza.
  bool get puedeRevocar =>
      acceso.puedeRevocar &&
      (fase == FaseModoPareja.activo || fase == FaseModoPareja.esperando);

  /// ¿Mi salida planeada se comparte (y se puede compartir desde aquí)?
  bool get seComparteMiSalida => activo && acceso.puedeCompartir;

  /// ¿Debe verse la salida de mi pareja?
  bool get veLaSalidaDeLaPareja => activo && acceso.puedeVer;
}
