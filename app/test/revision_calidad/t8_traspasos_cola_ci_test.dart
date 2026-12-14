// Revisión de calidad · traspasos por voz, cola de propuestas y CI
// (docs/revisiones/fase-8-traspasos-cola-ci.md).
//
// La etiqueta `hallazgo` marca pruebas que fallan A PROPÓSITO: demuestran un
// defecto (se excluyen del CI con `--exclude-tags hallazgo`). Las demás son
// controles que hoy pasan. Reconocedor falso y servidor simulado: nada de esto
// prueba el micrófono real ni un Supabase real.
//
//   cd app && flock /tmp/flutter.lock flutter test test/revision_calidad/t8_traspasos_cola_ci_test.dart
//   cd app && flock /tmp/flutter.lock flutter test -t hallazgo test/revision_calidad/t8_traspasos_cola_ci_test.dart
import 'dart:async';
import 'dart:io';

import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/app_gravity.dart';
import 'package:gravity/app/pantallas/registros_atencion.dart'
    show descripcionRegistro;
import 'package:gravity/diseno/diseno.dart' as dis;
import 'package:gravity/modulos/finanzas/datos/fuente_tablas.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_memoria.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_supabase.dart'
    show tablasDeLaColaFinanzas;
import 'package:gravity/modulos/finanzas/datos/transferencias.dart';
import 'package:gravity/modulos/finanzas/estado/proveedores.dart';
import 'package:gravity/modulos/finanzas/estado/proveedores_transferencias.dart'
    show repositorioTransferenciasProvider;
import 'package:gravity/modulos/finanzas/voz/estado/proveedores_voz.dart';
import 'package:gravity/modulos/finanzas/voz/reconocedor/reconocedor_falso.dart';
import 'package:gravity/modulos/finanzas/voz/reconocedor/reconocedor_voz.dart';
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/cola/cola_sin_conexion.dart';
import 'package:gravity/nucleo/cola/enviador_supabase.dart';
import 'package:gravity/nucleo/cola/contrato_transferencias.dart' show motivoTransferenciaExpirada;
import 'package:gravity/nucleo/contratos/dispositivo.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/sesion/servicio_sesion_demostracion.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app/ayuda_plataforma.dart';
import '../modulos/finanzas/ayuda_finanzas.dart';
import '../nucleo/cola/servidor_transferencias_simulado.dart';
import 'ayuda_calidad.dart';

const _ana = 'ana';
const _cuenta = 'cta-debito';

ProviderContainer _c(WidgetTester t) =>
    ProviderScope.containerOf(t.element(find.byType(AppGravity)));

// ----------------------------------------------------------------- la cola

class _EnviadorQueSube implements Enviador {
  @override
  Future<ResultadoEnvio> enviar(PeticionEnvio peticion) async =>
      ResultadoEnvio.enviado;
}

/// Una fuente cuya lectura nunca termina (la red «conecta» pero no responde).
class _FuenteQueSeCuelga implements FuenteTablas {
  @override
  Future<List<Map<String, dynamic>>> leer(
    String tabla, {
    String columnas = '*',
  }) => Completer<List<Map<String, dynamic>>>().future;

  @override
  Future<void> guardar(
    String tabla,
    List<Map<String, Object?>> filas, {
    String conflicto = 'id',
    bool ignorarDuplicados = false,
  }) async {}

  @override
  Future<void> actualizar(
    String tabla,
    Map<String, Object?> cambios, {
    required Map<String, Object?> donde,
  }) async {}

  @override
  Future<void> borrar(
    String tabla, {
    required Map<String, Object?> donde,
  }) async {}

  @override
  Future<Object?> rpc(String funcion, Map<String, Object?> parametros) async =>
      null;
}

PropuestaTransferencia _propuesta(DateTime ahora, {String? id}) =>
    PropuestaTransferencia(
      id: id,
      ruta: RutaTransferencia.duenoACasa,
      cuentaOrigenId: _cuenta,
      montoCentavos: 123456,
      fecha: Fecha.deDateTime(ahora),
      subcuentaId: 'sub-luz',
      nota: '',
    );

// -------------------------------------------------------------- la pantalla

class _RepoQueFallaConUnError extends RepositorioTransferenciasEnMemoria {
  _RepoQueFallaConUnError()
    : super(personaId: 'x', duenoId: 'x', parejaId: 'y');

  @override
  Future<ResultadoPropuesta> enviarPropuesta(
    PropuestaTransferencia propuesta, {
    bool intentarYa = true,
  }) async {
    // Un fallo que NO es de Finanzas (por ejemplo, un error de la base local o
    // de la red): lleva texto técnico y datos del movimiento.
    throw StateError('fallo interno monto=${propuesta.montoCentavos} '
        'cuenta=${propuesta.cuentaOrigenId} id=${propuesta.id}');
  }
}

Future<RepositorioFinanzasEnMemoria> _montar(
  WidgetTester tester, {
  RepositorioTransferenciasEnMemoria? transferencias,
  double escala = 1.0,
  Size tamano = const Size(411, 850),
}) async {
  final s = sesionDe(Rol.dueno);
  final r = repositorioDe(s);
  addTearDown(r.cerrar);
  tester.platformDispatcher.textScaleFactorTestValue = escala;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await montarApp(
    tester,
    dispositivo: TipoDispositivo.telefono,
    sesion: ServicioSesionDemostracion(inicial: s),
    extras: [
      repositorioFinanzasProvider.overrideWithValue(r),
      if (transferencias != null)
        repositorioTransferenciasProvider.overrideWithValue(transferencias),
      reconocedorVozProvider.overrideWith(
        (ref) => ReconocedorFalso(
          puertaInicial: const ResultadoPuerta(PuertaVoz.noDisponibleAqui),
        ),
      ),
    ],
  );
  tester.view.physicalSize = tamano;
  _c(tester).read(dis.montosVisiblesProvider.notifier).fijar(true);
  await tester.pump();
  await abrirRegistroDelTelefono(tester, 'Registrar por voz');
  await tester.pump(const Duration(milliseconds: 600));
  return r;
}

Future<void> _decir(WidgetTester tester, String frase) async {
  final campo = find.byKey(const ValueKey('voz-campo-escribir'));
  if (campo.evaluate().isEmpty) {
    await tester.tap(find.byKey(const ValueKey('voz-alternar-escribir')));
    await tester.pump(const Duration(milliseconds: 300));
  }
  await tester.enterText(campo, frase);
  await tester.tap(find.byKey(const ValueKey('voz-enviar')));
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _tocar(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _elegirCuentaYSubcuenta(WidgetTester tester) async {
  final ops = find.byWidgetPredicate(
    (w) =>
        w.key is ValueKey &&
        '${(w.key as ValueKey).value}'.startsWith('traspaso-op-'),
  );
  if (ops.evaluate().isNotEmpty) await _tocar(tester, ops.first);
  final subs = find.byWidgetPredicate(
    (w) =>
        w.key is ValueKey &&
        '${(w.key as ValueKey).value}'.startsWith('traspaso-subcuenta-'),
  );
  await _tocar(tester, subs.first);
}

final _confirmar = find.byWidgetPredicate(
  (w) =>
      w.key is ValueKey &&
      '${(w.key as ValueKey).value}'.startsWith('traspaso-confirmar-'),
);

String _textoDeLosAvisos(WidgetTester tester) => [
  for (final t in tester.widgetList<Text>(
    find.descendant(of: find.byType(SnackBar), matching: find.byType(Text)),
  ))
    t.data ?? '',
].join(' | ');

void main() {
  // Con testWidgets en el mismo archivo el enlace de pruebas contesta 400 a
  // todo HTTP; el servidor simulado es real.
  setUpAll(() => HttpOverrides.global = null);

  // ===================================================================== COLA
  group('cola de la propuesta de transferencia', () {
    late ServidorTransferenciasSimulado servidor;
    late SupabaseClient cliente;
    late BaseLocal base;
    late DateTime ahora;
    late ColaSinConexion cola;
    late RepositorioTransferenciasSupabase repo;

    setUp(() async {
      ahora = DateTime(2026, 12, 11, 9);
      servidor = await ServidorTransferenciasSimulado.iniciar();
      servidor.cuentasDe[_ana] = {_cuenta};
      cliente = await servidor.cliente(_ana);
      base = BaseLocal.enMemoria();
      cola = ColaSinConexion(
        base: base,
        enviador: EnviadorSupabase(
          cliente,
          tablas: tablasDeLaColaFinanzas,
          reloj: () => ahora,
        ),
        reloj: () => ahora,
      );
      repo = RepositorioTransferenciasSupabase(
        FuenteTablasSupabase(() => cliente),
        cola: cola,
        personaId: _ana,
        hoy: () => Fecha.deDateTime(ahora),
      );
    });

    tearDown(() async {
      await cliente.dispose();
      await base.close();
      await servidor.cerrar();
    });

    test(
      'T-A1 sin señal, la propuesta no se rinde a las pocas horas: '
      'el plazo prometido es de 7 días, no de 20 intentos (~10 h)',
      () async {
        servidor.caido = true;
        final p = _propuesta(ahora);
        await repo.enviarPropuesta(p, intentarYa: false);
        // El teléfono sigue sin señal; la app abierta reintenta cada vez que
        // le toca (la espera crece hasta 30 min).
        for (var i = 0; i < 24; i++) {
          ahora = ahora.add(const Duration(minutes: 31));
          await cola.procesar();
        }
        final horas = ahora.difference(DateTime(2026, 12, 11, 9)).inHours;
        expect(horas, lessThan(24), reason: 'solo pasó medio día');
        final reg = (await cola.registros()).single;
        expect(
          reg.estado,
          EstadoPendiente.pendiente,
          reason: 'a las $horas h ya está en «Por revisar» '
              '(${reg.intentos} intentos, «${reg.ultimoError}») y el plazo decidido era de 7 días',
        );
      },
    );

    test(
      'T-A1 pasados los 7 días sin señal, la propuesta pasa a «Por revisar» '
      'con el texto fijo de la propuesta vencida',
      () async {
        servidor.caido = true;
        await repo.enviarPropuesta(_propuesta(ahora), intentarYa: false);
        ahora = ahora.add(const Duration(days: 7, minutes: 1));
        await cola.procesar();
        final reg = (await cola.registros()).single;
        expect(reg.estado, EstadoPendiente.rechazado);
        expect(reg.ultimoError, motivoTransferenciaExpirada);
      },
    );

    test(
      'T-A2 al agotar los intentos, el motivo que lee la persona es '
      'el texto técnico de la cola («Falló N veces…»), no un motivo fijo',
      () async {
        servidor.caido = true;
        await repo.enviarPropuesta(_propuesta(ahora), intentarYa: false);
        for (var i = 0; i < 24; i++) {
          ahora = ahora.add(const Duration(minutes: 31));
          await cola.procesar();
        }
        final reg = (await cola.registros()).single;
        expect(
          RegExp(r'\d').hasMatch(reg.ultimoError ?? ''),
          isFalse,
          reason: 'la persona lee: «${reg.ultimoError}»',
        );
        expect(reg.ultimoError ?? '', isNot(contains('Falló')));
      },
    );

    test(
      'T-M4 «Por revisar» nombra la propuesta con el código del tipo '
      '(finanzas.transferencia.proponer), no con palabras',
      () async {
        servidor.caido = true;
        await repo.enviarPropuesta(_propuesta(ahora), intentarYa: false);
        final reg = (await cola.registros()).single;
        expect(descripcionRegistro(reg), isNot(contains('finanzas.')));
      },
    );
  });

  test(
    'T-M5 enviarPropuesta no se cuelga si, ya subida, la lectura del '
    'estado real nunca contesta (la pantalla se queda en «guardando»)',
    () async {
      final base = BaseLocal.enMemoria();
      addTearDown(base.close);
      final cola = ColaSinConexion(
        base: base,
        enviador: _EnviadorQueSube(),
        reloj: () => DateTime(2026, 12, 11, 9),
      );
      final repo = RepositorioTransferenciasSupabase(
        _FuenteQueSeCuelga(),
        cola: cola,
        personaId: _ana,
        hoy: () => Fecha(2026, 12, 11),
      );
      // Un tope generoso: la espera de subida es de 1.5 s.
      await expectLater(
        repo
            .enviarPropuesta(_propuesta(DateTime(2026, 12, 11, 9)))
            .timeout(const Duration(seconds: 5)),
        completes,
      );
    },
  );

  // ================================================================= PANTALLA
  group('«Registrar por voz» · traspasos', () {
    testWidgets(
      'T-A3 un error que no es de Finanzas sale con texto fijo en español, '
      'sin monto, cuenta ni tipo de error',
      (tester) async {
        await _montar(tester, transferencias: _RepoQueFallaConUnError());
        await _decir(tester, 'aporté mil pesos a la casa');
        await _elegirCuentaYSubcuenta(tester);
        await _tocar(tester, _confirmar.first);
        final texto = _textoDeLosAvisos(tester);
        expect(texto, isNotEmpty, reason: 'debe avisar algo');
        expect(texto, isNot(contains('monto=')));
        expect(texto, isNot(contains('cuenta=')));
        expect(texto, isNot(contains('StateError')));
        expect(texto, isNot(contains('Bad state')));
        expect(texto, contains('No se pudo completar'));
      },
    );

    testWidgets(
      'T-A4 decir «deshacer» solo lleva el foco al botón «Deshacer»; el '
      'contraasiento exige el toque',
      (tester) async {
        final repo = await _montar(tester);
        await _decir(tester, 'cien de gasolina con mi efectivo');
        await tester.tap(find.byKey(const ValueKey('voz-guardar-todo')));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        final gasto = repo.datos.movimientos.firstWhere(
          (m) => m.via == ViaCaptura.voz && m.tipo == TipoMovimiento.gasto,
        );
        // El aviso «Guardado · Deshacer» tapa el botón de enviar: se espera a
        // que se vaya para que el toque del enviar no caiga sobre él.
        await tester.pump(const Duration(seconds: 7));
        await tester.pump(const Duration(seconds: 1));
        await _decir(tester, 'deshacer');
        expect(
          repo.datos.movimientos.where((m) => m.anulaA == gasto.id),
          isEmpty,
          reason: 'la voz no escribe: el contraasiento exige el toque',
        );
        final boton = find.byKey(const ValueKey('voz-deshacer'));
        expect(boton, findsOneWidget);
        expect(
          tester.widget<TextButton>(boton).focusNode?.hasFocus,
          isTrue,
          reason: 'el foco va al botón Deshacer',
        );
        expect(tester.getSize(boton).height, greaterThanOrEqualTo(48));
        await _tocar(tester, boton);
        expect(
          repo.datos.movimientos.where((m) => m.anulaA == gasto.id),
          hasLength(1),
          reason: 'con el toque sí se escribe el contraasiento',
        );
      },
    );

    for (final escala in [1.0, 2.0]) {
      testWidgets(
        'control: la tarjeta de traspaso a 360 dp y letra $escala no se '
        'desborda y sus botones miden 48 dp o más',
        (tester) async {
          await _montar(
            tester,
            escala: escala,
            tamano: const Size(360, 800),
          );
          await _decir(tester, 'aporté mil pesos a la casa');
          await tester.pump(const Duration(milliseconds: 300));
          final excepcion = tester.takeException();
          expect(
            excepcion == null || !esDesborde('$excepcion'),
            isTrue,
            reason: 'letra $escala: $excepcion',
          );
          final botones = [
            _confirmar,
            find.byWidgetPredicate(
              (w) =>
                  w.key is ValueKey &&
                  '${(w.key as ValueKey).value}'.startsWith('traspaso-quitar-'),
            ),
            find.byWidgetPredicate(
              (w) =>
                  w.key is ValueKey &&
                  '${(w.key as ValueKey).value}'.startsWith('traspaso-op-'),
            ),
          ];
          for (final b in botones) {
            for (final e in b.evaluate()) {
              final tam = tester.getSize(find.byWidget(e.widget).first);
              expect(tam.height, greaterThanOrEqualTo(47.9));
              expect(tam.width, greaterThanOrEqualTo(47.9));
            }
          }
        },
      );
    }
  });

  // ===================================================================== CI
  group('CI y manifiestos', () {
    final flujo = File('../.github/workflows/construir.yml');
    final manifiesto = File('android/app/src/main/AndroidManifest.xml');
    final manifiestoDebug = File('android/app/src/debug/AndroidManifest.xml');

    test('control: RECORD_AUDIO solo se declara en el manifiesto de depuración',
        () {
      final principal = manifiesto.readAsStringSync();
      expect(
        RegExp(r'<uses-permission[^>]*RECORD_AUDIO').hasMatch(principal),
        isFalse,
        reason: 'el comentario del manifiesto no cuenta, la etiqueta sí',
      );
      expect(
        manifiestoDebug.readAsStringSync(),
        contains('android.permission.RECORD_AUDIO'),
      );
      expect(File('android/app/src/profile/AndroidManifest.xml')
          .readAsStringSync()
          .contains('RECORD_AUDIO'), isFalse);
    });

    test('control: el define del dictado solo va con la compilación --debug',
        () {
      final lineas = flujo.readAsLinesSync().where(
        (l) => l.contains('GRAVITY_PRUEBA_DICTADO') && !l.trimLeft().startsWith('#'),
      );
      expect(lineas, isNotEmpty);
      for (final l in lineas) {
        expect(l, contains('--debug'));
      }
    });

    test('control: ningún paso de los trabajos de firma imprime secretos', () {
      final t = flujo.readAsStringSync();
      // Escribir `key.properties` (con redirección a archivo) es lo único permitido.
      final sueltos = t
          .split('\n')
          .where((l) => RegExp(r'echo[^\n]*\$(KS_|KEY_PASS|SUPABASE_ANON)').hasMatch(l))
          .where((l) => !l.contains('base64 -d >') && !l.contains('storePassword') && !l.contains('keyPassword'));
      expect(sueltos, isEmpty);
      expect(t.contains('set -x'), isFalse);
    });

    test(
      'T-M6 el CI no corre las pruebas de los paquetes de dominio '
      '(finanzas, alimentación, hábitos): la voz y el límite viven ahí',
      () {
        final t = flujo.readAsStringSync();
        expect(t, contains('dart test'));
      },
    );

    test(
      'T-B3 el paso «Compilar Windows» carga los secretos en su '
      'entorno en cualquier rama (la condición de rama solo está en el script)',
      () {
        final lineas = flujo.readAsLinesSync();
        final i = lineas.indexWhere((l) => l.contains('name: Compilar Windows'));
        expect(i, greaterThan(0));
        // Del paso hasta el siguiente guion de paso.
        final paso = <String>[];
        for (var k = i; k < lineas.length; k++) {
          if (k > i && lineas[k].startsWith('      - ')) break;
          paso.add(lineas[k]);
        }
        final texto = paso.join('\n');
        expect(texto, contains('secrets.SUPABASE_URL'));
        final condicionadoEnElEntorno = RegExp(
          r"SUPABASE_URL:\s*\$\{\{[^}]*github\.ref[^}]*secrets\.SUPABASE_URL",
        ).hasMatch(texto);
        final condicionDelPaso = paso.any((l) => l.trimLeft().startsWith('if:'));
        expect(
          condicionadoEnElEntorno || condicionDelPaso,
          isTrue,
          reason: 'los secretos entran al proceso de `flutter build` también '
              'desde un workflow_dispatch en una rama cualquiera',
        );
      },
    );
  });
}
