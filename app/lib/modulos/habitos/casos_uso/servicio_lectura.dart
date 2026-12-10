/// Planes de lectura (reglas 81 a 83) con *ponerse al día*, *saltar* y
/// *reiniciar*, sin culpa.
library;

import 'package:habitos_dominio/habitos_dominio.dart';
import 'package:uuid/uuid.dart';

import '../datos/modelos_agenda.dart';
import '../datos/repositorio_agenda.dart';

class LecturaDeHoy {
  const LecturaDeHoy(this.plan, this.dia, this.atrasados);
  final PlanGuardado plan;
  final DiaPlan dia;
  final int atrasados; // días pasados pendientes (sin reproche)
}

class ServicioLectura {
  ServicioLectura(this._repo, {DateTime Function()? ahora})
    : _ahora = ahora ?? DateTime.now;
  final RepositorioAgenda _repo;
  final DateTime Function() _ahora;
  DateTime get hoy => soloDia(_ahora());

  static const _nombres = {
    TipoPlan.rutaInicio: 'Ruta de inicio (Juan)',
    TipoPlan.nt90: 'Nuevo Testamento en 90 días',
    TipoPlan.salmosProverbios30: 'Salmos y Proverbios en 30 días',
    TipoPlan.biblia1Ano: 'La Biblia en un año',
    TipoPlan.libro: 'Un libro',
  };

  /// Crea un plan; la fecha de inicio la fija cada persona (por omisión, hoy).
  Future<PlanGuardado> crear(
    TipoPlan tipo, {
    DateTime? inicio,
    int mascara = 127,
    int? libro,
    int capitulosPorDia = 1,
    String version = 'rvr1909',
  }) async {
    final i = soloDia(inicio ?? hoy);
    final plan = generarPlan(
      tipo,
      i,
      mascaraDias: mascara,
      libro: libro,
      capitulosPorDia: capitulosPorDia,
    );
    final nombre = tipo == TipoPlan.libro
        ? 'Leer ${canon[libro! - 1].nombre}'
        : _nombres[tipo]!;
    final g = PlanGuardado(
      id: const Uuid().v4(),
      nombre: nombre,
      plan: plan,
      inicio: i,
      mascara: mascara,
      version: version,
      libro: libro,
    );
    await _repo.crearPlan(g, _ahora());
    return g;
  }

  Future<List<PlanGuardado>> activos() async => [
    for (final p in await _repo.planes())
      if (p.estado == 'activo') p,
  ];

  /// El día que toca leer: el de hoy o, si no hay, el primer pendiente.
  LecturaDeHoy? deHoy(PlanGuardado p) {
    final pend = p.plan.dias
        .where((d) => d.estado == EstadoDiaPlan.pendiente)
        .toList();
    if (pend.isEmpty) return null;
    final atrasados = pend.where((d) => d.fecha.isBefore(hoy)).length;
    final dia = pend.firstWhere(
      (d) => !d.fecha.isBefore(hoy),
      orElse: () => pend.first,
    );
    return LecturaDeHoy(p, dia, atrasados);
  }

  Future<void> marcarHecho(PlanGuardado p, DiaPlan d) async {
    d.estado = EstadoDiaPlan.hecho;
    await _repo.guardarDiaPlan(p, d);
  }

  Future<void> _guardarTodos(PlanGuardado p) async {
    for (final d in p.plan.dias) {
      await _repo.guardarDiaPlan(p, d);
    }
  }

  Future<void> ponerAlDiaEn(PlanGuardado p, int dias) async {
    ponerAlDia(p.plan, hoy, dias);
    await _guardarTodos(p);
  }

  Future<void> saltar(PlanGuardado p) async {
    saltarAtrasados(p.plan, hoy);
    await _guardarTodos(p);
  }

  Future<void> reiniciar(PlanGuardado p) async {
    reiniciarTramo(p.plan, hoy, p.mascara);
    await _guardarTodos(p);
  }
}

/// Subrayados (6 colores) y marcadores del lector (E8). Sin texto libre y en
/// claro (la base los permite); las notas son sensibles y van aparte.
class ServicioMarcas {
  /// [persona]: quien subraya (entra en el id de cada marca; sin sesión, en
  /// memoria, queda vacía). Desde la migración 20261155 la llave de
  /// `hab_marcas_biblia` es `(persona_id, id)`: el id debe llevar a la persona
  /// para que dos personas del hogar no calculen el mismo.
  ServicioMarcas(this._repo, {DateTime Function()? ahora, this.persona = ''})
    : _ahora = ahora ?? DateTime.now;
  final RepositorioAgenda _repo;
  final DateTime Function() _ahora;
  final String persona;

  static const _ns = '6b1f8e0a-4c3d-5e2f-9a7b-1d2c3e4f5a6b';

  /// Id estable por persona, tipo y referencia: marcar dos veces no duplica y
  /// dos personas no comparten id.
  String idDe(String tipo, String referencia) =>
      const Uuid().v5(_ns, 'marca|$persona|$tipo|$referencia');

  /// El id que tenían **antes** de que entrara la persona (`marca|tipo|ref`).
  /// Las marcas que se guardaron con él se siguen leyendo y se **reemplazan** al
  /// volver a marcar el versículo: ver [_retirarPrevias].
  static String idHeredadoDe(String tipo, String referencia) =>
      const Uuid().v5(_ns, 'marca|$tipo|$referencia');

  Future<List<MarcaBiblia>> delCapitulo(int libro, int cap) =>
      _repo.marcas(libro, cap);

  /// Quita las marcas del mismo tipo y versículo que **no** llevan el id
  /// actual (las de antes de que el id incluyera a la persona). Sin esto,
  /// volver a subrayar dejaría dos filas del mismo versículo: la tabla no tiene
  /// un único natural por referencia. Es la migración de esos datos: cada marca
  /// se actualiza sola la primera vez que se vuelve a tocar, y mientras tanto
  /// se sigue leyendo y se puede quitar por el id que traiga.
  Future<void> _retirarPrevias(
    int libro,
    int cap,
    String tipo,
    String referencia,
    String idActual,
  ) async {
    for (final m in await _repo.marcas(libro, cap)) {
      if (m.tipo == tipo && m.referencia == referencia && m.id != idActual) {
        await _repo.quitarMarca(m.id);
      }
    }
  }

  /// Subraya (o cambia el color de) un versículo.
  Future<MarcaBiblia> subrayar(
    int libro,
    int cap,
    int ver,
    String color,
  ) async {
    if (!coloresSubrayado.contains(color)) {
      throw ArgumentError('Ese color no existe.');
    }
    final ref = referenciaMarca(libro, cap, ver);
    final id = idDe('subrayado', ref);
    final m = MarcaBiblia(
      id: id,
      tipo: 'subrayado',
      referencia: ref,
      color: color,
      modificadoEn: _ahora().toUtc(),
    );
    await _repo.guardarMarca(m);
    await _retirarPrevias(libro, cap, 'subrayado', ref, id);
    return m;
  }

  Future<void> quitarSubrayado(int libro, int cap, int ver) async {
    final ref = referenciaMarca(libro, cap, ver);
    await _repo.quitarMarca(idDe('subrayado', ref));
    // Una marca guardada con el id de antes también se va.
    await _retirarPrevias(libro, cap, 'subrayado', ref, '');
  }

  /// Pone o quita el marcador; devuelve si quedó puesto.
  Future<bool> alternarMarcador(int libro, int cap, int ver) async {
    final ref = referenciaMarca(libro, cap, ver);
    final id = idDe('marcador', ref);
    final hay = (await _repo.marcas(
      libro,
      cap,
    )).any((m) => m.tipo == 'marcador' && m.referencia == ref);
    if (hay) {
      await _repo.quitarMarca(id);
      await _retirarPrevias(libro, cap, 'marcador', ref, '');
      return false;
    }
    await _repo.guardarMarca(
      MarcaBiblia(
        id: id,
        tipo: 'marcador',
        referencia: ref,
        modificadoEn: _ahora().toUtc(),
      ),
    );
    return true;
  }
}
