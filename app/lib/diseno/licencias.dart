/// Registro de las licencias de lo que la app incluye de terceros y Flutter no
/// agrega solo, para que aparezcan en la pantalla de licencias: las fuentes
/// (SIL Open Font License 1.1) y el código nativo de lectura de PDF de
/// Finanzas (PDFium y pdfium-binaries).
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Fuentes incluidas y la ruta de su licencia dentro de los recursos.
const Map<String, String> licenciasFuentes = {
  'Chakra Petch': 'assets/fonts/ChakraPetch/OFL.txt',
  'IBM Plex Sans': 'assets/fonts/IBMPlexSans/OFL.txt',
  'IBM Plex Mono': 'assets/fonts/IBMPlexMono/OFL.txt',
  'Inter': 'assets/fonts/Inter/OFL.txt',
  'Plus Jakarta Sans': 'assets/fonts/PlusJakartaSans/OFL.txt',
};

/// Código de terceros que la lectura de PDF (Finanzas) deja dentro de la app,
/// y la ruta del texto de su licencia. Los textos son los reales, sin
/// modificar:
///
/// - `PDFium`: licencia del propio PDFium (encabezado BSD de 3 cláusulas del
///   proyecto más el texto de Apache-2.0).
/// - `pdfium-binaries`: MIT; quien compila y publica los binarios de PDFium
///   que el paquete descarga al compilar la app.
///
/// `pdfrx_engine` y `pdfium_dart` (MIT) **no se registran aquí**: Flutter ya
/// agrega solo el `LICENSE` de cada paquete de `package_config.json` al
/// `NOTICES.Z` de la app (verificado al armar el paquete: aparecen como
/// `pdfrx_engine` y `pdfium_dart`), y registrarlos otra vez los mostraba
/// duplicados en la pantalla de licencias. El texto es el mismo (el de los
/// paquetes 0.9.3 y 0.4.3 fijados en `pubspec.yaml`); `licencias_test.dart`
/// comprueba que sus `LICENSE` existen.
///
/// Falta (ver `docs/specs/fase-8-finanzas-importar-estado-cuenta.md`, 16.10):
/// los avisos de las bibliotecas de terceros que van dentro de ese binario
/// exacto (`chromium/8125`), que solo vienen en el archivo que se descarga al
/// compilar y no en ningún paquete del repositorio.
const Map<String, String> licenciasNativas = {
  'PDFium': 'assets/licencias/PDFium.txt',
  'pdfium-binaries': 'assets/licencias/pdfium-binaries-MIT.txt',
};

var _registradas = false;

/// Agrega las licencias de las fuentes y de PDFium al
/// `LicenseRegistry`. Se llama una vez en `main()`; llamarla de nuevo no hace
/// nada.
void registrarLicenciasFuentes() {
  if (_registradas) return;
  _registradas = true;
  LicenseRegistry.addLicense(() async* {
    for (final MapEntry(key: nombre, value: ruta) in [
      ...licenciasFuentes.entries,
      ...licenciasNativas.entries,
    ]) {
      final texto = await rootBundle.loadString(ruta);
      yield LicenseEntryWithLineBreaks([nombre], texto);
    }
  });
}
