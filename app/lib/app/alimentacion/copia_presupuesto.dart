/// Copia local del presupuesto de comida simple, para ver la lista y seguir
/// agregando **sin señal** (D7).
///
/// - Vive en el almacén seguro bajo `alimentacion.copia.<persona>`
///   ([claveCopiaLocal]): la limpieza de plataforma la borra al **salir**, al
///   detectar una **baja** y al **quitar a la persona de la tablet** (M5; D5).
/// - Guarda lo que el servidor devolvió la última vez con señal: renglones y
///   montos de la lista del hogar, nombres, y el último resumen y estado de cada
///   semana vista. Es dinero: **nunca** sale del equipo, no entra a registros de
///   depuración, a la voz ni a la IA (D3, D6).
/// - Lo que aún no sube no está aquí: está en la cola sin conexión y se pone
///   encima al leer.
/// - Un fallo al leer o escribir **nunca** impide trabajar: sin copia, la
///   lectura sin señal avisa que necesita conexión.
library;

import 'dart:convert';

import '../../nucleo/contratos/roles.dart' show Modulo;
import '../../nucleo/seguridad/almacen_seguro.dart';
import '../../nucleo/seguridad/limpieza_local.dart' show claveCopiaLocal;

/// Lo que se recuerda de la última lectura del servidor.
class DatosCopiaPresupuesto {
  DatosCopiaPresupuesto({
    this.items = const [],
    this.montos = const [],
    this.nombres = const {},
    Map<String, Map<String, Object?>>? resumenes,
    Map<String, String>? estados,
  }) : resumenes = resumenes ?? {},
       estados = estados ?? {};

  /// Filas de `ali_lista_simple` tal como las devolvió el servidor.
  List<Map<String, Object?>> items;

  /// Filas de `ali_presupuesto_semanal` que la persona puede leer: las del
  /// hogar y, si es dueño o pareja, las suyas; la cuenta maestra lee también
  /// las de otras personas (cada fila trae su `persona_id` y su umbral).
  List<Map<String, Object?>> montos;

  /// Personas del hogar por id (solo para «Agregó Ana»).
  Map<String, String> nombres;

  /// Último resumen con cifras por semana: `aaaa-mm-dd` para el hogar y
  /// `aaaa-mm-dd@<persona>` para el monto de una persona.
  final Map<String, Map<String, Object?>> resumenes;

  /// Último indicador por semana (misma clave que [resumenes]).
  final Map<String, String> estados;
}

class CopiaLocalPresupuesto {
  CopiaLocalPresupuesto(
    this._almacen, {
    required String personaId,
    required this.hogarId,
    DateTime Function()? ahora,
  }) : _clave = claveCopiaLocal(Modulo.alimentacion, personaId),
       _ahora = ahora ?? DateTime.now;

  final AlmacenSeguro _almacen;
  final String _clave;
  final String hogarId;
  final DateTime Function() _ahora;

  /// Cuántas semanas de resumen se recuerdan.
  static const semanasRecordadas = 8;

  /// Renglones más viejos que esto (por cuándo se agregó o compró) no se copian.
  static const diasRecordados = 120;
  static const topeDeRenglones = 800;

  DatosCopiaPresupuesto? _datos;

  /// Borra la copia de [personaId] de [almacen]. Nunca lanza.
  static Future<void> borrarDe(AlmacenSeguro almacen, String personaId) async {
    try {
      await almacen.borrar(claveCopiaLocal(Modulo.alimentacion, personaId));
    } catch (_) {
      // La siguiente lectura con señal la reescribe.
    }
  }

  /// La copia (vacía si no hay o no se entiende).
  Future<DatosCopiaPresupuesto> leer() async {
    final en = _datos;
    if (en != null) return en;
    var datos = DatosCopiaPresupuesto();
    try {
      final texto = await _almacen.leer(_clave);
      if (texto != null) {
        final m = (jsonDecode(texto) as Map).cast<String, Object?>();
        if (m['v'] == 1 && m['hogar'] == hogarId) {
          datos = DatosCopiaPresupuesto(
            items: _filas(m['items']),
            montos: _filas(m['montos']),
            nombres: {
              for (final e in ((m['nombres'] as Map?) ?? const {}).entries)
                '${e.key}': '${e.value}',
            },
            resumenes: {
              for (final e in ((m['resumenes'] as Map?) ?? const {}).entries)
                '${e.key}': (e.value as Map).cast<String, Object?>(),
            },
            estados: {
              for (final e in ((m['estados'] as Map?) ?? const {}).entries)
                '${e.key}': '${e.value}',
            },
          );
        }
      }
    } catch (_) {
      datos = DatosCopiaPresupuesto();
    }
    return _datos = datos;
  }

  static List<Map<String, Object?>> _filas(Object? crudo) => [
    if (crudo is List)
      for (final f in crudo)
        if (f is Map) f.cast<String, Object?>(),
  ];

  /// Guarda [datos] (recortados). Un fallo no se avisa: no se pierde nada.
  Future<void> guardar(DatosCopiaPresupuesto datos) async {
    _datos = datos;
    try {
      final limite = _ahora().toUtc().subtract(
        const Duration(days: diasRecordados),
      );
      bool reciente(Map<String, Object?> f) {
        final t = DateTime.tryParse(
          '${f['comprado_en'] ?? f['agregado_en'] ?? ''}',
        );
        return t == null || t.isAfter(limite);
      }

      final items = [
        for (final f in datos.items)
          if (reciente(f)) f,
      ];
      final recortados = items.length > topeDeRenglones
          ? items.sublist(items.length - topeDeRenglones)
          : items;
      // Las últimas semanas de CADA ámbito (el hogar y cada persona), para que
      // ver el monto propio no empuje fuera el resumen del hogar.
      List<MapEntry<String, T>> ultimas<T>(Map<String, T> m) {
        final porAmbito = <String, List<MapEntry<String, T>>>{};
        for (final e in m.entries) {
          final i = e.key.indexOf('@');
          porAmbito.putIfAbsent(i < 0 ? '' : e.key.substring(i), () => []).add(e);
        }
        return [
          for (final lista in porAmbito.values)
            ...(lista..sort((a, b) => a.key.compareTo(b.key)))
                .reversed
                .take(semanasRecordadas),
        ];
      }
      await _almacen.escribir(
        _clave,
        jsonEncode({
          'v': 1,
          'hogar': hogarId,
          'items': recortados,
          'montos': datos.montos,
          'nombres': datos.nombres,
          'resumenes': {for (final e in ultimas(datos.resumenes)) e.key: e.value},
          'estados': {for (final e in ultimas(datos.estados)) e.key: e.value},
        }),
      );
    } catch (_) {
      // Sin copia solo se pierde poder abrir sin señal; la cola no se toca.
    }
  }
}
