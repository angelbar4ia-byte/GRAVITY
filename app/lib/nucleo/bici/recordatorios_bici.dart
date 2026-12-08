/// Avisos **locales** de la bicicleta (Fase 8, B3; spec
/// `fase-8-habitos-bicicleta.md` 4.1, 4.10, 4.12 y CA-B-31): la preparación del
/// viernes en la noche y la salida del sábado.
///
/// Se programan con la infraestructura de los recordatorios de Hábitos
/// (`ServicioRecordatoriosHabitos`): en el teléfono y la tablet personal, desde
/// la copia local, sin servidor, sin Firebase y sin señal; la laptop no
/// programa, la tablet pública nunca (regla 105 de la Fase 3).
///
/// - **Títulos genéricos del catálogo del dominio** (`TextoAvisoBici`):
///   «Prepara tu bici para mañana» y «Hora de tu salida en bici». ≤ 40
///   caracteres, sin dígitos, sin lugares, sin rutas ni nombres, cuerpo vacío.
///   Ningún dato (distancia, ruta, contacto, hora de regreso) entra al aviso, a
///   su `clave` ni a su carga.
/// - **Una sola vía:** por omisión (PB-08) la salida y la preparación son
///   **bloques de la agenda**, que ya recuerdan con el título de siempre. Estos
///   avisos propios son el **respaldo** de 4.12: si hay bloques de la bicicleta
///   en la agenda ([hayBloquesDeBici] devuelve `true`), esta fuente **no**
///   agrega nada para no duplicar.
/// - **Solo quien usa la bicicleta:** sin fila de perfil (la persona nunca
///   entró a Bicicleta) no hay avisos.
/// - **Modo foco:** el aviso de la salida sigue disponible (4.10); lo decide
///   `recordatoriosAProgramar` (la preparación sí se silencia).
library;

import 'package:habitos_dominio/habitos_dominio.dart'
    show ReglasBicicleta, soloDia, sumarDias;

import '../avisos/recordatorios_habitos.dart';
import 'repositorio_bici.dart';

/// ¿La carga de una notificación es de la bicicleta? (`hab:hab_bici_…`). Tocarla
/// abre Bicicleta; no escribe nada.
bool esCargaDeAvisoBici(String? carga) =>
    carga != null &&
    (carga.startsWith('hab:${TipoRecordatorioHabito.biciPrepara}:') ||
        carga.startsWith('hab:${TipoRecordatorioHabito.biciSalida}:'));

/// Qué avisos de la bicicleta caen en los próximos [dias] desde [desde]. Pura.
///
/// El viernes: «Prepara tu bici para mañana» a la hora de la preparación
/// (`reglas.preparacionDesdeMin`, 19:30). El sábado: «Hora de tu salida en bici»
/// `reglas.salidaRecordarMin` antes de la salida (7:15 por omisión). Solo lo
/// que aún no pasó.
List<RecordatorioHabito> recordatoriosDeBici({
  required DateTime desde,
  required int dias,
  ReglasBicicleta reglas = const ReglasBicicleta(),
}) {
  final base = soloDia(desde);
  final r = <RecordatorioHabito>[];
  for (var i = 0; i < dias; i++) {
    final f = sumarDias(base, i);
    // Los minutos fuera del día se normalizan al día anterior o siguiente.
    DateTime en(int min) => DateTime(f.year, f.month, f.day, 0, min);
    if (f.weekday == DateTime.friday) {
      final t = en(reglas.preparacionDesdeMin);
      if (t.isAfter(desde)) {
        r.add(
          RecordatorioHabito(
            tipo: TipoRecordatorioHabito.biciPrepara,
            objetoId: 'bici',
            cuando: t,
          ),
        );
      }
    }
    if (f.weekday == DateTime.saturday) {
      final t = en(reglas.salidaInicioMin - reglas.salidaRecordarMin);
      if (t.isAfter(desde)) {
        r.add(
          RecordatorioHabito(
            tipo: TipoRecordatorioHabito.biciSalida,
            objetoId: 'bici',
            cuando: t,
          ),
        );
      }
    }
  }
  return r;
}

/// Los avisos de la bicicleta de la persona en pantalla, desde su copia local.
class FuenteDeRecordatoriosBici implements FuenteDeRecordatoriosHabitos {
  FuenteDeRecordatoriosBici(
    this._repo, {
    required this.persona,
    this.hayBloquesDeBici,
    this.horaSalidaMin,
  });

  /// El repositorio **al usarlo** (no al construir la fuente): así una app sin
  /// base local todavía (arranque, pruebas) no falla al armar los avisos.
  final RepositorioBici Function() _repo;

  /// La persona cuya bicicleta se recuerda (`null`: nadie).
  final String? Function() persona;

  /// ¿La persona ya puso la salida o la preparación en su agenda? Entonces los
  /// bloques ya recuerdan y esta fuente no duplica. Sin respuesta, se asume que
  /// no.
  final Future<bool> Function()? hayBloquesDeBici;

  /// La hora de salida que la persona eligió **sin agenda** (minutos desde la
  /// medianoche; copia local de la app). Si no es `null`, manda sobre la del
  /// perfil o la de fábrica para el aviso del sábado (B7-M7: con salida a las
  /// 6:00 el aviso no puede llegar a las 7:15). `null`: se queda lo del perfil.
  final Future<int?> Function()? horaSalidaMin;

  @override
  Future<List<RecordatorioHabito>> proximos({
    required DateTime desde,
    required int dias,
  }) async {
    final p = persona();
    if (p == null) return const [];
    final fila = await _repo().perfil(p);
    if (fila == null) return const [];
    if (hayBloquesDeBici != null && await hayBloquesDeBici!()) return const [];
    final hora = await horaSalidaMin?.call();
    final reglas = fila.aPerfil().reglas;
    return recordatoriosDeBici(
      desde: desde,
      dias: dias,
      reglas: hora == null ? reglas : reglas.copiaCon(salidaInicioMin: hora),
    );
  }
}

/// Junta varias fuentes de recordatorios de Hábitos. Si una falla, las demás
/// siguen (un aviso que no se programa no debe tumbar a los otros).
class FuenteCombinadaDeRecordatorios implements FuenteDeRecordatoriosHabitos {
  const FuenteCombinadaDeRecordatorios(this.fuentes);

  final List<FuenteDeRecordatoriosHabitos> fuentes;

  @override
  Future<List<RecordatorioHabito>> proximos({
    required DateTime desde,
    required int dias,
  }) async {
    final r = <RecordatorioHabito>[];
    for (final f in fuentes) {
      try {
        r.addAll(await f.proximos(desde: desde, dias: dias));
      } catch (_) {
        // Esa fuente no aporta nada esta vez.
      }
    }
    return r;
  }
}
