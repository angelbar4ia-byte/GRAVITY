/// Rutas de «Bicicleta» (Fase 8, B3; spec 6.1). El acceso por rol y por equipo
/// está en `acceso_bicicleta.dart`.
///
/// Las pantallas reales las hace B5. Mientras tanto cada ruta muestra la
/// maqueta de B4 (`diseno/bici/maquetas.dart`) **marcada como provisional**
/// ([PantallaProvisionalBici]). B5 las reemplaza sobrescribiendo
/// [pantallaBicicletaProvider]; las rutas, el acceso por rol y por equipo y la
/// protección de rutas y contacto ([ProtegerUbicacion]) se quedan.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../diseno/bici/maquetas.dart';
import '../../nucleo/contratos/rutas.dart';
import '../pantallas/marco_pantalla.dart';
import 'acceso_bicicleta.dart';
import 'proteger_ubicacion.dart';

/// La maqueta de B4 con la que se muestra cada destino mientras B5 no hace la
/// real.
PantallaMaquetaBici maquetaBiciDe(DestinoBici destino) => switch (destino) {
  DestinoBici.hoy => PantallaMaquetaBici.b1Hoy,
  DestinoBici.planear => PantallaMaquetaBici.b2Planear,
  DestinoBici.preparacion => PantallaMaquetaBici.b3Preparacion,
  DestinoBici.salida => PantallaMaquetaBici.b4Registro,
  DestinoBici.historial => PantallaMaquetaBici.b5Historial,
  DestinoBici.rutas => PantallaMaquetaBici.b6Rutas,
  DestinoBici.miBici => PantallaMaquetaBici.b7MiBici,
  DestinoBici.seguridad => PantallaMaquetaBici.b8Seguridad,
  DestinoBici.ajustes => PantallaMaquetaBici.b9Ajustes,
};

/// Cómo se arma cada pantalla. Por omisión, la maqueta de B4 marcada como
/// provisional; **B5 lo sobrescribe** con las pantallas reales (casos de uso y
/// datos). Las pantallas de rutas y de contacto siempre se envuelven en
/// [ProtegerUbicacion] (FLAG_SECURE, modo privado y equipos que no las
/// admiten), la construya quien la construya.
final pantallaBicicletaProvider = Provider<Widget Function(DestinoBici)>(
  (ref) =>
      (destino) => PantallaProvisionalBici(destino: destino),
);

/// Texto fijo que marca una pantalla como maqueta provisional.
const textoPantallaBiciProvisional =
    'Pantalla provisional: los datos son de ejemplo. La real llega con el '
    'paquete B5 de Bicicleta.';

/// Una maqueta de B4 dentro del marco de la app, con su aviso de provisional.
class PantallaProvisionalBici extends StatelessWidget {
  const PantallaProvisionalBici({super.key, required this.destino});

  final DestinoBici destino;

  @override
  Widget build(BuildContext context) => MarcoPantalla(
    titulo: destino.titulo,
    rutaAnterior: destino == DestinoBici.hoy ? Rutas.habitos : RutasBicicleta.hoy,
    cuerpo: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          child: Container(
            key: const ValueKey('bici-provisional'),
            color: Theme.of(context).colorScheme.tertiaryContainer,
            padding: const EdgeInsets.all(8),
            child: const Row(
              children: [
                Icon(Icons.construction_outlined),
                SizedBox(width: 8),
                Expanded(child: Text(textoPantallaBiciProvisional)),
              ],
            ),
          ),
        ),
        Expanded(child: MaquetaBici(pantalla: maquetaBiciDe(destino))),
      ],
    ),
  );
}

Page<void> _pagina(GoRouterState estado, Widget pantalla) =>
    NoTransitionPage<void>(key: estado.pageKey, child: pantalla);

Widget _pantalla(DestinoBici destino) => Consumer(
  builder: (context, ref, _) => ProtegerUbicacion(
    destino: destino,
    child: ref.watch(pantallaBicicletaProvider)(destino),
  ),
);

/// Rutas de «Bicicleta», **relativas a `/habitos`**: se suman a
/// `rutasHabitos()` en el router. `bicicleta` es B1 y cuelga el resto.
List<RouteBase> rutasBicicleta() => [
  GoRoute(
    path: 'bicicleta',
    pageBuilder: (context, estado) =>
        _pagina(estado, _pantalla(DestinoBici.hoy)),
    routes: [
      for (final d in DestinoBici.values)
        if (d != DestinoBici.hoy)
          GoRoute(
            path: d.rutaRelativa.substring('bicicleta/'.length),
            pageBuilder: (context, estado) => _pagina(estado, _pantalla(d)),
          ),
    ],
  ),
];
