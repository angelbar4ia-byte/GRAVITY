-- Columnas del estado de cuenta para la conciliación y el lector de PDF, y la terminación de la tarjeta
-- (migración 20261160000000_finanzas_estados_cuenta_columnas.sql; D36; docs/specs/fase-8-finanzas-conciliacion-estado-cuenta.md, 3.2 y 5.1;
--  docs/specs/fase-8-finanzas-importar-estado-cuenta.md, 6.1 y 12).
-- Todas las cifras, plantillas y terminaciones son INVENTADAS («Banco Ejemplo», terminación 0000); ninguna sale de un estado de cuenta real.
begin;

-- ------------------------------------------------------------------- ayudantes (se deshacen con el rollback)
-- Una tarjeta con su deuda de clase tarjeta en un libro. Como postgres.
create function pruebas.t146_tarjeta(p_n int, p_libro uuid, p_limite bigint default 2000000)
returns uuid
language plpgsql
as $$
declare
  v_cuenta uuid := ('f9a00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid;
  v_deuda  uuid := ('f9b00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid;
begin
  insert into public.fin_cuentas (id, hogar_id, libro_id, nombre, tipo, limite_centavos)
  values (v_cuenta, 'b0000000-0000-4000-8000-000000000001', p_libro, 'Tarjeta de prueba ' || p_n, 'tarjeta', p_limite);
  insert into public.fin_deudas (id, hogar_id, libro_id, nombre, tipo, clase, cuenta_pasivo_id, abono_centavos, frecuencia, tasa_anual_pb)
  values (v_deuda, 'b0000000-0000-4000-8000-000000000001', p_libro, 'Deuda de la tarjeta ' || p_n, 'con_costo', 'tarjeta', v_cuenta,
          1000, 'mensual', 4500);
  return v_deuda;
end
$$;

-- Un estado de cuenta como el rol actual (con RLS y triggers); los parámetros nuevos van en nulo por omisión.
create function pruebas.estado(
  p_id uuid, p_deuda uuid, p_libro uuid, p_corte date,
  p_registrado timestamptz default '2026-12-09 12:00-06', p_via text default 'manual',
  p_ldo bigint default null, p_origen text default null, p_rectifica uuid default null,
  p_credito bigint default null, p_min_msi bigint default null, p_iva bigint default null, p_plantilla text default null)
returns uuid
language sql
as $$
  insert into public.fin_estados_cuenta (id, hogar_id, libro_id, deuda_id, fecha_corte, fecha_limite_pago, saldo_al_corte_centavos,
      pago_minimo_centavos, pago_sin_intereses_centavos, registrado_en, via, limite_disponible_centavos, limite_disponible_origen,
      rectifica_a, limite_credito_centavos, pago_minimo_con_msi_centavos, iva_centavos, plantilla)
  values (p_id, 'b0000000-0000-4000-8000-000000000001', p_libro, p_deuda, p_corte, p_corte + 20, 1000000, 50000, 1000000,
      p_registrado, p_via, p_ldo, p_origen, p_rectifica, p_credito, p_min_msi, p_iva, p_plantilla)
  returning id
$$;
grant execute on function pruebas.estado(uuid, uuid, uuid, date, timestamptz, text, bigint, text, uuid, bigint, bigint, bigint, text)
  to anon, authenticated, service_role;

select pruebas.como_postgres();
select pruebas.t146_tarjeta(1, pruebas.libro_personal('ana@ejemplo.test'));
select pruebas.t146_tarjeta(2, pruebas.libro_personal('ana@ejemplo.test'));
select pruebas.t146_tarjeta(3, 'f1000000-0000-4000-8000-000000000001');   -- tarjeta de la casa (compartido)
-- Una deuda que NO es tarjeta (para la terminación).
insert into public.fin_cuentas (id, hogar_id, libro_id, nombre, tipo) values
  ('f9a00000-0000-4000-8000-000000000090', 'b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'), 'Préstamo de prueba', 'prestamo');
insert into public.fin_deudas (id, hogar_id, libro_id, nombre, tipo, clase, cuenta_pasivo_id, abono_centavos, frecuencia, tasa_anual_pb)
  values ('f9b00000-0000-4000-8000-000000000090', 'b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
          'Préstamo de prueba', 'con_costo', 'prestamo', 'f9a00000-0000-4000-8000-000000000090', 1000, 'mensual', 2400);

-- ================================================================= 1. Estructura
select pruebas.ok(
  (select count(*) from pg_attribute a where a.attrelid = 'public.fin_estados_cuenta'::regclass and a.attnum > 0 and not a.attisdropped
      and a.attname in ('limite_disponible_origen', 'rectifica_a', 'limite_credito_centavos', 'pago_minimo_con_msi_centavos',
                        'iva_centavos', 'plantilla')
      and not a.attnotnull and not a.atthasdef) = 6,
  '1: las seis columnas nuevas existen, admiten nulo y no tienen valor por omisión (la app de hoy sigue guardando igual)');
select pruebas.ok(
  (select count(*) from pg_attribute a where a.attrelid = 'public.fin_estados_cuenta'::regclass and a.attname = 'limite_disponible_centavos') = 1,
  '1: limite_disponible_centavos (de 20261159) sigue siendo una sola columna: no se duplicó');
select pruebas.igual(
  (select format_type(a.atttypid, a.atttypmod) from pg_attribute a
    where a.attrelid = 'public.fin_estados_cuenta'::regclass and a.attname = 'limite_credito_centavos'), 'bigint',
  '1: el dinero nuevo es bigint de centavos');
select pruebas.ok(
  (select array_agg(a.attname::text order by a.attnum) from pg_attribute a
    where a.attrelid = 'public.fin_v_estados_cuenta_vigentes'::regclass and a.attnum > 19 and not a.attisdropped)
  = array['limite_disponible_origen', 'rectifica_a', 'limite_credito_centavos', 'pago_minimo_con_msi_centavos', 'iva_centavos', 'plantilla'],
  '1: la vista de vigentes expone las columnas nuevas al final, después de limite_disponible_centavos (la 19)');
select pruebas.ok(
  (select c.reloptions::text like '%security_invoker=true%' from pg_class c where c.oid = 'public.fin_v_estados_cuenta_vigentes'::regclass),
  '1: la vista sigue con security_invoker (respeta la RLS de quien lee)');
select pruebas.ok(
  (select count(*) from pg_trigger t where t.tgrelid = 'public.fin_estados_cuenta'::regclass and not t.tgisinternal
      and t.tgname in ('fin_a_una_vez', 'fin_b_validar', 'fin_c_rectifica', 'fin_solo_agregar', 'fin_sin_truncate', 'fin_z_bitacora')) = 6,
  '1: la tabla conserva sus disparadores (idempotencia, validar, solo agregar, bitácora) y suma fin_c_rectifica');
select pruebas.ok(
  (select string_agg(t.tgname, ',' order by t.tgname) from pg_trigger t
    where t.tgrelid = 'public.fin_estados_cuenta'::regclass and not t.tgisinternal and (t.tgtype & 2) = 2 and (t.tgtype & 4) = 4)
  = 'fin_a_una_vez,fin_b_validar,fin_c_rectifica',
  '1: antes del INSERT corren, en este orden, la idempotencia, la clase tarjeta y la rectificación');
select pruebas.ok(not has_function_privilege('authenticated', 'public.fin_estados_cuenta_rectifica_validar()', 'EXECUTE')
  and not has_function_privilege('anon', 'public.fin_estados_cuenta_rectifica_validar()', 'EXECUTE'),
  '1: la función del disparador no es llamable desde la API');
select pruebas.ok(
  not exists (select 1 from pg_constraint c where c.conrelid = 'public.fin_estados_cuenta'::regclass and c.contype = 'c'
              and pg_get_constraintdef(c.oid) like '%limite_disponible_centavos%'),
  '1: ninguna de las reglas nuevas es un check sobre limite_disponible_centavos (puede ser negativo)');

-- ================================================================= 2. La app de hoy (sin las columnas nuevas) guarda igual
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(pruebas.estado('f9100000-0000-4000-8000-000000000001', 'f9b00000-0000-4000-8000-000000000001',
                                  pruebas.libro_personal('ana@ejemplo.test'), '2026-11-14') is not null,
  '2: un estado manual sin ninguna columna nueva entra igual que antes');
select pruebas.ok(
  (select e.limite_disponible_origen is null and e.rectifica_a is null and e.limite_credito_centavos is null
      and e.pago_minimo_con_msi_centavos is null and e.iva_centavos is null and e.plantilla is null and e.via = 'manual'
     from public.fin_v_estados_cuenta_vigentes e where e.id = 'f9100000-0000-4000-8000-000000000001'),
  '2: … y las columnas nuevas quedan en nulo');
-- La app de la semana pasada ya mandaba el límite disponible (de 20261159) sin su origen: entra y el origen queda nulo.
select pruebas.ok(pruebas.estado('f9100000-0000-4000-8000-000000000002', 'f9b00000-0000-4000-8000-000000000001',
                                  pruebas.libro_personal('ana@ejemplo.test'), '2026-12-14', p_ldo => -12000) is not null,
  '2: un límite disponible sin origen (como lo manda la app de 20261159) entra, con signo');

-- ================================================================= 3. via admite pdf, y las columnas del lector
select pruebas.ok(pruebas.estado('f9100000-0000-4000-8000-000000000010', 'f9b00000-0000-4000-8000-000000000001',
                                  pruebas.libro_personal('ana@ejemplo.test'), '2027-01-14', p_via => 'pdf',
                                  p_ldo => 650000, p_origen => 'pdf', p_credito => 2000000, p_min_msi => 120000, p_iva => 3200,
                                  p_plantilla => 'banco_ejemplo/tarjeta@1') is not null,
  '3: el lector de PDF guarda un estado con via pdf, plantilla, límite disponible y de crédito, mínimo con mensualidades e IVA');
select pruebas.igual(
  (select e.via || ':' || e.limite_disponible_origen || ':' || e.limite_credito_centavos || ':' || e.pago_minimo_con_msi_centavos || ':'
          || e.iva_centavos || ':' || e.plantilla || ':' || e.limite_disponible_centavos
     from public.fin_v_estados_cuenta_vigentes e where e.id = 'f9100000-0000-4000-8000-000000000010'),
  'pdf:pdf:2000000:120000:3200:banco_ejemplo/tarjeta@1:650000', '3: la vista de vigentes lo expone completo');
select pruebas.falla($$select pruebas.estado(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    '2027-02-14', p_via => 'imagen')$$, '3: otra via (imagen) se rechaza', '23514');
select pruebas.falla($$select pruebas.estado(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    '2027-02-14', p_via => 'PDF')$$, '3: «PDF» en mayúsculas no es una vía', '23514');
select pruebas.falla($$select pruebas.estado(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    '2027-02-14', p_ldo => 1, p_origen => 'pdf')$$, '3: un límite disponible «leído del PDF» exige via pdf', '23514');
select pruebas.falla($$select pruebas.estado(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    '2027-02-14', p_ldo => 1, p_origen => 'otro')$$, '3: el origen del límite es manual o pdf', '23514');
select pruebas.falla($$select pruebas.estado(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    '2027-02-14', p_origen => 'manual')$$, '3: un origen sin límite disponible se rechaza', '23514');
select pruebas.falla($$select pruebas.estado(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    '2027-02-14', p_plantilla => 'banco_ejemplo/tarjeta@1')$$, '3: una plantilla exige via pdf', '23514');
select pruebas.falla($$select pruebas.estado(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    '2027-02-14', p_via => 'pdf', p_plantilla => 'Banco Ejemplo, terminación 0000')$$, '3: la plantilla es emisor/tarjeta@N (nada de texto libre ni nombres)', '23514');
select pruebas.falla($$select pruebas.estado(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    '2027-02-14', p_via => 'pdf', p_plantilla => 'banco_ejemplo/tarjeta@')$$, '3: … ni sin versión', '23514');
select pruebas.falla($$select pruebas.estado(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    '2027-02-14', p_credito => -1)$$, '3: el límite de crédito no es negativo', '23514');
select pruebas.falla($$select pruebas.estado(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    '2027-02-14', p_min_msi => -1)$$, '3: el pago mínimo con mensualidades no es negativo', '23514');
select pruebas.falla($$select pruebas.estado(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    '2027-02-14', p_iva => -1)$$, '3: el IVA no es negativo', '23514');
select pruebas.ok(pruebas.estado('f9100000-0000-4000-8000-000000000011', 'f9b00000-0000-4000-8000-000000000001',
                                  pruebas.libro_personal('ana@ejemplo.test'), '2027-03-14', p_credito => 0, p_min_msi => 0, p_iva => 0) is not null,
  '3: el cero es un valor válido de las informativas (un estado sin IVA, por ejemplo)');
-- Una tarjeta que no es tarjeta sigue sin tener estado (regla de la Fase 2).
select pruebas.falla($$select pruebas.estado(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000090', pruebas.libro_personal('ana@ejemplo.test'),
    '2027-02-14', p_via => 'pdf')$$, '3: un estado de cuenta es de una deuda de clase tarjeta (también con via pdf)', '22023');

-- ================================================================= 4. Rectificar: agregar otro registro del mismo corte
-- Corte 14/ene/2027: el estado leído del PDF (…0010, límite disponible $6,500.00) lo rectifica a mano a $6,050.00.
select pruebas.ok(pruebas.estado('f9100000-0000-4000-8000-000000000020', 'f9b00000-0000-4000-8000-000000000001',
                                  pruebas.libro_personal('ana@ejemplo.test'), '2027-01-14', '2026-12-09 12:01-06', p_via => 'pdf',
                                  p_ldo => 605000, p_origen => 'manual', p_rectifica => 'f9100000-0000-4000-8000-000000000010',
                                  p_credito => 2000000, p_min_msi => 120000, p_iva => 3200, p_plantilla => 'banco_ejemplo/tarjeta@1') is not null,
  '4: rectificar es AGREGAR otro registro del mismo corte, con rectifica_a y origen manual');
select pruebas.igual(
  (select e.id::text || ':' || e.limite_disponible_centavos || ':' || e.limite_disponible_origen
     from public.fin_v_estados_cuenta_vigentes e
    where e.deuda_id = 'f9b00000-0000-4000-8000-000000000001' and e.fecha_corte = '2027-01-14'),
  'f9100000-0000-4000-8000-000000000020:605000:manual', '4: lo vigente del corte es la rectificación…');
select pruebas.igual(
  (select count(*)::int from public.fin_estados_cuenta where deuda_id = 'f9b00000-0000-4000-8000-000000000001' and fecha_corte = '2027-01-14'), 2,
  '4: … y el anterior queda como historial, intacto');
select pruebas.igual(
  (select e.limite_disponible_centavos || ':' || e.limite_disponible_origen || ':' || (e.rectifica_a is null)
     from public.fin_estados_cuenta e where e.id = 'f9100000-0000-4000-8000-000000000010'),
  '650000:pdf:true', '4: el registro leído del PDF no cambió (650000, origen pdf, sin rectifica_a)');
-- Idempotencia por id: reenviar la misma rectificación no hace nada; el mismo id con otro contenido da 23505.
select pruebas.igual(pruebas.afecta($$insert into public.fin_estados_cuenta (id, hogar_id, libro_id, deuda_id, fecha_corte, fecha_limite_pago,
    saldo_al_corte_centavos, pago_minimo_centavos, pago_sin_intereses_centavos, registrado_en, via, limite_disponible_centavos,
    limite_disponible_origen, rectifica_a, limite_credito_centavos, pago_minimo_con_msi_centavos, iva_centavos, plantilla)
  values ('f9100000-0000-4000-8000-000000000020', 'b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
          'f9b00000-0000-4000-8000-000000000001', '2027-01-14', '2027-02-03', 1000000, 50000, 1000000, '2026-12-09 12:01-06', 'pdf', 605000,
          'manual', 'f9100000-0000-4000-8000-000000000010', 2000000, 120000, 3200, 'banco_ejemplo/tarjeta@1')$$), 0,
  '4: reenviar la misma rectificación (mismo id y contenido) no inserta nada y no falla');
select pruebas.falla($$select pruebas.estado('f9100000-0000-4000-8000-000000000020', 'f9b00000-0000-4000-8000-000000000001',
    pruebas.libro_personal('ana@ejemplo.test'), '2027-01-14', '2026-12-09 12:01-06', p_via => 'pdf', p_ldo => 999999, p_origen => 'manual',
    p_rectifica => 'f9100000-0000-4000-8000-000000000010', p_credito => 2000000, p_min_msi => 120000, p_iva => 3200,
    p_plantilla => 'banco_ejemplo/tarjeta@1')$$, '4: el mismo id con otro límite no se edita: 23505', '23505');
-- Una segunda rectificación (otro valor, otro id) corrige a la primera.
select pruebas.ok(pruebas.estado('f9100000-0000-4000-8000-000000000021', 'f9b00000-0000-4000-8000-000000000001',
                                  pruebas.libro_personal('ana@ejemplo.test'), '2027-01-14', '2026-12-09 12:02-06', p_via => 'pdf',
                                  p_ldo => -52000, p_origen => 'manual', p_rectifica => 'f9100000-0000-4000-8000-000000000020') is not null,
  '4: se puede rectificar una rectificación, y a un valor negativo (sobregiro)');
select pruebas.igual(
  (select e.limite_disponible_centavos from public.fin_v_estados_cuenta_vigentes e
    where e.deuda_id = 'f9b00000-0000-4000-8000-000000000001' and e.fecha_corte = '2027-01-14'), -52000::bigint,
  '4: la vigente es la última, con su signo');
-- Lo que se rechaza.
select pruebas.falla($$select pruebas.estado(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    '2027-01-14', p_ldo => 1, p_origen => 'manual', p_rectifica => 'f9100000-0000-4000-8000-000000000999')$$,
  '4: rectificar un estado que no existe da 23503 (la cola lo reintenta)', '23503');
select pruebas.falla($$select pruebas.estado('f9100000-0000-4000-8000-000000000030', 'f9b00000-0000-4000-8000-000000000001',
    pruebas.libro_personal('ana@ejemplo.test'), '2027-01-14', p_ldo => 1, p_origen => 'manual', p_rectifica => 'f9100000-0000-4000-8000-000000000030')$$,
  '4: un estado no se rectifica a sí mismo', '23514');
select pruebas.falla($$select pruebas.estado(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    '2027-04-14', p_ldo => 1, p_origen => 'manual', p_rectifica => 'f9100000-0000-4000-8000-000000000010')$$,
  '4: no se rectifica el estado de OTRO corte de la misma tarjeta', '23514');
select pruebas.falla($$select pruebas.estado(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000002', pruebas.libro_personal('ana@ejemplo.test'),
    '2027-01-14', p_ldo => 1, p_origen => 'manual', p_rectifica => 'f9100000-0000-4000-8000-000000000010')$$,
  '4: ni el del mismo corte de OTRA tarjeta', '23514');
select pruebas.falla($$select pruebas.estado(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    '2027-01-14', p_rectifica => 'f9100000-0000-4000-8000-000000000010')$$,
  '4: una rectificación sin límite disponible se rechaza', '23514');
select pruebas.falla($$select pruebas.estado(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    '2027-01-14', p_via => 'pdf', p_ldo => 1, p_origen => 'pdf', p_rectifica => 'f9100000-0000-4000-8000-000000000010')$$,
  '4: rectificar es a mano: con origen pdf se rechaza', '23514');
-- Un estado de OTRO libro no se puede rectificar desde este (el error no revela nada del libro ajeno).
select pruebas.como_postgres();
insert into public.fin_estados_cuenta (id, hogar_id, libro_id, deuda_id, fecha_corte, fecha_limite_pago, saldo_al_corte_centavos,
    pago_minimo_centavos, pago_sin_intereses_centavos, registrado_en, registrado_por)
  values ('f9100000-0000-4000-8000-000000000040', 'b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001',
          'f9b00000-0000-4000-8000-000000000003', '2027-01-14', '2027-02-03', 1, 1, 1, '2026-12-09 12:00-06', pruebas.id_persona('ana@ejemplo.test'));
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$select pruebas.estado(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    '2027-01-14', p_ldo => 1, p_origen => 'manual', p_rectifica => 'f9100000-0000-4000-8000-000000000040')$$,
  '4: rectificar un estado de otro libro (la tarjeta de la casa) se rechaza', '23514');
-- Solo agregar.
select pruebas.falla($$update public.fin_estados_cuenta set limite_credito_centavos = 1$$, '4: nadie edita las columnas nuevas', '42501');
select pruebas.falla($$update public.fin_estados_cuenta set rectifica_a = null$$, '4: ni suelta la rectificación', '42501');
select pruebas.falla($$delete from public.fin_estados_cuenta$$, '4: ni se borra un estado de cuenta', '42501');
select pruebas.como_postgres();
select pruebas.falla($$update public.fin_estados_cuenta set iva_centavos = 1$$, '4: ni el dueño de la tabla edita', '42501');
select pruebas.falla($$delete from public.fin_estados_cuenta where id = 'f9100000-0000-4000-8000-000000000020'$$, '4: ni el dueño de la tabla borra', '42501');
select pruebas.falla($$truncate public.fin_estados_cuenta$$, '4: ni vacía la tabla', '42501');

-- ================================================================= 5. Privilegios por columna
select pruebas.ok(
  (select bool_and(has_column_privilege('authenticated', 'public.fin_estados_cuenta', c, 'INSERT')
                   and not has_column_privilege('authenticated', 'public.fin_estados_cuenta', c, 'UPDATE')
                   and not has_column_privilege('anon', 'public.fin_estados_cuenta', c, 'INSERT')
                   and not has_column_privilege('anon', 'public.fin_estados_cuenta', c, 'SELECT'))
     from unnest(array['limite_disponible_origen', 'rectifica_a', 'limite_credito_centavos', 'pago_minimo_con_msi_centavos',
                       'iva_centavos', 'plantilla', 'limite_disponible_centavos', 'pagos_al_corte_centavos', 'via']) c),
  '5: cada columna nueva (y las de antes) se inserta, no se actualiza, y anon no la lee ni la escribe');
select pruebas.ok(has_table_privilege('authenticated', 'public.fin_estados_cuenta', 'SELECT')
  and not has_table_privilege('authenticated', 'public.fin_estados_cuenta', 'UPDATE')
  and not has_table_privilege('authenticated', 'public.fin_estados_cuenta', 'DELETE')
  and not has_table_privilege('authenticated', 'public.fin_estados_cuenta', 'TRUNCATE'),
  '5: la tabla se lee y se agrega; nadie la actualiza, borra ni vacía');

-- ================================================================= 6. D19: quién ve y quién escribe lo nuevo
select pruebas.como('alex@ejemplo.test');
select pruebas.igual((select count(*)::int from public.fin_v_estados_cuenta_vigentes where id = 'f9100000-0000-4000-8000-000000000021'), 0,
  '6: la pareja no ve el estado de cuenta (ni sus columnas nuevas) del libro personal de Ana');
select pruebas.igual((select count(*)::int from public.fin_estados_cuenta where deuda_id = 'f9b00000-0000-4000-8000-000000000001'), 0,
  '6: ni el historial de la tabla');
select pruebas.falla($$select pruebas.estado(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    '2027-05-14', p_via => 'pdf', p_ldo => 1, p_origen => 'pdf', p_plantilla => 'banco_ejemplo/tarjeta@1')$$,
  '6: la pareja no agrega un estado leído de PDF al libro de Ana', '42501');
select pruebas.falla($$select pruebas.estado(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    '2027-01-14', p_ldo => 1, p_origen => 'manual', p_rectifica => 'f9100000-0000-4000-8000-000000000010')$$,
  '6: ni rectifica un límite disponible del libro de Ana', '42501');
-- Pero sí en el libro que comparten: Ana y Alex escriben en la tarjeta de la casa, y los dos ven lo nuevo.
select pruebas.ok(pruebas.estado('f9100000-0000-4000-8000-000000000041', 'f9b00000-0000-4000-8000-000000000003', 'f1000000-0000-4000-8000-000000000001',
                                  '2027-01-14', '2026-12-09 12:05-06', p_ldo => 77000, p_origen => 'manual',
                                  p_rectifica => 'f9100000-0000-4000-8000-000000000040') is not null,
  '6: Alex rectifica el límite disponible en el libro compartido, donde sí escribe');
select pruebas.como('ana@ejemplo.test');
select pruebas.igual((select e.limite_disponible_centavos || ':' || e.limite_disponible_origen from public.fin_v_estados_cuenta_vigentes e
                       where e.deuda_id = 'f9b00000-0000-4000-8000-000000000003'), '77000:manual',
  '6: Ana ve la rectificación de Alex en el compartido');
select pruebas.como('carla@ejemplo.test');
select pruebas.igual((select count(*)::int from public.fin_v_estados_cuenta_vigentes) + (select count(*)::int from public.fin_estados_cuenta), 0,
  '6: la familiar no ve ningún estado de cuenta');
select pruebas.falla($$select pruebas.estado(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000003', 'f1000000-0000-4000-8000-000000000001',
    '2027-06-14', p_via => 'pdf')$$, '6: la familiar no agrega estados, ni siquiera en el compartido', '42501');
select pruebas.como('diana@ejemplo.test');
select pruebas.igual((select count(*)::int from public.fin_estados_cuenta), 0, '6: la cuidadora no ve ningún estado de cuenta');
select pruebas.falla($$select pruebas.estado(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000003', 'f1000000-0000-4000-8000-000000000001',
    '2027-06-14', p_via => 'pdf')$$, '6: ni agrega', '42501');
select pruebas.como('casa@ejemplo.test');
select pruebas.igual((select count(*)::int from public.fin_estados_cuenta), 0, '6: la cuenta Casa no ve ningún estado de cuenta');
select pruebas.falla($$select pruebas.estado(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000003', 'f1000000-0000-4000-8000-000000000001',
    '2027-06-14', p_via => 'pdf')$$, '6: ni agrega', '42501');
select pruebas.como('marta@ejemplo.test');
select public.fin_registrar_consulta_maestra(pruebas.libro_personal('ana@ejemplo.test'));
select pruebas.igual((select count(*)::int from public.fin_estados_cuenta where deuda_id = 'f9b00000-0000-4000-8000-000000000001'), 6,
  '6: la cuenta maestra lee el historial de Ana solo con una consulta vigente (solo lectura)');
select pruebas.falla($$select pruebas.estado(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    '2027-06-14', p_ldo => 1, p_origen => 'manual', p_rectifica => 'f9100000-0000-4000-8000-000000000010')$$,
  '6: la cuenta maestra (solo lectura) no rectifica, ni con una consulta vigente', '42501');
select pruebas.como('elena@ejemplo.test');
select pruebas.igual((select count(*)::int from public.fin_v_estados_cuenta_vigentes), 0, '6: otro hogar no ve ningún estado de cuenta de este');
select pruebas.falla($$select pruebas.estado(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    '2027-06-14', p_via => 'pdf')$$, '6: la dueña de otro hogar no agrega al libro de Ana', '42501');
select pruebas.como_anon();
select pruebas.falla($$select iva_centavos from public.fin_estados_cuenta$$, '6: anon no lee las columnas nuevas', '42501');
select pruebas.falla($$select pruebas.estado(gen_random_uuid(), 'f9b00000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
    '2027-06-14', p_via => 'pdf')$$, '6: ni escribe', '42501');

-- ================================================================= 7. La regla de «pagos al corte» de 20261150 sigue en la vista
select pruebas.como_postgres();
insert into public.fin_estados_cuenta (id, hogar_id, libro_id, deuda_id, fecha_corte, fecha_limite_pago, saldo_al_corte_centavos,
    pago_minimo_centavos, pago_sin_intereses_centavos, registrado_en, registrado_por, pagos_al_corte_centavos)
  values ('f9100000-0000-4000-8000-000000000050', 'b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
          'f9b00000-0000-4000-8000-000000000002', '2000-01-01', '2000-01-21', 1, 1, 1, '2000-01-01 09:00-06',
          pruebas.id_persona('ana@ejemplo.test'), 0);
select pruebas.ok((select pagos_al_corte_centavos is null from public.fin_v_estados_cuenta_vigentes where id = 'f9100000-0000-4000-8000-000000000050'),
  '7: un cero por omisión anterior a 20261150 sigue saliendo como «sin dato»');

-- ================================================================= 8. La terminación de la tarjeta en su ficha
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.fin_deudas set terminacion = '0000' where id = 'f9b00000-0000-4000-8000-000000000001'$$), 1,
  '8: Ana recuerda la terminación (0000, inventada) en la ficha de su tarjeta');
select pruebas.igual((select terminacion from public.fin_deudas where id = 'f9b00000-0000-4000-8000-000000000001'), '0000',
  '8: queda guardada');
select pruebas.igual(pruebas.afecta($$update public.fin_deudas set terminacion = null where id = 'f9b00000-0000-4000-8000-000000000001'$$), 1,
  '8: y se puede quitar (nula)');
select pruebas.falla($$update public.fin_deudas set terminacion = '123' where id = 'f9b00000-0000-4000-8000-000000000001'$$, '8: tres dígitos no son una terminación', '23514');
select pruebas.falla($$update public.fin_deudas set terminacion = '12345' where id = 'f9b00000-0000-4000-8000-000000000001'$$, '8: cinco tampoco (no se guarda más del número)', '23514');
select pruebas.falla($$update public.fin_deudas set terminacion = 'ab12' where id = 'f9b00000-0000-4000-8000-000000000001'$$, '8: ni letras', '23514');
select pruebas.falla($$update public.fin_deudas set terminacion = ' 000' where id = 'f9b00000-0000-4000-8000-000000000001'$$, '8: ni espacios', '23514');
select pruebas.falla($$update public.fin_deudas set terminacion = '0000' where id = 'f9b00000-0000-4000-8000-000000000090'$$,
  '8: una deuda que no es tarjeta no lleva terminación', '23514');
select pruebas.ok(pruebas.afecta($$update public.fin_deudas set terminacion = '0000' where id = 'f9b00000-0000-4000-8000-000000000001'$$) = 1,
  '8: se vuelve a poner');
select pruebas.ok(not exists (select 1 from public.bitacora b where b.tabla = 'fin_deudas' and b.registro_id = 'f9b00000-0000-4000-8000-000000000001'
                                and b.detalle::text like '%terminacion%'),
  '8: la bitácora de la deuda no copia la terminación');
select pruebas.ok(exists (select 1 from public.bitacora b where b.tabla = 'fin_deudas' and b.registro_id = 'f9b00000-0000-4000-8000-000000000001'),
  '8: … aunque sí registra el cambio');
select pruebas.ok(has_column_privilege('authenticated', 'public.fin_deudas', 'terminacion', 'INSERT')
  and has_column_privilege('authenticated', 'public.fin_deudas', 'terminacion', 'UPDATE')
  and has_column_privilege('authenticated', 'public.fin_deudas', 'tasa_pendiente', 'UPDATE')
  and has_column_privilege('authenticated', 'public.fin_deudas', 'fecha_limite', 'INSERT')
  and not has_column_privilege('anon', 'public.fin_deudas', 'terminacion', 'SELECT'),
  '8: el grant repite la lista completa (las columnas de antes siguen) y anon no ve la terminación');
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.fin_deudas set terminacion = '9999' where id = 'f9b00000-0000-4000-8000-000000000001'$$), 0,
  '8: la pareja no cambia la ficha de la tarjeta de Ana (0 filas)');
select pruebas.como('carla@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.fin_deudas set terminacion = '9999' where id = 'f9b00000-0000-4000-8000-000000000001'$$), 0,
  '8: la familiar tampoco');
select pruebas.como('marta@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.fin_deudas set terminacion = '9999' where id = 'f9b00000-0000-4000-8000-000000000001'$$), 0,
  '8: la cuenta maestra tampoco (solo lectura)');
select pruebas.como_anon();
select pruebas.falla($$update public.fin_deudas set terminacion = '9999'$$, '8: anon no escribe la ficha', '42501');
select pruebas.como_postgres();
select pruebas.igual((select terminacion from public.fin_deudas where id = 'f9b00000-0000-4000-8000-000000000001'), '0000',
  '8: ningún ataque cambió la terminación');

rollback;
