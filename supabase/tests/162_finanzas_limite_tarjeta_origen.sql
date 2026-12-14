-- Límite de tarjeta (D35, D36) también para retiros y transferencias que SALEN de una tarjeta de crédito
-- (decisión del dueño, 11/dic/2026; migración 20261177000000_finanzas_limite_tarjeta_retiros_transferencias.sql).
-- Hoy `fin_a_validar` exige activo -> activo en una transferencia, así que con el libro tal cual un retiro desde una tarjeta ya se rechaza
-- con 22023 antes de llegar al límite (sección 1). Para ejercitar el disparador del límite (la segunda capa) las secciones 2 en adelante
-- APAGAN fin_a_validar dentro de esta transacción (se deshace con el rollback) e insertan como postgres con los libros puestos a mano.
-- Todas las cifras son INVENTADAS (centavos).
begin;

-- ------------------------------------------------------------------- ayudantes (se deshacen con el rollback)
create function pruebas.t_cuenta(p_n int, p_libro uuid, p_nombre text, p_tipo text, p_limite bigint default null)
returns uuid language plpgsql
as $$
declare
  v_id uuid := ('f8a10000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid;
begin
  insert into public.fin_cuentas (id, hogar_id, libro_id, nombre, tipo, limite_centavos)
  values (v_id, 'b0000000-0000-4000-8000-000000000001', p_libro, p_nombre, p_tipo, p_limite);
  return v_id;
end
$$;

-- Tarjeta con su deuda y, si hay, saldo inicial (apertura) como postgres.
create function pruebas.t_tarjeta(p_n int, p_libro uuid, p_limite bigint, p_saldo bigint default 0)
returns uuid language plpgsql
as $$
declare
  v_id uuid := pruebas.t_cuenta(p_n, p_libro, 'Tarjeta de prueba ' || p_n, 'tarjeta', p_limite);
begin
  insert into public.fin_deudas (id, hogar_id, libro_id, nombre, tipo, clase, cuenta_pasivo_id, abono_centavos, frecuencia, tasa_anual_pb)
  values (('f8b10000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid, 'b0000000-0000-4000-8000-000000000001',
          p_libro, 'Deuda de la tarjeta ' || p_n, 'con_costo', 'tarjeta', v_id, 1000, 'mensual', 4500);
  if p_saldo > 0 then
    perform pruebas.t_mov('apertura', v_id, pruebas.cuenta_sistema(p_libro, 'apertura'), p_saldo);
  end if;
  return v_id;
end
$$;

-- Inserta un movimiento COMO POSTGRES con los libros de las cuentas (lo que haría fin_a_validar). Con fin_a_validar apagado es el único camino
-- para una transferencia desde una tarjeta; con fin_a_validar prendido sirve igual (el disparador reescribe los libros).
create function pruebas.t_mov(
  p_tipo text, p_origen uuid, p_destino uuid, p_monto bigint,
  p_id uuid default gen_random_uuid(), p_estado text default 'confirmado', p_via text default 'manual',
  p_categoria uuid default null, p_anula uuid default null, p_motivo text default null,
  p_hogar uuid default 'b0000000-0000-4000-8000-000000000001')
returns uuid language sql
as $$
  insert into public.fin_movimientos (id, hogar_id, tipo, fecha, registrado_en, cuenta_origen_id, cuenta_destino_id, libro_origen_id,
                                      libro_destino_id, monto_centavos, categoria_id, via, motivo, anula_a, estado_inicial,
                                      realizado_por, registrado_por)
  select p_id, p_hogar, p_tipo, '2026-12-09', '2026-12-09 12:00-06', p_origen, p_destino, o.libro_id, d.libro_id, p_monto, p_categoria,
         p_via, p_motivo, p_anula, p_estado, pruebas.id_persona('ana@ejemplo.test'), pruebas.id_persona('ana@ejemplo.test')
    from public.fin_cuentas o, public.fin_cuentas d
   where o.id = p_origen and d.id = p_destino
  returning id
$$;

-- Un movimiento como el rol actual (con RLS y todos los disparadores, como lo manda la app): sin libros puestos a mano.
create function pruebas.t_app(p_tipo text, p_origen uuid, p_destino uuid, p_monto bigint)
returns uuid language sql
as $$
  insert into public.fin_movimientos (id, hogar_id, tipo, fecha, registrado_en, cuenta_origen_id, cuenta_destino_id, monto_centavos,
                                      estado_inicial, realizado_por, registrado_por)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', p_tipo, '2026-12-09', '2026-12-09 12:00-06', p_origen, p_destino,
          p_monto, 'confirmado', coalesce(public.persona_actual(), pruebas.id_persona('ana@ejemplo.test')),
          coalesce(public.persona_actual(), pruebas.id_persona('ana@ejemplo.test')))
  returning id
$$;

-- El SQLSTATE de lo que falle (o 'ok'): para afirmar que un error NO es FN001 sin depender de cuál sea.
create function pruebas.t_estado(p_sql text) returns text language plpgsql
as $$
declare v_estado text;
begin
  begin
    execute p_sql;
  exception when others then
    get stacked diagnostics v_estado = returned_sqlstate;
    return v_estado;
  end;
  return 'ok';
end
$$;

-- «mensaje|hint» del error de lo que falle (vacío si no falla).
create function pruebas.t_err(p_sql text) returns text language plpgsql
as $$
declare v_m text; v_h text;
begin
  begin
    execute p_sql;
  exception when others then
    get stacked diagnostics v_m = message_text, v_h = pg_exception_hint;
    return v_m || '|' || coalesce(v_h, '');
  end;
  return '';
end
$$;

create function pruebas.t_n(p_cuenta uuid) returns integer language sql security definer set search_path = ''
as $$ select count(*)::int from public.fin_movimientos m where m.cuenta_origen_id = p_cuenta or m.cuenta_destino_id = p_cuenta $$;

grant execute on all functions in schema pruebas to anon, authenticated, service_role;

select pruebas.como_postgres();
-- Cuentas del escenario: banco y efectivo de Ana (libro personal), banco del libro compartido, y dos cuentas de otro hogar (Elena).
select pruebas.t_cuenta(1, pruebas.libro_personal('ana@ejemplo.test'), 'Banco 162 de Ana', 'banco');
select pruebas.t_cuenta(2, pruebas.libro_personal('ana@ejemplo.test'), 'Efectivo 162 de Ana', 'efectivo');
select pruebas.t_cuenta(3, 'f1000000-0000-4000-8000-000000000001', 'Banco 162 compartido', 'banco');
-- Una categoría de comisión (para el intento de colarse como «cargo del banco»).
insert into public.fin_categorias (id, hogar_id, padre_id, nivel, nombre, naturaleza, prioridad) values
  ('f8e10000-0000-4000-8000-000000000001', 'b0000000-0000-4000-8000-000000000001', null, 1, 'Comisión de prueba', 'variable', 'necesario');

-- ================================================================= 0. Estructura (nada cambió)
select pruebas.ok(
  (select string_agg(t.tgname, ',' order by t.tgname) from pg_trigger t
    where t.tgrelid = 'public.fin_movimientos'::regclass and not t.tgisinternal and (t.tgtype & 2) = 2 and (t.tgtype & 4) = 4)
  like 'fin_a_validar,fin_b_representado,fin_c_motivo,fin_d_limite_tarjeta',
  '0: el disparador sigue siendo el mismo, BEFORE INSERT y después de los permisos del libro');
select pruebas.ok(
  (select p.prosecdef from pg_proc p where p.oid = 'public.fin_limite_tarjeta_validar()'::regprocedure)
  and not has_function_privilege('authenticated', 'public.fin_limite_tarjeta_validar()', 'EXECUTE')
  and not has_function_privilege('anon', 'public.fin_limite_tarjeta_validar()', 'EXECUTE')
  and not has_function_privilege('service_role', 'public.fin_limite_tarjeta_validar()', 'EXECUTE'),
  '0: la función sigue siendo SECURITY DEFINER y ninguna API la ejecuta');
select pruebas.ok(
  pg_get_functiondef('public.fin_limite_tarjeta_validar()'::regprocedure) like '%''gasto'', ''transferencia''%',
  '0: la función revisa gasto y transferencia');

-- ================================================================= 1. Con el libro tal cual: la transferencia desde tarjeta ya no pasa
select pruebas.t_tarjeta(10, pruebas.libro_personal('ana@ejemplo.test'), 1000000, 300000);   -- disponible $7,000.00
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.t_estado($$select pruebas.t_app('transferencia', 'f8a10000-0000-4000-8000-000000000010', 'f8a10000-0000-4000-8000-000000000002', 100000)$$), '22023', '1: con fin_a_validar prendido, un retiro desde la tarjeta que SÍ cabe se rechaza por la regla de clases (22023), no se registra');
select pruebas.igual(pruebas.t_estado($$select pruebas.t_app('transferencia', 'f8a10000-0000-4000-8000-000000000010', 'f8a10000-0000-4000-8000-000000000002', 900000)$$),
  '22023', '1: … y uno que NO cabe también da 22023 (la regla de clases va antes que el límite)');
select pruebas.igual(pruebas.t_n('f8a10000-0000-4000-8000-000000000002'), 0, '1: ninguno dejó fila');
-- Tarjeta ajena: Alex (pareja, sin acceso al libro personal de Ana) y Elena (otro hogar) no ven un FN001 (sin oráculo de la tarjeta de otro).
select pruebas.como('alex@ejemplo.test');
select pruebas.ok(pruebas.t_estado($$select pruebas.t_app('transferencia', 'f8a10000-0000-4000-8000-000000000010', 'f8a10000-0000-4000-8000-000000000003', 900000)$$) <> 'FN001',
  '1: un miembro sin acceso al libro de la tarjeta no recibe FN001 con un retiro que no cabe (sin oráculo)');
select pruebas.ok(pruebas.t_estado($$select pruebas.t_app('gasto', 'f8a10000-0000-4000-8000-000000000010', 'c2000000-0000-4000-8000-000000000001', 900000)$$) <> 'FN001',
  '1: … ni con un gasto (mismo comportamiento que antes)');
select pruebas.como('elena@ejemplo.test');
select pruebas.ok(pruebas.t_estado($$select pruebas.t_app('transferencia', 'f8a10000-0000-4000-8000-000000000010', 'f8a10000-0000-4000-8000-000000000003', 900000)$$) <> 'FN001',
  '1: la dueña de otro hogar no recibe FN001 con la tarjeta de Ana');
select pruebas.como_postgres();
select pruebas.igual(pruebas.t_n('f8a10000-0000-4000-8000-000000000010'), 1, '1: la tarjeta sigue con solo su apertura');

-- ================================================================= 2. Con fin_a_validar apagado: el límite revisa el ORIGEN
alter table public.fin_movimientos disable trigger fin_a_validar;
select pruebas.como_postgres();

-- T10: límite $10,000.00, saldo $3,000.00 -> disponible $7,000.00 (700,000).
select pruebas.falla($$select pruebas.t_mov('transferencia', 'f8a10000-0000-4000-8000-000000000010', 'f8a10000-0000-4000-8000-000000000002', 700001)$$,
  '2: un retiro un centavo por encima de lo disponible se rechaza', 'FN001');
select pruebas.igual(pruebas.t_n('f8a10000-0000-4000-8000-000000000002'), 0, '2: … y no deja fila');
select pruebas.falla($$select pruebas.t_mov('transferencia', 'f8a10000-0000-4000-8000-000000000010', 'f8a10000-0000-4000-8000-000000000003', 900000)$$,
  '2: una transferencia a otro libro que no cabe también se rechaza', 'FN001');
select pruebas.ok(pruebas.t_mov('transferencia', 'f8a10000-0000-4000-8000-000000000010', 'f8a10000-0000-4000-8000-000000000002', 700000) is not null,
  '2: un retiro IGUAL a lo disponible pasa');
select pruebas.falla($$select pruebas.t_mov('transferencia', 'f8a10000-0000-4000-8000-000000000010', 'f8a10000-0000-4000-8000-000000000002', 1)$$,
  '2: con el disponible en cero, un centavo se rechaza', 'FN001');
-- Mismo mensaje fijo y mismo hint de siempre, sin cifras.
select pruebas.igual(pruebas.t_err($$select pruebas.t_mov('transferencia', 'f8a10000-0000-4000-8000-000000000010', 'f8a10000-0000-4000-8000-000000000002', 5)$$),
  'limite_tarjeta_excedido|Esta compra supera lo disponible de la tarjeta. Registra un abono primero.',
  '2: el mensaje y el hint son los de siempre y no llevan cifras');

-- ================================================================= 3. Origen contra destino
-- Una transferencia cuyo DESTINO es una tarjeta no se revisa (aquí a una tarjeta sin disponible y con un monto enorme); solo cuenta el origen.
select pruebas.t_tarjeta(20, pruebas.libro_personal('ana@ejemplo.test'), 100000, 100000);   -- sin disponible
select pruebas.ok(pruebas.t_mov('transferencia', 'f8a10000-0000-4000-8000-000000000001', 'f8a10000-0000-4000-8000-000000000020', 5000000) is not null,
  '3: con la tarjeta de DESTINO sin disponible, la transferencia hacia ella pasa (no gasta su límite)');
-- De una tarjeta a otra: solo revisa la de origen.
select pruebas.t_tarjeta(21, pruebas.libro_personal('ana@ejemplo.test'), 100000, 20000);    -- disponible $800.00
select pruebas.t_tarjeta(22, pruebas.libro_personal('ana@ejemplo.test'), 100000, 100000);   -- sin disponible
select pruebas.falla($$select pruebas.t_mov('transferencia', 'f8a10000-0000-4000-8000-000000000021', 'f8a10000-0000-4000-8000-000000000022', 80001)$$,
  '3: de la tarjeta 21 a la 22: se revisa la 21 (origen) y $800.01 no cabe', 'FN001');
select pruebas.ok(pruebas.t_mov('transferencia', 'f8a10000-0000-4000-8000-000000000021', 'f8a10000-0000-4000-8000-000000000022', 80000) is not null,
  '3: … y $800.00 pasa aunque la tarjeta de destino no tenga disponible');
select pruebas.falla($$select pruebas.t_mov('transferencia', 'f8a10000-0000-4000-8000-000000000022', 'f8a10000-0000-4000-8000-000000000021', 80001)$$,
  '3: al revés, de la 22 a la 21: la 22 recibió $800.00 (su saldo bajó) y se revisa ELLA como origen: $800.01 no cabe', 'FN001');
select pruebas.ok(pruebas.t_mov('transferencia', 'f8a10000-0000-4000-8000-000000000022', 'f8a10000-0000-4000-8000-000000000021', 80000) is not null,
  '3: … y $800.00 sí (lo que recibió como destino le liberó ese disponible)');

-- ================================================================= 4. Las excepciones de la compra NO se heredan
select pruebas.t_tarjeta(30, pruebas.libro_personal('ana@ejemplo.test'), 100000, 100000);   -- sin disponible
select pruebas.t_cuenta(31, null, 'Gasto financiero de prueba', 'gasto_financiero');
select pruebas.falla($$select pruebas.t_mov('transferencia', 'f8a10000-0000-4000-8000-000000000030', 'f8a10000-0000-4000-8000-000000000002', 1,
                                            p_categoria => 'f8e10000-0000-4000-8000-000000000001')$$,
  '4: una transferencia con categoría «Comisión» NO se salta el límite', 'FN001');
select pruebas.falla($$select pruebas.t_mov('transferencia', 'f8a10000-0000-4000-8000-000000000030', 'f8a10000-0000-4000-8000-000000000031', 1)$$,
  '4: una transferencia cuyo destino es una cuenta de gasto financiero NO se salta el límite', 'FN001');
select pruebas.falla($$select pruebas.t_mov('transferencia', 'f8a10000-0000-4000-8000-000000000030', 'f8a10000-0000-4000-8000-000000000002', 1,
                                            p_via => 'importacion')$$,
  '4: una transferencia con via = importacion NO se salta el límite', 'FN001');
-- Un gasto sí sigue con sus excepciones (sin cambio): el cargo del banco pasa y la compra común no.
select pruebas.ok(pruebas.t_mov('gasto', 'f8a10000-0000-4000-8000-000000000030', 'f8a10000-0000-4000-8000-000000000031', 1) is not null,
  '4: el cargo del banco (gasto a gasto financiero) sigue pasando sin disponible');
select pruebas.falla($$select pruebas.t_mov('gasto', 'f8a10000-0000-4000-8000-000000000030', 'c2000000-0000-4000-8000-000000000001', 1)$$,
  '4: la compra común sigue rechazada sin disponible', 'FN001');
-- El tipo no se disfraza: otros tipos con origen en tarjeta siguen sin revisarse (apertura, reembolso, ajuste, pago, reclasificación).
select pruebas.ok(pruebas.t_mov('ajuste', 'f8a10000-0000-4000-8000-000000000030', pruebas.cuenta_sistema(pruebas.libro_personal('ana@ejemplo.test'), 'ajustes'), 1,
                                p_motivo => 'diferencia de prueba') is not null,
  '4: un ajuste (diferencia de conciliación) que sale de la tarjeta no se revisa (como en D35)');

-- ================================================================= 5. Anulaciones y contraasientos
select pruebas.t_tarjeta(40, pruebas.libro_personal('ana@ejemplo.test'), 500000, 100000);   -- disponible $4,000.00
select pruebas.ok(pruebas.t_mov('transferencia', 'f8a10000-0000-4000-8000-000000000040', 'f8a10000-0000-4000-8000-000000000002', 400000,
                                p_id => 'f8f10000-0000-4000-8000-000000000040') is not null,
  '5: un retiro por todo lo disponible pasa');
select pruebas.falla($$select pruebas.t_mov('transferencia', 'f8a10000-0000-4000-8000-000000000040', 'f8a10000-0000-4000-8000-000000000002', 1)$$,
  '5: … y ya no cabe nada', 'FN001');
-- Un tipo transferencia con anula_a no puede disfrazarse de contraasiento: lo rechaza la llave de la tabla.
select pruebas.falla($$select pruebas.t_mov('transferencia', 'f8a10000-0000-4000-8000-000000000040', 'f8a10000-0000-4000-8000-000000000002', 1,
                                            p_anula => 'f8f10000-0000-4000-8000-000000000040')$$,
  '5: una «transferencia» con anula_a (para saltarse el límite) la rechaza la llave de la tabla', '23514');
-- El contraasiento de una transferencia desde la tarjeta (origen invertido, hacia la tarjeta) pasa; lo disponible vuelve.
select pruebas.ok(pruebas.t_mov('anulacion', 'f8a10000-0000-4000-8000-000000000002', 'f8a10000-0000-4000-8000-000000000040', 400000,
                                p_anula => 'f8f10000-0000-4000-8000-000000000040', p_motivo => 'se anula la prueba') is not null,
  '5: el contraasiento del retiro pasa');
select pruebas.ok(pruebas.t_mov('transferencia', 'f8a10000-0000-4000-8000-000000000040', 'f8a10000-0000-4000-8000-000000000002', 400000) is not null,
  '5: tras anular, lo disponible se recuperó y el retiro de $4,000.00 vuelve a caber');
-- Anular un ABONO que dejó la tarjeta sobregirada no se bloquea (sale de la tarjeta, pero es anulación): D35.
select pruebas.t_tarjeta(41, pruebas.libro_personal('ana@ejemplo.test'), 500000, 400000);
select pruebas.ok(pruebas.t_mov('pago_deuda', 'f8a10000-0000-4000-8000-000000000001', 'f8a10000-0000-4000-8000-000000000041', 300000,
                                p_id => 'f8f10000-0000-4000-8000-000000000041') is not null,
  '5: un abono de $3,000.00 baja el saldo de $4,000.00 a $1,000.00');
select pruebas.ok(pruebas.t_mov('gasto', 'f8a10000-0000-4000-8000-000000000041', 'c2000000-0000-4000-8000-000000000001', 400000) is not null,
  '5: lo liberado se gasta ($4,000.00)');
select pruebas.ok(pruebas.t_mov('anulacion', 'f8a10000-0000-4000-8000-000000000041', 'f8a10000-0000-4000-8000-000000000001', 300000,
                                p_anula => 'f8f10000-0000-4000-8000-000000000041', p_motivo => 'abono mal capturado') is not null,
  '5: anular el abono (contraasiento que SALE de la tarjeta) deja la tarjeta sobregirada y no se bloquea');
select pruebas.falla($$select pruebas.t_mov('transferencia', 'f8a10000-0000-4000-8000-000000000041', 'f8a10000-0000-4000-8000-000000000002', 1)$$,
  '5: pero con el sobregiro ni un centavo de retiro cabe', 'FN001');

-- ================================================================= 6. Abonos que liberan límite y pendientes
select pruebas.t_tarjeta(50, pruebas.libro_personal('ana@ejemplo.test'), 500000, 600000);   -- sobregirada por $1,000.00
select pruebas.falla($$select pruebas.t_mov('transferencia', 'f8a10000-0000-4000-8000-000000000050', 'f8a10000-0000-4000-8000-000000000002', 1)$$,
  '6: con la tarjeta sobregirada, un centavo de retiro se rechaza', 'FN001');
select pruebas.ok(pruebas.t_mov('pago_deuda', 'f8a10000-0000-4000-8000-000000000001', 'f8a10000-0000-4000-8000-000000000050', 100000, p_estado => 'pendiente') is not null,
  '6: llega un abono PENDIENTE de $1,000.00');
select pruebas.falla($$select pruebas.t_mov('transferencia', 'f8a10000-0000-4000-8000-000000000050', 'f8a10000-0000-4000-8000-000000000002', 1)$$,
  '6: un abono pendiente no libera nada', 'FN001');
select pruebas.ok(pruebas.t_mov('pago_deuda', 'f8a10000-0000-4000-8000-000000000001', 'f8a10000-0000-4000-8000-000000000050', 150000) is not null,
  '6: un abono CONFIRMADO de $1,500.00 deja $500.00 disponibles');
select pruebas.falla($$select pruebas.t_mov('transferencia', 'f8a10000-0000-4000-8000-000000000050', 'f8a10000-0000-4000-8000-000000000002', 50001)$$,
  '6: $500.01 de retiro no cabe', 'FN001');
-- Un retiro PENDIENTE también ocupa lo disponible (como una compra pendiente).
select pruebas.ok(pruebas.t_mov('transferencia', 'f8a10000-0000-4000-8000-000000000050', 'f8a10000-0000-4000-8000-000000000002', 30000, p_estado => 'pendiente') is not null,
  '6: un retiro pendiente de $300.00 cabe');
select pruebas.falla($$select pruebas.t_mov('gasto', 'f8a10000-0000-4000-8000-000000000050', 'c2000000-0000-4000-8000-000000000001', 20001)$$,
  '6: y ocupa: una compra de $200.01 ya no cabe (quedan $200.00)', 'FN001');
select pruebas.ok(pruebas.t_mov('gasto', 'f8a10000-0000-4000-8000-000000000050', 'c2000000-0000-4000-8000-000000000001', 20000) is not null,
  '6: … y una de $200.00 sí');
select pruebas.falla($$select pruebas.t_mov('transferencia', 'f8a10000-0000-4000-8000-000000000050', 'f8a10000-0000-4000-8000-000000000002', 1)$$,
  '6: gastos y retiros comparten el mismo disponible: ya no queda nada', 'FN001');

-- ================================================================= 7. Sin límite, id repetido y lotes
select pruebas.t_tarjeta(60, pruebas.libro_personal('ana@ejemplo.test'), null, 900000);
select pruebas.ok(pruebas.t_mov('transferencia', 'f8a10000-0000-4000-8000-000000000060', 'f8a10000-0000-4000-8000-000000000002', 99999999) is not null,
  '7: una tarjeta sin límite capturado no bloquea retiros (D35)');
-- Reenvío de la cola con el mismo id: no se reevalúa contra sí mismo.
select pruebas.t_tarjeta(61, pruebas.libro_personal('ana@ejemplo.test'), 500000);
select pruebas.ok(pruebas.t_mov('transferencia', 'f8a10000-0000-4000-8000-000000000061', 'f8a10000-0000-4000-8000-000000000002', 500000,
                                p_id => 'f8f10000-0000-4000-8000-000000000061') is not null,
  '7: un retiro por todo el límite pasa');
select pruebas.igual(pruebas.afecta($$insert into public.fin_movimientos (id, hogar_id, tipo, fecha, registrado_en, cuenta_origen_id, cuenta_destino_id,
    libro_origen_id, libro_destino_id, monto_centavos, realizado_por, registrado_por)
  select 'f8f10000-0000-4000-8000-000000000061', 'b0000000-0000-4000-8000-000000000001', 'transferencia', '2026-12-09', '2026-12-09 12:00-06',
         'f8a10000-0000-4000-8000-000000000061', 'f8a10000-0000-4000-8000-000000000002', o.libro_id, d.libro_id, 500000,
         pruebas.id_persona('ana@ejemplo.test'), pruebas.id_persona('ana@ejemplo.test')
    from public.fin_cuentas o, public.fin_cuentas d where o.id = 'f8a10000-0000-4000-8000-000000000061' and d.id = 'f8a10000-0000-4000-8000-000000000002'
  on conflict (id) do nothing$$), 0,
  '7: el reenvío idéntico (misma id) con ON CONFLICT no se rechaza por el límite ni se duplica');
-- Un lote en UNA sentencia: cada fila ve las anteriores.
select pruebas.t_tarjeta(62, pruebas.libro_personal('ana@ejemplo.test'), 1000000);
select pruebas.falla($$insert into public.fin_movimientos (id, hogar_id, tipo, fecha, registrado_en, cuenta_origen_id, cuenta_destino_id,
    libro_origen_id, libro_destino_id, monto_centavos, realizado_por, registrado_por)
  select gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', t.tipo, '2026-12-09', '2026-12-09 12:00-06',
         'f8a10000-0000-4000-8000-000000000062', t.destino, o.libro_id, d.libro_id, 600000,
         pruebas.id_persona('ana@ejemplo.test'), pruebas.id_persona('ana@ejemplo.test')
    from (values (1, 'transferencia', 'f8a10000-0000-4000-8000-000000000002'::uuid), (2, 'gasto', 'c2000000-0000-4000-8000-000000000001'::uuid)) t(n, tipo, destino)
    join public.fin_cuentas o on o.id = 'f8a10000-0000-4000-8000-000000000062'
    join public.fin_cuentas d on d.id = t.destino order by t.n$$,
  '7: un retiro y una compra de $6,000.00 cada uno en la misma sentencia: el segundo ya no cabe y deshace todo', 'FN001');
select pruebas.igual(pruebas.t_n('f8a10000-0000-4000-8000-000000000062'), 0, '7: … y no quedó ninguna de las dos');

-- ================================================================= 8. MSI y el resto de la fórmula siguen contando
select pruebas.t_tarjeta(70, pruebas.libro_personal('ana@ejemplo.test'), 1000000, 200000);
select pruebas.t_cuenta(71, pruebas.libro_personal('ana@ejemplo.test'), 'MSI de prueba', 'prestamo');
insert into public.fin_deudas (id, hogar_id, libro_id, nombre, tipo, clase, cuenta_pasivo_id, abono_centavos, frecuencia, tasa_anual_pb)
values ('f8c10000-0000-4000-8000-000000000071', 'b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'), 'MSI 71', 'msi', 'msi',
        'f8a10000-0000-4000-8000-000000000071', 50000, 'mensual', 0);
insert into public.fin_msi (id, hogar_id, libro_id, deuda_id, tarjeta_deuda_id, cuenta_pasivo_id, fecha_compra, monto_total_centavos, mensualidades, activo, via)
values ('f8d10000-0000-4000-8000-000000000071', 'b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
        'f8c10000-0000-4000-8000-000000000071', 'f8b10000-0000-4000-8000-000000000070', 'f8a10000-0000-4000-8000-000000000071',
        '2026-10-05', 300000, 12, true, 'importacion');
select pruebas.t_mov('apertura', 'f8a10000-0000-4000-8000-000000000071', pruebas.cuenta_sistema(pruebas.libro_personal('ana@ejemplo.test'), 'apertura'), 300000);
-- Disponible = 1,000,000 − 200,000 − 300,000 (MSI) = 500,000.
select pruebas.falla($$select pruebas.t_mov('transferencia', 'f8a10000-0000-4000-8000-000000000070', 'f8a10000-0000-4000-8000-000000000002', 500001)$$,
  '8: el saldo restante del MSI también resta para un retiro ($5,000.01 no cabe)', 'FN001');
select pruebas.ok(pruebas.t_mov('transferencia', 'f8a10000-0000-4000-8000-000000000070', 'f8a10000-0000-4000-8000-000000000002', 500000) is not null,
  '8: … y $5,000.00 sí');

alter table public.fin_movimientos enable trigger fin_a_validar;
select pruebas.igual((select tgenabled::text from pg_trigger where tgrelid = 'public.fin_movimientos'::regclass and tgname = 'fin_a_validar'), 'O',
  '9: fin_a_validar quedó prendido otra vez');

rollback;
