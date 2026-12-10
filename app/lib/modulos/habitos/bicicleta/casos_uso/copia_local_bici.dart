/// Lo que la bicicleta recuerda **solo en este equipo** (spec 3.1, 4.2 y 4.7):
/// el cronómetro por instantes, las marcas de la lista de preparación, la
/// casilla de clima, la revisión pasada a más tarde, la hora de salida mientras
/// no hay bloque en la agenda, el número de emergencias y «Dejarlo así» del aviso
/// de piernas.
///
/// Va en la copia local de la persona (`habitos.copia.<persona>`, la que borra la
/// limpieza al salir o dar de baja), junto a lo del modo foco: **claves
/// propias** (`bici_*`), sin tocar las de los demás. **Nada de esto sube a
/// ninguna parte** y nada es ubicación: son horas, ids de puntos de la lista y
/// una casilla.
library;

import 'dart:convert';

import 'package:habitos_dominio/habitos_dominio.dart' show soloDia;

import '../../../../nucleo/contratos/roles.dart';
import '../../../../nucleo/seguridad/almacen_seguro.dart';
import '../../../../nucleo/seguridad/limpieza_local.dart' show claveCopiaLocal;

/// Un cronómetro por instantes: lo único que se guarda es el inicio (y el fin
/// cuando la persona toca *Terminar*). Sobrevive a cerrar la app.
class CronometroGuardado {
  const CronometroGuardado({required this.inicio, this.fin});

  final DateTime inicio;
  final DateTime? fin;

  bool get enCurso => fin == null;

  /// Minutos transcurridos, al menos 1 una vez que termina.
  int minutos(DateTime ahora) {
    final d = (fin ?? ahora).difference(inicio);
    if (d.isNegative) return 0;
    return d.inMinutes;
  }
}

class CopiaLocalBici {
  CopiaLocalBici(this._almacen, this.persona);

  final AlmacenSeguro _almacen;
  final String persona;

  String get _clave => claveCopiaLocal(Modulo.habitos, persona);

  static String _f(DateTime d) {
    final x = soloDia(d);
    return '${x.year.toString().padLeft(4, '0')}-'
        '${x.month.toString().padLeft(2, '0')}-'
        '${x.day.toString().padLeft(2, '0')}';
  }

  Future<Map<String, Object?>> _leer() async {
    try {
      final t = await _almacen.leer(_clave);
      if (t == null) return {};
      return (jsonDecode(t) as Map).cast<String, Object?>();
    } catch (_) {
      return {};
    }
  }

  Future<void> _escribir(Map<String, Object?> m) =>
      _almacen.escribir(_clave, jsonEncode(m));

  // -------------------------------------------------------------- cronómetro

  Future<CronometroGuardado?> cronometro() async {
    final c = (await _leer())['bici_crono'];
    if (c is! Map) return null;
    final ini = DateTime.tryParse('${c['inicio']}');
    if (ini == null) return null;
    final fin = c['fin'] == null ? null : DateTime.tryParse('${c['fin']}');
    return CronometroGuardado(inicio: ini.toLocal(), fin: fin?.toLocal());
  }

  Future<void> empezarCronometro(DateTime ahora) async {
    final m = await _leer();
    m['bici_crono'] = {'inicio': ahora.toUtc().toIso8601String()};
    await _escribir(m);
  }

  Future<void> terminarCronometro(DateTime ahora) async {
    final m = await _leer();
    final c = m['bici_crono'];
    if (c is! Map) return;
    m['bici_crono'] = {...c.cast<String, Object?>(), 'fin': ahora.toUtc().toIso8601String()};
    await _escribir(m);
  }

  Future<void> olvidarCronometro() async {
    final m = await _leer();
    if (m.remove('bici_crono') != null) await _escribir(m);
  }

  // ---------------------------------------------------- marcas de preparación

  /// Los puntos marcados para la salida del [sabado] en ese [momento]
  /// (`viernes` o `antes`). Solo se recuerda una salida a la vez.
  Future<Set<String>> marcas(DateTime sabado, String momento) async {
    final c = (await _leer())['bici_marcas'];
    if (c is! Map || c['sabado'] != _f(sabado)) return {};
    return {for (final x in (c[momento] as List? ?? const [])) '$x'};
  }

  Future<void> guardarMarcas(
    DateTime sabado,
    String momento,
    Set<String> ids,
  ) async {
    final m = await _leer();
    final c = m['bici_marcas'];
    final mismo = c is Map && c['sabado'] == _f(sabado);
    final nuevo = <String, Object?>{
      if (mismo) ...c.cast<String, Object?>(),
      'sabado': _f(sabado),
      momento: ids.toList()..sort(),
    };
    m['bici_marcas'] = nuevo;
    await _escribir(m);
  }

  // ------------------------------------------------------------------- clima

  Future<String?> clima(DateTime sabado) async {
    final c = (await _leer())['bici_clima'];
    if (c is! Map || c['sabado'] != _f(sabado)) return null;
    return c['clima'] as String?;
  }

  Future<void> guardarClima(DateTime sabado, String? clima) async {
    final m = await _leer();
    if (clima == null) {
      m.remove('bici_clima');
    } else {
      m['bici_clima'] = {'sabado': _f(sabado), 'clima': clima};
    }
    await _escribir(m);
  }

  // ----------------------------------------------- revisión pasada a más tarde

  /// Minutos del día hasta los que la persona pasó su revisión de [dia]; `null`
  /// si no lo hizo.
  Future<int?> revisionHasta(DateTime dia) async {
    final c = (await _leer())['bici_revision'];
    if (c is! Map || c['dia'] != _f(dia)) return null;
    final h = c['hasta_min'];
    return h is int ? h : null;
  }

  Future<void> pasarRevisionA(DateTime dia, int hastaMin) async {
    final m = await _leer();
    m['bici_revision'] = {'dia': _f(dia), 'hasta_min': hastaMin};
    await _escribir(m);
  }

  Future<void> olvidarRevisionPasada() async {
    final m = await _leer();
    if (m.remove('bici_revision') != null) await _escribir(m);
  }

  // ---------------------------------------------------- hora de salida (sin bloque)

  Future<int?> horaSalidaMin() async {
    final h = (await _leer())['bici_hora_min'];
    return h is int ? h : null;
  }

  Future<void> guardarHoraSalida(int? min) async {
    final m = await _leer();
    if (min == null) {
      m.remove('bici_hora_min');
    } else {
      m['bici_hora_min'] = min;
    }
    await _escribir(m);
  }

  // ------------------------------------- los bloques de la bici en la agenda

  /// ¿La última vez que se vio la agenda (o se pusieron los bloques con *Poner
  /// en mi agenda*) la salida de la bici estaba en ella? Es una **marca de este
  /// equipo** para que, sin señal, *Salí* siga marcando el bloque de la agenda
  /// (su id se calcula; solo hace falta saber que existe). Revisión B7-M3.
  Future<bool> bloqueSalidaEnAgenda() async =>
      (await _leer())['bici_bloque_salida'] == true;

  Future<void> guardarBloqueSalidaEnAgenda(bool existe) async {
    final m = await _leer();
    if ((m['bici_bloque_salida'] == true) == existe) return;
    if (existe) {
      m['bici_bloque_salida'] = true;
    } else {
      m.remove('bici_bloque_salida');
    }
    await _escribir(m);
  }

  // ------------------------------------------------- duración de esta salida

  /// La duración que la persona fijó para la salida del [sabado] (p. ej. tras
  /// *Acortar la salida*); `null` si no fijó ninguna.
  Future<int?> duracionSemana(DateTime sabado) async {
    final c = (await _leer())['bici_duracion'];
    if (c is! Map || c['sabado'] != _f(sabado)) return null;
    final d = c['min'];
    return d is int ? d : null;
  }

  Future<void> guardarDuracionSemana(DateTime sabado, int min) async {
    final m = await _leer();
    m['bici_duracion'] = {'sabado': _f(sabado), 'min': min};
    await _escribir(m);
  }

  // ------------------------------------------------------------- emergencias

  Future<String?> numeroEmergencias() async {
    final n = (await _leer())['bici_emergencias'];
    return n is String && n.trim().isNotEmpty ? n : null;
  }

  Future<void> guardarNumeroEmergencias(String numero) async {
    final m = await _leer();
    m['bici_emergencias'] = numero.trim();
    await _escribir(m);
  }

  // --------------------------------------------------- piernas: «Dejarlo así»

  /// ¿La persona dijo «Dejarlo así» al aviso de piernas de esta semana?
  Future<bool> piernasDejadoAsi(DateTime lunes) async =>
      (await _leer())['bici_piernas_ok'] == _f(lunes);

  Future<void> dejarPiernasAsi(DateTime lunes) async {
    final m = await _leer();
    m['bici_piernas_ok'] = _f(lunes);
    await _escribir(m);
  }
}
