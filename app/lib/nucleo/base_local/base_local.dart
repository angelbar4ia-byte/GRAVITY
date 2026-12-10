/// Base local (drift, SQLite): cola sin conexión y, más adelante, la copia
/// del día (docs/specs/fase-0-cimientos.md, sección 3).
///
/// Código generado: `dart run build_runner build --delete-conflicting-outputs`.
library;

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'base_local.g.dart';

/// Estado de un registro en la cola.
enum EstadoPendiente {
  /// Falta subirlo (o reintentarlo).
  pendiente,

  /// El servidor lo recibió.
  enviado,

  /// **Requiere atención**: el servidor no lo aceptó (p. ej. sin permiso,
  /// 42501, o datos inválidos) o falló demasiadas veces con un error que no es
  /// de red. No se pierde ni se reintenta solo: la app lo muestra y la persona
  /// decide (reintentar o descartar).
  rechazado,

  /// La persona decidió no subirlo (tras revisarlo).
  descartado,
}

/// Desde dónde y con qué identidad se hizo un registro.
enum OrigenRegistro {
  /// La persona con su sesión (teléfono, laptop o tablet con su PIN).
  propio,

  /// Tablet pública de la casa, sin PIN: la persona **eligió su nombre** para
  /// registrar algo de la casa (lista de compras, recordatorio genérico). Se
  /// sube con la cuenta Casa del equipo y queda como *"Ana, desde la tablet
  /// de la casa"* (D14).
  tabletCasa,
}

/// Registros hechos en el dispositivo que faltan por subir al servidor.
@DataClassName('RegistroPendiente')
class Pendientes extends Table {
  /// UUID generado en el dispositivo; el servidor lo usa como llave, así un
  /// reenvío nunca duplica (idempotencia).
  TextColumn get id => text()();

  /// Qué es, p. ej. `finanzas.gasto`.
  TextColumn get tipo => text()();

  /// Contenido en JSON.
  TextColumn get carga => text()();

  DateTimeColumn get creadoEn => dateTime()();

  IntColumn get intentos => integer().withDefault(const Constant(0))();

  TextColumn get estado => textEnum<EstadoPendiente>()();

  /// Cuándo puede volver a intentarse (espera creciente).
  DateTimeColumn get siguienteIntento => dateTime().nullable()();

  TextColumn get ultimoError => text().nullable()();

  /// Persona que lo registró (id de `personas`). Solo se envía con la sesión
  /// del servidor de esa misma persona (revisión de la Fase 0, I4).
  TextColumn get personaId => text().nullable()();

  /// Desde dónde se registró (`null` en los de antes de la versión 3:
  /// [OrigenRegistro.propio]).
  TextColumn get origen => textEnum<OrigenRegistro>().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

// ---------------------------------------------------------------------------
// «Mi gimnasio» (Fase 8, G3): espejo local de las seis tablas `hab_ent_*` del
// servidor (`supabase/migrations/20261152000000_habitos_gimnasio.sql`). Local
// primero: lo que la persona hace se guarda aquí y se encola para subirlo.
//
// - Cada fila lleva su `personaId` (una tablet personal la comparten el dueño y
//   su pareja; el servidor lo pone con la sesión, aquí hay que decirlo).
// - Mismos nombres y rangos que el servidor; las fechas son `AAAA-MM-DD` y las
//   horas `HH:MM`, como las del servidor, para no mezclar zonas.
// - **Sin molestias, zonas ni dolor:** no existe columna para ellas (viven solo
//   en el almacén cifrado, `salud_local`). El motivo de cambio de una serie
//   tampoco admite «molestia» (PG-19).
// ---------------------------------------------------------------------------

/// `hab_ent_perfil`: una fila por persona.
@DataClassName('GimPerfilFila')
class GimPerfil extends Table {
  TextColumn get personaId => text()();
  IntColumn get diasPlan => integer().withDefault(const Constant(3))();
  TextColumn get versionPref => text().withDefault(const Constant('auto'))();
  TextColumn get ventana => text().withDefault(const Constant('noche'))();
  TextColumn get nocheDesde => text().withDefault(const Constant('19:00'))();
  TextColumn get objetivo =>
      text().withDefault(const Constant('salud_general'))();
  TextColumn get nivel => text().withDefault(const Constant('principiante'))();
  TextColumn get inicioCiclo => text().nullable()();
  IntColumn get cicloSemanas => integer().withDefault(const Constant(4))();
  IntColumn get descansoS => integer().nullable()();
  IntColumn get margenDormirMin => integer().withDefault(const Constant(90))();
  TextColumn get pruebaDesde => text().nullable()();
  TextColumn get pruebaVentana => text().nullable()();
  BoolColumn get vozDescanso => boolean().withDefault(const Constant(false))();
  DateTimeColumn get avisoVistoEn => dateTime().nullable()();
  DateTimeColumn get modificadoEn => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {personaId};
}

/// `hab_ent_plan_dias`: una fila por día de la semana (1 = lunes).
@DataClassName('GimPlanDiaFila')
class GimPlanDias extends Table {
  TextColumn get personaId => text()();
  IntColumn get diaSemana => integer()();
  TextColumn get tipo => text()();
  TextColumn get version => text().withDefault(const Constant('auto'))();
  TextColumn get hora => text().nullable()();
  DateTimeColumn get modificadoEn => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {personaId, diaSemana};
}

/// `hab_ent_inventario`: un aparato, puesto o accesorio por fila.
@DataClassName('GimInventarioFila')
class GimInventario extends Table {
  TextColumn get personaId => text()();
  TextColumn get itemId => text()();
  TextColumn get estado => text()();

  /// Datos del aparato confirmados (JSON): pasos de la pila, kg por paso…
  TextColumn get confirmado => text().withDefault(const Constant('{}'))();
  TextColumn get notas => text().nullable()();
  DateTimeColumn get modificadoEn => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {personaId, itemId};
}

/// `hab_ent_bandas`: las bandas de la persona (id v4).
@DataClassName('GimBandaFila')
class GimBandas extends Table {
  TextColumn get id => text()();
  TextColumn get personaId => text()();
  TextColumn get nombre => text()();
  IntColumn get orden => integer()();
  IntColumn get resistenciaKgX10 => integer().nullable()();
  IntColumn get cantidad => integer()();
  BoolColumn get activa => boolean().withDefault(const Constant(true))();
  DateTimeColumn get modificadoEn => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// `hab_ent_sesiones`: una por día y plantilla (id v5).
@DataClassName('GimSesionFila')
class GimSesiones extends Table {
  TextColumn get id => text()();
  TextColumn get personaId => text()();
  TextColumn get fecha => text()();
  TextColumn get plantilla => text()();
  TextColumn get version => text()();
  TextColumn get semanaTipo => text()();
  TextColumn get ventana => text()();
  TextColumn get bloqueId => text().nullable()();
  DateTimeColumn get inicio => dateTime()();
  DateTimeColumn get fin => dateTime().nullable()();
  TextColumn get estado => text()();
  IntColumn get esfuerzo => integer().nullable()();
  IntColumn get energia => integer().nullable()();

  /// Lo planeado (JSON): lista de {ejercicio, variante, series, reps_min,
  /// reps_max}.
  TextColumn get plan => text().withDefault(const Constant('[]'))();
  IntColumn get catalogoVersion => integer()();

  /// **Solo local** (calibra el tiempo estimado, 5.5): nunca se sube.
  TextColumn get tiempos => text().nullable()();
  DateTimeColumn get modificadoEn => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// `hab_ent_series`: una por serie hecha (id v5).
@DataClassName('GimSerieFila')
class GimSeries extends Table {
  TextColumn get id => text()();
  TextColumn get personaId => text()();
  TextColumn get sesionId => text()();
  TextColumn get ejercicioId => text()();
  TextColumn get varianteId => text()();
  IntColumn get n => integer()();
  TextColumn get lado => text().nullable()();
  IntColumn get reps => integer().nullable()();
  IntColumn get segundos => integer().nullable()();
  IntColumn get cargaPasos => integer().nullable()();
  TextColumn get bandaId => text().nullable()();
  IntColumn get esfuerzo => integer().nullable()();
  IntColumn get descansoRealS => integer().nullable()();
  TextColumn get sustituyeA => text().nullable()();

  /// `no_disponible`, `preferencia` u `otra`; **nunca** «molestia» (PG-19).
  TextColumn get motivoCambio => text().nullable()();
  DateTimeColumn get modificadoEn => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

// ---------------------------------------------------------------------------
// «Bicicleta» (Fase 8, B3): espejo local de las cuatro tablas `hab_bici_*` y de
// `hab_musica_listas` del servidor
// (`supabase/migrations/20261153000000_habitos_bicicleta.sql`, con las llaves
// primarias por persona de `20261154…` y `20261155…`). Local primero: lo que la
// persona hace se guarda aquí y se encola para subirlo.
//
// - Llave primaria `(personaId, id)`, como el servidor: el mismo id de dos
//   personas (una tablet personal la comparten el dueño y su pareja) son dos
//   filas.
// - Mismos nombres y rangos que el servidor; las fechas son `AAAA-MM-DD` y las
//   horas `HH:MM`, como las del servidor, para no mezclar zonas.
// - **Sin ubicación:** no existe columna de latitud, longitud, trazo, ruta,
//   enlace de ruta, domicilio ni contacto (CA-B-18, CA-B-25). Las rutas y el
//   contacto viven solo en el almacén cifrado (`ubicacion_local`), nunca aquí.
//   La salida tampoco se enlaza con ninguna ruta (PB-04).
// ---------------------------------------------------------------------------

/// `hab_bici_perfil`: una fila por persona.
@DataClassName('BiciPerfilFila')
class BiciPerfil extends Table {
  TextColumn get personaId => text()();
  TextColumn get bicicletaActivaId => text().nullable()();
  IntColumn get duracionPrevistaMin =>
      integer().withDefault(const Constant(240))();
  IntColumn get margenRevisionMin =>
      integer().withDefault(const Constant(90))();
  TextColumn get cargaPiernas =>
      text().withDefault(const Constant('normal'))();
  IntColumn get topeAumentoPct => integer().withDefault(const Constant(20))();

  /// Lista de preparación (JSON): puntos `{id, activo}` y `{texto}` propios.
  TextColumn get preparacion => text().withDefault(const Constant('[]'))();

  /// Solo V2; nulos mientras no exista el visor.
  IntColumn get intervaloAguaMin => integer().nullable()();
  IntColumn get intervaloComidaMin => integer().nullable()();
  DateTimeColumn get avisoVistoEn => dateTime().nullable()();
  DateTimeColumn get modificadoEn => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {personaId};
}

/// `hab_bici_bicicletas`: las bicicletas de la persona (id v4).
@DataClassName('BiciBicicletaFila')
class BiciBicicletas extends Table {
  TextColumn get id => text()();
  TextColumn get personaId => text()();
  TextColumn get nombre => text()();
  TextColumn get tipo => text().nullable()();
  IntColumn get odometroInicialM => integer().withDefault(const Constant(0))();

  /// `{tarea: {km, semanas}}` (JSON) o nulo (los valores iniciales).
  TextColumn get intervalos => text().nullable()();
  BoolColumn get activa => boolean().withDefault(const Constant(true))();
  DateTimeColumn get modificadoEn => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {personaId, id};
}

/// `hab_bici_mantenimientos`: tareas hechas y lecturas del odómetro (id v5).
@DataClassName('BiciMantenimientoFila')
class BiciMantenimientos extends Table {
  TextColumn get id => text()();
  TextColumn get personaId => text()();
  TextColumn get bicicletaId => text()();
  TextColumn get tarea => text()();
  TextColumn get fecha => text()();
  IntColumn get odometroM => integer().nullable()();
  TextColumn get nota => text().nullable()();
  DateTimeColumn get modificadoEn => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {personaId, id};
}

/// `hab_bici_salidas`: una por día y número (id v5).
@DataClassName('BiciSalidaFila')
class BiciSalidas extends Table {
  TextColumn get id => text()();
  TextColumn get personaId => text()();
  TextColumn get fecha => text()();
  IntColumn get n => integer().withDefault(const Constant(1))();
  TextColumn get bloqueId => text().nullable()();
  TextColumn get bicicletaId => text().nullable()();
  TextColumn get inicio => text().nullable()();
  IntColumn get duracionMin => integer().nullable()();
  IntColumn get distanciaM => integer().nullable()();
  IntColumn get desnivelM => integer().nullable()();
  TextColumn get superficie => text().nullable()();
  IntColumn get esfuerzo => integer().nullable()();
  TextColumn get clima => text().nullable()();
  BoolColumn get acompanado => boolean().withDefault(const Constant(false))();
  TextColumn get estado => text()();
  TextColumn get motivo => text().nullable()();
  DateTimeColumn get modificadoEn => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {personaId, id};
}

/// `hab_musica_listas`: enlaces `https` a listas de música (id v4). Compartida
/// con el gimnasio; **fuera del borrado de la bicicleta** (25/nov/2026).
@DataClassName('MusicaListaFila')
class MusicaListas extends Table {
  TextColumn get id => text()();
  TextColumn get personaId => text()();
  TextColumn get nombre => text()();
  TextColumn get actividad => text()();

  /// Las actividades a las que sirve la lista (Fase 8, Música; decisión del
  /// dueño del 8/dic/2026): un arreglo JSON de 1 a 10 ids (`["cocinar","leer"]`),
  /// sin repetir; la **primera** es la principal y es igual a [actividad]. Vacío
  /// (filas de antes de la versión 7 de la base) significa «solo [actividad]»:
  /// se deriva al leer. **Sin historial de uso:** no hay columna de «última
  /// vez», «veces» ni «escuchado» (PM-04, CA-M-09).
  TextColumn get actividades => text().withDefault(const Constant(''))();
  TextColumn get app => text()();
  TextColumn get enlace => text()();
  IntColumn get orden => integer()();
  DateTimeColumn get modificadoEn => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {personaId, id};
}

// ---------------------------------------------------------------------------
// Modo pareja o equipo de la bicicleta (Fase 8; migración
// `20261157000000_habitos_bici_pareja.sql`, decisión D31): lo que **yo** comparto.
// Es la salida planeada y nada más: día, hora de inicio y duración prevista.
// **Sin ruta, lugar, distancia, desnivel, bicicleta ni contacto**, y sin ninguna
// llave a `bici_salidas`, `bici_bicicletas` ni a la agenda. Lo que comparte la
// otra persona NO se guarda aquí: se lee del servidor al abrir y no queda en el
// equipo.
// ---------------------------------------------------------------------------

/// `hab_bici_salida_compartida` (la mía): una por persona y día.
@DataClassName('BiciSalidaCompartidaFila')
class BiciSalidaCompartida extends Table {
  TextColumn get personaId => text()();

  /// `AAAA-MM-DD`.
  TextColumn get fecha => text()();

  /// `HH:MM`.
  TextColumn get inicio => text()();
  IntColumn get duracionPrevistaMin => integer()();

  /// `true` si se planeó sin poder confirmar el vínculo (sin señal): no se subió
  /// nada. Sube sola cuando se confirma que el vínculo está vigente; si se
  /// confirma que no lo hay, se borra.
  BoolColumn get porCompartir => boolean().withDefault(const Constant(false))();
  DateTimeColumn get modificadoEn => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {personaId, fecha};
}

@DriftDatabase(
  tables: [
    Pendientes,
    GimPerfil,
    GimPlanDias,
    GimInventario,
    GimBandas,
    GimSesiones,
    GimSeries,
    BiciPerfil,
    BiciBicicletas,
    BiciMantenimientos,
    BiciSalidas,
    MusicaListas,
    BiciSalidaCompartida,
  ],
)
class BaseLocal extends _$BaseLocal {
  BaseLocal(super.ejecutor);

  /// Base del dispositivo (archivo `gravity.sqlite` en los documentos de la app).
  factory BaseLocal.enDispositivo() =>
      BaseLocal(driftDatabase(name: 'gravity'));

  /// Base en memoria, para pruebas.
  factory BaseLocal.enMemoria() => BaseLocal(NativeDatabase.memory());

  @override
  int get schemaVersion => 7;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (migrador, desde, hasta) async {
      if (desde < 2) await migrador.addColumn(pendientes, pendientes.personaId);
      if (desde < 3) await migrador.addColumn(pendientes, pendientes.origen);
      // 4: «Mi gimnasio» (Fase 8): las seis tablas locales, vacías.
      if (desde < 4) {
        await migrador.createTable(gimPerfil);
        await migrador.createTable(gimPlanDias);
        await migrador.createTable(gimInventario);
        await migrador.createTable(gimBandas);
        await migrador.createTable(gimSesiones);
        await migrador.createTable(gimSeries);
      }
      // 5: «Bicicleta» (Fase 8): las cuatro tablas hab_bici_* y la música,
      // vacías. Sin ninguna columna de ubicación.
      if (desde < 5) {
        await migrador.createTable(biciPerfil);
        await migrador.createTable(biciBicicletas);
        await migrador.createTable(biciMantenimientos);
        await migrador.createTable(biciSalidas);
        await migrador.createTable(musicaListas);
      }
      // 6: modo pareja o equipo de la bicicleta (Fase 8): la salida planeada que
      // yo comparto, vacía. Sin ninguna columna de ubicación.
      if (desde < 6) await migrador.createTable(biciSalidaCompartida);
      // 7: Música (Fase 8): una lista para varias actividades. La columna nueva
      // `actividades` (arreglo JSON de ids) se llena con la actividad de cada
      // lista de antes, para que «la primera es la actividad» siga cierto. Si la
      // tabla se acaba de crear en esta misma subida (desde < 5) ya trae la
      // columna y no hay nada que agregar.
      if (desde >= 5 && desde < 7) {
        await migrador.addColumn(musicaListas, musicaListas.actividades);
        await customStatement(
          'UPDATE musica_listas SET actividades = '
          "'[\"' || actividad || '\"]' WHERE actividades = ''",
        );
      }
    },
  );
}
