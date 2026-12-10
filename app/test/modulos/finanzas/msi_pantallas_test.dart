// Pantallas de las compras a meses (MSI) de Finanzas: «Dar de baja el MSI», el
// aviso «Se guardó en cola» y el diálogo «No es de esta tarjeta» del vínculo de
// conciliación (D36, 10/dic/2026). Cada diálogo se prueba en sus estados y sus
// errores, en los cuatro estilos de día y de noche, a 360 dp con letra 2.0.
// Datos de ejemplo inventados (nunca cifras reales).
import 'package:finanzas_dominio/finanzas_dominio.dart'
    show
        ClaseDeuda,
        Cuenta,
        Deuda,
        Fecha,
        Movimiento,
        Msi,
        TipoMovimiento,
        notaVinculoMaxima;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/diseno/diseno.dart' show Estilo, montosVisiblesProvider;
import 'package:gravity/diseno/proveedores.dart' show RelojFijo;
import 'package:gravity/nucleo/sesion/servicio_sesion_demostracion.dart';
import 'package:gravity/modulos/finanzas/casos_uso/pagos_de_msi.dart';
import 'package:gravity/modulos/finanzas/casos_uso/servicio_fase2.dart';
import 'package:gravity/modulos/finanzas/datos/baja_msi.dart';
import 'package:gravity/modulos/finanzas/datos/demostracion.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_memoria.dart';
import 'package:gravity/modulos/finanzas/estado/proveedores.dart'
    show repositorioFinanzasProvider;
import 'package:gravity/modulos/finanzas/finanzas.dart' show SeccionFinanzas;
import 'package:gravity/modulos/finanzas/pantallas/conciliacion/dialogo_no_es_de_esta_tarjeta_msi.dart';
import 'package:gravity/modulos/finanzas/pantallas/fase2/aviso_msi_en_cola.dart';
import 'package:gravity/modulos/finanzas/pantallas/fase2/dialogo_baja_msi.dart';
import 'package:gravity/nucleo/contratos/dispositivo.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/conectividad/conectividad.dart'
    show NotificadorHayRed, hayRedProvider;

import '../../diseno/ayuda_estilos.dart';
import '../../app/ayuda_plataforma.dart' show montarApp;
import '../../diseno/ayuda_pruebas.dart' as ayuda;
import '../../diseno/bici/ayuda_bici.dart' show todosLosEstilos;
import '../../revision_calidad/ayuda_calidad.dart';
import 'ayuda_finanzas.dart';

const _libro = IdsDemostracion.libroDueno;
const _telefono = Size(360, 800);

final _pagosEjemplo = [
  const PagoParaAnular(id: 'p1', fechaTexto: '5 nov', centavos: 50000),
  const PagoParaAnular(
    id: 'p2',
    fechaTexto: '5 dic',
    centavos: 50000,
    concepto: 'Ajuste',
  ),
];

/// Monta una pantalla con un botón que abre [dialogo] y lo abre.
Future<void> _abrir(
  WidgetTester tester,
  Widget Function(BuildContext) dialogo, {
  Estilo? estilo,
  Brightness brillo = Brightness.light,
  Size tamano = const Size(900, 900),
  double escala = 1.0,
  bool hayRed = true,
}) async {
  ayuda.fijarVentana(tester, tamano);
  ayuda.fijarEscalaDeLetra(tester, escala);
  final home = Builder(
    builder: (context) => Scaffold(
      body: Center(
        child: ElevatedButton(
          key: const ValueKey('abrir'),
          onPressed: () => showDialog<void>(context: context, builder: dialogo),
          child: const Text('Abrir'),
        ),
      ),
    ),
  );
  await montarConEstilo(
    tester,
    home,
    estilo: estilo ?? todosLosEstilos.first,
    brillo: brillo,
    overrides: [if (!hayRed) hayRedProvider.overrideWith(_SinRed.new)],
  );
  // Con los montos a la vista para comprobar que se muestran.
  ProviderScope.containerOf(tester.element(find.byKey(const ValueKey('abrir'))))
      .read(montosVisiblesProvider.notifier)
      .fijar(true);
  await tester.tap(find.byKey(const ValueKey('abrir')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

class _SinRed extends NotificadorHayRed {
  @override
  bool build() => false;
}

Finder _llave(String k) => find.byKey(ValueKey(k));

bool _habilitado(WidgetTester tester, String llave) {
  final w = tester.widget(_llave(llave));
  if (w is FilledButton) return w.onPressed != null;
  if (w is TextButton) return w.onPressed != null;
  throw StateError('No es un botón: $llave');
}

/// Cuántas veces cabe el alto mínimo de 48 dp en la zona táctil de [llave].
void _esDe48(WidgetTester tester, String llave) {
  final tam = tester.getSize(_llave(llave));
  expect(tam.height, greaterThanOrEqualTo(48), reason: llave);
  expect(tam.width, greaterThanOrEqualTo(48), reason: llave);
}

Future<void> _escribirMotivo(WidgetTester tester, String texto) async {
  await tester.enterText(_llave('baja-msi-motivo'), texto);
  await tester.pump();
}

Future<void> _marcarEntiendo(WidgetTester tester) async {
  await tester.ensureVisible(_llave('baja-msi-entiendo'));
  await tester.tap(_llave('baja-msi-entiendo'));
  await tester.pump();
}

void main() {
  // ------------------------------------------------------------------------
  group('Dar de baja el MSI: estados y errores', () {
    Widget dialogo({
      Future<void> Function(String)? alDarDeBaja,
      Future<void> Function(PagoParaAnular)? alAnularPago,
      List<PagoParaAnular> pagos = const [],
      bool sinSenal = false,
    }) => DialogoBajaMsiVista(
      comercio: 'Tienda de ejemplo',
      detalle: '12 meses · 1 oct',
      pagos: pagos,
      sinSenal: sinSenal,
      alAnularPago: alAnularPago,
      alDarDeBaja: alDarDeBaja ?? (_) async {},
    );

    testWidgets('dice para qué sirve y que no es para pagar antes', (
      tester,
    ) async {
      await _abrir(tester, (_) => dialogo());
      expect(find.text('Dar de baja el MSI'), findsOneWidget);
      expect(find.textContaining('por error'), findsOneWidget);
      expect(
        find.textContaining('No sirve para pagarla antes'),
        findsOneWidget,
      );
      expect(find.textContaining('No se borra nada'), findsOneWidget);
      expect(_habilitado(tester, 'baja-msi-confirmar'), isFalse);
      expect(_llave('baja-msi-con-pagos'), findsNothing);
    });

    testWidgets('motivo de menos de 3 caracteres: error y sin botón', (
      tester,
    ) async {
      await _abrir(tester, (_) => dialogo());
      await _marcarEntiendo(tester);
      await _escribirMotivo(tester, 'ab');
      expect(find.textContaining('al menos 3 caracteres'), findsOneWidget);
      expect(_habilitado(tester, 'baja-msi-confirmar'), isFalse);
      // Solo espacios: no hay error (aún no escribe) y sigue sin botón.
      await _escribirMotivo(tester, '     ');
      expect(find.textContaining('al menos 3 caracteres'), findsNothing);
      expect(_habilitado(tester, 'baja-msi-confirmar'), isFalse);
    });

    testWidgets('el motivo no pasa de 200 caracteres', (tester) async {
      await _abrir(tester, (_) => dialogo());
      await _escribirMotivo(tester, 'Error de captura ' * 20);
      final campo = tester.widget<TextField>(_llave('baja-msi-motivo'));
      expect(campo.controller!.text.length, motivoBajaMsiMaximo);
    });

    testWidgets('sin la casilla de confirmación no se da de baja', (
      tester,
    ) async {
      await _abrir(tester, (_) => dialogo());
      await _escribirMotivo(tester, 'La capturé dos veces');
      expect(_habilitado(tester, 'baja-msi-confirmar'), isFalse);
      await _marcarEntiendo(tester);
      expect(_habilitado(tester, 'baja-msi-confirmar'), isTrue);
      await _marcarEntiendo(tester);
      expect(_habilitado(tester, 'baja-msi-confirmar'), isFalse);
    });

    testWidgets('confirma con el motivo limpio y cierra', (tester) async {
      String? recibido;
      await _abrir(
        tester,
        (_) => dialogo(alDarDeBaja: (m) async => recibido = m),
      );
      await _escribirMotivo(tester, '  La capturé dos veces  ');
      await _marcarEntiendo(tester);
      await tester.tap(_llave('baja-msi-confirmar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(recibido, 'La capturé dos veces');
      expect(_llave('baja-msi-confirmar'), findsNothing);
    });

    testWidgets('Cancelar cierra sin llamar al servidor', (tester) async {
      var llamadas = 0;
      await _abrir(
        tester,
        (_) => dialogo(alDarDeBaja: (_) async => llamadas++),
      );
      await tester.tap(_llave('baja-msi-cancelar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(llamadas, 0);
      expect(_llave('baja-msi-confirmar'), findsNothing);
    });

    testWidgets(
      'el servidor rechaza por pagos vivos: explica en español, sin texto '
      'crudo, y deja de ofrecer la baja',
      (tester) async {
        await _abrir(
          tester,
          (_) => dialogo(
            alDarDeBaja: (_) async =>
                throw const ErrorFinanzas(mensajeBajaMsiConPagos),
          ),
        );
        await _escribirMotivo(tester, 'Me equivoqué');
        await _marcarEntiendo(tester);
        await tester.tap(_llave('baja-msi-confirmar'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(_llave('baja-msi-con-pagos'), findsOneWidget);
        expect(find.text('Primero anula los pagos'), findsOneWidget);
        expect(
          find.textContaining('anula cada uno con su contraasiento'),
          findsOneWidget,
        );
        expect(
          find.textContaining('no anula pagos por su cuenta'),
          findsOneWidget,
        );
        // Sin lista local: dice dónde buscarlos.
        expect(_llave('baja-msi-sin-lista'), findsOneWidget);
        expect(_habilitado(tester, 'baja-msi-confirmar'), isFalse);
        for (final crudo in ['22023', 'Anúlalos', 'movimientos (pagos']) {
          expect(find.textContaining(crudo), findsNothing);
        }
        // Es un aviso, no un error en rojo: no hay mensaje de error aparte.
        expect(_llave('baja-msi-error'), findsNothing);
      },
    );

    testWidgets(
      'con pagos vivos a la vista: lista, acceso directo y sin baja',
      (tester) async {
        final anulados = <String>[];
        await _abrir(
          tester,
          (_) => dialogo(
            pagos: _pagosEjemplo,
            alAnularPago: (p) async => anulados.add(p.id),
          ),
        );
        expect(_llave('baja-msi-con-pagos'), findsOneWidget);
        expect(find.text('Pago del 5 nov'), findsOneWidget);
        expect(find.text('Ajuste del 5 dic'), findsOneWidget);
        expect(find.text(r'$500.00'), findsNWidgets(2));
        await _escribirMotivo(tester, 'La capturé dos veces');
        await _marcarEntiendo(tester);
        expect(_habilitado(tester, 'baja-msi-confirmar'), isFalse);
        await tester.ensureVisible(_llave('baja-msi-anular-p2'));
        await tester.tap(_llave('baja-msi-anular-p2'));
        await tester.pump();
        expect(anulados, ['p2']);
      },
    );

    testWidgets('sin permiso de escribir no hay acceso directo a anular', (
      tester,
    ) async {
      await _abrir(tester, (_) => dialogo(pagos: _pagosEjemplo));
      expect(_llave('baja-msi-con-pagos'), findsOneWidget);
      expect(_llave('baja-msi-anular-p1'), findsNothing);
    });

    for (final (codigo, mensaje) in [
      ('sin permiso', mensajeBajaMsiSinPermiso),
      ('libro archivado', mensajeBajaMsiArchivado),
      ('motivo', mensajeBajaMsiMotivo),
      ('id repetido', mensajeBajaMsiIdRepetido),
      ('sin conexión', ErrorFinanzas.conexion.mensaje),
    ]) {
      testWidgets('error del servidor ($codigo): mensaje propio en la ventana '
          'y se puede reintentar', (tester) async {
        var llamadas = 0;
        await _abrir(
          tester,
          (_) => dialogo(
            alDarDeBaja: (_) async {
              llamadas++;
              if (llamadas == 1) throw ErrorFinanzas(mensaje);
            },
          ),
        );
        await _escribirMotivo(tester, 'Me equivoqué');
        await _marcarEntiendo(tester);
        await tester.tap(_llave('baja-msi-confirmar'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(_llave('baja-msi-error'), findsOneWidget);
        expect(
          find.descendant(
            of: _llave('baja-msi-error'),
            matching: find.text(mensaje),
          ),
          findsOneWidget,
        );
        // Lo escrito se conserva y la baja sigue disponible.
        expect(_habilitado(tester, 'baja-msi-confirmar'), isTrue);
        await tester.tap(_llave('baja-msi-confirmar'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(llamadas, 2);
        expect(_llave('baja-msi-confirmar'), findsNothing);
      });
    }

    testWidgets('un error inesperado nunca muestra su texto', (tester) async {
      await _abrir(
        tester,
        (_) => dialogo(
          alDarDeBaja: (_) async => throw StateError('PGRST301 secreto'),
        ),
      );
      await _escribirMotivo(tester, 'Me equivoqué');
      await _marcarEntiendo(tester);
      await tester.tap(_llave('baja-msi-confirmar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('PGRST301'), findsNothing);
      expect(find.text(mensajeBajaMsiGenerico), findsOneWidget);
    });

    testWidgets('sin señal: lo dice y no deja dar de baja', (tester) async {
      await _abrir(tester, (_) => dialogo(sinSenal: true));
      expect(_llave('baja-msi-sin-senal'), findsOneWidget);
      await _escribirMotivo(tester, 'Me equivoqué');
      await _marcarEntiendo(tester);
      expect(_habilitado(tester, 'baja-msi-confirmar'), isFalse);
    });

    testWidgets('botones y casilla de al menos 48 dp', (tester) async {
      await _abrir(
        tester,
        (_) => dialogo(pagos: _pagosEjemplo, alAnularPago: (_) async {}),
        tamano: _telefono,
        escala: 2.0,
      );
      _esDe48(tester, 'baja-msi-cancelar');
      _esDe48(tester, 'baja-msi-confirmar');
      _esDe48(tester, 'baja-msi-anular-p1');
      expect(
        tester.getSize(_llave('baja-msi-entiendo')).height,
        greaterThanOrEqualTo(48),
      );
    });
  });

  // ------------------------------------------------------------------------
  group('Se guardó en cola', () {
    testWidgets('dice 24 horas, «Por revisar» y el abono, sin culpa', (
      tester,
    ) async {
      await _abrir(tester, (_) => const DialogoMsiEnCola());
      expect(find.text('Se guardó en cola'), findsOneWidget);
      expect(find.textContaining('hasta por 24 horas'), findsOneWidget);
      expect(find.textContaining('«Por revisar»'), findsOneWidget);
      expect(find.textContaining('abono'), findsOneWidget);
      expect(find.textContaining('puede pasar sola'), findsOneWidget);
      expect(find.textContaining('No tienes que hacer nada'), findsOneWidget);
      // Sin culpa ni cifras.
      for (final mal in ['error', 'falló', 'tu culpa', 'rechaz', r'$']) {
        expect(find.textContaining(mal), findsNothing, reason: mal);
      }
      await tester.tap(_llave('msi-en-cola-entendido'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(_llave('msi-en-cola-entendido'), findsNothing);
    });
  });

  // ------------------------------------------------------------------------
  group('No es de esta tarjeta (vínculo de MSI)', () {
    Widget dialogo({
      Future<void> Function(String?)? alConfirmar,
      bool sinSenal = false,
    }) => DialogoNoEsDeEstaTarjetaMsi(
      comercio: 'Tienda de ejemplo',
      alConfirmar: alConfirmar ?? (_) async {},
      sinSenal: sinSenal,
    );

    Future<void> nota(WidgetTester tester, String texto) async {
      await tester.enterText(_llave('no-es-de-tarjeta-nota'), texto);
      await tester.pump();
    }

    testWidgets('la nota es opcional: sin nota se confirma con null', (
      tester,
    ) async {
      var llamado = false;
      String? recibida = 'x';
      await _abrir(
        tester,
        (_) => dialogo(
          alConfirmar: (n) async {
            llamado = true;
            recibida = n;
          },
        ),
      );
      expect(find.text('No es de esta tarjeta'), findsOneWidget);
      expect(_habilitado(tester, 'no-es-de-tarjeta-confirmar'), isTrue);
      // Solo espacios cuenta como sin nota.
      await nota(tester, '    ');
      await tester.tap(_llave('no-es-de-tarjeta-confirmar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(llamado, isTrue);
      expect(recibida, isNull);
    });

    testWidgets('una nota de 1 a 120 letras se manda recortada', (
      tester,
    ) async {
      String? recibida;
      await _abrir(
        tester,
        (_) => dialogo(alConfirmar: (n) async => recibida = n),
      );
      await nota(tester, ' Es de otra tarjeta ');
      await tester.tap(_llave('no-es-de-tarjeta-confirmar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(recibida, 'Es de otra tarjeta');
    });

    testWidgets('una nota de exactamente 120 se acepta; de 121 no', (
      tester,
    ) async {
      await _abrir(tester, (_) => dialogo());
      await nota(tester, 'a' * notaVinculoMaxima);
      expect(_habilitado(tester, 'no-es-de-tarjeta-confirmar'), isTrue);
      expect(find.textContaining('admite hasta 120'), findsNothing);
      await nota(tester, 'a' * (notaVinculoMaxima + 1));
      expect(find.textContaining('admite hasta 120 letras'), findsOneWidget);
      expect(_habilitado(tester, 'no-es-de-tarjeta-confirmar'), isFalse);
      // No se recorta en silencio.
      final campo = tester.widget<TextField>(_llave('no-es-de-tarjeta-nota'));
      expect(campo.controller!.text.length, notaVinculoMaxima + 1);
    });

    testWidgets('error del servidor: mensaje en la ventana, sin cerrarla', (
      tester,
    ) async {
      await _abrir(
        tester,
        (_) => dialogo(
          alConfirmar: (_) async =>
              throw const ErrorFinanzas('Ese vínculo ya no existe.'),
        ),
      );
      await nota(tester, 'Otra tarjeta');
      await tester.tap(_llave('no-es-de-tarjeta-confirmar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(_llave('no-es-de-tarjeta-error'), findsOneWidget);
      expect(find.text('Ese vínculo ya no existe.'), findsOneWidget);
      expect(_habilitado(tester, 'no-es-de-tarjeta-confirmar'), isTrue);
      expect(find.text('Otra tarjeta'), findsOneWidget);
    });

    testWidgets('un error inesperado nunca muestra su texto', (tester) async {
      await _abrir(
        tester,
        (_) => dialogo(alConfirmar: (_) async => throw StateError('PGRST999')),
      );
      await tester.tap(_llave('no-es-de-tarjeta-confirmar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('PGRST999'), findsNothing);
      expect(find.text(mensajeNoEsDeEstaTarjetaGenerico), findsOneWidget);
    });

    testWidgets('sin señal no se puede guardar', (tester) async {
      await _abrir(tester, (_) => dialogo(sinSenal: true));
      expect(_llave('no-es-de-tarjeta-sin-senal'), findsOneWidget);
      expect(_habilitado(tester, 'no-es-de-tarjeta-confirmar'), isFalse);
    });

    testWidgets('Cancelar no guarda nada y botones de 48 dp', (tester) async {
      var llamadas = 0;
      await _abrir(
        tester,
        (_) => dialogo(alConfirmar: (_) async => llamadas++),
        tamano: _telefono,
        escala: 2.0,
      );
      _esDe48(tester, 'no-es-de-tarjeta-cancelar');
      _esDe48(tester, 'no-es-de-tarjeta-confirmar');
      await tester.tap(_llave('no-es-de-tarjeta-cancelar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(llamadas, 0);
      expect(_llave('no-es-de-tarjeta-confirmar'), findsNothing);
    });

    test('la nota limpia y su validez', () {
      expect(notaDeVinculoLimpia('  '), isNull);
      expect(notaDeVinculoLimpia(' hola '), 'hola');
      expect(notaDeVinculoValida(''), isTrue);
      expect(notaDeVinculoValida('a' * 120), isTrue);
      expect(notaDeVinculoValida('a' * 121), isFalse);
      // Cuenta letras, no unidades de UTF-16.
      expect(notaDeVinculoValida('ñ' * 120), isTrue);
      expect(notaDeVinculoValida('😀' * 120), isTrue);
    });
  });

  // ------------------------------------------------------------------------
  // Los cuatro estilos, de día y de noche, a 360 dp con letra 2.0.
  group('Los cuatro estilos de día y de noche, 360 dp y letra 2.0', () {
    test('hay cuatro estilos', () {
      expect(todosLosEstilos.map((e) => e.id).toSet(), hasLength(4));
    });

    final maquetas = <String, Widget Function()>{
      'baja': () => DialogoBajaMsiVista(
        comercio: 'Tienda de ejemplo con un nombre bastante largo',
        detalle: '12 meses · 1 oct',
        alDarDeBaja: (_) async {},
      ),
      'baja con pagos': () => DialogoBajaMsiVista(
        comercio: 'Tienda de ejemplo',
        pagos: _pagosEjemplo,
        alAnularPago: (_) async {},
        alDarDeBaja: (_) async {},
      ),
      'baja sin señal': () => DialogoBajaMsiVista(
        comercio: 'Tienda de ejemplo',
        sinSenal: true,
        alDarDeBaja: (_) async {},
      ),
      'baja con error': () => DialogoBajaMsiVista(
        comercio: 'Tienda de ejemplo',
        alDarDeBaja: (_) async =>
            throw const ErrorFinanzas(mensajeBajaMsiSinPermiso),
      ),
      'en cola': () => const DialogoMsiEnCola(),
      'no es de esta tarjeta': () => DialogoNoEsDeEstaTarjetaMsi(
        comercio: 'Tienda de ejemplo',
        alConfirmar: (_) async {},
      ),
      'no es de esta tarjeta con error': () => DialogoNoEsDeEstaTarjetaMsi(
        comercio: 'Tienda de ejemplo',
        alConfirmar: (_) async => throw const ErrorFinanzas(
          'No hay conexión: este cambio necesita señal.',
        ),
      ),
    };

    for (final estilo in todosLosEstilos) {
      for (final brillo in Brightness.values) {
        for (final e in maquetas.entries) {
          testWidgets('${estilo.id} ${brillo.name} · ${e.key}', (tester) async {
            final desbordes = await ayuda.recolectarDesbordes(() async {
              await _abrir(
                tester,
                (_) => e.value(),
                estilo: estilo,
                brillo: brillo,
                tamano: _telefono,
                escala: 2.0,
              );
              // Lleva el diálogo a su estado con error si lo tiene.
              if (e.key.endsWith('con error')) {
                final motivo = _llave('baja-msi-motivo');
                if (motivo.evaluate().isNotEmpty) {
                  await tester.enterText(motivo, 'Me equivoqué');
                  await tester.pump();
                  await _marcarEntiendo(tester);
                  await tester.tap(_llave('baja-msi-confirmar'));
                } else {
                  await tester.tap(_llave('no-es-de-tarjeta-confirmar'));
                }
                await tester.pump();
                await tester.pump(const Duration(milliseconds: 300));
                expect(
                  find.byWidgetPredicate(
                    (w) =>
                        w.key == const ValueKey('baja-msi-error') ||
                        w.key == const ValueKey('no-es-de-tarjeta-error'),
                  ),
                  findsOneWidget,
                );
              }
            });
            expect(desbordes, isEmpty, reason: desbordes.join('\n'));
            expect(tester.takeException(), isNull);
          });
        }
      }
    }

    // Contraste del texto y zonas táctiles de 48 dp en cada estilo.
    for (final estilo in todosLosEstilos) {
      for (final brillo in Brightness.values) {
        for (final e in maquetas.entries) {
          testWidgets(
            '${estilo.id} ${brillo.name} · ${e.key} · accesibilidad',
            (tester) async {
              final handle = tester.ensureSemantics();
              await _abrir(
                tester,
                (_) => e.value(),
                estilo: estilo,
                brillo: brillo,
                tamano: const Size(412, 900),
              );
              await expectLater(
                tester,
                meetsGuideline(androidTapTargetGuideline),
              );
              await expectLater(
                tester,
                meetsGuideline(labeledTapTargetGuideline),
              );
              await expectLater(tester, meetsGuideline(textContrastGuideline));
              handle.dispose();
            },
          );
        }
      }
    }
  });

  // ------------------------------------------------------------------------
  group('con el servicio y el libro en memoria', () {
    Future<(RepositorioFinanzasEnMemoria, Msi)> sembrar(
      WidgetTester tester, {
      bool conPago = false,
    }) async {
      final repo = await montarFinanzasConTamano(
        tester,
        dispositivo: TipoDispositivo.telefono,
        tamano: _telefono,
        escalaDeLetra: 1.0,
      );
      final base = servicioDe(repo, sesionDe(Rol.dueno));
      final svc = ServicioDeudasAhorro(base);
      final msi = await svc.crearMsi(
        libroId: _libro,
        comercio: 'Tienda de ejemplo',
        total: 600000,
        meses: 12,
        fechaCompra: Fecha(2026, 10, 1),
        diaPago: 5,
      );
      if (conPago) {
        final origen = repo.datos
            .cuentasDe(_libro)
            .firstWhere((c) => c.clase.name == 'activo');
        await svc.pagarDeuda(
          deudaId: msi.deudaId,
          cuentaOrigenId: origen.id,
          monto: 50000,
        );
      }
      return (repo, msi);
    }

    testWidgets('pagosVivosDeMsi lista solo lo que impide la baja', (
      tester,
    ) async {
      final (repo, msi) = await sembrar(tester, conPago: true);
      final vivos = pagosVivosDeMsi(repo.datos, msi);
      expect(vivos, hasLength(1));
      expect(vivos.single.tipo, TipoMovimiento.pagoDeuda);
      // Anulado el pago, ya no hay nada vivo.
      final base = servicioDe(repo, sesionDe(Rol.dueno));
      await base.anular(vivos.single.id, motivo: 'Lo pagué por error');
      expect(pagosVivosDeMsi(repo.datos, msi), isEmpty);
    });

    testWidgets(
      'desde Deudas: con un pago vivo explica, lleva a anularlo y luego da de '
      'baja',
      (tester) async {
        final (repo, msi) = await sembrar(tester, conPago: true);
        await irA(tester, SeccionFinanzas.deudas.ruta);
        final boton = _llave('baja-msi-${msi.id}');
        await tester.scrollUntilVisible(
          boton,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(boton);
        await tester.pump();
        _esDe48(tester, 'baja-msi-${msi.id}');
        await tester.tap(boton);
        await avanzar(tester);
        // Hay un pago vivo: explicación con su acceso directo.
        expect(_llave('baja-msi-con-pagos'), findsOneWidget);
        expect(find.textContaining('Pago del'), findsOneWidget);
        await _escribirMotivo(tester, 'Me equivoqué al capturarla');
        await _marcarEntiendo(tester);
        expect(_habilitado(tester, 'baja-msi-confirmar'), isFalse);

        // Acceso directo: anular el pago con su motivo.
        final anular = find.textContaining('Anular este pago');
        await tester.ensureVisible(anular);
        await tester.tap(anular);
        await avanzar(tester);
        await tester.enterText(
          find.byKey(const ValueKey('finanzas-dialogo-texto')),
          'Lo pagué por error',
        );
        await tester.pump();
        await tester.tap(find.widgetWithText(FilledButton, 'Anular'));
        await avanzar(tester);

        // Sin pagos vivos: ya se puede dar de baja.
        expect(_llave('baja-msi-con-pagos'), findsNothing);
        expect(_habilitado(tester, 'baja-msi-confirmar'), isTrue);
        await tester.tap(_llave('baja-msi-confirmar'));
        await avanzar(tester);
        expect(_llave('baja-msi-confirmar'), findsNothing);
        expect(
          repo.datos.msi.singleWhere((m) => m.id == msi.id).activo,
          isFalse,
        );
        final deuda = repo.datos.deudas.singleWhere((d) => d.id == msi.deudaId);
        expect(deuda.clase, ClaseDeuda.msi);
        expect(deuda.activa, isFalse);
      },
    );

    testWidgets('quien solo lee no ve «Dar de baja el MSI»', (tester) async {
      final repoDueno = repositorioDe(sesionDe(Rol.dueno));
      addTearDown(repoDueno.cerrar);
      final svc = ServicioDeudasAhorro(
        servicioDe(repoDueno, sesionDe(Rol.dueno)),
      );
      final msi = await svc.crearMsi(
        libroId: _libro,
        comercio: 'Tienda de ejemplo',
        total: 600000,
        meses: 12,
        fechaCompra: Fecha(2026, 10, 1),
        diaPago: 5,
      );
      expect(msi.id, isNotEmpty);
      final repo = await montarFinanzasConTamano(
        tester,
        dispositivo: TipoDispositivo.telefono,
        tamano: _telefono,
        rol: Rol.familiar,
      );
      await irA(tester, SeccionFinanzas.deudas.ruta);
      expect(find.textContaining('Dar de baja el MSI'), findsNothing);
      expect(repo.datos.msi, isEmpty);
    });
  });

  // ------------------------------------------------------------------------
  group('crear un MSI: aviso «Se guardó en cola»', () {
    Future<void> abrirFormularioDeMsi(
      WidgetTester tester,
      RepositorioFinanzasEnMemoria repo,
    ) async {
      // La lista de Deudas solo ofrece «Compra a meses» si ya hay una deuda.
      await ServicioDeudasAhorro(servicioDe(repo, sesionDe(Rol.dueno)))
          .crearMsi(
            libroId: _libro,
            comercio: 'Tienda de ejemplo',
            total: 600000,
            meses: 12,
            fechaCompra: Fecha(2026, 10, 1),
            diaPago: 5,
          );
      tester.platformDispatcher.textScaleFactorTestValue = 1.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await montarApp(
        tester,
        dispositivo: TipoDispositivo.laptop,
        sesion: ServicioSesionDemostracion(inicial: sesionDe(Rol.dueno)),
        reloj: RelojFijo(DateTime(2026, 10, 20, 10)),
        extras: [repositorioFinanzasProvider.overrideWithValue(repo)],
      );
      tester.view.physicalSize = const Size(1400, 1800);
      await tester.pump();
      await avanzar(tester);
      await irA(tester, SeccionFinanzas.deudas.ruta);
      await tester.ensureVisible(_llave('deudas-nuevo-msi'));
      await tester.tap(_llave('deudas-nuevo-msi'));
      await avanzar(tester);
      await tester.enterText(_llave('msi-comercio'), 'Otra tienda');
      final total = find.descendant(
        of: _llave('msi-total'),
        matching: find.byType(TextFormField),
      );
      await tester.enterText(total, '6000');
      await tester.pump();
    }

    testWidgets('si la compra queda en la cola, se avisa', (tester) async {
      final repo = _RepoQueEncola(repositorioDe(sesionDe(Rol.dueno)));
      addTearDown(repo.cerrar);
      await abrirFormularioDeMsi(tester, repo);
      await tester.ensureVisible(_llave('dialogo-guardar'));
      await tester.tap(_llave('dialogo-guardar'));
      await avanzar(tester);
      expect(repo.llamadas, 2); // la de siembra y la del formulario
      expect(_llave('aviso-msi-en-cola'), findsOneWidget);
      expect(find.textContaining('hasta por 24 horas'), findsOneWidget);
      await tester.tap(_llave('msi-en-cola-entendido'));
      await avanzar(tester);
      expect(_llave('aviso-msi-en-cola'), findsNothing);
    });

    testWidgets('si la compra ya está en el servidor, no hay aviso', (
      tester,
    ) async {
      final repo = repositorioDe(sesionDe(Rol.dueno));
      addTearDown(repo.cerrar);
      await abrirFormularioDeMsi(tester, repo);
      await tester.ensureVisible(_llave('dialogo-guardar'));
      await tester.tap(_llave('dialogo-guardar'));
      await avanzar(tester);
      expect(repo.datos.msi, hasLength(2));
      expect(_llave('aviso-msi-en-cola'), findsNothing);
    });
  });
}

/// Un repositorio que hace lo de siempre pero dice que la compra a meses quedó
/// en la cola (sin señal, o el servidor aún no la deja pasar).
class _RepoQueEncola extends RepositorioFinanzasEnMemoria {
  _RepoQueEncola(RepositorioFinanzasEnMemoria base)
    : super(
        datos: base.datos,
        personaId: IdsDemostracion.dueno,
        personas: {...personasDeDemostracion()},
        adultosConFinanzas: adultosDeEjemplo,
        reloj: () => ahoraDePrueba,
      );

  int llamadas = 0;

  @override
  Future<ResultadoEscritura> crearMsiCompleto({
    required Cuenta cuentaPasivo,
    required Deuda deuda,
    required Msi msi,
    Movimiento? apertura,
  }) async {
    llamadas++;
    await super.crearMsiCompleto(
      cuentaPasivo: cuentaPasivo,
      deuda: deuda,
      msi: msi,
      apertura: apertura,
    );
    return ResultadoEscritura.enCola;
  }
}
