/// Proyección de la lista **sin dinero** para voz y asistente (D3 y D6).
///
/// La lista con precios nunca va a las bocinas ni a la IA en la nube. Lo único
/// que puede salir es esta proyección: nombre y cantidad de lo que falta
/// comprar. Sus tipos **no tienen** campo de precio, total, monto ni restante,
/// así que no hay forma de filtrarlos por descuido.
///
/// El nombre lo escribe la persona y es texto libre: si alguien escribe un
/// precio en el nombre, el filtro de salida de voz de la Fase 6b es la última
/// defensa y también se aplica.
library;

import 'dinero.dart';
import 'presupuesto_simple.dart';

/// Un renglón pendiente, sin dinero.
class RenglonSinDinero {
  const RenglonSinDinero({required this.nombre, required this.cantidad});

  final String nombre;

  /// Cantidad en texto («2», «0.75»).
  final String cantidad;

  /// «Leche, 2».
  String get lectura => '$nombre, $cantidad';
}

/// Lo que falta comprar, en el orden en que se agregó, sin precios ni
/// totales. Los comprados no entran.
List<RenglonSinDinero> pendientesSinDinero(Iterable<ItemLista> items) {
  final pendientes = items.where((i) => !i.comprado).toList()
    ..sort((a, b) {
      final f = a.agregadoEn.compareTo(b.agregadoEn);
      return f != 0 ? f : a.id.compareTo(b.id);
    });
  return [
    for (final i in pendientes)
      RenglonSinDinero(
        nombre: i.nombre,
        cantidad: cantidadATexto(i.cantidadMilesimas),
      ),
  ];
}
