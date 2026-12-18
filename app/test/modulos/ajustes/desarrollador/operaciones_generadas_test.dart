import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gravity/modulos/ajustes/desarrollador/operacion_api.dart';
import 'package:gravity/modulos/ajustes/desarrollador/operaciones.g.dart';
import 'package:gravity/nucleo/contratos/roles.dart';
import 'package:gravity/modulos/gravity/ordenes/orden_bicicleta.dart';
import 'package:gravity/modulos/gravity/ordenes/orden_entrenamiento.dart';
import 'package:gravity/nucleo/herramientas/herramientas.dart';

const _comoRegenerar =
    'operaciones.g.dart no coincide con api/openapi.yaml. '
    'Corre en api/: npm install && npm run generar';

/// Raíz del repositorio: la primera carpeta hacia arriba con api/openapi.yaml.
Directory _raiz() {
  var dir = Directory.current.absolute;
  while (true) {
    if (File('${dir.path}/api/openapi.yaml').existsSync()) return dir;
    final padre = dir.parent;
    if (padre.path == dir.path) {
      throw StateError(
        'No encontré api/openapi.yaml desde ${Directory.current.path}',
      );
    }
    dir = padre;
  }
}

/// La misma huella que api/generar_dart.mjs: FNV-1a de 32 bits sobre UTF-8,
/// con saltos de línea \n.
/// RPC de la base de datos que solo leen (no piden confirmación).
const _rpcDeLectura = {
  'misPermisos',
  'aliPorcionesRecomendadas',
  'aliDetalleReembolso',
  'finPuede',
  'finPuedeHogar',
  'finEsMiembro',
  'esCuentaMaestra',
  'cuentaMaestra',
  'finLunes',
  'finSoloLectura',
  'finPuedeSalir',
  'finAdultosConFinanzas',
  // Fase 8, sección Presupuesto (migraciones 20261181 y 20261183): el saldo apartado
  // se calcula y el validador de nombres es una función pura; no escriben.
  'finPrevisionApartado',
  'finPrevisionApartados',
  'finPrevisionTextoValido',
  // Fase 8 (migración 20261132): rango del periodo y aportación calculada; no
  // escriben (la aportación solo lee y suma).
  'finPeriodoRango',
  'finCasaAportacion',
  'finDeudasPuedeVer',
  'finSimularEstrategias',
  'finEstimarIntereses',
  // Migración 20261136: avance de un objetivo (solo lee y calcula).
  'finObjetivoAvance',
  // D24: preguntas sobre la vista temporal de Papá (no escriben).
  'finVistaPapaVigente',
  'finVistaVigenteHogar',
  'finVistaVigenteLibro',
  // Fase 8, bloque 6 (migraciones 20261146 a 20261151): lunes de una fecha,
  // lectura de repartos y la regla del canal de Realtime (no escriben).
  'finFugasLunes',
  'finIngresosPorRepartir',
  'finDispersionPuedeVer',
  'finRepartosAnuladosConMovimientos',
  'finRealtimePuedeSuscribir',
  'avisosPorcentajeBase',
  'habActiva',
  'habHogarDe',
  // Fase 8, modo pareja de la bici (migración 20261157): las tres RPC que solo
  // contestan por la propia sesión (candidatas, estado, pareja vigente).
  'habParejaCandidatas',
  'habParejaEstado',
  'habParejaActual',
  // Migración 20261138: análisis del historial de compra (solo lectura).
  'aliHistorialCompras',
  'aliResumenHistorial',
  // Fase 8, presupuesto de comida simple (migración 20261169): el resumen con
  // cifras y el indicador solo leen y calculan.
  'aliResumenPresupuestoSimple',
  'aliEstadoPresupuestoSimple',
  // Migración 20261174: el único libro compartido activo del hogar (solo lee).
  'aliLibroCasaUnico',
  // Fase 5: preguntas y resúmenes de Cuidados (no escriben).
  'cuiPerfil',
  'cuiPuede',
  'cuiQuienEnTurno',
  'cuiResumenMensual',
  'cuiResumenPapa',
};

/// Libros solo-agregar de Finanzas: no tienen PATCH ni DELETE.
const _soloAgregar = {
  'fin_movimientos',
  'fin_conciliaciones',
  'fin_cierres',
  'fin_cierre_partidas',
  'fin_cierre_abonos',
  'fin_importaciones',
};

/// El texto de la ruta [ruta] en el YAML (todas sus operaciones y respuestas).
String _bloque(String yaml, String ruta) {
  final inicio = yaml.indexOf('\n  $ruta:\n');
  expect(inicio, isNonNegative, reason: 'No encontré $ruta en openapi.yaml');
  final siguiente = RegExp(r'\n  (?:/|\#)|\ncomponents:')
      .firstMatch(yaml.substring(inicio + 1));
  return yaml.substring(
    inicio,
    siguiente == null ? yaml.length : inicio + 1 + siguiente.start,
  );
}

/// El mismo texto con los espacios y saltos de línea colapsados, para buscar
/// frases sin depender de cómo se partió la línea en el YAML.
String _plano(String texto) => texto.replaceAll(RegExp(r'\s+'), ' ');

String _huella(String texto) {
  var h = 0x811c9dc5;
  for (final b in utf8.encode(texto.replaceAll('\r\n', '\n'))) {
    h ^= b;
    h = (h * 0x01000193) & 0xffffffff;
  }
  return 'fnv1a32:${h.toRadixString(16).padLeft(8, '0')}';
}

void main() {
  final raiz = _raiz();
  final yaml = File('${raiz.path}/api/openapi.yaml').readAsStringSync();
  final operaciones = [for (final g in gruposOperaciones) ...g.operaciones];

  test('la huella del archivo generado coincide con openapi.yaml', () {
    expect(_huella('abc'), 'fnv1a32:1a47e90b', reason: 'FNV-1a de referencia');
    expect(huellaEspecificacion, _huella(yaml), reason: _comoRegenerar);
  });

  test('la copia para Swagger UI (especificacion.js) también está al día', () {
    final js = File('${raiz.path}/api/swagger/especificacion.js')
        .readAsStringSync();
    final huellaJs = RegExp(r'// huella: (fnv1a32:[0-9a-f]{8})')
        .firstMatch(js)
        ?.group(1);
    expect(huellaJs, _huella(yaml), reason: _comoRegenerar);
  });

  test('las operaciones generadas son las de openapi.yaml', () {
    final ids = RegExp(
      r'^\s+operationId:\s*(\S+)\s*$',
      multiLine: true,
    ).allMatches(yaml).map((m) => m.group(1)).toList();
    expect(operaciones.map((o) => o.id).toList()..sort(), ids..sort());
    for (final o in operaciones) {
      expect(yaml, contains('\n  ${o.ruta}:\n'), reason: o.ruta);
      expect(o.roles, isNotEmpty, reason: o.id);
      expect(o.resumen, isNotEmpty, reason: o.id);
    }
    expect(gruposOperaciones.map((g) => g.nombre), [
      'Herramientas de GRAVITY',
      'Base de datos',
      'Base de datos · Finanzas',
      'Base de datos · Hábitos',
      'Base de datos · Hábitos · Entrenamiento',
      'Base de datos · Hábitos · Bicicleta',
      'Base de datos · Cuidados',
      'Funciones del servidor',
      'Puente de casa',
    ]);
  });

  test('cada herramienta registrada está documentada igual (D1, D16)', () {
    final porRuta = {for (final o in operaciones) o.ruta: o};
    // «abre el entrenamiento» y «abre la bici» (Fase 8) las define la barra de
    // órdenes y, mientras `nucleo/herramientas` no las registre, no están en
    // registroDeGravity().
    final registradas = [
      ...registroDeGravity().todas,
      for (final h in [
        herramientaAbrirEntrenamientoHabitos,
        herramientaAbrirBicicletaHabitos,
      ])
        if (!registroDeGravity().todas.any((x) => x.nombre == h.nombre)) h,
    ];
    final deFase1 = herramientasFase1().map((h) => h.nombre).toSet();
    for (final h in registradas) {
      final o = porRuta['/herramientas/${h.nombre}'];
      expect(o, isNotNull, reason: '${h.nombre} no está en openapi.yaml');
      expect(o!.metodo, MetodoHttp.post, reason: h.nombre);
      expect(o.roles, h.roles, reason: '${h.nombre}: x-roles');
      expect(o.escribe, h.escribe, reason: '${h.nombre}: x-escribe');
      expect(o.soloLocal, h.soloLocal, reason: '${h.nombre}: x-solo-local');
      expect(
        o.fase,
        const {
              'habitos.abrir_entrenamiento',
              'habitos.abrir_bicicleta',
              'finanzas.abrir_presupuesto',
              'finanzas.abrir_arranque',
            }.contains(h.nombre)
            ? 8
            : h.nombre.startsWith('finanzas.') &&
                  const {
                    'finanzas.resumen_semana',
                    'finanzas.proximos_pagos',
                    'finanzas.ahorro_avance',
                  }.contains(h.nombre)
            ? 2
            : herramientasFase3().any((x) => x.nombre == h.nombre)
            ? 3
            : deFase1.contains(h.nombre)
            ? 1
            : 0,
        reason: '${h.nombre}: x-fase',
      );
    }
    final documentadas = operaciones
        .where(
          (o) => o.ruta.startsWith('/herramientas/') && !o.ruta.contains('{'),
        )
        .map((o) => o.ruta.substring('/herramientas/'.length));
    expect(
      documentadas.toSet(),
      registradas.map((h) => h.nombre).toSet(),
      reason: 'openapi.yaml documenta una herramienta que no existe',
    );
  });

  test(
    'en la base de datos todo escribe con confirmación y nada va a la IA',
    () {
      final base = gruposOperaciones.where(
        (g) => g.nombre.startsWith('Base de datos'),
      );
      expect(base, hasLength(6));
      for (final o in base.expand((g) => g.operaciones)) {
        expect(o.soloLocal, isTrue, reason: o.id);
        final esLectura =
            o.metodo == MetodoHttp.get || _rpcDeLectura.contains(o.id);
        expect(o.escribe, !esLectura, reason: o.id);
      }
    },
  );

  group('Finanzas (Fase 1, D3, D19)', () {
    final finanzas = gruposOperaciones
        .firstWhere((g) => g.nombre == 'Base de datos · Finanzas')
        .operaciones;
    final migracion = File(
      '${raiz.path}/supabase/migrations/20261021000000_finanzas_mvp1.sql',
    ).readAsStringSync();

    test('la muestra de la Fase 0 ya no existe', () {
      expect(migracion, contains('drop table public.finanzas_muestra'));
      expect(yaml, isNot(contains('finanzas_muestra')));
      expect(operaciones.where((o) => o.ruta.contains('muestra')), isEmpty);
    });

    test('cada tabla y vista fin_* de la migración está documentada', () {
      final tablas = RegExp(r'create (?:table|view) public\.(fin_\w+)')
          .allMatches(migracion)
          .map((m) => m.group(1)!)
          .toSet();
      expect(tablas, hasLength(23));
      final rutas = finanzas.map((o) => o.ruta).toSet();
      for (final tabla in tablas) {
        expect(rutas, contains('/rest/v1/$tabla'), reason: tabla);
      }
    });

    test('las funciones de Finanzas y de la cuenta maestra están documentadas '
        'y existen en la migración', () {
      const funciones = {
        'fin_puede': 'finPuede',
        'fin_puede_hogar': 'finPuedeHogar',
        'fin_es_miembro': 'finEsMiembro',
        'es_cuenta_maestra': 'esCuentaMaestra',
        'fin_registrar_consulta_maestra': 'finRegistrarConsultaMaestra',
        'cuenta_maestra': 'cuentaMaestra',
        'asignar_cuenta_maestra': 'asignarCuentaMaestra',
        'fin_crear_libro_representado': 'finCrearLibroRepresentado',
        'fin_lunes': 'finLunes',
      };
      final porRuta = {for (final o in finanzas) o.ruta: o};
      for (final MapEntry(key: funcion, value: id) in funciones.entries) {
        expect(
          migracion,
          contains('create function public.$funcion('),
          reason: funcion,
        );
        final o = porRuta['/rest/v1/rpc/$funcion'];
        expect(o, isNotNull, reason: funcion);
        expect(o!.id, id);
        expect(o.metodo, MetodoHttp.post, reason: funcion);
      }
    });

    test('nada de Finanzas va a la IA (D3) y solo es de dueño y pareja', () {
      const deTodos = {'esCuentaMaestra', 'cuentaMaestra'};
      const soloDueno = {
        'asignarCuentaMaestra',
        'finCrearLibroRepresentado',
        'finNombrarAlbacea',
        'finResponderVista',
        // Fase 8 (migración 20261133): «Solo el dueño fija la referencia».
        'finCasaFijarReferencia',
      };
      // D24 (fase 4): el familiar pide y consulta la vista temporal de Papá;
      // el dueño la autoriza. Es la única excepción a «solo dueño y pareja».
      const soloFamiliar = {
        'finPedirVistaPapa',
        'finVistaPapaVigente',
        'finVistaVigenteHogar',
        'finVistaVigenteLibro',
        'finRegistrarConsultaVista',
      };
      for (final o in finanzas) {
        expect(o.soloLocal, isTrue, reason: o.id);
        // 8 = ampliaciones de Finanzas (transferencias y casa, migraciones
        // 20261132 y 20261133; docs/specs/fase-8-finanzas-ampliaciones.md).
        expect(o.fase, anyOf(1, 2, 4, 8), reason: o.id);
        if (deTodos.contains(o.id)) {
          expect(o.roles, Rol.values.toSet(), reason: o.id);
        } else if (soloDueno.contains(o.id)) {
          expect(o.roles, {Rol.dueno}, reason: o.id);
        } else if (o.id == 'leerFinVistasSolicitadas') {
          // El familiar lee las suyas y el dueño las del hogar (D24).
          expect(o.roles, {Rol.dueno, Rol.familiar}, reason: o.id);
        } else if (soloFamiliar.contains(o.id)) {
          expect(o.roles, {Rol.familiar}, reason: o.id);
        } else {
          expect(o.roles, {Rol.dueno, Rol.coadministrador}, reason: o.id);
        }
      }
    });

    group('salvaguardas de 20261023000000_finanzas_salvaguardas.sql', () {
      final salvaguardas = File(
        '${raiz.path}/supabase/migrations/'
        '20261023000000_finanzas_salvaguardas.sql',
      ).readAsStringSync();

      test('I2: la consulta de la cuenta maestra (boolean, 30 minutos, vacío '
          'sin error) coincide con la migración', () {
        expect(salvaguardas, contains("interval '30 minutes'"));
        expect(salvaguardas, contains("'finanzas.consulta_maestra'"));
        final consulta = _bloque(
          yaml,
          '/rest/v1/rpc/fin_registrar_consulta_maestra',
        );
        expect(consulta, contains('30 minutos'));
        expect(consulta, contains('sin error'));
        expect(consulta, contains('type: boolean'));
        expect(consulta, contains('`false`'));
        expect(consulta, contains('finanzas.consulta_maestra'));
        expect(consulta, contains('42501'));
        // La portada (libros y miembros) se ve sin consulta; el contenido no.
        for (final ruta in ['fin_libros', 'fin_libro_miembros']) {
          expect(
            _plano(_bloque(yaml, '/rest/v1/$ruta')),
            contains('sin consulta'),
            reason: ruta,
          );
        }
        for (final ruta in [
          'fin_movimientos',
          'fin_cuentas',
          'fin_semanas',
          'fin_cierres',
          'fin_v_saldos',
        ]) {
          expect(
            _plano(_bloque(yaml, '/rest/v1/$ruta')),
            contains('ve vacío'),
            reason: ruta,
          );
        }
      });

      test('I5: la bitácora reserva al servidor las acciones finanzas* y las '
          'tablas fin_* para todo rol de la app', () {
        expect(salvaguardas, contains("accion !~* '^\\s*finanzas'"));
        expect(salvaguardas, contains('fin_'));
        final bitacora = _bloque(yaml, '/rest/v1/bitacora');
        expect(bitacora, contains('empiece por\n        `finanzas`'));
        expect(bitacora, contains('`fin_*`'));
        expect(bitacora, contains('42501'));
        expect(bitacora, contains("pattern: '^finanzas'"));
        // Las tres acciones que deja el servidor, con su ejemplo de lectura.
        for (final accion in [
          'finanzas.consulta_maestra',
          'finanzas.maestra_asignada',
          'finanzas.salida_libro_representado',
        ]) {
          expect(salvaguardas, contains("'$accion'"), reason: accion);
          expect(bitacora, contains('accion: $accion'), reason: accion);
          expect(yaml, contains('- $accion'), reason: accion);
        }
      });

      test('I3: el libro de Papá exige en_nombre_de y motivo (23514) y la '
          'salida a un libro personal deja su entrada', () {
        expect(salvaguardas, contains("errcode = '23514'"));
        expect(salvaguardas, contains('en_nombre_de'));
        expect(salvaguardas, contains("'finanzas.salida_libro_representado'"));
        final movimientos = _bloque(yaml, '/rest/v1/fin_movimientos');
        expect(movimientos, contains('`en_nombre_de`'));
        expect(movimientos, contains('`motivo`'));
        expect(movimientos, contains('23514'));
        expect(movimientos, contains('finanzas.salida_libro_representado'));
        expect(movimientos, contains('salida:'));
      });

      test('M10: asignar la cuenta maestra deja finanzas.maestra_asignada', () {
        expect(salvaguardas, contains("'finanzas.maestra_asignada'"));
        final asignar = _bloque(yaml, '/rest/v1/rpc/asignar_cuenta_maestra');
        expect(asignar, contains('finanzas.maestra_asignada'));
        expect(asignar, contains('anterior_persona_id'));
        expect(asignar, contains('nueva_persona_id'));
      });

      test('I1: los miembros de un libro compartido (42501 y 22023)', () {
        expect(
          salvaguardas,
          contains('Un libro compartido no baja de 2 miembros'),
        );
        final miembros = _bloque(yaml, '/rest/v1/fin_libro_miembros');
        expect(miembros, contains('42501'));
        expect(miembros, contains('22023'));
        expect(miembros, contains('2 miembros vigentes'));
      });

      test('M6: la maestra que no es la dueña no cambia la configuración del '
          'hogar', () {
        expect(salvaguardas, contains("<> 'dueno'"));
        for (final ruta in [
          'fin_categorias',
          'fin_cuentas',
          'fin_dias_inhabiles',
          'fin_importaciones',
          'rpc/fin_puede_hogar',
        ]) {
          expect(
            _bloque(yaml, '/rest/v1/$ruta'),
            contains('(M6)'),
            reason: ruta,
          );
        }
      });

      test('ninguna función nueva es llamable desde la API: las internas no '
          'tienen operación', () {
        final revoke = RegExp(
          r'revoke execute on function([^;]*?)\s+from public, anon, '
          r'authenticated, service_role;',
          dotAll: true,
        ).firstMatch(salvaguardas)!.group(1)!;
        final internas = RegExp(r'public\.(\w+)\(')
            .allMatches(revoke)
            .map((m) => m.group(1)!)
            .toSet();
        expect(internas, {
          'fin_vigencia_consulta_maestra',
          'fin_adulto_con_finanzas',
          'fin_libro_miembros_proteger',
          'fin_movimientos_representado',
          'fin_movimientos_salida_representado',
        });
        // Las que crea esta migración (no `or replace`) son todas internas.
        final nuevas = RegExp(r'create function public\.(\w+)\(')
            .allMatches(salvaguardas)
            .map((m) => m.group(1)!)
            .toSet();
        expect(nuevas, internas);
        for (final nombre in internas) {
          expect(yaml, isNot(contains('/rpc/$nombre')), reason: nombre);
          expect(
            operaciones.map((o) => o.ruta),
            isNot(contains('/rest/v1/rpc/$nombre')),
            reason: nombre,
          );
        }
      });
    });

    group('respuestas del dueño de 20261024000000_finanzas_respuestas_dueno.sql', () {
      final respuestas = File(
        '${raiz.path}/supabase/migrations/'
        '20261024000000_finanzas_respuestas_dueno.sql',
      ).readAsStringSync();

      /// Nombres de funciones (`public.x(`) de las sentencias que empiezan con
      /// [inicio] y terminan en [fin].
      Set<String> funciones(String inicio, String fin) => {
        for (final m in RegExp(
          '$inicio([^;]*?)$fin',
          dotAll: true,
        ).allMatches(respuestas))
          for (final f in RegExp(r'public\.(\w+)\(').allMatches(m.group(1)!))
            f.group(1)!,
      };

      test('fin_libros.visibilidad: privada por omisión, solo compartidos; '
          'creado_por no lo manda la app', () {
        expect(
          respuestas,
          contains("check (visibilidad in ('privada', 'publica'))"),
        );
        expect(respuestas, contains("default 'privada'"));
        expect(
          respuestas,
          contains("tipo = 'compartido' or visibilidad = 'privada'"),
        );
        // creado_por no está en los privilegios de INSERT ni de UPDATE.
        final privilegios = RegExp(
          r'grant insert \(([^)]*)\),\s*update \(([^)]*)\)\s*on public\.fin_libros',
        ).firstMatch(respuestas)!;
        for (final i in [1, 2]) {
          expect(privilegios.group(i), contains('visibilidad'));
          expect(privilegios.group(i), isNot(contains('creado_por')));
        }
        expect(
          respuestas,
          contains(
            "'El administrador de un libro lo cambia solo el servidor.'",
          ),
        );

        final libros = _plano(_bloque(yaml, '/rest/v1/fin_libros'));
        expect(libros, contains('`visibilidad`'));
        expect(libros, contains('`publica`'));
        expect(libros, contains('`privada`'));
        expect(libros, contains('mandar `creado_por` responde 403 (42501)'));
        expect(libros, contains('solo quien lo creó cambia la `visibilidad`'));
        final esquema = _plano(yaml);
        expect(esquema, contains('enum: [privada, publica] default: privada'));
        expect(esquema, contains('El administrador del libro (quien lo creó)'));
      });

      test(
        'quitar a otro, reactivar y el relevo siguen la migración (la salida '
        'la cambió 20261025)',
        () {
          // El orden del relevo es el de la migración; el efecto de salirse con
          // menos de 2 miembros lo reemplazó 20261025000000 (ver su grupo).
          expect(respuestas, contains('order by m.desde, m.id'));
          final miembros = _plano(_bloque(yaml, '/rest/v1/fin_libro_miembros'));
          expect(
            miembros,
            contains('**salirse** es un `PATCH` a la propia fila'),
          );
          expect(miembros, contains('`hasta` = ahora'));
          expect(miembros, contains('pasa al miembro vigente más antiguo'));
          expect(miembros, contains('ni con `upsert`'));
          expect(miembros, contains('403 (42501)'));
          expect(miembros, contains('400, 22023'));
          expect(miembros, contains('2 miembros vigentes'));
          final libros = _plano(_bloque(yaml, '/rest/v1/fin_libros'));
          expect(
            libros,
            contains('lo archiva (`activo: false`) o lo reactiva'),
          );
          expect(libros, contains('archivado es de solo lectura'));
        },
      );

      test('un libro archivado rechaza movimientos', () {
        expect(respuestas, contains('-- archivado: solo lectura'));
        final movimientos = _plano(_bloque(yaml, '/rest/v1/fin_movimientos'));
        expect(
          movimientos,
          contains(
            'Un libro archivado (`fin_libros.activo` = `false`) rechaza',
          ),
        );
        expect(movimientos, contains('403 (42501)'));
        expect(
          _plano(_bloque(yaml, '/rest/v1/rpc/fin_puede')),
          contains('(archivado = solo lectura)'),
        );
      });

      test('crear_invitacion(..., p_es_maestra) e invitaciones.es_maestra', () {
        expect(respuestas, contains('p_es_maestra boolean default false'));
        expect(
          respuestas,
          contains("check (not es_maestra or rol = 'coadministrador')"),
        );
        expect(
          respuestas,
          contains('La cuenta maestra se invita con el rol coadministrador.'),
        );
        expect(
          respuestas,
          contains('Ese correo ya es de un miembro del hogar'),
        );
        final invitar = _plano(_bloque(yaml, '/rest/v1/rpc/crear_invitacion'));
        expect(invitar, contains('p_es_maestra:'));
        expect(invitar, contains('type: boolean default: false'));
        expect(invitar, contains('`p_es_maestra: true`'));
        expect(invitar, contains('El rol debe ser `coadministrador`'));
        expect(
          invitar,
          contains('no puede ser el de un miembro vigente del hogar'),
        );
        expect(invitar, contains('400, 22023'));
        expect(
          _plano(_bloque(yaml, '/rest/v1/invitaciones')),
          contains('es_maestra'),
        );
        expect(
          _plano(yaml),
          contains(
            'es_maestra: type: boolean default: false description: >- Invitación a la cuenta maestra',
          ),
        );
        final aceptar = _plano(
          _bloque(yaml, '/rest/v1/rpc/aceptar_invitacion'),
        );
        expect(aceptar, contains('finanzas.maestra_asignada'));
        expect(aceptar, contains('invitada_por'));
        final acciones = RegExp(r"'(finanzas\.[a-z_]+)'")
            .allMatches(respuestas)
            .map((m) => m.group(1)!)
            .toSet();
        // Las únicas acciones que escribe (o lee) esta migración ya estaban
        // documentadas: no agrega acciones de bitácora nuevas.
        expect(acciones, {
          'finanzas.consulta_maestra',
          'finanzas.maestra_asignada',
        });
        for (final accion in acciones) {
          expect(_plano(_bloque(yaml, '/rest/v1/bitacora')), contains(accion));
        }
      });

      test('la maestra que no es la dueña es de solo lectura total y no lleva '
          'libro', () {
        expect(
          respuestas,
          contains("public.rol_en_hogar(p_hogar_id) <> 'dueno'"),
        );
        expect(
          respuestas,
          contains('La cuenta maestra es solo lectura: no lleva libros.'),
        );
        expect(respuestas, contains('not public.fin_solo_lectura(hogar_id)'));
        final solo = _bloque(yaml, '/rest/v1/rpc/fin_solo_lectura');
        expect(solo, contains('operationId: finSoloLectura'));
        expect(solo, contains('x-solo-local: true'));
        final puede = _plano(_bloque(yaml, '/rest/v1/rpc/fin_puede'));
        expect(
          puede,
          contains(
            'La cuenta maestra que no es la dueña nunca escribe ni administra',
          ),
        );
        expect(
          _plano(_bloque(yaml, '/rest/v1/fin_libros')),
          contains('no crea libros (solo lectura total, 403, 42501)'),
        );
        expect(
          _plano(_bloque(yaml, '/rest/v1/fin_libro_miembros')),
          contains('no puede ser miembro de ningún libro (400, 22023'),
        );
        final asignar = _plano(
          _bloque(yaml, '/rest/v1/rpc/asignar_cuenta_maestra'),
        );
        expect(respuestas, contains('no puede llevar un libro propio'));
        expect(asignar, contains('que no lleve libro propio'));
        expect(asignar, contains('400 (22023'));
      });

      test('cuentas de periodo se archivan con saldo; archivar una categoría '
          'archiva su cuenta de gasto', () {
        expect(respuestas, contains("old.clase in ('activo', 'pasivo')"));
        expect(
          respuestas,
          contains('create function public.fin_categorias_archivar_cuenta()'),
        );
        final cuentas = _plano(_bloque(yaml, '/rest/v1/fin_cuentas'));
        expect(cuentas, contains('solo en las cuentas de activo y pasivo'));
        expect(cuentas, contains('400, 22023'));
        expect(cuentas, isNot(contains('55000).')));
        expect(
          _plano(_bloque(yaml, '/rest/v1/fin_categorias')),
          contains('Archivar una categoría archiva su cuenta de gasto'),
        );
        expect(
          _plano(_bloque(yaml, '/rest/v1/fin_movimientos')),
          contains('cuentas de gasto o ingreso archivadas'),
        );
      });

      test('las funciones que las reglas llaman son operaciones; las de '
          'triggers, no', () {
        final llamables = funciones(
          r'grant execute on function',
          r'to authenticated',
        );
        expect(llamables, {
          'crear_invitacion',
          'fin_solo_lectura',
          'fin_puede_salir',
        });
        final retiradas = funciones(
          r'revoke execute on function',
          r'from public, anon, authenticated, service_role',
        );
        final internas = retiradas.difference(llamables);
        expect(internas, {
          'fin_libro_miembros_sin_maestra',
          'fin_libros_proteger',
          'fin_categorias_archivar_cuenta',
        });
        final rutas = operaciones.map((o) => o.ruta).toSet();
        for (final nombre in llamables) {
          expect(rutas, contains('/rest/v1/rpc/$nombre'), reason: nombre);
        }
        for (final nombre in internas) {
          expect(
            rutas,
            isNot(contains('/rest/v1/rpc/$nombre')),
            reason: nombre,
          );
          expect(yaml, isNot(contains('/rpc/$nombre')), reason: nombre);
        }
      });
    });

    group('compartidos privados de 20261025000000_finanzas_compartidos_privados.sql', () {
      final privados = File(
        '${raiz.path}/supabase/migrations/'
        '20261025000000_finanzas_compartidos_privados.sql',
      ).readAsStringSync();

      test('salirse con menos de 2 miembros deja el libro activo y privado; '
          'ya no se archiva solo', () {
        // La migración: privado y sin tocar `activo`.
        expect(
          privados,
          contains("visibilidad = case when v_otros < 2 then 'privada'"),
        );
        expect(privados, isNot(contains('activo = case')));
        expect(privados, contains('NUNCA se archiva solo'));
        expect(privados, contains('order by m.desde, m.id'));

        final miembros = _plano(_bloque(yaml, '/rest/v1/fin_libro_miembros'));
        expect(miembros, contains('el libro **no se archiva**'));
        expect(
          miembros,
          contains('sigue `activo` y pasa a `visibilidad` = `privada`'),
        );
        expect(
          miembros,
          contains('el miembro que queda es el administrador (`creado_por`)'),
        );
        expect(
          miembros,
          contains('`creado_por` pasa al miembro vigente más antiguo'),
        );
        expect(
          miembros,
          contains(
            'cambio de `fin_libros` que hace el servidor queda en la bitácora',
          ),
        );
        // Y lo que se documentó antes del cambio ya no está.
        final todo = _plano(yaml);
        for (final viejo in [
          'el servidor archiva el libro',
          'lo archivan solos',
          'Un libro compartido no baja de 2 miembros vigentes"; para dejar de usarlo',
          'salirse siempre se puede',
        ]) {
          expect(todo, isNot(contains(viejo)), reason: viejo);
        }
        final libros = _plano(_bloque(yaml, '/rest/v1/fin_libros'));
        expect(
          libros,
          contains('Archivar es solo la decisión explícita del administrador'),
        );
        expect(libros, contains('nunca ocurre solo'));
        expect(libros, contains('Reactivarlo no exige 2 miembros'));
        expect(
          todo,
          contains(
            '`false` = archivado por su administrador (nunca ocurre solo)',
          ),
        );
        expect(
          todo,
          contains(
            'Pasa sola a `privada` cuando quedan menos de 2 miembros vigentes.',
          ),
        );
      });

      test('el último miembro no puede salirse (22023) ni lo saca nadie', () {
        expect(
          privados,
          contains(
            'El último miembro de un libro compartido no puede salirse.',
          ),
        );
        expect(privados, contains("errcode = '22023'"));
        expect(privados, contains('if v_otros = 0 then'));
        final miembros = _plano(_bloque(yaml, '/rest/v1/fin_libro_miembros'));
        expect(
          miembros,
          contains('El **último miembro vigente no puede salirse**'),
        );
        expect(
          miembros,
          contains(
            '"El último miembro de un libro compartido no puede salirse"',
          ),
        );
        expect(miembros, contains('400, 22023'));
        // La RPC de "puedo salirme" avisa que el servidor aún puede rechazarlo.
        final puedeSalir = _plano(
          _bloque(yaml, '/rest/v1/rpc/fin_puede_salir'),
        );
        expect(puedeSalir, contains('Si es el último miembro vigente'));
        expect(puedeSalir, contains('22023'));
      });

      test(
        'quitar a otro dejando menos de 2 ya no da 22023: pasa a privado',
        () {
          // La migración trata igual salirse que ser sacado (ya no hay un
          // `elsif v_otros < 2 then raise` solo para el que saca a otro).
          expect(privados, isNot(contains('elsif v_otros < 2')));
          expect(
            privados,
            contains('Quitar a otro dejando menos de 2 se trata igual'),
          );
          final miembros = _plano(_bloque(yaml, '/rest/v1/fin_libro_miembros'));
          expect(
            miembros,
            contains(
              'Si al salir (o al sacar a alguien) quedan menos de 2 miembros vigentes',
            ),
          );
          expect(miembros, isNot(contains('nunca deja menos de 2')));
        },
      );

      test('fin_adultos_con_finanzas(hogar) -> (persona_id, nombre_visible, '
          'rol): solo authenticated, sin la maestra no dueña', () {
        expect(
          privados,
          contains(
            'create function public.fin_adultos_con_finanzas(p_hogar_id uuid)',
          ),
        );
        expect(
          privados,
          contains(
            'returns table (persona_id uuid, nombre_visible text, rol text)',
          ),
        );
        expect(
          privados,
          contains("and not (m.es_maestra and m.rol <> 'dueno')"),
        );
        expect(
          privados,
          contains(
            'revoke execute on function public.fin_adultos_con_finanzas(uuid) from public, anon, authenticated, service_role;',
          ),
        );
        expect(
          privados,
          contains(
            'grant execute on function public.fin_adultos_con_finanzas(uuid) to authenticated;',
          ),
        );
        final adultos = operaciones.singleWhere(
          (o) => o.ruta == '/rest/v1/rpc/fin_adultos_con_finanzas',
        );
        expect(adultos.id, 'finAdultosConFinanzas');
        expect(adultos.metodo, MetodoHttp.post);
        expect(adultos.roles, {Rol.dueno, Rol.coadministrador});
        expect(adultos.escribe, isFalse);
        expect(adultos.soloLocal, isTrue);
        expect(adultos.fase, 1);
        final bloque = _plano(
          _bloque(yaml, '/rest/v1/rpc/fin_adultos_con_finanzas'),
        );
        expect(
          bloque,
          contains('Nunca devuelve familiar, cuidador ni Casa, ni a Papá'),
        );
        expect(bloque, contains('ni la cuenta maestra que no es la dueña'));
        expect(bloque, contains('cero filas, sin error'));
        expect(
          bloque,
          contains(
            '`#/components/schemas/FinAdultoConFinanzas`'.replaceAll('`', "'"),
          ),
        );
        // El esquema de la fila.
        final esquema = _plano(yaml);
        expect(
          esquema,
          contains(
            'FinAdultoConFinanzas: type: object description: Una fila de `fin_adultos_con_finanzas`. properties: persona_id: \$ref: \'#/components/schemas/Uuid\' nombre_visible: type: string maxLength: 80 rol: type: string enum: [dueno, coadministrador]',
          ),
        );
      });

      test('toda función fin_* que las migraciones conceden a authenticated '
          'tiene operación', () {
        final migraciones = Directory('${raiz.path}/supabase/migrations')
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.sql'));
        final llamables = <String>{
          for (final f in migraciones)
            for (final m in RegExp(
              r'grant execute on function([^;]*?)\bto authenticated',
              dotAll: true,
            ).allMatches(f.readAsStringSync()))
              for (final fn in RegExp(
                r'public\.(fin_\w+)\(',
              ).allMatches(m.group(1)!))
                fn.group(1)!,
        };
        expect(
          llamables,
          containsAll(<String>{
            'fin_puede',
            'fin_puede_hogar',
            'fin_es_miembro',
            'fin_lunes',
            'fin_registrar_consulta_maestra',
            'fin_crear_libro_representado',
            'fin_solo_lectura',
            'fin_puede_salir',
            'fin_adultos_con_finanzas',
            'fin_nombrar_albacea',
            'fin_emitir_aviso',
          }),
        );
        final rutas = operaciones.map((o) => o.ruta).toSet();
        for (final nombre in llamables) {
          expect(rutas, contains('/rest/v1/rpc/$nombre'), reason: nombre);
        }
      });
    });

    group(
      'endurecimiento de 20261026000000_finanzas_endurecimiento_1b.sql',
      () {
        final endurecimiento = File(
          '${raiz.path}/supabase/migrations/'
          '20261026000000_finanzas_endurecimiento_1b.sql',
        ).readAsStringSync();

        test(
          'N1: el tope de la bitácora (54000, 4 KB, 500 en 24 horas) coincide '
          'con la migración',
          () {
            expect(endurecimiento, contains("errcode = '54000'"));
            expect(
              endurecimiento,
              contains('c_max_entradas constant integer := 500'),
            );
            expect(
              endurecimiento,
              contains('c_max_bytes    constant integer := 4096'),
            );
            expect(endurecimiento, contains("interval '24 hours'"));
            expect(
              endurecimiento,
              contains("if current_user <> 'authenticated' then"),
            );
            final bitacora = _plano(_bloque(yaml, '/rest/v1/bitacora'));
            expect(bitacora, contains('4 KB'));
            expect(bitacora, contains('500 entradas propias en 24 horas'));
            expect(bitacora, contains('54000'));
            expect(bitacora, contains('la sentencia entera se deshace'));
            expect(bitacora, contains('lo deja en "requiere atención"'));
            expect(bitacora, contains('familiar, cuidador y la cuenta Hogar'));
            expect(bitacora, contains("'500':"));
            expect(bitacora, contains("code: '54000'"));
            // Los códigos de error de Finanzas lo mencionan.
            expect(_plano(yaml), contains('`54000` límite'));
          },
        );

        test(
          'N2: el motivo exige 3 caracteres visibles (23514) en movimientos, '
          'conciliaciones y esquemas',
          () {
            expect(endurecimiento, contains(">= 3"));
            expect(
              endurecimiento,
              contains(
                'create function public.fin_motivo_valido(p_motivo text)',
              ),
            );
            expect(
              endurecimiento,
              contains(
                'create trigger fin_c_motivo before insert on public.fin_movimientos',
              ),
            );
            expect(
              endurecimiento,
              contains(
                'create trigger fin_c_motivo before insert on public.fin_conciliaciones',
              ),
            );
            expect(endurecimiento, contains("errcode = '23514'"));
            final movimientos = _plano(
              _bloque(yaml, '/rest/v1/fin_movimientos'),
            );
            expect(
              movimientos,
              contains('necesita al menos 3 caracteres visibles'),
            );
            expect(
              movimientos,
              contains('espacios Unicode y caracteres invisibles no cuentan'),
            );
            expect(movimientos, contains('23514'));
            final conciliaciones = _plano(
              _bloque(yaml, '/rest/v1/fin_conciliaciones'),
            );
            expect(conciliaciones, contains('al menos 3 caracteres visibles'));
            expect(conciliaciones, contains('23514'));
            final todo = _plano(yaml);
            expect(
              todo,
              contains(
                'al menos 3 caracteres visibles, sin contar espacios, saltos de línea ni caracteres invisibles (23514, N2)',
              ),
            );
          },
        );

        test('N3: toda salida del libro de papá hacia otro libro deja su '
            'entrada', () {
          final inicio = endurecimiento.indexOf(
            'create or replace function public.fin_movimientos_salida_representado()',
          );
          final cuerpo = endurecimiento.substring(
            inicio,
            endurecimiento.indexOf(
              r'$$;',
              endurecimiento.indexOf(r'as $$', inicio),
            ),
          );
          expect(cuerpo, contains("o.tipo = 'representado'"));
          expect(
            cuerpo,
            contains('new.libro_origen_id <> new.libro_destino_id'),
          );
          // Ya no se pide que el destino sea un libro personal.
          expect(cuerpo, isNot(contains("'personal'")));
          final todo = _plano(yaml);
          expect(
            todo,
            contains('hacia cualquier otro libro, personal o compartido'),
          );
          expect(todo, isNot(contains('hacia un libro personal deja')));
          expect(todo, isNot(contains('hacia un libro personal; `detalle`')));
          expect(
            _plano(_bloque(yaml, '/rest/v1/fin_movimientos')),
            contains('no es una salida de libro'),
          );
        });

        test(
          'N4: fin_nombrar_albacea (solo el dueño) y su entrada de bitácora',
          () {
            expect(
              endurecimiento,
              contains('create function public.fin_nombrar_albacea('),
            );
            expect(endurecimiento, contains("p_papel text default 'albacea'"));
            expect(endurecimiento, contains('returns uuid'));
            expect(endurecimiento, contains("'finanzas.albacea_nombrado'"));
            expect(
              endurecimiento,
              contains("'anterior_persona_id', v_anterior"),
            );
            expect(
              endurecimiento,
              contains(
                'grant execute on function public.fin_nombrar_albacea(uuid, uuid, text) to authenticated;',
              ),
            );
            final albacea = operaciones.singleWhere(
              (o) => o.ruta == '/rest/v1/rpc/fin_nombrar_albacea',
            );
            expect(albacea.id, 'finNombrarAlbacea');
            expect(albacea.metodo, MetodoHttp.post);
            expect(albacea.roles, {Rol.dueno});
            expect(albacea.escribe, isTrue);
            expect(albacea.soloLocal, isTrue);
            expect(albacea.fase, 1);
            final bloque = _bloque(yaml, '/rest/v1/rpc/fin_nombrar_albacea');
            final plano = _plano(bloque);
            expect(plano, contains('required: [p_libro_id, p_persona_id]'));
            expect(
              plano,
              contains('enum: [albacea, albacea_suplente] default: albacea'),
            );
            expect(plano, contains('403 (42501), exista o no el libro'));
            expect(plano, contains('Responde 400 (22023)'));
            expect(plano, contains('`finanzas.albacea_nombrado`'));
            expect(plano, contains('`anterior_persona_id`'));
            expect(plano, contains("'#/components/schemas/Uuid'"));
            // La acción de bitácora está en el esquema, el ejemplo y la descripción.
            final bitacora = _plano(_bloque(yaml, '/rest/v1/bitacora'));
            expect(bitacora, contains('`finanzas.albacea_nombrado`'));
            expect(_plano(yaml), contains('- finanzas.albacea_nombrado'));
          },
        );

        test('N5: el administrador que deja de ser adulto con Finanzas pasa el '
            'cargo y, con menos de 2, el libro queda privado', () {
          expect(
            endurecimiento,
            contains('create trigger fin_z_relevo_administrador'),
          );
          expect(
            endurecimiento,
            contains('after update of rol, activa, hasta on public.membresias'),
          );
          expect(
            endurecimiento,
            contains(
              "visibilidad = case when cardinality(v_vigentes) < 2 then 'privada'",
            ),
          );
          expect(endurecimiento, isNot(contains('activo = case')));
          final todo = _plano(yaml);
          expect(
            todo,
            contains(
              'deja de ser adulto con Finanzas del hogar por una baja o un cambio de rol, N5',
            ),
          );
          expect(
            _plano(_bloque(yaml, '/rest/v1/membresias')),
            contains('lo deja privado (N5); nunca lo archiva'),
          );
        });

        test('las funciones internas de la migración no tienen operación', () {
          final retiradas =
              RegExp(
                    r'revoke execute on function([^;]*?)from public, anon, authenticated, service_role;',
                    dotAll: true,
                  )
                  .allMatches(endurecimiento)
                  .expand(
                    (m) =>
                        RegExp(r'public\.(\w+)\(')
                            .allMatches(m.group(1)!)
                            .map((f) => f.group(1)!),
                  )
                  .toSet();
          // La única que la app llama la concede aparte (grant ... to authenticated).
          retiradas.remove('fin_nombrar_albacea');
          expect(retiradas, {
            'bitacora_tope_por_persona',
            'fin_motivo_valido',
            'fin_motivo_validar',
            'fin_libro_asegurar_administrador',
            'fin_membresia_relevo_administrador',
          });
          for (final nombre in retiradas) {
            expect(yaml, isNot(contains('/rpc/$nombre')), reason: nombre);
          }
        });

        test('toda acción finanzas.* que escriben las migraciones está '
            'documentada en la bitácora', () {
          final migraciones = Directory('${raiz.path}/supabase/migrations')
              .listSync()
              .whereType<File>()
              .where((f) => f.path.endsWith('.sql'));
          final acciones = <String>{
            for (final f in migraciones)
              for (final m in RegExp(
                r"'(finanzas\.[a-z_]+)'",
              ).allMatches(f.readAsStringSync()))
                m.group(1)!,
          };
          expect(
            acciones,
            containsAll(<String>{
              'finanzas.consulta_maestra',
              'finanzas.maestra_asignada',
              'finanzas.salida_libro_representado',
              'finanzas.albacea_nombrado',
              'finanzas.consulta_vista',
            }),
          );
          final bitacora = _plano(_bloque(yaml, '/rest/v1/bitacora'));
          for (final accion in acciones) {
            expect(bitacora, contains(accion), reason: accion);
            expect(_plano(yaml), contains('- $accion'), reason: accion);
          }
        });
      },
    );

    group('Fase 2: finanzas_fase2, avisos y avisos_ajustes', () {
      String leer(String n) =>
          File('${raiz.path}/supabase/migrations/$n').readAsStringSync();
      final fase2 = leer('20261101000000_finanzas_fase2.sql');
      final avisos = leer('20261102000000_avisos.sql');
      final ajustes = leer('20261103000000_avisos_ajustes.sql');
      final todo = _plano(yaml);

      test('las tablas y vistas que lee la app están documentadas; las del '
          'servidor, no', () {
        final rutas = operaciones.map((o) => o.ruta).toSet();
        for (final t in [
          'fin_msi',
          'fin_estados_cuenta',
          'fin_bolsas_ahorro',
          'fin_aportaciones_ahorro',
          'fin_retiros_ahorro',
          'fin_v_deuda_resumen',
          'fin_v_bolsa_saldo',
          'fin_v_estados_cuenta_vigentes',
          'avisos',
          'avisos_preferencias',
        ]) {
          expect(rutas, contains('/rest/v1/$t'), reason: t);
        }
        // Lo que la app no lee (solo service_role): sin operación.
        for (final t in ['avisos_entregas', 'avisos_sistema']) {
          expect(rutas, isNot(contains('/rest/v1/$t')), reason: t);
        }
        expect(
          avisos,
          contains(
            'grant select on public.avisos_preferencias, public.avisos to authenticated;',
          ),
        );
      });

      test('solo agregar: estados de cuenta y retiros no tienen PATCH ni '
          'DELETE', () {
        for (final t in ['fin_estados_cuenta', 'fin_retiros_ahorro']) {
          final metodos = operaciones
              .where((o) => o.ruta == '/rest/v1/$t')
              .map((o) => o.metodo)
              .toSet();
          expect(metodos, {MetodoHttp.get, MetodoHttp.post}, reason: t);
        }
        expect(fase2, contains('registrado_en'));
      });

      test('las RPC concedidas a authenticated tienen operación y los '
          'códigos y catálogos coinciden', () {
        final rutas = operaciones.map((o) => o.ruta).toSet();
        for (final f in [
          'fin_emitir_aviso',
          'avisos_marcar',
          'avisos_actualizar_preferencias',
          'registrar_dispositivo',
          'quitar_dispositivo',
          'avisos_porcentaje_base',
        ]) {
          expect(rutas, contains('/rest/v1/rpc/$f'), reason: f);
        }
        expect(avisos, contains('grant execute on function'));
        expect(
          ajustes,
          contains(
            'grant execute on function public.avisos_porcentaje_base() to authenticated;',
          ),
        );
        // Catálogo cerrado de 19 tipos y los 8 métodos de ahorro.
        final tipos = RegExp(r"'([a-z_0-9]+)'")
            .allMatches(
              avisos.substring(
                avisos.indexOf('tipo           text not null check (tipo in ('),
                avisos.indexOf('severidad      text not null'),
              ),
            )
            .map((m) => m.group(1)!)
            .toSet();
        expect(tipos, hasLength(19));
        for (final t in tipos) {
          expect(todo, contains(t), reason: t);
        }
        for (final m in [
          'pagate_primero',
          'monto_fijo',
          'meta_fecha',
          'reto_52_semanas',
          'redondeo',
          'sobrante_semanal',
          'sobre_categoria',
          'porcentaje_extras',
        ]) {
          expect(fase2, contains("'$m'"), reason: m);
          expect(todo, contains(m), reason: m);
        }
        expect(todo, contains('60 avisos al día'));
        expect(todo, contains('solo de `service_role`'));
        expect(todo, contains('403 (42501)'));
      });

      test('dispositivos: ya no hay POST ni token por PATCH; el porcentaje de '
          'la base es solo del dueño', () {
        expect(
          avisos,
          contains('revoke insert on public.dispositivos from authenticated;'),
        );
        expect(
          avisos,
          contains(
            'grant update (nombre, ultimo_uso, recibe_avisos) on public.dispositivos to authenticated;',
          ),
        );
        final disp = operaciones
            .where((o) => o.ruta == '/rest/v1/dispositivos')
            .map((o) => o.metodo)
            .toSet();
        expect(disp, {MetodoHttp.get, MetodoHttp.patch, MetodoHttp.delete});
        final base = operaciones.singleWhere(
          (o) => o.ruta == '/rest/v1/rpc/avisos_porcentaje_base',
        );
        expect(base.roles, {Rol.dueno});
        expect(base.escribe, isFalse);
        expect(ajustes, contains("errcode = '42501'"));
        expect(
          operaciones.map((o) => o.ruta),
          isNot(contains('/functions/v1/avisos')),
        );
      });
    });

    group('Fase 8: dar de baja una compra a meses (20261167)', () {
      final baja = File(
        '${raiz.path}/supabase/migrations/'
        '20261167000000_finanzas_msi_dar_de_baja.sql',
      ).readAsStringSync();

      test('fin_msi_dar_de_baja es una operación que escribe, de Finanzas y '
          'solo local, igual que la migración', () {
        expect(
          baja,
          contains(
            'create function public.fin_msi_dar_de_baja(p_msi_id uuid, p_motivo text, p_anulacion_id uuid default gen_random_uuid())',
          ),
        );
        expect(
          baja,
          contains(
            'grant execute on function public.fin_msi_dar_de_baja(uuid, text, uuid) to authenticated;',
          ),
        );
        final o = operaciones.singleWhere(
          (o) => o.ruta == '/rest/v1/rpc/fin_msi_dar_de_baja',
        );
        expect(o.id, 'finMsiDarDeBaja');
        expect(o.metodo, MetodoHttp.post);
        expect(o.roles, {Rol.dueno, Rol.coadministrador});
        expect(o.escribe, isTrue);
        expect(o.soloLocal, isTrue);
        expect(o.fase, 8);
        final bloque = _plano(
          _bloque(yaml, '/rest/v1/rpc/fin_msi_dar_de_baja'),
        );
        expect(bloque, contains('required: [p_msi_id, p_motivo]'));
        expect(bloque, contains('maxLength: 200'));
        expect(bloque, contains('msi_id'));
        expect(bloque, contains('anulacion_id'));
        expect(bloque, contains('ya_estaba'));
      });

      test('los errores documentados son los que la migración levanta', () {
        for (final codigo in ['42501', '23514', '22023', '55000', '23505']) {
          expect(baja, contains("errcode = '$codigo'"), reason: codigo);
        }
        final bloque = _plano(
          _bloque(yaml, '/rest/v1/rpc/fin_msi_dar_de_baja'),
        );
        for (final codigo in ['42501', '23514', '22023', '55000', '23505']) {
          expect(bloque, contains(codigo), reason: codigo);
        }
        expect(bloque, contains('mismo** mensaje'));
        expect(bloque, contains('movimientos vivos además de la apertura'));
        expect(bloque, contains('Idempotente'));
        for (final r in ['400', '401', '403', '409', '500']) {
          expect(bloque, contains("'$r':"), reason: r);
        }
      });

      test('la bitácora documenta finanzas.msi_baja sin motivo ni cifras', () {
        expect(baja, contains("'finanzas.msi_baja'"));
        expect(
          baja,
          contains(
            "jsonb_build_object('libro_id', v_msi.libro_id, 'anulacion_id', v_anul)",
          ),
        );
        final bitacora = _plano(_bloque(yaml, '/rest/v1/bitacora'));
        expect(bitacora, contains('`finanzas.msi_baja`'));
        expect(_plano(yaml), contains('- finanzas.msi_baja'));
        expect(
          _plano(_bloque(yaml, '/rest/v1/rpc/fin_msi_dar_de_baja')),
          contains('`finanzas.msi_baja`'),
        );
      });

      test('el disparador de fin_msi es interno y el PATCH avisa que no se da '
          'de baja por ahí', () {
        expect(
          baja,
          contains('create function public.fin_msi_baja_proteger()'),
        );
        expect(
          baja,
          contains(
            'revoke execute on function public.fin_msi_baja_proteger() from public, anon, authenticated, service_role;',
          ),
        );
        expect(yaml, isNot(contains('/rpc/fin_msi_baja_proteger')));
        final patch = _plano(_bloque(yaml, '/rest/v1/fin_msi'));
        expect(patch, contains('fin_msi_dar_de_baja'));
        expect(patch, contains('23514'));
      });
    });

    group('Fase 8: crear una compra a meses en una transacción (20261171)', () {
      final crear = File(
        '${raiz.path}/supabase/migrations/'
        '20261171000000_finanzas_msi_crear_atomico.sql',
      ).readAsStringSync();
      final limite = File(
        '${raiz.path}/supabase/migrations/'
        '20261163000000_finanzas_msi_limite_tarjeta.sql',
      ).readAsStringSync();
      const ruta = '/rest/v1/rpc/fin_msi_crear';
      final cuerpo = crear.substring(
        crear.indexOf('create function public.fin_msi_crear('),
        crear.indexOf('comment on function public.fin_msi_crear('),
      );

      test('fin_msi_crear es una operación POST que escribe, de Finanzas, '
          'solo local y de quien administra el libro', () {
        expect(
          _plano(crear),
          contains(
            'create function public.fin_msi_crear( p_cuenta jsonb, p_deuda jsonb, p_msi jsonb, p_apertura jsonb default null) returns jsonb language plpgsql set search_path',
          ),
        );
        // SECURITY INVOKER: no hay privilegios nuevos.
        expect(crear.toLowerCase(), contains('security invoker'));
        expect(crear.toLowerCase(), isNot(contains('security definer')));
        expect(
          crear,
          contains(
            'revoke all on function public.fin_msi_crear(jsonb, jsonb, jsonb, jsonb) from public, anon, authenticated, service_role;',
          ),
        );
        expect(
          crear,
          contains(
            'grant execute on function public.fin_msi_crear(jsonb, jsonb, jsonb, jsonb) to authenticated;',
          ),
        );
        expect(RegExp('grant execute').allMatches(crear), hasLength(1));
        final ops = operaciones.where((o) => o.ruta == ruta).toList();
        expect(ops, hasLength(1));
        final o = ops.single;
        expect(o.id, 'finMsiCrear');
        expect(o.metodo, MetodoHttp.post);
        expect(o.roles, {Rol.dueno, Rol.coadministrador});
        expect(o.escribe, isTrue);
        expect(_rpcDeLectura, isNot(contains(o.id)));
        expect(o.soloLocal, isTrue);
        expect(o.fase, 8);
        expect(
          finanzas.map((x) => x.ruta),
          contains(ruta),
          reason: 'debe estar en Base de datos · Finanzas',
        );
      });

      test('los parámetros documentados son los de la firma y el resultado '
          'es el de la función', () {
        final params = RegExp(r'\((.*?)\)\s*returns', dotAll: true)
            .firstMatch(cuerpo.substring(cuerpo.indexOf('(')))!
            .group(1)!
            .split(',')
            .map((p) => p.trim().split(RegExp(r'\s+')).first)
            .toList();
        expect(params, ['p_cuenta', 'p_deuda', 'p_msi', 'p_apertura']);
        final bloque = _plano(_bloque(yaml, ruta));
        for (final p in params) {
          expect(bloque, contains('$p:'), reason: p);
        }
        // p_apertura tiene valor por omisión: las otras tres son obligatorias.
        expect(bloque, contains('required: [p_cuenta, p_deuda, p_msi]'));
        expect(
          _plano(cuerpo),
          contains(
            "jsonb_build_object('ya_estaba', v_ya, 'msi_id', v_msi, 'cuenta_id', v_cuenta, 'deuda_id', v_deuda, 'apertura_id', v_apertura)",
          ),
        );
        expect(_plano(yaml), contains('FinMsiCrearResultado: type: object'));
        expect(
          _plano(yaml),
          contains(
            'required: [ya_estaba, msi_id, cuenta_id, deuda_id, apertura_id]',
          ),
        );
        expect(bloque, contains('FinMsiCrearResultado'));
        // Orden de las piezas y columnas nuevas de la ficha.
        expect(
          _plano(cuerpo),
          contains(
            "array['fin_cuentas', 'fin_deudas', 'fin_msi', 'fin_movimientos']",
          ),
        );
        expect(
          _plano(limite),
          contains("check (via in ('manual', 'importacion'))"),
        );
        expect(_plano(limite), contains('pagadas_al_crear smallint'));
        expect(bloque, contains('enum: [manual, importacion]'));
        expect(bloque, contains('pagadas_al_crear:'));
        expect(bloque, contains('b0000000-0000-4000-8000-000000000001'));
        expect(crear, isNot(contains('insert into public.bitacora')));
        expect(bloque, contains('Sin entrada de bitácora propia'));
      });

      test('los errores documentados son los de la migración y FN001 viene '
          'del límite de la tarjeta', () {
        final levanta = {
          for (final m in RegExp(r"errcode = '(\w+)'").allMatches(cuerpo))
            m.group(1)!,
        };
        expect(levanta, {'42501', '22023', '23505'});
        // 23514 y FN001 son de los disparadores y restricciones de cada pieza.
        expect(crear, contains('23514'));
        expect(crear, contains('FN001'));
        expect(limite, contains("errcode = 'FN001'"));
        expect(limite, contains('limite_tarjeta_excedido'));
        final bloque = _plano(_bloque(yaml, ruta));
        for (final c in ['42501', '22023', '23505', '23514', 'FN001']) {
          expect(bloque, contains(c), reason: c);
        }
        for (final r in ['200', '400', '401', '403', '409']) {
          expect(bloque, contains("'$r':"), reason: r);
        }
        expect(bloque, isNot(contains("'500':")));
        expect(
          bloque,
          contains("'400': \$ref: '#/components/responses/ReglaMsiCrear'"),
        );
        expect(RegExp(r'\n    ReglaMsiCrear:').allMatches(yaml), hasLength(1));
        final resp = _plano(
          yaml.substring(yaml.indexOf('\n    ReglaMsiCrear:')),
        );
        expect(resp, contains('code: FN001'));
        expect(resp, contains('message: limite_tarjeta_excedido'));
        expect(resp, contains('no verificado contra un Supabase real'));
      });

      test('la atomicidad, los permisos y la idempotencia están documentados '
          'como en la migración', () {
        final bloque = _plano(_bloque(yaml, ruta));
        expect(bloque, contains('una transacción'));
        expect(bloque, contains('se deshace todo'));
        expect(bloque, contains('`SECURITY INVOKER`'));
        expect(bloque, contains('has_column_privilege'));
        expect(bloque, contains('**Idempotente por id**'));
        expect(bloque, contains('`ya_estaba: true`'));
        expect(bloque, contains('Coherencia mínima'));
        // La migración hace lo que dice.
        expect(cuerpo, contains('has_column_privilege'));
        expect(cuerpo, contains("'ya_estaba', true"));
        expect(
          cuerpo,
          contains('Ya existe una compra a meses con ese id y otro contenido.'),
        );
        expect(cuerpo, contains('Las piezas de un MSI son del mismo hogar.'));
        expect(cuerpo, contains('Las piezas de un MSI son del mismo libro.'));
        expect(
          cuerpo,
          contains(
            'La apertura del MSI es un movimiento de apertura de su cuenta.',
          ),
        );
        final tag = _plano(yaml);
        expect(
          tag,
          contains('`fin_msi_crear(p_cuenta, p_deuda, p_msi, p_apertura)`'),
        );
        expect(
          tag,
          contains('Fase 8, crear una compra a meses en una sola transacción'),
        );
      });
    });

    group('Fase 3: Hábitos (habitos y habitos_sensibles)', () {
      String leer(String n) =>
          File('${raiz.path}/supabase/migrations/$n').readAsStringSync();
      final habitos = leer('20261105000000_habitos.sql');
      final sensibles = leer('20261106000000_habitos_sensibles.sql');
      final grupoHab = gruposOperaciones.firstWhere(
        (g) => g.nombre == 'Base de datos · Hábitos',
      );

      test('todas las tablas hab_* que lee la app están documentadas, solo '
          'para dueño, coadministrador y familiar, y solo locales', () {
        final tablas = RegExp(r'create table public\.(hab_\w+)')
            .allMatches('$habitos$sensibles')
            .map((m) => m.group(1)!)
            .toSet();
        expect(tablas, hasLength(13));
        final rutas = operaciones.map((o) => o.ruta).toSet();
        for (final t in tablas) {
          expect(rutas, contains('/rest/v1/$t'), reason: t);
        }
        for (final o in grupoHab.operaciones) {
          expect(o.soloLocal, isTrue, reason: o.id);
          expect(o.fase, 3, reason: o.id);
          expect(o.roles, {
            Rol.dueno,
            Rol.coadministrador,
            Rol.familiar,
          }, reason: o.id);
        }
      });

      test('sobres y llaves: solo se leen; se escriben con las RPC', () {
        for (final t in ['hab_sobres', 'hab_llaves', 'hab_modos']) {
          final metodos = operaciones
              .where((o) => o.ruta == '/rest/v1/$t')
              .map((o) => o.metodo)
              .toSet();
          expect(metodos, {MetodoHttp.get}, reason: t);
        }
        expect(
          sensibles,
          contains(
            'grant select on public.hab_sobres, public.hab_llaves to authenticated;',
          ),
        );
        expect(sensibles, contains('AES-256-GCM'));
      });

      test('toda función hab_* concedida a authenticated tiene operación y '
          'las internas no', () {
        final llamables = <String>{
          for (final f in [habitos, sensibles])
            for (final m in RegExp(
              r'grant execute on function([^;]*?)\bto authenticated',
              dotAll: true,
            ).allMatches(f))
              for (final fn in RegExp(
                r'public\.(hab_\w+)\(',
              ).allMatches(m.group(1)!))
                fn.group(1)!,
        };
        expect(llamables, {
          'hab_activa',
          'hab_hogar_de',
          'hab_crear_plan_lectura',
          'hab_guardar_llave',
          'hab_cambiar_modo',
          'hab_subir_sobres',
          'hab_reiniciar_nube',
          'hab_borrar_mis_datos',
        });
        final rutas = operaciones.map((o) => o.ruta).toSet();
        for (final f in llamables) {
          expect(rutas, contains('/rest/v1/rpc/$f'), reason: f);
        }
        for (final f in [
          'hab_nota',
          'hab_exigir_activa',
          'hab_borrar_datos_de',
          'hab_limpiar',
          'hab_propio',
          'hab_iniciar_persona',
          'hab_iniciar',
          'hab_miembro_activo',
        ]) {
          expect(rutas, isNot(contains('/rest/v1/rpc/$f')), reason: f);
        }
      });

      test('constancias sin contenido: el prefijo habitos* es del servidor y '
          'está documentado', () {
        final acciones = RegExp(r"'(habitos\.[a-z_]+)'")
            .allMatches('$habitos$sensibles')
            .map((m) => m.group(1)!)
            .toSet();
        expect(acciones, {
          'habitos.activar_cifrado',
          'habitos.cambiar_modo',
          'habitos.reiniciar_nube',
          'habitos.borrar_datos',
        });
        final etiqueta = _plano(yaml);
        for (final a in acciones) {
          expect(etiqueta, contains('`$a`'), reason: a);
        }
        expect(habitos, contains("accion !~* '^\\s*habitos'"));
        final bitacora = _plano(_bloque(yaml, '/rest/v1/bitacora'));
        expect(bitacora, contains("pattern: '^habitos'"));
        expect(bitacora, contains('`habitos`'));
      });

      test('códigos y límites coinciden con la migración', () {
        expect(sensibles, contains("errcode = '55000'"));
        expect(sensibles, contains('Hasta 50 sobres por llamada.'));
        expect(sensibles, contains('26214400'));
        final todo = _plano(yaml);
        expect(todo, contains('Hasta 50 sobres por llamada'));
        expect(todo, contains('25 MB por persona'));
        expect(todo, contains('exige la llave guardada (500, 55000)'));
        final sub = _plano(_bloque(yaml, '/rest/v1/rpc/hab_subir_sobres'));
        expect(sub, contains('64 KB (23514)'));
        expect(sub, contains('conflicto que se devuelve'));
      });
    });

    test('los libros solo-agregar no se cambian ni se borran', () {
      for (final tabla in _soloAgregar) {
        final metodos = finanzas
            .where((o) => o.ruta == '/rest/v1/$tabla')
            .map((o) => o.metodo)
            .toSet();
        expect(metodos, {MetodoHttp.get, MetodoHttp.post}, reason: tabla);
      }
      // Solo categorías y cuentas (sin datos) se borran.
      expect(
        finanzas
            .where((o) => o.metodo == MetodoHttp.delete)
            .map((o) => o.ruta)
            .toSet(),
        {'/rest/v1/fin_categorias', '/rest/v1/fin_cuentas'},
      );
    });

    test('el movimiento: registrado_en obligatorio; lo del servidor, de solo '
        'lectura; los códigos de error documentados', () {
      final movimiento = RegExp(r'\n    FinMovimiento:\n(?:      .*\n|\n)*')
          .firstMatch(yaml)!
          .group(0)!;
      for (final columna in [
        'recibido_en',
        'libro_origen_id',
        'libro_destino_id',
      ]) {
        expect(
          RegExp(
            '        $columna:\n(?:          .*\n)*?          readOnly: true',
          ).hasMatch(movimiento),
          isTrue,
          reason: columna,
        );
      }
      final registrar = RegExp(
        r'operationId: registrarMovimiento\n(?:      .*\n|        .*\n)*',
      ).firstMatch(yaml)!.group(0)!;
      expect(
        RegExp(r'required: \[[^\]]*\bregistrado_en\b').hasMatch(registrar),
        isTrue,
      );
      for (final codigo in [
        '23503',
        '23505',
        '23514',
        '22023',
        '55000',
        '42501',
      ]) {
        expect(yaml, contains('`$codigo`'), reason: codigo);
      }
    });
  });
  group('Fase 8: Alimentación · presupuesto de comida simple '
      '(ali_*_simple, 20261168 y 20261169)', () {
    String leer(String n) =>
        File('${raiz.path}/supabase/migrations/$n').readAsStringSync();
    final tablas = leer(
      '20261168000000_alimentacion_presupuesto_simple_tablas.sql',
    );
    final funciones = leer(
      '20261169000000_alimentacion_presupuesto_simple_funciones.sql',
    );

    // Función -> (id de la operación, roles, escribe), tal como los fija la
    // migración con ali_puede_simple (sección 5 de la especificación).
    const duenoYPareja = {Rol.dueno, Rol.coadministrador};
    const conFamiliar = {Rol.dueno, Rol.coadministrador, Rol.familiar};
    final esperadas = <String, ({String id, Set<Rol> roles, bool escribe})>{
      'ali_fijar_monto_semanal': (
        id: 'aliFijarMontoSemanal',
        roles: duenoYPareja,
        escribe: true,
      ),
      'ali_agregar_item_simple': (
        id: 'aliAgregarItemSimple',
        roles: conFamiliar,
        escribe: true,
      ),
      'ali_editar_item_simple': (
        id: 'aliEditarItemSimple',
        roles: conFamiliar,
        escribe: true,
      ),
      'ali_borrar_item_simple': (
        id: 'aliBorrarItemSimple',
        roles: conFamiliar,
        escribe: true,
      ),
      'ali_marcar_item_simple': (
        id: 'aliMarcarItemSimple',
        roles: duenoYPareja,
        escribe: true,
      ),
      'ali_regresar_item_simple': (
        id: 'aliRegresarItemSimple',
        roles: duenoYPareja,
        escribe: true,
      ),
      'ali_vincular_lote_simple': (
        id: 'aliVincularLoteSimple',
        roles: duenoYPareja,
        escribe: true,
      ),
      'ali_resumen_presupuesto_simple': (
        id: 'aliResumenPresupuestoSimple',
        roles: duenoYPareja,
        escribe: false,
      ),
      'ali_estado_presupuesto_simple': (
        id: 'aliEstadoPresupuestoSimple',
        roles: conFamiliar,
        escribe: false,
      ),
    };

    /// Cuerpo de [fn] en la migración: de su `create function` a su
    /// `comment on function`.
    String cuerpo(String sql, String fn) {
      final i = sql.indexOf('create function public.$fn(');
      expect(i, isNonNegative, reason: 'no encontré $fn en la migración');
      final j = sql.indexOf('comment on function public.$fn(', i);
      expect(j, greaterThan(i), reason: fn);
      return sql.substring(i, j);
    }

    Set<String> codigosDe(String sql, String fn) => {
      for (final m in RegExp(r"errcode = '(\w+)'").allMatches(cuerpo(sql, fn)))
        m.group(1)!,
    };

    /// Los códigos que levanta [fn]. Las dos lecturas delegan la revisión en
    /// ali8s_validar_lectura; el tope de filas (54000) es del trigger de cuota
    /// de las tablas y solo se alcanza al insertar un renglón o un monto.
    Set<String> levanta(String fn) => {
      ...switch (fn) {
        'ali_resumen_presupuesto_simple' || 'ali_estado_presupuesto_simple' =>
          codigosDe(funciones, 'ali8s_validar_lectura'),
        _ => codigosDe(funciones, fn),
      },
      if (fn == 'ali_fijar_monto_semanal' || fn == 'ali_agregar_item_simple')
        '54000',
    };

    const http = {
      '42501': '403',
      '22023': '400',
      '23505': '409',
      'P0002': '500',
      '54000': '500',
    };

    test('las nueve funciones concedidas a authenticated tienen operación '
        'POST, solo local, con los roles y la escritura de la migración', () {
      final concedidas = <String>{
        for (final m in RegExp(
          r'grant execute on function([^;]*?)\bto authenticated',
          dotAll: true,
        ).allMatches(funciones))
          for (final f in RegExp(
            r'public\.(ali_\w+)\(',
          ).allMatches(m.group(1)!))
            f.group(1)!,
      };
      expect(concedidas, esperadas.keys.toSet());
      for (final e in esperadas.entries) {
        final ruta = '/rest/v1/rpc/${e.key}';
        final ops = operaciones.where((o) => o.ruta == ruta).toList();
        expect(ops, hasLength(1), reason: e.key);
        final o = ops.single;
        expect(o.id, e.value.id, reason: e.key);
        expect(o.metodo, MetodoHttp.post, reason: e.key);
        expect(o.roles, e.value.roles, reason: e.key);
        expect(o.escribe, e.value.escribe, reason: e.key);
        expect(
          _rpcDeLectura.contains(o.id),
          !e.value.escribe,
          reason: '${e.key}: _rpcDeLectura',
        );
        expect(o.soloLocal, isTrue, reason: e.key);
        expect(o.fase, 8, reason: e.key);
        expect(o.resumen, isNotEmpty, reason: e.key);
      }
      // Ayudantes y cálculo: no son llamables (o, como ali_puede_simple, solo
      // las reglas de RLS las llaman) y no tienen operación, igual que
      // ali_puede y ali_cuenta_de de la Fase 7.
      final rutas = operaciones.map((o) => o.ruta).toSet();
      for (final f in [
        'ali_puede_simple',
        'ali_papa_conectado',
        'ali_cuenta_de_persona',
        'ali_simple_calcular',
        'ali8s_validar_item',
        'ali8s_validar_momento',
        'ali8s_hoy',
        'ali8s_validar_lectura',
      ]) {
        expect(concedidas, isNot(contains(f)), reason: f);
        expect(rutas, isNot(contains('/rest/v1/rpc/$f')), reason: f);
      }
      expect(
        tablas,
        contains(
          'grant execute on function public.ali_puede_simple(uuid, text) to authenticated;',
        ),
      );
    });

    test('las firmas documentadas son las de la migración', () {
      final firmas = {
        'ali_fijar_monto_semanal': [
          'p_hogar_id',
          'p_semana',
          'p_monto_centavos',
          'p_persona_id',
          'p_umbral_cerca_pb',
        ],
        'ali_agregar_item_simple': [
          'p_hogar_id',
          'p_id',
          'p_nombre',
          'p_cantidad_milesimas',
          'p_precio_unitario_centavos',
          'p_semana',
          'p_agregado_en',
        ],
        'ali_editar_item_simple': [
          'p_id',
          'p_nombre',
          'p_cantidad_milesimas',
          'p_precio_unitario_centavos',
          'p_quitar_precio',
        ],
        'ali_borrar_item_simple': ['p_id'],
        'ali_marcar_item_simple': [
          'p_id',
          'p_precio_unitario_centavos',
          'p_cantidad_milesimas',
          'p_comprado_en',
        ],
        'ali_regresar_item_simple': ['p_id'],
        'ali_vincular_lote_simple': ['p_hogar_id', 'p_movimiento_id', 'p_ids'],
        'ali_resumen_presupuesto_simple': [
          'p_hogar_id',
          'p_semana',
          'p_persona_id',
        ],
        'ali_estado_presupuesto_simple': [
          'p_hogar_id',
          'p_semana',
          'p_persona_id',
        ],
      };
      expect(firmas.keys.toSet(), esperadas.keys.toSet());
      for (final e in firmas.entries) {
        final sql = funciones.substring(
          funciones.indexOf('create function public.${e.key}('),
        );
        final params = RegExp(r'\((.*?)\)\s*returns', dotAll: true)
            .firstMatch(sql)!
            .group(1)!
            .split(',')
            .map((p) => p.trim().split(RegExp(r'\s+')).first)
            .toList();
        expect(params, e.value, reason: e.key);
        final bloque = _plano(_bloque(yaml, '/rest/v1/rpc/${e.key}'));
        for (final p in e.value) {
          expect(bloque, contains('$p:'), reason: '${e.key}.$p');
        }
        // Lo obligatorio es lo que no tiene valor por omisión.
        final obligatorios = [
          for (final p in e.value)
            if (!RegExp('\\b$p\\b[^,)]*\\bdefault\\b')
                .hasMatch(sql.substring(0, sql.indexOf('returns'))))
              p,
        ];
        expect(
          bloque,
          contains('required: [${obligatorios.join(', ')}]'),
          reason: e.key,
        );
      }
      final agregar = _plano(
        _bloque(yaml, '/rest/v1/rpc/ali_agregar_item_simple'),
      );
      expect(agregar, contains('maxLength: 80'));
      expect(agregar, contains('maximum: 9999999'));
      expect(agregar, contains('maximum: 10000000'));
      final fijar = _plano(
        _bloque(yaml, '/rest/v1/rpc/ali_fijar_monto_semanal'),
      );
      expect(fijar, contains('maximum: 100000000'));
      expect(fijar, contains('maximum: 5000'));
      final vincular = _plano(
        _bloque(yaml, '/rest/v1/rpc/ali_vincular_lote_simple'),
      );
      expect(vincular, contains('maxItems: 200'));
      expect(vincular, contains('uniqueItems: true'));
    });

    test('los errores documentados son los que las migraciones levantan', () {
      expect(tablas, contains("errcode = '54000'"));
      for (final e in esperadas.entries) {
        final codigos = levanta(e.key);
        expect(codigos, isNotEmpty, reason: e.key);
        final bloque = _plano(_bloque(yaml, '/rest/v1/rpc/${e.key}'));
        // Todo lo que levanta está documentado, con su HTTP...
        for (final c in codigos) {
          expect(bloque, contains(c), reason: '${e.key}: $c');
          expect(bloque, contains("'${http[c]}':"), reason: '${e.key}: $c');
        }
        expect(bloque, contains("'401':"), reason: e.key);
        // ...y no se documenta como error lo que no levanta.
        for (final c in http.keys.toSet().difference(codigos)) {
          expect(
            bloque.contains(RegExp('(?<![0-9A-Za-z])$c(?![0-9A-Za-z])')),
            isFalse,
            reason: '${e.key} documenta $c y la migración no lo levanta',
          );
        }
      }
      // 23505 solo en agregar: el id ya en uso de otra persona u otro hogar.
      expect(
        levanta('ali_agregar_item_simple'),
        containsAll(<String>['23505', '42501', '22023', '54000']),
      );
      expect(levanta('ali_borrar_item_simple'), {'42501', '22023'});
      expect(levanta('ali_vincular_lote_simple'), {'42501', '22023', 'P0002'});
      expect(levanta('ali_estado_presupuesto_simple'), {'42501', '22023'});
      // Las tres respuestas compartidas existen y están en components.
      final comp = RegExp(
        r'\n    (?:ReglaPresupuestoSimple|ConflictoPresupuestoSimple|EstadoPresupuestoSimple):',
      );
      expect(comp.allMatches(yaml), hasLength(3));
    });

    test('ali_estado_presupuesto_simple devuelve solo el indicador y el '
        'familiar solo puede leer ese', () {
      expect(
        cuerpo(funciones, 'ali_estado_presupuesto_simple'),
        contains("returns text"),
      );
      expect(funciones, contains("public.ali8s_hoy()) ->> 'estado'"));
      for (final estado in ['sin_monto', 'dentro', 'cerca', 'pasado']) {
        expect(funciones, contains("'$estado'"), reason: estado);
      }
      final bloque = _plano(
        _bloque(yaml, '/rest/v1/rpc/ali_estado_presupuesto_simple'),
      );
      expect(bloque, contains('**solo el indicador**'));
      expect(bloque, contains('Nunca el monto, el restante ni ninguna cifra'));
      expect(bloque, contains('AliEstadoPresupuestoSimple'));
      expect(bloque, contains('familiar'));
      expect(
        _plano(yaml),
        contains(
          'AliEstadoPresupuestoSimple: type: string enum: [sin_monto, dentro, cerca, pasado]',
        ),
      );
      // Permisos de la migración: el familiar ve la lista y el indicador (solo
      // con Papá conectado), nunca las cifras ni el monto.
      expect(
        funciones.contains('ali_papa_conectado') ||
            tablas.contains('ali_papa_conectado'),
        isTrue,
      );
      expect(
        tablas,
        contains(
          "when 'ver_indicador'  then v_q in ('dueno', 'pareja', 'maestra') or v_fam",
        ),
      );
      expect(
        tablas,
        contains(
          "when 'ver_cifras'     then v_q in ('dueno', 'pareja', 'maestra')\n",
        ),
      );
      final resumen = _plano(
        _bloque(yaml, '/rest/v1/rpc/ali_resumen_presupuesto_simple'),
      );
      expect(resumen, contains('**El familiar no ve cifras**'));
      final monto = _plano(_bloque(yaml, '/rest/v1/ali_presupuesto_semanal'));
      expect(monto, contains('**El familiar no lo lee**'));
      expect(monto, contains('aliEstadoPresupuestoSimple'));
      // El monto del hogar solo lo leen dueño, pareja y maestra (RLS).
      expect(
        tablas,
        contains(
          "(persona_id is null and public.ali_puede_simple(hogar_id, 'ver_cifras'))",
        ),
      );
    });

    test('las dos tablas son de solo lectura en la API, con los roles de RLS', () {
      expect(
        tablas,
        contains(
          'grant select on public.ali_presupuesto_semanal, public.ali_lista_simple to authenticated, service_role;',
        ),
      );
      expect(tablas, isNot(contains('grant insert')));
      expect(tablas, isNot(contains('grant update')));
      expect(tablas, isNot(contains('grant delete')));
      final porTabla = {
        'ali_presupuesto_semanal': (
          id: 'leerAliPresupuestoSemanal',
          roles: duenoYPareja,
        ),
        'ali_lista_simple': (id: 'leerAliListaSimple', roles: conFamiliar),
      };
      for (final e in porTabla.entries) {
        expect(
          tablas,
          contains('create table public.${e.key} ('),
          reason: e.key,
        );
        final ops = operaciones
            .where((o) => o.ruta == '/rest/v1/${e.key}')
            .toList();
        // Solo GET: nadie escribe directo (todo es por RPC).
        expect(ops.map((o) => o.metodo), [MetodoHttp.get], reason: e.key);
        final o = ops.single;
        expect(o.id, e.value.id, reason: e.key);
        expect(o.roles, e.value.roles, reason: e.key);
        expect(o.escribe, isFalse, reason: e.key);
        expect(o.soloLocal, isTrue, reason: e.key);
        expect(o.fase, 8, reason: e.key);
      }
      // Las columnas documentadas son las de la tabla; lo que pone el
      // servidor va como readOnly.
      final esquema = _plano(yaml);
      for (final c in [
        'persona_id',
        'semana',
        'monto_centavos',
        'umbral_cerca_pb',
        'actualizado_por',
        'actualizado_en',
      ]) {
        expect(tablas, contains(c), reason: c);
        expect(esquema, contains('AliPresupuestoSemanal:'), reason: c);
      }
      final lista = esquema.substring(esquema.indexOf('AliListaSimple: type'));
      for (final c in [
        'nombre',
        'cantidad_milesimas',
        'precio_unitario_centavos',
        'total_centavos',
        'agregado_por',
        'agregado_en',
        'comprado',
        'comprado_en',
        'comprado_por',
        'movimiento_id',
      ]) {
        expect(lista, contains('$c:'), reason: c);
      }
      expect(
        lista,
        contains(
          'total_centavos: {type: [integer, \'null\'], format: int64, readOnly: true',
        ),
      );
      expect(
        lista,
        contains('agregado_por: {type: string, format: uuid, readOnly: true'),
      );
      expect(
        tablas,
        contains('total_centavos           bigint generated always as ('),
      );
      // Ningún dato real: los ejemplos usan los ids inventados del repositorio.
      expect(
        _plano(_bloque(yaml, '/rest/v1/ali_lista_simple')),
        contains('b0000000-0000-4000-8000-000000000001'),
      );
    });

    test('la versión de la especificación es la 0.22.0 y lo dice', () {
      expect(
        yaml,
        startsWith(
          'openapi: 3.1.0\ninfo:\n  title: GRAVITY · APIs del sistema\n  version: 0.22.0\n',
        ),
      );
      expect(versionEspecificacion, '0.22.0');
      final texto = _plano(yaml);
      // La historia de la 0.12.0 a la 0.21.0 se conserva y la 0.22.0 la sigue.
      expect(
        texto,
        contains(
          'Fase 8 (Alimentación, presupuesto de comida simple; versión 0.12.0)',
        ),
      );
      expect(texto, contains('`20261168` y `20261169`'));
      expect(
        texto,
        contains('Fase 8 (Alimentación y Finanzas; versión 0.13.0)'),
      );
      expect(texto, contains('`20261170` y `20261171`'));
      expect(
        texto,
        contains(
          'Fase 8 (Alimentación, cerrar la compra en una transacción; versión 0.14.0)',
        ),
      );
      expect(texto, contains('la migración `20261172`'));
      expect(
        texto,
        contains(
          'Fase 8 (correcciones de la revisión de calidad; versión 0.15.0)',
        ),
      );
      expect(
        texto,
        contains('la migración `20261173` no cambia ninguna firma'),
      );
      expect(
        texto,
        contains('Fase 8 (Alimentación, el libro de la casa; versión 0.16.0)'),
      );
      expect(
        texto,
        contains(
          'la migración `20261174` agrega dos RPC concedidas solo a `authenticated`',
        ),
      );
      expect(
        texto,
        contains('Tienda y unidad (migración `20261175`, versión 0.17.0)'),
      );
      // La 0.18.0 (migración 20261176) suma tres unidades al conjunto cerrado.
      expect(texto, contains('docena, manojo, bolsa, rollo'));
      // La 0.19.0 (migraciones 20261177 y 20261178): el límite de la tarjeta revisa
      // también retiros y transferencias, y la tienda rechaza más invisibles.
      expect(
        texto,
        contains(
          'Fase 8 (límite de tarjeta en retiros y transferencias, y tienda '
          'sin invisibles; versión 0.19.0)',
        ),
      );
      expect(texto, contains('`20261177` (decisión del dueño, 11/dic/2026)'));
      expect(texto, contains('`20261178` (hallazgo A-B1'));
      expect(texto, contains('U+2066 a U+2069, U+00AD, U+3164, U+115F'));
      // La 0.20.0 (migraciones 20261180 a 20261185): la sección Presupuesto del
      // servidor, con los pagos grandes, los imprevistos y sus avisos.
      expect(
        texto,
        contains(
          'Fase 8, sección «Presupuesto» del servidor (etapa 2; versión 0.20.0)',
        ),
      );
      // La 0.21.0 (migración 20261187): vincular el pago cuenta la semana del
      // pago y acota fecha, monto y cuenta; sin operaciones ni firmas nuevas.
      expect(
        texto,
        contains(
          'Fase 8, pagos grandes más acotados (hallazgos H-A3/S1 y S2 de la '
          'revisión de cierre; versión 0.21.0)',
        ),
      );
      expect(texto, contains('entre 90 días antes y 90 días después'));
      // La 0.22.0 (migración 20261188): saldo de todos los sobres en una llamada.
      expect(
        texto,
        contains(
          'Fase 8, saldo de todos los sobres en una llamada (hallazgo H-R1 de '
          'la revisión de cierre; versión 0.22.0)',
        ),
      );
      expect(texto, contains('`finPrevisionApartados`'));
      expect(texto, contains('`finPrevisionCrear`'));
      expect(texto, contains('`finPrevisionApartado`'));
      expect(texto, contains('**no se guarda: se calcula**'));
      expect(texto, contains('el **teléfono también** crea conceptos de pago'));
      for (final op in [
        'finPrevisionCrear',
        'finPrevisionAjustar',
        'finPrevisionVincularPago',
        'finPrevisionDeshacerPago',
        'finPrevisionDarDeBaja',
        'finPrevisionApartado',
      ]) {
        expect(yaml, contains('operationId: $op\n'), reason: op);
      }
      for (final t in ['fin_gastos_previsibles', 'fin_sobres_prevision']) {
        expect(yaml, contains('/rest/v1/$t:'), reason: t);
      }
    });
  });

  group('Fase 8: Alimentación · quitar el monto y desligar lo anulado '
      '(ali_quitar_monto_semanal, 20261170)', () {
    final quitar = File(
      '${raiz.path}/supabase/migrations/'
      '20261170000000_alimentacion_presupuesto_simple_quitar_y_desligar.sql',
    ).readAsStringSync();
    const ruta = '/rest/v1/rpc/ali_quitar_monto_semanal';
    const duenoYPareja = {Rol.dueno, Rol.coadministrador};

    /// Cuerpo de la función: de su `create function` a su `comment on`.
    final cuerpo = quitar.substring(
      quitar.indexOf('create function public.ali_quitar_monto_semanal('),
      quitar.indexOf('comment on function public.ali_quitar_monto_semanal('),
    );

    test('es la décima función de la lista simple: POST que escribe, solo '
        'local, de dueño y pareja, concedida solo a authenticated', () {
      expect(
        quitar,
        contains(
          'create function public.ali_quitar_monto_semanal(p_hogar_id uuid, p_semana date, p_persona_id uuid default null)',
        ),
      );
      expect(cuerpo, contains('language plpgsql security definer'));
      expect(
        quitar,
        contains(
          'revoke all on function public.ali_quitar_monto_semanal(uuid, date, uuid) from public, anon, authenticated, service_role;',
        ),
      );
      expect(
        quitar,
        contains(
          'grant execute on function public.ali_quitar_monto_semanal(uuid, date, uuid) to authenticated;',
        ),
      );
      // Es la única función nueva concedida a la API: el resto es interno.
      expect(RegExp('grant execute').allMatches(quitar), hasLength(1));
      expect(
        quitar,
        contains(
          'revoke execute on function public.ali8s_desligar_anulado(), public.ali8s_lista_guardia() from public, anon, authenticated, service_role;',
        ),
      );
      final ops = operaciones.where((o) => o.ruta == ruta).toList();
      expect(ops, hasLength(1));
      final o = ops.single;
      expect(o.id, 'aliQuitarMontoSemanal');
      expect(o.metodo, MetodoHttp.post);
      expect(o.roles, duenoYPareja);
      expect(o.escribe, isTrue);
      expect(_rpcDeLectura, isNot(contains(o.id)));
      expect(o.soloLocal, isTrue);
      expect(o.fase, 8);
      expect(o.resumen, isNotEmpty);
      expect(
        gruposOperaciones
            .singleWhere((g) => g.nombre == 'Base de datos')
            .operaciones
            .map((x) => x.id),
        contains('aliQuitarMontoSemanal'),
      );
      // Con esta eran diez las RPC de monto y lista simple; con
      // ali_registrar_lote_simple (20261172) son once.
      expect(
        operaciones.where(
          (x) =>
              x.ruta.startsWith('/rest/v1/rpc/ali_') &&
              (x.ruta.endsWith('_simple') || x.ruta.endsWith('_monto_semanal')),
        ),
        hasLength(11),
      );
      // Los internos (guardia, función del disparador) no tienen operación.
      for (final f in ['ali8s_desligar_anulado', 'ali8s_lista_guardia']) {
        expect(yaml, isNot(contains('/rpc/$f')), reason: f);
      }
    });

    test('los parámetros y el resultado documentados son los de la '
        'migración', () {
      final bloque = _plano(_bloque(yaml, ruta));
      for (final p in ['p_hogar_id', 'p_semana', 'p_persona_id']) {
        expect(bloque, contains('$p:'), reason: p);
      }
      // p_persona_id tiene valor por omisión: no es obligatorio.
      expect(bloque, contains('required: [p_hogar_id, p_semana]'));
      expect(bloque, isNot(contains('p_monto_centavos')));
      expect(
        cuerpo,
        contains(
          "jsonb_build_object('quitado', v_n > 0, 'semana', p_semana, 'persona_id', p_persona_id)",
        ),
      );
      expect(bloque, contains('AliQuitarMontoResultado'));
      final esquema = _plano(yaml);
      expect(esquema, contains('required: [quitado, semana, persona_id]'));
      for (final c in ['quitado', 'semana', 'persona_id']) {
        expect(esquema, contains('$c: {type:'), reason: c);
      }
      // La respuesta no lleva cifras.
      expect(esquema, isNot(contains('quitado_centavos')));
    });

    test('los errores documentados son los que la función levanta', () {
      final levanta = {
        for (final m in RegExp(r"errcode = '(\w+)'").allMatches(cuerpo))
          m.group(1)!,
      };
      expect(levanta, {'42501', '22023'});
      final bloque = _plano(_bloque(yaml, ruta));
      for (final c in levanta) {
        expect(bloque, contains(c), reason: c);
      }
      for (final r in ['200', '400', '401', '403']) {
        expect(bloque, contains("'$r':"), reason: r);
      }
      // No documenta lo que no levanta: ni 23505, ni P0002, ni 54000, ni
      // respuestas 409 o 500.
      for (final c in ['23505', 'P0002', '54000']) {
        expect(
          bloque.contains(RegExp('(?<![0-9A-Za-z])$c(?![0-9A-Za-z])')),
          isFalse,
          reason: 'documenta $c y la función no lo levanta',
        );
      }
      for (final r in ['409', '500']) {
        expect(bloque, isNot(contains("'$r':")), reason: r);
      }
      expect(
        bloque,
        contains(
          "'400': \$ref: '#/components/responses/ReglaPresupuestoSimple'",
        ),
      );
    });

    test('las reglas documentadas son las de la migración: permiso, monto '
        'propio, lunes y semana pasada', () {
      expect(
        cuerpo,
        contains("public.ali_puede_simple(p_hogar_id, 'fijar_monto')"),
      );
      expect(cuerpo, contains('El monto de una persona solo lo quita ella.'));
      expect(cuerpo, contains('extract(isodow from p_semana) <> 1'));
      expect(
        cuerpo,
        contains("p_semana < date_trunc('week', v_hoy::timestamp)::date"),
      );
      expect(cuerpo, contains('delete from public.ali_presupuesto_semanal m'));
      expect(quitar, isNot(contains('grant delete')));
      final bloque = _plano(_bloque(yaml, ruta));
      expect(bloque, contains('dueño y pareja'));
      expect(bloque, contains('solo lo quita esa persona'));
      expect(bloque, contains('es anterior a la semana de hoy'));
      expect(bloque, contains('Solo hoy o el futuro'));
      expect(bloque, contains('**pasada** no se quita'));
      expect(bloque, contains('vuelve a heredar el último monto anterior'));
      expect(bloque, contains('**«sin monto»**'));
      expect(bloque, contains('Idempotente'));
      expect(bloque, contains('`quitado: false`'));
      expect(bloque, contains('Sin bitácora'));
      expect(quitar, isNot(contains('insert into public.bitacora')));
      // Las dos lecturas y fijar remiten a la función nueva.
      for (final r in [
        '/rest/v1/rpc/ali_fijar_monto_semanal',
        '/rest/v1/ali_presupuesto_semanal',
      ]) {
        expect(
          _plano(_bloque(yaml, r)),
          contains('aliQuitarMontoSemanal'),
          reason: r,
        );
      }
    });

    test('quitar es la RPC del monto de la semana: los ejemplos son '
        'inventados y el de 200 dice quitado y no quitado', () {
      final bloque = _plano(_bloque(yaml, ruta));
      expect(bloque, contains('b0000000-0000-4000-8000-000000000001'));
      expect(bloque, contains('"quitado": true'));
      expect(bloque, contains('"quitado": false'));
      // 2026-12-14 es lunes.
      expect(DateTime.parse('2026-12-14').weekday, DateTime.monday);
      expect(bloque, contains("p_semana: '2026-12-14'"));
    });

    test('el desligado al anular está documentado donde corresponde y no '
        'es una operación', () {
      expect(
        quitar,
        contains(
          'create trigger ali8s_z_desligar after insert on public.fin_movimientos',
        ),
      );
      expect(quitar, contains("when (new.tipo = 'anulacion')"));
      expect(
        _plano(quitar),
        contains(
          'update public.ali_lista_simple i set movimiento_id = null where i.hogar_id = new.hogar_id and i.movimiento_id = new.anula_a',
        ),
      );
      // Solo suelta el movimiento: sigue comprado (la guardia exige que nada
      // más cambie).
      expect(
        _plano(quitar),
        contains(
          'and new.comprado and new.comprado_en is not distinct from old.comprado_en and new.comprado_por is not distinct from old.comprado_por',
        ),
      );
      expect(yaml, isNot(contains('/rpc/ali8s_z_desligar')));
      final lista = _plano(_bloque(yaml, '/rest/v1/ali_lista_simple'));
      expect(lista, contains('puede quedar nulo con el producto aún comprado'));
      expect(lista, contains('`ali8s_z_desligar`'));
      expect(lista, contains('Solo anular desliga'));
      final vincular = _plano(
        _bloque(yaml, '/rest/v1/rpc/ali_vincular_lote_simple'),
      );
      expect(
        vincular,
        contains('salvo que ese movimiento se anule en Finanzas'),
      );
      expect(vincular, contains('a otro movimiento vigente'));
      expect(vincular, contains('al anulado da 22023'));
      final regresar = _plano(
        _bloque(yaml, '/rest/v1/rpc/ali_regresar_item_simple'),
      );
      expect(regresar, contains('sin `movimiento_id`'));
      expect(regresar, contains('`20261170`'));
      expect(regresar, contains('el producto queda sin movimiento'));
      final esquema = _plano(yaml);
      expect(esquema, contains('Puede quedar nulo con `comprado` verdadero'));
      final tag = esquema.substring(
        esquema.indexOf('**Alimentación · presupuesto de comida simple'),
      );
      expect(tag, contains('`ali_quitar_monto_semanal` (`20261170`)'));
      expect(tag, contains('no es una operación de la API, es un disparador'));
    });
  });
  group('Fase 8: Alimentación · cerrar la compra en una transacción '
      '(ali_registrar_lote_simple, 20261172)', () {
    String leer(String n) =>
        File('${raiz.path}/supabase/migrations/$n').readAsStringSync();
    final registrar = leer(
      '20261172000000_alimentacion_registrar_lote_simple.sql',
    );
    final limite = leer('20261163000000_finanzas_msi_limite_tarjeta.sql');
    final base = leer('20261021000000_finanzas_mvp1.sql');
    const ruta = '/rest/v1/rpc/ali_registrar_lote_simple';
    final cuerpo = registrar.substring(
      registrar.indexOf('create function public.ali_registrar_lote_simple('),
      registrar.indexOf(
        'comment on function public.ali_registrar_lote_simple(',
      ),
    );

    test('es la undécima RPC de la lista simple: POST que escribe, solo '
        'local, de dueño y pareja, SECURITY INVOKER y concedida solo a '
        'authenticated', () {
      expect(cuerpo.toLowerCase(), isNot(contains('security definer')));
      // SECURITY INVOKER es el valor por omisión: no se declara como definer
      // y la función no cambia de dueño ni de privilegios.
      expect(
        registrar,
        contains(
          'revoke all on function public.ali_registrar_lote_simple(uuid, uuid, uuid, uuid[], text, date, bigint) from public, anon, authenticated, service_role;',
        ),
      );
      expect(
        registrar,
        contains(
          'grant execute on function public.ali_registrar_lote_simple(uuid, uuid, uuid, uuid[], text, date, bigint) to authenticated;',
        ),
      );
      expect(RegExp('grant execute').allMatches(registrar), hasLength(1));
      expect(registrar, isNot(contains('insert into public.bitacora')));
      final ops = operaciones.where((o) => o.ruta == ruta).toList();
      expect(ops, hasLength(1));
      final o = ops.single;
      expect(o.id, 'aliRegistrarLoteSimple');
      expect(o.metodo, MetodoHttp.post);
      expect(o.roles, {Rol.dueno, Rol.coadministrador});
      expect(o.escribe, isTrue);
      expect(_rpcDeLectura, isNot(contains(o.id)));
      expect(o.soloLocal, isTrue);
      expect(o.fase, 8);
      expect(o.resumen, isNotEmpty);
      expect(
        gruposOperaciones
            .singleWhere((g) => g.nombre == 'Base de datos')
            .operaciones
            .map((x) => x.id),
        contains('aliRegistrarLoteSimple'),
      );
      // No es una herramienta del asistente: ni en el catálogo de la IA.
      final bloque = _plano(_bloque(yaml, ruta));
      expect(bloque, contains('**Solo local / sin IA:**'));
      expect(
        bloque,
        contains('**no** se agrega al catálogo del asistente en la nube'),
      );
      expect(bloque, contains('`SECURITY INVOKER`'));
      expect(bloque, contains('**undécima** función'));
      expect(bloque, contains('solo a `authenticated`'));
    });

    test('los siete parámetros documentados son los de la firma y el '
        'resultado es el de la función', () {
      final params = RegExp(r'\((.*?)\)\s*returns', dotAll: true)
          .firstMatch(cuerpo.substring(cuerpo.indexOf('(')))!
          .group(1)!
          .split(',')
          .map((p) => p.trim().split(RegExp(r'\s+')).first)
          .toList();
      expect(params, [
        'p_hogar_id',
        'p_movimiento_id',
        'p_cuenta_origen_id',
        'p_ids',
        'p_nota',
        'p_fecha',
        'p_monto_esperado',
      ]);
      final bloque = _plano(_bloque(yaml, ruta));
      for (final p in params) {
        expect(bloque, contains('$p:'), reason: p);
      }
      // Las tres últimas tienen valor por omisión; las cuatro primeras no.
      expect(
        bloque,
        contains(
          'required: [p_hogar_id, p_movimiento_id, p_cuenta_origen_id, p_ids]',
        ),
      );
      expect(bloque, contains('maxItems: 200'));
      expect(bloque, contains('uniqueItems: true'));
      expect(bloque, contains('maxLength: 200'));
      expect(bloque, contains('format: date'));
      expect(bloque, contains('b0000000-0000-4000-8000-000000000001'));
      expect(
        _plano(cuerpo),
        contains(
          "jsonb_build_object('movimiento_id', p_movimiento_id, 'productos', v_n, 'monto_centavos', v_total, 'ya_estaba', false)",
        ),
      );
      expect(
        _plano(yaml),
        contains(
          'required: [movimiento_id, productos, monto_centavos, ya_estaba]',
        ),
      );
      expect(bloque, contains('AliRegistrarLoteResultado'));
      expect(
        bloque,
        contains(
          '{"movimiento_id": "a7400000-0000-4000-8000-000000000002", "productos": 1, "monto_centavos": 5800, "ya_estaba": false}',
        ),
      );
      // 2026-11-10 cae dentro de la ventana de ejemplo (fecha del dispositivo).
      expect(bloque, contains("p_fecha: '2026-11-10'"));
      expect(bloque, contains('p_monto_esperado: 5800'));
      // Dinero en centavos, ningún dato real.
      expect(bloque, contains('en centavos'));
    });

    test('los errores documentados son los de la migración y los de los '
        'disparadores del libro, con su código HTTP', () {
      final levanta = {
        for (final m in RegExp(r"errcode = '(\w+)'").allMatches(cuerpo))
          m.group(1)!,
      };
      final propios = [
        for (var i = 1; i <= 10; i++) 'AL${'$i'.padLeft(3, '0')}',
      ];
      expect(levanta, {'42501', '22023', ...propios});
      // Las claves estables del message de cada código propio.
      const claves = {
        'AL001': 'lote_monto_cambio',
        'AL002': 'lote_sin_precio',
        'AL003': 'lote_no_comprado',
        'AL004': 'lote_ya_ligado',
        'AL005': 'lote_renglon_inexistente',
        'AL006': 'lote_movimiento_otro',
        'AL007': 'lote_libro_casa_sin_elegir',
        'AL008': 'lote_cuenta_invalida',
        'AL009': 'lote_categoria_faltante',
        'AL010': 'lote_cambio_en_curso',
      };
      final bloque = _plano(_bloque(yaml, ruta));
      for (final e in claves.entries) {
        expect(
          registrar,
          contains("errcode = '${e.key}', message = '${e.value}'"),
          reason: e.key,
        );
        expect(bloque, contains('`${e.key}` | `${e.value}`'), reason: e.key);
      }
      // Los de los disparadores y validadores del libro.
      expect(limite, contains("errcode = 'FN001'"));
      expect(limite, contains('limite_tarjeta_excedido'));
      expect(base, contains("errcode = '55000'"));
      expect(base, contains("errcode = '23503'"));
      for (final c in ['42501', '22023', 'FN001', '55000', '23503']) {
        expect(bloque, contains(c), reason: c);
      }
      // El código HTTP de los propios no está verificado y se dice.
      expect(bloque, contains('no verificado contra un Supabase real'));
      for (final r in ['200', '400', '401', '403', '409', '500']) {
        expect(bloque, contains("'$r':"), reason: r);
      }
      expect(
        bloque,
        contains(
          "'400': \$ref: '#/components/responses/ReglaRegistrarLoteSimple'",
        ),
      );
      for (final c in [
        'ReglaRegistrarLoteSimple',
        'ConflictoRegistrarLoteSimple',
        'EstadoRegistrarLoteSimple',
      ]) {
        expect(RegExp('\\n    $c:').allMatches(yaml), hasLength(1), reason: c);
      }
      final resp = _plano(
        yaml.substring(yaml.indexOf('\n    ReglaRegistrarLoteSimple:')),
      );
      for (final k in claves.values) {
        expect(resp, contains(k), reason: k);
      }
      expect(resp, contains('code: FN001'));
      expect(resp, contains('no verificado contra un Supabase real'));
      // No documenta lo que la función no puede dar.
      for (final c in ['23505', 'P0002', '54000']) {
        expect(
          bloque.contains(RegExp('(?<![0-9A-Za-z])$c(?![0-9A-Za-z])')),
          isFalse,
          reason: 'documenta $c y la función no lo levanta',
        );
      }
    });

    test('la atomicidad, la idempotencia, el importe del servidor y los '
        'permisos están documentados como en la migración', () {
      final bloque = _plano(_bloque(yaml, ruta));
      expect(bloque, contains('una sola transacción'));
      expect(bloque, contains('**no queda nada**'));
      expect(bloque, contains('**Idempotente por `p_movimiento_id`**'));
      expect(bloque, contains('`ya_estaba: true`'));
      expect(bloque, contains('solo se liga'));
      expect(bloque, contains('El importe lo calcula el servidor'));
      expect(bloque, contains('`p_monto_esperado`'));
      expect(bloque, contains('dueño y pareja'));
      expect(bloque, contains('escriben en el libro de la casa'));
      expect(bloque, contains('Sin bitácora nueva'));
      // La migración hace lo que dice.
      expect(cuerpo, contains("public.ali_puede_simple(p_hogar_id, 'marcar')"));
      expect(cuerpo, contains("public.fin_puede(v_libro, 'escribir')"));
      expect(cuerpo, contains('pg_advisory_xact_lock'));
      expect(cuerpo, contains('public.ali_vincular_lote_simple('));
      expect(cuerpo, contains("'ya_estaba', true"));
      expect(cuerpo, contains('cardinality(p_ids) not between 1 and 200'));
      expect(cuerpo, contains('p_fecha < v_hoy - 90'));
      expect(cuerpo, contains('char_length(v_nota) > 200'));
      // La vecina remite a la nueva y las dos siguen documentadas.
      final vincular = _plano(
        _bloque(yaml, '/rest/v1/rpc/ali_vincular_lote_simple'),
      );
      expect(vincular, contains('`aliRegistrarLoteSimple`'));
      final tag = _plano(yaml);
      expect(tag, contains('`ali_registrar_lote_simple` (`20261172`'));
    });
  });
  group('Fase 8: Hábitos · Entrenamiento (hab_ent_*, 20261152)', () {
    String leer(String n) =>
        File('${raiz.path}/supabase/migrations/$n').readAsStringSync();
    final migracion = leer('20261152000000_habitos_gimnasio.sql');
    final grupo = gruposOperaciones.firstWhere(
      (g) => g.nombre == 'Base de datos · Hábitos · Entrenamiento',
    );
    final tablas = RegExp(r'create table public\.(hab_ent_\w+)')
        .allMatches(migracion)
        .map((m) => m.group(1)!)
        .toList();

    test('cada tabla hab_ent_* de la migración está documentada con GET, '
        'POST, PATCH y DELETE', () {
      expect(tablas, hasLength(6));
      for (final t in tablas) {
        final metodos = grupo.operaciones
            .where((o) => o.ruta == '/rest/v1/$t')
            .map((o) => o.metodo)
            .toSet();
        expect(metodos, {
          MetodoHttp.get,
          MetodoHttp.post,
          MetodoHttp.patch,
          MetodoHttp.delete,
        }, reason: t);
      }
      expect(grupo.operaciones.map((o) => o.ruta).toSet(), {
        for (final t in tablas) '/rest/v1/$t',
      }, reason: 'openapi.yaml documenta una tabla que la migración no crea');
    });

    test('solo dueño, coadministrador y familiar, solo locales (D3), fase 8 '
        'y escribe solo lo que no es GET', () {
      for (final o in grupo.operaciones) {
        expect(o.roles, {
          Rol.dueno,
          Rol.coadministrador,
          Rol.familiar,
        }, reason: o.id);
        expect(o.soloLocal, isTrue, reason: o.id);
        expect(o.fase, 8, reason: o.id);
        expect(o.escribe, o.metodo != MetodoHttp.get, reason: o.id);
      }
    });

    test('las columnas documentadas son las que la app puede mandar (sin '
        'persona_id, hogar_id ni actualizado_en) y los rangos coinciden con '
        'la migración', () {
      final doc = _plano(yaml);
      for (final c in [
        'dias_plan',
        'version_pref',
        'ventana',
        'noche_desde',
        'objetivo',
        'nivel',
        'inicio_ciclo',
        'ciclo_semanas',
        'descanso_s',
        'margen_dormir_min',
        'prueba_desde',
        'prueba_ventana',
        'voz_descanso',
        'aviso_visto_en',
        'dia_semana',
        'tipo',
        'hora',
        'item_id',
        'estado',
        'confirmado',
        'notas',
        'resistencia_kg_x10',
        'cantidad',
        'activa',
        'plantilla',
        'semana_tipo',
        'bloque_id',
        'esfuerzo',
        'energia',
        'plan',
        'catalogo_version',
        'sesion_id',
        'ejercicio_id',
        'variante_id',
        'lado',
        'reps',
        'segundos',
        'carga_pasos',
        'banda_id',
        'descanso_real_s',
        'sustituye_a',
        'motivo_cambio',
      ]) {
        expect(migracion, contains(c), reason: c);
        expect(doc, contains('$c:'), reason: c);
      }
      for (final t in tablas) {
        final bloque = RegExp(
          'grant insert \\(([^)]*)\\)[^;]*?on public\\.$t to authenticated',
          dotAll: true,
        ).firstMatch(migracion);
        expect(bloque, isNotNull, reason: t);
        expect(bloque!.group(1), isNot(contains('persona_id')), reason: t);
        expect(bloque.group(1), isNot(contains('hogar_id')), reason: t);
        expect(bloque.group(1), isNot(contains('actualizado_en')), reason: t);
      }
      // Rangos de la migración, repetidos en los esquemas.
      for (final r in [
        'carga_pasos: {type: [integer, \'null\'], minimum: 0, maximum: 60',
        'reps: {type: [integer, \'null\'], minimum: 0, maximum: 100',
        'segundos: {type: [integer, \'null\'], minimum: 0, maximum: 900',
        'n: {type: integer, minimum: 1, maximum: 12',
        'esfuerzo: {type: [integer, \'null\'], minimum: 1, maximum: 5}',
        'orden: {type: integer, minimum: 1, maximum: 20',
        'cantidad: {type: integer, minimum: 1, maximum: 10}',
        'resistencia_kg_x10: {type: [integer, \'null\'], minimum: 1, maximum: 2000',
        'dias_plan: {type: integer, enum: [3, 4, 5], default: 3}',
        'margen_dormir_min: {type: integer, minimum: 0, maximum: 240',
        'descanso_s: {type: [integer, \'null\'], minimum: 30, maximum: 120',
      ]) {
        expect(yaml, contains(r), reason: r);
      }
      expect(migracion, contains('carga_pasos between 0 and 60'));
      expect(migracion, contains('reps between 0 and 100'));
      expect(migracion, contains('segundos between 0 and 900'));
      expect(migracion, contains('dias_plan in (3, 4, 5)'));
    });

    test('los dos jsonb, el tope 54000 y la regla de que no hay molestias '
        'están documentados', () {
      final tag = _plano(yaml);
      expect(migracion, contains("errcode = '54000'"));
      expect(migracion, contains('octet_length(plan::text) <= 2048'));
      expect(migracion, contains('octet_length(confirmado::text) <= 2048'));
      for (final frase in [
        'solo `ejercicio`, `variante`, `series`, `reps_min` y `reps_max`',
        'hasta 20 campos y 2 KB',
        '54000, 500',
        'sesiones 3 000, series 60 000, inventario 200, bandas 50, plan 7 y perfil 1',
        '**molestias no existen en el servidor**',
        'el servidor ve `otra`',
      ]) {
        expect(tag, contains(frase), reason: frase);
      }
      // Las respuestas compartidas existen y las usan POST (tope) y PATCH.
      final post = _plano(_bloque(yaml, '/rest/v1/hab_ent_sesiones'));
      expect(post, contains('#/components/responses/TopeEntrenamiento'));
      expect(post, contains('#/components/responses/ConflictoEntrenamiento'));
      expect(post, contains('#/components/responses/ReglaEntrenamiento'));
      // Ni la migración ni las columnas documentadas hablan de molestias
      // (PG-03, PG-19): solo el texto que explica que no existen.
      for (final t in tablas) {
        expect(migracion, isNot(contains("'molestia'")), reason: t);
      }
      expect(
        migracion,
        contains(
          'motivo_cambio in (\'no_disponible\', \'preferencia\', \'otra\')',
        ),
      );
    });

    test('habBorrarMisDatos suma el alcance entrenamiento y lo cubre la '
        'migración', () {
      final doc = _plano(_bloque(yaml, '/rest/v1/rpc/hab_borrar_mis_datos'));
      expect(
        doc,
        contains(
          'p_alcance: {type: string, enum: [sensibles, diario, entrenamiento, bicicleta, musica, todo]}',
        ),
      );
      expect(doc, contains('las seis tablas `hab_ent_*`'));
      expect(
        migracion,
        contains("'sensibles', 'diario', 'entrenamiento', 'todo'"),
      );
      // Las funciones nuevas son de triggers: no hay operación.
      final rutas = operaciones.map((o) => o.ruta).toSet();
      for (final f in [
        'hab_ent_validar_sesion',
        'hab_ent_validar_inventario',
        'hab_cuota_filas',
      ]) {
        expect(rutas, isNot(contains('/rest/v1/rpc/$f')), reason: f);
      }
    });
  });

  group('Fase 8: Hábitos · Bicicleta (hab_bici_* y hab_musica_listas, '
      '20261153 a 20261155)', () {
    String leer(String n) =>
        File('${raiz.path}/supabase/migrations/$n').readAsStringSync();
    final migracion = leer('20261153000000_habitos_bicicleta.sql');
    final llaves1 = leer('20261154000000_habitos_llaves_por_persona.sql');
    final llaves2 = leer(
      '20261155000000_habitos_musica_aparte_y_llaves_por_persona_2.sql',
    );
    final grupo = gruposOperaciones.firstWhere(
      (g) => g.nombre == 'Base de datos · Hábitos · Bicicleta',
    );
    final tablas = RegExp(
      r'create table public\.(hab_bici_\w+|hab_musica_listas)',
    ).allMatches(migracion).map((m) => m.group(1)!).toList();
    const sinUbicacion = {
      'ruta',
      'rutas',
      'lat',
      'lon',
      'latitud',
      'longitud',
      'traza',
      'domicilio',
      'contacto',
      'telefono',
      'enlace_ruta',
      'ubicacion',
    };

    test('cada tabla hab_bici_* y hab_musica_listas de la migración está '
        'documentada con GET, POST, PATCH y DELETE', () {
      expect(tablas, hasLength(5));
      for (final t in tablas) {
        final metodos = grupo.operaciones
            .where((o) => o.ruta == '/rest/v1/$t')
            .map((o) => o.metodo)
            .toSet();
        expect(metodos, {
          MetodoHttp.get,
          MetodoHttp.post,
          MetodoHttp.patch,
          MetodoHttp.delete,
        }, reason: t);
      }
      // Desde 20261157 el grupo suma las dos tablas del modo pareja y sus seis
      // RPC (su propio grupo de pruebas, más abajo, las vigila una por una).
      final pareja = leer('20261157000000_habitos_bici_pareja.sql');
      expect(grupo.operaciones.map((o) => o.ruta).toSet(), {
        for (final t in tablas) '/rest/v1/$t',
        for (final t in RegExp(
          r'create table public\.(hab_\w+)',
        ).allMatches(pareja).map((m) => m.group(1)!))
          '/rest/v1/$t',
        for (final f in [
          'hab_pareja_candidatas',
          'hab_pareja_estado',
          'hab_pareja_conceder',
          'hab_pareja_revocar',
          'hab_pareja_rechazar',
          'hab_pareja_actual',
        ])
          '/rest/v1/rpc/$f',
      }, reason: 'openapi.yaml documenta una tabla que la migración no crea');
    });

    test('toda tabla hab_* de las migraciones de Hábitos tiene su ruta (la '
        'música incluida)', () {
      final rutas = operaciones.map((o) => o.ruta).toSet();
      final todas = RegExp(r'create table public\.(hab_\w+)')
          .allMatches(
            '${leer('20261105000000_habitos.sql')}'
            '${leer('20261106000000_habitos_sensibles.sql')}'
            '${leer('20261152000000_habitos_gimnasio.sql')}'
            '$migracion'
            '${leer('20261157000000_habitos_bici_pareja.sql')}',
          )
          .map((m) => m.group(1)!)
          .toSet();
      expect(todas, hasLength(26));
      for (final t in todas) {
        expect(rutas, contains('/rest/v1/$t'), reason: t);
      }
    });

    test('solo dueño, coadministrador y familiar, solo locales (D3), fase 8 '
        'y escribe solo lo que no es GET', () {
      for (final o in grupo.operaciones) {
        expect(o.roles, {
          Rol.dueno,
          Rol.coadministrador,
          Rol.familiar,
        }, reason: o.id);
        expect(o.soloLocal, isTrue, reason: o.id);
        expect(o.fase, 8, reason: o.id);
        // Las tres RPC de lectura del modo pareja son POST pero no escriben.
        expect(
          o.escribe,
          o.metodo != MetodoHttp.get && !_rpcDeLectura.contains(o.id),
          reason: o.id,
        );
      }
    });

    test(
      'las columnas documentadas son las que la app puede mandar (sin '
      'persona_id, hogar_id ni actualizado_en) y ninguna es de ubicación',
      () {
        final doc = _plano(yaml);
        for (final t in tablas) {
          final grant = RegExp(
            'grant insert \\(([^)]*)\\)[^;]*?on public\\.$t to authenticated',
            dotAll: true,
          ).firstMatch(migracion);
          expect(grant, isNotNull, reason: t);
          final columnas = grant!
              .group(1)!
              .split(',')
              .map((c) => c.trim())
              .toList();
          for (final c in columnas) {
            expect(
              ['persona_id', 'hogar_id', 'actualizado_en'],
              isNot(contains(c)),
              reason: '$t.$c',
            );
            expect(sinUbicacion, isNot(contains(c)), reason: '$t.$c');
            expect(doc, contains('$c:'), reason: '$t.$c');
          }
        }
        // Los esquemas de las cinco tablas no declaran ninguna propiedad de
        // ubicación (CA-B-18): solo números sin lugar.
        for (final esquema in [
          'HabBiciPerfil',
          'HabBiciBicicleta',
          'HabBiciMantenimiento',
          'HabBiciSalida',
          'HabMusicaLista',
        ]) {
          final bloque = RegExp('\n    $esquema:\n(?:      .*\n|\n)*')
              .firstMatch(yaml)!
              .group(0)!;
          final propiedades = RegExp(
            r'^        ([a-z_]+):',
            multiLine: true,
          ).allMatches(bloque).map((m) => m.group(1)!).toSet();
          expect(propiedades, isNotEmpty, reason: esquema);
          expect(
            propiedades.intersection(sinUbicacion),
            isEmpty,
            reason: esquema,
          );
        }
        // ... ni la migración crea una columna de ubicación.
        for (final linea in migracion.split('\n')) {
          final m = RegExp(
            r'^\s+([a-z_]+)\s+(uuid|text|integer|smallint|jsonb|'
            r'boolean|date|time|timestamptz)\b',
          ).firstMatch(linea);
          if (m != null) {
            expect(sinUbicacion, isNot(contains(m.group(1))), reason: linea);
          }
        }
      },
    );

    test('los rangos y las listas de los esquemas coinciden con la '
        'migración', () {
      for (final (yamlTexto, sql) in [
        (
          "distancia_m: {type: [integer, 'null'], minimum: 0, maximum: 1000000",
          'distancia_m between 0 and 1000000',
        ),
        (
          "desnivel_m: {type: [integer, 'null'], minimum: 0, maximum: 20000",
          'desnivel_m between 0 and 20000',
        ),
        (
          "duracion_min: {type: [integer, 'null'], minimum: 1, maximum: 1440",
          'duracion_min between 1 and 1440',
        ),
        ('n: {type: integer, minimum: 1, maximum: 3', 'n between 1 and 3'),
        (
          'odometro_inicial_m: {type: integer, minimum: 0, maximum: 200000000',
          'odometro_inicial_m between 0 and 200000000',
        ),
        (
          "odometro_m: {type: [integer, 'null'], minimum: 0, maximum: 200000000",
          'odometro_m between 0 and 200000000',
        ),
        (
          'duracion_prevista_min: {type: integer, minimum: 30, maximum: 720',
          'duracion_prevista_min between 30 and 720',
        ),
        (
          'margen_revision_min: {type: integer, minimum: 0, maximum: 240',
          'margen_revision_min between 0 and 240',
        ),
        (
          'tope_aumento_pct: {type: integer, minimum: 5, maximum: 50',
          'tope_aumento_pct between 5 and 50',
        ),
        (
          "intervalo_agua_min: {type: [integer, 'null'], minimum: 10, maximum: 120",
          'intervalo_agua_min between 10 and 120',
        ),
        (
          'orden: {type: integer, minimum: 1, maximum: 20}',
          'orden between 1 and 20',
        ),
        (
          'nombre: {type: string, minLength: 1, maxLength: 40',
          'char_length(btrim(nombre)) between 1 and 40',
        ),
        (
          "nota: {type: [string, 'null'], maxLength: 120",
          'char_length(nota) <= 120',
        ),
      ]) {
        expect(yaml, contains(yamlTexto), reason: yamlTexto);
        expect(migracion, contains(sql), reason: sql);
      }
      // Las listas: cada valor del check de la migración está en el esquema.
      final doc = _plano(yaml);
      for (final lista in [
        "tarea in ('lubricar_cadena', 'limpiar_transmision', 'revisar_frenos_llantas',",
        "tipo in ('montana', 'ruta', 'gravel', 'urbana', 'otra')",
        "superficie in ('calle', 'terreno', 'mixta')",
        "clima in ('despejado', 'nublado', 'lluvia', 'calor', 'frio')",
        "estado in ('hecha', 'parcial', 'omitida')",
        "motivo in ('clima', 'seguridad', 'otra')",
        "actividad in ('bicicleta', 'fuerza', 'regenerativo', 'traslado', 'devocional')",
        "app in ('spotify', 'amazon_music', 'otra')",
        "carga_piernas in ('normal', 'ligera', 'por_esfuerzo')",
      ]) {
        expect(migracion, contains(lista), reason: lista);
        for (final v
            in RegExp(r"'([a-z_]+)'")
                .allMatches(lista.substring(lista.indexOf('(')))
                .map((m) => m.group(1)!)) {
          expect(doc, contains(v), reason: '$lista → $v');
        }
      }
      expect(
        migracion,
        contains("enlace ~ '^https://[^[:space:][:cntrl:]]+\$'"),
      );
      expect(yaml, contains(r"pattern: '^https://[^\s\u0000-\u001f\u007f]+$'"));
    });

    test('los dos jsonb, el tope 54000 y la regla de que no hay ubicación en '
        'el servidor están documentados', () {
      final tag = _plano(yaml);
      expect(migracion, contains("errcode = '54000'"));
      expect(migracion, contains('octet_length(preparacion::text) <= 4096'));
      expect(migracion, contains('octet_length(intervalos::text) <= 1024'));
      expect(migracion, contains("when 'hab_bici_salidas' then 1500"));
      expect(migracion, contains("when 'hab_bici_mantenimientos' then 2000"));
      expect(migracion, contains("when 'hab_bici_bicicletas' then 20"));
      expect(migracion, contains("when 'hab_musica_listas' then 100"));
      for (final frase in [
        'hasta 40 puntos, hasta 4 KB',
        'hasta 1 KB',
        '54000, 500',
        'salidas 1 500, mantenimientos 2 000, bicicletas 20, listas de música 100 y perfil 1',
        'no existe ninguna columna ni tabla de ruta, trazo, latitud, longitud, enlace de ruta, domicilio, contacto de emergencia ni teléfono',
        'la salida no se enlaza con ninguna ruta',
        'un sobre de ese tipo es rechazado',
        'ni las salidas, kilómetros ni mantenimientos llegan a la IA en la nube',
      ]) {
        expect(tag, contains(frase), reason: frase);
      }
      // Las respuestas compartidas existen y las usan POST (tope) y PATCH.
      for (final t in tablas) {
        final post = _plano(_bloque(yaml, '/rest/v1/$t'));
        expect(post, contains('#/components/responses/ReglaBicicleta'));
        expect(post, contains('#/components/responses/ConflictoBicicleta'));
        expect(post, contains('#/components/responses/TopeBicicleta'));
      }
      // La forma fija de los dos jsonb en el esquema.
      expect(yaml, contains('HabBiciPuntoCatalogo:'));
      expect(yaml, contains('HabBiciPuntoPropio:'));
      expect(yaml, contains('HabBiciIntervalos:'));
      expect(yaml, contains('additionalProperties: false'));
      for (final t in [
        'lubricar_cadena',
        'limpiar_transmision',
        'revisar_frenos_llantas',
        'revision_general',
      ]) {
        expect(migracion, contains("'$t'"), reason: t);
      }
      // Las funciones nuevas son de triggers: no hay operación.
      final rutas = operaciones.map((o) => o.ruta).toSet();
      for (final f in [
        'hab_bici_validar_perfil',
        'hab_bici_validar_bicicleta',
      ]) {
        expect(rutas, isNot(contains('/rest/v1/rpc/$f')), reason: f);
      }
    });

    test('llaves por persona: el on_conflict de la cola es persona_id,id en '
        'las doce tablas de las migraciones 20261154 y 20261155', () {
      final conLlave = RegExp(
        r'alter table public\.(\w+)\s+drop constraint \w+_pkey,[^;]*?add primary key \(persona_id, id\)',
        dotAll: true,
      ).allMatches('$llaves1$llaves2').map((m) => m.group(1)!).toSet();
      expect(conLlave, {
        'hab_ent_bandas',
        'hab_ent_sesiones',
        'hab_ent_series',
        'hab_bici_bicicletas',
        'hab_bici_mantenimientos',
        'hab_bici_salidas',
        'hab_musica_listas',
        'hab_objetivos',
        'hab_bloques',
        'hab_registros',
        'hab_marcas_biblia',
        'hab_revisiones',
      });
      for (final t in conLlave) {
        final bloque = _bloque(yaml, '/rest/v1/$t');
        final post = bloque.substring(bloque.indexOf('\n    post:\n'));
        final parametro = t == 'hab_revisiones'
            ? 'alConflictoPersonaSemana'
            : 'alConflictoPersonaId';
        expect(
          post,
          contains("#/components/parameters/$parametro'"),
          reason: t,
        );
        expect(
          post,
          isNot(contains("#/components/parameters/alConflicto'")),
          reason: '$t: el viejo on_conflict=id da 42P10',
        );
      }
      // Las de ids v4 aleatorios no cambiaron de llave: siguen con id.
      for (final t in ['hab_pausas', 'hab_planes_lectura', 'hab_lecturas']) {
        expect(
          _bloque(yaml, '/rest/v1/$t'),
          contains("#/components/parameters/alConflicto'"),
          reason: t,
        );
      }
      final plano = _plano(yaml);
      expect(plano, isNot(contains('La cola usa `on_conflict=id`')));
      expect(plano, contains('persona_id,id'));
      expect(plano, contains('ya no da 42501'));
      expect(
        RegExp(
          r"    alConflictoPersonaId:\n(?:      .*\n)*?        enum: \['persona_id,id'\]",
        ).hasMatch(yaml),
        isTrue,
      );
      expect(
        RegExp(
          r"    alConflictoPersonaSemana:\n(?:      .*\n)*?        enum: \['persona_id,semana', 'persona_id,id'\]",
        ).hasMatch(yaml),
        isTrue,
      );
      expect(llaves1, contains('(`ON CONFLICT (persona_id, id)`'));
    });

    test('habBorrarMisDatos suma el alcance bicicleta (sin la música ni el '
        'consentimiento; 20261155 y su versión vigente 20261158)', () {
      final doc = _plano(_bloque(yaml, '/rest/v1/rpc/hab_borrar_mis_datos'));
      expect(doc, contains('`bicicleta` (las **cinco** tablas `hab_bici_*`'));
      expect(
        doc,
        contains('**no** borra los enlaces de música `hab_musica_listas`'),
      );
      expect(doc, contains('**no** borra el consentimiento de pareja'));
      // La versión de 20261155 (historial) y la vigente de 20261158 comparten el
      // bloque «bicicleta»: nunca toca la música.
      final vigente = leer('20261158000000_habitos_musica_actividades.sql');
      for (final (nombre, sql) in [
        ('20261155', llaves2),
        ('20261158', vigente),
      ]) {
        final bloque = RegExp(
          r"if p_alcance in \('bicicleta', 'todo'\) then(.*?)end if;",
          dotAll: true,
        ).firstMatch(sql)!.group(1)!;
        final tablasBorradas = RegExp(r'delete from public\.(hab_\w+)')
            .allMatches(bloque)
            .map((m) => m.group(1)!)
            .toSet();
        expect(tablasBorradas, {
          'hab_bici_mantenimientos',
          'hab_bici_salidas',
          'hab_bici_perfil',
          'hab_bici_bicicletas',
          if (nombre == '20261158') 'hab_bici_salida_compartida',
        }, reason: nombre);
        expect(bloque, isNot(contains('hab_musica_listas')), reason: nombre);
        expect(
          bloque,
          isNot(contains('hab_pareja_consentimientos')),
          reason: nombre,
        );
        final todo = RegExp(
          r"if p_alcance = 'todo' then(.*?)end if;",
          dotAll: true,
        ).firstMatch(sql)!.group(1)!;
        expect(todo, contains('delete from public.hab_musica_listas'));
      }
    });

    test('la herramienta habitos.abrir_bicicleta solo navega y no está en el '
        'catálogo del asistente en la nube', () {
      final doc = _plano(
        _bloque(yaml, '/herramientas/habitos.abrir_bicicleta'),
      );
      expect(doc, contains('**Solo navega**'));
      expect(doc, contains('`para_ia` siempre es nulo'));
      expect(
        doc,
        contains('tampoco está en el catálogo del asistente en la nube'),
      );
      expect(doc, contains('/habitos/bicicleta'));
      final catalogo = File(
        '${raiz.path}/supabase/functions/gravity-asistente/catalogo.json',
      ).readAsStringSync();
      expect(catalogo, isNot(contains('habitos.abrir_bicicleta')));
    });
  });

  group('Fase 8: Hábitos · modo pareja o equipo de la bici (20261157)', () {
    String leer(String n) =>
        File('${raiz.path}/supabase/migrations/$n').readAsStringSync();
    final migracion = leer('20261157000000_habitos_bici_pareja.sql');
    final grupo = gruposOperaciones.firstWhere(
      (g) => g.nombre == 'Base de datos · Hábitos · Bicicleta',
    );
    const sinUbicacion = {
      'ruta',
      'rutas',
      'lat',
      'lon',
      'latitud',
      'longitud',
      'traza',
      'domicilio',
      'contacto',
      'telefono',
      'enlace_ruta',
      'ubicacion',
      'lugar',
      'distancia',
      'distancia_m',
      'desnivel',
      'desnivel_m',
      'bicicleta',
      'bicicleta_id',
      'salida_id',
    };
    const rpcDeEscritura = {
      'hab_pareja_conceder',
      'hab_pareja_revocar',
      'hab_pareja_rechazar',
    };
    const rpcDeLectura = {
      'hab_pareja_candidatas',
      'hab_pareja_estado',
      'hab_pareja_actual',
    };

    String esquema(String nombre) =>
        RegExp('\n    $nombre:\n(?:      .*\n|\n)*')
            .firstMatch(yaml)!
            .group(0)!;
    Set<String> propiedades(String bloque) => RegExp(
      r'^        ([a-z_]+):',
      multiLine: true,
    ).allMatches(bloque).map((m) => m.group(1)!).toSet();
    List<OperacionApi> deLaRuta(String ruta) =>
        grupo.operaciones.where((o) => o.ruta == ruta).toList();

    test('hab_pareja_consentimientos solo se lee: nadie la escribe directo '
        '(42501)', () {
      expect(
        deLaRuta('/rest/v1/hab_pareja_consentimientos').map((o) => o.metodo),
        [MetodoHttp.get],
      );
      // La migración confirma por qué: solo select, sin política de escritura.
      expect(
        migracion,
        contains(
          'grant select on public.hab_pareja_consentimientos to authenticated, service_role;',
        ),
      );
      expect(
        RegExp(
          r'create policy \w+ on public\.hab_pareja_consentimientos for (insert|update|delete)',
        ).hasMatch(migracion),
        isFalse,
      );
      final doc = _plano(_bloque(yaml, '/rest/v1/hab_pareja_consentimientos'));
      expect(doc, contains('Nadie escribe esta tabla directo'));
      expect(doc, contains('42501'));
      expect(doc, contains('Solo lees la tuya'));
      // Solo existe la lectura: ni `post:`, ni `patch:`, ni `delete:`.
      final bloque = _bloque(yaml, '/rest/v1/hab_pareja_consentimientos');
      for (final m in ['post', 'patch', 'delete']) {
        expect(bloque, isNot(contains('\n    $m:\n')), reason: m);
      }
      // Su esquema: las seis columnas, todas de solo lectura y ninguna de
      // ubicación.
      final b = esquema('HabParejaConsentimiento');
      expect(propiedades(b), {
        'persona_id',
        'permiso',
        'hogar_id',
        'con_persona_id',
        'concedido_en',
        'revocado_en',
      });
      expect(RegExp('readOnly: true').allMatches(b), hasLength(6));
      expect(propiedades(b).intersection(sinUbicacion), isEmpty);
      expect(migracion, contains("check (permiso in ('bici_salida'))"));
      expect(b, contains('enum: [bici_salida]'));
    });

    test('hab_bici_salida_compartida: GET, POST, PATCH y DELETE, solo '
        'dueño/coadministrador/familiar, solo local y de la fase 8', () {
      final metodos = deLaRuta('/rest/v1/hab_bici_salida_compartida')
          .map((o) => o.metodo)
          .toSet();
      expect(metodos, {
        MetodoHttp.get,
        MetodoHttp.post,
        MetodoHttp.patch,
        MetodoHttp.delete,
      });
      for (final o in deLaRuta('/rest/v1/hab_bici_salida_compartida')) {
        expect(o.roles, {
          Rol.dueno,
          Rol.coadministrador,
          Rol.familiar,
        }, reason: o.id);
        expect(o.soloLocal, isTrue, reason: o.id);
        expect(o.fase, 8, reason: o.id);
        expect(o.escribe, o.metodo != MetodoHttp.get, reason: o.id);
      }
      // anon, la cuenta maestra, el cuidador y Hogar no están entre los roles.
      for (final o in deLaRuta('/rest/v1/hab_bici_salida_compartida')) {
        for (final r in [Rol.casa, Rol.cuidador]) {
          expect(o.roles, isNot(contains(r)), reason: '${o.id}: $r');
        }
      }
    });

    test('la salida compartida solo lleva día, hora y duración prevista: la '
        'app manda cuatro columnas y el servidor pone el resto', () {
      final b = esquema('HabBiciSalidaCompartida');
      // Columnas exactas: una columna nueva rompe la prueba y obliga a revisar
      // que no sea de ruta, lugar, distancia, desnivel, bicicleta ni contacto.
      expect(propiedades(b), {
        'persona_id',
        'hogar_id',
        'fecha',
        'inicio',
        'duracion_prevista_min',
        'pareja_persona_id',
        'modificado_en',
        'actualizado_en',
      });
      expect(propiedades(b).intersection(sinUbicacion), isEmpty);
      // Lo que pone el servidor es de solo lectura; lo que manda la app no.
      final soloLectura = {
        for (final l in b.split('\n'))
          if (l.contains('readOnly: true'))
            RegExp(r'^        ([a-z_]+):').firstMatch(l)!.group(1)!,
      };
      expect(soloLectura, {
        'persona_id',
        'hogar_id',
        'pareja_persona_id',
        'actualizado_en',
      });
      // Los privilegios de la migración: justo esas cuatro columnas.
      final grant = RegExp(
        r'grant insert \(([^)]*)\),\s*update \(([^)]*)\)\s*on public\.hab_bici_salida_compartida to authenticated',
      ).firstMatch(migracion)!;
      final manda = grant.group(1)!.split(',').map((c) => c.trim()).toSet();
      expect(manda, {
        'fecha',
        'inicio',
        'duracion_prevista_min',
        'modificado_en',
      });
      expect(grant.group(2)!.split(',').map((c) => c.trim()).toSet(), manda);
      expect(manda.intersection(soloLectura), isEmpty);
      for (final c in manda) {
        expect(b, contains('        $c:'), reason: c);
      }
      // El ejemplo del POST solo manda esas cuatro.
      final post = _bloque(yaml, '/rest/v1/hab_bici_salida_compartida');
      final ejemplo = RegExp(r'\n            example: (\{.*\})\n')
          .firstMatch(post.substring(post.indexOf('\n    post:\n')))!
          .group(1)!;
      expect((jsonDecode(ejemplo) as Map).keys.toSet(), manda);
      // Rango y llave, como en la migración.
      expect(migracion, contains('duracion_prevista_min between 30 and 720'));
      expect(b, contains('minimum: 30, maximum: 720'));
      expect(migracion, contains('primary key (persona_id, fecha)'));
      // Las claves de ubicación no existen: se documentan como inexistentes.
      final doc = _plano(post);
      expect(
        doc,
        contains(
          'no existe ninguna columna de ruta, lugar, distancia, desnivel, bicicleta ni contacto',
        ),
      );
      expect(doc, contains('(42703)'));
      // Caso malo: ninguna llave a las salidas, bicicletas ni la agenda.
      expect(
        RegExp(
          r'references public\.(hab_bici_salidas|hab_bici_bicicletas|hab_bloques)',
        ).hasMatch(migracion),
        isFalse,
      );
    });

    test('la cola sube con on_conflict=persona_id,fecha y mandar columnas del '
        'servidor da 42501; on_conflict=fecha da 42P10', () {
      final post = _plano(_bloque(yaml, '/rest/v1/hab_bici_salida_compartida'));
      expect(post, contains('**`on_conflict=persona_id,fecha`**'));
      expect(post, contains('`on_conflict=fecha` solo da 42P10'));
      expect(post, contains('resolution=merge-duplicates'));
      expect(
        post,
        contains(
          '`persona_id`, `hogar_id`, `pareja_persona_id` y `actualizado_en`',
        ),
      );
      expect(post, contains('42501 (sin permiso de columna)'));
      expect(post, contains('55000'));
      expect(post, contains('no es 42501'));
      expect(post, contains('54000'));
      expect(post, contains('#/components/parameters/alConflictoPersonaFecha'));
      // El viejo on_conflict=id y el de persona,id no valen aquí.
      expect(post, isNot(contains('#/components/parameters/alConflicto\'')));
      expect(
        post,
        isNot(contains('#/components/parameters/alConflictoPersonaId')),
      );
      expect(
        RegExp(
          r"    alConflictoPersonaFecha:\n(?:      .*\n)*?        enum: \['persona_id,fecha'\]",
        ).hasMatch(yaml),
        isTrue,
      );
      // La migración respalda el 55000 y el tope de 400.
      expect(migracion, contains("errcode = '55000'"));
      expect(migracion, contains("when 'hab_bici_salida_compartida' then 400"));
      expect(migracion, contains("errcode = '54000'"));
      // Las respuestas compartidas existen y las usa el POST.
      final bloque = _bloque(yaml, '/rest/v1/hab_bici_salida_compartida');
      expect(bloque, contains('#/components/responses/ReglaPareja'));
      expect(
        bloque,
        contains('#/components/responses/FaltaConsentimientoPareja'),
      );
      for (final r in ['ReglaPareja', 'FaltaConsentimientoPareja']) {
        expect(yaml, contains('\n    $r:\n'), reason: r);
      }
    });

    test('leer a la pareja: persona_id=eq.<pareja>&fecha=gte.<hoy>; sin vínculo '
        'la lista es vacía; el DELETE siempre lleva filtro', () {
      final bloque = _bloque(yaml, '/rest/v1/hab_bici_salida_compartida');
      final get = bloque.substring(
        bloque.indexOf('\n    get:\n'),
        bloque.indexOf('\n    post:\n'),
      );
      expect(get, contains('#/components/parameters/filtroPersonaId'));
      expect(get, contains('#/components/parameters/filtroFecha'));
      final doc = _plano(get);
      expect(doc, contains('?persona_id=eq.<pareja>&fecha=gte.<hoy>'));
      expect(doc, contains('**Sin vínculo la lista es vacía**'));
      expect(doc, contains('`pareja.persona_id` de `habParejaEstado`'));
      expect(doc, contains('tope de 400 por persona'));
      expect(doc, contains('30 días de pasada la fecha'));
      // Retención en la migración.
      expect(
        migracion,
        contains("s.fecha < (p_ahora at time zone 'UTC')::date - 30"),
      );
      // El DELETE y el PATCH exigen el filtro; el GET no.
      final delete = bloque.substring(bloque.indexOf('\n    delete:\n'));
      expect(
        delete,
        contains('#/components/parameters/filtroFechaObligatorio'),
      );
      expect(
        bloque.substring(bloque.indexOf('\n    patch:\n')),
        contains('#/components/parameters/filtroFechaObligatorio'),
      );
      expect(get, isNot(contains('filtroFechaObligatorio')));
      expect(_plano(delete), contains('**Siempre con filtro**'));
      expect(_plano(delete), contains('sin filtro lo niega el servidor'));
      expect(
        RegExp(
          r'    filtroFechaObligatorio:\n(?:      .*\n)*?      required: true',
        ).hasMatch(yaml),
        isTrue,
      );
      // La lectura de la pareja solo se abre con las dos filas apuntándose.
      expect(migracion, contains('public.hab_pareja_actual(\'bici_salida\')'));
    });

    test('las seis RPC hab_pareja_* son POST de authenticated, solo locales; '
        'tres escriben y tres solo leen; las internas no tienen operación', () {
      final llamables = <String>{
        for (final m in RegExp(
          r'grant execute on function([^;]*?)\bto authenticated',
          dotAll: true,
        ).allMatches(migracion))
          for (final f in RegExp(
            r'public\.(hab_\w+)\(',
          ).allMatches(m.group(1)!))
            f.group(1)!,
      };
      expect(llamables, {...rpcDeEscritura, ...rpcDeLectura});
      for (final f in llamables) {
        final ops = deLaRuta('/rest/v1/rpc/$f');
        expect(ops, hasLength(1), reason: f);
        final o = ops.single;
        expect(o.metodo, MetodoHttp.post, reason: f);
        expect(o.roles, {
          Rol.dueno,
          Rol.coadministrador,
          Rol.familiar,
        }, reason: f);
        expect(o.soloLocal, isTrue, reason: f);
        expect(o.fase, 8, reason: f);
        expect(o.escribe, rpcDeEscritura.contains(f), reason: f);
        expect(
          _rpcDeLectura.contains(o.id),
          rpcDeLectura.contains(f),
          reason: f,
        );
      }
      // Las ayudantes y los triggers no son llamables: no tienen operación.
      final rutas = operaciones.map((o) => o.ruta).toSet();
      for (final f in [
        'hab_pareja_de',
        'hab_pareja_cerrar',
        'hab_bici_salida_compartida_pareja',
        'hab_borrar_datos_de',
        'hab_limpiar',
        'hab_cuota_filas',
      ]) {
        expect(llamables, isNot(contains(f)), reason: f);
        expect(rutas, isNot(contains('/rest/v1/rpc/$f')), reason: f);
      }
      // Constancias sin contenido: solo estas dos acciones y están dichas.
      final acciones = RegExp(r"'(habitos\.pareja_[a-z]+)'")
          .allMatches(leer('20261157000000_habitos_bici_pareja.sql'))
          .map((m) => m.group(1)!)
          .toSet();
      expect(acciones, {'habitos.pareja_conceder', 'habitos.pareja_revocar'});
      final plano = _plano(yaml);
      for (final a in acciones) {
        expect(plano, contains('`$a`'), reason: a);
      }
    });

    test('los argumentos, las respuestas jsonb y los errores de las RPC '
        'coinciden con la migración', () {
      // Firmas.
      for (final firma in [
        'hab_pareja_conceder(p_permiso text, p_con_persona uuid)',
        'hab_pareja_revocar(p_permiso text)',
        'hab_pareja_rechazar(p_permiso text, p_de_persona uuid)',
        "hab_pareja_estado(p_permiso text default 'bici_salida')",
        'hab_pareja_actual(p_permiso text)',
        'hab_pareja_candidatas()',
      ]) {
        expect(
          migracion,
          contains('create function public.$firma'),
          reason: firma,
        );
      }
      String rpc(String f) => _bloque(yaml, '/rest/v1/rpc/$f');
      expect(
        rpc('hab_pareja_conceder'),
        contains('required: [p_permiso, p_con_persona]'),
      );
      expect(
        rpc('hab_pareja_rechazar'),
        contains('required: [p_permiso, p_de_persona]'),
      );
      expect(rpc('hab_pareja_revocar'), contains('required: [p_permiso]'));
      expect(rpc('hab_pareja_actual'), contains('required: [p_permiso]'));
      // El estado trae justo las cinco claves de la migración, y ninguna
      // información de terceros.
      final claves = RegExp(r"'(permiso|vigente|pareja|mi_concesion|ofertas)',")
          .allMatches(
            migracion.substring(
              migracion.indexOf('create function public.hab_pareja_estado'),
            ),
          )
          .map((m) => m.group(1)!)
          .toSet();
      expect(claves, {
        'permiso',
        'vigente',
        'pareja',
        'mi_concesion',
        'ofertas',
      });
      expect(propiedades(esquema('HabParejaEstado')), claves);
      final estado = _plano(rpc('hab_pareja_estado'));
      expect(estado, contains('nunca nada de terceros'));
      expect(estado, contains('El permiso es bici_salida.'));
      expect(
        propiedades(
          RegExp('\n    HabParejaOferta:\n(?:      .*\n)*')
              .firstMatch(yaml)!
              .group(0)!,
        ),
        {'persona_id', 'nombre', 'desde'},
      );
      // Las candidatas devuelven persona y nombre, igual que la migración.
      expect(
        migracion,
        contains('returns table (persona_id uuid, nombre text)'),
      );
      expect(
        rpc('hab_pareja_candidatas'),
        contains('required: [persona_id, nombre]'),
      );
      // Los mensajes exactos y los códigos de cada error.
      expect(migracion, contains("message = 'El permiso es bici_salida.'"));
      expect(
        migracion,
        contains("message = 'Esa persona no puede ser tu pareja en Hábitos.'"),
      );
      final conceder = _plano(rpc('hab_pareja_conceder'));
      expect(conceder, contains('«El permiso es bici_salida.»'));
      expect(
        conceder,
        contains('«Esa persona no puede ser tu pareja en Hábitos.»'),
      );
      expect(conceder, contains('**el mismo mensaje en todos los casos**'));
      expect(
        conceder,
        contains('**Solo abre algo cuando ella también me lo concede**'),
      );
      expect(conceder, contains('el sí de una sola parte no abre nada'));
      for (final codigo in [
        '22023',
        '42501',
        '55000',
        '23514',
        '23502',
        '54000',
        '42703',
        '42P10',
      ]) {
        expect(_plano(yaml), contains(codigo), reason: codigo);
      }
      // La respuesta de errores de la tabla nombra cada código.
      final reglas = _plano(
        RegExp('\n    ReglaPareja:\n(?:      .*\n)*')
            .firstMatch(yaml)!
            .group(0)!,
      );
      for (final c in ['22023', '23514', '23502', '42703', '42P10']) {
        expect(reglas, contains(c), reason: c);
      }
      final falta = _plano(
        RegExp('\n    FaltaConsentimientoPareja:\n(?:      .*\n)*')
            .firstMatch(yaml)!
            .group(0)!,
      );
      expect(falta, contains('55000'));
      expect(falta, contains('54000'));
      // Revocar y rechazar son idempotentes y el vínculo se cierra para las dos.
      expect(
        _plano(rpc('hab_pareja_revocar')),
        contains('**para las dos personas**'),
      );
      expect(
        _plano(rpc('hab_pareja_revocar')),
        contains('**se borra lo compartido de las dos**'),
      );
      expect(_plano(rpc('hab_pareja_rechazar')), contains('**No sondea**'));
      // hab_pareja_actual no acepta una persona.
      expect(
        _plano(rpc('hab_pareja_actual')),
        contains('**No acepta una persona**'),
      );
      expect(rpc('hab_pareja_actual'), isNot(contains('p_persona')));
    });

    test('la única excepción a «Hábitos es de una sola persona» está dicha y '
        'las demás tablas siguen siendo solo de la persona', () {
      final tag = _plano(yaml);
      expect(tag, contains('**La única excepción** es la salida planeada'));
      expect(tag, contains('la **única excepción**'));
      expect(tag, contains('regla 109'));
      for (final t in [
        'hab_bici_salidas',
        'hab_bici_bicicletas',
        'hab_bici_perfil',
        'hab_bici_mantenimientos',
        'hab_musica_listas',
      ]) {
        expect(
          _plano(_bloque(yaml, '/rest/v1/$t')),
          contains('el dueño tampoco ve lo de su pareja'),
          reason: t,
        );
      }
    });
  });

  group('Fase 8: Hábitos · música para varias actividades (20261158)', () {
    String leer(String n) =>
        File('${raiz.path}/supabase/migrations/$n').readAsStringSync();
    final migracion = leer('20261158000000_habitos_musica_actividades.sql');
    const diez = {
      'bicicleta',
      'fuerza',
      'regenerativo',
      'traslado',
      'devocional',
      'cocinar',
      'leer',
      'trabajar',
      'descansar',
      'otra',
    };
    final esquema = RegExp('\n    HabMusicaLista:\n(?:      .*\n|\n)*')
        .firstMatch(yaml)!
        .group(0)!;
    Set<String> ids(String lista) =>
        RegExp(r"'?([a-z_]+)'?")
            .allMatches(lista)
            .map((m) => m.group(1)!)
            .toSet();

    test('las diez actividades son las mismas en la migración, en actividad y '
        'en cada elemento de actividades', () {
      final sql = RegExp(
        r'hab_musica_listas_actividad_check check \(actividad in \(([^)]*)\)',
        dotAll: true,
      ).firstMatch(migracion)!.group(1)!;
      expect(ids(sql), diez);
      final enActividad = RegExp(
        r'\n        actividad:\n(?:          .*\n)*?          enum: \[([^\]]*)\]',
      ).firstMatch(esquema)!.group(1)!;
      final enActividades = RegExp(
        r'\n        actividades:\n(?:          .*\n)*?            enum: \[([^\]]*)\]',
      ).firstMatch(esquema)!.group(1)!;
      expect(ids(enActividad.replaceAll(',', ' ')), diez);
      expect(ids(enActividades.replaceAll(',', ' ')), diez);
      // Caso malo: el id de «orar» es devocional; `orar` no existe como id.
      expect(ids(enActividad.replaceAll(',', ' ')), isNot(contains('orar')));
      expect(ids(enActividades.replaceAll(',', ' ')), isNot(contains('orar')));
      // El arreglo de la lista de «actividades válidas» de la restricción.
      final validas = RegExp(
        r'actividades <@ array\[([^\]]*)\]',
        dotAll: true,
      ).firstMatch(migracion)!.group(1)!;
      expect(ids(validas), diez);
    });

    test('actividades: de 1 a 10 ids sin repetir, un solo nivel; actividad es '
        'siempre actividades[1]', () {
      expect(esquema, contains('        actividades:\n'));
      final bloque = RegExp(r'\n        actividades:\n(?:          .*\n)+')
          .firstMatch(esquema)!
          .group(0)!;
      expect(bloque, contains('type: array'));
      expect(bloque, contains('minItems: 1'));
      expect(bloque, contains('maxItems: 10'));
      expect(bloque, contains('uniqueItems: true'));
      // Las restricciones de la migración que respaldan lo documentado.
      expect(migracion, contains('cardinality(actividades) between 1 and 10'));
      expect(migracion, contains('array_ndims(actividades) = 1'));
      expect(migracion, contains('check (actividad = actividades[1])'));
      expect(migracion, contains('hab_musica_listas_actividades_sin_repetir'));
      final doc = _plano(esquema);
      expect(doc, contains('Vacía, repetida, de más de 10'));
      expect(doc, contains('23514'));
      expect(doc, contains('23502'));
      expect(doc, contains('siempre igual a `actividades[1]`'));
      // Compatibilidad con la app que solo manda `actividad`.
      expect(
        doc,
        contains('sola en un alta, `actividades` queda como `{actividad}`'),
      );
      expect(doc, contains('las demás se retiran'));
      expect(doc, contains('Reenviar la misma principal no borra las demás'));
      expect(
        doc,
        contains('Si se manda también `actividad`, debe ser la primera'),
      );
      // Una contradicción entre las dos es 23514 también en el POST.
      final post = _plano(_bloque(yaml, '/rest/v1/hab_musica_listas'));
      expect(
        post,
        contains('las dos que no coinciden, 400 (23514), no se adivina'),
      );
      expect(post, contains('ninguna de las dos, 400 (23502)'));
      expect(
        post,
        contains(
          'cambiar solo `actividad` deja la lista solo para esa actividad',
        ),
      );
      expect(migracion, contains("errcode = '23514'"));
      expect(migracion, contains('new.actividades := array[new.actividad]'));
      expect(migracion, contains('new.actividad := new.actividades[1]'));
      // Con una de las dos basta: el POST no exige `actividad`.
      final cuerpo = _bloque(yaml, '/rest/v1/hab_musica_listas');
      expect(
        cuerpo,
        contains('- required: [id, nombre, app, enlace, orden, modificado_en]'),
      );
      expect(cuerpo, contains('- required: [actividades]'));
      expect(cuerpo, contains('- required: [actividad]'));
      expect(cuerpo, isNot(contains('required: [id, nombre, actividad,')));
      // Las dos columnas se pueden mandar: tienen permiso de columna.
      expect(
        migracion,
        contains(
          'grant insert (actividades), update (actividades) on public.hab_musica_listas to authenticated;',
        ),
      );
      // El ejemplo del POST pone la principal primera.
      final ejemplo = RegExp(r'\n            example: (\{.*\})\n')
          .firstMatch(cuerpo.substring(cuerpo.indexOf('\n    post:\n')))!
          .group(1)!;
      final lista = jsonDecode(ejemplo) as Map<String, dynamic>;
      expect((lista['actividades'] as List).first, lista['actividad']);
      expect(
        (lista['actividades'] as List).toSet().length,
        (lista['actividades'] as List).length,
      );
      expect(lista.keys, isNot(contains('persona_id')));
    });

    test('la lista sugerida se pide con actividades=cs.{…} y el orden '
        'orden.asc,nombre.asc; actividad=eq solo ve la principal', () {
      final bloque = _bloque(yaml, '/rest/v1/hab_musica_listas');
      final get = bloque.substring(
        bloque.indexOf('\n    get:\n'),
        bloque.indexOf('\n    post:\n'),
      );
      expect(get, contains('#/components/parameters/filtroActividadesMusica'));
      expect(get, contains('#/components/parameters/filtroActividadMusica'));
      final doc = _plano(get);
      expect(
        doc,
        contains('?actividades=cs.{cocinar}&order=orden.asc,nombre.asc'),
      );
      expect(doc, contains('`?actividad=eq.…` solo ve la principal'));
      expect(doc, contains('sin ninguna no hay sugerida'));
      expect(
        RegExp(
          r"    filtroActividadesMusica:\n(?:      .*\n)*?      example: 'cs\.\{cocinar\}'",
        ).hasMatch(yaml),
        isTrue,
      );
      final principal = RegExp(
        r'    filtroActividadMusica:\n(?:      .*\n)*?      example: eq\.bicicleta',
      ).firstMatch(yaml)!.group(0)!;
      expect(_plano(principal), contains('Solo ve la principal'));
      // La cola sigue con persona_id,id (no cambió la llave).
      final post = bloque.substring(bloque.indexOf('\n    post:\n'));
      expect(post, contains("#/components/parameters/alConflictoPersonaId'"));
      expect(post, isNot(contains("#/components/parameters/alConflicto'")));
      expect(_plano(post), contains('un solo valor por fila'));
      // `orden` no cambió en el servidor.
      expect(
        migracion,
        isNot(
          contains('alter table public.hab_musica_listas add column orden'),
        ),
      );
      expect(
        esquema,
        contains('orden: {type: integer, minimum: 1, maximum: 20}'),
      );
    });

    test('habBorrarMisDatos suma el alcance musica con su texto de error '
        'exacto y dice qué borra cada alcance', () {
      const mensaje =
          'El alcance es sensibles, diario, entrenamiento, bicicleta, musica o todo.';
      expect(migracion, contains("'$mensaje'"));
      expect(
        migracion,
        contains(
          "p_alcance not in ('sensibles', 'diario', 'entrenamiento', 'bicicleta', 'musica', 'todo')",
        ),
      );
      final doc = _plano(_bloque(yaml, '/rest/v1/rpc/hab_borrar_mis_datos'));
      expect(doc, contains('«$mensaje»'));
      expect(
        doc,
        contains(
          'p_alcance: {type: string, enum: [sensibles, diario, entrenamiento, bicicleta, musica, todo]}',
        ),
      );
      // Caso malo: el mensaje viejo (sin musica) ya no está en la especificación.
      expect(doc, isNot(contains('bicicleta o todo.')));
      expect(
        doc,
        contains('`musica` (**solo** las listas `hab_musica_listas`'),
      );
      expect(doc, contains('las **cinco** tablas `hab_bici_*`'));
      expect(doc, contains('`hab_bici_salida_compartida`'));
      expect(doc, contains('**no** borra el consentimiento de pareja'));
      expect(doc, contains('**los consentimientos de pareja**'));
      // Lo que borra cada alcance según la función vigente.
      Set<String> borra(String patron) =>
          RegExp(r'delete from public\.(hab_\w+)')
              .allMatches(
                RegExp(patron, dotAll: true).firstMatch(migracion)!.group(1)!,
              )
              .map((m) => m.group(1)!)
              .toSet();
      expect(borra(r"if p_alcance = 'musica' then(.*?)end if;"), {
        'hab_musica_listas',
      });
      final bici = borra(
        r"if p_alcance in \('bicicleta', 'todo'\) then(.*?)end if;",
      );
      expect(bici, {
        'hab_bici_salida_compartida',
        'hab_bici_mantenimientos',
        'hab_bici_salidas',
        'hab_bici_perfil',
        'hab_bici_bicicletas',
      });
      expect(bici, isNot(contains('hab_pareja_consentimientos')));
      expect(bici, isNot(contains('hab_musica_listas')));
      final todo = borra(r"if p_alcance = 'todo' then(.*?)end if;");
      expect(todo, contains('hab_pareja_consentimientos'));
      expect(todo, contains('hab_musica_listas'));
      expect(todo, contains('hab_bici_salida_compartida'));
      // musica no sube la época de la nube (no hay nada cifrado).
      expect(
        migracion,
        contains("p_alcance not in ('entrenamiento', 'bicicleta', 'musica')"),
      );
      // Las funciones nuevas son de triggers: sin operación y sin EXECUTE.
      expect(
        migracion,
        contains(
          'revoke execute on function public.hab_musica_actividades() from public, anon, authenticated, service_role;',
        ),
      );
      expect(
        operaciones.map((o) => o.ruta),
        isNot(contains('/rest/v1/rpc/hab_musica_actividades')),
      );
    });
  });

  group('Fase 8: correcciones de la revisión de calidad (20261173): borrar '
      'datos con alcance nulo, Papá desconectado, vía importacion y MSI', () {
    final migracion = File(
      '${raiz.path}/supabase/migrations/'
      '20261173000000_correcciones_revision_fase8.sql',
    ).readAsStringSync();
    final texto = _plano(yaml);

    test('ninguna firma de RPC cambia: la migración no concede nada nuevo a '
        'la API y todo lo nuevo es interno, sin operación', () {
      expect(RegExp('grant execute').allMatches(migracion), isEmpty);
      expect(
        migracion,
        contains(
          'revoke execute on function\n'
          '  public.fin_gasto_importado_vinculado(uuid, uuid, date),\n'
          '  public.fin_msi_limite_actualizar(),\n'
          '  public.avisos_son_de_papa(text, text, uuid)\n'
          '  from public, anon, authenticated, service_role;',
        ),
      );
      final rutas = operaciones.map((o) => o.ruta).toSet();
      for (final f in [
        'fin_gasto_importado_vinculado',
        'fin_msi_limite_actualizar',
        'avisos_son_de_papa',
        'hogar_conexion_papa_cancelar_avisos',
        'avisos_insertar',
        'fin_avisos_destinatarios',
        'ali_destinatarios_albacea',
      ]) {
        expect(rutas, isNot(contains('/rest/v1/rpc/$f')), reason: f);
      }
      // Se documentan como internas (sin operación) en la lista de la API.
      final plano = texto;
      for (final f in [
        '`fin_msi_limite_actualizar`',
        '`fin_gasto_importado_vinculado`',
        '`avisos_son_de_papa`',
        '`hogar_conexion_papa_cancelar_avisos`',
      ]) {
        expect(plano, contains(f), reason: f);
      }
      // habBorrarMisDatos conserva su firma: un solo parámetro p_alcance.
      expect(
        migracion,
        contains(
          'create or replace function public.hab_borrar_mis_datos(p_alcance text)',
        ),
      );
    });

    test('(1) hab_borrar_mis_datos con alcance nulo da 22023 «alcance no '
        'válido», no borra nada y no deja constancia', () {
      // La migración hace lo que dice: el rechazo va antes de borrar y de la
      // constancia, con el mismo código y el mensaje exacto.
      final cuerpo = migracion.substring(
        migracion.indexOf(
          'create or replace function public.hab_borrar_mis_datos(p_alcance text)',
        ),
      );
      final nulo = cuerpo.indexOf('if p_alcance is null then');
      expect(nulo, isNonNegative);
      expect(
        cuerpo,
        contains(
          "raise exception using errcode = '22023', message = 'alcance no válido';",
        ),
      );
      expect(nulo, lessThan(cuerpo.indexOf('hab_borrar_datos_de(')));
      expect(
        nulo,
        lessThan(cuerpo.indexOf("hab_nota('habitos.borrar_datos')")),
      );
      expect(nulo, greaterThan(cuerpo.indexOf('hab_exigir_activa()')));
      // El mensaje de un alcance desconocido no cambia.
      expect(
        cuerpo,
        contains(
          "'El alcance es sensibles, diario, entrenamiento, bicicleta, musica o todo.'",
        ),
      );
      // La API lo dice, con el código, el mensaje y que no deja constancia.
      final doc = _plano(_bloque(yaml, '/rest/v1/rpc/hab_borrar_mis_datos'));
      expect(doc, contains('**Alcance nulo**'));
      expect(
        doc,
        contains('400 (22023) con el mensaje estable «alcance no válido»'),
      );
      expect(doc, contains('no borra nada y **no deja constancia**'));
      expect(doc, contains('20261173'));
      // El mensaje de un alcance desconocido sigue en la especificación.
      expect(
        doc,
        contains(
          '«El alcance es sensibles, diario, entrenamiento, bicicleta, musica o todo.»',
        ),
      );
      // La firma no cambia: sigue siendo la misma operación y el mismo enum.
      expect(
        doc,
        contains(
          'p_alcance: {type: string, enum: [sensibles, diario, entrenamiento, bicicleta, musica, todo]',
        ),
      );
      final ops = operaciones.where((o) => o.id == 'habBorrarMisDatos');
      expect(ops, hasLength(1));
      expect(ops.single.escribe, isTrue);
      expect(ops.single.soloLocal, isTrue);
    });

    test('(2) con Papá desconectado no hay avisos de Cuidados, de '
        'Alimentación de Papá ni del libro representado; los datos se '
        'guardan igual', () {
      // La migración: la puerta única, los destinatarios y la cancelación.
      expect(
        migracion,
        contains(
          "p_modulo = 'cuidados'\n"
          "      or p_tipo in ('compra_papa_albacea', 'reposicion_suplemento')",
        ),
      );
      expect(migracion, contains("l.tipo = 'representado'"));
      expect(
        migracion,
        contains(
          'if public.avisos_son_de_papa(p_modulo, p_tipo, p_libro_id) and not public.ali_papa_conectado(p_hogar_id) then\n'
          '    return false;',
        ),
      );
      expect(
        migracion,
        contains(
          "v_libro.tipo = 'representado' and not public.ali_papa_conectado(v_libro.hogar_id)",
        ),
      );
      expect(migracion, contains("set estado = 'cancelada'"));
      expect(
        migracion,
        contains("a.estado in ('pendiente', 'agrupada', 'pospuesta')"),
      );
      // La API: la lectura de avisos lo explica con los tres grupos de avisos.
      final avisos = _plano(_bloque(yaml, '/rest/v1/avisos'));
      expect(
        avisos,
        contains('**Papá desconectado (D32, migración `20261173`):**'),
      );
      expect(avisos, contains('hogar_conexion_papa.conectado'));
      expect(avisos, contains('(módulo `cuidados`)'));
      expect(
        avisos,
        contains('`compra_papa_albacea`, `reposicion_suplemento`'),
      );
      expect(avisos, contains('libro representado'));
      expect(avisos, contains('Los **datos se guardan igual**'));
      expect(avisos, contains("`estado = 'cancelada'`"));
      expect(avisos, contains('`pendiente`, `agrupada`, `pospuesta`'));
      expect(avisos, contains('lo cancelado no revive'));
      expect(avisos, contains('votación del plan familiar no son de Papá'));
      // Un cambio urgente se guarda aunque no se avise.
      final urgente = _plano(
        _bloque(yaml, '/rest/v1/rpc/cui_crear_cambio_urgente'),
      );
      expect(
        urgente,
        contains('el cambio **se guarda igual** pero no se genera el aviso'),
      );
      // La versión y su historia lo dicen.
      expect(
        texto,
        contains(
          '(`hogar_conexion_papa` apagada; sin fila es desconectado, D32)',
        ),
      );
      expect(texto, contains('al encenderla no revive lo cancelado'));
    });

    test('(3) via = importacion solo se exime del límite con un estado de '
        'cuenta via = pdf de esa tarjeta y ese corte; si no, FN001', () {
      expect(
        migracion,
        contains(
          "where e.hogar_id = p_hogar and e.via = 'pdf' and e.fecha_corte = p_fecha\n"
          "       and d.clase = 'tarjeta' and d.cuenta_pasivo_id = p_tarjeta)",
        ),
      );
      expect(
        migracion,
        contains(
          "if new.via = 'importacion'\n"
          '     and public.fin_gasto_importado_vinculado(new.hogar_id, new.cuenta_origen_id, new.fecha) then',
        ),
      );
      final mov = _plano(_bloque(yaml, '/rest/v1/fin_movimientos'));
      expect(
        mov,
        contains(
          "`via = 'importacion'` solo se exime de revisarse contra lo disponible de la tarjeta",
        ),
      );
      expect(
        mov,
        contains("estado de cuenta con `via = 'pdf'` de **esa** tarjeta"),
      );
      expect(mov, contains('`fecha_corte` igual a la `fecha` del movimiento'));
      expect(mov, contains('`FN001` (`limite_tarjeta_excedido`, sin cifras)'));
      expect(mov, contains('No hay error nuevo'));
      expect(mov, contains('los movimientos ya guardados no se tocan'));
      // El esquema del movimiento y el del estado de cuenta lo dicen y la vía
      // pdf existe en el estado de cuenta (20261160).
      expect(
        texto,
        contains(
          "`importacion` solo exime a un gasto del límite de su tarjeta si existe un estado de cuenta `via = 'pdf'`",
        ),
      );
      expect(texto, contains('enum: [manual, pdf]'));
      expect(
        texto,
        isNot(contains('`via` solo vale `manual` (no hay estimador)')),
      );
      final estado = _plano(_bloque(yaml, '/rest/v1/fin_estados_cuenta'));
      expect(estado, contains('`via` es `manual` (captura a mano) o `pdf`'));
      expect(estado, contains('vínculo real'));
      // Sin vínculo se contesta como cualquier compra que no cabe: FN001 está
      // en la respuesta común de reglas de Finanzas.
      expect(
        texto,
        contains(
          'también el marcado `via = \'importacion\'` sin su estado de cuenta `pdf`',
        ),
      );
    });

    test('(4) fin_msi: via, pagadas_al_crear y monto_total_centavos son '
        'inmutables (42501); ligar a otra tarjeta o reactivar da FN001', () {
      expect(
        migracion,
        contains(
          'create trigger fin_d_limite_tarjeta_act before update on public.fin_msi',
        ),
      );
      expect(
        migracion,
        contains(
          'if new.via is distinct from old.via\n'
          '     or new.pagadas_al_crear is distinct from old.pagadas_al_crear\n'
          '     or new.monto_total_centavos is distinct from old.monto_total_centavos then',
        ),
      );
      expect(migracion, contains("errcode = '42501'"));
      expect(
        migracion,
        contains(
          'if not (new.tarjeta_deuda_id is distinct from old.tarjeta_deuda_id or (new.activo and not old.activo)) then',
        ),
      );
      expect(migracion, contains("errcode = 'FN001'"));
      final patch = _plano(_bloque(yaml, '/rest/v1/fin_msi'));
      expect(
        patch,
        contains(
          '`via`, `pagadas_al_crear` y `monto_total_centavos` son **inmutables**',
        ),
      );
      expect(patch, contains('403 (`42501`'));
      expect(patch, contains('se da de baja y se registra de nuevo'));
      expect(
        patch,
        contains(
          '**Ligar** la compra a una tarjeta distinta (`tarjeta_deuda_id`) o **reactivarla**',
        ),
      );
      expect(patch, contains('se revisa como un MSI nuevo'));
      expect(patch, contains('`FN001` (`limite_tarjeta_excedido`, sin cifras'));
      expect(
        patch,
        contains('sin tarjeta ligada, tarjeta sin límite, MSI inactivo'),
      );
      expect(patch, contains('recibe 0 filas'));
      expect(
        texto,
        contains('Inmutable después de crear (42501, migración `20261173`)'),
      );
      // La respuesta común de reglas de Finanzas, que usa el PATCH, conoce FN001.
      expect(
        texto,
        contains(
          'Un gasto con una tarjeta que supera lo disponible responde `FN001`',
        ),
      );
    });
  });
  group('Fase 8: Alimentación · el libro de la casa (ali_fijar_libro_casa y '
      'ali_libro_casa_unico, 20261174)', () {
    final migracion = File(
      '${raiz.path}/supabase/migrations/'
      '20261174000000_alimentacion_fijar_libro_casa.sql',
    ).readAsStringSync();
    final anterior = File(
      '${raiz.path}/supabase/migrations/'
      '20261172000000_alimentacion_registrar_lote_simple.sql',
    ).readAsStringSync();
    const rutaFijar = '/rest/v1/rpc/ali_fijar_libro_casa';
    const rutaUnico = '/rest/v1/rpc/ali_libro_casa_unico';
    const duenoYPareja = {Rol.dueno, Rol.coadministrador};

    /// Cuerpo de [fn] en la migración: de su `create function` a su
    /// `comment on function`.
    String cuerpo(String fn) {
      final i = migracion.indexOf('create function public.$fn(');
      final j = migracion.indexOf('comment on function public.$fn(', i);
      if (i < 0 || j <= i) {
        throw StateError('no encontré $fn en la migración');
      }
      return migracion.substring(i, j);
    }

    final fijar = cuerpo('ali_fijar_libro_casa');
    final unico = cuerpo('ali_libro_casa_unico');

    test('la migración no concede nada nuevo a service_role ni a anon: todo '
        'se revoca y solo authenticated ejecuta', () {
      // Dos concesiones en total: la de las dos funciones nuevas y la de
      // ali_registrar_lote_simple (que se vuelve a conceder igual que antes).
      expect(RegExp('grant execute').allMatches(migracion), hasLength(2));
      expect(
        migracion,
        contains(
          'revoke all on function public.ali_fijar_libro_casa(uuid, uuid), public.ali_libro_casa_unico(uuid) from public, anon, authenticated, service_role;',
        ),
      );
      expect(
        migracion,
        contains(
          'grant execute on function public.ali_fijar_libro_casa(uuid, uuid), public.ali_libro_casa_unico(uuid) to authenticated;',
        ),
      );
      expect(
        migracion,
        contains(
          'revoke all on function public.ali_registrar_lote_simple(uuid, uuid, uuid, uuid[], text, date, bigint) from public, anon, authenticated, service_role;',
        ),
      );
      expect(
        migracion,
        contains(
          'grant execute on function public.ali_registrar_lote_simple(uuid, uuid, uuid, uuid[], text, date, bigint) to authenticated;',
        ),
      );
      // Ninguna concesión menciona a anon, service_role ni public, y no hay
      // concesiones sobre tablas.
      for (final g in RegExp(
        r'^grant [^;]*;',
        multiLine: true,
        caseSensitive: false,
      ).allMatches(migracion)) {
        final t = g.group(0)!;
        // A quién se concede: lo que sigue al último « to ».
        final aQuien = t.substring(t.lastIndexOf(' to ') + 4);
        expect(aQuien, 'authenticated;', reason: t);
        expect(t, startsWith('grant execute on function'), reason: t);
      }
      // Las dos nuevas son SECURITY DEFINER con search_path vacío; no hay
      // políticas ni tablas nuevas (la escritura directa de ali_ajustes no se
      // amplía).
      for (final c in [fijar, unico]) {
        expect(c, contains('security definer'));
        expect(c, contains("set search_path = ''"));
      }
      expect(migracion, isNot(contains('create policy')));
      expect(migracion, isNot(contains('alter policy')));
      expect(migracion, isNot(contains('create table')));
      expect(migracion, isNot(contains('insert into public.bitacora')));
      // Lo documentado lo dice.
      final plano = _plano(yaml);
      expect(plano, contains('concedidas solo a `authenticated`'));
      final fj = _plano(_bloque(yaml, rutaFijar));
      expect(fj, contains('**solo a `authenticated`**'));
      expect(fj, contains('ni a `anon` ni a `service_role` ni a `PUBLIC`'));
      expect(fj, contains('**sigue siendo solo del dueño**'));
    });

    test('las dos operaciones están documentadas: POST, solo local, de dueño '
        'y pareja; fijar escribe y el auxiliar solo lee', () {
      final fj = operaciones.where((o) => o.ruta == rutaFijar).toList();
      expect(fj, hasLength(1));
      expect(fj.single.id, 'aliFijarLibroCasa');
      expect(fj.single.metodo, MetodoHttp.post);
      expect(fj.single.roles, duenoYPareja);
      expect(fj.single.escribe, isTrue);
      expect(_rpcDeLectura, isNot(contains('aliFijarLibroCasa')));
      expect(fj.single.soloLocal, isTrue);
      expect(fj.single.fase, 8);
      expect(fj.single.resumen, isNotEmpty);
      final un = operaciones.where((o) => o.ruta == rutaUnico).toList();
      expect(un, hasLength(1));
      expect(un.single.id, 'aliLibroCasaUnico');
      expect(un.single.metodo, MetodoHttp.post);
      expect(un.single.roles, duenoYPareja);
      expect(un.single.escribe, isFalse);
      expect(_rpcDeLectura, contains('aliLibroCasaUnico'));
      expect(un.single.soloLocal, isTrue);
      expect(un.single.fase, 8);
      expect(
        gruposOperaciones
            .singleWhere((g) => g.nombre == 'Base de datos')
            .operaciones
            .map((x) => x.id),
        containsAll(['aliFijarLibroCasa', 'aliLibroCasaUnico']),
      );
      // Los ids son únicos y no chocan con las vecinas.
      final ids = operaciones.map((o) => o.id).toList();
      expect(ids.toSet(), hasLength(ids.length));
      // La etiqueta del grupo las menciona.
      final etiqueta = _plano(yaml);
      expect(etiqueta, contains('`ali_fijar_libro_casa` (`20261174`'));
      // Las once de monto y lista simple siguen siendo once.
      expect(
        operaciones.where(
          (x) =>
              x.ruta.startsWith('/rest/v1/rpc/ali_') &&
              (x.ruta.endsWith('_simple') || x.ruta.endsWith('_monto_semanal')),
        ),
        hasLength(11),
      );
    });

    test('los parámetros y el resultado documentados son los de la '
        'migración', () {
      expect(
        migracion,
        contains(
          'create function public.ali_fijar_libro_casa(p_hogar_id uuid, p_libro_id uuid)',
        ),
      );
      expect(
        migracion,
        contains(
          'create function public.ali_libro_casa_unico(p_hogar_id uuid)',
        ),
      );
      final fj = _plano(_bloque(yaml, rutaFijar));
      for (final p in ['p_hogar_id', 'p_libro_id']) {
        expect(fj, contains('$p:'), reason: p);
      }
      expect(fj, contains('required: [p_hogar_id, p_libro_id]'));
      expect(fj, contains('b0000000-0000-4000-8000-000000000001'));
      expect(fj, contains('AliFijarLibroCasaResultado'));
      expect(
        fijar,
        contains(
          "jsonb_build_object('libro_casa_id', p_libro_id, 'ya_estaba', true)",
        ),
      );
      expect(
        fijar,
        contains(
          "jsonb_build_object('libro_casa_id', p_libro_id, 'ya_estaba', false)",
        ),
      );
      final esquema = _plano(yaml);
      expect(esquema, contains('required: [libro_casa_id, ya_estaba]'));
      expect(esquema, contains('libro_casa_id: {type: string, format: uuid'));
      expect(esquema, contains('ya_estaba: {type: boolean'));
      expect(
        fj,
        contains(
          '{"libro_casa_id": "f1000000-0000-4000-8000-000000000001", "ya_estaba": false}',
        ),
      );
      final un = _plano(_bloque(yaml, rutaUnico));
      expect(un, contains('required: [p_hogar_id]'));
      expect(un, contains("'#/components/schemas/UuidONulo'"));
      expect(un, contains('value: null'));
      // Idempotente y puede cambiar el libro (decisión del dueño).
      expect(fj, contains('**Idempotente y puede cambiar el libro:**'));
      expect(fj, contains('decisión del dueño'));
      expect(fj, contains('`ya_estaba: true`'));
      expect(fijar, contains('pg_advisory_xact_lock'));
      expect(fijar, contains('on conflict (hogar_id) do update'));
      // No se puede quitar el libro por aquí ni se acepta nulo.
      expect(fj, contains('**no nulo**'));
      expect(fijar, contains('if p_libro_id is null then'));
    });

    test('quién puede y los errores documentados son los que la función '
        'levanta', () {
      expect(
        {
          for (final m in RegExp(r"errcode = '(\w+)'").allMatches(fijar))
            m.group(1)!,
        },
        {'42501', '22023'},
      );
      // dueño y pareja de hoy, nada más; un hogar nulo también da 42501.
      expect(fijar, contains('if public.persona_actual() is null then'));
      expect(
        fijar,
        contains(
          "p_hogar_id is null or coalesce(public.ali_cuenta_de(p_hogar_id), '') not in ('dueno', 'pareja')",
        ),
      );
      // El libro: compartido, activo y del mismo hogar.
      expect(
        fijar,
        contains(
          "l.id = p_libro_id and l.hogar_id = p_hogar_id and l.tipo = 'compartido' and l.activo",
        ),
      );
      final fj = _plano(_bloque(yaml, rutaFijar));
      for (final frase in [
        'Tu cuenta no elige el libro de las compras de la casa.',
        'Indica el libro compartido de la casa.',
        'El libro de la casa debe ser un libro compartido activo del hogar.',
      ]) {
        expect(migracion, contains(frase), reason: frase);
        expect(fj, contains(frase), reason: frase);
      }
      for (final c in ['42501', '22023']) {
        expect(fj, contains(c), reason: c);
      }
      for (final r in ['200', '400', '401', '403']) {
        expect(fj, contains("'$r':"), reason: r);
      }
      expect(
        fj,
        contains("'400': \$ref: '#/components/responses/ReglaFijarLibroCasa'"),
      );
      expect(
        RegExp('\\n    ReglaFijarLibroCasa:').allMatches(yaml),
        hasLength(1),
      );
      for (final quien in [
        'el familiar (con Papá conectado o no)',
        'Casa (la tablet)',
        'la cuidadora',
        'la cuenta maestra',
        'otro hogar',
        'quien ya no es del hogar',
        'quien no tiene hogar',
        '`anon`',
        '`service_role`',
        'una sesión sin persona',
        'un hogar nulo',
      ]) {
        expect(fj, contains(quien), reason: quien);
      }
      // No documenta lo que la función no levanta.
      for (final c in ['23505', 'P0002', '54000']) {
        expect(
          fj.contains(RegExp('(?<![0-9A-Za-z])$c(?![0-9A-Za-z])')),
          isFalse,
          reason: 'documenta $c y la función no lo levanta',
        );
      }
      for (final r in ['409', '500']) {
        expect(fj, isNot(contains("'$r':")), reason: r);
      }
    });

    test('el auxiliar devuelve nulo (no error) a quien no es dueño ni '
        'pareja, y cuenta todos los libros del hogar', () {
      expect(unico, contains('returns uuid'));
      expect(unico, isNot(contains('raise exception')));
      expect(unico, contains("in ('dueno', 'pareja')"));
      expect(
        unico,
        contains('case when count(*) = 1 then (array_agg(l.id))[1] end'),
      );
      expect(
        unico,
        contains(
          "l.hogar_id = p_hogar_id and l.tipo = 'compartido' and l.activo",
        ),
      );
      final un = _plano(_bloque(yaml, rutaUnico));
      expect(un, contains('**Auxiliar:**'));
      expect(un, contains('el cliente normalmente no la necesita'));
      expect(un, contains('o **nulo** si hay cero o varios'));
      expect(un, contains('Cuenta **todos** los del hogar'));
      expect(un, contains('no les da error: devuelve nulo'));
      // Solo 200 y 401: no tiene 400, 403, 409 ni 500.
      for (final r in ['200', '401']) {
        expect(un, contains("'$r':"), reason: r);
      }
      for (final r in ['400', '403', '409', '500']) {
        expect(un, isNot(contains("'$r':")), reason: r);
      }
    });

    test('ali_registrar_lote_simple conserva su firma; guarda el único libro '
        'compartido y AL007 cambió de significado', () {
      // Los parámetros (nombre y tipo, con su valor por omisión) de la
      // función en [sql]: lo que hay entre el paréntesis y `returns`.
      String firma(String sql) {
        final m = RegExp(
          r'create (?:or replace )?function public\.ali_registrar_lote_simple\((.*?)\)\s*returns jsonb',
          dotAll: true,
        ).firstMatch(sql);
        expect(m, isNotNull, reason: 'no encontré la firma');
        return _plano(m!.group(1)!);
      }

      final previa = firma(anterior);
      expect(previa, contains('p_monto_esperado'));
      expect(firma(migracion), previa);
      // Sigue SECURITY INVOKER (por omisión: no se declara definer).
      final reg = migracion.substring(
        migracion.indexOf(
          'create or replace function public.ali_registrar_lote_simple(',
        ),
        migracion.indexOf(
          'comment on function public.ali_registrar_lote_simple(',
        ),
      );
      expect(reg.toLowerCase(), isNot(contains('security definer')));
      expect(
        reg,
        contains('v_libro := public.ali_libro_casa_unico(p_hogar_id);'),
      );
      expect(
        reg,
        contains('perform public.ali_fijar_libro_casa(p_hogar_id, v_libro);'),
      );
      expect(
        reg,
        contains("errcode = 'AL007', message = 'lote_libro_casa_sin_elegir'"),
      );
      // Después de resolver el libro se sigue comprobando que escriba en él.
      expect(
        reg.indexOf("public.fin_puede(v_libro, 'escribir')"),
        greaterThan(reg.indexOf('public.ali_libro_casa_unico(p_hogar_id)')),
      );
      final doc = _plano(
        _bloque(yaml, '/rest/v1/rpc/ali_registrar_lote_simple'),
      );
      expect(
        doc,
        contains(
          '**El libro de la casa (cambio de comportamiento de `20261174`, misma firma):**',
        ),
      );
      expect(doc, contains('**único libro compartido activo del hogar**'));
      expect(doc, contains('lo **guarda** llamando a `aliFijarLibroCasa`'));
      expect(doc, contains('también se deshace el guardado'));
      expect(doc, contains('**cero o varios**'));
      expect(
        doc,
        contains('una pareja que no es miembro de él recibe 42501, no `AL007`'),
      );
      expect(doc, contains('con el **mismo** `p_movimiento_id`'));
      // El texto viejo de AL007 ya no está y el nuevo sí.
      expect(doc, isNot(contains('El dueño no ha elegido')));
      expect(
        doc,
        contains(
          '`AL007` | `lote_libro_casa_sin_elegir` | No hay libro de la casa guardado y no hay un único libro compartido activo en el hogar (cero o varios).',
        ),
      );
      // La respuesta común de reglas de la compra sigue conociendo AL007.
      expect(_plano(yaml), contains('`lote_libro_casa_sin_elegir`'));
      // Las vecinas remiten a la función nueva en vez de al dueño solo.
      final vincular = _plano(
        _bloque(yaml, '/rest/v1/rpc/ali_vincular_lote_simple'),
      );
      expect(vincular, contains('`aliFijarLibroCasa`'));
      expect(vincular, isNot(contains('el dueño aún no elige el libro')));
    });
  });
}
