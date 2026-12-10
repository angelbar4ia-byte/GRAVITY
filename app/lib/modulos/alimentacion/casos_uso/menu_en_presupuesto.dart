/// Lo que resta el menú por ingrediente del monto semanal del hogar (D36):
/// «el menú por ingrediente también resta del mismo monto». Cuenta una sola
/// vez cada ingrediente: lo comprado como gastado y lo pendiente como por
/// comprar. Sin precio no suma (nunca se inventa uno).
///
/// Solo entra el menú de la **casa, del dueño y de la pareja** (en la app, el
/// menú compartido de dueño y pareja). **El menú de Papá nunca**, esté o no
/// conectado el módulo (D32 y D36): este archivo no lo consulta.
library;

import '../datos/modelos.dart';
import '../datos/presupuesto_simple.dart';
import '../datos/repositorio.dart';
import 'lista_compras.dart';

/// Hace de servidor en memoria con el mismo menú que ve el dueño y la pareja.
/// Con Supabase, el servidor suma `ali_compras` por su cuenta.
class FuenteMenuDesdeAlimentacion implements FuenteMenuPresupuesto {
  const FuenteMenuDesdeAlimentacion(this._repo);

  final RepositorioAlimentacion _repo;

  /// El menú del hogar que sí resta (el de Papá no está en la lista).
  static const menusQueRestan = [MenuId.pareja];

  @override
  Future<MenuEnPresupuesto> deSemana(DateTime lunes) async {
    final semana = DateTime(lunes.year, lunes.month, lunes.day);
    var gastado = 0;
    var porComprar = 0;
    var sinPrecio = 0;
    var supuesto = 0;
    final nombres = <String>[];
    final platillos = await _repo.platillos();
    final precios = await _repo.precios();
    for (final m in menusQueRestan) {
      final delServidor = await _repo.comprasLista(m, semana);
      final marcados = {
        ...await _repo.comprados(m, semana),
        for (final c in delServidor)
          if (c.comprada) c.clave,
      };
      final items = generarListaCompras(
        menu: await _repo.menu(m, semana),
        platillos: platillos,
        comprados: marcados,
        precios: precios,
      );
      for (final i in items) {
        nombres.add(i.nombre);
        final costo = i.costoCentavos;
        if (costo == null) {
          sinPrecio++;
        } else if (i.comprado) {
          gastado += costo;
        } else {
          porComprar += costo;
          if (i.costoEstimado) supuesto++;
        }
      }
    }
    return MenuEnPresupuesto(
      gastadoCentavos: gastado,
      porComprarCentavos: porComprar,
      sinPrecio: sinPrecio,
      conPrecioSupuesto: supuesto,
      nombres: nombres,
    );
  }
}
