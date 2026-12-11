-- Finanzas · sección «Presupuesto», etapa 2: el sobre de IMPREVISTOS (migración 20261184). Es un sobre variable con rol; uno solo activo por
-- libro; siempre arrastra al remanente; lo administra quien administra el libro, desde cualquier dispositivo (D4 cambió el 12/dic/2026:
-- el teléfono también crea y edita conceptos y montos). El 5 % por omisión lo calcula la app (decisión del dueño); el servidor solo
-- guarda el rol y sus reglas. Todo inventado (Hogar Ejemplo).
begin;

select pruebas.como_postgres();
select pruebas.ok(not exists (select 1 from public.fin_sobres where rol <> 'normal'), '1: los sobres que ya existían quedan en rol normal');
select pruebas.ok((select is_nullable = 'NO' and column_default like '%normal%' from information_schema.columns
    where table_name = 'fin_sobres' and column_name = 'rol'), '1: el rol es obligatorio, normal por omisión');
select pruebas.ok(has_column_privilege('authenticated', 'public.fin_sobres', 'rol', 'insert')
  and has_column_privilege('authenticated', 'public.fin_sobres', 'rol', 'update')
  and not has_column_privilege('anon', 'public.fin_sobres', 'rol', 'update')
  , '1: el rol lo escribe authenticated (con RLS), no anon');
select pruebas.ok(not exists (select 1 from pg_policies p where p.tablename = 'fin_sobres'
    and (coalesce(p.qual, '') ilike '%dispositivo%' or coalesce(p.with_check, '') ilike '%dispositivo%')), '1: la política de sobres no mira el dispositivo');

-- ---------------------------------------------------------------- 2: Ana crea el sobre de imprevistos del compartido
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.afecta($$insert into public.fin_sobres (id, hogar_id, libro_id, cuenta_gasto_id, nombre, monto_semanal_centavos, modo_arrastre, rol)
  values ('e4690000-0000-4000-8000-000000000001', 'b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001',
          'c2000000-0000-4000-8000-000000000006', 'Imprevistos (ejemplo)', 25000, 'al_remanente', 'imprevistos')$$), 1,
  '2: quien administra crea el sobre de imprevistos (al remanente)');
select pruebas.falla($$insert into public.fin_sobres (hogar_id, libro_id, cuenta_gasto_id, nombre, monto_semanal_centavos, modo_arrastre, rol)
  values ('b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'c2000000-0000-4000-8000-000000000007', 'Otro colchón (ejemplo)', 100, 'al_remanente', 'imprevistos')$$,
  '2: un segundo de imprevistos activo en el mismo libro', '23505');
select pruebas.falla($$insert into public.fin_sobres (hogar_id, libro_id, cuenta_gasto_id, nombre, monto_semanal_centavos, rol)
  values ('b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'), 'c2000000-0000-4000-8000-000000000007', 'Colchón que arrastra (ejemplo)', 100, 'imprevistos')$$,
  '2: imprevistos con arrastre «arrastrar» (el de siempre) se rechaza', '23514');
select pruebas.falla($$insert into public.fin_sobres (hogar_id, libro_id, cuenta_gasto_id, nombre, monto_semanal_centavos, rol, modo_arrastre)
  values ('b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'), 'c2000000-0000-4000-8000-000000000007', 'Rol raro (ejemplo)', 100, 'ahorro', 'al_remanente')$$,
  '2: un rol fuera del catálogo', '23514');
select pruebas.igual(pruebas.afecta($$insert into public.fin_sobres (id, hogar_id, libro_id, cuenta_gasto_id, nombre, monto_semanal_centavos, modo_arrastre, rol)
  values ('e4690000-0000-4000-8000-000000000002', 'b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
          'c2000000-0000-4000-8000-000000000007', 'Imprevistos de Ana (ejemplo)', 15000, 'al_remanente', 'imprevistos')$$), 1,
  '2: otro libro puede tener el suyo (uno por libro)');
select pruebas.igual(pruebas.afecta($$update public.fin_sobres set monto_semanal_centavos = 27000, piso_minimo_centavos = 0 where id = 'e4690000-0000-4000-8000-000000000001'$$), 1,
  '2: se edita el monto del sobre de imprevistos');
select pruebas.falla($$update public.fin_sobres set modo_arrastre = 'arrastrar' where id = 'e4690000-0000-4000-8000-000000000001'$$, '2: no se le cambia el arrastre', '23514');
select pruebas.falla($$update public.fin_sobres set rol = 'imprevistos', modo_arrastre = 'al_remanente' where id = 'e4000000-0000-4000-8000-000000000001'$$,
  '2: convertir otro sobre del libro en imprevistos tropieza con el único activo', '23505');
select pruebas.falla($$update public.fin_sobres set rol = 'ahorro' where id = 'e4000000-0000-4000-8000-000000000001'$$, '2: rol fuera del catálogo', '23514');
select pruebas.falla($$update public.fin_sobres set hogar_id = 'b0000000-0000-4000-8000-000000000002' where id = 'e4690000-0000-4000-8000-000000000001'$$,
  '2: el hogar no se falsifica', '42501');
-- Dar de baja el de imprevistos libera el lugar
select pruebas.igual(pruebas.afecta($$update public.fin_sobres set activo = false where id = 'e4690000-0000-4000-8000-000000000001'$$), 1, '2: se da de baja el de imprevistos');
select pruebas.igual(pruebas.afecta($$insert into public.fin_sobres (id, hogar_id, libro_id, cuenta_gasto_id, nombre, monto_semanal_centavos, modo_arrastre, rol)
  values ('e4690000-0000-4000-8000-000000000003', 'b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001',
          'c2000000-0000-4000-8000-000000000006', 'Imprevistos nuevos (ejemplo)', 20000, 'al_remanente', 'imprevistos')$$), 1,
  '2: y entonces se crea uno nuevo');
-- Un sobre normal se vuelve imprevistos en el libro de Ana (donde ya hay uno): 23505; en uno sin él, sí
select pruebas.falla($$update public.fin_sobres set rol = 'imprevistos', modo_arrastre = 'al_remanente' where id = 'e4000000-0000-4000-8000-000000000004'$$,
  '2: el libro personal de Ana ya tiene el suyo', '23505');
select pruebas.igual(pruebas.afecta($$update public.fin_sobres set activo = false where id = 'e4690000-0000-4000-8000-000000000002'$$), 1, '2: se da de baja el de Ana');
select pruebas.igual(pruebas.afecta($$update public.fin_sobres set rol = 'imprevistos', modo_arrastre = 'al_remanente' where id = 'e4000000-0000-4000-8000-000000000004'$$), 1,
  '2: y un sobre normal pasa a ser el de imprevistos');
select pruebas.igual((select count(*)::int from public.fin_sobres where rol = 'imprevistos' and activo and libro_id = pruebas.libro_personal('ana@ejemplo.test')), 1, '2: uno solo activo en el libro de Ana');

-- ---------------------------------------------------------------- 3: invisibles y nombre (las reglas de siempre del sobre)
select pruebas.falla(format($$insert into public.fin_sobres (hogar_id, libro_id, cuenta_gasto_id, nombre, monto_semanal_centavos)
  values ('b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'c2000000-0000-4000-8000-000000000007', %L, 100)$$, ' '),
  '3: nombre de solo espacios', '23514');
select pruebas.falla(format($$insert into public.fin_sobres (hogar_id, libro_id, cuenta_gasto_id, nombre, monto_semanal_centavos)
  values ('b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'c2000000-0000-4000-8000-000000000007', %L, 100)$$, repeat('a', 81)),
  '3: nombre de 81 caracteres', '23514');

-- ---------------------------------------------------------------- 4: el teléfono también (D4 cambió); la tablet pública y la cuidadora no
select pruebas.como('alex@ejemplo.test');
select pruebas.ok(public.registrar_dispositivo('token-telefono-alex-169', 'android', 'Teléfono de Alex (ejemplo)', 'telefono') is not null, '4: Alex tiene registrado un teléfono');
select pruebas.igual(pruebas.afecta($$update public.fin_sobres set monto_semanal_centavos = 21000 where id = 'e4690000-0000-4000-8000-000000000003'$$), 1,
  '4: Alex, desde el teléfono, edita el monto del sobre de imprevistos del compartido');
select pruebas.igual(pruebas.afecta($$insert into public.fin_sobres (hogar_id, libro_id, cuenta_gasto_id, nombre, monto_semanal_centavos)
  values ('b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'c2000000-0000-4000-8000-000000000007', 'Peluquería (ejemplo)', 8000)$$), 1,
  '4: y crea un concepto nuevo de presupuesto');
select pruebas.igual(pruebas.afecta($$update public.fin_sobres set monto_semanal_centavos = 1 where libro_id = pruebas.libro_personal('ana@ejemplo.test')$$), 0,
  '4: pero no toca el libro personal de Ana');
select pruebas.como('carla@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.fin_sobres$$), 0, '5: la familiar no ve sobres');
select pruebas.falla($$insert into public.fin_sobres (hogar_id, libro_id, cuenta_gasto_id, nombre, monto_semanal_centavos)
  values ('b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'c2000000-0000-4000-8000-000000000007', 'Intruso', 100)$$, '5: ni crea', '42501');
select pruebas.como('diana@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.fin_sobres set monto_semanal_centavos = 1$$), 0, '5: la cuidadora no cambia ningún sobre');
select pruebas.como('casa@ejemplo.test');
select pruebas.ok(public.registrar_dispositivo('token-tablet-casa-169', 'android', 'Tablet de la casa (ejemplo)', 'tablet_publica') is not null, '5: la casa tiene su tablet pública');
select pruebas.igual(pruebas.cuenta($$select * from public.fin_sobres$$), 0, '5: la tablet pública no ve sobres');
select pruebas.igual(pruebas.afecta($$update public.fin_sobres set monto_semanal_centavos = 1$$), 0, '5: ni los edita');
select pruebas.falla($$insert into public.fin_sobres (hogar_id, libro_id, cuenta_gasto_id, nombre, monto_semanal_centavos, rol, modo_arrastre)
  values ('b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'c2000000-0000-4000-8000-000000000007', 'Intruso', 100, 'imprevistos', 'al_remanente')$$,
  '5: ni crea uno de imprevistos', '42501');
select pruebas.como('elena@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.fin_sobres where rol = 'imprevistos'$$), 0, '5: otro hogar no ve sobres de imprevistos');
select pruebas.como_anon();
select pruebas.falla($$select rol from public.fin_sobres$$, '5: anon no lee', '42501');

-- ---------------------------------------------------------------- 6: contrato: el 5 % del ingreso semanal (la cuenta es de la app; aquí solo se comprueba que cabe)
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.fin_sobres set monto_semanal_centavos = (415385 * 5 / 100), piso_minimo_centavos = 0 where id = 'e4690000-0000-4000-8000-000000000003'$$), 1,
  '6: el 5 % de un ingreso semanal de $4,153.85 (20,769 centavos) cabe como monto del sobre');
select pruebas.igual((select monto_semanal_centavos from public.fin_sobres where id = 'e4690000-0000-4000-8000-000000000003'), 20769::bigint, '6: se guardó el monto entero en centavos');
rollback;
