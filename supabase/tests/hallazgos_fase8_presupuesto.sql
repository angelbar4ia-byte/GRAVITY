-- Hallazgos de la revisión de cierre de «Presupuesto» (docs/revisiones/fase-8-finanzas-presupuesto-cierre.md): S1 y S2 CERRADOS por la migración 20261187.
-- No entra en la corrida normal (el nombre no empieza con NN_); queda como regresión. Uso: bash supabase/tests/correr.sh hallazgos_fase8_presupuesto.sql
-- Sale con error si algún hallazgo vuelve a quedar ABIERTO. Todo inventado.
begin;
create temporary table hallazgos (clave text primary key, abierto boolean, nota text) on commit drop;
grant select, insert on hallazgos to authenticated, anon, service_role;
\o /dev/null

select pruebas.como('ana@ejemplo.test');
select public.fin_prevision_crear('a9990000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'Predial (ejemplo)',
  'c2000000-0000-4000-8000-000000000010', 156000, '2027-03-29', null, 12::smallint);
select pruebas.como_postgres();
-- 11 semanas cerradas con 13,000 (143,000) y la semana del pago (abierta) con 13,000.
insert into public.fin_semanas (id, hogar_id, libro_id, semana_inicio, estado)
select ('e9990000-0000-4000-8000-0000000000' || lpad(g::text, 2, '0'))::uuid, 'b0000000-0000-4000-8000-000000000001',
       'f1000000-0000-4000-8000-000000000001', date '2027-01-04' + (g - 1) * 7, 'borrador'
  from generate_series(1, 12) g;
insert into public.fin_partidas_semana (hogar_id, semana_id, origen, origen_id, tipo, asignado)
select 'b0000000-0000-4000-8000-000000000001', id, 'prevision', md5('sobre_prevision:a9990000-0000-4000-8000-000000000001:1')::uuid, 'reserva', 13000
  from public.fin_semanas where id::text like 'e9990000%';
do $$ declare r record; begin
  for r in select id from public.fin_semanas where id::text like 'e9990000%' and semana_inicio < '2027-03-22' loop
    insert into public.fin_cierres (hogar_id, semana_id, version, ingreso_real, gasto_real, activos, pasivos, patrimonio, cerrado_por)
    values ('b0000000-0000-4000-8000-000000000001', r.id, 1, 0, 0, 0, 0, 0, pruebas.id_persona('ana@ejemplo.test'));
    update public.fin_semanas set estado = 'por_cerrar' where id = r.id;
    update public.fin_semanas set estado = 'cerrada' where id = r.id;
  end loop;
end $$;
-- Se paga 150,000 en la semana del pago (la semana 12 sigue abierta). Con ella, lo apartado era 156,000: sobran 6,000.
create function pg_temp.mov(p_id uuid, p_monto bigint, p_fecha date) returns uuid language sql as $f$
  insert into public.fin_movimientos (id, hogar_id, tipo, fecha, registrado_en, cuenta_origen_id, cuenta_destino_id, monto_centavos)
  values (p_id, 'b0000000-0000-4000-8000-000000000001', 'gasto', p_fecha, '2026-12-11 12:00:00-06',
          'c5000000-0000-4000-8000-000000000001', 'c2000000-0000-4000-8000-000000000010', p_monto) returning id $f$;
grant execute on function pg_temp.mov(uuid, bigint, date) to authenticated;
select pruebas.como('ana@ejemplo.test');
select pg_temp.mov('d9990000-0000-4000-8000-000000000001', 150000, '2027-03-29');
select pg_temp.mov('d9990000-0000-4000-8000-000000000002', 1, '2020-01-01');
select pruebas.como_postgres();
select pruebas.como('ana@ejemplo.test');
select public.fin_prevision_vincular_pago(md5('sobre_prevision:a9990000-0000-4000-8000-000000000001:1')::uuid, 'd9990000-0000-4000-8000-000000000001');
select pruebas.como_postgres();

insert into hallazgos
select 'P8-S1 (cerrado) el sobrante del ciclo siguiente cuenta la aportación de la semana del pago (sobran 6,000; el servidor deja ' ||
       s.apartado_inicial_centavos || ')', s.apartado_inicial_centavos <> 6000, null
  from public.fin_sobres_prevision s where s.id = md5('sobre_prevision:a9990000-0000-4000-8000-000000000001:2')::uuid;

-- P8-S2: el servidor acepta como pago un gasto de 2020 por 1 centavo para un sobre que vence en 2027 (sin categoría en el gasto).
select pruebas.como('ana@ejemplo.test');
select public.fin_prevision_crear('a9990000-0000-4000-8000-000000000002', 'f1000000-0000-4000-8000-000000000001', 'Seguro (ejemplo)',
  'c2000000-0000-4000-8000-000000000010', 624000, '2027-06-30', null, null);
do $$ declare v_ok boolean := false; begin
  begin
    perform public.fin_prevision_vincular_pago(md5('sobre_prevision:a9990000-0000-4000-8000-000000000002:1')::uuid, 'd9990000-0000-4000-8000-000000000002');
    v_ok := true;
  exception when others then v_ok := false; end;
  insert into hallazgos values ('P8-S2 (cerrado) vincular_pago rechaza un gasto de 2020 por 1 centavo como pago de un sobre de 2027 (sin tope de fecha ni monto)', v_ok, null);
end $$;
\o
select pruebas.como_postgres();
select clave, case when abierto then 'ABIERTO' else 'cerrado' end estado from hallazgos order by clave;
do $$ begin
  if exists (select 1 from hallazgos where abierto) then raise exception 'Hay hallazgos ABIERTOS (ver arriba)'; end if;
end $$;
rollback;
