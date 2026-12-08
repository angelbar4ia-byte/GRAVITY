/// Textos de la interfaz de «Bicicleta» en Hábitos que el dominio y el diseño
/// no traen. Sin signos de exclamación y sin palabras que culpan (CA-B-08);
/// sin diagnóstico, tratamiento ni cifras de líquidos o comida (CA-B-01).
library;

import 'package:habitos_dominio/habitos_dominio.dart'
    show mensajeEnlaceDeMusicaNoPermitido;

abstract final class TextosHabitosBici {
  static const sinSesion = 'Nadie ha entrado en este equipo.';
  static const bienvenida =
      'Aquí planeas tu salida del sábado, preparas la bici, registras lo que '
      'hiciste y cuidas la bicicleta. Todo funciona sin señal.';
  static const guardado = 'Guardado';
  static const guardadoEnElEquipo =
      'Guardado en este equipo; se sube al volver la señal.';
  static const sinNubeSeEnviara =
      'No se pudo guardar en la nube; queda en este equipo y se enviará.';
  static const noSePudoGuardar =
      'No se pudo guardar ahora. Lo que escribiste sigue aquí; inténtalo de '
      'nuevo.';
  static const agendaSinLeer =
      'No pude leer tu agenda ahora; la hora es aproximada y se ajusta cuando '
      'haya señal.';
  static const agendaSinSenal =
      'No se pudo poner la bici en la agenda ahora. Inténtalo cuando haya '
      'señal; tus datos siguen en este equipo.';

  // Primera vez (F-B5)
  static const primeraBici = 'Agrega tu bicicleta';
  static const primeraBiciAyuda =
      'Escribe un nombre y lo que marca hoy tu ciclocomputador o tu app. Si no '
      'lo sabes, déjalo en cero.';
  static const nombreBici = 'Nombre de tu bicicleta';
  static const odometroActual = 'Kilómetros que lleva hoy';
  static const tipoBici = 'Tipo (opcional)';
  static const agregarBici = 'Agregar bicicleta';

  // Navegación de B1
  static const planearSalida = 'Planear la salida';
  static const preparacion = 'Preparación';
  static const registrarSalida = 'Registrar una salida';
  static const historial = 'Historial';
  static const rutas = 'Rutas guardadas';
  static const miBici = 'Mi bici y mantenimiento';
  static const seguridad = 'Seguridad y contacto';
  static const ajustes = 'Ajustes de la bicicleta';
  static const proximaSalida = 'Tu próxima salida';

  // Planear (B2)
  static const ponerEnAgenda = 'Poner en mi agenda';
  static const agendaPuesta = 'Puse la salida y la preparación en tu agenda.';
  static const agendaPuestaConflicto =
      'Alguno de los bloques se cruza con otra cosa de tu agenda. Lo guardé '
      'igual; puedes moverlo.';
  static const yaEnAgenda = 'La salida ya está en tu agenda.';
  static const elegirRuta = 'Elegir ruta';
  static const sinRuta = 'Sin ruta';
  static const quitarRuta = 'Quitar la ruta';
  static const elegirBici = 'Elegir bicicleta';
  static const cambiarHora = 'Cambiar la hora';
  static const comoAmaneciste = '¿Cómo amaneciste?';
  static const descansado = 'Descansado';
  static const normal = 'Normal';
  static const cansado = 'Cansado';
  static const piernasTitulo = 'Piernas y salida del sábado';
  static const piernasOpciones = 'Opciones para tus piernas';
  static const revisionTitulo = 'Revisión semanal';
  static const revisionCambiaraA =
      'Esto cambia la hora de tu revisión semanal en Ajustes. Puedes '
      'deshacerlo.';
  static const revisionDomingoCambiara =
      'Esto pasa tu revisión semanal al domingo en Ajustes. Puedes '
      'deshacerlo.';
  static const confirmar = 'Confirmar';
  static const cancelar = 'Cancelar';
  static const revisionPasada = 'Pasé tu revisión a más tarde por hoy.';
  static const salidaAcortada = 'Acorté esta salida.';
  static const duracionRestaurada = 'Volví a la duración anterior.';
  static const rutaPuesta = 'Ruta elegida para esta salida.';

  // Preparación (B3)
  static const momentoViernes = 'Viernes en la noche';
  static const momentoAntes = 'Antes de salir';
  static const editarLista = 'Editar la lista';
  static const puntoPropio = 'Un punto tuyo';
  static const agregarPunto = 'Agregar un punto';
  static const hasta10 = 'Hasta 10 puntos propios de 60 caracteres.';
  static const apagarPuntos = 'Puntos del catálogo';
  static const quitar = 'Quitar';

  // Cronómetro y registro (B4)
  static const salidaRegistrada = 'Salida registrada. Gracias por avisar.';
  static const hoyNoSali = 'Hoy no salí';
  static const hoyNoSaliAyuda =
      'No pasa nada: una salida que no sale por el clima o por seguridad no '
      'rompe nada.';
  static const motivoClima = 'Por el clima';
  static const motivoSeguridad = 'Por seguridad';
  static const motivoOtra = 'Por otra razón';
  static const desnivel = 'Desnivel en metros (opcional)';
  static const distanciaInvalida = 'Escribe la distancia como un número.';
  static const desnivelInvalido = 'Escribe el desnivel como un número entero.';
  static const unaSalidaPorDia =
      'Ya hay una salida guardada ese día; al guardar se corrige.';
  static const empezarAyuda = 'Empieza y termina parado, en un lugar seguro.';

  // Historial (B5)
  static const kmPorSemana = 'Kilómetros por semana';
  static const sinSalidas = 'Todavía no hay salidas guardadas.';
  static const borrarSalida = 'Quitar esta salida';

  // Rutas (B6)
  static const nuevaRuta = 'Nueva ruta';
  static const editarRuta = 'Editar la ruta';
  static const nombreRuta = 'Nombre de la ruta';
  static const distanciaKm = 'Distancia en km (opcional)';
  static const desnivelRuta = 'Desnivel en metros (opcional)';
  static const tiempoRuta = 'Tiempo estimado en minutos (opcional)';
  static const dificultad = 'Dificultad de 1 a 5 (opcional)';
  static const enlaceRuta = 'Enlace a tu mapa (https, opcional)';
  static const notaRuta = 'Nota (opcional, solo en este equipo)';
  static const tramos = 'Tramos (opcional)';
  static const agregarTramo = 'Agregar un tramo';
  static const metros = 'Metros';
  static const favorita = 'Favorita';
  static const borrarRuta = 'Borrar la ruta';
  static const rutasSoloAqui =
      'Tus rutas se guardan solo en este equipo. Si lo pierdes, se pierden, '
      'salvo que tengas un respaldo local.';
  static const lecturaBloqueada =
      'Escribe tu PIN para abrir lo reservado y ver tus rutas y tu contacto.';
  static const enlaceInvalido = 'El enlace debe empezar por https://.';
  static const rutaInvalida = 'Revisa los datos de la ruta.';

  /// Una lista de música solo acepta servicios de música conocidos (B7-M5): un
  /// enlace de mapa o de ruta se queda en el equipo, no sube como «lista».
  static const listaSoloMusica = mensajeEnlaceDeMusicaNoPermitido;

  // Mi bici (B7)
  static const anotarLectura = 'Anotar lo que marca mi bici';
  static const lecturaKm = 'Kilómetros que marca';
  static const cambiarIntervalos = 'Cambiar intervalos';
  static const intervalosAyuda =
      'Deja en blanco un intervalo para no usarlo. Un intervalo de 0 no vale.';
  static const intervaloKm = 'Cada (km)';
  static const intervaloSemanas = 'o cada (semanas)';
  static const volverAValoresIniciales = 'Volver a los valores iniciales';
  static const hechoGuardado = 'Hecho. Guardé la fecha y los kilómetros.';
  static const mantenimientoSinBici = 'Primero agrega tu bicicleta.';
  static const susBicis = 'Mis bicicletas';
  static const activa = 'Activa';
  static const hacerActiva = 'Usar esta';
  static const borrarBici = 'Borrar la bicicleta';
  static const borrarBiciAyuda =
      'Se borran también sus mantenimientos y lecturas. Las salidas se quedan '
      'sin bicicleta.';
  static const nuevaBici = 'Otra bicicleta';

  // Seguridad (B8)
  static const contactoTitulo = 'Mi contacto de confianza';
  static const nombreContacto = 'Nombre';
  static const telefonoContacto = 'Teléfono';
  static const mensajeContacto = 'Mi mensaje (opcional)';
  static const quitarContacto = 'Quitar mi contacto';
  static const contactoInvalido = 'Revisa el nombre y el teléfono.';
  static const llamarAEmergencias = 'Llamar a emergencias';
  static const soloTextos =
      'Aquí ves solo los textos. Tu contacto está solo en tu teléfono.';

  // Ajustes (B9)
  static const valoresSalida = 'Valores de la salida';
  static const duracionPrevista = 'DURACIÓN PREVISTA';
  static const margenRevision = 'MARGEN ANTES DE LA REVISIÓN';
  static const avisoLarga = 'AVISO DE SALIDA MUCHO MÁS LARGA';
  static const metaMensual = 'META DEL MES';
  static const horaSalida = 'HORA DE SALIDA';
  static const avisoSalida = 'AVISO ANTES DE SALIR';
  static const cargaPiernas = 'LA RUTA CUENTA COMO CARGA DE PIERNAS';
  static const emergencias = 'Número de emergencias';
  static const emergenciasAyuda =
      'El de tu país. Por omisión 911 (confírmalo para tu país).';
  static const musica = 'Mis listas de música';
  static const nombreLista = 'Nombre de la lista';
  static const enlaceLista = 'Enlace https de la lista';
  static const agregarLista = 'Agregar una lista';
  static const enlacesClima = 'Mi clima y mi mapa';
  static const enlaceClima = 'Enlace a mi app de clima (https)';
  static const enlaceMapa = 'Enlace a mi mapa (https)';
  static const guardarEnlaces = 'Guardar mis enlaces';
  static const enlacesGuardados = 'Guardé tus enlaces en este equipo.';
  static const sobreEstaGuia = 'Sobre esta guía';

  // Modo pareja o equipo (decisión D31, 8/dic/2026). Los textos de la tarjeta, las
  // filas y el aviso del caso 55000 viven en `diseno/pareja/textos_pareja.dart`;
  // aquí solo lo que dice la pantalla al terminar cada acción.
  static const parejaPidioAceptar =
      'Listo. Se comparte tu salida planeada cuando las dos personas aceptan.';
  static const parejaYaCompartes =
      'Listo. Ahora compartes tu salida planeada con tu pareja.';
  static const parejaRechazada = 'Rechazaste la oferta. No se compartió nada.';
  static const parejaRevocada =
      'Dejaste de compartir. Se cerró para las dos personas y se borró lo '
      'compartido.';
  static const parejaRevocadaEnCola =
      'Dejaste de compartir. Se borró en este equipo; se cerrará para las dos '
      'personas cuando haya conexión.';
  static const parejaNoSePudo = 'No se pudo completar. Inténtalo otra vez.';
  static const compartirMiSalida = 'Compartir mi salida del sábado';
  static const compartidaOk = 'Tu pareja ya ve tu salida planeada.';
  static const compartidaSinSenal =
      'Sin conexión: se enviará a tu pareja cuando haya señal.';
  static const compartidaSinVinculo =
      'Todavía no se comparte nada: falta que las dos personas acepten.';
  static const compartidaOtroEquipo =
      'Este equipo no comparte tu salida. Hazlo desde tu teléfono.';
  static const compartidaRevocando =
      'Estás dejando de compartir. Espera a tener conexión.';
  static const compartidaNoSePudo =
      'No se pudo compartir ahora. Tu salida planeada quedó guardada en este '
      'equipo.';

  // Contenido
  static const mantenimientoYGuia =
      'Los intervalos de mantenimiento y los textos de seguridad son un punto '
      'de partida.';

  /// Todos los textos (para las pruebas de tono y de contenido).
  static List<String> get todos => [
    sinSesion,
    bienvenida,
    guardado,
    guardadoEnElEquipo,
    sinNubeSeEnviara,
    noSePudoGuardar,
    agendaSinLeer,
    agendaSinSenal,
    primeraBici,
    primeraBiciAyuda,
    nombreBici,
    odometroActual,
    tipoBici,
    agregarBici,
    planearSalida,
    preparacion,
    registrarSalida,
    historial,
    rutas,
    miBici,
    seguridad,
    ajustes,
    proximaSalida,
    ponerEnAgenda,
    agendaPuesta,
    agendaPuestaConflicto,
    yaEnAgenda,
    elegirRuta,
    sinRuta,
    quitarRuta,
    elegirBici,
    cambiarHora,
    comoAmaneciste,
    descansado,
    normal,
    cansado,
    piernasTitulo,
    piernasOpciones,
    revisionTitulo,
    revisionCambiaraA,
    revisionDomingoCambiara,
    confirmar,
    cancelar,
    revisionPasada,
    salidaAcortada,
    duracionRestaurada,
    rutaPuesta,
    momentoViernes,
    momentoAntes,
    editarLista,
    puntoPropio,
    agregarPunto,
    hasta10,
    apagarPuntos,
    quitar,
    salidaRegistrada,
    hoyNoSali,
    hoyNoSaliAyuda,
    motivoClima,
    motivoSeguridad,
    motivoOtra,
    desnivel,
    distanciaInvalida,
    desnivelInvalido,
    unaSalidaPorDia,
    empezarAyuda,
    kmPorSemana,
    sinSalidas,
    borrarSalida,
    nuevaRuta,
    editarRuta,
    nombreRuta,
    distanciaKm,
    desnivelRuta,
    tiempoRuta,
    dificultad,
    enlaceRuta,
    notaRuta,
    tramos,
    agregarTramo,
    metros,
    favorita,
    borrarRuta,
    rutasSoloAqui,
    lecturaBloqueada,
    enlaceInvalido,
    rutaInvalida,
    listaSoloMusica,
    anotarLectura,
    lecturaKm,
    cambiarIntervalos,
    intervalosAyuda,
    intervaloKm,
    intervaloSemanas,
    volverAValoresIniciales,
    hechoGuardado,
    mantenimientoSinBici,
    susBicis,
    activa,
    hacerActiva,
    borrarBici,
    borrarBiciAyuda,
    nuevaBici,
    contactoTitulo,
    nombreContacto,
    telefonoContacto,
    mensajeContacto,
    quitarContacto,
    contactoInvalido,
    llamarAEmergencias,
    soloTextos,
    valoresSalida,
    duracionPrevista,
    margenRevision,
    avisoLarga,
    metaMensual,
    horaSalida,
    avisoSalida,
    cargaPiernas,
    emergencias,
    emergenciasAyuda,
    musica,
    nombreLista,
    enlaceLista,
    agregarLista,
    enlacesClima,
    enlaceClima,
    enlaceMapa,
    guardarEnlaces,
    enlacesGuardados,
    sobreEstaGuia,
    parejaPidioAceptar,
    parejaYaCompartes,
    parejaRechazada,
    parejaRevocada,
    parejaRevocadaEnCola,
    parejaNoSePudo,
    compartirMiSalida,
    compartidaOk,
    compartidaSinSenal,
    compartidaSinVinculo,
    compartidaOtroEquipo,
    compartidaRevocando,
    compartidaNoSePudo,
    mantenimientoYGuia,
  ];
}
