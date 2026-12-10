/// Protege las pantallas con **rutas, contacto de emergencia o enlaces de mapa**
/// (B6 y B8, y por decisión del dueño también Planear B2 y Ajustes B9; spec 7 y
/// CA-B-25): `FLAG_SECURE`, modo privado y equipos que no las admiten.
///
/// - **`FLAG_SECURE`** (sin capturas ni vista previa en «recientes») mientras la
///   pantalla está a la vista, con el mismo mecanismo de Finanzas, de lo
///   reservado y de las molestias ([PantallaSegura]).
/// - **Modo privado** (laptop y todos): oculta el contenido.
/// - **Equipos que no las admiten** (la tablet pública y la laptop): **no
///   muestra ni guarda nada**. En *Rutas guardadas* dice «Tus rutas y tu
///   contacto están solo en tu teléfono» y ni siquiera construye la pantalla
///   real. En *Seguridad y contacto* de la laptop deja pasar la pantalla (que
///   solo muestra los textos, sin contacto): ahí no hay nada que proteger.
///
/// Es solo el envoltorio: la pantalla real la hace B5.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../diseno/bici/textos_bici.dart';
import '../../diseno/proveedores.dart' show modoPrivadoProvider;
import '../../nucleo/bici/ubicacion_local.dart';
import '../avisos/con_avisos.dart' show tipoEquipoAvisosProvider;
import '../pantalla_segura.dart';
import 'acceso_bicicleta.dart';

/// Texto del modo privado sobre las rutas y el contacto.
const textoUbicacionOculta = 'Contenido oculto por el modo privado.';

class ProtegerUbicacion extends ConsumerWidget {
  const ProtegerUbicacion({
    super.key,
    required this.destino,
    required this.child,
  });

  /// B2, B6, B8 o B9; con otro destino no protege nada.
  final DestinoBici destino;

  /// La pantalla. Solo se construye donde se admite la ubicación (salvo B8 en
  /// la laptop, que muestra solo los textos).
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!destino.protegeCaptura) return child;
    final equipo = ref.watch(tipoEquipoAvisosProvider);
    if (!equipoAdmiteUbicacion(equipo)) {
      if (destino == DestinoBici.rutas) {
        return const _Aviso(
          clave: 'bici-ubicacion-otro-equipo',
          texto: TextosBici.rutasSoloEnTelefono,
          icono: Icons.phone_android_outlined,
        );
      }
      // B8 en la laptop: solo los textos, sin contacto.
      return child;
    }
    final privado = ref.watch(modoPrivadoProvider);
    return PantallaSegura(
      activa: true,
      child: privado
          ? const _Aviso(
              clave: 'bici-ubicacion-privado',
              texto: textoUbicacionOculta,
              icono: Icons.lock_outline,
            )
          : child,
    );
  }
}

class _Aviso extends StatelessWidget {
  const _Aviso({required this.clave, required this.texto, required this.icono});

  final String clave;
  final String texto;
  final IconData icono;

  @override
  Widget build(BuildContext context) => Center(
    key: ValueKey(clave),
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icono),
          const SizedBox(width: 8),
          Flexible(child: Text(texto)),
        ],
      ),
    ),
  );
}
