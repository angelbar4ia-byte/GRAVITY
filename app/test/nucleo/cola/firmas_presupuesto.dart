// Lee las migraciones del presupuesto de comida simple (20261168 a 20261170,
// para cerrar la compra en una transacción 20261172 y, para fijar el libro de
// la casa y el cierre con el único libro compartido, 20261174) y
// saca de ellas la firma de cada función (nombre, parámetros, tipos y cuáles
// tienen valor por omisión). Es la fuente del contrato: la prueba de contrato
// compara la app contra esto, y el servidor simulado rechaza lo que el de
// verdad rechazaría (función o parámetro que no existe).
import 'dart:io';

class Parametro {
  const Parametro(this.nombre, this.tipo, this.tieneDefault);
  final String nombre;
  final String tipo;
  final bool tieneDefault;
}

class FirmaSql {
  const FirmaSql(this.nombre, this.parametros);
  final String nombre;
  final List<Parametro> parametros;

  Set<String> get nombres => {for (final p in parametros) p.nombre};
  Set<String> get sinDefault => {
    for (final p in parametros)
      if (!p.tieneDefault) p.nombre,
  };
  String? tipoDe(String parametro) =>
      parametros.where((p) => p.nombre == parametro).firstOrNull?.tipo;
}

const archivosDelPresupuesto = [
  '20261168000000_alimentacion_presupuesto_simple_tablas.sql',
  '20261169000000_alimentacion_presupuesto_simple_funciones.sql',
  '20261170000000_alimentacion_presupuesto_simple_quitar_y_desligar.sql',
  archivoDeRegistrarLote,
  archivoDeFijarLibroCasa,
  archivoDeComercioUnidad,
];

/// `ali_registrar_lote_simple`: cierra la compra (gasto y vínculo) en una sola
/// transacción.
const archivoDeRegistrarLote =
    '20261172000000_alimentacion_registrar_lote_simple.sql';

/// `ali_fijar_libro_casa` (dueño y pareja), `ali_libro_casa_unico` y el
/// `create or replace` de `ali_registrar_lote_simple` (usa y guarda el único
/// libro compartido; `AL007` con cero o varios).
const archivoDeFijarLibroCasa =
    '20261174000000_alimentacion_fijar_libro_casa.sql';

/// Tienda y unidad opcionales de la lista simple: columnas `comercio` y
/// `unidad`, y las nuevas firmas de `ali_agregar_item_simple`,
/// `ali_editar_item_simple` y `ali_marcar_item_simple` (la última migración
/// manda).
const archivoDeComercioUnidad =
    '20261175000000_alimentacion_lista_comercio_unidad.sql';

/// Tres unidades más (`manojo`, `bolsa`, `rollo`): el CHECK de la tabla y el
/// texto fijo del error de `ali8s_normalizar_unidad`. No se suma a
/// [archivosDelPresupuesto] porque no cambia ninguna firma pública.
const archivoDeUnidadesNuevas =
    '20261176000000_alimentacion_unidades_manojo_bolsa_rollo.sql';

Directory carpetaDeMigraciones() => [
  Directory('../supabase/migrations'),
  Directory('supabase/migrations'),
].firstWhere((d) => d.existsSync());

/// El texto de la migración [archivo], sin comentarios de línea.
String migracion(String archivo, {bool conComentarios = false}) {
  final f = carpetaDeMigraciones().listSync().whereType<File>().firstWhere(
    (f) => f.path.endsWith(archivo),
  );
  final texto = f.readAsStringSync();
  return conComentarios ? texto : texto.replaceAll(RegExp(r'--[^\n]*'), '');
}

/// Todo el SQL del presupuesto, sin comentarios de línea.
String sqlDelPresupuesto() => archivosDelPresupuesto.map(migracion).join('\n');

/// Las firmas de todas las funciones que crean las migraciones.
Map<String, FirmaSql> firmasDelPresupuesto() {
  final firmas = <String, FirmaSql>{};
  final re = RegExp(
    r'create\s+(?:or\s+replace\s+)?function\s+public\.(\w+)\s*\(([^)]*)\)\s*returns',
    dotAll: true,
  );
  for (final m in re.allMatches(sqlDelPresupuesto())) {
    final cuerpo = m[2]!.trim();
    final parametros = <Parametro>[];
    if (cuerpo.isNotEmpty) {
      for (final p in cuerpo.split(',')) {
        final partes = p.trim().split(RegExp(r'\s+'));
        parametros.add(
          Parametro(
            partes[0],
            partes[1],
            partes.map((x) => x.toLowerCase()).contains('default'),
          ),
        );
      }
    }
    firmas[m[1]!] = FirmaSql(m[1]!, parametros);
  }
  return firmas;
}

/// El cuerpo de `create table public.<tabla> (...)` de la migración de tablas.
String cuerpoDeLaTabla(String tabla) {
  final sql = migracion(archivosDelPresupuesto.first);
  return RegExp(
    'create table public\\.$tabla\\s*\\((.*?)\\n\\);',
    dotAll: true,
  ).firstMatch(sql)![1]!;
}
