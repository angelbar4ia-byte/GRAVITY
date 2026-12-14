/// Textos fijos de la pantalla «Registrar por voz» (spec fase-8 registro por
/// voz, 3.2 a 3.5 y 5.1). Ninguno lleva cifras, nombres ni frases dictadas:
/// las cifras y los nombres salen de los datos y solo se pintan en pantalla.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart'
    show
        AvisoDeTurno,
        CodigoErrorVoz,
        PreguntaDeTraspaso,
        TipoAviso,
        TipoPreguntaVoz,
        TipoTraspaso;

import '../reconocedor/reconocedor_voz.dart';

const tituloRegistrarPorVoz = 'Registrar por voz';
const ejemploDeVoz = 'Di: cien de gasolina y ochenta de tortillas';
const ejemploDeEscribir = 'Escribe: cien de gasolina y ochenta de tortillas';
const avisoOidoCercano = 'Lo que digas aquí lo puede oír quien esté cerca.';
const textoRevisandoMicrofono = 'Revisando el micrófono…';
const textoSemanaCerrada =
    'Esa fecha cae en una semana ya cerrada y el cierre de esa semana no '
    'cambia. Elige una opción para poder guardar.';
const textoCrearLibro = '¿Quieres crear ese libro?';
const textoCrearLibroSinPareja =
    'Un libro compartido necesita a otra persona adulta con Finanzas y no '
    'hay otra en el hogar. No se creó nada.';
const textoCrearLibroVariasPersonas =
    'Hay más de una persona con quien compartirlo: créalo en Ajustes de '
    'Finanzas, en la laptop, eligiendo con quién. No se creó nada.';
const textoCrearLibroYaExiste =
    'Ya existe un libro compartido con ese nombre. No se creó nada.';
const textoLibroSinCuentas =
    'Todavía no tiene cuentas para pagar: agrégalas en el registro manual o '
    'en Ajustes. Lo que dictaste sigue en el libro de la tarjeta; revísalo '
    'antes de guardar.';
const textoCrearLibroSoloLectura =
    'Esta cuenta solo consulta: no puede crear libros. No se creó nada.';
const textoSinLibro = 'No tienes un libro donde registrar.';
const textoSinPermiso = 'No tengo permiso para usar el micrófono.';
const pasosSinPermiso =
    'Abre los ajustes del teléfono, entra a Apps, GRAVITY, Permisos y '
    'activa Micrófono. Mientras tanto puedes escribir la frase.';
const textoSinModelo =
    'Para hablar necesito el reconocimiento de voz sin conexión en español de '
    'México.';
const pasosSinModelo =
    'En el teléfono: Ajustes › Idioma y entrada de texto › Dictado por voz › '
    'Reconocimiento de voz sin conexión › Español (México) › Instalar. '
    'Después vuelve a esta pantalla.';
const textoAndroidViejo =
    'Necesito Android 13 o más para reconocer tu voz sin conexión.';
const textoSoloEscribir = 'Aquí se escribe la frase: mismas tarjetas y preguntas.';
const textoApagadoPorPrueba =
    'El dictado se enciende cuando termine la prueba en tu teléfono. Mientras '
    'tanto, escribe la frase.';
const textoTabletPublica =
    'En la tablet de la casa se escribe la frase. El micrófono está en tu '
    'teléfono y en la tablet personal.';

String textoDeSinModelo(MotivoSinModelo? m) => switch (m) {
  MotivoSinModelo.androidViejo => textoAndroidViejo,
  _ => textoSinModelo,
};

String textoDeError(CodigoErrorVoz c) => switch (c) {
  CodigoErrorVoz.sinPermiso => textoSinPermiso,
  CodigoErrorVoz.sinModeloLocal =>
    'El reconocimiento sin conexión no respondió. No uso la red para '
        'escucharte.',
  CodigoErrorVoz.ocupado => 'El micrófono está ocupado. Intenta otra vez.',
  CodigoErrorVoz.sinAudio => 'No pude oír el audio. Intenta otra vez.',
  CodigoErrorVoz.noEntendi => 'No te entendí. Intenta otra vez o escribe.',
  CodigoErrorVoz.tiempo => 'No te oí. Intenta otra vez o escribe.',
  CodigoErrorVoz.sinReconocedor =>
    'Este teléfono no tiene reconocimiento de voz disponible.',
  CodigoErrorVoz.desconocido => 'No te entendí. Intenta otra vez o escribe.',
};

String textoDeAviso(AvisoDeTurno a) => switch (a) {
  AvisoDeTurno.noEntendi => 'No entendí un movimiento. Intenta otra vez o escribe.',
  AvisoDeTurno.respuestaNoEntendida => 'No entendí esa respuesta.',
  AvisoDeTurno.guardarBloqueadoPorFaltantes =>
    'Falta algo en rojo antes de guardar.',
  AvisoDeTurno.guardarBloqueadoPorAvisos =>
    'Revisa los avisos antes de guardar: se guarda con un toque.',
  AvisoDeTurno.nadaQueBorrar => 'No hay nada que borrar en esta sesión.',
  AvisoDeTurno.muchosMovimientos => 'Son muchos a la vez; dime los primeros ocho.',
  AvisoDeTurno.esoNoPorVoz =>
    'Eso todavía no lo registro por voz; ábrelo en Transferir o en Deudas.',
  AvisoDeTurno.montoNoValido => 'Ese monto no es válido.',
  AvisoDeTurno.tocaGuardar => 'Revisa y toca «Guardar todo» para guardar.',
  AvisoDeTurno.montoFueraDeRango => 'Monto fuera de rango.',
  AvisoDeTurno.tocaConfirmar => 'Revisa y toca «Confirmar» para registrarlo.',
  AvisoDeTurno.unTraspasoPorFrase =>
    'Dime un traspaso a la vez: depósito, retiro, transferencia o pago.',
  AvisoDeTurno.retiroDeTarjeta =>
    'No se puede sacar efectivo de una tarjeta de crédito por voz.',
  AvisoDeTurno.pagoConTarjeta =>
    'Una tarjeta de crédito no paga otra tarjeta: paga con efectivo o banco.',
  AvisoDeTurno.destinoTarjeta =>
    'Para pagar una tarjeta di «pagué la tarjeta» con el monto.',
  AvisoDeTurno.ahorroNoPorVoz =>
    'Los movimientos de ahorro no se registran por voz: usa Ahorro.',
  AvisoDeTurno.sinRutaEntrePersonas =>
    'Esa transferencia no existe entre esas personas. Revísala en Transferencias.',
  AvisoDeTurno.traspasoSoloHoy =>
    'Los traspasos por voz se registran con la fecha de hoy.',
  AvisoDeTurno.montoSobreTope =>
    'Ese monto es demasiado grande para registrarlo por voz.',
};

String textoDePregunta(TipoPreguntaVoz tipo, {required bool varias}) =>
    switch (tipo) {
      TipoPreguntaVoz.monto => '¿De cuánto fue?',
      TipoPreguntaVoz.cuenta =>
        varias ? '¿Con qué cuenta fueron?' : '¿Con qué cuenta fue?',
      TipoPreguntaVoz.libro => '¿En cuál libro?',
      TipoPreguntaVoz.quienPago => '¿Quién pagó?',
      TipoPreguntaVoz.categoria =>
        varias ? '¿De qué categoría fueron?' : '¿De qué categoría?',
      TipoPreguntaVoz.fecha => '¿Qué día fue?',
      TipoPreguntaVoz.motivo => '¿Cuál es el motivo?',
    };

String tituloDeAvisoDeLote(TipoAviso t) => switch (t) {
  TipoAviso.noCabeEnTarjeta => 'No cabe en la tarjeta',
  TipoAviso.posibleDuplicado => 'Parece repetido',
  TipoAviso.montoAtipico => 'Monto atípico',
  TipoAviso.montoMuyAlto => 'Monto muy alto',
  TipoAviso.fechaFutura => 'La fecha es futura',
};

String detalleDeAvisoDeLote(TipoAviso t) => switch (t) {
  TipoAviso.noCabeEnTarjeta =>
    'Cambia la cuenta, quita la tarjeta o registra primero un pago.',
  TipoAviso.posibleDuplicado => 'Ya hay un gasto igual hace unos minutos.',
  TipoAviso.montoAtipico => 'Es mucho más de lo habitual. Revisa el monto.',
  TipoAviso.montoMuyAlto => 'Es de \$100,000 o más. Confirma que es correcto.',
  TipoAviso.fechaFutura => 'No se registra con fecha futura: cámbiala.',
};

String botonDeAvisoDeLote(TipoAviso t) => t == TipoAviso.posibleDuplicado
    ? 'Sí, es otro'
    : 'Es correcto';

String tituloDeTraspaso(TipoTraspaso t) => switch (t) {
  TipoTraspaso.deposito => 'Depósito',
  TipoTraspaso.retiro => 'Retiro',
  TipoTraspaso.entreCuentas => 'Transferencia entre tus cuentas',
  TipoTraspaso.pagoTarjeta => 'Pago de tarjeta',
  TipoTraspaso.entrePersonas => 'Proponer una transferencia',
};

String textoDePreguntaDeTraspaso(PreguntaDeTraspaso p) => switch (p) {
  PreguntaDeTraspaso.sujetoDelDeposito => '¿Lo depositaste tú o te lo depositaron?',
  PreguntaDeTraspaso.monto => '¿De cuánto fue?',
  PreguntaDeTraspaso.origen => '¿De qué cuenta sale?',
  PreguntaDeTraspaso.destino => '¿A qué cuenta entra?',
  PreguntaDeTraspaso.subcuenta => '¿Para qué subcuenta de la casa?',
};

const textoPropuestaEnviada =
    'Propuesta enviada. No se movió dinero: quien la recibe la confirma.';
/// Texto fijo (sin cifras) cuando la propuesta queda en la cola sin conexión.
/// Es el mismo `avisoTransferenciaSeEnviaConSenal` de la cola, con punto.
const textoPropuestaEnCola = 'Se enviará cuando haya señal.';
const textoPropuestaAviso =
    'Solo propones: el dinero no se mueve hasta que la otra persona confirme.';
