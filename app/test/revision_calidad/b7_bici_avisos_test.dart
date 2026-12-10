// B7 · Revisión de cierre de la bicicleta V1: los avisos locales (CA-B-31,
// 4.1 y 4.12): `hab_bici_prepara` el viernes y `hab_bici_salida` el sábado.
//
// Con la salida en la agenda los avisan los bloques; SIN ella (la persona aún
// no tocó «Poner en mi agenda») avisa el respaldo propio de la bici. Aquí se
// comprueba que el respaldo avisa a la hora que la persona eligió, no a la de
// fábrica.
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/nucleo/avisos/recordatorios_habitos.dart';
import 'package:gravity/nucleo/bici/recordatorios_bici.dart';

import '../modulos/habitos/bicicleta/ayuda_bici_app.dart';

void main() {
  late MundoBici m;
  tearDown(() async => m.cerrar());

  Future<List<RecordatorioHabito>> proximos() => FuenteDeRecordatoriosBici(
    () => m.repo,
    persona: () => persona,
    horaSalidaMin: () => m.local.horaSalidaMin(),
  ).proximos(desde: DateTime(2026, 11, 25, 12), dias: 6);

  test('control: con los valores de fábrica avisa el viernes 19:30 y el sábado 7:15', () async {
    m = MundoBici(ahora: miercoles25);
    await m.listaParaSalir();
    final r = await proximos();
    expect(r.map((x) => (x.tipo, x.cuando)), [
      (TipoRecordatorioHabito.biciPrepara, DateTime(2026, 11, 27, 19, 30)),
      (TipoRecordatorioHabito.biciSalida, DateTime(2026, 11, 28, 7, 15)),
    ]);
  });

  test('sin perfil (nunca entró a Bicicleta) no hay avisos', () async {
    m = MundoBici(ahora: miercoles25);
    expect(await proximos(), isEmpty);
  });

  test(
    'B7-M7 · si la persona cambia la hora de la salida (sin agenda), el aviso '
    'del sábado sale a la nueva hora menos 45 min, no a las 7:15',
    () async {
      m = MundoBici(ahora: miercoles25);
      await m.listaParaSalir();
      await m.servicio.cambiarHoraSalida(6 * 60); // sale a las 6:00
      expect((await m.servicio.planDe()).inicioMin, 6 * 60,
          reason: 'control: la pantalla sí usa las 6:00');
      final sab = (await proximos())
          .firstWhere((x) => x.tipo == TipoRecordatorioHabito.biciSalida);
      expect(
        sab.cuando,
        DateTime(2026, 11, 28, 5, 15),
        reason: 'el aviso sigue en ${sab.cuando}: avisa DESPUÉS de la hora de salida',
      );
    },
  );

  test(
    'B7-M7b · cambiar la hora de la salida sin agenda tampoco reprograma los avisos',
    () async {
      m = MundoBici(ahora: miercoles25);
      await m.listaParaSalir();
      await m.servicio.cambiarHoraSalida(6 * 60);
      expect(m.reprogramaciones, greaterThan(0));
    },
  );
}
