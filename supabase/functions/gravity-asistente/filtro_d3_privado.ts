// Filtro D3 del servidor para datos de ubicación y de la bici (defensa adicional; spec de Hábitos · bicicleta, 7.3).
// Sin Deno, sin red y sin importar nada: es una función pura, y por eso es el ÚNICO archivo de esta función que
// puede nombrar estos temas (las guardias de la app lo exceptúan por nombre y vigilan que siga puro).
//
// Regla: una petición que traiga una de estas claves, a cualquier profundidad, se rechaza de plano. No se arma
// contexto, no se llama al proveedor, no se registra nada de su contenido ni se repite en el error. La app nunca
// manda estas claves (guardia de la app); esto es la segunda puerta, por si alguna versión futura o un cliente
// ajeno las manda. Lo que sí pueda llegar escrito a mano en un mensaje lo oculta `redactar` (contexto.ts).

/** Claves (en minúsculas y sin acentos) que no pueden llegar al asistente. Incluye las de la guardia de la app. */
export const CLAVES_DE_LA_BICI: ReadonlySet<string> = new Set([
  "ruta",
  "lat",
  "lon",
  "lng",
  "latitud",
  "longitud",
  "traza",
  "trazo",
  "contacto",
  "telefono",
  "domicilio",
  "direccion",
  "distancia",
  "salida",
  "odometro",
  "kilometraje",
  "bicicleta",
  "bici",
  "entrenamiento",
  "molestia",
  // Ubicación en general (D3: la ubicación nunca va a la IA en la nube).
  "ubicacion",
  "coordenada",
  "gps",
]);

/** Tope de profundidad y de claves revisadas: una carga más grande que cualquier petición legítima se rechaza. */
const MAX_PROFUNDIDAD = 20;
const MAX_CLAVES = 10_000;

/** Partes de una clave: `lat_e5` → [lat, e5]; `rutaFavorita` → [ruta, favorita]; `TELÉFONO` → [telefono]. */
function partesDeLaClave(clave: string): string[] {
  return clave
    .normalize("NFD")
    .replace(/[̀-ͯ]/g, "")
    .replace(/([a-z0-9])([A-Z])/g, "$1 $2")
    .toLowerCase()
    .split(/[^a-z0-9]+/)
    .filter(Boolean);
}

/** ¿Esta clave nombra algo de la bici o de ubicación? Cubre mayúsculas, acentos, plurales y sufijos (`lat_e5`, `ruta_id`). */
export function esClaveDeLaBici(clave: string): boolean {
  return partesDeLaClave(clave).some((p) => CLAVES_DE_LA_BICI.has(p) || (p.endsWith("s") && CLAVES_DE_LA_BICI.has(p.slice(0, -1))));
}

/**
 * `true` si [valor] (el cuerpo de la petición) lleva, a cualquier profundidad, una clave de la bici o de ubicación.
 * Solo revisa CLAVES: los textos que escribe la persona los limpia `redactar`. Una carga demasiado profunda o
 * demasiado grande también da `true` (no es una petición normal).
 */
export function tieneClaveDeLaBici(valor: unknown): boolean {
  let revisadas = 0;
  const ver = (v: unknown, nivel: number): boolean => {
    if (v === null || typeof v !== "object") return false;
    if (nivel > MAX_PROFUNDIDAD) return true;
    if (Array.isArray(v)) return v.some((x) => ver(x, nivel + 1));
    for (const [k, x] of Object.entries(v as Record<string, unknown>)) {
      if (++revisadas > MAX_CLAVES) return true;
      if (esClaveDeLaBici(k) || ver(x, nivel + 1)) return true;
    }
    return false;
  };
  return ver(valor, 0);
}
