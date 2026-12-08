/// Casos de uso de «Bicicleta» (Fase 8, B5): arma el estado desde el repositorio
/// local de B3, calcula con el dominio de B1 y guarda **primero en el equipo**
/// (la cola lo sube). Sin IA (D3, CA-B-27), sin GPS, sin mapa y sin red para
/// salir.
///
/// - Lo que el dominio calcula (odómetro, qué toca, regreso, encaje con la
///   revisión, promedio, progresión, avance del mes) **no se guarda**: se deriva
///   al abrir (RB4).
/// - **La distancia, el desnivel y el esfuerzo los escribe la persona**; no hay
///   ubicación en ningún dato que se guarde en el servidor (CA-B-18). Las rutas
///   y el contacto viven en `UbicacionLocal` y solo en este equipo.
/// - La salida se guarda primero en el equipo y se encola. Lo que se escribe
///   directo en Hábitos (bloques, objetivo y registros) **nunca lanza una
///   excepción cruda sin señal** (G6-A1): el registro queda en la cola y el
///   bloque se reintenta al volver la señal.
/// - La revisión semanal **nunca se mueve sola**: las propuestas son botones que
///   la persona toca.
/// - **Modo pareja o equipo** (D31): al guardar o cambiar la salida planeada del
///   sábado, y **solo si el modo está activo en este equipo**, se comparte el
///   día, la hora y la duración prevista ([PuenteParejaBici]); al deshacer o
///   marcar *Hoy no salí* se retira. Nunca la ruta, la distancia, la bicicleta ni
///   el contacto; si algo falla, la salida local queda guardada igual.
library;

import 'package:habitos_dominio/habitos_dominio.dart';
import 'package:uuid/uuid.dart';

import '../../../../nucleo/avisos/repositorio_avisos.dart' show TipoEquipoAvisos;
import '../../../../nucleo/base_local/base_local.dart' show BaseLocal;
import '../../../../nucleo/bici/ids_bici.dart';
import '../../../../nucleo/bici/rastro_en_agenda.dart';
import '../../../../nucleo/bici/repositorio_bici.dart';
import '../../../../nucleo/bici/pareja/repositorio_salida_compartida.dart'
    show DestinoDeMiSalida;
import '../../../../nucleo/bici/ubicacion_local.dart';
import '../../../../nucleo/cola/cola_sin_conexion.dart';
import '../../../../nucleo/cola/contrato_habitos.dart';
import '../../datos/modelos.dart';
import '../../datos/modelos_agenda.dart';
import '../../datos/repositorio.dart';
import '../../datos/repositorio_agenda.dart';
import '../../gimnasio/casos_uso/modo_foco.dart';
import '../../gimnasio/datos/modelos_gimnasio.dart' show DiaDelPlan;
import '../../gimnasio/casos_uso/servicio_gimnasio.dart'
    show ServicioGimnasio, idRegistroBloque;
import '../datos/lector_bici.dart';
import '../datos/modelos_bici.dart';
import 'copia_local_bici.dart';
import 'puente_pareja_bici.dart';

const _espacioHabitos = '6b1f8e0a-4c3d-5e2f-9a7b-1d2c3e4f5a6b';

/// Id del objetivo «Bicicleta» de una persona: estable, para que dos equipos
/// converjan en el mismo objetivo.
String idObjetivoBicicleta(String persona) =>
    const Uuid().v5(_espacioHabitos, 'bicobjetivo|$persona');

/// Id del bloque de la agenda de la bicicleta (`salida` o `preparar`).
String idBloqueBici(String persona, String cual) =>
    const Uuid().v5(_espacioHabitos, 'bicbloque|$persona|$cual');

/// El sábado de la salida: hoy si es sábado; si no, el próximo.
DateTime proximoSabado(DateTime hoy) {
  final h = soloDia(hoy);
  return sumarDias(h, (DateTime.saturday - h.weekday + 7) % 7);
}

/// Hasta qué minuto se redondea hacia arriba la hora de una revisión pasada a
/// más tarde.
const _redondeoRevisionMin = 15;

// ---------------------------------------------------------------- resultados

/// Lo que se leyó de la agenda de Hábitos; con `leida == false` son los
/// valores por omisión (sin señal).
class _LecturaAgenda {
  const _LecturaAgenda({
    required this.ajustes,
    required this.bloques,
    required this.leida,
  });

  final AjustesHab ajustes;
  final List<BloqueHab> bloques;
  final bool leida;
}

/// Lo que «Planear la salida» necesita, ya calculado.
class PlanSalida {
  const PlanSalida({
    required this.fecha,
    required this.inicioMin,
    required this.duracionMin,
    required this.revisionMin,
    required this.revisionEnSabado,
    required this.encaje,
    required this.reglas,
    required this.bicicleta,
    required this.odometroM,
    required this.bloqueSalida,
    required this.bloquePreparar,
    required this.agendaSinLeer,
    this.superficie,
  });

  /// El sábado de la salida.
  final DateTime fecha;
  final int inicioMin;
  final int duracionMin;

  /// La hora de la revisión **tal como está** en Ajustes (o pasada a más tarde
  /// por la persona).
  final int revisionMin;

  /// ¿La revisión cae el sábado? Si no, no hay nada que encajar.
  final bool revisionEnSabado;
  final EncajeRevision encaje;
  final ReglasBicicleta reglas;
  final Bicicleta? bicicleta;
  final int? odometroM;
  final BloqueHab? bloqueSalida;
  final BloqueHab? bloquePreparar;
  final bool agendaSinLeer;

  /// De la ruta elegida (si hay y este equipo la conoce).
  final SuperficieSalida? superficie;

  int get regresoMin => encaje.regresoMin;
  bool get enLaAgenda => bloqueSalida != null;
}

/// Qué momento de la tarjeta de Hoy es.
enum MomentoHoyBici { ninguno, vispera, diaDeSalida, enCurso, hecha, omitida }

class HoyBici {
  const HoyBici({
    required this.momento,
    required this.tarjeta,
    required this.plan,
    required this.avisoVisto,
    required this.preparados,
    required this.totalPrep,
    required this.mantenimientoToca,
    required this.ofrecerPasarRevision,
    required this.enFoco,
    required this.cronometro,
    this.salidaDelDia,
  });

  final MomentoHoyBici momento;
  final TarjetaHoyBici tarjeta;
  final PlanSalida plan;
  final bool avisoVisto;
  final int preparados;
  final int totalPrep;
  final List<TareaMantenimiento> mantenimientoToca;
  final bool ofrecerPasarRevision;
  final bool enFoco;
  final CronometroGuardado? cronometro;
  final Salida? salidaDelDia;
}

/// Lo que la persona escribe al registrar una salida (4.5).
class SalidaCaptura {
  const SalidaCaptura({
    required this.fecha,
    required this.inicioMin,
    this.duracionMin,
    this.distanciaM,
    this.desnivelM,
    this.superficie,
    this.esfuerzo,
    this.clima,
    this.acompanado = false,
    this.estado = EstadoSalida.hecha,
    this.motivo,
    this.rutaId,
  });

  final DateTime fecha;
  final int inicioMin;
  final int? duracionMin;
  final int? distanciaM;
  final int? desnivelM;
  final SuperficieSalida? superficie;
  final int? esfuerzo;
  final ClimaSalida? clima;
  final bool acompanado;
  final EstadoSalida estado;
  final MotivoOmision? motivo;

  /// La ruta que se siguió (solo en este equipo; nunca sube).
  final String? rutaId;
}

class ResultadoSalidaBici {
  const ResultadoSalidaBici({
    required this.salida,
    required this.enviarDespues,
    required this.progresion,
  });

  final Salida salida;

  /// `true` si algo de Hábitos no se pudo escribir ahora (sin señal) y quedó en
  /// la cola.
  final bool enviarDespues;
  final ProgresionBici progresion;
}

class ResultadoAgendaBici {
  const ResultadoAgendaBici({
    required this.bloques,
    required this.avisos,
    this.sinSenal = false,
  });

  final int bloques;
  final List<AvisoBloqueBici> avisos;

  /// No se pudo escribir en la agenda ahora (sin señal).
  final bool sinSenal;

  bool get hayConflicto => avisos.isNotEmpty;
}

/// El aviso de piernas contra la ruta (4.6), ya con la semana armada.
class PiernasVista {
  const PiernasVista(this.resultado, this.dejadoAsi);

  final ResultadoPiernas resultado;
  final bool dejadoAsi;

  AvisoPiernasBici? get aviso =>
      resultado.avisosBici.isEmpty ? null : resultado.avisosBici.first;

  bool get mostrar => aviso != null && !dejadoAsi;
}

// ------------------------------------------------------------------ servicio

class ServicioBicicleta implements BorradorDeRastroBiciEnAgenda {
  ServicioBicicleta({
    required this.repo,
    required this.persona,
    required this.agenda,
    required this.registros,
    required this.local,
    this.ubicacion,
    this.cola,
    this.base,
    this.lector = const LectorBiciNulo(),
    this.gimnasio,
    this.reprogramar,
    this.equipo = TipoEquipoAvisos.telefono,
    this.pareja,
    Future<ModoFocoActivo> Function()? foco,
    DateTime Function()? ahora,
  }) : foco = foco ?? (() async => const SinModoFoco()),
       _ahora = ahora ?? DateTime.now;

  final RepositorioBici repo;
  final String persona;
  final RepositorioAgenda agenda;
  final RepositorioHabitos registros;
  final CopiaLocalBici local;

  /// Las rutas y el contacto de este equipo (`null` donde no se admiten).
  final UbicacionLocal? ubicacion;

  /// La cola sin conexión: donde queda lo que no se pudo escribir en Hábitos
  /// por falta de señal.
  final ColaSinConexion? cola;

  /// La base local, solo para dejar en la cola el borrado del rastro de la
  /// bicicleta en la agenda cuando no hay señal ([borrarRastroEnAgenda]).
  final BaseLocal? base;
  final LectorBici lector;

  /// El gimnasio, solo para el aviso de piernas (4.6).
  final ServicioGimnasio? gimnasio;

  /// Vuelve a programar los avisos locales (tras crear el perfil la primera vez
  /// y tras poner los bloques en la agenda).
  final Future<void> Function()? reprogramar;
  final TipoEquipoAvisos equipo;

  /// Lo que se comparte con la pareja (solo día, hora y duración prevista); sin
  /// él, nada se comparte.
  final PuenteParejaBici? pareja;
  final Future<ModoFocoActivo> Function() foco;
  final DateTime Function() _ahora;

  DateTime get ahora => _ahora();
  DateTime get hoy => soloDia(_ahora());

  // ------------------------------------------------------------------ lectura

  Future<DatosBici> cargar() async {
    final perfilFila = await repo.perfil(persona);
    final bicis = await repo.bicicletas(persona);
    final salidas = await repo.salidas(persona);
    final mant = await repo.mantenimientos(persona);
    final listas = await repo.listasMusica(persona);
    return DatosBici(
      persona: persona,
      tienePerfil: perfilFila != null,
      perfil: perfilFila?.aPerfil() ?? const PerfilBici(),
      bicicletas: [for (final b in bicis) b.aBicicleta()],
      salidas: [for (final s in salidas) s.aSalida()],
      mantenimientos: [for (final m in mant) m.aRegistro()],
      listas: [for (final l in listas) l.aLista()],
    );
  }

  /// Baja del servidor lo de la persona y lo fusiona con lo local (último
  /// cambio gana). `false` si no se pudo (sin conexión): se sigue con lo local.
  Future<bool> bajarDelServidor() async {
    final f = await lector.leer();
    if (f == null) return false;
    await repo.fusionarDelServidor(
      persona,
      perfil: f.perfil,
      bicicletas: f.bicicletas,
      mantenimientos: f.mantenimientos,
      salidas: f.salidas,
      listasMusica: f.listasMusica,
    );
    return true;
  }

  /// Lee la agenda de Hábitos. **Sin señal no es un error** (G6-A1): se sigue
  /// con los ajustes por omisión y sin bloques; `leida` lo dice para avisarlo
  /// sin culpa.
  Future<_LecturaAgenda> _leerAgenda() async {
    try {
      final aj = await agenda.ajustes();
      final bloques = await agenda.bloques();
      await _recordarBloqueSalida(_bloque(bloques, 'salida') != null);
      return _LecturaAgenda(ajustes: aj, bloques: bloques, leida: true);
    } on Exception {
      return const _LecturaAgenda(
        ajustes: AjustesHab(),
        bloques: <BloqueHab>[],
        leida: false,
      );
    }
  }

  /// Deja en este equipo si la salida de la bici está en la agenda (B7-M3).
  Future<void> _recordarBloqueSalida(bool existe) async {
    try {
      await local.guardarBloqueSalidaEnAgenda(existe);
    } on Exception {
      // Es una ayuda para cuando no hay señal: nunca rompe la lectura.
    }
  }

  /// El id del bloque de la salida con el que se marca el día: el de la agenda
  /// si se leyó; **sin señal** (agenda sin leer), el id calculado si este equipo
  /// sabe que el bloque existe. Así *Salí* sin señal también deja en la cola la
  /// marca del bloque y la salida sube con su `bloque_id` (B7-M3). Con la
  /// agenda leída y sin bloque, no hay bloque que marcar.
  Future<String?> _idBloqueSalida(_LecturaAgenda ag, BloqueHab? bloque) async {
    if (bloque != null) return bloque.id;
    if (ag.leida) return null;
    try {
      return await local.bloqueSalidaEnAgenda()
          ? idBloqueBici(persona, 'salida')
          : null;
    } on Exception {
      return null;
    }
  }

  Future<ObjetivoHab?> _objetivo() async {
    try {
      final id = idObjetivoBicicleta(persona);
      for (final o in await registros.objetivos()) {
        if (o.id == id) return o;
      }
    } on Exception {
      // Sin señal: se usa la meta por omisión.
    }
    return null;
  }

  BloqueHab? _bloque(List<BloqueHab> bloques, String cual) {
    final id = idBloqueBici(persona, cual);
    for (final b in bloques) {
      if (b.id == id && b.activo) return b;
    }
    return null;
  }

  /// Las reglas de la persona: las del perfil más lo que vive en la agenda (la
  /// hora y el aviso de la salida) y en el objetivo (la meta del mes).
  Future<ReglasBicicleta> _reglas(
    DatosBici d, {
    BloqueHab? bloqueSalida,
    ObjetivoHab? objetivo,
  }) async {
    final hora = bloqueSalida?.inicioMin ?? await local.horaSalidaMin();
    return d.perfil.reglas.copiaCon(
      salidaInicioMin: hora,
      salidaRecordarMin: bloqueSalida?.recordarMin,
      metaMensual: objetivo?.metaValor,
      numeroEmergencias: await local.numeroEmergencias(),
    );
  }

  /// Las reglas efectivas **sin** leer la agenda dos veces (para quien solo
  /// necesita los valores).
  Future<ReglasBicicleta> reglasDe(DatosBici d) async {
    final ag = await _leerAgenda();
    return _reglas(
      d,
      bloqueSalida: _bloque(ag.bloques, 'salida'),
      objetivo: await _objetivo(),
    );
  }

  // --------------------------------------------------------------------- plan

  /// El plan de la salida del [fecha] (por omisión, el próximo sábado).
  Future<PlanSalida> planDe({
    DateTime? fecha,
    DatosBici? datos,
    RutaLocal? ruta,
  }) async {
    final d = datos ?? await cargar();
    final sabado = proximoSabado(fecha ?? hoy);
    final ag = await _leerAgenda();
    final bloqueSalida = _bloque(ag.bloques, 'salida');
    final reglas = await _reglas(
      d,
      bloqueSalida: bloqueSalida,
      objetivo: await _objetivo(),
    );
    final vinculada = ruta ?? await rutaDe(sabado);
    // Lo que la persona fijó para esta salida (p. ej. «Acortar la salida») gana;
    // después, el orden de 4.1: ruta, promedio de las últimas cuatro y perfil.
    final duracion =
        await local.duracionSemana(sabado) ??
        duracionPrevistaMin(
          rutaDuracionMin: vinculada?.tiempoEstMin,
          salidas: d.salidas,
          reglas: reglas,
        );
    // Si la persona pasó su revisión a más tarde, ese es el momento.
    final pasada = await local.revisionHasta(sabado);
    final revisionMin = pasada ?? ag.ajustes.revisionHoraMin;
    final bici = d.activa;
    return PlanSalida(
      fecha: sabado,
      inicioMin: reglas.salidaInicioMin,
      duracionMin: duracion,
      revisionMin: revisionMin,
      revisionEnSabado: ag.ajustes.revisionDia == DateTime.saturday,
      encaje: encajeConRevision(
        inicioMin: reglas.salidaInicioMin,
        duracionMin: duracion,
        revisionMin: revisionMin,
        reglas: reglas,
      ),
      reglas: reglas,
      bicicleta: bici,
      odometroM: bici == null
          ? null
          : odometroM(
              bici: bici,
              mantenimientos: d.mantenimientos,
              salidas: d.salidas,
              hasta: hoy,
            ),
      bloqueSalida: bloqueSalida,
      bloquePreparar: _bloque(ag.bloques, 'preparar'),
      agendaSinLeer: !ag.leida,
      superficie: _superficieDeRuta(vinculada),
    );
  }

  SuperficieSalida? _superficieDeRuta(RutaLocal? r) =>
      SuperficieSalida.deId(r?.superficie);

  /// La ruta vinculada a la salida de [sabado] (solo en este equipo).
  Future<RutaLocal?> rutaDe(DateTime sabado) async {
    final u = ubicacion;
    if (u == null) return null;
    try {
      final l = await u.leer();
      return l.rutaDeLaSalida(IdsBici.salida(persona, sabado));
    } catch (_) {
      return null;
    }
  }

  /// Elige (o quita) la ruta de la salida del [sabado]; el vínculo vive solo en
  /// este equipo (PB-04).
  Future<void> elegirRuta(DateTime sabado, String? rutaId) async {
    final u = ubicacion;
    if (u == null) throw const UbicacionNoDisponible();
    final id = IdsBici.salida(persona, sabado);
    if (rutaId == null) {
      await u.desvincularSalida(id);
    } else {
      await u.vincularSalida(id, rutaId);
    }
    // La ruta puede traer su tiempo estimado: cambia la duración prevista. A la
    // pareja solo le llega esa duración, nunca la ruta.
    await _compartirPlan();
  }

  // ------------------------------------------------------------------- hoy

  /// La tarjeta de Hoy y todo lo que hace falta para pintarla.
  Future<HoyBici> hoyBici() async {
    final d = await cargar();
    final plan = await planDe(datos: d);
    final modoFoco = (await foco()).para(hoy);
    final sabado = plan.fecha;
    final crono = await _cronometroVigente();
    final salida = d.salidaDelDia(hoy);

    final momento = switch (hoy.weekday) {
      _ when salida != null && salida.estado == EstadoSalida.omitida =>
        MomentoHoyBici.omitida,
      _ when salida != null && salida.cuenta => MomentoHoyBici.hecha,
      _ when crono != null && crono.enCurso => MomentoHoyBici.enCurso,
      DateTime.friday => MomentoHoyBici.vispera,
      DateTime.saturday => MomentoHoyBici.diaDeSalida,
      _ => MomentoHoyBici.ninguno,
    };

    // En curso, el encaje se mide contra lo que de verdad lleva la salida: si ya
    // pasó de lo previsto, la revisión se mueve **si la persona lo pide**.
    var plan2 = plan;
    var duracion = plan.duracionMin;
    if (momento == MomentoHoyBici.enCurso && crono != null) {
      final real = (ahora.hour * 60 + ahora.minute) - plan.inicioMin;
      if (real > duracion) duracion = real;
    }
    if (duracion != plan.duracionMin) {
      plan2 = PlanSalida(
        fecha: plan.fecha,
        inicioMin: plan.inicioMin,
        duracionMin: duracion,
        revisionMin: plan.revisionMin,
        revisionEnSabado: plan.revisionEnSabado,
        encaje: encajeConRevision(
          inicioMin: plan.inicioMin,
          duracionMin: duracion,
          revisionMin: plan.revisionMin,
          reglas: plan.reglas,
        ),
        reglas: plan.reglas,
        bicicleta: plan.bicicleta,
        odometroM: plan.odometroM,
        bloqueSalida: plan.bloqueSalida,
        bloquePreparar: plan.bloquePreparar,
        agendaSinLeer: plan.agendaSinLeer,
        superficie: plan.superficie,
      );
    }

    final tarjeta = tarjetaHoyBici(
      hoy: hoy,
      equipo: equipoBiciDe(equipo),
      duracionMin: duracion,
      revisionMin: plan2.revisionMin,
      modoFoco: modoFoco,
      salidaHecha: momento == MomentoHoyBici.hecha,
      mantenimiento: _estadoMantenimiento(d),
      reglas: plan2.reglas,
    );

    final momentoPrep = hoy.weekday == DateTime.friday
        ? MomentoPreparacion.viernes
        : MomentoPreparacion.antesDeSalir;
    final puntos = puntosPreparacion(
      momento: momentoPrep,
      superficie: plan.superficie,
      personal: d.perfil.preparacion,
    );
    final marcados = await local.marcas(
      sabado,
      momentoPrep == MomentoPreparacion.viernes ? 'viernes' : 'antes',
    );
    final progreso = progresoPreparacion(puntos, marcados);

    return HoyBici(
      momento: momento,
      tarjeta: tarjeta,
      plan: plan2,
      avisoVisto: d.avisoVisto,
      preparados: progreso.marcados,
      totalPrep: progreso.total,
      mantenimientoToca: tarjeta.mantenimientoToca,
      ofrecerPasarRevision:
          plan2.revisionEnSabado &&
          ofrecerPasarRevision(
            ahoraMin: ahora.hour * 60 + ahora.minute,
            revisionMin: plan2.revisionMin,
            salidaEnCurso: momento == MomentoHoyBici.enCurso,
            reglas: plan2.reglas,
          ),
      enFoco: modoFoco,
      cronometro: crono,
      salidaDelDia: salida,
    );
  }

  List<TareaEstado> _estadoMantenimiento(DatosBici d) {
    final b = d.activa;
    if (b == null) return const [];
    return estadoMantenimiento(
      bici: b,
      mantenimientos: d.mantenimientos,
      salidas: d.salidas,
      hoy: hoy,
    );
  }

  /// El estado de las tareas de mantenimiento de la bicicleta activa.
  List<TareaEstado> mantenimientoDe(DatosBici d) => _estadoMantenimiento(d);

  /// El cronómetro, solo si es de hace menos de un día (uno viejo se ignora).
  Future<CronometroGuardado?> _cronometroVigente() async {
    final c = await local.cronometro();
    if (c == null) return null;
    if (ahora.difference(c.inicio) > const Duration(hours: 24)) return null;
    return c;
  }

  Future<CronometroGuardado?> cronometro() => _cronometroVigente();

  /// ¿Cuántos elementos de bicicleta cuenta hoy y cuántos están hechos?
  /// (`habitos.resumen_hoy`: **solo el conteo**, sin cifras ni rutas).
  Future<({int total, int hechos})> conteoDeHoy() async {
    final d = await cargar();
    if (!d.avisoVisto || hoy.weekday != DateTime.saturday) {
      return (total: 0, hechos: 0);
    }
    final s = d.salidaDelDia(hoy);
    return (total: 1, hechos: s != null && s.cuenta ? 1 : 0);
  }

  // -------------------------------------------------------------- cronómetro

  /// *Empezar*: guarda la hora de inicio (por instantes; sobrevive a cerrar la
  /// app). Se hace parado.
  Future<void> empezarCronometro() => local.empezarCronometro(ahora);

  Future<void> terminarCronometro() => local.terminarCronometro(ahora);

  Future<void> descartarCronometro() => local.olvidarCronometro();

  // ------------------------------------------------------------------ salidas

  Future<ObjetivoHab> _objetivoNuevo(ReglasBicicleta reglas) async {
    return ObjetivoHab(
      id: idObjetivoBicicleta(persona),
      titulo: ObjetivoBici.titulo,
      area: 'salud',
      tipo: ObjetivoBici.tipo,
      fechaInicio: hoy,
      unidad: ObjetivoBici.unidad,
      metaValor: reglas.metaMensual,
      frecuencia: Frecuencia.total,
      modificadoEn: ahora.toUtc(),
    );
  }

  /// Que exista el objetivo «Bicicleta» (meta mensual, sin racha semanal).
  /// `true` si no se pudo escribir en Hábitos (sin señal) y quedó en la cola
  /// para reponerlo sin pisar nada.
  Future<bool> _asegurarObjetivo(ReglasBicicleta reglas) async {
    final o = await _objetivoNuevo(reglas);
    try {
      final existe = (await registros.objetivos()).any((x) => x.id == o.id);
      if (existe) return false;
      await registros.guardarObjetivo(o);
      return false;
    } on Exception {
      await _encolarObjetivo(o);
      return true;
    }
  }

  Future<bool> _guardarRegistroOEncolar(RegistroHab r) async {
    try {
      await registros.guardarRegistro(r);
      return false;
    } on Exception {
      await _encolarRegistro(r);
      return true;
    }
  }

  Future<void> _encolarRegistro(RegistroHab r) async {
    final c = cola;
    if (c == null) return;
    await c.encolar(
      tipo: TipoColaHabitos.registro,
      id: const Uuid().v5(
        _espacioHabitos,
        'cola|${TipoColaHabitos.registro}|${r.id}|'
        '${r.modificadoEn.toUtc().millisecondsSinceEpoch}|${r.estado.name}',
      ),
      carga: r.aFila(),
      personaId: persona,
    );
  }

  Future<void> _encolarObjetivo(ObjetivoHab o) async {
    final c = cola;
    if (c == null) return;
    await c.encolar(
      tipo: TipoColaHabitos.objetivo,
      id: o.id,
      carga: o.aFila(),
      personaId: persona,
    );
  }

  /// Escribe el registro del bloque y del objetivo. `true` si algo no se pudo
  /// escribir ahora (sin señal) y quedó en la cola.
  Future<bool> _registrarDia(
    DateTime fecha,
    EstadoRegistro estado, {
    String? bloqueId,
    required ReglasBicicleta reglas,
    String? motivoOmision,
  }) async {
    final f = soloDia(fecha);
    var pendiente = false;
    if (bloqueId != null) {
      pendiente |= await _guardarRegistroOEncolar(
        RegistroHab(
          id: idRegistroBloque(bloqueId, f),
          bloqueId: bloqueId,
          fecha: f,
          estado: estado,
          motivoOmision: motivoOmision,
          modificadoEn: ahora.toUtc(),
        ),
      );
    }
    pendiente |= await _asegurarObjetivo(reglas);
    pendiente |= await _guardarRegistroOEncolar(
      RegistroHab(
        id: idRegistro(idObjetivoBicicleta(persona), f),
        objetivoId: idObjetivoBicicleta(persona),
        fecha: f,
        estado: estado,
        valor: estado == EstadoRegistro.hecho ? 1 : null,
        motivoOmision: motivoOmision,
        modificadoEn: ahora.toUtc(),
      ),
    );
    return pendiente;
  }

  /// `hab_registros.motivo_omision` solo admite cuatro valores: el clima y la
  /// seguridad se guardan allí como «imprevisto»; el motivo de verdad vive en la
  /// salida.
  String _motivoParaHabitos(MotivoOmision? m) => switch (m) {
    MotivoOmision.clima || MotivoOmision.seguridad => 'imprevisto',
    _ => 'otro',
  };

  /// Guarda (o corrige) la salida del día. Primero en el equipo; Hábitos
  /// después, y sin señal queda en la cola.
  Future<ResultadoSalidaBici> guardarSalida(SalidaCaptura c) async {
    final d = await cargar();
    final f = soloDia(c.fecha);
    final ag = await _leerAgenda();
    final bloque = _bloque(ag.bloques, 'salida');
    final bloqueId = await _idBloqueSalida(ag, bloque);
    final reglas = await _reglas(
      d,
      bloqueSalida: bloque,
      objetivo: await _objetivo(),
    );
    final omitida = c.estado == EstadoSalida.omitida;
    final salida = Salida(
      id: IdsBici.salida(persona, f),
      fecha: f,
      bloqueId: bloqueId,
      bicicletaId: d.activa?.id,
      inicioMin: c.inicioMin,
      duracionMin: omitida ? null : c.duracionMin,
      distanciaM: omitida ? null : c.distanciaM,
      desnivelM: omitida ? null : c.desnivelM,
      superficie: omitida ? null : c.superficie,
      esfuerzo: omitida ? null : c.esfuerzo,
      clima: c.clima,
      acompanado: !omitida && c.acompanado,
      estado: c.estado,
      motivo: omitida ? (c.motivo ?? MotivoOmision.otra) : null,
    );
    final errores = salida.validar();
    if (errores.isNotEmpty) throw ArgumentError(errores.first.toString());
    // Primero el equipo (y la cola de la salida): lo registrado nunca se pierde.
    await repo.guardarSalida(persona, salida);
    if (c.rutaId != null && ubicacion != null) {
      try {
        await ubicacion!.vincularSalida(salida.id, c.rutaId!);
      } on Exception {
        // El vínculo es una ayuda local: no impide guardar la salida.
      }
    }
    await local.olvidarCronometro();

    final pendiente = await _registrarDia(
      f,
      switch (c.estado) {
        EstadoSalida.hecha => EstadoRegistro.hecho,
        EstadoSalida.parcial => EstadoRegistro.parcial,
        EstadoSalida.omitida => EstadoRegistro.omitido,
      },
      bloqueId: bloqueId,
      reglas: reglas,
      motivoOmision: omitida ? _motivoParaHabitos(c.motivo) : null,
    );

    // *Hoy no salí*: la salida planeada de ese día ya no va a ocurrir.
    if (omitida) await _quitarCompartida(f);

    final enFocoDia = (await foco()).para(f);
    final progresion = omitida
        ? ProgresionBici.vacia
        : evaluarProgresion(
            actual: salida,
            historial: d.salidas,
            modoFoco: enFocoDia,
            reglas: reglas,
          );
    return ResultadoSalidaBici(
      salida: salida,
      enviarDespues: pendiente,
      progresion: progresion,
    );
  }

  /// *Salí* (F-B1): **un toque**, sin detalles. Guarda una salida hecha con la
  /// hora de la agenda y marca el bloque y el objetivo.
  Future<ResultadoSalidaBici> marcarSali({DateTime? fecha}) async {
    final plan = await planDe(fecha: fecha ?? hoy);
    final c = await _cronometroVigente();
    return guardarSalida(
      SalidaCaptura(
        fecha: fecha ?? hoy,
        inicioMin: plan.inicioMin,
        duracionMin: c != null && !c.enCurso ? _dur(c.minutos(ahora)) : null,
      ),
    );
  }

  int? _dur(int min) => min < 1 ? null : min;

  /// *No salí hoy* (clima, seguridad u otra razón): una salida `omitida`, sin
  /// mensaje de ruptura (4.11).
  Future<ResultadoSalidaBici> omitirSalida(
    MotivoOmision motivo, {
    DateTime? fecha,
  }) async {
    final plan = await planDe(fecha: fecha ?? hoy);
    return guardarSalida(
      SalidaCaptura(
        fecha: fecha ?? hoy,
        inicioMin: plan.inicioMin,
        estado: EstadoSalida.omitida,
        motivo: motivo,
      ),
    );
  }

  /// Deshacer *Salí*, *No salí hoy* o un registro: quita la salida y vuelve el
  /// día a pendiente.
  Future<void> deshacerSalida({DateTime? fecha}) async {
    final f = soloDia(fecha ?? hoy);
    final d = await cargar();
    final salida = d.salidaDelDia(f);
    if (salida != null) await repo.borrarSalida(persona, salida.id);
    final ag = await _leerAgenda();
    final bloque = _bloque(ag.bloques, 'salida');
    final reglas = await _reglas(d, bloqueSalida: bloque);
    await _registrarDia(
      f,
      EstadoRegistro.pendiente,
      bloqueId: await _idBloqueSalida(ag, bloque),
      reglas: reglas,
    );
    await _quitarCompartida(f);
  }

  /// Borra una salida del historial (y su registro del día).
  Future<void> borrarSalida(Salida s) => deshacerSalida(fecha: s.fecha);

  /// *Pasar mi revisión a más tarde* (4.7): la persona lo toca; la revisión se
  /// pospone **solo hoy** hasta «regreso + margen». Nunca se mueve sola ni se
  /// cambia la hora de Ajustes. Devuelve la hora a la que queda.
  Future<int> pasarRevisionAMasTarde(PlanSalida plan) async {
    final listo = plan.encaje.listoMin;
    final redondeada =
        ((listo + _redondeoRevisionMin - 1) ~/ _redondeoRevisionMin) *
        _redondeoRevisionMin;
    await local.pasarRevisionA(plan.fecha, redondeada);
    return redondeada;
  }

  Future<void> deshacerPasarRevision() => local.olvidarRevisionPasada();

  // --------------------------------------------------------------- agenda

  /// *Poner en mi agenda* (4.1): los dos bloques recurrentes. **Un conflicto
  /// avisa y no impide guardar.** Sin señal no lanza: dice que no se pudo.
  Future<ResultadoAgendaBici> ponerEnMiAgenda({
    DateTime? fecha,
    DatosBici? datos,
  }) async {
    final d = datos ?? await cargar();
    final sabado = proximoSabado(fecha ?? hoy);
    final viernes = sumarDias(sabado, -1);
    final _LecturaAgenda ag;
    try {
      ag = _LecturaAgenda(
        ajustes: await agenda.ajustes(),
        bloques: await agenda.bloques(),
        leida: true,
      );
    } on Exception {
      return const ResultadoAgendaBici(bloques: 0, avisos: [], sinSenal: true);
    }
    final bloqueActual = _bloque(ag.bloques, 'salida');
    final reglas = await _reglas(
      d,
      bloqueSalida: bloqueActual,
      objetivo: await _objetivo(),
    );
    final idSalida = idBloqueBici(persona, 'salida');
    final idPrep = idBloqueBici(persona, 'preparar');
    List<Intervalo> ocupados(DateTime f) => [
      for (final b in ag.bloques)
        if (b.activo &&
            b.id != idSalida &&
            b.id != idPrep &&
            b.recurrente.ocurreEn(f))
          Intervalo(b.inicioMin, b.inicioMin + b.duracionMin),
    ];
    final plan = planearBloquesBici(
      dormirMin: dormirNormalizadoMin(
        ag.ajustes.dormirMin,
        despertarMin: ag.ajustes.despertarMin,
      ),
      ocupadosViernes: ocupados(viernes),
      ocupadosSabado: ocupados(sabado),
      duracionSalidaMin: (await planDe(fecha: sabado, datos: d)).duracionMin,
      reglas: reglas,
    );
    try {
      await _asegurarObjetivoEnLinea(reglas);
      final prepFecha = plan.preparacion.diaSemana == DateTime.friday
          ? viernes
          : sabado;
      await agenda.guardarBloque(
        BloqueHab(
          id: idSalida,
          titulo: 'Salida en bicicleta',
          area: plan.salida.area,
          tipo: plan.salida.tipo,
          inicioMin: plan.salida.inicioMin,
          duracionMin: plan.salida.duracionMin,
          dias: 1 << (plan.salida.diaSemana - 1),
          desde: sabado,
          recordarMin: plan.salida.recordarMin,
          objetivoId: idObjetivoBicicleta(persona),
          modificadoEn: ahora.toUtc(),
        ),
      );
      await agenda.guardarBloque(
        BloqueHab(
          id: idPrep,
          titulo: 'Preparar la bici',
          area: plan.preparacion.area,
          tipo: plan.preparacion.tipo,
          inicioMin: plan.preparacion.inicioMin,
          duracionMin: plan.preparacion.duracionMin,
          dias: 1 << (plan.preparacion.diaSemana - 1),
          desde: prepFecha,
          recordarMin: plan.preparacion.recordarMin,
          modificadoEn: ahora.toUtc(),
        ),
      );
    } on Exception {
      return const ResultadoAgendaBici(bloques: 0, avisos: [], sinSenal: true);
    }
    await local.guardarHoraSalida(null);
    await _recordarBloqueSalida(true);
    await _reprogramar();
    await _compartirPlan();
    return ResultadoAgendaBici(bloques: 2, avisos: plan.avisos);
  }

  /// El objetivo **ya** en Hábitos (la agenda lo necesita para el vínculo del
  /// bloque): si no se puede escribir, lanza para que no se creen bloques sin
  /// objetivo.
  Future<void> _asegurarObjetivoEnLinea(ReglasBicicleta reglas) async {
    final o = await _objetivoNuevo(reglas);
    final existe = (await registros.objetivos()).any((x) => x.id == o.id);
    if (!existe) await registros.guardarObjetivo(o);
  }

  // ------------------------------------------------------------ pareja (D31)

  /// Comparte la salida planeada **de ahora** (día, hora y duración prevista) si
  /// el modo pareja está activo en este equipo. Se llama **después** de guardar
  /// lo local: nunca lanza, y un fallo no deshace nada (sin culpa).
  Future<void> _compartirPlan() async {
    await compartirSalidaPlaneada();
  }

  /// *Compartir mi salida del sábado* (un toque): comparte la salida planeada de
  /// ahora **solo si el modo pareja está activo en este equipo** y dice qué pasó.
  /// `null` si no se compartió nada (sin modo, sin plan o un fallo). Nunca lanza.
  Future<DestinoDeMiSalida?> compartirSalidaPlaneada() async {
    final p = pareja;
    if (p == null) return null;
    try {
      if (!await p.seComparte()) return null;
      final plan = await planDe();
      return await p.compartir(
        fecha: plan.fecha,
        inicioMin: plan.inicioMin,
        duracionMin: plan.duracionMin,
      );
    } catch (_) {
      return null;
    }
  }

  /// Retira lo que se compartió del día [fecha] (al deshacer o con *Hoy no salí*).
  /// Quitar siempre es seguro: sin nada compartido, no hace nada. Nunca lanza.
  Future<void> _quitarCompartida(DateTime fecha) async {
    final p = pareja;
    if (p == null) return;
    try {
      await p.quitar(soloDia(fecha));
    } catch (_) {
      // Igual que arriba: nada de esto rompe lo que la persona hizo.
    }
  }

  Future<void> _reprogramar() async {
    final r = reprogramar;
    if (r == null) return;
    try {
      await r();
    } catch (_) {
      // Los avisos son una ayuda: nunca rompen lo que la persona hizo.
    }
  }

  /// Cambia la hora de la salida: en el bloque de la agenda si ya existe; si no,
  /// queda como valor de este equipo hasta *Poner en mi agenda*.
  Future<void> cambiarHoraSalida(int inicioMin, {PlanSalida? plan}) async {
    if (inicioMin < 0 || inicioMin >= 1440) {
      throw ArgumentError('La hora va de 0:00 a 23:59.');
    }
    final p = plan ?? await planDe();
    final b = p.bloqueSalida;
    if (b == null) {
      await local.guardarHoraSalida(inicioMin);
      // Sin la salida en la agenda, el aviso lo da el respaldo propio de la
      // bici: se reprograma para que use la hora nueva (B7-M7).
      await _reprogramar();
      await _compartirPlan();
      return;
    }
    await agenda.guardarBloque(
      b.editado(
        titulo: b.titulo,
        area: b.area,
        inicioMin: inicioMin,
        duracionMin: b.duracionMin,
        dias: b.dias,
        minimo: b.minimo,
        esencial: b.esencial,
        recordarMin: b.recordarMin,
        modificadoEn: ahora.toUtc(),
      ),
    );
    await _reprogramar();
    await _compartirPlan();
  }

  /// Cambia el aviso de salida (minutos antes) y lo guarda en el bloque.
  Future<void> cambiarAvisoSalida(int minutos) async {
    final p = await planDe();
    final b = p.bloqueSalida;
    if (b == null) return;
    await agenda.guardarBloque(
      b.editado(
        titulo: b.titulo,
        area: b.area,
        inicioMin: b.inicioMin,
        duracionMin: b.duracionMin,
        dias: b.dias,
        minimo: b.minimo,
        esencial: b.esencial,
        recordarMin: minutos.clamp(0, 1440),
        modificadoEn: ahora.toUtc(),
      ),
    );
    await _reprogramar();
  }

  // ------------------------------------------------------------- propuestas

  /// «Hacer la revisión más tarde» (4.7): la persona lo confirma; cambia la hora
  /// de la revisión semanal en Ajustes. Devuelve la anterior para *Deshacer*.
  Future<int> moverRevisionAHora(int horaMin) async {
    final a = await agenda.ajustes();
    await agenda.guardarAjustes(a.copiar(revisionHoraMin: horaMin), ahora);
    return a.revisionHoraMin;
  }

  /// «Hacer la revisión el domingo» (4.7): la persona lo confirma.
  Future<int> moverRevisionAlDomingo() async {
    final a = await agenda.ajustes();
    await agenda.guardarAjustes(
      a.copiar(revisionDia: DateTime.sunday),
      ahora,
    );
    return a.revisionDia;
  }

  Future<void> restaurarRevision({int? dia, int? horaMin}) async {
    final a = await agenda.ajustes();
    await agenda.guardarAjustes(
      a.copiar(revisionDia: dia, revisionHoraMin: horaMin),
      ahora,
    );
  }

  /// «Acortar la salida»: la duración de **esta** salida queda en lo máximo que
  /// aún cabe antes de la revisión (redondeado hacia abajo a 15 min). No cambia
  /// la agenda ni los valores de Ajustes. Devuelve la anterior para *Deshacer*.
  Future<int> acortarSalida(PlanSalida plan) async {
    final tope = plan.encaje.duracionMaximaQueCabeMin;
    if (tope == null) return plan.duracionMin;
    final r = plan.reglas.redondeoDuracionMin;
    final nueva = ((tope ~/ r) * r).clamp(30, 720);
    await local.guardarDuracionSemana(plan.fecha, nueva);
    await _compartirPlan();
    return plan.duracionMin;
  }

  /// Vuelve a la duración que tocaba (deshacer «Acortar la salida»).
  Future<void> restaurarDuracion(DateTime sabado, int minutos) async {
    await local.guardarDuracionSemana(sabado, minutos);
    await _compartirPlan();
  }

  // ------------------------------------------------------------------ piernas

  /// El aviso de piernas contra la ruta (4.6), con la semana del plan del
  /// gimnasio. `null` si no hay gimnasio o no se pudo armar la semana.
  Future<PiernasVista?> piernas(DatosBici d, PlanSalida plan) async {
    final g = gimnasio;
    if (g == null) return null;
    try {
      final dg = await g.cargar();
      final lunes = lunesDe(plan.fecha);
      final sesiones = <SesionProgramada>[];
      for (final dia in dg.dias) {
        final f = sumarDias(lunes, dia.diaSemana - 1);
        if (dia.esFuerza) {
          final h = await g.entrenamientoDe(f, datos: dg);
          if (h.inicioMin != null) {
            sesiones.add(
              SesionProgramada(
                dia.tipo,
                DateTime.utc(f.year, f.month, f.day, h.inicioMin! ~/ 60,
                    h.inicioMin! % 60),
              ),
            );
          }
        } else if (dia.tipo == TipoDia.bici) {
          // La salida de esta semana, a la hora del plan de la bicicleta.
          sesiones.add(
            SesionProgramada(
              TipoDia.bici,
              DateTime.utc(f.year, f.month, f.day, plan.inicioMin ~/ 60,
                  plan.inicioMin % 60),
            ),
          );
        }
      }
      final r = revisarSemanaConBici(
        sesiones: sesiones,
        catalogo: g.catalogo,
        carga: plan.reglas.cargaPiernas,
        salidas: d.salidas,
        reglasGimnasio: g.reglas,
        reglas: plan.reglas,
      );
      return PiernasVista(r, await local.piernasDejadoAsi(lunes));
    } on Exception {
      return null;
    }
  }

  Future<void> dejarPiernasAsi(DateTime sabado) =>
      local.dejarPiernasAsi(lunesDe(sabado));

  /// Opción 3 de 4.6: la ruta cuenta como carga ligera de piernas.
  Future<void> declararRutaLigera(DatosBici d) =>
      guardarReglas(d, cargaPiernas: CargaPiernas.ligera);

  /// Opción 1 de 4.6: la sesión C pasa al martes (A lunes, C martes, B
  /// miércoles). Cambia el plan del gimnasio **solo si la persona lo pide**.
  /// Devuelve `false` si no se pudo (sin gimnasio o ya está).
  Future<bool> moverCAlMartes() async {
    final g = gimnasio;
    if (g == null) return false;
    final dg = await g.cargar();
    final c = dg.dias.where((x) => x.tipo == TipoDia.c).firstOrNull;
    final martes = dg.dias[DateTime.tuesday - 1];
    if (c == null || c.diaSemana == DateTime.tuesday) return false;
    // C va al martes y lo que había en el martes pasa al día que dejó C.
    await g.guardarDiaDelPlan(
      DiaDelPlan(
        diaSemana: DateTime.tuesday,
        tipo: TipoDia.c,
        version: c.version,
        horaMin: c.horaMin,
      ),
    );
    await g.guardarDiaDelPlan(
      DiaDelPlan(
        diaSemana: c.diaSemana,
        tipo: martes.tipo,
        version: martes.version,
        horaMin: martes.horaMin,
      ),
    );
    return true;
  }

  // ------------------------------------------------------- perfil y primera vez

  /// *Entendido* en la guía (1.2): crea el perfil la primera vez, guarda la
  /// fecha y vuelve a programar los avisos.
  Future<void> aceptarAviso() async {
    final primera = await repo.perfil(persona) == null;
    if (primera) await repo.guardarPerfil(persona, const PerfilBici());
    await repo.marcarAvisoVisto(persona);
    if (primera) await _reprogramar();
  }

  Future<void> guardarPerfil(PerfilBici p) async {
    final primera = await repo.perfil(persona) == null;
    await repo.guardarPerfil(persona, p);
    if (primera) await _reprogramar();
  }

  /// Los valores de Ajustes › Bicicleta que viven en el perfil (4.1, 4.6, 4.9).
  /// La meta mensual va al objetivo; la hora y el aviso, al bloque.
  Future<void> guardarReglas(
    DatosBici d, {
    int? duracionPrevistaMin,
    int? margenRevisionMin,
    int? topeAumentoPct,
    CargaPiernas? cargaPiernas,
  }) async {
    final r = d.perfil.reglas.copiaCon(
      duracionPrevistaMin: duracionPrevistaMin,
      margenRevisionMin: margenRevisionMin,
      topeAumentoPct: topeAumentoPct,
      cargaPiernas: cargaPiernas,
    );
    final errores = r.validar();
    if (errores.isNotEmpty) throw ArgumentError(errores.first);
    await guardarPerfil(
      PerfilBici(
        bicicletaActivaId: d.perfil.bicicletaActivaId,
        reglas: r,
        preparacion: d.perfil.preparacion,
        avisoVistoEn: d.perfil.avisoVistoEn,
      ),
    );
    // La duración prevista de Ajustes cambia la salida planeada.
    if (duracionPrevistaMin != null) await _compartirPlan();
  }

  /// La meta mensual de salidas (objetivo «Bicicleta»).
  Future<void> guardarMeta(int meta) async {
    if (meta < 1 || meta > 31) {
      throw ArgumentError('La meta va de 1 a 31 salidas.');
    }
    final o = await _objetivo();
    final nuevo = o == null
        ? ObjetivoHab(
            id: idObjetivoBicicleta(persona),
            titulo: ObjetivoBici.titulo,
            area: 'salud',
            tipo: ObjetivoBici.tipo,
            fechaInicio: hoy,
            unidad: ObjetivoBici.unidad,
            metaValor: meta,
            frecuencia: Frecuencia.total,
            modificadoEn: ahora.toUtc(),
          )
        : o.editado(
            titulo: o.titulo,
            area: o.area,
            unidad: o.unidad,
            metaValor: meta,
            frecuencia: o.frecuencia,
            diasSemana: o.diasSemana,
            minimo: o.minimo,
            esencial: o.esencial,
            motivo: o.motivo,
            modificadoEn: ahora.toUtc(),
          );
    await registros.guardarObjetivo(nuevo);
  }

  Future<void> guardarNumeroEmergencias(String numero) {
    final n = numero.trim();
    if (!RegExp(r'^[0-9+ ()-]{2,20}$').hasMatch(n)) {
      throw ArgumentError('Escribe solo el número.');
    }
    return local.guardarNumeroEmergencias(n);
  }

  // ------------------------------------------------------------- preparación

  /// Los puntos que se muestran (los del catálogo y los propios) para el
  /// [momento] y el tipo de ruta.
  List<PuntoPreparacion> puntos(
    DatosBici d,
    MomentoPreparacion momento, {
    SuperficieSalida? superficie,
  }) => puntosPreparacion(
    momento: momento,
    superficie: superficie,
    personal: d.perfil.preparacion,
  );

  String _claveMomento(MomentoPreparacion m) =>
      m == MomentoPreparacion.viernes ? 'viernes' : 'antes';

  Future<Set<String>> marcasDe(DateTime sabado, MomentoPreparacion m) =>
      local.marcas(sabado, _claveMomento(m));

  /// Marcar y desmarcar son un toque. Devuelve las marcas nuevas.
  Future<Set<String>> alternar(
    DateTime sabado,
    MomentoPreparacion m,
    String id,
  ) async {
    final actuales = await marcasDe(sabado, m);
    final nuevas = alternarMarca(actuales, id);
    await local.guardarMarcas(sabado, _claveMomento(m), nuevas);
    return nuevas;
  }

  Future<void> guardarPreparacion(DatosBici d, PreparacionPersonal p) =>
      guardarPerfil(
        PerfilBici(
          bicicletaActivaId: d.perfil.bicicletaActivaId,
          reglas: d.perfil.reglas,
          preparacion: p,
          avisoVistoEn: d.perfil.avisoVistoEn,
        ),
      );

  // -------------------------------------------------------------------- clima

  Future<ClimaSalida?> climaDe(DateTime sabado) async =>
      ClimaSalida.deId(await local.clima(sabado));

  Future<void> guardarClima(DateTime sabado, ClimaSalida? c) =>
      local.guardarClima(sabado, c?.id);

  // ---------------------------------------------------------------- mi bici

  /// Crea una bicicleta y la deja como la activa (F-B5).
  Future<Bicicleta> crearBicicleta({
    required String nombre,
    TipoBicicleta? tipo,
    int odometroInicialM = 0,
  }) async {
    final d = await cargar();
    final b = Bicicleta(
      id: IdsBici.bicicleta(),
      nombre: nombre.trim(),
      tipo: tipo,
      odometroInicialM: odometroInicialM,
    );
    final errores = b.validar();
    if (errores.isNotEmpty) throw ArgumentError(errores.first.toString());
    await repo.guardarBicicleta(persona, b);
    // Si es la primera (o no hay activa), queda como la activa.
    if (d.activa == null || d.perfil.bicicletaActivaId == null) {
      await _activar(d, b.id);
    }
    return b;
  }

  Future<void> _activar(DatosBici d, String id) => guardarPerfil(
    PerfilBici(
      bicicletaActivaId: id,
      reglas: d.perfil.reglas,
      preparacion: d.perfil.preparacion,
      avisoVistoEn: d.perfil.avisoVistoEn,
    ),
  );

  Future<void> elegirActiva(DatosBici d, String id) => _activar(d, id);

  Future<void> guardarBicicleta(Bicicleta b) async {
    final errores = b.validar();
    if (errores.isNotEmpty) throw ArgumentError(errores.first.toString());
    await repo.guardarBicicleta(persona, b);
  }

  Future<void> borrarBicicleta(String id) => repo.borrarBicicleta(persona, id);

  /// «Anota lo que marca mi bici» (4.8): una lectura del odómetro de hoy. Fija
  /// los kilómetros de ese día; las salidas anteriores ya no suman.
  Future<RegistroMantenimiento> anotarLectura(
    Bicicleta bici,
    int odometroM,
  ) async {
    final r = RegistroMantenimiento(
      id: IdsBici.mantenimiento(
        persona,
        bici.id,
        TareaMantenimiento.lecturaOdometro.id,
        hoy,
      ),
      bicicletaId: bici.id,
      tarea: TareaMantenimiento.lecturaOdometro,
      fecha: hoy,
      odometroM: odometroM,
    );
    final errores = r.validar();
    if (errores.isNotEmpty) throw ArgumentError(errores.first.toString());
    await repo.guardarMantenimiento(persona, r);
    return r;
  }

  /// *Hecho* en una tarea de mantenimiento (F-B7: 2 toques): guarda la tarea
  /// con la fecha y el odómetro de ese día. Devuelve el registro para
  /// *Deshacer*.
  Future<RegistroMantenimiento> marcarMantenimiento(
    DatosBici d,
    TareaMantenimiento tarea,
  ) async {
    final bici = d.activa;
    if (bici == null) throw StateError('Primero agrega tu bicicleta.');
    final r = registrarHecho(
      id: IdsBici.mantenimiento(persona, bici.id, tarea.id, hoy),
      bici: bici,
      tarea: tarea,
      fecha: hoy,
      mantenimientos: d.mantenimientos,
      salidas: d.salidas,
    );
    await repo.guardarMantenimiento(persona, r);
    return r;
  }

  Future<void> deshacerMantenimiento(String id) =>
      repo.borrarMantenimiento(persona, id);

  /// Cambia los intervalos de una bicicleta (vacío = tarea desactivada).
  Future<void> guardarIntervalos(
    Bicicleta b,
    Map<TareaMantenimiento, IntervaloMantenimiento> intervalos,
  ) => guardarBicicleta(
    Bicicleta(
      id: b.id,
      nombre: b.nombre,
      tipo: b.tipo,
      odometroInicialM: b.odometroInicialM,
      intervalos: intervalos,
      activa: b.activa,
    ),
  );

  // ----------------------------------------------------------------- música

  Future<void> guardarLista({
    required String nombre,
    required String enlace,
    AppMusica app = AppMusica.otra,
    ActividadMusica actividad = ActividadMusica.bicicleta,
    int orden = 1,
  }) async {
    final l = ListaMusica(
      id: IdsBici.listaMusica(),
      nombre: nombre.trim(),
      actividad: actividad,
      app: app,
      enlace: enlace.trim(),
      orden: orden.clamp(1, 20),
    );
    final errores = l.validar();
    if (errores.isNotEmpty) {
      // Un enlace de otro sitio se dice aparte (la pantalla muestra «Pega aquí
      // solo listas de música…»); lo demás, el primer error.
      throw ArgumentError(
        errores.contains(errorServicioDeMusicaNoPermitido)
            ? errorServicioDeMusicaNoPermitido
            : errores.first,
      );
    }
    await repo.guardarListaMusica(persona, l);
  }

  Future<void> borrarLista(String id) => repo.borrarListaMusica(persona, id);

  // ------------------------------------------ borrar mis datos › bicicleta

  /// «Borrar mis datos › bicicleta» (decisión del dueño, 7/dic/2026, B7-M6):
  /// además de las tablas `hab_bici_*` (que borra la plataforma), se va lo que la
  /// bicicleta dejó en **Hábitos**: el objetivo «Bicicleta», sus registros por
  /// fecha (el patrón de salidas) y los bloques de la agenda (la preparación del
  /// viernes y la salida del sábado), en el servidor (DELETE por RLS sobre los
  /// ids que esta app calcula) y en el equipo.
  ///
  /// **Solo lo de la bicicleta**: ni el objetivo «Entrenamiento» ni los bloques y
  /// registros del gimnasio ni la música. Sin señal no lanza: lo que no se pudo
  /// borrar ahora queda en la cola (`encolarBorradoDelRastroBici`) y sube al
  /// volver la señal; la cola también descarta lo que de esto esperaba subir
  /// para que nada resucite. Idempotente: repetirlo no hace nada más.
  @override
  Future<void> borrarRastroEnAgenda() async {
    final objetivoId = idObjetivoBicicleta(persona);
    final bloqueIds = [
      idBloqueBici(persona, 'salida'),
      idBloqueBici(persona, 'preparar'),
    ];
    try {
      final Object r = registros;
      final Object a = agenda;
      if (r is RepositorioHabitosBorrable && a is RepositorioAgendaBorrable) {
        for (final b in bloqueIds) {
          await r.borrarRegistrosDeBloque(b);
          await a.borrarBloque(b);
        }
        await r.borrarObjetivo(objetivoId);
      }
    } on Exception {
      // Sin señal (o sin sesión): queda en la cola.
    }
    // Lo que este equipo recordaba de esos bloques.
    await local.guardarBloqueSalidaEnAgenda(false);
    await local.guardarHoraSalida(null);
    final c = cola;
    final b = base;
    if (c != null && b != null) {
      // Siempre: aunque se haya borrado directo, lo que esperaba subir en la
      // cola (objetivo, registros) no debe resucitar; si no se pudo borrar, el
      // borrado sube al volver la señal.
      await encolarBorradoDelRastroBici(
        base: b,
        cola: c,
        persona: persona,
        objetivoId: objetivoId,
        bloqueIds: bloqueIds,
        ahora: ahora,
      );
    }
    // Sin cola ni base (demostración, sin base local) no hay otro lugar donde
    // dejarlo: queda lo que se pudo borrar directo.
  }

  // ------------------------------------------------------------- historial

  /// La progresión de la última salida frente a las anteriores (informativa; no
  /// se muestra en modo foco).
  Future<ProgresionBici> progresionDe(DatosBici d) async {
    final ultima = d.salidasQueCuentan.firstOrNull;
    if (ultima == null) return ProgresionBici.vacia;
    final f = (await foco()).para(hoy);
    final reglas = await reglasDe(d);
    return evaluarProgresion(
      actual: ultima,
      historial: d.salidas,
      modoFoco: f,
      reglas: reglas,
    );
  }

  Future<bool> enFoco() async => (await foco()).para(hoy);

}
