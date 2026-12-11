// Conversión propuesta de una reserva existente en sobre (una por una, con
// confirmación; el dominio solo propone).
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

import 'ayuda_presupuesto_seccion.dart';

Compromiso reserva({
  Frecuencia f = Frecuencia.anual,
  int monto = 156000,
  CalendarioConfig? cal,
  String? categoria,
  String nombre = 'Reserva: placas y predial',
}) => Compromiso(
  id: 'r',
  libroId: libroCasa,
  nombre: nombre,
  tipo: TipoCompromiso.reserva,
  cuentaGastoId: 'g-vivienda',
  categoriaId: categoria,
  monto: monto,
  frecuencia: f,
  calendario: cal,
  protegida: true,
  prioridad: Prioridad.necesario,
);

void main() {
  final hoy = Fecha(2026, 12, 12);

  test('la reserva anual del diseño: faltan solo el vencimiento', () {
    final c = proponerConversion(reserva(), hoy: hoy);
    expect(c.montoEstimado, 156000);
    expect(c.cicloMeses, 12);
    expect(c.aportacionSemanalActual, 3000); // \$30.00
    expect(c.apartadoAnual, 156000);
    expect(c.faltan, [DatoFaltante.vencimiento]);
    expect(c.listaParaConfirmar, isFalse);
  });

  test('no ejecuta nada: la reserva y el plan quedan igual', () {
    final r = reserva();
    final c = proponerConversion(r, hoy: hoy);
    expect(c.reserva, same(r));
    expect(r.activo, isTrue);
    expect(r.hasta, isNull);
  });

  test('con la fecha que dice la persona arma el gasto previsible', () {
    final c = proponerConversion(reserva(), hoy: hoy);
    final g = c.gastoPropuesto('g-nuevo', vencimiento: Fecha(2027, 3, 29));
    expect(g.nombre, 'Reserva: placas y predial');
    expect(g.montoEstimado, 156000);
    expect(g.cicloMeses, 12);
    expect(g.protegida, isTrue);
    expect(g.prioridad, Prioridad.necesario);
    expect(g.cuentaGastoId, 'g-vivienda');
    expect(g.sobranteA, DestinoDelSobrante.siguienteCiclo);
    expect(g.regla, ReglaDiaInhabil.siguienteDiaHabil);
  });

  test('sin los datos que faltan no inventa nada', () {
    final c = proponerConversion(reserva(), hoy: hoy);
    expect(() => c.gastoPropuesto('x'), throwsStateError);
  });

  test('una reserva semanal no dice cuánto ni cada cuándo', () {
    final c = proponerConversion(
      reserva(f: Frecuencia.semanal, monto: 3000),
      hoy: hoy,
    );
    expect(c.montoEstimado, isNull);
    expect(c.cicloMeses, isNull);
    expect(c.faltan, [
      DatoFaltante.monto,
      DatoFaltante.ciclo,
      DatoFaltante.vencimiento,
    ]);
    expect(c.aportacionSemanalActual, 3000);
    expect(c.apartadoAnual, 156000, reason: 'pista, no dato');
    final g = c.gastoPropuesto(
      'x',
      monto: 156000,
      ciclo: 12,
      vencimiento: Fecha(2027, 6, 1),
    );
    expect(g.montoEstimado, 156000);
  });

  test('con calendario «cada N meses» el próximo vencimiento sale solo', () {
    final c = proponerConversion(
      reserva(
        f: Frecuencia.semestral,
        monto: 90000,
        cal: CalendarioConfig.cadaMeses(Fecha(2026, 3, 27), 6),
      ),
      hoy: hoy,
    );
    expect(c.primerVencimiento, Fecha(2027, 3, 27));
    expect(c.cicloMeses, 6);
    expect(c.listaParaConfirmar, isTrue);
    final g = c.gastoPropuesto('x');
    expect(g.primerVencimiento, Fecha(2027, 3, 27));
    expect(g.vencimientoDelCiclo(2), Fecha(2027, 9, 27));
  });

  test('una fija no se convierte', () {
    final fija = compromisosEjemplo().firstWhere((c) => c.id == 'renta');
    expect(() => proponerConversion(fija, hoy: hoy), throwsArgumentError);
  });

  test('al convertir, la reserva se da de baja cerrando su vigencia', () {
    final c = proponerConversion(reserva(), hoy: hoy);
    final baja = c.reservaAlConvertir(Fecha(2026, 12, 13));
    expect(baja.hasta, Fecha(2026, 12, 13));
    expect(baja.id, 'r');
    expect(baja.vigenteEn(Semana.de(Fecha(2026, 12, 21))), isFalse);
    expect(baja.vigenteEn(Semana.de(Fecha(2026, 12, 7))), isTrue);
  });

  test('frecuencias que caben en un sobre', () {
    expect(cicloDeFrecuencia(Frecuencia.bimestral), 2);
    expect(cicloDeFrecuencia(Frecuencia.trimestral), 3);
    expect(cicloDeFrecuencia(Frecuencia.semestral), 6);
    expect(cicloDeFrecuencia(Frecuencia.anual), 12);
    expect(cicloDeFrecuencia(Frecuencia.mensual), isNull);
    expect(cicloDeFrecuencia(Frecuencia.semanal), isNull);
    expect(cicloDeFrecuencia(Frecuencia.diaria), isNull);
  });

  group('aviso de doble conteo', () {
    test('misma categoría o mismo nombre', () {
      final r1 = reserva(categoria: 'cat-predial');
      final r2 = reserva(nombre: 'Seguro del auto').copiar(categoriaId: 'otra');
      final g = gastoPrevisible(
        'g',
        'Predial',
        1000,
        Fecha(2027, 1, 1),
      ).copiarConCategoria('cat-predial');
      expect(posiblesDobleConteo([r1, r2], [g]), [r1]);
      final mismoNombre = gastoPrevisible(
        'g2',
        '  seguro del AUTO ',
        1000,
        Fecha(2027, 1, 1),
      );
      expect(posiblesDobleConteo([r1, r2], [mismoNombre]), [r2]);
    });

    test('un gasto dado de baja o una reserva pausada no cuentan', () {
      final r = reserva(categoria: 'c');
      final baja = gastoPrevisible(
        'g',
        'x',
        1000,
        Fecha(2027, 1, 1),
        activo: false,
      ).copiarConCategoria('c');
      expect(posiblesDobleConteo([r], [baja]), isEmpty);
      final activo = gastoPrevisible(
        'g',
        'x',
        1000,
        Fecha(2027, 1, 1),
      ).copiarConCategoria('c');
      expect(posiblesDobleConteo([r.copiar(activo: false)], [activo]), isEmpty);
    });
  });
}

extension on GastoPrevisible {
  GastoPrevisible copiarConCategoria(String categoria) => GastoPrevisible(
    id: id,
    libroId: libroId,
    nombre: nombre,
    cuentaGastoId: cuentaGastoId,
    categoriaId: categoria,
    montoEstimado: montoEstimado,
    cicloMeses: cicloMeses,
    primerVencimiento: primerVencimiento,
    activo: activo,
  );
}
