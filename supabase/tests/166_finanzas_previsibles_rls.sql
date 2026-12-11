-- Finanzas · sección «Presupuesto», etapa 2: gastos previsibles y sus sobres de pagos grandes, RLS y privilegios (migración 20261181;
-- docs/specs/fase-8-finanzas-presupuesto-seccion.md, 3.2, 3.3, 6 y 8.2). Todo inventado (Hogar Ejemplo; montos del diseño: predial $1,560).
-- Quién ve y quién escribe: leer = fin_puede(libro, 'leer'); nadie inserta ni borra directo (solo las RPC de 20261183); el UPDATE directo
-- se limita a unas columnas y NUNCA toca estado, pago_movimiento_id ni pagado_el. Nada distingue el dispositivo (D4 cambió el 12/dic/2026).
-- La bitácora no guarda montos (D3). El realtime avisa sin datos.
begin;

-- Un esquema realtime SIMULADO (el servidor de pruebas es Postgres puro), como en 119.
create schema realtime;
grant usage on schema realtime to anon, authenticated, service_role;
create table realtime.messages (id bigserial primary key, topic text not null, extension text not null default 'broadcast',
  event text, payload jsonb, private boolean default false);
create function realtime.send(payload jsonb, event text, topic text, private boolean default true) returns void
language sql as $$ insert into realtime.messages (topic, event, payload, private) values (topic, event, payload, private) $$;

-- ---------------------------------------------------------------- 1: estructura y privilegios
select pruebas.como_postgres();
select pruebas.ok((select bool_and(c.relrowsecurity) from pg_class c
    where c.oid in ('public.fin_gastos_previsibles'::regclass, 'public.fin_sobres_prevision'::regclass)),
  '1: RLS activada en las dos tablas');
select pruebas.igual((select count(*)::int from pg_policies p where p.tablename in ('fin_gastos_previsibles', 'fin_sobres_prevision')
    and p.cmd in ('ALL', 'DELETE')), 0, '1: ninguna política de borrado');
select pruebas.igual((select count(*)::int from pg_policies p where p.tablename in ('fin_gastos_previsibles', 'fin_sobres_prevision')), 6,
  '1: tres políticas por tabla (leer, agregar, editar), como fin_compromisos');
select pruebas.ok(not has_table_privilege('authenticated', 'public.fin_gastos_previsibles', 'delete')
  and not has_table_privilege('authenticated', 'public.fin_sobres_prevision', 'delete')
  and not has_table_privilege('service_role', 'public.fin_gastos_previsibles', 'delete')
  and not has_table_privilege('anon', 'public.fin_gastos_previsibles', 'select')
  and not has_table_privilege('anon', 'public.fin_sobres_prevision', 'select'), '1: nadie borra; anon no lee');
select pruebas.ok(not has_any_column_privilege('authenticated', 'public.fin_gastos_previsibles', 'insert')
  and not has_any_column_privilege('authenticated', 'public.fin_sobres_prevision', 'insert')
  and not has_any_column_privilege('service_role', 'public.fin_gastos_previsibles', 'insert')
  and not has_any_column_privilege('service_role', 'public.fin_sobres_prevision', 'update'),
  '1: nadie inserta directo (solo las RPC) y service_role no escribe el sobre');
select pruebas.ok(not has_column_privilege('authenticated', 'public.fin_sobres_prevision', 'estado', 'update')
  and not has_column_privilege('authenticated', 'public.fin_sobres_prevision', 'pago_movimiento_id', 'update')
  and not has_column_privilege('authenticated', 'public.fin_sobres_prevision', 'pagado_el', 'update')
  and not has_column_privilege('authenticated', 'public.fin_sobres_prevision', 'ciclo', 'update')
  and not has_column_privilege('authenticated', 'public.fin_gastos_previsibles', 'activo', 'update')
  and not has_column_privilege('authenticated', 'public.fin_gastos_previsibles', 'ciclo_meses', 'update')
  and not has_column_privilege('authenticated', 'public.fin_gastos_previsibles', 'primer_vencimiento', 'update')
  and not has_column_privilege('authenticated', 'public.fin_gastos_previsibles', 'creado_por', 'update'),
  '1: ni estado, pago, fecha de pago, ciclo, baja, ciclo en meses, ancla ni creado_por se cambian por UPDATE');
select pruebas.ok(has_column_privilege('authenticated', 'public.fin_sobres_prevision', 'objetivo_centavos', 'update')
  and has_column_privilege('authenticated', 'public.fin_sobres_prevision', 'vencimiento', 'update')
  and has_column_privilege('authenticated', 'public.fin_gastos_previsibles', 'nombre', 'update')
  and has_column_privilege('authenticated', 'public.fin_gastos_previsibles', 'monto_estimado_centavos', 'update'),
  '1: sí se cambian por UPDATE objetivo, vencimiento, nombre y monto estimado (quien administra)');
select pruebas.igual((select count(*)::int from pg_trigger g where g.tgname in ('fin_realtime_ins', 'fin_realtime_upd', 'fin_realtime_del')
    and g.tgrelid in ('public.fin_gastos_previsibles'::regclass, 'public.fin_sobres_prevision'::regclass)), 6,
  '1: tres disparadores de realtime por tabla');
select pruebas.igual((select count(*)::int from unnest(array['public.fin_prevision_gasto_validar()', 'public.fin_prevision_sobre_validar()']) f
    where has_function_privilege('authenticated', f, 'execute') or has_function_privilege('anon', f, 'execute')
       or has_function_privilege('service_role', f, 'execute')), 0, '1: los validadores no se ejecutan desde la API');

-- ---------------------------------------------------------------- 2: se crean dos gastos en el compartido y uno en el libro de Alex
select pruebas.como('ana@ejemplo.test');
select public.fin_prevision_crear('a1660000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'Predial (ejemplo)',
  'c2000000-0000-4000-8000-000000000010', 156000, '2027-03-27', 'c1000000-0000-4000-8000-000000000019', 12::smallint,
  p_cuenta_destino => 'c5000000-0000-4000-8000-000000000001');
select public.fin_prevision_crear('a1660000-0000-4000-8000-000000000002', 'f1000000-0000-4000-8000-000000000001', 'Seguro (ejemplo)',
  'c2000000-0000-4000-8000-000000000005', 624000, '2027-07-15', null, 12::smallint, p_apartado_inicial => 100000);
select pruebas.como('alex@ejemplo.test');
select public.fin_prevision_crear('a1660000-0000-4000-8000-000000000003', pruebas.libro_personal('alex@ejemplo.test'), 'Refrendo de Alex (ejemplo)',
  'c2000000-0000-4000-8000-000000000010', 130000, '2027-05-20', null, 12::smallint);
select pruebas.como_postgres();
select pruebas.igual((select count(*)::int from public.fin_gastos_previsibles), 3, '2: tres gastos');
select pruebas.igual((select count(*)::int from public.fin_sobres_prevision where ciclo = 1 and estado = 'apartando'), 3, '2: cada uno con su sobre del ciclo 1');
-- Un bien del libro personal de Alex (para probar bien_id de otro libro)
insert into public.fin_bienes (id, hogar_id, libro_id, titular_id, nombre, valor_centavos, tipo, fecha_captura, creado_por)
values ('b1660000-0000-4000-8000-000000000001', 'b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('alex@ejemplo.test'),
        pruebas.id_persona('alex@ejemplo.test'), 'Auto de Alex (ejemplo)', 20000000, 'auto', '2026-10-01', pruebas.id_persona('alex@ejemplo.test'));

-- ---------------------------------------------------------------- 3: quién ve qué
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.cuenta('select * from public.fin_gastos_previsibles'), 2, '3: Ana ve los dos gastos del compartido y no el de Alex');
select pruebas.igual(pruebas.cuenta('select * from public.fin_sobres_prevision'), 2, '3: y sus dos sobres');
select pruebas.igual(pruebas.cuenta($$select * from public.fin_gastos_previsibles where id = 'a1660000-0000-4000-8000-000000000003'$$), 0,
  '3: el gasto del libro personal de Alex no se ve ni por id');
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.cuenta('select * from public.fin_gastos_previsibles'), 3, '3: Alex ve el suyo y los dos del compartido');
select pruebas.igual(pruebas.cuenta('select * from public.fin_sobres_prevision'), 3, '3: y los tres sobres');
select pruebas.como('carla@ejemplo.test');
select pruebas.igual(pruebas.cuenta('select * from public.fin_gastos_previsibles'), 0, '3: la familiar no ve ni uno');
select pruebas.igual(pruebas.cuenta('select * from public.fin_sobres_prevision'), 0, '3: ni sus sobres');
select pruebas.como('diana@ejemplo.test');
select pruebas.igual(pruebas.cuenta('select * from public.fin_gastos_previsibles'), 0, '3: la cuidadora no ve ni uno (solo ve Cuidados)');
select pruebas.igual(pruebas.cuenta('select * from public.fin_sobres_prevision'), 0, '3: ni sus sobres');
select pruebas.como('casa@ejemplo.test');
select pruebas.igual(pruebas.cuenta('select * from public.fin_gastos_previsibles'), 0, '3: la tablet pública de la casa no ve ni uno');
select pruebas.igual(pruebas.cuenta('select * from public.fin_sobres_prevision'), 0, '3: ni sus sobres');
select pruebas.como('elena@ejemplo.test');
select pruebas.igual(pruebas.cuenta('select * from public.fin_gastos_previsibles'), 0, '3: otro hogar no ve ni una fila');
select pruebas.igual(pruebas.cuenta('select * from public.fin_sobres_prevision'), 0, '3: ni de sobres');
select pruebas.como('marta@ejemplo.test');
select pruebas.igual(pruebas.cuenta('select * from public.fin_gastos_previsibles'), 0, '3: la cuenta maestra, sin consulta registrada, no lee (I2)');
select public.fin_registrar_consulta_maestra('f1000000-0000-4000-8000-000000000001');
select pruebas.igual(pruebas.cuenta('select * from public.fin_gastos_previsibles'), 2, '3: con la consulta del compartido lee sus dos gastos');
select pruebas.igual(pruebas.cuenta('select * from public.fin_sobres_prevision'), 2, '3: y sus dos sobres (no los de Alex)');
select pruebas.como_anon();
select pruebas.falla('select * from public.fin_gastos_previsibles', '3: anon no lee gastos', '42501');
select pruebas.falla('select * from public.fin_sobres_prevision', '3: anon no lee sobres', '42501');

-- ---------------------------------------------------------------- 4: escritura directa: el que lee (Marta) y el que no pertenece no escriben
select pruebas.como('marta@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.fin_gastos_previsibles set nombre = 'Cambiado' where id = 'a1660000-0000-4000-8000-000000000001'$$), 0,
  '4: quien solo lee no cambia el nombre (la RLS no le deja ninguna fila)');
select pruebas.igual(pruebas.afecta($$update public.fin_sobres_prevision set objetivo_centavos = 100000 where gasto_id = 'a1660000-0000-4000-8000-000000000001'$$), 0,
  '4: ni el objetivo');
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.fin_gastos_previsibles set nombre = 'Cambiado' where id = 'a1660000-0000-4000-8000-000000000003'$$), 1,
  '4: Alex cambia el nombre de su propio gasto');
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.fin_gastos_previsibles set nombre = 'Intruso' where id = 'a1660000-0000-4000-8000-000000000003'$$), 0,
  '4: Ana no cambia el gasto del libro personal de Alex');
select pruebas.igual(pruebas.afecta($$update public.fin_sobres_prevision set objetivo_centavos = 1 where gasto_id = 'a1660000-0000-4000-8000-000000000003'$$), 0,
  '4: ni su sobre');
select pruebas.como('carla@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.fin_gastos_previsibles set nombre = 'Intruso'$$), 0, '4: la familiar no cambia ningún gasto');
select pruebas.como('diana@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.fin_sobres_prevision set objetivo_centavos = 1$$), 0, '4: la cuidadora no cambia ningún sobre');
select pruebas.como('casa@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.fin_gastos_previsibles set nombre = 'Intruso'$$), 0, '4: la tablet pública no cambia ningún gasto');
select pruebas.como('elena@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.fin_gastos_previsibles set nombre = 'Intruso'$$), 0, '4: otro hogar no cambia ningún gasto');
select pruebas.como_anon();
select pruebas.falla($$update public.fin_gastos_previsibles set nombre = 'Intruso'$$, '4: anon no cambia gastos', '42501');

-- ---------------------------------------------------------------- 5: quien administra: lo que sí y lo que no, por columna
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$insert into public.fin_gastos_previsibles (hogar_id, libro_id, nombre, cuenta_gasto_id, monto_estimado_centavos, primer_vencimiento)
  values ('b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'Directo', 'c2000000-0000-4000-8000-000000000010', 100, '2027-01-01')$$,
  '5: ni quien administra inserta un gasto directo (se crea con fin_prevision_crear)', '42501');
select pruebas.falla($$insert into public.fin_sobres_prevision (hogar_id, libro_id, gasto_id, ciclo, vencimiento, objetivo_centavos)
  values ('b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'a1660000-0000-4000-8000-000000000001', 2, '2028-03-27', 100)$$,
  '5: ni un sobre directo', '42501');
select pruebas.falla($$delete from public.fin_gastos_previsibles where id = 'a1660000-0000-4000-8000-000000000001'$$, '5: ni borra un gasto', '42501');
select pruebas.falla($$delete from public.fin_sobres_prevision$$, '5: ni borra sobres', '42501');
select pruebas.falla($$update public.fin_sobres_prevision set estado = 'pagado' where gasto_id = 'a1660000-0000-4000-8000-000000000001'$$,
  '5: ni marca un sobre como pagado a mano (privilegio por columna)', '42501');
select pruebas.falla($$update public.fin_sobres_prevision set pago_movimiento_id = 'd1000000-0000-4000-8000-000000000012' where gasto_id = 'a1660000-0000-4000-8000-000000000001'$$,
  '5: ni le pone un movimiento de pago', '42501');
select pruebas.falla($$update public.fin_sobres_prevision set pagado_el = '2027-03-27' where gasto_id = 'a1660000-0000-4000-8000-000000000001'$$,
  '5: ni la fecha de pago', '42501');
select pruebas.falla($$update public.fin_sobres_prevision set gasto_id = 'a1660000-0000-4000-8000-000000000002' where gasto_id = 'a1660000-0000-4000-8000-000000000001'$$,
  '5: no mueve un sobre a otro gasto', '42501');
select pruebas.falla($$update public.fin_sobres_prevision set libro_id = pruebas.libro_personal('ana@ejemplo.test') where gasto_id = 'a1660000-0000-4000-8000-000000000001'$$,
  '5: ni a otro libro', '42501');
select pruebas.falla($$update public.fin_sobres_prevision set hogar_id = 'b0000000-0000-4000-8000-000000000002' where gasto_id = 'a1660000-0000-4000-8000-000000000001'$$,
  '5: ni a otro hogar', '42501');
select pruebas.falla($$update public.fin_sobres_prevision set ciclo = 7 where gasto_id = 'a1660000-0000-4000-8000-000000000001'$$, '5: ni cambia el ciclo', '42501');
select pruebas.falla($$update public.fin_gastos_previsibles set activo = false where id = 'a1660000-0000-4000-8000-000000000001'$$,
  '5: ni da de baja a mano (fin_prevision_dar_de_baja)', '42501');
select pruebas.falla($$update public.fin_gastos_previsibles set ciclo_meses = 6 where id = 'a1660000-0000-4000-8000-000000000001'$$, '5: ni cambia el ciclo en meses', '42501');
select pruebas.falla($$update public.fin_gastos_previsibles set primer_vencimiento = '2027-04-01' where id = 'a1660000-0000-4000-8000-000000000001'$$,
  '5: ni el ancla del calendario', '42501');
select pruebas.falla($$update public.fin_gastos_previsibles set libro_id = pruebas.libro_personal('ana@ejemplo.test') where id = 'a1660000-0000-4000-8000-000000000001'$$,
  '5: ni mueve el gasto a otro libro', '42501');
select pruebas.falla($$update public.fin_gastos_previsibles set hogar_id = 'b0000000-0000-4000-8000-000000000002' where id = 'a1660000-0000-4000-8000-000000000001'$$,
  '5: ni lo falsifica de hogar', '42501');
select pruebas.falla($$update public.fin_gastos_previsibles set creado_por = pruebas.id_persona('alex@ejemplo.test') where id = 'a1660000-0000-4000-8000-000000000001'$$,
  '5: ni cambia quién lo creó', '42501');

-- Lo que sí cambia
select pruebas.igual(pruebas.afecta($$update public.fin_gastos_previsibles set nombre = 'Predial 2027 (ejemplo)', prioridad = 'deseable', protegida = true,
  monto_estimado_centavos = 160000, regla_inhabil = 'dia_habil_anterior', sobrante_a = 'remanente' where id = 'a1660000-0000-4000-8000-000000000001'$$), 1,
  '5: nombre, prioridad, protegida, monto estimado, regla de día inhábil y sobrante sí cambian');
select pruebas.igual(pruebas.afecta($$update public.fin_sobres_prevision set objetivo_centavos = 160000, vencimiento = '2027-03-30', cuenta_destino_id = null
  where gasto_id = 'a1660000-0000-4000-8000-000000000001'$$), 1, '5: objetivo, vencimiento y cuenta destino del sobre abierto sí cambian');
select pruebas.igual(pruebas.afecta($$update public.fin_sobres_prevision set cuenta_destino_id = 'c5000000-0000-4000-8000-000000000001'
  where gasto_id = 'a1660000-0000-4000-8000-000000000001'$$), 1, '5: y vuelve a una cuenta de dinero del libro');

-- Datos no válidos
select pruebas.falla($$update public.fin_gastos_previsibles set monto_estimado_centavos = 0 where id = 'a1660000-0000-4000-8000-000000000001'$$, '5: monto 0', '23514');
select pruebas.falla($$update public.fin_gastos_previsibles set monto_estimado_centavos = -5 where id = 'a1660000-0000-4000-8000-000000000001'$$, '5: monto negativo', '23514');
select pruebas.falla($$update public.fin_gastos_previsibles set monto_estimado_centavos = 100000000000 where id = 'a1660000-0000-4000-8000-000000000001'$$,
  '5: monto sobre el tope (99,999,999,999)', '23514');
select pruebas.igual(pruebas.afecta($$update public.fin_gastos_previsibles set monto_estimado_centavos = 99999999999 where id = 'a1660000-0000-4000-8000-000000000001'$$), 1,
  '5: justo el tope sí');
select pruebas.igual(pruebas.afecta($$update public.fin_gastos_previsibles set monto_estimado_centavos = 160000 where id = 'a1660000-0000-4000-8000-000000000001'$$), 1,
  '5: y de vuelta');
select pruebas.falla($$update public.fin_gastos_previsibles set nombre = '' where id = 'a1660000-0000-4000-8000-000000000001'$$, '5: nombre vacío', '23514');
select pruebas.falla($$update public.fin_gastos_previsibles set nombre = '   ' where id = 'a1660000-0000-4000-8000-000000000001'$$, '5: nombre de solo espacios', '23514');
select pruebas.falla($$update public.fin_gastos_previsibles set nombre = ' Predial' where id = 'a1660000-0000-4000-8000-000000000001'$$, '5: nombre sin recortar', '23514');
select pruebas.falla($$update public.fin_gastos_previsibles set nombre = repeat('a', 81) where id = 'a1660000-0000-4000-8000-000000000001'$$, '5: nombre de 81 caracteres', '23514');
select pruebas.igual(pruebas.afecta($$update public.fin_gastos_previsibles set nombre = repeat('á', 80) where id = 'a1660000-0000-4000-8000-000000000001'$$), 1,
  '5: de 80 caracteres sí');
select pruebas.falla(format($$update public.fin_gastos_previsibles set nombre = %L where id = 'a1660000-0000-4000-8000-000000000001'$$, 'Pre' || chr(8203) || 'dial'),
  '5: ancho cero (U+200B) en el nombre', '23514');
select pruebas.falla(format($$update public.fin_gastos_previsibles set nombre = %L where id = 'a1660000-0000-4000-8000-000000000001'$$, 'Predial' || chr(8238)),
  '5: marca de dirección (U+202E)', '23514');
select pruebas.falla(format($$update public.fin_gastos_previsibles set nombre = %L where id = 'a1660000-0000-4000-8000-000000000001'$$, 'Pre' || chr(8294) || 'dial'),
  '5: aislamiento de dirección (U+2066)', '23514');
select pruebas.falla(format($$update public.fin_gastos_previsibles set nombre = %L where id = 'a1660000-0000-4000-8000-000000000001'$$, 'Pre' || chr(173) || 'dial'),
  '5: guion suave (U+00AD)', '23514');
select pruebas.falla(format($$update public.fin_gastos_previsibles set nombre = %L where id = 'a1660000-0000-4000-8000-000000000001'$$, 'Pre' || chr(12644) || 'dial'),
  '5: relleno hangul (U+3164)', '23514');
select pruebas.falla(format($$update public.fin_gastos_previsibles set nombre = %L where id = 'a1660000-0000-4000-8000-000000000001'$$, 'Pre' || chr(65279) || 'dial'),
  '5: BOM (U+FEFF)', '23514');
select pruebas.falla(format($$update public.fin_gastos_previsibles set nombre = %L where id = 'a1660000-0000-4000-8000-000000000001'$$, 'Pre' || chr(7) || 'dial'),
  '5: caracter de control (campana)', '23514');
select pruebas.falla(format($$update public.fin_gastos_previsibles set nombre = %L where id = 'a1660000-0000-4000-8000-000000000001'$$, 'Pre' || chr(133) || 'dial'),
  '5: control C1 (NEL, U+0085)', '23514');
select pruebas.falla(format($$update public.fin_gastos_previsibles set nombre = %L where id = 'a1660000-0000-4000-8000-000000000001'$$, chr(160) || chr(160)),
  '5: nombre solo de espacios no ASCII (U+00A0)', '23514');
select pruebas.falla(format($$update public.fin_gastos_previsibles set nombre = %L where id = 'a1660000-0000-4000-8000-000000000001'$$, chr(12288) || chr(12288)),
  '5: nombre solo de U+3000', '23514');
select pruebas.igual(pruebas.afecta($$update public.fin_gastos_previsibles set nombre = 'Predial (ejemplo)' where id = 'a1660000-0000-4000-8000-000000000001'$$), 1,
  '5: el nombre con acentos y paréntesis sí');
select pruebas.falla($$update public.fin_gastos_previsibles set nombre = 'seguro (EJEMPLO)' where id = 'a1660000-0000-4000-8000-000000000001'$$,
  '5: dos gastos activos del libro no se llaman igual (ni con otra mayúscula)', '23505')
  where false;   -- (el nombre repetido se prueba con las RPC en 168)
select pruebas.falla($$update public.fin_gastos_previsibles set sobrante_a = 'tarjeta' where id = 'a1660000-0000-4000-8000-000000000001'$$, '5: sobrante_a inválido', '23514');
select pruebas.falla($$update public.fin_gastos_previsibles set regla_inhabil = 'pronto' where id = 'a1660000-0000-4000-8000-000000000001'$$, '5: regla inválida', '23514');
select pruebas.falla($$update public.fin_gastos_previsibles set prioridad = 'urgente' where id = 'a1660000-0000-4000-8000-000000000001'$$, '5: prioridad inválida', '23514');
select pruebas.falla($$update public.fin_gastos_previsibles set bien_id = 'b1660000-0000-4000-8000-000000000001' where id = 'a1660000-0000-4000-8000-000000000001'$$,
  '5: el bien de otro libro no se liga (llave compuesta)', '23503');
select pruebas.falla($$update public.fin_gastos_previsibles set cuenta_gasto_id = 'c5000000-0000-4000-8000-000000000001' where id = 'a1660000-0000-4000-8000-000000000001'$$,
  '5: la cuenta de gasto no es una cuenta de dinero', '22023');
select pruebas.falla($$update public.fin_gastos_previsibles set cuenta_gasto_id = 'c7000000-0000-4000-8000-000000000002' where id = 'a1660000-0000-4000-8000-000000000001'$$,
  '5: ni una cuenta de gasto de otro hogar', '23503');
select pruebas.falla($$update public.fin_gastos_previsibles set categoria_id = gen_random_uuid() where id = 'a1660000-0000-4000-8000-000000000001'$$,
  '5: ni una categoría que no existe', '23503');
select pruebas.falla($$update public.fin_sobres_prevision set objetivo_centavos = 0 where gasto_id = 'a1660000-0000-4000-8000-000000000001'$$, '5: objetivo 0', '23514');
select pruebas.falla($$update public.fin_sobres_prevision set objetivo_centavos = 100000000000 where gasto_id = 'a1660000-0000-4000-8000-000000000001'$$, '5: objetivo sobre el tope', '23514');
select pruebas.falla($$update public.fin_sobres_prevision set objetivo_centavos = 99999 where gasto_id = 'a1660000-0000-4000-8000-000000000002'$$,
  '5: objetivo por debajo del apartado inicial declarado (100,000)', '23514');
select pruebas.falla($$update public.fin_sobres_prevision set apartado_inicial_centavos = 624001 where gasto_id = 'a1660000-0000-4000-8000-000000000002'$$,
  '5: apartado inicial por encima del objetivo', '23514');
select pruebas.falla($$update public.fin_sobres_prevision set apartado_inicial_centavos = -1 where gasto_id = 'a1660000-0000-4000-8000-000000000002'$$, '5: apartado inicial negativo', '23514');
select pruebas.falla($$update public.fin_sobres_prevision set vencimiento = '1999-12-31' where gasto_id = 'a1660000-0000-4000-8000-000000000002'$$, '5: vencimiento absurdo', '23514');
select pruebas.falla($$update public.fin_sobres_prevision set cuenta_destino_id = 'c3000000-0000-4000-8000-000000000001' where gasto_id = 'a1660000-0000-4000-8000-000000000001'$$,
  '5: la cuenta destino de otro libro (el banco personal de Ana)', '22023');
select pruebas.falla($$update public.fin_sobres_prevision set cuenta_destino_id = 'c3000000-0000-4000-8000-000000000003' where gasto_id = 'a1660000-0000-4000-8000-000000000001'$$,
  '5: ni una tarjeta (no es dinero ni del libro)', '22023');
select pruebas.falla($$update public.fin_sobres_prevision set cuenta_destino_id = 'c7000000-0000-4000-8000-000000000001' where gasto_id = 'a1660000-0000-4000-8000-000000000001'$$,
  '5: ni la cuenta de otro hogar', '23503');

-- ---------------------------------------------------------------- 6: columnas fijas, hogar falsificado y la máquina de estados (como dueño de las tablas)
select pruebas.como_postgres();
select pruebas.falla($$update public.fin_gastos_previsibles set ciclo_meses = 6 where id = 'a1660000-0000-4000-8000-000000000001'$$,
  '6: ni el dueño de la tabla cambia el ciclo en meses (columna fija)', '42501');
select pruebas.falla($$update public.fin_gastos_previsibles set primer_vencimiento = '2027-04-01' where id = 'a1660000-0000-4000-8000-000000000001'$$,
  '6: ni el ancla', '42501');
select pruebas.falla($$update public.fin_gastos_previsibles set libro_id = pruebas.libro_personal('ana@ejemplo.test') where id = 'a1660000-0000-4000-8000-000000000001'$$,
  '6: ni el libro del gasto (aunque el sobre ya apunta a él)', '42501');
select pruebas.falla($$update public.fin_sobres_prevision set gasto_id = 'a1660000-0000-4000-8000-000000000002' where gasto_id = 'a1660000-0000-4000-8000-000000000001'$$,
  '6: ni el gasto del sobre', '42501');
select pruebas.falla($$update public.fin_sobres_prevision set ciclo = 9 where gasto_id = 'a1660000-0000-4000-8000-000000000001'$$, '6: ni el ciclo', '42501');
select pruebas.falla($$insert into public.fin_gastos_previsibles (creado_por, hogar_id, libro_id, nombre, cuenta_gasto_id, monto_estimado_centavos, primer_vencimiento)
  values (pruebas.id_persona('ana@ejemplo.test'), 'b0000000-0000-4000-8000-000000000002', 'f1000000-0000-4000-8000-000000000001', 'Falsificado', 'c2000000-0000-4000-8000-000000000010', 100, '2027-01-01')$$,
  '6: un gasto con hogar falsificado no cuaja con el libro (llave compuesta)', '23503');
select pruebas.falla($$insert into public.fin_gastos_previsibles (creado_por, hogar_id, libro_id, nombre, cuenta_gasto_id, monto_estimado_centavos, primer_vencimiento)
  values (pruebas.id_persona('ana@ejemplo.test'), 'b0000000-0000-4000-8000-000000000001', gen_random_uuid(), 'Sin libro', 'c2000000-0000-4000-8000-000000000010', 100, '2027-01-01')$$,
  '6: ni con un libro que no existe', '23503');
select pruebas.falla($$insert into public.fin_gastos_previsibles (creado_por, hogar_id, libro_id, nombre, cuenta_gasto_id, monto_estimado_centavos, ciclo_meses, primer_vencimiento)
  values (pruebas.id_persona('ana@ejemplo.test'), 'b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'Mensual', 'c2000000-0000-4000-8000-000000000010', 100, 1, '2027-01-01')$$,
  '6: un ciclo mensual no es previsible (es un compromiso): solo 2, 3, 6 o 12', '23514');
select pruebas.falla($$insert into public.fin_gastos_previsibles (creado_por, hogar_id, libro_id, nombre, cuenta_gasto_id, monto_estimado_centavos, primer_vencimiento, activo)
  values (pruebas.id_persona('ana@ejemplo.test'), 'b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'Nace baja', 'c2000000-0000-4000-8000-000000000010', 100, '2027-01-01', false)$$,
  '6: un gasto nace activo', '22023');
select pruebas.falla($$insert into public.fin_gastos_previsibles (creado_por, hogar_id, libro_id, nombre, cuenta_gasto_id, monto_estimado_centavos, primer_vencimiento)
  values (pruebas.id_persona('ana@ejemplo.test'), 'b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'predial (EJEMPLO)', 'c2000000-0000-4000-8000-000000000010', 100, '2027-01-01')$$,
  '6: dos gastos activos del libro no se llaman igual (ni con otras mayúsculas)', '23505');
select pruebas.falla($$insert into public.fin_sobres_prevision (hogar_id, libro_id, gasto_id, ciclo, vencimiento, objetivo_centavos)
  values ('b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'a1660000-0000-4000-8000-000000000001', 2, '2028-03-27', 100)$$,
  '6: un segundo sobre abierto del mismo gasto', '23505');
select pruebas.falla($$insert into public.fin_sobres_prevision (hogar_id, libro_id, gasto_id, ciclo, vencimiento, objetivo_centavos)
  values ('b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'a1660000-0000-4000-8000-000000000001', 1, '2028-03-27', 100)$$,
  '6: ni repetir el ciclo', '23505');
select pruebas.falla($$insert into public.fin_sobres_prevision (hogar_id, libro_id, gasto_id, ciclo, vencimiento, objetivo_centavos, estado)
  values ('b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'a1660000-0000-4000-8000-000000000001', 2, '2028-03-27', 100, 'cancelado')$$,
  '6: un sobre nace apartando', '22023');
select pruebas.falla($$insert into public.fin_sobres_prevision (hogar_id, libro_id, gasto_id, ciclo, vencimiento, objetivo_centavos, estado)
  values ('b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'a1660000-0000-4000-8000-000000000001', 2, '2028-03-27', 100, 'pagado')$$,
  '6: ni pagado sin movimiento (nace apartando)', '22023');
-- Máquina de estados
select pruebas.falla($$update public.fin_sobres_prevision set estado = 'pagado' where gasto_id = 'a1660000-0000-4000-8000-000000000002'$$,
  '6: pagado exige movimiento y fecha de pago', '23514');
select pruebas.falla($$update public.fin_sobres_prevision set estado = 'pagado', pago_movimiento_id = 'd1000000-0000-4000-8000-000000000012'
  where gasto_id = 'a1660000-0000-4000-8000-000000000002'$$, '6: ni con movimiento sin fecha de pago', '23514');
update public.fin_sobres_prevision set estado = 'pagado', pago_movimiento_id = 'd1000000-0000-4000-8000-000000000012', pagado_el = '2026-10-01'
  where gasto_id = 'a1660000-0000-4000-8000-000000000002';
select pruebas.falla($$update public.fin_sobres_prevision set objetivo_centavos = 600000 where gasto_id = 'a1660000-0000-4000-8000-000000000002'$$,
  '6: un sobre pagado no cambia', '55000');
select pruebas.falla($$update public.fin_sobres_prevision set vencimiento = '2027-08-01' where gasto_id = 'a1660000-0000-4000-8000-000000000002'$$,
  '6: ni su vencimiento', '55000');
select pruebas.falla($$update public.fin_sobres_prevision set estado = 'cancelado', pago_movimiento_id = null, pagado_el = null where gasto_id = 'a1660000-0000-4000-8000-000000000002'$$,
  '6: ni pasa de pagado a cancelado', '55000');
select pruebas.falla($$update public.fin_sobres_prevision set estado = 'apartando', pago_movimiento_id = null, pagado_el = null, objetivo_centavos = 500000
  where gasto_id = 'a1660000-0000-4000-8000-000000000002'$$, '6: al reabrir un pagado solo cambia el estado', '55000');
select pruebas.falla($$insert into public.fin_sobres_prevision (hogar_id, libro_id, gasto_id, ciclo, vencimiento, objetivo_centavos, pago_movimiento_id, estado, pagado_el)
  values ('b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'a1660000-0000-4000-8000-000000000001', 2, '2028-03-27', 100,
          'd1000000-0000-4000-8000-000000000012', 'pagado', '2026-10-01')$$, '6: un sobre no nace pagado', '22023');
update public.fin_sobres_prevision set estado = 'cancelado' where gasto_id = 'a1660000-0000-4000-8000-000000000001';
select pruebas.falla($$update public.fin_sobres_prevision set objetivo_centavos = 170000 where gasto_id = 'a1660000-0000-4000-8000-000000000001'$$,
  '6: un sobre cancelado no cambia', '55000');
select pruebas.igual(pruebas.afecta($$update public.fin_sobres_prevision set estado = 'cancelado' where gasto_id = 'a1660000-0000-4000-8000-000000000001'$$), 1,
  '6: repetir el mismo estado cancelado es un cambio vacío, no un error');
-- (un mismo movimiento no liquida dos sobres)
select pruebas.falla($$update public.fin_sobres_prevision set estado = 'pagado', pago_movimiento_id = 'd1000000-0000-4000-8000-000000000012', pagado_el = '2026-10-01'
  where gasto_id = 'a1660000-0000-4000-8000-000000000003'$$, '6: un movimiento liquida un solo sobre', '23505');
select pruebas.falla($$insert into public.fin_sobres_prevision (hogar_id, libro_id, gasto_id, ciclo, vencimiento, objetivo_centavos)
  values ('b0000000-0000-4000-8000-000000000002', 'f1000000-0000-4000-8000-000000000001', 'a1660000-0000-4000-8000-000000000001', 2, '2028-03-27', 100)$$,
  '6: un sobre con hogar falsificado no cuaja', '23503');
select pruebas.falla($$insert into public.fin_sobres_prevision (hogar_id, libro_id, gasto_id, ciclo, vencimiento, objetivo_centavos)
  values ('b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('alex@ejemplo.test'), 'a1660000-0000-4000-8000-000000000001', 2, '2028-03-27', 100)$$,
  '6: ni un sobre del libro de Alex colgado del gasto del compartido (llave compuesta libro+gasto)', '23503');
-- Gasto dado de baja
update public.fin_gastos_previsibles set activo = false where id = 'a1660000-0000-4000-8000-000000000001';
select pruebas.falla($$update public.fin_gastos_previsibles set activo = true where id = 'a1660000-0000-4000-8000-000000000001'$$, '6: un gasto de baja no se reactiva', '55000');
select pruebas.falla($$update public.fin_gastos_previsibles set nombre = 'Revivido' where id = 'a1660000-0000-4000-8000-000000000001'$$, '6: ni cambia', '55000');

-- ---------------------------------------------------------------- 7: bitácora sin cifras y realtime sin datos
select pruebas.igual((select count(*)::int from public.bitacora where tabla = 'fin_gastos_previsibles' and accion = 'insertar'), 3,
  '7: la creación de cada gasto quedó en la bitácora');
select pruebas.ok(not exists (select 1 from public.bitacora b where b.tabla in ('fin_gastos_previsibles', 'fin_sobres_prevision')
    and (b.detalle::text like '%monto_estimado%' or b.detalle::text like '%objetivo_centavos%' or b.detalle::text like '%apartado_inicial%')),
  '7: ningún renglón de la bitácora trae monto estimado, objetivo ni apartado inicial');
select pruebas.ok(not exists (select 1 from public.bitacora b where b.tabla in ('fin_gastos_previsibles', 'fin_sobres_prevision')
    and (b.detalle::text ~ ':\s*(156000|624000|130000|160000|100000)\s*[,}]')),
  '7: ni las cifras del ejemplo aparecen en claro');
select pruebas.ok(exists (select 1 from public.bitacora b where b.tabla = 'fin_gastos_previsibles' and b.accion = 'actualizar'
    and b.detalle -> 'despues' ->> 'prioridad' = 'deseable'), '7: un cambio de prioridad sí deja renglón (con quién y cuándo)');
select pruebas.igual((select count(*)::int from public.bitacora b where b.tabla = 'fin_sobres_prevision' and b.accion = 'actualizar'
    and b.detalle -> 'despues' ->> 'estado' = 'pagado'), 1, '7: pasar un sobre a pagado también');
select pruebas.como_postgres();
select set_config('gravity.fin_realtime_avisados', '', true);
delete from realtime.messages;
select pruebas.como('ana@ejemplo.test');
select public.fin_prevision_crear('a1660000-0000-4000-8000-000000000004', 'f1000000-0000-4000-8000-000000000001', 'Agua potable (ejemplo)',
  'c2000000-0000-4000-8000-000000000003', 78000, '2027-02-25', null, 12::smallint);
select pruebas.como_postgres();
select pruebas.igual((select count(*)::int from realtime.messages), 1, '7: crear un gasto emite exactamente un mensaje (aunque toca dos tablas)');
select pruebas.ok((select topic = 'finanzas:libro:f1000000-0000-4000-8000-000000000001' and event = 'cambio' and payload = '{"v": 1}'::jsonb
    from realtime.messages), '7: va al canal del libro, evento «cambio» y cuerpo {"v":1}: sin filas ni cifras');
rollback;
