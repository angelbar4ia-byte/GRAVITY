/// Lo que decide la pestaña **Armar** de la sección «Presupuesto» (Fase 8,
/// etapa 4; `docs/specs/fase-8-finanzas-presupuesto-seccion.md`, 5.2): el
/// estado de cada paso («Listo», «Falta», «Revisa»), «Lo que falta» y los
/// datos que pide el mes y «Hoy». Dart puro: no toca la pantalla ni el
/// reloj (recibe `hoy`), no inventa datos ni rellena nada, y el dinero va en
/// centavos.
library;

import 'package:finanzas_dominio/finanzas_dominio.dart'
    hide Semaforo, formatearCentavos, TipoLibro, puntosBaseEnCien;
import 'package:finanzas_dominio/finanzas_dominio.dart' as dom show Semaforo;

import 'presupuesto_prevision.dart';

/// Los seis pasos de Armar, en orden. El tercero (sobres de pagos grandes) es
/// opcional: sin pagos grandes no «Falta», se queda en «Opcional».
enum ClavePaso {
  ingresos('Ingresos'),
  compromisos('Compromisos fijos'),
  sobres('Sobres de pagos grandes'),
  variables('Partidas variables'),
  deudas('Deudas'),
  remanente('Remanente y ahorro');

  const ClavePaso(this.titulo);

  final String titulo;

  /// Número del paso (1 a 6).
  int get numero => index + 1;
}

enum EstadoDePaso {
  listo('Listo'),
  falta('Falta'),
  revisa('Revisa'),

  /// Solo el paso 3: no es obligatorio.
  opcional('Opcional');

  const EstadoDePaso(this.texto);

  final String texto;
}

class PasoDeArmar {
  const PasoDeArmar(this.clave, this.estado, {this.nota});

  final ClavePaso clave;
  final EstadoDePaso estado;

  /// Por qué está en «Falta» o «Revisa» (sin cifras: las cifras las dibuja la
  /// pantalla con su botón de «ocultar montos»).
  final String? nota;

  /// «Paso 3 de 6, Sobres de pagos grandes, Revisa» para el lector de
  /// pantalla.
  String get etiquetaSemantica =>
      'Paso ${clave.numero} de ${ClavePaso.values.length}, ${clave.titulo}, '
      '${estado.texto}';
}

/// Una fila de «Lo que falta»: texto y el paso al que lleva su botón. Si trae
/// [monto], la pantalla lo dibuja al final del texto con el formato de
/// montos (que respeta «ocultar montos»).
class FaltaDeArmar {
  const FaltaDeArmar(this.paso, this.clave, this.texto, {this.monto});

  /// `null` cuando la fila lleva al resumen (activar la semana).
  final ClavePaso? paso;

  /// Identificador estable de la fila (para las pruebas y las llaves).
  final String clave;
  final String texto;
  final int? monto;
}

/// Todo lo que Armar muestra de un libro y una semana.
class ResumenDeArmar {
  const ResumenDeArmar({
    required this.semana,
    required this.vista,
    required this.pasos,
    required this.faltas,
    required this.compromisosEnOtro,
    required this.semanaActivada,
    required this.prevision,
    required this.cascada,
    this.reservasDobles = const [],
  });

  final Semana semana;
  final VistaSemana vista;
  final List<PasoDeArmar> pasos;
  final List<FaltaDeArmar> faltas;

  /// Cuántos compromisos vigentes siguen en «Otro» («Revisa N compromisos en
  /// Otro»).
  final int compromisosEnOtro;
  final bool semanaActivada;

  /// Los sobres de pagos grandes evaluados a hoy.
  final ResumenDePrevision prevision;

  /// La cascada con lo que se aparta para los pagos grandes.
  final CascadaConPrevision cascada;

  /// Reservas que cuentan doble con un pago grande.
  final List<Compromiso> reservasDobles;

  /// El plan con la configuración de hoy (lo que se activaría).
  PlanSemanal get plan => vista.planConfiguracion.plan;

  PasoDeArmar paso(ClavePaso clave) => pasos[clave.index];

  /// Hay algo que activar (un ingreso o una partida): sin esto, «Activar
  /// semana» no tiene sentido y no se ofrece.
  bool get hayQueActivar => plan.ingreso > 0 || plan.partidas.isNotEmpty;

  /// La semana ya se vive o se cerró: no se activa otra vez.
  bool get sePuedeActivar => hayQueActivar && !semanaActivada;
}

bool _vigente(EstadoDeConfiguracion e) =>
    e == EstadoDeConfiguracion.vigente ||
    e == EstadoDeConfiguracion.terminaPronto;

/// Compromisos que cuentan hoy (ni pausados ni dados de baja).
List<Compromiso> compromisosVigentes(
  DatosFinanzas d,
  String libroId,
  Fecha hoy,
) => [
  for (final c in d.compromisosDe(libroId))
    if (_vigente(estadoDeCompromiso(c, hoy))) c,
];

/// Ingresos que cuentan hoy.
List<Ingreso> ingresosVigentes(DatosFinanzas d, String libroId, Fecha hoy) => [
  for (final i in d.ingresosDe(libroId))
    if (_vigente(estadoDeIngreso(i, hoy))) i,
];

/// Arma el resumen de Armar para [libroId] en la semana de [hoy]. [prevision]
/// son los pagos grandes del libro (sin ellos, el paso 3 queda «Opcional»).
ResumenDeArmar resumenDeArmar(
  DatosFinanzas d,
  String libroId,
  Fecha hoy, {
  PrevisionDelLibro prevision = PrevisionDelLibro.vacia,
}) {
  d = conPrevisionDelLibro(d, prevision);
  final semana = Semana.de(hoy);
  final vista = vistaSemana(d, libroId, semana, hoy: hoy);
  final plan = vista.planConfiguracion.plan;
  final activada = d.semanaGuardada(libroId, semana) != null;
  final resPrev = resumenDePrevision(d, prevision, libroId, hoy);
  final cascada = CascadaConPrevision(
    plan,
    aportacionDePrevisionEnPlan(vista.planConfiguracion),
  );
  final dobles = reservasDobles(d, prevision, libroId, hoy);
  final anulados = pagosAnulados(d, prevision);

  // 1. Ingresos.
  final ingresos = ingresosVigentes(d, libroId, hoy);
  final seguros = [
    for (final i in ingresos)
      if (i.certeza != Certeza.incierta) i,
  ];
  final PasoDeArmar ingresosPaso;
  if (ingresos.isEmpty) {
    ingresosPaso = const PasoDeArmar(
      ClavePaso.ingresos,
      EstadoDePaso.falta,
      nota: 'Aún no hay ingresos.',
    );
  } else if (seguros.isEmpty) {
    ingresosPaso = const PasoDeArmar(
      ClavePaso.ingresos,
      EstadoDePaso.revisa,
      nota: 'Solo hay ingresos inciertos: no cuentan en el plan.',
    );
  } else if (ingresos.any(
    (i) => estadoDeIngreso(i, hoy) == EstadoDeConfiguracion.terminaPronto,
  )) {
    ingresosPaso = const PasoDeArmar(
      ClavePaso.ingresos,
      EstadoDePaso.revisa,
      nota: 'Un ingreso tiene fecha de fin.',
    );
  } else {
    ingresosPaso = const PasoDeArmar(ClavePaso.ingresos, EstadoDePaso.listo);
  }

  // 2. Compromisos fijos.
  final compromisos = compromisosVigentes(d, libroId, hoy);
  final enOtro = compromisosEnOtro(compromisos);
  final PasoDeArmar compromisosPaso;
  if (compromisos.isEmpty) {
    compromisosPaso = const PasoDeArmar(
      ClavePaso.compromisos,
      EstadoDePaso.revisa,
      nota: 'Sin compromisos: ¿ni renta ni servicios?',
    );
  } else if (enOtro > 0) {
    compromisosPaso = PasoDeArmar(
      ClavePaso.compromisos,
      EstadoDePaso.revisa,
      nota: textoRevisaEnOtro(enOtro),
    );
  } else {
    compromisosPaso = const PasoDeArmar(
      ClavePaso.compromisos,
      EstadoDePaso.listo,
    );
  }

  // 4. Partidas variables.
  final sobres = [
    for (final s in d.sobresDe(libroId))
      if (s.activo) s,
  ];
  final hayRojo = vista.real.partidas.any(
    (p) =>
        p.partida.tipo == TipoPartida.variable &&
        p.semaforo == dom.Semaforo.rojo,
  );
  final PasoDeArmar variablesPaso;
  if (sobres.isEmpty) {
    variablesPaso = const PasoDeArmar(
      ClavePaso.variables,
      EstadoDePaso.falta,
      nota: 'Aún no hay partidas variables.',
    );
  } else if (hayRojo) {
    variablesPaso = const PasoDeArmar(
      ClavePaso.variables,
      EstadoDePaso.revisa,
      nota: 'Una partida ya pasó de su monto esta semana.',
    );
  } else if (sobreImprevistos(d, libroId) == null) {
    variablesPaso = const PasoDeArmar(
      ClavePaso.variables,
      EstadoDePaso.revisa,
      nota:
          'Imprevistos sin activar: un colchón para lo que no esperabas '
          '(es una sugerencia, no obliga).',
    );
  } else {
    variablesPaso = const PasoDeArmar(
      ClavePaso.variables,
      EstadoDePaso.listo,
    );
  }

  // 5. Deudas.
  final bajoMinimo = [
    for (final deuda in d.deudasDe(libroId))
      if (deuda.activa && deuda.abono < deuda.minimo) deuda,
  ];
  final deudasPaso = bajoMinimo.isEmpty
      ? const PasoDeArmar(ClavePaso.deudas, EstadoDePaso.listo)
      : const PasoDeArmar(
          ClavePaso.deudas,
          EstadoDePaso.revisa,
          nota: 'Un abono está por debajo del mínimo.',
        );

  // 6. Remanente y ahorro.
  final PasoDeArmar remanentePaso;
  if (plan.ingreso <= 0) {
    remanentePaso = const PasoDeArmar(
      ClavePaso.remanente,
      EstadoDePaso.falta,
      nota: 'Agrega un ingreso para ver tu plan.',
    );
  } else if (cascada.pasaDelTecho) {
    remanentePaso = const PasoDeArmar(
      ClavePaso.remanente,
      EstadoDePaso.revisa,
      nota: 'El presupuesto pasa del techo.',
    );
  } else if (cascada.remanente < plan.metaRemanente) {
    remanentePaso = const PasoDeArmar(
      ClavePaso.remanente,
      EstadoDePaso.revisa,
      nota: 'El remanente queda por debajo de la meta.',
    );
  } else {
    remanentePaso = const PasoDeArmar(ClavePaso.remanente, EstadoDePaso.listo);
  }

  // 3. Sobres de pagos grandes: opcional, nunca «Falta».
  final PasoDeArmar sobresPaso;
  if (!resPrev.hay) {
    sobresPaso = const PasoDeArmar(
      ClavePaso.sobres,
      EstadoDePaso.opcional,
      nota:
          'Opcional: aparta semana a semana lo que llega una o dos veces al '
          'año (predial, seguros, refrendo).',
    );
  } else if (resPrev.hayNoAlcanza) {
    sobresPaso = const PasoDeArmar(
      ClavePaso.sobres,
      EstadoDePaso.revisa,
      nota: 'Un pago grande no alcanza con lo que apartas.',
    );
  } else if (resPrev.hayVencidos) {
    sobresPaso = const PasoDeArmar(
      ClavePaso.sobres,
      EstadoDePaso.revisa,
      nota: 'Un pago grande ya venció sin registrarse.',
    );
  } else if (dobles.isNotEmpty) {
    sobresPaso = const PasoDeArmar(
      ClavePaso.sobres,
      EstadoDePaso.revisa,
      nota: 'Una reserva y un pago grande podrían estar contando doble.',
    );
  } else if (anulados.isNotEmpty) {
    sobresPaso = const PasoDeArmar(
      ClavePaso.sobres,
      EstadoDePaso.revisa,
      nota: 'Se anuló el gasto de un pago: revisa si lo deshaces.',
    );
  } else if (resPrev.hayCercanos()) {
    sobresPaso = const PasoDeArmar(
      ClavePaso.sobres,
      EstadoDePaso.revisa,
      nota: 'Un pago grande vence en 4 semanas o menos.',
    );
  } else {
    sobresPaso = const PasoDeArmar(ClavePaso.sobres, EstadoDePaso.listo);
  }

  final pasos = [
    ingresosPaso,
    compromisosPaso,
    sobresPaso,
    variablesPaso,
    deudasPaso,
    remanentePaso,
  ];

  // «Lo que falta»: nada se inventa ni se rellena.
  final faltas = <FaltaDeArmar>[
    if (ingresos.isEmpty)
      const FaltaDeArmar(
        ClavePaso.ingresos,
        'sin-ingresos',
        'Agrega al menos un ingreso.',
      ),
    if (compromisos.isEmpty)
      const FaltaDeArmar(
        ClavePaso.compromisos,
        'sin-compromisos',
        'Agrega tus compromisos fijos (renta, servicios…).',
      ),
    if (sobres.isEmpty)
      const FaltaDeArmar(
        ClavePaso.variables,
        'sin-variables',
        'Agrega al menos una partida variable (comida, transporte…).',
      ),
    if (resPrev.hayNoAlcanza)
      const FaltaDeArmar(
        ClavePaso.sobres,
        'sobre-no-alcanza',
        'Un pago grande no alcanza: sube lo que apartas, cambia su fecha o '
            'recorta otra partida.',
      ),
    if (resPrev.hayVencidos)
      const FaltaDeArmar(
        ClavePaso.sobres,
        'sobre-vencido',
        'Un pago grande ya venció: registra su pago o ajusta su fecha.',
      ),
    if (anulados.isNotEmpty)
      const FaltaDeArmar(
        ClavePaso.sobres,
        'pago-anulado',
        'Se anuló el gasto de un pago grande: deshaz el pago para volver a '
            'apartar.',
      ),
    if (dobles.isNotEmpty)
      const FaltaDeArmar(
        ClavePaso.sobres,
        'reserva-doble',
        'Una reserva cuenta doble con un pago grande: conviértela o dala de '
            'baja.',
      ),
    if (cascada.pasaDelTecho)
      FaltaDeArmar(
        ClavePaso.remanente,
        'sobre-el-techo',
        'El presupuesto pasa del techo por',
        monto: cascada.exceso,
      ),
    if (enOtro > 0)
      FaltaDeArmar(
        ClavePaso.compromisos,
        'compromisos-en-otro',
        textoRevisaEnOtro(enOtro),
      ),
    if (!activada && (plan.ingreso > 0 || plan.partidas.isNotEmpty))
      const FaltaDeArmar(null, 'semana-sin-activar', 'Activa la semana.'),
  ];

  return ResumenDeArmar(
    semana: semana,
    vista: vista,
    pasos: List.unmodifiable(pasos),
    faltas: List.unmodifiable(faltas),
    compromisosEnOtro: enOtro,
    semanaActivada: activada,
    prevision: resPrev,
    cascada: cascada,
    reservasDobles: dobles,
  );
}

/// «Revisa 1 compromiso en Otro» / «Revisa 3 compromisos en Otro».
String textoRevisaEnOtro(int n) =>
    'Revisa $n ${n == 1 ? 'compromiso' : 'compromisos'} en Otro';

// ------------------------------------------------------------- mes y hoy

/// Aportación de previsión por semana para la vista Mes (H-A2): la semana que
/// ya tiene foto aporta lo que su foto apartó (suma de sus partidas
/// `prevision`, 0 si no tiene ninguna); las semanas sin foto conservan la
/// [proyeccion]. Centavos; las claves son lunes.
Map<Fecha, int> previsionDelMesConFotos(
  Map<Fecha, int> proyeccion,
  Iterable<SemanaGuardada> fotosDelLibro,
) {
  final previsto = {...proyeccion};
  for (final s in fotosDelLibro) {
    previsto[s.semana.inicio] = s.partidas
        .where((p) => p.origen == OrigenPartida.prevision)
        .fold(0, (t, p) => t + p.asignado);
  }
  return previsto;
}

/// El presupuesto del mes calendario [anio]/[mes] de un libro: ingresos y
/// pagos con su fecha real, y las semanas repartidas por días. Las semanas ya
/// activadas aportan su foto; las demás, el plan que se armaría hoy. Los
/// sobres de pagos grandes aportan lo que piden por semana desde hoy.
PresupuestoDelMes presupuestoDelMesDeLibro(
  DatosFinanzas d,
  String libroId,
  int anio,
  int mes,
  Fecha hoy, {
  PrevisionDelLibro prevision = PrevisionDelLibro.vacia,
}) {
  d = conPrevisionDelLibro(d, prevision);
  final fotos = <Fecha, Map<String, int>>{
    for (final s in d.semanas)
      if (s.libroId == libroId)
        s.semana.inicio: {for (final p in s.partidas) p.origenId: p.asignado},
  };
  final previsto = previsionDelMesConFotos(
    previsionPorSemana(prevision, d, libroId, hoy),
    [
      for (final s in d.semanas)
        if (s.libroId == libroId) s,
    ],
  );
  return presupuestoDelMes(
    anio: anio,
    mes: mes,
    hoy: hoy,
    ingresos: [
      for (final i in d.ingresosDe(libroId))
        if (i.activo) i,
    ],
    compromisos: d.compromisosDe(libroId),
    sobres: d.sobresDe(libroId),
    deudas: d.deudasDe(libroId),
    previsionPorSemana: previsto,
    asignadoPorSemana: fotos,
    calendario: d.calendario,
    parametros: d.parametrosDe(libroId).plan,
    planDeReferencia: armarPlanDelLibro(d, libroId, Semana.de(hoy)).plan,
  );
}

/// El plan de **hoy** de un libro: lo que cae hoy y el ritmo sugerido por
/// partida variable (Imprevistos primero).
PlanDeHoy planDeHoyDeLibro(
  DatosFinanzas d,
  String libroId,
  Fecha hoy,
  VistaSemana vista, {
  PrevisionDelLibro prevision = PrevisionDelLibro.vacia,
}) {
  final avances = <AvanceDeSobre>[
    for (final p in vista.real.partidas)
      if (p.partida.tipo == TipoPartida.variable)
        AvanceDeSobre(
          sobreId: p.partida.id,
          nombre: vista.infoPartida(p.partida.id).nombre,
          disponible: p.disponible,
          gastado: p.gastado,
        ),
  ];
  final esImprevistos = {
    for (final s in d.sobresDe(libroId))
      if (s.esImprevistos) s.id,
  };
  avances.sort((a, b) {
    final ia = esImprevistos.contains(a.sobreId) ? 0 : 1;
    final ib = esImprevistos.contains(b.sobreId) ? 0 : 1;
    return ia != ib ? ia.compareTo(ib) : a.nombre.compareTo(b.nombre);
  });
  return planDeHoy(
    hoy: hoy,
    ingresos: ingresosVigentes(d, libroId, hoy),
    compromisos: compromisosVigentes(d, libroId, hoy),
    deudas: [
      for (final deuda in d.deudasDe(libroId))
        if (deuda.activa) deuda,
    ],
    avances: avances,
    previsiones: prevision.previsiones,
    calendario: d.calendario,
  );
}

// ------------------------------------------------------ sugerir un grupo

String _sinAcentos(String t) {
  const de = 'áàäâéèëêíìïîóòöôúùüûñ';
  const a = 'aaaaeeeeiiiioooouuuun';
  final b = StringBuffer();
  for (final r in t.toLowerCase().runes) {
    final c = String.fromCharCode(r);
    final i = de.indexOf(c);
    b.write(i < 0 ? c : a[i]);
  }
  return b.toString();
}

/// El grupo que **se sugiere** para un compromiso según el nombre de su
/// categoría (por ejemplo, «Streaming y suscripciones» sugiere
/// suscripciones). Es solo una sugerencia: la persona la confirma, nunca se
/// aplica sola, y sin coincidencia clara devuelve `null` (el compromiso se
/// queda en «Otro»).
GrupoCompromiso? grupoSugeridoParaCategoria(String? nombreDeCategoria) {
  if (nombreDeCategoria == null) return null;
  final palabras = RegExp(
    r'[a-z0-9]+',
  ).allMatches(_sinAcentos(nombreDeCategoria)).map((m) => m.group(0)!).toSet();
  bool hay(Iterable<String> claves) => claves.any(palabras.contains);
  if (hay(const ['suscripcion', 'suscripciones', 'streaming'])) {
    return GrupoCompromiso.suscripciones;
  }
  if (hay(const ['seguro', 'seguros'])) return GrupoCompromiso.seguros;
  if (hay(const ['vivienda', 'renta', 'hipoteca', 'condominio'])) {
    return GrupoCompromiso.vivienda;
  }
  if (hay(const [
    'servicios',
    'luz',
    'agua',
    'gas',
    'internet',
    'telefono',
    'telefonia',
    'celular',
  ])) {
    return GrupoCompromiso.servicios;
  }
  return null;
}
