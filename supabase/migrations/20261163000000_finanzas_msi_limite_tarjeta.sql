-- =============================================================================
-- GRAVITY · Finanzas · Fase 8: la creación de un MSI nuevo también respeta el límite de la tarjeta, en el servidor
-- (docs/specs/fase-8-finanzas-limite-y-totales.md, 2.4 y 2.5; D35; D36 «cierre»: «La creación de un MSI nuevo contra una tarjeta
--  también se revisa en el servidor»; D3, D5, D19)
-- =============================================================================
-- Contexto. 20261159 puso el disparador `fin_d_limite_tarjeta` en `fin_movimientos`: una COMPRA con la tarjeta que exceda lo
-- disponible se rechaza con FN001. Una compra a meses sin intereses (MSI) no pasa por ahí: su deuda y su cuenta pasivo propias nacen
-- por otro camino (cuenta, deuda y `fin_msi`; la apertura de su cuenta va como movimiento de apertura, que es una excepción del
-- disparador). Sin esta migración, un cliente alterado (o la cola de otro dispositivo) podía abrir un MSI que dejara la tarjeta por
-- encima del límite.
--
-- Qué hace (hacia adelante; no edita ninguna migración anterior):
--
-- 1. `fin_limite_tarjeta_disponible(tarjeta)`: la fórmula del disponible (límite − saldo confirmado − compras pendientes − saldo restante
--    de los MSI activos ligados − lo declarado por los MSI nuevos que aún no tienen apertura) como UNA sola función interna. El disparador de movimientos (se reemplaza aquí con `create or replace`,
--    mismo cuerpo, mismas excepciones, mismo error) y el de MSI la llaman: «el mismo disponible» se cumple por construcción.
-- 2. Dos columnas explícitas en `fin_msi`, para que el servidor sepa si es una compra NUEVA (las dos opciones por omisión: lo más estricto):
--      via                'manual' (compra nueva) | 'importacion' (la ficha importada es historia: no se revisa, como en el movimiento)
--      pagadas_al_crear   mensualidades que ya estaban pagadas al registrar la compra (0 = compra nueva; con una o más es historia)
-- 3. Disparador `fin_d_limite_tarjeta` BEFORE INSERT en `fin_msi` (corre después de fin_a_una_vez y fin_b_validar). Un MSI NUEVO
--    (via manual, 0 pagadas, activo) LIGADO a una tarjeta de crédito con límite (`tarjeta_deuda_id`, el vínculo explícito) debe CABER:
--    su pendiente (el total, porque 0 pagadas) no puede exceder lo disponible de esa tarjeta; igual al disponible pasa y un centavo más
--    no. Con la tarjeta en sobregiro (disponible negativo) ningún MSI nuevo entra. Rechazo: SQLSTATE FN001 y mensaje
--    `limite_tarjeta_excedido`, SIN cifras (igual que el de las compras). Mismas excepciones que el de movimientos: sin tarjeta ligada,
--    tarjeta sin límite, MSI inactivo, importado (via) o en curso (pagadas > 0), y el reenvío de un id que ya existe.
--    · SIN RELOJ DEL CLIENTE: el cálculo usa lo que hay en la base en ese instante.
--    · SERIALIZA POR TARJETA con el MISMO candado que las compras (pg_advisory_xact_lock): un MSI y una compra simultáneos no pasan los dos.
--    · ORDEN DE LA COLA: la cola sube `fin_msi` (nivel 4) ANTES que los movimientos (nivel 5): cuando llega el MSI, la apertura de su
--      cuenta pasivo todavía no existe, así que aún no ocupa límite. Por eso la fórmula del disponible descuenta además lo declarado
--      (monto_total) por los MSI nuevos de esa tarjeta que todavía no tienen ningún movimiento confirmado; sin esto, dos MSI de la
--      misma tanda no se verían entre sí, ni una compra de otro dispositivo que llegue en ese hueco. Como es la fórmula compartida, vale
--      igual para las compras (la apertura, que es una excepción del disparador de movimientos, deja de contarse aparte al llegar).
--      (Un MSI en curso o importado sin apertura aún cuenta 0: su pendiente real no está declarado.)
--    · SIN ORÁCULO: la política de INSERT de fin_msi se evalúa DESPUÉS de los disparadores BEFORE, así que el disparador comprueba primero
--      el permiso (administrar el libro): quien no puede recibe el mismo 42501 que daría la política, con o sin disponible.
--    · SECURITY DEFINER con search_path vacío; el error no lleva cifras. Aplica a todo camino de escritura (también service_role y el
--      dueño de la tabla). Con session_replication_role = replica (restauración de respaldos) no dispara, como los demás.
-- 4. Privilegios: INSERT y UPDATE de las dos columnas (convención 12: la lista completa; el UPDATE porque la app reenvía la fila completa
--    al guardar y un grant que falte daría 42501 en cada edición del MSI). El disparador solo mira el INSERT: cambiar después la tarjeta
--    ligada o reactivar un MSI no se revisa (ver el informe de esta migración).
--
-- Dinero en bigint de centavos. Sin secretos ni datos reales.
-- =============================================================================

-- 1. La fórmula del disponible, una sola vez -----------------------------------------------------------------------------
create function public.fin_limite_tarjeta_disponible(p_tarjeta uuid)
returns bigint
language plpgsql volatile security definer
set search_path = ''
as $$
declare
  v_limite     bigint;
  v_saldo      bigint;
  v_pendientes bigint;
  v_msi        bigint;
  v_sin_abrir  bigint;
begin
  select c.limite_centavos into v_limite from public.fin_cuentas c where c.id = p_tarjeta;
  if v_limite is null then
    return null;
  end if;

  -- Lo ocupado con lo que hay en la base en este instante: saldo adeudado (confirmado) y compras pendientes.
  select coalesce(sum(case when m.cuenta_origen_id = p_tarjeta then m.monto_centavos else -m.monto_centavos end)
                    filter (where m.estado_inicial = 'confirmado'), 0),
         coalesce(sum(m.monto_centavos)
                    filter (where m.cuenta_origen_id = p_tarjeta and m.estado_inicial = 'pendiente'), 0)
    into v_saldo, v_pendientes
  from public.fin_movimientos m
  where m.cuenta_origen_id = p_tarjeta or m.cuenta_destino_id = p_tarjeta;

  -- Saldo restante (confirmado, solo si es positivo) de los MSI activos ligados a la deuda de esta tarjeta.
  select coalesce(sum(greatest(x.saldo, 0)), 0)
    into v_msi
  from (
    select (select coalesce(sum(case when m.cuenta_origen_id = s.cuenta_pasivo_id then m.monto_centavos
                                     else -m.monto_centavos end), 0)
              from public.fin_movimientos m
             where (m.cuenta_origen_id = s.cuenta_pasivo_id or m.cuenta_destino_id = s.cuenta_pasivo_id)
               and m.estado_inicial = 'confirmado') as saldo
    from public.fin_msi s
    where s.activo
      and s.tarjeta_deuda_id in (select d.id from public.fin_deudas d where d.cuenta_pasivo_id = p_tarjeta)
  ) x;

  -- Lo declarado por los MSI NUEVOS de esta tarjeta (via manual, 0 pagadas, activos) que todavía no tienen ningún movimiento confirmado
  -- en su cuenta pasivo: la cola sube `fin_msi` (nivel 4) ANTES que los movimientos (nivel 5), así que cuando llega un MSI su apertura
  -- aún no existe y no ocupa límite; sin este término, ni dos MSI de la misma tanda ni una compra de otro dispositivo en ese hueco
  -- lo verían. Un MSI en curso o importado sin apertura cuenta 0 (su pendiente real no está declarado).
  select coalesce(sum(s.monto_total_centavos), 0)
    into v_sin_abrir
  from public.fin_msi s
  where s.activo and s.via = 'manual' and s.pagadas_al_crear = 0
    and s.tarjeta_deuda_id in (select d.id from public.fin_deudas d where d.cuenta_pasivo_id = p_tarjeta)
    and not exists (select 1 from public.fin_movimientos m
                     where (m.cuenta_origen_id = s.cuenta_pasivo_id or m.cuenta_destino_id = s.cuenta_pasivo_id)
                       and m.estado_inicial = 'confirmado');

  return v_limite - v_saldo - v_pendientes - v_msi - v_sin_abrir;
end
$$;
comment on function public.fin_limite_tarjeta_disponible(uuid) is
  'Disponible de una tarjeta (D35): límite − saldo adeudado (solo confirmado) − compras pendientes − saldo restante de los MSI activos '
  'ligados (lo que falta por pagar, no la mensualidad). Puede ser negativo (sobregiro). Nulo si la cuenta no existe o no tiene límite. '
  'La usan los disparadores de fin_movimientos y de fin_msi: una sola fórmula. Interna: la API no la ejecuta.';

-- El disparador de movimientos: el MISMO cuerpo de 20261159, ahora con la fórmula en la función de arriba (sin cambiar nada más).
create or replace function public.fin_limite_tarjeta_validar()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
declare
  v_tarjeta    public.fin_cuentas%rowtype;
  v_destino    public.fin_cuentas%rowtype;
  v_disponible bigint;
begin
  -- 1. Solo es compra con tarjeta un GASTO sin anulación que no viene de una importación. Todo lo demás pasa sin tocarse.
  if new.tipo <> 'gasto' or new.anula_a is not null or new.via = 'importacion' then
    return new;
  end if;

  -- 2. De una tarjeta con límite capturado (sin límite no se bloquea). Las cuentas ya las validó fin_a_validar.
  select * into v_tarjeta from public.fin_cuentas c where c.hogar_id = new.hogar_id and c.id = new.cuenta_origen_id;
  if not found or v_tarjeta.tipo <> 'tarjeta' or coalesce(v_tarjeta.limite_centavos, 0) <= 0 then
    return new;
  end if;

  -- 3. Los cargos del banco (intereses, comisiones, anualidad, IVA) no son compras: destino en una cuenta de gasto financiero,
  --    o categoría (la del movimiento o, si no trae, la de la cuenta de destino) del tipo comisión, interés o anualidad.
  select * into v_destino from public.fin_cuentas c where c.hogar_id = new.hogar_id and c.id = new.cuenta_destino_id;
  if not found then
    return new;
  end if;
  if v_destino.tipo = 'gasto_financiero'
     or public.fin_categoria_es_cargo_del_banco(new.hogar_id, coalesce(new.categoria_id, v_destino.categoria_id)) then
    return new;
  end if;

  -- 4. Un id que ya existe no se reevalúa contra sí mismo (reenvío de la cola); lo descarta ON CONFLICT o la llave.
  if exists (select 1 from public.fin_movimientos m where m.id = new.id) then
    return new;
  end if;

  -- 5. Serializar por tarjeta: dos compras simultáneas no pasan las dos (cada una espera a que la otra termine y la ve).
  perform pg_advisory_xact_lock(hashtextextended('fin_limite_tarjeta:' || v_tarjeta.id::text, 0));
  select c.limite_centavos into v_tarjeta.limite_centavos from public.fin_cuentas c where c.id = v_tarjeta.id;
  if coalesce(v_tarjeta.limite_centavos, 0) <= 0 then
    return new;
  end if;

  -- 6. Lo disponible puede ser negativo (sobregiro): entonces toda compra se bloquea. Un monto igual al disponible cabe.
  v_disponible := public.fin_limite_tarjeta_disponible(v_tarjeta.id);
  if new.monto_centavos > v_disponible then
    raise exception using
      errcode = 'FN001',
      message = 'limite_tarjeta_excedido',
      hint    = 'Esta compra supera lo disponible de la tarjeta. Registra un abono primero.';
  end if;
  return new;
end
$$;
comment on function public.fin_limite_tarjeta_validar() is
  'Tarjeta al límite en el servidor (D35, D36 P-L5): rechaza con FN001 una compra con tarjeta que excede lo disponible '
  '(fin_limite_tarjeta_disponible: límite − saldo − pendientes − saldo restante de los MSI). Sin cifras en el error. Ver la cabecera de 20261159.';

-- 2. Columnas explícitas en fin_msi --------------------------------------------------------------------------------------
alter table public.fin_msi
  add column via text not null default 'manual' check (via in ('manual', 'importacion')),
  add column pagadas_al_crear smallint not null default 0 check (pagadas_al_crear >= 0);
alter table public.fin_msi
  add constraint fin_msi_pagadas_al_crear check (pagadas_al_crear <= mensualidades);
comment on column public.fin_msi.via is
  'manual = compra a meses registrada por una persona; importacion = viene de la ficha importada (historia). Solo una compra NUEVA '
  '(manual, 0 pagadas) se revisa contra el límite de su tarjeta (D36). Por omisión manual: lo más estricto.';
comment on column public.fin_msi.pagadas_al_crear is
  'Mensualidades que ya estaban pagadas al registrar la compra. 0 = compra nueva (su total ocupa límite y se revisa); una o más = compra '
  'en curso registrada como historia (no se bloquea). Por omisión 0: lo más estricto. Informativa después de la alta.';

-- 3. El disparador de MSI ------------------------------------------------------------------------------------------------
create function public.fin_msi_limite_validar()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
declare
  v_deuda      public.fin_deudas%rowtype;
  v_tarjeta    public.fin_cuentas%rowtype;
  v_disponible bigint;
begin
  -- 0. Permiso primero (la política de INSERT se evalúa después de este disparador): quien no administra el libro recibe el mismo
  --    42501 que daría la política, con o sin disponible; el rechazo del límite no sirve de oráculo. Sin sesión de persona
  --    (service_role, el dueño de la tabla) la regla corre igual.
  if public.persona_actual() is not null and not public.fin_puede(new.libro_id, 'administrar') then
    raise exception using errcode = '42501',
      message = 'new row violates row-level security policy for table "fin_msi"';
  end if;

  -- 1. Solo se revisa un MSI NUEVO, activo y ligado a una tarjeta. Sin tarjeta ligada, inactivo, importado o en curso: pasa sin tocarse.
  if new.tarjeta_deuda_id is null or not new.activo or new.via <> 'manual' or new.pagadas_al_crear > 0 then
    return new;
  end if;

  -- 2. Un id que ya existe no se reevalúa contra sí mismo (reenvío de la cola); lo resuelve ON CONFLICT o la llave.
  if exists (select 1 from public.fin_msi s where s.id = new.id) then
    return new;
  end if;

  -- 3. La tarjeta: su deuda (explícita, `tarjeta_deuda_id`) y la cuenta de crédito con límite capturado (sin límite no se bloquea).
  --    Que sea de clase tarjeta y del mismo libro lo validan fin_msi_validar y la llave foránea.
  select * into v_deuda from public.fin_deudas d where d.libro_id = new.libro_id and d.id = new.tarjeta_deuda_id and d.clase = 'tarjeta';
  if not found or v_deuda.cuenta_pasivo_id is null then
    return new;
  end if;
  select * into v_tarjeta from public.fin_cuentas c where c.hogar_id = new.hogar_id and c.id = v_deuda.cuenta_pasivo_id;
  if not found or v_tarjeta.tipo <> 'tarjeta' or coalesce(v_tarjeta.limite_centavos, 0) <= 0 then
    return new;
  end if;

  -- 4. Serializar por tarjeta con el MISMO candado que las compras.
  perform pg_advisory_xact_lock(hashtextextended('fin_limite_tarjeta:' || v_tarjeta.id::text, 0));
  select c.limite_centavos into v_tarjeta.limite_centavos from public.fin_cuentas c where c.id = v_tarjeta.id;
  if coalesce(v_tarjeta.limite_centavos, 0) <= 0 then
    return new;
  end if;

  -- 5. Lo disponible, con lo que hay en la base en este instante (la fórmula ya descuenta lo declarado por los demás MSI nuevos de
  --    esta tarjeta cuya apertura todavía no llegó).
  v_disponible := public.fin_limite_tarjeta_disponible(v_tarjeta.id);

  -- 6. Su pendiente (con 0 pagadas, el total) debe caber: igual al disponible pasa, un centavo más no. Con la tarjeta en sobregiro
  --    (disponible negativo) ningún MSI nuevo entra.
  if new.monto_total_centavos > v_disponible then
    raise exception using
      errcode = 'FN001',
      message = 'limite_tarjeta_excedido',
      hint    = 'Esta compra supera lo disponible de la tarjeta. Registra un abono primero.';
  end if;
  return new;
end
$$;
comment on function public.fin_msi_limite_validar() is
  'Tarjeta al límite en el servidor para la CREACIÓN de un MSI (D36): un MSI nuevo (via manual, 0 pagadas, activo) ligado a una tarjeta con '
  'límite debe caber en lo disponible (mismo fin_limite_tarjeta_disponible y mismas excepciones que el de movimientos) o se rechaza con FN001 '
  'sin cifras. Comprueba antes el permiso de administrar el libro (sin oráculo). Ver la cabecera de 20261163.';

create trigger fin_d_limite_tarjeta before insert on public.fin_msi
  for each row execute function public.fin_msi_limite_validar();

-- 4. Privilegios (convención 12: la lista completa; INSERT y UPDATE de las dos columnas nuevas) ------------------------------
grant insert (id, hogar_id, libro_id, deuda_id, tarjeta_deuda_id, cuenta_pasivo_id, comercio, descripcion,
              fecha_compra, monto_total_centavos, mensualidades, activo, precio_contado_centavos,
              via, pagadas_al_crear),
      update (id, hogar_id, libro_id, deuda_id, tarjeta_deuda_id, cuenta_pasivo_id, comercio, descripcion,
              fecha_compra, monto_total_centavos, mensualidades, activo,
              via, pagadas_al_crear)
  on public.fin_msi to authenticated;

revoke execute on function public.fin_limite_tarjeta_disponible(uuid), public.fin_msi_limite_validar()
  from public, anon, authenticated, service_role;
