/// «Abrir» una lista de música con **un toque** (spec `fase-8-musica.md` 4.7, RM4
/// y RM7; CA-M-09 y CA-M-17).
///
/// 1. Vuelve a validar que el enlace sea `https` **y de un anfitrión de música
///    permitido** (defensa en profundidad: ya se validó al guardar). Si no, no
///    llama al sistema.
/// 2. Llama a [EnlacesExternos.abrirHttps]. Si el sistema lo abre, **no hace
///    nada más**: no guarda que se abrió, ni cuándo, ni desde dónde (sin
///    historial, PM-04). **No recibe ningún repositorio**: no tiene cómo
///    escribir nada.
/// 3. Si no se pudo ([ResultadoDeAbrirMusica.noSePudoAbrir]: no hay app que lo
///    abra o el sistema falló), no lanza: la pantalla dice «No se pudo abrir. Abre
///    tu app de música y busca tu lista.» y ofrece *Copiar el enlace*. Sin
///    reintentos automáticos.
///
/// **Nada se abre solo:** solo lo llama un botón de la persona. Ningún
/// temporizador, aviso, orden de voz, sugerencia ni arranque lo usa.
library;

import 'package:habitos_dominio/habitos_dominio.dart' show esEnlaceDeMusica;

import 'abridor_de_enlaces.dart';
import 'contrato_musica.dart';

/// Cómo terminó un «Abrir».
enum ResultadoDeAbrirMusica {
  /// El sistema entregó el enlace a una app (o al navegador).
  abierta,

  /// No se abrió: sin app que lo abra, el sistema falló o el enlace no es de un
  /// servicio de música permitido (en ese caso ni se llamó al sistema).
  noSePudoAbrir;

  bool get seAbrio => this == abierta;
}

class AbridorDeMusica {
  const AbridorDeMusica(this._enlaces);

  final EnlacesExternos _enlaces;

  /// Abre [lista]. Nunca lanza.
  Future<ResultadoDeAbrirMusica> abrir(ListaDeMusica lista) =>
      abrirEnlace(lista.enlace);

  /// Abre [enlace] si es de un servicio de música permitido.
  Future<ResultadoDeAbrirMusica> abrirEnlace(String enlace) async {
    final e = enlace.trim();
    if (!esEnlaceDeMusica(e)) return ResultadoDeAbrirMusica.noSePudoAbrir;
    final abrio = await _enlaces.abrirHttps(e);
    return abrio
        ? ResultadoDeAbrirMusica.abierta
        : ResultadoDeAbrirMusica.noSePudoAbrir;
  }
}
