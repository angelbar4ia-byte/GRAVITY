/// Interfaz del reconocedor de voz **propia de Finanzas** (spec fase-8 registro
/// por voz, 6.5 y 8): distinta de `VozEntrada` del asistente (que no se toca).
///
/// Necesita lo que el asistente no tiene: resultados parciales, modo continuo
/// (la sesión re-arma tras cada frase), **exigir reconocimiento local** y
/// errores como **códigos** (`CodigoErrorVoz`), nunca texto.
///
/// Privacidad (S2): ningún `toString` de este archivo lleva el texto
/// reconocido; los eventos solo viajan hacia la sesión, que lo usa y lo
/// descarta.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart' show CodigoErrorVoz;

/// Dónde está la puerta del micrófono (8.4).
enum PuertaVoz {
  /// Windows, web, iOS, o una tablet pública de la casa: **sin micrófono**;
  /// la pantalla funciona escribiendo.
  noDisponibleAqui,

  /// El dictado sin conexión aún no lo aprueba la prueba de piso V0 en el
  /// teléfono (compuerta de la spec, sección 10): sin micrófono.
  apagadoPorPrueba,

  /// Sin el reconocimiento sin conexión en español de México: **no hay botón
  /// de micrófono** y se muestran los pasos para instalar el modelo.
  sinModeloLocal,

  /// El permiso del micrófono se negó.
  sinPermiso,

  /// Todo bien menos que todavía no se pidió el permiso (se pide al primer
  /// toque en el micrófono, nunca al abrir).
  listoPeroSinPermiso,

  /// Se puede escuchar.
  listo,
}

/// Por qué la puerta dio [PuertaVoz.sinModeloLocal] (solo para el texto).
enum MotivoSinModelo {
  androidViejo,
  versionDesconocida,
  sinEspanolMexico,
  sinRespuesta,
  salioDelModoLocal,
  sinReconocedor,
}

class ResultadoPuerta {
  const ResultadoPuerta(this.puerta, [this.motivo]);

  final PuertaVoz puerta;
  final MotivoSinModelo? motivo;

  /// Hay botón de micrófono.
  bool get ofreceMicrofono =>
      puerta == PuertaVoz.listo || puerta == PuertaVoz.listoPeroSinPermiso;

  @override
  String toString() => 'ResultadoPuerta(${puerta.name})';
}

/// Lo que llega del reconocedor durante una escucha. Ningún `toString` lleva
/// el texto.
sealed class EventoVoz {
  const EventoVoz();
}

class VozParcial extends EventoVoz {
  const VozParcial(this.texto);
  final String texto;

  @override
  String toString() => 'VozParcial';
}

class VozFinal extends EventoVoz {
  const VozFinal(this.texto);
  final String texto;

  @override
  String toString() => 'VozFinal';
}

class VozError extends EventoVoz {
  const VozError(this.codigo);
  final CodigoErrorVoz codigo;

  @override
  String toString() => 'VozError(${codigo.name})';
}

abstract interface class ReconocedorVoz {
  /// La puerta de entrada (8.4). **No pide permisos ni abre el micrófono.**
  Future<ResultadoPuerta> comprobar();

  /// Primer toque en el micrófono: pide el permiso si falta y comprueba que el
  /// español de México esté **instalado sin conexión** (`locales()` con tiempo
  /// máximo de 2 s: sin respuesta = sin modelo).
  Future<ResultadoPuerta> prepararParaEscuchar();

  /// Una escucha (una frase). El flujo termina solo; la sesión la vuelve a
  /// armar (modo continuo). **Siempre local**; si algo sale del modo local, el
  /// flujo da `sinModeloLocal` y nunca se reintenta con red.
  Stream<EventoVoz> escuchar();

  /// Termina la escucha en curso (entrega lo ya entendido).
  Future<void> detener();

  /// Suelta recursos. No lanza.
  Future<void> liberar();
}
