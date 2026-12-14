-- =============================================================================
-- GRAVITY · Alimentación · La pareja también fija el libro de la casa, y el cierre usa el único libro compartido
-- (decisión del dueño, aprobada el 10/dic/2026; spec fase-8-alimentacion-presupuesto-simple.md; D5, D28, D35, D36)
-- =============================================================================
-- El hueco. `ali_ajustes.libro_casa_id` es el libro de Finanzas donde se registran las compras de comida de la casa. La política de
-- escritura directa de esa tabla es la de Fase 7 (`ali_puede7(..., 'ajustes', ..., 'escribir')` = solo el dueño), así que la pareja no
-- podía guardar el libro y, si el dueño no lo había elegido, la pareja no podía cerrar compras (`AL007`).
--
-- Qué hace (hacia adelante; NO edita ninguna migración anterior y NO cambia ninguna firma existente ni la política de escritura directa):
--
--   1. ali_fijar_libro_casa(p_hogar_id uuid, p_libro_id uuid) -> jsonb       (SECURITY DEFINER, search_path vacío)
--      · Quién: el dueño y la pareja del hogar (`ali_cuenta_de` = dueno | pareja HOY). Nadie más: familiar (con o sin Papá conectado), Casa
--        (la tablet), cuidadora, cuenta maestra, otro hogar, quien ya no es del hogar, quien no tiene hogar, sin sesión, `anon`: 42501
--        uniforme (no revela si el hogar o el libro existen). La escritura directa a `ali_ajustes` sigue siendo solo del dueño.
--      · Qué: `p_libro_id` debe ser un libro COMPARTIDO y ACTIVO del MISMO hogar (no personal, no representado, no de otro hogar, no
--        inventado, no nulo): si no, 22023 con frases fijas (sin ids ni nombres). No se puede «quitar» el libro por aquí.
--      · Idempotente: si ya es el guardado, no escribe nada (`ya_estaba = true`). Dos llamadas a la vez en el hogar se serializan con un
--        candado consultivo. Quien lo fija queda en `actualizado_por` (lo pone el disparador `ali7_a_propio`).
--      · La pareja puede CAMBIAR el libro que había elegido el dueño (igual que el dueño con su escritura directa): se propone pedir al
--        dueño si esto debe ser solo-si-está-vacío (ver el README).
--      · Resultado: `{libro_casa_id, ya_estaba}`. Concedida solo a `authenticated` (no a `anon` ni a `service_role`).
--
--   2. ali_libro_casa_unico(p_hogar_id uuid) -> uuid    (auxiliar; SECURITY DEFINER; la usa `ali_registrar_lote_simple`, que es INVOKER)
--      · El id del ÚNICO libro compartido activo del hogar, o nulo si hay cero o varios. Cuenta TODOS los del hogar, no solo los que quien
--        llama puede ver (si no, una pareja que no es miembro de uno de ellos creería que hay uno solo y elegiría mal).
--      · Solo contesta al dueño y a la pareja; a cualquier otra persona (o sin sesión) le devuelve nulo.
--
--   3. ali_registrar_lote_simple (create or replace; MISMA firma, mismo cuerpo salvo el paso 4 y el texto de AL007): cuando
--      `ali_ajustes.libro_casa_id` es nulo usa el único libro compartido activo del hogar y lo GUARDA llamando a `ali_fijar_libro_casa`
--      dentro de la misma transacción (así el vínculo `ali_vincular_lote_simple` y las demás funciones de Alimentación que leen
--      `libro_casa_id` ven el mismo libro, y agregar después un segundo libro compartido no rompe el cierre). Si hay CERO o VARIOS
--      libros compartidos y ninguno guardado: `AL007` `lote_libro_casa_sin_elegir` (la app deja elegir con `ali_fijar_libro_casa`).
--      Después se sigue comprobando que quien llama ESCRIBA en ese libro (`fin_puede`): una pareja que no es miembro recibe 42501, no AL007.
--      Todo lo demás (permisos, AL001 a AL010, atomicidad, idempotencia por movimiento, SECURITY INVOKER) no cambia. Si el cierre falla,
--      también se deshace el guardado del libro (misma transacción).
--
-- Sin bitácora nueva y sin datos en los mensajes (D20). Sin secretos ni datos reales. Convención 12 no aplica (no cambian columnas).
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Fijar el libro de la casa (dueño o pareja)
-- -----------------------------------------------------------------------------
create function public.ali_fijar_libro_casa(p_hogar_id uuid, p_libro_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actual uuid;
  v_existe boolean;
begin
  -- 1. Sesión y cuenta: solo dueño o pareja. Un 42501 uniforme, antes de mirar nada más.
  if public.persona_actual() is null then
    raise exception using errcode = '42501', message = 'Se necesita una sesión.';
  end if;
  if p_hogar_id is null or coalesce(public.ali_cuenta_de(p_hogar_id), '') not in ('dueno', 'pareja') then
    raise exception using errcode = '42501', message = 'Tu cuenta no elige el libro de las compras de la casa.';
  end if;

  -- 2. El libro: compartido, activo y del mismo hogar. Nada se escribe todavía.
  if p_libro_id is null then
    raise exception using errcode = '22023', message = 'Indica el libro compartido de la casa.';
  end if;
  if not exists (select 1 from public.fin_libros l
                  where l.id = p_libro_id and l.hogar_id = p_hogar_id and l.tipo = 'compartido' and l.activo) then
    raise exception using errcode = '22023', message = 'El libro de la casa debe ser un libro compartido activo del hogar.';
  end if;

  -- 3. Una llamada a la vez por hogar; repetir lo mismo no escribe nada.
  perform pg_advisory_xact_lock(hashtextextended('ali_fijar_libro_casa:' || p_hogar_id::text, 0));
  select a.libro_casa_id into v_actual from public.ali_ajustes a where a.hogar_id = p_hogar_id;
  v_existe := found;
  if v_existe and v_actual is not distinct from p_libro_id then
    return jsonb_build_object('libro_casa_id', p_libro_id, 'ya_estaba', true);
  end if;

  insert into public.ali_ajustes (hogar_id, libro_casa_id) values (p_hogar_id, p_libro_id)
  on conflict (hogar_id) do update set libro_casa_id = excluded.libro_casa_id;
  return jsonb_build_object('libro_casa_id', p_libro_id, 'ya_estaba', false);
end
$$;
comment on function public.ali_fijar_libro_casa(uuid, uuid) is
  'Fija el libro compartido de las compras de la casa (ali_ajustes.libro_casa_id). Dueño y pareja del hogar; nadie más (42501). El libro debe ser '
  'compartido, activo y del mismo hogar (22023). Idempotente ({libro_casa_id, ya_estaba}). Antes solo el dueño podía escribir ali_ajustes (20261174).';

-- -----------------------------------------------------------------------------
-- 2. El único libro compartido del hogar (auxiliar de ali_registrar_lote_simple)
-- -----------------------------------------------------------------------------
create function public.ali_libro_casa_unico(p_hogar_id uuid)
returns uuid
language sql stable
security definer
set search_path = ''
as $$
  select case when coalesce(public.ali_cuenta_de(p_hogar_id), '') in ('dueno', 'pareja')
              then (select case when count(*) = 1 then (array_agg(l.id))[1] end
                      from public.fin_libros l
                     where l.hogar_id = p_hogar_id and l.tipo = 'compartido' and l.activo)
         end
$$;
comment on function public.ali_libro_casa_unico(uuid) is
  'Id del único libro compartido activo del hogar, o nulo si hay cero o varios. Cuenta todos los del hogar (no solo los que ve quien llama). '
  'Solo contesta al dueño y a la pareja; a los demás, nulo. La usa ali_registrar_lote_simple cuando ali_ajustes.libro_casa_id es nulo (20261174).';

-- -----------------------------------------------------------------------------
-- 3. ali_registrar_lote_simple: el mismo cuerpo de 20261172, con el paso 4 nuevo
-- -----------------------------------------------------------------------------
create or replace function public.ali_registrar_lote_simple(
  p_hogar_id        uuid,
  p_movimiento_id   uuid,
  p_cuenta_origen_id uuid,
  p_ids             uuid[],
  p_nota            text default null,
  p_fecha           date default null,
  p_monto_esperado  bigint default null)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_hoy       date := (now() at time zone 'America/Mexico_City')::date;
  v_libro     uuid;
  v_guardado  boolean;
  v_cat       uuid;
  v_gasto     uuid;
  v_mov       public.fin_movimientos%rowtype;
  v_existe    boolean := false;
  v_n         integer;
  v_pend      integer;
  v_sinprecio integer;
  v_otro      integer;
  v_ligados   integer;
  v_total     bigint;
  v_nota      text;
  v_res       jsonb;
begin
  -- 1. Sesión y permiso del módulo (dueño o pareja). Un 42501 uniforme: no revela si el hogar o los productos existen.
  if public.persona_actual() is null then
    raise exception using errcode = '42501', message = 'Se necesita una sesión.';
  end if;
  if not public.ali_puede_simple(p_hogar_id, 'marcar') then
    raise exception using errcode = '42501', message = 'Tu cuenta no cierra compras de la lista.';
  end if;

  -- 2. Forma de los datos. Nada se escribe todavía.
  if p_movimiento_id is null or p_cuenta_origen_id is null then
    raise exception using errcode = '22023', message = 'Faltan el movimiento o la cuenta de pago.';
  end if;
  if p_ids is null or cardinality(p_ids) not between 1 and 200 or array_position(p_ids, null) is not null
     or (select count(distinct x) from unnest(p_ids) x) <> cardinality(p_ids) then
    raise exception using errcode = '22023', message = 'Indica de 1 a 200 productos distintos.';
  end if;
  if p_monto_esperado is not null and p_monto_esperado <= 0 then
    raise exception using errcode = '22023', message = 'El importe esperado va en centavos y es mayor que cero.';
  end if;
  if p_fecha is not null and (p_fecha > v_hoy + 1 or p_fecha < v_hoy - 90) then
    raise exception using errcode = '22023', message = 'La fecha de la compra está fuera de lo permitido (hasta 90 días atrás).';
  end if;
  v_nota := nullif(btrim(regexp_replace(coalesce(p_nota, ''), '[[:space:]]+', ' ', 'g')), '');
  if v_nota is not null and (char_length(v_nota) > 200 or v_nota ~ '[[:cntrl:]]') then
    raise exception using errcode = '22023', message = 'La nota es de hasta 200 caracteres y sin caracteres de control.';
  end if;

  -- 3. Una llamada a la vez por movimiento: el reenvío de la cola que llega junto a la original espera, ve lo que dejó y devuelve ya_estaba.
  perform pg_advisory_xact_lock(hashtextextended('ali_registrar_lote_simple:' || p_movimiento_id::text, 0));

  -- 4. Libro compartido de la casa: el guardado en ali_ajustes o, si no hay, el ÚNICO libro compartido activo del hogar (20261174), que se guarda
  --    aquí mismo con ali_fijar_libro_casa (misma transacción). Cero o varios y ninguno guardado: AL007. Luego, permiso para escribir en él (la pareja
  --    puede no ser miembro de ese libro: 42501, no AL007).
  select a.libro_casa_id into v_libro from public.ali_ajustes a where a.hogar_id = p_hogar_id;
  v_guardado := v_libro is not null;
  if not v_guardado then
    v_libro := public.ali_libro_casa_unico(p_hogar_id);
  end if;
  if v_libro is null then
    raise exception using errcode = 'AL007', message = 'lote_libro_casa_sin_elegir',
      hint = 'Falta elegir el libro compartido de las compras de la casa (lo eligen el dueño o la pareja).';
  end if;
  if not public.fin_puede(v_libro, 'escribir') then
    raise exception using errcode = '42501', message = 'No escribes en el libro de la casa.';
  end if;
  if not v_guardado then
    perform public.ali_fijar_libro_casa(p_hogar_id, v_libro);
  end if;

  -- 5. Categoría «Alimentación» del sistema y su cuenta de gasto (la misma que usa ali7_cuenta_gasto_por_omision).
  select k.id, k.cuenta_gasto_id into v_cat, v_gasto
    from public.fin_categorias k
   where k.hogar_id = p_hogar_id and k.nivel = 1 and k.es_del_sistema and k.nombre = 'Alimentación' and k.cuenta_gasto_id is not null
   limit 1;
  if v_cat is null then
    raise exception using errcode = 'AL009', message = 'lote_categoria_faltante',
      hint = 'No encontramos la categoría Alimentación del sistema en Finanzas.';
  end if;

  -- 6. ¿Ya existe ese movimiento? Solo se acepta si es EL gasto de esta compra: gasto vigente (no anulado) del libro de la casa, de la misma cuenta
  --    de pago y a la cuenta de gasto de Alimentación. Otra cosa con ese id: AL006.
  select * into v_mov from public.fin_movimientos m where m.hogar_id = p_hogar_id and m.id = p_movimiento_id;
  v_existe := found;
  if v_existe and (v_mov.tipo <> 'gasto' or v_mov.libro_origen_id is distinct from v_libro
                   or v_mov.cuenta_origen_id <> p_cuenta_origen_id or v_mov.cuenta_destino_id <> v_gasto
                   or exists (select 1 from public.fin_movimientos a where a.hogar_id = p_hogar_id and a.anula_a = v_mov.id)) then
    raise exception using errcode = 'AL006', message = 'lote_movimiento_otro',
      hint = 'Ese movimiento ya existe con otro contenido o fue anulado: la compra se cierra con un movimiento nuevo.';
  end if;

  -- 7. Los productos del lote, como los ve quien llama (RLS): existen, están comprados, con precio y libres. El importe es la suma de sus totales.
  select count(*), count(*) filter (where not i.comprado), count(*) filter (where i.total_centavos is null),
         count(*) filter (where i.movimiento_id is not null and i.movimiento_id <> p_movimiento_id),
         count(*) filter (where i.movimiento_id = p_movimiento_id), coalesce(sum(i.total_centavos), 0)
    into v_n, v_pend, v_sinprecio, v_otro, v_ligados, v_total
    from public.ali_lista_simple i where i.hogar_id = p_hogar_id and i.id = any (p_ids);
  if v_n <> cardinality(p_ids) then
    raise exception using errcode = 'AL005', message = 'lote_renglon_inexistente', hint = 'Algún producto ya no está en la lista.';
  end if;
  if v_pend > 0 then
    raise exception using errcode = 'AL003', message = 'lote_no_comprado', hint = 'Algún producto ya no está marcado como comprado.';
  end if;
  if v_sinprecio > 0 then
    raise exception using errcode = 'AL002', message = 'lote_sin_precio', hint = 'Algún producto comprado no tiene precio.';
  end if;
  if v_otro > 0 then
    raise exception using errcode = 'AL004', message = 'lote_ya_ligado', hint = 'Algún producto ya está en otro movimiento de Finanzas.';
  end if;
  if p_monto_esperado is not null and p_monto_esperado <> v_total then
    raise exception using errcode = 'AL001', message = 'lote_monto_cambio', hint = 'Los precios cambiaron: revisa el total antes de cerrar la compra.';
  end if;
  if v_total <= 0 then
    raise exception using errcode = '22023', message = 'El importe de la compra debe ser mayor que cero.';
  end if;

  -- 8. Reenvío: el gasto ya existe. Con el mismo importe y todos los productos ya ligados, no hay nada que hacer.
  if v_existe then
    if v_mov.monto_centavos <> v_total then
      raise exception using errcode = 'AL006', message = 'lote_movimiento_otro',
        hint = 'Ese movimiento ya existe con otro contenido o fue anulado: la compra se cierra con un movimiento nuevo.';
    end if;
    if v_ligados = v_n then
      return jsonb_build_object('movimiento_id', p_movimiento_id, 'productos', v_n, 'monto_centavos', v_total, 'ya_estaba', true);
    end if;
    -- Gasto registrado por el flujo viejo y vínculo pendiente: solo se liga (abajo), sin insertar otro gasto.
  else
    -- 9. El gasto, con los privilegios de quien llama. Cuenta de pago del libro de la casa; el resto (activa, tarjeta al límite, permisos) lo
    --    decide el libro: 55000, 23503, 42501 y FN001 pasan tal cual y deshacen todo.
    if not exists (select 1 from public.fin_cuentas c
                    where c.hogar_id = p_hogar_id and c.id = p_cuenta_origen_id and c.libro_id = v_libro) then
      raise exception using errcode = 'AL008', message = 'lote_cuenta_invalida', hint = 'Elige una cuenta de pago del libro de la casa.';
    end if;
    begin
      insert into public.fin_movimientos (id, hogar_id, tipo, fecha, registrado_en, cuenta_origen_id, cuenta_destino_id, monto_centavos,
                                          categoria_id, via, nota)
      values (p_movimiento_id, p_hogar_id, 'gasto', coalesce(p_fecha, v_hoy), now(), p_cuenta_origen_id, v_gasto, v_total,
              v_cat, 'manual',
              coalesce(v_nota, format('Compra de la lista (%s %s)', v_n, case when v_n = 1 then 'producto' else 'productos' end)));
    exception when unique_violation then
      raise exception using errcode = 'AL006', message = 'lote_movimiento_otro',
        hint = 'Ese movimiento ya existe con otro contenido o fue anulado: la compra se cierra con un movimiento nuevo.';
    end;
  end if;

  -- 10. El vínculo, en la MISMA transacción (aquí se toman los candados de las filas). Si falla, se deshace también el gasto. Lo único que
  --     puede fallar después de las validaciones de arriba es que otro equipo cambió el lote en medio: se vuelve a mirar para dar el motivo.
  begin
    v_res := public.ali_vincular_lote_simple(p_hogar_id, p_movimiento_id, p_ids);
  exception when sqlstate '22023' or sqlstate 'P0002' then
    declare
      v_n2 integer; v_pend2 integer; v_sinprecio2 integer; v_otro2 integer; v_total2 bigint;
    begin
      select count(*), count(*) filter (where not i.comprado), count(*) filter (where i.total_centavos is null),
             count(*) filter (where i.movimiento_id is not null and i.movimiento_id <> p_movimiento_id), coalesce(sum(i.total_centavos), 0)
        into v_n2, v_pend2, v_sinprecio2, v_otro2, v_total2
        from public.ali_lista_simple i where i.hogar_id = p_hogar_id and i.id = any (p_ids);
      if v_n2 <> cardinality(p_ids) then
        raise exception using errcode = 'AL005', message = 'lote_renglon_inexistente', hint = 'Algún producto ya no está en la lista.';
      elsif v_pend2 > 0 then
        raise exception using errcode = 'AL003', message = 'lote_no_comprado', hint = 'Algún producto ya no está marcado como comprado.';
      elsif v_sinprecio2 > 0 then
        raise exception using errcode = 'AL002', message = 'lote_sin_precio', hint = 'Algún producto comprado no tiene precio.';
      elsif v_otro2 > 0 then
        raise exception using errcode = 'AL004', message = 'lote_ya_ligado', hint = 'Algún producto ya está en otro movimiento de Finanzas.';
      elsif v_total2 <> v_total then
        raise exception using errcode = 'AL001', message = 'lote_monto_cambio', hint = 'Los precios cambiaron: revisa el total antes de cerrar la compra.';
      end if;
      raise exception using errcode = 'AL010', message = 'lote_cambio_en_curso', hint = 'El lote cambió mientras se cerraba la compra: vuelve a intentarlo.';
    end;
  end;

  return jsonb_build_object('movimiento_id', p_movimiento_id, 'productos', v_n, 'monto_centavos', v_total, 'ya_estaba', false);
end
$$;
comment on function public.ali_registrar_lote_simple(uuid, uuid, uuid, uuid[], text, date, bigint) is
  'Cierra la compra del presupuesto de comida simple en UNA transacción: inserta el gasto de Alimentación (importe = suma de los totales de los productos comprados, '
  'con precio y libres) en el libro compartido de la casa y lo liga al lote con ali_vincular_lote_simple; si algo falla no queda ni el gasto ni el vínculo. '
  'SECURITY INVOKER: valen la RLS, los privilegios y los disparadores de fin_movimientos de quien llama (incluido el límite de tarjeta, FN001). Dueño y pareja que '
  'escriben en el libro de la casa. Si ali_ajustes.libro_casa_id es nulo usa el único libro compartido activo del hogar y lo guarda (ali_fijar_libro_casa, 20261174); '
  'con cero o varios, AL007. Idempotente por p_movimiento_id (ya_estaba = true). p_monto_esperado (opcional) es el total que la persona confirmó: si ya no '
  'coincide, AL001. Códigos estables AL001 a AL010 (clave en message; ver la cabecera de 20261172) además de 42501, 22023 y FN001. Resultado: '
  '{movimiento_id, productos, monto_centavos, ya_estaba}.';

revoke all on function public.ali_registrar_lote_simple(uuid, uuid, uuid, uuid[], text, date, bigint) from public, anon, authenticated, service_role;
grant execute on function public.ali_registrar_lote_simple(uuid, uuid, uuid, uuid[], text, date, bigint) to authenticated;

-- -----------------------------------------------------------------------------
-- 4. Privilegios (convención 3: `authenticated` ejecuta; ni `anon` ni `service_role`)
-- -----------------------------------------------------------------------------
revoke all on function public.ali_fijar_libro_casa(uuid, uuid), public.ali_libro_casa_unico(uuid) from public, anon, authenticated, service_role;
grant execute on function public.ali_fijar_libro_casa(uuid, uuid), public.ali_libro_casa_unico(uuid) to authenticated;
