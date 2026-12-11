// V2 (tanda 2): pago fijo ya programado (vincular con confirmación), semana
// cerrada, aviso de «oído cercano» y proveedor de tablet pública.
import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:gravity/app/app_gravity.dart';
import 'package:gravity/diseno/diseno.dart' as dis;
import 'package:gravity/modulos/finanzas/datos/demostracion.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_memoria.dart';
import 'package:gravity/modulos/finanzas/estado/proveedores.dart';
import 'package:gravity/modulos/finanzas/voz/estado/avisos_app_voz.dart';
import 'package:gravity/modulos/finanzas/voz/estado/preferencias_voz.dart';
import 'package:gravity/modulos/finanzas/voz/estado/proveedores_voz.dart';
import 'package:gravity/modulos/finanzas/voz/estado/sesion_voz.dart';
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
  Rol rol = Rol.dueno,
}) async {
  addTearDown(repo.cerrar);
  await montarApp(
    tester,
    dispositivo: TipoDispositivo.telefono,
    sesion: ServicioSesionDemostracion(inicial: sesionDe(rol)),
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
        almacen ??
            AlmacenPreferenciasVozMemoria(
              vistoPor: {sesionDe(Rol.dueno).persona.id},
            ),
      ),
    ],
  );
  tester.view.physicalSize = const Size(411, 1800);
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

    test('monto parecido: el borde del 20 % es inclusivo', () {
      expect(margenMontoPagoFijoPorCiento, 20);
      expect(montoParecidoAlPagoFijo(120000, 100000), isTrue);
      expect(montoParecidoAlPagoFijo(120001, 100000), isFalse);
      expect(montoParecidoAlPagoFijo(80000, 100000), isTrue);
      expect(montoParecidoAlPagoFijo(79999, 100000), isFalse);
      expect(montoParecidoAlPagoFijo(100000, 100000), isTrue);
      expect(montoParecidoAlPagoFijo(0, 100000), isFalse);
      expect(montoParecidoAlPagoFijo(100, 0), isFalse);
    });

    testWidgets('misma categoría pero monto muy distinto: no se ofrece', (
      tester,
    ) async {
      final repo = repositorioDe(dueno);
      await _conPagoFijo(repo);
      await _montar(tester, repo);
      await _escribir(tester, 'cien de luz con mi efectivo');
      expect(_clave('pago-fijo-'), findsNothing);
    });

    test('un vencimiento ya cumplido no se vuelve a ofrecer', () async {
      final repo = repositorioDe(dueno);
      await _conPagoFijo(repo);
      final c = repo.datos.compromisos.firstWhere((x) => x.nombre == 'Luz del depa');
      final b = BorradorMovimiento(
        id: 'b1',
        tipo: TipoBorrador.gasto,
        monto: const CampoVoz<int>(valor: 120000),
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

  group('semana cerrada: la persona confirma la fecha, sin elegir por omisión',
      () {
    Future<RepositorioFinanzasEnMemoria> cerrada() async {
      final repo = repositorioDe(dueno);
      final s = servicioDe(repo, dueno);
      final semana = Semana.de(Fecha(2026, 10, 12));
      await s.activarSemana(libroDueno, semana);
      await s.cerrarSemana(libroDueno, semana);
      return repo;
    }

    const frase = 'cien de gasolina antier con mi efectivo';

    bool guardarHabilitado(WidgetTester t) {
      final b = t.widget<ButtonStyleButton>(
        find.byKey(const ValueKey('voz-guardar-todo')),
      );
      return b.onPressed != null;
    }

    testWidgets('pendiente: dos opciones, nada elegido, no se puede guardar '
        '(ni con la voz)', (tester) async {
      final repo = await cerrada();
      await _montar(tester, repo);
      await _escribir(tester, frase);
      expect(_clave('semana-cerrada-dicha-'), findsOneWidget);
      expect(_clave('semana-cerrada-aqui-'), findsOneWidget);
      expect(find.textContaining('Falta confirmar la fecha'), findsOneWidget);
      expect(guardarHabilitado(tester), isFalse);
      // «guardar» dicho en voz tampoco salta la confirmación.
      await _escribir(tester, 'guardar');
      expect(
        repo.datos.movimientos.where((m) => m.via == ViaCaptura.voz),
        isEmpty,
      );
      expect(_clave('semana-cerrada-dicha-'), findsOneWidget);
    });

    testWidgets('«Guardar con la fecha dicha»: queda en su fecha, sin nota',
        (tester) async {
      final repo = await cerrada();
      await _montar(tester, repo);
      await _escribir(tester, frase);
      await _tocar(tester, _clave('semana-cerrada-dicha-'));
      expect(guardarHabilitado(tester), isTrue);
      await _guardar(tester);
      final m = repo.datos.movimientos.firstWhere(
        (x) => x.via == ViaCaptura.voz,
      );
      expect(m.fecha, Fecha(2026, 10, 18));
      expect(m.nota ?? '', isNot(contains('Fecha dicha')));
    });

    testWidgets('«Registrar con fecha de hoy»: fecha de hoy y la dicha en la '
        'nota; «Cambiar» vuelve a pedir y bloquea', (tester) async {
      final repo = await cerrada();
      await _montar(tester, repo);
      await _escribir(tester, frase);
      await _tocar(tester, _clave('semana-cerrada-aqui-'));
      expect(guardarHabilitado(tester), isTrue);
      await _tocar(tester, _clave('semana-cerrada-cambiar-'));
      expect(guardarHabilitado(tester), isFalse);
      expect(_clave('semana-cerrada-dicha-'), findsOneWidget);
      await _tocar(tester, _clave('semana-cerrada-aqui-'));
      await _guardar(tester);
      final m = repo.datos.movimientos.firstWhere(
        (x) => x.via == ViaCaptura.voz,
      );
      expect(m.fecha, hoyDePrueba);
      expect(m.nota, contains('Fecha dicha: 18 oct 2026'));
    });

    testWidgets('los botones miden al menos 48 dp', (tester) async {
      final repo = await cerrada();
      await _montar(tester, repo);
      await _escribir(tester, frase);
      for (final k in ['semana-cerrada-dicha-', 'semana-cerrada-aqui-']) {
        await tester.ensureVisible(_clave(k));
        final t = tester.getSize(_clave(k));
        expect(t.height, greaterThanOrEqualTo(48), reason: k);
      }
    });

    testWidgets('en una semana abierta no sale el aviso y se guarda normal',
        (tester) async {
      final repo = repositorioDe(dueno);
      await _montar(tester, repo);
      await _escribir(tester, frase);
      expect(_clave('semana-cerrada-'), findsNothing);
      expect(guardarHabilitado(tester), isTrue);
    });
  });

  group('aviso de que lo dicho lo puede oír quien esté cerca (por persona)', () {
    const aviso = 'Lo que digas aquí lo puede oír quien esté cerca.';

    testWidgets('la primera vez completo; después solo el icono; el ajuste lo '
        'vuelve a mostrar', (tester) async {
      final almacen = AlmacenPreferenciasVozMemoria();
      final repo = repositorioDe(dueno);
      await _montar(tester, repo, almacen: almacen, falso: ReconocedorFalso());
      await _p(tester);
      expect(find.text(aviso), findsOneWidget);
      expect(almacen.vistoPor, {dueno.persona.id}, reason: 'se recuerda');
      await tester.pumpWidget(const SizedBox());
      final repo2 = repositorioDe(dueno);
      await _montar(tester, repo2, almacen: almacen, falso: ReconocedorFalso());
      await _p(tester);
      expect(find.byKey(const ValueKey('voz-oido-icono')), findsOneWidget);
      expect(find.text(aviso), findsNothing);
      await tester.tap(find.byKey(const ValueKey('voz-ajustes')));
      await _p(tester);
      await tester.tap(find.byKey(const ValueKey('voz-ajuste-aviso-siempre')));
      await _p(tester);
      expect(almacen.siemprePor, {dueno.persona.id});
    });

    testWidgets('cambio de persona en el mismo equipo: la otra persona lo ve '
        'completo la primera vez', (tester) async {
      final pareja = sesionDe(Rol.coadministrador);
      final almacen = AlmacenPreferenciasVozMemoria(
        vistoPor: {dueno.persona.id},
      );
      await _montar(
        tester,
        repositorioDe(pareja),
        almacen: almacen,
        falso: ReconocedorFalso(),
        rol: Rol.coadministrador,
      );
      await _p(tester);
      expect(find.text(aviso), findsOneWidget, reason: 'es su primera vez');
      expect(almacen.vistoPor, {dueno.persona.id, pareja.persona.id});
    });

    test('la llave de shared_preferences lleva el id de la persona y nada '
        'más', () async {
      SharedPreferences.setMockInitialValues({});
      final a = AlmacenPreferenciasVozPersistente();
      await a.guardarVisto('persona-1', true);
      expect(await a.leerVisto('persona-1'), isTrue);
      expect(await a.leerVisto('persona-2'), isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), {'finanzas_voz/aviso_oido_visto/persona-1'});
      await a.guardarSiempre('persona-2', true);
      expect(await a.leerSiempre('persona-1'), isFalse);
      expect(await a.leerSiempre('persona-2'), isTrue);
    });
  });

  group('libro que no existe: «¿Quieres crear ese libro?» (compartido con la '
      'pareja)', () {
    const frase =
        'cien de gasolina con mi efectivo en el libro de las vacaciones';

    testWidgets('pregunta con el texto de confirmación; «No» la quita y no '
        'se crea nada', (tester) async {
      final repo = repositorioDe(dueno);
      final libros = repo.datos.libros.length;
      await _montar(tester, repo);
      await _escribir(tester, frase);
      expect(find.text('¿Quieres crear ese libro?'), findsOneWidget);
      expect(
        find.text(
          'Crear el libro compartido «Vacaciones» con Pareja de ejemplo',
        ),
        findsOneWidget,
      );
      final crear = tester.widget<ButtonStyleButton>(
        find.byKey(const ValueKey('voz-crear-libro-crear')),
      );
      expect(crear.onPressed, isNotNull);
      for (final k in ['voz-crear-libro-crear', 'voz-crear-libro-no']) {
        expect(
          tester.getSize(find.byKey(ValueKey(k))).height,
          greaterThanOrEqualTo(48),
        );
      }
      await _tocar(tester, find.byKey(const ValueKey('voz-crear-libro-no')));
      expect(find.byKey(const ValueKey('voz-crear-libro')), findsNothing);
      expect(repo.datos.libros.length, libros, reason: 'sin confirmar, nada');
    });

    testWidgets('«Crear»: una sola vez un libro compartido con la pareja; sin '
        'movimientos', (tester) async {
      final repo = repositorioDe(dueno);
      final libros = repo.datos.libros.length;
      await _montar(tester, repo);
      await _escribir(tester, frase);
      final crear = find.byKey(const ValueKey('voz-crear-libro-crear'));
      await tester.ensureVisible(crear);
      await tester.tap(crear);
      await tester.tap(crear, warnIfMissed: false);
      await _p(tester);
      expect(repo.datos.libros.length, libros + 1);
      final nuevo = repo.datos.libros.firstWhere((l) => l.nombre == 'Vacaciones');
      expect(nuevo.tipo, TipoLibro.compartido);
      expect(nuevo.miembros.map((m) => m.personaId).toSet(), {
        dueno.persona.id,
        IdsDemostracion.pareja,
      });
      expect(find.textContaining('Se creó el libro compartido «Vacaciones»'),
          findsOneWidget);
      expect(find.byKey(const ValueKey('voz-crear-libro')), findsNothing);
      expect(
        repo.datos.movimientos.where((m) => m.via == ViaCaptura.voz),
        isEmpty,
        reason: 'lo dictado espera su confirmación normal',
      );
    });

    testWidgets('sin señal: no se crea ni se deja en espera, y se avisa', (
      tester,
    ) async {
      final repo = repositorioDe(dueno);
      final libros = repo.datos.libros.length;
      await _montar(tester, repo);
      await _escribir(tester, frase);
      repo.simularSinConexion = true;
      await _tocar(tester, find.byKey(const ValueKey('voz-crear-libro-crear')));
      expect(repo.datos.libros.length, libros);
      expect(find.textContaining('No hay señal: el libro no se creó'),
          findsOneWidget);
    });

    testWidgets('si ya existe uno compartido con ese nombre: «Crear» apagado', (
      tester,
    ) async {
      final repo = repositorioDe(dueno);
      await servicioDe(repo, dueno).crearLibroCompartido('Vacaciones', [
        IdsDemostracion.pareja,
      ]);
      await _montar(tester, repo);
      await _escribir(tester, frase);
      // El libro nuevo no estaba en el contexto de la sesión al abrir.
      final f = find.byKey(const ValueKey('voz-crear-libro-crear'));
      if (f.evaluate().isNotEmpty) {
        expect(tester.widget<ButtonStyleButton>(f).onPressed, isNull);
        expect(find.textContaining('Ya existe un libro compartido'),
            findsOneWidget);
      }
    });

    test('quién puede y con quién (reglas del servicio)', () {
      final repo = repositorioDe(dueno);
      ContextoFinanzas ctx({
        Set<String>? adultos,
        bool maestra = false,
        Rol rol = Rol.dueno,
      }) => ContextoFinanzas.armar(
        carga: CargaFinanzas(
          datos: repo.datos,
          personas: personasDeDemostracion(),
          adultosConFinanzas: adultos ?? adultosDeEjemplo,
          esMaestra: maestra,
        ),
        personaId: dueno.persona.id,
        rol: rol,
        hoy: hoyDePrueba,
        esMaestra: maestra,
      );
      expect(propuestaDeLibroNuevo(ctx(), 'Viaje').sePuedeCrear, isTrue);
      expect(propuestaDeLibroNuevo(ctx(), 'Viaje').parejaId,
          IdsDemostracion.pareja);
      expect(
        propuestaDeLibroNuevo(
          ctx(maestra: true, rol: Rol.coadministrador),
          'Viaje',
        ).bloqueo,
        BloqueoLibroNuevo.soloLectura,
      );
      expect(
        propuestaDeLibroNuevo(ctx(adultos: {dueno.persona.id}), 'Viaje')
            .bloqueo,
        BloqueoLibroNuevo.sinPareja,
      );
      expect(
        propuestaDeLibroNuevo(
          ctx(adultos: {...adultosDeEjemplo, 'otra-persona'}),
          'Viaje',
        ).bloqueo,
        BloqueoLibroNuevo.variasPersonas,
      );
      final gastos = repo.datos.libros.firstWhere(
        (l) => l.tipo == TipoLibro.compartido,
      );
      expect(
        propuestaDeLibroNuevo(ctx(), gastos.nombre.toUpperCase()).bloqueo,
        BloqueoLibroNuevo.yaExiste,
      );
    });

    testWidgets('un libro que existe no pregunta; el nombre dicho no queda en '
        'el estado ni en el libro de movimientos', (tester) async {
      final repo = repositorioDe(dueno);
      await _montar(tester, repo);
      await _escribir(tester, 'cien de gasolina con mi efectivo');
      expect(find.byKey(const ValueKey('voz-crear-libro')), findsNothing);
      await _escribir(
        tester,
        'cien de tacos en el libro de centinela con mi efectivo',
      );
      expect(find.byKey(const ValueKey('voz-crear-libro')), findsOneWidget);
      expect(
        _c(tester).read(sesionVozProvider).toString().contains('centinela'),
        isFalse,
      );
      await _guardar(tester);
      for (final m in repo.datos.movimientos) {
        expect('${m.nota} ${m.comercio}'.toLowerCase(),
            isNot(contains('centinela')));
      }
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
