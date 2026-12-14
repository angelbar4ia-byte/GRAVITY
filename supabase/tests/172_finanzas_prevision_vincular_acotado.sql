-- Migración 20261187: fin_prevision_vincular_pago cuenta la semana del pago en el sobrante (H-A3/S1) y acota fecha, monto y cuenta (S2).
-- Caso feliz del sobrante (143,000 cerradas + 13,000 de la semana del pago + pago 150,000 = sobran 6,000), semana ya cerrada (no cuenta dos
-- veces), destino remanente, tope al monto del ciclo, y ataques: fecha de 2020 o lejana, 1 centavo, monto desmedido, cuenta equivocada,
-- antes del pago del ciclo anterior. Los mensajes no llevan cifras. Todo inventado (Hogar Ejemplo).
begin;

create function pg_temp.mov(p_id uuid, p_monto bigint, p_fecha date, p_destino uuid default 'c2000000-0000-4000-8000-000000000010')
returns uuid language sql as $$
  insert into public.fin_movimientos (id, hogar_id, tipo, fecha, registrado_en, cuenta_origen_id, cuenta_destino_id, monto_centavos)
  values (p_id, 'b0000000-0000-4000-8000-000000000001', 'gasto', p_fecha, '2026-12-11 12:00:00-06', 'c5000000-0000-4000-8000-000000000001', p_destino, p_monto)
  returning id
$$;
grant execute on function pg_temp.mov(uuid, bigint, date, uuid) to authenticated;

-- 12 semanas (lunes 4/ene/2027 en adelante); cada sobre ciclo 1 de A, B y C aparta 13,000 por semana; se cierran las primeras 11.
create function pg_temp.cerrar(p_sem uuid) returns void language plpgsql as $$
begin
  insert into public.fin_cierres (hogar_id, semana_id, version, ingreso_real, gasto_real, activos, pasivos, patrimonio, cerrado_por)
  values ('b0000000-0000-4000-8000-000000000001', p_sem, 1, 0, 0, 0, 0, 0, pruebas.id_persona('ana@ejemplo.test'));
  update public.fin_semanas set estado = 'por_cerrar' where id = p_sem;
  update public.fin_semanas set estado = 'cerrada' where id = p_sem;
end $$;

select pruebas.como('ana@ejemplo.test');
-- A: predial anual 156,000 con vencimiento lunes 29/mar/2027 (sin categoría: se ata a la cuenta de gasto)
select public.fin_prevision_crear('a1720000-0000-4000-8000-00000000000a', 'f1000000-0000-4000-8000-000000000001', 'Predial A (ejemplo)',
  'c2000000-0000-4000-8000-000000000010', 156000, '2027-03-29', null, 12::smallint);
-- B: igual, pero con todas las semanas (también la del pago) ya cerradas
select public.fin_prevision_crear('a1720000-0000-4000-8000-00000000000b', 'f1000000-0000-4000-8000-000000000001', 'Predial B (ejemplo)',
  'c2000000-0000-4000-8000-000000000010', 156000, '2027-03-29', null, 12::smallint);
-- C: sobrante al remanente
select public.fin_prevision_crear('a1720000-0000-4000-8000-00000000000c', 'f1000000-0000-4000-8000-000000000001', 'Predial C (ejemplo)',
  'c2000000-0000-4000-8000-000000000010', 156000, '2027-03-29', null, 12::smallint);
-- D: sin ciclo del que depender (pagos únicos de ataque)
select public.fin_prevision_crear('a1720000-0000-4000-8000-00000000000d', 'f1000000-0000-4000-8000-000000000001', 'Seguro D (ejemplo)',
  'c2000000-0000-4000-8000-000000000010', 100000, '2027-06-30', null, 12::smallint);
select pruebas.como_postgres();
update public.fin_gastos_previsibles set sobrante_a = 'remanente' where id = 'a1720000-0000-4000-8000-00000000000c';
insert into public.fin_semanas (id, hogar_id, libro_id, semana_inicio, estado)
select ('e1720000-0000-4000-8000-0000000000' || lpad(g::text, 2, '0'))::uuid, 'b0000000-0000-4000-8000-000000000001',
       'f1000000-0000-4000-8000-000000000001', date '2027-01-04' + (g - 1) * 7, 'borrador'
  from generate_series(1, 12) g;
insert into public.fin_partidas_semana (hogar_id, semana_id, origen, origen_id, tipo, asignado)
select 'b0000000-0000-4000-8000-000000000001', w.id, 'prevision', md5('sobre_prevision:' || x || ':1')::uuid, 'reserva', 13000
  from public.fin_semanas w,
       unnest(array['a1720000-0000-4000-8000-00000000000a', 'a1720000-0000-4000-8000-00000000000b', 'a1720000-0000-4000-8000-00000000000c']) x
 where w.id::text like 'e1720000%';
do $$ declare r record; begin
  for r in select id from public.fin_semanas where id::text like 'e1720000%' and semana_inicio < '2027-03-22' order by semana_inicio loop
    perform pg_temp.cerrar(r.id);
  end loop;
end $$;

select pruebas.como('ana@ejemplo.test');
select pg_temp.mov('d1720000-0000-4000-8000-00000000000a', 150000, '2027-03-29');
select pg_temp.mov('d1720000-0000-4000-8000-00000000000b', 150000, '2027-03-29');
select pg_temp.mov('d1720000-0000-4000-8000-00000000000c', 150000, '2027-03-29');

-- ---------------------------------------------------------------- 1: sobrante (H-A3/S1)
select pruebas.igual(public.fin_prevision_apartado(md5('sobre_prevision:a1720000-0000-4000-8000-00000000000a:1')::uuid), 143000::bigint,
  '1: el apartado calculado sigue contando solo semanas cerradas (143,000)');
select pruebas.igual(public.fin_prevision_vincular_pago(md5('sobre_prevision:a1720000-0000-4000-8000-00000000000a:1')::uuid, 'd1720000-0000-4000-8000-00000000000a'),
  md5('sobre_prevision:a1720000-0000-4000-8000-00000000000a:2')::uuid, '1: se paga y nace el ciclo 2');
select pruebas.igual((select apartado_inicial_centavos from public.fin_sobres_prevision where id = md5('sobre_prevision:a1720000-0000-4000-8000-00000000000a:2')::uuid),
  6000::bigint, '1: sobran 6,000 (143,000 cerradas + 13,000 de la semana del pago - 150,000), no 0');
select pruebas.igual(public.fin_prevision_vincular_pago(md5('sobre_prevision:a1720000-0000-4000-8000-00000000000a:1')::uuid, 'd1720000-0000-4000-8000-00000000000a'),
  md5('sobre_prevision:a1720000-0000-4000-8000-00000000000a:2')::uuid, '1: repetir el pago es idempotente');
select pruebas.igual((select apartado_inicial_centavos from public.fin_sobres_prevision where id = md5('sobre_prevision:a1720000-0000-4000-8000-00000000000a:2')::uuid),
  6000::bigint, '1: y no cambia el sobrante');
select pruebas.como_postgres();
select pg_temp.cerrar('e1720000-0000-4000-8000-000000000012');
select pruebas.como('ana@ejemplo.test');
-- semana del pago ya cerrada: su aportación ya está en el saldo, no se cuenta dos veces (156,000 - 150,000)
select pruebas.igual(public.fin_prevision_vincular_pago(md5('sobre_prevision:a1720000-0000-4000-8000-00000000000b:1')::uuid, 'd1720000-0000-4000-8000-00000000000b'),
  md5('sobre_prevision:a1720000-0000-4000-8000-00000000000b:2')::uuid, '2: con la semana del pago cerrada también se paga');
select pruebas.igual((select apartado_inicial_centavos from public.fin_sobres_prevision where id = md5('sobre_prevision:a1720000-0000-4000-8000-00000000000b:2')::uuid),
  6000::bigint, '2: sobran 6,000 y no 19,000 (no se cuenta dos veces la semana cerrada)');
-- destino remanente: el ciclo siguiente arranca en cero
select pruebas.igual(public.fin_prevision_vincular_pago(md5('sobre_prevision:a1720000-0000-4000-8000-00000000000c:1')::uuid, 'd1720000-0000-4000-8000-00000000000c'),
  md5('sobre_prevision:a1720000-0000-4000-8000-00000000000c:2')::uuid, '3: con destino remanente se paga');
select pruebas.igual((select apartado_inicial_centavos from public.fin_sobres_prevision where id = md5('sobre_prevision:a1720000-0000-4000-8000-00000000000c:2')::uuid),
  0::bigint, '3: el ciclo siguiente arranca en cero (el sobrante vuelve al remanente)');

-- ---------------------------------------------------------------- 4: fecha (S2)
-- D vence el 30/jun/2027; ventana [1/abr/2027, 28/sep/2027] (90 días a cada lado)
select pg_temp.mov('d1720000-0000-4000-8000-0000000000e1', 100000, '2020-01-01');
select pg_temp.mov('d1720000-0000-4000-8000-0000000000e2', 100000, '2027-03-31');
select pg_temp.mov('d1720000-0000-4000-8000-0000000000e3', 100000, '2027-09-29');
select pg_temp.mov('d1720000-0000-4000-8000-0000000000e4', 100000, '2099-01-01');
select pg_temp.mov('d1720000-0000-4000-8000-0000000000e5', 1, '2020-01-01');
select pruebas.falla($$select public.fin_prevision_vincular_pago(md5('sobre_prevision:a1720000-0000-4000-8000-00000000000d:1')::uuid, 'd1720000-0000-4000-8000-0000000000e1')$$,
  '4: un gasto de 2020 no liquida un sobre de 2027', '22023');
select pruebas.falla($$select public.fin_prevision_vincular_pago(md5('sobre_prevision:a1720000-0000-4000-8000-00000000000d:1')::uuid, 'd1720000-0000-4000-8000-0000000000e2')$$,
  '4: un día antes de la ventana', '22023');
select pruebas.falla($$select public.fin_prevision_vincular_pago(md5('sobre_prevision:a1720000-0000-4000-8000-00000000000d:1')::uuid, 'd1720000-0000-4000-8000-0000000000e3')$$,
  '4: un día después de la ventana', '22023');
select pruebas.falla($$select public.fin_prevision_vincular_pago(md5('sobre_prevision:a1720000-0000-4000-8000-00000000000d:1')::uuid, 'd1720000-0000-4000-8000-0000000000e4')$$,
  '4: un gasto de 2099', '22023');
select pruebas.falla($$select public.fin_prevision_vincular_pago(md5('sobre_prevision:a1720000-0000-4000-8000-00000000000d:1')::uuid, 'd1720000-0000-4000-8000-0000000000e5')$$,
  '4: el caso del hallazgo: 1 centavo de 2020', '22023');
select pruebas.ok((select estado = 'apartando' and pago_movimiento_id is null from public.fin_sobres_prevision where id = md5('sobre_prevision:a1720000-0000-4000-8000-00000000000d:1')::uuid),
  '4: el sobre D sigue abierto tras los intentos');

-- ---------------------------------------------------------------- 5: monto y cuenta (S2)
select pg_temp.mov('d1720000-0000-4000-8000-0000000000f1', 1, '2027-06-30');
select pg_temp.mov('d1720000-0000-4000-8000-0000000000f2', 9999, '2027-06-30');
select pg_temp.mov('d1720000-0000-4000-8000-0000000000f3', 300001, '2027-06-30');
select pg_temp.mov('d1720000-0000-4000-8000-0000000000f4', 100000, '2027-06-30', 'c2000000-0000-4000-8000-000000000004');
select pruebas.falla($$select public.fin_prevision_vincular_pago(md5('sobre_prevision:a1720000-0000-4000-8000-00000000000d:1')::uuid, 'd1720000-0000-4000-8000-0000000000f1')$$,
  '5: 1 centavo en la fecha correcta no liquida 100,000', '22023');
select pruebas.falla($$select public.fin_prevision_vincular_pago(md5('sobre_prevision:a1720000-0000-4000-8000-00000000000d:1')::uuid, 'd1720000-0000-4000-8000-0000000000f2')$$,
  '5: menos de la décima parte del objetivo (9,999 de 100,000)', '22023');
select pruebas.falla($$select public.fin_prevision_vincular_pago(md5('sobre_prevision:a1720000-0000-4000-8000-00000000000d:1')::uuid, 'd1720000-0000-4000-8000-0000000000f3')$$,
  '5: más del triple del objetivo (300,001)', '22023');
select pruebas.falla($$select public.fin_prevision_vincular_pago(md5('sobre_prevision:a1720000-0000-4000-8000-00000000000d:1')::uuid, 'd1720000-0000-4000-8000-0000000000f4')$$,
  '5: sin categoría en el previsible, un gasto de otra cuenta de gasto no lo paga', '22023');
-- los mensajes no llevan cifras
do $$ declare v_msg text; v_cod text; v_i int := 0; v_ids uuid[] := array[
  'd1720000-0000-4000-8000-0000000000e1', 'd1720000-0000-4000-8000-0000000000f2', 'd1720000-0000-4000-8000-0000000000f3', 'd1720000-0000-4000-8000-0000000000f4'];
begin
  for v_i in 1..4 loop
    begin
      perform public.fin_prevision_vincular_pago(md5('sobre_prevision:a1720000-0000-4000-8000-00000000000d:1')::uuid, v_ids[v_i]);
      raise exception 'FALLA: 5: se esperaba un error';
    exception when sqlstate '22023' then
      get stacked diagnostics v_msg = message_text;
      perform pruebas.ok(v_msg !~ '[0-9$]', '5: el mensaje ' || v_i || ' de fecha, monto o cuenta no lleva cifras');
    end;
  end loop;
end $$;
-- una semana que empieza DESPUÉS del pago no cuenta como apartado (el pago es del 1/abr; esta semana empieza el 3/may)
select pruebas.como_postgres();
insert into public.fin_semanas (id, hogar_id, libro_id, semana_inicio, estado)
values ('e1720000-0000-4000-8000-000000000099', 'b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', '2027-05-03', 'borrador');
insert into public.fin_partidas_semana (hogar_id, semana_id, origen, origen_id, tipo, asignado)
values ('b0000000-0000-4000-8000-000000000001', 'e1720000-0000-4000-8000-000000000099', 'prevision', md5('sobre_prevision:a1720000-0000-4000-8000-00000000000d:1')::uuid, 'reserva', 7777);
select pruebas.como('ana@ejemplo.test');
-- bordes aceptados: 100 % del ventana exacta (primer día) y décima parte exacta
select pg_temp.mov('d1720000-0000-4000-8000-0000000000a1', 10000, '2027-04-01');
select pruebas.ok(public.fin_prevision_vincular_pago(md5('sobre_prevision:a1720000-0000-4000-8000-00000000000d:1')::uuid, 'd1720000-0000-4000-8000-0000000000a1') is not null,
  '5: el primer día de la ventana y la décima parte exacta (10,000) sí liquidan');
select pruebas.igual((select apartado_inicial_centavos from public.fin_sobres_prevision where id = md5('sobre_prevision:a1720000-0000-4000-8000-00000000000d:2')::uuid), 0::bigint,
  '5: sin apartado hasta el pago (la semana posterior no cuenta), el ciclo siguiente arranca en cero');

-- ---------------------------------------------------------------- 6: el ciclo 2 no se paga antes del pago del ciclo 1
-- A pagó el ciclo 1 el 29/mar/2027; el ciclo 2 vence el 29/mar/2028: ventana [29/dic/2027, 27/jun/2028]
select pg_temp.mov('d1720000-0000-4000-8000-0000000000b1', 156000, '2027-03-30');
select pruebas.falla($$select public.fin_prevision_vincular_pago(md5('sobre_prevision:a1720000-0000-4000-8000-00000000000a:2')::uuid, 'd1720000-0000-4000-8000-0000000000b1')$$,
  '6: un gasto de marzo de 2027 no paga el ciclo que vence en 2028', '22023');
select pg_temp.mov('d1720000-0000-4000-8000-0000000000b2', 156000, '2028-03-28');
select pruebas.ok(public.fin_prevision_vincular_pago(md5('sobre_prevision:a1720000-0000-4000-8000-00000000000a:2')::uuid, 'd1720000-0000-4000-8000-0000000000b2') is not null,
  '6: el pago del año siguiente, en su ventana, sí liquida el ciclo 2');
select pruebas.igual((select apartado_inicial_centavos from public.fin_sobres_prevision where id = md5('sobre_prevision:a1720000-0000-4000-8000-00000000000a:3')::uuid), 0::bigint,
  '6: el ciclo 2 tenía 6,000 apartados y se pagaron 156,000: no sobra nada y el ciclo 3 arranca en cero');
select pruebas.como_postgres();
rollback;
