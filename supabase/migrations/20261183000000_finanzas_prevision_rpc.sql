-- =============================================================================
-- GRAVITY · Finanzas · Sección «Presupuesto» (etapa 2, servidor A): las RPC de los gastos previsibles y sus sobres
-- (docs/specs/fase-8-finanzas-presupuesto-seccion.md, 8.3; decisiones del dueño del 12/dic/2026; D3, D5, D19)
-- =============================================================================
-- Seis funciones, todas con `set search_path = ''`, `revoke ... from public, anon, service_role` y `grant execute ... to authenticated`.
-- Los errores traen `errcode` y un mensaje en español SIN cifras ni nombres (ni del gasto ni del movimiento).
--
--   fin_prevision_crear(p_id, p_libro, p_nombre, p_cuenta_gasto, p_monto, p_primer_vencimiento,
--                       p_categoria, p_ciclo_meses, p_regla, p_bien, p_apartado_inicial, p_cuenta_destino, p_prioridad, p_protegida)
--       returns uuid                      administrar. Crea el gasto y el sobre del ciclo 1 en una sola transacción.
--                                         IDEMPOTENTE por `p_id` (la cola sin conexión del teléfono puede reenviarla): el mismo id con
--                                         el mismo contenido devuelve el mismo sobre; con otro contenido, 23505.
--   fin_prevision_ajustar(p_sobre, p_objetivo, p_vencimiento, p_alcance)
--       returns void                      administrar. Cambia objetivo y/o vencimiento de un sobre ABIERTO; con
--                                         p_alcance = 'este_y_siguientes' cambia también el monto estimado del gasto.
--   fin_prevision_vincular_pago(p_sobre, p_movimiento)
--       returns uuid                      escribir (security definer con la comprobación al inicio). Liquida el sobre con ese gasto
--                                         y abre el del ciclo siguiente. IDEMPOTENTE; devuelve el sobre siguiente (o nulo).
--   fin_prevision_deshacer_pago(p_sobre)
--       returns void                      administrar. Reabre un sobre pagado cuyo movimiento se anuló. IDEMPOTENTE.
--   fin_prevision_dar_de_baja(p_gasto)
--       returns void                      administrar. Gasto inactivo y su sobre abierto cancelado. IDEMPOTENTE.
--   fin_prevision_apartado(p_sobre)
--       returns bigint                    security INVOKER (respeta la RLS de quien llama). El saldo apartado CALCULADO:
--                                         apartado_inicial + Σ asignado de las partidas 'prevision' de ese sobre en semanas CERRADAS
--                                         (decisión del dueño: no se guarda; la semana en curso suma al cerrarse).
--
-- Por qué todas (salvo la lectura) son security definer: los privilegios de columna dejan fuera `estado`, `pago_movimiento_id` y
-- `pagado_el` del sobre y el INSERT de las dos tablas, para que solo estas funciones los escriban. Cada una comprueba el permiso
-- ANTES de revelar nada: un sobre que no existe o de otro libro responde igual que uno sin permiso (42501).
-- Concurrencia: toda función que cambia un sobre toma primero el candado de la fila del GASTO y luego el del sobre (mismo orden en
-- todas, sin abrazos mortales); vincular toma además un candado por movimiento para que un mismo gasto no liquide dos sobres.
-- Dispositivo: nada de esto distingue teléfono, laptop o tablet; lo decide fin_puede(libro, ...) (D4 cambió el 12/dic/2026).
-- Sin secretos ni datos reales.
-- =============================================================================

-- 1. El saldo apartado CALCULADO -----------------------------------------------------------------------------------------
create function public.fin_prevision_apartado(p_sobre uuid)
returns bigint
language sql stable
set search_path = ''
as $$
  select s.apartado_inicial_centavos + coalesce((
           select sum(p.asignado)
             from public.fin_partidas_semana p
             join public.fin_semanas w on w.libro_id = p.libro_id and w.id = p.semana_id
            where p.libro_id = s.libro_id and p.origen = 'prevision' and p.origen_id = s.id
              and w.estado = 'cerrada'), 0)::bigint
    from public.fin_sobres_prevision s
   where s.id = p_sobre
$$;
comment on function public.fin_prevision_apartado(uuid) is
  'Saldo apartado de un sobre de pagos grandes: apartado inicial + suma de lo asignado en sus partidas de semanas CERRADAS. Se calcula, '
  'no se guarda. Con security invoker: quien no lee el libro (o un sobre que no existe) recibe nulo. Contrato con el dominio.';

-- 2. Crear ---------------------------------------------------------------------------------------------------------------
create function public.fin_prevision_crear(
  p_id                 uuid,
  p_libro              uuid,
  p_nombre             text,
  p_cuenta_gasto       uuid,
  p_monto              bigint,
  p_primer_vencimiento date,
  p_categoria          uuid     default null,
  p_ciclo_meses        smallint default null,
  p_regla              text     default 'siguiente_dia_habil',
  p_bien               uuid     default null,
  p_apartado_inicial   bigint   default 0,
  p_cuenta_destino     uuid     default null,
  p_prioridad          text     default 'necesario',
  p_protegida          boolean  default false)
returns uuid
language plpgsql volatile security definer
set search_path = ''
as $$
declare
  v_libro   public.fin_libros%rowtype;
  v_gasto   public.fin_gastos_previsibles%rowtype;
  v_cuenta  public.fin_cuentas%rowtype;
  v_sobre   uuid := null;
  v_regla   text := coalesce(p_regla, 'siguiente_dia_habil');
  v_prio    text := coalesce(p_prioridad, 'necesario');
  v_aparta  bigint := coalesce(p_apartado_inicial, 0);
  v_protegida boolean := coalesce(p_protegida, false);
begin
  if p_id is null or p_libro is null then
    raise exception using errcode = '22023', message = 'Faltan el id del gasto o el libro.';
  end if;
  select * into v_libro from public.fin_libros l where l.id = p_libro;
  if not found or not public.fin_puede(p_libro, 'administrar') then
    raise exception using errcode = '42501', message = 'Sin permiso para administrar los gastos previsibles de ese libro.';
  end if;

  -- Idempotencia por id del cliente (la cola reenvía): el mismo contenido devuelve el mismo sobre; otro contenido es 23505.
  perform pg_advisory_xact_lock(hashtextextended('fin_gastos_previsibles:' || p_id::text, 0));
  select * into v_gasto from public.fin_gastos_previsibles g where g.id = p_id;
  if found then
    select s.id into v_sobre from public.fin_sobres_prevision s
     where s.gasto_id = v_gasto.id and s.ciclo = 1
       and s.apartado_inicial_centavos = v_aparta
       and s.cuenta_destino_id is not distinct from p_cuenta_destino;
    if v_gasto.libro_id = p_libro and v_sobre is not null
       and v_gasto.nombre = p_nombre
       and v_gasto.cuenta_gasto_id = p_cuenta_gasto
       and v_gasto.categoria_id is not distinct from p_categoria
       and v_gasto.monto_estimado_centavos = p_monto
       and v_gasto.ciclo_meses is not distinct from p_ciclo_meses
       and v_gasto.primer_vencimiento = p_primer_vencimiento
       and v_gasto.regla_inhabil = v_regla
       and v_gasto.bien_id is not distinct from p_bien
       and v_gasto.prioridad = v_prio
       and v_gasto.protegida = v_protegida
       and v_gasto.creado_por = public.persona_actual() then
      return v_sobre;
    end if;
    raise exception using errcode = '23505', message = 'Ese identificador ya se usó con otro contenido.';
  end if;

  -- Datos (mensajes fijos, sin cifras ni nombres).
  if not public.fin_prevision_texto_valido(p_nombre, 80) then
    raise exception using errcode = '22023',
      message = 'El nombre del gasto lleva de 1 a 80 caracteres, sin caracteres de control ni invisibles.';
  end if;
  if p_monto is null or p_monto not between 1 and 99999999999 then
    raise exception using errcode = '22023', message = 'El monto estimado debe ser mayor a cero y caber en el sistema.';
  end if;
  if p_ciclo_meses is not null and p_ciclo_meses not in (2, 3, 6, 12) then
    raise exception using errcode = '22023',
      message = 'El ciclo es de 2, 3, 6 o 12 meses (o ninguno si el pago es único).';
  end if;
  if p_primer_vencimiento is null or p_primer_vencimiento not between date '2000-01-01' and date '2100-12-31' then
    raise exception using errcode = '22023', message = 'La fecha de vencimiento no es válida.';
  end if;
  if v_regla not in ('siguiente_dia_habil', 'dia_habil_anterior', 'sin_cambio') then
    raise exception using errcode = '22023', message = 'La regla de día inhábil no es válida.';
  end if;
  if v_prio not in ('necesario', 'deseable', 'discrecional') then
    raise exception using errcode = '22023', message = 'La prioridad no es válida.';
  end if;
  if v_aparta not between 0 and p_monto then
    raise exception using errcode = '22023', message = 'Lo que ya tienes apartado no puede pasar del monto del gasto.';
  end if;
  select * into v_cuenta from public.fin_cuentas c where c.hogar_id = v_libro.hogar_id and c.id = p_cuenta_gasto;
  if p_cuenta_gasto is null or not found or v_cuenta.tipo not in ('de_gasto', 'gasto_financiero') then
    raise exception using errcode = '22023', message = 'La cuenta de gasto no es válida.';
  end if;
  if p_categoria is not null and not exists (
      select 1 from public.fin_categorias c where c.hogar_id = v_libro.hogar_id and c.id = p_categoria) then
    raise exception using errcode = '22023', message = 'La categoría no es válida.';
  end if;
  if p_bien is not null and not exists (
      select 1 from public.fin_bienes b where b.libro_id = p_libro and b.id = p_bien) then
    raise exception using errcode = '22023', message = 'El bien no es de este libro.';
  end if;
  if p_cuenta_destino is not null then
    select * into v_cuenta from public.fin_cuentas c where c.hogar_id = v_libro.hogar_id and c.id = p_cuenta_destino;
    if not found or v_cuenta.libro_id is distinct from p_libro or v_cuenta.clase <> 'activo' or v_cuenta.estado <> 'activa' then
      raise exception using errcode = '22023', message = 'La cuenta donde se aparta es una cuenta de dinero activa de este libro.';
    end if;
  end if;
  if exists (select 1 from public.fin_gastos_previsibles g
              where g.libro_id = p_libro and g.activo and lower(btrim(g.nombre)) = lower(btrim(p_nombre))) then
    raise exception using errcode = '23505', message = 'Ya hay un gasto previsible activo con ese nombre en este libro.';
  end if;

  insert into public.fin_gastos_previsibles
    (id, hogar_id, libro_id, nombre, cuenta_gasto_id, categoria_id, monto_estimado_centavos, ciclo_meses,
     primer_vencimiento, regla_inhabil, prioridad, protegida, bien_id)
  values
    (p_id, v_libro.hogar_id, p_libro, p_nombre, p_cuenta_gasto, p_categoria, p_monto, p_ciclo_meses,
     p_primer_vencimiento, v_regla, v_prio, v_protegida, p_bien);
  v_sobre := md5('sobre_prevision:' || p_id::text || ':1')::uuid;
  insert into public.fin_sobres_prevision
    (id, hogar_id, libro_id, gasto_id, ciclo, vencimiento, objetivo_centavos, apartado_inicial_centavos, cuenta_destino_id)
  values
    (v_sobre, v_libro.hogar_id, p_libro, p_id, 1, p_primer_vencimiento, p_monto, v_aparta, p_cuenta_destino);
  return v_sobre;
end
$$;
comment on function public.fin_prevision_crear(uuid, uuid, text, uuid, bigint, date, uuid, smallint, text, uuid, bigint, uuid, text, boolean) is
  'Crea un gasto previsible y el sobre de su ciclo 1 (vencimiento = primer vencimiento, objetivo = monto, apartado inicial declarado) '
  'en una transacción. Idempotente por p_id: mismo contenido, mismo sobre; otro contenido, 23505. Administrar el libro. 42501 sin '
  'permiso (también si el libro no existe); 22023 datos no válidos (bien, cuenta o categoría de otro libro u hogar); 23505 nombre '
  'activo repetido. El sobre del ciclo 1 tiene id md5(sobre_prevision:<id>:1).';

-- 3. Ajustar -------------------------------------------------------------------------------------------------------------
create function public.fin_prevision_ajustar(
  p_sobre       uuid,
  p_objetivo    bigint default null,
  p_vencimiento date   default null,
  p_alcance     text   default 'solo_este')
returns void
language plpgsql volatile security definer
set search_path = ''
as $$
declare
  v_libro  uuid;
  v_gasto  uuid;
  v_s      public.fin_sobres_prevision%rowtype;
  v_alcance text := coalesce(p_alcance, 'solo_este');
begin
  select s.libro_id, s.gasto_id into v_libro, v_gasto from public.fin_sobres_prevision s where s.id = p_sobre;
  if not found or not public.fin_puede(v_libro, 'administrar') then
    raise exception using errcode = '42501', message = 'Sin permiso para cambiar ese sobre de pagos grandes.';
  end if;
  if v_alcance not in ('solo_este', 'este_y_siguientes') then
    raise exception using errcode = '22023', message = 'El alcance es solo_este o este_y_siguientes.';
  end if;
  if v_alcance = 'este_y_siguientes' and p_objetivo is null then
    raise exception using errcode = '22023', message = 'Para cambiar también los siguientes ciclos indica el nuevo monto.';
  end if;
  -- Orden de candados: primero el gasto, luego el sobre (igual en todas las funciones).
  perform 1 from public.fin_gastos_previsibles g where g.id = v_gasto for update;
  select * into v_s from public.fin_sobres_prevision s where s.id = p_sobre for update;
  if v_s.estado <> 'apartando' then
    raise exception using errcode = '55000', message = 'El sobre ya está pagado o cancelado: ya no se ajusta.';
  end if;
  if p_objetivo is not null and p_objetivo not between 1 and 99999999999 then
    raise exception using errcode = '22023', message = 'El monto debe ser mayor a cero y caber en el sistema.';
  end if;
  if p_objetivo is not null and p_objetivo < v_s.apartado_inicial_centavos then
    raise exception using errcode = '22023', message = 'El monto no puede quedar por debajo de lo que ya tenías apartado al crear el sobre.';
  end if;
  if p_vencimiento is not null and p_vencimiento not between date '2000-01-01' and date '2100-12-31' then
    raise exception using errcode = '22023', message = 'La fecha de vencimiento no es válida.';
  end if;
  if v_alcance = 'este_y_siguientes' then
    update public.fin_gastos_previsibles g set monto_estimado_centavos = p_objetivo where g.id = v_gasto;
  end if;
  update public.fin_sobres_prevision s
     set objetivo_centavos = coalesce(p_objetivo, s.objetivo_centavos),
         vencimiento       = coalesce(p_vencimiento, s.vencimiento)
   where s.id = p_sobre;
end
$$;
comment on function public.fin_prevision_ajustar(uuid, bigint, date, text) is
  'Cambia el objetivo y/o el vencimiento de un sobre ABIERTO (nulo = no cambia). Con p_alcance = este_y_siguientes cambia también el '
  'monto estimado del gasto (los ciclos siguientes). Administrar el libro. 42501 sin permiso; 55000 sobre pagado o cancelado; 22023 '
  'objetivo menor que el apartado inicial o datos no válidos. Idempotente.';

-- 4. Vincular el pago ----------------------------------------------------------------------------------------------------
create function public.fin_prevision_vincular_pago(p_sobre uuid, p_movimiento uuid)
returns uuid
language plpgsql volatile security definer
set search_path = ''
as $$
declare
  v_libro   uuid;
  v_gasto   uuid;
  v_g       public.fin_gastos_previsibles%rowtype;
  v_s       public.fin_sobres_prevision%rowtype;
  v_n       public.fin_sobres_prevision%rowtype;
  v_m       public.fin_movimientos%rowtype;
  v_apartado bigint;
  v_sobrante bigint := 0;
  v_siguiente_id uuid;
  v_venc    date;
  v_cuenta  uuid;
begin
  select s.libro_id, s.gasto_id into v_libro, v_gasto from public.fin_sobres_prevision s where s.id = p_sobre;
  if not found or not public.fin_puede(v_libro, 'escribir') then
    raise exception using errcode = '42501', message = 'Sin permiso para registrar el pago de ese sobre.';
  end if;
  if p_movimiento is null then
    raise exception using errcode = '22023', message = 'Falta el movimiento que pagó el gasto.';
  end if;
  -- Candados en el mismo orden que las demás: gasto, sobre.
  select * into v_g from public.fin_gastos_previsibles g where g.id = v_gasto for update;
  select * into v_s from public.fin_sobres_prevision s where s.id = p_sobre for update;

  -- Idempotencia y estados.
  if v_s.estado = 'cancelado' then
    raise exception using errcode = '55000', message = 'El sobre está cancelado: ya no se paga.';
  end if;
  if v_s.estado = 'pagado' then
    if v_s.pago_movimiento_id = p_movimiento then
      select n.id into v_siguiente_id from public.fin_sobres_prevision n
       where n.gasto_id = v_s.gasto_id and n.ciclo = v_s.ciclo + 1 and n.estado = 'apartando';
      return v_siguiente_id;
    end if;
    raise exception using errcode = '55000', message = 'El sobre ya está pagado con otro movimiento.';
  end if;

  -- El movimiento: un gasto confirmado, vigente (sin anulación) de ESTE libro y de la categoría del gasto (o de una de sus hijas).
  -- Un solo mensaje para todo: no se revela nada de movimientos de otros libros.
  select * into v_m from public.fin_movimientos m where m.hogar_id = v_s.hogar_id and m.id = p_movimiento;
  if not found
     or v_m.tipo <> 'gasto' or v_m.estado_inicial <> 'confirmado'
     or v_m.libro_origen_id is distinct from v_s.libro_id
     or exists (select 1 from public.fin_movimientos a where a.anula_a = v_m.id)
     or (v_g.categoria_id is not null and not (
           v_m.categoria_id = v_g.categoria_id
           or exists (select 1 from public.fin_categorias c1
                       where c1.hogar_id = v_m.hogar_id and c1.id = v_m.categoria_id
                         and (c1.padre_id = v_g.categoria_id
                              or exists (select 1 from public.fin_categorias c2
                                          where c2.hogar_id = c1.hogar_id and c2.id = c1.padre_id
                                            and c2.padre_id = v_g.categoria_id))))) then
    raise exception using errcode = '22023',
      message = 'Ese movimiento no es un gasto vigente de este libro y de la categoría del gasto previsible.';
  end if;

  -- Un movimiento liquida un solo sobre (candado por movimiento: dos sobres distintos que lo reclaman a la vez se serializan).
  perform pg_advisory_xact_lock(hashtextextended('fin_prevision_pago:' || p_movimiento::text, 0));
  if exists (select 1 from public.fin_sobres_prevision o where o.pago_movimiento_id = p_movimiento and o.id <> p_sobre) then
    raise exception using errcode = '23505', message = 'Ese movimiento ya pagó otro sobre.';
  end if;

  -- El sobrante del ciclo: lo apartado menos lo que se pagó, sin pasar de cero ni del monto del ciclo siguiente.
  v_apartado := public.fin_prevision_apartado(p_sobre);
  if v_g.sobrante_a = 'siguiente_ciclo' then
    v_sobrante := least(greatest(v_apartado - v_m.monto_centavos, 0), v_g.monto_estimado_centavos);
  end if;

  update public.fin_sobres_prevision s
     set estado = 'pagado', pago_movimiento_id = p_movimiento, pagado_el = v_m.fecha
   where s.id = p_sobre;

  -- El ciclo siguiente nace solo si el gasto se repite y sigue activo.
  if v_g.ciclo_meses is null or not v_g.activo then
    return null;
  end if;
  v_venc := (v_g.primer_vencimiento + (v_s.ciclo * v_g.ciclo_meses) * interval '1 month')::date;
  if v_venc > date '2100-12-31' then
    return null;
  end if;
  select c.id into v_cuenta from public.fin_cuentas c
   where c.id = v_s.cuenta_destino_id and c.hogar_id = v_s.hogar_id and c.libro_id = v_s.libro_id
     and c.clase = 'activo' and c.estado = 'activa';
  v_siguiente_id := md5('sobre_prevision:' || v_g.id::text || ':' || (v_s.ciclo + 1)::text)::uuid;
  select * into v_n from public.fin_sobres_prevision n where n.gasto_id = v_g.id and n.ciclo = v_s.ciclo + 1 for update;
  if found then
    -- Quedó cancelado al deshacer un pago anterior: se reabre con los datos de ahora.
    if v_n.estado <> 'cancelado' then
      raise exception using errcode = '55000', message = 'El ciclo siguiente de este gasto ya tiene su propia historia.';
    end if;
    update public.fin_sobres_prevision n
       set estado = 'apartando', vencimiento = v_venc, objetivo_centavos = v_g.monto_estimado_centavos,
           apartado_inicial_centavos = v_sobrante, cuenta_destino_id = v_cuenta
     where n.id = v_n.id;
    return v_n.id;
  end if;
  insert into public.fin_sobres_prevision
    (id, hogar_id, libro_id, gasto_id, ciclo, vencimiento, objetivo_centavos, apartado_inicial_centavos, cuenta_destino_id)
  values
    (v_siguiente_id, v_s.hogar_id, v_s.libro_id, v_g.id, v_s.ciclo + 1, v_venc, v_g.monto_estimado_centavos, v_sobrante, v_cuenta);
  return v_siguiente_id;
end
$$;
comment on function public.fin_prevision_vincular_pago(uuid, uuid) is
  'Liquida un sobre con un gasto ya registrado: marca el sobre pagado (fecha del movimiento) y abre el del ciclo siguiente (objetivo = monto '
  'estimado; apartado inicial = el sobrante de este ciclo si sobrante_a = siguiente_ciclo, sin pasar del monto). Idempotente (la misma pareja '
  'devuelve el mismo ciclo siguiente). Escribir en el libro. 42501 sin permiso; 22023 el movimiento no es un gasto confirmado, vigente, de '
  'este libro y de la categoría del gasto; 23505 el movimiento ya pagó otro sobre; 55000 sobre cancelado o ya pagado con otro movimiento.';

-- 5. Deshacer el pago ----------------------------------------------------------------------------------------------------
create function public.fin_prevision_deshacer_pago(p_sobre uuid)
returns void
language plpgsql volatile security definer
set search_path = ''
as $$
declare
  v_libro uuid;
  v_gasto uuid;
  v_g     public.fin_gastos_previsibles%rowtype;
  v_s     public.fin_sobres_prevision%rowtype;
  v_n     public.fin_sobres_prevision%rowtype;
begin
  select s.libro_id, s.gasto_id into v_libro, v_gasto from public.fin_sobres_prevision s where s.id = p_sobre;
  if not found or not public.fin_puede(v_libro, 'administrar') then
    raise exception using errcode = '42501', message = 'Sin permiso para deshacer el pago de ese sobre.';
  end if;
  select * into v_g from public.fin_gastos_previsibles g where g.id = v_gasto for update;
  select * into v_s from public.fin_sobres_prevision s where s.id = p_sobre for update;
  if v_s.estado = 'apartando' then
    return;                                  -- ya está abierto: no hay nada que deshacer
  end if;
  if v_s.estado <> 'pagado' then
    raise exception using errcode = '55000', message = 'El sobre está cancelado: no se reabre.';
  end if;
  if not exists (select 1 from public.fin_movimientos a where a.anula_a = v_s.pago_movimiento_id) then
    raise exception using errcode = '55000', message = 'El pago sigue vigente: anula primero el gasto que lo pagó.';
  end if;
  if not v_g.activo then
    raise exception using errcode = '55000', message = 'El gasto está dado de baja: sus sobres ya no se reabren.';
  end if;

  -- El ciclo siguiente se cancela solo si todavía no tiene historia (ni pagado ni aportaciones en semanas cerradas).
  select * into v_n from public.fin_sobres_prevision n where n.gasto_id = v_s.gasto_id and n.ciclo = v_s.ciclo + 1 for update;
  if found and v_n.estado = 'pagado' then
    raise exception using errcode = '55000', message = 'El ciclo siguiente ya tiene historia: no se puede deshacer este pago.';
  end if;
  if found and v_n.estado = 'apartando' then
    if exists (select 1 from public.fin_partidas_semana p
                 join public.fin_semanas w on w.libro_id = p.libro_id and w.id = p.semana_id
                where p.libro_id = v_n.libro_id and p.origen = 'prevision' and p.origen_id = v_n.id and w.estado = 'cerrada') then
      raise exception using errcode = '55000', message = 'El ciclo siguiente ya tiene historia: no se puede deshacer este pago.';
    end if;
    update public.fin_sobres_prevision n set estado = 'cancelado' where n.id = v_n.id;
  end if;
  update public.fin_sobres_prevision s
     set estado = 'apartando', pago_movimiento_id = null, pagado_el = null
   where s.id = p_sobre;
end
$$;
comment on function public.fin_prevision_deshacer_pago(uuid) is
  'Reabre un sobre pagado cuyo movimiento ya se anuló (55000 si sigue vigente) y cancela el sobre del ciclo siguiente solo si aún no tiene '
  'historia (ni pagado ni aportaciones en semanas cerradas; si la tiene, 55000). Administrar el libro. Idempotente: un sobre ya abierto no '
  'cambia. Las partidas de semanas abiertas del sobre cancelado las rehace la app al recalcular el plan.';

-- 6. Dar de baja ---------------------------------------------------------------------------------------------------------
create function public.fin_prevision_dar_de_baja(p_gasto uuid)
returns void
language plpgsql volatile security definer
set search_path = ''
as $$
declare
  v_libro uuid;
  v_g     public.fin_gastos_previsibles%rowtype;
begin
  select g.libro_id into v_libro from public.fin_gastos_previsibles g where g.id = p_gasto;
  if not found or not public.fin_puede(v_libro, 'administrar') then
    raise exception using errcode = '42501', message = 'Sin permiso para dar de baja ese gasto previsible.';
  end if;
  select * into v_g from public.fin_gastos_previsibles g where g.id = p_gasto for update;
  if not v_g.activo then
    return;                                  -- ya estaba dado de baja
  end if;
  update public.fin_sobres_prevision s set estado = 'cancelado' where s.gasto_id = p_gasto and s.estado = 'apartando';
  update public.fin_gastos_previsibles g set activo = false where g.id = p_gasto;
end
$$;
comment on function public.fin_prevision_dar_de_baja(uuid) is
  'Da de baja un gasto previsible (inactivo) y cancela su sobre abierto. Las semanas ya cerradas y sus aportaciones no se tocan. '
  'Administrar el libro; 42501 sin permiso. Idempotente.';

-- 7. Privilegios ---------------------------------------------------------------------------------------------------------
revoke execute on function
  public.fin_prevision_apartado(uuid),
  public.fin_prevision_crear(uuid, uuid, text, uuid, bigint, date, uuid, smallint, text, uuid, bigint, uuid, text, boolean),
  public.fin_prevision_ajustar(uuid, bigint, date, text),
  public.fin_prevision_vincular_pago(uuid, uuid),
  public.fin_prevision_deshacer_pago(uuid),
  public.fin_prevision_dar_de_baja(uuid)
  from public, anon, authenticated, service_role;
grant execute on function
  public.fin_prevision_apartado(uuid),
  public.fin_prevision_crear(uuid, uuid, text, uuid, bigint, date, uuid, smallint, text, uuid, bigint, uuid, text, boolean),
  public.fin_prevision_ajustar(uuid, bigint, date, text),
  public.fin_prevision_vincular_pago(uuid, uuid),
  public.fin_prevision_deshacer_pago(uuid),
  public.fin_prevision_dar_de_baja(uuid)
  to authenticated;
