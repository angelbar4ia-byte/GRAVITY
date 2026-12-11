// La cola sabe dos cosas del servidor de Finanzas (lib/nucleo/cola/
// contrato_servidor.dart) y esta prueba las compara con las migraciones, para
// que un cambio del servidor obligue a actualizar la app:
//
// - columnas que PONE EL SERVIDOR (sin permiso de INSERT para la app): la
//   carga de la cola nunca las lleva (recibido_en, libro_origen_id,
//   libro_destino_id, las generadas…);
// - orden de subida: cada tabla sube después de aquellas a las que apunta una
//   llave foránea.
//
// Y que las filas reales de Finanzas (filas.dart) no las llevan.
import 'dart:io';

import 'package:finanzas_dominio/finanzas_dominio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/finanzas/datos/filas.dart';
import 'package:gravity/modulos/finanzas/datos/filas_fase2.dart';
import 'package:gravity/nucleo/cola/contrato_servidor.dart';

Directory _migraciones() => [
  Directory('../supabase/migrations'),
  Directory('supabase/migrations'),
].firstWhere((d) => d.existsSync());

String _sqlDeFinanzas() {
  final archivos =
      _migraciones()
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.sql'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  // Sin comentarios de línea (llevan texto con comas y paréntesis).
  return archivos
      .map((f) => f.readAsStringSync())
      .join('\n')
      .replaceAll(RegExp(r'--[^\n]*'), '');
}

/// Cuerpo de cada `create table public.fin_*`.
Map<String, String> _cuerposDeTablas(String sql) => {
  for (final m in RegExp(
    r'create table public\.(fin_\w+)\s*\((.*?)\n\);',
    dotAll: true,
  ).allMatches(sql))
    m[1]!: m[2]!,
};

/// Columnas agregadas después con `alter table public.fin_x add column y`
/// (p. ej. `subcuenta_id` en la migración 20261133).
Map<String, Set<String>> _columnasAgregadas(String sql) {
  final r = <String, Set<String>>{};
  for (final m in RegExp(
    r'alter table public\.(fin_\w+)\s+add column (\w+)',
  ).allMatches(sql)) {
    (r[m[1]!] ??= {}).add(m[2]!);
  }
  return r;
}

/// Nombres de las columnas de un cuerpo de tabla.
List<String> _columnas(String cuerpo) {
  final definiciones = <String>[];
  var profundidad = 0;
  final actual = StringBuffer();
  for (final c in cuerpo.split('')) {
    if (c == '(') profundidad++;
    if (c == ')') profundidad--;
    if (c == ',' && profundidad == 0) {
      definiciones.add(actual.toString());
      actual.clear();
    } else {
      actual.write(c);
    }
  }
  definiciones.add(actual.toString());
  const noEsColumna = {
    'constraint',
    'primary',
    'unique',
    'check',
    'foreign',
    'exclude',
  };
  return [
    for (final d in definiciones)
      if (d.trim().isNotEmpty &&
          !noEsColumna.contains(d.trim().split(RegExp(r'\s+')).first))
        d.trim().split(RegExp(r'\s+')).first.replaceAll('"', ''),
  ];
}

/// Columnas con permiso de INSERT para la app (`grant insert (…) on tabla`).
Map<String, Set<String>> _conInsert(String sql) {
  // Los grants se SUMAN: una migración posterior puede dar INSERT sobre unas
  // columnas más (p. ej. `comercio` en fin_movimientos, migración 20261146) sin
  // quitar las que ya había.
  final r = <String, Set<String>>{};
  for (final m in RegExp(
    // `[^;]*?`: no cruza a otra sentencia (un grant de otra tabla no se
    // confunde con el `grant select` de una tabla de solo lectura).
    r'grant insert \(([^)]*)\)([^;]*?)on public\.(fin_\w+)',
    dotAll: true,
  ).allMatches(sql)) {
    (r[m[3]!] ??= {}).addAll({
      for (final c in m[1]!.split(',')) c.trim().replaceAll('"', ''),
    });
  }
  return r;
}

/// Tablas fin_* que la app solo lee (sin `grant insert`): nadie escribe directo,
/// cambian por RPC del servidor, así que no pasan por la cola de subida.
const _soloLectura = {
  // D24: fin_pedir_vista_papa / fin_responder_vista (migración 20261110).
  'fin_vistas_solicitadas',
  // Migración 20261132: sin GRANT INSERT/UPDATE; se escriben solo con las RPC
  // fin_proponer_transferencia / fin_responder_transferencia /
  // fin_cancelar_transferencia, fin_casa_configurar y fin_casa_pagar_servicio
  // (esta última crea el aporte junto con el movimiento). No suben por la cola.
  'fin_transferencias',
  'fin_casa_config',
  'fin_casa_aportes',
  // Migración 20261134 (deudas e intereses): «Sin grant de escritura: solo las
  // RPC». Tarjetas y beneficios se crean y cambian por RPC del servidor, no
  // suben por la cola.
  'fin_tarjetas',
  'fin_tarjeta_beneficios',
  // Migración 20261136 (objetivos, inversiones, bienes y previsiones): solo por
  // RPC, sin grant de INSERT directo; no suben por la cola.
  'fin_objetivos',
  'fin_inversiones',
  'fin_bienes',
  'fin_previsiones',
  // Migración 20261146 (fugas silenciosas y deuda buena o mala): seis tablas
  // solo-agregar, sin grant de INSERT directo; se escriben solo con las RPC
  // fin_patron_crear, fin_fuga_responder, fin_fuga_clasificar,
  // fin_deuda_declarar, fin_fuga_parametros_cambiar y
  // fin_deuda_semaforo_registrar. No suben por la cola.
  'fin_fuga_parametros',
  'fin_patrones_cobro',
  'fin_fuga_clasificaciones',
  'fin_fuga_respuestas',
  'fin_deuda_propositos',
  'fin_deuda_semaforo',
  // Migración 20261147 (dispersión de ingresos con confirmación): dos tablas
  // sin grant de INSERT directo; se escriben solo con las RPC
  // fin_guardar_propuesta, fin_confirmar_dispersion (crea los movimientos de
  // abono extra y ahorro en la misma transacción), fin_deshacer_dispersion,
  // fin_cambiar_dispersion (migración 20261149: cambiar un reparto confirmado,
  // con control de versión; sin tablas nuevas, solo columnas version y
  // reemplaza_a) y fin_corregir_tipo_ingreso. Confirmar, deshacer, cambiar y
  // corregir necesitan señal; no suben por la cola.
  'fin_dispersiones',
  'fin_dispersion_lineas',
  // Migración 20261151 (H-03, ingreso anulado con reparto): decisiones «dejarlo
  // así», solo-agregar, sin grant de INSERT; se escriben solo con la RPC
  // fin_dejar_reparto_anulado (fin_deshacer_reparto_anulado anula movimientos
  // del libro). Necesitan señal; no suben por la cola.
  'fin_dispersion_descartes',
  // Migraciones 20261180 a 20261185 (pagos grandes: gastos previsibles y sobres
  // de previsión): sin grant de INSERT directo; se escriben solo con las RPC
  // del servidor (fin_prevision_*), que validan el plan y emiten los avisos.
  // Necesitan señal; NO entran a la cola de subida con nivel.
  'fin_gastos_previsibles',
  'fin_sobres_prevision',
};

void main() {
  final sql = _sqlDeFinanzas();
  final todas = _cuerposDeTablas(sql);
  // Tablas de escritura: las que la cola puede subir.
  final tablas = {
    for (final e in todas.entries)
      if (!_soloLectura.contains(e.key)) e.key: e.value,
  };
  final conInsert = _conInsert(sql);
  final agregadas = _columnasAgregadas(sql);

  // 29 hasta la migración 20261160; las migraciones 20261161 (D36) agregaron
  // `fin_vinculos_estado_cuenta` y `fin_cortes_conciliados`: 31. Las dos tablas
  // de pagos grandes (solo RPC) van en `_soloLectura`: leídas
  // sin excluir serían 33, pero solo 31 admiten INSERT directo (la cola).
  test('se leyeron las 31 tablas de escritura de Finanzas y sus INSERT', () {
    expect(tablas, hasLength(31));
    expect(
      tablas.keys,
      containsAll(['fin_vinculos_estado_cuenta', 'fin_cortes_conciliados']),
    );
    expect(conInsert.keys.toSet(), tablas.keys.toSet());
  });

  test('las tablas de solo lectura existen y no admiten INSERT', () {
    expect(todas.keys.toSet(), {...tablas.keys, ..._soloLectura});
    expect(conInsert.keys.toSet().intersection(_soloLectura), isEmpty);
  });

  group('columnas que pone el servidor', () {
    test('columnasQuePoneElServidor coincide con las migraciones', () {
      final delServidor = <String, Set<String>>{};
      for (final MapEntry(key: tabla, value: cuerpo) in tablas.entries) {
        final fuera = {
          for (final c in [..._columnas(cuerpo), ...?agregadas[tabla]])
            if (!conInsert[tabla]!.contains(c)) c,
        };
        if (fuera.isNotEmpty) delServidor[tabla] = fuera;
      }
      expect(columnasQuePoneElServidor, delServidor);
    });

    test('incluye las que dice el contrato', () {
      expect(columnasQuePoneElServidor['fin_movimientos'], {
        'recibido_en',
        'libro_origen_id',
        'libro_destino_id',
      });
      // Generadas.
      expect(
        columnasQuePoneElServidor['fin_cuentas'],
        containsAll(['clase', 'liquida']),
      );
      expect(
        columnasQuePoneElServidor['fin_conciliaciones'],
        contains('diferencia'),
      );
      expect(
        columnasQuePoneElServidor['fin_cierre_abonos'],
        contains('diferido'),
      );
      // Las que la app puede mandar y el servidor sobrescribe, sí van.
      expect(
        columnasQuePoneElServidor['fin_cuentas'],
        isNot(contains('creada_por')),
      );
      expect(
        columnasQuePoneElServidor['fin_semanas'],
        isNot(contains('activada_por')),
      );
      expect(columnasQuePoneElServidor['fin_dias_inhabiles'], isNull);
      // Conciliación (20261161): solo `recibido_en`; el resto va con permiso.
      expect(columnasQuePoneElServidor['fin_vinculos_estado_cuenta'], {
        'recibido_en',
      });
      expect(columnasQuePoneElServidor['fin_cortes_conciliados'], {
        'recibido_en',
      });
      // Columnas nuevas con permiso de INSERT (20261160 y 20261163): la app las
      // manda, no las pone el servidor.
      expect(
        columnasQuePoneElServidor['fin_estados_cuenta'],
        isNot(contains('rectifica_a')),
      );
      expect(columnasQuePoneElServidor['fin_msi'], isNull);
      expect(conInsert['fin_msi'], containsAll(['via', 'pagadas_al_crear']));
      expect(conInsert['fin_deudas'], contains('terminacion'));
    });

    test('sinColumnasDelServidor quita solo esas y no cambia la carga', () {
      final carga = <String, Object?>{
        'id': 'm1',
        'monto_centavos': 100,
        'recibido_en': '2026-10-22T00:00:00Z',
        'libro_origen_id': 'l1',
        'libro_destino_id': 'l2',
      };
      expect(sinColumnasDelServidor('fin_movimientos', carga), {
        'id': 'm1',
        'monto_centavos': 100,
      });
      expect(carga, hasLength(5));
      // Una tabla sin columnas del servidor queda igual.
      expect(sinColumnasDelServidor('fin_ingresos', carga), carga);
    });
  });

  group('filas reales de Finanzas', () {
    final fecha = Fecha(2026, 10, 22);
    final hora = DateTime.utc(2026, 10, 22, 14);

    void sinColumnasDelServidorEn(String tabla, Map<String, Object?> fila) {
      final prohibidas = columnasQuePoneElServidor[tabla] ?? const <String>{};
      expect(
        fila.keys.where(prohibidas.contains),
        isEmpty,
        reason: 'La fila de $tabla lleva columnas del servidor',
      );
      // Y solo columnas con permiso de INSERT.
      expect(
        fila.keys.where((c) => !conInsert[tabla]!.contains(c)),
        isEmpty,
        reason: 'La fila de $tabla lleva columnas sin permiso de INSERT',
      );
    }

    test('movimiento', () {
      sinColumnasDelServidorEn(
        'fin_movimientos',
        filaMovimiento(
          Movimiento(
            id: 'm1',
            tipo: TipoMovimiento.gasto,
            fecha: fecha,
            registradoEn: hora,
            cuentaOrigenId: 'c1',
            cuentaDestinoId: 'c2',
            monto: 18500,
            realizadoPor: 'p1',
          ),
          hogarId: 'h1',
        ),
      );
    });

    test('conciliación', () {
      sinColumnasDelServidorEn(
        'fin_conciliaciones',
        filaConciliacion(
          ConciliacionGuardada(
            id: 'k1',
            libroId: 'l1',
            cuentaId: 'c1',
            fecha: fecha,
            saldoDeclarado: 1000,
            saldoCalculado: 900,
            personaId: 'p1',
            creadoEn: hora,
          ),
          hogarId: 'h1',
        ),
      );
    });

    test('importación', () {
      sinColumnasDelServidorEn(
        'fin_importaciones',
        filaImportacion(
          ImportacionGuardada(
            id: 'i1',
            archivo: 'presupuesto.xlsx',
            hoja: 'Hoja 1',
            filasLeidas: 10,
            filasCreadas: 9,
            filasOmitidas: 1,
            personaId: 'p1',
            creadoEn: hora,
          ),
          hogarId: 'h1',
        ),
      );
    });

    test('cierre, sus partidas y sus abonos', () {
      final cierre = CierreGuardado(
        id: 'z1',
        semanaId: 's1',
        version: 1,
        ingresoReal: 1,
        gastoReal: 1,
        abonoReal: 1,
        abonoDiferido: 0,
        abonoExtraReal: 0,
        ahorroReal: 0,
        deficit: 0,
        arrastreSiguiente: 0,
        accionElegida: AccionCierre.sinAplicar,
        activos: 1,
        pasivos: 1,
        patrimonio: 0,
        cerradoEn: hora,
      );
      sinColumnasDelServidorEn(
        'fin_cierres',
        filaCierre(cierre, hogarId: 'h1', libroId: 'l1'),
      );
      sinColumnasDelServidorEn(
        'fin_cierre_partidas',
        filaCierrePartida(
          'z1',
          const CierrePartidaGuardada(
            partidaId: 'pt1',
            gastado: 1,
            arrastreSiguiente: 0,
            alRemanente: 0,
          ),
          hogarId: 'h1',
          libroId: 'l1',
          id: 'zp1',
        ),
      );
      sinColumnasDelServidorEn(
        'fin_cierre_abonos',
        filaCierreAbono(
          'z1',
          const CierreAbonoGuardado(
            deudaId: 'd1',
            planeado: 100,
            real: 100,
            minimo: 50,
          ),
          hogarId: 'h1',
          libroId: 'l1',
          id: 'za1',
        ),
      );
    });

    test('cuenta', () {
      sinColumnasDelServidorEn(
        'fin_cuentas',
        filaCuenta(
          const Cuenta(
            id: 'c1',
            nombre: 'Banco',
            tipo: TipoCuenta.banco,
            libroId: 'l1',
          ),
          hogarId: 'h1',
        ),
      );
    });
  });

  group('fin_msi_crear (migración 20261171): la cola la llama como el servidor '
      'la define', () {
    final firma = RegExp(
      r'create function public\.fin_msi_crear\(\s*p_cuenta\s+jsonb,\s*p_deuda\s+jsonb,'
      r'\s*p_msi\s+jsonb,\s*p_apertura\s+jsonb\s+default null\)\s*returns jsonb',
    );

    test('existe con los parámetros que manda el enviador, a authenticated',
        () {
      expect(funcionCrearMsi, 'fin_msi_crear');
      expect(
        [
          parametroMsiCuenta,
          parametroMsiDeuda,
          parametroMsiFicha,
          parametroMsiApertura,
        ],
        ['p_cuenta', 'p_deuda', 'p_msi', 'p_apertura'],
      );
      expect(firma.hasMatch(sql), isTrue);
      expect(
        RegExp(
          r'grant execute on function public\.fin_msi_crear\(jsonb, jsonb, jsonb, jsonb\)\s+to authenticated',
        ).hasMatch(sql),
        isTrue,
      );
      // No es SECURITY DEFINER: valen los permisos de quien llama.
      final cuerpo = sql.substring(sql.indexOf('create function public.fin_msi_crear'));
      expect(
        cuerpo.substring(0, cuerpo.indexOf('\$\$')).contains('security definer'),
        isFalse,
      );
    });

    test('las filas de la cola caben en lo que la función acepta: solo '
        'columnas que existen y que la app puede insertar', () {
      final msi = Msi(
        id: 'm1',
        libroId: 'l1',
        deudaId: 'd1',
        tarjetaDeudaId: 't1',
        cuentaPasivoId: 'c1',
        fechaCompra: Fecha(2026, 10, 1),
        montoTotal: 600000,
        mensualidades: 12,
      );
      final filas = {
        'fin_msi': filaMsi(msi, hogarId: 'h1'),
        'fin_cuentas': filaCuenta(
          const Cuenta(
            id: 'c1',
            nombre: 'MSI de ejemplo',
            tipo: TipoCuenta.prestamo,
            libroId: 'l1',
          ),
          hogarId: 'h1',
        ),
        'fin_movimientos': filaMovimiento(
          Movimiento(
            id: 'ap1',
            tipo: TipoMovimiento.apertura,
            fecha: Fecha(2026, 10, 1),
            registradoEn: DateTime.utc(2026, 10, 1, 14),
            cuentaOrigenId: 'c1',
            cuentaDestinoId: 'c2',
            monto: 600000,
            realizadoPor: 'p1',
          ),
          hogarId: 'h1',
        ),
      };
      for (final MapEntry(key: tabla, value: fila) in filas.entries) {
        final limpia = sinColumnasDelServidor(tabla, fila);
        // `alter table … add column a …, add column b …` (varias en una).
        final existentes = {
          ..._columnas(tablas[tabla]!),
          ...?agregadas[tabla],
          for (final m in RegExp(r'add column (\w+)').allMatches(sql)) m[1]!,
        };
        expect(limpia.keys.where((c) => !existentes.contains(c)), isEmpty,
            reason: 'columna que no existe en $tabla');
        expect(limpia.keys.where((c) => !conInsert[tabla]!.contains(c)),
            isEmpty,
            reason: 'columna sin INSERT en $tabla');
      }
    });
  });

  group('orden de subida', () {
    /// Tablas a las que apunta cada tabla con una llave foránea.
    final apuntaA = {
      for (final MapEntry(key: tabla, value: cuerpo) in tablas.entries)
        tabla: {
          for (final m in RegExp(
            r'references public\.(fin_\w+)',
          ).allMatches(cuerpo))
            if (m[1] != tabla) m[1]!,
        },
    };

    test('hay un nivel para cada tabla de Finanzas', () {
      expect(
        nivelesDeSubidaFinanzas.keys.where((k) => !k.contains('#')).toSet(),
        tablas.keys.toSet(),
      );
    });

    test('cada tabla sube después de aquellas a las que apunta', () {
      final mal = <String>[];
      for (final MapEntry(key: tabla, value: padres) in apuntaA.entries) {
        for (final padre in padres) {
          if (nivelesDeSubidaFinanzas[tabla]! <=
              nivelesDeSubidaFinanzas[padre]!) {
            mal.add(
              '$tabla (${nivelesDeSubidaFinanzas[tabla]}) apunta a $padre '
              '(${nivelesDeSubidaFinanzas[padre]})',
            );
          }
        }
      }
      expect(mal, isEmpty, reason: mal.join('\n'));
    });

    test('el orden del contrato', () {
      int n(String tabla) => nivelesDeSubidaFinanzas[tabla]!;
      // Cuentas → movimientos.
      expect(n('fin_cuentas'), lessThan(n('fin_movimientos')));
      // El ajuste (un movimiento) → su conciliación.
      expect(n('fin_movimientos'), lessThan(n('fin_conciliaciones')));
      // El cierre → sus partidas y abonos → la semana cerrada.
      expect(n('fin_cierres'), lessThan(n('fin_cierre_partidas')));
      expect(n('fin_cierres'), lessThan(n('fin_cierre_abonos')));
      final cerrar =
          nivelesDeSubidaFinanzas[claveDeActualizacion('fin_semanas')]!;
      expect(n('fin_cierre_partidas'), lessThan(cerrar));
      expect(n('fin_cierre_abonos'), lessThan(cerrar));
      expect(n('fin_semanas'), lessThan(cerrar));
      // Conciliación (20261161): el vínculo y el resumen del corte suben después
      // del estado de cuenta, de la ficha del MSI y del libro de movimientos.
      for (final t in [
        'fin_vinculos_estado_cuenta',
        'fin_cortes_conciliados',
      ]) {
        expect(n('fin_estados_cuenta'), lessThan(n(t)), reason: t);
        expect(n('fin_msi'), lessThan(n(t)), reason: t);
        expect(n('fin_movimientos'), lessThan(n(t)), reason: t);
      }
      // 20261163: el MSI sube antes que los movimientos (por eso el servidor
      // descuenta lo declarado por los MSI sin apertura todavía).
      expect(n('fin_msi'), lessThan(n('fin_movimientos')));
    });

    test('la única llave circular es categoría → cuenta de gasto', () {
      // fin_categorias.cuenta_gasto_id (alter table) apunta a las cuentas, y
      // las cuentas apuntan a su categoría. Se rompe porque es opcional: se
      // crea la categoría y después se le asigna la cuenta con un cambio.
      expect(
        RegExp(
          r'alter table public\.fin_categorias\s+add constraint \w+ foreign key \(hogar_id, cuenta_gasto_id\)\s+references public\.fin_cuentas',
        ).hasMatch(sql),
        isTrue,
      );
      expect(apuntaA['fin_categorias'], isEmpty);
    });
  });
}
