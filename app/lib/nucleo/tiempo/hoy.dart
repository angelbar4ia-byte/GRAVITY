/// «Hoy» único de la app: la fecha local del aparato, sin hora, que cambia
/// sola a la medianoche. Todo lo que dependa del día (semana, mes, vencimientos
/// del Presupuesto) lo lee de aquí en lugar de llamar a `DateTime.now()`.
///
/// Se apoya en [relojProvider] (el reloj que ya conoce la app, inyectable en
/// pruebas con `RelojFijo`) y en [horaActualProvider], que avanza al cambiar
/// el minuto. No usa UTC ni zonas con nombre: toma año, mes y día tal como los
/// marca el aparato.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../diseno/proveedores.dart' show horaActualProvider;

/// Fecha local de [momento] sin hora (a las 00:00 locales).
DateTime soloFecha(DateTime momento) =>
    DateTime(momento.year, momento.month, momento.day);

/// Lunes de la semana de [fecha] (la semana empieza en lunes; el domingo
/// pertenece a la semana que empezó seis días antes). Aritmética de
/// calendario, sin restar `Duration`, para que un cambio de horario no mueva
/// el día.
DateTime lunesDeLaSemana(DateTime fecha) =>
    DateTime(fecha.year, fecha.month, fecha.day - (fecha.weekday - 1));

/// El día de hoy (fecha local, 00:00). Solo notifica cuando cambia el día.
final hoyProvider = Provider<DateTime>(
  (ref) => ref.watch(horaActualProvider.select(soloFecha)),
);

/// El lunes de la semana de hoy.
final lunesDeHoyProvider = Provider<DateTime>(
  (ref) => lunesDeLaSemana(ref.watch(hoyProvider)),
);
