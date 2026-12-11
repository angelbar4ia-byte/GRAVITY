/// Frases fijas de la voz de salida (spec fase-8 registro por voz, 5.3; D6).
///
/// La función de voz recibe un [FraseFija], **no un texto**: no hay forma de
/// pasarle una cifra, un comercio, una cuenta ni un nombre. El texto hablado de
/// cada valor está aquí, fijo.
library;

import 'modelos_voz.dart' show TipoPreguntaVoz;
import 'traspasos_voz.dart' show PreguntaDeTraspaso;

enum FraseFija {
  escuchando('Te escucho.'),
  reviseYGuarda('Entendí tus movimientos. Revisa y guarda.'),
  tocaGuardar('Revisa y toca Guardar.'),
  tocaConfirmar('Revisa y toca Confirmar.'),
  traspasoListo('Entendí. Revisa y toca Confirmar.'),
  preguntaSujetoDelDeposito('¿Lo depositaste tú o te lo depositaron?'),
  preguntaOrigen('¿De qué cuenta sale?'),
  preguntaDestino('¿A qué cuenta entra?'),
  preguntaSubcuenta('¿Para qué servicio de la casa?'),
  propuestaEnviada('Propuesta enviada. Falta que la confirme la otra persona.'),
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
      this == FraseFija.guardado ||
      this == FraseFija.sinSenal ||
      this == FraseFija.propuestaEnviada;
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

/// La frase fija de la pregunta de un traspaso (sin cifras ni nombres).
FraseFija fraseDePreguntaDeTraspaso(PreguntaDeTraspaso p) => switch (p) {
  PreguntaDeTraspaso.sujetoDelDeposito => FraseFija.preguntaSujetoDelDeposito,
  PreguntaDeTraspaso.monto => FraseFija.preguntaMonto,
  PreguntaDeTraspaso.origen => FraseFija.preguntaOrigen,
  PreguntaDeTraspaso.destino => FraseFija.preguntaDestino,
  PreguntaDeTraspaso.subcuenta => FraseFija.preguntaSubcuenta,
};
