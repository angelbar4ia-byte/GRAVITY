-- Finanzas · sección «Presupuesto», etapa 2: las RPC de los gastos previsibles (migración 20261183).
-- crear (idempotente por id), ajustar, vincular_pago (liquida el sobre y abre el siguiente; sobrante al ciclo siguiente), deshacer_pago,
-- dar_de_baja y fin_prevision_apartado (calculado, no guardado). Permisos como fin_compromisos: quien administra el libro crea, ajusta,
-- deshace y da de baja; quien escribe vincula el pago. La RLS y las RPC NO distinguen dispositivo (D4 cambió el 12/dic/2026): el teléfono
-- puede lo mismo que la laptop; la tablet pública de la casa y la cuidadora NO pueden. Los mensajes de error no traen cifras ni nombres.
-- Todo inventado (Hogar Ejemplo).
begin;

create function pg_temp.mov(p_id uuid, p_monto bigint, p_cat uuid, p_fecha date default '2027-03-20',
                            p_origen uuid default 'c5000000-0000-4000-8000-000000000001',
                            p_destino uuid default 'c2000000-0000-4000-8000-000000000010')
returns uuid language sql as $$
  insert into public.fin_movimientos (id, hogar_id, tipo, fecha, registrado_en, cuenta_origen_id, cuenta_destino_id, monto_centavos, categoria_id)
  values (p_id, 'b0000000-0000-4000-8000-000000000001', 'gasto', p_fecha, '2026-12-11 12:00:00-06', p_origen, p_destino, p_monto, p_cat)
  returning id
$$;

grant execute on function pg_temp.mov(uuid, bigint, uuid, date, uuid, uuid) to authenticated;

-- ---------------------------------------------------------------- 1: crear
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(public.fin_prevision_crear('a1680000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'Predial (ejemplo)',
    'c2000000-0000-4000-8000-000000000010', 156000, '2027-03-27', 'c1000000-0000-4000-8000-000000000019', 12::smallint,
    p_cuenta_destino => 'c5000000-0000-4000-8000-000000000001'),
  md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, '1: crear devuelve el sobre del ciclo 1 (id determinista)');
select pruebas.igual(pruebas.cuenta($$select * from public.fin_sobres_prevision where gasto_id = 'a1680000-0000-4000-8000-000000000001'$$), 1, '1: un sobre');
select pruebas.ok((select s.ciclo = 1 and s.vencimiento = '2027-03-27' and s.objetivo_centavos = 156000 and s.estado = 'apartando'
    and s.apartado_inicial_centavos = 0 from public.fin_sobres_prevision s where s.gasto_id = 'a1680000-0000-4000-8000-000000000001'),
  '1: ciclo 1, vence el primer vencimiento, objetivo = monto, apartando, apartado inicial 0');
select pruebas.ok((select g.creado_por = pruebas.id_persona('ana@ejemplo.test') and g.activo and g.prioridad = 'necesario' and not g.protegida
    and g.regla_inhabil = 'siguiente_dia_habil' and g.sobrante_a = 'siguiente_ciclo' from public.fin_gastos_previsibles g
    where g.id = 'a1680000-0000-4000-8000-000000000001'), '1: quién lo creó lo pone el servidor; defaults del diseño');
-- idempotencia
select pruebas.igual(public.fin_prevision_crear('a1680000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'Predial (ejemplo)',
    'c2000000-0000-4000-8000-000000000010', 156000, '2027-03-27', 'c1000000-0000-4000-8000-000000000019', 12::smallint,
    p_cuenta_destino => 'c5000000-0000-4000-8000-000000000001'),
  md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, '1: reenviar la misma solicitud devuelve el mismo sobre');
select pruebas.igual(pruebas.cuenta($$select * from public.fin_gastos_previsibles where id = 'a1680000-0000-4000-8000-000000000001'$$), 1, '1: sin duplicar el gasto');
select pruebas.igual(pruebas.cuenta($$select * from public.fin_sobres_prevision where gasto_id = 'a1680000-0000-4000-8000-000000000001'$$), 1, '1: ni el sobre');
select pruebas.falla($$select public.fin_prevision_crear('a1680000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'Predial (ejemplo)',
    'c2000000-0000-4000-8000-000000000010', 156001, '2027-03-27', 'c1000000-0000-4000-8000-000000000019', 12::smallint,
    p_cuenta_destino => 'c5000000-0000-4000-8000-000000000001')$$, '1: el mismo id con otro monto es 23505', '23505');
select pruebas.falla($$select public.fin_prevision_crear('a1680000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'Predial (ejemplo)',
    'c2000000-0000-4000-8000-000000000010', 156000, '2027-03-27', 'c1000000-0000-4000-8000-000000000019', 12::smallint)$$,
  '1: ni sin la cuenta destino', '23505');
select pruebas.falla($$select public.fin_prevision_crear('a1680000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'), 'Predial (ejemplo)',
    'c2000000-0000-4000-8000-000000000010', 156000, '2027-03-27', 'c1000000-0000-4000-8000-000000000019', 12::smallint)$$,
  '1: ni en otro libro', '23505');
select pruebas.falla($$select public.fin_prevision_crear('a1680000-0000-4000-8000-000000000099', 'f1000000-0000-4000-8000-000000000001', 'predial (EJEMPLO)',
    'c2000000-0000-4000-8000-000000000010', 1000, '2027-03-27', null, 12::smallint)$$,
  '1: otro id con el mismo nombre activo (otras mayúsculas) es 23505', '23505');
-- validaciones (22023, mensajes fijos)
select pruebas.falla(format($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', %L, 'c2000000-0000-4000-8000-000000000010', 1000, '2027-03-27')$$, ''),
  '1: nombre vacío', '22023');
select pruebas.falla(format($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', %L, 'c2000000-0000-4000-8000-000000000010', 1000, '2027-03-27')$$, '   '),
  '1: nombre de espacios', '22023');
select pruebas.falla(format($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', %L, 'c2000000-0000-4000-8000-000000000010', 1000, '2027-03-27')$$, repeat('a', 81)),
  '1: nombre de 81 caracteres', '22023');
select pruebas.falla(format($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', %L, 'c2000000-0000-4000-8000-000000000010', 1000, '2027-03-27')$$, 'Se' || chr(8203) || 'guro'),
  '1: ancho cero en el nombre', '22023');
select pruebas.falla(format($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', %L, 'c2000000-0000-4000-8000-000000000010', 1000, '2027-03-27')$$, 'Se' || chr(8238) || 'guro'),
  '1: marca de dirección en el nombre', '22023');
select pruebas.falla(format($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', %L, 'c2000000-0000-4000-8000-000000000010', 1000, '2027-03-27')$$, 'Se' || chr(10) || 'guro'),
  '1: salto de línea en el nombre', '22023');
select pruebas.falla(format($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', %L, 'c2000000-0000-4000-8000-000000000010', 1000, '2027-03-27')$$, chr(160)),
  '1: nombre solo de NBSP', '22023');
select pruebas.falla($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', 'Cero', 'c2000000-0000-4000-8000-000000000010', 0, '2027-03-27')$$, '1: monto 0', '22023');
select pruebas.falla($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', 'Negativo', 'c2000000-0000-4000-8000-000000000010', -5, '2027-03-27')$$, '1: monto negativo', '22023');
select pruebas.falla($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', 'Enorme', 'c2000000-0000-4000-8000-000000000010', 100000000000, '2027-03-27')$$, '1: monto sobre el tope', '22023');
select pruebas.falla($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', 'Nulo', 'c2000000-0000-4000-8000-000000000010', null, '2027-03-27')$$, '1: monto nulo', '22023');
select pruebas.falla($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', 'Mensual', 'c2000000-0000-4000-8000-000000000010', 1000, '2027-03-27', null, 1::smallint)$$, '1: ciclo de 1 mes (es un compromiso)', '22023');
select pruebas.falla($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', 'Cinco', 'c2000000-0000-4000-8000-000000000010', 1000, '2027-03-27', null, 5::smallint)$$, '1: ciclo de 5 meses', '22023');
select pruebas.falla($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', 'Fecha', 'c2000000-0000-4000-8000-000000000010', 1000, '1999-12-31')$$, '1: fecha absurda', '22023');
select pruebas.falla($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', 'Fecha', 'c2000000-0000-4000-8000-000000000010', 1000, null)$$, '1: sin fecha', '22023');
select pruebas.falla($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', 'Regla', 'c2000000-0000-4000-8000-000000000010', 1000, '2027-03-27', null, null, 'pronto')$$, '1: regla inválida', '22023');
select pruebas.falla($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', 'Prio', 'c2000000-0000-4000-8000-000000000010', 1000, '2027-03-27', null, null, p_prioridad => 'urgente')$$, '1: prioridad inválida', '22023');
select pruebas.falla($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', 'Apartado', 'c2000000-0000-4000-8000-000000000010', 1000, '2027-03-27', null, null, p_apartado_inicial => 1001)$$, '1: apartado inicial mayor al monto', '22023');
select pruebas.falla($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', 'Apartado', 'c2000000-0000-4000-8000-000000000010', 1000, '2027-03-27', null, null, p_apartado_inicial => -1)$$, '1: apartado inicial negativo', '22023');
select pruebas.falla($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', 'Cuenta', 'c5000000-0000-4000-8000-000000000001', 1000, '2027-03-27')$$, '1: la cuenta de gasto es una cuenta de dinero', '22023');
select pruebas.falla($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', 'Cuenta', 'c7000000-0000-4000-8000-000000000002', 1000, '2027-03-27')$$, '1: la cuenta de gasto de otro hogar', '22023');
select pruebas.falla($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', 'Cuenta', null, 1000, '2027-03-27')$$, '1: sin cuenta de gasto', '22023');
select pruebas.falla($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', 'Categoria', 'c2000000-0000-4000-8000-000000000010', 1000, '2027-03-27', gen_random_uuid())$$, '1: categoría que no existe', '22023');
select pruebas.falla($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', 'Destino', 'c2000000-0000-4000-8000-000000000010', 1000, '2027-03-27', p_cuenta_destino => 'c3000000-0000-4000-8000-000000000001')$$,
  '1: cuenta destino de otro libro (banco personal de Ana)', '22023');
select pruebas.falla($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', 'Destino', 'c2000000-0000-4000-8000-000000000010', 1000, '2027-03-27', p_cuenta_destino => 'c2000000-0000-4000-8000-000000000001')$$,
  '1: cuenta destino que es de gasto', '22023');
select pruebas.falla($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', 'Destino', 'c2000000-0000-4000-8000-000000000010', 1000, '2027-03-27', p_cuenta_destino => gen_random_uuid())$$,
  '1: cuenta destino que no existe', '22023');
select pruebas.falla($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', 'Bien', 'c2000000-0000-4000-8000-000000000010', 1000, '2027-03-27', p_bien => gen_random_uuid())$$,
  '1: bien que no existe', '22023');
select pruebas.falla($$select public.fin_prevision_crear(null, 'f1000000-0000-4000-8000-000000000001', 'Sin id', 'c2000000-0000-4000-8000-000000000010', 1000, '2027-03-27')$$, '1: sin id', '22023');
select pruebas.igual(pruebas.cuenta($$select * from public.fin_gastos_previsibles$$), 1, '1: lo rechazado no dejó nada (sigue solo el predial)');
-- un pago único (sin ciclo), con lo ya apartado
select public.fin_prevision_crear('a1680000-0000-4000-8000-000000000002', 'f1000000-0000-4000-8000-000000000001', 'Reparación del techo (ejemplo)',
  'c2000000-0000-4000-8000-000000000002', 400000, '2027-06-10', 'c1000000-0000-4000-8000-000000000004', null, p_apartado_inicial => 150000);
select pruebas.ok((select s.apartado_inicial_centavos = 150000 and g.ciclo_meses is null from public.fin_gastos_previsibles g
    join public.fin_sobres_prevision s on s.gasto_id = g.id where g.id = 'a1680000-0000-4000-8000-000000000002'),
  '1: un pago único se crea con su apartado inicial y sin ciclo');
-- un gasto con categoría padre de nivel 1 (para el nieto)
select public.fin_prevision_crear('a1680000-0000-4000-8000-000000000003', 'f1000000-0000-4000-8000-000000000001', 'Despensa grande (ejemplo)',
  'c2000000-0000-4000-8000-000000000001', 90000, '2027-04-01', 'c1000000-0000-4000-8000-000000000001', 3::smallint);
-- el libro personal de Ana: otro gasto (para los cruces)
select public.fin_prevision_crear('a1680000-0000-4000-8000-000000000004', pruebas.libro_personal('ana@ejemplo.test'), 'Seguro del auto de Ana (ejemplo)',
  'c2000000-0000-4000-8000-000000000005', 624000, '2027-07-15', null, 6::smallint);

-- permisos de crear
select pruebas.como('alex@ejemplo.test');
select pruebas.ok(public.fin_prevision_crear('a1680000-0000-4000-8000-000000000005', 'f1000000-0000-4000-8000-000000000001', 'Verificación de Alex (ejemplo)',
    'c2000000-0000-4000-8000-000000000004', 80000, '2027-08-01', null, 12::smallint) is not null,
  '2: Alex, miembro del compartido, crea un gasto (desde cualquier dispositivo: la RPC solo mira su rol)');
select pruebas.ok(public.registrar_dispositivo('token-telefono-alex-168', 'android', 'Teléfono de Alex (ejemplo)', 'telefono') is not null, '2: Alex registra su teléfono');
select pruebas.ok(public.fin_prevision_crear('a1680000-0000-4000-8000-000000000006', 'f1000000-0000-4000-8000-000000000001', 'Tenencia (ejemplo)',
    'c2000000-0000-4000-8000-000000000004', 70000, '2027-08-05', null, 12::smallint) is not null,
  '2: y, con el teléfono registrado, crea otro igual (D4: el teléfono también crea conceptos de pago)');
select pruebas.falla($$select public.fin_prevision_crear(gen_random_uuid(), pruebas.libro_personal('ana@ejemplo.test'), 'Intruso', 'c2000000-0000-4000-8000-000000000010', 1000, '2027-03-27')$$,
  '2: Alex no crea en el libro personal de Ana', '42501');
select pruebas.falla($$select public.fin_prevision_crear(gen_random_uuid(), gen_random_uuid(), 'Fantasma', 'c2000000-0000-4000-8000-000000000010', 1000, '2027-03-27')$$,
  '2: un libro que no existe responde igual que uno sin permiso', '42501');
select pruebas.como('carla@ejemplo.test');
select pruebas.falla($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', 'Intruso', 'c2000000-0000-4000-8000-000000000010', 1000, '2027-03-27')$$, '2: la familiar no crea', '42501');
select pruebas.como('diana@ejemplo.test');
select pruebas.falla($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', 'Intruso', 'c2000000-0000-4000-8000-000000000010', 1000, '2027-03-27')$$, '2: la cuidadora no crea', '42501');
select pruebas.como('casa@ejemplo.test');
select pruebas.ok(public.registrar_dispositivo('token-tablet-casa-168', 'android', 'Tablet de la casa (ejemplo)', 'tablet_publica') is not null, '2: la casa registra su tablet pública');
select pruebas.falla($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', 'Intruso', 'c2000000-0000-4000-8000-000000000010', 1000, '2027-03-27')$$, '2: la tablet pública no crea', '42501');
select pruebas.como('elena@ejemplo.test');
select pruebas.falla($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', 'Intruso', 'c2000000-0000-4000-8000-000000000010', 1000, '2027-03-27')$$, '2: otro hogar no crea', '42501');
select pruebas.como('marta@ejemplo.test');
select public.fin_registrar_consulta_maestra('f1000000-0000-4000-8000-000000000001');
select pruebas.falla($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', 'Intruso', 'c2000000-0000-4000-8000-000000000010', 1000, '2027-03-27')$$, '2: la maestra, aun con consulta, solo lee', '42501');
select pruebas.como_anon();
select pruebas.falla($$select public.fin_prevision_crear(gen_random_uuid(), 'f1000000-0000-4000-8000-000000000001', 'Intruso', 'c2000000-0000-4000-8000-000000000010', 1000, '2027-03-27')$$, '2: anon no ejecuta la RPC', '42501');

-- ---------------------------------------------------------------- 3: ajustar
select pruebas.como('ana@ejemplo.test');
select public.fin_prevision_ajustar(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, 160000);
select pruebas.ok((select objetivo_centavos = 160000 and vencimiento = '2027-03-27' from public.fin_sobres_prevision where gasto_id = 'a1680000-0000-4000-8000-000000000001'), '3: ajusta solo el objetivo');
select pruebas.ok((select monto_estimado_centavos = 156000 from public.fin_gastos_previsibles where id = 'a1680000-0000-4000-8000-000000000001'), '3: con alcance «solo este» el monto estimado del gasto no cambia');
select public.fin_prevision_ajustar(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, null, '2027-03-30');
select pruebas.ok((select objetivo_centavos = 160000 and vencimiento = '2027-03-30' from public.fin_sobres_prevision where gasto_id = 'a1680000-0000-4000-8000-000000000001'), '3: ajusta solo el vencimiento');
select public.fin_prevision_ajustar(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, 161000, null, 'este_y_siguientes');
select pruebas.ok((select monto_estimado_centavos = 161000 from public.fin_gastos_previsibles where id = 'a1680000-0000-4000-8000-000000000001'), '3: «este y siguientes» cambia también el monto estimado');
select public.fin_prevision_ajustar(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, 161000, null, 'este_y_siguientes');
select pruebas.ok((select objetivo_centavos = 161000 from public.fin_sobres_prevision where gasto_id = 'a1680000-0000-4000-8000-000000000001'), '3: repetirlo no cambia nada (idempotente)');
select pruebas.falla($$select public.fin_prevision_ajustar(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, null, null, 'este_y_siguientes')$$, '3: «este y siguientes» sin monto', '22023');
select pruebas.falla($$select public.fin_prevision_ajustar(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, 1000, null, 'todos')$$, '3: alcance inválido', '22023');
select pruebas.falla($$select public.fin_prevision_ajustar(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, 0)$$, '3: objetivo 0', '22023');
select pruebas.falla($$select public.fin_prevision_ajustar(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, 100000000000)$$, '3: objetivo sobre el tope', '22023');
select pruebas.falla($$select public.fin_prevision_ajustar(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, null, '2101-01-01')$$, '3: vencimiento absurdo', '22023');
select pruebas.falla($$select public.fin_prevision_ajustar(md5('sobre_prevision:a1680000-0000-4000-8000-000000000002:1')::uuid, 100000)$$,
  '3: objetivo por debajo del apartado inicial (150,000)', '22023');
select pruebas.falla($$select public.fin_prevision_ajustar(gen_random_uuid(), 100)$$, '3: un sobre que no existe', '42501');
select pruebas.como('alex@ejemplo.test');
select pruebas.falla($$select public.fin_prevision_ajustar(md5('sobre_prevision:a1680000-0000-4000-8000-000000000004:1')::uuid, 100)$$, '3: Alex no ajusta el sobre del libro personal de Ana (responde igual que si no existiera)', '42501');
select public.fin_prevision_ajustar(md5('sobre_prevision:a1680000-0000-4000-8000-000000000005:1')::uuid, 81000);
select pruebas.ok((select objetivo_centavos = 81000 from public.fin_sobres_prevision where gasto_id = 'a1680000-0000-4000-8000-000000000005'), '3: Alex ajusta el suyo, y con el teléfono registrado');
select pruebas.como('carla@ejemplo.test');
select pruebas.falla($$select public.fin_prevision_ajustar(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, 100)$$, '3: la familiar no ajusta', '42501');
select pruebas.como('diana@ejemplo.test');
select pruebas.falla($$select public.fin_prevision_ajustar(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, 100)$$, '3: la cuidadora no ajusta', '42501');
select pruebas.como('casa@ejemplo.test');
select pruebas.falla($$select public.fin_prevision_ajustar(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, 100)$$, '3: la tablet pública no ajusta', '42501');
select pruebas.como('elena@ejemplo.test');
select pruebas.falla($$select public.fin_prevision_ajustar(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, 100)$$, '3: otro hogar no ajusta', '42501');
select pruebas.como_anon();
select pruebas.falla($$select public.fin_prevision_ajustar(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, 100)$$, '3: anon no', '42501');

-- ---------------------------------------------------------------- 4: apartado calculado (y no guardado)
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(public.fin_prevision_apartado(md5('sobre_prevision:a1680000-0000-4000-8000-000000000002:1')::uuid), 150000::bigint, '4: sin semanas cerradas, el apartado es el inicial');
select pruebas.igual(public.fin_prevision_apartado(gen_random_uuid()), null::bigint, '4: un sobre que no existe da nulo');
select pruebas.como('carla@ejemplo.test');
select pruebas.igual(public.fin_prevision_apartado(md5('sobre_prevision:a1680000-0000-4000-8000-000000000002:1')::uuid), null::bigint, '4: quien no lee el libro recibe nulo (security invoker)');
select pruebas.como('elena@ejemplo.test');
select pruebas.igual(public.fin_prevision_apartado(md5('sobre_prevision:a1680000-0000-4000-8000-000000000002:1')::uuid), null::bigint, '4: ni otro hogar');
select pruebas.como_anon();
select pruebas.falla($$select public.fin_prevision_apartado(gen_random_uuid())$$, '4: anon no ejecuta', '42501');
select pruebas.como_postgres();
select pruebas.ok(not exists (select 1 from information_schema.columns where table_name = 'fin_sobres_prevision' and column_name ~ 'apartado$|saldo'), '4: no hay columna de saldo apartado (se calcula)');
-- Semanas: una cerrada con aportaciones del predial y otra abierta
insert into public.fin_semanas (id, hogar_id, libro_id, semana_inicio, estado) values
  ('e6800000-0000-4000-8000-000000000001', 'b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', '2026-11-02', 'borrador'),
  ('e6800000-0000-4000-8000-000000000002', 'b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', '2026-11-09', 'borrador'),
  ('e6800000-0000-4000-8000-000000000003', 'b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', '2026-12-14', 'borrador');
insert into public.fin_partidas_semana (hogar_id, semana_id, origen, origen_id, tipo, asignado) values
  ('b0000000-0000-4000-8000-000000000001', 'e6800000-0000-4000-8000-000000000001', 'prevision', md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, 'reserva', 3000),
  ('b0000000-0000-4000-8000-000000000001', 'e6800000-0000-4000-8000-000000000002', 'prevision', md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, 'reserva', 3000),
  ('b0000000-0000-4000-8000-000000000001', 'e6800000-0000-4000-8000-000000000003', 'prevision', md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, 'reserva', 9999),
  ('b0000000-0000-4000-8000-000000000001', 'e6800000-0000-4000-8000-000000000001', 'prevision', md5('sobre_prevision:a1680000-0000-4000-8000-000000000003:1')::uuid, 'reserva', 9700);
create function pg_temp.cerrar(p_sem uuid) returns void language plpgsql as $$
begin
  insert into public.fin_cierres (hogar_id, semana_id, version, ingreso_real, gasto_real, activos, pasivos, patrimonio, cerrado_por)
  values ('b0000000-0000-4000-8000-000000000001', p_sem, 1, 0, 0, 0, 0, 0, pruebas.id_persona('ana@ejemplo.test'));
  update public.fin_semanas set estado = 'por_cerrar' where id = p_sem;
  update public.fin_semanas set estado = 'cerrada' where id = p_sem;
end $$;
select pg_temp.cerrar('e6800000-0000-4000-8000-000000000001');
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(public.fin_prevision_apartado(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid), 3000::bigint,
  '4: suma solo las semanas CERRADAS (3,000), no la abierta ni el borrador de otra');
select pruebas.como_postgres();
select pg_temp.cerrar('e6800000-0000-4000-8000-000000000002');
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(public.fin_prevision_apartado(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid), 6000::bigint, '4: al cerrar la segunda, 6,000');
select pruebas.igual(public.fin_prevision_apartado(md5('sobre_prevision:a1680000-0000-4000-8000-000000000003:1')::uuid), 9700::bigint, '4: y el de otro sobre cuenta lo suyo (9,700)');

-- ---------------------------------------------------------------- 5: vincular el pago
select pruebas.como('ana@ejemplo.test');
select pg_temp.mov('d1680000-0000-4000-8000-000000000001', 158000, 'c1000000-0000-4000-8000-000000000019', '2027-03-26');
select pg_temp.mov('d1680000-0000-4000-8000-000000000002', 5000, 'c1000000-0000-4000-8000-000000000002', '2027-03-26');
select pg_temp.mov('d1680000-0000-4000-8000-000000000003', 5000, 'c1000000-0000-4000-8000-000000000019', '2027-03-26', 'c3000000-0000-4000-8000-000000000002', 'c2000000-0000-4000-8000-000000000010');
select pg_temp.mov('d1680000-0000-4000-8000-000000000004', 5000, 'c1000000-0000-4000-8000-000000000018', '2027-03-26');
select pg_temp.mov('d1680000-0000-4000-8000-000000000005', 5000, 'c1000000-0000-4000-8000-000000000019', '2027-03-26');
select pruebas.falla($$select public.fin_prevision_vincular_pago(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, 'd1680000-0000-4000-8000-000000000002')$$,
  '5: un gasto de otra categoría no paga el predial', '22023');
select pruebas.falla($$select public.fin_prevision_vincular_pago(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, 'd1680000-0000-4000-8000-000000000003')$$,
  '5: ni un gasto de OTRO libro (el banco personal de Ana)', '22023');
select pruebas.falla($$select public.fin_prevision_vincular_pago(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, 'd1680000-0000-4000-8000-000000000004')$$,
  '5: ni uno de la categoría padre (solo la misma o sus hijas)', '22023');
select pruebas.falla($$select public.fin_prevision_vincular_pago(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, gen_random_uuid())$$,
  '5: ni un movimiento que no existe (mismo mensaje)', '22023');
select pruebas.falla($$select public.fin_prevision_vincular_pago(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, 'd1000000-0000-4000-8000-000000000001')$$,
  '5: ni una apertura de otro libro', '22023');
select pruebas.falla($$select public.fin_prevision_vincular_pago(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, null)$$, '5: sin movimiento', '22023');
select pruebas.falla($$select public.fin_prevision_vincular_pago(gen_random_uuid(), 'd1680000-0000-4000-8000-000000000001')$$, '5: un sobre que no existe', '42501');
-- El mensaje no revela cifras ni nombres
do $$
declare m text;
begin
  begin
    perform public.fin_prevision_vincular_pago(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, 'd1680000-0000-4000-8000-000000000002');
  exception when others then m := sqlerrm;
  end;
  perform pruebas.ok(m is not null and m !~ '[0-9]' and m !~* 'predial|s[uú]per', '5: el mensaje de rechazo no trae cifras ni nombres');
end $$;
-- Anulado: no paga
select pruebas.ok(pruebas.registrar('anulacion', 'c2000000-0000-4000-8000-000000000010', 'c5000000-0000-4000-8000-000000000001', 5000,
    '2027-03-26', 'Equivocado (ejemplo)', 'd1680000-0000-4000-8000-000000000005') is not null, '5: se anula un gasto');
select pruebas.falla($$select public.fin_prevision_vincular_pago(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, 'd1680000-0000-4000-8000-000000000005')$$,
  '5: un gasto anulado no paga', '22023');
-- Permisos
select pruebas.como('carla@ejemplo.test');
select pruebas.falla($$select public.fin_prevision_vincular_pago(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, 'd1680000-0000-4000-8000-000000000001')$$, '5: la familiar no vincula', '42501');
select pruebas.como('diana@ejemplo.test');
select pruebas.falla($$select public.fin_prevision_vincular_pago(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, 'd1680000-0000-4000-8000-000000000001')$$, '5: la cuidadora no vincula', '42501');
select pruebas.como('casa@ejemplo.test');
select pruebas.falla($$select public.fin_prevision_vincular_pago(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, 'd1680000-0000-4000-8000-000000000001')$$, '5: la tablet pública no vincula', '42501');
select pruebas.como('elena@ejemplo.test');
select pruebas.falla($$select public.fin_prevision_vincular_pago(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, 'd1680000-0000-4000-8000-000000000001')$$, '5: otro hogar no vincula', '42501');
select pruebas.como('marta@ejemplo.test');
select pruebas.falla($$select public.fin_prevision_vincular_pago(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, 'd1680000-0000-4000-8000-000000000001')$$, '5: la maestra no vincula', '42501');
select pruebas.como_anon();
select pruebas.falla($$select public.fin_prevision_vincular_pago(gen_random_uuid(), gen_random_uuid())$$, '5: anon no', '42501');
-- El pago bueno: predial 2027 pagado con 158,000; apartado 6,000 de semanas cerradas; sobrante 0 (no alcanza)
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(public.fin_prevision_vincular_pago(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, 'd1680000-0000-4000-8000-000000000001'),
  md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:2')::uuid, '5: Alex (quien escribe en el libro) liquida el sobre y recibe el id del ciclo 2');
select pruebas.ok((select s.estado = 'pagado' and s.pago_movimiento_id = 'd1680000-0000-4000-8000-000000000001' and s.pagado_el = '2027-03-26'
    from public.fin_sobres_prevision s where s.id = md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid), '5: pagado, con el movimiento y la fecha del movimiento');
select pruebas.ok((select s.ciclo = 2 and s.estado = 'apartando' and s.vencimiento = '2028-03-27' and s.objetivo_centavos = 161000
    and s.apartado_inicial_centavos = 0 and s.cuenta_destino_id = 'c5000000-0000-4000-8000-000000000001'
    from public.fin_sobres_prevision s where s.id = md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:2')::uuid),
  '5: el ciclo 2 vence un año después del ancla, con el monto estimado actual, sin sobrante y con la misma cuenta destino');
select pruebas.igual(public.fin_prevision_vincular_pago(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, 'd1680000-0000-4000-8000-000000000001'),
  md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:2')::uuid, '5: reenviar la misma pareja devuelve el mismo ciclo siguiente (idempotente)');
select pruebas.igual(pruebas.cuenta($$select * from public.fin_sobres_prevision where gasto_id = 'a1680000-0000-4000-8000-000000000001'$$), 2, '5: sin duplicar el siguiente');
select pruebas.falla($$select public.fin_prevision_vincular_pago(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, 'd1680000-0000-4000-8000-000000000003')$$,
  '5: un sobre ya pagado no se paga con otro movimiento', '55000');
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$select public.fin_prevision_ajustar(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, 100)$$, '5: un sobre pagado ya no se ajusta', '55000');
-- Sobrante: el pago único tenía 150,000 apartados y se paga 120,000 -> no hay ciclo siguiente (sin ciclo), devuelve nulo
select pg_temp.mov('d1680000-0000-4000-8000-000000000006', 120000, 'c1000000-0000-4000-8000-000000000004', '2027-06-09');
select pruebas.igual(public.fin_prevision_vincular_pago(md5('sobre_prevision:a1680000-0000-4000-8000-000000000002:1')::uuid, 'd1680000-0000-4000-8000-000000000006'),
  null::uuid, '5: un pago único no abre ciclo siguiente');
-- Sobrante a siguiente ciclo: despensa grande (3 meses, 90,000) con 9,700 aportados en semana cerrada, paga 9,000 con un movimiento NIETO de la categoría
select pg_temp.mov('d1680000-0000-4000-8000-000000000007', 9000, 'c1000000-0000-4000-8000-000000000003', '2027-04-02');
select pruebas.igual(public.fin_prevision_vincular_pago(md5('sobre_prevision:a1680000-0000-4000-8000-000000000003:1')::uuid, 'd1680000-0000-4000-8000-000000000007'),
  md5('sobre_prevision:a1680000-0000-4000-8000-000000000003:2')::uuid, '5: un movimiento de una categoría NIETA (2 niveles) sí paga');
select pruebas.igual((select apartado_inicial_centavos from public.fin_sobres_prevision where id = md5('sobre_prevision:a1680000-0000-4000-8000-000000000003:2')::uuid), 700::bigint,
  '5: el sobrante (9,700 apartados − 9,000 pagados = 700) pasa al ciclo siguiente');
select pruebas.ok((select vencimiento = '2027-07-01' from public.fin_sobres_prevision where id = md5('sobre_prevision:a1680000-0000-4000-8000-000000000003:2')::uuid), '5: el ciclo de 3 meses vence 3 meses después del ancla');
select pruebas.igual(public.fin_prevision_apartado(md5('sobre_prevision:a1680000-0000-4000-8000-000000000003:2')::uuid), 700::bigint,
  '5: y el apartado del ciclo nuevo arranca con ese sobrante (se calcula, no se guarda)');

-- ---------------------------------------------------------------- 6: deshacer el pago
select pruebas.falla($$select public.fin_prevision_deshacer_pago(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid)$$,
  '6: con el gasto vigente no se deshace el pago', '55000');
select pruebas.ok(pruebas.registrar('anulacion', 'c2000000-0000-4000-8000-000000000010', 'c5000000-0000-4000-8000-000000000001', 158000,
    '2027-03-26', 'Se pagó dos veces (ejemplo)', 'd1680000-0000-4000-8000-000000000001') is not null, '6: se anula el gasto del predial');
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.fin_sobres_prevision where estado = 'pagado' and gasto_id = 'a1680000-0000-4000-8000-000000000001'$$), 1, '6: el sobre sigue pagado hasta que se deshaga');
select public.fin_prevision_deshacer_pago(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid);
select pruebas.ok((select estado = 'apartando' and pago_movimiento_id is null and pagado_el is null from public.fin_sobres_prevision
    where id = md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid), '6: el sobre vuelve a apartando, sin movimiento ni fecha de pago');
select pruebas.ok((select estado = 'cancelado' from public.fin_sobres_prevision where id = md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:2')::uuid),
  '6: el ciclo 2, sin historia, se cancela');
select public.fin_prevision_deshacer_pago(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid);
select pruebas.ok((select estado = 'apartando' from public.fin_sobres_prevision where id = md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid), '6: repetirlo no cambia nada (idempotente)');
select pruebas.falla($$select public.fin_prevision_deshacer_pago(gen_random_uuid())$$, '6: un sobre que no existe', '42501');
-- Se vuelve a pagar con otro movimiento: reabre el ciclo 2 cancelado (mismo id)
select pg_temp.mov('d1680000-0000-4000-8000-000000000008', 158000, 'c1000000-0000-4000-8000-000000000019', '2027-03-27');
select pruebas.igual(public.fin_prevision_vincular_pago(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid, 'd1680000-0000-4000-8000-000000000008'),
  md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:2')::uuid, '6: al pagar de nuevo se reabre el ciclo 2 cancelado (el mismo id)');
select pruebas.igual(pruebas.cuenta($$select * from public.fin_sobres_prevision where gasto_id = 'a1680000-0000-4000-8000-000000000001'$$), 2, '6: sin tercer sobre');
select pruebas.ok((select estado = 'apartando' from public.fin_sobres_prevision where id = md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:2')::uuid), '6: el ciclo 2 está abierto otra vez');
-- Un movimiento anulado y ya usado por otro sobre: el anulado d...01 sigue ligado a nadie; d...03 etc. 23505
select pruebas.falla($$select public.fin_prevision_vincular_pago(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:2')::uuid, 'd1680000-0000-4000-8000-000000000008')$$,
  '6: el mismo movimiento no paga el siguiente ciclo (ya pagó otro sobre)', '23505');
-- Permisos de deshacer
select pruebas.como('carla@ejemplo.test');
select pruebas.falla($$select public.fin_prevision_deshacer_pago(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid)$$, '6: la familiar no deshace', '42501');
select pruebas.como('casa@ejemplo.test');
select pruebas.falla($$select public.fin_prevision_deshacer_pago(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid)$$, '6: la tablet pública no deshace', '42501');
select pruebas.como('diana@ejemplo.test');
select pruebas.falla($$select public.fin_prevision_deshacer_pago(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid)$$, '6: la cuidadora no deshace', '42501');
select pruebas.como('elena@ejemplo.test');
select pruebas.falla($$select public.fin_prevision_deshacer_pago(md5('sobre_prevision:a1680000-0000-4000-8000-000000000001:1')::uuid)$$, '6: otro hogar no deshace', '42501');
select pruebas.como_anon();
select pruebas.falla($$select public.fin_prevision_deshacer_pago(gen_random_uuid())$$, '6: anon no', '42501');
-- Si el ciclo siguiente ya tiene historia (aportaciones en semana cerrada), no se deshace
select pruebas.como_postgres();
insert into public.fin_semanas (id, hogar_id, libro_id, semana_inicio, estado)
values ('e6800000-0000-4000-8000-000000000004', 'b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', '2027-03-29', 'borrador');
insert into public.fin_partidas_semana (hogar_id, semana_id, origen, origen_id, tipo, asignado)
values ('b0000000-0000-4000-8000-000000000001', 'e6800000-0000-4000-8000-000000000004', 'prevision', md5('sobre_prevision:a1680000-0000-4000-8000-000000000003:2')::uuid, 'reserva', 50);
select pg_temp.cerrar('e6800000-0000-4000-8000-000000000004');
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(pruebas.registrar('anulacion', 'c2000000-0000-4000-8000-000000000010', 'c5000000-0000-4000-8000-000000000001', 9000,
    '2027-04-02', 'Se pagó de más (ejemplo)', 'd1680000-0000-4000-8000-000000000007') is not null, '6: se anula el pago de la despensa');
select pruebas.falla($$select public.fin_prevision_deshacer_pago(md5('sobre_prevision:a1680000-0000-4000-8000-000000000003:1')::uuid)$$,
  '6: el ciclo siguiente ya tiene historia (aportaciones en semana cerrada): no se deshace', '55000');

-- ---------------------------------------------------------------- 7: dar de baja
select pruebas.como('alex@ejemplo.test');
select public.fin_prevision_dar_de_baja('a1680000-0000-4000-8000-000000000006');
select pruebas.ok((select not g.activo and s.estado = 'cancelado' from public.fin_gastos_previsibles g join public.fin_sobres_prevision s on s.gasto_id = g.id
    where g.id = 'a1680000-0000-4000-8000-000000000006'), '7: el gasto queda inactivo y su sobre cancelado');
select public.fin_prevision_dar_de_baja('a1680000-0000-4000-8000-000000000006');
select pruebas.ok(true, '7: repetirlo no falla (idempotente)');
select pruebas.ok(public.fin_prevision_crear('a1680000-0000-4000-8000-000000000007', 'f1000000-0000-4000-8000-000000000001', 'Tenencia (ejemplo)',
    'c2000000-0000-4000-8000-000000000004', 70000, '2027-08-05', null, 12::smallint) is not null,
  '7: tras la baja el nombre queda libre para uno nuevo');
select pruebas.falla($$select public.fin_prevision_dar_de_baja('a1680000-0000-4000-8000-000000000004')$$, '7: Alex no da de baja el gasto del libro personal de Ana', '42501');
select pruebas.falla($$select public.fin_prevision_dar_de_baja(gen_random_uuid())$$, '7: un gasto que no existe', '42501');
select pruebas.falla($$select public.fin_prevision_ajustar(md5('sobre_prevision:a1680000-0000-4000-8000-000000000006:1')::uuid, 100)$$, '7: un sobre cancelado no se ajusta', '55000');
select pruebas.como('carla@ejemplo.test');
select pruebas.falla($$select public.fin_prevision_dar_de_baja('a1680000-0000-4000-8000-000000000001')$$, '7: la familiar no da de baja', '42501');
select pruebas.como('casa@ejemplo.test');
select pruebas.falla($$select public.fin_prevision_dar_de_baja('a1680000-0000-4000-8000-000000000001')$$, '7: la tablet pública no', '42501');
select pruebas.como('diana@ejemplo.test');
select pruebas.falla($$select public.fin_prevision_dar_de_baja('a1680000-0000-4000-8000-000000000001')$$, '7: la cuidadora no', '42501');
select pruebas.como_anon();
select pruebas.falla($$select public.fin_prevision_dar_de_baja('a1680000-0000-4000-8000-000000000001')$$, '7: anon no', '42501');
-- Un gasto de baja: su pago no se deshace ni se paga su sobre cancelado
select pruebas.como('ana@ejemplo.test');
select pg_temp.mov('d1680000-0000-4000-8000-000000000009', 70000, 'c1000000-0000-4000-8000-000000000018', '2027-08-05');
select pruebas.falla($$select public.fin_prevision_vincular_pago(md5('sobre_prevision:a1680000-0000-4000-8000-000000000006:1')::uuid, 'd1680000-0000-4000-8000-000000000009')$$,
  '7: el sobre cancelado de un gasto de baja no se paga', '55000');

-- ---------------------------------------------------------------- 8: seguridad de las funciones
select pruebas.como_postgres();
select pruebas.igual((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname like 'fin\_prevision\_%'
    and p.proname in ('fin_prevision_crear', 'fin_prevision_ajustar', 'fin_prevision_vincular_pago', 'fin_prevision_deshacer_pago', 'fin_prevision_dar_de_baja', 'fin_prevision_apartado')
    and p.proconfig is not null and 'search_path=""' = any (p.proconfig)), 6, '8: las seis RPC fijan el search_path vacío');
select pruebas.igual((select count(*)::int from pg_proc p where p.proname in ('fin_prevision_crear', 'fin_prevision_ajustar', 'fin_prevision_vincular_pago',
    'fin_prevision_deshacer_pago', 'fin_prevision_dar_de_baja', 'fin_prevision_apartado')
    and (has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('service_role', p.oid, 'execute')
         or has_function_privilege('public', p.oid, 'execute'))), 0, '8: ni anon, ni service_role, ni public las ejecutan');
select pruebas.igual((select count(*)::int from pg_proc p where p.proname in ('fin_prevision_crear', 'fin_prevision_ajustar', 'fin_prevision_vincular_pago',
    'fin_prevision_deshacer_pago', 'fin_prevision_dar_de_baja', 'fin_prevision_apartado') and has_function_privilege('authenticated', p.oid, 'execute')), 6,
  '8: authenticated sí');
-- Un esquema tramposo adelante en el search_path no secuestra nada
create schema trampa;
grant usage on schema trampa to authenticated;
create table trampa.fin_movimientos (like public.fin_movimientos);
create table trampa.fin_sobres_prevision (like public.fin_sobres_prevision);
select pruebas.como('ana@ejemplo.test');
select set_config('search_path', 'trampa, public', true);
select pruebas.ok(public.fin_prevision_apartado(md5('sobre_prevision:a1680000-0000-4000-8000-000000000003:2')::uuid) = 750,
  '8: con un search_path alterado la función sigue leyendo las tablas de public (9,700-9,000 = 700 de sobrante + 50 de la semana cerrada)');
select set_config('search_path', '"$user", public', true);
-- Sin deshacer de ajenos: el gasto del libro personal de Ana sigue intacto para Alex
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.fin_gastos_previsibles where id = 'a1680000-0000-4000-8000-000000000004'$$), 0, '8: Alex no ve el gasto personal de Ana');
rollback;
