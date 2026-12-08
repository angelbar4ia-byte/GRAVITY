/// Llamar o escribir al contacto de confianza (Fase 8, bicicleta; spec
/// `fase-8-habitos-bicicleta.md` 3.1, 4.4, 7 y 7.2; PB-10, PB-15; CA-B-14 y
/// CA-B-33), siempre con **un toque** de la persona.
///
/// Abrir enlaces de otras apps ([AbridorDeEnlaces], [AbridorUrlLauncher],
/// [AbridorNulo] y [EnlacesExternos]) es **neutral** y vive ahora en
/// `nucleo/musica/abridor_de_enlaces.dart` (C-M7); aquí se **re-exporta** para
/// no romper a quien ya lo importaba desde la bicicleta.
///
/// - **Sin permisos nuevos:** `tel:` abre el **marcador** y `sms:` abre la
///   **aplicación de mensajes** con el texto escrito; la persona toca *Llamar*
///   o *Enviar*. La app no declara `CALL_PHONE`, `SEND_SMS` ni
///   `READ_CONTACTS` y no lee la libreta de contactos. Para que Android 11 o más
///   deje **comprobar** si hay una app que lo abra, el manifiesto declara
///   `<queries>` de esos cuatro esquemas (no son permisos).
/// - Si no hay app que lo abra, devuelven `false` y la pantalla dice «No se pudo
///   abrir»: no se rompe nada (RB7).
library;

import 'package:habitos_dominio/habitos_dominio.dart';

import '../musica/abridor_de_enlaces.dart';
import 'ubicacion_local.dart' show ContactoLocal;

export '../musica/abridor_de_enlaces.dart'
    show AbridorDeEnlaces, AbridorNulo, AbridorUrlLauncher, EnlacesExternos;

/// Lo que queda de un número para marcarlo: dígitos y un `+` inicial.
String numeroParaMarcar(String telefono) {
  final t = telefono.trim();
  final digitos = t.replaceAll(RegExp(r'[^0-9]'), '');
  return t.startsWith('+') ? '+$digitos' : digitos;
}

/// `tel:` con el número limpio.
Uri uriLlamar(String telefono) =>
    Uri(scheme: 'tel', path: numeroParaMarcar(telefono));

/// `sms:` con el [texto] ya escrito (la persona toca Enviar).
Uri uriMensaje(String telefono, String texto) => Uri(
  scheme: 'sms',
  path: numeroParaMarcar(telefono),
).replace(query: 'body=${Uri.encodeComponent(texto)}');

/// Llamar o escribir al contacto de confianza y a emergencias (7.2). Cada
/// método es **un toque**; ninguno envía ni llama por sí solo.
class ContactoDeEmergencia {
  const ContactoDeEmergencia(this._enlaces);

  final EnlacesExternos _enlaces;

  /// «Llamar»: abre el marcador con el número del contacto.
  Future<bool> llamar(ContactoLocal contacto) =>
      _enlaces.abrir(uriLlamar(contacto.telefono).toString());

  /// «Avisar mi hora de regreso»: abre la aplicación de mensajes con el texto
  /// (el del contacto o el del dominio). **No envía nada.**
  Future<bool> avisarMiHoraDeRegreso(
    ContactoLocal contacto, {
    required int salidaMin,
    required int regresoMin,
  }) => _enlaces.abrir(
    uriMensaje(
      contacto.telefono,
      (contacto.mensaje != null && contacto.mensaje!.trim().isNotEmpty)
          ? contacto.mensaje!
          : MensajesBici.avisoRegreso(salidaMin, regresoMin),
    ).toString(),
  );

  /// Llama a emergencias con el número del país de Ajustes (911 por omisión).
  Future<bool> llamarAEmergencias(String numero) =>
      _enlaces.abrir(uriLlamar(numero).toString());
}
