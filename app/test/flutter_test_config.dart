// Configuración común de las pruebas de la app.
//
// El PIN se estira con 100 000 vueltas de PBKDF2 (M9' de la revisión de la
// Fase 1b), unos 0.3 s por PIN: en las pruebas, que crean cientos, se bajan a 50
// (lo mismo que usan los ayudantes `hashDePrueba` y `almacenConPersonas`). Las
// pruebas que miden el valor de verdad lo piden con
// `HashPin.iteracionesActuales`.
import 'dart:async';

import 'package:gravity/nucleo/papa/modo_papa.dart';
import 'package:gravity/nucleo/seguridad/pin.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  HashPin.iteracionesPorDefecto = 50;
  // Las pruebas anteriores al interruptor «Módulo de Papá y Cuidados» (9/dic/2026)
  // esperan el módulo conectado: se enciende por omisión en el arnés. La app
  // real parte desconectada; las pruebas del interruptor apagado lo piden con
  // `AlmacenModoPapaMemoria(conectado: false)` (ver test/app/modo_papa_test.dart).
  AlmacenModoPapaMemoria.conectadoPorOmision = true;
  await testMain();
}
