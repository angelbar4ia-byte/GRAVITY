-- Conciliar el libro con el estado de cuenta: vínculos y cortes conciliados
-- (migración 20261161000000_finanzas_conciliacion_estado_cuenta.sql; D19, D36; docs/specs/fase-8-finanzas-conciliacion-estado-cuenta.md, 4.2, 5.1 y 7).
-- Todas las cifras, tarjetas y plantillas son INVENTADAS («Tarjeta de prueba»); ninguna sale de un estado de cuenta real.
begin;

-- ------------------------------------------------------------------- ayudantes (se deshacen con el rollback)
-- Un movimiento como el rol actual (sin sesión de persona se pone a Ana como quien lo registra).
create function pruebas.mov(
  p_tipo text, p_origen uuid, p_destino uuid, p_monto bigint, p_id uuid default gen_random_uuid())
returns uuid
language sql
as $$
  insert into public.fin_movimientos (id, hogar_id, tipo, fecha, registrado_en, cuenta_origen_id, cuenta_destino_id,
                                      monto_centavos, via, estado_inicial, realizado_por, registrado_por, en_nombre_de, motivo)
  values (p_id, 'b0000000-0000-4000-8000-000000000001', p_tipo, '2027-01-05', '2027-01-05 12:00-06', p_origen, p_destino,
          p_monto, 'manual', 'confirmado',
          coalesce(public.persona_actual(), pruebas.id_persona('ana@ejemplo.test')),
          coalesce(public.persona_actual(), pruebas.id_persona('ana@ejemplo.test')),
          -- el libro de Papá (representado) lleva todo en su nombre y con motivo
          case when (select c.libro_id from public.fin_cuentas c where c.id = p_origen) = 'f1000000-0000-4000-8000-000000000002'
               then 'e0000000-0000-4000-8000-000000000001'::uuid end,
          case when (select c.libro_id from public.fin_cuentas c where c.id = p_origen) = 'f1000000-0000-4000-8000-000000000002'
               then 'Gasto de Papá (ejemplo)' end)
  returning id
$$;

-- Una tarjeta (cuenta + deuda de clase tarjeta), su estado de cuenta del corte 14/ene/2027 y un gasto con la tarjeta. Como postgres.
-- Ids: cuenta f9a0…n, deuda f9b0…n, estado f910…n, movimiento f9c0…n.
create function pruebas.t147_tarjeta(p_n int, p_libro uuid)
returns void
language plpgsql
as $$
declare
  v_cuenta uuid := ('f9a00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid;
  v_deuda  uuid := ('f9b00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid;
begin
  insert into public.fin_cuentas (id, hogar_id, libro_id, nombre, tipo, limite_centavos)
  values (v_cuenta, 'b0000000-0000-4000-8000-000000000001', p_libro, 'Tarjeta de prueba ' || p_n, 'tarjeta', 2000000);
  insert into public.fin_deudas (id, hogar_id, libro_id, nombre, tipo, clase, cuenta_pasivo_id, abono_centavos, frecuencia, tasa_anual_pb)
  values (v_deuda, 'b0000000-0000-4000-8000-000000000001', p_libro, 'Deuda de la tarjeta ' || p_n, 'con_costo', 'tarjeta', v_cuenta,
          1000, 'mensual', 4500);
  insert into public.fin_estados_cuenta (id, hogar_id, libro_id, deuda_id, fecha_corte, fecha_limite_pago, saldo_al_corte_centavos,
      pago_minimo_centavos, pago_sin_intereses_centavos, registrado_en, registrado_por)
  values (('f9100000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid, 'b0000000-0000-4000-8000-000000000001', p_libro, v_deuda,
          '2027-01-14', '2027-02-03', 123400, 5000, 123400, '2027-01-15 09:00-06', pruebas.id_persona('ana@ejemplo.test'));
  perform pruebas.mov('gasto', v_cuenta, 'c2000000-0000-4000-8000-000000000001', 12000,
                      ('f9c00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid);
end
$$;

-- Un vínculo como el rol actual (con RLS y triggers).
create function pruebas.vinc(
  p_id uuid, p_deuda uuid, p_libro uuid, p_mov uuid, p_resultado text default 'conciliado', p_como text default 'exacto',
  p_corte date default '2027-01-14', p_nota text default null, p_registrado timestamptz default '2027-01-16 10:00-06',
  p_por uuid default null)
returns uuid
language sql
as $$
  insert into public.fin_vinculos_estado_cuenta (id, hogar_id, libro_id, deuda_id, fecha_corte, movimiento_id, resultado, como, nota,
                                                 registrado_por, registrado_en)
  values (p_id, 'b0000000-0000-4000-8000-000000000001', p_libro, p_deuda, p_corte, p_mov, p_resultado, p_como, p_nota,
          coalesce(p_por, public.persona_actual(), pruebas.id_persona('ana@ejemplo.test')), p_registrado)
  returning id
$$;

-- El resumen de un corte como el rol actual.
create function pruebas.corte_c(
  p_id uuid, p_deuda uuid, p_libro uuid, p_via text default 'manual', p_comparables int default 5, p_sin int default 0,
  p_corte date default '2027-01-14', p_registrado timestamptz default '2027-01-16 10:00-06', p_por uuid default null)
returns uuid
language sql
as $$
  insert into public.fin_cortes_conciliados (id, hogar_id, libro_id, deuda_id, fecha_corte, via, comparables, lineas_sin_capturar,
                                             registrado_por, registrado_en)
  values (p_id, 'b0000000-0000-4000-8000-000000000001', p_libro, p_deuda, p_corte, p_via, p_comparables, p_sin,
          coalesce(p_por, public.persona_actual(), pruebas.id_persona('ana@ejemplo.test')), p_registrado)
  returning id
$$;

grant execute on function pruebas.mov(text, uuid, uuid, bigint, uuid) to anon, authenticated, service_role;
grant execute on function pruebas.vinc(uuid, uuid, uuid, uuid, text, text, date, text, timestamptz, uuid) to anon, authenticated, service_role;
grant execute on function pruebas.corte_c(uuid, uuid, uuid, text, int, int, date, timestamptz, uuid) to anon, authenticated, service_role;

select pruebas.como_postgres();
select pruebas.t147_tarjeta(1, pruebas.libro_personal('ana@ejemplo.test'));          -- tarjeta de Ana (libro personal)
select pruebas.t147_tarjeta(2, pruebas.libro_personal('ana@ejemplo.test'));          -- otra tarjeta de Ana
select pruebas.t147_tarjeta(3, 'f1000000-0000-4000-8000-000000000001');              -- tarjeta de la casa (compartido)
select pruebas.t147_tarjeta(4, 'f1000000-0000-4000-8000-000000000002');              -- tarjeta de Papá (representado; albacea Ana)
-- Un segundo gasto de la tarjeta 1 y una deuda que no es tarjeta.
select pruebas.mov('gasto', 'f9a00000-0000-4000-8000-000000000001', 'c2000000-0000-4000-8000-000000000001', 3000, 'f9c00000-0000-4000-8000-000000000011');
select pruebas.mov('gasto', 'f9a00000-0000-4000-8000-000000000001', 'c2000000-0000-4000-8000-000000000001', 4000, 'f9c00000-0000-4000-8000-000000000012');
insert into public.fin_cuentas (id, hogar_id, libro_id, nombre, tipo) values
  ('f9a00000-0000-4000-8000-000000000090', 'b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'), 'Préstamo de prueba', 'prestamo');
insert into public.fin_deudas (id, hogar_id, libro_id, nombre, tipo, clase, cuenta_pasivo_id, abono_centavos, frecuencia, tasa_anual_pb)
  values ('f9b00000-0000-4000-8000-000000000090', 'b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
          'Préstamo de prueba', 'con_costo', 'prestamo', 'f9a00000-0000-4000-8000-000000000090', 1000, 'mensual', 2400);
select pruebas.mov('gasto', 'f9a00000-0000-4000-8000-000000000090', 'c2000000-0000-4000-8000-000000000001', 500, 'f9c00000-0000-4000-8000-000000000090');

-- ================================================================= 1. Estructura
select pruebas.ok((select count(*) from pg_class c where c.oid in ('public.fin_vinculos_estado_cuenta'::regclass, 'public.fin_cortes_conciliados'::regclass)
                      and c.relrowsecurity) = 2, '1: las dos tablas tienen RLS activada');
select pruebas.ok(
  not exists (select 1 from pg_attribute a where a.attrelid = 'public.fin_vinculos_estado_cuenta'::regclass and a.attnum > 0 and not a.attisdropped
                and a.atttypid in ('bigint'::regtype, 'integer'::regtype, 'smallint'::regtype, 'numeric'::regtype, 'money'::regtype, 'real'::regtype, 'double precision'::regtype)),
  '1: los vínculos no guardan ningún importe (ninguna columna numérica: el monto y la fecha están en el movimiento)');
select pruebas.ok(
  (select array_agg(a.attname::text order by a.attname) from pg_attribute a
    where a.attrelid = 'public.fin_vinculos_estado_cuenta'::regclass and a.attnum > 0 and not a.attisdropped and a.atttypid = 'text'::regtype)
  = array['como', 'nota', 'resultado'],
  '1: la única columna de texto libre de los vínculos es la nota (acotada); resultado y como son listas cerradas');
select pruebas.ok(
  (select array_agg(a.attname::text order by a.attname) from pg_attribute a
    where a.attrelid = 'public.fin_cortes_conciliados'::regclass and a.attnum > 0 and not a.attisdropped
      and a.atttypid in ('bigint'::regtype, 'numeric'::regtype, 'money'::regtype, 'real'::regtype, 'double precision'::regtype)) is null,
  '1: el resumen del corte no guarda cifras de dinero (solo cuentas de movimientos y de líneas)');
select pruebas.ok(
  (select count(*) from pg_trigger t where t.tgrelid = 'public.fin_vinculos_estado_cuenta'::regclass and not t.tgisinternal
      and t.tgname in ('fin_a_una_vez', 'fin_b_validar', 'fin_solo_agregar', 'fin_sin_truncate', 'fin_z_bitacora')) = 5
  and (select count(*) from pg_trigger t where t.tgrelid = 'public.fin_cortes_conciliados'::regclass and not t.tgisinternal
      and t.tgname in ('fin_a_una_vez', 'fin_b_validar', 'fin_solo_agregar', 'fin_sin_truncate', 'fin_z_bitacora')) = 5
  and not exists (select 1 from pg_trigger t where t.tgname like 'fin_realtime%' and t.tgrelid in ('public.fin_vinculos_estado_cuenta'::regclass, 'public.fin_cortes_conciliados'::regclass)),
  '1: cada tabla tiene sus cinco disparadores (idempotencia, validar, solo agregar, sin truncate, bitácora) y ninguno de Realtime (la invariante de 20261148 sigue en 18 tablas)');
select pruebas.ok(
  not has_function_privilege('authenticated', 'public.fin_vinculos_estado_cuenta_validar()', 'EXECUTE')
  and not has_function_privilege('anon', 'public.fin_cortes_conciliados_validar()', 'EXECUTE')
  and not has_function_privilege('service_role', 'public.fin_cortes_conciliados_validar()', 'EXECUTE'),
  '1: las funciones de los disparadores no son llamables desde la API');
select pruebas.ok(
  (select count(*) from pg_policies p where p.tablename in ('fin_vinculos_estado_cuenta', 'fin_cortes_conciliados')) = 4
  and (select count(*) from pg_policies p where p.tablename in ('fin_vinculos_estado_cuenta', 'fin_cortes_conciliados') and p.cmd = 'SELECT') = 2
  and (select count(*) from pg_policies p where p.tablename in ('fin_vinculos_estado_cuenta', 'fin_cortes_conciliados') and p.cmd = 'INSERT') = 2,
  '1: cada tabla tiene su política de leer y la de agregar, y ninguna otra (nadie edita ni borra)');

-- ================================================================= 2. Privilegios por columna
select pruebas.ok(
  (select bool_and(has_column_privilege('authenticated', 'public.fin_vinculos_estado_cuenta', c, 'INSERT')
                   and not has_column_privilege('authenticated', 'public.fin_vinculos_estado_cuenta', c, 'UPDATE')
                   and not has_column_privilege('anon', 'public.fin_vinculos_estado_cuenta', c, 'INSERT')
                   and not has_column_privilege('anon', 'public.fin_vinculos_estado_cuenta', c, 'SELECT'))
     from unnest(array['id', 'hogar_id', 'libro_id', 'deuda_id', 'fecha_corte', 'movimiento_id', 'resultado', 'como', 'nota',
                       'registrado_por', 'registrado_en']) c),
  '2: de los vínculos, authenticated inserta cada columna (menos recibido_en) y no actualiza ninguna; anon nada');
select pruebas.ok(not has_column_privilege('authenticated', 'public.fin_vinculos_estado_cuenta', 'recibido_en', 'INSERT')
  and not has_column_privilege('authenticated', 'public.fin_cortes_conciliados', 'recibido_en', 'INSERT'),
  '2: recibido_en lo pone el servidor: nadie lo manda');
select pruebas.ok(
  (select bool_and(has_column_privilege('authenticated', 'public.fin_cortes_conciliados', c, 'INSERT')
                   and not has_column_privilege('authenticated', 'public.fin_cortes_conciliados', c, 'UPDATE')
                   and not has_column_privilege('anon', 'public.fin_cortes_conciliados', c, 'INSERT')
                   and not has_column_privilege('anon', 'public.fin_cortes_conciliados', c, 'SELECT'))
     from unnest(array['id', 'hogar_id', 'libro_id', 'deuda_id', 'fecha_corte', 'via', 'comparables', 'lineas_sin_capturar',
                       'registrado_por', 'registrado_en']) c),
  '2: del resumen del corte, igual');
select pruebas.ok(
  (select bool_and(has_table_privilege('authenticated', t, 'SELECT') and has_table_privilege('service_role', t, 'SELECT')
                   and not has_table_privilege('authenticated', t, 'UPDATE') and not has_table_privilege('authenticated', t, 'DELETE')
                   and not has_table_privilege('authenticated', t, 'TRUNCATE') and not has_table_privilege('service_role', t, 'INSERT')
                   and not has_table_privilege('service_role', t, 'UPDATE') and not has_table_privilege('service_role', t, 'DELETE'))
     from unnest(array['public.fin_vinculos_estado_cuenta', 'public.fin_cortes_conciliados']) t),
  '2: se leen y se agregan; nadie actualiza, borra ni vacía (el servicio solo lee)');

-- ================================================================= 3. Ana concilia: vínculos
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(pruebas.vinc('f9200000-0000-4000-8000-000000000001', 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
                               'f9c00000-0000-4000-8000-000000000001') is not null,
  '3: Ana vincula un movimiento de su tarjeta con el corte (conciliado, exacto)');
select pruebas.ok(pruebas.vinc('f9200000-0000-4000-8000-000000000002', 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
                               'f9c00000-0000-4000-8000-000000000011', 'en_espera', 'sin_pareja') is not null,
  '3: otro en espera');
select pruebas.ok(pruebas.vinc('f9200000-0000-4000-8000-000000000003', 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
                               'f9c00000-0000-4000-8000-000000000012', 'fuera', 'marcado_por_persona') is not null,
  '3: otro fuera del estado');
-- Reenviar lo mismo (la cola sin conexión) no inserta nada y no falla.
select pruebas.igual(pruebas.afecta($$insert into public.fin_vinculos_estado_cuenta (id, hogar_id, libro_id, deuda_id, fecha_corte, movimiento_id,
    resultado, como, nota, registrado_por, registrado_en)
  values ('f9200000-0000-4000-8000-000000000001', 'b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
          'f9b00000-0000-4000-8000-000000000001', '2027-01-14', 'f9c00000-0000-4000-8000-000000000001', 'conciliado', 'exacto', null,
          pruebas.id_persona('ana@ejemplo.test'), '2027-01-16 10:00-06')$$), 0,
  '3: reenviar el mismo vínculo (mismo id y contenido) no inserta nada y no falla');
select pruebas.falla($$select pruebas.vinc('f9200000-0000-4000-8000-000000000001', 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    'f9c00000-0000-4000-8000-000000000001', 'fuera', 'manual')$$, '3: el mismo id con otro contenido da 23505', '23505');
select pruebas.igual((select count(*)::int from public.fin_vinculos_estado_cuenta), 3, '3: quedaron tres vínculos');
-- Cada resultado y cada «cómo» de la lista cerrada entra (movimientos nuevos para no repetir id).
select pruebas.mov('gasto', 'f9a00000-0000-4000-8000-000000000001', 'c2000000-0000-4000-8000-000000000001', 100, 'f9c00000-0000-4000-8000-000000000020');
select pruebas.ok(
  (select bool_and(pruebas.vinc(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
                                'f9c00000-0000-4000-8000-000000000020', r, c) is not null)
     from unnest(array['conciliado', 'en_espera', 'fuera', 'resuelto']) r, unnest(array['exacto']) c),
  '3: los cuatro resultados (conciliado, en_espera, fuera, resuelto) se aceptan');
select pruebas.ok(
  (select bool_and(pruebas.vinc(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
                                'f9c00000-0000-4000-8000-000000000020', 'conciliado', c) is not null)
     from unnest(array['exacto', 'tolerancia', 'debil', 'manual', 'desde_estado_cuenta', 'marcado_por_persona', 'ya_aparecio',
                       'error_anulado', 'revisado_ok', 'sin_pareja']) c),
  '3: los diez «cómo» de la lista cerrada se aceptan');
select pruebas.falla($$select pruebas.vinc(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    'f9c00000-0000-4000-8000-000000000020', 'pendiente')$$, '3: otro resultado se rechaza', '23514');
select pruebas.falla($$select pruebas.vinc(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    'f9c00000-0000-4000-8000-000000000020', 'conciliado', 'emparejado')$$, '3: otro «cómo» se rechaza (la lista cerrada es la del dominio)', '23514');
select pruebas.falla($$select pruebas.vinc(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    'f9c00000-0000-4000-8000-000000000020', 'conciliado', 'Exacto')$$, '3: ni con otra mayúscula', '23514');

-- La nota: solo con revisado_ok o error_anulado, de 1 a 120 caracteres.
select pruebas.ok(pruebas.vinc(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
                               'f9c00000-0000-4000-8000-000000000020', 'resuelto', 'revisado_ok', p_nota => 'Era el mismo cobro') is not null,
  '3: una nota con revisado_ok entra');
select pruebas.ok(pruebas.vinc(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
                               'f9c00000-0000-4000-8000-000000000020', 'resuelto', 'error_anulado', p_nota => repeat('x', 120)) is not null,
  '3: una nota de 120 caracteres con error_anulado entra');
select pruebas.falla($$select pruebas.vinc(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    'f9c00000-0000-4000-8000-000000000020', 'resuelto', 'revisado_ok', p_nota => repeat('x', 121))$$, '3: 121 caracteres se rechazan', '23514');
select pruebas.falla($$select pruebas.vinc(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    'f9c00000-0000-4000-8000-000000000020', 'resuelto', 'revisado_ok', p_nota => '')$$, '3: una nota vacía se rechaza (o es nula o dice algo)', '23514');
select pruebas.falla($$select pruebas.vinc(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    'f9c00000-0000-4000-8000-000000000020', 'conciliado', 'exacto', p_nota => 'texto suelto')$$, '3: una nota con otro «cómo» se rechaza', '23514');
select pruebas.falla($$select pruebas.vinc(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    'f9c00000-0000-4000-8000-000000000020', 'fuera', 'marcado_por_persona', p_nota => 'texto suelto')$$, '3: ni con marcado_por_persona', '23514');
-- La bitácora no copia la nota.
select pruebas.como_postgres();
select pruebas.ok(not exists (select 1 from public.bitacora b where b.tabla = 'fin_vinculos_estado_cuenta' and b.detalle::text like '%Era el mismo cobro%'),
  '3: la bitácora no copia la nota');
select pruebas.ok(exists (select 1 from public.bitacora b where b.tabla = 'fin_vinculos_estado_cuenta'),
  '3: … aunque sí registra los vínculos');
select pruebas.como('ana@ejemplo.test');

-- Lo que depende de otras filas.
select pruebas.falla($$select pruebas.vinc(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    'f9c00000-0000-4000-8000-000000000001', p_corte => '2027-02-14')$$, '3: un corte sin estado de cuenta se rechaza (23503: la cola lo reintenta)', '23503');
select pruebas.falla($$select pruebas.vinc(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    gen_random_uuid())$$, '3: un movimiento que todavía no subió da 23503 (nunca queda un vínculo sin movimiento)', '23503');
select pruebas.falla($$select pruebas.vinc(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    'f9c00000-0000-4000-8000-000000000002')$$, '3: el movimiento de OTRA tarjeta no se vincula a esta', '23514');
select pruebas.falla($$select pruebas.vinc(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000090', pruebas.libro_personal('ana@ejemplo.test'),
    'f9c00000-0000-4000-8000-000000000090')$$, '3: una deuda que no es tarjeta no tiene vínculos', '22023');
select pruebas.falla($$select pruebas.vinc(gen_random_uuid(), gen_random_uuid(), pruebas.libro_personal('ana@ejemplo.test'),
    'f9c00000-0000-4000-8000-000000000001')$$, '3: una deuda que no existe da 23503', '23503');
select pruebas.falla($$select pruebas.vinc(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001',
    'f9c00000-0000-4000-8000-000000000001')$$, '3: la deuda de un libro no se vincula con otro libro (llave foránea)', '23503');
select pruebas.falla($$select pruebas.vinc(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    'f9c00000-0000-4000-8000-000000000001', p_por => pruebas.id_persona('alex@ejemplo.test'))$$,
  '3: nadie firma el vínculo como otra persona (registrado_por es quien escribe)', '42501');
select pruebas.ok(
  (select v.registrado_por = pruebas.id_persona('ana@ejemplo.test') from public.fin_vinculos_estado_cuenta v where v.id = 'f9200000-0000-4000-8000-000000000001'),
  '3: el vínculo queda a nombre de quien lo registró');

-- ================================================================= 4. Resumen por corte
select pruebas.ok(pruebas.corte_c('f9300000-0000-4000-8000-000000000001', 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
                                  'manual', 8, 0) is not null,
  '4: Ana guarda el resumen de un corte conciliado a mano (8 comparables)');
select pruebas.ok(pruebas.corte_c('f9300000-0000-4000-8000-000000000002', 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
                                  'pdf', 6, 3, p_registrado => '2027-01-17 10:00-06') is not null,
  '4: y otro leído de PDF, con tres líneas sin capturar');
select pruebas.igual(pruebas.afecta($$insert into public.fin_cortes_conciliados (id, hogar_id, libro_id, deuda_id, fecha_corte, via, comparables,
    lineas_sin_capturar, registrado_por, registrado_en)
  values ('f9300000-0000-4000-8000-000000000001', 'b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
          'f9b00000-0000-4000-8000-000000000001', '2027-01-14', 'manual', 8, 0, pruebas.id_persona('ana@ejemplo.test'), '2027-01-16 10:00-06')$$), 0,
  '4: reenviar el mismo resumen no inserta nada y no falla');
select pruebas.falla($$select pruebas.corte_c('f9300000-0000-4000-8000-000000000001', 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    'manual', 9, 0)$$, '4: el mismo id con otro resumen da 23505', '23505');
select pruebas.falla($$select pruebas.corte_c(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'), 'manual', 8, 1)$$,
  '4: a mano no hay líneas sin capturar (solo las trae el PDF)', '23514');
select pruebas.falla($$select pruebas.corte_c(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'), 'imagen', 8, 0)$$,
  '4: la vía es manual o pdf', '23514');
select pruebas.falla($$select pruebas.corte_c(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'), 'pdf', -1, 0)$$,
  '4: los comparables no son negativos', '23514');
select pruebas.falla($$select pruebas.corte_c(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'), 'pdf', 10001, 0)$$,
  '4: ni pasan de 10000', '23514');
select pruebas.falla($$select pruebas.corte_c(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'), 'pdf', 5, -1)$$,
  '4: las líneas sin capturar no son negativas', '23514');
select pruebas.falla($$select pruebas.corte_c(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'), 'pdf', 5, 10001)$$,
  '4: ni pasan de 10000', '23514');
select pruebas.ok(pruebas.corte_c(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'), 'pdf', 0, 0,
                                  p_registrado => '2027-01-18 10:00-06') is not null,
  '4: un corte sin comparables (cero) es válido');
select pruebas.falla($$select pruebas.corte_c(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'), 'pdf', 5, 0,
    p_corte => '2027-02-14')$$, '4: un corte sin estado de cuenta se rechaza (23503)', '23503');
select pruebas.falla($$select pruebas.corte_c(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000090', pruebas.libro_personal('ana@ejemplo.test'), 'pdf', 5, 0)$$,
  '4: una deuda que no es tarjeta no tiene cortes conciliados', '22023');
select pruebas.falla($$select pruebas.corte_c(gen_random_uuid(), gen_random_uuid(), pruebas.libro_personal('ana@ejemplo.test'), 'pdf', 5, 0)$$,
  '4: una deuda que no existe da 23503', '23503');
select pruebas.falla($$select pruebas.corte_c(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'), 'pdf', 5, 0,
    p_por => pruebas.id_persona('alex@ejemplo.test'))$$, '4: nadie firma el resumen como otra persona', '42501');

-- ================================================================= 5. Solo agregar
select pruebas.falla($$update public.fin_vinculos_estado_cuenta set resultado = 'fuera'$$, '5: nadie edita un vínculo', '42501');
select pruebas.falla($$delete from public.fin_vinculos_estado_cuenta$$, '5: ni lo borra', '42501');
select pruebas.falla($$update public.fin_cortes_conciliados set comparables = 0$$, '5: ni edita un resumen', '42501');
select pruebas.falla($$delete from public.fin_cortes_conciliados$$, '5: ni lo borra', '42501');
select pruebas.como_postgres();
select pruebas.falla($$update public.fin_vinculos_estado_cuenta set resultado = 'fuera'$$, '5: ni el dueño de la tabla edita un vínculo', '42501');
select pruebas.falla($$delete from public.fin_vinculos_estado_cuenta$$, '5: ni lo borra', '42501');
select pruebas.falla($$truncate public.fin_vinculos_estado_cuenta$$, '5: ni vacía la tabla', '42501');
select pruebas.falla($$update public.fin_cortes_conciliados set comparables = 0$$, '5: ni edita un resumen', '42501');
select pruebas.falla($$delete from public.fin_cortes_conciliados$$, '5: ni lo borra', '42501');
select pruebas.falla($$truncate public.fin_cortes_conciliados$$, '5: ni vacía la tabla', '42501');
select pruebas.como_servicio();
select pruebas.falla($$insert into public.fin_vinculos_estado_cuenta (hogar_id, libro_id, deuda_id, fecha_corte, movimiento_id, resultado, como,
    registrado_por, registrado_en) values ('b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    'f9b00000-0000-4000-8000-000000000001', '2027-01-14', 'f9c00000-0000-4000-8000-000000000001', 'fuera', 'manual',
    pruebas.id_persona('ana@ejemplo.test'), now())$$, '5: el servicio solo lee: no agrega vínculos', '42501');
select pruebas.ok((select count(*) from public.fin_vinculos_estado_cuenta) > 0, '5: … pero los lee');

-- ================================================================= 6. D19 y roles: quién ve y quién escribe
-- Pareja (Alex) frente al libro personal de Ana.
select pruebas.como('alex@ejemplo.test');
select pruebas.igual((select count(*)::int from public.fin_vinculos_estado_cuenta) + (select count(*)::int from public.fin_cortes_conciliados), 0,
  '6: la pareja no ve ningún vínculo ni resumen del libro personal de Ana');
select pruebas.falla($$select pruebas.vinc(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    'f9c00000-0000-4000-8000-000000000001')$$, '6: la pareja no vincula movimientos del libro de Ana', '42501');
select pruebas.falla($$select pruebas.corte_c(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'))$$,
  '6: ni guarda resúmenes', '42501');
-- Sin pistas: a quien no escribe le da lo mismo un corte que existe que uno que no, y un movimiento ajeno que uno propio.
select pruebas.falla($$select pruebas.vinc(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    'f9c00000-0000-4000-8000-000000000001', p_corte => '2030-01-01')$$, '6: un corte que no existe da el mismo 42501 (sin oráculo)', '42501');
select pruebas.falla($$select pruebas.vinc(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    'f9c00000-0000-4000-8000-000000000002')$$, '6: un movimiento de otra tarjeta da el mismo 42501', '42501');
select pruebas.falla($$select pruebas.vinc(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000090', pruebas.libro_personal('ana@ejemplo.test'),
    'f9c00000-0000-4000-8000-000000000090')$$, '6: una deuda que no es tarjeta da el mismo 42501', '42501');
select pruebas.falla($$select pruebas.corte_c(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000090', pruebas.libro_personal('ana@ejemplo.test'), 'pdf', 5, 0)$$,
  '6: igual con el resumen de una deuda que no es tarjeta', '42501');
select pruebas.falla($$select pruebas.vinc(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    gen_random_uuid())$$, '6: igual con un movimiento que no existe', '42501');

-- En el libro que comparten, los dos escriben y los dos ven lo del otro.
select pruebas.ok(pruebas.vinc('f9200000-0000-4000-8000-000000000030', 'f9b00000-0000-4000-8000-000000000003', 'f1000000-0000-4000-8000-000000000001',
                               'f9c00000-0000-4000-8000-000000000003') is not null,
  '6: Alex vincula un movimiento de la tarjeta de la casa (libro compartido, es miembro)');
select pruebas.ok(pruebas.corte_c('f9300000-0000-4000-8000-000000000030', 'f9b00000-0000-4000-8000-000000000003', 'f1000000-0000-4000-8000-000000000001',
                                  'pdf', 4, 1) is not null,
  '6: y guarda el resumen del corte');
select pruebas.como('ana@ejemplo.test');
select pruebas.igual((select count(*)::int from public.fin_vinculos_estado_cuenta where libro_id = 'f1000000-0000-4000-8000-000000000001'), 1,
  '6: Ana ve el vínculo de Alex en el compartido');
select pruebas.igual((select count(*)::int from public.fin_cortes_conciliados where libro_id = 'f1000000-0000-4000-8000-000000000001'), 1,
  '6: y su resumen');
select pruebas.ok(pruebas.vinc('f9200000-0000-4000-8000-000000000031', 'f9b00000-0000-4000-8000-000000000003', 'f1000000-0000-4000-8000-000000000001',
                               'f9c00000-0000-4000-8000-000000000003', 'resuelto', 'revisado_ok') is not null,
  '6: Ana también escribe ahí');

-- Papá (representado): la albacea (Ana) escribe; la suplente (Alex) solo sin albacea vigente.
select pruebas.ok(pruebas.vinc('f9200000-0000-4000-8000-000000000040', 'f9b00000-0000-4000-8000-000000000004', 'f1000000-0000-4000-8000-000000000002',
                               'f9c00000-0000-4000-8000-000000000004') is not null,
  '6: Ana, albacea de Papá, vincula en el libro de Papá');
select pruebas.como('alex@ejemplo.test');
select pruebas.falla($$select pruebas.vinc(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000004', 'f1000000-0000-4000-8000-000000000002',
    'f9c00000-0000-4000-8000-000000000004')$$, '6: Alex, suplente de Papá, no escribe mientras haya albacea vigente', '42501');

-- Familiar (Carla): nada, ni con la vista temporal de Papá (D24).
select pruebas.como('carla@ejemplo.test');
select pruebas.igual((select count(*)::int from public.fin_vinculos_estado_cuenta) + (select count(*)::int from public.fin_cortes_conciliados), 0,
  '6: la familiar no ve ningún vínculo ni resumen');
select pruebas.falla($$select pruebas.vinc(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000003', 'f1000000-0000-4000-8000-000000000001',
    'f9c00000-0000-4000-8000-000000000003')$$, '6: ni vincula, ni siquiera en el compartido', '42501');
select pruebas.falla($$select pruebas.corte_c(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000003', 'f1000000-0000-4000-8000-000000000001')$$,
  '6: ni guarda resúmenes', '42501');
select pruebas.como_postgres();
insert into public.fin_vistas_solicitadas (hogar_id, solicitante_id, libro_persona_id, motivo, estado, autorizada_por, vigente_hasta)
  values ('b0000000-0000-4000-8000-000000000001', pruebas.id_persona('carla@ejemplo.test'), 'e0000000-0000-4000-8000-000000000001',
          'Revisar medicinas (ejemplo)', 'autorizada', pruebas.id_persona('ana@ejemplo.test'), now() + interval '30 minutes');
select pruebas.como('carla@ejemplo.test');
select pruebas.ok(public.fin_puede('f1000000-0000-4000-8000-000000000002', 'leer'), '6: (control: con la vista temporal de Papá la familiar sí lee ese libro)');
select pruebas.igual((select count(*)::int from public.fin_vinculos_estado_cuenta) + (select count(*)::int from public.fin_cortes_conciliados), 0,
  '6 (D24): aun así no ve la conciliación de Papá: la vista temporal no incluye esta función');
select pruebas.falla($$select pruebas.vinc(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000004', 'f1000000-0000-4000-8000-000000000002',
    'f9c00000-0000-4000-8000-000000000004')$$, '6: ni escribe', '42501');
-- Cuidadora y Casa.
select pruebas.como('diana@ejemplo.test');
select pruebas.igual((select count(*)::int from public.fin_vinculos_estado_cuenta) + (select count(*)::int from public.fin_cortes_conciliados), 0,
  '6: la cuidadora no ve nada');
select pruebas.falla($$select pruebas.vinc(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000003', 'f1000000-0000-4000-8000-000000000001',
    'f9c00000-0000-4000-8000-000000000003')$$, '6: ni vincula', '42501');
select pruebas.falla($$select pruebas.corte_c(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000003', 'f1000000-0000-4000-8000-000000000001')$$,
  '6: ni guarda resúmenes', '42501');
select pruebas.como('casa@ejemplo.test');
select pruebas.igual((select count(*)::int from public.fin_vinculos_estado_cuenta) + (select count(*)::int from public.fin_cortes_conciliados), 0,
  '6: la cuenta Casa no ve nada');
select pruebas.falla($$select pruebas.vinc(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000003', 'f1000000-0000-4000-8000-000000000001',
    'f9c00000-0000-4000-8000-000000000003')$$, '6: ni vincula', '42501');
select pruebas.falla($$select pruebas.corte_c(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000003', 'f1000000-0000-4000-8000-000000000001')$$,
  '6: ni guarda resúmenes', '42501');
-- Cuenta maestra (Marta): sin consulta no lee; con consulta lee, pero no escribe.
select pruebas.como('marta@ejemplo.test');
select pruebas.igual((select count(*)::int from public.fin_vinculos_estado_cuenta) + (select count(*)::int from public.fin_cortes_conciliados), 0,
  '6: la cuenta maestra no lee nada sin una consulta vigente');
select pruebas.falla($$select pruebas.vinc(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000003', 'f1000000-0000-4000-8000-000000000001',
    'f9c00000-0000-4000-8000-000000000003')$$, '6: ni escribe', '42501');
select pruebas.ok(public.fin_registrar_consulta_maestra(pruebas.libro_personal('ana@ejemplo.test')), '6: (la maestra registra su consulta del libro de Ana)');
select pruebas.igual((select count(*)::int from public.fin_vinculos_estado_cuenta where libro_id = pruebas.libro_personal('ana@ejemplo.test')), 19,
  '6: con la consulta lee los vínculos del libro de Ana (solo lectura)');
select pruebas.igual((select count(*)::int from public.fin_cortes_conciliados where libro_id = pruebas.libro_personal('ana@ejemplo.test')), 3,
  '6: y sus resúmenes');
select pruebas.igual((select count(*)::int from public.fin_vinculos_estado_cuenta where libro_id = 'f1000000-0000-4000-8000-000000000001'), 0,
  '6: pero solo del libro consultado (el compartido, no)');
select pruebas.falla($$select pruebas.vinc(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    'f9c00000-0000-4000-8000-000000000001')$$, '6: aun con la consulta vigente, la cuenta maestra no vincula (solo lectura)', '42501');
select pruebas.falla($$select pruebas.corte_c(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'))$$,
  '6: ni guarda resúmenes', '42501');
-- Otro hogar (Elena).
select pruebas.como('elena@ejemplo.test');
select pruebas.igual((select count(*)::int from public.fin_vinculos_estado_cuenta) + (select count(*)::int from public.fin_cortes_conciliados), 0,
  '6: otro hogar no ve nada de este');
select pruebas.falla($$select pruebas.vinc(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    'f9c00000-0000-4000-8000-000000000001')$$, '6: la dueña de otro hogar no vincula en el libro de Ana', '42501');
select pruebas.falla($$select pruebas.corte_c(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'))$$,
  '6: ni guarda resúmenes', '42501');
-- Sin sesión (anon).
select pruebas.como_anon();
select pruebas.falla($$select count(*) from public.fin_vinculos_estado_cuenta$$, '6: anon no lee los vínculos', '42501');
select pruebas.falla($$select count(*) from public.fin_cortes_conciliados$$, '6: ni los resúmenes', '42501');
select pruebas.falla($$select pruebas.vinc(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    'f9c00000-0000-4000-8000-000000000001')$$, '6: ni vincula', '42501');
select pruebas.falla($$select pruebas.corte_c(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'))$$,
  '6: ni guarda resúmenes', '42501');
select pruebas.como_anon(gen_random_uuid());
select pruebas.falla($$select pruebas.vinc(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    'f9c00000-0000-4000-8000-000000000001')$$, '6: ni con un sub falso', '42501');

-- Nada de lo anterior dejó huellas: solo lo de Ana, Alex (compartido) y lo sembrado.
select pruebas.como_postgres();
select pruebas.igual((select count(*)::int from public.fin_vinculos_estado_cuenta), 22, '7: ningún ataque dejó vínculos de más');
select pruebas.igual((select count(*)::int from public.fin_cortes_conciliados), 4, '7: ni resúmenes de más');

rollback;
