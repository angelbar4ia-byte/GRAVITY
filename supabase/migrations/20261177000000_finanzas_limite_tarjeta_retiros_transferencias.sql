-- =============================================================================
-- GRAVITY · Finanzas · El límite de la tarjeta también revisa retiros y transferencias que SALEN de una tarjeta de crédito
-- (DECISIÓN DEL DUEÑO, 11/dic/2026, pregunta 15 de docs/specs/fase-8-voz-total.md, hueco H3; D35, D36 P-L5; D3, D5, D6)
-- =============================================================================
-- Contexto. 20261159, 20261163 y 20261173 pusieron el disparador `fin_d_limite_tarjeta` en `fin_movimientos`, pero solo revisa un
-- `gasto` cuyo origen es una tarjeta. El dominio (`esCompraConTarjeta`, paquetes/finanzas_dominio/lib/src/limite_tarjeta.dart) hace lo
-- mismo: un retiro o una transferencia con origen en una tarjeta de crédito (una «disposición de efectivo») no se revisaba contra lo
-- disponible. El dueño decidió cerrar el hueco en el servidor.
--
-- Qué cambia (una sola función, `create or replace`, mismo cuerpo que 20261173 salvo lo que dice este bloque):
--   · Se revisan los movimientos de tipo `gasto` Y `transferencia` (el retiro de efectivo y la transferencia entre cuentas propias son
--     el tipo `transferencia` del libro) cuyo ORIGEN es una cuenta de tipo `tarjeta` con límite capturado (> 0).
--   · Mismo código de error (SQLSTATE `FN001`), mismo mensaje fijo `limite_tarjeta_excedido` y mismo hint, SIN cifras: la cola sin
--     conexión de la app lo trata igual (pasa a «Por revisar» a las 24 horas, D36).
--   · Misma fórmula (`fin_limite_tarjeta_disponible`: límite − saldo − pendientes − saldo restante de los MSI), mismo candado por tarjeta
--     (`pg_advisory_xact_lock`): un gasto y una transferencia simultáneos contra la misma tarjeta no pasan los dos.
--   · Solo cuenta el ORIGEN. Una transferencia cuyo DESTINO es una tarjeta no se revisa (no gasta límite: lo libera o, a lo más, no cambia
--     nada). Una transferencia de una tarjeta A a una tarjeta B revisa solo A.
--   · Las excepciones de la compra NO se heredan a la transferencia: el «cargo del banco» (destino de gasto financiero o categoría de
--     comisión/interés/anualidad) y la vía `importacion` con su estado de cuenta leído solo eximen a un `gasto`. Una transferencia con una
--     categoría que se llame «Comisión» o con vía `importacion` NO se salta el límite.
--   · Siguen sin revisarse (como en D35): apertura, ingreso, reembolso, pago de deuda, reclasificación, ajuste y, sobre todo, las
--     anulaciones y contraasientos (`anula_a` no nulo, tipo `anulacion`): anular un retiro o un abono devuelve el movimiento al estado
--     anterior aunque deje la tarjeta sobregirada. Un tipo `transferencia` con `anula_a` lo rechaza la llave `fin_movimientos_anula_solo_en_anulacion`
--     (23514), así que `anula_a` no sirve para colarse.
--
-- Lo que esta migración NO cambia (se dice para que nadie se confíe): hoy `fin_a_validar` (20261021) exige que una transferencia vaya de un
-- activo a un activo, así que un retiro o una transferencia con origen en una tarjeta (un pasivo) YA se rechaza antes con 22023; el
-- disparador del límite es la segunda capa para el día en que el libro admita la disposición de efectivo (y para cualquier camino que
-- no pase por `fin_a_validar`). Hoy las pruebas SQL (162) lo ejercitan con `fin_a_validar` apagado dentro de una transacción de prueba. El
-- dominio y la app (`esCompraConTarjeta`, `excesoDeCompra`, la hoja manual) siguen mirando solo `gasto`: hay que alinearlos (pendiente
-- anotado para los agentes de finanzas y calidad; esta migración no toca código de la app).
-- Sin oráculo: el disparador corre después de los permisos del libro (fin_a_, fin_b_, fin_c_), así que quien no puede escribir en el libro
-- de una tarjeta ajena recibe su rechazo de permisos, nunca FN001.
--
-- Migración nueva, hacia adelante: NO edita ninguna anterior. Filas ya guardadas: no se tocan (todo es BEFORE INSERT). Dinero en bigint de
-- centavos. Sin secretos ni datos reales.
-- =============================================================================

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
  -- 1. Solo se revisa un GASTO o una TRANSFERENCIA (retiro) sin anulación. Todo lo demás pasa sin tocarse. Solo un gasto con via = importacion
  --    pasa si tiene su estado de cuenta leído del PDF (vínculo real, 20261173): una transferencia no hereda esa excepción.
  if new.tipo not in ('gasto', 'transferencia') or new.anula_a is not null then
    return new;
  end if;
  if new.tipo = 'gasto' and new.via = 'importacion'
     and public.fin_gasto_importado_vinculado(new.hogar_id, new.cuenta_origen_id, new.fecha) then
    return new;
  end if;

  -- 2. Con origen en una tarjeta con límite capturado (sin límite no se bloquea). Las cuentas ya las validó fin_a_validar.
  select * into v_tarjeta from public.fin_cuentas c where c.hogar_id = new.hogar_id and c.id = new.cuenta_origen_id;
  if not found or v_tarjeta.tipo <> 'tarjeta' or coalesce(v_tarjeta.limite_centavos, 0) <= 0 then
    return new;
  end if;

  -- 3. Los cargos del banco (intereses, comisiones, anualidad, IVA) no son compras: destino en una cuenta de gasto financiero, o categoría
  --    (la del movimiento o, si no trae, la de la cuenta de destino) del tipo comisión, interés o anualidad. SOLO para un gasto: ningún
  --    retiro o transferencia es un cargo del banco, aunque lleve esa categoría.
  if new.tipo = 'gasto' then
    select * into v_destino from public.fin_cuentas c where c.hogar_id = new.hogar_id and c.id = new.cuenta_destino_id;
    if not found then
      return new;
    end if;
    if v_destino.tipo = 'gasto_financiero'
       or public.fin_categoria_es_cargo_del_banco(new.hogar_id, coalesce(new.categoria_id, v_destino.categoria_id)) then
      return new;
    end if;
  end if;

  -- 4. Un id que ya existe no se reevalúa contra sí mismo (reenvío de la cola); lo descarta ON CONFLICT o la llave.
  if exists (select 1 from public.fin_movimientos m where m.id = new.id) then
    return new;
  end if;

  -- 5. Serializar por tarjeta (el mismo candado de los gastos, de los MSI y de sus UPDATE): dos salidas simultáneas, sean gastos,
  --    retiros o transferencias, no pasan las dos: cada una espera a que la otra termine y la ve.
  perform pg_advisory_xact_lock(hashtextextended('fin_limite_tarjeta:' || v_tarjeta.id::text, 0));
  select c.limite_centavos into v_tarjeta.limite_centavos from public.fin_cuentas c where c.id = v_tarjeta.id;
  if coalesce(v_tarjeta.limite_centavos, 0) <= 0 then
    return new;
  end if;

  -- 6. Lo disponible puede ser negativo (sobregiro): entonces toda salida se bloquea. Un monto igual al disponible cabe.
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
  'Tarjeta al límite en el servidor (D35, D36 P-L5): rechaza con FN001 un gasto, un retiro o una transferencia que SALE de una tarjeta y excede lo disponible '
  '(fin_limite_tarjeta_disponible: límite − saldo − pendientes − saldo restante de los MSI). Sin cifras en el error. Solo un gasto se exime como cargo del banco '
  'o con via = importacion vinculada al PDF (20261173); la transferencia no hereda excepciones. Los destinos, anulaciones, abonos y demás tipos pasan. Ver 20261177.';
