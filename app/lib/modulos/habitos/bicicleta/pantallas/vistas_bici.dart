/// Conversión del dominio de la bicicleta a los tipos de **presentación** de
/// `diseno/bici` (los componentes reciben datos ya calculados), y los textos
/// cortos que se arman con ellos.
///
/// Los dos lados usan los mismos nombres (`SuperficieSalida`, `EstadoTarea`,
/// `EncajeRevision`…): por eso aquí van con prefijo y las pantallas no los
/// nombran.
library;

import 'package:habitos_dominio/habitos_dominio.dart' as dom;

import '../../../../diseno/bici/bici.dart' as ui;
import '../casos_uso/servicio_bicicleta.dart';

// ------------------------------------------------------------------ textos

/// `8:00`.
String horaT(int minutos) {
  final m = ((minutos % 1440) + 1440) % 1440;
  return '${m ~/ 60}:${(m % 60).toString().padLeft(2, '0')}';
}

const _dias = [
  'lunes',
  'martes',
  'miércoles',
  'jueves',
  'viernes',
  'sábado',
  'domingo',
];
const _meses = [
  'ene',
  'feb',
  'mar',
  'abr',
  'may',
  'jun',
  'jul',
  'ago',
  'sep',
  'oct',
  'nov',
  'dic',
];
const _mesesLargos = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

String nombreDia(int weekday) => _dias[weekday - 1];

String mayuscula(String t) => t.isEmpty ? t : t[0].toUpperCase() + t.substring(1);

/// «Sábado 28 nov».
String fechaCorta(DateTime f) =>
    '${mayuscula(nombreDia(f.weekday))} ${f.day} ${_meses[f.month - 1]}';

/// «noviembre de 2026».
String mesTexto(DateTime f) => '${_mesesLargos[f.month - 1]} de ${f.year}';

/// «≈ 4 h», «≈ 4 h 30 min», «≈ 45 min».
String duracionAprox(int min) => '≈ ${dom.duracionTexto(min)}';

/// Kilómetros con un decimal y coma: 62400 → «62,4 km».
String kmTexto(int metros) {
  final decimas = (metros + 50) ~/ 100;
  final entero = decimas ~/ 10;
  final dec = decimas % 10;
  return '$entero,$dec km';
}

/// Para la caja de texto: 62400 → «62,4».
String kmCaja(int metros) => kmTexto(metros).replaceAll(' km', '');

/// «62,4» o «62.4» → metros; `null` si está vacío; lanza [FormatException] si
/// no es un número.
int? metrosDeKm(String texto) {
  final t = texto.trim().replaceAll(',', '.');
  if (t.isEmpty) return null;
  final v = double.parse(t);
  if (v.isNaN || v.isInfinite || v < 0) throw const FormatException('km');
  return (v * 1000).round();
}

/// Metros enteros (desnivel) de una caja de texto; `null` si está vacía.
int? enteroDe(String texto) {
  final t = texto.trim();
  if (t.isEmpty) return null;
  final v = int.parse(t);
  if (v < 0) throw const FormatException('entero');
  return v;
}

// ------------------------------------------------------------- conversiones

ui.EncajeRevision encajeVista(dom.EncajeRevision e) => !e.cabe
    ? ui.EncajeRevision.noCabe
    : (e.sobranMin == 0
          ? ui.EncajeRevision.cabeJusto
          : ui.EncajeRevision.cabe);

/// «Sobran 60 min», «Cabe justo», «Faltan 30 min».
String encajeTexto(dom.EncajeRevision e) => !e.cabe
    ? 'Faltan ${e.faltanMin} min'
    : (e.sobranMin == 0 ? 'Justo a tiempo' : 'Sobran ${e.sobranMin} min');

ui.MomentoSalida momentoVista(MomentoHoyBici m) => switch (m) {
  MomentoHoyBici.vispera => ui.MomentoSalida.vispera,
  MomentoHoyBici.enCurso => ui.MomentoSalida.enCurso,
  MomentoHoyBici.hecha => ui.MomentoSalida.hecha,
  MomentoHoyBici.omitida => ui.MomentoSalida.omitida,
  MomentoHoyBici.diaDeSalida || MomentoHoyBici.ninguno =>
    ui.MomentoSalida.diaDeSalida,
};

ui.SuperficieSalida? superficieVista(dom.SuperficieSalida? s) => switch (s) {
  null => null,
  dom.SuperficieSalida.calle => ui.SuperficieSalida.calle,
  dom.SuperficieSalida.terreno => ui.SuperficieSalida.terreno,
  dom.SuperficieSalida.mixta => ui.SuperficieSalida.mixta,
};

dom.SuperficieSalida? superficieDominio(ui.SuperficieSalida? s) => switch (s) {
  null => null,
  ui.SuperficieSalida.calle => dom.SuperficieSalida.calle,
  ui.SuperficieSalida.terreno => dom.SuperficieSalida.terreno,
  ui.SuperficieSalida.mixta => dom.SuperficieSalida.mixta,
};

ui.ClimaBici? climaVista(dom.ClimaSalida? c) => switch (c) {
  null => null,
  dom.ClimaSalida.despejado => ui.ClimaBici.despejado,
  dom.ClimaSalida.nublado => ui.ClimaBici.nublado,
  dom.ClimaSalida.lluvia => ui.ClimaBici.lluvia,
  dom.ClimaSalida.calor => ui.ClimaBici.calor,
  dom.ClimaSalida.frio => ui.ClimaBici.frio,
};

dom.ClimaSalida? climaDominio(ui.ClimaBici? c) => switch (c) {
  null => null,
  ui.ClimaBici.despejado => dom.ClimaSalida.despejado,
  ui.ClimaBici.nublado => dom.ClimaSalida.nublado,
  ui.ClimaBici.lluvia => dom.ClimaSalida.lluvia,
  ui.ClimaBici.calor => dom.ClimaSalida.calor,
  ui.ClimaBici.frio => dom.ClimaSalida.frio,
};

/// La respuesta fija de una casilla de clima (CA-B-09), o `null` sin casilla.
String? respuestaClimaTexto(dom.ClimaSalida? c) =>
    c == null ? null : dom.respuestaClima(c).texto;

/// Una tarea **de seguridad** (frenos y llantas) «al día» se muestra como
/// «Revísalo», nunca «Al día» a secas (B7-B5). «Sin registro» y «Toca» no
/// cambian.
ui.EstadoTarea? estadoTareaVista(
  dom.EstadoTarea e, {
  bool esDeSeguridad = false,
}) => switch (e) {
  dom.EstadoTarea.alDia =>
    esDeSeguridad ? ui.EstadoTarea.revisalo : ui.EstadoTarea.alDia,
  dom.EstadoTarea.toca => ui.EstadoTarea.toca,
  dom.EstadoTarea.sinRegistro => ui.EstadoTarea.sinRegistro,
  // Una tarea desactivada no se muestra.
  dom.EstadoTarea.desactivada => null,
};

ui.CargaPiernas cargaVista(dom.CargaPiernas c) => switch (c) {
  dom.CargaPiernas.normal => ui.CargaPiernas.normal,
  dom.CargaPiernas.ligera => ui.CargaPiernas.ligera,
  dom.CargaPiernas.porEsfuerzo => ui.CargaPiernas.porEsfuerzo,
};

dom.CargaPiernas cargaDominio(ui.CargaPiernas c) => switch (c) {
  ui.CargaPiernas.normal => dom.CargaPiernas.normal,
  ui.CargaPiernas.ligera => dom.CargaPiernas.ligera,
  ui.CargaPiernas.porEsfuerzo => dom.CargaPiernas.porEsfuerzo,
};

ui.AmbitoPunto ambitoVista(dom.AplicaA a) => switch (a) {
  dom.AplicaA.todas => ui.AmbitoPunto.todas,
  dom.AplicaA.calleOMixta => ui.AmbitoPunto.calle,
  dom.AplicaA.terrenoOMixta => ui.AmbitoPunto.terreno,
};

ui.MomentoPreparacion momentoPrepVista(dom.MomentoPreparacion m) =>
    m == dom.MomentoPreparacion.viernes
    ? ui.MomentoPreparacion.vispera
    : ui.MomentoPreparacion.antesDeSalir;

/// El nombre de una tarea de mantenimiento (del catálogo).
String nombreTarea(dom.TareaMantenimiento t) =>
    dom.tareaDelCatalogo(t)?.nombre ?? t.id;

/// «Cada 150 km o 4 semanas».
String intervaloTexto(dom.IntervaloMantenimiento? iv) {
  if (iv == null || iv.desactivado) return 'Desactivada';
  final partes = [
    if (iv.km != null) '${iv.km} km',
    if (iv.semanas != null)
      '${iv.semanas} ${iv.semanas == 1 ? 'semana' : 'semanas'}',
  ];
  return 'Cada ${partes.join(' o ')}';
}

/// Las tareas del catálogo como filas de la tarjeta de mantenimiento (las
/// desactivadas no se muestran).
List<ui.TareaMantenimientoVista> tareasVista(
  dom.Bicicleta bici,
  List<dom.TareaEstado> estados,
  List<dom.RegistroMantenimiento> registros,
) {
  final r = <ui.TareaMantenimientoVista>[];
  for (final e in estados) {
    final est = estadoTareaVista(
      e.estado,
      esDeSeguridad: e.tarea.esDeSeguridad,
    );
    if (est == null) continue;
    dom.RegistroMantenimiento? ultimo;
    for (final m in registros) {
      if (m.tarea != e.tarea || m.bicicletaId != bici.id) continue;
      if (ultimo == null || !m.fecha.isBefore(ultimo.fecha)) ultimo = m;
    }
    final falta = <String>[
      // Frenos y llantas (de seguridad) lleva el estado «Revísalo», que ya
      // dice «Revísalo antes de salir» (B7-B5).
      if (e.estado == dom.EstadoTarea.alDia && e.kmFaltanM != null)
        'faltan ${(e.kmFaltanM! / 1000).ceil()} km',
      if (e.estado == dom.EstadoTarea.alDia && e.semanasFaltan != null)
        'faltan ${e.semanasFaltan} sem.',
    ];
    r.add(
      ui.TareaMantenimientoVista(
        id: e.tarea.id,
        nombre: nombreTarea(e.tarea),
        estado: est,
        intervaloTexto: intervaloTexto(bici.intervaloDe(e.tarea)),
        ultimaVezTexto: ultimo == null
            ? null
            : 'Última vez: ${fechaCorta(ultimo.fecha)}',
        faltaTexto: falta.isEmpty ? null : falta.join(' · '),
      ),
    );
  }
  return r;
}
