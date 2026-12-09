/// Totales de deudas (`docs/specs/fase-8-finanzas-limite-y-totales.md`, parte
/// B): cuánto se debe en total y cuánto debe cada persona o libro compartido.
///
/// El cálculo recibe **solo los libros que la persona puede leer** (D19): el
/// que llama (la interfaz) ya los filtró por rol, por consulta registrada de la
/// cuenta maestra y por el interruptor de Papá (D32). Aquí no se recorre nunca
/// la lista completa de deudas: solo las de esos libros, así que una deuda de
/// un libro ajeno no puede entrar al total por error. Dart puro, en centavos.
library;

import 'datos_finanzas.dart';
import 'libros.dart';
import 'seguimiento.dart';

/// De quién es un grupo del desglose.
enum TipoGrupoDeuda {
  /// Los libros personales de una persona (por titular).
  persona,

  /// Un libro compartido.
  libroCompartido,

  /// El libro representado de otra persona (Papá; solo si está conectado).
  libroRepresentado,
}

/// Una fila del desglose: una persona o un libro compartido.
class GrupoDeDeudas {
  const GrupoDeDeudas({
    required this.tipo,
    required this.clave,
    required this.libroIds,
    required this.total,
    required this.deudasConSaldo,
    this.personaId,
  });

  final TipoGrupoDeuda tipo;

  /// `personaId` en una persona; el id del libro en los demás.
  final String clave;

  /// Titular de los libros personales del grupo; nulo en los demás.
  final String? personaId;

  /// Libros que alimentan el grupo (uno, salvo que una persona tenga varios).
  final List<String> libroIds;

  /// Suma de los saldos positivos de sus deudas activas.
  final int total;

  /// Cuántas de esas deudas tienen saldo por pagar.
  final int deudasConSaldo;
}

/// El total de todas las deudas visibles y su desglose.
class TotalesDeDeudas {
  const TotalesDeDeudas({
    required this.total,
    required this.grupos,
    required this.deudasConSaldo,
    required this.sinSaldoConocido,
  });

  /// Suma exacta de los grupos.
  final int total;

  /// Una fila por persona y por libro compartido o representado.
  final List<GrupoDeDeudas> grupos;

  /// Cuántas deudas activas tienen algo por pagar.
  final int deudasConSaldo;

  /// Deudas activas cuyo saldo no se conoce (no tienen cuenta): **no se
  /// suman** ni se inventan.
  final int sinSaldoConocido;
}

/// Calcula los [TotalesDeDeudas] de los [libros] que la persona puede leer.
///
/// - Cuenta las deudas **activas**; solo los saldos **positivos** (un saldo
///   negativo, por pagar de más, cuenta cero).
/// - Una deuda sin cuenta (saldo desconocido) no se suma y se cuenta aparte.
/// - Sin doble conteo: el saldo de una tarjeta no incluye sus MSI (cada MSI es
///   su propia deuda).
/// - Los libros personales de una misma persona se juntan en una sola fila;
///   cada compartido y cada representado, en la suya. [primeroPersonaId] pone
///   a esa persona al principio (quien mira: «Tú»).
TotalesDeDeudas totalesDeDeudas(
  DatosFinanzas d,
  Iterable<Libro> libros, {
  String? primeroPersonaId,
}) {
  final porClave = <String, _Acumulado>{};
  final orden = <String>[];
  var sinSaldo = 0;
  var conSaldo = 0;

  _Acumulado grupoDe(Libro l) {
    final TipoGrupoDeuda tipo;
    final String clave;
    String? persona;
    switch (l.tipo) {
      case TipoLibro.personal:
        tipo = TipoGrupoDeuda.persona;
        persona = l.titularId;
        clave = persona == null ? 'libro:${l.id}' : 'persona:$persona';
      case TipoLibro.compartido:
        tipo = TipoGrupoDeuda.libroCompartido;
        clave = 'libro:${l.id}';
      case TipoLibro.representado:
        tipo = TipoGrupoDeuda.libroRepresentado;
        clave = 'libro:${l.id}';
    }
    return porClave.putIfAbsent(clave, () {
      orden.add(clave);
      return _Acumulado(tipo, l.id, persona);
    });
  }

  final vistos = <String>{};
  for (final libro in libros) {
    if (!vistos.add(libro.id)) continue;
    final grupo = grupoDe(libro);
    grupo.libroIds.add(libro.id);
    for (final deuda in d.deudasDe(libro.id)) {
      if (!deuda.activa) continue;
      final saldo = saldoDeDeuda(d, deuda);
      if (saldo == null) {
        sinSaldo++;
        continue;
      }
      if (saldo > 0) {
        grupo.total += saldo;
        grupo.conSaldo++;
        conSaldo++;
      }
    }
  }

  int rango(_Acumulado g) {
    if (g.tipo == TipoGrupoDeuda.persona) {
      return g.personaId != null && g.personaId == primeroPersonaId ? 0 : 1;
    }
    return g.tipo == TipoGrupoDeuda.libroCompartido ? 2 : 3;
  }

  final grupos = [for (final c in orden) porClave[c]!]
    ..sort((a, b) {
      final r = rango(a).compareTo(rango(b));
      return r != 0
          ? r
          : orden.indexOf(a.clave).compareTo(orden.indexOf(b.clave));
    });
  return TotalesDeDeudas(
    total: grupos.fold(0, (s, g) => s + g.total),
    grupos: [for (final g in grupos) g.aGrupo()],
    deudasConSaldo: conSaldo,
    sinSaldoConocido: sinSaldo,
  );
}

class _Acumulado {
  _Acumulado(this.tipo, this.libroPrincipalId, this.personaId);

  final TipoGrupoDeuda tipo;
  final String libroPrincipalId;
  final String? personaId;
  final List<String> libroIds = [];
  int total = 0;
  int conSaldo = 0;

  String get clave => tipo == TipoGrupoDeuda.persona && personaId != null
      ? 'persona:$personaId'
      : 'libro:$libroPrincipalId';

  GrupoDeDeudas aGrupo() => GrupoDeDeudas(
    tipo: tipo,
    clave: tipo == TipoGrupoDeuda.persona && personaId != null
        ? personaId!
        : libroPrincipalId,
    personaId: personaId,
    libroIds: List.unmodifiable(libroIds),
    total: total,
    deudasConSaldo: conSaldo,
  );
}
