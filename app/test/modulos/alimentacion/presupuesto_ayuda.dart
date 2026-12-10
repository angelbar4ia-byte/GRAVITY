// Ayudas de las pruebas del presupuesto de comida simple. No es una prueba.
// Datos inventados: semana del 7 al 13 de diciembre de 2026 (lunes 7), monto de
// $1,500.00 = 150000 centavos (especificación, sección 10).
import 'package:alimentacion_dominio/alimentacion_dominio.dart' as dom;
import 'package:gravity/modulos/alimentacion/casos_uso/servicio_presupuesto_simple.dart';
import 'package:gravity/modulos/alimentacion/datos/libro_casa.dart';
import 'package:gravity/modulos/alimentacion/datos/modelos.dart'
    show CuentaPago;
import 'package:gravity/modulos/alimentacion/datos/presupuesto_simple.dart';
import 'package:gravity/nucleo/contratos/roles.dart';

/// Lunes 7 de diciembre de 2026 (UTC, solo día), como lo usa el dominio.
final lunes7 = DateTime.utc(2026, 12, 7);
final lunes14 = DateTime.utc(2026, 12, 14);
final lunes28 = DateTime.utc(2026, 12, 28);

const personaAna = 'persona-ana';
const personaLuis = 'persona-luis';

/// Dos libros compartidos del hogar (para el caso «hay varios»).
const libroGastosCasa = LibroCasaAlimentacion(
  id: 'libro-casa',
  nombre: 'Gastos de la casa',
);
const libroViaje = LibroCasaAlimentacion(id: 'libro-viaje', nombre: 'Viaje');

/// Servidor en memoria con un reloj que la prueba puede mover y varias
/// personas que usan la misma lista.
class EntornoPresupuesto {
  EntornoPresupuesto({
    DateTime? hoy,
    FuenteMenuPresupuesto? menu,
    LibroCasaAlimentacion? libro = const LibroCasaAlimentacion(
      id: 'libro-casa',
      nombre: 'Gastos de la casa',
    ),
    List<LibroCasaAlimentacion>? compartidos,
  }) : ahora = hoy ?? DateTime(2026, 12, 9, 10) {
    repo = RepositorioPresupuestoSimpleEnMemoria(
      ahora: () => ahora,
      personaActual: () => personaActual,
      menu: menu,
      nombres: {personaAna: 'Ana', personaLuis: 'Luis'},
      libroCasa: libro,
      librosCompartidos: compartidos,
      cuentasPago: const [
        CuentaPago(id: 'cuenta-efectivo', nombre: 'Efectivo', porOmision: true),
        CuentaPago(id: 'cuenta-tarjeta', nombre: 'Tarjeta de la casa'),
      ],
    );
  }

  /// Hoy: miércoles 9 de diciembre de 2026 a las 10:00.
  DateTime ahora;
  late final RepositorioPresupuestoSimpleEnMemoria repo;
  String personaActual = personaAna;
  int _n = 0;

  /// Servicio de [rol] con [persona]; el repositorio recuerda quién escribe.
  ServicioPresupuestoSimple servicio({
    Rol rol = Rol.dueno,
    bool maestra = false,
    bool papaConectado = false,
    String persona = personaAna,
  }) {
    personaActual = persona;
    return ServicioPresupuestoSimple(
      repo,
      permisos: dom.PermisosPresupuestoSimple(
        cuentaAlimentacionDe(rol, esMaestra: maestra),
        papaConectado: papaConectado,
      ),
      personaId: persona,
      ahora: () => ahora,
      nuevoId: () => 'item-${++_n}',
    );
  }

  /// La lista de ejemplo de la especificación (criterio 2) con el monto de
  /// $1,500.00: leche 2 × $28.50, jitomate 0.75 × $32.00, pollo 1.25 × $89.90,
  /// tortillas 1 × $24.00, arroz 1 × $63.50 y pan **sin precio**. Devuelve el
  /// id de cada uno por nombre.
  Future<Map<String, String>> sembrar(
    ServicioPresupuestoSimple s, {
    bool conMonto = true,
  }) async {
    if (conMonto) await s.fijarMonto(lunes7, 150000);
    final ids = <String, String>{};
    Future<void> poner(String nombre, int milesimas, int? precio) async {
      final i = await s.agregar(
        nombre: nombre,
        cantidadMilesimas: milesimas,
        precioUnitarioCentavos: precio,
      );
      ids[nombre] = i.id;
    }

    await poner('Leche', 2000, 2850);
    await poner('Jitomate', 750, 3200);
    await poner('Pollo', 1250, 8990);
    await poner('Tortillas', 1000, 2400);
    await poner('Arroz', 1000, 6350);
    await poner('Pan', 1000, null);
    return ids;
  }
}
