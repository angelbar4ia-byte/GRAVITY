-- Alimentación · La tienda rechaza los invisibles sin glifo (braille en blanco, U+061C, U+034F, selectores, etiquetas...) y los nombres sin nada
-- visible (hallazgo A-B3; migración 20261186000000_alimentacion_comercio_sin_glifo.sql). Amplía lo probado en 163. Todo inventado. Cada archivo corre en begin/rollback.
begin;

create function pruebas.ci(p_n int) returns uuid language sql immutable
as $$ select ('a9700000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid $$;

create function pruebas.ag2(p_n int, p_comercio text) returns jsonb language sql
as $$ select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', pruebas.ci(p_n), 'Leche', 1000, null, null, null, p_comercio, null) $$;

create function pruebas.col2(p_n int) returns text language sql security definer set search_path = ''
as $$ select i.comercio from public.ali_lista_simple i where i.id = pruebas.ci(p_n) $$;
create function pruebas.n2() returns integer language sql security definer set search_path = ''
as $$ select count(*)::int from public.ali_lista_simple $$;

-- Exige error con ese código Y ese mensaje exacto.
create function pruebas.falla_msg2(p_sql text, p_desc text, p_estado text, p_mensaje text) returns void
language plpgsql
as $$
declare v_estado text; v_mensaje text;
begin
  begin
    execute p_sql;
  exception when others then
    get stacked diagnostics v_estado = returned_sqlstate, v_mensaje = message_text;
  end;
  if v_estado is null then
    raise exception 'FALLA: % (se esperaba un error y no lo hubo)', p_desc;
  end if;
  if v_estado <> p_estado or v_mensaje <> p_mensaje then
    raise exception 'FALLA: % (error % "%"; se esperaba % "%")', p_desc, v_estado, v_mensaje, p_estado, p_mensaje;
  end if;
  raise notice 'ok - % [% %]', p_desc, v_estado, v_mensaje;
end
$$;
grant execute on all functions in schema pruebas to anon, authenticated, service_role;


select pruebas.como_postgres();
select pruebas.ok((select count(*) = 1 from pg_constraint where conrelid = 'public.ali_lista_simple'::regclass and contype = 'c'
                    and conname = 'ali_lista_simple_comercio_valido' and convalidated),
  '1: el CHECK de la tienda existe, es uno solo y está validado');
select pruebas.ok((select count(*) = 1 from pg_trigger where tgrelid = 'public.ali_lista_simple'::regclass and tgname = 'ali8s_b_guardia' and tgenabled = 'O')
                  and (select count(*) = 1 from pg_trigger where tgrelid = 'public.ali_lista_simple'::regclass and tgname = 'ali7_a_propio' and tgenabled = 'O'),
  '1: la guardia y ali7_a_propio quedaron prendidas tras la limpieza');

-- Representantes de cada rango de la lista (dentro de la tienda y como único contenido; por la función y por el CHECK).
create function pruebas.rep() returns int[] language sql immutable
as $$ select array[x'00AD'::int, x'034F'::int, x'061C'::int, x'115F'::int, x'1160'::int, x'17B4'::int, x'17B5'::int,
  x'180B'::int, x'180C'::int, x'180D'::int, x'180E'::int, x'180F'::int,
  x'200B'::int, x'200D'::int, x'202E'::int, x'2060'::int, x'2065'::int, x'2066'::int, x'206A'::int, x'206F'::int,
  x'2800'::int, x'3164'::int, x'FE00'::int, x'FE0E'::int, x'FE0F'::int, x'FEFF'::int, x'FFA0'::int, x'FFF9'::int, x'FFFA'::int, x'FFFB'::int,
  x'1BCA0'::int, x'1D173'::int, x'1D17A'::int, x'E0001'::int, x'E0020'::int, x'E0041'::int, x'E007F'::int, x'E0100'::int, x'E01EF'::int] $$;
grant execute on all functions in schema pruebas to anon, authenticated, service_role;

select pruebas.como('ana@ejemplo.test');
do $$
declare
  v_cp int;
begin
  foreach v_cp in array pruebas.rep() loop
    perform pruebas.falla_msg2(format($q$select pruebas.ag2(1, 'Tien' || chr(%s) || 'da')$q$, v_cp),
      format('2: U+%s dentro de la tienda', to_hex(v_cp)), '22023', 'La tienda no lleva caracteres de control ni invisibles.');
    perform pruebas.falla_msg2(format($q$select pruebas.ag2(1, chr(%s))$q$, v_cp),
      format('2: tienda hecha solo de U+%s', to_hex(v_cp)), '22023', 'La tienda no lleva caracteres de control ni invisibles.');
    perform pruebas.falla_msg2(format($q$select pruebas.ag2(1, chr(%s) || chr(%s) || ' ')$q$, v_cp, v_cp),
      format('2: tienda hecha de U+%s repetido y un espacio', to_hex(v_cp)), '22023', 'La tienda no lleva caracteres de control ni invisibles.');
  end loop;
end $$;
select pruebas.falla_msg2($$select pruebas.ag2(1, chr(x'2800'::int) || chr(x'061C'::int) || chr(x'E0041'::int))$$, '2: mezcla de invisibles', '22023', 'La tienda no lleva caracteres de control ni invisibles.');
select pruebas.igual(pruebas.n2(), 0, '2: ninguno dejó un renglón');

-- Sin ningún carácter visible: solo marcas combinantes, o marcas con espacios (mismo error que vacío).
select pruebas.falla_msg2($$select pruebas.ag2(1, chr(x'0301'::int))$$,                         '3: solo una marca combinante', '22023', 'Escribe el nombre de la tienda o déjalo sin indicar.');
select pruebas.falla_msg2($$select pruebas.ag2(1, chr(x'0301'::int) || ' ' || chr(x'20DD'::int))$$, '3: marcas y espacios', '22023', 'Escribe el nombre de la tienda o déjalo sin indicar.');
select pruebas.falla_msg2($$select pruebas.ag2(1, chr(160) || chr(x'0301'::int))$$,              '3: espacio duro y marca', '22023', 'Escribe el nombre de la tienda o déjalo sin indicar.');

-- CHECK de la tabla (como postgres: no pasa por la función).
select pruebas.como_postgres();
do $$
declare
  v_cp int;
  v_cod text;
  v_n int := 0;
begin
  foreach v_cp in array pruebas.rep() loop
    foreach v_cod in array array['chr(%s)', '''T'' || chr(%s) || ''x''', 'chr(%s) || chr(%s)'] loop
      begin
        execute format('insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, comercio, agregado_por) values (gen_random_uuid(), ''b0000000-0000-4000-8000-000000000001'', date_trunc(''week'', now())::date, ''X'', 1000, ' || v_cod || ', pruebas.id_persona(''ana@ejemplo.test''))', v_cp, v_cp);
        raise exception 'FALLA: el CHECK dejó pasar U+% (%)', to_hex(v_cp), v_cod;
      exception when check_violation then
        v_n := v_n + 1;
      end;
    end loop;
  end loop;
  raise notice 'ok - 4: el CHECK rechazó % combinaciones', v_n;
end $$;
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, comercio, agregado_por)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', date_trunc('week', now())::date, 'X', 1000, chr(x'0301'::int), pruebas.id_persona('ana@ejemplo.test'))$$,
  '4: CHECK, solo una marca combinante', '23514');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, comercio, agregado_por)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', date_trunc('week', now())::date, 'X', 1000, chr(160), pruebas.id_persona('ana@ejemplo.test'))$$,
  '4: CHECK, solo un espacio duro', '23514');

-- Lo legítimo sigue pasando.
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.ag2(2, 'Súper Ñandú') ->> 'comercio', 'Súper Ñandú', '5: acentos y ñ');
select pruebas.igual(pruebas.ag2(3, 'Cafe' || chr(x'0301'::int) || ' Peña') ->> 'comercio', 'Cafe' || chr(x'0301'::int) || ' Peña', '5: una marca combinante tras una letra');
select pruebas.igual(pruebas.ag2(4, 'Mercado 🥬') ->> 'comercio', 'Mercado 🥬', '5: emoji sin selector de variación');
select pruebas.igual(pruebas.ag2(5, 'スーパー') ->> 'comercio', 'スーパー', '5: japonés');
select pruebas.igual(pruebas.ag2(6, 'سوق الخضار') ->> 'comercio', 'سوق الخضار', '5: árabe (sin la marca U+061C)');
select pruebas.igual(pruebas.ag2(7, 'Магазин №1') ->> 'comercio', 'Магазин №1', '5: cirílico y símbolo');
select pruebas.igual(pruebas.ag2(8, 'Casa' || chr(160) || 'Ley') ->> 'comercio', 'Casa' || chr(160) || 'Ley', '5: espacio duro entre letras');
select pruebas.igual(pruebas.ag2(9, '🥬') ->> 'comercio', '🥬', '5: un emoji solo');
select pruebas.igual(pruebas.ag2(10, '7') ->> 'comercio', '7', '5: un solo dígito');
select pruebas.igual(pruebas.ag2(11, '  Dos   espacios  ') ->> 'comercio', 'Dos espacios', '5: los espacios se recortan y se juntan');

-- El nombre del producto: sin nada visible se rechaza; lo legítimo pasa.
select pruebas.falla_msg2($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', pruebas.ci(20), chr(160), 1000, null, null, null, null, null)$$,
  '6: producto solo con espacio duro', '22023', 'Escribe el nombre del producto.');
select pruebas.falla_msg2($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', pruebas.ci(20), chr(x'2800'::int), 1000, null, null, null, null, null)$$,
  '6: producto solo con braille en blanco', '22023', 'Escribe el nombre del producto.');
select pruebas.falla_msg2($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', pruebas.ci(20), chr(x'E0041'::int) || chr(x'FE0F'::int), 1000, null, null, null, null, null)$$,
  '6: producto solo con etiqueta y selector', '22023', 'Escribe el nombre del producto.');
select pruebas.falla_msg2($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', pruebas.ci(20), chr(x'0301'::int), 1000, null, null, null, null, null)$$,
  '6: producto solo con una marca combinante', '22023', 'Escribe el nombre del producto.');
select pruebas.igual(public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', pruebas.ci(21), 'Piña ñoña', 1000, null, null, null, null, null) ->> 'nombre', 'Piña ñoña', '6: nombre con ñ pasa');
select pruebas.igual(public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', pruebas.ci(22), 'Mano 👍🏽', 1000, null, null, null, null, null) ->> 'nombre', 'Mano 👍🏽', '6: emoji con modificador pasa');

rollback;
