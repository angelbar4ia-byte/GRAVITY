/// Catálogo de estilos disponibles: Futurista, Glass, Bento y Sport. Minimalista,
/// claro y arquitectónico quedan para después (P1).
library;

import '../estilo.dart';
import 'futurista.dart';
import 'glass.dart';
import 'bento.dart';
import 'sport.dart';

/// Estilo por defecto (decidido el 20/oct/2026).
const Estilo estiloPorDefecto = estiloFuturista;

/// Estilos que se pueden elegir en Ajustes › Apariencia: Futurista (Fase 0),
/// Glass (Fase 4), Bento (retomado por el dueño el 9/dic/2026; había quedado
/// en pausa por D27) y Sport (Fase 8, 9/dic/2026). Swagger se eliminó por
/// completo (D27) y Sport no lo restaura: es otro estilo, con otro nombre.
const List<Estilo> estilosIncluidos = [
  estiloFuturista,
  estiloGlass,
  estiloBento,
  estiloSport,
];

/// Estilos **en pausa**: su código y sus pruebas se conservan, pero no se
/// ofrecen, y quien tuviera uno guardado vuelve al Futurista (D27). Hoy no hay
/// ninguno: Bento volvió a [estilosIncluidos].
const List<Estilo> estilosEnPausa = [];

/// Busca un estilo por su id; si no existe, regresa el estilo por defecto.
Estilo estiloPorId(String id, {List<Estilo> catalogo = estilosIncluidos}) {
  for (final estilo in catalogo) {
    if (estilo.id == id) return estilo;
  }
  return estiloPorDefecto;
}
