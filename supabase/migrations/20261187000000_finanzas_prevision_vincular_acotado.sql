-- =============================================================================
-- Presupuesto · corrige H-A3/S1 y S2 de la revisión de cierre (docs/revisiones/fase-8-finanzas-presupuesto-cierre.md)
-- =============================================================================
-- fin_prevision_vincular_pago (misma firma, mismo permiso, misma seguridad; solo cambia el comportamiento):
--  S1: el sobrante que pasa al ciclo siguiente cuenta también la aportación (partida 'prevision') de las semanas abiertas hasta la del pago
--      (la semana del pago sigue abierta), igual que efectoDelPagoDeSobre del dominio. Antes se perdía (143,000 cerradas + 13,000 + pago 150,000 dejaba 0).
--  S2: el movimiento debe (además de lo anterior) ir a la cuenta de gasto del previsible cuando este no tiene categoría, tener fecha en
--      [vencimiento - 90 días, vencimiento + 90 días] (sin ir antes de creado_en - 60 días ni del pago del ciclo anterior) y un monto entre
--      objetivo/10 y 3 x objetivo. Errores 22023 con mensaje sin cifras.
-- Sigue security definer, search_path fijo y permiso comprobado al inicio.
-- Vincular el pago (corrige H-A3/S1 y S2 de la revisión de cierre) ----------------------------------------------------------------------------------------------------
create or replace function public.fin_prevision_vincular_pago(p_sobre uuid, p_movimiento uuid)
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
  v_ant_pago date;
  v_desde   date;
  v_hasta   date;
  v_extra   bigint;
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
  -- Sin categoría en el gasto previsible, la categoría no distingue nada: el movimiento debe ir a la cuenta de gasto del previsible
  -- (mismo mensaje: no se revela nada más del movimiento).
  if v_g.categoria_id is null and v_m.cuenta_destino_id is distinct from v_g.cuenta_gasto_id then
    raise exception using errcode = '22023',
      message = 'Ese movimiento no es un gasto vigente de este libro y de la categoría del gasto previsible.';
  end if;

  -- Un movimiento liquida un solo sobre (candado por movimiento: dos sobres distintos que lo reclaman a la vez se serializan).
  perform pg_advisory_xact_lock(hashtextextended('fin_prevision_pago:' || p_movimiento::text, 0));
  if exists (select 1 from public.fin_sobres_prevision o where o.pago_movimiento_id = p_movimiento and o.id <> p_sobre) then
    raise exception using errcode = '23505', message = 'Ese movimiento ya pagó otro sobre.';
  end if;

  -- Ventana de fecha: desde 90 días antes del vencimiento del ciclo (nunca antes de 60 días antes de crearse el sobre, ni antes del pago
  -- del ciclo anterior) hasta 90 días después del vencimiento.
  select o.pagado_el into v_ant_pago from public.fin_sobres_prevision o
   where o.gasto_id = v_s.gasto_id and o.ciclo = v_s.ciclo - 1 and o.estado = 'pagado';
  v_desde := greatest(v_s.vencimiento - 90, (v_s.creado_en at time zone 'UTC')::date - 60, coalesce(v_ant_pago + 1, date '2000-01-01'));
  v_hasta := v_s.vencimiento + 90;
  if v_m.fecha not between v_desde and v_hasta then
    raise exception using errcode = '22023',
      message = 'La fecha del gasto no cae en el periodo de este pago grande.';
  end if;
  -- Monto coherente: de la décima parte a tres veces el objetivo del ciclo (positivo siempre; el esquema ya lo exige).
  if v_m.monto_centavos <= 0
     or v_m.monto_centavos * 10 < v_s.objetivo_centavos
     or v_m.monto_centavos > v_s.objetivo_centavos * 3 then
    raise exception using errcode = '22023',
      message = 'El monto del gasto no es coherente con el de este pago grande.';
  end if;

  -- El sobrante del ciclo: lo apartado menos lo que se pagó, sin pasar de cero ni del monto del ciclo siguiente.
  -- Igual que el dominio (efectoDelPagoDeSobre): lo apartado = saldo de semanas cerradas + la aportación de la semana del pago, que aún
  -- está abierta (el dinero se aparta al vivir la semana). Se suman las partidas del sobre en semanas NO cerradas que empiezan en la
  -- fecha del pago o antes (la del pago y, si el pago cae después de la última semana armada, la última abierta); las ya cerradas están
  -- en el saldo, así que nada se cuenta dos veces. Las semanas que empiezan después del pago no cuentan.
  select coalesce(sum(p.asignado), 0)::bigint into v_extra
    from public.fin_partidas_semana p
    join public.fin_semanas w on w.libro_id = p.libro_id and w.id = p.semana_id
   where p.libro_id = v_s.libro_id and p.origen = 'prevision' and p.origen_id = v_s.id
     and w.estado <> 'cerrada'
     and w.semana_inicio <= v_m.fecha;
  v_apartado := public.fin_prevision_apartado(p_sobre) + v_extra;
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
  'estimado; apartado inicial = el sobrante de este ciclo si sobrante_a = siguiente_ciclo, sin pasar del monto). El sobrante = apartado '
  '(inicial + semanas cerradas + las semanas abiertas hasta la del pago) menos lo pagado. Idempotente. Escribir en el libro. '
  'Reglas del movimiento: gasto confirmado, vigente, de este libro, de la categoría del gasto (o hija) o, si el gasto no tiene categoría, a su '
  'cuenta de gasto; fecha entre 90 días antes y 90 días después del vencimiento (sin ir antes de 60 días antes de crearse el sobre ni del pago '
  'del ciclo anterior); monto entre la décima parte y el triple del objetivo. 42501 sin permiso; 22023 movimiento, fecha o monto no válidos; '
  '23505 el movimiento ya pagó otro sobre; 55000 sobre cancelado o ya pagado con otro movimiento.';

revoke execute on function public.fin_prevision_vincular_pago(uuid, uuid) from public, anon, authenticated, service_role;
grant execute on function public.fin_prevision_vincular_pago(uuid, uuid) to authenticated;
