/// Rutas de «Música» (Fase 8, M3; spec `fase-8-musica.md` 6.1). El acceso por rol
/// y por equipo está en `acceso_musica.dart`.
///
/// Las pantallas reales las hace el paquete de Hábitos (M5). Mientras tanto cada
/// ruta muestra la maqueta de diseño **marcada como provisional**
/// ([PantallaProvisionalMusica]). Hábitos las reemplaza sobrescribiendo
/// [pantallaMusicaProvider]; las rutas y el acceso por rol y por equipo se
/// quedan.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../diseno/musica/maquetas_musica.dart';
import '../../nucleo/contratos/rutas.dart';
import '../pantallas/marco_pantalla.dart';
import 'acceso_musica.dart';

/// Cómo se arma cada pantalla. Por omisión, la maqueta de diseño marcada como
/// provisional; **Hábitos lo sobrescribe** con las pantallas reales. [Uri] trae
/// los parámetros de la ruta (`?actividad=`, que solo preselecciona).
final pantallaMusicaProvider =
    Provider<Widget Function(DestinoMusica destino, Uri uri)>(
      (ref) =>
          (destino, uri) => PantallaProvisionalMusica(destino: destino),
    );

/// Texto fijo que marca una pantalla como maqueta provisional.
const textoPantallaMusicaProvisional =
    'Pantalla provisional: los datos son de ejemplo. La real llega con el '
    'paquete M5 de Música.';

/// Una maqueta de diseño dentro del marco de la app, con su aviso de
/// provisional.
class PantallaProvisionalMusica extends StatelessWidget {
  const PantallaProvisionalMusica({super.key, required this.destino});

  final DestinoMusica destino;

  @override
  Widget build(BuildContext context) => MarcoPantalla(
    titulo: destino.titulo,
    rutaAnterior: destino == DestinoMusica.lista
        ? Rutas.habitos
        : RutasMusica.lista,
    cuerpo: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          child: Container(
            key: const ValueKey('musica-provisional'),
            color: Theme.of(context).colorScheme.tertiaryContainer,
            padding: const EdgeInsets.all(8),
            child: const Row(
              children: [
                Icon(Icons.construction_outlined),
                SizedBox(width: 8),
                Expanded(child: Text(textoPantallaMusicaProvisional)),
              ],
            ),
          ),
        ),
        Expanded(
          child: switch (destino) {
            DestinoMusica.lista => const MaquetaMusica(
              pantalla: PantallaMaquetaMusica.m1Musica,
            ),
            DestinoMusica.agregar => const MaquetaMusica(
              pantalla: PantallaMaquetaMusica.m2Agregar,
            ),
            DestinoMusica.ajustes => const Center(
              child: Text('Ajustes de la música'),
            ),
          },
        ),
      ],
    ),
  );
}

Page<void> _pagina(GoRouterState estado, Widget pantalla) =>
    NoTransitionPage<void>(key: estado.pageKey, child: pantalla);

Widget _pantalla(DestinoMusica destino, Uri uri) => Consumer(
  builder: (context, ref, _) => ref.watch(pantallaMusicaProvider)(destino, uri),
);

/// Rutas de «Música», **relativas a `/habitos`**: se suman a `rutasHabitos()` en
/// el router. `musica` es M1 y cuelgan `agregar` (M2) y `ajustes` (M4).
List<RouteBase> rutasMusica() => [
  GoRoute(
    path: 'musica',
    pageBuilder: (context, estado) =>
        _pagina(estado, _pantalla(DestinoMusica.lista, estado.uri)),
    routes: [
      for (final d in DestinoMusica.values)
        if (d != DestinoMusica.lista)
          GoRoute(
            path: d.rutaRelativa.substring('musica/'.length),
            pageBuilder: (context, estado) =>
                _pagina(estado, _pantalla(d, estado.uri)),
          ),
    ],
  ),
];
