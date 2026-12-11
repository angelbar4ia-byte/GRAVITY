// Avisos nuevos de los sobres: sobre_no_alcanza y sobre_vence. Catálogo
// cerrado con frase fija SIN cifras (D3, D6, D20); destinatarios por rol (D5).
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

import 'ayuda_presupuesto_seccion.dart';
import 'hogar_ejemplo.dart' as hogar;

const libroUuid = '3f2504e0-4f89-41d3-9a0c-0305e82c3301';

GastoPrevisible gasto() =>
    gastoPrevisible('g-1', 'Predial', 156000, Fecha(2027, 3, 1));

EvaluacionDeSobre evaluar(
  Fecha hoy, {
  int? asignado,
  int apartadoInicial = 0,
  GastoPrevisible? g,
}) {
  final gp = g ?? gasto();
  return evaluarSobre(
    gasto: gp,
    sobre: SobrePrevision(
      id: '7c9e6679-7425-40de-944b-e07fc1f90ae7',
      gastoId: gp.id,
      vencimiento: gp.primerVencimiento,
      objetivo: gp.montoEstimado,
      apartadoInicial: apartadoInicial,
    ),
    hoy: hoy,
    aportaciones: const [],
    asignadoEstaSemana: asignado,
  );
}

List<AvisoPorEmitir> avisos(Iterable<EvaluacionDeSobre> e, Fecha hoy) =>
    avisosDePrevision(libroId: libroUuid, evaluaciones: e, hoy: hoy);

void main() {
  group('catálogo cerrado', () {
    test('títulos de 40 caracteres o menos, sin dígitos, «\$» ni nombres', () {
      expect(TipoAlerta.sobreNoAlcanza.titulo, 'Revisa tus pagos grandes');
      expect(TipoAlerta.sobreVence.titulo, 'Se acerca un pago grande');
      for (final t in [TipoAlerta.sobreNoAlcanza, TipoAlerta.sobreVence]) {
        expect(TextoAviso.esDiscreto(t.titulo), isTrue, reason: t.titulo);
        expect(TipoAlerta.deClave(t.clave), t);
        expect(TextoAviso.paraClave(t.clave), t.titulo);
      }
    });

    test(
      'ninguno es crítico y llegan a todos los que escriben en el libro',
      () {
        for (final t in [TipoAlerta.sobreNoAlcanza, TipoAlerta.sobreVence]) {
          expect(t.esCritica, isFalse);
          expect(t.nivel, NivelAlerta.importante);
          expect(t.destino, DestinoAlerta.quienesEscribenEnElLibro);
          expect(t.destino, isNot(DestinoAlerta.titularOAlbacea));
          expect(t.fija, isFalse);
        }
      },
    );

    test('la frase fija no trae cifras, «\$», ni el nombre de nada', () {
      expect(
        fraseAvisoSobreNoAlcanza,
        'Un pago grande necesita más ahorro cada semana.',
      );
      expect(
        fraseAvisoSobreVence,
        'Un pago grande vence pronto. Revisa si el sobre alcanza.',
      );
      for (final t in TipoAvisoPrevision.values) {
        expect(RegExp(r'[0-9$]').hasMatch(t.frase), isFalse, reason: t.frase);
        expect(t.frase.toLowerCase(), isNot(contains('papá')));
        expect(t.frase.toLowerCase(), isNot(contains('predial')));
      }
      expect(
        {for (final t in TipoAvisoPrevision.values) t.tipoDeAlerta.clave},
        {'sobre_no_alcanza', 'sobre_vence'},
      );
    });

    test(
      'los títulos del catálogo siguen siendo discretos y sin repetirse',
      () {
        final claves = TipoAlerta.values.map((t) => t.clave).toList();
        expect(claves.toSet().length, claves.length);
        for (final t in TextoAviso.todos()) {
          expect(TextoAviso.esDiscreto(t), isTrue, reason: t);
        }
      },
    );
  });

  group('sobre_vence: 4 y 1 semanas antes', () {
    // Vence el lunes 1/mar/2027: 4 semanas antes = 1/feb; 1 semana antes = 22/feb.
    List<AvisoPorEmitir> vence(Fecha hoy) => avisos([
      evaluar(hoy, apartadoInicial: 0),
    ], hoy).where((a) => a.tipo == TipoAlerta.sobreVence).toList();

    test('el aviso sale por 4 y por 1 semanas', () {
      expect(semanasDeAvisoDeVencimiento, [4, 1]);
    });

    test('antes de las 4 semanas no hay aviso', () {
      expect(vence(Fecha(2027, 1, 31)), isEmpty);
    });

    test('a las 4 semanas sale uno, con la fecha del aviso en su clave', () {
      final a = vence(Fecha(2027, 2, 1)).single;
      expect(
        a.clave,
        'sobre_vence:$libroUuid-7c9e6679-7425-40de-944b-e07fc1f90ae7:2027-02-01',
      );
      // Pasan los días: la clave es la misma (idempotente en el servidor).
      expect(vence(Fecha(2027, 2, 10)).single.clave, a.clave);
      expect(vence(Fecha(2027, 2, 21)).single.clave, a.clave);
    });

    test('a la semana final sale el segundo, hasta el día del pago', () {
      final a = vence(Fecha(2027, 2, 22)).single;
      expect(a.clave.endsWith(':2027-02-22'), isTrue);
      expect(vence(Fecha(2027, 3, 1)).single.clave, a.clave);
    });

    test('después del vencimiento ya no avisa (es «vencido sin pagar»)', () {
      expect(vence(Fecha(2027, 3, 2)), isEmpty);
    });

    test('un sobre cubierto no avisa que vence', () {
      expect(
        avisos([
          evaluar(Fecha(2027, 2, 1), apartadoInicial: 156000),
        ], Fecha(2027, 2, 1)),
        isEmpty,
      );
    });

    test('el aviso se calcula con el vencimiento ajustado al día hábil', () {
      // Vence el sábado 27/mar → lunes 29/mar; 1 semana antes = 22/mar.
      final g = gastoPrevisible('g-1', 'Predial', 156000, Fecha(2027, 3, 27));
      final hoy = Fecha(2027, 3, 22);
      final a = avisos([
        evaluar(hoy, g: g),
      ], hoy).where((x) => x.tipo == TipoAlerta.sobreVence).single;
      expect(a.clave.endsWith(':2027-03-22'), isTrue);
    });
  });

  group('sobre_no_alcanza', () {
    test('uno por sobre y semana, con el lunes de la semana en la clave', () {
      final hoy = Fecha(2027, 2, 24); // miércoles
      final e = evaluar(hoy, asignado: 1);
      expect(e.estado, EstadoDerivadoDelSobre.noAlcanza);
      final a = avisos([
        e,
      ], hoy).where((x) => x.tipo == TipoAlerta.sobreNoAlcanza).single;
      expect(a.objetoTipo, 'libro');
      expect(a.objetoId, libroUuid);
      expect(
        a.clave,
        'sobre_no_alcanza:$libroUuid-7c9e6679-7425-40de-944b-e07fc1f90ae7:2027-02-22',
      );
      // Otro día de la misma semana: la misma clave.
      final jueves = Fecha(2027, 2, 25);
      expect(
        avisos([
          evaluar(jueves, asignado: 1),
        ], jueves).firstWhere((x) => x.tipo == TipoAlerta.sobreNoAlcanza).clave,
        a.clave,
      );
    });

    test('sin faltante no avisa', () {
      final hoy = Fecha(2027, 1, 4);
      final e = evaluar(hoy, asignado: 156000);
      expect(
        avisos([e], hoy).where((a) => a.tipo == TipoAlerta.sobreNoAlcanza),
        isEmpty,
      );
    });
  });

  group('privacidad: la clave solo trae ids y fechas', () {
    test('sin cifras de dinero ni nombres, y válida para el servidor', () {
      final hoy = Fecha(2027, 2, 24);
      final todos = avisos([evaluar(hoy, asignado: 1)], hoy);
      expect(todos, isNotEmpty);
      for (final a in todos) {
        expect(a.clave, matches(RegExp(r'^[a-z0-9_:.\-]+$')));
        expect(a.clave.length, lessThanOrEqualTo(120));
        // tipo : <libro>-<sobre> : <fecha ISO>
        expect(
          a.clave,
          matches(
            RegExp(
              r'^sobre_(no_alcanza|vence):[0-9a-f-]{36}-[0-9a-f-]{36}:\d{4}-\d{2}-\d{2}$',
            ),
          ),
        );
        expect(a.clave, isNot(contains('predial')));
        expect(a.clave, isNot(contains('156000')));
        expect(a.clave, isNot(contains('1560')));
        expect(a.objetoTipo, 'libro');
      }
    });
  });

  group('destinatarios por rol (D5, D19, D32)', () {
    final hoy = Fecha(2026, 12, 12);

    test('libro compartido: todos los que escriben', () {
      final casa = hogar.librosEjemplo.firstWhere((l) => l.id == hogar.casa);
      expect(destinatariosDeAvisoDePrevision(casa, hoy: hoy), [
        hogar.alex,
        hogar.ana,
      ]);
    });

    test('quien solo lee o no tiene Finanzas no recibe nada', () {
      final casa = hogar.librosEjemplo.firstWhere((l) => l.id == hogar.casa);
      expect(
        destinatariosDeAvisoDePrevision(
          casa,
          hoy: hoy,
          sinEscritura: {hogar.alex},
        ),
        [hogar.ana],
      );
      expect(
        destinatariosDeAvisoDePrevision(
          casa,
          hoy: hoy,
          sinRolFinanzas: {hogar.ana, hogar.alex},
        ),
        isEmpty,
      );
    });

    test('un libro personal avisa solo a su titular', () {
      final libroAna = hogar.librosEjemplo.firstWhere(
        (l) => l.id == hogar.libroAna,
      );
      expect(destinatariosDeAvisoDePrevision(libroAna, hoy: hoy), [hogar.ana]);
    });

    test('un libro archivado no avisa a nadie (solo lectura para todos)', () {
      final casa = hogar.librosEjemplo
          .firstWhere((l) => l.id == hogar.casa)
          .copiar(activo: false);
      // Archivado: se lee, no se escribe.
      expect(destinatariosDeAvisoDePrevision(casa, hoy: hoy), isEmpty);
    });

    test(
      'con Papá desconectado no hay destinatarios; conectado, el albacea',
      () {
        final papa = hogar.librosEjemplo.firstWhere(
          (l) => l.id == hogar.libroPapa,
        );
        expect(
          destinatariosDeAvisoDePrevision(
            papa,
            hoy: hoy,
            papaDesconectado: true,
          ),
          isEmpty,
        );
        final conectado = destinatariosDeAvisoDePrevision(papa, hoy: hoy);
        expect(conectado, [hogar.ana]);
        // Nunca se manda «para papá»: él no es destinatario ni aun conectado.
        expect(conectado, isNot(contains(hogar.papa)));
      },
    );

    test('la desconexión de Papá no afecta a otros libros', () {
      final casa = hogar.librosEjemplo.firstWhere((l) => l.id == hogar.casa);
      expect(
        destinatariosDeAvisoDePrevision(casa, hoy: hoy, papaDesconectado: true),
        [hogar.alex, hogar.ana],
      );
    });
  });
}
