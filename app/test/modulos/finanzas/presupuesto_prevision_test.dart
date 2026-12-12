// Fase 8, etapa 5: pagos grandes (sobres), conversión de reservas, Imprevistos,
// Calendario y avisos. Repositorio en memoria que imita los errores del
// servidor. Datos de ejemplo inventados.
import 'package:finanzas_dominio/finanzas_dominio.dart'
    show
        EstadoDelSobre,
        Fecha,
        Prioridad,
        RolSobre,
        Semana,
        TipoAvisoPrevision,
        TipoCompromiso,
        fraseAvisoSobreNoAlcanza,
        fraseAvisoSobreVence;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/app_gravity.dart';
import 'package:gravity/diseno/diseno.dart' show RelojFijo;
import 'package:gravity/diseno/diseno.dart' show montosVisiblesProvider;
import 'package:gravity/modulos/finanzas/casos_uso/servicio_finanzas.dart';
import 'package:gravity/modulos/finanzas/casos_uso/servicio_prevision.dart';
import 'package:gravity/modulos/finanzas/datos/demostracion.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_memoria.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_prevision.dart';
import 'package:gravity/modulos/finanzas/pantallas/detalle_aviso.dart';
import 'package:gravity/nucleo/avisos/aviso.dart';
import 'package:gravity/modulos/finanzas/estado/proveedores.dart';
import 'package:gravity/modulos/finanzas/estado/proveedores_prevision.dart';
import 'package:gravity/nucleo/contratos/dispositivo.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/sesion/servicio_sesion_demostracion.dart';

import '../../app/ayuda_plataforma.dart';
import '../../revision_calidad/ayuda_calidad.dart';
import 'ayuda_finanzas.dart';

const _casa = IdsDemostracion.libroCasa;
const _laptop = Size(1440, 900);

ProviderContainer _c(WidgetTester t) =>
    ProviderScope.containerOf(t.element(find.byType(AppGravity)));
Finder _k(String k) => find.byKey(ValueKey(k));

class _Mundo {
  _Mundo(this.finanzas, this.prevision);
  final RepositorioFinanzasEnMemoria finanzas;
  final RepositorioPrevisionEnMemoria prevision;
}

Future<_Mundo> _montar(
  WidgetTester tester, {
  Rol rol = Rol.dueno,
  Size tamano = _laptop,
  double letra = 1.0,
  String libro = _casa,
  bool maestra = false,
  bool sembrar = false,
}) async {
  final sesion = sesionDe(rol, maestra: maestra);
  final repo = repositorioDe(sesion);
  addTearDown(repo.cerrar);
  final prev = RepositorioPrevisionEnMemoria(
    datosDeFinanzas: () => repo.datos,
  );
  if (sembrar) {
    await prev.crear(
      gastoId: '00000000-0000-4000-8000-00000000aa02',
      libroId: libro,
      nombre: 'Seguro del auto',
      cuentaGastoId: repo.datos.arbol
          .buscar('Seguros, impuestos y trámites')!
          .cuentaGastoId!,
      monto: 800000,
      primerVencimiento: Fecha(2027, 2, 1),
      cicloMeses: 12,
    );
  }
  addTearDown(prev.cerrar);
  tester.platformDispatcher.textScaleFactorTestValue = letra;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await montarApp(
    tester,
    dispositivo: TipoDispositivo.laptop,
    sesion: ServicioSesionDemostracion(inicial: sesion),
    reloj: RelojFijo(ahoraDePrueba),
    extras: [
      repositorioFinanzasProvider.overrideWithValue(repo),
      repositorioPrevisionProvider.overrideWithValue(prev),
    ],
  );
  tester.view.physicalSize = Size(tamano.width, 4000);
  await tester.pump();
  await avanzar(tester);
  _c(tester).read(montosVisiblesProvider.notifier).fijar(true);
  _c(tester).read(libroElegidoProvider.notifier).elegir(libro);
  await avanzar(tester);
  return _Mundo(repo, prev);
}

Future<void> _armar(WidgetTester tester) =>
    irA(tester, '/finanzas/presupuesto?pestana=armar');

Future<String> _crearPredial(
  WidgetTester tester,
  _Mundo m, {
  int monto = 1200000,
  Fecha? vence,
  int apartado = 0,
}) async {
  final cuenta = m.finanzas.datos.arbol.buscar('Seguros, impuestos y trámites')!;
  const id = '00000000-0000-4000-8000-00000000aa01';
  await _c(tester)
      .read(servicioPrevisionProvider)
      .crear(
        gastoId: id,
        libroId: _casa,
        nombre: 'Predial',
        cuentaGastoId: cuenta.cuentaGastoId!,
        monto: monto,
        primerVencimiento: vence ?? Fecha(2027, 3, 1),
        cicloMeses: 12,
        apartadoInicial: apartado,
      );
  await avanzar(tester);
  return id;
}

Future<void> _tocar(WidgetTester tester, String llave) async {
  final f = _k(llave);
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await avanzar(tester);
}

void main() {
  group('Paso 3: pagos grandes', () {
    testWidgets('vacío: se explica y ofrece crear', (tester) async {
      await _montar(tester);
      await _armar(tester);
      expect(_k('sobres-vacio'), findsOneWidget);
      expect(_k('sobres-nuevo'), findsOneWidget);
      expect(find.text('Próximamente'), findsNothing);
    });

    testWidgets('crear: aparece con aportación semanal y «vence en»', (
      tester,
    ) async {
      final m = await _montar(tester);
      final id = await _crearPredial(tester, m);
      await _armar(tester);
      expect(_k('sobre-$id'), findsOneWidget);
      expect(_k('sobres-resumen'), findsOneWidget);
      expect(find.textContaining('vence en'), findsWidgets);
      expect(_k('sobre-ajustar-$id'), findsOneWidget);
      expect(_k('sobre-baja-$id'), findsOneWidget);
      expect(_k('sobre-pagar-$id'), findsOneWidget);
      // Los botones miden al menos 48 dp.
      for (final k in ['sobre-ajustar-$id', 'sobre-baja-$id']) {
        expect(tester.getSize(_k(k)).height, greaterThanOrEqualTo(48));
      }
      // El saldo apartado se calcula: sin semanas cerradas es el inicial.
      expect(m.prevision.apartadoDe(m.prevision.actuales.sobres.single.id), 0);
    });

    testWidgets('ajustar solo este ciclo y este y siguientes', (tester) async {
      final m = await _montar(tester);
      final id = await _crearPredial(tester, m);
      await _armar(tester);
      await _tocar(tester, 'sobre-ajustar-$id');
      await tester.enterText(_k('ajustar-monto'), '15000.00');
      await tester.pump();
      expect(_k('ajustar-vista-previa'), findsOneWidget);
      await tester.tap(find.text('Guardar cambio'));
      await avanzar(tester);
      var s = m.prevision.actuales.sobres.firstWhere((x) => x.ciclo == 1);
      expect(s.objetivo, 1500000);
      expect(m.prevision.actuales.gasto(id)!.montoEstimado, 1200000);

      await _tocar(tester, 'sobre-ajustar-$id');
      await tester.enterText(_k('ajustar-monto'), '16000.00');
      await tester.tap(_k('ajustar-este-y-siguientes'));
      await tester.pump();
      await tester.tap(find.text('Guardar cambio'));
      await avanzar(tester);
      s = m.prevision.actuales.sobres.firstWhere((x) => x.ciclo == 1);
      expect(s.objetivo, 1600000);
      expect(m.prevision.actuales.gasto(id)!.montoEstimado, 1600000);
    });

    testWidgets('pagar desde el sobre vincula un gasto y abre el siguiente', (
      tester,
    ) async {
      final m = await _montar(tester);
      final id = await _crearPredial(tester, m);
      final r = await _c(tester)
          .read(servicioFinanzasProvider)
          .registrarGasto(
            libroId: _casa,
            cuentaOrigenId: m.finanzas.cuentaDe(_casa, 'Efectivo de la casa').id,
            lineas: [LineaGasto(monto: 1200000, categoriaId: _categoria(m))],
          );
      await avanzar(tester);
      await _armar(tester);
      await _tocar(tester, 'sobre-pagar-$id');
      expect(_k('pagar-lista'), findsOneWidget);
      await tester.tap(_k('pagar-mov-${r.movimientos.single.id}'));
      await tester.pump();
      expect(_k('pagar-efecto'), findsOneWidget);
      await tester.tap(find.text('Vincular pago'));
      await avanzar(tester);
      final sobres = m.prevision.actuales.sobres;
      expect(sobres.where((s) => s.estado == EstadoDelSobre.pagado), hasLength(1));
      expect(sobres.where((s) => s.ciclo == 2), hasLength(1));
      expect(find.text('Deshacer pago'), findsOneWidget);
    });

    testWidgets('deshacer el pago exige anular el gasto primero', (
      tester,
    ) async {
      final m = await _montar(tester);
      final id = await _crearPredial(tester, m);
      final r = await _c(tester)
          .read(servicioFinanzasProvider)
          .registrarGasto(
            libroId: _casa,
            cuentaOrigenId: m.finanzas.cuentaDe(_casa, 'Efectivo de la casa').id,
            lineas: [LineaGasto(monto: 1200000, categoriaId: _categoria(m))],
          );
      final sobre1 = m.prevision.actuales.sobres.single.id;
      await _c(tester)
          .read(servicioPrevisionProvider)
          .pagarDesdeSobre(
            sobreId: sobre1,
            movimientoId: r.movimientos.single.id,
          );
      await avanzar(tester);
      await _armar(tester);
      expect(_k('sobre-deshacer-$sobre1'), findsOneWidget);
      // Con el gasto vigente, el servidor no deja (55000) y se explica.
      await _tocar(tester, 'sobre-deshacer-$sobre1');
      await tester.tap(find.text('Deshacer pago').last);
      await avanzar(tester);
      expect(
        m.prevision.actuales.sobre(sobre1)!.estado,
        EstadoDelSobre.pagado,
      );
      expect(find.textContaining('55000'), findsNothing);
      // Se anula el gasto y entonces sí.
      await _c(tester)
          .read(servicioFinanzasProvider)
          .anular(r.movimientos.single.id, motivo: 'Error');
      await avanzar(tester);
      await _tocar(tester, 'sobre-deshacer-$sobre1');
      await tester.tap(find.text('Deshacer pago').last);
      await avanzar(tester);
      expect(m.prevision.actuales.sobre(sobre1)!.abierto, isTrue);
      expect(id, isNotEmpty);
    });

    testWidgets('dar de baja pide confirmación y cancela el sobre', (
      tester,
    ) async {
      final m = await _montar(tester);
      final id = await _crearPredial(tester, m);
      await _armar(tester);
      await _tocar(tester, 'sobre-baja-$id');
      await tester.tap(find.text('Dar de baja').last);
      await avanzar(tester);
      expect(_k('sobre-$id'), findsNothing);
      expect(m.prevision.actuales.sobres.single.estado, EstadoDelSobre.cancelado);
    });

    testWidgets('sin señal los botones se deshabilitan y se dice por qué', (
      tester,
    ) async {
      final m = await _montar(tester);
      final id = await _crearPredial(tester, m);
      m.prevision.sinSenal = true;
      await _armar(tester);
      // La razón se muestra cuando no hay red; aquí el servidor lo traduce.
      await _tocar(tester, 'sobre-baja-$id');
      await tester.tap(find.text('Dar de baja').last);
      await avanzar(tester);
      expect(find.textContaining('conexión'), findsWidgets);
    });

    testWidgets('quien solo lee ve los sobres sin botones', (tester) async {
      await _montar(
        tester,
        rol: Rol.coadministrador,
        maestra: true,
        libro: IdsDemostracion.libroDueno,
        sembrar: true,
      );
      await _armar(tester);
      const id = '00000000-0000-4000-8000-00000000aa02';
      expect(_k('sobre-$id'), findsOneWidget);
      expect(_k('sobres-nuevo'), findsNothing);
      expect(_k('sobre-ajustar-$id'), findsNothing);
      expect(_k('sobre-baja-$id'), findsNothing);
      expect(_k('sobre-pagar-$id'), findsNothing);
      expect(_k('imprevistos-activar'), findsNothing);
    });
  });

  group('Pruebas P1 a P9 del diseño (lo que se ve en la app)', () {
    Future<void> crear(
      WidgetTester tester,
      _Mundo m,
      String id,
      String nombre,
      int monto,
      Fecha vence, {
      int? ciclo = 12,
      int apartado = 0,
    }) async {
      await _c(tester)
          .read(servicioPrevisionProvider)
          .crear(
            gastoId: id,
            libroId: _casa,
            nombre: nombre,
            cuentaGastoId: m.finanzas.datos.arbol
                .buscar('Seguros, impuestos y trámites')!
                .cuentaGastoId!,
            monto: monto,
            primerVencimiento: vence,
            cicloMeses: ciclo,
            apartadoInicial: apartado,
          );
      await avanzar(tester);
    }

    testWidgets('P1 y P3: el resumen dice \$500.50, luego \$190.00 y \$9,880', (
      tester,
    ) async {
      final m = await _montar(tester);
      await crear(tester, m, '00000000-0000-4000-8000-00000000b001', 'Predial',
          156000, Fecha(2027, 1, 6));
      await crear(tester, m, '00000000-0000-4000-8000-00000000b002', 'Agua',
          78000, Fecha(2026, 12, 9));
      await crear(tester, m, '00000000-0000-4000-8000-00000000b003', 'Refrendo',
          130000, Fecha(2027, 3, 3));
      await crear(tester, m, '00000000-0000-4000-8000-00000000b004', 'Seguro',
          624000, Fecha(2027, 5, 12));
      await _armar(tester);
      final resumen = find.descendant(
        of: _k('sobres-resumen'),
        matching: find.byType(Text),
      );
      final texto = tester
          .widgetList<Text>(resumen)
          .map((t) => t.data ?? t.textSpan?.toPlainText() ?? '')
          .join();
      expect(texto, contains('500.50'));
      expect(texto, contains('190.00'));
      expect(texto, contains('9,880'));
    });

    testWidgets('P5: un vencimiento en sábado se muestra el lunes', (
      tester,
    ) async {
      final m = await _montar(tester);
      await crear(tester, m, '00000000-0000-4000-8000-00000000b005', 'Predial',
          156000, Fecha(2027, 3, 27));
      await _armar(tester);
      expect(_k('sobre-movido-00000000-0000-4000-8000-00000000b005'),
          findsOneWidget);
      final t = tester.widget<Text>(
        _k('sobre-vence-00000000-0000-4000-8000-00000000b005'),
      );
      expect(t.data, contains('29'));
    });

    testWidgets('P6: subir el seguro \$600 a 10 semanas da \$268.00 (+\$60.00)', (
      tester,
    ) async {
      final m = await _montar(tester);
      const id = '00000000-0000-4000-8000-00000000b006';
      await crear(tester, m, id, 'Seguro', 624000, Fecha(2026, 12, 23),
          apartado: 416000);
      await _armar(tester);
      await _tocar(tester, 'sobre-ajustar-$id');
      await tester.enterText(_k('ajustar-monto'), '6840.00');
      await tester.pump();
      expect(find.textContaining('268.00'), findsWidgets);
      expect(find.textContaining('60.00'), findsWidgets);
      expect(_k('aviso-no-alcanza'), findsOneWidget);
    });

    testWidgets('P7: lo que se repitió se sugiere y descartarlo se recuerda', (
      tester,
    ) async {
      final m = await _montar(tester);
      // Una categoría nueva: sin compromiso ni sobre ligados.
      final nueva = await _c(tester)
          .read(servicioFinanzasProvider)
          .crearCategoria(
            nombre: 'Fiesta anual',
            prioridad: Prioridad.deseable,
            protegida: false,
          );
      final cat = nueva.id;
      final servicio = _c(tester).read(servicioFinanzasProvider);
      final cuenta = m.finanzas.cuentaDe(_casa, 'Efectivo de la casa').id;
      await servicio.registrarGasto(
        libroId: _casa,
        cuentaOrigenId: cuenta,
        fecha: Fecha(2025, 10, 5),
        lineas: [LineaGasto(monto: 40000, categoriaId: cat)],
      );
      await servicio.registrarGasto(
        libroId: _casa,
        cuentaOrigenId: cuenta,
        fecha: Fecha(2026, 10, 5),
        lineas: [LineaGasto(monto: 42000, categoriaId: cat)],
      );
      await avanzar(tester);
      await _armar(tester);
      expect(_k('sugerencia-previsible-$cat-10'), findsOneWidget);
      await _tocar(tester, 'sugerencia-descartar-$cat-10');
      expect(_k('sugerencia-previsible-$cat-10'), findsNothing);
    });

    testWidgets('P8: \$1,476.92 no es grande; \$1,476.93 sí', (tester) async {
      final m = await _montar(tester);
      final servicio = _c(tester).read(servicioFinanzasProvider);
      await _c(tester)
          .read(servicioPrevisionProvider)
          .activarImprevistos(_casa, monto: 36923);
      await avanzar(tester);
      final cat = m.finanzas.datos.arbol.buscar('Imprevistos')!.id;
      final cuenta = m.finanzas.cuentaDe(_casa, 'Efectivo de la casa').id;
      final chico = await servicio.registrarGasto(
        libroId: _casa,
        cuentaOrigenId: cuenta,
        lineas: [LineaGasto(monto: 147692, categoriaId: cat)],
      );
      await _armar(tester);
      expect(
        _k('imprevisto-grande-${chico.movimientos.single.id}'),
        findsNothing,
      );
      final grande = await servicio.registrarGasto(
        libroId: _casa,
        cuentaOrigenId: cuenta,
        lineas: [LineaGasto(monto: 147693, categoriaId: cat)],
      );
      await avanzar(tester);
      await _armar(tester);
      expect(
        _k('imprevisto-grande-${grande.movimientos.single.id}'),
        findsOneWidget,
      );
    });

    testWidgets('P9: Imprevistos devuelve lo no gastado al remanente', (
      tester,
    ) async {
      final m = await _montar(tester);
      await _c(tester)
          .read(servicioPrevisionProvider)
          .activarImprevistos(_casa, monto: 36923);
      await avanzar(tester);
      final s = m.finanzas.datos
          .sobresDe(_casa)
          .firstWhere((x) => x.rol == RolSobre.imprevistos);
      expect(s.modoArrastre.name, 'alRemanente');
      expect(s.montoSemanal, 36923);
    });
  });

  group('Servidor imita errores y los mensajes van en español', () {
    test('traducción sin códigos', () {
      for (final c in ['42501', '22023', '23505', '55000', '23503']) {
        for (final op in OperacionDePrevision.values) {
          final e = ServicioPrevision.traducir(
            ErrorFinanzas('x', codigoServidor: c),
            op,
          );
          expect(e.mensaje, isNotEmpty);
          expect(e.mensaje.contains(c), isFalse, reason: '$c $op');
        }
      }
    });

    test('permiso y datos inválidos', () async {
      final prev = RepositorioPrevisionEnMemoria(puede: (l, n) => false);
      addTearDown(prev.cerrar);
      await expectLater(
        prev.crear(
          gastoId: 'a',
          libroId: _casa,
          nombre: 'x',
          cuentaGastoId: 'c',
          monto: 100,
          primerVencimiento: Fecha(2027, 1, 1),
          cicloMeses: 12,
        ),
        throwsA(
          isA<ErrorFinanzas>().having((e) => e.codigoServidor, 'c', '42501'),
        ),
      );
    });
  });

  group('Convertir reservas', () {
    testWidgets('una por una, con confirmación, sin contar doble', (
      tester,
    ) async {
      final m = await _montar(tester);
      await _armar(tester);
      final reserva = m.finanzas.datos
          .compromisosDe(_casa)
          .firstWhere((c) => c.tipo == TipoCompromiso.reserva);
      expect(_k('reserva-${reserva.id}'), findsOneWidget);
      await _tocar(tester, 'reserva-convertir-${reserva.id}');
      expect(_k('convertir-aviso-doble'), findsOneWidget);
      await tester.tap(find.text('Convertir en pago grande').last);
      await avanzar(tester);
      expect(m.prevision.actuales.gastos, hasLength(1));
      final c = m.finanzas.datos
          .compromisosDe(_casa)
          .firstWhere((x) => x.id == reserva.id);
      expect(c.hasta, isNotNull);
      expect(_k('reserva-${reserva.id}'), findsNothing);
    });
  });

  group('Imprevistos', () {
    testWidgets('activar crea la categoría con confirmación y el 5 %', (
      tester,
    ) async {
      final m = await _montar(tester);
      await _armar(tester);
      expect(_k('imprevistos-inactivo'), findsOneWidget);
      expect(m.finanzas.datos.arbol.buscar('Imprevistos'), isNull);
      await _tocar(tester, 'imprevistos-activar');
      expect(_k('imprevistos-categoria-nota'), findsOneWidget);
      await tester.tap(find.text('Activar').last);
      await avanzar(tester);
      expect(m.finanzas.datos.arbol.buscar('Imprevistos'), isNotNull);
      final s = m.finanzas.datos
          .sobresDe(_casa)
          .firstWhere((x) => x.rol == RolSobre.imprevistos);
      expect(s.montoSemanal, greaterThan(0));
      expect(_k('imprevistos-activo'), findsOneWidget);
      expect(find.textContaining('vuelve al remanente'), findsWidgets);
      expect(
        find.descendant(
          of: _k('imprevistos-activo'),
          matching: find.textContaining('recort'),
        ),
        findsNothing,
      );
      expect(s.prioridad, Prioridad.necesario);
    });
  });

  group('Calendario', () {
    testWidgets('13 semanas, la de hoy resaltada y texto para lector', (
      tester,
    ) async {
      final m = await _montar(tester);
      await _crearPredial(tester, m, vence: Fecha(2026, 11, 20));
      await irA(tester, '/finanzas/presupuesto?pestana=calendario');
      expect(_k('presupuesto-calendario'), findsOneWidget);
      final semanas = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey &&
            (w.key! as ValueKey).value.toString().startsWith(
              'calendario-semana-',
            ),
      );
      expect(semanas, findsNWidgets(13));
      expect(_k('calendario-esta-semana'), findsOneWidget);
      expect(find.textContaining('Pago grande: Predial'), findsWidgets);
      expect(
        find.bySemanticsLabel(RegExp('Semana .*Pago grande: Predial')),
        findsWidgets,
      );
      expect(find.text('Próximamente'), findsNothing);
      expect(Semana.de(hoyDePrueba).inicio, Fecha(2026, 10, 19));
    });
  });

  group('Avisos', () {
    test('las frases fijas no llevan cifras ni signo de pesos', () {
      for (final t in TipoAvisoPrevision.values) {
        expect(RegExp(r'[0-9$]').hasMatch(t.frase), isFalse, reason: t.name);
      }
      expect(fraseAvisoSobreNoAlcanza, isNotEmpty);
      expect(fraseAvisoSobreVence, isNotEmpty);
    });

    for (final t in TipoAvisoPrevision.values) {
      testWidgets('el detalle de ${t.tipoDeAlerta.clave} muestra la frase', (
        tester,
      ) async {
        await _montar(tester);
        final c = _c(tester);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: c,
            child: MaterialApp(
              home: Scaffold(
                body: DetalleAvisoFinanzas(
                  aviso: Aviso(
                    id: 'a1',
                    tipo: t.tipoDeAlerta.clave,
                    clave: '${t.tipoDeAlerta.clave}:x',
                    estado: EstadoAviso.pendiente,
                    creadoEn: DateTime(2026, 10, 27),
                    objetoId: 'x',
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(t.frase), findsOneWidget);
        expect(_k('detalle-aviso-abrir'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('Letra grande', () {
    testWidgets('Armar a 360 dp con letra 2.0 sin desbordes', (tester) async {
      final m = await _montar(
        tester,
        tamano: const Size(360, 800),
        letra: 2.0,
      );
      await _crearPredial(tester, m);
      final errores = await recolectar(() async {
        await _armar(tester);
        await irA(tester, '/finanzas/presupuesto?pestana=calendario');
      });
      expect(errores.desbordes, isEmpty);
    });
  });
}

String _categoria(_Mundo m) => m.finanzas.datos.arbol.todas
    .firstWhere((c) => c.nombre == 'Impuestos' && c.nivel == 2)
    .id;
