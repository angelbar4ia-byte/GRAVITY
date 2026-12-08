// Las pantallas reales B1 a B9 de «Bicicleta» (B5, spec 6, 9.3): lo que se ve, lo
// que se toca (pocos toques), lo que se guarda primero en el equipo y lo que no
// se hace nunca (enviar, llamar o abrir sin un toque; guardar ubicación fuera del
// equipo; bloquear por una lista sin marcar). Todos los datos son inventados.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/bicicleta/acceso_bicicleta.dart';
import 'package:gravity/diseno/bici/bici.dart' hide
    SuperficieSalida, EncajeRevision, EstadoTarea, MomentoPreparacion, CargaPiernas;
import 'package:gravity/modulos/habitos/bicicleta/casos_uso/servicio_bicicleta.dart'
    show SalidaCaptura;
import 'package:gravity/modulos/habitos/bicicleta/pantallas/textos_habitos_bici.dart';
import 'package:gravity/nucleo/avisos/repositorio_avisos.dart'
    show TipoEquipoAvisos;
import 'package:gravity/nucleo/bici/ubicacion_local.dart';
import 'package:habitos_dominio/habitos_dominio.dart'
    show
        ClimaSalida,
        EstadoSalida,
        MensajesBici,
        MotivoOmision,
        TareaMantenimiento;

import 'ayuda_bici_app.dart';

/// Una pantalla alta: las listas no construyen lo que queda fuera de la vista.
const alto = Size(400, 4200);

Future<Montaje> montar(
  WidgetTester t,
  MundoBici m,
  DestinoBici d, {
  AbridorEspia? abridor,
}) => montarBici(t, m, d, tamano: alto, abridor: abridor);

/// Un texto sin importar mayúsculas (los títulos de tarjeta van en mayúsculas).
Finder contiene(String texto) => find.byWidgetPredicate(
  (w) => w is Text && (w.data ?? '').toLowerCase().contains(texto),
);

void main() {
  late MundoBici m;
  tearDown(() async => m.cerrar());

  group('B1 · Bicicleta (la entrada)', () {
    testWidgets('la primera vez pide la guía y la bicicleta: «Entendido» crea '
        'el perfil y reprograma los avisos', (t) async {
      m = MundoBici(ahora: sabado28);
      await montar(t, m, DestinoBici.hoy);
      expect(find.text(MensajesBici.lineaFija), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('bici-entendido')));
      await t.pumpAndSettle();
      expect(m.reprogramaciones, 1);
      expect(find.byKey(const ValueKey('bici-agregar')), findsOneWidget);

      await t.enterText(
        find.byKey(const ValueKey('bici-nombre')),
        'Mi bici (ejemplo)',
      );
      await t.enterText(find.byKey(const ValueKey('bici-odometro')), '350');
      await t.tap(find.byKey(const ValueKey('bici-agregar')));
      await t.pumpAndSettle();
      final d = await m.servicio.cargar();
      expect(d.bicicletas.single.nombre, 'Mi bici (ejemplo)');
      expect(d.bicicletas.single.odometroInicialM, 350000);
      expect(d.activa?.id, d.bicicletas.single.id);
      expect(find.byKey(const ValueKey('bici-agregar')), findsNothing);
    });

    testWidgets('el sábado: Salí es un toque, dice «Guardado» con Deshacer y '
        'la tarjeta pasa a «Salida registrada»', (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await montar(t, m, DestinoBici.hoy);
      expect(find.byKey(const ValueKey('bici-hoy-titulo')), findsOneWidget);
      expect(find.text('12:00'), findsOneWidget); // regreso estimado
      expect(find.text('14:30'), findsOneWidget); // revisión
      expect(find.text('Cabe · Sobran 60 min'), findsWidgets);

      await t.tap(find.byKey(const ValueKey('bici-sali')));
      await t.pumpAndSettle();
      expect(find.text(TextosHabitosBici.guardado), findsOneWidget);
      expect(find.text(TextosBici.deshacer), findsWidgets);
      expect(find.text(MensajesBici.salidaRegistrada), findsOneWidget);
      expect(
        (await m.servicio.cargar()).salidas.single.estado,
        EstadoSalida.hecha,
      );
      // Deshacer (1 toque) la quita.
      await t.tap(find.widgetWithText(SnackBarAction, TextosBici.deshacer));
      await t.pumpAndSettle();
      expect((await m.servicio.cargar()).salidas, isEmpty);
      expect(find.byKey(const ValueKey('bici-sali')), findsOneWidget);
    });

    testWidgets('el viernes dice «Prepara tu salida» y *Preparar* abre la lista',
        (t) async {
      m = MundoBici(ahora: viernes27);
      await m.listaParaSalir();
      final mo = await montar(t, m, DestinoBici.hoy);
      expect(find.text(TextosBici.prepararSalida), findsWidgets);
      await t.tap(find.byKey(const ValueKey('bici-preparar')));
      await t.pumpAndSettle();
      expect(mo.rutas.last, DestinoBici.preparacion.ruta);
    });

    testWidgets('Empezar guarda el inicio y Terminar lleva al registro, sin '
        'GPS ni nada en movimiento', (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      final mo = await montar(t, m, DestinoBici.hoy);
      await t.tap(find.byKey(const ValueKey('bici-empezar')));
      await t.pump();
      await t.pump();
      expect(await m.servicio.cronometro(), isNotNull);
      expect(find.byKey(const ValueKey('bici-terminar')), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('bici-terminar')));
      await t.pumpAndSettle();
      expect(mo.rutas.last, DestinoBici.salida.ruta);
      expect((await m.servicio.cronometro())!.enCurso, isFalse);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('un día sin salida (miércoles) solo dice cuándo es la próxima, '
        'sin aviso rojo ni mensaje de culpa', (t) async {
      m = MundoBici(ahora: miercoles25);
      await m.listaParaSalir();
      await montar(t, m, DestinoBici.hoy);
      expect(find.byKey(const ValueKey('bici-sali')), findsNothing);
      expect(find.textContaining('Sáb 28 nov'), findsNothing);
      expect(find.textContaining('Sábado 28 nov'), findsWidgets);
    });

    testWidgets('la tablet pública solo ve la tarjeta, sin menú ni ruta ni '
        'contacto', (t) async {
      m = MundoBici(ahora: sabado28, equipo: TipoEquipoAvisos.tabletPublica);
      await m.listaParaSalir();
      await montar(t, m, DestinoBici.hoy);
      expect(find.byKey(const ValueKey('bici-hoy-titulo')), findsOneWidget);
      expect(find.byKey(const ValueKey('bici-ir-planear')), findsNothing);
      expect(find.byKey(const ValueKey('bici-ir-rutas')), findsNothing);
      expect(find.byKey(const ValueKey('bici-ir-seguridad')), findsNothing);
    });
  });

  group('B2 · Planear la salida', () {
    testWidgets('dice a qué hora sales, cuándo regresas y si cabe la revisión',
        (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await montar(t, m, DestinoBici.planear);
      expect(find.textContaining('Sábado 28 nov · 8:00'), findsOneWidget);
      expect(find.text('≈ 4 h'), findsWidgets);
      expect(find.text('12:00'), findsWidgets);
      expect(find.text('14:30'), findsWidgets);
      expect(find.text('Cabe · Sobran 60 min'), findsWidgets);
      expect(find.textContaining('350,0 km'), findsWidgets); // odómetro calculado
      expect(find.text(MensajesBici.lineaFija), findsNothing);
      expect(find.text(TextosBici.guiaNoSustituyeCorta), findsOneWidget);
    });

    testWidgets('cuando no cabe, propone y la persona decide; mover la '
        'revisión pide confirmar y se deshace', (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      final d = await m.servicio.cargar();
      await m.servicio.guardarReglas(d, duracionPrevistaMin: 330);
      await montar(t, m, DestinoBici.planear);
      expect(find.text('No cabe · Faltan 30 min'), findsWidgets);
      expect(find.text(MensajesBici.revisionNoCabe), findsNothing);
      expect(find.textContaining(MensajesBici.revisionNoCabe), findsOneWidget);
      expect(find.text(MensajesBici.propuestaAcortar), findsOneWidget);
      expect(find.text(MensajesBici.propuestaRevisionMasTarde), findsOneWidget);
      expect(find.text(MensajesBici.propuestaRevisionDomingo), findsOneWidget);
      // Nada se movió solo.
      expect((await m.agenda.ajustes()).revisionHoraMin, 14 * 60 + 30);

      await t.tap(find.text(MensajesBici.propuestaRevisionMasTarde));
      await t.pumpAndSettle();
      expect(find.text(TextosHabitosBici.confirmar), findsOneWidget);
      // Cancelar no cambia nada.
      await t.tap(find.text(TextosHabitosBici.cancelar));
      await t.pumpAndSettle();
      expect((await m.agenda.ajustes()).revisionHoraMin, 14 * 60 + 30);

      await t.tap(find.text(MensajesBici.propuestaRevisionMasTarde));
      await t.pumpAndSettle();
      await t.tap(find.text(TextosHabitosBici.confirmar));
      await t.pumpAndSettle();
      expect((await m.agenda.ajustes()).revisionHoraMin, 15 * 60);
      await t.tap(find.widgetWithText(SnackBarAction, TextosBici.deshacer));
      await t.pumpAndSettle();
      expect((await m.agenda.ajustes()).revisionHoraMin, 14 * 60 + 30);
    });

    testWidgets('«Acortar la salida» cambia solo esta salida', (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      final d = await m.servicio.cargar();
      await m.servicio.guardarReglas(d, duracionPrevistaMin: 330);
      await montar(t, m, DestinoBici.planear);
      await t.tap(find.text(MensajesBici.propuestaAcortar));
      await t.pumpAndSettle();
      expect((await m.servicio.planDe()).encaje.cabe, isTrue);
      expect(
        (await m.servicio.cargar()).perfil.reglas.duracionPrevistaMin,
        330,
      );
    });

    testWidgets('«Poner en mi agenda» crea los bloques y avisa; un conflicto '
        'se dice sin impedir', (t) async {
      m = MundoBici(ahora: miercoles25);
      await m.listaParaSalir();
      await m.diaTipo();
      await montar(t, m, DestinoBici.planear);
      await t.tap(find.byKey(const ValueKey('bici-poner-agenda')));
      await t.pumpAndSettle();
      expect(find.text(TextosHabitosBici.agendaPuesta), findsOneWidget);
      expect(
        (await m.agenda.bloques()).where((b) => b.area == 'salud'),
        hasLength(2),
      );
      expect(find.text(TextosHabitosBici.yaEnAgenda), findsOneWidget);
    });

    testWidgets('sin señal, «Poner en mi agenda» lo dice sin romper nada',
        (t) async {
      m = MundoBici(ahora: miercoles25, agendaPropia: AgendaSinSenal());
      await m.listaParaSalir();
      await montar(t, m, DestinoBici.planear);
      await t.tap(find.byKey(const ValueKey('bici-poner-agenda')));
      await t.pumpAndSettle();
      expect(find.text(TextosHabitosBici.agendaSinSenal), findsOneWidget);
      expect(find.text(TextosHabitosBici.agendaSinLeer), findsOneWidget);
    });

    testWidgets('«¿Cómo amaneciste?»: con Cansado propone una ruta más corta y '
        'no bloquea', (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await montar(t, m, DestinoBici.planear);
      await t.tap(find.text(TextosHabitosBici.cansado));
      await t.pumpAndSettle();
      expect(find.text(MensajesBici.cansado), findsOneWidget);
      expect(find.byKey(const ValueKey('bici-poner-agenda')), findsOneWidget);
    });

    testWidgets('el clima son cinco casillas con su texto fijo; sin enlace no '
        'abre nada y no falla', (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await montar(t, m, DestinoBici.planear);
      await t.tap(find.text(MensajesBici.casillaLluvia));
      await t.pumpAndSettle();
      expect(find.text(MensajesBici.climaLluvia), findsOneWidget);
      expect(
        await m.servicio.climaDe(DateTime.utc(2026, 11, 28)),
        ClimaSalida.lluvia,
      );
      // Ninguna casilla bloquea nada.
      expect(find.byKey(const ValueKey('bici-poner-agenda')), findsOneWidget);
    });

    testWidgets('los enlaces solo se abren con un toque; si no hay app, dice '
        '«No se pudo abrir» y no falla (CA-B-14)', (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await m.servicio.guardarLista(
        nombre: 'Para pedalear (ejemplo)',
        enlace: 'https://open.spotify.com/playlist/abc',
      );
      final espia = AbridorEspia(puede: false);
      await montar(t, m, DestinoBici.planear, abridor: espia);
      expect(espia.abiertos, isEmpty, reason: 'nada se abre solo');
      await t.tap(find.text(TextosBici.abrirMiLista));
      await t.pumpAndSettle();
      expect(espia.abiertos.single.toString(), 'https://open.spotify.com/playlist/abc');
      expect(find.textContaining(TextosBici.noSePudoAbrir), findsWidgets);
    });

    testWidgets('avisar mi hora de regreso abre los mensajes con el texto y '
        'Llamar abre el marcador; la app no envía nada sola (CA-B-33)',
        (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await m.ubicacion.guardarContacto(
        const ContactoLocal(nombre: 'Mi contacto', telefono: '+52 55 5555 0188'),
      );
      final espia = AbridorEspia();
      await montar(t, m, DestinoBici.planear, abridor: espia);
      expect(espia.abiertos, isEmpty);
      await t.tap(find.byKey(const ValueKey('bici-avisar-regreso')));
      await t.pumpAndSettle();
      expect(espia.abiertos, hasLength(1));
      final sms = espia.abiertos.first;
      expect(sms.scheme, 'sms');
      expect(
        sms.queryParameters['body'],
        MensajesBici.avisoRegreso(8 * 60, 12 * 60),
      );
      await t.tap(find.byKey(const ValueKey('bici-llamar-contacto')));
      await t.pumpAndSettle();
      expect(espia.abiertos.last.scheme, 'tel');
    });

    testWidgets('en la laptop no hay rutas ni contacto y lo dice', (t) async {
      m = MundoBici(ahora: sabado28, equipo: TipoEquipoAvisos.laptop);
      await m.listaParaSalir();
      await montar(t, m, DestinoBici.planear);
      expect(find.text(TextosBici.rutasSoloEnTelefono), findsWidgets);
      expect(find.byKey(const ValueKey('bici-avisar-regreso')), findsNothing);
      expect(find.byKey(const ValueKey('bici-llamar-contacto')), findsNothing);
    });

    testWidgets('con una ruta elegida, la duración y la superficie salen de '
        'ella (solo en este equipo)', (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await m.ubicacion.guardarRuta(
        const RutaLocal(
          id: 'r1',
          nombre: 'Vuelta al cerro (ejemplo)',
          superficie: 'mixta',
          distanciaM: 42000,
          tiempoEstMin: 210,
        ),
      );
      await montar(t, m, DestinoBici.planear);
      await t.tap(find.text('Elegir ruta'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('bici-ruta-r1')));
      await t.pumpAndSettle();
      expect(find.textContaining('Vuelta al cerro (ejemplo)'), findsOneWidget);
      expect(find.text('≈ 3 h 30 min'), findsWidgets);
      expect(await m.servicio.rutaDe(DateTime.utc(2026, 11, 28)), isNotNull);
    });
  });

  group('B3 · Preparación', () {
    testWidgets('marcar un punto es un toque y se deshace con otro; un punto '
        'sin marcar no bloquea nada', (t) async {
      m = MundoBici(ahora: viernes27);
      await m.listaParaSalir();
      await montar(t, m, DestinoBici.preparacion);
      expect(find.text('Preparación (0 de 8)'), findsOneWidget);
      await t.tap(find.text('Agua lista'));
      await t.pumpAndSettle();
      expect(find.text('Preparación (1 de 8)'), findsOneWidget);
      expect(
        await m.local.marcas(DateTime.utc(2026, 11, 28), 'viernes'),
        {'agua_lista'},
      );
      await t.tap(find.text('Agua lista'));
      await t.pumpAndSettle();
      expect(find.text('Preparación (0 de 8)'), findsOneWidget);
      // *Listo* vuelve a la entrada aunque falte todo.
      await t.tap(find.byKey(const ValueKey('preparacion-listo')));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('bici-hoy-titulo')), findsOneWidget);
    });

    testWidgets('editar la lista: la persona apaga un punto y agrega uno '
        'propio', (t) async {
      m = MundoBici(ahora: viernes27);
      await m.listaParaSalir();
      await montar(t, m, DestinoBici.preparacion);
      await t.tap(find.text('Editar mi lista'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('bici-punto-agua_lista')));
      await t.pumpAndSettle();
      await t.enterText(
        find.byKey(const ValueKey('bici-punto-nuevo')),
        'Cargar la cámara',
      );
      await t.tap(find.byKey(const ValueKey('bici-punto-agregar')));
      await t.pumpAndSettle();
      final p = (await m.servicio.cargar()).perfil.preparacion;
      expect(p.apagados, {'agua_lista'});
      expect(p.propios, ['Cargar la cámara']);
    });

    testWidgets('el sábado «antes de salir» trae sus puntos y la guía',
        (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await montar(t, m, DestinoBici.preparacion);
      expect(find.text('Casco'), findsOneWidget);
      expect(find.textContaining('Preparación ('), findsWidgets);
    });
  });

  group('B4 · Cronómetro y registro de la salida', () {
    testWidgets('«Todo como estaba planeado» guarda la salida con lo previsto '
        'y vuelve a la entrada', (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await montar(t, m, DestinoBici.salida);
      await t.tap(find.byKey(const ValueKey('registro-todo-planeado')));
      await t.pumpAndSettle();
      final s = (await m.servicio.cargar()).salidas.single;
      expect(s.estado, EstadoSalida.hecha);
      expect(s.duracionMin, 240);
      expect(s.inicioMin, 8 * 60);
      expect(s.distanciaM, isNull); // no se inventa una distancia
      expect(find.byKey(const ValueKey('bici-hoy-titulo')), findsOneWidget);
      expect(find.textContaining(TextosHabitosBici.salidaRegistrada), findsWidgets);
    });

    testWidgets('la distancia, el desnivel y el esfuerzo los escribe la '
        'persona', (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await montar(t, m, DestinoBici.salida);
      await t.enterText(
        find.byKey(const ValueKey('registro-distancia')),
        '62,4',
      );
      await t.enterText(find.byKey(const ValueKey('registro-desnivel')), '410');
      await t.tap(find.bySemanticsLabel('Esfuerzo 4 de 5, duro'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('registro-guardar')));
      await t.pumpAndSettle();
      final s = (await m.servicio.cargar()).salidas.single;
      expect(s.distanciaM, 62400);
      expect(s.desnivelM, 410);
      expect(s.esfuerzo, 4);
    });

    testWidgets('una distancia que no es un número no guarda y lo dice sin '
        'culpa', (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await montar(t, m, DestinoBici.salida);
      await t.enterText(
        find.byKey(const ValueKey('registro-distancia')),
        'mucho',
      );
      await t.tap(find.byKey(const ValueKey('registro-guardar')));
      await t.pumpAndSettle();
      expect(find.text(TextosHabitosBici.distanciaInvalida), findsOneWidget);
      expect((await m.servicio.cargar()).salidas, isEmpty);
    });

    testWidgets('«Hoy no salí por el clima» queda anotado sin mensaje de '
        'ruptura', (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await montar(t, m, DestinoBici.salida);
      await t.tap(find.byKey(const ValueKey('bici-no-sali-clima')));
      await t.pumpAndSettle();
      final s = (await m.servicio.cargar()).salidas.single;
      expect(s.estado, EstadoSalida.omitida);
      expect(s.motivo, MotivoOmision.clima);
      expect(find.text(MensajesBici.noSalio), findsWidgets);
      expect(find.textContaining('racha'), findsNothing);
    });

    testWidgets('con el cronómetro terminado, la duración sale de él',
        (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await m.servicio.empezarCronometro();
      m.ahoraActual = sabado28.add(const Duration(hours: 3, minutes: 10));
      await m.servicio.terminarCronometro();
      await montar(t, m, DestinoBici.salida);
      await t.tap(find.byKey(const ValueKey('registro-guardar')));
      await t.pumpAndSettle();
      expect((await m.servicio.cargar()).salidas.single.duracionMin, 190);
    });

    testWidgets('sin señal, guardar nunca lanza una excepción cruda',
        (t) async {
      m = MundoBici(
        ahora: sabado28,
        agendaPropia: AgendaSinSenal(),
        registrosPropios: RegistrosSinSenal(),
      );
      await m.listaParaSalir();
      await montar(t, m, DestinoBici.salida);
      await t.tap(find.byKey(const ValueKey('registro-guardar')));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect((await m.servicio.cargar()).salidas, hasLength(1));
      expect(find.textContaining(TextosHabitosBici.sinNubeSeEnviara), findsOneWidget);
    });
  });

  group('B5 · Historial', () {
    testWidgets('barras por semana con texto alternativo, meta mensual sin '
        'racha y la lista de salidas', (t) async {
      m = MundoBici(ahora: DateTime(2026, 11, 29, 20));
      await m.listaParaSalir();
      final s = m.servicio;
      Future<void> sal(DateTime f, int metros, {int? esfuerzo}) async {
        await s.guardarSalida(
          SalidaCaptura(
            fecha: f,
            inicioMin: 480,
            duracionMin: 240,
            distanciaM: metros,
            esfuerzo: esfuerzo,
          ),
        );
      }
      await sal(DateTime.utc(2026, 11, 21), 58000);
      await sal(DateTime.utc(2026, 11, 28), 62400, esfuerzo: 3);
      await montar(t, m, DestinoBici.historial);
      expect(contiene('kilómetros por semana'), findsWidgets);
      expect(find.textContaining('2 de 3'), findsWidgets); // la meta del mes
      expect(find.textContaining('62,4 km'), findsWidgets);
      expect(find.textContaining('racha'), findsNothing);
      // El texto alternativo de las barras.
      expect(
        find.bySemanticsLabel(RegExp(r'Kilómetros por semana\. 8 semanas')),
        findsOneWidget,
      );
    });

    testWidgets('sin salidas dice que todavía no hay, sin culpa', (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await montar(t, m, DestinoBici.historial);
      expect(find.text('Todavía no hay salidas registradas.'), findsOneWidget);
      expect(find.text(TextosHabitosBici.sinSalidas), findsOneWidget);
    });

    testWidgets('quitar una salida la borra y recalcula', (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await m.servicio.marcarSali();
      await montar(t, m, DestinoBici.historial);
      await t.tap(find.byTooltip(TextosHabitosBici.borrarSalida));
      await t.pumpAndSettle();
      expect((await m.servicio.cargar()).salidas, isEmpty);
    });
  });

  group('B6 · Rutas guardadas a mano', () {
    testWidgets('se escribe una ruta, queda solo en este equipo y se puede '
        'borrar', (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await montar(t, m, DestinoBici.rutas);
      await t.tap(find.text(TextosHabitosBici.nuevaRuta).first);
      await t.pumpAndSettle();
      await t.enterText(
        find.byKey(const ValueKey('ruta-nombre')),
        'Vuelta al cerro (ejemplo)',
      );
      await t.enterText(find.byKey(const ValueKey('ruta-km')), '42,5');
      await t.tap(find.byKey(const ValueKey('ruta-guardar')));
      await t.pumpAndSettle();
      final l = await m.ubicacion.leer();
      expect(l.rutas.single.nombre, 'Vuelta al cerro (ejemplo)');
      expect(l.rutas.single.distanciaM, 42500);
      expect(find.textContaining('Vuelta al cerro (ejemplo)'), findsWidgets);
      expect(find.text(TextosHabitosBici.rutasSoloAqui), findsOneWidget);
      // Nada de esto va a la cola ni al servidor.
      expect([for (final x in await m.cola.registros()) x.tipo].join(), isNot(contains('ruta')));

      await t.tap(find.textContaining('Vuelta al cerro (ejemplo)').first);
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('ruta-borrar')));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, TextosHabitosBici.borrarRuta));
      await t.pumpAndSettle();
      expect((await m.ubicacion.leer()).rutas, isEmpty);
    });

    testWidgets('un enlace que no es https se rechaza', (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await montar(t, m, DestinoBici.rutas);
      await t.tap(find.text(TextosHabitosBici.nuevaRuta).first);
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const ValueKey('ruta-nombre')), 'Mi ruta');
      await t.enterText(
        find.byKey(const ValueKey('ruta-enlace')),
        'http://mapa.ejemplo.test/r/1',
      );
      await t.tap(find.byKey(const ValueKey('ruta-guardar')));
      await t.pumpAndSettle();
      expect(find.text(TextosHabitosBici.enlaceInvalido), findsOneWidget);
      expect((await m.ubicacion.leer()).rutas, isEmpty);
    });

    testWidgets('en la laptop las rutas no existen y lo dice; en la tablet '
        'pública, tampoco', (t) async {
      for (final equipo in [
        TipoEquipoAvisos.laptop,
        TipoEquipoAvisos.tabletPublica,
      ]) {
        m = MundoBici(ahora: sabado28, equipo: equipo);
        await montar(t, m, DestinoBici.rutas);
        expect(find.text(TextosBici.rutasSoloEnTelefono), findsOneWidget);
        expect(find.text(TextosHabitosBici.nuevaRuta), findsNothing);
        await t.pumpWidget(const SizedBox());
        await m.cerrar();
      }
      m = MundoBici();
    });
  });

  group('B7 · Mi bici y mantenimiento', () {
    testWidgets('el odómetro se calcula; una lectura lo fija; «Hecho» guarda '
        'la tarea con su odómetro y se deshace', (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await m.servicio.guardarSalida(
        SalidaCaptura(
          fecha: DateTime.utc(2026, 11, 21),
          inicioMin: 480,
          duracionMin: 240,
          distanciaM: 62000,
        ),
      );
      await montar(t, m, DestinoBici.miBici);
      expect(find.text('412,0 km'), findsWidgets); // 350 + 62
      expect(find.text(TextosBici.confirmaIntervalos), findsWidgets);
      expect(find.text('Sin registro'), findsWidgets);
      expect(find.textContaining('vencida'), findsNothing);

      await t.tap(find.text(TextosBici.registrarLectura));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const ValueKey('lectura-km')), '480');
      await t.tap(find.byKey(const ValueKey('lectura-guardar')));
      await t.pumpAndSettle();
      expect(find.text('480,0 km'), findsWidgets);

      await t.tap(find.text('Hecho: Lubricar la cadena'));
      await t.pumpAndSettle();
      expect(find.text(TextosHabitosBici.hechoGuardado), findsOneWidget);
      var d = await m.servicio.cargar();
      expect(d.mantenimientos.where((x) => !x.esLectura), hasLength(1));
      await t.tap(find.widgetWithText(SnackBarAction, TextosBici.deshacer));
      await t.pumpAndSettle();
      d = await m.servicio.cargar();
      expect(d.mantenimientos.where((x) => !x.esLectura), isEmpty);
    });

    testWidgets('un intervalo de 0 se rechaza; el vacío desactiva la tarea',
        (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await montar(t, m, DestinoBici.miBici);
      await t.tap(find.text(TextosHabitosBici.cambiarIntervalos));
      await t.pumpAndSettle();
      await t.enterText(
        find.byKey(const ValueKey('intervalo-km-lubricar_cadena')),
        '0',
      );
      await t.tap(find.byKey(const ValueKey('intervalo-guardar')));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('intervalo-error')), findsOneWidget);
      // Vacíos los dos: la tarea se desactiva.
      await t.enterText(
        find.byKey(const ValueKey('intervalo-km-lubricar_cadena')),
        '',
      );
      await t.enterText(
        find.byKey(const ValueKey('intervalo-sem-lubricar_cadena')),
        '',
      );
      await t.tap(find.byKey(const ValueKey('intervalo-guardar')));
      await t.pumpAndSettle();
      final b = (await m.servicio.cargar()).activa!;
      expect(b.intervaloDe(TareaMantenimiento.lubricarCadena)!.desactivado, isTrue);
    });

    testWidgets('una segunda bicicleta lleva su propio odómetro', (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await montar(t, m, DestinoBici.miBici);
      await t.tap(find.byKey(const ValueKey('bici-otra')));
      await t.pumpAndSettle();
      await t.enterText(
        find.byKey(const ValueKey('nueva-bici-nombre')),
        'Mi otra bici (ejemplo)',
      );
      await t.enterText(find.byKey(const ValueKey('nueva-bici-km')), '1200');
      await t.tap(find.byKey(const ValueKey('nueva-bici-guardar')));
      await t.pumpAndSettle();
      final d = await m.servicio.cargar();
      expect(d.bicicletas, hasLength(2));
      expect(
        d.bicicletas.firstWhere((b) => b.nombre.startsWith('Mi otra')).odometroInicialM,
        1200000,
      );
      // La activa sigue siendo la primera.
      expect(d.activa!.nombre, 'Mi bici (ejemplo)');
    });
  });

  group('B8 · Seguridad y contacto', () {
    testWidgets('los textos fijos, «nadie vigila» y el aviso de contenido en '
        'revisión', (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await montar(t, m, DestinoBici.seguridad);
      expect(find.text(MensajesBici.lineaFija), findsOneWidget);
      expect(find.text(MensajesBici.siTeSientesMal), findsOneWidget);
      expect(find.text(TextosBici.nadieVigila), findsWidgets);
      expect(find.text(TextosBici.contenidoEnRevision), findsWidgets);
    });

    testWidgets('el contacto vive solo en este equipo: se agrega, Llamar es un '
        'toque y no envía nada', (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      final espia = AbridorEspia();
      await montar(t, m, DestinoBici.seguridad, abridor: espia);
      await t.tap(find.text(TextosBici.agregarContacto));
      await t.pumpAndSettle();
      await t.enterText(
        find.byKey(const ValueKey('contacto-nombre')),
        'Mi contacto',
      );
      await t.enterText(
        find.byKey(const ValueKey('contacto-telefono')),
        '+52 55 5555 0188',
      );
      await t.tap(find.byKey(const ValueKey('contacto-guardar')));
      await t.pumpAndSettle();
      expect((await m.ubicacion.leer()).contacto!.nombre, 'Mi contacto');
      expect(espia.abiertos, isEmpty);
      await t.tap(find.byKey(const ValueKey('seguridad-llamar')));
      await t.pumpAndSettle();
      expect(espia.abiertos.single.scheme, 'tel');
      await t.tap(find.byKey(const ValueKey('seguridad-avisar')));
      await t.pumpAndSettle();
      expect(espia.abiertos.last.scheme, 'sms');
      expect(espia.abiertos, hasLength(2));
    });

    testWidgets('«Llamar a emergencias» usa el número de Ajustes (911 por '
        'omisión)', (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      final espia = AbridorEspia();
      await montar(t, m, DestinoBici.seguridad, abridor: espia);
      await t.tap(find.byKey(const ValueKey('bici-llamar-emergencias')));
      await t.pumpAndSettle();
      expect(espia.abiertos.single.toString(), 'tel:911');
    });

    testWidgets('en la laptop solo los textos, sin contacto', (t) async {
      m = MundoBici(ahora: sabado28, equipo: TipoEquipoAvisos.laptop);
      await m.listaParaSalir();
      await montar(t, m, DestinoBici.seguridad);
      expect(find.text(MensajesBici.lineaFija), findsOneWidget);
      expect(find.text(TextosHabitosBici.soloTextos), findsOneWidget);
      expect(find.text(TextosBici.agregarContacto), findsNothing);
    });
  });

  group('B9 · Ajustes de la bicicleta', () {
    testWidgets('los valores se editan y se guardan en el perfil (RB8)',
        (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await montar(t, m, DestinoBici.ajustes);
      await t.tap(find.bySemanticsLabel('Agregar 15 minutos'));
      await t.pumpAndSettle();
      await t.tap(find.bySemanticsLabel('Agregar 15 minutos de margen'));
      await t.pumpAndSettle();
      await t.tap(find.bySemanticsLabel('Subir 5 por ciento'));
      await t.pumpAndSettle();
      await t.tap(find.bySemanticsLabel('Carga de piernas: Ligera'));
      await t.pumpAndSettle();
      final r = (await m.servicio.cargar()).perfil.reglas;
      expect(r.duracionPrevistaMin, 255);
      expect(r.margenRevisionMin, 105);
      expect(r.topeAumentoPct, 25);
      expect(r.cargaPiernas.id, 'ligera');
    });

    testWidgets('la meta del mes se cambia en el objetivo «Bicicleta»',
        (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await montar(t, m, DestinoBici.ajustes);
      await t.tap(find.bySemanticsLabel('Una salida más'));
      await t.pumpAndSettle();
      final o = (await m.registros.objetivos()).single;
      expect(o.metaValor, 4);
      expect(o.unidad, 'salidas del mes');
    });

    testWidgets('«Salgo con mi pareja» está apagado y sin efecto, con la nota '
        '«Pendiente de servidor» y lo que se compartiría', (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await montar(t, m, DestinoBici.ajustes);
      final sw = t.widget<SwitchListTile>(find.byKey(const ValueKey('bici-pareja')));
      expect(sw.value, isFalse);
      expect(sw.onChanged, isNull);
      expect(find.text(TextosHabitosBici.parejaPendiente), findsWidgets);
      expect(
        find.text('${TextosHabitosBici.parejaSeComparte}${TextosHabitosBici.parejaLista}.'),
        findsOneWidget,
      );
      expect(find.text(TextosHabitosBici.parejaNada), findsOneWidget);
      // Tocarlo no cambia nada.
      await t.tap(find.byKey(const ValueKey('bici-pareja')), warnIfMissed: false);
      await t.pumpAndSettle();
      expect(
        t.widget<SwitchListTile>(find.byKey(const ValueKey('bici-pareja'))).value,
        isFalse,
      );
    });

    testWidgets('las listas de música solo aceptan enlaces https de servicios de música', (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await montar(t, m, DestinoBici.ajustes);
      await t.enterText(find.byKey(const ValueKey('bici-lista-nombre')), 'Mi lista');
      await t.enterText(
        find.byKey(const ValueKey('bici-lista-enlace')),
        'http://musica.ejemplo.test/x',
      );
      await t.tap(find.byKey(const ValueKey('bici-lista-agregar')));
      await t.pumpAndSettle();
      expect(find.text(TextosHabitosBici.enlaceInvalido), findsWidgets);
      expect((await m.servicio.cargar()).listas, isEmpty);
      // B7-M5: un enlace https de otro sitio (un mapa, una ruta) no es una lista
      // de música: se dice sin culpa y no se guarda.
      await t.enterText(
        find.byKey(const ValueKey('bici-lista-enlace')),
        'https://www.google.com/maps/place/Parque/@19.4326,-99.1332,17z',
      );
      await t.tap(find.byKey(const ValueKey('bici-lista-agregar')));
      await t.pumpAndSettle();
      expect(find.text(TextosHabitosBici.listaSoloMusica), findsWidgets);
      expect((await m.servicio.cargar()).listas, isEmpty);
      await t.enterText(
        find.byKey(const ValueKey('bici-lista-enlace')),
        'https://open.spotify.com/playlist/abc',
      );
      await t.tap(find.byKey(const ValueKey('bici-lista-agregar')));
      await t.pumpAndSettle();
      expect((await m.servicio.cargar()).listas.single.nombre, 'Mi lista');
    });

    testWidgets('los enlaces de clima y mapa se guardan solo en este equipo y '
        'los que no son https se rechazan', (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await montar(t, m, DestinoBici.ajustes);
      await t.enterText(
        find.byKey(const ValueKey('bici-enlace-clima')),
        'https://clima.ejemplo.test/',
      );
      await t.enterText(
        find.byKey(const ValueKey('bici-enlace-mapa')),
        'javascript:alert(1)',
      );
      await t.tap(find.byKey(const ValueKey('bici-enlaces-guardar')));
      await t.pumpAndSettle();
      expect(find.text(TextosHabitosBici.enlaceInvalido), findsOneWidget);
      await t.enterText(find.byKey(const ValueKey('bici-enlace-mapa')), '');
      await t.tap(find.byKey(const ValueKey('bici-enlaces-guardar')));
      await t.pumpAndSettle();
      final l = await m.ubicacion.leer();
      expect(l.enlaces.clima, 'https://clima.ejemplo.test/');
      expect(l.enlaces.mapa, isNull);
    });

    testWidgets('el número de emergencias se edita', (t) async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await montar(t, m, DestinoBici.ajustes);
      await t.enterText(find.byKey(const ValueKey('bici-emergencias')), '112');
      await t.tap(find.byKey(const ValueKey('bici-emergencias-guardar')));
      await t.pumpAndSettle();
      expect((await m.servicio.planDe()).reglas.numeroEmergencias, '112');
    });
  });
}
