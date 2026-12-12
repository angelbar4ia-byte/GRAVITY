/// Tienda y unidad **opcionales** de un renglón de la lista de compras simple
/// (decisión del dueño, 11/dic/2026; migración `20261175`; especificación,
/// sección 19): sirven para comparar el mismo producto entre tiendas y «por
/// kilo» o «por litro».
///
/// - **Tienda:** de 1 a 60 caracteres, sin caracteres de control ni invisibles
///   (las mismas reglas del servidor). El servidor distingue «Bodega» de
///   «bodega»; la app **compara** con [claveDeTienda] y, al capturar, reutiliza
///   la escritura ya usada ([tiendaCanonica]).
/// - **Unidad:** conjunto cerrado de trece ([UnidadCompra]). Solo `kg`↔`g` y
///   `l`↔`ml` se convierten; el resto se compara dentro de la misma unidad.
/// - Nada de aquí llega a la voz, a la IA, a la bitácora ni a Finanzas (D3, D6).
library;

import 'dinero.dart';
import 'presupuesto_simple.dart'
    show
        ErrorPresupuestoSimple,
        claveDeNombre,
        limpiarNombre,
        quitarMarcasEInvisibles,
        recortarEspacios,
        tieneCaracterVisible,
        tieneInvisibles;

/// Largo máximo de la tienda (igual que `ali_lista_simple.comercio`).
const int maxComercio = 60;

/// Con qué se puede convertir una unidad.
enum FamiliaUnidad {
  /// `kg` y `g` (1 kg = 1000 g).
  masa,

  /// `l` y `ml` (1 l = 1000 ml).
  volumen,

  /// Sin conversión: solo se compara dentro de la misma unidad.
  otra,
}

/// Las trece unidades que acepta el servidor (migración `20261176`).
enum UnidadCompra {
  kg('kg', 'Kilo (kg)', 'kg', 'kg', FamiliaUnidad.masa, 1000),
  g('g', 'Gramo (g)', 'g', 'g', FamiliaUnidad.masa, 1),
  l('l', 'Litro (l)', 'l', 'l', FamiliaUnidad.volumen, 1000),
  ml('ml', 'Mililitro (ml)', 'ml', 'ml', FamiliaUnidad.volumen, 1),
  pieza('pieza', 'Pieza', 'pieza', 'piezas', FamiliaUnidad.otra, 1),
  paquete('paquete', 'Paquete', 'paquete', 'paquetes', FamiliaUnidad.otra, 1),
  caja('caja', 'Caja', 'caja', 'cajas', FamiliaUnidad.otra, 1),
  botella('botella', 'Botella', 'botella', 'botellas', FamiliaUnidad.otra, 1),
  lata('lata', 'Lata', 'lata', 'latas', FamiliaUnidad.otra, 1),
  docena('docena', 'Docena', 'docena', 'docenas', FamiliaUnidad.otra, 1),
  manojo('manojo', 'Manojo', 'manojo', 'manojos', FamiliaUnidad.otra, 1),
  bolsa('bolsa', 'Bolsa', 'bolsa', 'bolsas', FamiliaUnidad.otra, 1),
  rollo('rollo', 'Rollo', 'rollo', 'rollos', FamiliaUnidad.otra, 1);

  const UnidadCompra(
    this.codigo,
    this.nombre,
    this.singular,
    this.plural,
    this.familia,
    this.factorABase,
  );

  /// Lo que se manda al servidor (`p_unidad`), en minúsculas.
  final String codigo;

  /// Cómo se ofrece en el selector.
  final String nombre;
  final String singular;
  final String plural;
  final FamiliaUnidad familia;

  /// Cuántas unidades base (g o ml) vale una de esta unidad; 1 si no convierte.
  final int factorABase;

  /// Las que se pueden convertir a kilo o a litro.
  bool get seConvierte => familia != FamiliaUnidad.otra;

  /// «2.5 kg», «1 pieza», «3 piezas».
  String etiquetaCantidad(int cantidadMilesimas) =>
      '${cantidadATexto(cantidadMilesimas)} '
      '${cantidadMilesimas == milesimasPorUnidad ? singular : plural}';

  /// La unidad de [codigo] (minúsculas y sin espacios de sobra), o `null` si
  /// es `null`, está vacío o no es de las trece.
  static UnidadCompra? deCodigo(String? codigo) {
    if (codigo == null) return null;
    final c = codigo.trim().toLowerCase();
    for (final u in values) {
      if (u.codigo == c) return u;
    }
    return null;
  }
}

/// Valida y limpia una tienda: recorta y junta espacios. `null` se queda
/// `null`. Un texto vacío o solo espacios **no** es nulo: se rechaza (como el
/// servidor); quien captura manda `null` si no escribió nada.
String? validarComercio(String? comercio) {
  if (comercio == null) return null;
  // Control e invisibles se revisan antes de juntar espacios (como el servidor
  // distingue un tabulador entre palabras de una campana o un cero de ancho).
  if (tieneInvisibles(comercio)) {
    throw const ErrorPresupuestoSimple(
      'La tienda no lleva caracteres de control ni invisibles.',
    );
  }
  final limpio = recortarEspacios(limpiarNombre(comercio));
  if (limpio.isEmpty || !tieneCaracterVisible(limpio)) {
    throw const ErrorPresupuestoSimple(
      'Escribe el nombre de la tienda o déjalo sin indicar.',
    );
  }
  if (limpio.length > maxComercio) {
    throw const ErrorPresupuestoSimple(
      'La tienda es de hasta $maxComercio caracteres.',
    );
  }
  return limpio;
}

/// Lo que escribió la persona → tienda o `null` si lo dejó vacío (la app manda
/// `null`, nunca `''`). Lanza si lo escrito no vale.
String? tiendaOpcional(String? escrito) {
  if (escrito == null || escrito.trim().isEmpty) return null;
  return validarComercio(escrito);
}

/// Tienda sin mayúsculas, acentos ni espacios de sobra, para comparar:
/// «Bodega», «bodega » y «BODEGÁ» son la misma.
String claveDeTienda(String tienda) =>
    claveDeNombre(quitarMarcasEInvisibles(tienda));

/// Tienda con la escritura que ya se usó, si [escrita] es la misma que alguna
/// de [usadas] (sin importar mayúsculas ni acentos); si no, la escrita
/// limpia. Así el servidor, que distingue mayúsculas, no parte una tienda en dos.
String tiendaCanonica(String escrita, Iterable<String> usadas) {
  final limpia = validarComercio(escrita)!;
  final k = claveDeTienda(limpia);
  for (final u in usadas) {
    if (claveDeTienda(u) == k) return u;
  }
  return limpia;
}
