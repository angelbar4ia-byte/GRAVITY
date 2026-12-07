/// Abrir enlaces **de otras apps** (música, mapa, clima) y **llamar o escribir**
/// al contacto de confianza, siempre con **un toque** de la persona (spec
/// `fase-8-habitos-bicicleta.md` 3.1, 4.4, 7 y 7.2; PB-10, PB-15; CA-B-14 y
/// CA-B-33).
///
/// - **Solo `https`, `tel`, `sms` y `geo`** (`validarEnlace` del dominio): se
///   rechazan `javascript:`, `intent:`, `file:`, `content:`, `http:` sin cifrar
///   y cualquier otro esquema, **antes** de llamar al sistema.
/// - **Nada se abre solo:** estos métodos son los que llama un botón; no hay
///   ningún temporizador, aviso ni arranque que los use.
/// - **Sin permisos nuevos:** `tel:` abre el **marcador** y `sms:` abre la
///   **aplicación de mensajes** con el texto escrito; la persona toca *Llamar*
///   o *Enviar*. La app no declara `CALL_PHONE`, `SEND_SMS` ni
///   `READ_CONTACTS` y no lee la libreta de contactos. Para que Android 11 o más
///   deje **comprobar** si hay una app que lo abra, el manifiesto declara
///   `<queries>` de esos cuatro esquemas (no son permisos).
/// - Si no hay app que lo abra, devuelven `false` y la pantalla dice «No se pudo
///   abrir»: no se rompe nada (RB7).
/// - **No sabe qué hace la otra app** con el enlace; por eso un enlace que lleva
///   coordenadas se guarda solo en el equipo (`ubicacion_local`).
library;

import 'package:flutter/foundation.dart';
import 'package:habitos_dominio/habitos_dominio.dart';
import 'package:url_launcher/url_launcher.dart';

import 'ubicacion_local.dart' show ContactoLocal;

/// Quien abre un [Uri] en otra app. Se sustituye en las pruebas.
abstract interface class AbridorDeEnlaces {
  /// `true` si el sistema encontró dónde abrirlo.
  Future<bool> abrir(Uri uri);
}

/// El de la app: `url_launcher` con la app externa. Nunca lanza.
class AbridorUrlLauncher implements AbridorDeEnlaces {
  const AbridorUrlLauncher();

  @override
  Future<bool> abrir(Uri uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (error) {
      debugPrint('No se pudo abrir un enlace externo.');
      return false;
    }
  }
}

/// El de las pruebas y las plataformas sin esto: no abre nada.
class AbridorNulo implements AbridorDeEnlaces {
  const AbridorNulo();

  @override
  Future<bool> abrir(Uri uri) async => false;
}

/// Abre enlaces de otras apps con las reglas de 7.
class EnlacesExternos {
  const EnlacesExternos(this._abridor);

  final AbridorDeEnlaces _abridor;

  /// Abre [enlace] si es `https`, `tel`, `sms` o `geo`. Con cualquier otra cosa
  /// devuelve `false` **sin llamar al sistema**.
  Future<bool> abrir(String enlace) async {
    final r = validarEnlace(enlace);
    if (!r.valido) return false;
    return _abridor.abrir(Uri.parse(r.enlace!));
  }

  /// Solo enlaces `https` (música, clima y mapa): `tel:` y `sms:` aquí no.
  Future<bool> abrirHttps(String enlace) async {
    final r = validarEnlace(enlace, permitidos: const {EsquemaEnlace.https});
    if (!r.valido) return false;
    return _abridor.abrir(Uri.parse(r.enlace!));
  }
}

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
