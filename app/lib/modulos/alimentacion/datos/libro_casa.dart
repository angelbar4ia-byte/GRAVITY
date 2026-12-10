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
/// Quién lo guarda: el **dueño y la pareja**, en cualquier momento, con la
/// función `ali_fijar_libro_casa` del servidor (migración `20261174`). Además,
/// al cerrar la compra el servidor usa y guarda solo el **único** libro
/// compartido activo del hogar; con cero o varios y ninguno guardado responde
/// `AL007` y la app deja elegir ([ErrorLibroCasaPorElegir]).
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

/// El servidor cerró la puerta del cierre con `AL007`: no hay libro de la casa
/// guardado y no hay **un único** libro compartido activo. La persona elige el
/// libro (selector con [opciones]), se guarda con `ali_fijar_libro_casa` y el
/// cierre se reintenta con el **mismo** [movimientoId].
///
/// Es un [dom.ErrorPresupuestoSimple]: quien no lo reconozca muestra su
/// [mensaje] en español (nunca el texto del servidor).
class ErrorLibroCasaPorElegir extends dom.ErrorPresupuestoSimple {
  const ErrorLibroCasaPorElegir({
    required this.movimientoId,
    required this.cuentaPagoId,
    this.opciones = const [],
  }) : super(
         'Falta elegir el libro de la casa para registrar la compra. Elige '
         'uno de los libros compartidos.',
       );

  /// El movimiento del cierre que el servidor rechazó (se reintenta con él).
  final String movimientoId;

  /// La cuenta de pago con la que se pidió el cierre.
  final String cuentaPagoId;

  /// Los libros compartidos entre los que se puede elegir.
  final List<LibroCasaAlimentacion> opciones;

  ErrorLibroCasaPorElegir conOpciones(List<LibroCasaAlimentacion> libros) =>
      ErrorLibroCasaPorElegir(
        movimientoId: movimientoId,
        cuentaPagoId: cuentaPagoId,
        opciones: libros,
      );
}

/// Quién lee y guarda el libro de la casa. Misma interfaz para la memoria y
/// para Supabase. Quién puede guardarlo lo hace cumplir el servidor
/// (`ali_fijar_libro_casa`: dueño y pareja); el servicio también lo revisa para
/// no ofrecer lo que no corresponde.
abstract interface class RepositorioLibroCasa {
  /// `false` donde no hay servidor todavía (sesión real sin repositorio).
  bool get disponible;

  /// El libro que ya quedó guardado, o `null` si todavía no se elige.
  Future<LibroCasaAlimentacion?> elegido();

  /// Los libros compartidos activos del hogar que esta persona ve, por nombre.
  Future<List<LibroCasaAlimentacion>> compartidos();

  /// Guarda [libroId] como el libro de la casa (`ali_ajustes.libro_casa_id`).
  /// El servidor solo acepta un libro compartido activo del hogar y solo del
  /// dueño o la pareja (`ali_fijar_libro_casa`; sin señal no se guarda). Lanza
  /// `ErrorPresupuestoSimple` con el motivo en español.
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
