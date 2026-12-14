// El contrato de la cola del presupuesto de comida simple
// (lib/nucleo/cola/contrato_alimentacion.dart) coincide con las migraciones
// 20261168 a 20261170, 20261175 (tienda y unidad opcionales de la lista) y 20261172 (`ali_registrar_lote_simple`, el cierre de la
// compra en una transacción): nombres de función, nombres y tipos de parámetros, cuáles
// son obligatorios, qué funciones concede el servidor, las tablas y columnas que
// la app lee y los trozos de mensaje que la app reconoce.
//
// Es la prueba que falla si backend renombra una función o un parámetro, o si la
// app deja de mandar uno obligatorio.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/nucleo/cola/cola_sin_conexion.dart';
import 'package:gravity/nucleo/cola/contrato_alimentacion.dart';
import 'package:gravity/nucleo/cola/contrato_servidor.dart';

import 'firmas_presupuesto.dart';

void main() {
  final firmas = firmasDelPresupuesto();
  final sql = sqlDelPresupuesto();

  test('se leyeron las funciones de las migraciones', () {
    expect(firmas, contains('ali_agregar_item_simple'));
    // 7 de las migraciones 20261168 a 20261170 + `p_comercio` y `p_unidad`
    // de la 20261175.
    expect(firmas['ali_agregar_item_simple']!.parametros, hasLength(9));
    expect(firmas['ali_vincular_lote_simple']!.tipoDe('p_ids'), 'uuid[]');
  });

  group('las nueve funciones de escritura', () {
    for (final MapEntry(key: tipo, value: contrato) in rpcsDePresupuesto.entries) {
      test('${contrato.funcion}: nombre, parámetros y tipos exactos', () {
        final firma = firmas[contrato.funcion];
        expect(firma, isNotNull, reason: 'la función ya no existe');
        // La app manda todo lo que el servidor exige (los que no tienen valor
        // por omisión) y nada que el servidor no conozca.
        expect(
          contrato.obligatorios.keys.toSet(),
          firma!.sinDefault,
          reason: 'obligatorios de ${contrato.funcion}',
        );
        expect(
          firma.nombres.containsAll(contrato.permitidos),
          isTrue,
          reason:
              'la app manda un parámetro que ${contrato.funcion} no tiene: '
              '${contrato.permitidos.difference(firma.nombres)}',
        );
        for (final p in contrato.permitidos) {
          final tipoApp =
              contrato.obligatorios[p] ?? contrato.opcionales[p]!;
          expect(firma.tipoDe(p), tipoApp, reason: '$p de ${contrato.funcion}');
        }
        // Y los opcionales que la app no manda tienen valor por omisión.
        for (final p in firma.parametros) {
          if (!contrato.permitidos.contains(p.nombre)) {
            expect(
              p.tieneDefault,
              isTrue,
              reason: '${p.nombre} es obligatorio y la app no lo manda',
            );
          }
        }
        expect(tipo.startsWith(TipoColaPresupuesto.prefijo), isTrue);
        // Lo que la app exige aunque el servidor tenga valor por omisión es
        // un opcional de la función (nunca un parámetro que no existe).
        expect(
          contrato.opcionales.keys.toSet().containsAll(contrato.exigidosPorLaApp),
          isTrue,
          reason: 'exigidosPorLaApp de ${contrato.funcion}',
        );
      });
    }

    test('cada tipo apunta a una función distinta', () {
      final funciones = [for (final c in rpcsDePresupuesto.values) c.funcion];
      expect(funciones.toSet(), hasLength(funciones.length));
      expect(rpcsDePresupuesto.keys.toSet(), TipoColaPresupuesto.todos);
    });
  });

  group('las dos funciones de lectura', () {
    for (final MapEntry(key: funcion, value: parametros)
        in parametrosDeLectura.entries) {
      test('$funcion: parámetros exactos', () {
        final firma = firmas[funcion]!;
        expect(firma.nombres.containsAll(parametros.keys), isTrue);
        for (final MapEntry(key: p, value: tipo) in parametros.entries) {
          expect(firma.tipoDe(p), tipo, reason: p);
        }
        // Lo demás tiene valor por omisión (p_semana: la de hoy). `p_persona_id`
        // solo se manda al mirar el monto de una persona; sin él, el del hogar.
        for (final p in firma.parametros) {
          if (!parametros.containsKey(p.nombre)) {
            expect(p.tieneDefault, isTrue, reason: p.nombre);
          }
        }
      });
    }
  });

  test('toda función que el servidor concede a authenticated está en el '
      'contrato (no se olvidó ninguna operación)', () {
    final concedidas = <String>{};
    for (final g in RegExp(
      r'grant execute on function(.*?)to authenticated',
      dotAll: true,
    ).allMatches(sql)) {
      for (final f in RegExp(r'public\.(\w+)\(').allMatches(g[1]!)) {
        concedidas.add(f[1]!);
      }
    }
    // `ali_puede_simple` la concede la 1.ª migración solo para evaluar la RLS.
    concedidas.remove('ali_puede_simple');
    // `ali_libro_casa_unico` (20261174) es un auxiliar que usa por dentro
    // `ali_registrar_lote_simple`: la app no lo llama.
    concedidas.remove('ali_libro_casa_unico');
    final delContrato = {
      for (final c in rpcsDePresupuesto.values) c.funcion,
      ...parametrosDeLectura.keys,
      funcionFijarLibroCasa,
    };
    expect(concedidas, delContrato);
  });

  test('las tablas y columnas que lee la app existen', () {
    final lista = cuerpoDeLaTabla(TablasPresupuesto.lista);
    for (final c in const [
      'id',
      'nombre',
      'cantidad_milesimas',
      'precio_unitario_centavos',
      'semana',
      'agregado_por',
      'agregado_en',
      'comprado',
      'comprado_en',
      'comprado_por',
      'movimiento_id',
    ]) {
      expect(lista, matches(RegExp('(^|\\s)$c\\s')), reason: c);
    }
    final montos = cuerpoDeLaTabla(TablasPresupuesto.montos);
    for (final c in const [
      'persona_id',
      'semana',
      'monto_centavos',
      'umbral_cerca_pb',
    ]) {
      expect(montos, matches(RegExp('(^|\\s)$c\\s')), reason: c);
    }
    // Solo se lee: ni INSERT, ni UPDATE, ni DELETE directos para la app.
    expect(
      sql,
      isNot(
        contains(
          RegExp(r'grant\s+(insert|update|delete|all)[^;]*ali_(lista_simple|presupuesto_semanal)'),
        ),
      ),
    );
    expect(
      sql,
      contains(
        RegExp(
          r'grant select on public\.ali_presupuesto_semanal, public\.ali_lista_simple to authenticated',
        ),
      ),
    );
  });

  test('los trozos de mensaje que la app reconoce siguen en las migraciones', () {
    final minusculas = sql.toLowerCase();
    for (final f in fragmentosDelServidor) {
      expect(minusculas, contains(f), reason: 'ya no está «$f»');
    }
  });

  group('ali_registrar_lote_simple (20261172): el cierre de la compra', () {
    final cierre = migracion(archivoDeRegistrarLote);
    final contrato = rpcsDePresupuesto[TipoColaPresupuesto.registrarLote]!;

    test('nombre, parámetros, tipos y valores por omisión, uno por uno', () {
      expect(funcionRegistrarLote, 'ali_registrar_lote_simple');
      expect(contrato.funcion, funcionRegistrarLote);
      final firma = firmas[funcionRegistrarLote]!;
      // El orden y los nombres de la firma del servidor.
      expect([for (final p in firma.parametros) p.nombre], [
        'p_hogar_id',
        'p_movimiento_id',
        'p_cuenta_origen_id',
        'p_ids',
        'p_nota',
        'p_fecha',
        'p_monto_esperado',
      ]);
      expect([for (final p in firma.parametros) p.tipo], [
        'uuid',
        'uuid',
        'uuid',
        'uuid[]',
        'text',
        'date',
        'bigint',
      ]);
      expect(firma.sinDefault, {
        'p_hogar_id',
        'p_movimiento_id',
        'p_cuenta_origen_id',
        'p_ids',
      });
      // La app manda los mismos y exige SIEMPRE el total confirmado, aunque el
      // servidor lo deje opcional.
      expect(contrato.permitidos, firma.nombres);
      expect(contrato.obligatorios.keys.toSet(), firma.sinDefault);
      expect(contrato.exigidosPorLaApp, {'p_monto_esperado'});
      expect(firma.tipoDe('p_monto_esperado'), 'bigint');
    });

    test('devuelve jsonb y solo se concede a authenticated', () {
      expect(
        cierre,
        matches(RegExp(
          r'returns\s+jsonb\s+language\s+plpgsql',
          caseSensitive: false,
        )),
      );
      expect(
        cierre,
        contains(
          'grant execute on function public.ali_registrar_lote_simple'
          '(uuid, uuid, uuid, uuid[], text, date, bigint) to authenticated',
        ),
      );
      expect(cierre, isNot(contains('to anon')));
      expect(cierre, isNot(contains('to service_role')));
    });

    test('AL001 a AL010 siguen en la migración, cada uno con su clave', () {
      expect(clavesDelCierreDeLote.keys, [
        for (var i = 1; i <= 10; i++) 'AL${i.toString().padLeft(3, '0')}',
      ]);
      for (final MapEntry(key: codigo, value: clave)
          in clavesDelCierreDeLote.entries) {
        expect(
          cierre,
          matches(
            RegExp("errcode\\s*=\\s*'$codigo'\\s*,\\s*message\\s*=\\s*'$clave'"),
          ),
          reason: '$codigo ya no es «$clave»',
        );
      }
      // Y no hay códigos AL nuevos que la app no traduzca.
      final enMigracion = {
        for (final m in RegExp(r"errcode\s*=\s*'(AL\d{3})'").allMatches(cierre))
          m[1]!,
      };
      expect(enMigracion, clavesDelCierreDeLote.keys.toSet());
    });

    test('los demás códigos que la app traduce del cierre existen en el '
        'servidor: 42501, 22023, FN001 y 55000', () {
      for (final c in const ['42501', '22023']) {
        expect(cierre, contains("errcode = '$c'"), reason: c);
      }
      // FN001 y 55000 los lanzan los disparadores y validadores del libro, no
      // la función; siguen escritos en sus migraciones.
      final todas = carpetaDeMigraciones()
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.sql'))
          .map((f) => f.readAsStringSync())
          .join('\n');
      expect(todas, contains("errcode = 'FN001'"));
      expect(todas, contains("errcode = '55000'"));
    });

    test('lo que la app reconoce del texto de 22023 (la fecha) sigue ahí', () {
      expect(cierre.toLowerCase(), contains('hasta 90 días atrás'));
    });

    test('ya no es un tipo de Finanzas: la carga NO lleva el importe como dato '
        'de confianza ni las columnas de un movimiento', () {
      final todos = contrato.permitidos;
      for (final columna in const [
        'monto_centavos',
        'cuenta_destino_id',
        'categoria_id',
        'libro_origen_id',
      ]) {
        expect(todos, isNot(contains(columna)));
      }
      // Es SECURITY INVOKER: valen la RLS y los disparadores de quien llama.
      expect(
        cierre,
        isNot(matches(RegExp(r'security\s+definer', caseSensitive: false))),
      );
    });
  });

  group('ali_fijar_libro_casa (20261174): dueño y pareja fijan el libro', () {
    final fijar = migracion(archivoDeFijarLibroCasa);
    final firma = firmas[funcionFijarLibroCasa]!;

    test('nombre, parámetros y tipos exactos, todos obligatorios', () {
      expect(funcionFijarLibroCasa, 'ali_fijar_libro_casa');
      expect([for (final p in firma.parametros) p.nombre], [
        'p_hogar_id',
        'p_libro_id',
      ]);
      expect(firma.sinDefault, firma.nombres);
      expect(parametrosFijarLibroCasa.keys.toSet(), firma.nombres);
      for (final MapEntry(key: p, value: tipo)
          in parametrosFijarLibroCasa.entries) {
        expect(firma.tipoDe(p), tipo, reason: p);
      }
    });

    test('devuelve {libro_casa_id, ya_estaba}, es SECURITY DEFINER y solo se '
        'concede a authenticated', () {
      expect(
        fijar,
        matches(RegExp(
          r'create function public\.ali_fijar_libro_casa\(p_hogar_id uuid, '
          r'p_libro_id uuid\)\s+returns\s+jsonb',
          caseSensitive: false,
        )),
      );
      expect(fijar, contains("'libro_casa_id'"));
      expect(fijar, contains("'ya_estaba'"));
      expect(
        fijar,
        matches(RegExp(r'security\s+definer', caseSensitive: false)),
      );
      expect(
        fijar,
        contains(
          'grant execute on function public.ali_fijar_libro_casa(uuid, uuid), '
          'public.ali_libro_casa_unico(uuid) to authenticated',
        ),
      );
      expect(fijar, isNot(contains('to anon')));
      expect(fijar, isNot(contains('to service_role')));
    });

    test('los errores que la app traduce de la función existen: 42501 (otro '
        'rol) y 22023 (libro que no es compartido activo del hogar)', () {
      final cuerpo = RegExp(
        r'create function public\.ali_fijar_libro_casa(.*?)\n\$\$;',
        dotAll: true,
      ).firstMatch(fijar)![1]!;
      expect(cuerpo, contains("errcode = '42501'"));
      expect(cuerpo, contains("errcode = '22023'"));
      // Solo el dueño y la pareja; el libro compartido y activo del hogar.
      expect(cuerpo, contains("in ('dueno', 'pareja')"));
      expect(cuerpo, contains("l.tipo = 'compartido' and l.activo"));
    });

    test('el cierre conserva su firma, usa el único libro compartido y sigue '
        'dando AL007 con cero o varios', () {
      expect(
        fijar,
        contains(
          'create or replace function public.ali_registrar_lote_simple('),
      );
      expect(fijar, contains('ali_libro_casa_unico'));
      expect(
        fijar,
        matches(RegExp(
          r"errcode = 'AL007', message = 'lote_libro_casa_sin_elegir'",
        )),
      );
      // La firma efectiva (la última migración manda) no cambió.
      final f = firmas[funcionRegistrarLote]!;
      expect(f.nombres, rpcsDePresupuesto[TipoColaPresupuesto.registrarLote]!.permitidos);
    });

    test('la app ya no escribe ali_ajustes directo: solo lo lee y fija con la '
        'función', () {
      final fuente = File(
        '${Directory.current.path}/lib/app/alimentacion/'
        'repositorio_libro_casa_servidor.dart',
      ).readAsStringSync();
      expect(fuente, contains('fuente.rpc(funcionFijarLibroCasa'));
      expect(fuente, isNot(contains("guardar('ali_ajustes'")));
      expect(fuente, isNot(contains("actualizar('ali_ajustes'")));
      expect(fuente, contains("leer('ali_ajustes')"));
    });
  });

  test('los códigos de error que la app traduce son los que el servidor usa', () {
    for (final codigo in const ['P0002', '22023', '42501', '23505', '54000']) {
      expect(sql, contains("errcode = '$codigo'"), reason: codigo);
    }
  });

  test('el vínculo de reparación se sube después de que exista el gasto en el '
      'libro; el cierre de la compra no depende de él (nivel 0)', () {
    expect(nivelVincularLote, greaterThan(nivelesDeSubidaFinanzas['fin_movimientos']!));
    expect(rpcsDePresupuesto[TipoColaPresupuesto.vincularLote]!.nivel, nivelVincularLote);
    expect(rpcsDePresupuesto[TipoColaPresupuesto.registrarLote]!.nivel, 0);
    for (final MapEntry(key: tipo, value: c) in rpcsDePresupuesto.entries) {
      if (tipo != TipoColaPresupuesto.vincularLote) expect(c.nivel, 0, reason: tipo);
    }
  });

  test('los tipos son personales: nunca con el origen «tablet de la casa»', () {
    for (final tipo in TipoColaPresupuesto.todos) {
      expect(esTipoPersonal(tipo), isTrue, reason: tipo);
    }
    expect(
      prefijosDeTiposPersonales,
      contains(TipoColaPresupuesto.prefijo),
    );
    // Lo demás de Alimentación no se vuelve personal por esto.
    expect(esTipoPersonal('alimentacion.compras'), isFalse);
  });

  test('«Por revisar» nombra el registro sin dinero', () {
    expect(
      descripcionPresupuesto(
        TipoColaPresupuesto.agregarItem,
        '{"p_nombre":"Leche","p_cantidad_milesimas":2000,'
        '"p_precio_unitario_centavos":2850}',
      ),
      'Presupuesto de comida · Agregar un producto: Leche',
    );
    final fijar = descripcionPresupuesto(
      TipoColaPresupuesto.fijarMonto,
      '{"p_monto_centavos":150000}',
    )!;
    expect(fijar, 'Presupuesto de comida · Fijar el monto semanal');
    expect(fijar, isNot(contains('1500')));
    expect(descripcionPresupuesto('finanzas.movimiento', '{}'), isNull);
  });

  group('monto por persona y umbral «Ya casi» (decisión del 11/dic/2026)', () {
    test('fijar y quitar el monto aceptan persona y umbral (opcionales)', () {
      final fijar = rpcsDePresupuesto[TipoColaPresupuesto.fijarMonto]!;
      expect(fijar.opcionales, {
        'p_persona_id': 'uuid',
        'p_umbral_cerca_pb': 'integer',
      });
      final firma = firmas[fijar.funcion]!;
      expect(firma.tipoDe('p_persona_id'), 'uuid');
      expect(firma.tipoDe('p_umbral_cerca_pb'), 'integer');
      expect(firma.sinDefault, {'p_hogar_id', 'p_semana', 'p_monto_centavos'});
      final quitar = rpcsDePresupuesto[TipoColaPresupuesto.quitarMonto]!;
      expect(quitar.opcionales, {'p_persona_id': 'uuid'});
      expect(firmas[quitar.funcion]!.tipoDe('p_persona_id'), 'uuid');
    });

    test('el umbral por omisión y su tope siguen siendo los del servidor', () {
      // 1000 puntos base = 10 %; el servidor acepta de 0 a 5000.
      expect(sql, contains('coalesce(p_umbral_cerca_pb, v_umbral, 1000)'));
      expect(sql, contains('p_umbral_cerca_pb not between 0 and 5000'));
    });

    test('las dos lecturas aceptan p_persona_id', () {
      for (final f in [funcionResumenPresupuesto, funcionEstadoPresupuesto]) {
        expect(parametrosDeLectura[f], contains('p_persona_id'));
        expect(firmas[f]!.tipoDe('p_persona_id'), 'uuid');
        expect(
          firmas[f]!.parametros.firstWhere((p) => p.nombre == 'p_persona_id').tieneDefault,
          isTrue,
        );
      }
    });
  });

  group('libro de la casa: lo que la app lee y escribe de `ali_ajustes`', () {
    final fase7 = migracion('20261126000000_alimentacion_fase7.sql');
    final finanzas = migracion('20261021000000_finanzas_mvp1.sql');

    test('ali_ajustes: columnas, escritura directa solo de libro_casa_id y '
        'RLS de escritura del dueño', () {
      final cuerpo = RegExp(
        r'create table public\.ali_ajustes \((.*?)\n\);',
        dotAll: true,
      ).firstMatch(fase7)![1]!;
      for (final c in const ['hogar_id', 'libro_casa_id']) {
        expect(cuerpo, matches(RegExp('(^|\\s)$c\\s')), reason: c);
      }
      expect(
        fase7,
        contains(
          'grant insert (hogar_id, libro_casa_id), update (hogar_id, libro_casa_id) on public.ali_ajustes to authenticated',
        ),
      );
      // Quién escribe: la política de ajustes del dueño (no la pareja).
      expect(
        fase7,
        contains("ali_puede7(hogar_id, 'ajustes', null, 'escribir')"),
      );
    });

    test('fin_libros: nombre, tipo compartido y activo (los candidatos)', () {
      final cuerpo = RegExp(
        r'create table public\.fin_libros \((.*?)\n\);',
        dotAll: true,
      ).firstMatch(finanzas)![1]!;
      for (final c in const ['id', 'nombre', 'tipo', 'activo']) {
        expect(cuerpo, matches(RegExp('(^|\\s)$c\\s')), reason: c);
      }
      expect(cuerpo, contains("'compartido'"));
    });

    test('el cierre exige el libro guardado (AL007): por eso se guarda antes',
        () {
      expect(sql, contains('lote_libro_casa_sin_elegir'));
    });
  });
}
