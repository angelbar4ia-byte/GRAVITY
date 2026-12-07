// B7 · Revisión de cierre de la bicicleta V1 (docs/revisiones/fase-8-bicicleta.md).
//
// El objetivo «Bicicleta» (4.11, CA-B-11) debe ser «meta mensual de salidas, SIN
// racha semanal»: «una semana sin salida no produce racha rota». El servicio lo
// crea como `meta` + `Frecuencia.total` en el área `salud`. Para el resto de
// Hábitos, `total` significa «programado TODOS los días» (`programadoEn` solo
// distingue `diasSemana`). Estas pruebas miden el efecto sobre la racha global y
// sobre la barra de Objetivos con los servicios REALES de Hábitos. (La lista de
// «Hoy» ya esconde este objetivo: `hoy.dart` lo excluye; la racha global no.)
//
// Las que demuestran un defecto llevan la etiqueta `hallazgo` (fallan hoy);
// `flutter test --exclude-tags hallazgo` las salta.
@Tags(['hallazgo'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/habitos/casos_uso/servicio_habitos.dart';
import 'package:gravity/modulos/habitos/casos_uso/servicio_progreso.dart';
import 'package:gravity/modulos/habitos/bicicleta/casos_uso/servicio_bicicleta.dart';
import 'package:gravity/modulos/habitos/datos/modelos.dart';
import 'package:habitos_dominio/habitos_dominio.dart';

import '../modulos/habitos/bicicleta/ayuda_bici_app.dart';

/// «Leer»: un hábito diario del área personal, cumplido cada día del 14/nov al
/// 6/dic de 2026.
Future<void> leerCadaDia(MundoBici m) async {
  final leer = ObjetivoHab(
    id: 'leer',
    titulo: 'Leer',
    area: 'personal',
    tipo: TipoObjetivo.construir,
    fechaInicio: DateTime.utc(2026, 11, 14),
    modificadoEn: DateTime.utc(2026, 11, 14),
  );
  await m.registros.guardarObjetivo(leer);
  for (var d = DateTime.utc(2026, 11, 14);
      !d.isAfter(DateTime.utc(2026, 12, 6));
      d = d.add(const Duration(days: 1))) {
    await m.registros.guardarRegistro(
      RegistroHab(
        id: idRegistro('leer', d),
        objetivoId: 'leer',
        fecha: d,
        estado: EstadoRegistro.hecho,
        modificadoEn: DateTime.utc(2026, 12, 6),
      ),
    );
  }
}

/// Las cuatro salidas de los sábados 14, 21 y 28 de noviembre y 5 de diciembre.
Future<void> cuatroSabados(MundoBici m) async {
  await m.listaParaSalir();
  for (final f in [
    DateTime(2026, 11, 14),
    DateTime(2026, 11, 21),
    DateTime(2026, 11, 28),
    DateTime(2026, 12, 5),
  ]) {
    m.ahoraActual = DateTime(f.year, f.month, f.day, 13);
    await m.servicio.guardarSalida(
      SalidaCaptura(fecha: f, inicioMin: 480, duracionMin: 240),
    );
  }
  m.ahoraActual = DateTime(2026, 12, 7, 10); // lunes
}

void main() {
  late MundoBici m;
  setUp(() => m = MundoBici(ahora: DateTime(2026, 11, 14, 13)));
  tearDown(() async => m.cerrar());

  test(
    'B7-A1 · la meta mensual de la bici no rompe la racha global de otro hábito '
    '(CA-B-11: «una semana sin salida no produce racha rota»)',
    () async {
      // Sin la bici: la racha de «Leer» (cumplido 23 días seguidos) es la que es.
      final solo = MundoBici(ahora: DateTime(2026, 12, 7, 10));
      addTearDown(solo.cerrar);
      await leerCadaDia(solo);
      final (sin, _) = await ServicioProgreso(
        solo.registros,
        solo.agenda,
        ahora: () => DateTime(2026, 12, 7, 10),
      ).constancia();

      // Con la bici: las mismas lecturas y cuatro salidas, una por sábado.
      await cuatroSabados(m);
      await leerCadaDia(m);
      final (con, _) = await ServicioProgreso(
        m.registros,
        m.agenda,
        ahora: () => DateTime(2026, 12, 7, 10),
      ).constancia();

      expect(sin.actual, greaterThan(15), reason: 'control: la racha existe');
      expect(
        con.actual,
        sin.actual,
        reason:
            'con el objetivo «Bicicleta» (área salud, programado todos los días) '
            'la racha global pasó de ${sin.actual} a ${con.actual}: seis de cada '
            'siete días el área salud queda «no cumplida»',
      );
    },
  );

  test(
    'B7-M1 · la barra del objetivo «Bicicleta» cuenta el mes, no toda la vida '
    '(«3 salidas del mes»; la tarjeta dice «esta semana»)',
    () async {
      await cuatroSabados(m); // 3 en noviembre, 1 en diciembre
      final servicio = ServicioHabitos(
        m.registros,
        ahora: () => DateTime(2026, 12, 7, 10),
      );
      final objetivos = [
        for (final o in await m.registros.objetivos())
          if (o.titulo == ObjetivoBici.titulo) o,
      ];
      expect(objetivos, hasLength(1));
      final avance = (await servicio.avances(objetivos))[objetivos.single.id]!;
      // En diciembre lleva 1 de 3: la barra debería marcar 1/3, no 100 %.
      expect(
        avance,
        closeTo(1 / 3, 0.01),
        reason: 'la barra suma las salidas de todos los meses ($avance)',
      );
    },
  );

  test(
    'B7-A2 · el mismo efecto con el objetivo «Entrenamiento» del gimnasio '
    '(n por semana, área salud): ya existía y la revisión G6 no lo vio',
    () async {
      final solo = MundoBici(ahora: DateTime(2026, 12, 7, 10));
      addTearDown(solo.cerrar);
      await leerCadaDia(solo);
      final (sin, _) = await ServicioProgreso(
        solo.registros,
        solo.agenda,
        ahora: () => DateTime(2026, 12, 7, 10),
      ).constancia();

      // Igual que `ServicioGimnasio`: título «Entrenamiento», área salud,
      // `Frecuencia.nPorSemana`, meta = sesiones por semana; tres sesiones por
      // semana (lunes, martes y miércoles), todas cumplidas.
      await leerCadaDia(m);
      await m.registros.guardarObjetivo(
        ObjetivoHab(
          id: 'entrenamiento',
          titulo: 'Entrenamiento',
          area: 'salud',
          tipo: TipoObjetivo.construir,
          fechaInicio: DateTime.utc(2026, 11, 14),
          unidad: 'sesiones',
          metaValor: 3,
          frecuencia: Frecuencia.nPorSemana,
          modificadoEn: DateTime.utc(2026, 11, 14),
        ),
      );
      for (var d = DateTime.utc(2026, 11, 16);
          !d.isAfter(DateTime.utc(2026, 12, 6));
          d = d.add(const Duration(days: 1))) {
        if (d.weekday > 3) continue;
        await m.registros.guardarRegistro(
          RegistroHab(
            id: idRegistro('entrenamiento', d),
            objetivoId: 'entrenamiento',
            fecha: d,
            estado: EstadoRegistro.hecho,
            modificadoEn: DateTime.utc(2026, 12, 6),
          ),
        );
      }
      final (con, _) = await ServicioProgreso(
        m.registros,
        m.agenda,
        ahora: () => DateTime(2026, 12, 7, 10),
      ).constancia();
      expect(
        con.actual,
        sin.actual,
        reason:
            'cumplir el plan de gimnasio (3 de 3 por semana) baja la racha '
            'global de ${sin.actual} a ${con.actual}',
      );
    },
  );
}
