-- =============================================================================
-- GRAVITY · Alimentación · Presupuesto de comida simple (3.ª parte: quitar un monto y desligar lo anulado)
-- =============================================================================
-- Respuestas del dueño del 10/dic/2026 a la entrega de 20261168 y 20261169 (D35, D36):
--
--   1. QUITAR EL MONTO. El monto semanal se puede reemplazar (ya se podía con ali_fijar_monto_semanal) y también QUITAR:
--      ali_quitar_monto_semanal(hogar, semana, persona?) borra la fila de ESA semana y esa semana vuelve a heredar el último monto
--      anterior de su ámbito (hogar o persona) o, si no hay, a «sin monto». Mismas reglas de permiso que fijar: dueño y pareja; el monto
--      propio de una persona, solo esa persona. Una semana PASADA no se quita (su resumen ya se vio y cambiaría lo definido hacia atrás):
--      solo la semana de hoy o una futura (22023). Es idempotente: si ya no hay monto devuelve quitado = false.
--   2. DESLIGAR LO ANULADO. Si en Finanzas se anula el movimiento al que estaban ligados productos de la lista, esos productos quedan
--      DESLIGADOS solos (movimiento_id nulo) en la misma transacción de la anulación, para poder cerrar la compra otra vez con otro
--      movimiento (ali_vincular_lote_simple). Siguen comprados (comprado, comprado_en y comprado_por no cambian: la compra ocurrió) y el
--      libro no se toca: la anulación y su contraasiento siguen ahí. Desde ese momento, sin movimiento, un dueño o una pareja puede
--      también regresarlos a pendiente. El desligado lo hace un disparador sobre fin_movimientos (tipo = anulacion); la guardia de la lista
--      solo permite quitar el movimiento_id si ese movimiento TIENE una anulación y nada más cambia en el renglón (sin interruptores ni
--      variables: el permiso es el estado del libro).
--
-- Migración nueva, hacia adelante: no edita 20261168 ni 20261169. Reemplaza solo la guardia ali8s_lista_guardia (create or replace).
-- Sin bitácora y sin datos nuevos (D20). Función nueva concedida a authenticated: ali_quitar_monto_semanal(uuid, date, uuid).
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Quitar un monto semanal
-- -----------------------------------------------------------------------------
create function public.ali_quitar_monto_semanal(p_hogar_id uuid, p_semana date, p_persona_id uuid default null)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  v_persona uuid := public.persona_actual();
  v_hoy     date := public.ali8s_hoy();
  v_n       integer;
begin
  if v_persona is null then
    raise exception using errcode = '42501', message = 'Se necesita una sesión.';
  end if;
  if not public.ali_puede_simple(p_hogar_id, 'fijar_monto') then
    raise exception using errcode = '42501', message = 'Tu cuenta no quita el monto de comida.';
  end if;
  if p_persona_id is not null and p_persona_id <> v_persona then
    raise exception using errcode = '42501', message = 'El monto de una persona solo lo quita ella.';
  end if;
  if p_semana is null or extract(isodow from p_semana) <> 1 then
    raise exception using errcode = '22023', message = 'La semana empieza en lunes.';
  end if;
  if p_semana < date_trunc('week', v_hoy::timestamp)::date then
    raise exception using errcode = '22023',
      message = 'El monto de una semana pasada no se quita: ya se vio y cambiaría lo que se definió. Fija otro si hace falta.';
  end if;
  delete from public.ali_presupuesto_semanal m
   where m.hogar_id = p_hogar_id and m.persona_id is not distinct from p_persona_id and m.semana = p_semana;
  get diagnostics v_n = row_count;
  return jsonb_build_object('quitado', v_n > 0, 'semana', p_semana, 'persona_id', p_persona_id);
end
$$;
comment on function public.ali_quitar_monto_semanal(uuid, date, uuid) is
  'Quita el monto semanal fijado en p_semana (lunes) del hogar (p_persona_id nulo) o propio (p_persona_id = quien llama). Esa semana vuelve a heredar el último monto anterior '
  'de su ámbito o a «sin monto»; las otras semanas no cambian. Dueño y pareja (42501 el resto, y 42501 si pides el monto de otra persona). Solo la semana de hoy o una futura: '
  'una pasada da 22023, igual que una semana que no es lunes. Idempotente: devuelve quitado = false si no había monto en esa semana.';

-- -----------------------------------------------------------------------------
-- 2. Guardia de la lista: un movimiento anulado se puede quitar del renglón (y nada más)
-- -----------------------------------------------------------------------------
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
  '(desligado), sin tocar nombre, cantidad, precio ni los datos de la compra. Interna.';

-- -----------------------------------------------------------------------------
-- 3. Al anular un movimiento, sus productos quedan desligados
-- -----------------------------------------------------------------------------
create index ali_lista_simple_movimiento_idx on public.ali_lista_simple (hogar_id, movimiento_id) where movimiento_id is not null;

create function public.ali8s_desligar_anulado()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
begin
  if new.tipo = 'anulacion' and new.anula_a is not null then
    update public.ali_lista_simple i set movimiento_id = null
     where i.hogar_id = new.hogar_id and i.movimiento_id = new.anula_a;
  end if;
  return null;
end
$$;
comment on function public.ali8s_desligar_anulado() is
  'Después de insertar una anulación en fin_movimientos: los renglones de ali_lista_simple ligados al movimiento anulado quedan sin movimiento (siguen comprados) para volver a cerrar la compra con otro. Interna.';

create trigger ali8s_z_desligar after insert on public.fin_movimientos
  for each row when (new.tipo = 'anulacion') execute function public.ali8s_desligar_anulado();

-- -----------------------------------------------------------------------------
-- 4. Privilegios (convención 12: la lista completa en cada grant)
-- -----------------------------------------------------------------------------
revoke all on function public.ali_quitar_monto_semanal(uuid, date, uuid) from public, anon, authenticated, service_role;
grant execute on function public.ali_quitar_monto_semanal(uuid, date, uuid) to authenticated;
revoke execute on function public.ali8s_desligar_anulado(), public.ali8s_lista_guardia() from public, anon, authenticated, service_role;
