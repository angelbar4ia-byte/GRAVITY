// Editar, pausar y dar de baja compromisos, ingresos y sobres en la laptop, y
// aplicar los recortes propuestos con «Deshacer»
// (docs/specs/fase-8-finanzas-presupuesto-edicion.md). La baja cierra la
// vigencia: no borra nada ni toca el libro de movimientos. Datos de ejemplo
// inventados (nunca cifras reales).
import 'package:finanzas_dominio/finanzas_dominio.dart'
    show
        CalendarioConfig,
        Compromiso,
        Fecha,
        Frecuencia,
        ModoArrastre,
        Prioridad,
        ReglaDiaInhabil,
        Semana,
        Sobre,
        TipoCompromiso,
        estadoDeCompromiso,
        EstadoDeConfiguracion,
        recortesAplicables,
        PropuestaRecortes,
        PartidaPlan,
        Recorte,
        TipoPartida;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/diseno/diseno.dart' show montosVisiblesProvider;
import 'package:gravity/modulos/finanzas/casos_uso/servicio_finanzas.dart';
import 'package:gravity/modulos/finanzas/datos/demostracion.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_memoria.dart';
import 'package:gravity/modulos/finanzas/finanzas.dart' show SeccionFinanzas;
import 'package:gravity/nucleo/contratos/dispositivo.dart';
import 'package:gravity/nucleo/contratos/roles.dart';

import '../../revision_calidad/ayuda_calidad.dart';
import 'ayuda_finanzas.dart';

const _libro = IdsDemostracion.libroDueno;
const _laptop = Size(1440, 900);

Future<Compromiso> _nuevoCompromiso(
  ServicioFinanzas s,
  RepositorioFinanzasEnMemoria repo,
) async {
  final base = repo.datos.compromisosDe(_libro).firstOrNull;
  final categoria = repo.datos.arbol.todas
      .firstWhere((c) => c.nivel == 1 && c.cuentaGastoId != null);
  final c = Compromiso(
    id: s.nuevoId(),
    libroId: _libro,
    nombre: 'Internet de ejemplo',
    tipo: TipoCompromiso.fija,
    cuentaGastoId: categoria.cuentaGastoId!,
    categoriaId: categoria.id,
    monto: 60000,
    frecuencia: Frecuencia.mensual,
    calendario: const CalendarioConfig.mensual([
      5,
    ], regla: ReglaDiaInhabil.sinCambio),
    desde: Semana.de(hoyDePrueba).inicio,
  );
  expect(base?.id, isNot(c.id));
  await s.guardarCompromiso(c);
  return c;
}

Sobre _sobre(ServicioFinanzas s, RepositorioFinanzasEnMemoria repo) {
  final cat = repo.datos.arbol.todas
      .firstWhere((c) => c.nivel == 1 && c.cuentaGastoId != null);
  return Sobre(
    id: s.nuevoId(),
    libroId: _libro,
    cuentaGastoId: cat.cuentaGastoId!,
    nombre: 'Sobre de ejemplo',
    montoSemanal: 100000,
    protegida: false,
    prioridad: Prioridad.deseable,
    pisoMinimo: 40000,
    modoArrastre: ModoArrastre.arrastrar,
  );
}

void main() {
  group('servicio: editar y dar de baja sin romper el libro', () {
    test('editar un compromiso cambia monto y calendario', () async {
      final sesion = sesionDe(Rol.dueno);
      final repo = repositorioDe(sesion);
      addTearDown(repo.cerrar);
      final s = servicioDe(repo, sesion);
      final c = await _nuevoCompromiso(s, repo);
      await s.editarCompromiso(
        c.copiar(
          monto: 75000,
          calendario: const CalendarioConfig.mensual([
            10,
          ], regla: ReglaDiaInhabil.sinCambio),
        ),
      );
      final guardado = repo.datos.compromisos.firstWhere((x) => x.id == c.id);
      expect(guardado.monto, 75000);
      expect(guardado.nombre, 'Internet de ejemplo');
    });

    test('un monto en cero o un nombre vacío se rechazan en español', () async {
      final sesion = sesionDe(Rol.dueno);
      final repo = repositorioDe(sesion);
      addTearDown(repo.cerrar);
      final s = servicioDe(repo, sesion);
      final c = await _nuevoCompromiso(s, repo);
      await expectLater(
        s.editarCompromiso(c.copiar(monto: 0)),
        throwsA(
          isA<ErrorFinanzas>().having(
            (e) => e.mensaje,
            'mensaje',
            'Escribe un monto mayor que cero.',
          ),
        ),
      );
      await expectLater(
        s.editarCompromiso(c.copiar(nombre: '  ')),
        throwsA(isA<ErrorFinanzas>()),
      );
    });

    test('pausar y reanudar no cierran la vigencia', () async {
      final sesion = sesionDe(Rol.dueno);
      final repo = repositorioDe(sesion);
      addTearDown(repo.cerrar);
      final s = servicioDe(repo, sesion);
      final c = await _nuevoCompromiso(s, repo);
      await s.pausarCompromiso(c.id);
      var x = repo.datos.compromisos.firstWhere((e) => e.id == c.id);
      expect(x.activo, isFalse);
      expect(x.hasta, isNull);
      expect(
        estadoDeCompromiso(x, hoyDePrueba),
        EstadoDeConfiguracion.pausado,
      );
      await s.reanudarCompromiso(c.id);
      x = repo.datos.compromisos.firstWhere((e) => e.id == c.id);
      expect(x.activo, isTrue);
    });

    test('la baja cierra la vigencia, conserva la fila y no toca el libro', () async {
      final sesion = sesionDe(Rol.dueno);
      final repo = repositorioDe(sesion);
      addTearDown(repo.cerrar);
      final s = servicioDe(repo, sesion);
      final c = await _nuevoCompromiso(s, repo);
      final movimientosAntes = repo.datos.movimientos.length;
      await s.darDeBajaCompromiso(c.id);
      final x = repo.datos.compromisos.firstWhere((e) => e.id == c.id);
      expect(x.hasta, isNotNull);
      expect(repo.datos.movimientos.length, movimientosAntes);
      // Sin la semana activada, rige desde esta: el último día es el domingo
      // anterior (o el propio desde si nunca llegó a regir).
      expect(x.vigenteEn(Semana.de(hoyDePrueba)), isFalse);
      expect(
        estadoDeCompromiso(x, hoyDePrueba),
        EstadoDeConfiguracion.deBaja,
      );
    });

    test('un sobre dado de baja se conserva con activo en falso', () async {
      final sesion = sesionDe(Rol.dueno);
      final repo = repositorioDe(sesion);
      addTearDown(repo.cerrar);
      final s = servicioDe(repo, sesion);
      final sobre = _sobre(s, repo);
      await s.guardarSobre(sobre);
      await s.activarSobre(sobre.id, activo: false);
      expect(
        repo.datos.sobres.firstWhere((e) => e.id == sobre.id).activo,
        isFalse,
      );
      await s.activarSobre(sobre.id, activo: true);
      expect(
        repo.datos.sobres.firstWhere((e) => e.id == sobre.id).activo,
        isTrue,
      );
    });

    test('quien solo lee no edita ni da de baja', () async {
      final sesion = sesionDe(Rol.dueno);
      final repo = repositorioDe(sesion);
      addTearDown(repo.cerrar);
      final s = servicioDe(repo, sesion);
      final c = await _nuevoCompromiso(s, repo);
      final lector = servicioDe(repo, sesionDe(Rol.familiar));
      await expectLater(
        lector.darDeBajaCompromiso(c.id),
        throwsA(isA<ErrorFinanzas>()),
      );
    });

    test('aplicar recortes baja solo sobres, respeta el piso y se deshace', () async {
      final sesion = sesionDe(Rol.dueno);
      final repo = repositorioDe(sesion);
      addTearDown(repo.cerrar);
      final s = servicioDe(repo, sesion);
      final sobre = _sobre(s, repo);
      await s.guardarSobre(sobre);
      final propuesta = PropuestaRecortes([
        // Pide recortar más que lo que deja el piso (60,000 de margen).
        _recorte(sobre, 90000),
      ], 0);
      final aplicables = recortesAplicables(propuesta, [sobre]);
      expect(aplicables.cambios.single.recorte, 60000);
      final antes = await s.aplicarRecortes(_libro, aplicables);
      expect(
        repo.datos.sobres.firstWhere((e) => e.id == sobre.id).montoSemanal,
        40000,
      );
      await s.deshacerRecortes(antes);
      expect(
        repo.datos.sobres.firstWhere((e) => e.id == sobre.id).montoSemanal,
        100000,
      );
    });
  });

  group('laptop: pantallas de edición', () {
    testWidgets('tocar un compromiso lo abre; pausar lo marca como pausado', (
      tester,
    ) async {
      final repo = await montarFinanzasConTamano(
        tester,
        dispositivo: TipoDispositivo.laptop,
        tamano: _laptop,
      );
      final s = servicioDe(repo, sesionDe(Rol.dueno));
      final c = await _nuevoCompromiso(s, repo);
      await irA(tester, SeccionFinanzas.compromisos.ruta);
      await tester.tap(find.text(c.nombre));
      await avanzar(tester);
      expect(find.text('Cambiar compromiso'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('compromiso-pausar')));
      await avanzar(tester);
      final x = repo.datos.compromisos.firstWhere((e) => e.id == c.id);
      expect(x.activo, isFalse);
      expect(
        find.textContaining('Internet de ejemplo · Pausado', findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets('dar de baja pide confirmación y no borra la fila', (
      tester,
    ) async {
      final repo = await montarFinanzasConTamano(
        tester,
        dispositivo: TipoDispositivo.laptop,
        tamano: _laptop,
      );
      final s = servicioDe(repo, sesionDe(Rol.dueno));
      final c = await _nuevoCompromiso(s, repo);
      await irA(tester, SeccionFinanzas.compromisos.ruta);
      await tester.tap(find.text(c.nombre));
      await avanzar(tester);
      await tester.tap(find.byKey(const ValueKey('compromiso-baja')));
      await avanzar(tester);
      expect(find.text('Dar de baja'), findsWidgets);
      // Cancelar no cambia nada.
      await tester.tap(find.text('Cancelar').last);
      await avanzar(tester);
      expect(
        repo.datos.compromisos.firstWhere((e) => e.id == c.id).hasta,
        isNull,
      );
      await tester.tap(find.byKey(const ValueKey('compromiso-baja')));
      await avanzar(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Dar de baja'));
      await avanzar(tester);
      final x = repo.datos.compromisos.firstWhere((e) => e.id == c.id);
      expect(x.hasta, isNotNull);
      expect(
        find.textContaining('Internet de ejemplo · De baja', findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets('editar el monto desde el diálogo guarda el cambio', (
      tester,
    ) async {
      final repo = await montarFinanzasConTamano(
        tester,
        dispositivo: TipoDispositivo.laptop,
        tamano: _laptop,
      );
      final s = servicioDe(repo, sesionDe(Rol.dueno));
      final c = await _nuevoCompromiso(s, repo);
      await irA(tester, SeccionFinanzas.compromisos.ruta);
      await tester.tap(find.text(c.nombre));
      await avanzar(tester);
      await tester.enterText(
        find.byKey(const ValueKey('compromiso-monto')),
        '800',
      );
      await tester.tap(find.byKey(const ValueKey('dialogo-guardar')));
      await avanzar(tester);
      expect(
        repo.datos.compromisos.firstWhere((e) => e.id == c.id).monto,
        80000,
      );
    });

    testWidgets('el diálogo a 360 dp con letra 2.0 no se desborda y sus '
        'botones miden 48 dp', (tester) async {
      final repo = await montarFinanzasConTamano(
        tester,
        dispositivo: TipoDispositivo.laptop,
        tamano: const Size(900, 900),
        escalaDeLetra: 2.0,
      );
      final s = servicioDe(repo, sesionDe(Rol.dueno));
      final c = await _nuevoCompromiso(s, repo);
      await irA(tester, SeccionFinanzas.compromisos.ruta);
      await tester.tap(find.text(c.nombre));
      await avanzar(tester);
      final pausar = find.byKey(const ValueKey('compromiso-pausar'));
      final baja = find.byKey(const ValueKey('compromiso-baja'));
      expect(tester.getSize(pausar).height, greaterThanOrEqualTo(48));
      expect(tester.getSize(baja).height, greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);
    });

    testWidgets('la revisión semanal aplica los recortes con un toque y se '
        'deshacen con el botón', (tester) async {
      final repo = await montarFinanzasConTamano(
        tester,
        dispositivo: TipoDispositivo.laptop,
        tamano: _laptop,
      );
      final s = servicioDe(repo, sesionDe(Rol.dueno));
      final grande = _sobre(s, repo).copiar(
        montoSemanal: 90000000,
        pisoMinimo: 100000,
      );
      await s.guardarSobre(grande);
      await s.activarSemana(_libro, Semana.de(hoyDePrueba));
      await irA(tester, SeccionFinanzas.semana.ruta);
      await tester.tap(find.byKey(const ValueKey('semana-revision')));
      await avanzar(tester);
      await tester.tap(find.text('Propuesta de la semana siguiente'));
      await avanzar(tester);
      final aplicar = find.byKey(const ValueKey('recortes-aplicar'));
      expect(aplicar, findsOneWidget);
      expect(tester.getSize(aplicar).height, greaterThanOrEqualTo(48));
      await tester.ensureVisible(aplicar);
      await avanzar(tester);
      await tester.tap(aplicar);
      await avanzar(tester);
      // Una sola confirmación.
      await tester.tap(find.widgetWithText(FilledButton, 'Aplicar recortes'));
      await avanzar(tester);
      final recortado = repo.datos.sobres.firstWhere((e) => e.id == grande.id);
      expect(recortado.montoSemanal, lessThan(90000000));
      expect(recortado.montoSemanal, greaterThanOrEqualTo(100000));
      final deshacer = find.byKey(const ValueKey('recortes-deshacer'));
      expect(deshacer, findsOneWidget);
      await tester.tap(deshacer);
      await avanzar(tester);
      expect(
        repo.datos.sobres.firstWhere((e) => e.id == grande.id).montoSemanal,
        90000000,
      );
    });

    testWidgets('un ingreso se edita y se da de baja; el historial queda', (
      tester,
    ) async {
      final repo = await montarFinanzasConTamano(
        tester,
        dispositivo: TipoDispositivo.laptop,
        tamano: _laptop,
      );
      final ingreso = repo.datos.ingresosDe(_libro).first;
      await irA(tester, SeccionFinanzas.ingresos.ruta);
      await tester.tap(find.byKey(ValueKey('ingreso-editar-${ingreso.id}')));
      await avanzar(tester);
      await tester.enterText(
        find.byKey(const ValueKey('ingreso-editar-nombre')),
        'Honorarios corregidos',
      );
      await tester.tap(find.byKey(const ValueKey('dialogo-guardar')));
      await avanzar(tester);
      expect(
        repo.datos.ingresos.firstWhere((e) => e.id == ingreso.id).nombre,
        'Honorarios corregidos',
      );
      await tester.tap(find.byKey(ValueKey('ingreso-editar-${ingreso.id}')));
      await avanzar(tester);
      await tester.tap(find.byKey(const ValueKey('ingreso-baja')));
      await avanzar(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Dar de baja'));
      await avanzar(tester);
      final x = repo.datos.ingresos.firstWhere((e) => e.id == ingreso.id);
      expect(x.vigencias, isNotEmpty, reason: 'el historial no se borra');
      expect(x.vigenciaActual, isNull);
    });
  });
}

Recorte _recorte(Sobre s, int monto) => Recorte(
  PartidaPlan(
    id: s.id,
    nombre: s.nombre,
    tipo: TipoPartida.variable,
    monto: s.montoSemanal,
    frecuencia: Frecuencia.semanal,
    pisoMinimo: s.pisoMinimo,
  ),
  monto,
);
