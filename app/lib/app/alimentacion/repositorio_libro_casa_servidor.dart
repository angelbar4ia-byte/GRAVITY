/// Libro de la casa de Alimentación con el servidor (`ali_ajustes.libro_casa_id`
/// y `fin_libros`). Implementa [RepositorioLibroCasa].
///
/// Vive en `app/` y no en el módulo por la guardia D3 de Alimentación (el módulo
/// no importa red ni sesión).
///
/// - **Leer:** `ali_ajustes` (una fila por hogar) y `fin_libros` (la RLS deja ver
///   solo los libros de la persona). Los candidatos son los libros de `tipo`
///   `compartido` y `activo` (lo mismo que exige el trigger
///   `ali_ajustes_validar`). Solo nombres: nunca saldos.
/// - **Escribir:** la función `ali_fijar_libro_casa(p_hogar_id, p_libro_id)`
///   (migración `20261174`), que deja guardar el libro al **dueño y a la
///   pareja** en cualquier momento y devuelve `{libro_casa_id, ya_estaba}`;
///   `42501` a cualquier otro rol y `22023` si el libro no es compartido y
///   activo del hogar. Ya no se escribe `ali_ajustes` directo (esa escritura
///   sigue siendo solo del dueño). No hay cola para esto: sin señal no se
///   guarda y se avisa que hace falta conexión (sección 17.3 de la
///   especificación).
/// - Los errores del servidor se traducen; su texto nunca se muestra.
library;

import 'package:alimentacion_dominio/alimentacion_dominio.dart' as dom;

import '../../modulos/alimentacion/datos/libro_casa.dart';
import '../../modulos/finanzas/datos/fuente_tablas.dart';
import '../../modulos/finanzas/datos/repositorio.dart' show ErrorFinanzas;
import '../../nucleo/cola/cola_sin_conexion.dart' show ResultadoEnvio;
import '../../nucleo/cola/contrato_alimentacion.dart'
    show funcionFijarLibroCasa;
import '../../nucleo/cola/enviador_supabase.dart' show clasificarErrorPostgrest;

const _nombreGenerico = 'Libro de la casa';

class RepositorioLibroCasaServidor implements RepositorioLibroCasa {
  RepositorioLibroCasaServidor({required this.fuente, required this.hogarId});

  final FuenteTablas fuente;
  final String hogarId;

  @override
  bool get disponible => true;

  /// ¿Es una falla pasajera (sin señal, servidor ocupado)?
  static bool _sinConexion(ErrorFinanzas e) =>
      e.sinConexion ||
      (e.codigoServidor != null &&
          clasificarErrorPostgrest(e.codigoServidor) ==
              ResultadoEnvio.reintentar);

  static dom.ErrorPresupuestoSimple _errorDeLectura(ErrorFinanzas e) =>
      dom.ErrorPresupuestoSimple(
        _sinConexion(e)
            ? 'Sin conexión: esto necesita señal. Inténtalo de nuevo cuando '
                  'vuelva.'
            : 'No se pudo leer el libro de la casa. Inténtalo de nuevo.',
      );

  static String _nombre(Object? v) {
    final t = '${v ?? ''}'.trim();
    return t.isEmpty || t == 'null' ? _nombreGenerico : t;
  }

  Future<String?> _idGuardado() async {
    try {
      String? libro;
      for (final a in await fuente.leer('ali_ajustes')) {
        if ('${a['hogar_id']}' != hogarId && a['hogar_id'] != null) continue;
        if (a['libro_casa_id'] != null) libro = '${a['libro_casa_id']}';
      }
      return libro;
    } on ErrorFinanzas catch (e) {
      throw _errorDeLectura(e);
    }
  }

  @override
  Future<LibroCasaAlimentacion?> elegido() async {
    final id = await _idGuardado();
    if (id == null) return null;
    String? nombre;
    try {
      for (final l in await fuente.leer('fin_libros')) {
        if ('${l['id']}' == id) nombre = _nombre(l['nombre']);
      }
    } on ErrorFinanzas {
      // Solo el nombre: sin él se dice «Libro de la casa».
    }
    return LibroCasaAlimentacion(id: id, nombre: nombre ?? _nombreGenerico);
  }

  @override
  Future<List<LibroCasaAlimentacion>> compartidos() async {
    try {
      final libros = [
        for (final l in await fuente.leer('fin_libros'))
          if (l['tipo'] == 'compartido' && l['activo'] != false)
            LibroCasaAlimentacion(
              id: '${l['id']}',
              nombre: _nombre(l['nombre']),
            ),
      ]..sort((a, b) => a.nombre.compareTo(b.nombre));
      return libros;
    } on ErrorFinanzas catch (e) {
      throw _errorDeLectura(e);
    }
  }

  @override
  Future<void> elegir(String libroId) async {
    try {
      await fuente.rpc(funcionFijarLibroCasa, {
        'p_hogar_id': hogarId,
        'p_libro_id': libroId,
      });
    } on ErrorFinanzas catch (e) {
      if (_sinConexion(e)) {
        throw const dom.ErrorPresupuestoSimple(mensajeLibroSinConexion);
      }
      throw dom.ErrorPresupuestoSimple(switch (e.codigoServidor) {
        '42501' => mensajeLibroSinPermiso,
        '22023' => mensajeLibroNoCompartido,
        _ => 'No se pudo guardar el libro de la casa. Inténtalo de nuevo.',
      });
    }
  }
}

/// Lo que ve quien intenta elegir el libro sin señal (no hay cola para esto).
const mensajeLibroSinConexion =
    'Sin conexión: elegir el libro de la casa necesita señal. Inténtalo de '
    'nuevo cuando vuelva.';

/// `42501` de `ali_fijar_libro_casa`: quien no es el dueño ni la pareja.
const mensajeLibroSinPermiso =
    'Solo el dueño o la pareja eligen el libro de la casa.';

/// `22023` de `ali_fijar_libro_casa`: el libro no es compartido activo del hogar.
const mensajeLibroNoCompartido =
    'Ese libro no es un libro compartido activo del hogar.';
