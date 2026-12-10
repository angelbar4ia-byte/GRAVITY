/// Ajustes › Acerca de: qué es la app y el acceso a la lista de licencias de
/// lo que lleva dentro de terceros (las fuentes, PDFium y los paquetes).
library;

import 'package:flutter/material.dart';

import '../marco_seccion.dart';
import '../secciones_ajustes.dart';

/// Texto que el lector de pantalla dice del botón de licencias.
const etiquetaBotonLicencias =
    'Licencias. Ver los avisos de las fuentes y del código de terceros que '
    'lleva la app';

/// Abre la lista de licencias del sistema (`LicensePage`), alimentada por el
/// `LicenseRegistry` (Flutter agrega solo la de cada paquete; las fuentes y
/// PDFium las registra `registrarLicenciasFuentes`).
void abrirLicencias(BuildContext context) {
  showLicensePage(context: context, applicationName: 'GRAVITY');
}

class PantallaAcerca extends StatelessWidget {
  const PantallaAcerca({super.key});

  @override
  Widget build(BuildContext context) => MarcoSeccion(
    seccion: SeccionAjustes.acerca,
    hijos: [
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: Semantics(
          button: true,
          label: etiquetaBotonLicencias,
          onTap: () => abrirLicencias(context),
          excludeSemantics: true,
          child: OutlinedButton.icon(
            key: const ValueKey('acerca-licencias'),
            onPressed: () => abrirLicencias(context),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(48, 48),
              // 48 dp también con la densidad compacta de la laptop.
              visualDensity: VisualDensity.standard,
            ),
            icon: const Icon(Icons.gavel_outlined),
            label: const Text('Licencias'),
          ),
        ),
      ),
      const SizedBox(height: 16),
      const NotaAjustes(
        'GRAVITY reúne en una sola app tus finanzas, hábitos, cuidados, '
        'alimentación y casa.',
        icono: Icons.blur_circular,
      ),
      const SizedBox(height: 16),
      const NotaAjustes(
        'La app lleva fuentes y código de terceros (por ejemplo, PDFium para '
        'leer estados de cuenta). Aquí puedes ver sus avisos de licencia.',
        icono: Icons.description_outlined,
      ),
    ],
  );
}
