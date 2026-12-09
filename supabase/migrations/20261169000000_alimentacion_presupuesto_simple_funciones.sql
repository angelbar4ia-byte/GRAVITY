-- =============================================================================
-- GRAVITY · Alimentación · Presupuesto de comida simple (2.ª parte: funciones de servidor)
-- =============================================================================
-- Sigue a 20261168000000_alimentacion_presupuesto_simple_tablas.sql (tablas, RLS, guardias). Aquí vive TODA la escritura, que ninguna
-- tabla admite directo, y el cálculo que debe coincidir con paquetes/alimentacion_dominio (misma regla de redondeo R1, mismo umbral).
--
-- Funciones concedidas a authenticated (peticiones de documentación de la API; anon y service_role no ejecutan nada):
--   ali_fijar_monto_semanal(hogar, semana, centavos, persona?, umbral_pb?)        dueño y pareja (monto de la persona: solo ella)
--   ali_agregar_item_simple(hogar, id, nombre, cantidad, precio?, semana?, en?)   dueño, pareja y familiar con Papá conectado; idempotente por id
--   ali_editar_item_simple(id, nombre?, cantidad?, precio?, quitar_precio)         dueño y pareja cualquier pendiente; familiar los suyos
--   ali_borrar_item_simple(id)                                                    igual; solo pendientes
--   ali_marcar_item_simple(id, precio?, cantidad?, comprado_en?)                  dueño y pareja; idempotente en el reintento
--   ali_regresar_item_simple(id)                                                  dueño y pareja; no regresa si ya tiene movimiento
--   ali_vincular_lote_simple(hogar, movimiento, ids[])                            dueño y pareja: liga lo comprado al UN movimiento que la app registró
--   ali_resumen_presupuesto_simple(hogar, semana?, persona?)                      con cifras: dueño, pareja y maestra
--   ali_estado_presupuesto_simple(hogar, semana?, persona?)                       solo 'sin_monto' | 'dentro' | 'cerca' | 'pasado'
-- Sin acciones de bitácora nuevas (no hay bitácora en Alimentación, D20). Ninguna función devuelve ni guarda texto libre largo.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Validaciones comunes (internas)
-- -----------------------------------------------------------------------------
-- Nombre limpio (recortado y con los espacios juntos), cantidad y precio. Devuelve el nombre limpio.
create function public.ali8s_validar_item(p_nombre text, p_cantidad integer, p_precio bigint)
returns text
language plpgsql immutable
set search_path = ''
as $$
declare
  v_nombre text := btrim(regexp_replace(coalesce(p_nombre, ''), '[[:space:]]+', ' ', 'g'));
begin
  if char_length(v_nombre) = 0 then
    raise exception using errcode = '22023', message = 'Escribe el nombre del producto.';
  end if;
  if char_length(v_nombre) > 80 then
    raise exception using errcode = '22023', message = 'El nombre del producto es de hasta 80 caracteres.';
  end if;
  if v_nombre ~ '[[:cntrl:]]' then
    raise exception using errcode = '22023', message = 'El nombre del producto no lleva caracteres de control.';
  end if;
  if p_cantidad is null or p_cantidad < 1 or p_cantidad > 9999999 then
    raise exception using errcode = '22023', message = 'La cantidad es mayor que cero y de hasta 9,999.999.';
  end if;
  if p_precio is not null and (p_precio < 1 or p_precio > 10000000) then
    raise exception using errcode = '22023', message = 'El precio va en centavos, mayor que cero y de hasta $100,000.00. Sin precio, déjalo vacío.';
  end if;
  return v_nombre;
end
$$;
comment on function public.ali8s_validar_item(text, integer, bigint) is 'Valida nombre (1 a 80, sin control), cantidad (1 a 9999999 milésimas) y precio (nulo o 1 a 10000000 centavos). Interna.';

-- Fecha y hora que manda el dispositivo (cola sin conexión): entre 90 días atrás y un día adelante (reloj desfasado).
create function public.ali8s_validar_momento(p_en timestamptz)
returns timestamptz
language plpgsql stable
set search_path = ''
as $$
begin
  if p_en is null then
    return now();
  end if;
  if p_en > now() + interval '1 day' or p_en < now() - interval '90 days' then
    raise exception using errcode = '22023', message = 'La fecha del producto está fuera de lo permitido (hasta 90 días atrás).';
  end if;
  return p_en;
end
$$;
comment on function public.ali8s_validar_momento(timestamptz) is 'Acepta la hora del dispositivo si cae entre 90 días atrás y un día adelante; nulo = ahora. Interna.';

create function public.ali8s_hoy()
returns date
language sql stable
set search_path = ''
as $$ select (now() at time zone 'America/Mexico_City')::date $$;
comment on function public.ali8s_hoy() is 'Fecha de hoy en México (la semana de la lista se decide con la fecha local). Interna.';

-- -----------------------------------------------------------------------------
-- 2. Monto semanal
-- -----------------------------------------------------------------------------
create function public.ali_fijar_monto_semanal(
  p_hogar_id uuid, p_semana date, p_monto_centavos bigint, p_persona_id uuid default null, p_umbral_cerca_pb integer default null)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  v_persona uuid := public.persona_actual();
  v_hoy     date := public.ali8s_hoy();
  v_umbral  integer;
  v_fila    public.ali_presupuesto_semanal%rowtype;
begin
  if v_persona is null then
    raise exception using errcode = '42501', message = 'Se necesita una sesión.';
  end if;
  if not public.ali_puede_simple(p_hogar_id, 'fijar_monto') then
    raise exception using errcode = '42501', message = 'Tu cuenta no fija el monto de comida.';
  end if;
  if p_persona_id is not null and p_persona_id <> v_persona then
    raise exception using errcode = '42501', message = 'El monto de una persona solo lo fija ella.';
  end if;
  if p_semana is null or extract(isodow from p_semana) <> 1 then
    raise exception using errcode = '22023', message = 'La semana empieza en lunes.';
  end if;
  if p_semana < v_hoy - 1100 or p_semana > v_hoy + 1100 then
    raise exception using errcode = '22023', message = 'La semana está fuera de lo permitido (unos tres años alrededor de hoy).';
  end if;
  if p_monto_centavos is null or p_monto_centavos < 1 or p_monto_centavos > 100000000 then
    raise exception using errcode = '22023', message = 'El monto semanal va en centavos, mayor que cero y de hasta $1,000,000.00.';
  end if;
  if p_umbral_cerca_pb is not null and p_umbral_cerca_pb not between 0 and 5000 then
    raise exception using errcode = '22023', message = 'El umbral de «Ya casi» va de 0 a 5000 puntos base del monto (1000 = 10 %).';
  end if;

  -- El umbral se hereda con el monto: el de esa semana, si no el del último monto anterior del mismo ámbito, si no 10 %.
  select m.umbral_cerca_pb into v_umbral
    from public.ali_presupuesto_semanal m
   where m.hogar_id = p_hogar_id and m.persona_id is not distinct from p_persona_id and m.semana <= p_semana
   order by m.semana desc limit 1;
  v_umbral := coalesce(p_umbral_cerca_pb, v_umbral, 1000);

  if p_persona_id is null then
    insert into public.ali_presupuesto_semanal (hogar_id, persona_id, semana, monto_centavos, umbral_cerca_pb)
    values (p_hogar_id, null, p_semana, p_monto_centavos, v_umbral)
    on conflict (hogar_id, semana) where persona_id is null
    do update set monto_centavos = excluded.monto_centavos, umbral_cerca_pb = excluded.umbral_cerca_pb
    returning * into v_fila;
  else
    insert into public.ali_presupuesto_semanal (hogar_id, persona_id, semana, monto_centavos, umbral_cerca_pb)
    values (p_hogar_id, p_persona_id, p_semana, p_monto_centavos, v_umbral)
    on conflict (hogar_id, persona_id, semana) where persona_id is not null
    do update set monto_centavos = excluded.monto_centavos, umbral_cerca_pb = excluded.umbral_cerca_pb
    returning * into v_fila;
  end if;
  return to_jsonb(v_fila);
end
$$;
comment on function public.ali_fijar_monto_semanal(uuid, date, bigint, uuid, integer) is
  'Fija el monto semanal de comida desde la semana p_semana (lunes): del hogar (p_persona_id nulo) o propio (p_persona_id = quien llama). Dueño y pareja; '
  'la maestra, el familiar, la cuidadora y Casa no (42501). Fijarlo en una semana no cambia las anteriores. Reemplaza el de esa misma semana. 22023: semana que no es '
  'lunes o fuera de unos tres años, monto fuera de 1 a 100000000 centavos, umbral fuera de 0 a 5000. El umbral se hereda con el monto (1000 = 10 %).';

-- -----------------------------------------------------------------------------
-- 3. Renglones de la lista
-- -----------------------------------------------------------------------------
create function public.ali_agregar_item_simple(
  p_hogar_id uuid, p_id uuid, p_nombre text, p_cantidad_milesimas integer, p_precio_unitario_centavos bigint default null,
  p_semana date default null, p_agregado_en timestamptz default null)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  v_persona uuid := public.persona_actual();
  v_hoy     date := public.ali8s_hoy();
  v_nombre  text;
  v_en      timestamptz;
  v_semana  date;
  v_previo  public.ali_lista_simple%rowtype;
  v_fila    public.ali_lista_simple%rowtype;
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

  insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, precio_unitario_centavos, agregado_por, agregado_en)
  values (p_id, p_hogar_id, v_semana, v_nombre, p_cantidad_milesimas, p_precio_unitario_centavos, v_persona, v_en)
  returning * into v_fila;
  return to_jsonb(v_fila) || jsonb_build_object('ya_estaba', false);
end
$$;
comment on function public.ali_agregar_item_simple(uuid, uuid, text, integer, bigint, date, timestamptz) is
  'Agrega un producto pendiente a la lista del hogar. p_id lo genera el dispositivo (idempotente: el reintento de quien lo agregó devuelve el renglón con ya_estaba = true; el id '
  'de otra persona u otro hogar da 23505). Quién lo agrega lo pone el servidor. Nombre de 1 a 80 (se recorta y se juntan espacios), cantidad 1 a 9999999 milésimas, precio nulo o '
  '1 a 10000000 centavos; p_semana es un lunes (por omisión, el de p_agregado_en, que va de 90 días atrás a un día adelante). Dueño, pareja y familiar con Papá conectado; '
  'cuidadora, Casa y maestra: 42501. Tope de 20 000 renglones por hogar (54000).';

create function public.ali_editar_item_simple(
  p_id uuid, p_nombre text default null, p_cantidad_milesimas integer default null, p_precio_unitario_centavos bigint default null,
  p_quitar_precio boolean default false)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  v_persona uuid := public.persona_actual();
  v_i       public.ali_lista_simple%rowtype;
  v_nombre  text;
  v_cant    integer;
  v_precio  bigint;
  v_fila    public.ali_lista_simple%rowtype;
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
  v_cant := coalesce(p_cantidad_milesimas, v_i.cantidad_milesimas);
  v_precio := case when p_quitar_precio then null else coalesce(p_precio_unitario_centavos, v_i.precio_unitario_centavos) end;
  v_nombre := public.ali8s_validar_item(coalesce(p_nombre, v_i.nombre), v_cant, v_precio);
  update public.ali_lista_simple
     set nombre = v_nombre, cantidad_milesimas = v_cant, precio_unitario_centavos = v_precio
   where id = v_i.id returning * into v_fila;
  return to_jsonb(v_fila);
end
$$;
comment on function public.ali_editar_item_simple(uuid, text, integer, bigint, boolean) is
  'Edita un producto PENDIENTE (nombre, cantidad, precio; p_quitar_precio lo deja sin precio). Dueño y pareja cualquiera; el familiar con Papá conectado solo los que él agregó (42501 si no). '
  'P0002 si no existe o tu cuenta no lo lee; 22023 si está comprado o los valores no valen.';

create function public.ali_borrar_item_simple(p_id uuid)
returns boolean
language plpgsql security definer
set search_path = ''
as $$
declare
  v_persona uuid := public.persona_actual();
  v_i       public.ali_lista_simple%rowtype;
begin
  if v_persona is null then
    raise exception using errcode = '42501', message = 'Se necesita una sesión.';
  end if;
  select * into v_i from public.ali_lista_simple i where i.id = p_id for update;
  if not found or not public.ali_puede_simple(v_i.hogar_id, 'ver_lista') then
    return false;
  end if;
  if not (public.ali_puede_simple(v_i.hogar_id, 'marcar')
          or (public.ali_puede_simple(v_i.hogar_id, 'agregar') and v_i.agregado_por = v_persona)) then
    raise exception using errcode = '42501', message = 'Tu cuenta solo quita los productos que agregó.';
  end if;
  if v_i.comprado then
    raise exception using errcode = '22023', message = 'Un producto comprado no se quita: regrésalo a pendiente primero.';
  end if;
  delete from public.ali_lista_simple where id = v_i.id;
  return true;
end
$$;
comment on function public.ali_borrar_item_simple(uuid) is
  'Quita un producto PENDIENTE de la lista. Dueño y pareja cualquiera; el familiar con Papá conectado solo los suyos (42501). Devuelve false si ya no existe o tu cuenta no lo lee '
  '(reintento idempotente); 22023 si está comprado.';

create function public.ali_marcar_item_simple(
  p_id uuid, p_precio_unitario_centavos bigint default null, p_cantidad_milesimas integer default null, p_comprado_en timestamptz default null)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  v_persona uuid := public.persona_actual();
  v_i       public.ali_lista_simple%rowtype;
  v_precio  bigint;
  v_cant    integer;
  v_en      timestamptz;
  v_fila    public.ali_lista_simple%rowtype;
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
  v_precio := coalesce(p_precio_unitario_centavos, v_i.precio_unitario_centavos);
  v_cant := coalesce(p_cantidad_milesimas, v_i.cantidad_milesimas);
  perform public.ali8s_validar_item(v_i.nombre, v_cant, v_precio);
  if v_i.comprado then
    -- Reintento de la cola: mismo comprador y mismos datos devuelven el renglón; otra cosa es un conflicto.
    if v_i.comprado_por = v_persona and v_precio is not distinct from v_i.precio_unitario_centavos and v_cant = v_i.cantidad_milesimas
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
         precio_unitario_centavos = v_precio, cantidad_milesimas = v_cant
   where id = v_i.id returning * into v_fila;
  return to_jsonb(v_fila) || jsonb_build_object('ya_estaba', false);
end
$$;
comment on function public.ali_marcar_item_simple(uuid, bigint, integer, timestamptz) is
  'Marca un producto como comprado; con precio o cantidad nuevos corrige lo que dice el ticket. p_comprado_en (hora del dispositivo, de 90 días atrás a un día adelante, no antes de que se '
  'agregara) decide la semana en que cuenta; nulo = ahora. Solo dueño y pareja (42501 el resto, incluida la maestra y el familiar). Idempotente para el mismo comprador con los mismos datos. '
  'Sin precio queda comprado sin precio (no suma). P0002 si no existe o tu cuenta no lo lee. No registra nada en Finanzas.';

create function public.ali_regresar_item_simple(p_id uuid)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  v_persona uuid := public.persona_actual();
  v_i       public.ali_lista_simple%rowtype;
  v_fila    public.ali_lista_simple%rowtype;
begin
  if v_persona is null then
    raise exception using errcode = '42501', message = 'Se necesita una sesión.';
  end if;
  select * into v_i from public.ali_lista_simple i where i.id = p_id for update;
  if not found or not public.ali_puede_simple(v_i.hogar_id, 'ver_lista') then
    raise exception using errcode = 'P0002', message = 'El producto no existe.';
  end if;
  if not public.ali_puede_simple(v_i.hogar_id, 'marcar') then
    raise exception using errcode = '42501', message = 'Tu cuenta no regresa productos a pendiente.';
  end if;
  if not v_i.comprado then
    return to_jsonb(v_i) || jsonb_build_object('ya_estaba', true);
  end if;
  if v_i.movimiento_id is not null then
    raise exception using errcode = '22023', message = 'Esta compra ya está en Finanzas: se corrige allá con una anulación.';
  end if;
  update public.ali_lista_simple set comprado = false, comprado_en = null, comprado_por = null
   where id = v_i.id returning * into v_fila;
  return to_jsonb(v_fila) || jsonb_build_object('ya_estaba', false);
end
$$;
comment on function public.ali_regresar_item_simple(uuid) is
  'Regresa un comprado a pendiente (su costo vuelve a «por comprar»). Solo dueño y pareja. Con movimiento de Finanzas se rechaza (22023): se corrige allá con una anulación. '
  'Un pendiente devuelve el renglón con ya_estaba = true.';

-- -----------------------------------------------------------------------------
-- 4. Vínculo con el movimiento de Finanzas (opción B de la especificación: lo registra la app; el servidor solo valida y liga)
-- -----------------------------------------------------------------------------
create function public.ali_vincular_lote_simple(p_hogar_id uuid, p_movimiento_id uuid, p_ids uuid[])
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  v_persona uuid := public.persona_actual();
  v_libro   uuid;
  v_mov     public.fin_movimientos%rowtype;
  v_n       integer;
  v_total   bigint;
  v_ligados integer;
begin
  if v_persona is null then
    raise exception using errcode = '42501', message = 'Se necesita una sesión.';
  end if;
  if not public.ali_puede_simple(p_hogar_id, 'marcar') then
    raise exception using errcode = '42501', message = 'Tu cuenta no liga compras con Finanzas.';
  end if;
  if p_ids is null or cardinality(p_ids) not between 1 and 200 or array_position(p_ids, null) is not null
     or (select count(distinct x) from unnest(p_ids) x) <> cardinality(p_ids) then
    raise exception using errcode = '22023', message = 'Indica de 1 a 200 productos distintos.';
  end if;
  select a.libro_casa_id into v_libro from public.ali_ajustes a where a.hogar_id = p_hogar_id;
  if v_libro is null then
    raise exception using errcode = '22023', message = 'El dueño aún no elige el libro compartido de las compras de la casa.', hint = 'ali_ajustes.libro_casa_id';
  end if;
  if not public.fin_puede(v_libro, 'escribir') then
    raise exception using errcode = '42501', message = 'No escribes en el libro de la casa.';
  end if;
  select * into v_mov from public.fin_movimientos m where m.hogar_id = p_hogar_id and m.id = p_movimiento_id;
  if not found then
    raise exception using errcode = 'P0002', message = 'El movimiento no existe.';
  end if;
  if v_mov.tipo <> 'gasto' or v_mov.libro_origen_id is distinct from v_libro then
    raise exception using errcode = '22023', message = 'El movimiento debe ser un gasto del libro compartido de la casa.';
  end if;
  if exists (select 1 from public.fin_movimientos a where a.hogar_id = p_hogar_id and a.anula_a = v_mov.id) then
    raise exception using errcode = '22023', message = 'El movimiento está anulado.';
  end if;

  perform 1 from public.ali_lista_simple i where i.hogar_id = p_hogar_id and i.id = any (p_ids) order by i.id for update;
  select count(*), coalesce(sum(i.total_centavos), 0) into v_n, v_total
    from public.ali_lista_simple i where i.hogar_id = p_hogar_id and i.id = any (p_ids);
  if v_n <> cardinality(p_ids) then
    raise exception using errcode = 'P0002', message = 'Algún producto no existe.';
  end if;
  if exists (select 1 from public.ali_lista_simple i where i.hogar_id = p_hogar_id and i.id = any (p_ids)
              and (not i.comprado or i.total_centavos is null)) then
    raise exception using errcode = '22023', message = 'Solo se ligan productos comprados y con precio.';
  end if;
  if exists (select 1 from public.ali_lista_simple i where i.hogar_id = p_hogar_id and i.id = any (p_ids)
              and i.movimiento_id is not null and i.movimiento_id <> v_mov.id) then
    raise exception using errcode = '22023', message = 'Algún producto ya está en otro movimiento de Finanzas.';
  end if;
  if exists (select 1 from public.ali_compras c where c.hogar_id = p_hogar_id and c.movimiento_id = v_mov.id)
     or exists (select 1 from public.ali_lista_simple i where i.hogar_id = p_hogar_id and i.movimiento_id = v_mov.id and i.id <> all (p_ids)) then
    raise exception using errcode = '22023', message = 'Ese movimiento ya respalda otras compras.';
  end if;
  if v_total <> v_mov.monto_centavos then
    raise exception using errcode = '22023', message = 'La suma de los productos no es el monto del movimiento: es un solo movimiento por toda la compra.';
  end if;

  select count(*) into v_ligados from public.ali_lista_simple i where i.hogar_id = p_hogar_id and i.id = any (p_ids) and i.movimiento_id = v_mov.id;
  update public.ali_lista_simple i set movimiento_id = v_mov.id
   where i.hogar_id = p_hogar_id and i.id = any (p_ids) and i.movimiento_id is null;
  return jsonb_build_object('movimiento_id', v_mov.id, 'productos', v_n, 'ya_estaba', v_ligados = v_n);
end
$$;
comment on function public.ali_vincular_lote_simple(uuid, uuid, uuid[]) is
  'Liga productos COMPRADOS y con precio al UN movimiento de Alimentación que la app registró en el libro compartido de la casa (ali_ajustes.libro_casa_id), con confirmación de la persona. '
  'Valida que sea un gasto vigente (no anulado) de ese libro, que quien llama escriba en él, que ningún producto esté ya en otro movimiento ni el movimiento respalde otras compras, y que la '
  'suma de los totales sea EXACTAMENTE su monto. Dueño y pareja. Idempotente (ya_estaba). Desde entonces el producto ya no se regresa ni se edita (libro solo-agregar). No crea movimientos.';

-- -----------------------------------------------------------------------------
-- 5. Cálculo (misma regla que alimentacion_dominio) y lectura
-- -----------------------------------------------------------------------------
-- Interna. p_persona_id nulo = hogar: la lista simple completa más el menú por ingrediente (ali_compras) de las cuentas casa, dueno y pareja; la de Papá nunca (D32).
-- Con persona: lo que ESA persona agregó más su propia lista de menú. Lo comprado cuenta en la semana de comprado_en (fecha de México); lo pendiente, en la semana del
-- renglón o, si es anterior a la de p_hoy, en la de p_hoy (arrastre). El menú cuenta UNA vez por fila: comprado con su monto real, pendiente con cantidad × precio vigente del
-- ingrediente (real, o el base supuesto si no hay real: se cuenta aparte en menu_con_precio_supuesto); sin precio no suma (menu_sin_precio).
create function public.ali_simple_calcular(p_hogar_id uuid, p_semana date, p_persona_id uuid, p_hoy date)
returns jsonb
language plpgsql stable security definer
set search_path = ''
as $$
declare
  v_lunes_hoy date := date_trunc('week', p_hoy::timestamp)::date;
  v_monto     bigint;
  v_umbral    integer;
  v_cta       text := case when p_persona_id is null then null else public.ali_cuenta_de_persona(p_hogar_id, p_persona_id) end;
  v_prod      integer := 0;
  v_comp      integer := 0;
  v_sin       integer := 0;
  v_gast      bigint := 0;
  v_porc      bigint := 0;
  v_m_gast    bigint := 0;
  v_m_porc    bigint := 0;
  v_m_sin     integer := 0;
  v_m_sup     integer := 0;
  v_comprom   bigint;
  v_rest      bigint;
  v_estado    text;
begin
  select m.monto_centavos, m.umbral_cerca_pb into v_monto, v_umbral
    from public.ali_presupuesto_semanal m
   where m.hogar_id = p_hogar_id and m.persona_id is not distinct from p_persona_id and m.semana <= p_semana
   order by m.semana desc limit 1;

  select count(*), count(*) filter (where i.comprado), count(*) filter (where i.total_centavos is null),
         coalesce(sum(i.total_centavos) filter (where i.comprado), 0), coalesce(sum(i.total_centavos) filter (where not i.comprado), 0)
    into v_prod, v_comp, v_sin, v_gast, v_porc
    from public.ali_lista_simple i
   where i.hogar_id = p_hogar_id
     and (p_persona_id is null or i.agregado_por = p_persona_id)
     and case when i.comprado then date_trunc('week', i.comprado_en at time zone 'America/Mexico_City')::date
              else greatest(i.semana, v_lunes_hoy) end = p_semana;

  select coalesce(sum(q.costo) filter (where q.comprado), 0), coalesce(sum(q.costo) filter (where not q.comprado), 0),
         count(*) filter (where q.costo is null),
         count(*) filter (where not q.comprado and q.costo is not null and q.es_base)
    into v_m_gast, v_m_porc, v_m_sin, v_m_sup
    from (select k.comprado, ing.precio_es_base as es_base,
                 case when k.comprado then k.monto_centavos
                      else round(k.cantidad * nullif(ing.precio_vigente_centavos, 0))::bigint end as costo
            from public.ali_compras k
            join public.ali_ingredientes ing on ing.hogar_id = k.hogar_id and ing.id = k.ingrediente_id
           where k.hogar_id = p_hogar_id
             and case when p_persona_id is null then k.cuenta in ('casa', 'dueno', 'pareja') else k.cuenta = v_cta end
             and case when k.comprado then date_trunc('week', k.comprado_en at time zone 'America/Mexico_City')::date
                      else greatest(date_trunc('week', coalesce(k.para_el, (k.creada_en at time zone 'America/Mexico_City')::date)::timestamp)::date,
                                    v_lunes_hoy) end = p_semana) q;

  v_comprom := v_gast + v_porc + v_m_gast + v_m_porc;
  v_rest := case when v_monto is null then null else v_monto - v_comprom end;
  v_estado := case when v_monto is null then 'sin_monto'
                   when v_rest < 0 then 'pasado'
                   when v_rest * 10000 <= v_monto * v_umbral then 'cerca'
                   else 'dentro' end;
  return jsonb_build_object(
    'semana', p_semana, 'persona_id', p_persona_id, 'monto_centavos', v_monto, 'umbral_cerca_pb', coalesce(v_umbral, 1000),
    'gastado_centavos', v_gast, 'por_comprar_centavos', v_porc,
    'menu_gastado_centavos', v_m_gast, 'menu_por_comprar_centavos', v_m_porc,
    'comprometido_centavos', v_comprom, 'restante_centavos', v_rest,
    'sobregiro_centavos', case when v_rest is not null and v_rest < 0 then -v_rest else 0 end,
    'productos', v_prod, 'comprados', v_comp, 'sin_precio', v_sin,
    'menu_sin_precio', v_m_sin, 'menu_con_precio_supuesto', v_m_sup, 'estado', v_estado);
end
$$;
comment on function public.ali_simple_calcular(uuid, date, uuid, date) is
  'Cálculo del presupuesto simple de una semana (sin revisar permisos; interna): monto heredado y su umbral, gastado y por comprar de la lista y del menú por ingrediente, '
  'restante, sobregiro y estado (sin_monto, dentro, cerca, pasado). Mismas reglas que paquetes/alimentacion_dominio: R1, arrastre de lo pendiente, semana de comprado_en.';

-- Revisa quién pregunta y a qué semana y persona; devuelve la semana (lunes).
create function public.ali8s_validar_lectura(p_hogar_id uuid, p_semana date, p_persona_id uuid, p_accion text)
returns date
language plpgsql stable security definer
set search_path = ''
as $$
declare
  v_hoy date := public.ali8s_hoy();
  v_q   text;
  v_sem date;
begin
  if public.persona_actual() is null then
    raise exception using errcode = '42501', message = 'Se necesita una sesión.';
  end if;
  if not public.ali_puede_simple(p_hogar_id, p_accion) then
    raise exception using errcode = '42501',
      message = case when p_accion = 'ver_cifras' and public.ali_puede_simple(p_hogar_id, 'ver_indicador')
                     then 'Tu cuenta ve solo el indicador del presupuesto, no las cifras.'
                     else 'Tu cuenta no ve el presupuesto de comida.' end;
  end if;
  v_sem := coalesce(p_semana, date_trunc('week', v_hoy::timestamp)::date);
  if extract(isodow from v_sem) <> 1 then
    raise exception using errcode = '22023', message = 'La semana empieza en lunes.';
  end if;
  if v_sem < v_hoy - 1100 or v_sem > v_hoy + 1100 then
    raise exception using errcode = '22023', message = 'La semana está fuera de lo permitido (unos tres años alrededor de hoy).';
  end if;
  if p_persona_id is not null then
    v_q := public.ali_cuenta_de(p_hogar_id);
    if not (v_q = 'maestra' or (p_persona_id = public.persona_actual() and v_q in ('dueno', 'pareja'))) then
      raise exception using errcode = '42501', message = 'El presupuesto de otra persona no se ve.';
    end if;
  end if;
  return v_sem;
end
$$;
comment on function public.ali8s_validar_lectura(uuid, date, uuid, text) is 'Revisa sesión, permiso, semana (lunes) y, si es de una persona, que sea la propia o que quien lee sea la maestra. Interna.';

create function public.ali_resumen_presupuesto_simple(p_hogar_id uuid, p_semana date default null, p_persona_id uuid default null)
returns jsonb
language plpgsql stable security definer
set search_path = ''
as $$
begin
  return public.ali_simple_calcular(p_hogar_id, public.ali8s_validar_lectura(p_hogar_id, p_semana, p_persona_id, 'ver_cifras'), p_persona_id, public.ali8s_hoy());
end
$$;
comment on function public.ali_resumen_presupuesto_simple(uuid, date, uuid) is
  'Resumen CON CIFRAS de la semana (nulo = la de hoy): monto, gastado y por comprar de la lista y del menú por ingrediente, restante, sobregiro, productos sin precio y estado. '
  'Del hogar (p_persona_id nulo) o de una persona (la propia; la maestra, cualquiera). Dueño, pareja y maestra; el familiar, la cuidadora y Casa: 42501. '
  'Dinero: solo a la pantalla; nunca a la IA ni a las bocinas (D3, D6).';

create function public.ali_estado_presupuesto_simple(p_hogar_id uuid, p_semana date default null, p_persona_id uuid default null)
returns text
language plpgsql stable security definer
set search_path = ''
as $$
begin
  return public.ali_simple_calcular(p_hogar_id, public.ali8s_validar_lectura(p_hogar_id, p_semana, p_persona_id, 'ver_indicador'), p_persona_id, public.ali8s_hoy()) ->> 'estado';
end
$$;
comment on function public.ali_estado_presupuesto_simple(uuid, date, uuid) is
  'Solo el INDICADOR de la semana: sin_monto, dentro («Cabe»), cerca («Ya casi») o pasado («Se pasó»). Nunca el monto ni el restante (mismo espíritu que ali_hay_presupuesto). '
  'Dueño, pareja, maestra y el familiar con Papá conectado; cuidadora y Casa: 42501. El familiar solo pregunta por el hogar.';

-- -----------------------------------------------------------------------------
-- 6. Privilegios de las funciones (convención 12: la lista completa en cada grant)
-- -----------------------------------------------------------------------------
revoke all on function public.ali8s_validar_item(text, integer, bigint), public.ali8s_validar_momento(timestamptz), public.ali8s_hoy(),
  public.ali_simple_calcular(uuid, date, uuid, date), public.ali8s_validar_lectura(uuid, date, uuid, text)
  from public, anon, authenticated, service_role;
revoke all on function public.ali_fijar_monto_semanal(uuid, date, bigint, uuid, integer),
  public.ali_agregar_item_simple(uuid, uuid, text, integer, bigint, date, timestamptz),
  public.ali_editar_item_simple(uuid, text, integer, bigint, boolean), public.ali_borrar_item_simple(uuid),
  public.ali_marcar_item_simple(uuid, bigint, integer, timestamptz), public.ali_regresar_item_simple(uuid),
  public.ali_vincular_lote_simple(uuid, uuid, uuid[]),
  public.ali_resumen_presupuesto_simple(uuid, date, uuid), public.ali_estado_presupuesto_simple(uuid, date, uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.ali_fijar_monto_semanal(uuid, date, bigint, uuid, integer),
  public.ali_agregar_item_simple(uuid, uuid, text, integer, bigint, date, timestamptz),
  public.ali_editar_item_simple(uuid, text, integer, bigint, boolean), public.ali_borrar_item_simple(uuid),
  public.ali_marcar_item_simple(uuid, bigint, integer, timestamptz), public.ali_regresar_item_simple(uuid),
  public.ali_vincular_lote_simple(uuid, uuid, uuid[]),
  public.ali_resumen_presupuesto_simple(uuid, date, uuid), public.ali_estado_presupuesto_simple(uuid, date, uuid)
  to authenticated;
