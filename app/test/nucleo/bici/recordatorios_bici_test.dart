// CA-B-31: los avisos locales de la bicicleta («Prepara tu bici para mañana» el
// viernes en la noche y «Hora de tu salida en bici» el sábado) tienen títulos
// genéricos de 40 caracteres o menos, sin dígitos ni nombres ni lugares, cuerpo
// vacío; se programan con la infraestructura de los recordatorios de Hábitos
// (solo teléfono y tablet personal); los bloques usan el título que ya existe y
// no se duplican. (El aviso de las 7:15 con la app cerrada en el A52 es manual.)
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/nucleo/avisos/aviso.dart';
import 'package:gravity/nucleo/avisos/catalogo_avisos.dart';
import 'package:gravity/nucleo/avisos/notificador.dart';
import 'package:gravity/nucleo/avisos/recordatorios_habitos.dart';
import 'package:gravity/nucleo/avisos/repositorio_avisos.dart';
import 'package:gravity/nucleo/avisos/servicio_avisos.dart';
import 'package:gravity/nucleo/avisos/servicio_recordatorios_habitos.dart';
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/bici/recordatorios_bici.dart';
import 'package:gravity/nucleo/bici/repositorio_bici.dart';
import 'package:gravity/nucleo/seguridad/almacen_seguro.dart';
import 'package:habitos_dominio/habitos_dominio.dart'
    show PerfilBici, ReglasBicicleta, TextoAvisoBici;

import 'ayuda_bici.dart' as ej;

class _Fija implements FuenteDeRecordatoriosHabitos {
  _Fija(this.lista);
  final List<RecordatorioHabito> lista;
  @override
  Future<List<RecordatorioHabito>> proximos({
    required DateTime desde,
    required int dias,
  }) async => lista;
}

class _Rota implements FuenteDeRecordatoriosHabitos {
  @override
  Future<List<RecordatorioHabito>> proximos({
    required DateTime desde,
    required int dias,
  }) async => throw StateError('falla');
}

void main() {
  // Miércoles 25 de noviembre de 2026, 12:00.
  final ahora = DateTime(2026, 11, 25, 12);

  group('títulos genéricos del catálogo', () {
    test('los dos tipos nuevos están en el catálogo con el texto del dominio',
        () {
      expect(
        titulosDeHabitos[TipoRecordatorioHabito.biciPrepara],
        'Prepara tu bici para mañana',
      );
      expect(
        titulosDeHabitos[TipoRecordatorioHabito.biciSalida],
        'Hora de tu salida en bici',
      );
      expect(TipoRecordatorioHabito.biciPrepara, 'hab_bici_prepara');
      expect(TipoRecordatorioHabito.biciSalida, 'hab_bici_salida');
      expect(TipoRecordatorioHabito.todos, contains('hab_bici_prepara'));
      expect(TipoRecordatorioHabito.todos, contains('hab_bici_salida'));
      expect(titulosDeHabitos.keys.toSet(), TipoRecordatorioHabito.todos);
      expect(TextoAvisoBici.respaldo.keys.toSet(), {
        'hab_bici_prepara',
        'hab_bici_salida',
      });
    });

    test('≤ 40 caracteres, sin dígitos, sin nombres ni lugares; discretos', () {
      for (final t in [
        TipoRecordatorioHabito.biciPrepara,
        TipoRecordatorioHabito.biciSalida,
      ]) {
        final titulo = titulosDeHabitos[t]!;
        expect(titulo.length, lessThanOrEqualTo(40), reason: t);
        expect(RegExp(r'\d').hasMatch(titulo), isFalse, reason: t);
        expect(textoDeAvisoEsDiscreto(titulo), isTrue, reason: t);
        expect(titulo, isNot(contains('!')));
        for (final raiz in ['ruta', 'km', 'contacto', 'domicilio', 'casa']) {
          expect(titulo.toLowerCase(), isNot(contains(raiz)), reason: t);
        }
      }
    });

    test('la notificación no lleva cuerpo, datos ni nombre de la ruta', () {
      for (final tipo in [
        TipoRecordatorioHabito.biciPrepara,
        TipoRecordatorioHabito.biciSalida,
      ]) {
        final r = RecordatorioHabito(
          tipo: tipo,
          objetoId: 'bici',
          cuando: ahora.add(const Duration(days: 2)),
          // Aunque alguien intentara colar un nombre, sale el del catálogo...
        );
        final n = notificacionDeRecordatorio(r, const PreferenciasAvisos());
        expect(n.titulo, titulosDeHabitos[tipo]);
        expect(n.canal, CanalAviso.habitosRecordatorios);
        // Solo se pospone: marcar desde la pantalla bloqueada no tiene qué
        // escribir.
        expect(n.acciones, [AccionDeNotificacion.posponer10]);
        // La carga es la clave: sin datos.
        expect(n.carga, startsWith('hab:$tipo:bici:2026-11-27'));
        expect(n.carga, isNot(contains('ruta')));
        expect(n.carga, isNot(contains('km')));
      }
    });

    test('esCargaDeAvisoBici reconoce solo los dos tipos', () {
      expect(esCargaDeAvisoBici('hab:hab_bici_salida:bici:2026-11-28:1'), isTrue);
      expect(esCargaDeAvisoBici('hab:hab_bici_prepara:bici:2026-11-27:1'), isTrue);
      expect(esCargaDeAvisoBici('hab:hab_bloque:x:2026-11-28:1'), isFalse);
      expect(esCargaDeAvisoBici('hab:hab_descanso:sesion:0:1'), isFalse);
      expect(esCargaDeAvisoBici(null), isFalse);
    });

    test('los bloques de la agenda siguen usando el título que ya existe', () {
      expect(
        titulosDeHabitos[TipoRecordatorioHabito.bloque],
        'Tu siguiente actividad empieza pronto',
      );
    });
  });

  group('qué se programa', () {
    test('viernes en la noche y sábado antes de la salida', () {
      final r = recordatoriosDeBici(desde: ahora, dias: 7);
      expect(r, hasLength(2));
      expect(r[0].tipo, TipoRecordatorioHabito.biciPrepara);
      expect(r[0].cuando, DateTime(2026, 11, 27, 19, 30));
      expect(r[1].tipo, TipoRecordatorioHabito.biciSalida);
      // 8:00 menos 45 minutos: el aviso de ~7:15 del diseño.
      expect(r[1].cuando, DateTime(2026, 11, 28, 7, 15));
      for (final x in r) {
        expect(x.sensible, isFalse);
        expect(x.nombreEnAviso, isNull);
      }
    });

    test('lo que ya pasó no se programa', () {
      final r = recordatoriosDeBici(
        desde: DateTime(2026, 11, 27, 20),
        dias: 7,
      );
      expect(r.map((x) => x.tipo), [TipoRecordatorioHabito.biciSalida]);
      expect(
        recordatoriosDeBici(desde: DateTime(2026, 11, 28, 8), dias: 1),
        isEmpty,
      );
    });

    test('las horas son datos editables (ReglasBicicleta), no del código', () {
      final r = recordatoriosDeBici(
        desde: ahora,
        dias: 7,
        reglas: const ReglasBicicleta().copiaCon(
          salidaInicioMin: 9 * 60,
          salidaRecordarMin: 30,
        ),
      );
      expect(r.last.cuando, DateTime(2026, 11, 28, 8, 30));
    });

    test('con 14 días salen dos fines de semana', () {
      expect(recordatoriosDeBici(desde: ahora, dias: 14), hasLength(4));
    });

    test('modo foco: el aviso de la salida sigue (4.10); la preparación se '
        'silencia', () {
      final c = recordatoriosDeBici(desde: ahora, dias: 7);
      final r = recordatoriosAProgramar(
        candidatos: c,
        preferencias: const PreferenciasAvisos(),
        ahora: ahora,
        modoFoco: true,
      );
      expect(r.map((x) => x.tipo), [TipoRecordatorioHabito.biciSalida]);
    });

    test('un tipo silenciado en Ajustes no se programa', () {
      final c = recordatoriosDeBici(desde: ahora, dias: 7);
      final r = recordatoriosAProgramar(
        candidatos: c,
        preferencias: const PreferenciasAvisos(
          tiposSilenciados: {TipoRecordatorioHabito.biciPrepara},
        ),
        ahora: ahora,
      );
      expect(r.map((x) => x.tipo), [TipoRecordatorioHabito.biciSalida]);
    });
  });

  group('la fuente (desde la copia local)', () {
    late BaseLocal base;
    late RepositorioBici repo;

    setUp(() {
      base = BaseLocal.enMemoria();
      repo = RepositorioBici(base, reloj: () => ahora);
    });
    tearDown(() => base.close());

    test('sin perfil (nunca entró a Bicicleta): nada', () async {
      final f = FuenteDeRecordatoriosBici(() => repo, persona: () => ej.persona);
      expect(await f.proximos(desde: ahora, dias: 7), isEmpty);
    });

    test('con perfil: usa las reglas guardadas de esa persona', () async {
      await repo.guardarPerfil(
        ej.persona,
        PerfilBici(
          reglas: const ReglasBicicleta(),
        ),
      );
      final f = FuenteDeRecordatoriosBici(() => repo, persona: () => ej.persona);
      expect(await f.proximos(desde: ahora, dias: 7), hasLength(2));
      // Otra persona del equipo, sin perfil: nada.
      final g = FuenteDeRecordatoriosBici(
        () => repo,
        persona: () => ej.otraPersona,
      );
      expect(await g.proximos(desde: ahora, dias: 7), isEmpty);
    });

    test('sin persona en pantalla: nada', () async {
      await repo.guardarPerfil(ej.persona, const PerfilBici());
      final f = FuenteDeRecordatoriosBici(() => repo, persona: () => null);
      expect(await f.proximos(desde: ahora, dias: 7), isEmpty);
    });

    test('si la salida ya es un bloque de la agenda, no se duplica', () async {
      await repo.guardarPerfil(ej.persona, const PerfilBici());
      final f = FuenteDeRecordatoriosBici(
        () => repo,
        persona: () => ej.persona,
        hayBloquesDeBici: () async => true,
      );
      expect(await f.proximos(desde: ahora, dias: 7), isEmpty);
    });

    test('la combinada suma las fuentes y una que falla no tumba a las demás',
        () async {
      final bloque = RecordatorioHabito(
        tipo: TipoRecordatorioHabito.bloque,
        objetoId: 'b1',
        cuando: ahora.add(const Duration(hours: 3)),
      );
      final c = FuenteCombinadaDeRecordatorios([
        _Fija([bloque]),
        _Rota(),
        _Fija(recordatoriosDeBici(desde: ahora, dias: 7)),
      ]);
      final r = await c.proximos(desde: ahora, dias: 7);
      expect(r.map((x) => x.tipo), [
        TipoRecordatorioHabito.bloque,
        TipoRecordatorioHabito.biciPrepara,
        TipoRecordatorioHabito.biciSalida,
      ]);
    });
  });

  group('con el servicio de recordatorios de Hábitos', () {
    late NotificadorEnMemoria nota;
    var contexto = const ContextoAvisos(
      tipo: TipoEquipoAvisos.telefono,
      personaId: 'ana',
      usaHabitos: true,
    );

    ServicioRecordatoriosHabitos servicio() => ServicioRecordatoriosHabitos(
      notificador: nota,
      fuente: _Fija(recordatoriosDeBici(desde: ahora, dias: 7)),
      almacen: AlmacenSeguroEnMemoria(),
      contexto: () => contexto,
      preferencias: () async => const PreferenciasAvisos(),
      ahoraLocal: () => ahora,
    );

    setUp(() {
      nota = NotificadorEnMemoria();
      contexto = const ContextoAvisos(
        tipo: TipoEquipoAvisos.telefono,
        personaId: 'ana',
        usaHabitos: true,
      );
    });

    test('el teléfono programa los dos, con su título genérico', () async {
      await servicio().reprogramar();
      final titulos = nota.programadas.values
          .map((p) => p.notificacion.titulo)
          .toSet();
      expect(titulos, {
        'Prepara tu bici para mañana',
        'Hora de tu salida en bici',
      });
      for (final p in nota.programadas.values) {
        expect(p.notificacion.acciones, [AccionDeNotificacion.posponer10]);
      }
    });

    test('la tablet personal sí; la laptop y la tablet pública (nunca) no',
        () async {
      for (final (tipo, espera) in [
        (TipoEquipoAvisos.tabletPersonal, 2),
        (TipoEquipoAvisos.laptop, 0),
        (TipoEquipoAvisos.tabletPublica, 0),
      ]) {
        nota = NotificadorEnMemoria();
        contexto = ContextoAvisos(
          tipo: tipo,
          personaId: 'ana',
          usaHabitos: true,
        );
        await servicio().reprogramar();
        expect(nota.programadas, hasLength(espera), reason: tipo.name);
      }
    });

    test('la cuenta maestra y quien no usa Hábitos no reciben avisos de la '
        'bicicleta', () async {
      for (final c in const [
        ContextoAvisos(
          tipo: TipoEquipoAvisos.telefono,
          personaId: 'ana',
          usaHabitos: true,
          esMaestra: true,
        ),
        ContextoAvisos(tipo: TipoEquipoAvisos.telefono, personaId: 'ana'),
      ]) {
        nota = NotificadorEnMemoria();
        contexto = c;
        await servicio().reprogramar();
        expect(nota.programadas, isEmpty);
      }
    });
  });
}
