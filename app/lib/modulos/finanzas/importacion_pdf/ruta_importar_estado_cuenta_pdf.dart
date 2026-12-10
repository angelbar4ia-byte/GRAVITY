/// La ruta y el botón de entrada del lector de estados de cuenta en PDF.
///
/// **Solo laptop (D4, R1):** en el teléfono y la tablet la ruta regresa al
/// inicio de Finanzas (como las demás secciones `_soloLaptop`) y el botón no se
/// dibuja. Quien solo lee (cuenta maestra) no entra: la ruta exige escribir.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../diseno/diseno.dart';
import '../../../nucleo/contratos/roles.dart';
import '../../../nucleo/contratos/rutas.dart';
import '../../../nucleo/permisos/permisos.dart';
import 'pantalla_importar_estado_cuenta_pdf.dart';
import 'proveedores_importacion_pdf.dart';

/// Segmento de la ruta, relativo a `Rutas.finanzas`.
const String segmentoImportarEstadoCuentaPdf = 'importar-estado-cuenta';

/// Ruta completa: `/finanzas/importar-estado-cuenta`.
const String rutaImportarEstadoCuentaPdf =
    '${Rutas.finanzas}/$segmentoImportarEstadoCuentaPdf';

/// Parámetro de la ruta con la deuda (tarjeta) con la que se llega desde su
/// ficha en Deudas. Solo propone la tarjeta: la persona puede cambiarla.
const String parametroTarjetaImportarEstadoCuentaPdf = 'tarjeta';

/// La ruta con la tarjeta [deudaId] ya propuesta (acceso desde la ficha de la
/// deuda, Deudas › tarjeta; Fase 8, EC1).
String rutaImportarEstadoCuentaPdfDeTarjeta(String deudaId) => Uri(
  path: rutaImportarEstadoCuentaPdf,
  queryParameters: {parametroTarjetaImportarEstadoCuentaPdf: deudaId},
).toString();

/// La ruta, para agregar a `rutasFinanzas()`.
GoRoute rutaDeImportarEstadoCuentaPdf() => GoRoute(
  path: segmentoImportarEstadoCuentaPdf,
  metadata: exigeAccion(Accion.escribir),
  redirect: (context, estado) {
    final disponible = ProviderScope.containerOf(
      context,
      listen: false,
    ).read(importacionPdfDisponibleProvider);
    return disponible ? null : Rutas.finanzas;
  },
  pageBuilder: (context, estado) => NoTransitionPage<void>(
    key: estado.pageKey,
    child: PantallaImportarEstadoCuentaPdf(
      tarjetaInicialId:
          estado.uri.queryParameters[parametroTarjetaImportarEstadoCuentaPdf],
    ),
  ),
);

/// Segundo acceso: «Leer estado de cuenta en PDF» en la ficha de una deuda de
/// clase tarjeta (junto a «Estado de cuenta»). **No se dibuja** fuera de la
/// laptop. Quien lo pone decide el permiso (escribir en el libro de la deuda);
/// la ruta lo vuelve a exigir. Llega con esta tarjeta ya propuesta.
class BotonLeerEstadoCuentaPdf extends ConsumerWidget {
  const BotonLeerEstadoCuentaPdf({super.key, required this.deudaId});

  final String deudaId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(importacionPdfDisponibleProvider)) {
      return const SizedBox.shrink();
    }
    return TextButton.icon(
      key: ValueKey('leer-estado-pdf-$deudaId'),
      style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
      onPressed: () =>
          context.go(rutaImportarEstadoCuentaPdfDeTarjeta(deudaId)),
      icon: const Icon(Icons.picture_as_pdf_outlined),
      label: const Text('Leer estado de cuenta en PDF'),
    );
  }
}

/// Botón de entrada (Finanzas › Importar). **No se dibuja** si la función no
/// está disponible en este dispositivo.
class BotonImportarEstadoCuentaPdf extends ConsumerWidget {
  const BotonImportarEstadoCuentaPdf({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(importacionPdfDisponibleProvider)) {
      return const SizedBox.shrink();
    }
    return TarjetaModulo(
      titulo: 'Estado de cuenta en PDF',
      icono: Icons.picture_as_pdf_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Lee el PDF de tu tarjeta en este equipo, te muestra lo que '
            'encontró y, si las cifras cuadran, lo guarda cuando tú confirmes.',
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            key: const ValueKey('importar-estado-cuenta-pdf'),
            onPressed: () => context.go(rutaImportarEstadoCuentaPdf),
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: const Text('Importar estado de cuenta (PDF)…'),
          ),
        ],
      ),
    );
  }
}
