-- =============================================================================
-- GRAVITY · Alimentación · Cerrar la compra del presupuesto simple en UNA sola transacción
-- (petición de plataforma, spec fase-8-alimentacion-presupuesto-simple.md sección 14.2 hueco 1; D3, D5, D19, D28, D35, D36)
-- =============================================================================
-- El hueco. Cerrar la compra eran dos pasos separados: la app escribía el gasto en `fin_movimientos` por la cola de Finanzas y DESPUÉS
-- llamaba `ali_vincular_lote_simple` por la cola de Alimentación. Si otro equipo cambiaba un precio (o regresaba un producto) entre los
-- dos pasos, la suma ya no coincidía con el gasto, el vínculo se rechazaba y quedaba un GASTO SIN LIGAR (y la lista sin saber que ya se
-- registró).
--
-- Qué hace (hacia adelante; no edita ninguna migración anterior y NO cambia `ali_vincular_lote_simple`, que sigue sirviendo):
--
--   ali_registrar_lote_simple(p_hogar_id uuid, p_movimiento_id uuid, p_cuenta_origen_id uuid, p_ids uuid[],
--                             p_nota text default null, p_fecha date default null, p_monto_esperado bigint default null) -> jsonb
--
--   · SECURITY INVOKER (el mismo patrón de `fin_msi_crear`, 20261171): el gasto se inserta con los privilegios de quien llama, así que valen
--     EXACTAMENTE la RLS, los privilegios por columna y los disparadores de siempre sobre `fin_movimientos` (escribir en el libro, cuentas
--     activas, combinación de cuentas del gasto, y el LÍMITE DE TARJETA FN001 si la cuenta de origen es una tarjeta). No hay privilegios
--     nuevos y no se salta nada. Como `ali_lista_simple` no admite escritura directa a nadie, el vínculo lo hace la función ya existente
--     `ali_vincular_lote_simple` (security definer, con sus propias reglas: dueño o pareja, gasto vigente del libro de la casa, suma
--     EXACTA, nadie en otro movimiento) llamada DENTRO de esta misma transacción.
--   · UNA transacción: o quedan el movimiento de gasto y el vínculo del lote, o no queda nada (cualquier error deshace todo, también el
--     gasto ya insertado). No hay gasto huérfano.
--   · El importe lo calcula el servidor: suma de `total_centavos` de los renglones del lote (comprados, con precio). Categoría del sistema
--     «Alimentación» (nivel 1) y su cuenta de gasto; libro compartido de la casa (`ali_ajustes.libro_casa_id`); tipo gasto, `via` manual,
--     `registrado_en` = ahora; `fecha` = `p_fecha` o hoy en México (de 90 días atrás a un día adelante); nota = `p_nota` (hasta 200,
--     sin caracteres de control) o «Compra de la lista (N productos)».
--   · `p_monto_esperado` (opcional, centavos): el importe que la persona vio y CONFIRMÓ en pantalla. Si no coincide con la suma actual de
--     los precios, se rechaza con AL001 (alguien cambió un precio) y no se escribe nada. Sin él, solo se valida lo demás.
--   · Idempotente por `p_movimiento_id` (cola sin conexión): repetir la llamada con el mismo id no duplica gasto ni vínculo y devuelve el
--     mismo resultado con `ya_estaba = true`. Dos llamadas simultáneas con el mismo id se serializan (candado consultivo por id): la
--     segunda espera, ve lo de la primera y recibe `ya_estaba = true`. Si el id ya es un gasto vigente de la casa, mismo importe y misma
--     cuenta (el flujo viejo: gasto registrado y vínculo pendiente), NO se inserta otro: solo se liga (`ya_estaba = false`).
--   · Errores: 42501 (sin sesión o sin permiso: solo dueño y pareja que además escriben en el libro de la casa; Casa, cuidadora,
--     familiar, maestra, otro hogar y quien ya no es del hogar), 22023 (forma de los datos: lote de 1 a 200 productos distintos, nota,
--     fecha, importe esperado o importe cero), FN001 (límite de la tarjeta), 55000/23503 (cuenta no activa o ajena, del validador del libro)
--     y estos de código ESTABLE, que la app traduce a español. El `message` es siempre la clave (sin cifras, nombres ni ids) y el `hint`
--     una frase en español sin datos:
--
--       AL001 lote_monto_cambio            la suma de los precios ya no es la que se confirmó (alguien cambió un precio)
--       AL002 lote_sin_precio              algún producto del lote está comprado pero sin precio
--       AL003 lote_no_comprado             algún producto del lote ya no está comprado (se regresó a pendiente)
--       AL004 lote_ya_ligado               algún producto ya está en otro movimiento de Finanzas
--       AL005 lote_renglon_inexistente     algún producto no existe en este hogar
--       AL006 lote_movimiento_otro         ese id de movimiento ya existe con otro contenido (o fue anulado): usa otro id
--       AL007 lote_libro_casa_sin_elegir   el dueño no ha elegido el libro compartido de las compras de la casa
--       AL008 lote_cuenta_invalida         la cuenta de pago no es una cuenta del libro de la casa
--       AL009 lote_categoria_faltante      no está la categoría «Alimentación» del sistema (o su cuenta de gasto)
--       AL010 lote_cambio_en_curso         el lote cambió mientras se cerraba la compra: vuelve a intentarlo
--
--   · Resultado: `{movimiento_id, productos, monto_centavos, ya_estaba}`.
--
-- Sin bitácora nueva (D20: nada de dinero en avisos ni en la bitácora de Alimentación; `fin_movimientos` registra lo suyo con su
-- disparador) y sin datos en los mensajes. Dinero en centavos. Concedida solo a `authenticated` (no a anon ni a service_role).
-- =============================================================================

create function public.ali_registrar_lote_simple(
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

  -- 4. Libro compartido de la casa y permiso para escribir en él (la pareja puede no ser miembro de ese libro).
  select a.libro_casa_id into v_libro from public.ali_ajustes a where a.hogar_id = p_hogar_id;
  if v_libro is null then
    raise exception using errcode = 'AL007', message = 'lote_libro_casa_sin_elegir',
      hint = 'El dueño aún no elige el libro compartido de las compras de la casa.';
  end if;
  if not public.fin_puede(v_libro, 'escribir') then
    raise exception using errcode = '42501', message = 'No escribes en el libro de la casa.';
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
  'escriben en el libro de la casa. Idempotente por p_movimiento_id (ya_estaba = true). p_monto_esperado (opcional) es el total que la persona confirmó: si ya no '
  'coincide, AL001. Códigos estables AL001 a AL010 (clave en message; ver la cabecera de 20261172) además de 42501, 22023 y FN001. Resultado: '
  '{movimiento_id, productos, monto_centavos, ya_estaba}.';

revoke all on function public.ali_registrar_lote_simple(uuid, uuid, uuid, uuid[], text, date, bigint) from public, anon, authenticated, service_role;
grant execute on function public.ali_registrar_lote_simple(uuid, uuid, uuid, uuid[], text, date, bigint) to authenticated;
