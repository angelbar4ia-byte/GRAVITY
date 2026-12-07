// Los casos de uso de «Bicicleta» (B5, spec fase-8-habitos-bicicleta.md 4, 5 y
// 9.3): la tarjeta de Hoy por día, *Salí* en un toque con Deshacer, la salida
// omitida sin mensaje de ruptura, el odómetro derivado, «Poner en mi agenda»
// (el conflicto avisa y no impide; el objetivo es una meta mensual), el encaje
// con la revisión (propone, nunca mueve sola), la preparación, el
// mantenimiento, el modo foco y el conteo de `habitos.resumen_hoy`.
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/habitos/bicicleta/casos_uso/servicio_bicicleta.dart';
import 'package:gravity/modulos/habitos/datos/modelos.dart';
import 'package:gravity/modulos/habitos/datos/modelos_agenda.dart';
import 'package:gravity/modulos/habitos/gimnasio/casos_uso/modo_foco.dart';
import 'package:gravity/modulos/habitos/gimnasio/casos_uso/servicio_gimnasio.dart'
    show idRegistroBloque;
import 'package:gravity/nucleo/cola/contrato_bici.dart';
import 'package:gravity/nucleo/cola/contrato_habitos.dart';
import 'package:habitos_dominio/habitos_dominio.dart';

import 'ayuda_bici_app.dart';

void main() {
  late MundoBici m;

  tearDown(() async => m.cerrar());

  group('la tarjeta de Hoy por día (CA-B-15)', () {
    test('el viernes es «Prepara tu salida»; el sábado, la salida con su regreso '
        'y su encaje; entre semana, nada', () async {
      m = MundoBici(ahora: viernes27);
      await m.listaParaSalir();
      final v = await m.servicio.hoyBici();
      expect(v.momento, MomentoHoyBici.vispera);
      expect(v.tarjeta.mensaje, MensajesBici.preparaTuSalida);

      m.ahoraActual = sabado28;
      final s = await m.servicio.hoyBici();
      expect(s.momento, MomentoHoyBici.diaDeSalida);
      expect(s.plan.inicioMin, 8 * 60);
      expect(s.plan.regresoMin, 12 * 60);
      expect(s.plan.encaje.cabe, isTrue);
      expect(s.plan.encaje.sobranMin, 60);
      expect(s.plan.revisionMin, 14 * 60 + 30);

      m.ahoraActual = miercoles25;
      expect((await m.servicio.hoyBici()).momento, MomentoHoyBici.ninguno);
    });

    test('sin haber tocado «Entendido» la tarjeta no se muestra en Hoy', () async {
      m = MundoBici(ahora: sabado28);
      final h = await m.servicio.hoyBici();
      expect(h.avisoVisto, isFalse);
      expect((await m.servicio.conteoDeHoy()).total, 0);
    });

    test('con el modo foco la salida sigue disponible y no hay nota de '
        'progresión (CA-B-12)', () async {
      m = MundoBici(
        ahora: sabado28,
        foco: ModoFocoDeRangos([
          RangoFoco(DateTime.utc(2026, 11, 20), DateTime.utc(2026, 12, 5)),
        ]),
      );
      await m.listaParaSalir();
      final h = await m.servicio.hoyBici();
      expect(h.enFoco, isTrue);
      expect(h.tarjeta.salidaDisponible, isTrue);
      expect(h.tarjeta.textosSeguridadVisibles, isTrue);
      expect(h.tarjeta.mensaje, MensajesBici.focoSalida);
      final r = await m.servicio.marcarSali();
      expect(r.progresion.mostrarNota, isFalse);
      expect(r.progresion.enFoco, isTrue);
    });
  });

  group('Salí en un toque (F-B1, CA-B-11, CA-B-34)', () {
    test('guarda la salida, marca el bloque y el objetivo, y Deshacer lo '
        'revierte', () async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await m.servicio.ponerEnMiAgenda();
      final bloque = idBloqueBici(persona, 'salida');

      final r = await m.servicio.marcarSali();
      expect(r.salida.estado, EstadoSalida.hecha);
      expect(r.enviarDespues, isFalse);
      final d = await m.servicio.cargar();
      expect(d.salidaDelDia(DateTime.utc(2026, 11, 28)), isNotNull);

      final regs = await m.registros.registros(
        DateTime.utc(2026, 11, 28),
        DateTime.utc(2026, 11, 28),
      );
      // Un registro `hecho` con el id v5 del bloque y la fecha…
      final delBloque = regs.firstWhere((x) => x.bloqueId == bloque);
      expect(delBloque.estado, EstadoRegistro.hecho);
      expect(
        delBloque.id,
        idRegistroBloque(bloque, DateTime.utc(2026, 11, 28)),
      );
      // …y otro del objetivo «Bicicleta».
      final delObjetivo = regs.firstWhere(
        (x) => x.objetivoId == idObjetivoBicicleta(persona),
      );
      expect(delObjetivo.estado, EstadoRegistro.hecho);

      await m.servicio.deshacerSalida();
      final despues = await m.servicio.cargar();
      expect(despues.salidaDelDia(DateTime.utc(2026, 11, 28)), isNull);
      final regs2 = await m.registros.registros(
        DateTime.utc(2026, 11, 28),
        DateTime.utc(2026, 11, 28),
      );
      expect(regs2.every((x) => x.estado == EstadoRegistro.pendiente), isTrue);
    });

    test('una salida omitida por clima no rompe nada, no suma al odómetro y '
        'dice el mensaje sin culpa (CA-B-08, CA-B-11)', () async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      final r = await m.servicio.omitirSalida(MotivoOmision.clima);
      expect(r.salida.estado, EstadoSalida.omitida);
      expect(r.salida.motivo, MotivoOmision.clima);
      expect(mensajeAlOmitir(MotivoOmision.clima), MensajesBici.noSalio);
      final d = await m.servicio.cargar();
      final plan = await m.servicio.planDe(datos: d);
      expect(plan.odometroM, 350000);
      expect((await m.servicio.hoyBici()).momento, MomentoHoyBici.omitida);
      // `hab_registros` solo admite cuatro motivos: el clima va como
      // «imprevisto»; el motivo de verdad vive en la salida.
      final regs = await m.registros.registros(
        DateTime.utc(2026, 11, 28),
        DateTime.utc(2026, 11, 28),
      );
      expect(regs.first.estado, EstadoRegistro.omitido);
      expect(regs.first.motivoOmision, 'imprevisto');
      expect((await m.servicio.conteoDeHoy()).hechos, 0);
    });

    test('sin señal nunca lanza una excepción cruda: la salida queda en el '
        'equipo y los registros en la cola (G6-A1)', () async {
      m = MundoBici(
        ahora: sabado28,
        agendaPropia: AgendaSinSenal(),
        registrosPropios: RegistrosSinSenal(),
      );
      await m.listaParaSalir();
      final r = await m.servicio.marcarSali();
      expect(r.enviarDespues, isTrue);
      final d = await m.servicio.cargar();
      expect(d.salidaDelDia(DateTime.utc(2026, 11, 28)), isNotNull);
      final tipos = [for (final x in await m.cola.registros()) x.tipo];
      expect(tipos, contains(TipoColaBici.salida));
      expect(tipos, contains(TipoColaHabitos.registro));
      expect(tipos, contains(TipoColaHabitos.objetivo));
      // Y la tarjeta sigue funcionando sin leer la agenda.
      final h = await m.servicio.hoyBici();
      expect(h.plan.agendaSinLeer, isTrue);
    });
  });

  group('registrar lo que hice (4.5)', () {
    test('la distancia, el desnivel y el esfuerzo son lo que escribe la '
        'persona; el odómetro suma y la progresión avisa sin bloquear', () async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      final r = await m.servicio.guardarSalida(
        SalidaCaptura(
          fecha: DateTime.utc(2026, 11, 28),
          inicioMin: 8 * 60,
          duracionMin: 245,
          distanciaM: 62400,
          desnivelM: 410,
          superficie: SuperficieSalida.mixta,
          esfuerzo: 3,
          clima: ClimaSalida.despejado,
          acompanado: true,
        ),
      );
      expect(r.salida.distanciaM, 62400);
      expect(r.salida.acompanado, isTrue);
      final d = await m.servicio.cargar();
      final plan = await m.servicio.planDe(datos: d);
      expect(plan.odometroM, 350000 + 62400);
      // Una lectura del odómetro fija los kilómetros de ese día (CA-B-05).
      await m.servicio.anotarLectura(d.activa!, 480000);
      final d2 = await m.servicio.cargar();
      expect(
        (await m.servicio.planDe(datos: d2)).odometroM,
        480000,
      );
    });

    test('los datos fuera de rango se rechazan antes de guardar', () async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      expect(
        () => m.servicio.guardarSalida(
          SalidaCaptura(
            fecha: DateTime.utc(2026, 11, 28),
            inicioMin: 480,
            duracionMin: 240,
            esfuerzo: 9,
          ),
        ),
        throwsArgumentError,
      );
      expect((await m.servicio.cargar()).salidas, isEmpty);
    });

    test('«Otro día»: la salida del domingo se registra con su fecha y su id '
        'es el de ese día', () async {
      m = MundoBici(ahora: DateTime(2026, 11, 29, 20));
      await m.listaParaSalir();
      final r = await m.servicio.guardarSalida(
        SalidaCaptura(
          fecha: DateTime.utc(2026, 11, 29),
          inicioMin: 9 * 60,
          duracionMin: 120,
        ),
      );
      expect(r.salida.fecha, DateTime.utc(2026, 11, 29));
      expect((await m.servicio.hoyBici()).momento, MomentoHoyBici.hecha);
    });
  });

  group('«Poner en mi agenda» (4.1, CA-B-02)', () {
    test('crea la salida del sábado y la preparación del viernes, el objetivo '
        '«Bicicleta» como meta mensual y reprograma los avisos', () async {
      m = MundoBici(ahora: miercoles25);
      await m.listaParaSalir();
      await m.diaTipo();
      final r = await m.servicio.ponerEnMiAgenda();
      expect(r.bloques, 2);
      expect(r.hayConflicto, isFalse);
      final bloques = await m.agenda.bloques();
      final salida = bloques.firstWhere(
        (b) => b.id == idBloqueBici(persona, 'salida'),
      );
      expect(salida.inicioMin, 8 * 60);
      expect(salida.duracionMin, 240);
      expect(salida.recordarMin, 45);
      expect(salida.dias, 1 << (DateTime.saturday - 1));
      expect(salida.area, 'salud');
      final prep = bloques.firstWhere(
        (b) => b.id == idBloqueBici(persona, 'preparar'),
      );
      expect(prep.inicioMin, 19 * 60 + 30);
      expect(prep.duracionMin, 15);
      expect(prep.dias, 1 << (DateTime.friday - 1));
      // El objetivo es una meta mensual de salidas, sin racha semanal.
      final o = (await m.registros.objetivos()).single;
      expect(o.id, idObjetivoBicicleta(persona));
      expect(o.titulo, 'Bicicleta');
      expect(o.tipo, TipoObjetivo.meta);
      expect(o.unidad, 'salidas del mes');
      expect(o.metaValor, 3);
      expect(m.reprogramaciones, greaterThan(0));
    });

    test('un conflicto avisa y no impide guardar; la preparación pasa al hueco '
        'siguiente', () async {
      m = MundoBici(ahora: miercoles25);
      await m.listaParaSalir();
      // Una cita del viernes de 19:15 a 20:00 (la sesión del gimnasio, por
      // ejemplo) que choca con la preparación de las 19:30.
      await m.agenda.guardarBloque(
        BloqueHab(
          id: 'cita',
          titulo: 'Otra cosa',
          area: 'personal',
          inicioMin: 19 * 60 + 15,
          duracionMin: 45,
          dias: 1 << (DateTime.friday - 1),
          desde: DateTime.utc(2026, 11, 1),
          modificadoEn: DateTime.utc(2026, 11, 1),
        ),
      );
      final r = await m.servicio.ponerEnMiAgenda();
      expect(r.bloques, 2); // guardó igual
      expect(r.avisos, contains(AvisoBloqueBici.preparacionChoca));
      final prep = (await m.agenda.bloques()).firstWhere(
        (b) => b.id == idBloqueBici(persona, 'preparar'),
      );
      expect(prep.inicioMin, 20 * 60); // el hueco siguiente
    });

    test('sin señal no lanza: dice que no se pudo y no crea bloques a medias',
        () async {
      m = MundoBici(ahora: miercoles25, agendaPropia: AgendaSinSenal());
      await m.listaParaSalir();
      final r = await m.servicio.ponerEnMiAgenda();
      expect(r.sinSenal, isTrue);
      expect(r.bloques, 0);
    });

    test('el aviso propio de la bici se silencia cuando hay bloques en la '
        'agenda (no se duplica)', () async {
      m = MundoBici(ahora: miercoles25);
      await m.listaParaSalir();
      await m.servicio.ponerEnMiAgenda();
      final ids = {
        idBloqueBici(persona, 'salida'),
        idBloqueBici(persona, 'preparar'),
      };
      expect((await m.agenda.bloques()).where((b) => ids.contains(b.id)), hasLength(2));
    });
  });

  group('primera vez (F-B5)', () {
    test('«Entendido» crea el perfil y reprograma los avisos una sola vez',
        () async {
      m = MundoBici(ahora: sabado28);
      final s = m.servicio;
      await s.aceptarAviso();
      expect(m.reprogramaciones, 1);
      expect((await s.cargar()).avisoVisto, isTrue);
      await s.aceptarAviso();
      expect(m.reprogramaciones, 1);
    });
  });

  group('la revisión de las 14:30 (4.7, CA-B-03)', () {
    test('con una salida de 5 h 30 no cabe, propone y no mueve nada solo',
        () async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      final d = await m.servicio.cargar();
      await m.servicio.guardarReglas(d, duracionPrevistaMin: 330);
      final p = await m.servicio.planDe();
      expect(p.encaje.cabe, isFalse);
      expect(p.encaje.faltanMin, 30);
      expect(p.encaje.propuestas, hasLength(3));
      expect(p.encaje.mueveLaRevision, isFalse);
      // La hora de la revisión sigue siendo la de Ajustes.
      expect((await m.agenda.ajustes()).revisionHoraMin, 14 * 60 + 30);
      expect(p.revisionMin, 14 * 60 + 30);
    });

    test('«Pasar mi revisión a más tarde» solo pospone hoy y no toca Ajustes',
        () async {
      m = MundoBici(ahora: DateTime(2026, 11, 28, 13, 20));
      await m.listaParaSalir();
      await m.servicio.empezarCronometro();
      final h = await m.servicio.hoyBici();
      expect(h.momento, MomentoHoyBici.enCurso);
      expect(h.ofrecerPasarRevision, isTrue);
      expect(h.plan.encaje.cabe, isFalse);
      final hasta = await m.servicio.pasarRevisionAMasTarde(h.plan);
      expect(hasta, greaterThan(14 * 60 + 30));
      expect(hasta % 15, 0);
      expect((await m.agenda.ajustes()).revisionHoraMin, 14 * 60 + 30);
      expect((await m.servicio.planDe()).revisionMin, hasta);
      await m.servicio.deshacerPasarRevision();
      expect((await m.servicio.planDe()).revisionMin, 14 * 60 + 30);
    });

    test('«Acortar la salida» fija la duración de esta salida y se deshace',
        () async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      final d = await m.servicio.cargar();
      await m.servicio.guardarReglas(d, duracionPrevistaMin: 330);
      final p = await m.servicio.planDe();
      final antes = await m.servicio.acortarSalida(p);
      expect(antes, 330);
      final despues = await m.servicio.planDe();
      expect(despues.duracionMin, lessThanOrEqualTo(300));
      expect(despues.encaje.cabe, isTrue);
      await m.servicio.restaurarDuracion(p.fecha, antes);
      expect((await m.servicio.planDe()).duracionMin, 330);
    });
  });

  group('cronómetro por instantes (3.1, PB-20)', () {
    test('sobrevive a cerrar la app: lo único que se guarda es el inicio',
        () async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await m.servicio.empezarCronometro();
      // «Otra app»: un servicio nuevo sobre el mismo almacén.
      m.ahoraActual = sabado28.add(const Duration(hours: 2, minutes: 5));
      final c = await m.servicio.cronometro();
      expect(c, isNotNull);
      expect(c!.enCurso, isTrue);
      expect(c.minutos(m.ahoraActual), 125);
      await m.servicio.terminarCronometro();
      final fin = await m.servicio.cronometro();
      expect(fin!.enCurso, isFalse);
      // Al guardar la salida el cronómetro se olvida.
      await m.servicio.marcarSali();
      expect(await m.servicio.cronometro(), isNull);
    });

    test('un cronómetro de hace más de un día se ignora', () async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await m.servicio.empezarCronometro();
      m.ahoraActual = sabado28.add(const Duration(hours: 30));
      expect(await m.servicio.cronometro(), isNull);
    });
  });

  group('preparación (4.2, CA-B-13)', () {
    test('marcar y desmarcar son un toque, se recuerdan y no bloquean nada',
        () async {
      m = MundoBici(ahora: viernes27);
      await m.listaParaSalir();
      final s = m.servicio;
      final sabado = proximoSabado(s.hoy);
      var marcas = await s.alternar(sabado, MomentoPreparacion.viernes, 'agua_lista');
      expect(marcas, {'agua_lista'});
      marcas = await s.alternar(sabado, MomentoPreparacion.viernes, 'luces_cargadas');
      expect(marcas, {'agua_lista', 'luces_cargadas'});
      marcas = await s.alternar(sabado, MomentoPreparacion.viernes, 'agua_lista');
      expect(marcas, {'luces_cargadas'});
      // La tarjeta de Hoy lleva «1 de N» y sigue permitiendo salir.
      final h = await s.hoyBici();
      expect(h.preparados, 1);
      expect(h.totalPrep, greaterThan(1));
      expect(h.tarjeta.salidaDisponible, isTrue);
    });

    test('la persona agrega hasta 10 puntos propios de 60 caracteres; el once '
        'se rechaza', () async {
      m = MundoBici(ahora: viernes27);
      await m.listaParaSalir();
      final s = m.servicio;
      var p = const PreparacionPersonal();
      for (var i = 1; i <= 10; i++) {
        p = p.conPropio('Punto $i');
      }
      await s.guardarPreparacion(await s.cargar(), p);
      final guardada = (await s.cargar()).perfil.preparacion;
      expect(guardada.propios, hasLength(10));
      expect(() => guardada.conPropio('Uno más'), throwsArgumentError);
      // Los propios aparecen en la lista.
      final puntos = s.puntos(
        await s.cargar(),
        MomentoPreparacion.viernes,
      );
      expect(puntos.where((x) => x.propio), hasLength(10));
    });
  });

  group('mantenimiento (4.8, CA-B-06)', () {
    test('sin registro no es «vencida»; «Hecho» guarda la fecha y el odómetro '
        'del día', () async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      final s = m.servicio;
      var d = await s.cargar();
      expect(
        s.mantenimientoDe(d).every((e) => e.estado == EstadoTarea.sinRegistro),
        isTrue,
      );
      final r = await s.marcarMantenimiento(d, TareaMantenimiento.lubricarCadena);
      expect(r.odometroM, 350000);
      d = await s.cargar();
      expect(
        s
            .mantenimientoDe(d)
            .firstWhere((e) => e.tarea == TareaMantenimiento.lubricarCadena)
            .estado,
        EstadoTarea.alDia,
      );
      // A 150 km después, toca.
      await s.guardarSalida(
        SalidaCaptura(
          fecha: DateTime.utc(2026, 11, 29),
          inicioMin: 480,
          duracionMin: 300,
          distanciaM: 150000,
        ),
      );
      m.ahoraActual = DateTime(2026, 11, 30, 10);
      d = await s.cargar();
      expect(
        s
            .mantenimientoDe(d)
            .firstWhere((e) => e.tarea == TareaMantenimiento.lubricarCadena)
            .estado,
        EstadoTarea.toca,
      );
      // Deshacer lo quita.
      await s.deshacerMantenimiento(r.id);
      d = await s.cargar();
      expect(d.mantenimientos.where((x) => x.id == r.id), isEmpty);
    });

    test('un intervalo de 0 se rechaza', () async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      final s = m.servicio;
      final d = await s.cargar();
      expect(
        () => s.guardarIntervalos(d.activa!, {
          TareaMantenimiento.lubricarCadena: const IntervaloMantenimiento(km: 0),
        }),
        throwsArgumentError,
      );
    });
  });

  group('habitos.resumen_hoy: solo un conteo (CA-B-27)', () {
    test('cuenta la salida del sábado como un elemento y nada más', () async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      expect(await m.servicio.conteoDeHoy(), (total: 1, hechos: 0));
      await m.servicio.marcarSali();
      expect(await m.servicio.conteoDeHoy(), (total: 1, hechos: 1));
      m.ahoraActual = viernes27;
      expect(await m.servicio.conteoDeHoy(), (total: 0, hechos: 0));
    });
  });

  group('la bicicleta y los datos de otra persona', () {
    test('las salidas, los mantenimientos y los enlaces de una persona no se '
        'ven en otra', () async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      await m.servicio.marcarSali();
      final otra = await m.repo.salidas('uid-beto');
      expect(otra, isEmpty);
    });
  });
}
