/// Libro de la casa de Alimentación (`ali_ajustes.libro_casa_id`): el libro
/// **compartido** de Finanzas donde se registra el gasto de la compra.
///
/// Decisión del dueño (11/dic/2026): se combinan tres caminos.
///
/// 1. Si el hogar tiene **un único libro compartido**, se usa solo.
/// 2. Si hay **varios**, se pregunta al cerrar la primera compra y la elección
///    **queda guardada**.
/// 3. Se puede **cambiar después en Ajustes de Finanzas** (esa pantalla la hace
///    el agente de Finanzas con el servicio de `casos_uso/libro_casa.dart`).
///
/// Aclaración: la categoría «Alimentación» es una cuenta `de_gasto` que vive
/// **dentro** de un libro; lo que se elige es el libro.
///
/// Este archivo solo define lo que el servidor devuelve y escribe. No hay
/// dinero aquí: solo nombres de libros (nunca saldos). Sin red, sin voz y sin
/// IA (D3, D6): la versión de Supabase vive en `app/alimentacion/` por la
/// guardia D3 de Alimentación.
library;

import 'package:alimentacion_dominio/alimentacion_dominio.dart' as dom;

/// Un libro compartido del hogar. Solo nombre: nunca saldos.
class LibroCasaAlimentacion {
  const LibroCasaAlimentacion({required this.id, required this.nombre});
  final String id;
  final String nombre;
}

/// Quién lee y guarda el libro de la casa. Misma interfaz para la memoria y
/// para Supabase. Quién puede guardarlo lo hace cumplir el servidor (RLS de
/// `ali_ajustes`: solo el dueño); el servicio también lo revisa para no
/// ofrecer lo que no corresponde.
abstract interface class RepositorioLibroCasa {
  /// `false` donde no hay servidor todavía (sesión real sin repositorio).
  bool get disponible;

  /// El libro que ya quedó guardado, o `null` si todavía no se elige.
  Future<LibroCasaAlimentacion?> elegido();

  /// Los libros compartidos activos del hogar que esta persona ve, por nombre.
  Future<List<LibroCasaAlimentacion>> compartidos();

  /// Guarda [libroId] como el libro de la casa (`ali_ajustes.libro_casa_id`).
  /// El servidor solo acepta un libro compartido activo del hogar y solo del
  /// dueño. Lanza `ErrorPresupuestoSimple` con el motivo en español.
  Future<void> elegir(String libroId);
}

/// Sesión real sin repositorio de servidor todavía: no inventa nada.
class RepositorioLibroCasaSinServidor implements RepositorioLibroCasa {
  const RepositorioLibroCasaSinServidor();

  @override
  bool get disponible => false;

  @override
  Future<LibroCasaAlimentacion?> elegido() async => null;

  @override
  Future<List<LibroCasaAlimentacion>> compartidos() async => const [];

  @override
  Future<void> elegir(String libroId) => throw const dom.ErrorPresupuestoSimple(
    'El libro de la casa todavía no está activo en tu hogar.',
  );
}

/// Memoria: demostración y pruebas.
class RepositorioLibroCasaEnMemoria implements RepositorioLibroCasa {
  RepositorioLibroCasaEnMemoria({
    this.libroElegido,
    List<LibroCasaAlimentacion>? compartidosDelHogar,
  }) : compartidosDelHogar = [
         ...?compartidosDelHogar ??
             (libroElegido == null ? null : [libroElegido]),
       ];

  /// El libro guardado; `null` = todavía no hay.
  LibroCasaAlimentacion? libroElegido;

  /// Los libros compartidos activos del hogar (las pruebas la llenan).
  final List<LibroCasaAlimentacion> compartidosDelHogar;

  /// Cuántas veces se guardó la elección (pruebas).
  int guardados = 0;

  @override
  bool get disponible => true;

  @override
  Future<LibroCasaAlimentacion?> elegido() async => libroElegido;

  @override
  Future<List<LibroCasaAlimentacion>> compartidos() async => [
    ...compartidosDelHogar,
  ];

  @override
  Future<void> elegir(String libroId) async {
    final libro = compartidosDelHogar
        .where((l) => l.id == libroId)
        .firstOrNull;
    if (libro == null) {
      throw const dom.ErrorPresupuestoSimple(
        'Ese libro no es un libro compartido activo del hogar.',
      );
    }
    libroElegido = libro;
    guardados++;
  }
}
