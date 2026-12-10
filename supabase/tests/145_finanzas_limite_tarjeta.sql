-- Tarjeta al límite en el servidor (D35, D36 P-L5; docs/specs/fase-8-finanzas-limite-y-totales.md, 2.5) y «límite disponible»
-- del estado de cuenta (P-L7, 2.8). Migración 20261159000000_finanzas_limite_tarjeta.sql.
-- Todas las cifras son INVENTADAS (centavos); ninguna sale de un estado de cuenta real.
begin;

-- ------------------------------------------------------------------- ayudantes (se deshacen con el rollback)
-- Un movimiento como el rol actual (con RLS y triggers). Como postgres no hay sesión: se pone a Ana como quien lo registra.
create function pruebas.mov(
  p_tipo text, p_origen uuid, p_destino uuid, p_monto bigint,
  p_id uuid default gen_random_uuid(), p_estado text default 'confirmado', p_via text default 'manual',
  p_categoria uuid default null, p_fecha date default '2026-12-09',
  p_registrado_en timestamptz default '2026-12-09 12:00-06',
  p_motivo text default null, p_anula uuid default null,
  p_hogar uuid default 'b0000000-0000-4000-8000-000000000001')
returns uuid
language sql
as $$
  insert into public.fin_movimientos (id, hogar_id, tipo, fecha, registrado_en, cuenta_origen_id, cuenta_destino_id,
                                      monto_centavos, categoria_id, via, motivo, anula_a, estado_inicial,
                                      realizado_por, registrado_por)
  values (p_id, p_hogar, p_tipo, p_fecha, p_registrado_en, p_origen, p_destino, p_monto, p_categoria, p_via, p_motivo,
          p_anula, p_estado,
          coalesce(public.persona_actual(), pruebas.id_persona('ana@ejemplo.test')),
          coalesce(public.persona_actual(), pruebas.id_persona('ana@ejemplo.test')))
  returning id
$$;

-- Una cuenta de un libro (como postgres).
create function pruebas.f_cuenta(p_n int, p_libro uuid, p_nombre text, p_tipo text, p_limite bigint default null)
returns uuid
language plpgsql
as $$
declare
  v_id uuid := ('f8a00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid;
begin
  insert into public.fin_cuentas (id, hogar_id, libro_id, nombre, tipo, limite_centavos)
  values (v_id, 'b0000000-0000-4000-8000-000000000001', p_libro, p_nombre, p_tipo, p_limite);
  return v_id;
end
$$;

-- Una tarjeta con su deuda (clase tarjeta) y, si hay, su saldo inicial (apertura). Como postgres.
create function pruebas.f_tarjeta(p_n int, p_libro uuid, p_limite bigint, p_saldo bigint default 0)
returns uuid
language plpgsql
as $$
declare
  v_id uuid := pruebas.f_cuenta(p_n, p_libro, 'Tarjeta de prueba ' || p_n, 'tarjeta', p_limite);
begin
  insert into public.fin_deudas (id, hogar_id, libro_id, nombre, tipo, clase, cuenta_pasivo_id, abono_centavos,
                                 frecuencia, tasa_anual_pb)
  values (('f8b00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid, 'b0000000-0000-4000-8000-000000000001',
          p_libro, 'Deuda de la tarjeta ' || p_n, 'con_costo', 'tarjeta', v_id, 1000, 'mensual', 4500);
  if p_saldo > 0 then
    perform pruebas.mov('apertura', v_id, pruebas.cuenta_sistema(p_libro, 'apertura'), p_saldo);
  end if;
  return v_id;
end
$$;

-- Un MSI ligado (o no) a una tarjeta: su cuenta pasivo con el SALDO RESTANTE inicial (p_saldo) aunque el total sea otro.
-- Devuelve la cuenta pasivo del MSI. Como postgres.
create function pruebas.f_msi(p_n int, p_tarjeta uuid, p_saldo bigint, p_total bigint default null,
                              p_activo boolean default true, p_ligado boolean default true)
returns uuid
language plpgsql
as $$
declare
  v_libro  uuid := (select c.libro_id from public.fin_cuentas c where c.id = p_tarjeta);
  v_cuenta uuid := pruebas.f_cuenta(p_n, v_libro, 'MSI de prueba ' || p_n, 'prestamo');
  v_deuda  uuid := ('f8c00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid;
begin
  insert into public.fin_deudas (id, hogar_id, libro_id, nombre, tipo, clase, cuenta_pasivo_id, abono_centavos,
                                 frecuencia, tasa_anual_pb)
  values (v_deuda, 'b0000000-0000-4000-8000-000000000001', v_libro, 'MSI ' || p_n, 'msi', 'msi', v_cuenta, 50000,
          'mensual', 0);
  -- Estos MSI son «en curso» (historia: el saldo restante es lo que falta, y el total puede ser otro): se registran con via
  -- 'importacion' para que la revisión de la CREACIÓN de un MSI nuevo (migración 20261163, prueba 149) no cambie lo que estas
  -- pruebas miden, que es el disparador de las compras. Es el único cambio de este archivo por esa migración.
  insert into public.fin_msi (id, hogar_id, libro_id, deuda_id, tarjeta_deuda_id, cuenta_pasivo_id, fecha_compra,
                              monto_total_centavos, mensualidades, activo, via)
  values (('f8d00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid, 'b0000000-0000-4000-8000-000000000001',
          v_libro, v_deuda,
          case when p_ligado then (select d.id from public.fin_deudas d where d.cuenta_pasivo_id = p_tarjeta) end,
          v_cuenta, '2026-10-05', coalesce(p_total, p_saldo), 12, p_activo, 'importacion');
  if p_saldo > 0 then
    perform pruebas.mov('apertura', v_cuenta, pruebas.cuenta_sistema(v_libro, 'apertura'), p_saldo);
  end if;
  return v_cuenta;
end
$$;

-- Cuántos movimientos tiene la cuenta como origen o destino (como postgres, para no depender de la RLS).
create function pruebas.n_movs(p_cuenta uuid) returns integer
language sql security definer set search_path = ''
as $$ select count(*)::int from public.fin_movimientos m where m.cuenta_origen_id = p_cuenta or m.cuenta_destino_id = p_cuenta $$;

-- (Las funciones nuevas no se ejecutan desde PUBLIC: se les da EXECUTE a los roles que prueban.)
grant execute on function pruebas.mov(text, uuid, uuid, bigint, uuid, text, text, uuid, date, timestamptz, text, uuid, uuid)
  to anon, authenticated, service_role;
grant execute on function pruebas.n_movs(uuid) to anon, authenticated, service_role;

select pruebas.como_postgres();
-- Cuentas y categorías del escenario.
select pruebas.f_cuenta(1, pruebas.libro_personal('ana@ejemplo.test'), 'Banco de prueba', 'banco');
select pruebas.f_cuenta(2, 'f1000000-0000-4000-8000-000000000001', 'Banco compartido de prueba', 'banco');

-- Categorías: cargos del banco con acentos, mayúsculas y por ancestra; y una que no lo es.
insert into public.fin_categorias (id, hogar_id, padre_id, nivel, nombre, naturaleza, prioridad) values
  ('f8e00000-0000-4000-8000-000000000001', 'b0000000-0000-4000-8000-000000000001', null, 1, 'Banco de ejemplo', 'variable', 'necesario'),
  ('f8e00000-0000-4000-8000-000000000002', 'b0000000-0000-4000-8000-000000000001', 'f8e00000-0000-4000-8000-000000000001', 2, 'Comisión por manejo', 'variable', 'necesario'),
  ('f8e00000-0000-4000-8000-000000000003', 'b0000000-0000-4000-8000-000000000001', null, 1, 'Cargos  Financieros', 'variable', 'necesario'),
  ('f8e00000-0000-4000-8000-000000000004', 'b0000000-0000-4000-8000-000000000001', 'f8e00000-0000-4000-8000-000000000003', 2, 'Mantenimiento', 'variable', 'necesario'),
  ('f8e00000-0000-4000-8000-000000000005', 'b0000000-0000-4000-8000-000000000001', null, 1, 'COMISIÓN EXTRA', 'variable', 'necesario'),
  ('f8e00000-0000-4000-8000-000000000006', 'b0000000-0000-4000-8000-000000000001', null, 1, 'Intereses ordinarios', 'variable', 'necesario'),
  ('f8e00000-0000-4000-8000-000000000007', 'b0000000-0000-4000-8000-000000000001', null, 1, 'Anualidad', 'variable', 'necesario'),
  ('f8e00000-0000-4000-8000-000000000008', 'b0000000-0000-4000-8000-000000000001', null, 1, 'Mascotas de ejemplo', 'variable', 'necesario');
-- Una cuenta de gasto del hogar cuya categoría es «Anualidad» (sin categoría en el movimiento).
insert into public.fin_cuentas (id, hogar_id, libro_id, nombre, tipo, categoria_id) values
  ('f8a00000-0000-4000-8000-000000000090', 'b0000000-0000-4000-8000-000000000001', null, 'Cuota anual de prueba', 'de_gasto', 'f8e00000-0000-4000-8000-000000000007');

-- Una cuenta de gasto financiero SIN categoría: solo por ser de gasto financiero, su cargo es del banco (IVA, por ejemplo).
insert into public.fin_cuentas (id, hogar_id, libro_id, nombre, tipo) values
  ('f8a00000-0000-4000-8000-000000000095', 'b0000000-0000-4000-8000-000000000001', null, 'Gasto financiero de prueba', 'gasto_financiero');

-- Nombres cortos para lo que se usa seguido (cuentas del seed y del escenario).
-- Alimentación (gasto del hogar): c2000…0001; Intereses y comisiones (gasto financiero): c2000…0012.
select pruebas.ok(
  (select tipo from public.fin_cuentas where id = 'c2000000-0000-4000-8000-000000000001') = 'de_gasto'
  and (select tipo from public.fin_cuentas where id = 'c2000000-0000-4000-8000-000000000012') = 'gasto_financiero',
  '0: el seed trae Alimentación (gasto) e Intereses y comisiones (gasto financiero)');

-- ================================================================= 1. Estructura del disparador
select pruebas.ok(
  exists (select 1 from pg_trigger t where t.tgrelid = 'public.fin_movimientos'::regclass and t.tgname = 'fin_d_limite_tarjeta'
          and (t.tgtype & 2) = 2 and (t.tgtype & 4) = 4 and (t.tgtype & 1) = 1 and not (t.tgtype & 8 = 8)),
  '1: fin_d_limite_tarjeta es un disparador BEFORE INSERT por fila sobre fin_movimientos');
select pruebas.ok(
  (select string_agg(t.tgname, ',' order by t.tgname) from pg_trigger t
    where t.tgrelid = 'public.fin_movimientos'::regclass and not t.tgisinternal and (t.tgtype & 2) = 2 and (t.tgtype & 4) = 4)
  like 'fin_a_validar,fin_b_representado,fin_c_motivo,fin_d_limite_tarjeta',
  '1: corre después del permiso y las reglas del libro (fin_a_, fin_b_, fin_c_) y antes de lo demás: el límite va al final');
select pruebas.ok(
  (select p.prosecdef from pg_proc p where p.oid = 'public.fin_limite_tarjeta_validar()'::regprocedure)
  and (select p.proconfig::text from pg_proc p where p.oid = 'public.fin_limite_tarjeta_validar()'::regprocedure) like '%search_path=%',
  '1: la función es SECURITY DEFINER con search_path fijo');
select pruebas.ok(
  not has_function_privilege('authenticated', 'public.fin_limite_tarjeta_validar()', 'EXECUTE')
  and not has_function_privilege('anon', 'public.fin_limite_tarjeta_validar()', 'EXECUTE')
  and not has_function_privilege('service_role', 'public.fin_limite_tarjeta_validar()', 'EXECUTE')
  and not has_function_privilege('authenticated', 'public.fin_categoria_es_cargo_del_banco(uuid, uuid)', 'EXECUTE')
  and not has_function_privilege('anon', 'public.fin_categoria_es_cargo_del_banco(uuid, uuid)', 'EXECUTE'),
  '1: ni la función del disparador ni su ayudante son llamables desde la API');

-- ================================================================= 2. Exacto, un centavo, abono y MSI por saldo restante
-- T1: límite $10,000.00; saldo $3,000.00; MSI con $2,000.00 por pagar (compró $12,000.00 a 12 meses: cuenta lo que FALTA, no el total).
-- Disponible = 1,000,000 − 300,000 − 200,000 = 500,000.
select pruebas.f_tarjeta(11, pruebas.libro_personal('ana@ejemplo.test'), 1000000, 300000);
select pruebas.f_msi(12, 'f8a00000-0000-4000-8000-000000000011', 200000, 1200000);
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000011', 'c2000000-0000-4000-8000-000000000001', 500001)$$,
  '2: una compra un centavo por encima de lo disponible se rechaza', 'FN001');
select pruebas.igual(pruebas.n_movs('f8a00000-0000-4000-8000-000000000011'), 1,
  '2: … y no deja ninguna fila (solo la apertura)');
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000011', 'c2000000-0000-4000-8000-000000000001', 500000) is not null,
  '2: una compra IGUAL a lo disponible pasa (el saldo del MSI es lo que falta, no el total)');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000011', 'c2000000-0000-4000-8000-000000000001', 1)$$,
  '2: con el disponible en cero, hasta un centavo se rechaza', 'FN001');
-- Un abono lo habilita.
select pruebas.ok(pruebas.mov('pago_deuda', 'f8a00000-0000-4000-8000-000000000001', 'f8a00000-0000-4000-8000-000000000011', 50000) is not null,
  '2: el abono a la tarjeta siempre pasa (aun sin disponible)');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000011', 'c2000000-0000-4000-8000-000000000001', 50001)$$,
  '2: tras un abono de $500.00, $500.01 no cabe', 'FN001');
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000011', 'c2000000-0000-4000-8000-000000000001', 50000) is not null,
  '2: … y $500.00 sí (el abono subió lo disponible)');
-- Cada mensualidad pagada baja el saldo restante del MSI y libera lo mismo.
select pruebas.ok(pruebas.mov('pago_deuda', 'f8a00000-0000-4000-8000-000000000001', 'f8a00000-0000-4000-8000-000000000012', 100000) is not null,
  '2: pagar $1,000.00 de las mensualidades del MSI pasa');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000011', 'c2000000-0000-4000-8000-000000000001', 100001)$$,
  '2: lo pagado del MSI libera $1,000.00: $1,000.01 no cabe', 'FN001');
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000011', 'c2000000-0000-4000-8000-000000000001', 100000) is not null,
  '2: … y $1,000.00 sí');

-- T2, T3, T4: el MSI solo resta si está activo y ligado a la tarjeta.
select pruebas.como_postgres();
select pruebas.f_tarjeta(21, pruebas.libro_personal('ana@ejemplo.test'), 1000000);
select pruebas.f_msi(22, 'f8a00000-0000-4000-8000-000000000021', 600000);
select pruebas.f_tarjeta(31, pruebas.libro_personal('ana@ejemplo.test'), 1000000);
select pruebas.f_msi(32, 'f8a00000-0000-4000-8000-000000000031', 600000, p_activo => false);
select pruebas.f_tarjeta(41, pruebas.libro_personal('ana@ejemplo.test'), 1000000);
select pruebas.f_msi(42, 'f8a00000-0000-4000-8000-000000000041', 600000, p_ligado => false);
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000021', 'c2000000-0000-4000-8000-000000000001', 400001)$$,
  '3: un MSI activo ligado con $6,000.00 por pagar deja $4,000.00: $4,000.01 se rechaza', 'FN001');
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000021', 'c2000000-0000-4000-8000-000000000001', 400000) is not null,
  '3: … y $4,000.00 pasa');
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000031', 'c2000000-0000-4000-8000-000000000001', 1000000) is not null,
  '3: un MSI inactivo no resta: los $10,000.00 completos caben');
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000041', 'c2000000-0000-4000-8000-000000000001', 1000000) is not null,
  '3: un MSI sin tarjeta ligada no resta de esta tarjeta');

-- T3b: un MSI pagado de más (saldo negativo) no suma disponible: resta solo si su saldo es positivo.
select pruebas.como_postgres();
select pruebas.f_tarjeta(23, pruebas.libro_personal('ana@ejemplo.test'), 1000000);
select pruebas.f_msi(24, 'f8a00000-0000-4000-8000-000000000023', 100000);
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(pruebas.mov('pago_deuda', 'f8a00000-0000-4000-8000-000000000001', 'f8a00000-0000-4000-8000-000000000024', 150000) is not null,
  '3: se paga de más un MSI de $1,000.00 (queda con saldo negativo de $500.00)');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000023', 'c2000000-0000-4000-8000-000000000001', 1000001)$$,
  '3: el saldo negativo de un MSI no aumenta lo disponible: $10,000.01 no cabe', 'FN001');
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000023', 'c2000000-0000-4000-8000-000000000001', 1000000) is not null,
  '3: … y $10,000.00 sí');

-- ================================================================= 4. Sobregiro (disponible negativo)
-- T5: límite $10,000.00, saldo $9,900.00; el banco cobra $300.00 de intereses (un cargo del banco pasa): $200.00 sobre el límite.
select pruebas.como_postgres();
select pruebas.f_tarjeta(51, pruebas.libro_personal('ana@ejemplo.test'), 1000000, 990000);
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000051', 'c2000000-0000-4000-8000-000000000012', 30000) is not null,
  '4: un cargo del banco que rebasa el límite se registra (deja la tarjeta $200.00 sobregirada)');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000051', 'c2000000-0000-4000-8000-000000000001', 1)$$,
  '4: con sobregiro, una compra de un centavo se rechaza', 'FN001');
select pruebas.ok(pruebas.mov('pago_deuda', 'f8a00000-0000-4000-8000-000000000001', 'f8a00000-0000-4000-8000-000000000051', 20000) is not null,
  '4: un abono de $200.00 solo la regresa al límite');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000051', 'c2000000-0000-4000-8000-000000000001', 1)$$,
  '4: … el disponible es cero: todavía no se compra', 'FN001');
select pruebas.ok(pruebas.mov('pago_deuda', 'f8a00000-0000-4000-8000-000000000001', 'f8a00000-0000-4000-8000-000000000051', 1) is not null,
  '4: el abono que sobra (un centavo) la habilita…');
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000051', 'c2000000-0000-4000-8000-000000000001', 1) is not null,
  '4: … y esa compra de un centavo pasa');

-- T6: anular un abono NUNCA se bloquea, aunque deje la tarjeta sobregirada; luego toda compra se rechaza.
select pruebas.como_postgres();
select pruebas.f_tarjeta(61, pruebas.libro_personal('ana@ejemplo.test'), 1000000, 1000000);
select pruebas.como('ana@ejemplo.test');
select pruebas.mov('pago_deuda', 'f8a00000-0000-4000-8000-000000000001', 'f8a00000-0000-4000-8000-000000000061', 100000,
                   p_id => 'f8f00000-0000-4000-8000-000000000061');
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000061', 'c2000000-0000-4000-8000-000000000001', 100000) is not null,
  '4: con el abono se compra todo lo liberado');
select pruebas.ok(pruebas.mov('anulacion', 'f8a00000-0000-4000-8000-000000000061', 'f8a00000-0000-4000-8000-000000000001', 100000,
                              p_anula => 'f8f00000-0000-4000-8000-000000000061', p_motivo => 'Se capturó dos veces') is not null,
  '4: anular el abono pasa (nunca se bloquea una anulación) y deja la tarjeta $1,000.00 sobregirada');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000061', 'c2000000-0000-4000-8000-000000000001', 1)$$,
  '4: … y entonces toda compra se rechaza', 'FN001');

-- ================================================================= 5. Tarjeta sin límite
select pruebas.como_postgres();
select pruebas.f_tarjeta(71, pruebas.libro_personal('ana@ejemplo.test'), null, 5000000);
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000071', 'c2000000-0000-4000-8000-000000000001', 99999999) is not null,
  '5: una tarjeta sin límite capturado no bloquea nada');

-- ================================================================= 6. Pendientes
-- T7: límite $10,000.00, saldo cero. Una compra pendiente ocupa; un abono pendiente no libera.
select pruebas.como_postgres();
select pruebas.f_tarjeta(81, pruebas.libro_personal('ana@ejemplo.test'), 1000000);
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000081', 'c2000000-0000-4000-8000-000000000001', 600000,
                              p_estado => 'pendiente') is not null,
  '6: una compra pendiente cabe y se registra');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000081', 'c2000000-0000-4000-8000-000000000001', 400001)$$,
  '6: la compra pendiente cuenta como ocupada: $4,000.01 no cabe', 'FN001');
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000081', 'c2000000-0000-4000-8000-000000000001', 400000) is not null,
  '6: … y $4,000.00 sí');
select pruebas.ok(pruebas.mov('pago_deuda', 'f8a00000-0000-4000-8000-000000000001', 'f8a00000-0000-4000-8000-000000000081', 500000,
                              p_estado => 'pendiente') is not null,
  '6: un abono pendiente se registra…');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000081', 'c2000000-0000-4000-8000-000000000001', 1)$$,
  '6: … pero no libera nada hasta confirmarse', 'FN001');

-- T7b: un abono pendiente ni libera ni ocupa: una tarjeta vacía con un abono pendiente sigue teniendo exactamente su límite.
select pruebas.como_postgres();
select pruebas.f_tarjeta(82, pruebas.libro_personal('ana@ejemplo.test'), 1000000);
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(pruebas.mov('pago_deuda', 'f8a00000-0000-4000-8000-000000000001', 'f8a00000-0000-4000-8000-000000000082', 500000,
                              p_estado => 'pendiente') is not null,
  '6: un abono pendiente a una tarjeta sin saldo se registra');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000082', 'c2000000-0000-4000-8000-000000000001', 1000001)$$,
  '6: el abono pendiente no libera nada: $10,000.01 no cabe', 'FN001');
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000082', 'c2000000-0000-4000-8000-000000000001', 1000000) is not null,
  '6: … ni ocupa nada: el límite completo ($10,000.00) se puede comprar');

-- ================================================================= 7. Excepciones del dominio
-- T8: disponible cero (saldo = límite). Todo lo que NO es compra pasa por encima del límite.
select pruebas.como_postgres();
select pruebas.f_tarjeta(91, pruebas.libro_personal('ana@ejemplo.test'), 1000000, 1000000);
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000091', 'c2000000-0000-4000-8000-000000000001', 1)$$,
  '7: control: una compra común con el disponible en cero se rechaza', 'FN001');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000091', 'c2000000-0000-4000-8000-000000000001', 1,
                                          p_categoria => 'f8e00000-0000-4000-8000-000000000008')$$,
  '7: control: una categoría que no es de cargos (Mascotas) tampoco pasa', 'FN001');
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000091', 'c2000000-0000-4000-8000-000000000012', 45000) is not null,
  '7: intereses (cuenta de gasto financiero) pasan');
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000091', 'f8a00000-0000-4000-8000-000000000095', 7200) is not null,
  '7: el IVA de los intereses, contra una cuenta de gasto financiero sin categoría, pasa solo por ser gasto financiero');
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000091', 'c2000000-0000-4000-8000-000000000001', 20000,
                              p_categoria => 'f8e00000-0000-4000-8000-000000000002') is not null,
  '7: una comisión por la categoría (Banco de ejemplo › Comisión por manejo) pasa aunque el destino sea una cuenta común');
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000091', 'c2000000-0000-4000-8000-000000000001', 1000,
                              p_categoria => 'f8e00000-0000-4000-8000-000000000004') is not null,
  '7: una ancestra con «Cargos  Financieros» (mayúsculas y doble espacio) hace cargo del banco a su subcategoría');
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000091', 'c2000000-0000-4000-8000-000000000001', 1000,
                              p_categoria => 'f8e00000-0000-4000-8000-000000000005') is not null,
  '7: «COMISIÓN EXTRA» (acento y mayúsculas) es cargo del banco');
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000091', 'c2000000-0000-4000-8000-000000000001', 1000,
                              p_categoria => 'f8e00000-0000-4000-8000-000000000006') is not null,
  '7: «Intereses ordinarios» es cargo del banco');
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000091', 'f8a00000-0000-4000-8000-000000000090', 25000) is not null,
  '7: la anualidad, por la categoría de la cuenta de destino (el movimiento no trae categoría), pasa');
-- Apertura o saldo inicial por encima del límite: es historia.
select pruebas.como_postgres();
select pruebas.f_tarjeta(92, pruebas.libro_personal('ana@ejemplo.test'), 1000000, 1500000);
select pruebas.ok(pruebas.n_movs('f8a00000-0000-4000-8000-000000000092') = 1,
  '7: el saldo inicial por encima del límite se registra (apertura)');
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000092', 'c2000000-0000-4000-8000-000000000001', 1)$$,
  '7: … y las compras quedan bloqueadas hasta abonar', 'FN001');
-- Importación de un estado de cuenta (via = importacion): desde la migración 20261173 la vía NO basta por sí sola; exige su estado de
-- cuenta leído del PDF (vínculo real). El caso con vínculo y todo el endurecimiento están en la prueba 157.
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000092', 'c2000000-0000-4000-8000-000000000001', 123456,
                              p_via => 'importacion')$$,
  '7: un gasto marcado «importacion» SIN su estado de cuenta ya no se salta el límite (20261173; el caso con vínculo está en la prueba 157)', 'FN001');
-- Anular una compra la libera; reembolso y pago nunca se bloquean.
select pruebas.como_postgres();
select pruebas.f_tarjeta(93, pruebas.libro_personal('ana@ejemplo.test'), 1000000);
select pruebas.como('ana@ejemplo.test');
select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000093', 'c2000000-0000-4000-8000-000000000001', 1000000,
                   p_id => 'f8f00000-0000-4000-8000-000000000093');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000093', 'c2000000-0000-4000-8000-000000000001', 1)$$,
  '7: la tarjeta llena rechaza hasta un centavo', 'FN001');
select pruebas.ok(pruebas.mov('anulacion', 'c2000000-0000-4000-8000-000000000001', 'f8a00000-0000-4000-8000-000000000093', 1000000,
                              p_anula => 'f8f00000-0000-4000-8000-000000000093', p_motivo => 'Compra duplicada') is not null,
  '7: la anulación de la compra (contraasiento) pasa');
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000093', 'c2000000-0000-4000-8000-000000000001', 1000000) is not null,
  '7: … y libera: otra compra de $10,000.00 cabe');
select pruebas.ok(pruebas.mov('reembolso', 'c2000000-0000-4000-8000-000000000001', 'f8a00000-0000-4000-8000-000000000093', 300000) is not null,
  '7: un reembolso a la tarjeta pasa y sube lo disponible');
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000093', 'c2000000-0000-4000-8000-000000000001', 300000) is not null,
  '7: … $3,000.00 liberados se pueden volver a comprar');

-- ================================================================= 8. Idempotencia, ids repetidos, fechas y trozos
-- T9: límite $10,000.00.
select pruebas.como_postgres();
select pruebas.f_tarjeta(101, pruebas.libro_personal('ana@ejemplo.test'), 1000000);
select pruebas.como('ana@ejemplo.test');
select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000101', 'c2000000-0000-4000-8000-000000000001', 600000,
                   p_id => 'f8f00000-0000-4000-8000-000000000101');
-- El banco cobra $4,500.00 (cargo del banco: pasa) y la tarjeta queda sobregirada por $1,000.00.
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000101', 'c2000000-0000-4000-8000-000000000012', 450000) is not null,
  '8: un cargo grande del banco pasa y deja la tarjeta sobregirada');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000101', 'c2000000-0000-4000-8000-000000000001', 1)$$,
  '8: control: ya hay sobregiro', 'FN001');
-- Reenvío idéntico de la compra que SÍ subió: no se reevalúa contra sí misma (criterio A22 / B7).
select pruebas.igual(pruebas.afecta($$insert into public.fin_movimientos (id, hogar_id, tipo, fecha, registrado_en, cuenta_origen_id,
    cuenta_destino_id, monto_centavos, realizado_por)
  values ('f8f00000-0000-4000-8000-000000000101', 'b0000000-0000-4000-8000-000000000001', 'gasto', '2026-12-09', '2026-12-09 12:00-06',
          'f8a00000-0000-4000-8000-000000000101', 'c2000000-0000-4000-8000-000000000001', 600000, public.persona_actual())
  on conflict (id) do nothing$$), 0,
  '8: reenviar la compra que ya subió (la cola) no falla ni se duplica, aunque ya haya sobregiro');
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000101', 'c2000000-0000-4000-8000-000000000001', 600000,
                              p_id => 'f8f00000-0000-4000-8000-000000000101') is null,
  '8: … tampoco sin ON CONFLICT: el servidor devuelve la fila ya guardada sin insertar y sin error');
select pruebas.igual((select count(*)::int from public.fin_movimientos where id = 'f8f00000-0000-4000-8000-000000000101'), 1,
  '8: sigue una sola fila con ese id');
-- Defensa en profundidad: aunque fin_a_validar no estuviera, este disparador tampoco reevalúa un id que ya existe
-- (sin ese disparador los libros los pondría el servidor: aquí se mandan a mano, como postgres).
select pruebas.como_postgres();
alter table public.fin_movimientos disable trigger fin_a_validar;
select pruebas.igual(pruebas.afecta($$insert into public.fin_movimientos (id, hogar_id, tipo, fecha, registrado_en, cuenta_origen_id,
    cuenta_destino_id, libro_origen_id, monto_centavos, realizado_por, registrado_por)
  values ('f8f00000-0000-4000-8000-000000000101', 'b0000000-0000-4000-8000-000000000001', 'gasto', '2026-12-09', '2026-12-09 12:00-06',
          'f8a00000-0000-4000-8000-000000000101', 'c2000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
          600000, pruebas.id_persona('ana@ejemplo.test'), pruebas.id_persona('ana@ejemplo.test'))
  on conflict (id) do nothing$$), 0,
  '8: sin fin_a_validar, el reenvío idéntico con ON CONFLICT tampoco se rechaza por el límite');
select pruebas.falla($$insert into public.fin_movimientos (id, hogar_id, tipo, fecha, registrado_en, cuenta_origen_id,
    cuenta_destino_id, libro_origen_id, monto_centavos, realizado_por, registrado_por)
  values ('f8f00000-0000-4000-8000-000000000101', 'b0000000-0000-4000-8000-000000000001', 'gasto', '2026-12-09', '2026-12-09 12:00-06',
          'f8a00000-0000-4000-8000-000000000101', 'c2000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
          1, pruebas.id_persona('ana@ejemplo.test'), pruebas.id_persona('ana@ejemplo.test'))$$,
  '8: … y el mismo id sin ON CONFLICT lo detiene la llave primaria (23505), no se cuela', '23505');
alter table public.fin_movimientos enable trigger fin_a_validar;
select pruebas.como('ana@ejemplo.test');
-- El mismo id con OTRO contenido no es un reenvío: no se cuela ni se reevalúa (23505 antes que el límite).
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000101', 'c2000000-0000-4000-8000-000000000001', 1,
                                          p_id => 'f8f00000-0000-4000-8000-000000000101')$$,
  '8: reusar el id de una compra ya guardada con otro monto es 23505, no una forma de colar compras', '23505');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000101', 'c2000000-0000-4000-8000-000000000001', 900000000,
                                          p_id => 'f8f00000-0000-4000-8000-000000000101')$$,
  '8: … tampoco con un monto enorme', '23505');
select pruebas.igual((select monto_centavos from public.fin_movimientos where id = 'f8f00000-0000-4000-8000-000000000101'), 600000::bigint,
  '8: la fila original no cambió');
-- Una compra RECHAZADA no deja rastro: con el mismo id, tras un abono, sí entra.
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000101', 'c2000000-0000-4000-8000-000000000001', 100000,
                                          p_id => 'f8f00000-0000-4000-8000-000000000102')$$,
  '8: una compra de $1,000.00 con sobregiro se rechaza', 'FN001');
select pruebas.igual((select count(*)::int from public.fin_movimientos where id = 'f8f00000-0000-4000-8000-000000000102'), 0,
  '8: … y no deja fila');
select pruebas.ok(pruebas.mov('pago_deuda', 'f8a00000-0000-4000-8000-000000000001', 'f8a00000-0000-4000-8000-000000000101', 200000) is not null,
  '8: llega un abono de $2,000.00 (sube de −$1,000.00 a $1,000.00)');
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000101', 'c2000000-0000-4000-8000-000000000001', 100000,
                              p_id => 'f8f00000-0000-4000-8000-000000000102') is not null,
  '8: la compra rechazada, reintentada con el mismo id tras el abono, ahora entra (la cola la reintenta)');

-- Fecha elegida por el cliente: no cambia la regla.
select pruebas.como_postgres();
select pruebas.f_tarjeta(111, pruebas.libro_personal('ana@ejemplo.test'), 1000000, 1000000);
select pruebas.f_tarjeta(112, pruebas.libro_personal('ana@ejemplo.test'), 1000000);
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000111', 'c2000000-0000-4000-8000-000000000001', 1,
                                          p_fecha => '2020-01-01', p_registrado_en => '2020-01-01 09:00-06')$$,
  '8: una compra con fecha y hora de 2020 (cliente alterado) se evalúa con lo de hoy y se rechaza', 'FN001');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000111', 'c2000000-0000-4000-8000-000000000001', 1,
                                          p_fecha => '2099-12-31', p_registrado_en => '2099-12-31 09:00-06')$$,
  '8: con fecha del futuro tampoco pasa', 'FN001');
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000112', 'c2000000-0000-4000-8000-000000000001', 700000,
                              p_fecha => '2030-01-01') is not null,
  '8: una compra fechada en 2030 se registra…');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000112', 'c2000000-0000-4000-8000-000000000001', 300001,
                                          p_fecha => '2020-01-01')$$,
  '8: … y ocupa lo disponible sin importar su fecha: $3,000.01 con fecha vieja no cabe', 'FN001');
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000112', 'c2000000-0000-4000-8000-000000000001', 300000,
                              p_fecha => '2020-01-01') is not null,
  '8: … y $3,000.00 sí');

-- Partir una compra en trozos no la libera de la regla.
select pruebas.como_postgres();
select pruebas.f_tarjeta(121, pruebas.libro_personal('ana@ejemplo.test'), 1000000, 500000);
select pruebas.f_tarjeta(122, pruebas.libro_personal('ana@ejemplo.test'), 1000000, 500000);
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000121', 'c2000000-0000-4000-8000-000000000001', 300000) is not null,
  '8: el primer trozo ($3,000.00 de $5,000.00 disponibles) pasa');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000121', 'c2000000-0000-4000-8000-000000000001', 300000)$$,
  '8: el segundo trozo ($3,000.00 de $2,000.00 que quedan) se rechaza', 'FN001');
select pruebas.falla($$insert into public.fin_movimientos (hogar_id, tipo, fecha, registrado_en, cuenta_origen_id, cuenta_destino_id,
    monto_centavos, realizado_por, grupo_id)
  values ('b0000000-0000-4000-8000-000000000001', 'gasto', '2026-12-09', '2026-12-09 12:00-06', 'f8a00000-0000-4000-8000-000000000122',
          'c2000000-0000-4000-8000-000000000001', 300000, public.persona_actual(), 'f8f00000-0000-4000-8000-0000000000aa'),
         ('b0000000-0000-4000-8000-000000000001', 'gasto', '2026-12-09', '2026-12-09 12:00-06', 'f8a00000-0000-4000-8000-000000000122',
          'c2000000-0000-4000-8000-000000000001', 300000, public.persona_actual(), 'f8f00000-0000-4000-8000-0000000000aa')$$,
  '8: un ticket de dos líneas en un solo INSERT cuya suma excede se rechaza (la segunda línea ve a la primera)', 'FN001');
select pruebas.igual(pruebas.n_movs('f8a00000-0000-4000-8000-000000000122'), 1,
  '8: … todo o nada: ninguna de las dos líneas quedó (solo la apertura)');

-- ================================================================= 9. Tarjeta de un libro compartido: el mismo disponible para los dos
select pruebas.como_postgres();
select pruebas.f_tarjeta(131, 'f1000000-0000-4000-8000-000000000001', 1000000, 600000);
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000131', 'c2000000-0000-4000-8000-000000000001', 300000) is not null,
  '9: Ana compra $3,000.00 con la tarjeta de la casa (disponible $4,000.00)');
select pruebas.como('alex@ejemplo.test');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000131', 'c2000000-0000-4000-8000-000000000001', 100001)$$,
  '9: Alex ve el disponible ya reducido por la compra de Ana: $1,000.01 no cabe', 'FN001');
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000131', 'c2000000-0000-4000-8000-000000000001', 100000) is not null,
  '9: … y $1,000.00 sí');

-- ================================================================= 10. Ataques: nadie se salta la regla
select pruebas.como_postgres();
select pruebas.f_tarjeta(141, pruebas.libro_personal('ana@ejemplo.test'), 1000000);   -- mucho disponible
select pruebas.f_tarjeta(142, pruebas.libro_personal('ana@ejemplo.test'), 1000000, 1000000);   -- disponible cero

-- La pareja no escribe en el libro personal de la dueña: ni con disponible ni sin él, y el error no revela el disponible.
select pruebas.como('alex@ejemplo.test');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000141', 'c2000000-0000-4000-8000-000000000001', 100)$$,
  '10: Alex no registra compras en la tarjeta del libro personal de Ana (con disponible): 42501', '42501');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000142', 'c2000000-0000-4000-8000-000000000001', 100)$$,
  '10: … ni sin disponible: el mismo 42501 (el rechazo del límite no sirve de oráculo para quien no puede escribir)', '42501');
-- Cuidadora, familiar y Casa.
select pruebas.como('diana@ejemplo.test');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000141', 'c2000000-0000-4000-8000-000000000001', 100)$$,
  '10: la cuidadora no registra compras con la tarjeta (con disponible)', '42501');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000142', 'c2000000-0000-4000-8000-000000000001', 100)$$,
  '10: … ni sin disponible', '42501');
select pruebas.como('carla@ejemplo.test');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000141', 'c2000000-0000-4000-8000-000000000001', 100)$$,
  '10: la familiar no registra compras con la tarjeta', '42501');
select pruebas.como('casa@ejemplo.test');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000141', 'c2000000-0000-4000-8000-000000000001', 100)$$,
  '10: la cuenta Casa no registra compras con la tarjeta', '42501');
-- Cuenta maestra (solo lectura), incluso con una consulta registrada y vigente.
select pruebas.como('marta@ejemplo.test');
select public.fin_registrar_consulta_maestra(pruebas.libro_personal('ana@ejemplo.test'));
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000141', 'c2000000-0000-4000-8000-000000000001', 100)$$,
  '10: la cuenta maestra (solo lectura) no registra compras, ni con una consulta vigente', '42501');
-- Otro hogar: con el hogar de Ana, o con el suyo pero con las cuentas de Ana.
select pruebas.como('elena@ejemplo.test');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000141', 'c2000000-0000-4000-8000-000000000001', 100)$$,
  '10: la dueña de otro hogar no registra compras en el hogar de Ana', '42501');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000141', 'c2000000-0000-4000-8000-000000000001', 100,
                                          p_hogar => (select hogar_id from public.membresias m where m.persona_id = public.persona_actual() limit 1))$$,
  '10: … ni con su propio hogar y las cuentas de Ana (las cuentas no existen en su hogar)', '23503');
-- Sin sesión.
select pruebas.como_anon();
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000141', 'c2000000-0000-4000-8000-000000000001', 100)$$,
  '10: sin sesión (anon) no se registra nada', '42501');
select pruebas.como_postgres();
select pruebas.igual(pruebas.n_movs('f8a00000-0000-4000-8000-000000000141'), 0,
  '10: ningún ataque dejó una fila en la tarjeta con disponible');
select pruebas.igual(pruebas.n_movs('f8a00000-0000-4000-8000-000000000142'), 1,
  '10: ni en la que no tenía (solo su apertura)');

-- Quien SÍ puede escribir tampoco se salta la regla con lo que controla (fecha, id, trozos, cuenta de otro libro).
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000142', 'c2000000-0000-4000-8000-000000000001', 1,
                                          p_fecha => '2000-01-01', p_registrado_en => '2000-01-01 00:00-06')$$,
  '10: la dueña no se salta la regla con una fecha vieja', 'FN001');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000142', 'c2000000-0000-4000-8000-000000000001', 1,
                                          p_id => 'f8f00000-0000-4000-8000-000000000101')$$,
  '10: … ni reusando el id de otra compra ya guardada (23505)', '23505');
-- Solo quien administra el libro cambia el límite: la pareja no lo sube para colarse.
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.fin_cuentas set limite_centavos = 99999999 where id = 'f8a00000-0000-4000-8000-000000000142'$$), 0,
  '10: Alex no puede subir el límite de la tarjeta del libro de Ana (0 filas)');
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000142', 'c2000000-0000-4000-8000-000000000001', 1)$$,
  '10: … y la compra sigue rechazada', 'FN001');

-- La regla vale para todo camino de escritura: el rol de servidor y hasta el dueño de la tabla.
select pruebas.como_servicio();
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000142', 'c2000000-0000-4000-8000-000000000001', 1)$$,
  '10: service_role tampoco se salta el límite', 'FN001');
select pruebas.como_postgres();
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000142', 'c2000000-0000-4000-8000-000000000001', 1)$$,
  '10: ni el dueño de la tabla', 'FN001');

-- El error no lleva cifras ni dinero (los registros del servidor no deben llevarlos).
do $$
declare
  v_estado text; v_mensaje text; v_pista text; v_detalle text;
begin
  begin
    perform pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000142', 'c2000000-0000-4000-8000-000000000001', 123456789);
  exception when others then
    get stacked diagnostics v_estado = returned_sqlstate, v_mensaje = message_text, v_pista = pg_exception_hint, v_detalle = pg_exception_detail;
  end;
  perform pruebas.igual(v_estado, 'FN001', '11: el código propio del rechazo es FN001');
  perform pruebas.igual(v_mensaje, 'limite_tarjeta_excedido', '11: el mensaje es el código de la regla, sin cifras');
  perform pruebas.ok(v_mensaje !~ '[0-9$]' and coalesce(v_pista, '') !~ '[0-9$]' and coalesce(v_detalle, '') = '',
    '11: ni el mensaje, ni la pista ni el detalle llevan dígitos, signos de pesos ni montos');
  perform pruebas.igual(v_pista, 'Esta compra supera lo disponible de la tarjeta. Registra un abono primero.',
    '11: la pista es el texto exacto de la decisión del dueño');
end
$$;

-- ================================================================= 12. «Límite disponible» del estado de cuenta (P-L7)
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(has_column_privilege('authenticated', 'public.fin_estados_cuenta', 'limite_disponible_centavos', 'INSERT')
  and not has_column_privilege('authenticated', 'public.fin_estados_cuenta', 'limite_disponible_centavos', 'UPDATE')
  and not has_column_privilege('anon', 'public.fin_estados_cuenta', 'limite_disponible_centavos', 'INSERT')
  and not has_column_privilege('anon', 'public.fin_estados_cuenta', 'limite_disponible_centavos', 'SELECT'),
  '12: la columna nueva se inserta (no se actualiza) y anon no la ve ni la escribe');
select pruebas.ok(
  (select a.attnotnull from pg_attribute a where a.attrelid = 'public.fin_estados_cuenta'::regclass and a.attname = 'limite_disponible_centavos') = false
  and (select format_type(a.atttypid, a.atttypmod) from pg_attribute a
        where a.attrelid = 'public.fin_estados_cuenta'::regclass and a.attname = 'limite_disponible_centavos') = 'bigint'
  and not exists (select 1 from pg_constraint c where c.conrelid = 'public.fin_estados_cuenta'::regclass and c.contype = 'c'
                  and pg_get_constraintdef(c.oid) like '%limite_disponible_centavos%'),
  '12: es bigint, admite nulo y no tiene ningún check (puede ser negativa)');
-- Un estado de cuenta con el límite disponible NEGATIVO (sobregiro del emisor).
select pruebas.igual(pruebas.afecta($$insert into public.fin_estados_cuenta (id, hogar_id, libro_id, deuda_id, fecha_corte, fecha_limite_pago,
    saldo_al_corte_centavos, pago_minimo_centavos, pago_sin_intereses_centavos, registrado_en, limite_disponible_centavos)
  values ('f8900000-0000-4000-8000-000000000001', 'b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
          'f8b00000-0000-4000-8000-000000000142', '2026-12-01', '2026-12-21', 1000000, 50000, 1000000, now(), -23450)$$), 1,
  '12: Ana captura un estado de cuenta con límite disponible negativo (−$234.50)');
select pruebas.igual((select limite_disponible_centavos from public.fin_v_estados_cuenta_vigentes
                       where id = 'f8900000-0000-4000-8000-000000000001'), -23450::bigint,
  '12: la vista de vigentes lo expone, con su signo');
-- Rectificar a mano: otro estado del mismo corte (el más reciente vale); el anterior queda como historial.
select pruebas.igual(pruebas.afecta($$insert into public.fin_estados_cuenta (id, hogar_id, libro_id, deuda_id, fecha_corte, fecha_limite_pago,
    saldo_al_corte_centavos, pago_minimo_centavos, pago_sin_intereses_centavos, registrado_en, limite_disponible_centavos)
  values ('f8900000-0000-4000-8000-000000000002', 'b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
          'f8b00000-0000-4000-8000-000000000142', '2026-12-01', '2026-12-21', 1000000, 50000, 1000000, now() + interval '1 minute', 150000)$$), 1,
  '12: la rectificación a mano es otro registro del mismo corte');
select pruebas.igual((select id::text || ':' || limite_disponible_centavos::text from public.fin_v_estados_cuenta_vigentes
                       where deuda_id = 'f8b00000-0000-4000-8000-000000000142' and fecha_corte = '2026-12-01'),
  'f8900000-0000-4000-8000-000000000002:150000', '12: lo vigente es la rectificación…');
select pruebas.igual((select count(*)::int from public.fin_estados_cuenta where deuda_id = 'f8b00000-0000-4000-8000-000000000142'), 2,
  '12: … y el anterior queda como historial (solo agregar)');
select pruebas.falla($$update public.fin_estados_cuenta set limite_disponible_centavos = 1$$, '12: nadie edita la columna nueva', '42501');
select pruebas.falla($$delete from public.fin_estados_cuenta$$, '12: ni se borra un estado de cuenta', '42501');
-- Sin el dato (nulo = no se capturó): el estado de siempre sigue entrando y la columna queda nula.
select pruebas.igual(pruebas.afecta($$insert into public.fin_estados_cuenta (id, hogar_id, libro_id, deuda_id, fecha_corte, fecha_limite_pago,
    saldo_al_corte_centavos, pago_minimo_centavos, pago_sin_intereses_centavos, registrado_en, pagos_al_corte_centavos)
  values ('f8900000-0000-4000-8000-000000000003', 'b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
          'f8b00000-0000-4000-8000-000000000142', '2027-01-01', '2027-01-21', 1, 1, 1, now(), 0)$$), 1,
  '12: un estado sin el límite disponible (como lo manda hoy la app) entra igual');
select pruebas.igual((select (limite_disponible_centavos is null)::text || ':' || pagos_al_corte_centavos::text
                        from public.fin_v_estados_cuenta_vigentes where id = 'f8900000-0000-4000-8000-000000000003'), 'true:0',
  '12: … con la columna en nulo y, por ser posterior a 20261150, su «pagos al corte» capturado en cero sigue en cero');
-- El 0 por omisión de lo anterior a 20261150 sigue saliendo nulo (la vista conserva su regla).
select pruebas.como_postgres();
insert into public.fin_estados_cuenta (id, hogar_id, libro_id, deuda_id, fecha_corte, fecha_limite_pago, saldo_al_corte_centavos,
    pago_minimo_centavos, pago_sin_intereses_centavos, registrado_en, registrado_por, pagos_al_corte_centavos)
  values ('f8900000-0000-4000-8000-000000000004', 'b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
          'f8b00000-0000-4000-8000-000000000142', '2000-01-01', '2000-01-21', 1, 1, 1, '2000-01-01 09:00-06',
          pruebas.id_persona('ana@ejemplo.test'), 0);
select pruebas.ok(
  (select pagos_al_corte_centavos is null from public.fin_v_estados_cuenta_vigentes where id = 'f8900000-0000-4000-8000-000000000004'),
  '12: la regla de 20261150 sigue en la vista: un cero por omisión anterior a esa migración sale como «sin dato»');
select pruebas.ok(
  (select c.reloptions::text like '%security_invoker=true%' from pg_class c where c.oid = 'public.fin_v_estados_cuenta_vigentes'::regclass),
  '12: la vista sigue con security_invoker (respeta la RLS de quien lee)');
-- Quién ve la columna: lo mismo que el resto del estado de cuenta.
select pruebas.como('alex@ejemplo.test');
select pruebas.igual((select count(*)::int from public.fin_v_estados_cuenta_vigentes where id = 'f8900000-0000-4000-8000-000000000002'), 0,
  '12: la pareja no ve el estado de cuenta del libro personal de Ana');
select pruebas.falla($$insert into public.fin_estados_cuenta (hogar_id, libro_id, deuda_id, fecha_corte, fecha_limite_pago,
    saldo_al_corte_centavos, pago_minimo_centavos, pago_sin_intereses_centavos, registrado_en, limite_disponible_centavos)
  values ('b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'), 'f8b00000-0000-4000-8000-000000000142',
          '2027-02-01', '2027-02-21', 1, 1, 1, now(), 999999999)$$,
  '12: la pareja no agrega estados al libro de Ana', '42501');
select pruebas.como('carla@ejemplo.test');
select pruebas.igual((select count(*)::int from public.fin_v_estados_cuenta_vigentes) + (select count(*)::int from public.fin_estados_cuenta), 0,
  '12: la familiar no ve ningún estado de cuenta');
select pruebas.como('marta@ejemplo.test');
select pruebas.falla($$insert into public.fin_estados_cuenta (hogar_id, libro_id, deuda_id, fecha_corte, fecha_limite_pago,
    saldo_al_corte_centavos, pago_minimo_centavos, pago_sin_intereses_centavos, registrado_en, limite_disponible_centavos)
  values ('b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'), 'f8b00000-0000-4000-8000-000000000142',
          '2027-02-01', '2027-02-21', 1, 1, 1, now(), 1)$$,
  '12: la cuenta maestra (solo lectura) no escribe el límite disponible', '42501');
select pruebas.como('elena@ejemplo.test');
select pruebas.igual((select count(*)::int from public.fin_v_estados_cuenta_vigentes), 0,
  '12: otro hogar no ve los estados de cuenta de este');
select pruebas.como_anon();
select pruebas.falla($$select limite_disponible_centavos from public.fin_estados_cuenta$$, '12: anon no lee la columna', '42501');
-- Es solo una referencia: el límite disponible del estado de cuenta (150000 arriba) no decide el bloqueo.
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000142', 'c2000000-0000-4000-8000-000000000001', 1)$$,
  '12: aunque el estado de cuenta diga que hay $1,500.00 disponibles, manda el libro: la compra sigue rechazada', 'FN001');

select pruebas.como_postgres();
rollback;
