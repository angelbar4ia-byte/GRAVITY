/// Servicio del libro de la casa de Alimentación (`ali_ajustes.libro_casa_id`),
/// pensado para **reutilizarse**: lo usa el cierre de la compra de comida y lo
/// usará Ajustes de Finanzas para cambiarlo.
///
/// Decisión del dueño (11/dic/2026), tres caminos combinados:
///
/// - **Un único libro compartido** en el hogar: se usa solo. Queda guardado la
///   primera vez que se cierra una compra (el servidor, desde la `20261174`,
///   lo usa y lo guarda él mismo si no hay otro guardado).
/// - **Varios**: se pregunta al cerrar la primera compra y la elección queda
///   guardada. Si aun así el servidor responde `AL007` (no hay libro guardado
///   ni un único compartido), la hoja de cierre muestra el selector, guarda la
///   elección y reintenta con el mismo movimiento ([ErrorLibroCasaPorElegir]).
/// - **Cambiarlo después** en Ajustes de Finanzas ([ServicioLibroCasa.cambiar]),
///   en cualquier momento.
///
/// Quién puede guardarlo: el **dueño y la pareja**, con `ali_fijar_libro_casa`
/// (la escritura directa de `ali_ajustes` sigue siendo solo del dueño y la app
/// ya no la usa). La cuenta maestra, el familiar, la cuidadora y Casa no. Sin
/// señal no se guarda: hace falta conexión para elegir el libro (no hay cola
/// para esto). Sin dinero ni IA (D3, D6): solo nombres de libros.
///
/// Uso desde otro módulo (Finanzas): `ref.watch(libroCasaProvider)` da la
/// [SituacionLibroCasa]; `ref.read(servicioLibroCasaProvider).cambiar(id)`
/// guarda otro libro y después se hace `ref.invalidate(libroCasaProvider)`.
library;

import 'package:alimentacion_dominio/alimentacion_dominio.dart' as dom;

import '../datos/libro_casa.dart';

/// En qué punto está el libro de la casa.
enum EstadoLibroCasa {
  /// Ya quedó guardado.
  elegido,

  /// No está guardado y el hogar tiene **un solo** libro compartido: se usa ese.
  unicoSinGuardar,

  /// No está guardado y hay **varios** libros compartidos: hay que elegir.
  variosSinElegir,

  /// No está guardado y no hay ningún libro compartido que se pueda usar.
  sinLibros,

  /// Todavía no hay servidor (sesión real sin repositorio).
  noDisponible,
}

/// Lo que se sabe del libro de la casa en este momento.
class SituacionLibroCasa {
  const SituacionLibroCasa({
    required this.estado,
    required this.puedeElegir,
    this.libro,
    this.opciones = const [],
  });

  final EstadoLibroCasa estado;

  /// El libro guardado (con [EstadoLibroCasa.elegido]) o el único que se usaría
  /// (con [EstadoLibroCasa.unicoSinGuardar]); `null` en los demás casos.
  final LibroCasaAlimentacion? libro;

  /// Los libros compartidos entre los que se puede elegir (para Ajustes).
  final List<LibroCasaAlimentacion> opciones;

  /// Esta cuenta puede guardar o cambiar el libro (dueño y pareja).
  final bool puedeElegir;

  /// Hay que preguntar cuál es antes de cerrar la compra.
  bool get hayQueElegir => estado == EstadoLibroCasa.variosSinElegir;

  /// Se puede cerrar la compra sin preguntar nada más (con el libro guardado o
  /// el único del hogar) **si** esta cuenta puede dejarlo guardado (dueño y
  /// pareja).
  bool get listoParaCerrar =>
      estado == EstadoLibroCasa.elegido ||
      (estado == EstadoLibroCasa.unicoSinGuardar && puedeElegir);
}

class ServicioLibroCasa {
  ServicioLibroCasa(this._repo, {required this.puedeElegir});

  final RepositorioLibroCasa _repo;

  /// `PermisosPresupuestoSimple.puedeElegirLibroDeLaCasa` de esta cuenta.
  final bool puedeElegir;

  bool get disponible => _repo.disponible;

  /// Lee el libro guardado y los compartidos del hogar.
  Future<SituacionLibroCasa> situacion() async {
    if (!_repo.disponible) {
      return SituacionLibroCasa(
        estado: EstadoLibroCasa.noDisponible,
        puedeElegir: puedeElegir,
      );
    }
    final guardado = await _repo.elegido();
    final compartidos = await _repo.compartidos();
    if (guardado != null) {
      return SituacionLibroCasa(
        estado: EstadoLibroCasa.elegido,
        libro: guardado,
        opciones: compartidos,
        puedeElegir: puedeElegir,
      );
    }
    if (compartidos.isEmpty) {
      return SituacionLibroCasa(
        estado: EstadoLibroCasa.sinLibros,
        puedeElegir: puedeElegir,
      );
    }
    if (compartidos.length == 1) {
      return SituacionLibroCasa(
        estado: EstadoLibroCasa.unicoSinGuardar,
        libro: compartidos.single,
        opciones: compartidos,
        puedeElegir: puedeElegir,
      );
    }
    return SituacionLibroCasa(
      estado: EstadoLibroCasa.variosSinElegir,
      opciones: compartidos,
      puedeElegir: puedeElegir,
    );
  }

  /// El libro con el que se cierra la compra, **dejándolo guardado** si todavía
  /// no lo está:
  ///
  /// - ya guardado: ese;
  /// - un único compartido: ese, y se guarda;
  /// - varios: [libroId] (la persona lo eligió) y se guarda.
  ///
  /// Lanza [dom.ErrorPresupuestoSimple] con el motivo en español si no se puede
  /// (no hay libros, falta elegir o esta cuenta no puede guardarlo).
  Future<LibroCasaAlimentacion> usarParaLaCompra({String? libroId}) async {
    final s = await situacion();
    switch (s.estado) {
      case EstadoLibroCasa.elegido:
        return s.libro!;
      case EstadoLibroCasa.noDisponible:
        throw const dom.ErrorPresupuestoSimple(
          'El libro de la casa todavía no está activo en tu hogar.',
        );
      case EstadoLibroCasa.sinLibros:
        throw const dom.ErrorPresupuestoSimple(
          'Todavía no hay un libro de la casa: no hay un libro compartido '
          'en Finanzas. Crea uno allá y vuelve a cerrar la compra; mientras '
          'tanto puedes registrarla a mano.',
        );
      case EstadoLibroCasa.unicoSinGuardar:
        _exigirQuePuedaGuardar();
        await _repo.elegir(s.libro!.id);
        return s.libro!;
      case EstadoLibroCasa.variosSinElegir:
        if (libroId == null || libroId.trim().isEmpty) {
          throw const dom.ErrorPresupuestoSimple(
            'Elige el libro de la casa: hay varios libros compartidos.',
          );
        }
        final libro = s.opciones.where((l) => l.id == libroId).firstOrNull;
        if (libro == null) {
          throw const dom.ErrorPresupuestoSimple(
            'Ese libro no es uno de los libros compartidos del hogar.',
          );
        }
        _exigirQuePuedaGuardar();
        await _repo.elegir(libro.id);
        return libro;
    }
  }

  /// Fija o cambia el libro de la casa a [libroId] (Ajustes de Finanzas y el
  /// selector del cierre) con `ali_fijar_libro_casa`: el dueño y la pareja, en
  /// cualquier momento, y solo entre los libros compartidos activos del hogar.
  /// Repetir el mismo libro no escribe nada. La compra ya registrada no se
  /// mueve: el movimiento se queda en el libro donde se hizo.
  Future<LibroCasaAlimentacion> cambiar(String libroId) async {
    if (!_repo.disponible) {
      throw const dom.ErrorPresupuestoSimple(
        'El libro de la casa todavía no está activo en tu hogar.',
      );
    }
    _exigirQuePuedaGuardar();
    final libro = (await _repo.compartidos())
        .where((l) => l.id == libroId)
        .firstOrNull;
    if (libro == null) {
      throw const dom.ErrorPresupuestoSimple(
        'Ese libro no es uno de los libros compartidos del hogar.',
      );
    }
    await _repo.elegir(libro.id);
    return libro;
  }

  void _exigirQuePuedaGuardar() {
    if (!puedeElegir) {
      throw const dom.ErrorPresupuestoSimple(mensajeNoEligeElLibro);
    }
  }
}

/// Lo que ve quien no puede guardar el libro (la cuenta maestra, el familiar,
/// la cuidadora o Casa). El dueño y la pareja sí pueden.
const mensajeNoEligeElLibro =
    'Solo el dueño o la pareja eligen el libro de la casa. Pídeselo a '
    'alguno de los dos; mientras tanto puedes registrar la compra en Finanzas '
    'a mano.';
