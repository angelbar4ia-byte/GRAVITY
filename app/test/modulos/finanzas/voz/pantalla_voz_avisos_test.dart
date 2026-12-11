// V2 (tanda 2): pago fijo ya programado (vincular con confirmación), semana
// cerrada, aviso de «oído cercano» y proveedor de tablet pública.
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/app_gravity.dart';
import 'package:gravity/diseno/diseno.dart' as dis;
import 'package:gravity/modulos/finanzas/datos/demostracion.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_memoria.dart';
import 'package:gravity/modulos/finanzas/estado/proveedores.dart';
import 'package:gravity/modulos/finanzas/voz/estado/avisos_app_voz.dart';
import 'package:gravity/modulos/finanzas/voz/estado/preferencias_voz.dart';
import 'package:gravity/modulos/finanzas/voz/estado/proveedores_voz.dart';
import 'package:gravity/modulos/finanzas/voz/reconocedor/reconocedor_falso.dart';
import 'package:gravity/modulos/finanzas/voz/reconocedor/reconocedor_voz.dart';
import 'package:gravity/nucleo/contratos/dispositivo.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/sesion/servicio_sesion_demostracion.dart';

import '../../../app/ayuda_plataforma.dart';
import '../../../revision_calidad/ayuda_calidad.dart';
import '../ayuda_finanzas.dart';
import '../../../app/tablet_tipos_test.dart' as tablet;

class _RepoSinConexion extends RepositorioFinanzasEnMemoria {
  _RepoSinConexion({
    required super.datos,
    required super.personaId,
    required super.personas,
    required super.adultosConFinanzas,
    required super.reloj,
  });
  @override
  Future<ResultadoEscritura> agregarMovimientos(
    List<Movimiento> movimientos,
  ) async => ResultadoEscritura.enCola;
}

const libroDueno = IdsDemostracion.libroDueno;

ProviderContainer _c(WidgetTester t) =>
    ProviderScope.containerOf(t.element(find.byType(AppGravity)));

Future<void> _p(WidgetTester t, [int ms = 300]) async {
  await t.pump(Duration(milliseconds: ms));
  await t.pump(Duration(milliseconds: ms));
}

/// Pago fijo de «Luz» en el libro del dueño, con vencimiento el jueves 22 de
/// octubre (la semana de las pruebas).
Future<void> _conPagoFijo(RepositorioFinanzasEnMemoria repo) async {
  final base = repo.datos.compromisos.firstWhere((c) => c.nombre == 'Luz');
  await servicioDe(repo, sesionDe(Rol.dueno)).guardarCompromiso(
    Compromiso(
      id: '00000000-0000-4000-8000-0000000000a1',
      libroId: libroDueno,
      nombre: 'Luz del depa',
      cuentaGastoId: base.cuentaGastoId,
      categoriaId: base.categoriaId,
      monto: 120000,
      frecuencia: Frecuencia.mensual,
      calendario: const CalendarioConfig.mensual([
        22,
      ], regla: ReglaDiaInhabil.sinCambio),
    ),
  );
}

Future<void> _montar(
  WidgetTester tester,
  RepositorioFinanzasEnMemoria repo, {
  AlmacenPreferenciasVoz? almacen,
  ReconocedorFalso? falso,
}) async {
  addTearDown(repo.cerrar);
  await montarApp(
    tester,
    dispositivo: TipoDispositivo.telefono,
    sesion: ServicioSesionDemostracion(inicial: sesionDe(Rol.dueno)),
    extras: [
      repositorioFinanzasProvider.overrideWithValue(repo),
      reconocedorVozProvider.overrideWith(
        (ref) =>
            falso ??
            ReconocedorFalso(
              puertaInicial: const ResultadoPuerta(PuertaVoz.noDisponibleAqui),
            ),
      ),
      almacenPreferenciasVozProvider.overrideWithValue(
        almacen ?? AlmacenPreferenciasVozMemoria(visto: true),
      ),
    ],
  );
  tester.view.physicalSize = const Size(411, 850);
  _c(tester).read(dis.montosVisiblesProvider.notifier).fijar(true);
  await tester.pump();
  await abrirRegistroDelTelefono(tester, 'Registrar por voz');
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> _escribir(WidgetTester tester, String frase) async {
  final campo = find.byKey(const ValueKey('voz-campo-escribir'));
  if (campo.evaluate().isEmpty) {
    await tester.tap(find.byKey(const ValueKey('voz-alternar-escribir')));
    await _p(tester);
  }
  await tester.enterText(campo, frase);
  await tester.tap(find.byKey(const ValueKey('voz-enviar')));
  await _p(tester);
}

Future<void> _guardar(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('voz-guardar-todo')));
  await _p(tester);
}

Future<void> _tocar(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump(const Duration(milliseconds: 200));
  await t.tap(f);
  await _p(t);
}

Finder _clave(String prefijo) => find.byWidgetPredicate(
  (w) =>
      w.key is ValueKey<String> &&
      (w.key! as ValueKey<String>).value.startsWith(prefijo),
);

void main() {
  final dueno = sesionDe(Rol.dueno);
  const luz = 'mil doscientos de luz con mi efectivo';

  group('pago fijo ya programado (vincular con confirmación)', () {
    testWidgets('sale el renglón y NO se vincula si no se toca', (
      tester,
    ) async {
      final repo = repositorioDe(dueno);
      await _conPagoFijo(repo);
      await _montar(tester, repo);
      await _escribir(tester, luz);
      expect(_clave('pago-fijo-vincular-'), findsOneWidget);
      expect(find.textContaining('Es tu pago fijo de Luz del depa'),
          findsOneWidget);
      await _guardar(tester);
      expect(
        repo.datos.ocurrencias.where((o) => o.origenId.endsWith('a1')),
        isEmpty,
        reason: 'nunca en silencio',
      );
      expect(
        repo.datos.movimientos.where((m) => m.via == ViaCaptura.voz),
        hasLength(1),
      );
    });

    testWidgets('con el toque: la ocurrencia queda cumplida con el id del '
        'movimiento; Deshacer la devuelve a pendiente', (tester) async {
      final repo = repositorioDe(dueno);
      await _conPagoFijo(repo);
      await _montar(tester, repo);
      await _escribir(tester, luz);
      await _tocar(tester, _clave('pago-fijo-vincular-'));
      expect(find.textContaining('Se marcará como cumplido'), findsOneWidget);
      await _guardar(tester);
      final mov = repo.datos.movimientos.firstWhere(
        (m) => m.via == ViaCaptura.voz,
      );
      final o = repo.datos.ocurrencias.single;
      expect(o.estado, EstadoOcurrencia.cumplida);
      expect(o.movimientoId, mov.id);
      expect(o.origen, OrigenOcurrencia.compromiso);
      expect(find.textContaining('Pago fijo marcado como cumplido'),
          findsOneWidget);
      await tester.tap(find.textContaining('Deshacer').first);
      await _p(tester);
      final despues = repo.datos.ocurrencias.single;
      expect(despues.estado, EstadoOcurrencia.esperada);
      expect(despues.movimientoId, isNull);
    });

    testWidgets('sin conexión (en cola): el gasto se guarda y NO se vincula, '
        'con aviso', (tester) async {
      final base = repositorioDe(dueno);
      final repo = _RepoSinConexion(
        datos: base.datos,
        personaId: dueno.persona.id,
        personas: personasDeDemostracion(),
        adultosConFinanzas: adultosDeEjemplo,
        reloj: () => ahoraDePrueba,
      );
      await _conPagoFijo(repo);
      await _montar(tester, repo);
      await _escribir(tester, luz);
      await _tocar(tester, _clave('pago-fijo-vincular-'));
      await _guardar(tester);
      expect(repo.datos.ocurrencias, isEmpty);
      expect(find.textContaining('El pago fijo no se vinculó'), findsOneWidget);
    });

    test('un vencimiento ya cumplido no se vuelve a ofrecer', () async {
      final repo = repositorioDe(dueno);
      await _conPagoFijo(repo);
      final c = repo.datos.compromisos.firstWhere((x) => x.nombre == 'Luz del depa');
      final b = BorradorMovimiento(
        id: 'b1',
        tipo: TipoBorrador.gasto,
        monto: const CampoVoz<int>(valor: 100),
        libro: const CampoVoz<String>(valor: libroDueno),
        categoria: CampoVoz<String>(valor: c.categoriaId),
        fecha: CampoVoz<Fecha>(valor: hoyDePrueba),
      );
      final antes = pagosFijosQueCoinciden(repo.datos, [b], hoyDePrueba);
      expect(antes, hasLength(1));
      await servicioDe(repo, dueno).vincularPagoFijo(
        libroDueno,
        antes.single.vencimiento,
        movimientoId: 'x',
      );
      expect(pagosFijosQueCoinciden(repo.datos, [b], hoyDePrueba), isEmpty);
    });
  });

  group('semana cerrada (avisar y ofrecer registrar en esta semana)', () {
    Future<RepositorioFinanzasEnMemoria> cerrada() async {
      final repo = repositorioDe(dueno);
      final s = servicioDe(repo, dueno);
      final semana = Semana.de(Fecha(2026, 10, 12));
      await s.activarSemana(libroDueno, semana);
      await s.cerrarSemana(libroDueno, semana);
      return repo;
    }

    testWidgets('el aviso dice la regla del libro y guarda en su fecha si no '
        'se toca nada', (tester) async {
      final repo = await cerrada();
      await _montar(tester, repo);
      await _escribir(tester, 'cien de gasolina antier con mi efectivo');
      expect(_clave('semana-cerrada-aqui-'), findsOneWidget);
      expect(find.textContaining('semana ya cerrada'), findsOneWidget);
      await _guardar(tester);
      final m = repo.datos.movimientos.firstWhere(
        (x) => x.via == ViaCaptura.voz,
      );
      expect(m.fecha, Fecha(2026, 10, 18));
      expect(m.nota ?? '', isNot(contains('Fecha dicha')));
    });

    testWidgets('«Registrar en esta semana»: fecha de hoy y nota con la '
        'fecha dicha; se puede volver atrás', (tester) async {
      final repo = await cerrada();
      await _montar(tester, repo);
      await _escribir(tester, 'cien de gasolina antier con mi efectivo');
      await _tocar(tester, _clave('semana-cerrada-aqui-'));
      expect(find.textContaining('Fecha dicha: 18 oct 2026'), findsOneWidget);
      await _tocar(tester, _clave('semana-cerrada-volver-'));
      expect(_clave('semana-cerrada-aqui-'), findsOneWidget);
      await _tocar(tester, _clave('semana-cerrada-aqui-'));
      await _guardar(tester);
      final m = repo.datos.movimientos.firstWhere(
        (x) => x.via == ViaCaptura.voz,
      );
      expect(m.fecha, hoyDePrueba);
      expect(m.nota, contains('Fecha dicha: 18 oct 2026'));
    });

    testWidgets('en una semana abierta no sale el aviso', (tester) async {
      final repo = repositorioDe(dueno);
      await _montar(tester, repo);
      await _escribir(tester, 'cien de gasolina antier con mi efectivo');
      expect(_clave('semana-cerrada-'), findsNothing);
    });
  });

  group('aviso de que lo dicho lo puede oír quien esté cerca', () {
    testWidgets('la primera vez completo; después solo el icono; el ajuste '
        'lo vuelve a mostrar', (tester) async {
      final almacen = AlmacenPreferenciasVozMemoria();
      final repo = repositorioDe(dueno);
      await _montar(tester, repo, almacen: almacen, falso: ReconocedorFalso());
      await _p(tester);
      expect(find.text('Lo que digas aquí lo puede oír quien esté cerca.'),
          findsOneWidget);
      expect(almacen.visto, isTrue, reason: 'se recuerda');
      await tester.pumpWidget(const SizedBox());
      // Segunda vez: icono y sin el texto completo.
      final repo2 = repositorioDe(dueno);
      await _montar(tester, repo2, almacen: almacen, falso: ReconocedorFalso());
      await _p(tester);
      expect(find.byKey(const ValueKey('voz-oido-icono')), findsOneWidget);
      expect(find.text('Lo que digas aquí lo puede oír quien esté cerca.'),
          findsNothing);
      // El ajuste «Voz».
      await tester.tap(find.byKey(const ValueKey('voz-ajustes')));
      await _p(tester);
      await tester.tap(find.byKey(const ValueKey('voz-ajuste-aviso-siempre')));
      await _p(tester);
      expect(almacen.siempre, isTrue);
    });
  });

  group('tablet pública (esTabletPublicaProvider)', () {
    testWidgets('pública: true; personal: false; teléfono: false', (
      tester,
    ) async {
      await tablet.montarPublica(tester);
      expect(_c(tester).read(esTabletPublicaProvider), isTrue);
      await tester.pumpWidget(const SizedBox());
      await tablet.montarPersonal(tester);
      expect(_c(tester).read(esTabletPublicaProvider), isFalse);
      await tester.pumpWidget(const SizedBox());
      await montarApp(
        tester,
        dispositivo: TipoDispositivo.telefono,
        sesion: ServicioSesionDemostracion(inicial: sesionDe(Rol.dueno)),
      );
      expect(_c(tester).read(esTabletPublicaProvider), isFalse);
    });
  });
}
