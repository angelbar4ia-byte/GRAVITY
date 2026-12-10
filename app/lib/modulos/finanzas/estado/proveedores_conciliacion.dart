/// Estado de la conciliación del libro con el estado de cuenta (Fase 8, D35).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../nucleo/conectividad/conectividad.dart' show hayRedProvider;
import '../casos_uso/servicio_conciliacion.dart';
import 'proveedores.dart';

/// Casos de uso de la conciliación (rectificar el límite disponible del estado,
/// movimientos pendientes de aparecer, lista «sin revisar» y alertas de
/// «fuera del estado»).
final servicioConciliacionProvider = Provider<ServicioConciliacionEstado>((
  ref,
) {
  return ServicioConciliacionEstado(
    ref.watch(servicioFinanzasProvider),
    hayRed: () => ref.read(hayRedProvider),
  );
});
