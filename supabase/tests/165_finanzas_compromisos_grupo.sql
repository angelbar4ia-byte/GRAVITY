-- Finanzas · sección «Presupuesto», etapa 2: el GRUPO del compromiso (migración 20261180; docs/specs/fase-8-finanzas-presupuesto-seccion.md, 3.1).
-- Decisión del dueño (12/dic/2026): CINCO grupos (vivienda, servicios, suscripcion, seguro, otro); lo que ya existía queda en «otro»;
-- y D4 cambió: el TELÉFONO también crea y edita conceptos de presupuesto, así que ni la RLS ni los privilegios por columna distinguen el
-- dispositivo (lo decide el rol y fin_puede). La tablet pública de la casa y la cuidadora NO pueden.
-- Hogar Ejemplo: Ana (dueña), Alex (pareja), Carla (familiar), Diana (cuidadora), Hogar (casa), Marta (maestra), Elena (otro hogar).
begin;

-- ---------------------------------------------------------------- 1: lo que ya existía
select pruebas.como_postgres();
select pruebas.igual((select count(*)::int from public.fin_compromisos), 6, '1: el seed trae seis compromisos');
select pruebas.igual((select count(*)::int from public.fin_compromisos where grupo = 'otro'), 6,
  '1: todos los compromisos anteriores quedan en «otro» (no se adivina por nombre ni categoría)');
select pruebas.igual((select is_nullable from information_schema.columns
    where table_schema = 'public' and table_name = 'fin_compromisos' and column_name = 'grupo'), 'NO', '1: la columna no admite nulos');
select pruebas.igual((select column_default from information_schema.columns
    where table_schema = 'public' and table_name = 'fin_compromisos' and column_name = 'grupo'), '''otro''::text',
  '1: por omisión es «otro»');
select pruebas.igual((select pg_get_constraintdef(c.oid) from pg_constraint c
    where c.contypid = 'public.fin_grupo_compromiso'::regtype), 'CHECK ((VALUE = ANY (ARRAY[''vivienda''::text, ''servicios''::text, ''suscripcion''::text, ''seguro''::text, ''otro''::text])))',
  '1: el dominio tiene exactamente los cinco valores del dueño');

-- ---------------------------------------------------------------- 2: Ana (administra el compartido) cambia el grupo
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.fin_compromisos set grupo = 'vivienda' where id = 'e3000000-0000-4000-8000-000000000001'$$), 1,
  '2: la renta pasa a vivienda');
select pruebas.igual(pruebas.afecta($$update public.fin_compromisos set grupo = 'servicios' where id in (
  'e3000000-0000-4000-8000-000000000002', 'e3000000-0000-4000-8000-000000000003', 'e3000000-0000-4000-8000-000000000004')$$), 3,
  '2: luz, agua e internet pasan a servicios');
select pruebas.igual(pruebas.afecta($$update public.fin_compromisos set grupo = 'seguro' where id = 'e3000000-0000-4000-8000-000000000005'$$), 1,
  '2: placas y predial a seguro (es una reserva: el grupo es ortogonal a tipo)');
select pruebas.igual((select tipo from public.fin_compromisos where id = 'e3000000-0000-4000-8000-000000000005'), 'reserva',
  '2: cambiar el grupo no cambia el tipo');
select pruebas.igual(pruebas.afecta($$update public.fin_compromisos set grupo = 'suscripcion' where id = 'e3000000-0000-4000-8000-000000000006'$$), 1,
  '2: el celular de Ana (su libro personal) a suscripcion');
select pruebas.igual(pruebas.afecta($$update public.fin_compromisos set grupo = 'otro' where id = 'e3000000-0000-4000-8000-000000000006'$$), 1,
  '2: y de vuelta a otro');
select pruebas.falla($$update public.fin_compromisos set grupo = 'vivienda_servicios' where id = 'e3000000-0000-4000-8000-000000000001'$$,
  '2: el valor de cuatro grupos de la especificación ya no existe', '23514');
select pruebas.falla($$update public.fin_compromisos set grupo = 'Vivienda' where id = 'e3000000-0000-4000-8000-000000000001'$$,
  '2: mayúsculas no valen', '23514');
select pruebas.falla($$update public.fin_compromisos set grupo = '' where id = 'e3000000-0000-4000-8000-000000000001'$$,
  '2: vacío no vale', '23514');
select pruebas.falla($$update public.fin_compromisos set grupo = null where id = 'e3000000-0000-4000-8000-000000000001'$$,
  '2: nulo no vale', '23502');
select pruebas.igual((select grupo::text from public.fin_compromisos where id = 'e3000000-0000-4000-8000-000000000001'), 'vivienda',
  '2: tras los rechazos el grupo sigue siendo el último válido');

-- Nuevo compromiso con grupo y sin grupo; el reenvío de la cola (mismo id) no duplica
insert into public.fin_compromisos (id, hogar_id, libro_id, nombre, tipo, cuenta_gasto_id, categoria_id, monto_centavos, frecuencia,
                                    forma, dias_mes, grupo)
values ('e3000000-0000-4000-8000-0000000000a1', 'b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001',
        'Streaming (ejemplo)', 'fija', 'c2000000-0000-4000-8000-000000000008', null, 19900, 'mensual', 'mensual', '{3}', 'suscripcion');
insert into public.fin_compromisos (id, hogar_id, libro_id, nombre, tipo, cuenta_gasto_id, categoria_id, monto_centavos, frecuencia,
                                    forma, dias_mes)
values ('e3000000-0000-4000-8000-0000000000a2', 'b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001',
        'Gimnasio (ejemplo)', 'fija', 'c2000000-0000-4000-8000-000000000008', null, 45000, 'mensual', 'mensual', '{7}');
select pruebas.igual((select grupo::text from public.fin_compromisos where id = 'e3000000-0000-4000-8000-0000000000a1'), 'suscripcion',
  '3: un compromiso nuevo guarda el grupo que se le manda');
select pruebas.igual((select grupo::text from public.fin_compromisos where id = 'e3000000-0000-4000-8000-0000000000a2'), 'otro',
  '3: sin grupo (una cola vieja) toma «otro»');
select pruebas.igual(pruebas.afecta($$insert into public.fin_compromisos (id, hogar_id, libro_id, nombre, tipo, cuenta_gasto_id,
  categoria_id, monto_centavos, frecuencia, forma, dias_mes, grupo)
  values ('e3000000-0000-4000-8000-0000000000a1', 'b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001',
  'Streaming (ejemplo)', 'fija', 'c2000000-0000-4000-8000-000000000008', null, 19900, 'mensual', 'mensual', '{3}', 'suscripcion')$$), 0,
  '3: reenviar el mismo compromiso (misma cola) no inserta otro');
select pruebas.falla($$insert into public.fin_compromisos (id, hogar_id, libro_id, nombre, tipo, cuenta_gasto_id, categoria_id,
  monto_centavos, frecuencia, forma, dias_mes, grupo)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001',
  'Otro (ejemplo)', 'fija', 'c2000000-0000-4000-8000-000000000008', null, 100, 'mensual', 'mensual', '{3}', 'hogar')$$,
  '3: un grupo inventado no entra por insert', '23514');
select pruebas.igual((select count(*)::int from public.bitacora where tabla = 'fin_compromisos' and registro_id = 'e3000000-0000-4000-8000-000000000001'
    and detalle -> 'despues' ->> 'grupo' = 'vivienda'), 1, '3: el cambio de grupo queda en la bitácora');

-- ---------------------------------------------------------------- 4: el teléfono también (D4 cambió): nada distingue el dispositivo
select pruebas.como('alex@ejemplo.test');
select pruebas.ok(public.registrar_dispositivo('token-telefono-alex-165', 'android', 'Teléfono de Alex (ejemplo)', 'telefono') is not null,
  '4: Alex tiene registrado un teléfono');
select pruebas.igual(pruebas.afecta($$update public.fin_compromisos set grupo = 'servicios' where id = 'e3000000-0000-4000-8000-0000000000a2'$$), 1,
  '4: Alex (miembro del compartido), desde el teléfono, cambia el grupo: la base solo ve su rol');
select pruebas.como_postgres();
select pruebas.ok(not exists (select 1 from pg_policies p
                              where p.schemaname = 'public' and p.tablename like 'fin\_%'
                                and (coalesce(p.qual, '') ilike '%dispositivo%' or coalesce(p.with_check, '') ilike '%dispositivo%')),
  '4: ninguna política de Finanzas menciona el dispositivo');
select pruebas.ok(not exists (select 1 from pg_proc f join pg_namespace n on n.oid = f.pronamespace
                              where n.nspname = 'public' and f.proname in ('fin_puede', 'fin_puede_hogar', 'fin_es_miembro', 'alcance', 'puede')
                                and f.prosrc ilike '%dispositivo%'),
  '4: las reglas de permiso (fin_puede, fin_puede_hogar, alcance, puede) no miran el dispositivo');
select pruebas.ok(has_column_privilege('authenticated', 'public.fin_compromisos', 'grupo', 'insert')
                  and has_column_privilege('authenticated', 'public.fin_compromisos', 'grupo', 'update')
                  and not has_column_privilege('anon', 'public.fin_compromisos', 'grupo', 'update')
                  and not has_column_privilege('anon', 'public.fin_compromisos', 'grupo', 'select'),
  '4: el privilegio de columna es del rol authenticated, no del dispositivo; anon no tiene nada');

-- ---------------------------------------------------------------- 5: quien no administra o no pertenece
-- Alex (pareja) no administra el libro personal de Ana (D19): RLS no le deja ver ni cambiar el celular de Ana
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.fin_compromisos where id = 'e3000000-0000-4000-8000-000000000006'$$), 0,
  '5: Alex no ve el compromiso del libro personal de Ana');
select pruebas.igual(pruebas.afecta($$update public.fin_compromisos set grupo = 'seguro' where id = 'e3000000-0000-4000-8000-000000000006'$$), 0,
  '5: ni lo cambia');
select pruebas.falla($$insert into public.fin_compromisos (id, hogar_id, libro_id, nombre, tipo, cuenta_gasto_id, categoria_id,
  monto_centavos, frecuencia, forma, dias_mes, grupo)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
  'Intruso', 'fija', 'c2000000-0000-4000-8000-000000000008', null, 100, 'mensual', 'mensual', '{3}', 'otro')$$,
  '5: Alex no agrega compromisos al libro personal de Ana', '42501');

-- Marta (cuenta maestra) a lo más lee: nunca cambia el grupo
select pruebas.como('marta@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.fin_compromisos set grupo = 'otro' where id = 'e3000000-0000-4000-8000-000000000001'$$), 0,
  '5: pero no cambia su grupo (solo lee)');

-- Carla (familiar), Diana (cuidadora) y Hogar (tablet pública de la casa): sin Finanzas, no ven ni escriben
select pruebas.como('carla@ejemplo.test');
select pruebas.igual(pruebas.cuenta('select * from public.fin_compromisos'), 0, '5: la familiar no ve compromisos');
select pruebas.igual(pruebas.afecta($$update public.fin_compromisos set grupo = 'otro'$$), 0, '5: ni cambia ninguno');
select pruebas.como('diana@ejemplo.test');
select pruebas.igual(pruebas.cuenta('select * from public.fin_compromisos'), 0, '5: la cuidadora no ve compromisos');
select pruebas.igual(pruebas.afecta($$update public.fin_compromisos set grupo = 'otro'$$), 0, '5: ni cambia ninguno');
select pruebas.falla($$insert into public.fin_compromisos (id, hogar_id, libro_id, nombre, tipo, cuenta_gasto_id, categoria_id,
  monto_centavos, frecuencia, forma, dias_mes, grupo)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001',
  'Intruso', 'fija', 'c2000000-0000-4000-8000-000000000008', null, 100, 'mensual', 'mensual', '{3}', 'otro')$$,
  '5: la cuidadora no agrega compromisos', '42501');
select pruebas.como('casa@ejemplo.test');
select pruebas.ok(public.registrar_dispositivo('token-tablet-casa-165', 'android', 'Tablet de la casa (ejemplo)', 'tablet_publica') is not null,
  '5: la cuenta Casa tiene registrada una tablet pública');
select pruebas.igual(pruebas.cuenta('select * from public.fin_compromisos'), 0, '5: la tablet pública no ve compromisos');
select pruebas.igual(pruebas.afecta($$update public.fin_compromisos set grupo = 'otro'$$), 0, '5: ni cambia ninguno');
select pruebas.falla($$insert into public.fin_compromisos (id, hogar_id, libro_id, nombre, tipo, cuenta_gasto_id, categoria_id,
  monto_centavos, frecuencia, forma, dias_mes, grupo)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001',
  'Intruso', 'fija', 'c2000000-0000-4000-8000-000000000008', null, 100, 'mensual', 'mensual', '{3}', 'otro')$$,
  '5: la tablet pública no agrega compromisos', '42501');

-- Elena (otro hogar): no ve ni toca los compromisos de este hogar
select pruebas.como('elena@ejemplo.test');
select pruebas.igual(pruebas.cuenta('select * from public.fin_compromisos'), 0, '5: otro hogar no ve ni una fila');
select pruebas.igual(pruebas.afecta($$update public.fin_compromisos set grupo = 'otro'$$), 0, '5: ni cambia ninguna');
select pruebas.falla($$insert into public.fin_compromisos (id, hogar_id, libro_id, nombre, tipo, cuenta_gasto_id, categoria_id,
  monto_centavos, frecuencia, forma, dias_mes, grupo)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001',
  'Intruso', 'fija', 'c2000000-0000-4000-8000-000000000008', null, 100, 'mensual', 'mensual', '{3}', 'otro')$$,
  '5: otro hogar no agrega compromisos a este', '42501');

-- anon: nada
select pruebas.como_anon();
select pruebas.falla('select * from public.fin_compromisos', '5: anon no lee compromisos', '42501');
select pruebas.falla($$update public.fin_compromisos set grupo = 'otro'$$, '5: anon no cambia el grupo', '42501');

-- ---------------------------------------------------------------- 6: un cambio de grupo no toca nada más
select pruebas.como_postgres();
select pruebas.igual((select monto_centavos from public.fin_compromisos where id = 'e3000000-0000-4000-8000-000000000001'), 800000::bigint,
  '6: el monto de la renta sigue igual');
select pruebas.igual((select sum(monto_centavos)::bigint from public.fin_compromisos where libro_id = 'f1000000-0000-4000-8000-000000000001'
    and id < 'e3000000-0000-4000-8000-0000000000a0'), 1116000::bigint,
  '6: la suma de los compromisos del compartido no cambia con la agrupación (renta, luz, agua, internet, placas y predial)');
rollback;
