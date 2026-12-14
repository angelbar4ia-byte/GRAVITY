/// Léxico fijo del intérprete de voz: verbos, separadores, palabras de relleno
/// y sinónimos base de categorías (spec fase-8 registro por voz, 4.3 y 4.4).
///
/// Todo en minúsculas y sin acentos (la forma de [normalizarTexto]). Son
/// constantes: no hay estado ni texto de la persona.
library;

/// Verbos de gasto («gasté», «pagué», «compré», «me cobraron», «me costó»).
const Set<String> verbosDeGasto = {
  'gaste', 'gastamos', 'pague', 'pagamos', 'compre', 'compramos', 'cobraron',
  'costo', 'saque', 'gasto', //
};

/// Verbos de ingreso extra («me pagaron», «me depositaron», «recibí»).
const Set<String> verbosDeIngreso = {
  'pagaron', 'depositaron', 'recibi', 'cayeron', 'cayo', 'recibimos', //
};

/// Verbos de lo que **no** se registra por voz todavía (4.3).
const Set<String> verbosNoSoportados = {
  'deposite', 'retire', 'transferi', 'transferimos', 'transferencia', //
};

/// Palabras tras «pagué» que lo vuelven un pago de deuda, no un gasto.
const Set<String> palabrasDePagoDeDeuda = {
  'tarjeta', 'prestamo', 'deuda', 'credito', 'hipoteca', //
};

/// Verbos para anular el último movimiento.
const Set<String> verbosDeAnular = {
  'borra',
  'borrar',
  'anula',
  'anular',
  'elimina',
  'eliminar',
  'quita',
  'quitar',
};

/// Separadores entre movimientos (solo cuentan si lo que sigue tiene monto).
const Set<String> separadores = {
  'y', 'luego', 'despues', 'tambien', 'mas', ',', //
};

/// Artículos y preposiciones que no son concepto.
const Set<String> palabrasDeRelleno = {
  'de',
  'del',
  'en',
  'el',
  'la',
  'los',
  'las',
  'un',
  'una',
  'por',
  'para',
  'con',
  'me', 'mi', 'mis', 'que', 'a', 'al', 'ya', 'se', 'lo', 'le', 'algo', 'eso',
  'es', 'fue', 'son', 'fueron', 'unos', 'unas', 'su', 'sus', ':', //
};

/// Preposiciones que abren una cuenta («con la Nu», «en efectivo»).
const Set<String> marcadoresDeCuenta = {
  'con', 'en', 'de', 'del', 'desde', 'por', //
};

/// Artículos y palabras que se saltan antes del nombre de una cuenta.
const Set<String> articulos = {
  'la',
  'el',
  'los',
  'las',
  'mi',
  'mis',
  'su',
  'un',
  'una',
};

/// Palabras que acompañan al nombre de una cuenta sin ser parte de él.
const Set<String> palabrasDeCuenta = {'cuenta', 'tarjeta'};

/// Tiendas genéricas: «en el súper: …» abre un ticket.
const Set<String> tiendasGenericas = {
  'super', 'supermercado', 'tienda', 'mercado', 'bodega', 'abarrotes', //
};

/// Ordinales para «la primera», «quita el segundo».
const Map<String, int> ordinales = {
  'primero': 1, 'primera': 1, 'segundo': 2, 'segunda': 2, 'tercero': 3,
  'tercera': 3, 'cuarto': 4, 'cuarta': 4, 'quinto': 5, 'quinta': 5,
  'sexto': 6, 'sexta': 6, 'septimo': 7, 'septima': 7, 'octavo': 8,
  'octava': 8, //
};

/// Máximo de movimientos por frase (4.5, regla 6).
const int maximoDeMovimientosPorFrase = 8;

/// Sinónimo base → (categoría, subcategoría) de la plantilla de 5.2. Los
/// nombres se buscan en el árbol del hogar sin acentos; la subcategoría basta
/// con que **empiece** igual. Si el hogar cambió el árbol y no los encuentra,
/// el sinónimo no aplica.
const Map<String, (String, String)> sinonimosDeCategoria = {
  // Transporte
  'gasolina': ('transporte', 'combustible'),
  'gasolinera': ('transporte', 'combustible'),
  'diesel': ('transporte', 'combustible'),
  'combustible': ('transporte', 'combustible'),
  'estacionamiento': ('transporte', 'estacionamiento'),
  'parquimetro': ('transporte', 'estacionamiento'),
  'peaje': ('transporte', 'estacionamiento'),
  'caseta': ('transporte', 'estacionamiento'),
  'uber': ('transporte', 'taxi'),
  'didi': ('transporte', 'taxi'),
  'taxi': ('transporte', 'taxi'),
  'camion': ('transporte', 'transporte publico'),
  'metro': ('transporte', 'transporte publico'),
  // Alimentación
  'tortilla': ('alimentacion', 'panaderia'),
  'tortilleria': ('alimentacion', 'panaderia'),
  'pan': ('alimentacion', 'panaderia'),
  'bolillo': ('alimentacion', 'panaderia'),
  'panaderia': ('alimentacion', 'panaderia'),
  'leche': ('alimentacion', 'lacteos'),
  'huevo': ('alimentacion', 'lacteos'),
  'queso': ('alimentacion', 'lacteos'),
  'yogurt': ('alimentacion', 'lacteos'),
  'taco': ('alimentacion', 'comidas fuera'),
  'pizza': ('alimentacion', 'comidas fuera'),
  'hamburguesa': ('alimentacion', 'comidas fuera'),
  'restaurante': ('alimentacion', 'comidas fuera'),
  'super': ('alimentacion', 'despensa'),
  'supermercado': ('alimentacion', 'despensa'),
  'despensa': ('alimentacion', 'despensa'),
  'abarrotes': ('alimentacion', 'despensa'),
  'comida': ('alimentacion', 'despensa'),
  'verdura': ('alimentacion', 'frutas'),
  'fruta': ('alimentacion', 'frutas'),
  'carne': ('alimentacion', 'carnes'),
  // Vivienda
  'luz': ('vivienda y servicios', 'luz'),
  'electricidad': ('vivienda y servicios', 'luz'),
  'internet': ('vivienda y servicios', 'internet'),
  'renta': ('vivienda y servicios', 'renta'),
  // Hijos
  'panal': ('hijos y familia', 'panales'),
  // Limpieza
  'limpieza': ('limpieza y mantenimiento del hogar', 'productos de limpieza'),
  'detergente': ('limpieza y mantenimiento del hogar', 'productos de limpieza'),
  'jabon': ('limpieza y mantenimiento del hogar', 'productos de limpieza'),
  'cloro': ('limpieza y mantenimiento del hogar', 'productos de limpieza'),
  // Salud
  'medicina': ('salud', 'medicinas'),
  'farmacia': ('salud', 'medicinas'),
  'doctor': ('salud', 'consultas'),
  'consulta': ('salud', 'consultas'),
  'dentista': ('salud', 'dental'),
  // Cuidado personal
  'tinte': ('cuidado personal', 'estetica'),
  'peluqueria': ('cuidado personal', 'estetica'),
  'estetica': ('cuidado personal', 'estetica'),
  'corte': ('cuidado personal', 'estetica'),
  // Otros
  'cine': ('entretenimiento', 'cine'),
  'netflix': ('entretenimiento', 'streaming'),
  'spotify': ('entretenimiento', 'streaming'),
  'ropa': ('vestimenta', 'ropa'),
  'zapato': ('vestimenta', 'calzado'),
  'calzado': ('vestimenta', 'calzado'),
  'veterinario': ('mascotas', 'veterinario'),
  'croqueta': ('mascotas', 'alimento'),
  'colegiatura': ('educacion', 'colegiaturas'),
  'regalo': ('regalos, donativos y eventos', 'regalos'),
};

/// Formas con las que se busca una palabra en las tablas (ella misma, sin «s»
/// y sin «es» finales): «tortillas» → «tortilla», «panales» → «panal».
List<String> formasDeBusqueda(String w) => [
  w,
  if (w.length > 3 && w.endsWith('es')) w.substring(0, w.length - 2),
  if (w.length > 2 && w.endsWith('s')) w.substring(0, w.length - 1),
];
