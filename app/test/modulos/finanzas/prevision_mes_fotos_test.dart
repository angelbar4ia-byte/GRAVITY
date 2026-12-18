// H-A2: la vista Mes toma de la foto lo apartado en las semanas activadas y
// proyecta solo las semanas sin foto. Datos inventados.
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/finanzas/estado/presupuesto_armar.dart';

SemanaGuardada _foto(Semana s, List<int> deSobres) => SemanaGuardada(
  id: 'sem-${s.inicio}',
  libroId: 'casa',
  semana: s,
  estado: EstadoSemana.activa,
  ingreso: 0,
  presupuesto: 0,
  deudaPlan: 0,
  remanentePlan: 0,
  metaRemanentePuntosBase: 0,
  ahorroMinimoConDeudaPuntosBase: 0,
  techo: 0,
  partidas: [
    for (var i = 0; i < deSobres.length; i++)
      PartidaSemana(
        id: 'p$i',
        semanaId: 'sem-${s.inicio}',
        origen: OrigenPartida.prevision,
        origenId: 's$i',
        tipo: TipoPartida.reserva,
        asignado: deSobres[i],
      ),
  ],
);

void main() {
  final s1 = Semana.de(Fecha(2026, 10, 26));
  final s2 = Semana.de(Fecha(2026, 11, 2));
  final proyeccion = {s1.inicio: 13000, s2.inicio: 13000};

  test('H-A2: semana con foto sin partida prevision aporta 0', () {
    final r = previsionDelMesConFotos(proyeccion, [_foto(s1, const [])]);
    expect(r[s1.inicio], 0);
    expect(r[s2.inicio], 13000);
  });

  test('regresión: sin foto sigue la proyección; con partida usa la de la foto', () {
    expect(previsionDelMesConFotos(proyeccion, const []), proyeccion);
    final r = previsionDelMesConFotos(proyeccion, [
      _foto(s1, const [9750, 6500]),
    ]);
    expect(r[s1.inicio], 16250);
    expect(r[s2.inicio], 13000);
  });
}
