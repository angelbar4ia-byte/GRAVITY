-- La creación de un MSI nuevo contra una tarjeta también respeta el límite, en el servidor
-- (migración 20261163000000_finanzas_msi_limite_tarjeta.sql; D35, D36 «cierre»; docs/specs/fase-8-finanzas-limite-y-totales.md, 2.4 y 2.5).
-- Todas las cifras (centavos), tarjetas y comercios son INVENTADOS; ninguno sale de un estado de cuenta real.
begin;

-- ------------------------------------------------------------------- ayudantes (se deshacen con el rollback)
-- Un movimiento como el rol actual (con RLS y triggers). Como postgres no hay sesión: se pone a Ana como quien lo registra.
create function pruebas.mov(
  p_tipo text, p_origen uuid, p_destino uuid, p_monto bigint, p_estado text default 'confirmado', p_id uuid default gen_random_uuid())
returns uuid
language sql
as $$
  insert into public.fin_movimientos (id, hogar_id, tipo, fecha, registrado_en, cuenta_origen_id, cuenta_destino_id, monto_centavos,
                                      via, estado_inicial, realizado_por, registrado_por)
  values (p_id, 'b0000000-0000-4000-8000-000000000001', p_tipo, '2026-12-09', '2026-12-09 12:00-06', p_origen, p_destino, p_monto,
          'manual', p_estado,
          coalesce(public.persona_actual(), pruebas.id_persona('ana@ejemplo.test')),
          coalesce(public.persona_actual(), pruebas.id_persona('ana@ejemplo.test')))
  returning id
$$;
grant execute on function pruebas.mov(text, uuid, uuid, bigint, text, uuid) to anon, authenticated, service_role;

-- Una cuenta de un libro (como postgres). Ids f8a0…n.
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

-- Una tarjeta con su deuda (clase tarjeta; id f8b0…n) y su saldo inicial. Como postgres.
create function pruebas.f_tarjeta(p_n int, p_libro uuid, p_limite bigint, p_saldo bigint default 0)
returns uuid
language plpgsql
as $$
declare
  v_id uuid := pruebas.f_cuenta(p_n, p_libro, 'Tarjeta de prueba ' || p_n, 'tarjeta', p_limite);
begin
  insert into public.fin_deudas (id, hogar_id, libro_id, nombre, tipo, clase, cuenta_pasivo_id, abono_centavos, frecuencia, tasa_anual_pb)
  values (('f8b00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid, 'b0000000-0000-4000-8000-000000000001',
          p_libro, 'Deuda de la tarjeta ' || p_n, 'con_costo', 'tarjeta', v_id, 1000, 'mensual', 4500);
  if p_saldo > 0 then
    perform pruebas.mov('apertura', v_id, pruebas.cuenta_sistema(p_libro, 'apertura'), p_saldo);
  end if;
  return v_id;
end
$$;

-- La cuenta pasivo y la deuda de un MSI que se va a crear (todavía sin su fila en fin_msi). Como postgres. Cuenta f8a0…n, deuda f8c0…n.
create function pruebas.msi_previo(p_n int, p_libro uuid)
returns void
language plpgsql
as $$
declare
  v_cuenta uuid := pruebas.f_cuenta(p_n, p_libro, 'MSI de prueba ' || p_n, 'prestamo');
begin
  insert into public.fin_deudas (id, hogar_id, libro_id, nombre, tipo, clase, cuenta_pasivo_id, abono_centavos, frecuencia, tasa_anual_pb)
  values (('f8c00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid, 'b0000000-0000-4000-8000-000000000001', p_libro, 'MSI ' || p_n,
          'msi', 'msi', v_cuenta, 50000, 'mensual', 0);
end
$$;

-- Crea el MSI n (fila de fin_msi, id f8d0…n) como el rol actual, ligado a la tarjeta p_tarjeta_n. Devuelve su id.
create function pruebas.msi_nuevo(
  p_n int, p_libro uuid, p_tarjeta_n int, p_total bigint, p_via text default 'manual', p_pagadas smallint default 0,
  p_activo boolean default true, p_ligado boolean default true)
returns uuid
language sql
as $$
  insert into public.fin_msi (id, hogar_id, libro_id, deuda_id, tarjeta_deuda_id, cuenta_pasivo_id, fecha_compra, monto_total_centavos,
                              mensualidades, activo, via, pagadas_al_crear)
  values (('f8d00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid, 'b0000000-0000-4000-8000-000000000001', p_libro,
          ('f8c00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid,
          case when p_ligado then ('f8b00000-0000-4000-8000-' || lpad(p_tarjeta_n::text, 12, '0'))::uuid end,
          ('f8a00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid, '2026-12-09', p_total, 12, p_activo, p_via, p_pagadas)
  returning id
$$;
grant execute on function pruebas.msi_nuevo(int, uuid, int, bigint, text, smallint, boolean, boolean) to anon, authenticated, service_role;

-- Un MSI «en curso» ya existente (como la ficha importada): su saldo restante inicial es p_saldo. Como postgres.
create function pruebas.f_msi_curso(p_n int, p_libro uuid, p_tarjeta_n int, p_saldo bigint)
returns void
language plpgsql
as $$
begin
  perform pruebas.msi_previo(p_n, p_libro);
  perform pruebas.msi_nuevo(p_n, p_libro, p_tarjeta_n, p_saldo * 6, 'importacion');
  perform pruebas.mov('apertura', ('f8a00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid, pruebas.cuenta_sistema(p_libro, 'apertura'), p_saldo);
end
$$;

-- Cuántas filas de este escenario tiene fin_msi (como postgres, para no depender de la RLS; los ids del escenario empiezan con f8d0).
create function pruebas.n_msi() returns integer
language sql security definer set search_path = ''
as $$ select count(*)::int from public.fin_msi where id::text like 'f8d00000-%' $$;
grant execute on function pruebas.n_msi() to anon, authenticated, service_role;

select pruebas.como_postgres();

-- ================================================================= Escenario
-- LP = libro personal de Ana. Disponible = límite − saldo adeudado confirmado − compras pendientes − saldo restante de los MSI activos ligados.
-- T1  límite $10,000.00, saldo $3,000.00 y una compra pendiente de $1,000.00 → disponible $6,000.00 (600,000 centavos)
select pruebas.f_tarjeta(1, pruebas.libro_personal('ana@ejemplo.test'), 1000000, 300000);
select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000001', 'c2000000-0000-4000-8000-000000000001', 100000, 'pendiente');
select pruebas.msi_previo(101, pruebas.libro_personal('ana@ejemplo.test'));
-- T2  gemela de T1 (para probar el centavo de más sin consumir el disponible)
select pruebas.f_tarjeta(2, pruebas.libro_personal('ana@ejemplo.test'), 1000000, 300000);
select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000002', 'c2000000-0000-4000-8000-000000000001', 100000, 'pendiente');
select pruebas.msi_previo(102, pruebas.libro_personal('ana@ejemplo.test'));
select pruebas.msi_previo(1021, pruebas.libro_personal('ana@ejemplo.test'));
-- T3  sobregiro: saldo $11,000.00 con límite $10,000.00 (la apertura de un saldo inicial nunca se bloquea)
select pruebas.f_tarjeta(3, pruebas.libro_personal('ana@ejemplo.test'), 1000000, 1100000);
select pruebas.msi_previo(103, pruebas.libro_personal('ana@ejemplo.test'));
select pruebas.msi_previo(1031, pruebas.libro_personal('ana@ejemplo.test'));
-- T4  tarjeta sin límite capturado
select pruebas.f_tarjeta(4, pruebas.libro_personal('ana@ejemplo.test'), null, 300000);
select pruebas.msi_previo(104, pruebas.libro_personal('ana@ejemplo.test'));
-- T5  disponible de $100.00 (saldo $9,900.00) y un MSI de $500.00 que NO cabe, creado de varias maneras
select pruebas.f_tarjeta(5, pruebas.libro_personal('ana@ejemplo.test'), 1000000, 990000);
select pruebas.msi_previo(105, pruebas.libro_personal('ana@ejemplo.test'));
select pruebas.msi_previo(106, pruebas.libro_personal('ana@ejemplo.test'));
select pruebas.msi_previo(107, pruebas.libro_personal('ana@ejemplo.test'));
select pruebas.msi_previo(108, pruebas.libro_personal('ana@ejemplo.test'));
select pruebas.msi_previo(109, pruebas.libro_personal('ana@ejemplo.test'));
select pruebas.msi_previo(1091, pruebas.libro_personal('ana@ejemplo.test'));
-- T6  límite $10,000.00 sin saldo: MSI de la misma tanda (la cola sube los MSI antes que sus aperturas)
select pruebas.f_tarjeta(6, pruebas.libro_personal('ana@ejemplo.test'), 1000000, 0);
select pruebas.msi_previo(110, pruebas.libro_personal('ana@ejemplo.test'));
select pruebas.msi_previo(111, pruebas.libro_personal('ana@ejemplo.test'));
select pruebas.msi_previo(112, pruebas.libro_personal('ana@ejemplo.test'));
select pruebas.msi_previo(113, pruebas.libro_personal('ana@ejemplo.test'));
-- T7  otra igual, para ver que un MSI ya abierto no se cuenta dos veces
select pruebas.f_tarjeta(7, pruebas.libro_personal('ana@ejemplo.test'), 1000000, 0);
select pruebas.msi_previo(114, pruebas.libro_personal('ana@ejemplo.test'));
select pruebas.msi_previo(115, pruebas.libro_personal('ana@ejemplo.test'));
select pruebas.msi_previo(116, pruebas.libro_personal('ana@ejemplo.test'));
-- T8  tarjeta de la casa (libro compartido): límite $5,000.00, saldo $1,000.00 → disponible 400,000
select pruebas.f_tarjeta(8, 'f1000000-0000-4000-8000-000000000001', 500000, 100000);
select pruebas.msi_previo(120, 'f1000000-0000-4000-8000-000000000001');
select pruebas.msi_previo(121, 'f1000000-0000-4000-8000-000000000001');
-- T9 (compra) y T10 (MSI): gemelas con un MSI en curso, un saldo y una compra pendiente → disponible 450,000 en las dos
select pruebas.f_tarjeta(9, pruebas.libro_personal('ana@ejemplo.test'), 1000000, 300000);
select pruebas.f_msi_curso(130, pruebas.libro_personal('ana@ejemplo.test'), 9, 200000);
select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000009', 'c2000000-0000-4000-8000-000000000001', 50000, 'pendiente');
select pruebas.f_tarjeta(10, pruebas.libro_personal('ana@ejemplo.test'), 1000000, 300000);
select pruebas.f_msi_curso(131, pruebas.libro_personal('ana@ejemplo.test'), 10, 200000);
select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000010', 'c2000000-0000-4000-8000-000000000001', 50000, 'pendiente');
select pruebas.msi_previo(132, pruebas.libro_personal('ana@ejemplo.test'));
select pruebas.msi_previo(133, pruebas.libro_personal('ana@ejemplo.test'));
-- T11  para los ataques: disponible de $10,000.00 completo
select pruebas.f_tarjeta(11, pruebas.libro_personal('ana@ejemplo.test'), 1000000, 0);
select pruebas.msi_previo(140, pruebas.libro_personal('ana@ejemplo.test'));
select pruebas.msi_previo(141, pruebas.libro_personal('ana@ejemplo.test'));
select pruebas.msi_previo(142, pruebas.libro_personal('ana@ejemplo.test'));
select pruebas.msi_previo(143, pruebas.libro_personal('ana@ejemplo.test'));
select pruebas.msi_previo(144, pruebas.libro_personal('ana@ejemplo.test'));
select pruebas.msi_previo(145, pruebas.libro_personal('ana@ejemplo.test'));
select pruebas.msi_previo(146, pruebas.libro_personal('ana@ejemplo.test'));
select pruebas.msi_previo(147, pruebas.libro_personal('ana@ejemplo.test'));
select pruebas.msi_previo(148, pruebas.libro_personal('ana@ejemplo.test'));
select pruebas.msi_previo(149, pruebas.libro_personal('ana@ejemplo.test'));
select pruebas.msi_previo(150, pruebas.libro_personal('ana@ejemplo.test'));
select pruebas.msi_previo(151, pruebas.libro_personal('ana@ejemplo.test'));

-- ================================================================= 1. Estructura
select pruebas.ok(
  exists (select 1 from pg_trigger t where t.tgrelid = 'public.fin_msi'::regclass and t.tgname = 'fin_d_limite_tarjeta'
          and (t.tgtype & 2) = 2 and (t.tgtype & 4) = 4 and (t.tgtype & 1) = 1 and not (t.tgtype & 8 = 8) and not (t.tgtype & 16 = 16)),
  '1: fin_d_limite_tarjeta es un disparador BEFORE INSERT por fila sobre fin_msi');
select pruebas.ok(
  (select string_agg(t.tgname, ',' order by t.tgname) from pg_trigger t
    where t.tgrelid = 'public.fin_msi'::regclass and not t.tgisinternal and (t.tgtype & 2) = 2 and (t.tgtype & 4) = 4)
  = 'fin_a_una_vez,fin_b_validar,fin_d_limite_tarjeta',
  '1: corre después de la idempotencia (fin_a_) y de la validación de la clase (fin_b_)');
select pruebas.ok(
  (select p.prosecdef from pg_proc p where p.oid = 'public.fin_msi_limite_validar()'::regprocedure)
  and (select p.proconfig::text from pg_proc p where p.oid = 'public.fin_msi_limite_validar()'::regprocedure) like '%search_path=%',
  '1: la función es SECURITY DEFINER con search_path fijo');
select pruebas.ok(
  not has_function_privilege('authenticated', 'public.fin_msi_limite_validar()', 'EXECUTE')
  and not has_function_privilege('anon', 'public.fin_msi_limite_validar()', 'EXECUTE')
  and not has_function_privilege('service_role', 'public.fin_msi_limite_validar()', 'EXECUTE')
  and not has_function_privilege('authenticated', 'public.fin_limite_tarjeta_disponible(uuid)', 'EXECUTE')
  and not has_function_privilege('anon', 'public.fin_limite_tarjeta_disponible(uuid)', 'EXECUTE')
  and not has_function_privilege('service_role', 'public.fin_limite_tarjeta_disponible(uuid)', 'EXECUTE'),
  '1: ni el disparador ni la fórmula del disponible son llamables desde la API (no sirven de oráculo)');
select pruebas.ok(
  (select a.attnotnull and a.atthasdef and pg_get_expr(d.adbin, d.adrelid) like '%manual%'
     from pg_attribute a join pg_attrdef d on d.adrelid = a.attrelid and d.adnum = a.attnum
    where a.attrelid = 'public.fin_msi'::regclass and a.attname = 'via')
  and (select a.attnotnull and a.atthasdef and pg_get_expr(d.adbin, d.adrelid) = '0'
         from pg_attribute a join pg_attrdef d on d.adrelid = a.attrelid and d.adnum = a.attnum
        where a.attrelid = 'public.fin_msi'::regclass and a.attname = 'pagadas_al_crear'),
  '1: por omisión un MSI es nuevo (via manual, 0 pagadas): lo más estricto');
select pruebas.ok(
  (select bool_and(has_column_privilege('authenticated', 'public.fin_msi', c, 'INSERT') and has_column_privilege('authenticated', 'public.fin_msi', c, 'UPDATE')
                   and not has_column_privilege('anon', 'public.fin_msi', c, 'INSERT') and not has_column_privilege('anon', 'public.fin_msi', c, 'SELECT'))
     from unnest(array['via', 'pagadas_al_crear', 'monto_total_centavos', 'tarjeta_deuda_id', 'activo', 'mensualidades']) c)
  and has_column_privilege('authenticated', 'public.fin_msi', 'precio_contado_centavos', 'INSERT'),
  '1: el grant repite la lista completa de columnas (las de antes siguen y las dos nuevas se suman)');

-- ================================================================= 2. Cabe, cabe justo y no cabe por un centavo
select pruebas.igual(public.fin_limite_tarjeta_disponible('f8a00000-0000-4000-8000-000000000001'), 600000::bigint,
  '2: (control, como postgres) T1 tiene 600,000 disponibles: 1,000,000 − 300,000 de saldo − 100,000 pendiente');
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(pruebas.msi_nuevo(101, pruebas.libro_personal('ana@ejemplo.test'), 1, 600000) is not null,
  '2: un MSI de 600,000 (justo lo disponible) entra: igual pasa');
select pruebas.como_postgres();
select pruebas.igual(pruebas.n_msi(), 3, '2: quedó una fila más (además de los dos MSI en curso de T9 y T10)');
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$select pruebas.msi_nuevo(102, pruebas.libro_personal('ana@ejemplo.test'), 2, 600001)$$,
  '2: un MSI de 600,001 (un centavo de más) se rechaza con FN001', 'FN001');
select pruebas.como_postgres();
select pruebas.igual(pruebas.n_msi(), 3, '2: y no deja fila');
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(pruebas.msi_nuevo(1021, pruebas.libro_personal('ana@ejemplo.test'), 2, 599999) is not null,
  '2: uno de 599,999 (un centavo menos) entra');
-- El mensaje no lleva cifras ni nombres y el hint es el de las compras.
do $$
declare
  v_msg text; v_hint text; v_estado text;
begin
  begin
    perform pruebas.msi_nuevo(102, pruebas.libro_personal('ana@ejemplo.test'), 2, 999999999);
  exception when others then
    get stacked diagnostics v_msg = message_text, v_hint = pg_exception_hint, v_estado = returned_sqlstate;
  end;
  perform pruebas.igual(v_estado, 'FN001', '2: el estado del rechazo es FN001 (el mismo que el de las compras)');
  perform pruebas.igual(v_msg, 'limite_tarjeta_excedido', '2: el mensaje es solo la clave, sin cifras ni nombres');
  perform pruebas.igual(v_hint, 'Esta compra supera lo disponible de la tarjeta. Registra un abono primero.', '2: el hint es el de las compras');
  perform pruebas.ok(v_msg !~ '[0-9$]' and v_hint !~ '[0-9$]', '2: ni el mensaje ni el hint llevan dígitos ni «$»');
end
$$;

-- ================================================================= 3. Sobregiro
select pruebas.como_postgres();
select pruebas.igual(public.fin_limite_tarjeta_disponible('f8a00000-0000-4000-8000-000000000003'), -100000::bigint,
  '3: (control) la tarjeta sobregirada tiene −100,000 disponibles (la apertura de un saldo inicial no se bloquea)');
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$select pruebas.msi_nuevo(103, pruebas.libro_personal('ana@ejemplo.test'), 3, 1)$$,
  '3: con la tarjeta en sobregiro ningún MSI nuevo entra, ni de un centavo', 'FN001');
select pruebas.falla($$select pruebas.msi_nuevo(1031, pruebas.libro_personal('ana@ejemplo.test'), 3, 100000)$$,
  '3: ni uno del tamaño del sobregiro', 'FN001');

-- ================================================================= 4. Excepciones: pasan sin tocarse
select pruebas.ok(pruebas.msi_nuevo(104, pruebas.libro_personal('ana@ejemplo.test'), 4, 99999999) is not null,
  '4: una tarjeta sin límite capturado no bloquea un MSI (no hay contra qué comparar)');
select pruebas.ok(pruebas.msi_nuevo(105, pruebas.libro_personal('ana@ejemplo.test'), 5, 50000, p_ligado => false) is not null,
  '4: un MSI sin tarjeta ligada pasa (no ocupa el límite de ninguna)');
select pruebas.ok(pruebas.msi_nuevo(106, pruebas.libro_personal('ana@ejemplo.test'), 5, 50000, p_activo => false) is not null,
  '4: un MSI inactivo pasa');
select pruebas.ok(pruebas.msi_nuevo(107, pruebas.libro_personal('ana@ejemplo.test'), 5, 50000, p_via => 'importacion') is not null,
  '4: un MSI de una ficha importada (via importacion) pasa: es historia');
select pruebas.ok(pruebas.msi_nuevo(108, pruebas.libro_personal('ana@ejemplo.test'), 5, 50000, p_pagadas => 2::smallint) is not null,
  '4: un MSI en curso (mensualidades ya pagadas) pasa');
select pruebas.falla($$select pruebas.msi_nuevo(109, pruebas.libro_personal('ana@ejemplo.test'), 5, 50000)$$,
  '4: (control) el mismo MSI creado como nuevo y activo, que no cabe, sí se rechaza', 'FN001');
select pruebas.falla($$select pruebas.msi_nuevo(1091, pruebas.libro_personal('ana@ejemplo.test'), 5, 50000, p_via => 'otro')$$,
  '4: la vía solo es manual o importacion', '23514');
select pruebas.falla($$select pruebas.msi_nuevo(1091, pruebas.libro_personal('ana@ejemplo.test'), 5, 50000, p_pagadas => 13::smallint)$$,
  '4: las pagadas al crear no pasan de las mensualidades (12)', '23514');
-- Un cliente que no manda las columnas nuevas (la app de hoy) queda en lo estricto: nuevo y a revisar.
select pruebas.falla($$insert into public.fin_msi (id, hogar_id, libro_id, deuda_id, tarjeta_deuda_id, cuenta_pasivo_id, fecha_compra,
    monto_total_centavos, mensualidades, activo)
  values ('f8d00000-0000-4000-8000-000000001091', 'b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
          'f8c00000-0000-4000-8000-000000001091', 'f8b00000-0000-4000-8000-000000000005', 'f8a00000-0000-4000-8000-000000001091',
          '2026-12-09', 50000, 12, true)$$,
  '4: sin via ni pagadas (como la app de hoy) un MSI que no cabe se rechaza: por omisión es nuevo', 'FN001');
select pruebas.como_postgres();
select pruebas.igual(pruebas.n_msi(), 9, '4: solo quedaron las filas que debían (T1, T2 con un centavo menos, T4 y los cuatro de T5 que pasan)');

-- ================================================================= 5. Misma tanda: la cola sube los MSI antes que sus aperturas
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(pruebas.msi_nuevo(110, pruebas.libro_personal('ana@ejemplo.test'), 6, 600000) is not null,
  '5: el primer MSI de la tanda (600,000 con 1,000,000 disponibles) entra');
select pruebas.falla($$select pruebas.msi_nuevo(111, pruebas.libro_personal('ana@ejemplo.test'), 6, 500000)$$,
  '5: el segundo de 500,000 no cabe aunque la apertura del primero todavía no llegó (600,000 + 500,000 > 1,000,000)', 'FN001');
select pruebas.ok(pruebas.msi_nuevo(112, pruebas.libro_personal('ana@ejemplo.test'), 6, 400000) is not null,
  '5: uno de 400,000 sí (600,000 + 400,000 es justo el límite)');
select pruebas.falla($$select pruebas.msi_nuevo(113, pruebas.libro_personal('ana@ejemplo.test'), 6, 1)$$,
  '5: y ya no cabe ni un centavo', 'FN001');
-- Llegan las aperturas (nivel 5 de la cola): el saldo restante pasa a contarse por la fórmula y no se cuenta dos veces.
select pruebas.como_postgres();
select pruebas.mov('apertura', 'f8a00000-0000-4000-8000-000000000110', pruebas.cuenta_sistema(pruebas.libro_personal('ana@ejemplo.test'), 'apertura'), 600000);
select pruebas.igual(public.fin_limite_tarjeta_disponible('f8a00000-0000-4000-8000-000000000006'), 0::bigint,
  '5: (control) con la apertura del primero (600,000, ya contada por su saldo restante) y el segundo aún sin apertura (400,000 declarados) no queda nada: no se cuenta dos veces');
select pruebas.mov('apertura', 'f8a00000-0000-4000-8000-000000000112', pruebas.cuenta_sistema(pruebas.libro_personal('ana@ejemplo.test'), 'apertura'), 400000);
select pruebas.igual(public.fin_limite_tarjeta_disponible('f8a00000-0000-4000-8000-000000000006'), 0::bigint,
  '5: (control) con las dos aperturas no queda nada');
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$select pruebas.msi_nuevo(113, pruebas.libro_personal('ana@ejemplo.test'), 6, 1)$$,
  '5: sigue sin caber un centavo con las aperturas ya registradas', 'FN001');
-- Un MSI ya abierto no se cuenta dos veces: 600,000 abierto + 400,000 nuevo cabe justo en 1,000,000.
select pruebas.ok(pruebas.msi_nuevo(114, pruebas.libro_personal('ana@ejemplo.test'), 7, 600000) is not null, '5: (T7) el primero entra');
select pruebas.como_postgres();
select pruebas.mov('apertura', 'f8a00000-0000-4000-8000-000000000114', pruebas.cuenta_sistema(pruebas.libro_personal('ana@ejemplo.test'), 'apertura'), 600000);
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(pruebas.msi_nuevo(115, pruebas.libro_personal('ana@ejemplo.test'), 7, 400000) is not null,
  '5: con el primero ya abierto, uno de 400,000 cabe justo (no se descuenta dos veces)');
select pruebas.falla($$select pruebas.msi_nuevo(116, pruebas.libro_personal('ana@ejemplo.test'), 7, 1)$$,
  '5: y entonces ya no cabe un centavo (el segundo aún sin apertura cuenta)', 'FN001');

-- Una compra con la tarjeta que llega en el hueco entre un MSI y su apertura (otro dispositivo) también ve lo declarado por el MSI.
select pruebas.como_postgres();
select pruebas.f_tarjeta(12, pruebas.libro_personal('ana@ejemplo.test'), 1000000, 0);
select pruebas.msi_previo(117, pruebas.libro_personal('ana@ejemplo.test'));
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(pruebas.msi_nuevo(117, pruebas.libro_personal('ana@ejemplo.test'), 12, 700000) is not null, '5: (T12) un MSI de 700,000 entra, sin apertura todavía');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000012', 'c2000000-0000-4000-8000-000000000001', 300001)$$,
  '5: una compra de 300,001 que llega en el hueco antes de la apertura se rechaza (700,000 declarados + 300,001 > 1,000,000)', 'FN001');
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000012', 'c2000000-0000-4000-8000-000000000001', 300000) is not null,
  '5: una de 300,000 (justo lo que queda) entra');

-- ================================================================= 6. Reenvío por la cola
select pruebas.igual(pruebas.afecta($$insert into public.fin_msi (id, hogar_id, libro_id, deuda_id, tarjeta_deuda_id, cuenta_pasivo_id,
    fecha_compra, monto_total_centavos, mensualidades, activo, via, pagadas_al_crear)
  values ('f8d00000-0000-4000-8000-000000000101', 'b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
          'f8c00000-0000-4000-8000-000000000101', 'f8b00000-0000-4000-8000-000000000001', 'f8a00000-0000-4000-8000-000000000101',
          '2026-12-09', 600000, 12, true, 'manual', 0)$$), 0,
  '6: reenviar el mismo MSI (mismo id y contenido) no inserta nada ni falla (aunque la tarjeta ya no tenga disponible)');
select pruebas.falla($$insert into public.fin_msi (id, hogar_id, libro_id, deuda_id, tarjeta_deuda_id, cuenta_pasivo_id,
    fecha_compra, monto_total_centavos, mensualidades, activo, via, pagadas_al_crear)
  values ('f8d00000-0000-4000-8000-000000000101', 'b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
          'f8c00000-0000-4000-8000-000000000101', 'f8b00000-0000-4000-8000-000000000001', 'f8a00000-0000-4000-8000-000000000101',
          '2026-12-09', 900000, 12, true, 'manual', 0)$$,
  '6: el mismo id con otro total no se acepta por la puerta de insertar (llave primaria): 23505', '23505');
select pruebas.como_postgres();
select pruebas.igual((select m.monto_total_centavos from public.fin_msi m where m.id = 'f8d00000-0000-4000-8000-000000000101'), 600000::bigint,
  '6: el MSI conserva su total');

-- ================================================================= 7. Libro compartido (la casa)
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$select pruebas.msi_nuevo(120, 'f1000000-0000-4000-8000-000000000001', 8, 400001)$$,
  '7: Ana, en la tarjeta de la casa, no pasa un centavo del disponible (400,000)', 'FN001');
select pruebas.ok(pruebas.msi_nuevo(120, 'f1000000-0000-4000-8000-000000000001', 8, 400000) is not null,
  '7: y 400,000 entra justo');
select pruebas.como('alex@ejemplo.test');
select pruebas.falla($$select pruebas.msi_nuevo(121, 'f1000000-0000-4000-8000-000000000001', 8, 1)$$,
  '7: Alex (otro miembro) ve el mismo disponible: ya no cabe nada', 'FN001');

-- ================================================================= 8. Lo mismo que las compras: un solo disponible
select pruebas.como_postgres();
select pruebas.igual(public.fin_limite_tarjeta_disponible('f8a00000-0000-4000-8000-000000000009'), 450000::bigint,
  '8: (T9) 1,000,000 − 300,000 de saldo − 200,000 de MSI en curso − 50,000 pendientes = 450,000');
select pruebas.igual(public.fin_limite_tarjeta_disponible('f8a00000-0000-4000-8000-000000000010'), 450000::bigint, '8: (T10) lo mismo');
select pruebas.igual(public.fin_limite_tarjeta_disponible('f8a00000-0000-4000-8000-000000000004'), null::bigint, '8: sin límite no hay disponible (nulo)');
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$select pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000009', 'c2000000-0000-4000-8000-000000000001', 450001)$$,
  '8: una compra de 450,001 con la tarjeta T9 se rechaza (FN001)', 'FN001');
select pruebas.ok(pruebas.mov('gasto', 'f8a00000-0000-4000-8000-000000000009', 'c2000000-0000-4000-8000-000000000001', 450000) is not null,
  '8: una de 450,000 pasa');
select pruebas.falla($$select pruebas.msi_nuevo(132, pruebas.libro_personal('ana@ejemplo.test'), 10, 450001)$$,
  '8: un MSI de 450,001 con la gemela T10 se rechaza con el mismo código', 'FN001');
select pruebas.ok(pruebas.msi_nuevo(133, pruebas.libro_personal('ana@ejemplo.test'), 10, 450000) is not null,
  '8: y uno de 450,000 pasa: mismo disponible, mismas excepciones');

-- ================================================================= 9. Los ataques de siempre: sin permiso, 42501 igual quepa o no
-- Ana administra su libro; los demás no. Con la tarjeta T11 (disponible 1,000,000): un MSI que cabe (100) y uno que no (2,000,000).
select pruebas.como('alex@ejemplo.test');
select pruebas.falla($$select pruebas.msi_nuevo(140, pruebas.libro_personal('ana@ejemplo.test'), 11, 100)$$,
  '9: la pareja no crea un MSI en el libro personal de Ana, aunque cupiera', '42501');
select pruebas.falla($$select pruebas.msi_nuevo(141, pruebas.libro_personal('ana@ejemplo.test'), 11, 2000000)$$,
  '9: y si no cupiera da el MISMO 42501 (sin oráculo del disponible)', '42501');
select pruebas.como('diana@ejemplo.test');
select pruebas.falla($$select pruebas.msi_nuevo(142, pruebas.libro_personal('ana@ejemplo.test'), 11, 100)$$, '9: la cuidadora no, aunque cupiera', '42501');
select pruebas.falla($$select pruebas.msi_nuevo(143, pruebas.libro_personal('ana@ejemplo.test'), 11, 2000000)$$, '9: ni si no cupiera (mismo 42501)', '42501');
select pruebas.como('carla@ejemplo.test');
select pruebas.falla($$select pruebas.msi_nuevo(144, pruebas.libro_personal('ana@ejemplo.test'), 11, 100)$$, '9: la familiar no, aunque cupiera', '42501');
select pruebas.falla($$select pruebas.msi_nuevo(145, pruebas.libro_personal('ana@ejemplo.test'), 11, 2000000)$$, '9: ni si no cupiera (mismo 42501)', '42501');
select pruebas.falla($$select pruebas.msi_nuevo(144, 'f1000000-0000-4000-8000-000000000001', 8, 100)$$, '9: ni siquiera en el libro de la casa', '42501');
select pruebas.como('casa@ejemplo.test');
select pruebas.falla($$select pruebas.msi_nuevo(146, pruebas.libro_personal('ana@ejemplo.test'), 11, 100)$$, '9: la cuenta Casa no, aunque cupiera', '42501');
select pruebas.falla($$select pruebas.msi_nuevo(147, pruebas.libro_personal('ana@ejemplo.test'), 11, 2000000)$$, '9: ni si no cupiera (mismo 42501)', '42501');
select pruebas.como('marta@ejemplo.test');
select public.fin_registrar_consulta_maestra(pruebas.libro_personal('ana@ejemplo.test'));
select pruebas.falla($$select pruebas.msi_nuevo(148, pruebas.libro_personal('ana@ejemplo.test'), 11, 100)$$,
  '9: la cuenta maestra (solo lectura, con consulta vigente) no, aunque cupiera', '42501');
select pruebas.falla($$select pruebas.msi_nuevo(149, pruebas.libro_personal('ana@ejemplo.test'), 11, 2000000)$$, '9: ni si no cupiera (mismo 42501)', '42501');
select pruebas.como('elena@ejemplo.test');
select pruebas.falla($$select pruebas.msi_nuevo(150, pruebas.libro_personal('ana@ejemplo.test'), 11, 100)$$, '9: la dueña de otro hogar no, aunque cupiera', '42501');
select pruebas.falla($$select pruebas.msi_nuevo(151, pruebas.libro_personal('ana@ejemplo.test'), 11, 2000000)$$, '9: ni si no cupiera (mismo 42501)', '42501');
select pruebas.como_anon();
select pruebas.falla($$select pruebas.msi_nuevo(140, pruebas.libro_personal('ana@ejemplo.test'), 11, 100)$$, '9: sin sesión (anon) no, aunque cupiera', '42501');
select pruebas.falla($$select pruebas.msi_nuevo(141, pruebas.libro_personal('ana@ejemplo.test'), 11, 2000000)$$, '9: ni si no cupiera (mismo 42501)', '42501');
select pruebas.como_anon(gen_random_uuid());
select pruebas.falla($$select pruebas.msi_nuevo(140, pruebas.libro_personal('ana@ejemplo.test'), 11, 2000000)$$, '9: ni con un sub falso', '42501');
select pruebas.como_postgres();
select pruebas.igual((select count(*)::int from public.fin_msi where id::text between 'f8d00000-0000-4000-8000-000000000140' and 'f8d00000-0000-4000-8000-000000000151'), 0,
  '9: ningún ataque dejó filas (ninguno de los MSI 140 a 151 existe)');

-- ================================================================= 10. El servicio y el dueño de la tabla también quedan bajo la regla
select pruebas.como_servicio();
select pruebas.falla($$select pruebas.msi_nuevo(140, pruebas.libro_personal('ana@ejemplo.test'), 11, 1000001)$$,
  '10: service_role no se salta el límite (FN001: 1,000,001 con 1,000,000 disponibles)', 'FN001');
select pruebas.ok(pruebas.msi_nuevo(140, pruebas.libro_personal('ana@ejemplo.test'), 11, 1000000) is not null,
  '10: y lo que cabe, justo, entra');
select pruebas.como_postgres();
select pruebas.falla($$select pruebas.msi_nuevo(141, pruebas.libro_personal('ana@ejemplo.test'), 11, 1)$$,
  '10: tampoco el dueño de la tabla (postgres): ya no queda nada en T11', 'FN001');

rollback;
