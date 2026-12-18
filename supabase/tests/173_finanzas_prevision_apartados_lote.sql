-- Migración 20261188: fin_prevision_apartados(p_libro) devuelve el apartado de todos los sobres abiertos en una llamada (H-R1).
-- Coincide con fin_prevision_apartado por sobre; libro sin sobres; sobre cancelado (anulado) no aparece; uno pagado tampoco (estado distinto de apartando); libro ajeno, anon, familiar,
-- cuidadora y tablet pública rechazados; los mensajes no llevan cifras. Todo inventado (Hogar Ejemplo).
begin;

create function pg_temp.mov(p_id uuid, p_monto bigint, p_fecha date) returns uuid language sql as $$
  insert into public.fin_movimientos (id, hogar_id, tipo, fecha, registrado_en, cuenta_origen_id, cuenta_destino_id, monto_centavos)
  values (p_id, 'b0000000-0000-4000-8000-000000000001', 'gasto', p_fecha, '2026-12-11 12:00:00-06', 'c5000000-0000-4000-8000-000000000001',
          'c2000000-0000-4000-8000-000000000010', p_monto)
  returning id
$$;
grant execute on function pg_temp.mov(uuid, bigint, date) to authenticated;

select pruebas.como('ana@ejemplo.test');
select public.fin_prevision_crear('a1730000-0000-4000-8000-00000000000a', 'f1000000-0000-4000-8000-000000000001', 'Predial A (ejemplo)',
  'c2000000-0000-4000-8000-000000000010', 156000, '2027-03-29', null, 12::smallint, p_apartado_inicial => 5000);
select public.fin_prevision_crear('a1730000-0000-4000-8000-00000000000b', 'f1000000-0000-4000-8000-000000000001', 'Seguro B (ejemplo)',
  'c2000000-0000-4000-8000-000000000010', 100000, '2027-06-30', null, 12::smallint, p_apartado_inicial => 7000);
select public.fin_prevision_crear('a1730000-0000-4000-8000-00000000000c', 'f1000000-0000-4000-8000-000000000001', 'Pago C (ejemplo)',
  'c2000000-0000-4000-8000-000000000010', 80000, '2027-09-30', null, null);
select public.fin_prevision_crear('a1730000-0000-4000-8000-00000000000d', 'f1000000-0000-4000-8000-000000000001', 'Pago D (ejemplo)',
  'c2000000-0000-4000-8000-000000000010', 60000, '2027-10-30', null, null);
select pruebas.como_postgres();
-- semanas y aportaciones: A y B aportan 1,000 por semana; se cierran las dos primeras
insert into public.fin_semanas (id, hogar_id, libro_id, semana_inicio, estado)
select ('e1730000-0000-4000-8000-0000000000' || lpad(g::text, 2, '0'))::uuid, 'b0000000-0000-4000-8000-000000000001',
       'f1000000-0000-4000-8000-000000000001', date '2027-01-04' + (g - 1) * 7, 'borrador'
  from generate_series(1, 3) g;
insert into public.fin_partidas_semana (hogar_id, semana_id, origen, origen_id, tipo, asignado)
select 'b0000000-0000-4000-8000-000000000001', w.id, 'prevision', md5('sobre_prevision:' || x || ':1')::uuid, 'reserva', 1000
  from public.fin_semanas w,
       unnest(array['a1730000-0000-4000-8000-00000000000a', 'a1730000-0000-4000-8000-00000000000b']) x
 where w.id::text like 'e1730000%';
do $$ declare r record; begin
  for r in select id from public.fin_semanas where id::text like 'e1730000%' and semana_inicio < '2027-01-18' order by semana_inicio loop
    insert into public.fin_cierres (hogar_id, semana_id, version, ingreso_real, gasto_real, activos, pasivos, patrimonio, cerrado_por)
    values ('b0000000-0000-4000-8000-000000000001', r.id, 1, 0, 0, 0, 0, 0, pruebas.id_persona('ana@ejemplo.test'));
    update public.fin_semanas set estado = 'por_cerrar' where id = r.id;
    update public.fin_semanas set estado = 'cerrada' where id = r.id;
  end loop;
end $$;
-- D se cancela (queda fuera)
update public.fin_sobres_prevision set estado = 'cancelado' where gasto_id = 'a1730000-0000-4000-8000-00000000000d';
select pruebas.como('ana@ejemplo.test');
-- E: pago único que se liquida de verdad (queda 'pagado')
select public.fin_prevision_crear('a1730000-0000-4000-8000-00000000000e', 'f1000000-0000-4000-8000-000000000001', 'Pago E (ejemplo)',
  'c2000000-0000-4000-8000-000000000010', 50000, '2027-02-28', null, null);
select pg_temp.mov('d1730000-0000-4000-8000-00000000000e', 50000, '2027-02-28');
select public.fin_prevision_vincular_pago(md5('sobre_prevision:a1730000-0000-4000-8000-00000000000e:1')::uuid, 'd1730000-0000-4000-8000-00000000000e');
select pruebas.ok((select estado = 'pagado' from public.fin_sobres_prevision where id = md5('sobre_prevision:a1730000-0000-4000-8000-00000000000e:1')::uuid),
  '0: el sobre E quedó pagado');

-- ---------------------------------------------------------------- 1: coincide con la función por sobre
select pruebas.igual((select count(*)::int from public.fin_prevision_apartados('f1000000-0000-4000-8000-000000000001')), 3,
  '1: aparecen los tres sobres abiertos (A, B y C), no el cancelado');
select pruebas.ok((select bool_and(a.apartado_centavos is not distinct from public.fin_prevision_apartado(a.sobre_id))
                     from public.fin_prevision_apartados('f1000000-0000-4000-8000-000000000001') a),
  '1: cada valor del lote es igual al de fin_prevision_apartado por sobre');
select pruebas.igual((select a.apartado_centavos from public.fin_prevision_apartados('f1000000-0000-4000-8000-000000000001') a
                       where a.sobre_id = md5('sobre_prevision:a1730000-0000-4000-8000-00000000000a:1')::uuid), 7000::bigint,
  '1: A = 5,000 iniciales + 2,000 de dos semanas cerradas');
select pruebas.igual((select a.apartado_centavos from public.fin_prevision_apartados('f1000000-0000-4000-8000-000000000001') a
                       where a.sobre_id = md5('sobre_prevision:a1730000-0000-4000-8000-00000000000b:1')::uuid), 9000::bigint,
  '1: B = 7,000 iniciales + 2,000');
select pruebas.igual((select a.apartado_centavos from public.fin_prevision_apartados('f1000000-0000-4000-8000-000000000001') a
                       where a.sobre_id = md5('sobre_prevision:a1730000-0000-4000-8000-00000000000c:1')::uuid), 0::bigint,
  '1: C sin apartado ni aportaciones = 0');
select pruebas.igual((select count(*)::int from public.fin_prevision_apartados('f1000000-0000-4000-8000-000000000001')
                       where sobre_id = md5('sobre_prevision:a1730000-0000-4000-8000-00000000000d:1')::uuid), 0,
  '1: el sobre cancelado no aparece');
select pruebas.igual((select count(*)::int from public.fin_prevision_apartados('f1000000-0000-4000-8000-000000000001')
                       where sobre_id = md5('sobre_prevision:a1730000-0000-4000-8000-00000000000e:1')::uuid), 0,
  '1: el sobre pagado no aparece');

-- ---------------------------------------------------------------- 3: libro sin sobres
select pruebas.como_postgres();
update public.fin_sobres_prevision set estado = 'cancelado' where libro_id = 'f1000000-0000-4000-8000-000000000001' and estado = 'apartando';
select pruebas.como('ana@ejemplo.test');
select pruebas.igual((select count(*)::int from public.fin_prevision_apartados('f1000000-0000-4000-8000-000000000001')), 0,
  '3: un libro sin sobres abiertos devuelve cero filas, sin error');

-- ---------------------------------------------------------------- 4: rechazos
select pruebas.falla($$select * from public.fin_prevision_apartados(null)$$, '4: libro nulo', '22023');
select pruebas.falla($$select * from public.fin_prevision_apartados(gen_random_uuid())$$, '4: un libro que no existe responde como uno sin permiso', '42501');
select pruebas.como('elena@ejemplo.test');
select pruebas.falla($$select * from public.fin_prevision_apartados('f1000000-0000-4000-8000-000000000001')$$, '4: un libro ajeno (otro hogar) se rechaza', '42501');
select pruebas.como('carla@ejemplo.test');
select pruebas.falla($$select * from public.fin_prevision_apartados('f1000000-0000-4000-8000-000000000001')$$, '4: la familiar no lee', '42501');
select pruebas.como('diana@ejemplo.test');
select pruebas.falla($$select * from public.fin_prevision_apartados('f1000000-0000-4000-8000-000000000001')$$, '4: la cuidadora no lee', '42501');
select pruebas.como('casa@ejemplo.test');
select pruebas.falla($$select * from public.fin_prevision_apartados('f1000000-0000-4000-8000-000000000001')$$, '4: la tablet pública no lee', '42501');
select pruebas.como_anon();
select pruebas.falla($$select * from public.fin_prevision_apartados('f1000000-0000-4000-8000-000000000001')$$, '4: anon no ejecuta', '42501');

-- ---------------------------------------------------------------- 5: mensajes sin cifras
select pruebas.como('elena@ejemplo.test');
do $$ declare v_msg text; begin
  begin
    perform * from public.fin_prevision_apartados('f1000000-0000-4000-8000-000000000001');
    raise exception 'FALLA: 5: se esperaba un error';
  exception when sqlstate '42501' then
    get stacked diagnostics v_msg = message_text;
    perform pruebas.ok(v_msg !~ '[0-9$]', '5: el mensaje de permiso no lleva cifras');
  end;
end $$;
select pruebas.como_postgres();
select pruebas.ok(has_function_privilege('authenticated', 'public.fin_prevision_apartados(uuid)', 'execute')
  and not has_function_privilege('anon', 'public.fin_prevision_apartados(uuid)', 'execute')
  and not has_function_privilege('public', 'public.fin_prevision_apartados(uuid)', 'execute'),
  '5: solo authenticated ejecuta la función');
rollback;
