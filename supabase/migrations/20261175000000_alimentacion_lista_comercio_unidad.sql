-- =============================================================================
-- GRAVITY · Alimentación · Lista de compras simple: tienda/comercio y unidad (opcionales)
-- =============================================================================
-- Decisión del dueño (11/dic/2026), pregunta 18-A y 18-B de docs/specs/fase-8-alimentacion-presupuesto-simple.md: para que «Precios de lo que
-- compras» compare el MISMO producto entre tiendas y «por kilo», cada renglón de `ali_lista_simple` puede llevar, sin obligación:
--   · `comercio` : dónde se compró o se piensa comprar. Texto libre corto: 1 a 60 caracteres, recortado, espacios juntos, sin caracteres de
--                  control ni invisibles de formato (ceros de ancho, marcas de dirección).
--   · `unidad`   : la unidad en que está el PRECIO y la CANTIDAD del renglón (precio por kilo, por pieza...). CONJUNTO CERRADO de códigos:
--                  kg, g, l, ml, pieza, paquete, caja, botella, lata, docena.
-- Por qué un conjunto cerrado y no texto: (1) comparar «por kilo» exige que «kg», «Kg.» y «kilo» sean lo mismo y que «g» se pueda convertir;
-- un texto libre obligaría a adivinar. (2) Lo cerrado no guarda texto libre de nadie ni es un lugar para escribir datos personales.
-- (3) Agregar una unidad después es una migración de una línea (el CHECK); quitar una en uso, no. La app muestra los nombres en español.
-- Si el dueño pide otra unidad (por ejemplo «manojo»), se agrega en una migración nueva.
--
-- Qué NO cambia: RLS (lectura de la lista como hasta hoy: dueño, pareja, maestra y familiar con Papá conectado; escritura solo por RPC; nadie ve
-- más de lo que veía), grants de la tabla, cuota de filas, bitácora (sigue sin haberla en Alimentación, D20), `ali_registrar_lote_simple`,
-- `ali_vincular_lote_simple`, `ali_regresar_item_simple` y las funciones de resumen: el comercio y la unidad NO viajan a Finanzas, ni a avisos, ni a
-- la IA ni a las bocinas (D3, D6). Las filas que ya existen quedan con ambos campos en NULL y siguen valiendo.
--
-- Qué cambia (firmas con parámetros NUEVOS AL FINAL y con valor por omisión; los cuerpos JSON que ya manda la cola siguen funcionando):
--   ali_agregar_item_simple  + p_comercio, p_unidad
--   ali_editar_item_simple   + p_comercio, p_unidad, p_quitar_comercio, p_quitar_unidad
--   ali_marcar_item_simple   + p_comercio, p_unidad, p_quitar_comercio, p_quitar_unidad   (el comercio se conoce AL COMPRAR)
-- Contrato de los campos nuevos (igual en las tres):
--   · nulo = «no lo digo» (al agregar queda vacío; al editar o marcar se conserva el valor que ya tenía el renglón);
--   · un texto vacío o solo espacios NO es nulo: 22023 (la app manda nulo, o p_quitar_* = true para vaciarlo);
--   · p_quitar_* = true junto con un valor del mismo campo: 22023 (una cosa o la otra);
--   · comercio inválido (más de 60, control o invisibles): 22023; unidad fuera del conjunto: 22023. La unidad se acepta en mayúsculas o con espacios
--     alrededor y se guarda en minúsculas.
--   · un comprado no cambia de comercio ni de unidad (como no cambia de precio): se regresa a pendiente primero. El reintento de la cola del mismo
--     «marcar» con los mismos datos devuelve el renglón con ya_estaba = true; con otro comercio o unidad, 22023 «ya está comprado».
-- Las respuestas ya devolvían la fila completa (`to_jsonb`): ahora traen también `comercio` y `unidad` (nulos si no hay).
-- Migración nueva, hacia adelante: no edita ninguna anterior. Sin secretos ni datos reales.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Columnas y reglas
-- -----------------------------------------------------------------------------
alter table public.ali_lista_simple
  add column comercio text,
  add column unidad   text;

alter table public.ali_lista_simple
  add constraint ali_lista_simple_comercio_valido check (
    comercio is null
    or (char_length(comercio) between 1 and 60 and comercio = btrim(comercio)
        and comercio !~ '[[:cntrl:]\u200B-\u200F\u2028-\u202E\u2060-\u2064\uFEFF]')),
  add constraint ali_lista_simple_unidad_valida check (
    unidad is null or unidad in ('kg', 'g', 'l', 'ml', 'pieza', 'paquete', 'caja', 'botella', 'lata', 'docena'));

comment on column public.ali_lista_simple.comercio is
  'Tienda o comercio donde se compró o se piensa comprar (opcional; 1 a 60 caracteres sin control). Solo sirve para comparar precios del mismo producto. Nunca va a Finanzas, a la IA, a la voz ni a bitácoras (D3, D6).';
comment on column public.ali_lista_simple.unidad is
  'Unidad del precio y de la cantidad del renglón (opcional): kg, g, l, ml, pieza, paquete, caja, botella, lata o docena. Conjunto cerrado para poder comparar «por kilo».';

-- -----------------------------------------------------------------------------
-- 2. Validadores internos (nulo -> nulo; vacío o inválido -> 22023)
-- -----------------------------------------------------------------------------
create function public.ali8s_normalizar_comercio(p_comercio text)
returns text
language plpgsql immutable
set search_path = ''
as $$
declare
  v_c text;
begin
  if p_comercio is null then
    return null;
  end if;
  v_c := btrim(regexp_replace(p_comercio, '[[:space:]]+', ' ', 'g'));
  if char_length(v_c) = 0 then
    raise exception using errcode = '22023', message = 'Escribe el nombre de la tienda o déjalo sin indicar.';
  end if;
  if char_length(v_c) > 60 then
    raise exception using errcode = '22023', message = 'La tienda es de hasta 60 caracteres.';
  end if;
  if v_c ~ '[[:cntrl:]\u200B-\u200F\u2028-\u202E\u2060-\u2064\uFEFF]' then
    raise exception using errcode = '22023', message = 'La tienda no lleva caracteres de control ni invisibles.';
  end if;
  return v_c;
end
$$;
comment on function public.ali8s_normalizar_comercio(text) is 'Comercio de un renglón: nulo se queda nulo; recorta y junta espacios; 1 a 60 caracteres; sin control ni invisibles (22023). Interna.';

create function public.ali8s_normalizar_unidad(p_unidad text)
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
  if v_u not in ('kg', 'g', 'l', 'ml', 'pieza', 'paquete', 'caja', 'botella', 'lata', 'docena') then
    raise exception using errcode = '22023', message = 'La unidad debe ser kg, g, l, ml, pieza, paquete, caja, botella, lata o docena.';
  end if;
  return v_u;
end
$$;
comment on function public.ali8s_normalizar_unidad(text) is 'Unidad de un renglón: nulo se queda nulo; minúsculas y recortada; solo kg, g, l, ml, pieza, paquete, caja, botella, lata o docena (22023). Interna.';

-- -----------------------------------------------------------------------------
-- 3. Guardia de la lista: un comprado no cambia de comercio ni de unidad
-- -----------------------------------------------------------------------------
-- Mismo cuerpo que 20261170 (security definer, un solo cambio): las dos ramas de «nada cambia» también miran comercio y unidad.
create or replace function public.ali8s_lista_guardia()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    if new.comprado or new.movimiento_id is not null then
      raise exception using errcode = '42501', message = 'Un producto nuevo entra como pendiente.';
    end if;
    return new;
  end if;
  if tg_op = 'DELETE' then
    if old.comprado then
      raise exception using errcode = '42501', message = 'Un producto comprado no se borra: se regresa a pendiente o se corrige en Finanzas con una anulación.';
    end if;
    return old;
  end if;
  if new.id is distinct from old.id or new.hogar_id is distinct from old.hogar_id or new.agregado_por is distinct from old.agregado_por
     or new.agregado_en is distinct from old.agregado_en or new.semana is distinct from old.semana then
    raise exception using errcode = '42501', message = 'Quién agregó el producto, cuándo y su semana no cambian.';
  end if;
  if old.movimiento_id is not null then
    -- Única salida: el movimiento fue ANULADO en Finanzas y lo único que cambia es que el renglón lo suelta (sigue comprado, con su precio y su fecha).
    if new.movimiento_id is null
       and exists (select 1 from public.fin_movimientos a where a.hogar_id = old.hogar_id and a.anula_a = old.movimiento_id)
       and new.nombre = old.nombre and new.cantidad_milesimas = old.cantidad_milesimas
       and new.precio_unitario_centavos is not distinct from old.precio_unitario_centavos
       and new.comercio is not distinct from old.comercio and new.unidad is not distinct from old.unidad
       and new.comprado and new.comprado_en is not distinct from old.comprado_en and new.comprado_por is not distinct from old.comprado_por then
      return new;
    end if;
    raise exception using errcode = '42501', message = 'Esta compra ya está en Finanzas: se corrige allá con una anulación.';
  end if;
  if old.comprado then
    if new.comprado then
      -- Solo puede recibir su movimiento; nada más cambia.
      if new.nombre is distinct from old.nombre or new.cantidad_milesimas is distinct from old.cantidad_milesimas
         or new.precio_unitario_centavos is distinct from old.precio_unitario_centavos
         or new.comercio is distinct from old.comercio or new.unidad is distinct from old.unidad
         or new.comprado_en is distinct from old.comprado_en or new.comprado_por is distinct from old.comprado_por then
        raise exception using errcode = '42501', message = 'Un producto comprado no se edita: regrésalo a pendiente primero.';
      end if;
    elsif new.movimiento_id is not null then
      raise exception using errcode = '42501', message = 'Un pendiente no lleva movimiento.';
    end if;
  elsif new.movimiento_id is not null then
    raise exception using errcode = '42501', message = 'Un pendiente no lleva movimiento.';
  end if;
  return new;
end
$$;
comment on function public.ali8s_lista_guardia() is
  'Trigger de ali_lista_simple: transiciones permitidas. Con movimiento nada cambia, salvo que ese movimiento tenga una anulación en Finanzas: entonces solo puede quedar sin movimiento '
  '(desligado), sin tocar nombre, cantidad, precio, comercio, unidad ni los datos de la compra. Un comprado no cambia de comercio ni de unidad. Interna.';

-- -----------------------------------------------------------------------------
-- 4. Las tres funciones de escritura (se reemplazan: la firma crece, así que se quita la anterior para no dejar sobrecargas)
-- -----------------------------------------------------------------------------
drop function public.ali_agregar_item_simple(uuid, uuid, text, integer, bigint, date, timestamptz);
drop function public.ali_editar_item_simple(uuid, text, integer, bigint, boolean);
drop function public.ali_marcar_item_simple(uuid, bigint, integer, timestamptz);

create function public.ali_agregar_item_simple(
  p_hogar_id uuid, p_id uuid, p_nombre text, p_cantidad_milesimas integer, p_precio_unitario_centavos bigint default null,
  p_semana date default null, p_agregado_en timestamptz default null, p_comercio text default null, p_unidad text default null)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  v_persona  uuid := public.persona_actual();
  v_hoy      date := public.ali8s_hoy();
  v_nombre   text;
  v_comercio text;
  v_unidad   text;
  v_en       timestamptz;
  v_semana   date;
  v_previo   public.ali_lista_simple%rowtype;
  v_fila     public.ali_lista_simple%rowtype;
begin
  if v_persona is null then
    raise exception using errcode = '42501', message = 'Se necesita una sesión.';
  end if;
  if not public.ali_puede_simple(p_hogar_id, 'agregar') then
    raise exception using errcode = '42501', message = 'Tu cuenta no agrega productos a la lista.';
  end if;
  if p_id is null then
    raise exception using errcode = '22023', message = 'El producto necesita un id.';
  end if;
  v_nombre := public.ali8s_validar_item(p_nombre, p_cantidad_milesimas, p_precio_unitario_centavos);
  v_comercio := public.ali8s_normalizar_comercio(p_comercio);
  v_unidad := public.ali8s_normalizar_unidad(p_unidad);
  v_en := public.ali8s_validar_momento(p_agregado_en);
  v_semana := coalesce(p_semana, date_trunc('week', (v_en at time zone 'America/Mexico_City'))::date);
  if extract(isodow from v_semana) <> 1 then
    raise exception using errcode = '22023', message = 'La semana empieza en lunes.';
  end if;
  if v_semana < v_hoy - 400 or v_semana > v_hoy + 400 then
    raise exception using errcode = '22023', message = 'La semana está fuera de lo permitido (alrededor de un año de hoy).';
  end if;

  -- Idempotente por id (cola sin conexión): el reintento de quien lo agregó devuelve el renglón. El mismo id de otra persona u otro hogar se rechaza.
  select * into v_previo from public.ali_lista_simple i where i.id = p_id;
  if found then
    if v_previo.hogar_id <> p_hogar_id or v_previo.agregado_por <> v_persona then
      raise exception using errcode = '23505', message = 'El identificador del producto ya está en uso.';
    end if;
    return to_jsonb(v_previo) || jsonb_build_object('ya_estaba', true);
  end if;

  insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, precio_unitario_centavos, comercio, unidad, agregado_por, agregado_en)
  values (p_id, p_hogar_id, v_semana, v_nombre, p_cantidad_milesimas, p_precio_unitario_centavos, v_comercio, v_unidad, v_persona, v_en)
  returning * into v_fila;
  return to_jsonb(v_fila) || jsonb_build_object('ya_estaba', false);
end
$$;
comment on function public.ali_agregar_item_simple(uuid, uuid, text, integer, bigint, date, timestamptz, text, text) is
  'Agrega un producto pendiente a la lista del hogar. p_id lo genera el dispositivo (idempotente: el reintento de quien lo agregó devuelve el renglón con ya_estaba = true; el id '
  'de otra persona u otro hogar da 23505). Quién lo agrega lo pone el servidor. Nombre de 1 a 80 (se recorta y se juntan espacios), cantidad 1 a 9999999 milésimas, precio nulo o '
  '1 a 10000000 centavos; p_semana es un lunes (por omisión, el de p_agregado_en, que va de 90 días atrás a un día adelante). p_comercio (nulo o 1 a 60 caracteres sin control) y '
  'p_unidad (nula o kg, g, l, ml, pieza, paquete, caja, botella, lata, docena): opcionales; un texto vacío es 22023. Dueño, pareja y familiar con Papá conectado; '
  'cuidadora, Casa y maestra: 42501. Tope de 20 000 renglones por hogar (54000).';

create function public.ali_editar_item_simple(
  p_id uuid, p_nombre text default null, p_cantidad_milesimas integer default null, p_precio_unitario_centavos bigint default null,
  p_quitar_precio boolean default false, p_comercio text default null, p_unidad text default null,
  p_quitar_comercio boolean default false, p_quitar_unidad boolean default false)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  v_persona  uuid := public.persona_actual();
  v_i        public.ali_lista_simple%rowtype;
  v_nombre   text;
  v_cant     integer;
  v_precio   bigint;
  v_comercio text;
  v_unidad   text;
  v_fila     public.ali_lista_simple%rowtype;
begin
  if v_persona is null then
    raise exception using errcode = '42501', message = 'Se necesita una sesión.';
  end if;
  select * into v_i from public.ali_lista_simple i where i.id = p_id for update;
  if not found or not public.ali_puede_simple(v_i.hogar_id, 'ver_lista') then
    raise exception using errcode = 'P0002', message = 'El producto no existe.';
  end if;
  if not (public.ali_puede_simple(v_i.hogar_id, 'marcar')
          or (public.ali_puede_simple(v_i.hogar_id, 'agregar') and v_i.agregado_por = v_persona)) then
    raise exception using errcode = '42501', message = 'Tu cuenta solo edita los productos que agregó.';
  end if;
  if v_i.comprado then
    raise exception using errcode = '22023', message = 'Un producto comprado no se edita: regrésalo a pendiente primero.';
  end if;
  if p_quitar_precio and p_precio_unitario_centavos is not null then
    raise exception using errcode = '22023', message = 'Indica un precio o quítalo, no las dos cosas.';
  end if;
  if (p_quitar_comercio and p_comercio is not null) or (p_quitar_unidad and p_unidad is not null) then
    raise exception using errcode = '22023', message = 'Indica la tienda o la unidad, o quítalas; no las dos cosas.';
  end if;
  v_cant := coalesce(p_cantidad_milesimas, v_i.cantidad_milesimas);
  v_precio := case when p_quitar_precio then null else coalesce(p_precio_unitario_centavos, v_i.precio_unitario_centavos) end;
  v_nombre := public.ali8s_validar_item(coalesce(p_nombre, v_i.nombre), v_cant, v_precio);
  v_comercio := case when p_quitar_comercio then null else coalesce(public.ali8s_normalizar_comercio(p_comercio), v_i.comercio) end;
  v_unidad := case when p_quitar_unidad then null else coalesce(public.ali8s_normalizar_unidad(p_unidad), v_i.unidad) end;
  update public.ali_lista_simple
     set nombre = v_nombre, cantidad_milesimas = v_cant, precio_unitario_centavos = v_precio, comercio = v_comercio, unidad = v_unidad
   where id = v_i.id returning * into v_fila;
  return to_jsonb(v_fila);
end
$$;
comment on function public.ali_editar_item_simple(uuid, text, integer, bigint, boolean, text, text, boolean, boolean) is
  'Edita un producto PENDIENTE (nombre, cantidad, precio, tienda, unidad; p_quitar_precio, p_quitar_comercio y p_quitar_unidad los dejan vacíos; nulo conserva lo que había). '
  'Dueño y pareja cualquiera; el familiar con Papá conectado solo los que él agregó (42501 si no). P0002 si no existe o tu cuenta no lo lee; 22023 si está comprado, los valores no valen '
  '(tienda de más de 60, con control, vacía; unidad fuera de kg, g, l, ml, pieza, paquete, caja, botella, lata, docena) o se pide poner y quitar lo mismo.';

create function public.ali_marcar_item_simple(
  p_id uuid, p_precio_unitario_centavos bigint default null, p_cantidad_milesimas integer default null, p_comprado_en timestamptz default null,
  p_comercio text default null, p_unidad text default null, p_quitar_comercio boolean default false, p_quitar_unidad boolean default false)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  v_persona  uuid := public.persona_actual();
  v_i        public.ali_lista_simple%rowtype;
  v_precio   bigint;
  v_cant     integer;
  v_comercio text;
  v_unidad   text;
  v_en       timestamptz;
  v_fila     public.ali_lista_simple%rowtype;
begin
  if v_persona is null then
    raise exception using errcode = '42501', message = 'Se necesita una sesión.';
  end if;
  select * into v_i from public.ali_lista_simple i where i.id = p_id for update;
  if not found or not public.ali_puede_simple(v_i.hogar_id, 'ver_lista') then
    raise exception using errcode = 'P0002', message = 'El producto no existe.';
  end if;
  if not public.ali_puede_simple(v_i.hogar_id, 'marcar') then
    raise exception using errcode = '42501', message = 'Tu cuenta no marca productos como comprados.';
  end if;
  if (p_quitar_comercio and p_comercio is not null) or (p_quitar_unidad and p_unidad is not null) then
    raise exception using errcode = '22023', message = 'Indica la tienda o la unidad, o quítalas; no las dos cosas.';
  end if;
  v_precio := coalesce(p_precio_unitario_centavos, v_i.precio_unitario_centavos);
  v_cant := coalesce(p_cantidad_milesimas, v_i.cantidad_milesimas);
  perform public.ali8s_validar_item(v_i.nombre, v_cant, v_precio);
  v_comercio := case when p_quitar_comercio then null else coalesce(public.ali8s_normalizar_comercio(p_comercio), v_i.comercio) end;
  v_unidad := case when p_quitar_unidad then null else coalesce(public.ali8s_normalizar_unidad(p_unidad), v_i.unidad) end;
  if v_i.comprado then
    -- Reintento de la cola: mismo comprador y mismos datos devuelven el renglón; otra cosa es un conflicto.
    if v_i.comprado_por = v_persona and v_precio is not distinct from v_i.precio_unitario_centavos and v_cant = v_i.cantidad_milesimas
       and v_comercio is not distinct from v_i.comercio and v_unidad is not distinct from v_i.unidad
       and (p_comprado_en is null or p_comprado_en = v_i.comprado_en) then
      return to_jsonb(v_i) || jsonb_build_object('ya_estaba', true);
    end if;
    raise exception using errcode = '22023', message = 'El producto ya está comprado.';
  end if;
  v_en := public.ali8s_validar_momento(p_comprado_en);
  if v_en < v_i.agregado_en - interval '1 day' then
    raise exception using errcode = '22023', message = 'No se puede comprar un producto antes de haberlo agregado.';
  end if;
  update public.ali_lista_simple
     set comprado = true, comprado_en = v_en, comprado_por = v_persona,
         precio_unitario_centavos = v_precio, cantidad_milesimas = v_cant, comercio = v_comercio, unidad = v_unidad
   where id = v_i.id returning * into v_fila;
  return to_jsonb(v_fila) || jsonb_build_object('ya_estaba', false);
end
$$;
comment on function public.ali_marcar_item_simple(uuid, bigint, integer, timestamptz, text, text, boolean, boolean) is
  'Marca un producto como comprado; con precio, cantidad, tienda o unidad nuevos corrige lo que dice el ticket (nulo conserva lo que había; p_quitar_comercio y p_quitar_unidad lo vacían). '
  'p_comprado_en (hora del dispositivo, de 90 días atrás a un día adelante, no antes de que se agregara) decide la semana en que cuenta; nulo = ahora. Solo dueño y pareja (42501 el resto, '
  'incluida la maestra y el familiar). Idempotente para el mismo comprador con los mismos datos (ya_estaba = true); con otra tienda o unidad, 22023. Sin precio queda comprado sin precio '
  '(no suma). P0002 si no existe o tu cuenta no lo lee. No registra nada en Finanzas ni lleva la tienda a ningún otro lado.';

-- -----------------------------------------------------------------------------
-- 5. Privilegios (convención 12: la lista completa en cada grant; las firmas viejas ya no existen)
-- -----------------------------------------------------------------------------
revoke all on function public.ali8s_normalizar_comercio(text), public.ali8s_normalizar_unidad(text)
  from public, anon, authenticated, service_role;
revoke all on function public.ali_agregar_item_simple(uuid, uuid, text, integer, bigint, date, timestamptz, text, text),
  public.ali_editar_item_simple(uuid, text, integer, bigint, boolean, text, text, boolean, boolean),
  public.ali_marcar_item_simple(uuid, bigint, integer, timestamptz, text, text, boolean, boolean)
  from public, anon, authenticated, service_role;
grant execute on function public.ali_agregar_item_simple(uuid, uuid, text, integer, bigint, date, timestamptz, text, text),
  public.ali_editar_item_simple(uuid, text, integer, bigint, boolean, text, text, boolean, boolean),
  public.ali_marcar_item_simple(uuid, bigint, integer, timestamptz, text, text, boolean, boolean)
  to authenticated;
