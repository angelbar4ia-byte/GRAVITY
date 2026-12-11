/// Lo que el intérprete sabe del hogar (spec fase-8 registro por voz, 6.1 y
/// 6.3): **solo** las cuentas, libros y personas que la persona puede usar para
/// escribir. Lo que no puede escribir no se ofrece ni se nombra (D5, D19, D32).
library;

import '../categorias.dart';
import '../datos_finanzas.dart';
import '../fecha.dart';
import '../libro.dart';
import '../libros.dart';
import 'alias.dart';

/// Quién es la persona que dicta frente a las tres rutas de transferencia entre
/// personas (`pareja → dueño`, `dueño → casa`, `pareja → casa`). Papá no tiene
/// ruta (D32): ni siquiera aparece.
enum ParteEnTransferencias { dueno, pareja, otra }

/// Una persona del hogar (para «pagó Alex», «para Mateo»).
class PersonaDelHogar {
  const PersonaDelHogar({
    required this.id,
    required this.nombre,
    this.desconectada = false,
  });

  final String id;
  final String nombre;

  /// Papá con el módulo de cuidados desconectado (D32): no se resuelve.
  final bool desconectada;

  @override
  String toString() => 'PersonaDelHogar';
}

/// Un comercio ya visto en el libro, con la categoría que más se le usa (se
/// calcula de los movimientos: [comerciosVistosDeMovimientos]).
class ComercioVisto {
  const ComercioVisto({required this.nombre, this.categoriaId});

  final String nombre;
  final String? categoriaId;

  @override
  String toString() => 'ComercioVisto';
}

/// Los comercios de [movimientos] con su categoría más usada (empates: la que
/// se usó primero). Solo gastos con comercio.
List<ComercioVisto> comerciosVistosDeMovimientos(
  Iterable<Movimiento> movimientos,
) {
  final nombres = <String, String>{};
  final cuentas = <String, Map<String, int>>{};
  for (final m in movimientos) {
    final c = m.comercio?.trim();
    if (m.tipo != TipoMovimiento.gasto || c == null || c.isEmpty) continue;
    final clave = normalizarNombre(c);
    nombres.putIfAbsent(clave, () => c);
    final cat = m.categoriaId;
    if (cat != null) {
      final mapa = cuentas.putIfAbsent(clave, () => {});
      mapa[cat] = (mapa[cat] ?? 0) + 1;
    } else {
      cuentas.putIfAbsent(clave, () => {});
    }
  }
  return [
    for (final e in nombres.entries)
      ComercioVisto(
        nombre: e.value,
        categoriaId: _masUsada(cuentas[e.key] ?? const {}),
      ),
  ];
}

String? _masUsada(Map<String, int> usos) {
  String? mejor;
  var n = 0;
  for (final e in usos.entries) {
    if (e.value > n) {
      mejor = e.key;
      n = e.value;
    }
  }
  return mejor;
}

/// El contexto de una sesión de voz. Su `toString` no lleva nombres.
class ContextoDeVoz {
  ContextoDeVoz({
    required this.hoy,
    required this.personaId,
    required List<Libro> libros,
    required List<Cuenta> cuentas,
    required this.categorias,
    List<PersonaDelHogar> personas = const [],
    this.ultimaCuentaId,
    this.categoriasSugeridas = const [],
    List<ComercioVisto> comerciosVistos = const [],
    this.diccionario = const DiccionarioDelHogar.vacio(),
    Set<String> librosDesconectados = const {},
    String Function()? generadorDeIds,
    this.parteEnTransferencias = ParteEnTransferencias.otra,
    this.duenoId,
  }) : libros = List.unmodifiable([
         for (final l in libros)
           if (_sirveParaVoz(l, librosDesconectados)) l,
       ]),
       personas = List.unmodifiable([
         for (final p in personas)
           if (!p.desconectada && !_titularesDePapa(libros).contains(p.id)) p,
       ]),
       comerciosVistos = List.unmodifiable(comerciosVistos),
       // ignore: prefer_initializing_formals
       _generadorDeIds = generadorDeIds,
       cuentasPagables = List.unmodifiable(
         _soloPagables(cuentas, {
           for (final l in libros)
             if (_sirveParaVoz(l, librosDesconectados)) l.id,
         }),
       );

  /// El libro de Papá (el representado) **nunca** entra al vocabulario de la
  /// voz: el módulo de Papá está desconectado por completo (D32; respuesta del
  /// dueño, 11/dic/2026: «No debe haber para papa»). Tampoco su titular como
  /// persona («para papá», «pagó papá»).
  static bool _sirveParaVoz(Libro l, Set<String> desconectados) =>
      l.activo &&
      l.tipo != TipoLibro.representado &&
      !desconectados.contains(l.id);

  static Set<String> _titularesDePapa(List<Libro> libros) => {
    for (final l in libros)
      if (l.tipo == TipoLibro.representado && l.titularId != null) l.titularId!,
  };

  static Iterable<Cuenta> _soloPagables(
    List<Cuenta> cuentas,
    Set<String> librosIds,
  ) => [
    for (final c in cuentas)
      if (c.libroId != null &&
          librosIds.contains(c.libroId) &&
          c.estado == EstadoCuenta.activa &&
          _tiposPagables.contains(c.tipo))
        c,
  ];

  /// Fecha de «hoy» (inyectada: aquí nunca se lee el reloj).
  final Fecha hoy;

  /// Quien dicta (y tiene la sesión).
  final String personaId;

  /// Libros donde la persona puede escribir (sin los desconectados, D32).
  final List<Libro> libros;

  /// Las cuentas con las que se puede pagar o recibir, solo de [libros]: una
  /// cuenta de un libro sin permiso de escritura **no existe** para el
  /// intérprete (ni se nombra).
  final List<Cuenta> cuentasPagables;

  final ArbolCategorias categorias;
  final List<PersonaDelHogar> personas;
  final String? ultimaCuentaId;

  /// Qué parte es quien dicta frente a las rutas de transferencia entre
  /// personas (la app la saca del rol). Por omisión, ninguna: no puede proponer.
  final ParteEnTransferencias parteEnTransferencias;

  /// La persona dueña del hogar (para «le mandé mil a [dueño]» de la pareja).
  final String? duenoId;

  /// Categorías sugeridas para los botones (hasta 5; `SugerenciasGasto`).
  final List<String> categoriasSugeridas;
  final List<ComercioVisto> comerciosVistos;
  final DiccionarioDelHogar diccionario;
  final String Function()? _generadorDeIds;
  int _contador = 0;

  /// Un id nuevo para un borrador (la app puede inyectar UUID).
  String nuevoId() => _generadorDeIds?.call() ?? 'b${++_contador}';

  Set<String> get idsDeLibros => {for (final l in libros) l.id};

  Libro? libro(String? id) {
    for (final l in libros) {
      if (l.id == id) return l;
    }
    return null;
  }

  Cuenta? cuenta(String? id) {
    for (final c in cuentasPagables) {
      if (c.id == id) return c;
    }
    return null;
  }

  PersonaDelHogar? persona(String? id) {
    for (final p in personas) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// `true` si [personaId] es miembro vigente de [libroId].
  bool esMiembro(String libroId, String persona) {
    final l = libro(libroId);
    return l != null && l.papelDe(persona, hoy) != null;
  }

  /// Las personas del hogar que son miembros vigentes de [libroId].
  List<PersonaDelHogar> miembrosDe(String libroId) => [
    for (final p in personas)
      if (esMiembro(libroId, p.id)) p,
  ];

  /// Arma el contexto desde los datos del hogar con las reglas de permiso ya
  /// existentes ([permisoEnLibro]): solo los libros donde [personaId] escribe.
  factory ContextoDeVoz.desdeDatos(
    DatosFinanzas datos, {
    required String personaId,
    required Fecha hoy,
    List<PersonaDelHogar> personas = const [],
    bool rolConFinanzas = true,
    bool esMaestra = false,
    bool soloLectura = false,
    Set<String> librosDesconectados = const {},
    String? ultimaCuentaId,
    List<String> categoriasSugeridas = const [],
    List<ComercioVisto>? comerciosVistos,
    DiccionarioDelHogar diccionario = const DiccionarioDelHogar.vacio(),
    String Function()? generadorDeIds,
    ParteEnTransferencias parteEnTransferencias = ParteEnTransferencias.otra,
    String? duenoId,
  }) => ContextoDeVoz(
    hoy: hoy,
    personaId: personaId,
    libros: [
      for (final l in datos.libros)
        if (permisoEnLibro(
          l,
          personaId,
          hoy: hoy,
          esMaestra: esMaestra,
          rolConFinanzas: rolConFinanzas,
          soloLectura: soloLectura,
        ).escribir)
          l,
    ],
    cuentas: datos.cuentas,
    categorias: datos.arbol,
    personas: personas,
    ultimaCuentaId: ultimaCuentaId,
    categoriasSugeridas: categoriasSugeridas,
    comerciosVistos:
        comerciosVistos ?? comerciosVistosDeMovimientos(datos.movimientos),
    diccionario: diccionario,
    librosDesconectados: librosDesconectados,
    generadorDeIds: generadorDeIds,
    parteEnTransferencias: parteEnTransferencias,
    duenoId: duenoId,
  );

  @override
  String toString() =>
      'ContextoDeVoz(${libros.length} libros, ${cuentasPagables.length} cuentas)';
}

const Set<TipoCuenta> _tiposPagables = {
  TipoCuenta.efectivo,
  TipoCuenta.banco,
  TipoCuenta.tarjeta,
  TipoCuenta.ahorro,
};
