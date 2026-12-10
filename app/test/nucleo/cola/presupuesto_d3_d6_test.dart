// D3 y D6: ningún precio ni monto del presupuesto de comida entra a la voz, a la
// IA ni a los registros de depuración.
//
// - Estática: los archivos nuevos no importan voz, asistente, herramientas ni
//   nada de IA o de compartir; y nada de voz, del asistente, de las
//   herramientas ni del puente a las bocinas los usa.
// - En ejecución: una sesión completa de uso (agregar, marcar, fijar el monto,
//   cerrar la compra con `ali_registrar_lote_simple`, un cierre rechazado y otro
//   que se reintenta, un rechazo y un servidor caído) no escribe ningún importe
//   en `print` ni en `debugPrint`, y «Por revisar» no muestra dinero.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:alimentacion_dominio/alimentacion_dominio.dart' as dom;
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/app/alimentacion/copia_presupuesto.dart';
import 'package:gravity/app/alimentacion/repositorio_presupuesto_servidor.dart';
import 'package:gravity/app/pantallas/registros_atencion.dart';
import 'package:gravity/modulos/finanzas/datos/fuente_tablas.dart';
import 'package:gravity/modulos/finanzas/datos/repositorio_supabase.dart';
import 'package:gravity/nucleo/base_local/base_local.dart';
import 'package:gravity/nucleo/cola/cola_sin_conexion.dart';
import 'package:gravity/nucleo/cola/contrato_alimentacion.dart';
import 'package:gravity/nucleo/cola/enviador_supabase.dart';
import 'package:gravity/nucleo/seguridad/almacen_seguro.dart';

import 'postgrest_simulado.dart' show ErrorForzado;
import 'servidor_presupuesto_simulado.dart';

const _nuevos = [
  'lib/nucleo/cola/contrato_alimentacion.dart',
  'lib/app/alimentacion/repositorio_presupuesto_servidor.dart',
  'lib/app/alimentacion/copia_presupuesto.dart',
  'lib/app/alimentacion/presupuesto_servidor.dart',
];

/// Carpetas que hablan, escuchan o consultan a la IA, y el puente a las
/// bocinas.
const _carpetasDeVozYAsistente = [
  'lib/modulos/gravity',
  'lib/nucleo/herramientas',
  'lib/modulos/casa/puente',
];

List<File> _dart(String carpeta) => [
  for (final f in Directory(carpeta).listSync(recursive: true))
    if (f is File && f.path.endsWith('.dart')) f,
];

void main() {
  group('estático', () {
    test('los archivos nuevos no importan voz, asistente, herramientas, IA ni '
        'compartir', () {
      final prohibido = RegExp(
        r'''^\s*(import|export)\s+['"][^'"]*(voz|asistente|herramientas|modulos/gravity|/gravity/|sugerir|sugeridor|firebase|url_launcher|share|speech|tts|casa/puente|bocina)[^'"]*['"]''',
        multiLine: true,
        caseSensitive: false,
      );
      for (final ruta in _nuevos) {
        final texto = File(ruta).readAsStringSync();
        expect(prohibido.hasMatch(texto), isFalse, reason: ruta);
      }
    });

    test('los archivos nuevos no escriben en print, debugPrint ni log', () {
      final registro = RegExp(
        r'(^|[^\w.])(print|debugPrint|debugPrintStack|developer\.log|log)\s*\(',
        multiLine: true,
      );
      for (final ruta in _nuevos) {
        final texto = File(ruta)
            .readAsStringSync()
            .replaceAll(RegExp(r'//[^\n]*'), '');
        expect(registro.hasMatch(texto), isFalse, reason: ruta);
      }
    });

    test('ni la voz, ni el asistente, ni las herramientas, ni las bocinas '
        'tocan el presupuesto', () {
      final presupuesto = RegExp(
        r'presupuesto_simple|presupuesto_servidor|repositorio_presupuesto|'
        r'copia_presupuesto|contrato_alimentacion|TipoColaPresupuesto|'
        r'PresupuestoSimple|ali_lista_simple|ali_presupuesto_semanal|'
        r'rpcsDePresupuesto',
      );
      for (final carpeta in _carpetasDeVozYAsistente) {
        for (final f in _dart(carpeta)) {
          expect(
            presupuesto.hasMatch(f.readAsStringSync()),
            isFalse,
            reason: f.path,
          );
        }
      }
    });
  });

  group('en ejecución', () {
    late ServidorPresupuestoSimulado servidor;
    late BaseLocal base;
    late DateTime ahora;
    final registros = <String>[];
    late void Function(String?, {int? wrapWidth}) debugPrintAnterior;

    setUp(() async {
      registros.clear();
      ahora = DateTime(2026, 12, 10, 9);
      servidor = await ServidorPresupuestoSimulado.iniciar(ahora: () => ahora);
      servidor.sembrarLibroDeLaCasa();
      base = BaseLocal.enMemoria();
      debugPrintAnterior = debugPrint;
      debugPrint = (mensaje, {wrapWidth}) => registros.add('$mensaje');
    });

    tearDown(() async {
      debugPrint = debugPrintAnterior;
      await base.close();
      await servidor.cerrar();
    });

    test('una sesión de uso con éxito, rechazo y servidor caído no deja '
        'importes en ningún registro', () async {
      servidor.cuentas['ana'] = 'dueno';
      final cliente = await servidor.cliente('ana');
      addTearDown(cliente.dispose);
      final cola = ColaSinConexion(
        base: base,
        enviador: EnviadorSupabase(
          cliente,
          tablas: tablasDeLaColaFinanzas,
          rpcs: rpcsDePresupuesto,
        ),
        reloj: () => ahora,
      );
      final repo = RepositorioPresupuestoSimpleServidor(
        fuente: FuenteTablasSupabase(() => cliente),
        cola: cola,
        copia: CopiaLocalPresupuesto(
          AlmacenSeguroEnMemoria(),
          personaId: 'ana',
          hogarId: 'hogar-1',
          ahora: () => ahora,
        ),
        hogarId: 'hogar-1',
        personaId: 'ana',
        ahora: () => ahora,
        esperaSubida: const Duration(seconds: 5),
      );
      final lunes = DateTime.utc(2026, 12, 7);
      final importes = ['2850', '5700', '150000', '1500.00', '28.50', '57.00'];
      // Un cierre ya subido deja el producto ligado: para los dos siguientes el
      // servidor responde lo que se fuerza.

      await runZonedGuarded(
        () async {
          await repo.fijarMonto(lunes, 150000);
          await repo
              .agregar(
                id: 'leche',
                nombre: 'Leche',
                cantidadMilesimas: 2000,
                precioUnitarioCentavos: 2850,
                semana: lunes,
                agregadoEn: ahora,
              )
              .then((_) {});
          await repo.marcar('leche', compradoEn: ahora);
          await repo.resumen(lunes);
          await repo.registrarLote(
            movimientoId: 'mov1',
            cuentaPagoId: 'caja',
            ids: ['leche'],
            montoEsperadoCentavos: 5700,
            nota: 'Compra de la lista (1 producto)',
            fecha: ahora,
          );
          // Un cierre rechazado para siempre y otro que se reintenta, con
          // cifras en el texto del servidor: ninguna llega a la persona ni a
          // los registros.
          servidor.fallar(
            'ali_registrar_lote_simple',
            const ErrorForzado('AL004', 'lote_ya_ligado 5700 28.50 57.00'),
          );
          try {
            await repo.registrarLote(
              movimientoId: 'mov2',
              cuentaPagoId: 'caja',
              ids: ['leche'],
              montoEsperadoCentavos: 5700,
              nota: 'Compra de la lista (1 producto)',
              fecha: ahora,
            );
          } on dom.ErrorPresupuestoSimple catch (e) {
            for (final i in importes) {
              expect(e.mensaje, isNot(contains(i)));
            }
          }
          servidor.fallar(
            'ali_registrar_lote_simple',
            const ErrorForzado('AL001', 'lote_monto_cambio 5700 1500.00'),
          );
          await repo.registrarLote(
            movimientoId: 'mov3',
            cuentaPagoId: 'caja',
            ids: ['leche'],
            montoEsperadoCentavos: 5700,
            nota: 'Compra de la lista (1 producto)',
            fecha: ahora,
          );
          // Un rechazo con cifras en el texto del servidor.
          servidor.fallar(
            'ali_agregar_item_simple',
            const ErrorForzado(
              '22023',
              'El precio va en centavos, de hasta \$100,000.00: recibido 2850.',
            ),
          );
          await repo
              .agregar(
                id: 'pan',
                nombre: 'Pan',
                cantidadMilesimas: 1000,
                precioUnitarioCentavos: 2850,
                semana: lunes,
                agregadoEn: ahora,
              )
              .then((_) {});
          // Y un servidor caído.
          servidor.caido = true;
          await repo
              .agregar(
                id: 'arroz',
                nombre: 'Arroz',
                cantidadMilesimas: 1000,
                precioUnitarioCentavos: 2850,
                semana: lunes,
                agregadoEn: ahora,
              )
              .then((_) {});
          try {
            await repo.resumen(lunes);
          } on dom.ErrorPresupuestoSimple catch (e) {
            // Los errores que ve la persona tampoco llevan importes.
            for (final i in importes) {
              expect(e.mensaje, isNot(contains(i)));
            }
          }
        },
        (error, pila) => registros.add('ERROR $error'),
        zoneSpecification: ZoneSpecification(
          print: (self, parent, zone, linea) => registros.add(linea),
        ),
      );

      for (final linea in registros) {
        for (final i in importes) {
          expect(linea, isNot(contains(i)), reason: linea);
        }
      }

      // «Por revisar» nombra el producto y nunca el dinero de la persona (los
      // límites fijos de las reglas, como «hasta \$100,000.00», no son suyos).
      final todos = await cola.registros();
      expect(
        todos.any((r) => r.estado == EstadoPendiente.rechazado),
        isTrue,
      );
      // El cierre rechazado y el que se reintenta están en la cola, con su
      // motivo legible y sin dinero.
      expect(
        todos.where((r) => r.tipo == TipoColaPresupuesto.registrarLote).map(
          (r) => r.ultimoError,
        ),
        containsAll([motivoLoteYaLigado, motivoLoteMontoCambio]),
      );
      for (final r in todos) {
        final texto = '${descripcionRegistro(r)} ${r.ultimoError ?? ''}';
        for (final i in importes) {
          expect(texto, isNot(contains(i)), reason: texto);
        }
      }
    });

    test('descripcionPresupuesto no incluye dinero para ningún tipo', () {
      final carga = jsonEncode({
        'p_nombre': 'Leche',
        'p_precio_unitario_centavos': 2850,
        'p_monto_centavos': 150000,
        'p_cantidad_milesimas': 2000,
        'p_monto_esperado': 5700,
        'p_nota': 'Compra de la lista (1 producto)',
        'p_fecha': '2026-12-10',
      });
      for (final tipo in TipoColaPresupuesto.todos) {
        final texto = descripcionPresupuesto(tipo, carga)!;
        expect(texto, isNot(contains('2850')), reason: tipo);
        expect(texto, isNot(contains('150000')), reason: tipo);
        expect(texto, isNot(contains('1500')), reason: tipo);
        expect(texto, isNot(contains('2000')), reason: tipo);
        expect(texto, isNot(contains('5700')), reason: tipo);
        expect(texto, isNot(contains('Compra de la lista')), reason: tipo);
      }
    });
  });
}
