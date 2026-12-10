-- =============================================================================
-- GRAVITY · Finanzas · Fase 8: «Dar de baja el MSI» (contraasiento con motivo, solo quien administra el libro)
-- (docs/specs/fase-8-finanzas-conciliacion-estado-cuenta.md, 6.4, 13.7 y P-C12, aprobada por el dueño el 10/dic/2026; D19, D20)
-- =============================================================================
-- Hoy una compra a meses (MSI) creada por error no tiene salida: el libro es solo agregar, `fin_msi` no se borra y la app nunca la
-- desactiva (R-M4 de la spec). Dos cosas la dejarían a medias si se hicieran por separado: desactivar el MSI (UPDATE de `activo`,
-- permiso de administrar) sin anular la apertura de su cuenta (la deuda seguiría inflada en el libro), o anular la apertura (permiso de
-- escribir, otro motivo) con el MSI todavía activo. Esta migración las junta, con lo MÍNIMO:
--
-- 1. `fin_msi_dar_de_baja(p_msi_id, p_motivo, p_anulacion_id)` (RPC, la ejecuta `authenticated`): en UNA transacción
--      · exige ADMINISTRAR el libro del MSI (D19: titular del personal, miembro del compartido, albacea del de Papá; el suplente solo sin
--        albacea). Quien no puede, o un id que no existe, recibe el MISMO 42501 (sin oráculo). Sin sesión de persona, también 42501.
--      · exige un motivo de 3 caracteres visibles (`fin_motivo_valido`, 23514) y de hasta 200 (22023);
--      · NO borra nada: AGREGA el contraasiento (`anulacion`) de la apertura de la cuenta del MSI, con el mismo monto, origen y destino
--        invertidos, la fecha de la apertura y el motivo; en el libro de Papá va en su nombre (el disparador del representado lo exige);
--        pasa por TODAS las reglas de siempre de `fin_movimientos` (permiso de escribir, libro activo, cuentas no cerradas);
--      · desactiva el MSI (`fin_msi.activo = false`) y su deuda (`fin_deudas.activa = false`: sin avisos de pago próximo);
--      · si el MSI tiene movimientos vivos además de la apertura (mensualidades pagadas, ajustes) NO da de baja: 22023 «anúlalos primero».
--        Así la baja nunca anula pagos por su cuenta (mueven dinero entre cuentas) y el saldo de la cuenta del MSI queda en cero;
--      · idempotente: repetir con el mismo `p_anulacion_id` (cola, doble clic) no duplica ni falla; el mismo id para otra cosa da 23505;
--        un MSI que ya estaba dado de baja responde `ya_estaba = true` sin cambiar nada;
--      · queda en la bitácora `finanzas.msi_baja` (quién, qué MSI, qué contraasiento), SIN el motivo ni cifras (D20): el motivo vive en el
--        contraasiento, donde lo ve quien lee el libro.
--    Devuelve jsonb `{msi_id, anulacion_id, ya_estaba}` (sin cifras).
-- 2. Un disparador en `fin_msi` (BEFORE UPDATE de `activo`) para que NO haya otro camino a medias:
--      · desactivar un MSI cuya apertura sigue VIVA se rechaza (23514 «usa dar de baja»): la baja siempre lleva su contraasiento;
--      · reactivar un MSI cuya apertura fue anulada se rechaza (23514): un MSI dado de baja no vuelve (se registra de nuevo).
--    (Hasta hoy la app no desactiva ningún MSI y ninguna prueba lo hacía; reactivar uno desactivado sin anular su apertura sigue igual.)
--
-- El conteo del límite de la tarjeta no cambia: la fórmula ya ignora los MSI inactivos y la cuenta queda en cero. Y la conciliación:
-- un MSI dado de baja sale de lo comparable y su alerta se cierra (20261166, caso 33 de la spec).
--
-- Lo que falta en la app (petición para finanzas/plataforma): ver supabase/README.md. Sin secretos ni datos reales.
-- =============================================================================

-- 1. La baja ------------------------------------------------------------------------------------------------------------
create function public.fin_msi_dar_de_baja(p_msi_id uuid, p_motivo text, p_anulacion_id uuid default gen_random_uuid())
returns jsonb
language plpgsql volatile security definer
set search_path = ''
as $$
declare
  v_persona uuid := public.persona_actual();
  v_msi     public.fin_msi%rowtype;
  v_libro   public.fin_libros%rowtype;
  v_ap      public.fin_movimientos%rowtype;
  v_prev    public.fin_movimientos%rowtype;
  v_motivo  text := btrim(p_motivo);
  v_hecho   boolean := false;
  v_anul    uuid;
begin
  -- 1. Permiso primero (mismo 42501 con un id que no existe: sin oráculo).
  if v_persona is null or p_msi_id is null then
    raise exception using errcode = '42501', message = 'No puedes dar de baja compras a meses de este libro.';
  end if;
  select * into v_msi from public.fin_msi s where s.id = p_msi_id;
  if not found or not public.fin_puede(v_msi.libro_id, 'administrar') then
    raise exception using errcode = '42501', message = 'No puedes dar de baja compras a meses de este libro.';
  end if;
  -- 2. Motivo (3 caracteres visibles, hasta 200) y un id de contraasiento.
  if p_anulacion_id is null then
    raise exception using errcode = '22023', message = 'Falta el id del contraasiento.';
  end if;
  if not public.fin_motivo_valido(v_motivo) then
    raise exception using errcode = '23514', message = 'El motivo necesita al menos 3 caracteres visibles.';
  end if;
  if char_length(v_motivo) > 200 then
    raise exception using errcode = '22023', message = 'El motivo admite hasta 200 caracteres.';
  end if;

  -- 3. Una baja a la vez por MSI; se vuelve a leer con el candado (y se bloquea la cuenta del MSI, ver abajo).
  perform pg_advisory_xact_lock(hashtextextended('fin_msi_baja:' || p_msi_id::text, 0));
  select * into v_msi from public.fin_msi s where s.id = p_msi_id;
  select * into v_libro from public.fin_libros l where l.id = v_msi.libro_id;
  -- Bloquea la cuenta del MSI (FOR UPDATE choca con el FOR KEY SHARE que toma la llave foránea de todo movimiento que la toca): un pago que
  -- se está guardando a la vez se termina ANTES de revisar (y la baja lo ve y se rechaza), y uno que llega después espera a que la baja termine.
  perform 1 from public.fin_cuentas c where c.id = v_msi.cuenta_pasivo_id for update;

  -- 4. Reintento del mismo contraasiento (cola sin conexión, doble clic): no duplica ni falla.
  select * into v_prev from public.fin_movimientos m where m.id = p_anulacion_id;
  if found then
    if v_prev.tipo = 'anulacion'
       and exists (select 1 from public.fin_movimientos o
                    where o.id = v_prev.anula_a and o.tipo = 'apertura'
                      and (o.cuenta_origen_id = v_msi.cuenta_pasivo_id or o.cuenta_destino_id = v_msi.cuenta_pasivo_id)) then
      return jsonb_build_object('msi_id', v_msi.id, 'anulacion_id', v_prev.id, 'ya_estaba', true);
    end if;
    raise exception using errcode = '23505', message = 'Ese id ya es de otro movimiento.';
  end if;

  -- 5. La apertura viva de la cuenta del MSI (como mucho una: el servidor no admite dos).
  select * into v_ap from public.fin_movimientos m
   where m.hogar_id = v_msi.hogar_id and m.tipo = 'apertura'
     and (m.cuenta_origen_id = v_msi.cuenta_pasivo_id or m.cuenta_destino_id = v_msi.cuenta_pasivo_id)
     and not exists (select 1 from public.fin_movimientos a where a.anula_a = m.id)
   limit 1;

  -- 6. Ya estaba dado de baja (sin apertura viva, MSI y deuda inactivos): no hay nada que cambiar.
  if not found and not v_msi.activo
     and not exists (select 1 from public.fin_deudas d where d.libro_id = v_msi.libro_id and d.id = v_msi.deuda_id and d.activa) then
    return jsonb_build_object('msi_id', v_msi.id, 'anulacion_id', null, 'ya_estaba', true);
  end if;

  if not v_libro.activo then
    raise exception using errcode = '55000', message = 'El libro está archivado: no admite movimientos nuevos.';
  end if;

  -- 7. Sin movimientos vivos además de la apertura (mensualidades pagadas, ajustes…): se anulan antes, cada uno con su motivo.
  if exists (select 1 from public.fin_movimientos m
              where (m.cuenta_origen_id = v_msi.cuenta_pasivo_id or m.cuenta_destino_id = v_msi.cuenta_pasivo_id)
                and m.tipo not in ('apertura', 'anulacion')
                and not exists (select 1 from public.fin_movimientos a where a.anula_a = m.id)) then
    raise exception using errcode = '22023',
      message = 'Esta compra a meses tiene movimientos (pagos o ajustes). Anúlalos primero y vuelve a darla de baja.';
  end if;

  -- 8. El contraasiento de la apertura (solo agregar), con el motivo; en el libro de Papá, en su nombre.
  if v_ap.id is not null then
    insert into public.fin_movimientos (id, hogar_id, tipo, fecha, registrado_en, cuenta_origen_id, cuenta_destino_id,
                                        monto_centavos, realizado_por, registrado_por, en_nombre_de, via, motivo,
                                        anula_a, estado_inicial)
    values (p_anulacion_id, v_ap.hogar_id, 'anulacion', v_ap.fecha, now(), v_ap.cuenta_destino_id, v_ap.cuenta_origen_id,
            v_ap.monto_centavos, v_persona, v_persona, v_ap.en_nombre_de, 'manual', v_motivo,
            v_ap.id, 'confirmado');
    v_anul := p_anulacion_id;
    v_hecho := true;
  end if;

  -- 9. El MSI y su deuda quedan inactivos (los avisos de pago próximo ya ignoran una deuda inactiva).
  if v_msi.activo then
    update public.fin_msi set activo = false where id = v_msi.id;
    v_hecho := true;
  end if;
  update public.fin_deudas d set activa = false
   where d.libro_id = v_msi.libro_id and d.id = v_msi.deuda_id and d.activa;
  if found then
    v_hecho := true;
  end if;

  if v_hecho then
    insert into public.bitacora (hogar_id, persona_id, accion, tabla, registro_id, detalle)
    values (v_msi.hogar_id, v_persona, 'finanzas.msi_baja', 'fin_msi', v_msi.id::text,
            jsonb_strip_nulls(jsonb_build_object('libro_id', v_msi.libro_id, 'anulacion_id', v_anul)));
  end if;
  return jsonb_build_object('msi_id', v_msi.id, 'anulacion_id', v_anul, 'ya_estaba', not v_hecho);
end
$$;
comment on function public.fin_msi_dar_de_baja(uuid, text, uuid) is
  'Dar de baja una compra a meses (P-C12): agrega el contraasiento de la apertura de su cuenta con motivo (3 caracteres visibles), desactiva '
  'el MSI y su deuda; en una transacción, idempotente por p_anulacion_id y solo para quien ADMINISTRA el libro (mismo 42501 con un id '
  'inexistente). Rechaza con 22023 si el MSI tiene pagos o ajustes vivos. No borra nada. Devuelve {msi_id, anulacion_id, ya_estaba}.';

-- 2. Sin caminos a medias --------------------------------------------------------------------------------------------------
create function public.fin_msi_baja_proteger()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
begin
  if old.activo and not new.activo then
    -- Desactivar exige haber anulado antes la apertura de su cuenta.
    if exists (select 1 from public.fin_movimientos m
                where m.tipo = 'apertura'
                  and (m.cuenta_origen_id = new.cuenta_pasivo_id or m.cuenta_destino_id = new.cuenta_pasivo_id)
                  and not exists (select 1 from public.fin_movimientos a where a.anula_a = m.id)) then
      raise exception using errcode = '23514',
        message = 'Una compra a meses se da de baja con su contraasiento: usa «Dar de baja el MSI».';
    end if;
  elsif not old.activo and new.activo then
    -- Un MSI dado de baja (su apertura anulada) no se reactiva: se registra de nuevo.
    if exists (select 1 from public.fin_movimientos m
                where m.tipo = 'apertura'
                  and (m.cuenta_origen_id = new.cuenta_pasivo_id or m.cuenta_destino_id = new.cuenta_pasivo_id)
                  and exists (select 1 from public.fin_movimientos a where a.anula_a = m.id)) then
      raise exception using errcode = '23514',
        message = 'Una compra a meses dada de baja no se reactiva: regístrala de nuevo.';
    end if;
  end if;
  return new;
end
$$;
comment on function public.fin_msi_baja_proteger() is
  'Antes de cambiar fin_msi.activo: desactivar exige la apertura de su cuenta ya anulada; reactivar un MSI cuya apertura fue anulada se '
  'rechaza (23514). Así «dar de baja» siempre lleva su contraasiento. Interna del disparador.';

create trigger fin_c_baja before update of activo on public.fin_msi
  for each row when (old.activo is distinct from new.activo) execute function public.fin_msi_baja_proteger();

-- 3. Privilegios ---------------------------------------------------------------------------------------------------------
revoke execute on function public.fin_msi_dar_de_baja(uuid, text, uuid) from public, anon, authenticated, service_role;
grant execute on function public.fin_msi_dar_de_baja(uuid, text, uuid) to authenticated;
revoke execute on function public.fin_msi_baja_proteger() from public, anon, authenticated, service_role;
