// Fase 8, Hábitos · Bicicleta (docs/specs/fase-8-habitos-bicicleta.md, 8 fila B6
// y 9, CA-B-27 y CA-B-32): la orden «abre la bici» y «qué toca el sábado en la
// bici». Solo navega: sin IA, sin leer salidas, kilómetros, rutas ni contacto,
// sin historial.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/bicicleta/acceso_bicicleta.dart'
    show DestinoBici, RutasBicicleta, destinoBiciDeRuta;
import 'package:gravity/app/navegacion.dart' show esRutaReservadaDeHabitos;
import 'package:gravity/app/pantallas_externas.dart'
    show consultaLocalHabitosProvider;
import 'package:gravity/app/sesion_efectiva.dart';
import 'package:gravity/modulos/gravity/conversacion/cliente_asistente.dart';
import 'package:gravity/modulos/gravity/conversacion/conversacion.dart';
import 'package:gravity/modulos/gravity/ordenes/barra_ordenes.dart';
import 'package:gravity/modulos/gravity/ordenes/catalogo_ordenes.dart';
import 'package:gravity/modulos/gravity/ordenes/interprete_ordenes.dart';
import 'package:gravity/modulos/gravity/ordenes/orden_bicicleta.dart';
import 'package:gravity/modulos/gravity/ordenes/orden_entrenamiento.dart';
import 'package:gravity/nucleo/contratos/dispositivo.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/nucleo/herramientas/herramientas.dart';

const _nombre = 'habitos.abrir_bicicleta';
const _entrenamiento = 'habitos.abrir_entrenamiento';

/// Un cliente de la IA que falla la prueba si alguien lo llama.
final class _ClienteQueNoDebeLlamarse implements ClienteAsistente {
  int llamadas = 0;

  @override
  Future<RespuestaAsistente> preguntar({
    required String mensaje,
    required String sesion,
    List<TurnoConversacion> historial = const [],
  }) async {
    llamadas++;
    throw StateError('La barra de órdenes no habla con la IA');
  }

  @override
  Future<Object?> sugerirRecetas(Map<String, Object?> contexto) async {
    llamadas++;
    throw StateError('La barra de órdenes no habla con la IA');
  }
}

InterpreteOrdenes _interprete(
  Rol rol, {
  bool esMaestra = false,
  TipoDispositivo? dispositivo = TipoDispositivo.telefono,
}) => InterpreteOrdenes(
  rol: rol,
  dispositivo: dispositivo,
  esMaestra: esMaestra,
  catalogo: catalogoDeOrdenes(),
);

String? _destino(ResultadoOrden r) => switch (r) {
  OrdenEntendida(:final destino) => destino.nombre,
  _ => null,
};

void main() {
  group('La herramienta', () {
    final h = herramientaAbrirBicicletaHabitos;

    test('es de Hábitos, solo local, de solo navegar y sin historial '
        '(CA-B-32)', () {
      expect(h.nombre, _nombre);
      expect(h.modulo, Modulo.habitos);
      expect(h.soloLocal, isTrue);
      expect(h.escribe, isFalse);
      expect(h.accion, Accion.leer);
      expect(h.pertenencia, Pertenencia.propia);
      expect(h.consulta, isFalse, reason: 'no lee nada de la bici');
      expect(h.hoja, isNull, reason: 'no abre ninguna hoja de registro');
      expect(h.guardaEnHistorial, isFalse);
      expect(h.ofreceASoloLectura, isFalse);
      expect(h.roles, {Rol.dueno, Rol.coadministrador, Rol.familiar});
      expect(h.dispositivos, isNull, reason: 'va en teléfono, tablet y laptop');
    });

    test('el destino es el de la especificación y no es una ruta reservada', () {
      expect(destinoBicicleta, '/habitos/bicicleta');
      expect(h.ruta, destinoBicicleta);
      expect(RutasDeHerramientas.hoyHabitos, isNot(destinoBicicleta));
      expect(destinoBicicleta, isNot(destinoEntrenamiento));
      // No pide PIN: lo que lleva FLAG_SECURE (rutas y contacto) vive en otras
      // pantallas y esta orden nunca las nombra.
      expect(esRutaReservadaDeHabitos(destinoBicicleta), isFalse);
      // Es la entrada B1 que declara plataforma (B3) y no una pantalla de
      // ubicación (B6 rutas, B8 contacto): la orden nunca lleva a ellas.
      expect(destinoBicicleta, RutasBicicleta.hoy);
      expect(destinoBiciDeRuta(destinoBicicleta), DestinoBici.hoy);
      expect(destinoBiciDeRuta(destinoBicicleta)!.llevaUbicacion, isFalse);
    });

    test('nombre, descripción y palabras clave no llevan cifras ni datos de '
        'ubicación', () {
      final cifras = RegExp(r'[\d$]');
      expect(cifras.hasMatch(h.nombre), isFalse);
      expect(cifras.hasMatch(h.descripcion), isFalse);
      for (final p in h.palabrasClave) {
        expect(cifras.hasMatch(p), isFalse, reason: p);
        expect(
          RegExp(
            r'ruta|ubicaci|coordenad|contacto|telefono|teléfono|domicilio|'
            r'kilometr|distancia|odometr|mantenimiento|lat\b|lon\b|geo|gps',
            caseSensitive: false,
          ).hasMatch(p),
          isFalse,
          reason: p,
        );
      }
    });

    test('el catálogo de la barra la trae una sola vez, pegada a Hábitos y '
        'junto al entrenamiento', () {
      final nombres = catalogoDeOrdenes().map((x) => x.nombre).toList();
      expect(nombres.where((n) => n == _nombre), hasLength(1));
      expect(nombres.where((n) => n == _entrenamiento), hasLength(1));
      final i = nombres.indexOf(_nombre);
      expect(catalogoDeOrdenes()[i - 1].modulo, Modulo.habitos);
      expect(nombres.indexOf(_entrenamiento), lessThan(i));
      // Lo demás del catálogo queda igual y en el mismo orden.
      const propias = {_nombre, _entrenamiento};
      expect(
        nombres.where((n) => !propias.contains(n)).toList(),
        herramientasNavegacion
            .map((x) => x.nombre)
            .where((n) => !propias.contains(n))
            .toList(),
      );
    });

    test('la barra la ejecuta con su propio registro; el catálogo de la nube '
        'no la ofrece aunque plataforma la registre', () {
      expect(registroDeOrdenes().todas.map((x) => x.nombre), contains(_nombre));
      // Lo que el modelo puede elegir lo fija catalogo.json (no esta lista):
      // bicicleta_sin_ia_test.dart falla si la herramienta llega a él.
      final catalogo = File(
        '../supabase/functions/gravity-asistente/catalogo.json',
      ).readAsStringSync();
      expect(catalogo, isNot(contains(_nombre)));
    });
  });

  group('Interpretación (sin IA)', () {
    const frases = [
      'abre bicicleta',
      'abre la bicicleta',
      'Abre la Bici',
      'bici',
      'bicicleta',
      'ábreme la bici',
      'ciclismo',
      'ir a la bici',
      'qué toca el sábado en la bici',
      'que toca el sabado en la bici',
      'QUÉ TOCA EL SÁBADO EN LA BICI',
      '¿Qué me toca el sábado en la bici?',
      'qué toca el sábado en bicicleta',
      'qué toca hoy en la bici',
      'qué toca hoy en bicicleta',
      'qué toca en la bici',
      'salida del sábado',
      'mi salida del sábado',
    ];

    for (final rol in [Rol.dueno, Rol.coadministrador, Rol.familiar]) {
      test('${rol.name}: cada frase abre la bici y solo eso', () {
        final interprete = _interprete(rol);
        for (final frase in frases) {
          expect(
            _destino(interprete.interpretar(frase)),
            _nombre,
            reason: frase,
          );
        }
      });
    }

    test('en cualquier dispositivo, también sin saber cuál', () {
      for (final d in [...TipoDispositivo.values, null]) {
        expect(
          _destino(
            _interprete(Rol.dueno, dispositivo: d).interpretar('abre la bici'),
          ),
          _nombre,
          reason: '$d',
        );
      }
    });

    test('el entrenamiento y lo demás de Hábitos siguen igual (la bici no les '
        'quita ni les cambia la orden)', () {
      final i = _interprete(Rol.familiar);
      expect(_destino(i.interpretar('abre el entrenamiento')), _entrenamiento);
      expect(
        _destino(i.interpretar('qué toca hoy en el gimnasio')),
        _entrenamiento,
      );
      expect(_destino(i.interpretar('abre hoy')), 'habitos.abrir_hoy');
      expect(_destino(i.interpretar('qué toca hoy')), 'habitos.abrir_hoy');
      expect(_destino(i.interpretar('mi agenda')), 'habitos.abrir_agenda');
      expect(_destino(i.interpretar('resumen de hoy')), 'habitos.resumen_hoy');
      expect(_destino(i.interpretar('abre hábitos')), 'habitos.abrir');
      expect(_destino(i.interpretar('tengo un antojo')), 'habitos.sos');
    });

    test('con un error de dedo ofrece opciones parecidas, no abre sola', () {
      final r = _interprete(Rol.dueno).interpretar('bicicletta');
      expect(r, isA<OrdenParecida>());
      expect(
        (r as OrdenParecida).opciones.map((o) => o.nombre),
        contains(_nombre),
      );
    });

    test('sugiere mientras se escribe', () {
      final i = _interprete(Rol.dueno);
      for (final parcial in ['bic', 'bici', 'bicicl', 'cicli', 'abre bici']) {
        final sugerencias = i.sugerir(parcial);
        expect(
          sugerencias.map((s) => s.destino.nombre),
          contains(_nombre),
          reason: parcial,
        );
      }
      expect(i.sugerir('bici').first.destino.nombre, _nombre);
    });

    test('quien no tiene Hábitos no la recibe: cuidadora, Casa y la maestra '
        'que no es dueña', () {
      for (final (rol, maestra) in [
        (Rol.cuidador, false),
        (Rol.casa, false),
        (Rol.coadministrador, true),
      ]) {
        final i = _interprete(rol, esMaestra: maestra);
        expect(
          i.destinos.map((d) => d.nombre),
          isNot(contains(_nombre)),
          reason: rol.name,
        );
        for (final frase in frases) {
          expect(
            i.interpretar(frase),
            isNot(isA<OrdenEntendida>()),
            reason: '$frase / ${rol.name}',
          );
          expect(
            i.sugerir(frase).map((s) => s.destino.nombre),
            isNot(contains(_nombre)),
            reason: '$frase / ${rol.name}',
          );
        }
      }
    });

    test('el dueño que es también la maestra la conserva (es lo suyo)', () {
      expect(
        _interprete(Rol.dueno, esMaestra: true).destinos.map((d) => d.nombre),
        contains(_nombre),
      );
    });

    test('un módulo de Hábitos apagado no la ofrece', () {
      final i = InterpreteOrdenes(
        rol: Rol.dueno,
        modulosActivos: const {Modulo.finanzas},
        catalogo: catalogoDeOrdenes(),
      );
      expect(i.destinos.map((d) => d.nombre), isNot(contains(_nombre)));
    });
  });

  group('Ejecución: solo navega', () {
    final registro = registroDeOrdenes();

    test('abre el destino y no pide nada: ni una hoja, ni una consulta '
        'local, ni nada para la IA', () async {
      final abiertas = <String>[];
      final hojas = <HojaDeRegistro>[];
      final consultas = <String>[];
      final r = await registro.ejecutar(
        _nombre,
        // Aunque alguien le pase datos, la herramienta no los usa.
        const {
          'ruta': 'Camino del cerro (ejemplo)',
          'lat': 19.4,
          'lon': -99.1,
          'distancia': 62000,
          'contacto': 'Ana (ejemplo)',
          'odometro': 470000,
        },
        ContextoHerramienta(
          rol: Rol.familiar,
          navegar: abiertas.add,
          abrirHoja: hojas.add,
          consultaLocal: (n) async {
            consultas.add(n);
            return 'Llevas 470 km (texto local)';
          },
        ),
      );
      expect(abiertas, [destinoBicicleta]);
      expect(hojas, isEmpty);
      expect(consultas, isEmpty, reason: 'no lee nada de la bici');
      expect(r.soloLocal, isTrue);
      expect(r.paraIa, isNull);
      expect(r.requiereConfirmacion, isFalse);
      expect(r.contenido, isNot(matches(RegExp(r'[\d]'))));
      expect(r.contenido, isNot(contains('km')));
      expect(r.contenido, isNot(contains('ruta')));
    });

    test('sin pantalla donde abrirla, avisa y no falla', () async {
      final r = await registro.ejecutar(
        _nombre,
        const {},
        const ContextoHerramienta(rol: Rol.dueno),
      );
      expect(r.contenido, contains('No hay una pantalla'));
      expect(r.paraIa, isNull);
    });

    test(
      'dueño, coadministrador y familiar la ejecutan; los demás no',
      () async {
        for (final rol in Rol.values) {
          final abiertas = <String>[];
          final intento = registro.ejecutar(
            _nombre,
            const {},
            ContextoHerramienta(rol: rol, navegar: abiertas.add),
          );
          if ({Rol.dueno, Rol.coadministrador, Rol.familiar}.contains(rol)) {
            await intento;
            expect(abiertas, [destinoBicicleta], reason: rol.name);
          } else {
            await expectLater(intento, throwsA(isA<HerramientaNoDisponible>()));
            expect(abiertas, isEmpty, reason: rol.name);
          }
        }
      },
    );

    test('la cuenta maestra que no es dueña no la ejecuta', () async {
      final abiertas = <String>[];
      await expectLater(
        registro.ejecutar(
          _nombre,
          const {},
          ContextoHerramienta(
            rol: Rol.coadministrador,
            esMaestra: true,
            navegar: abiertas.add,
          ),
        ),
        throwsA(
          isA<HerramientaNoDisponible>().having(
            (e) => e.motivo,
            'motivo',
            MotivoNoDisponible.cuentaMaestra,
          ),
        ),
      );
      expect(abiertas, isEmpty);
    });

    test('un módulo de Hábitos apagado no la ofrece', () {
      expect(
        registro.buscar(
          _nombre,
          rol: Rol.dueno,
          modulosActivos: const {Modulo.finanzas},
        ),
        isNull,
      );
    });
  });

  group('Historial: nunca queda lo escrito', () {
    final i = _interprete(Rol.familiar);

    test('toda orden de la bici se guarda como «Orden de Hábitos '
        'reservada»', () {
      for (final orden in [
        'abre la bici',
        'qué toca el sábado en la bici',
        'bicicleta',
        'salida del sábado',
      ]) {
        expect(i.paraHistorial(orden), ordenDeHabitosReservada, reason: orden);
      }
      for (final orden in ['abre la bici', 'bicicleta']) {
        expect(
          textoParaHistorial(orden),
          ordenDeHabitosReservada,
          reason: orden,
        );
      }
      // Con un error de dedo no se entiende la orden, pero podría llevar a
      // Hábitos: tampoco se guarda tal cual.
      expect(i.paraHistorial('bicicletta'), ordenDeHabitosReservada);
    });

    test('lo que habla de rutas, ubicación o el contador de la bici nunca se '
        'guarda tal cual, se entienda o no la orden', () {
      for (final orden in [
        'registra mi ruta del cerro',
        'guarda mis rutas',
        'abre el gps',
        'las coordenadas de la salida',
        'cuánto marca el odómetro',
        'mi kilometraje',
        'salí en bici',
      ]) {
        expect(
          textoParaHistorial(orden),
          ordenDeHabitosReservada,
          reason: orden,
        );
        expect(i.paraHistorial(orden), ordenDeHabitosReservada, reason: orden);
      }
      expect(
        textoParaHistorial('mi ubicación de hoy'),
        ordenDeHabitosReservada,
        reason: 'la acentuada también (se normaliza)',
      );
    });

    test('lo demás se guarda igual', () {
      for (final orden in ['abre presupuesto', 'abre casa', 'ajustes']) {
        expect(
          InterpreteOrdenes(
            rol: Rol.dueno,
            catalogo: catalogoDeOrdenes(),
          ).paraHistorial(orden),
          orden,
          reason: orden,
        );
      }
    });
  });

  group('La barra de órdenes', () {
    Widget app(
      List<String> rutas,
      _ClienteQueNoDebeLlamarse cliente,
      List<String> consultas, {
      Rol rol = Rol.familiar,
    }) => ProviderScope(
      overrides: [
        esCuentaMaestraProvider.overrideWithValue(false),
        clienteAsistenteProvider.overrideWithValue(cliente),
        consultaLocalHabitosProvider.overrideWithValue((herramienta) async {
          consultas.add(herramienta);
          return null;
        }),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: BarraOrdenes(
            rol: rol,
            dispositivo: TipoDispositivo.telefono,
            onNavegar: rutas.add,
          ),
        ),
      ),
    );

    for (final frase in ['abre la bici', 'qué toca el sábado en la bici']) {
      testWidgets('«$frase» + Enter navega sin IA y deja la barra vacía', (
        tester,
      ) async {
        final rutas = <String>[];
        final consultas = <String>[];
        final cliente = _ClienteQueNoDebeLlamarse();
        await tester.pumpWidget(app(rutas, cliente, consultas));
        await tester.tap(find.byType(TextField));
        await tester.pump();
        await tester.enterText(find.byType(TextField), frase);
        await tester.pump();
        await tester.testTextInput.receiveAction(TextInputAction.go);
        await tester.pumpAndSettle();

        expect(rutas, [destinoBicicleta]);
        expect(cliente.llamadas, 0, reason: 'sin IA');
        expect(consultas, isEmpty, reason: 'no lee nada de Hábitos');
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          isEmpty,
        );
      });
    }

    testWidgets('mientras se escribe ofrece «Abrir Bicicleta» y elegirla '
        'tampoco habla con la IA', (tester) async {
      final rutas = <String>[];
      final consultas = <String>[];
      final cliente = _ClienteQueNoDebeLlamarse();
      await tester.pumpWidget(app(rutas, cliente, consultas));
      await tester.tap(find.byType(TextField));
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'bici');
      await tester.pump();
      expect(find.text('Abrir Bicicleta'), findsOneWidget);
      await tester.tap(find.text('Abrir Bicicleta'));
      await tester.pumpAndSettle();
      expect(rutas, [destinoBicicleta]);
      expect(cliente.llamadas, 0);
      expect(consultas, isEmpty);
    });

    testWidgets('la cuidadora no ve la bici ni por escribirla', (tester) async {
      final rutas = <String>[];
      final cliente = _ClienteQueNoDebeLlamarse();
      await tester.pumpWidget(app(rutas, cliente, [], rol: Rol.cuidador));
      await tester.tap(find.byType(TextField));
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'abre la bici');
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.go);
      await tester.pumpAndSettle();
      expect(rutas, isEmpty);
      expect(cliente.llamadas, 0);
    });
  });
}
