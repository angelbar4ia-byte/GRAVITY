// Ids de Hábitos por persona (migración 20261155, hallazgo G6-M1, 2.ª parte): los
// ids de `hab_revisiones` (v5 de la semana) y de `hab_marcas_biblia` (v5 del tipo
// y la referencia) NO llevaban a la persona: dos personas del mismo hogar
// generaban el MISMO id. Ahora lo llevan. Esta prueba fija:
//
// - el id nuevo incluye a la persona y es estable (el mismo hecho, el mismo id);
// - el id de antes se sigue calculando (`idHeredadoDe`) para migrar lo que ya
//   estaba guardado: las marcas viejas no se duplican ni se pierden;
// - la revisión no necesita migración local (converge por `persona_id,semana`).
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/habitos/casos_uso/servicio_diario.dart';
import 'package:gravity/modulos/habitos/casos_uso/servicio_lectura.dart';
import 'package:gravity/modulos/habitos/casos_uso/servicio_progreso.dart';
import 'package:gravity/modulos/habitos/datos/documentos_sensibles.dart';
import 'package:gravity/modulos/habitos/datos/modelos_agenda.dart';
import 'package:gravity/modulos/habitos/datos/repositorio.dart';
import 'package:gravity/modulos/habitos/datos/repositorio_agenda.dart';
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/seguridad/almacen_seguro.dart';
import 'package:gravity/nucleo/sensibles/llaves_habitos.dart';
import 'package:gravity/nucleo/sensibles/sobres.dart';
import 'package:gravity/nucleo/sensibles/subida_diferida.dart';
import 'package:habitos_dominio/habitos_dominio.dart' show coloresSubrayado;
import 'package:uuid/uuid.dart';

const _ns = '6b1f8e0a-4c3d-5e2f-9a7b-1d2c3e4f5a6b';
const ana = 'uid-ana';
const beto = 'uid-beto';

void main() {
  final ahora = DateTime.utc(2026, 11, 28, 9);

  group('marcas de la Biblia', () {
    late RepositorioAgendaEnMemoria repo;

    ServicioMarcas de(String persona) =>
        ServicioMarcas(repo, ahora: () => ahora, persona: persona);

    setUp(() => repo = RepositorioAgendaEnMemoria());

    test('el id lleva a la persona y es estable', () {
      final a = de(ana).idDe('subrayado', '43:3:16');
      expect(a, const Uuid().v5(_ns, 'marca|$ana|subrayado|43:3:16'));
      expect(a, de(ana).idDe('subrayado', '43:3:16'));
      // Dos personas, dos ids (antes eran el mismo).
      expect(a, isNot(de(beto).idDe('subrayado', '43:3:16')));
      // Otro tipo o versículo, otro id.
      expect(a, isNot(de(ana).idDe('marcador', '43:3:16')));
      expect(a, isNot(de(ana).idDe('subrayado', '43:3:17')));
    });

    test('el id de antes sigue calculable (para migrar) y era el mismo para '
        'todos', () {
      expect(
        ServicioMarcas.idHeredadoDe('subrayado', '43:3:16'),
        const Uuid().v5(_ns, 'marca|subrayado|43:3:16'),
      );
      expect(
        ServicioMarcas.idHeredadoDe('subrayado', '43:3:16'),
        isNot(de(ana).idDe('subrayado', '43:3:16')),
      );
    });

    MarcaBiblia vieja(String tipo, String ref, {String? color}) => MarcaBiblia(
      id: ServicioMarcas.idHeredadoDe(tipo, ref),
      tipo: tipo,
      referencia: ref,
      color: color,
      modificadoEn: DateTime.utc(2026, 11, 1),
    );

    test('migración: volver a subrayar una marca con el id de antes la '
        'reemplaza, sin duplicar', () async {
      await repo.guardarMarca(vieja('subrayado', '43:3:16', color: 'amarillo'));
      // Se sigue leyendo mientras tanto.
      expect(await de(ana).delCapitulo(43, 3), hasLength(1));
      final nueva = await de(ana).subrayar(43, 3, 16, 'morado');
      final l = await de(ana).delCapitulo(43, 3);
      expect(l, hasLength(1));
      expect(l.single.id, nueva.id);
      expect(l.single.id, isNot(ServicioMarcas.idHeredadoDe('subrayado', '43:3:16')));
      expect(l.single.color, 'morado');
    });

    test('migración: quitar el subrayado quita también el de antes', () async {
      await repo.guardarMarca(vieja('subrayado', '43:3:16', color: 'verde'));
      await de(ana).quitarSubrayado(43, 3, 16);
      expect(await de(ana).delCapitulo(43, 3), isEmpty);
    });

    test('migración: el marcador de antes cuenta como puesto y se quita', () async {
      await repo.guardarMarca(vieja('marcador', '43:3:16'));
      expect(await de(ana).alternarMarcador(43, 3, 16), isFalse);
      expect(await de(ana).delCapitulo(43, 3), isEmpty);
      // Y al volver a ponerlo, queda con el id nuevo, una sola vez.
      expect(await de(ana).alternarMarcador(43, 3, 16), isTrue);
      final l = await de(ana).delCapitulo(43, 3);
      expect(l, hasLength(1));
      expect(l.single.id, de(ana).idDe('marcador', '43:3:16'));
    });

    test('sin datos de antes todo sigue igual: color nuevo no duplica', () async {
      for (final c in coloresSubrayado) {
        await de(ana).subrayar(43, 3, 16, c);
      }
      final l = await de(ana).delCapitulo(43, 3);
      expect(l, hasLength(1));
      expect(l.single.color, coloresSubrayado.last);
    });

    test('una marca de OTRO versículo con id viejo no se toca', () async {
      await repo.guardarMarca(vieja('subrayado', '43:3:17', color: 'rojo'));
      await de(ana).subrayar(43, 3, 16, 'azul');
      expect(await de(ana).delCapitulo(43, 3), hasLength(2));
    });
  });

  group('revisión semanal', () {
    late RepositorioAgendaEnMemoria agenda;
    late RepositorioHabitosEnMemoria habitos;
    late AlmacenSeguroEnMemoria almacen;
    late DocumentosSensibles docs;

    setUp(() {
      agenda = RepositorioAgendaEnMemoria();
      habitos = RepositorioHabitosEnMemoria();
      almacen = AlmacenSeguroEnMemoria();
      docs = DocumentosSensibles(
        llaves: LlavesHabitos(almacen),
        sobres: AlmacenDeSobres(almacen),
        modos: ModosLocales(almacen),
        persona: ana,
        ahora: () => ahora,
      );
    });

    ServicioRevision de(String persona) => ServicioRevision(
      agenda,
      ServicioProgreso(habitos, agenda, ahora: () => ahora),
      ServicioDiario(docs, ahora: () => ahora),
      ahora: () => ahora,
      persona: persona,
    );

    test('el id de la revisión lleva a la persona y es estable', () async {
      final a = await de(ana).omitir();
      // El lunes de esa semana (28/nov/2026 es sábado: lunes 23).
      expect(
        a.id,
        const Uuid().v5(_ns, 'revision|$ana|2026-11-23'),
      );
      final otra = await de(beto).omitir();
      expect(otra.id, const Uuid().v5(_ns, 'revision|$beto|2026-11-23'));
      expect(otra.id, isNot(a.id));
      // El de antes (sin persona) ya no es el que se usa.
      expect(a.id, isNot(const Uuid().v5(_ns, 'revision|2026-11-23')));
    });

    test('guardar dos veces la misma semana no cambia el id (idempotente)',
        () async {
      final a = await de(ana).omitir();
      final b = await de(ana).completar();
      expect(b.id, a.id);
    });

    test('no hace falta migración local: la base local de la app no guarda '
        'revisiones ni marcas (van directo al servidor)', () async {
      final base = BaseLocal.enMemoria();
      addTearDown(base.close);
      final nombres = [
        for (final f in await base
            .customSelect(
              "select name from sqlite_master where type = 'table'",
            )
            .get())
          f.read<String>('name'),
      ];
      expect(nombres.where((n) => n.contains('revision')), isEmpty);
      expect(nombres.where((n) => n.contains('marca')), isEmpty);
      expect(nombres.where((n) => n.contains('biblia')), isEmpty);
    });
  });
}
