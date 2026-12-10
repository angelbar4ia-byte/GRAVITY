/// El estado de cuenta ficticio «Banco Ejemplo, tarjeta, plantilla @1»
/// (sección 10.1, **cifras inventadas**) escrito como PDF de verdad, para
/// probar el camino completo con la librería: PDF → texto con posiciones →
/// lector del dominio → cuadre.
///
/// Reusa la ayuda de las pruebas del dominio (que arma el documento con
/// posiciones) y la convierte en un PDF con el generador. Todo en memoria.
library;

import 'dart:typed_data';

import 'package:finanzas_dominio/finanzas_dominio.dart' show DocumentoDeTexto;

// ignore: avoid_relative_lib_imports
import '../../../../../paquetes/finanzas_dominio/test/ayuda_estado_cuenta.dart'
    as dominio;
import 'generador_pdf.dart';

/// Las páginas del estado ficticio como [PaginaDePrueba] (mismas posiciones).
List<PaginaDePrueba> paginasDelFicticio({
  Map<String, int> importes = const {},
  Map<String, String> textos = const {},
  Set<String> sinFila = const {},
  Map<String, String> renombres = const {},
  bool barajar = false,
}) {
  final DocumentoDeTexto doc = dominio.armarEstadoFicticio(
    importes: importes,
    textos: textos,
    sinFila: sinFila,
    renombres: renombres,
    barajar: barajar,
  );
  return [
    for (final p in doc.paginas)
      PaginaDePrueba([
        for (final l in p.lineas)
          for (final f in l.fragmentos) TextoColocado(f.texto, f.x, f.y),
      ]),
  ];
}

/// El estado ficticio como bytes de PDF.
Uint8List pdfDelFicticio({
  bool comprimido = false,
  Map<String, int> importes = const {},
  Map<String, String> textos = const {},
  Set<String> sinFila = const {},
  Map<String, String> renombres = const {},
  bool barajar = false,
}) => generarPdf(
  paginasDelFicticio(
    importes: importes,
    textos: textos,
    sinFila: sinFila,
    renombres: renombres,
    barajar: barajar,
  ),
  comprimido: comprimido,
);

/// Datos personales INVENTADOS que el PDF ficticio imprime (R5): no deben
/// aparecer en nada que se guarde, se muestre en un error o se registre.
const titularInventado = dominio.titularInventado;
const domicilioInventado = dominio.domicilioInventado;
const rfcInventado = dominio.rfcInventado;
const cuentaCompletaInventada = dominio.cuentaCompletaInventada;
