/// Arranque: detecta el dispositivo, prepara Firebase (solo Android con
/// configuración), la sesión (Supabase o demostración), el almacenamiento
/// seguro, la huella y la base local. Devuelve los `overrides` de Riverpod.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../diseno/componentes/indicador_conexion.dart'
    show conectividadProvider;
import '../diseno/licencias.dart';
import '../diseno/proveedores.dart'
    show
        almacenAparienciaProvider,
        densidadBaseProvider,
        montosVisiblesProvider,
        personaEnPantallaProvider,
        revelarMontosProvider;
import '../diseno/valores_diseno.dart' show densidadPara;

import '../nucleo/rendimiento/medidor_arranque.dart';
import 'conectividad_diseno.dart';
import '../nucleo/base_local/base_local.dart';
import '../nucleo/cola/bandeja_salida.dart';
import '../nucleo/cola/cola_sin_conexion.dart';
import '../nucleo/cola/contrato_alimentacion.dart' show rpcsDePresupuesto;
import '../nucleo/cola/contrato_gimnasio.dart';
import '../nucleo/cola/contrato_habitos.dart' show tablasInsertarHabitos;
import '../nucleo/cola/contrato_pareja_bici.dart' show funcionesPareja;
import '../nucleo/cola/enviador_supabase.dart';

import 'package:firebase_messaging/firebase_messaging.dart';

import '../modulos/gravity/conversacion/cliente_asistente.dart';
import '../modulos/gravity/conversacion/conversacion.dart'
    show clienteAsistenteProvider;
import '../modulos/gravity/conversacion/voz.dart' show vozSalidaProvider;
import '../modulos/gravity/voz/modelos/catalogo.dart' show CatalogoDeVoces;
import '../modulos/gravity/voz/modelos/lector_catalogo.dart' show leerCatalogo;
import '../modulos/gravity/voz/preferencias.dart';
import '../modulos/gravity/voz/proveedores.dart'
    show catalogoDeVocesProvider, motorVozProvider;
import '../nucleo/avisos/fuente_push.dart';
import '../nucleo/avisos/notificador_plugin.dart';
import '../nucleo/avisos/proveedores_avisos.dart';
import '../nucleo/avisos/push_segundo_plano.dart';
import '../nucleo/avisos/repositorio_avisos.dart';
import '../nucleo/cola/proveedores_cola.dart';
import '../nucleo/configuracion/configuracion_entorno.dart';
import '../nucleo/firebase/firebase.dart';
import '../nucleo/invitaciones/invitaciones.dart';
import '../nucleo/seguridad/almacen_seguro.dart';
import '../nucleo/gimnasio/pantalla_encendida.dart';
import '../nucleo/gimnasio/repositorio_gimnasio.dart';
import '../nucleo/sensibles/mis_datos.dart'
    show funcionBorrarMisDatos, tipoColaBorrado;
import '../nucleo/sensibles/subida_diferida.dart'
    show funcionSubirSobres, tipoColaSobres;
import '../nucleo/apariencia/almacen_apariencia_persistente.dart';
import '../nucleo/papa/modo_papa.dart';
import '../nucleo/papa/sincronia_modo_papa.dart';
import '../nucleo/conectividad/conectividad.dart';
import '../nucleo/conectividad/conectividad_plus.dart';
import '../nucleo/conectividad/tipo_de_red.dart' show fuenteTipoDeRedProvider;
import '../nucleo/conectividad/tipo_de_red_plus.dart';
import '../nucleo/personas/personas_hogar.dart';
import '../nucleo/seguridad/biometria.dart';
import '../nucleo/seguridad/limpieza_local.dart';
import '../nucleo/seguridad/pantalla_segura.dart';
import '../nucleo/seguridad/protector_windows.dart';
import '../nucleo/seguridad/proveedores_seguridad.dart';
import '../nucleo/sesion/proveedores_sesion.dart';
import '../nucleo/sesion/servicio_sesion_demostracion.dart';
import '../nucleo/sesion/servicio_sesion_supabase.dart';
import '../nucleo/sesion/sesion.dart';
import 'avisos/con_avisos.dart'
    show fuentesExtraDeRecordatoriosProvider, tipoEquipoAvisosProvider;
import 'dispositivo.dart';
import '../nucleo/sensibles/nube_habitos.dart';
import '../nucleo/bici/pareja/repositorio_salida_compartida.dart'
    show RepositorioSalidaCompartida;
import '../nucleo/bici/repositorio_bici.dart';
import '../nucleo/musica/repositorio_musica.dart' show borrarMusicaLocalDe;
import 'bicicleta/proveedores_pareja.dart'
    show repositorioSalidaCompartidaProvider;
import 'bicicleta/proveedores_bicicleta.dart'
    show
        AbridorUrlLauncher,
        abridorDeEnlacesProvider,
        fuenteDeRecordatoriosBiciProvider,
        repositorioBiciProvider;
import 'gimnasio/proveedores_gimnasio.dart' show repositorioGimnasioProvider;
import '../modulos/habitos/bicicleta/estado/proveedores_bici.dart'
    show servicioBicicletaProvider;
import '../nucleo/bici/rastro_en_agenda.dart';
import 'sensibles/sensibles.dart';
import '../nucleo/tablet/controlador_tablet.dart'
    show alEntrarConPinProvider, alSalirDeLaTabletProvider;
import 'montos/montos_al_entrar.dart';
import 'montos/revelar_montos.dart';
import 'pantallas_externas.dart'
    show
        sobrescriturasAvisosFinanzas,
        sobrescriturasHabitos,
        tablasColaFinanzas;
import 'sesion_efectiva.dart';

/// Conexiones entre áreas que la app hace siempre (en el arranque y en las
/// pruebas que montan la app completa).
List<Override> conexionesDeLaApp() => [
  // Finanzas alimenta los recordatorios de vencimiento y el detalle de cada
  // aviso de la bandeja (Fase 2).
  ...sobrescriturasAvisosFinanzas,
  ...sobrescriturasHabitos,
  // Al cambiar la persona frente a la pantalla (sesión o PIN en la tablet),
  // diseno vuelve a ocultar los montos y quita el modo privado (M8).
  personaEnPantallaProvider.overrideWith(
    (ref) => ref.watch(sesionEfectivaProvider)?.persona.id,
  ),
  // Los montos se ocultan solos y para verlos se pide el PIN (o la huella en
  // el teléfono), decisión del 23/oct/2026.
  revelarMontosProvider.overrideWith((ref) => revelarMontos),
  // En la tablet, entrar con el PIN cuenta como haber pedido ver los montos
  // (23/oct/2026): se abren a la vista; las reglas de ocultar por inactividad
  // siguen.
  montosVisiblesProvider.overrideWith(MontosVisiblesAlEntrar.new),
  // Bandeja de salida (D14, 23/oct/2026): la tablet mueve la credencial de
  // quien sale con algo por subir a su permiso de subida.
  // Tablet personal (D21): al entrar con el PIN se abren las llaves de
  // Hábitos; al salir se olvidan. En el teléfono y la laptop no hacen nada.
  alEntrarConPinProvider.overrideWith(
    (ref) => (persona, pin) async {
      if (!llavesVanConPin(ref.read(tipoEquipoAvisosProvider))) return;
      await ref.read(llavesHabitosProvider).liberarConPin(persona, pin);
    },
  ),
  alSalirDeLaTabletProvider.overrideWith(
    (ref) =>
        (persona) => ref.read(llavesHabitosProvider).olvidarEnMemoria(),
  ),
  // «Borrar mis datos» (entrenamiento o todo): también la copia local de Mi
  // gimnasio y lo suyo que esperaba en la cola.
  alBorrarEntrenamientoProvider.overrideWith(
    (ref) =>
        (persona) =>
            ref.read(repositorioGimnasioProvider).borrarTodoDe(persona),
  ),
  // «Borrar mis datos» (bicicleta o todo): también la copia local de la
  // bicicleta y lo suyo que esperaba en la cola. Los enlaces de música solo con
  // `todo` (decisión del dueño, 25/nov/2026). Las rutas y el contacto
  // (ubicacion_local) son sobres: los borra el propio borrado de sensibles.
  alBorrarBicicletaProvider.overrideWith(
    (ref) =>
        (persona, {required incluirMusica}) => ref
            .read(repositorioBiciProvider)
            .borrarSegunAlcance(persona, incluirMusica: incluirMusica),
  ),
  // «Borrar mis datos» (música o todo): las listas de música de este equipo y
  // lo suyo que esperaba en la cola. `bicicleta` y `entrenamiento` no pasan por
  // aquí (PM-08). La nube la borra `hab_borrar_mis_datos('musica')`.
  alBorrarMusicaProvider.overrideWith(
    (ref) =>
        (persona) => borrarMusicaLocalDe(ref.read(baseLocalProvider), persona),
  ),
  // «Borrar mis datos › bicicleta»: además se va el rastro en la agenda de
  // Hábitos (objetivo «Bicicleta», sus registros por fecha y los bloques de la
  // preparación y la salida), en el equipo y en el servidor; sin señal queda en
  // la cola (decisión del dueño, 7/dic/2026). Solo ese alcance: `todo`, el
  // gimnasio y la música no pasan por aquí.
  alBorrarRastroBicicletaEnAgendaProvider.overrideWith(
    (ref) => (persona) async {
      // El servicio de la bicicleta de Hábitos implementa el puerto.
      final Object? servicio = ref.read(servicioBicicletaProvider);
      if (servicio is BorradorDeRastroBiciEnAgenda) {
        await servicio.borrarRastroEnAgenda();
      }
    },
  ),
  // «Borrar mis datos» (bicicleta o todo): también lo que la persona compartió
  // con su pareja (la salida planeada; modo pareja o equipo, D31), en el equipo,
  // en la cola y con un `DELETE` encolado. El consentimiento se queda con
  // `bicicleta`; con `todo` además se encola la revocación.
  alBorrarSalidaCompartidaProvider.overrideWith(
    (ref) =>
        (persona, {required revocar}) => ref
            .read(repositorioSalidaCompartidaProvider)
            .alBorrarMisDatos(persona, revocar: revocar),
  ),
  // Avisos locales de la bicicleta (viernes y sábado, títulos genéricos),
  // sumados a los recordatorios de Hábitos.
  fuentesExtraDeRecordatoriosProvider.overrideWith(
    (ref) => [ref.watch(fuenteDeRecordatoriosBiciProvider)],
  ),
  // Enlaces de otras apps y llamadas (un toque; nunca solos): url_launcher.
  abridorDeEnlacesProvider.overrideWithValue(const AbridorUrlLauncher()),
  bandejaDeLaTabletProvider.overrideWith(
    (ref) => BandejaDeLaTabletConCola(
      ref.watch(bandejaDeSalidaProvider),
      () => ref.read(colaSinConexionProvider),
    ),
  ),
];

/// Tabla de Supabase por tipo de registro de la cola. Cada módulo agrega los
/// suyos en su fase (`pantallas_externas.dart`); la cola sube cada registro
/// con la sesión de quien lo registró (en la tablet, la de quien entró con
/// su PIN).
const Map<String, String> tablasDeLaCola = {
  ...tablasColaFinanzas,
  // Hábitos: el objetivo «Entrenamiento» que repone «Mi gimnasio» sin señal.
  ...tablasInsertarHabitos,
};

Future<List<Override>> prepararArranque({
  ConfiguracionEntorno configuracion =
      const ConfiguracionEntorno.desdeCompilacion(),
  BaseLocal Function() abrirBase = BaseLocal.enDispositivo,
  MedidorArranque? medidor,
}) async {
  final m = medidor ?? medidorDeArranque;
  final plataforma = defaultTargetPlatform;
  final dispositivo =
      tipoDispositivoForzado(configuracion.dispositivoForzado) ??
      detectarDesdeVista(PlatformDispatcher.instance.views.firstOrNull);

  Intl.defaultLocale = 'es_MX';
  registrarLicenciasFuentes();
  // Los pasos que no dependen unos de otros arrancan juntos (y cada uno se
  // mide): el arranque tarda lo del más lento, no la suma.
  final fechas = m.medir(
    'formato_de_fechas',
    () => initializeDateFormatting('es_MX'),
  );
  final firebaseListo = m.medir(
    'firebase',
    () => prepararFirebase(plataforma: plataforma),
  );
  final aparienciaLista = m.medir(
    'apariencia',
    AlmacenAparienciaPersistente.abrir,
  );
  // Interruptor «Módulo de Papá y Cuidados» (desconectado por omisión): local
  // por equipo, como las demás preferencias.
  final papaLista = m.medir('modo_papa', AlmacenModoPapaPersistente.abrir);
  // Preferencias de voz de cada persona (velocidad y voz elegidas).
  final vozLista = m.medir('voz', AlmacenVozPersistente.abrir);
  // Catálogo de voces descargables (fuente B): un archivo dentro de la app. Si
  // no pasa la validación no entra ningún modelo y la app sigue sin ellos.
  final vocesLista = m.medir('catalogo_de_voces', () async {
    try {
      return leerCatalogo(
        await rootBundle.loadString('assets/voces/catalogo.json'),
      );
    } catch (error) {
      debugPrint('Catálogo de voces no disponible (${error.runtimeType})');
      return CatalogoDeVoces.vacio;
    }
  });
  final supabaseListo = configuracion.tieneSupabase
      ? m.medir('supabase_initialize', () async {
          try {
            await Supabase.initialize(
              url: configuracion.supabaseUrl,
              publishableKey: configuracion.supabaseLlavePublica,
            );
            return true;
          } catch (error) {
            debugPrint(
              'No se pudo preparar Supabase; modo demostración: $error',
            );
            return false;
          }
        })
      : Future.value(false);
  await fechas;
  final firebase = await firebaseListo;
  if (firebase == EstadoFirebase.activo) {
    // Mensajes con la app cerrada: solo el aviso genérico (ver el archivo).
    FirebaseMessaging.onBackgroundMessage(manejadorPushSegundoPlano);
  }
  final biometria = plataforma == TargetPlatform.android
      ? BiometriaDispositivo()
      : const BiometriaNoDisponible();

  AlmacenSeguro almacen = AlmacenSeguroDispositivo();
  // Lo guardado en el equipo por persona se borra al salir, en una baja y al
  // quitarla de la tablet (M5); el servicio de sesión y la tablet comparten
  // la misma instancia, donde los módulos registran sus ganchos.
  var limpieza = LimpiezaLocal(almacen);
  ServicioSesion? sesion;
  Enviador enviador = const EnviadorSinServidor();
  RepositorioInvitaciones? invitaciones;
  RepositorioPersonasHogar? personasDelHogar;
  Override? salidaSinPin;
  Override? clienteAsistente;
  RepositorioAvisos? avisos;
  FuenteConexionPapa? conexionPapa;
  if (await supabaseListo) {
    try {
      final servicio = ServicioSesionSupabase(
        cliente: Supabase.instance.client,
        almacen: almacen,
        url: configuracion.supabaseUrl,
        llavePublica: configuracion.supabaseLlavePublica,
        limpieza: limpieza,
      );
      sesion = servicio;
      // La conversación con GRAVITY pregunta con la sesión de quien está en
      // pantalla (en la tablet, la de quien entró con su PIN): el servidor
      // decide el rol con esa sesión y la cuenta Casa no conversa (D5).
      clienteAsistente = clienteAsistenteProvider.overrideWithValue(
        ClienteAsistenteSupabase(() => servicio.clienteActivo),
      );
      // Bandera «Papá conectado» del servidor: se lee con la sesión de quien
      // está dentro (la escribe solo el dueño, por la cola).
      conexionPapa = FuenteConexionPapaSupabase(() => servicio.clienteActivo);
      // Avisos (Fase 2, D20): se leen con la sesión de quien está dentro.
      avisos = RepositorioAvisosSupabase(() => servicio.clienteActivo);
      // Invitaciones (cuenta maestra): con la sesión de quien está dentro.
      invitaciones = RepositorioInvitacionesSupabase(
        () => servicio.clienteActivo,
      );
      // Personas del hogar (baja y cambio de rol), con la sesión del dueño.
      personasDelHogar = RepositorioPersonasHogarSupabase(
        () => servicio.clienteActivo,
      );
      // Bandeja de salida (D14, 23/oct): lo de quien ya salió de la tablet
      // sube con su propio token, en una sesión aparte, sin pedir su PIN.
      salidaSinPin = salidaSinPinProvider.overrideWith(
        (ref) => SalidaSinPinConSesiones(
          bandeja: ref.watch(bandejaDeSalidaProvider),
          abrir: servicio.abrirSesionAparte,
          // B4: al caducar o descartar un permiso, su sesión se cierra en el
          // servidor cuando haya señal.
          revocar: servicio.revocarSesion,
          enviadorDe: (aparte) => EnviadorSupabase(
            (aparte as SesionAparteSupabase).cliente,
            tablas: tablasDeLaCola,
            upserts: destinosUpsertDeLaApp,
            borrados: borradosDeLaApp,
            rpcs: rpcsDePresupuesto,
          ),
        ),
      );
      // En la tablet, la cola envía con la sesión de quien entró con su PIN.
      enviador = EnviadorSupabase.dinamico(
        () => servicio.clienteActivo,
        tablas: tablasDeLaCola,
        // Mi gimnasio y la bicicleta (Fase 8): las seis tablas hab_ent_*, las
        // cuatro hab_bici_* y los enlaces de música suben por upsert (último
        // gana) y se borran por id; nunca molestias, rutas ni contacto.
        upserts: destinosUpsertDeLaApp,
        borrados: borradosDeLaApp,
        // Presupuesto de comida simple (Fase 8): sube por sus funciones del
        // servidor, con los errores traducidos; nada de dinero en los mensajes.
        rpcs: rpcsDePresupuesto,
        // Hábitos (Fase 3): sobres ya cifrados, por la función del servidor.
        funciones: const {
          tipoColaSobres: funcionSubirSobres,
          tipoColaBorrado: funcionBorrarMisDatos,
          // Modo pareja: revocar sin señal queda en la cola (idempotente).
          ...funcionesPareja,
        },
      );
    } catch (error) {
      debugPrint('No se pudo preparar Supabase; modo demostración: $error');
    }
  }
  if (sesion == null) {
    // Demostración: nada de lo de ejemplo se guarda en el dispositivo.
    almacen = AlmacenSeguroEnMemoria();
    limpieza = LimpiezaLocal(almacen);
    sesion = ServicioSesionDemostracion();
  }
  await m.medir('sesion', sesion.iniciar);

  // Base local: en demostración vive en memoria. Mi gimnasio (Fase 8): su
  // copia local es una copia más (M5): al salir, en una baja o al quitar a la
  // persona de la tablet se borra (lo pendiente sigue en la cola y lo subido se
  // vuelve a traer del servidor). Las molestias NO se tocan aquí: viven solo en
  // el equipo, como los demás datos sensibles que no están en la nube.
  final baseLocal = sesion.esDemostracion ? BaseLocal.enMemoria() : abrirBase();
  limpieza.registrar(
    (persona) =>
        RepositorioGimnasio(baseLocal)
            .borrarTodoDe(persona, incluirCola: false),
  );
  // Igual con la bicicleta y la música (copia del servidor). Las rutas y el
  // contacto no se tocan: viven solo en el equipo, como las molestias.
  limpieza.registrar(
    (persona) =>
        RepositorioBici(baseLocal).borrarTodoDe(persona, incluirCola: false),
  );

  // Y con lo que la persona compartió con su pareja (la salida planeada, modo
  // pareja o equipo): la copia local se borra; lo que aún espera en la cola sigue
  // y lo ya subido se vuelve a traer del servidor al abrir.
  limpieza.registrar(
    (persona) =>
        RepositorioSalidaCompartida.borrarCopiaLocal(baseLocal, persona),
  );

  return [
    ...conexionesDeLaApp(),
    tipoDispositivoProvider.overrideWithValue(dispositivo),
    densidadBaseProvider.overrideWithValue(densidadPara(dispositivo)),
    estadoFirebaseProvider.overrideWithValue(firebase),
    almacenSeguroProvider.overrideWithValue(almacen),
    limpiezaLocalProvider.overrideWithValue(limpieza),
    // Una sola bandeja de salida (un solo candado por persona) para la subida
    // sin PIN, la tablet y el cierre de sesión de la cuenta del equipo.
    bandejaDeSalidaProvider.overrideWithValue(limpieza.bandeja),
    // I11: en Android, FLAG_SECURE mientras hay dinero o datos clínicos a la
    // vista; en Windows, SetWindowDisplayAffinity (E15, P7: activo por
    // omisión, editable en Ajustes › Privacidad).
    protectorDePantallaProvider.overrideWithValue(switch (plataforma) {
      TargetPlatform.android => const ProtectorDePantallaAndroid(),
      TargetPlatform.windows => ProtectorDePantallaWindows(),
      _ => const ProtectorDePantallaNulo(),
    }),
    // Fase 8 (H-14): la pantalla encendida durante la sesión de gimnasio es un
    // canal nativo solo de Android (FLAG_KEEP_SCREEN_ON); en el resto, la nula.
    if (plataforma == TargetPlatform.android)
      pantallaEncendidaProvider.overrideWith((ref) {
        final pantalla = PantallaEncendidaAndroid()..escuchar();
        ref.onDispose(pantalla.cerrar);
        return pantalla;
      }),
    biometriaProvider.overrideWithValue(biometria),
    // La apariencia de cada persona sobrevive al reinicio (P3).
    almacenAparienciaProvider.overrideWithValue(await aparienciaLista),
    // El interruptor «Módulo de Papá y Cuidados» sobrevive al reinicio.
    almacenModoPapaProvider.overrideWithValue(await papaLista),
    // Motor de voz de GRAVITY (Fase 8): la lectura en voz alta de la
    // conversación usa la voz del dispositivo y las preferencias de cada
    // persona. Sin voz en el equipo, el motor no hace nada.
    almacenVozProvider.overrideWithValue(await vozLista),
    vozSalidaProvider.overrideWith((ref) => ref.watch(motorVozProvider)),
    catalogoDeVocesProvider.overrideWithValue(await vocesLista),
    // Las voces descargables solo bajan con Wi-Fi o con permiso: hace falta
    // saber qué red hay.
    fuenteTipoDeRedProvider.overrideWithValue(FuenteTipoDeRedPlus()),
    // E1: el indicador "En línea" sale de la conexión real del equipo.
    fuenteConectividadProvider.overrideWithValue(FuenteConectividadPlus()),
    // El indicador de diseño muestra esa conexión real, con lo que falta subir.
    conectividadProvider.overrideWith(
      (ref) => ref.watch(conectividadRealDeDisenoProvider),
    ),
    servicioSesionProvider.overrideWithValue(sesion),
    // Demostración: la cola vive en memoria; nada de lo de ejemplo queda en
    // el dispositivo ni se sube después (M16).
    baseLocalProvider.overrideWithValue(baseLocal),
    enviadorProvider.overrideWithValue(enviador),
    if (invitaciones != null)
      repositorioInvitacionesProvider.overrideWithValue(invitaciones),
    if (personasDelHogar != null)
      repositorioPersonasHogarProvider.overrideWithValue(personasDelHogar),
    ?salidaSinPin,
    ?clienteAsistente,
    if (conexionPapa != null)
      fuenteConexionPapaProvider.overrideWithValue(conexionPapa),
    // Avisos (Fase 2, D20): notificaciones del sistema en Android (teléfono y
    // tablets) y Windows (laptop, con la app abierta) y push solo en Android
    // con Firebase configurado. Sin servidor, todo queda en memoria.
    if (avisos != null) ...[
      repositorioAvisosProvider.overrideWithValue(avisos),
      if (plataforma == TargetPlatform.android ||
          plataforma == TargetPlatform.windows)
        notificadorProvider.overrideWithValue(NotificadorPlugin()),
      nubeDeHabitosProvider.overrideWithValue(
        NubeDeHabitosSupabase(
          () => (sesion! as ServicioSesionSupabase).clienteActivo,
        ),
      ),
      if (firebase == EstadoFirebase.activo)
        fuentePushProvider.overrideWithValue(FuentePushFirebase()),
    ],
  ];
}
