// B7 · Revisión de cierre de la bicicleta V1: SIN SEÑAL (CA-B-24, riesgo G6-A1).
//
// La salida y el registro nunca deben lanzar sin red, y lo registrado debe
// quedar completo en la cola. Aquí la agenda y los registros de Hábitos se
// CORTAN a mitad de una semana real: el viernes hay señal (se pone la salida en
// la agenda) y el sábado, ya en la ruta, no. Se mira qué quedó en la cola.
//
// Las que demuestran un defecto llevan la etiqueta `hallazgo`.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/habitos/bicicleta/casos_uso/servicio_bicicleta.dart';
import 'package:gravity/modulos/habitos/datos/modelos.dart';
import 'package:gravity/modulos/habitos/datos/modelos_agenda.dart';
import 'package:gravity/modulos/habitos/datos/repositorio.dart';
import 'package:gravity/modulos/habitos/datos/repositorio_agenda.dart';
import 'package:gravity/nucleo/bici/ids_bici.dart';
import 'package:habitos_dominio/habitos_dominio.dart';

import '../modulos/habitos/bicicleta/ayuda_bici_app.dart';

/// Una agenda con señal hasta que se «corta» (lanza `SocketException`, que es
/// lo que lanza el cliente de Supabase sin conexión).
class AgendaConInterruptor extends RepositorioAgendaEnMemoria {
  bool caida = false;

  void _revisar() {
    if (caida) throw const SocketException('sin red');
  }

  @override
  Future<List<BloqueHab>> bloques() async {
    _revisar();
    return super.bloques();
  }

  @override
  Future<AjustesHab> ajustes() async {
    _revisar();
    return super.ajustes();
  }

  @override
  Future<void> guardarBloque(BloqueHab b) async {
    _revisar();
    return super.guardarBloque(b);
  }
}

class RegistrosConInterruptor extends RepositorioHabitosEnMemoria {
  bool caida = false;

  void _revisar() {
    if (caida) throw const SocketException('sin red');
  }

  @override
  Future<List<ObjetivoHab>> objetivos() async {
    _revisar();
    return super.objetivos();
  }

  @override
  Future<void> guardarObjetivo(ObjetivoHab o) async {
    _revisar();
    return super.guardarObjetivo(o);
  }

  @override
  Future<void> guardarRegistro(RegistroHab r) async {
    _revisar();
    return super.guardarRegistro(r);
  }
}

void main() {
  late AgendaConInterruptor agenda;
  late RegistrosConInterruptor registros;
  late MundoBici m;

  /// Viernes 27/nov con señal: la persona pone la salida en su agenda.
  Future<void> viernesConSenal() async {
    agenda = AgendaConInterruptor();
    registros = RegistrosConInterruptor();
    m = MundoBici(
      ahora: viernes27,
      agendaPropia: agenda,
      registrosPropios: registros,
    );
    await m.listaParaSalir();
    await m.diaTipo();
    final r = await m.servicio.ponerEnMiAgenda();
    expect(r.bloques, 2, reason: 'control: con señal se crean los dos bloques');
  }

  tearDown(() async => m.cerrar());

  test('sin señal, todo lo del sábado se puede hacer sin que nada lance', () async {
    await viernesConSenal();
    agenda.caida = true;
    registros.caida = true;
    m.ahoraActual = sabado28;
    final s = m.servicio;

    // Abrir la tarjeta, planear, empezar y terminar el cronómetro, registrar,
    // anotar lectura, marcar mantenimiento, deshacer.
    final hoy = await s.hoyBici();
    expect(hoy.plan.agendaSinLeer, isTrue, reason: 'avisa sin culpa que no leyó la agenda');
    await s.empezarCronometro();
    m.ahoraActual = sabado28.add(const Duration(hours: 4));
    await s.terminarCronometro();
    final r = await s.marcarSali();
    expect(r.enviarDespues, isTrue);
    final d = await s.cargar();
    await s.anotarLectura(d.activa!, 480000);
    await s.marcarMantenimiento(await s.cargar(), TareaMantenimiento.lubricarCadena);
    await s.deshacerSalida();
    await s.omitirSalida(MotivoOmision.clima);
    final salidas = await m.repo.salidas(persona);
    expect(salidas, hasLength(1), reason: 'la salida del día quedó en el equipo');
    expect(salidas.single.estado, 'omitida');
  });

  test('el id de la salida es el mismo en dos equipos y no cambia al repetir '
      '(v5 de persona + fecha + n)', () async {
    await viernesConSenal();
    m.ahoraActual = sabado28;
    final r1 = await m.servicio.marcarSali();
    final r2 = await m.servicio.marcarSali();
    expect(r1.salida.id, r2.salida.id);
    expect(r1.salida.id, IdsBici.salida(persona, DateTime(2026, 11, 28)));
    // Recalculado aparte (Python, uuid5 con el espacio de nombres de la bici).
    expect(r1.salida.id, '744df6c4-d5f7-56d5-b04a-f14630ccebf5');
    expect(
      IdsBici.salida(persona, DateTime(2026, 11, 28), n: 2),
      '7c437a8c-8431-5a8f-a29f-1cc304904168',
    );
    expect(
      IdsBici.mantenimiento(persona, 'b1', 'lubricar_cadena', DateTime(2026, 11, 28)),
      '4c6fafea-d75a-5174-a06d-3b20b8c5d918',
    );
    expect(idBloqueBici(persona, 'salida'), '2fb0fc19-6ff6-5844-b559-9d2888e52547');
    expect(idObjetivoBicicleta(persona), '4473c246-fc66-5ff8-b779-90c791fcd4bf');
    final otro = MundoBici(ahora: sabado28);
    addTearDown(otro.cerrar);
    await otro.listaParaSalir();
    final r3 = await otro.servicio.marcarSali();
    expect(r3.salida.id, r1.salida.id,
        reason: 'dos equipos de la misma persona convergen en la misma fila');
    expect(await m.repo.salidas(persona), hasLength(1));
  });

  test(
    'B7-M3 · «Salí» sin señal también deja en la cola la marca del bloque de '
    'la agenda (si no, Hoy de Hábitos lo sigue mostrando pendiente)',
    () async {
      await viernesConSenal();
      agenda.caida = true;
      registros.caida = true;
      m.ahoraActual = sabado28.add(const Duration(hours: 5));
      await m.servicio.marcarSali();
      final cola = await m.cola.registros();
      final registrosEnCola = [
        for (final x in cola)
          if (x.tipo == 'habitos.registro')
            (jsonDecode(x.carga) as Map).cast<String, Object?>(),
      ];
      final idBloque = idBloqueBici(persona, 'salida');
      expect(
        registrosEnCola.where((c) => c['bloque_id'] == idBloque),
        isNotEmpty,
        reason:
            'solo quedó en la cola el registro del objetivo; el del bloque '
            '«$idBloque» no se escribió porque, sin señal, el bloque no se '
            'pudo leer y se perdió su id (que es calculable)',
      );
      final salida = (await m.repo.salidas(persona)).single;
      expect(
        salida.bloqueId,
        idBloque,
        reason: 'la salida subió sin bloque_id aunque el bloque existe',
      );
    },
    tags: 'hallazgo',
  );

  test('lo que no lanza deja el objetivo y el registro del día en la cola, sin '
      'ubicación', () async {
    await viernesConSenal();
    agenda.caida = true;
    registros.caida = true;
    m.ahoraActual = sabado28.add(const Duration(hours: 5));
    final r = await m.servicio.marcarSali();
    expect(r.enviarDespues, isTrue);
    final tipos = [for (final x in await m.cola.registros()) x.tipo];
    expect(tipos, contains('habitos.bici_salida'));
    expect(tipos, contains('habitos.objetivo'));
    expect(tipos.where((t) => t == 'habitos.registro'), isNotEmpty);
  });
}
