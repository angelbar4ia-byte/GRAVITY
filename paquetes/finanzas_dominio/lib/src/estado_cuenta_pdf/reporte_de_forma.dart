/// Reporte de forma (Fase 8, 6.2 y EC36): qué pasó al leer un PDF **sin
/// ningún importe ni texto**. Se puede copiar para pedir soporte de un lector
/// nuevo sin filtrar datos.
///
/// Solo lleva tokens fijos (ids de plantilla, de frase ancla, de bloque, de
/// cuadre, de campo y códigos de error) y conteos enteros.
library;

/// Qué frases ancla de un lector se encontraron (`id` → hallada).
class AnclasDeLector {
  final String lectorId;
  final Map<String, bool> anclas;

  AnclasDeLector(this.lectorId, Map<String, bool> anclas)
    : anclas = Map.unmodifiable(anclas);
}

class ReporteDeForma {
  final int paginas;
  final int lineas;

  /// Por cada lector registrado, qué frases ancla halló.
  final List<AnclasDeLector> lectores;

  /// La plantilla con que se leyó (`null` si no se reconoció ninguna).
  final String? plantilla;

  /// Líneas leídas por bloque (`cabecera`, `b1`, `b2`…).
  final Map<String, int> lineasPorBloque;

  /// Códigos completos de lo que falló: cuadres (`no_cuadra:C2`), campos no
  /// encontrados, validaciones, y el error del documento si lo hubo.
  final List<String> fallas;

  /// Campos opcionales que este PDF no trae (por su nombre fijo): no
  /// bloquean; sirven para ver qué no encontró el lector.
  final List<String> opcionalesAusentes;

  ReporteDeForma({
    required this.paginas,
    required this.lineas,
    List<AnclasDeLector> lectores = const [],
    this.plantilla,
    Map<String, int> lineasPorBloque = const {},
    List<String> fallas = const [],
    List<String> opcionalesAusentes = const [],
  }) : lectores = List.unmodifiable(lectores),
       lineasPorBloque = Map.unmodifiable(lineasPorBloque),
       fallas = List.unmodifiable(fallas),
       opcionalesAusentes = List.unmodifiable(opcionalesAusentes);

  /// Texto para copiar. Solo tokens fijos y números de conteo.
  String aTexto() {
    final b = StringBuffer()
      ..writeln('reporte_de_forma')
      ..writeln('paginas=$paginas lineas=$lineas')
      ..writeln('plantilla=${plantilla ?? 'ninguna'}');
    for (final l in lectores) {
      final partes = [
        for (final e in l.anclas.entries) '${e.key}=${e.value ? 'si' : 'no'}',
      ];
      b.writeln('lector ${l.lectorId}: ${partes.join(' ')}');
    }
    if (lineasPorBloque.isNotEmpty) {
      b.writeln(
        'lineas_por_bloque: '
        '${lineasPorBloque.entries.map((e) => '${e.key}=${e.value}').join(' ')}',
      );
    }
    b.writeln('fallas: ${fallas.isEmpty ? 'ninguna' : fallas.join(' ')}');
    if (opcionalesAusentes.isNotEmpty) {
      b.writeln('no_vienen: ${opcionalesAusentes.join(' ')}');
    }
    return b.toString();
  }

  @override
  String toString() => 'ReporteDeForma(${fallas.length} fallas)';
}
