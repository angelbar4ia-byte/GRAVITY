/// Lo único que la bicicleta le dice al **modo pareja o equipo** (decisión D31,
/// 8/dic/2026; spec `fase-8-habitos-bicicleta.md`, 7.4, 16 y 21).
///
/// Se comparte **solo la salida planeada**: el día, la hora de inicio y la
/// duración prevista. Por eso este puente solo tiene tres números de entrada:
/// no hay dónde pasar una ruta, un lugar, una distancia, una bicicleta ni un
/// contacto, ni por descuido.
///
/// - [seComparte]: ¿el modo pareja está activo **y** este equipo comparte (teléfono
///   o tablet personal)? Con el modo apagado, en la laptop, en la tablet pública
///   o sin poder saberlo, es `false` y **no se llama a [compartir]**.
/// - [compartir]: sube día, hora y duración prevista (la plataforma decide si va a
///   la cola, si queda «por compartir» sin señal o si no hay vínculo).
/// - [quitar]: retira lo que ya se compartió de ese día. Quitar siempre es seguro:
///   si no había nada compartido, no hace nada.
///
/// Quien lo usa ([ServicioBicicleta]) **nunca** deja que un fallo de aquí rompa lo
/// que la persona hizo: la salida local se guarda primero y los errores se tragan
/// sin culpa (aprendido de G6-A1: nunca una excepción cruda).
library;

import '../../../../nucleo/bici/pareja/repositorio_salida_compartida.dart'
    show DestinoDeMiSalida;

/// Sube o quita la salida planeada compartida con la pareja.
class PuenteParejaBici {
  const PuenteParejaBici({
    required this.seComparte,
    required this.compartir,
    required this.quitar,
  });

  /// El puente de quien no tiene modo pareja: nada se comparte.
  static const ninguno = PuenteParejaBici(
    seComparte: _noSeComparte,
    compartir: _nada,
    quitar: _nadaQuitar,
  );

  final Future<bool> Function() seComparte;
  final Future<DestinoDeMiSalida> Function({
    required DateTime fecha,
    required int inicioMin,
    required int duracionMin,
  })
  compartir;
  final Future<void> Function(DateTime fecha) quitar;
}

Future<bool> _noSeComparte() async => false;

Future<DestinoDeMiSalida> _nada({
  required DateTime fecha,
  required int inicioMin,
  required int duracionMin,
}) async => DestinoDeMiSalida.equipoNoAdmite;

Future<void> _nadaQuitar(DateTime fecha) async {}
