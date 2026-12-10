import 'dart:mirrors';

import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:test/test.dart';

void main() {
  group('Lista blanca (R5, EC13)', () {
    test('los campos de la lista blanca son exactamente estos', () {
      // Agregar un campo es una decisión de privacidad: si esta prueba falla,
      // revisa la sección 6.1 de la especificación antes de actualizarla.
      expect(CampoEstadoCuenta.values.map((c) => c.codigo).toSet(), {
        'terminacion', 'periodo_desde', 'fecha_corte', 'fecha_limite_pago', //
        'total_a_pagar', 'pago_minimo', 'pago_minimo_con_msi',
        'limite_credito', 'saldo_compras_a_meses', 'pagos_diferidos',
        'intereses_comisiones_iva_b1', 'saldo_utilizado', 'limite_disponible',
        'saldo_anterior', 'pagos', 'ajustes', 'compras', 'retiros',
        'mensualidades', 'subtotal', 'comisiones', 'intereses_ordinarios',
        'iva', 'saldo_total', 'cat_pb', 'tasa_ordinaria_pb',
        'tasa_moratoria_pb', 'saldo_promedio_diario', 'base_de_intereses',
        'pago_saldar_12_meses', 'meses_pagando_solo_minimo',
      });
    });

    test('toMapa trae una clave por campo y ninguna otra', () {
      const e = EstadoCuentaLeido(plantilla: 'x/tarjeta@1', emisor: 'x');
      expect(
        e.toMapa().keys.toSet(),
        CampoEstadoCuenta.values.map((c) => c.codigo).toSet(),
      );
    });

    test(
      'por reflexión: solo tres campos son texto y ninguno es de persona',
      () {
        final clase = reflectClass(EstadoCuentaLeido);
        final campos = <String, Type>{};
        for (final d in clase.declarations.values) {
          if (d is VariableMirror && !d.isStatic) {
            campos[MirrorSystem.getName(d.simpleName)] = d.type.reflectedType;
          }
        }
        // Ningún nombre sugiere datos personales.
        final prohibido = RegExp(
          r'nombre|titular|domicilio|direccion|dirección|rfc|clabe|cuenta|curp|telefono|correo|calle',
          caseSensitive: false,
        );
        for (final nombre in campos.keys) {
          expect(prohibido.hasMatch(nombre), isFalse, reason: nombre);
        }
        // El único texto libre es la plantilla, el emisor y la terminación.
        final textos = campos.entries
            .where((e) => e.value == String)
            .map((e) => e.key)
            .toSet();
        expect(textos, {'plantilla', 'emisor', 'terminacion'});
        // Todo lo demás: importes (int), fechas (Fecha).
        for (final e in campos.entries) {
          expect(
            [String, int, Fecha].contains(e.value),
            isTrue,
            reason: '${e.key} es ${e.value}',
          );
        }
        expect(campos.length, CampoEstadoCuenta.values.length + 2);
      },
    );
  });

  group('EstadoCuentaLeido', () {
    final estado = EstadoCuentaLeido.desdeValores(
      plantilla: 'banco_ejemplo/tarjeta@1',
      emisor: 'banco_ejemplo',
      valores: {
        CampoEstadoCuenta.terminacion: '0000',
        CampoEstadoCuenta.fechaCorte: Fecha(2027, 1, 14),
        CampoEstadoCuenta.totalAPagar: 898000,
        CampoEstadoCuenta.comisiones: 30000,
        CampoEstadoCuenta.iva: 8000,
        CampoEstadoCuenta.interesesOrdinarios: 20000,
        CampoEstadoCuenta.saldoTotal: 898000,
        CampoEstadoCuenta.tasaOrdinariaPb: 5200,
        CampoEstadoCuenta.limiteDisponible: -558000,
      },
    );

    test('lo que se guarda: cargos = comisiones + IVA; intereses aparte', () {
      expect(estado.cargosParaGuardar, 38000);
      expect(estado.interesesParaGuardar, 20000);
      expect(estado.saldoAlCorteParaGuardar, 898000);
      expect(estado.pagoSinInteresesParaGuardar, 898000);
      expect(estado.tasaDeclaradaParaGuardar, 5200);
    });

    test('el límite disponible conserva el signo (no se recorta a 0)', () {
      expect(estado.limiteDisponible, -558000);
    });

    test('un campo ausente es nulo y el cargo no se inventa', () {
      const sinIva = EstadoCuentaLeido(
        plantilla: 'p',
        emisor: 'e',
        comisiones: 100,
      );
      expect(sinIva.cargosParaGuardar, isNull);
      expect(sinIva.catPb, isNull);
    });

    test('la huella canónica no depende de la terminación ni del origen', () {
      final otro = EstadoCuentaLeido.desdeValores(
        plantilla: 'otra/tarjeta@2',
        emisor: 'otra',
        valores: {
          CampoEstadoCuenta.terminacion: '9999',
          CampoEstadoCuenta.fechaCorte: Fecha(2027, 1, 14),
          CampoEstadoCuenta.totalAPagar: 898000,
          CampoEstadoCuenta.comisiones: 30000,
          CampoEstadoCuenta.iva: 8000,
          CampoEstadoCuenta.interesesOrdinarios: 20000,
          CampoEstadoCuenta.saldoTotal: 898000,
          CampoEstadoCuenta.tasaOrdinariaPb: 5200,
          CampoEstadoCuenta.limiteDisponible: -558000,
        },
      );
      expect(otro.huellaCanonica, estado.huellaCanonica);
      expect(estado.huellaCanonica, isNot(contains('terminacion')));
      final distinto = EstadoCuentaLeido.desdeValores(
        plantilla: 'x',
        emisor: 'x',
        valores: {
          CampoEstadoCuenta.fechaCorte: Fecha(2027, 1, 14),
          CampoEstadoCuenta.totalAPagar: 898001,
        },
      );
      expect(distinto.huellaCanonica, isNot(estado.huellaCanonica));
    });

    test('toString no imprime cifras ni la terminación (R6)', () {
      expect(estado.toString(), 'EstadoCuentaLeido(banco_ejemplo/tarjeta@1)');
    });
  });
}
