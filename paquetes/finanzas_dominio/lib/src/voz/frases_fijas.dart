/// Frases fijas de la voz de salida (spec fase-8 registro por voz, 5.3; D6).
///
/// La función de voz recibe un [FraseFija], **no un texto**: no hay forma de
/// pasarle una cifra, un comercio, una cuenta ni un nombre. El texto hablado de
/// cada valor está aquí, fijo.
library;

import 'modelos_voz.dart' show TipoPreguntaVoz;

enum FraseFija {
  escuchando('Te escucho.'),
  reviseYGuarda('Entendí tus movimientos. Revisa y guarda.'),
  tocaGuardar('Revisa y toca Guardar.'),
  preguntaMonto('Necesito saber cuánto fue.'),
  preguntaCuenta('¿Con qué cuenta?'),
  preguntaCategoria('¿De qué categoría?'),
  preguntaQuienPago('¿Quién pagó?'),
  preguntaLibro('¿En cuál libro?'),
  preguntaFecha('¿Qué día fue?'),
  revisaCampoAmbar('Revisa lo que está en amarillo.'),
  noEntendi('No te entendí. Intenta otra vez.'),
  guardado('Listo, guardado.'),
  sinSenal('Guardado en el teléfono. Se sube cuando vuelva la señal.'),
  noCabeEnTarjeta('Esa compra no cabe en la tarjeta.'),
  esoNoPorVoz('Eso todavía no lo registro por voz.'),
  muchosMovimientos('Son muchos a la vez. Dime los primeros.');

  const FraseFija(this.texto);

  /// Lo que se dice. Sin cifras, sin números en palabras y sin `\$`.
  final String texto;

  /// Las que anuncian el resultado: se omiten sin modo Casa, sin tablet pública
  /// y sin modo privado de montos (5.3).
  bool get anunciaResultado =>
      this == FraseFija.guardado || this == FraseFija.sinSenal;
}

/// La frase fija de una pregunta, o `null` si no tiene (el motivo se pide solo
/// en pantalla).
FraseFija? fraseDePregunta(TipoPreguntaVoz tipo) => switch (tipo) {
  TipoPreguntaVoz.monto => FraseFija.preguntaMonto,
  TipoPreguntaVoz.cuenta => FraseFija.preguntaCuenta,
  TipoPreguntaVoz.libro => FraseFija.preguntaLibro,
  TipoPreguntaVoz.quienPago => FraseFija.preguntaQuienPago,
  TipoPreguntaVoz.categoria => FraseFija.preguntaCategoria,
  TipoPreguntaVoz.fecha => FraseFija.preguntaFecha,
  TipoPreguntaVoz.motivo => null,
};
