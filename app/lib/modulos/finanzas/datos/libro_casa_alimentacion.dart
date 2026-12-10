/// El **libro de la casa para las compras de comida** (decisión del dueño del
/// 11/dic/2026): la categoría «Alimentación» es una cuenta de gasto que vive
/// dentro de un libro; lo que el dueño elige es **el libro compartido** donde
/// se registran las compras de la lista de comida (`ali_ajustes.libro_casa_id`).
///
/// Es la misma fila que lee Alimentación para cerrar la compra: aquí solo se
/// lee y se cambia desde Ajustes de Finanzas. No hay función del servidor para
/// esto: el dueño escribe `ali_ajustes (hogar_id, libro_casa_id)` directo y la
/// base lo vigila (política de fila: solo el dueño; disparador: el libro debe
/// ser compartido, activo y del mismo hogar). Ver
/// `docs/specs/fase-8-alimentacion-presupuesto-simple.md`, sección 15.
///
/// Solo ids: ni saldos ni montos.
library;

import 'fuente_tablas.dart';
import 'repositorio.dart';

/// Lee y cambia el libro de la casa para Alimentación.
abstract interface class RepositorioLibroCasaAlimentacion {
  /// Id del libro elegido, o `null` si el dueño todavía no elige.
  Future<String?> libroElegidoId();

  /// Fija el libro ([libroId]) o lo quita (`null`: Alimentación volverá a
  /// preguntar al cerrar la compra). Solo el dueño; si no, [ErrorFinanzas].
  Future<void> elegir(String? libroId);
}

/// Con Supabase: una fila por hogar en `ali_ajustes`.
class RepositorioLibroCasaAlimentacionSupabase
    implements RepositorioLibroCasaAlimentacion {
  RepositorioLibroCasaAlimentacionSupabase(this.fuente, {required this.hogarId});

  final FuenteTablas fuente;
  final String hogarId;

  @override
  Future<String?> libroElegidoId() async {
    String? libro;
    for (final a in await fuente.leer(
      'ali_ajustes',
      columnas: 'hogar_id,libro_casa_id',
    )) {
      if ('${a['hogar_id']}' == hogarId && a['libro_casa_id'] != null) {
        libro = '${a['libro_casa_id']}';
      }
    }
    return libro;
  }

  @override
  Future<void> elegir(String? libroId) => fuente.guardar(
    'ali_ajustes',
    [
      {'hogar_id': hogarId, 'libro_casa_id': libroId},
    ],
    conflicto: 'hogar_id',
  );
}

bool _siempre() => true;

/// En memoria (demostración y pruebas). Imita al servidor: solo el dueño
/// escribe y el libro tiene que existir y ser uno de [librosCompartidos].
class RepositorioLibroCasaAlimentacionEnMemoria
    implements RepositorioLibroCasaAlimentacion {
  RepositorioLibroCasaAlimentacionEnMemoria({
    required this.librosCompartidos,
    this.puedeEscribir = _siempre,
    String? inicial,
  }) : _libro = inicial;

  /// Ids de los libros compartidos activos del hogar (se piden al escribir).
  final Set<String> Function() librosCompartidos;

  /// `false`: quien llama no es el dueño (el servidor diría 42501).
  final bool Function() puedeEscribir;

  String? _libro;

  /// Cuántas veces se escribió (para las pruebas).
  int escrituras = 0;

  @override
  Future<String?> libroElegidoId() async => _libro;

  @override
  Future<void> elegir(String? libroId) async {
    if (!puedeEscribir()) {
      throw const ErrorFinanzas(
        'No tienes permiso para hacer eso en este libro.',
        codigoServidor: '42501',
      );
    }
    if (libroId != null && !librosCompartidos().contains(libroId)) {
      throw const ErrorFinanzas(
        'El libro de la casa debe ser un libro compartido activo del hogar.',
        codigoServidor: '22023',
      );
    }
    escrituras++;
    _libro = libroId;
  }
}
