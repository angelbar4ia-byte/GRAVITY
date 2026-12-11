-- Finanzas · sección «Presupuesto», etapa 2: la previsión entra al PLAN (partidas de la semana) y a las OCURRENCIAS (migración 20261182).
-- Una partida con origen 'prevision' es la aportación semanal de un sobre de pagos grandes: va como RESERVA; el sobre debe ser del MISMO libro;
-- en una semana cerrada nada cambia. La ocurrencia del sobre es solo el vencimiento (decisión del dueño, 12/dic/2026).
-- Todo inventado (Hogar Ejemplo). Los compromisos y los sobres variables siguen igual.
begin;

select pruebas.como('ana@ejemplo.test');
select public.fin_prevision_crear('a1670000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'Predial (ejemplo)',
  'c2000000-0000-4000-8000-000000000010', 156000, '2027-03-27', 'c1000000-0000-4000-8000-000000000019', 12::smallint);
select public.fin_prevision_crear('a1670000-0000-4000-8000-000000000002', pruebas.libro_personal('ana@ejemplo.test'), 'Seguro de Ana (ejemplo)',
  'c2000000-0000-4000-8000-000000000005', 624000, '2027-07-15', null, 12::smallint);
select pruebas.como_postgres();
-- ids de los sobres del ciclo 1 (los devuelve la RPC; aquí se leen)
create temp table s167 as
  select g.id as gasto, s.id as sobre, s.libro_id from public.fin_gastos_previsibles g
  join public.fin_sobres_prevision s on s.gasto_id = g.id and s.ciclo = 1 where g.id::text like 'a1670000%';
grant select on s167 to authenticated;
insert into public.fin_semanas (id, hogar_id, libro_id, semana_inicio, estado)
values ('e6700000-0000-4000-8000-000000000001', 'b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', '2026-12-14', 'borrador'),
       ('e6700000-0000-4000-8000-000000000002', 'b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', '2026-12-07', 'borrador');

select pruebas.como('ana@ejemplo.test');
-- Partidas
select pruebas.igual(pruebas.afecta(format($$insert into public.fin_partidas_semana (hogar_id, semana_id, origen, origen_id, tipo, asignado, protegida)
  values ('b0000000-0000-4000-8000-000000000001', 'e6700000-0000-4000-8000-000000000001', 'prevision', %L, 'reserva', 3000, true)$$,
  (select sobre from s167 where gasto = 'a1670000-0000-4000-8000-000000000001'))), 1,
  '1: la aportación semanal de un sobre de pagos grandes entra al plan como reserva');
select pruebas.igual((select libro_id from public.fin_partidas_semana where semana_id = 'e6700000-0000-4000-8000-000000000001' and origen = 'prevision'),
  'f1000000-0000-4000-8000-000000000001'::uuid, '1: el libro lo pone el servidor, el de su semana');
select pruebas.falla(format($$insert into public.fin_partidas_semana (hogar_id, semana_id, origen, origen_id, tipo, asignado)
  values ('b0000000-0000-4000-8000-000000000001', 'e6700000-0000-4000-8000-000000000001', 'prevision', %L, 'fija', 3000)$$,
  (select sobre from s167 where gasto = 'a1670000-0000-4000-8000-000000000001')),
  '1: una partida de previsión no es fija (es reserva)', '23514');
select pruebas.falla(format($$insert into public.fin_partidas_semana (hogar_id, semana_id, origen, origen_id, tipo, asignado)
  values ('b0000000-0000-4000-8000-000000000001', 'e6700000-0000-4000-8000-000000000001', 'prevision', %L, 'variable', 3000)$$,
  (select sobre from s167 where gasto = 'a1670000-0000-4000-8000-000000000001')),
  '1: ni variable', '23514');
select pruebas.falla(format($$insert into public.fin_partidas_semana (hogar_id, semana_id, origen, origen_id, tipo, asignado)
  values ('b0000000-0000-4000-8000-000000000001', 'e6700000-0000-4000-8000-000000000002', 'prevision', %L, 'reserva', 3000)$$,
  (select sobre from s167 where gasto = 'a1670000-0000-4000-8000-000000000002')),
  '1: el sobre de OTRO libro (el personal de Ana) no entra al plan del compartido', '23503');
select pruebas.falla($$insert into public.fin_partidas_semana (hogar_id, semana_id, origen, origen_id, tipo, asignado)
  values ('b0000000-0000-4000-8000-000000000001', 'e6700000-0000-4000-8000-000000000002', 'prevision', gen_random_uuid(), 'reserva', 3000)$$,
  '1: un sobre que no existe', '23503');
select pruebas.falla($$insert into public.fin_partidas_semana (hogar_id, semana_id, origen, origen_id, tipo, asignado)
  values ('b0000000-0000-4000-8000-000000000001', 'e6700000-0000-4000-8000-000000000002', 'prevision', 'e4000000-0000-4000-8000-000000000003', 'reserva', 3000)$$,
  '1: ni el id de un sobre variable cuenta como sobre de pagos grandes', '23503');
select pruebas.falla(format($$insert into public.fin_partidas_semana (hogar_id, semana_id, origen, origen_id, tipo, asignado)
  values ('b0000000-0000-4000-8000-000000000001', 'e6700000-0000-4000-8000-000000000002', 'otro', %L, 'reserva', 3000)$$,
  (select sobre from s167 where gasto = 'a1670000-0000-4000-8000-000000000001')), '1: un origen fuera del catálogo', '23514');
select pruebas.falla(format($$insert into public.fin_partidas_semana (hogar_id, semana_id, origen, origen_id, tipo, asignado)
  values ('b0000000-0000-4000-8000-000000000001', 'e6700000-0000-4000-8000-000000000002', 'prevision', %L, 'reserva', -1)$$,
  (select sobre from s167 where gasto = 'a1670000-0000-4000-8000-000000000001')), '1: asignado negativo', '23514');
select pruebas.igual(pruebas.afecta($$update public.fin_partidas_semana set asignado = 3500 where semana_id = 'e6700000-0000-4000-8000-000000000001' and origen = 'prevision'$$), 1,
  '1: la aportación se ajusta mientras la semana no está cerrada');

-- Los compromisos y los sobres variables siguen igual
select pruebas.igual(pruebas.afecta($$insert into public.fin_partidas_semana (hogar_id, semana_id, origen, origen_id, tipo, asignado)
  values ('b0000000-0000-4000-8000-000000000001', 'e6700000-0000-4000-8000-000000000001', 'compromiso', 'e3000000-0000-4000-8000-000000000001', 'fija', 100)$$), 1,
  '2: un compromiso fijo sigue entrando');
select pruebas.igual(pruebas.afecta($$insert into public.fin_partidas_semana (hogar_id, semana_id, origen, origen_id, tipo, asignado)
  values ('b0000000-0000-4000-8000-000000000001', 'e6700000-0000-4000-8000-000000000001', 'sobre', 'e4000000-0000-4000-8000-000000000001', 'variable', 100)$$), 1,
  '2: un sobre variable sigue entrando');
select pruebas.falla($$insert into public.fin_partidas_semana (hogar_id, semana_id, origen, origen_id, tipo, asignado)
  values ('b0000000-0000-4000-8000-000000000001', 'e6700000-0000-4000-8000-000000000002', 'compromiso', gen_random_uuid(), 'fija', 100)$$,
  '2: un compromiso que no existe se rechaza como antes', '23503');
select pruebas.falla($$insert into public.fin_partidas_semana (hogar_id, semana_id, origen, origen_id, tipo, asignado)
  values ('b0000000-0000-4000-8000-000000000001', 'e6700000-0000-4000-8000-000000000002', 'sobre', 'e4000000-0000-4000-8000-000000000001', 'reserva', 100)$$,
  '2: un sobre variable no es reserva (regla de siempre)', '23514');

-- Ocurrencias
select pruebas.igual(pruebas.afecta(format($$insert into public.fin_ocurrencias (hogar_id, libro_id, origen, origen_id, fecha_programada, fecha_ajustada, monto_esperado)
  values ('b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'prevision', %L, '2027-03-27', '2027-03-29', 156000)$$,
  (select sobre from s167 where gasto = 'a1670000-0000-4000-8000-000000000001'))), 1,
  '3: el vencimiento del sobre es UNA ocurrencia (no una por semana)');
select pruebas.falla(format($$insert into public.fin_ocurrencias (hogar_id, libro_id, origen, origen_id, fecha_programada, fecha_ajustada, monto_esperado)
  values ('b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'prevision', %L, '2027-07-15', '2027-07-15', 624000)$$,
  (select sobre from s167 where gasto = 'a1670000-0000-4000-8000-000000000002')),
  '3: la ocurrencia de un sobre de otro libro se rechaza', '23503');
select pruebas.falla($$insert into public.fin_ocurrencias (hogar_id, libro_id, origen, origen_id, fecha_programada, fecha_ajustada, monto_esperado)
  values ('b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'prevision', gen_random_uuid(), '2027-07-15', '2027-07-15', 100)$$,
  '3: ni la de un sobre que no existe', '23503');
select pruebas.falla(format($$insert into public.fin_ocurrencias (hogar_id, libro_id, origen, origen_id, fecha_programada, fecha_ajustada, monto_esperado)
  values ('b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'tarjeta', %L, '2027-07-15', '2027-07-15', 100)$$,
  (select sobre from s167 where gasto = 'a1670000-0000-4000-8000-000000000001')), '3: un origen fuera del catálogo', '23514');
select pruebas.igual(pruebas.afecta($$update public.fin_ocurrencias set estado = 'cumplida' where origen = 'prevision'$$), 1,
  '3: la ocurrencia se marca cumplida');

-- Quién no entra
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.fin_ocurrencias where origen = 'prevision'$$), 1, '4: Alex (miembro del compartido) ve la ocurrencia de previsión');
select pruebas.igual(pruebas.afecta($$update public.fin_partidas_semana set asignado = 1 where origen = 'prevision'$$), 1,
  '4: y, como todos los que escriben en el libro, cambia la aportación (también desde el teléfono: la RLS no mira el dispositivo)');
select pruebas.como('carla@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.fin_ocurrencias where origen = 'prevision'$$), 0, '4: la familiar no ve la ocurrencia');
select pruebas.igual(pruebas.cuenta($$select * from public.fin_partidas_semana where origen = 'prevision'$$), 0, '4: ni la partida');
select pruebas.igual(pruebas.afecta($$update public.fin_partidas_semana set asignado = 1 where origen = 'prevision'$$), 0, '4: ni la cambia');
select pruebas.como('diana@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.fin_partidas_semana where origen = 'prevision'$$), 0, '4: la cuidadora no ve la partida');
select pruebas.como('casa@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.fin_ocurrencias where origen = 'prevision'$$), 0, '4: la tablet pública no ve la ocurrencia');
select pruebas.como('elena@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.fin_partidas_semana where origen = 'prevision'$$), 0, '4: otro hogar no ve la partida');

-- Semana cerrada: nada cambia
select pruebas.como_postgres();
insert into public.fin_cierres (hogar_id, semana_id, version, ingreso_real, gasto_real, activos, pasivos, patrimonio, cerrado_por)
values ('b0000000-0000-4000-8000-000000000001', 'e6700000-0000-4000-8000-000000000001', 1, 0, 0, 0, 0, 0, pruebas.id_persona('ana@ejemplo.test'));
update public.fin_semanas set estado = 'por_cerrar' where id = 'e6700000-0000-4000-8000-000000000001';
update public.fin_semanas set estado = 'cerrada' where id = 'e6700000-0000-4000-8000-000000000001';
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$update public.fin_partidas_semana set asignado = 1 where semana_id = 'e6700000-0000-4000-8000-000000000001' and origen = 'prevision'$$,
  '5: en una semana cerrada la aportación ya no cambia', '55000');
select pruebas.falla(format($$insert into public.fin_partidas_semana (hogar_id, semana_id, origen, origen_id, tipo, asignado)
  values ('b0000000-0000-4000-8000-000000000001', 'e6700000-0000-4000-8000-000000000001', 'prevision', %L, 'reserva', 1)$$,
  (select sobre from s167 where gasto = 'a1670000-0000-4000-8000-000000000001')), '5: ni se agregan partidas de previsión', '55000');
select pruebas.ok(public.fin_prevision_apartado((select sobre from s167 where gasto = 'a1670000-0000-4000-8000-000000000001')) = 1,
  '5: el apartado se calcula de las partidas de semanas CERRADAS (1 centavo, lo que dejó Alex en la semana cerrada)');
rollback;
