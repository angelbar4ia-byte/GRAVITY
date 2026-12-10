-- Crear una compra a meses en UNA transacción: fin_msi_crear (migración 20261171000000_finanzas_msi_crear_atomico.sql)
-- Cuentas del seed: Ana dueña (su libro personal), Alex pareja, Carla familiar, Diana cuidadora, Casa («Hogar», tablet pública),
-- Marta maestra, Elena de otro hogar. Cifras en centavos, tarjetas y comercios INVENTADOS.
begin;

-- ------------------------------------------------------------------- ayudantes (se deshacen con el rollback)
-- Los ids del escenario: cuenta f7a0…n, tarjeta (deuda) f7b0…n, deuda del MSI f7c0…n, ficha f7d0…n, apertura f7e0…n.
create function pruebas.i(p_pref text, p_n int) returns uuid language sql immutable
as $$ select (rpad(p_pref, 8, '0') || '-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid $$;

create function pruebas.j_cuenta(p_n int) returns jsonb language sql stable
as $$ select jsonb_build_object('id', pruebas.i('f7a', p_n), 'hogar_id', 'b0000000-0000-4000-8000-000000000001',
        'libro_id', current_setting('ps.libro'), 'nombre', 'MSI de prueba ' || p_n, 'tipo', 'prestamo') $$;

create function pruebas.j_deuda(p_n int, p_total bigint default 600000) returns jsonb language sql stable
as $$ select jsonb_build_object('id', pruebas.i('f7c', p_n), 'hogar_id', 'b0000000-0000-4000-8000-000000000001',
        'libro_id', current_setting('ps.libro'), 'nombre', 'MSI ' || p_n, 'tipo', 'msi', 'clase', 'msi',
        'cuenta_pasivo_id', pruebas.i('f7a', p_n), 'abono_centavos', 50000, 'frecuencia', 'mensual', 'tasa_anual_pb', 0,
        'acreedor', 'Tienda ' || p_n, 'monto_original_centavos', p_total) $$;

create function pruebas.j_msi(p_n int, p_tarjeta int, p_total bigint default 600000, p_via text default 'manual', p_pagadas int default 0,
                              p_meses int default 12)
returns jsonb language sql stable
as $$ select jsonb_build_object('id', pruebas.i('f7d', p_n), 'hogar_id', 'b0000000-0000-4000-8000-000000000001',
        'libro_id', current_setting('ps.libro'), 'deuda_id', pruebas.i('f7c', p_n), 'cuenta_pasivo_id', pruebas.i('f7a', p_n),
        'tarjeta_deuda_id', case when p_tarjeta is null then null else pruebas.i('f7b', p_tarjeta) end,
        'comercio', 'Tienda ' || p_n, 'fecha_compra', '2026-12-09', 'monto_total_centavos', p_total, 'mensualidades', p_meses,
        'activo', true, 'via', p_via, 'pagadas_al_crear', p_pagadas) $$;

create function pruebas.j_apertura(p_n int, p_monto bigint default 600000) returns jsonb language plpgsql stable
as $$
begin
  return jsonb_build_object('id', pruebas.i('f7e', p_n), 'hogar_id', 'b0000000-0000-4000-8000-000000000001', 'tipo', 'apertura',
        'fecha', '2026-12-09', 'registrado_en', '2026-12-09T12:00:00-06:00',
        'cuenta_origen_id', pruebas.i('f7a', p_n), 'cuenta_destino_id', current_setting('ps.apertura'),
        'monto_centavos', p_monto, 'realizado_por', public.persona_actual(), 'registrado_por', public.persona_actual(),
        'via', 'manual', 'estado_inicial', 'confirmado');
end
$$;

-- Crea el MSI n completo (cuenta, deuda, ficha y apertura) con la función. Devuelve el resultado.
create function pruebas.crear(p_n int, p_tarjeta int, p_total bigint default 600000, p_via text default 'manual', p_pagadas int default 0)
returns jsonb language sql
as $$ select public.fin_msi_crear(pruebas.j_cuenta(p_n), pruebas.j_deuda(p_n, p_total), pruebas.j_msi(p_n, p_tarjeta, p_total, p_via, p_pagadas),
                                  pruebas.j_apertura(p_n, p_total)) $$;

-- Cuántas piezas del MSI n hay (como postgres, sin depender de la RLS): cuenta, deuda, ficha y apertura, como texto «c d f a».
create function pruebas.piezas(p_n int) returns text language sql security definer set search_path = ''
as $$ select (select count(*) from public.fin_cuentas where id = pruebas.i('f7a', p_n))::text || ' '
          || (select count(*) from public.fin_deudas where id = pruebas.i('f7c', p_n))::text || ' '
          || (select count(*) from public.fin_msi where id = pruebas.i('f7d', p_n))::text || ' '
          || (select count(*) from public.fin_movimientos where id = pruebas.i('f7e', p_n))::text $$;

grant execute on function pruebas.i(text, int), pruebas.j_cuenta(int), pruebas.j_deuda(int, bigint),
  pruebas.j_msi(int, int, bigint, text, int, int), pruebas.j_apertura(int, bigint), pruebas.crear(int, int, bigint, text, int),
  pruebas.piezas(int) to anon, authenticated, service_role;

-- Una tarjeta de Ana con su deuda de clase tarjeta (cuenta f7a0…n, deuda f7b0…n) y límite. Como postgres.
create function pruebas.f_tarjeta(p_n int, p_limite bigint, p_saldo bigint default 0) returns void language plpgsql
as $$
declare
  v_libro uuid := current_setting('ps.libro')::uuid;
  v_cuenta uuid := ('f7f00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid;
begin
  insert into public.fin_cuentas (id, hogar_id, libro_id, nombre, tipo, limite_centavos)
  values (v_cuenta, 'b0000000-0000-4000-8000-000000000001', v_libro, 'Tarjeta de prueba ' || p_n, 'tarjeta', p_limite);
  insert into public.fin_deudas (id, hogar_id, libro_id, nombre, tipo, clase, cuenta_pasivo_id, abono_centavos, frecuencia, tasa_anual_pb)
  values (pruebas.i('f7b', p_n), 'b0000000-0000-4000-8000-000000000001', v_libro, 'Deuda de la tarjeta ' || p_n, 'con_costo', 'tarjeta',
          v_cuenta, 1000, 'mensual', 4500);
  if p_saldo > 0 then
    insert into public.fin_movimientos (id, hogar_id, tipo, fecha, registrado_en, cuenta_origen_id, cuenta_destino_id, monto_centavos,
                                        via, estado_inicial, realizado_por, registrado_por)
    values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', 'apertura', '2026-12-09', '2026-12-09 12:00-06', v_cuenta,
            current_setting('ps.apertura')::uuid, p_saldo, 'manual', 'confirmado',
            pruebas.id_persona('ana@ejemplo.test'), pruebas.id_persona('ana@ejemplo.test'));
  end if;
end
$$;

select pruebas.como_postgres();
select set_config('ps.libro', pruebas.libro_personal('ana@ejemplo.test')::text, true);
select set_config('ps.apertura', pruebas.cuenta_sistema(pruebas.libro_personal('ana@ejemplo.test'), 'apertura')::text, true);

-- ---------------------------------------------------------------- estructura y privilegios
select pruebas.ok(has_function_privilege('authenticated', 'public.fin_msi_crear(jsonb, jsonb, jsonb, jsonb)', 'execute')
  and not has_function_privilege('anon', 'public.fin_msi_crear(jsonb, jsonb, jsonb, jsonb)', 'execute')
  and not has_function_privilege('service_role', 'public.fin_msi_crear(jsonb, jsonb, jsonb, jsonb)', 'execute'),
  'fin_msi_crear: authenticated sí; anon y service_role no');
select pruebas.ok(not (select p.prosecdef from pg_proc p where p.oid = 'public.fin_msi_crear(jsonb, jsonb, jsonb, jsonb)'::regprocedure),
  'Es SECURITY INVOKER: no escala privilegios, cada inserción es de quien llama');
select pruebas.ok((select p.proconfig @> array['search_path=""'] from pg_proc p where p.oid = 'public.fin_msi_crear(jsonb, jsonb, jsonb, jsonb)'::regprocedure),
  'Con search_path vacío');

-- Tarjetas: T1 límite $10,000.00 sin saldo; T2 igual (para el escenario del centavo de más); T3 sin límite
select pruebas.f_tarjeta(1, 1000000);
select pruebas.f_tarjeta(2, 1000000);
select pruebas.f_tarjeta(3, null);

-- ---------------------------------------------------------------- camino feliz
select pruebas.como('ana@ejemplo.test');
select pruebas.ok((pruebas.crear(1, 1, 600000) ->> 'ya_estaba') = 'false', 'Ana crea un MSI de $6,000.00 con la tarjeta de $10,000.00: ya_estaba = false');
select pruebas.igual(pruebas.piezas(1), '1 1 1 1', 'Quedan la cuenta, la deuda, la ficha y la apertura (una de cada una)');
select pruebas.ok((select s.via = 'manual' and s.pagadas_al_crear = 0 and s.tarjeta_deuda_id = pruebas.i('f7b', 1) and s.activo
                     from public.fin_msi s where s.id = pruebas.i('f7d', 1)), 'La ficha guarda via, pagadas_al_crear y la tarjeta ligada');
select pruebas.ok((select d.clase = 'msi' and d.cuenta_pasivo_id = pruebas.i('f7a', 1) from public.fin_deudas d where d.id = pruebas.i('f7c', 1)),
  'La deuda es de clase msi y usa la cuenta pasivo propia');
select pruebas.ok((select c.creada_por = public.persona_actual() from public.fin_cuentas c where c.id = pruebas.i('f7a', 1)),
  'Los valores por omisión del servidor siguen aplicando (creada_por es Ana)');
select pruebas.ok((select (pruebas.crear(1, 1, 600000) ->> 'ya_estaba') = 'true'), 'Repetir con los mismos ids: ya_estaba = true');
select pruebas.igual(pruebas.piezas(1), '1 1 1 1', 'y no duplica nada');
select pruebas.ok((public.fin_msi_crear(pruebas.j_cuenta(1), pruebas.j_deuda(1), pruebas.j_msi(1, 1)) ->> 'ya_estaba') = 'true',
  'Repetir sin la apertura también es ya_estaba (la ficha manda)');
select pruebas.falla($$select public.fin_msi_crear(pruebas.j_cuenta(1), pruebas.j_deuda(1), pruebas.j_msi(1, 1, 700000), pruebas.j_apertura(1))$$,
  'Mismos ids con otro total: 23505', '23505');
select pruebas.falla($$select public.fin_msi_crear(pruebas.j_cuenta(1), pruebas.j_deuda(1), pruebas.j_msi(1, 1, 600000, 'manual', 0, 24), pruebas.j_apertura(1))$$,
  'Mismos ids con otras mensualidades: 23505', '23505');
select pruebas.igual(pruebas.piezas(1), '1 1 1 1', 'Lo rechazado no deja nada nuevo');

-- Reenvío de la cola DESPUÉS de dar de baja el MSI: la ficha ya cambió (activo = false) y aun así es «ya estaba», no un 23505
select pruebas.ok((pruebas.crear(12, null, 200000) ->> 'ya_estaba') = 'false', 'Se crea un MSI de $2,000.00 para darlo de baja');
select pruebas.ok((public.fin_msi_dar_de_baja(pruebas.i('f7d', 12), 'Prueba de la baja') ->> 'msi_id') = pruebas.i('f7d', 12)::text, 'Ana lo da de baja');
select pruebas.ok(not (select s.activo from public.fin_msi s where s.id = pruebas.i('f7d', 12)), 'La ficha quedó inactiva');
select pruebas.ok((pruebas.crear(12, null, 200000) ->> 'ya_estaba') = 'true', 'El reenvío de la cola tras la baja devuelve ya_estaba = true y no un error');
select pruebas.igual(pruebas.piezas(12), '1 1 1 1', 'sin duplicar ni reabrir nada');

-- Sin apertura (la mandan nula o ausente)
select pruebas.ok((public.fin_msi_crear(pruebas.j_cuenta(10), pruebas.j_deuda(10), pruebas.j_msi(10, null, 600000), null) ->> 'ya_estaba') = 'false',
  'Sin apertura y sin tarjeta ligada: se crea');
select pruebas.igual(pruebas.piezas(10), '1 1 1 0', 'cuenta, deuda y ficha, sin apertura');
select pruebas.ok((public.fin_msi_crear(pruebas.j_cuenta(11), pruebas.j_deuda(11), pruebas.j_msi(11, null, 600000), 'null'::jsonb) ->> 'ya_estaba') = 'false',
  'Una apertura JSON null equivale a ausente');

-- ---------------------------------------------------------------- el límite de la tarjeta manda y deshace TODO
-- T1 ya tiene un MSI de $6,000.00 de $10,000.00: quedan $4,000.00
select pruebas.falla($$select pruebas.crear(2, 1, 600000)$$, 'Otro MSI de $6,000.00 no cabe: FN001', 'FN001');
select pruebas.igual(pruebas.piezas(2), '0 0 0 0', 'FN001 deshace todo: ni cuenta, ni deuda, ni ficha, ni apertura huérfanas');
select pruebas.falla($$select pruebas.crear(3, 1, 400001)$$, 'Un centavo más de lo disponible: FN001', 'FN001');
select pruebas.igual(pruebas.piezas(3), '0 0 0 0', 'sin restos');
select pruebas.ok((pruebas.crear(4, 1, 400000) ->> 'ya_estaba') = 'false', 'Igual al disponible sí cabe');
select pruebas.igual(pruebas.piezas(4), '1 1 1 1', 'con sus cuatro piezas');
select pruebas.falla($$select pruebas.crear(5, 1, 1)$$, 'Con la tarjeta llena ni un centavo: FN001', 'FN001');
select pruebas.igual(pruebas.piezas(5), '0 0 0 0', 'sin restos');
select pruebas.ok((pruebas.crear(6, 1, 5000000, 'importacion') ->> 'ya_estaba') = 'false', 'Un MSI importado (historia) no se bloquea por el límite');
select pruebas.ok((pruebas.crear(7, 1, 5000000, 'manual', 3) ->> 'ya_estaba') = 'false', 'ni uno en curso (con mensualidades ya pagadas)');
select pruebas.ok((pruebas.crear(8, null, 9000000) ->> 'ya_estaba') = 'false', 'ni uno sin tarjeta ligada');
select pruebas.ok((pruebas.crear(9, 3, 9000000) ->> 'ya_estaba') = 'false', 'ni con una tarjeta sin límite capturado');
-- Se rechaza igual por el camino de siempre (el mismo error que por separado)
select pruebas.falla($$insert into public.fin_msi (id, hogar_id, libro_id, deuda_id, tarjeta_deuda_id, cuenta_pasivo_id, fecha_compra, monto_total_centavos, mensualidades, via, pagadas_al_crear)
  values (pruebas.i('f7d', 40), 'b0000000-0000-4000-8000-000000000001', current_setting('ps.libro')::uuid, pruebas.i('f7c', 10), pruebas.i('f7b', 1), pruebas.i('f7a', 10), '2026-12-09', 100, 12, 'manual', 0)$$,
  'La ficha suelta también da FN001 (el disparador sigue siendo el mismo)', 'FN001');

-- ---------------------------------------------------------------- restricciones de cada pieza: 23514 y compañía deshacen todo
select pruebas.falla($$select public.fin_msi_crear(pruebas.j_cuenta(20), pruebas.j_deuda(20), pruebas.j_msi(20, 2, 600000, 'manual', 0, 1), pruebas.j_apertura(20))$$,
  'Una sola mensualidad: 23514 de la ficha', '23514');
select pruebas.igual(pruebas.piezas(20), '0 0 0 0', 'y no deja cuenta ni deuda');
select pruebas.falla($$select public.fin_msi_crear(pruebas.j_cuenta(21), pruebas.j_deuda(21), pruebas.j_msi(21, 2, 600000, 'manual', 13, 12), pruebas.j_apertura(21))$$,
  'Más pagadas que mensualidades: 23514', '23514');
select pruebas.igual(pruebas.piezas(21), '0 0 0 0', 'sin restos');
select pruebas.falla($$select public.fin_msi_crear(pruebas.j_cuenta(22), pruebas.j_deuda(22), pruebas.j_msi(22, 2, 0), pruebas.j_apertura(22, 100))$$,
  'Un total de cero: 23514', '23514');
select pruebas.igual(pruebas.piezas(22), '0 0 0 0', 'sin restos');
select pruebas.falla($$select public.fin_msi_crear(pruebas.j_cuenta(23) || '{"tipo": "efectivo"}', pruebas.j_deuda(23), pruebas.j_msi(23, 2), pruebas.j_apertura(23))$$,
  'La cuenta de un MSI no puede ser de otro tipo (fin_msi_validar): 22023', '22023');
select pruebas.igual(pruebas.piezas(23), '0 0 0 0', 'sin restos');
select pruebas.falla($$select public.fin_msi_crear(pruebas.j_cuenta(24), pruebas.j_deuda(24), pruebas.j_msi(24, 2) || jsonb_build_object('tarjeta_deuda_id', pruebas.i('f7c', 10)), pruebas.j_apertura(24))$$,
  'La «tarjeta» de un MSI es una deuda de clase tarjeta: 22023', '22023');
select pruebas.igual(pruebas.piezas(24), '0 0 0 0', 'sin restos');
select pruebas.falla($$select public.fin_msi_crear(pruebas.j_cuenta(25), pruebas.j_deuda(25) || '{"clase": "credito"}', pruebas.j_msi(25, 2), pruebas.j_apertura(25))$$,
  'Una deuda de tipo msi con otra clase: 23514 de la deuda', '23514');
select pruebas.igual(pruebas.piezas(25), '0 0 0 0', 'sin restos');
select pruebas.falla($$select public.fin_msi_crear(pruebas.j_cuenta(26), pruebas.j_deuda(26), pruebas.j_msi(26, 2), pruebas.j_apertura(26) || '{"monto_centavos": 0}')$$,
  'Una apertura de cero: 23514', '23514');
select pruebas.igual(pruebas.piezas(26), '0 0 0 0', 'La apertura que falla deshace también la cuenta, la deuda y la ficha');

-- ---------------------------------------------------------------- coherencia y forma (22023, antes de escribir)
select pruebas.falla($$select public.fin_msi_crear(pruebas.j_cuenta(30), pruebas.j_deuda(30), pruebas.j_msi(31, 2), pruebas.j_apertura(30))$$,
  'La ficha apunta a otra cuenta y otra deuda: 22023', '22023');
select pruebas.falla($$select public.fin_msi_crear(pruebas.j_cuenta(30), pruebas.j_deuda(30) || jsonb_build_object('cuenta_pasivo_id', pruebas.i('f7a', 31)), pruebas.j_msi(30, 2), pruebas.j_apertura(30))$$,
  'La deuda apunta a otra cuenta: 22023', '22023');
select pruebas.falla($$select public.fin_msi_crear(pruebas.j_cuenta(30), pruebas.j_deuda(30) || '{"hogar_id": "b0000000-0000-4000-8000-000000000002"}', pruebas.j_msi(30, 2), pruebas.j_apertura(30))$$,
  'Piezas de hogares distintos: 22023', '22023');
select pruebas.falla($$select public.fin_msi_crear(pruebas.j_cuenta(30), pruebas.j_deuda(30), pruebas.j_msi(30, 2) || jsonb_build_object('libro_id', pruebas.i('f7e', 99)), pruebas.j_apertura(30))$$,
  'Piezas de libros distintos: 22023', '22023');
select pruebas.falla($$select public.fin_msi_crear(pruebas.j_cuenta(30), pruebas.j_deuda(30), pruebas.j_msi(30, 2), pruebas.j_apertura(30) || '{"tipo": "gasto"}')$$,
  'La apertura no es de tipo apertura: 22023', '22023');
select pruebas.falla($$select public.fin_msi_crear(pruebas.j_cuenta(30), pruebas.j_deuda(30), pruebas.j_msi(30, 2), pruebas.j_apertura(30) || jsonb_build_object('cuenta_origen_id', pruebas.i('f7a', 10)))$$,
  'La apertura es de otra cuenta: 22023', '22023');
select pruebas.falla($$select public.fin_msi_crear(pruebas.j_cuenta(30) || '{"foo": 1}', pruebas.j_deuda(30), pruebas.j_msi(30, 2), pruebas.j_apertura(30))$$,
  'Una clave que no es columna: 22023', '22023');
select pruebas.falla($$select public.fin_msi_crear(pruebas.j_cuenta(30) || '{"creada_en": "2020-01-01T00:00:00Z"}', pruebas.j_deuda(30), pruebas.j_msi(30, 2), pruebas.j_apertura(30))$$,
  'Una columna que Ana no puede insertar (creada_en): 42501', '42501');
select pruebas.falla($$select public.fin_msi_crear(pruebas.j_cuenta(30), pruebas.j_deuda(30), pruebas.j_msi(30, 2), pruebas.j_apertura(30) || '{"registrado_por_servidor": 1}')$$,
  'Clave ajena en el movimiento: 22023', '22023');
select pruebas.falla($$select public.fin_msi_crear('[]'::jsonb, pruebas.j_deuda(30), pruebas.j_msi(30, 2))$$, 'La cuenta no es un objeto: 22023', '22023');
select pruebas.falla($$select public.fin_msi_crear(null, pruebas.j_deuda(30), pruebas.j_msi(30, 2))$$, 'Cuenta nula: 22023', '22023');
select pruebas.falla($$select public.fin_msi_crear(pruebas.j_cuenta(30) - 'id', pruebas.j_deuda(30), pruebas.j_msi(30, 2))$$, 'Sin id (lo pone el cliente): 22023', '22023');
select pruebas.falla($$select public.fin_msi_crear(pruebas.j_cuenta(30) || '{"id": "no-es-uuid"}', pruebas.j_deuda(30), pruebas.j_msi(30, 2))$$, 'Un id que no es uuid: 22023', '22023');
select pruebas.falla($$select public.fin_msi_crear(pruebas.j_cuenta(30), pruebas.j_deuda(30), pruebas.j_msi(30, 2), '5'::jsonb)$$, 'Una apertura que no es objeto: 22023', '22023');
select pruebas.igual(pruebas.piezas(30), '0 0 0 0', 'Nada de lo anterior dejó restos');
-- Otra persona no puede apropiarse de ids ya usados con otro contenido en SU libro
select pruebas.igual((select count(*)::int from public.fin_msi where id = pruebas.i('f7d', 1)), 1, 'La ficha 1 sigue siendo una sola');

-- ---------------------------------------------------------------- restos del flujo anterior: cuenta y deuda ya creadas, ficha no
insert into public.fin_cuentas (id, hogar_id, libro_id, nombre, tipo)
  select (c ->> 'id')::uuid, (c ->> 'hogar_id')::uuid, (c ->> 'libro_id')::uuid, c ->> 'nombre', c ->> 'tipo' from (select pruebas.j_cuenta(40) c) x;
insert into public.fin_deudas (id, hogar_id, libro_id, nombre, tipo, clase, cuenta_pasivo_id, abono_centavos, frecuencia, tasa_anual_pb, acreedor, monto_original_centavos)
  select (d ->> 'id')::uuid, (d ->> 'hogar_id')::uuid, (d ->> 'libro_id')::uuid, d ->> 'nombre', d ->> 'tipo', d ->> 'clase', (d ->> 'cuenta_pasivo_id')::uuid,
         (d ->> 'abono_centavos')::bigint, d ->> 'frecuencia', (d ->> 'tasa_anual_pb')::int, d ->> 'acreedor', (d ->> 'monto_original_centavos')::bigint
    from (select pruebas.j_deuda(40, 300000) d) x;
select pruebas.igual(pruebas.piezas(40), '1 1 0 0', 'Resto del flujo viejo: cuenta y deuda sin ficha');
select pruebas.ok((public.fin_msi_crear(pruebas.j_cuenta(40), pruebas.j_deuda(40, 300000), pruebas.j_msi(40, null, 300000), pruebas.j_apertura(40, 300000)) ->> 'ya_estaba') = 'false',
  'La función los reutiliza (idénticos) y completa la compra');
select pruebas.igual(pruebas.piezas(40), '1 1 1 1', 'sin duplicar la cuenta ni la deuda');

-- ---------------------------------------------------------------- ataques: quién NO puede, y que no queda nada
select pruebas.como('alex@ejemplo.test');
select pruebas.falla($$select pruebas.crear(50, 2, 100000)$$, 'La pareja (otra persona del hogar) no crea MSI en el libro personal de Ana: 42501', '42501');
select pruebas.como('carla@ejemplo.test');
select pruebas.falla($$select pruebas.crear(51, 2, 100000)$$, 'La familiar: 42501', '42501');
select pruebas.como('diana@ejemplo.test');
select pruebas.falla($$select pruebas.crear(52, 2, 100000)$$, 'La cuidadora: 42501', '42501');
select pruebas.como('casa@ejemplo.test');
select pruebas.falla($$select pruebas.crear(53, 2, 100000)$$, 'Casa (la tablet pública «Hogar»): 42501', '42501');
select pruebas.como('marta@ejemplo.test');
select pruebas.falla($$select pruebas.crear(54, 2, 100000)$$, 'La cuenta maestra (solo lectura): 42501', '42501');
select pruebas.como('elena@ejemplo.test');
select pruebas.falla($$select pruebas.crear(55, 2, 100000)$$, 'Otro hogar con los ids de Ana: 42501', '42501');
select pruebas.falla($$select public.fin_msi_crear(pruebas.j_cuenta(56), pruebas.j_deuda(56), pruebas.j_msi(56, 2))$$, 'ni sin la apertura', '42501');
select pruebas.como_anon();
select pruebas.falla($$select pruebas.crear(57, 2, 100000)$$, 'Anónimo: 42501', '42501');
select pruebas.como_anon(pruebas.id_usuario('ana@ejemplo.test'));
select pruebas.falla($$select pruebas.crear(58, 2, 100000)$$, 'Anónimo con el sub falso de Ana: 42501', '42501');
select pruebas.como_servicio();
select pruebas.falla($$select pruebas.crear(59, 2, 100000)$$, 'service_role no ejecuta la función: 42501', '42501');
select pruebas.como_postgres();
select pruebas.igual((select string_agg(pruebas.piezas(n), '|' order by n) from generate_series(50, 59) n), '0 0 0 0|0 0 0 0|0 0 0 0|0 0 0 0|0 0 0 0|0 0 0 0|0 0 0 0|0 0 0 0|0 0 0 0|0 0 0 0',
  'Ningún ataque dejó cuenta, deuda, ficha ni apertura');
-- Ana tampoco puede escribir en el libro de otra persona con la función (un libro ajeno: el de Alex)
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$select public.fin_msi_crear(pruebas.j_cuenta(60) || jsonb_build_object('libro_id', pruebas.libro_personal('alex@ejemplo.test')),
  pruebas.j_deuda(60) || jsonb_build_object('libro_id', pruebas.libro_personal('alex@ejemplo.test')),
  pruebas.j_msi(60, null) || jsonb_build_object('libro_id', pruebas.libro_personal('alex@ejemplo.test')))$$, 'Ana en el libro personal de Alex: 42501', '42501');
select pruebas.igual(pruebas.piezas(60), '0 0 0 0', 'sin restos');
-- Persona dada de baja
select pruebas.como_postgres();
update public.membresias set activa = false, hasta = now() where persona_id = pruebas.id_persona('ana@ejemplo.test');
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$select pruebas.crear(61, 2, 100000)$$, 'Ana dada de baja del hogar: 42501', '42501');
select pruebas.como_postgres();
select pruebas.igual(pruebas.piezas(61), '0 0 0 0', 'sin restos');
rollback;
