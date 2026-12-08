// Qué puede hacer cada equipo con el modo pareja (AccesoPareja, de
// visibilidadBici) y cómo se arma el ModoPareja que dibuja la pantalla: el nombre
// de la pareja solo existe con el vínculo vigente.
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/nucleo/avisos/repositorio_avisos.dart'
    show TipoEquipoAvisos;
import 'package:gravity/nucleo/bici/pareja/acceso_pareja.dart';
import 'package:gravity/nucleo/bici/pareja/modelos_pareja.dart';
import 'package:gravity/nucleo/bici/pareja/modo_pareja.dart';
import 'package:habitos_dominio/habitos_dominio.dart'
    show EquipoBici, visibilidadBici;

const _beto = PersonaPareja(id: 'uid-beto', nombre: 'Beto');
const _cris = PersonaPareja(id: 'uid-cris', nombre: 'Cris');

void main() {
  group('AccesoPareja por equipo', () {
    test('teléfono y tablet personal: ven, activan, comparten y revocan', () {
      for (final e in [
        TipoEquipoAvisos.telefono,
        TipoEquipoAvisos.tabletPersonal,
      ]) {
        final a = AccesoPareja.deEquipo(e);
        expect(a.puedeVer, isTrue, reason: e.name);
        expect(a.puedeCompartir, isTrue, reason: e.name);
        expect(a.puedeConceder, isTrue, reason: e.name);
        expect(a.puedeRevocar, isTrue, reason: e.name);
      }
    });

    test('laptop: ve y revoca; no activa ni comparte', () {
      final a = AccesoPareja.deEquipo(TipoEquipoAvisos.laptop);
      expect(a.puedeVer, isTrue);
      expect(a.puedeRevocar, isTrue);
      expect(a.puedeCompartir, isFalse);
      expect(a.puedeConceder, isFalse);
    });

    test('tablet pública: nada', () {
      final a = AccesoPareja.deEquipo(TipoEquipoAvisos.tabletPublica);
      expect(a.puedeVer, isFalse);
      expect(a.puedeCompartir, isFalse);
      expect(a.puedeRevocar, isFalse);
    });

    test(
      'se apoya en visibilidadBici: la pública es la única sin recordatorios',
      () {
        expect(
          visibilidadBici(EquipoBici.tabletPublica).recibeRecordatorios,
          isFalse,
        );
        for (final e in [
          EquipoBici.celular,
          EquipoBici.tabletPersonal,
          EquipoBici.laptop,
        ]) {
          expect(
            visibilidadBici(e).recibeRecordatorios,
            isTrue,
            reason: e.name,
          );
        }
        expect(AccesoPareja.ninguno.puedeVer, isFalse);
      },
    );
  });

  group('ModoPareja', () {
    final acceso = AccesoPareja.deEquipo(TipoEquipoAvisos.telefono);

    test('sin estado (sin señal): no supone nada', () {
      final m = ModoPareja.de(acceso: acceso, estado: null);
      expect(m.fase, FaseModoPareja.sinConexion);
      expect(m.nombreDeLaPareja, isNull);
      expect(m.activo, isFalse);
      expect(m.veLaSalidaDeLaPareja, isFalse);
      expect(m.seComparteMiSalida, isFalse);
    });

    test('apagado: puede activarlo; no hay nombre de nadie', () {
      final m = ModoPareja.de(acceso: acceso, estado: EstadoPareja.sinVinculo);
      expect(m.fase, FaseModoPareja.apagado);
      expect(m.puedeActivar, isTrue);
      expect(m.puedeRevocar, isFalse);
      expect(m.nombreDeLaPareja, isNull);
      expect(m.pareja, isNull);
    });

    test('esperando: sé a quién le ofrecí, pero no es mi pareja todavía', () {
      final m = ModoPareja.de(
        acceso: acceso,
        estado: const EstadoPareja(
          vigente: false,
          miConcesion: ConcesionPropia(persona: _beto),
        ),
      );
      expect(m.fase, FaseModoPareja.esperando);
      expect(m.invitadaA, _beto);
      expect(
        m.nombreDeLaPareja,
        isNull,
        reason: 'sin vínculo vigente no hay pareja',
      );
      expect(m.seComparteMiSalida, isFalse);
      expect(m.puedeRevocar, isTrue);
    });

    test('con oferta: se rechaza, no se revoca', () {
      final m = ModoPareja.de(
        acceso: acceso,
        estado: const EstadoPareja(
          vigente: false,
          ofertas: [OfertaPareja(persona: _cris)],
        ),
      );
      expect(m.fase, FaseModoPareja.conOferta);
      expect(m.ofertas.single.nombre, 'Cris');
      expect(m.nombreDeLaPareja, isNull);
      expect(m.puedeActivar, isTrue);
      expect(m.puedeRevocar, isFalse);
    });

    test('activo: nombre de la pareja, comparte y ve', () {
      final m = ModoPareja.de(
        acceso: acceso,
        estado: const EstadoPareja(
          vigente: true,
          pareja: _beto,
          miConcesion: ConcesionPropia(persona: _beto),
        ),
      );
      expect(m.fase, FaseModoPareja.activo);
      expect(m.nombreDeLaPareja, 'Beto');
      expect(m.seComparteMiSalida, isTrue);
      expect(m.veLaSalidaDeLaPareja, isTrue);
      expect(m.puedeRevocar, isTrue);
    });

    test('laptop activa: ve a la pareja pero no comparte ni activa', () {
      final m = ModoPareja.de(
        acceso: AccesoPareja.deEquipo(TipoEquipoAvisos.laptop),
        estado: const EstadoPareja(vigente: true, pareja: _beto),
      );
      expect(m.nombreDeLaPareja, 'Beto');
      expect(m.veLaSalidaDeLaPareja, isTrue);
      expect(m.seComparteMiSalida, isFalse);
      expect(m.puedeActivar, isFalse);
      expect(m.puedeRevocar, isTrue);
    });

    test('tablet pública: no disponible, ni siquiera con vínculo vigente', () {
      final m = ModoPareja.de(
        acceso: AccesoPareja.deEquipo(TipoEquipoAvisos.tabletPublica),
        estado: const EstadoPareja(vigente: true, pareja: _beto),
      );
      expect(m.fase, FaseModoPareja.noDisponible);
      expect(m.nombreDeLaPareja, isNull);
      expect(m.pareja, isNull);
      expect(m.puedeActivar, isFalse);
      expect(m.puedeRevocar, isFalse);
      expect(m.veLaSalidaDeLaPareja, isFalse);
    });
  });
}
