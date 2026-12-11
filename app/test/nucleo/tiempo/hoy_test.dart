// «Hoy» único de la app: fecha local, cambio a medianoche, semana en lunes.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/diseno/proveedores.dart'
    show Reloj, horaActualProvider, relojProvider;
import 'package:gravity/nucleo/tiempo/hoy.dart';

class _RelojManual implements Reloj {
  _RelojManual(this.momento);
  DateTime momento;

  @override
  DateTime ahora() => momento;
}

void main() {
  test('hoy es la fecha local sin hora', () {
    final c = ProviderContainer(
      overrides: [
        relojProvider.overrideWithValue(_RelojManual(DateTime(2026, 12, 11, 23, 59, 30))),
      ],
    );
    addTearDown(c.dispose);
    expect(c.read(hoyProvider), DateTime(2026, 12, 11));
    expect(c.read(hoyProvider).hour, 0);
  });

  test('cambia de día a la medianoche y solo entonces avisa', () async {
    final reloj = _RelojManual(DateTime(2026, 12, 11, 23, 59, 30));
    final c = ProviderContainer(
      overrides: [relojProvider.overrideWithValue(reloj)],
    );
    addTearDown(c.dispose);
    final vistos = <DateTime>[];
    c.listen(hoyProvider, (_, nuevo) => vistos.add(nuevo));
    expect(c.read(hoyProvider), DateTime(2026, 12, 11));
    // Un minuto antes de medianoche, el mismo día: no avisa.
    reloj.momento = DateTime(2026, 12, 11, 23, 59, 45);
    // ignore: invalid_use_of_protected_member
    c.read(horaActualProvider.notifier).state = reloj.momento;
    await Future<void>.delayed(Duration.zero);
    expect(vistos, isEmpty);
    // Pasa la medianoche.
    reloj.momento = DateTime(2026, 12, 12, 0, 0, 1);
    // ignore: invalid_use_of_protected_member
    c.read(horaActualProvider.notifier).state = reloj.momento;
    await Future<void>.delayed(Duration.zero);
    expect(vistos, [DateTime(2026, 12, 12)]);
    expect(c.read(hoyProvider), DateTime(2026, 12, 12));
  });

  test('el domingo pertenece a la semana que empezó el lunes anterior', () {
    // 2026-12-13 es domingo.
    expect(DateTime(2026, 12, 13).weekday, DateTime.sunday);
    expect(lunesDeLaSemana(DateTime(2026, 12, 13)), DateTime(2026, 12, 7));
    // El lunes es su propio inicio y el lunes siguiente abre otra semana.
    expect(lunesDeLaSemana(DateTime(2026, 12, 7)), DateTime(2026, 12, 7));
    expect(lunesDeLaSemana(DateTime(2026, 12, 14)), DateTime(2026, 12, 14));
    // Cruza de mes y de año sin restar horas (cambio de horario inocuo).
    expect(lunesDeLaSemana(DateTime(2027, 1, 1)), DateTime(2026, 12, 28));
    expect(lunesDeLaSemana(DateTime(2026, 11, 1)), DateTime(2026, 10, 26));
  });

  test('lunesDeHoyProvider sigue a hoy', () {
    final c = ProviderContainer(
      overrides: [
        relojProvider.overrideWithValue(_RelojManual(DateTime(2026, 12, 13, 22))),
      ],
    );
    addTearDown(c.dispose);
    expect(c.read(lunesDeHoyProvider), DateTime(2026, 12, 7));
  });
}
