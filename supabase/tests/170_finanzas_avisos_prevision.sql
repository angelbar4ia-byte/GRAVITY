-- Finanzas · sección «Presupuesto», etapa 2: los avisos de pagos grandes (migración 20261185).
--   sobre_vence       lo GENERA el servidor (avisos_generar_prevision): 28 y 7 días antes del vencimiento AJUSTADO a día hábil, a TODOS los que
--                     escriben en el libro (decisión del dueño, 12/dic/2026), a la hora de vencimientos de cada quien; sin cifras ni nombres.
--   sobre_no_alcanza  lo EMITE la app con fin_emitir_aviso (el cálculo es del dominio).
-- Papá desconectado: su libro no avisa a nadie. Todo inventado (Hogar Ejemplo). Fecha del reloj de la prueba: 1/feb/2027 12:00 (CDMX).
begin;

-- Un mundo de cinco libros: el compartido (Ana y Alex escriben) y Papá (representado).
select pruebas.como('ana@ejemplo.test');
select public.fin_prevision_crear('a1700000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001', 'Predial (ejemplo)',
  'c2000000-0000-4000-8000-000000000010', 156000, '2027-03-12', 'c1000000-0000-4000-8000-000000000019', 12::smallint);        -- viernes
select public.fin_prevision_crear('a1700000-0000-4000-8000-000000000002', 'f1000000-0000-4000-8000-000000000001', 'Seguro (ejemplo)',
  'c2000000-0000-4000-8000-000000000005', 624000, '2027-03-13', null, 12::smallint);                                              -- sábado
select public.fin_prevision_crear('a1700000-0000-4000-8000-000000000003', 'f1000000-0000-4000-8000-000000000001', 'Tenencia (ejemplo)',
  'c2000000-0000-4000-8000-000000000004', 80000, '2027-03-13', null, 12::smallint, 'dia_habil_anterior');                       -- sábado, regla anterior
select public.fin_prevision_crear('a1700000-0000-4000-8000-000000000004', 'f1000000-0000-4000-8000-000000000001', 'Lejano (ejemplo)',
  'c2000000-0000-4000-8000-000000000004', 80000, '2027-12-20', null, 12::smallint);                                               -- fuera de la ventana de 45 días
select public.fin_prevision_crear('a1700000-0000-4000-8000-000000000005', 'f1000000-0000-4000-8000-000000000002', 'Dentista de Papá (ejemplo)',
  'c2000000-0000-4000-8000-000000000005', 90000, '2027-03-12', null, 12::smallint);                                               -- libro de Papá
select pruebas.como_postgres();
create function pg_temp.vence(p_libro uuid default null) returns integer language sql as $$
  select count(*)::int from public.avisos a where a.tipo = 'sobre_vence' and a.estado in ('pendiente', 'agrupada', 'pospuesta')
     and (p_libro is null or a.libro_id = p_libro) $$;
select pruebas.igual(pg_temp.vence(), 0, '0: (control) aún no hay avisos de pagos grandes');

-- ---------------------------------------------------------------- 1: catálogo, severidad, textos
select pruebas.ok(public.avisos_severidad('sobre_vence') = 'importante' and public.avisos_severidad('sobre_no_alcanza') = 'importante',
  '1: los dos avisos son importantes (nunca críticos)');
select pruebas.ok(public.avisos_tipo_emitible('sobre_no_alcanza') and not public.avisos_tipo_emitible('sobre_vence'),
  '1: la app emite sobre_no_alcanza; sobre_vence lo genera solo el servidor');
select pruebas.ok(public.fin_prevision_aviso_titulo('sobre_vence') = 'Se acerca un pago grande'
  and public.fin_prevision_aviso_titulo('sobre_no_alcanza') = 'Revisa tus pagos grandes'
  and public.fin_prevision_aviso_titulo('otro') is null, '1: títulos fijos; un tipo desconocido no tiene');
select pruebas.ok(public.fin_prevision_aviso_titulo('sobre_vence') !~ '[0-9$]' and public.fin_prevision_aviso_frase('sobre_vence') !~ '[0-9$]'
  and public.fin_prevision_aviso_titulo('sobre_no_alcanza') !~ '[0-9$]' and public.fin_prevision_aviso_frase('sobre_no_alcanza') !~ '[0-9$]'
  and char_length(public.fin_prevision_aviso_titulo('sobre_vence')) <= 40 and char_length(public.fin_prevision_aviso_titulo('sobre_no_alcanza')) <= 40,
  '1: ni títulos ni frases llevan cifras ni «$»; el título cabe en 40 caracteres');
select pruebas.falla($$insert into public.avisos (id, hogar_id, persona_id, modulo, tipo, severidad, clave, programado_para, enviar_en)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', pruebas.id_persona('ana@ejemplo.test'), 'finanzas', 'sobre_inventado', 'importante', 'x', now(), now())$$,
  '1: el catálogo sigue cerrado', '23514');
select pruebas.igual((select count(*)::int from unnest(array['public.avisos_generar_prevision(timestamptz)', 'public.fin_prevision_aviso_titulo(text)',
    'public.fin_prevision_aviso_frase(text)', 'public.fin_prevision_vencimiento_ajustado(uuid, date, text)']) f
    where has_function_privilege('authenticated', f, 'execute') or has_function_privilege('anon', f, 'execute') or has_function_privilege('service_role', f, 'execute')), 0,
  '1: el generador, los textos y el ajuste de fecha son internos');

-- ---------------------------------------------------------------- 2: la fecha ajustada
select pruebas.ok(public.fin_prevision_vencimiento_ajustado('b0000000-0000-4000-8000-000000000001', '2027-03-13', 'siguiente_dia_habil') = '2027-03-15', '2: sábado con «siguiente día hábil» pasa al lunes');
select pruebas.ok(public.fin_prevision_vencimiento_ajustado('b0000000-0000-4000-8000-000000000001', '2027-03-13', 'dia_habil_anterior') = '2027-03-12', '2: con «día hábil anterior» pasa al viernes');
select pruebas.ok(public.fin_prevision_vencimiento_ajustado('b0000000-0000-4000-8000-000000000001', '2027-03-13', 'sin_cambio') = '2027-03-13', '2: «sin cambio» no mueve la fecha');
select pruebas.ok(public.fin_prevision_vencimiento_ajustado('b0000000-0000-4000-8000-000000000001', '2027-03-14', 'siguiente_dia_habil') = '2027-03-15', '2: domingo pasa al lunes');
select pruebas.ok(public.fin_prevision_vencimiento_ajustado('b0000000-0000-4000-8000-000000000001', '2027-03-12', 'siguiente_dia_habil') = '2027-03-12', '2: un día hábil no se mueve');
select pruebas.ok(public.fin_prevision_vencimiento_ajustado('b0000000-0000-4000-8000-000000000001', null, 'siguiente_dia_habil') is null, '2: sin fecha, nulo');

-- ---------------------------------------------------------------- 3: el generador (Papá desconectado: sin fila de la bandera)
select pruebas.ok(public.avisos_generar_prevision('2027-02-01 18:00:00+00') > 0, '3: el generador crea avisos');
select pruebas.igual(pg_temp.vence('f1000000-0000-4000-8000-000000000001'), 12, '3: tres sobres × dos fechas (28 y 7 días) × dos personas que escriben (Ana y Alex) = 12');
select pruebas.igual(pg_temp.vence('f1000000-0000-4000-8000-000000000002'), 0, '3: Papá desconectado: su libro no avisa a nadie');
select pruebas.igual((select count(distinct a.persona_id)::int from public.avisos a where a.tipo = 'sobre_vence'), 2, '3: solo Ana y Alex (quienes escriben en el compartido)');
select pruebas.ok(not exists (select 1 from public.avisos a where a.tipo = 'sobre_vence'
    and a.persona_id not in (pruebas.id_persona('ana@ejemplo.test'), pruebas.id_persona('alex@ejemplo.test'))),
  '3: ni la familiar, ni la cuidadora, ni la casa, ni la maestra, ni otro hogar reciben nada');
select pruebas.ok(not exists (select 1 from public.avisos a where a.tipo = 'sobre_vence' and (a.severidad <> 'importante' or a.modulo <> 'finanzas' or a.objeto_tipo <> 'libro')),
  '3: importantes, de Finanzas, con el libro por objeto');
select pruebas.ok(not exists (select 1 from public.avisos a where a.tipo = 'sobre_vence' and a.clave !~ '^sobre_vence:[0-9a-f-]{36}-[0-9a-f-]{36}:2027-0[23]-[0-9]{2}$'),
  '3: la clave lleva solo ids y la fecha del aviso');
-- Fechas: viernes 12/mar -> 12/feb (28) y 5/mar (7); sábado 13/mar siguiente hábil -> lunes 15: 15/feb y 8/mar; anterior -> 12/feb y 5/mar
select pruebas.igual((select count(*)::int from public.avisos a where a.tipo = 'sobre_vence' and a.persona_id = pruebas.id_persona('ana@ejemplo.test')
    and a.clave like '%-' || md5('sobre_prevision:a1700000-0000-4000-8000-000000000002:1')::uuid::text || ':2027-02-15'), 1, '3: sábado con «siguiente día hábil»: aviso el 15/feb (28 días antes del lunes 15/mar)');
select pruebas.igual((select count(*)::int from public.avisos a where a.tipo = 'sobre_vence' and a.persona_id = pruebas.id_persona('ana@ejemplo.test')
    and a.clave like '%-' || md5('sobre_prevision:a1700000-0000-4000-8000-000000000002:1')::uuid::text || ':2027-03-08'), 1, '3: y el 8/mar (7 días antes)');
select pruebas.igual((select count(*)::int from public.avisos a where a.tipo = 'sobre_vence' and a.persona_id = pruebas.id_persona('ana@ejemplo.test')
    and a.clave like '%-' || md5('sobre_prevision:a1700000-0000-4000-8000-000000000003:1')::uuid::text || ':2027-02-12'), 1, '3: con «día hábil anterior»: 12/feb');
select pruebas.igual((select count(*)::int from public.avisos a where a.tipo = 'sobre_vence' and a.persona_id = pruebas.id_persona('ana@ejemplo.test')
    and a.clave like '%-' || md5('sobre_prevision:a1700000-0000-4000-8000-000000000001:1')::uuid::text || ':2027-03-05'), 1, '3: viernes 12/mar: aviso el 5/mar');
select pruebas.ok((select a.programado_para = '2027-02-12 09:00:00-06'::timestamptz from public.avisos a where a.tipo = 'sobre_vence' and a.persona_id = pruebas.id_persona('ana@ejemplo.test')
    and a.clave like '%-' || md5('sobre_prevision:a1700000-0000-4000-8000-000000000001:1')::uuid::text || ':2027-02-12'),
  '3: sale a las 9:00 de su zona (la hora de vencimientos de cada quien)');
select pruebas.igual(pg_temp.vence('f1000000-0000-4000-8000-000000000001') - (select count(*)::int from public.avisos a where a.tipo = 'sobre_vence' and a.clave like '%' || md5('sobre_prevision:a1700000-0000-4000-8000-000000000004:1')::uuid::text || '%'), 12,
  '3: el sobre de diciembre (fuera de la ventana de 45 días) no genera nada');
-- Idempotente
select pruebas.igual(public.avisos_generar_prevision('2027-02-01 18:00:00+00'), 0, '3: correrlo otra vez no crea nada');
select pruebas.igual(pg_temp.vence('f1000000-0000-4000-8000-000000000001'), 12, '3: ni duplica');
-- Lo atrasado no se recupera
select pruebas.igual(public.avisos_generar_prevision('2027-02-20 18:00:00+00'), 0, '3: el 20/feb los de 28 días ya pasaron: no se crean otra vez');
-- Hora de vencimientos de cada quien y silencio
select pruebas.como('alex@ejemplo.test');
select public.avisos_actualizar_preferencias(p_hora_vencimientos => '07:30');
select public.avisos_actualizar_preferencias(p_tipos_silenciados => array['sobre_vence']);
select public.avisos_actualizar_preferencias(p_tipos_silenciados => array['sobre_no_alcanza']);
select pruebas.falla($$select public.avisos_actualizar_preferencias(p_tipos_silenciados => array['sobre_inventado'])$$, '3: un tipo fuera del catálogo no se puede silenciar', '22023');
select pruebas.como_postgres();
-- Sobre cambiado de fecha: se cancelan los pendientes viejos y se crean los nuevos
select pruebas.como('ana@ejemplo.test');
select public.fin_prevision_ajustar(md5('sobre_prevision:a1700000-0000-4000-8000-000000000001:1')::uuid, null, '2027-03-17');
select pruebas.como_postgres();
select pruebas.ok(public.avisos_generar_prevision('2027-02-01 18:00:00+00') > 0, '4: con el vencimiento movido al 17/mar se generan los avisos nuevos');
select pruebas.igual((select count(*)::int from public.avisos a where a.tipo = 'sobre_vence' and a.estado = 'cancelada'
    and a.clave like '%-' || md5('sobre_prevision:a1700000-0000-4000-8000-000000000001:1')::uuid::text || ':2027-02-12'), 2, '4: los dos avisos viejos (12/feb) quedaron cancelados');
select pruebas.igual((select count(*)::int from public.avisos a where a.tipo = 'sobre_vence' and a.estado <> 'cancelada'
    and a.clave like '%-' || md5('sobre_prevision:a1700000-0000-4000-8000-000000000001:1')::uuid::text || ':2027-02-17'), 2, '4: nuevos el 17/feb');
-- Sobre pagado: se cancelan los pendientes
select pruebas.como('ana@ejemplo.test');
insert into public.fin_movimientos (id, hogar_id, tipo, fecha, registrado_en, cuenta_origen_id, cuenta_destino_id, monto_centavos, categoria_id)
values ('d1700000-0000-4000-8000-000000000001', 'b0000000-0000-4000-8000-000000000001', 'gasto', '2027-02-05', '2027-02-05 12:00:00-06',
        'c5000000-0000-4000-8000-000000000001', 'c2000000-0000-4000-8000-000000000010', 156000, 'c1000000-0000-4000-8000-000000000019');
select public.fin_prevision_vincular_pago(md5('sobre_prevision:a1700000-0000-4000-8000-000000000001:1')::uuid, 'd1700000-0000-4000-8000-000000000001');
select pruebas.como_postgres();
select public.avisos_generar_prevision('2027-02-06 18:00:00+00');
select pruebas.igual((select count(*)::int from public.avisos a where a.tipo = 'sobre_vence' and a.estado in ('pendiente', 'agrupada', 'pospuesta')
    and a.clave like '%-' || md5('sobre_prevision:a1700000-0000-4000-8000-000000000001:1')::uuid::text || ':%'), 0, '4: al pagarse el sobre ya no quedan avisos pendientes de ese ciclo');
-- Gasto dado de baja
select pruebas.como('ana@ejemplo.test');
select public.fin_prevision_dar_de_baja('a1700000-0000-4000-8000-000000000002');
select pruebas.como_postgres();
select public.avisos_generar_prevision('2027-02-06 18:00:00+00');
select pruebas.igual((select count(*)::int from public.avisos a where a.tipo = 'sobre_vence' and a.estado in ('pendiente', 'agrupada', 'pospuesta')
    and a.clave like '%-' || md5('sobre_prevision:a1700000-0000-4000-8000-000000000002:1')::uuid::text || ':%'), 0, '4: dar de baja el gasto cancela sus avisos');
-- Lo vencido no avisa más
select pruebas.igual(public.avisos_generar_prevision('2027-03-20 18:00:00+00'), 0, '4: pasado el vencimiento, el generador no crea nada');

-- ---------------------------------------------------------------- 5: Papá conectado y desconectado
select pruebas.conectar_papa(true);
select pruebas.ok(public.avisos_generar_prevision('2027-02-01 18:00:00+00') > 0, '5: con Papá conectado su libro sí avisa a quien escribe en él');
select pruebas.ok(pg_temp.vence('f1000000-0000-4000-8000-000000000002') > 0 and exists (select 1 from public.avisos a where a.libro_id = 'f1000000-0000-4000-8000-000000000002'
    and a.tipo = 'sobre_vence' and a.persona_id = pruebas.id_persona('ana@ejemplo.test')), '5: y Ana, albacea, lo recibe');
select pruebas.conectar_papa(false);
select pruebas.igual(pg_temp.vence('f1000000-0000-4000-8000-000000000002'), 0, '5: al desconectar a Papá se cancelan sus avisos pendientes');
select pruebas.igual(public.avisos_generar_prevision('2027-02-01 18:00:00+00'), 0, '5: y el generador no inserta nada nuevo de su libro');

-- ---------------------------------------------------------------- 6: sobre_no_alcanza (lo emite la app)
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(public.fin_emitir_aviso('f1000000-0000-4000-8000-000000000001', 'sobre_no_alcanza', 'libro', 'f1000000-0000-4000-8000-000000000001',
  'sobre_no_alcanza:f1000000-0000-4000-8000-000000000001-sobre:2027-02-01'), 2, '6: se emite a TODOS los que escriben en el libro (Ana y Alex)');
select pruebas.igual(public.fin_emitir_aviso('f1000000-0000-4000-8000-000000000001', 'sobre_no_alcanza', 'libro', 'f1000000-0000-4000-8000-000000000001',
  'sobre_no_alcanza:f1000000-0000-4000-8000-000000000001-sobre:2027-02-01'), 0, '6: repetirlo (misma clave) no avisa dos veces');
select pruebas.falla($$select public.fin_emitir_aviso('f1000000-0000-4000-8000-000000000001', 'sobre_vence', 'libro', 'f1000000-0000-4000-8000-000000000001', 'sobre_vence:x')$$,
  '6: la app no emite sobre_vence (lo genera el servidor)', '22023');
select pruebas.falla($$select public.fin_emitir_aviso('f1000000-0000-4000-8000-000000000001', 'sobre_no_alcanza', 'libro', 'f1000000-0000-4000-8000-000000000001', 'Con Mayúsculas')$$,
  '6: la clave son minúsculas y símbolos simples', '22023');
select pruebas.igual(public.fin_emitir_aviso('f1000000-0000-4000-8000-000000000002', 'sobre_no_alcanza', 'libro', 'f1000000-0000-4000-8000-000000000002', 'sobre_no_alcanza:papa:2027-02-01'), 0,
  '6: el libro de Papá desconectado no tiene a quién avisar');
select pruebas.como('carla@ejemplo.test');
select pruebas.falla($$select public.fin_emitir_aviso('f1000000-0000-4000-8000-000000000001', 'sobre_no_alcanza', 'libro', 'f1000000-0000-4000-8000-000000000001', 'sobre_no_alcanza:c')$$, '6: la familiar no emite', '42501');
select pruebas.como('diana@ejemplo.test');
select pruebas.falla($$select public.fin_emitir_aviso('f1000000-0000-4000-8000-000000000001', 'sobre_no_alcanza', 'libro', 'f1000000-0000-4000-8000-000000000001', 'sobre_no_alcanza:d')$$, '6: la cuidadora no emite', '42501');
select pruebas.como('casa@ejemplo.test');
select pruebas.falla($$select public.fin_emitir_aviso('f1000000-0000-4000-8000-000000000001', 'sobre_no_alcanza', 'libro', 'f1000000-0000-4000-8000-000000000001', 'sobre_no_alcanza:h')$$, '6: la tablet pública no emite', '42501');
select pruebas.como('elena@ejemplo.test');
select pruebas.falla($$select public.fin_emitir_aviso('f1000000-0000-4000-8000-000000000001', 'sobre_no_alcanza', 'libro', 'f1000000-0000-4000-8000-000000000001', 'sobre_no_alcanza:e')$$, '6: otro hogar no emite', '42501');
select pruebas.como('alex@ejemplo.test');
select pruebas.falla($$select public.fin_emitir_aviso(pruebas.libro_personal('ana@ejemplo.test'), 'sobre_no_alcanza', 'libro', pruebas.libro_personal('ana@ejemplo.test'), 'sobre_no_alcanza:z')$$,
  '6: Alex no emite avisos del libro personal de Ana', '42501');
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(not exists (select 1 from public.avisos a where a.tipo = 'sobre_no_alcanza' and a.persona_id <> pruebas.id_persona('ana@ejemplo.test')), '6: Ana solo ve sus propios avisos (RLS de avisos)');
rollback;
