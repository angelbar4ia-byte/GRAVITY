// Correcciones de la revisión B7 de la bicicleta (7/dic/2026) que se prueban
// aquí y no en `test/revision_calidad/`: borrar el rastro de la bici en la
// agenda de Hábitos (B7-M6), «Salí» y «Deshacer» sin señal con el bloque
// marcado (B7-M3), las listas de música solo de servicios permitidos (B7-M5),
// la tarea de seguridad sin «Al día» a secas (B7-B5) y quién cuenta para la
// racha diaria global (B7-A1, B7-A2). Todo en memoria y con datos inventados.
import 'dart:convert';
import 'dart:io' show SocketException;

import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/diseno/diseno.dart' as ui show EstadoTarea;
import 'package:gravity/modulos/habitos/bicicleta/casos_uso/servicio_bicicleta.dart';
import 'package:gravity/modulos/habitos/bicicleta/pantallas/vistas_bici.dart';
import 'package:gravity/modulos/habitos/casos_uso/objetivos_propios.dart';
import 'package:gravity/modulos/habitos/datos/modelos.dart';
import 'package:gravity/modulos/habitos/datos/modelos_agenda.dart';
import 'package:gravity/modulos/habitos/datos/repositorio.dart';
import 'package:gravity/modulos/habitos/datos/repositorio_agenda.dart';
import 'package:gravity/nucleo/bici/validacion_bici.dart' show FilaBiciInvalida;
import 'package:gravity/nucleo/cola/contrato_rastro_bici.dart';
import 'package:habitos_dominio/habitos_dominio.dart';

import 'ayuda_bici_app.dart';

/// Una agenda con interruptor: lanza lo que lanza el cliente sin conexión.
class _Agenda extends RepositorioAgendaEnMemoria {
  bool caida = false;
  void _r() {
    if (caida) throw const SocketException('sin red');
  }

  @override
  Future<List<BloqueHab>> bloques() async {
    _r();
    return super.bloques();
  }

  @override
  Future<AjustesHab> ajustes() async {
    _r();
    return super.ajustes();
  }

  @override
  Future<void> guardarBloque(BloqueHab b) async {
    _r();
    return super.guardarBloque(b);
  }

  @override
  Future<void> borrarBloque(String id) async {
    _r();
    return super.borrarBloque(id);
  }
}

/// Registros de Hábitos con interruptor.
class _Registros extends RepositorioHabitosEnMemoria {
  bool caida = false;
  void _r() {
    if (caida) throw const SocketException('sin red');
  }

  @override
  Future<List<ObjetivoHab>> objetivos() async {
    _r();
    return super.objetivos();
  }

  @override
  Future<void> guardarObjetivo(ObjetivoHab o) async {
    _r();
    return super.guardarObjetivo(o);
  }

  @override
  Future<void> guardarRegistro(RegistroHab r) async {
    _r();
    return super.guardarRegistro(r);
  }

  @override
  Future<void> borrarObjetivo(String id) async {
    _r();
    return super.borrarObjetivo(id);
  }

  @override
  Future<void> borrarRegistrosDeBloque(String bloqueId) async {
    _r();
    return super.borrarRegistrosDeBloque(bloqueId);
  }
}

/// Lo del gimnasio que **no** se debe tocar al borrar la bicicleta.
Future<void> sembrarGimnasio(MundoBici m) async {
  await m.registros.guardarObjetivo(
    ObjetivoHab(
      id: 'obj-gim',
      titulo: 'Entrenamiento',
      area: 'salud',
      tipo: TipoObjetivo.construir,
      fechaInicio: DateTime.utc(2026, 11, 1),
      unidad: 'sesiones',
      metaValor: 3,
      frecuencia: Frecuencia.nPorSemana,
      modificadoEn: DateTime.utc(2026, 11, 1),
    ),
  );
  await m.agenda.guardarBloque(
    BloqueHab(
      id: 'blq-gim',
      titulo: 'Fuerza A',
      area: 'salud',
      tipo: 'a',
      inicioMin: 19 * 60 + 15,
      duracionMin: 60,
      dias: 1,
      desde: DateTime.utc(2026, 11, 1),
      objetivoId: 'obj-gim',
      modificadoEn: DateTime.utc(2026, 11, 1),
    ),
  );
  await m.registros.guardarRegistro(
    RegistroHab(
      id: idRegistro('obj-gim', DateTime.utc(2026, 11, 23)),
      objetivoId: 'obj-gim',
      bloqueId: 'blq-gim',
      fecha: DateTime.utc(2026, 11, 23),
      estado: EstadoRegistro.hecho,
      modificadoEn: DateTime.utc(2026, 11, 23),
    ),
  );
}

Future<MundoBici> mundoConSalida() async {
  final m = MundoBici(ahora: viernes27);
  await m.listaParaSalir();
  await m.diaTipo();
  expect((await m.servicio.ponerEnMiAgenda()).bloques, 2);
  await sembrarGimnasio(m);
  m.ahoraActual = sabado28.add(const Duration(hours: 5));
  await m.servicio.marcarSali();
  return m;
}

void main() {
  late MundoBici m;
  tearDown(() async => m.cerrar());

  group('B7-M6 · borrar el rastro de la bici en la agenda de Hábitos', () {
    final bloques = [
      idBloqueBici(persona, 'salida'),
      idBloqueBici(persona, 'preparar'),
    ];
    final objetivo = idObjetivoBicicleta(persona);

    test('con señal se van el objetivo, sus registros y los dos bloques; el '
        'gimnasio se queda', () async {
      m = await mundoConSalida();
      expect(
        (await m.registros.objetivos()).map((o) => o.id),
        containsAll([objetivo, 'obj-gim']),
        reason: 'control: antes de borrar están los dos objetivos',
      );
      expect((await m.agenda.bloques()).map((b) => b.id), containsAll(bloques));

      await m.servicio.borrarRastroEnAgenda();

      expect((await m.registros.objetivos()).map((o) => o.id), ['obj-gim']);
      expect(
        (await m.agenda.bloques()).map((b) => b.id).toSet(),
        {'trabajo', 'blq-gim'},
        reason: 'solo se van la salida y la preparación de la bici',
      );
      final regs = await m.registros.registros(
        DateTime.utc(2026, 1, 1),
        DateTime.utc(2026, 12, 31),
      );
      expect(
        regs.map((r) => r.objetivoId),
        everyElement('obj-gim'),
        reason: 'ni un registro de la bici (objetivo o bloque) queda',
      );
      expect(regs, hasLength(1), reason: 'el registro del gimnasio sigue');
    });

    test('lo que este equipo recordaba de la agenda se olvida', () async {
      m = await mundoConSalida();
      expect(await m.local.bloqueSalidaEnAgenda(), isTrue);
      await m.servicio.borrarRastroEnAgenda();
      expect(await m.local.bloqueSalidaEnAgenda(), isFalse);
      expect(await m.local.horaSalidaMin(), isNull);
    });

    test('repetirlo no hace nada más ni lanza (idempotente)', () async {
      m = await mundoConSalida();
      await m.servicio.borrarRastroEnAgenda();
      await m.servicio.borrarRastroEnAgenda();
      expect((await m.registros.objetivos()).map((o) => o.id), ['obj-gim']);
    });

    test('con la bici sin usar tampoco falla', () async {
      m = MundoBici(ahora: sabado28);
      await m.servicio.borrarRastroEnAgenda();
      expect(await m.registros.objetivos(), isEmpty);
    });

    test('sin señal no lanza: el borrado queda en la cola, por id, y lo que '
        'esperaba subir se descarta', () async {
      final agenda = _Agenda();
      final registros = _Registros();
      m = MundoBici(
        ahora: sabado28.add(const Duration(hours: 5)),
        agendaPropia: agenda,
        registrosPropios: registros,
      );
      await m.listaParaSalir();
      // Sin señal «Salí» deja en la cola el objetivo y los registros.
      agenda.caida = true;
      registros.caida = true;
      await m.servicio.marcarSali();
      var tipos = [for (final x in await m.cola.registros()) x.tipo];
      expect(tipos, contains('habitos.objetivo'));
      expect(tipos, contains('habitos.registro'));

      await m.servicio.borrarRastroEnAgenda();

      final cola = await m.cola.registros();
      tipos = [for (final x in cola) x.tipo];
      expect(tipos, isNot(contains('habitos.objetivo')));
      expect(tipos, isNot(contains('habitos.registro')));
      final borrados = {
        for (final x in cola)
          if (TipoColaRastroBici.todos.contains(x.tipo))
            '${x.tipo}|${(jsonDecode(x.carga) as Map)['id']}',
      };
      expect(borrados, {
        '${TipoColaRastroBici.objetivoBorrar}|$objetivo',
        for (final b in bloques) '${TipoColaRastroBici.bloqueBorrar}|$b',
      });
      // La salida y lo demás de la bici (las `hab_bici_*`) lo borra la
      // plataforma, no este método.
      expect(tipos, contains('habitos.bici_salida'));
    });
  });

  group('B7-M3 · sin señal, «Salí» y «Deshacer» marcan el bloque de la agenda',
      () {
    test('deshacer sin señal también deja en la cola el bloque en pendiente',
        () async {
      final agenda = _Agenda();
      final registros = _Registros();
      m = MundoBici(
        ahora: viernes27,
        agendaPropia: agenda,
        registrosPropios: registros,
      );
      await m.listaParaSalir();
      await m.diaTipo();
      await m.servicio.ponerEnMiAgenda();
      agenda.caida = true;
      registros.caida = true;
      m.ahoraActual = sabado28.add(const Duration(hours: 5));
      await m.servicio.marcarSali();
      await m.servicio.deshacerSalida();
      final enCola = [
        for (final x in await m.cola.registros())
          if (x.tipo == 'habitos.registro')
            (jsonDecode(x.carga) as Map).cast<String, Object?>(),
      ].where((c) => c['bloque_id'] == idBloqueBici(persona, 'salida'));
      expect(enCola, isNotEmpty);
      expect(
        enCola.last['estado'],
        'pendiente',
        reason: 'lo último que quedó para el bloque es «pendiente»',
      );
    });

    test('con la agenda leída y sin bloque (la persona lo quitó) no se inventa '
        'un bloque', () async {
      m = MundoBici(ahora: sabado28);
      await m.listaParaSalir();
      final r = await m.servicio.marcarSali();
      expect(r.salida.bloqueId, isNull);
      final regs = [
        for (final x in await m.cola.registros())
          if (x.tipo == 'habitos.registro') x,
      ];
      expect(regs, isEmpty, reason: 'sin señal no hizo falta: se escribió directo');
    });
  });

  group('B7-M5 · listas de música solo de servicios permitidos', () {
    // La bici ya no crea listas (11/dic/2026); la regla vive en el repositorio
    // (misma del servidor) y en el módulo Música (`servicio_musica_test`).
    setUp(() => m = MundoBici(ahora: sabado28));

    test('un enlace de un mapa o de una ruta no se guarda como lista', () async {
      await m.listaParaSalir();
      for (final e in [
        'https://www.strava.com/routes/3456789012',
        'https://maps.app.goo.gl/AbCdEf12345',
        'https://ejemplo.mx/mi-ruta.gpx',
      ]) {
        await expectLater(
          m.sembrarLista(nombre: 'Lista', enlace: e),
          throwsA(isA<FilaBiciInvalida>().having((x) => x.campo, 'campo', 'enlace')),
          reason: e,
        );
      }
      expect((await m.servicio.cargar()).listas, isEmpty);
    });

    test('los de Spotify, YouTube Music y Amazon Music sí', () async {
      await m.listaParaSalir();
      for (final e in [
        'https://open.spotify.com/playlist/abc',
        'https://music.youtube.com/playlist?list=PLabc',
        'https://music.amazon.com.mx/playlists/B012345678',
      ]) {
        await m.sembrarLista(nombre: 'Lista', enlace: e);
      }
      expect((await m.servicio.cargar()).listas, hasLength(3));
    });
  });

  group('B7-B5 · frenos y llantas nunca dicen «Al día» a secas', () {
    test('la tarea de seguridad al día lleva «Revísalo antes de salir»; las '
        'demás no', () {
      const bici = Bicicleta(id: 'b1', nombre: 'Mi bici');
      final estados = [
        for (final t in TareaMantenimiento.catalogo)
          TareaEstado(
            tarea: t,
            estado: EstadoTarea.alDia,
            kmFaltanM: 100000,
            semanasFaltan: 3,
          ),
      ];
      final vistas = tareasVista(bici, estados, const []);
      for (final v in vistas) {
        final esFrenos = v.id == TareaMantenimiento.revisarFrenosLlantas.id;
        expect(
          v.estado,
          esFrenos ? ui.EstadoTarea.revisalo : ui.EstadoTarea.alDia,
          reason: v.id,
        );
        expect(
          v.anuncio,
          esFrenos
              ? contains(MensajesBici.revisalo)
              : isNot(contains('Revísalo')),
          reason: v.id,
        );
        expect(MensajesBici.revisalo, ui.EstadoTarea.revisalo.anuncio);
      }
    });
    test('«Toca» y «Sin registro» no cambian, ni en frenos y llantas', () {
      for (final e in [EstadoTarea.toca, EstadoTarea.sinRegistro]) {
        expect(
          estadoTareaVista(e, esDeSeguridad: true),
          estadoTareaVista(e),
          reason: '$e',
        );
      }
      expect(estadoTareaVista(EstadoTarea.toca), ui.EstadoTarea.toca);
      expect(
        estadoTareaVista(EstadoTarea.sinRegistro),
        ui.EstadoTarea.sinRegistro,
      );
      expect(estadoTareaVista(EstadoTarea.desactivada), isNull);
      expect(
        estadoTareaVista(EstadoTarea.alDia, esDeSeguridad: true),
        ui.EstadoTarea.revisalo,
      );
      expect(estadoTareaVista(EstadoTarea.alDia), ui.EstadoTarea.alDia);
    });
    test('solo frenos y llantas es de seguridad', () {
      expect(
        [for (final t in TareaMantenimiento.values) if (t.esDeSeguridad) t],
        [TareaMantenimiento.revisarFrenosLlantas],
      );
    });
  });

  group('B7-A1/A2 · quién cuenta para la racha diaria global', () {
    ObjetivoHab o(String titulo, Frecuencia f, {TipoObjetivo? tipo, String area = 'salud'}) =>
        ObjetivoHab(
          id: titulo,
          titulo: titulo,
          area: area,
          tipo: tipo ?? TipoObjetivo.construir,
          fechaInicio: DateTime.utc(2026, 11, 1),
          frecuencia: f,
          modificadoEn: DateTime.utc(2026, 11, 1),
        );

    test('«Bicicleta» (meta mensual) y «Entrenamiento» no cuentan; el resto sí', () {
      expect(cuentaParaRachaDiaria(o('Bicicleta', Frecuencia.total, tipo: TipoObjetivo.meta)), isFalse);
      expect(cuentaParaRachaDiaria(o('Entrenamiento', Frecuencia.nPorSemana)), isFalse);
      expect(cuentaParaRachaDiaria(o('Leer', Frecuencia.diaria, area: 'personal')), isTrue);
      expect(cuentaParaRachaDiaria(o('Caminar', Frecuencia.nPorSemana)), isTrue,
          reason: 'solo el objetivo del gimnasio, no cualquiera de N por semana');
      expect(cuentaParaRachaDiaria(o('Bicicleta', Frecuencia.diaria)), isTrue,
          reason: 'un hábito diario de la persona que se llama igual sí cuenta');
    });
  });
}

