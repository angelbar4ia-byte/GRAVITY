/// Reconocedor falso para pruebas y demostración (spec fase-8 registro por
/// voz, 10: V2). No toca micrófono ni red.
library;

import 'dart:async';

import 'package:finanzas_dominio/finanzas_dominio.dart' show CodigoErrorVoz;

import 'reconocedor_voz.dart';

class ReconocedorFalso implements ReconocedorVoz {
  ReconocedorFalso({
    this.puertaInicial = const ResultadoPuerta(PuertaVoz.listo),
    this.alPrepararse,
  });

  /// Lo que dará [comprobar].
  ResultadoPuerta puertaInicial;

  /// Lo que dará [prepararParaEscuchar] (por omisión, [puertaInicial] con el
  /// permiso concedido).
  ResultadoPuerta? alPrepararse;

  int comprobaciones = 0;
  int preparaciones = 0;
  int escuchasIniciadas = 0;
  int detenciones = 0;

  StreamController<EventoVoz>? _flujo;

  /// `true` si hay una escucha abierta.
  bool get escuchando => _flujo != null && !_flujo!.isClosed;

  @override
  Future<ResultadoPuerta> comprobar() async {
    comprobaciones++;
    return puertaInicial;
  }

  @override
  Future<ResultadoPuerta> prepararParaEscuchar() async {
    preparaciones++;
    final r =
        alPrepararse ??
        (puertaInicial.puerta == PuertaVoz.listoPeroSinPermiso
            ? const ResultadoPuerta(PuertaVoz.listo)
            : puertaInicial);
    puertaInicial = r;
    return r;
  }

  @override
  Stream<EventoVoz> escuchar() {
    escuchasIniciadas++;
    _flujo?.close();
    final c = StreamController<EventoVoz>();
    _flujo = c;
    return c.stream;
  }

  /// Simula lo que va entendiendo.
  void emitirParcial(String texto) => _flujo?.add(VozParcial(texto));

  /// Simula una frase terminada (cierra esta escucha, como el real).
  void emitirFinal(String texto) {
    _flujo?.add(VozFinal(texto));
    _flujo?.close();
  }

  void emitirError(CodigoErrorVoz codigo) {
    _flujo?.add(VozError(codigo));
    _flujo?.close();
  }

  /// La escucha terminó sin nada (silencio).
  void terminarSinTexto() => _flujo?.close();

  @override
  Future<void> detener() async {
    detenciones++;
    await _flujo?.close();
  }

  @override
  Future<void> liberar() async {
    await _flujo?.close();
    _flujo = null;
  }
}
