/// Repositorio del presupuesto de comida simple con el servidor (Fase 8, D35 y
/// D36). Implementa la misma interfaz que la versión en memoria
/// ([RepositorioPresupuestoSimple]) con las funciones y tablas de las
/// migraciones `20261168` a `20261170`.
///
/// Vive en `app/` y no en el módulo porque la guardia D3 de Alimentación
/// prohíbe que el módulo importe red o sesión: el módulo solo conoce la
/// interfaz. Lo conecta `repositorioPresupuestoDelServidorProvider`.
///
/// - **Leer** (necesita señal; sin ella, la última copia):
///   `ali_lista_simple` y `ali_presupuesto_semanal` (la RLS filtra: el familiar
///   no lee montos; dueño y pareja leen el del hogar y el propio; la maestra, los
///   de todas las personas), `ali_resumen_presupuesto_simple(p_hogar_id,
///   p_semana, p_persona_id)` con cifras y `ali_estado_presupuesto_simple(...)`
///   solo con el indicador. `p_persona_id` solo se manda al mirar el monto de una
///   persona. Encima se pone lo que **aún no sube** de la cola de esta persona,
///   así lo agregado sin señal se ve y cuenta enseguida.
/// - **Escribir:** todo por la **cola sin conexión** ([TipoColaPresupuesto]),
///   con ids generados en el teléfono: agregar, editar, borrar, marcar,
///   regresar, fijar y quitar el monto y ligar el lote. Ninguna tabla se escribe
///   directo. Se intenta subir enseguida; sin señal queda guardado y sube solo.
///   Un rechazo permanente del servidor pasa a «Por revisar» con lo escrito.
/// - **Cerrar la compra** (sección 4, opción B): UN solo registro de la cola de
///   Alimentación ([TipoColaPresupuesto.registrarLote]) cuya carga es el cuerpo
///   de `ali_registrar_lote_simple` (migración `20261172`): el servidor inserta el
///   gasto en el libro de la casa y liga el lote en una transacción. El id del
///   movimiento lo genera el teléfono (idempotente) y se manda SIEMPRE el total
///   que la persona confirmó. Ya no se escribe en la cola de Finanzas.
///   `ali_vincular_lote_simple` ([vincularLote]) queda solo como reparación de un
///   gasto que ya existe.
/// - **D3 y D6:** ningún precio ni monto sale de aquí hacia la voz, la IA ni los
///   registros de depuración; los errores del servidor se traducen y su texto
///   nunca se muestra.
library;

import 'dart:async';
import 'dart:convert';

import 'package:alimentacion_dominio/alimentacion_dominio.dart' as dom;
import 'package:uuid/uuid.dart';

import '../../modulos/alimentacion/datos/libro_casa.dart';
import '../../modulos/alimentacion/datos/modelos.dart' show CuentaPago;
import '../../modulos/alimentacion/datos/presupuesto_simple.dart';
import '../../modulos/finanzas/datos/fuente_tablas.dart';
import '../../modulos/finanzas/datos/repositorio.dart' show ErrorFinanzas;
import '../../nucleo/base_local/base_local.dart'
    show EstadoPendiente, RegistroPendiente;
import '../../nucleo/cola/cola_sin_conexion.dart';
import '../../nucleo/cola/contrato_alimentacion.dart';
import '../../nucleo/cola/enviador_supabase.dart' show clasificarErrorPostgrest;
import 'copia_presupuesto.dart';
import 'repositorio_libro_casa_servidor.dart';

const _mensajeSinConexion =
    'Sin conexión: esto necesita señal. Inténtalo de nuevo cuando vuelva.';
const _mensajeSinCopia =
    'Sin conexión y todavía no hay una copia de la lista en este equipo. '
    'Ábrela una vez con señal.';

String _fechaSql(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// «2026-12-07» como día (UTC, solo fecha), como lo usa el dominio.
DateTime _soloFecha(Object? v) {
  final p = DateTime.parse('$v');
  return DateTime.utc(p.year, p.month, p.day);
}

DateTime _hora(Object? v) => DateTime.parse('$v').toLocal();

String _horaSql(DateTime t) => t.toUtc().toIso8601String();

int? _entero(Object? v) => v is num ? v.toInt() : null;

class RepositorioPresupuestoSimpleServidor
    implements RepositorioPresupuestoSimple {
  RepositorioPresupuestoSimpleServidor({
    required this.fuente,
    required this.cola,
    required this.copia,
    required this.hogarId,
    required this.personaId,
    this.nombre = '',
    DateTime Function()? ahora,
    String Function()? nuevoId,
    this.esperaSubida = const Duration(milliseconds: 1500),
  }) : _ahora = ahora ?? DateTime.now,
       _nuevoId = nuevoId ?? (() => const Uuid().v4());

  final FuenteTablas fuente;
  final ColaSinConexion cola;
  final CopiaLocalPresupuesto copia;
  final String hogarId;
  final String personaId;

  /// Nombre de quien usa la app (para «Agregó …» de lo suyo sin señal).
  final String nombre;
  final Duration esperaSubida;
  final DateTime Function() _ahora;
  final String Function() _nuevoId;

  /// El libro de la casa (`ali_ajustes` + `fin_libros`): el mismo servicio lo
  /// usa Ajustes de Finanzas para cambiarlo.
  @override
  late final RepositorioLibroCasa libros = RepositorioLibroCasaServidor(
    fuente: fuente,
    hogarId: hogarId,
  );

  @override
  bool get disponible => true;

  /// Clave de la copia: `aaaa-mm-dd` del hogar, `aaaa-mm-dd@<persona>` de una
  /// persona.
  static String _claveCopia(String fecha, String? persona) =>
      persona == null ? fecha : '$fecha@$persona';

  // ---------------------------------------------------------------- Lecturas

  /// ¿Es una falla pasajera (sin señal, servidor ocupado)?
  static bool _sinConexion(ErrorFinanzas e) =>
      e.sinConexion ||
      (e.codigoServidor != null &&
          e.codigoServidor != '23503' &&
          clasificarErrorPostgrest(e.codigoServidor) ==
              ResultadoEnvio.reintentar);

  /// El error de una lectura como el texto que ve la persona (nunca el del
  /// servidor).
  static dom.ErrorPresupuestoSimple _errorDeLectura(ErrorFinanzas e) {
    if (_sinConexion(e)) {
      return const dom.ErrorPresupuestoSimple(_mensajeSinConexion);
    }
    return dom.ErrorPresupuestoSimple(
      e.codigoServidor == '42501'
          ? 'Tu cuenta no ve esto del presupuesto de comida.'
          : 'No se pudo leer el presupuesto de comida. Inténtalo de nuevo.',
    );
  }

  /// Lo que el servidor devolvió de las dos tablas, o la copia sin señal.
  Future<({List<Map<String, Object?>> items, List<Map<String, Object?>> montos})>
  _tablas() async {
    try {
      final items = [
        for (final f in await fuente.leer(TablasPresupuesto.lista))
          Map<String, Object?>.of(f),
      ];
      final montos = [
        // Del hogar y, según la cuenta, de personas (la RLS decide cuáles).
        for (final f in await fuente.leer(TablasPresupuesto.montos))
          Map<String, Object?>.of(f),
      ];
      final datos = await copia.leer();
      datos
        ..items = items
        ..montos = montos;
      await copia.guardar(datos);
      return (items: items, montos: montos);
    } on ErrorFinanzas catch (e) {
      if (!_sinConexion(e)) throw _errorDeLectura(e);
      final datos = await copia.leer();
      if (datos.items.isEmpty && datos.montos.isEmpty) {
        // Sin copia: solo se ve lo que aún no sube.
        if (await _pendientes().then((p) => p.isEmpty)) {
          throw const dom.ErrorPresupuestoSimple(_mensajeSinCopia);
        }
      }
      return (items: datos.items, montos: datos.montos);
    }
  }

  dom.ItemLista? _itemDeFila(Map<String, Object?> f) {
    try {
      return dom.ItemLista(
        id: '${f['id']}',
        nombre: '${f['nombre']}',
        cantidadMilesimas: _entero(f['cantidad_milesimas']) ?? 0,
        precioUnitarioCentavos: _entero(f['precio_unitario_centavos']),
        semana: _soloFecha(f['semana']),
        agregadoPorId: '${f['agregado_por']}',
        agregadoEn: _hora(f['agregado_en']),
        comprado: f['comprado'] == true,
        compradoEn: f['comprado_en'] == null ? null : _hora(f['comprado_en']),
        compradoPorId: f['comprado_por'] == null
            ? null
            : '${f['comprado_por']}',
        movimientoId: f['movimiento_id'] == null
            ? null
            : '${f['movimiento_id']}',
        // Nulos en lo anterior a la migración `20261175`. Una tienda o unidad
        // que no se entiende se ignora: no tira el renglón.
        comercio: _tienda(f['comercio']),
        unidad: _unidad(f['unidad']),
      );
    } catch (_) {
      // Una fila que no se entiende no deja en blanco toda la lista.
      return null;
    }
  }

  /// La tienda de una fila o de una carga de la cola (los cuerpos anteriores a
  /// la `20261175` no la traen): `null` si falta o no vale.
  static String? _tienda(Object? v) {
    if (v is! String) return null;
    try {
      return dom.validarComercio(v);
    } on dom.ErrorPresupuestoSimple {
      return null;
    }
  }

  static dom.UnidadCompra? _unidad(Object? v) =>
      v is String ? dom.UnidadCompra.deCodigo(v) : null;

  dom.MontoSemanal? _montoDeFila(Map<String, Object?> f) {
    try {
      return dom.MontoSemanal(
        semana: _soloFecha(f['semana']),
        centavos: _entero(f['monto_centavos']) ?? 0,
        personaId: f['persona_id'] == null ? null : '${f['persona_id']}',
        umbralCercaPuntosBase:
            _entero(f['umbral_cerca_pb']) ?? dom.umbralCercaPorOmision,
      );
    } catch (_) {
      return null;
    }
  }

  /// Lo de esta persona que aún no sube, en el orden en que se hizo.
  Future<List<RegistroPendiente>> _pendientes() async => [
    for (final r in await cola.registros())
      if (r.estado == EstadoPendiente.pendiente &&
          TipoColaPresupuesto.todos.contains(r.tipo) &&
          r.personaId == personaId &&
          _esDeEsteHogar(r))
        r,
  ];

  bool _esDeEsteHogar(RegistroPendiente r) {
    final c = _carga(r);
    final h = c['p_hogar_id'];
    return h == null || h == hogarId;
  }

  Map<String, Object?> _carga(RegistroPendiente r) {
    try {
      return (jsonDecode(r.carga) as Map).cast<String, Object?>();
    } catch (_) {
      return const {};
    }
  }

  /// Los renglones del servidor con lo pendiente de la cola puesto encima.
  List<dom.ItemLista> _conPendientes(
    List<dom.ItemLista> base,
    List<RegistroPendiente> pendientes,
  ) {
    final porId = {for (final i in base) i.id: i};
    for (final r in pendientes) {
      final c = _carga(r);
      final id = '${c['p_id']}';
      try {
        switch (r.tipo) {
          case TipoColaPresupuesto.agregarItem:
            if (porId.containsKey(id)) break;
            porId[id] = dom.ItemLista(
              id: id,
              nombre: '${c['p_nombre']}',
              cantidadMilesimas: _entero(c['p_cantidad_milesimas']) ?? 0,
              precioUnitarioCentavos: _entero(c['p_precio_unitario_centavos']),
              semana: c['p_semana'] == null ? null : _soloFecha(c['p_semana']),
              agregadoPorId: r.personaId ?? personaId,
              agregadoEn: _hora(c['p_agregado_en'] ?? r.creadoEn.toIso8601String()),
              comercio: _tienda(c['p_comercio']),
              unidad: _unidad(c['p_unidad']),
            );
          case TipoColaPresupuesto.editarItem:
            final i = porId[id];
            if (i == null) break;
            porId[id] = i.editar(
              nombre: c['p_nombre'] as String?,
              cantidadMilesimas: _entero(c['p_cantidad_milesimas']),
              precioUnitarioCentavos: _entero(c['p_precio_unitario_centavos']),
              quitarPrecio: c['p_quitar_precio'] == true,
              comercio: _tienda(c['p_comercio']),
              unidad: _unidad(c['p_unidad']),
              quitarComercio: c['p_quitar_comercio'] == true,
              quitarUnidad: c['p_quitar_unidad'] == true,
            );
          case TipoColaPresupuesto.borrarItem:
            porId.remove(id);
          case TipoColaPresupuesto.marcarItem:
            final i = porId[id];
            if (i == null) break;
            porId[id] = i.marcarComprado(
              porId: r.personaId ?? personaId,
              en: c['p_comprado_en'] == null
                  ? r.creadoEn
                  : _hora(c['p_comprado_en']),
              precioUnitarioCentavos: _entero(c['p_precio_unitario_centavos']),
              cantidadMilesimas: _entero(c['p_cantidad_milesimas']),
              comercio: _tienda(c['p_comercio']),
              unidad: _unidad(c['p_unidad']),
              quitarComercio: c['p_quitar_comercio'] == true,
              quitarUnidad: c['p_quitar_unidad'] == true,
            );
          case TipoColaPresupuesto.regresarItem:
            final i = porId[id];
            if (i == null) break;
            porId[id] = i.regresarAPendiente();
          case TipoColaPresupuesto.vincularLote ||
              TipoColaPresupuesto.registrarLote:
            for (final x in (c['p_ids'] as List? ?? const [])) {
              final i = porId['$x'];
              if (i != null && i.comprado) {
                porId['$x'] = i.conMovimiento('${c['p_movimiento_id']}');
              }
            }
        }
      } on dom.ErrorPresupuestoSimple {
        // Ya está así en el servidor (un reenvío con respuesta perdida) o ya
        // no aplica: se queda lo del servidor.
      }
    }
    return porId.values.toList();
  }

  List<dom.MontoSemanal> _montosConPendientes(
    List<dom.MontoSemanal> base,
    List<RegistroPendiente> pendientes,
  ) {
    // Un monto es de un ámbito (el hogar o una persona) y de una semana.
    String clave(DateTime semana, String? persona) =>
        '${persona ?? ''}@${_fechaSql(semana)}';
    final porClave = {for (final m in base) clave(m.semana, m.personaId): m};
    for (final r in pendientes) {
      final c = _carga(r);
      try {
        final persona = c['p_persona_id'] == null
            ? null
            : '${c['p_persona_id']}';
        if (r.tipo == TipoColaPresupuesto.fijarMonto) {
          final semana = _soloFecha(c['p_semana']);
          // Sin umbral en la carga, el servidor hereda el del ámbito: igual aquí.
          final heredado = dom.umbralVigente(
            porClave.values.toList(),
            semana,
            personaId: persona,
          );
          final m = dom.MontoSemanal(
            semana: semana,
            centavos: _entero(c['p_monto_centavos']) ?? 0,
            personaId: persona,
            umbralCercaPuntosBase:
                _entero(c['p_umbral_cerca_pb']) ?? heredado,
          );
          porClave[clave(m.semana, persona)] = m;
        } else if (r.tipo == TipoColaPresupuesto.quitarMonto) {
          porClave.remove(clave(_soloFecha(c['p_semana']), persona));
        }
      } on dom.ErrorPresupuestoSimple {
        // Un monto que no vale no se pone encima.
      }
    }
    return porClave.values.toList();
  }

  List<dom.MontoSemanal> _montosDe(
    ({List<Map<String, Object?>> items, List<Map<String, Object?>> montos}) t,
    List<RegistroPendiente> pendientes,
  ) => _montosConPendientes([
    for (final f in t.montos) ?_montoDeFila(f),
  ], pendientes);

  List<dom.ItemLista> _itemsDe(
    ({List<Map<String, Object?>> items, List<Map<String, Object?>> montos}) t,
    List<RegistroPendiente> pendientes,
  ) => _conPendientes([for (final f in t.items) ?_itemDeFila(f)], pendientes);

  @override
  Future<List<dom.MontoSemanal>> montos({String? personaId}) async => [
    for (final m in _montosDe(await _tablas(), await _pendientes()))
      if (m.personaId == personaId) m,
  ];

  @override
  Future<Set<String>> personasConMonto() async => {
    for (final m in _montosDe(await _tablas(), await _pendientes()))
      if (m.personaId != null) m.personaId!,
  };

  @override
  Future<List<dom.ItemLista>> items() async =>
      _itemsDe(await _tablas(), await _pendientes());

  Future<dom.ItemLista> _item(String id) async {
    final item = (await items()).where((i) => i.id == id).firstOrNull;
    if (item == null) {
      throw const dom.ErrorPresupuestoSimple(
        'Ese producto ya no está en la lista.',
      );
    }
    return item;
  }

  /// `ali_resumen_presupuesto_simple(p_hogar_id, p_semana)`. El monto, lo
  /// gastado y lo que falta de la **lista** se recalculan con el dominio cuando
  /// hay algo sin subir (el servidor aún no lo cuenta); el menú por ingrediente
  /// y el umbral son siempre los del servidor.
  @override
  Future<ResumenPresupuesto> resumen(
    DateTime semana, {
    String? personaId,
  }) async {
    final lunes = dom.lunesDe(semana);
    final clave = _claveCopia(_fechaSql(lunes), personaId);
    Map<String, Object?>? json;
    try {
      final r = await fuente.rpc(funcionResumenPresupuesto, {
        'p_hogar_id': hogarId,
        'p_semana': _fechaSql(lunes),
        'p_persona_id': ?personaId,
      });
      if (r is Map) {
        json = r.cast<String, Object?>();
        final datos = await copia.leer();
        datos.resumenes[clave] = json;
        await copia.guardar(datos);
      }
    } on ErrorFinanzas catch (e) {
      if (!_sinConexion(e)) throw _errorDeLectura(e);
      json = (await copia.leer()).resumenes[clave];
    }
    final umbral = _entero(json?['umbral_cerca_pb']);
    final menu = MenuEnPresupuesto(
      gastadoCentavos: _entero(json?['menu_gastado_centavos']) ?? 0,
      porComprarCentavos: _entero(json?['menu_por_comprar_centavos']) ?? 0,
      sinPrecio: _entero(json?['menu_sin_precio']) ?? 0,
      conPrecioSupuesto: _entero(json?['menu_con_precio_supuesto']) ?? 0,
    );
    final pendientes = await _pendientes();
    final dom.ResumenSemana lista;
    if (json != null && pendientes.isEmpty) {
      lista = dom.ResumenSemana(
        semana: lunes,
        umbralCercaPuntosBase: umbral ?? dom.umbralCercaPorOmision,
        montoCentavos: _entero(json['monto_centavos']),
        gastadoCentavos: _entero(json['gastado_centavos']) ?? 0,
        porComprarCentavos: _entero(json['por_comprar_centavos']) ?? 0,
        sinPrecio: _entero(json['sin_precio']) ?? 0,
        productos: _entero(json['productos']) ?? 0,
        comprados: _entero(json['comprados']) ?? 0,
        estado: _estadoDeTexto('${json['estado']}') ??
            dom.EstadoPresupuesto.sinMonto,
      );
    } else {
      final t = await _tablas();
      lista = dom.resumenDeSemana(
        items: _itemsDe(t, pendientes),
        montos: _montosDe(t, pendientes),
        semana: lunes,
        hoy: _ahora(),
        personaId: personaId,
        // El umbral sale del monto vigente de ese ámbito (con lo pendiente de
        // la cola encima): el número guardado del servidor puede estar viejo.
      );
    }
    return ResumenPresupuesto(
      lista: lista,
      menu: menu,
      umbralCercaPuntosBase: lista.umbralCercaPuntosBase,
      personaId: personaId,
    );
  }

  static dom.EstadoPresupuesto? _estadoDeTexto(String t) => switch (t) {
    'sin_monto' => dom.EstadoPresupuesto.sinMonto,
    'dentro' => dom.EstadoPresupuesto.dentro,
    'cerca' => dom.EstadoPresupuesto.cerca,
    'pasado' => dom.EstadoPresupuesto.pasado,
    _ => null,
  };

  static String _textoDeEstado(dom.EstadoPresupuesto e) => switch (e) {
    dom.EstadoPresupuesto.sinMonto => 'sin_monto',
    dom.EstadoPresupuesto.dentro => 'dentro',
    dom.EstadoPresupuesto.cerca => 'cerca',
    dom.EstadoPresupuesto.pasado => 'pasado',
  };

  /// `ali_estado_presupuesto_simple(p_hogar_id, p_semana)`: solo el indicador.
  @override
  Future<dom.EstadoPresupuesto> estado(
    DateTime semana, {
    String? personaId,
  }) async {
    final lunes = dom.lunesDe(semana);
    final clave = _claveCopia(_fechaSql(lunes), personaId);
    try {
      final r = await fuente.rpc(funcionEstadoPresupuesto, {
        'p_hogar_id': hogarId,
        'p_semana': _fechaSql(lunes),
        'p_persona_id': ?personaId,
      });
      final e = r is String ? _estadoDeTexto(r) : null;
      if (e == null) {
        throw const dom.ErrorPresupuestoSimple(
          'El servidor respondió algo que no se entiende. Inténtalo de nuevo.',
        );
      }
      final datos = await copia.leer();
      datos.estados[clave] = _textoDeEstado(e);
      await copia.guardar(datos);
      return e;
    } on ErrorFinanzas catch (e) {
      if (!_sinConexion(e)) throw _errorDeLectura(e);
      final guardado = (await copia.leer()).estados[clave];
      final estado = guardado == null ? null : _estadoDeTexto(guardado);
      if (estado == null) {
        throw const dom.ErrorPresupuestoSimple(_mensajeSinCopia);
      }
      return estado;
    }
  }

  @override
  Future<Map<String, String>> nombresDePersonas() async {
    final m = <String, String>{if (nombre.isNotEmpty) personaId: nombre};
    final datos = await copia.leer();
    try {
      final leidos = <String, String>{};
      for (final f in await fuente.leer(
        'personas',
        columnas: 'id, nombre_visible',
      )) {
        final n = f['nombre_visible'];
        if (n is String && n.isNotEmpty) leidos['${f['id']}'] = n;
      }
      datos.nombres = leidos;
      await copia.guardar(datos);
    } catch (_) {
      // Sin permiso o sin señal: lo último que se supo, o un nombre genérico.
    }
    return {...datos.nombres, ...m};
  }

  /// Nombres de los ingredientes del menú de la semana (las compras de la casa,
  /// del dueño y de la pareja; la de Papá nunca) para avisar «ya está en el
  /// menú». Es solo un aviso: sin señal o sin permiso, ninguno.
  @override
  Future<List<String>> nombresDelMenu(DateTime semana) async {
    final lunes = dom.lunesDe(semana);
    final hoy = dom.lunesDe(_ahora());
    try {
      final ings = {
        for (final i in await fuente.leer('ali_ingredientes'))
          '${i['id']}': '${i['nombre']}',
      };
      final nombres = <String>{};
      for (final c in await fuente.leer('ali_compras')) {
        if (!const {'casa', 'dueno', 'pareja'}.contains(c['cuenta'])) continue;
        final DateTime delaSemana;
        if (c['comprado'] == true) {
          if (c['comprado_en'] == null) continue;
          delaSemana = dom.lunesDe(_hora(c['comprado_en']));
        } else {
          final base = c['para_el'] != null
              ? _soloFecha(c['para_el'])
              : _hora(c['creada_en']);
          final propia = dom.lunesDe(base);
          delaSemana = propia.isBefore(hoy) ? hoy : propia;
        }
        final n = ings['${c['ingrediente_id']}'];
        if (delaSemana == lunes && n != null && n.isNotEmpty) nombres.add(n);
      }
      return nombres.toList();
    } catch (_) {
      return const [];
    }
  }

  // --------------------------------------------------------------- Escrituras

  /// Guarda el cambio en la cola y lo intenta subir ya. Sin señal, queda
  /// guardado y sube solo; un rechazo del servidor pasa a «Por revisar».
  Future<void> _encolar(
    String tipo,
    Map<String, Object?> carga, {
    String? id,
  }) async {
    await cola.encolar(
      tipo: tipo,
      carga: carga,
      id: id ?? _nuevoId(),
      personaId: personaId,
    );
    await _subirAhora();
  }

  Future<void> _subirAhora() async {
    try {
      await cola.procesar().timeout(esperaSubida);
    } on TimeoutException {
      // Sigue en la cola: la ronda siguiente la sube.
    } catch (_) {
      // La cola reintenta sola.
    }
  }

  @override
  Future<void> fijarMonto(
    DateTime semana,
    int centavos, {
    String? personaId,
    int? umbralCercaPuntosBase,
  }) async {
    _soloPropio(personaId);
    // Valida con las reglas del dominio antes de guardar nada.
    final m = dom.MontoSemanal(
      semana: semana,
      centavos: centavos,
      personaId: personaId,
      umbralCercaPuntosBase:
          umbralCercaPuntosBase ?? dom.umbralCercaPorOmision,
    );
    await _encolar(TipoColaPresupuesto.fijarMonto, {
      'p_hogar_id': hogarId,
      'p_semana': _fechaSql(m.semana),
      'p_monto_centavos': m.centavos,
      'p_persona_id': ?personaId,
      // Sin umbral, el servidor hereda el del monto anterior de ese ámbito.
      'p_umbral_cerca_pb': ?umbralCercaPuntosBase,
    });
  }

  /// El monto de una persona solo lo fija y lo quita ella (el servidor también
  /// lo rechaza con `42501`).
  void _soloPropio(String? persona) {
    if (persona != null && persona != personaId) {
      throw const dom.ErrorPresupuestoSimple(
        'El monto de una persona solo lo cambia ella.',
      );
    }
  }

  @override
  Future<bool> quitarMonto(DateTime semana, {String? personaId}) async {
    _soloPropio(personaId);
    if (!dom.esLunes(semana)) {
      throw const dom.ErrorPresupuestoSimple('La semana empieza en lunes.');
    }
    final lunes = dom.soloDia(semana);
    if (lunes.isBefore(dom.lunesDe(_ahora()))) {
      throw const dom.ErrorPresupuestoSimple(
        'Una semana pasada no se quita: para corregirla, fija otro monto.',
      );
    }
    final habia = (await montos(
      personaId: personaId,
    )).any((m) => m.semana == lunes);
    await _encolar(TipoColaPresupuesto.quitarMonto, {
      'p_hogar_id': hogarId,
      'p_semana': _fechaSql(lunes),
      'p_persona_id': ?personaId,
    });
    return habia;
  }

  @override
  Future<dom.ItemLista> agregar({
    required String id,
    required String nombre,
    required int cantidadMilesimas,
    int? precioUnitarioCentavos,
    required DateTime semana,
    required DateTime agregadoEn,
    String? comercio,
    dom.UnidadCompra? unidad,
  }) async {
    // Valida con las reglas del dominio antes de guardar nada.
    final item = dom.ItemLista(
      id: id,
      nombre: nombre,
      cantidadMilesimas: cantidadMilesimas,
      precioUnitarioCentavos: precioUnitarioCentavos,
      semana: semana,
      agregadoPorId: personaId,
      agregadoEn: agregadoEn,
      comercio: comercio,
      unidad: unidad,
    );
    // El id del producto es también el de su registro en la cola: guardarlo dos
    // veces no lo duplica, y el servidor lo trata igual (`ya_estaba`).
    await _encolar(TipoColaPresupuesto.agregarItem, {
      'p_hogar_id': hogarId,
      'p_id': item.id,
      'p_nombre': item.nombre,
      'p_cantidad_milesimas': item.cantidadMilesimas,
      'p_precio_unitario_centavos': ?item.precioUnitarioCentavos,
      'p_semana': _fechaSql(item.semana),
      'p_agregado_en': _horaSql(item.agregadoEn),
      // Nunca texto vacío: sin valor, el campo no viaja.
      'p_comercio': ?item.comercio,
      'p_unidad': ?item.unidad?.codigo,
    }, id: item.id);
    return item;
  }

  @override
  Future<dom.ItemLista> editar(
    String id, {
    String? nombre,
    int? cantidadMilesimas,
    int? precioUnitarioCentavos,
    bool quitarPrecio = false,
    String? comercio,
    dom.UnidadCompra? unidad,
    bool quitarComercio = false,
    bool quitarUnidad = false,
  }) async {
    final nuevo = (await _item(id)).editar(
      nombre: nombre,
      cantidadMilesimas: cantidadMilesimas,
      precioUnitarioCentavos: precioUnitarioCentavos,
      quitarPrecio: quitarPrecio,
      comercio: comercio,
      unidad: unidad,
      quitarComercio: quitarComercio,
      quitarUnidad: quitarUnidad,
    );
    await _encolar(TipoColaPresupuesto.editarItem, {
      'p_id': id,
      if (nombre != null) 'p_nombre': nuevo.nombre,
      'p_cantidad_milesimas': ?cantidadMilesimas,
      if (!quitarPrecio) 'p_precio_unitario_centavos': ?precioUnitarioCentavos,
      if (quitarPrecio) 'p_quitar_precio': true,
      // Tienda y unidad: nulo conserva; para vaciar, `p_quitar_*`. Nunca ''.
      if (!quitarComercio && comercio != null) 'p_comercio': nuevo.comercio!,
      if (!quitarUnidad) 'p_unidad': ?unidad?.codigo,
      if (quitarComercio) 'p_quitar_comercio': true,
      if (quitarUnidad) 'p_quitar_unidad': true,
    });
    return nuevo;
  }

  @override
  Future<bool> borrar(String id) async {
    final item = (await items()).where((i) => i.id == id).firstOrNull;
    if (item == null) return false;
    if (item.comprado) {
      throw const dom.ErrorPresupuestoSimple(
        'Un producto comprado no se quita: regrésalo a pendiente primero.',
      );
    }
    await _encolar(TipoColaPresupuesto.borrarItem, {'p_id': id});
    return true;
  }

  @override
  Future<dom.ItemLista> marcar(
    String id, {
    int? precioUnitarioCentavos,
    int? cantidadMilesimas,
    required DateTime compradoEn,
    String? comercio,
    dom.UnidadCompra? unidad,
    bool quitarComercio = false,
    bool quitarUnidad = false,
  }) async {
    final nuevo = (await _item(id)).marcarComprado(
      porId: personaId,
      en: compradoEn,
      precioUnitarioCentavos: precioUnitarioCentavos,
      cantidadMilesimas: cantidadMilesimas,
      comercio: comercio,
      unidad: unidad,
      quitarComercio: quitarComercio,
      quitarUnidad: quitarUnidad,
    );
    await _encolar(TipoColaPresupuesto.marcarItem, {
      'p_id': id,
      'p_precio_unitario_centavos': ?precioUnitarioCentavos,
      'p_cantidad_milesimas': ?cantidadMilesimas,
      'p_comprado_en': _horaSql(compradoEn),
      // La tienda y la unidad reales del ticket. Nulo conserva lo planeado;
      // para vaciarlas, `p_quitar_*`. Nunca texto vacío.
      if (!quitarComercio && comercio != null) 'p_comercio': nuevo.comercio!,
      if (!quitarUnidad) 'p_unidad': ?unidad?.codigo,
      if (quitarComercio) 'p_quitar_comercio': true,
      if (quitarUnidad) 'p_quitar_unidad': true,
    });
    return nuevo;
  }

  @override
  Future<dom.ItemLista> regresar(String id) async {
    final nuevo = (await _item(id)).regresarAPendiente();
    await _encolar(TipoColaPresupuesto.regresarItem, {'p_id': id});
    return nuevo;
  }

  // ------------------------------------------------- Cierre de la compra (B)

  /// El libro guardado (`ali_ajustes.libro_casa_id`), o `null` si todavía no se
  /// elige (ver [libros]).
  @override
  Future<LibroCasaAlimentacion?> libroDeLaCasa() => libros.elegido();

  /// Cuentas de pago del libro [libroId] o, sin él, del libro guardado.
  @override
  Future<List<CuentaPago>> cuentasDePagoCasa({String? libroId}) async {
    final libro = libroId ?? (await libros.elegido())?.id;
    if (libro == null) return const [];
    try {
      final filas = [
        for (final c in await fuente.leer('fin_cuentas'))
          if ('${c['libro_id']}' == libro &&
              (c['estado'] ?? 'activa') == 'activa' &&
              (c['clase'] == null ||
                  c['clase'] == 'activo' ||
                  c['clase'] == 'pasivo'))
            c,
      ]..sort((a, b) => '${a['nombre']}'.compareTo('${b['nombre']}'));
      final liquidas = filas.where(
        (c) => c['tipo'] == 'efectivo' || c['tipo'] == 'banco',
      );
      final omision = liquidas.isEmpty ? null : '${liquidas.first['id']}';
      return [
        for (final c in filas)
          CuentaPago(
            id: '${c['id']}',
            nombre: '${c['nombre']}',
            porOmision: '${c['id']}' == omision,
          ),
      ];
    } on ErrorFinanzas catch (e) {
      throw _errorDeLectura(e);
    }
  }

  /// Los registros sin subir de esta persona que tocan alguno de [ids] (alta,
  /// cambio, borrado, marcar o regresar). Cerrar la compra antes de que suban
  /// haría que el servidor no vea el producto comprado (`AL003`, `AL005`).
  Future<bool> _hayCambiosSinSubir(List<String> ids) async {
    const tipos = {
      TipoColaPresupuesto.agregarItem,
      TipoColaPresupuesto.editarItem,
      TipoColaPresupuesto.borrarItem,
      TipoColaPresupuesto.marcarItem,
      TipoColaPresupuesto.regresarItem,
    };
    final propios = ids.toSet();
    return [
      for (final r in await _pendientes())
        if (tipos.contains(r.tipo) && propios.contains('${_carga(r)['p_id']}'))
          r,
    ].isNotEmpty;
  }

  /// `ali_registrar_lote_simple(p_hogar_id, p_movimiento_id, p_cuenta_origen_id,
  /// p_ids, p_nota, p_fecha, p_monto_esperado)`: cierra la compra en UNA llamada
  /// del servidor (gasto en el libro de la casa y vínculo, o nada). Va por la cola
  /// de Alimentación con el id del movimiento como id del registro: pedirlo dos
  /// veces no lo duplica y un reenvío tras una respuesta perdida devuelve
  /// `ya_estaba`. SIEMPRE lleva `p_monto_esperado`. Nunca se llama solo.
  ///
  /// Si el servidor lo rechaza ahora mismo de forma permanente, el registro queda
  /// en «Por revisar» (con lo escrito) y aquí se lanza el motivo en español. Un
  /// precio que cambió (`AL001`), un lote que cambió en medio (`AL010`) o el
  /// límite de la tarjeta (`FN001`) se reintentan solos con el mismo id; sin
  /// señal queda guardado y sube cuando vuelva (devuelve `false`).
  @override
  Future<bool> registrarLote({
    required String movimientoId,
    required String cuentaPagoId,
    required List<String> ids,
    required int montoEsperadoCentavos,
    required String nota,
    required DateTime fecha,
  }) async {
    if (await libros.elegido() == null) {
      throw const dom.ErrorPresupuestoSimple(
        'Todavía no hay un libro de la casa elegido.',
      );
    }
    if (montoEsperadoCentavos <= 0 || ids.isEmpty) {
      throw const dom.ErrorPresupuestoSimple(
        'No hay compras con precio por registrar.',
      );
    }
    final cuentas = await cuentasDePagoCasa();
    if (!cuentas.any((c) => c.id == cuentaPagoId)) {
      throw const dom.ErrorPresupuestoSimple(
        'Esa cuenta no está entre las que puedes usar para esta compra.',
      );
    }
    if (await _hayCambiosSinSubir(ids)) {
      await _subirAhora();
      if (await _hayCambiosSinSubir(ids)) {
        throw const dom.ErrorPresupuestoSimple(
          'Todavía hay cambios de estos productos sin subir al servidor. '
          'Cuando suban, cierra la compra.',
        );
      }
    }
    final previo = [
      for (final r in await cola.registros())
        if (r.id == movimientoId) r,
    ].firstOrNull;
    if (previo != null &&
        previo.estado == EstadoPendiente.rechazado &&
        previo.ultimoError == motivoLoteLibroSinElegir) {
      // `AL007` de un intento anterior: la persona ya eligió el libro
      // (`ali_fijar_libro_casa`); se reactiva el MISMO registro (mismo
      // `p_movimiento_id`, misma carga) en vez de duplicarlo.
      await cola.reintentar(movimientoId);
    }
    if (previo == null) {
      await cola.encolar(
        tipo: TipoColaPresupuesto.registrarLote,
        carga: {
          'p_hogar_id': hogarId,
          'p_movimiento_id': movimientoId,
          'p_cuenta_origen_id': cuentaPagoId,
          'p_ids': ids,
          'p_nota': nota,
          'p_fecha': _fechaSql(fecha),
          'p_monto_esperado': montoEsperadoCentavos,
        },
        id: movimientoId,
        personaId: personaId,
      );
    }
    await _subirAhora();
    for (final r in await cola.registros()) {
      if (r.id != movimientoId) continue;
      if (r.estado == EstadoPendiente.rechazado) {
        if (r.ultimoError == motivoLoteLibroSinElegir) {
          // `AL007`: la hoja de cierre deja elegir el libro y reintenta.
          throw ErrorLibroCasaPorElegir(
            movimientoId: movimientoId,
            cuentaPagoId: cuentaPagoId,
          );
        }
        throw dom.ErrorPresupuestoSimple(
          r.ultimoError ?? motivoPresupuestoNoAceptado,
        );
      }
      return r.estado == EstadoPendiente.enviado;
    }
    return false;
  }

  /// Deja de intentar un cierre rechazado con `AL007` cuando la persona, al
  /// elegir el libro, cambió la cuenta de pago (el cierre nuevo lleva otro
  /// movimiento). Solo toca un registro que sigue en «Por revisar».
  @override
  Future<void> descartarCierre(String movimientoId) =>
      cola.descartar(movimientoId);

  /// `ali_vincular_lote_simple(p_hogar_id, p_movimiento_id, p_ids)`: **solo
  /// reparación** de un gasto que ya existe en el libro de la casa (el cierre
  /// normal es [registrarLote]); va **después** del gasto (nivel 6). El registro
  /// de la cola tiene un id propio del movimiento: pedirlo dos veces no lo
  /// duplica. Si el servidor lo rechaza ahora mismo, queda en «Por revisar» y
  /// aquí se avisa con el motivo.
  @override
  Future<void> vincularLote(String movimientoId, List<String> ids) async {
    final registroId = const Uuid().v5(
      Namespace.url.value,
      'gravity:presupuesto:vincular:$hogarId:$movimientoId',
    );
    RegistroPendiente? previo;
    for (final r in await cola.registros()) {
      if (r.id == registroId) previo = r;
    }
    var id = registroId;
    if (previo == null || previo.estado == EstadoPendiente.descartado) {
      if (previo != null) id = _nuevoId();
      await cola.encolar(
        tipo: TipoColaPresupuesto.vincularLote,
        carga: {
          'p_hogar_id': hogarId,
          'p_movimiento_id': movimientoId,
          'p_ids': ids,
        },
        id: id,
        personaId: personaId,
      );
    } else if (previo.estado == EstadoPendiente.rechazado) {
      await cola.reintentar(registroId);
    }
    await _subirAhora();
    for (final r in await cola.registros()) {
      if (r.id == id &&
          r.estado == EstadoPendiente.rechazado &&
          r.ultimoError != null) {
        throw dom.ErrorPresupuestoSimple(r.ultimoError!);
      }
    }
  }
}
