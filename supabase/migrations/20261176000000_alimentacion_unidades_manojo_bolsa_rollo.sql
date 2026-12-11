-- =============================================================================
-- GRAVITY · Alimentación · Lista de compras simple: tres unidades más (manojo, bolsa, rollo)
-- =============================================================================
-- Decisión del dueño (11/dic/2026): el conjunto cerrado de `ali_lista_simple.unidad` (20261175) pasa de diez a TRECE códigos:
--   kg, g, l, ml, pieza, paquete, caja, botella, lata, docena, manojo, bolsa, rollo.
-- Es la migración de «una línea» prevista en la 20261175: el CHECK de la tabla y el validador interno `ali8s_normalizar_unidad` (los DOS únicos
-- lugares donde vive el conjunto; las funciones de escritura solo llaman al validador). Se amplía, no se estrecha: toda fila existente sigue valiendo.
--
-- Qué NO cambia: firmas (ninguna función se toca; solo se reemplaza el cuerpo del validador, que conserva firma, atributos y privilegios), RLS, grants,
-- guardia de la lista, cuota, bitácora y el contrato de los campos (nulo = no lo digo; vacío = 22023; mayúsculas y espacios alrededor se aceptan y se
-- guarda en minúsculas; «manojos», «Rollo!» y cualquier otra variante fuera del conjunto: 22023). Lo que SÍ cambia es el texto fijo del error de unidad
-- inválida, que lista las trece. Sin conversión: manojo, bolsa y rollo, como pieza o caja, son cada una su propio grupo para comparar precios.
-- Migración nueva, hacia adelante: no edita ninguna anterior. Sin secretos ni datos reales.
-- =============================================================================

-- 1. El CHECK de la tabla. Se reemplaza en una sola sentencia (sin ventana sin regla). Ampliar el conjunto no puede invalidar filas existentes.
alter table public.ali_lista_simple
  drop constraint ali_lista_simple_unidad_valida,
  add constraint ali_lista_simple_unidad_valida check (
    unidad is null
    or unidad in ('kg', 'g', 'l', 'ml', 'pieza', 'paquete', 'caja', 'botella', 'lata', 'docena', 'manojo', 'bolsa', 'rollo'));

comment on column public.ali_lista_simple.unidad is
  'Unidad del precio y de la cantidad del renglón (opcional): kg, g, l, ml, pieza, paquete, caja, botella, lata, docena, manojo, bolsa o rollo. Conjunto cerrado para poder comparar «por kilo».';

-- 2. El validador interno (misma firma y atributos; create or replace conserva los privilegios).
create or replace function public.ali8s_normalizar_unidad(p_unidad text)
returns text
language plpgsql immutable
set search_path = ''
as $$
declare
  v_u text;
begin
  if p_unidad is null then
    return null;
  end if;
  v_u := lower(btrim(p_unidad));
  if v_u not in ('kg', 'g', 'l', 'ml', 'pieza', 'paquete', 'caja', 'botella', 'lata', 'docena', 'manojo', 'bolsa', 'rollo') then
    raise exception using errcode = '22023', message = 'La unidad debe ser kg, g, l, ml, pieza, paquete, caja, botella, lata, docena, manojo, bolsa o rollo.';
  end if;
  return v_u;
end
$$;
comment on function public.ali8s_normalizar_unidad(text) is 'Unidad de un renglón: nulo se queda nulo; minúsculas y recortada; solo kg, g, l, ml, pieza, paquete, caja, botella, lata, docena, manojo, bolsa o rollo (22023). Interna.';

-- 3. Las descripciones de las tres funciones de escritura (solo el texto de ayuda; cuerpos y firmas intactos).
comment on function public.ali_agregar_item_simple(uuid, uuid, text, integer, bigint, date, timestamptz, text, text) is
  'Agrega un producto pendiente a la lista del hogar. p_id lo genera el dispositivo (idempotente: el reintento de quien lo agregó devuelve el renglón con ya_estaba = true; el id '
  'de otra persona u otro hogar da 23505). Quién lo agrega lo pone el servidor. Nombre de 1 a 80 (se recorta y se juntan espacios), cantidad 1 a 9999999 milésimas, precio nulo o '
  '1 a 10000000 centavos; p_semana es un lunes (por omisión, el de p_agregado_en, que va de 90 días atrás a un día adelante). p_comercio (nulo o 1 a 60 caracteres sin control) y '
  'p_unidad (nula o kg, g, l, ml, pieza, paquete, caja, botella, lata, docena, manojo, bolsa, rollo): opcionales; un texto vacío es 22023. Dueño, pareja y familiar con Papá conectado; '
  'cuidadora, Casa y maestra: 42501. Tope de 20 000 renglones por hogar (54000).';
comment on function public.ali_editar_item_simple(uuid, text, integer, bigint, boolean, text, text, boolean, boolean) is
  'Edita un producto PENDIENTE (nombre, cantidad, precio, tienda, unidad; p_quitar_precio, p_quitar_comercio y p_quitar_unidad los dejan vacíos; nulo conserva lo que había). '
  'Dueño y pareja cualquiera; el familiar con Papá conectado solo los que él agregó (42501 si no). P0002 si no existe o tu cuenta no lo lee; 22023 si está comprado, los valores no valen '
  '(tienda de más de 60, con control, vacía; unidad fuera de kg, g, l, ml, pieza, paquete, caja, botella, lata, docena, manojo, bolsa, rollo) o se pide poner y quitar lo mismo.';
