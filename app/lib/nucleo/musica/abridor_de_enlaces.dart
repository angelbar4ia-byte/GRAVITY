/// Abrir enlaces **de otras apps** (música, mapa, clima) y **llamar o escribir**,
/// siempre con **un toque** de la persona (spec `fase-8-musica.md` 4.7 y RM4;
/// `fase-8-habitos-bicicleta.md` 3.1, 4.4, 7 y 7.2; PB-10, PB-15; CA-B-14,
/// CA-B-33 y CA-M-17).
///
/// **Neutral** (conflicto C-M7): vivía en `nucleo/bici/enlaces_externos.dart` con
/// nombre de bicicleta; ahora lo importan sin pasar por la bici ni por Hábitos
/// la música, la lectura, la oración, el gimnasio, Alimentación y la propia
/// bicicleta (que lo **re-exporta** para no romper nada).
///
/// - **Solo `https`, `tel`, `sms` y `geo`** (`validarEnlace` del dominio): se
///   rechazan `javascript:`, `intent:`, `file:`, `content:`, `http:` sin cifrar
///   y cualquier otro esquema, **antes** de llamar al sistema.
/// - **Nada se abre solo:** estos métodos son los que llama un botón; no hay
///   ningún temporizador, aviso, orden de voz ni arranque que los use.
/// - **Sin paquetes ni permisos nuevos:** `url_launcher` ya está en el
///   `pubspec`; `<queries>` de `https` ya está en el manifiesto.
/// - Si no hay app que lo abra (o `url_launcher` falla), devuelven `false` y la
///   pantalla dice «No se pudo abrir»: no se rompe nada (RM7, RB7).
/// - **No sabe qué hace la otra app** con el enlace ni guarda que se abrió.
library;

import 'package:flutter/foundation.dart';
import 'package:habitos_dominio/habitos_dominio.dart';
import 'package:url_launcher/url_launcher.dart';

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

/// Abre enlaces de otras apps con las reglas de arriba.
class EnlacesExternos {
  const EnlacesExternos(this._abridor);

  final AbridorDeEnlaces _abridor;

  /// Abre [enlace] si es `https`, `tel`, `sms` o `geo`. Con cualquier otra cosa
  /// devuelve `false` **sin llamar al sistema**.
  Future<bool> abrir(String enlace) async {
    final r = validarEnlace(enlace);
    if (!r.valido) return false;
    return _guardado(Uri.parse(r.enlace!));
  }

  /// Solo enlaces `https` (música, clima y mapa): `tel:` y `sms:` aquí no.
  Future<bool> abrirHttps(String enlace) async {
    final r = validarEnlace(enlace, permitidos: const {EsquemaEnlace.https});
    if (!r.valido) return false;
    return _guardado(Uri.parse(r.enlace!));
  }

  /// Un abridor que lance no rompe la pantalla: «No se pudo abrir».
  Future<bool> _guardado(Uri uri) async {
    try {
      return await _abridor.abrir(uri);
    } catch (_) {
      return false;
    }
  }
}
