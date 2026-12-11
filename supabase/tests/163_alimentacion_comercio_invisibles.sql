-- Alimentación · La tienda de la lista de compras rechaza más invisibles y los nombres en blanco (hallazgo A-B1 de la revisión de la
-- fase 8; migración 20261178000000_alimentacion_comercio_invisibles.sql). Amplía lo probado en 161. Todo inventado. Cada archivo corre en begin/rollback.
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

-- ------------------------------------------------------------------- 1. Estructura
select pruebas.como_postgres();
select pruebas.ok((select count(*) = 1 from pg_constraint where conrelid = 'public.ali_lista_simple'::regclass and contype = 'c'
                    and conname = 'ali_lista_simple_comercio_valido' and convalidated),
  '1: el CHECK de la tienda existe, es uno solo y está validado');
select pruebas.ok(
  (select p.prosecdef = false and p.provolatile = 'i' from pg_proc p where p.oid = 'public.ali8s_normalizar_comercio(text)'::regprocedure)
  and not has_function_privilege('authenticated', 'public.ali8s_normalizar_comercio(text)', 'EXECUTE')
  and not has_function_privilege('anon', 'public.ali8s_normalizar_comercio(text)', 'EXECUTE'),
  '1: el normalizador sigue siendo inmutable e interno (la API no lo ejecuta)');
select pruebas.ok((select count(*) = 1 from pg_trigger where tgrelid = 'public.ali_lista_simple'::regclass and tgname = 'ali8s_b_guardia' and tgenabled = 'O')
                  and (select count(*) = 1 from pg_trigger where tgrelid = 'public.ali_lista_simple'::regclass and tgname = 'ali7_a_propio' and tgenabled = 'O'),
  '1: la guardia y ali7_a_propio quedaron prendidas tras la limpieza de la migración');

-- ------------------------------------------------------------------- 2. Cada invisible nuevo, por la función (22023) y por el CHECK (23514)
select pruebas.como('ana@ejemplo.test');
select pruebas.falla_msg2($$select pruebas.ag2(1, 'Tien' || chr(8294) || 'da')$$,   '2: U+2066 (LRI) dentro de la tienda', '22023', 'La tienda no lleva caracteres de control ni invisibles.');
select pruebas.falla_msg2($$select pruebas.ag2(1, 'Tien' || chr(8295) || 'da')$$,   '2: U+2067 (RLI)', '22023', 'La tienda no lleva caracteres de control ni invisibles.');
select pruebas.falla_msg2($$select pruebas.ag2(1, 'Tien' || chr(8296) || 'da')$$,   '2: U+2068 (FSI)', '22023', 'La tienda no lleva caracteres de control ni invisibles.');
select pruebas.falla_msg2($$select pruebas.ag2(1, 'Tien' || chr(8297) || 'da')$$,   '2: U+2069 (PDI)', '22023', 'La tienda no lleva caracteres de control ni invisibles.');
select pruebas.falla_msg2($$select pruebas.ag2(1, 'Tien' || chr(173) || 'da')$$,    '2: U+00AD (guion suave)', '22023', 'La tienda no lleva caracteres de control ni invisibles.');
select pruebas.falla_msg2($$select pruebas.ag2(1, 'Tien' || chr(12644) || 'da')$$,  '2: U+3164 (relleno hangul)', '22023', 'La tienda no lleva caracteres de control ni invisibles.');
select pruebas.falla_msg2($$select pruebas.ag2(1, 'Tien' || chr(4447) || 'da')$$,   '2: U+115F (relleno hangul de inicio)', '22023', 'La tienda no lleva caracteres de control ni invisibles.');
select pruebas.falla_msg2($$select pruebas.ag2(1, 'Tien' || chr(6158) || 'da')$$,   '2: U+180E (separador mongol)', '22023', 'La tienda no lleva caracteres de control ni invisibles.');
select pruebas.falla_msg2($$select pruebas.ag2(1, 'Tien' || chr(65039) || 'da')$$,  '2: U+FE0F (selector de variación)', '22023', 'La tienda no lleva caracteres de control ni invisibles.');
-- Al principio y al final también (no los recorta nadie).
select pruebas.falla_msg2($$select pruebas.ag2(1, chr(8296) || 'Tienda')$$,          '2: al principio', '22023', 'La tienda no lleva caracteres de control ni invisibles.');
select pruebas.falla_msg2($$select pruebas.ag2(1, 'Tienda' || chr(173))$$,           '2: al final', '22023', 'La tienda no lleva caracteres de control ni invisibles.');
-- Los anteriores siguen rechazados.
select pruebas.falla_msg2($$select pruebas.ag2(1, 'Tien' || chr(8203) || 'da')$$,    '2: U+200B sigue rechazado', '22023', 'La tienda no lleva caracteres de control ni invisibles.');
select pruebas.falla_msg2($$select pruebas.ag2(1, 'Tien' || chr(8238) || 'da')$$,    '2: U+202E sigue rechazado', '22023', 'La tienda no lleva caracteres de control ni invisibles.');
select pruebas.igual(pruebas.n2(), 0, '2: ninguno dejó un renglón');

-- Lo legítimo sigue pasando: acentos, ñ, emoji sin selector, texto con espacios y letras de otros alfabetos.
select pruebas.igual(pruebas.ag2(2, 'Súper Ñandú') ->> 'comercio', 'Súper Ñandú', '2: acentos y ñ pasan');
select pruebas.igual(pruebas.ag2(3, 'Tienda 24 hrs.') ->> 'comercio', 'Tienda 24 hrs.', '2: números y puntuación pasan');
select pruebas.igual(pruebas.ag2(4, 'Mercado 🥬') ->> 'comercio', 'Mercado 🥬', '2: un emoji solo (sin selector de variación) pasa');
select pruebas.igual(pruebas.ag2(5, 'スーパー') ->> 'comercio', 'スーパー', '2: letras de otro alfabeto pasan');
select pruebas.igual(pruebas.ag2(6, '  Dos   espacios  ') ->> 'comercio', 'Dos espacios', '2: los espacios se recortan y se juntan como antes');

-- CHECK de la tabla (como postgres: no pasa por la función).
select pruebas.como_postgres();
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, comercio, agregado_por)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', date_trunc('week', now())::date, 'X', 1000, 'T' || chr(8294) || 'x', pruebas.id_persona('ana@ejemplo.test'))$$,
  '3: CHECK, U+2066', '23514');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, comercio, agregado_por)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', date_trunc('week', now())::date, 'X', 1000, 'T' || chr(8297) || 'x', pruebas.id_persona('ana@ejemplo.test'))$$,
  '3: CHECK, U+2069', '23514');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, comercio, agregado_por)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', date_trunc('week', now())::date, 'X', 1000, 'T' || chr(173) || 'x', pruebas.id_persona('ana@ejemplo.test'))$$,
  '3: CHECK, U+00AD', '23514');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, comercio, agregado_por)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', date_trunc('week', now())::date, 'X', 1000, 'T' || chr(12644) || 'x', pruebas.id_persona('ana@ejemplo.test'))$$,
  '3: CHECK, U+3164', '23514');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, comercio, agregado_por)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', date_trunc('week', now())::date, 'X', 1000, 'T' || chr(4447) || 'x', pruebas.id_persona('ana@ejemplo.test'))$$,
  '3: CHECK, U+115F', '23514');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, comercio, agregado_por)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', date_trunc('week', now())::date, 'X', 1000, 'T' || chr(6158) || 'x', pruebas.id_persona('ana@ejemplo.test'))$$,
  '3: CHECK, U+180E', '23514');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, comercio, agregado_por)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', date_trunc('week', now())::date, 'X', 1000, 'T' || chr(65039) || 'x', pruebas.id_persona('ana@ejemplo.test'))$$,
  '3: CHECK, U+FE0F', '23514');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, comercio, agregado_por)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', date_trunc('week', now())::date, 'X', 1000, 'T' || chr(8203) || 'x', pruebas.id_persona('ana@ejemplo.test'))$$,
  '3: CHECK, U+200B sigue rechazado', '23514');

-- ------------------------------------------------------------------- 4. Un nombre compuesto solo de invisibles o de espacios
-- Solo invisibles (cada uno de los nuevos y uno solo de los viejos), por la función y por el CHECK.
select pruebas.como('ana@ejemplo.test');
select pruebas.falla_msg2($$select pruebas.ag2(7, chr(8294))$$,                                 '4: solo U+2066', '22023', 'La tienda no lleva caracteres de control ni invisibles.');
select pruebas.falla_msg2($$select pruebas.ag2(7, chr(173) || chr(173))$$,                      '4: solo guiones suaves', '22023', 'La tienda no lleva caracteres de control ni invisibles.');
select pruebas.falla_msg2($$select pruebas.ag2(7, chr(12644))$$,                                '4: solo U+3164', '22023', 'La tienda no lleva caracteres de control ni invisibles.');
select pruebas.falla_msg2($$select pruebas.ag2(7, chr(4447) || chr(6158) || chr(65039))$$,      '4: mezcla de invisibles nuevos', '22023', 'La tienda no lleva caracteres de control ni invisibles.');
select pruebas.falla_msg2($$select pruebas.ag2(7, chr(8203) || ' ' || chr(8203))$$,             '4: invisibles y espacios', '22023', 'La tienda no lleva caracteres de control ni invisibles.');
-- Solo espacios: ASCII, y los que el recorte ASCII no conoce (NBSP, ideográfico, ancho fijo...).
select pruebas.falla_msg2($$select pruebas.ag2(7, '   ')$$,                                      '4: solo espacios ASCII', '22023', 'Escribe el nombre de la tienda o déjalo sin indicar.');
select pruebas.falla_msg2($$select pruebas.ag2(7, chr(160))$$,                                  '4: solo un espacio duro (U+00A0)', '22023', 'Escribe el nombre de la tienda o déjalo sin indicar.');
select pruebas.falla_msg2($$select pruebas.ag2(7, chr(160) || ' ' || chr(160))$$,               '4: espacios duros y comunes', '22023', 'Escribe el nombre de la tienda o déjalo sin indicar.');
select pruebas.falla_msg2($$select pruebas.ag2(7, chr(12288))$$,                                '4: solo un espacio ideográfico (U+3000)', '22023', 'Escribe el nombre de la tienda o déjalo sin indicar.');
select pruebas.falla_msg2($$select pruebas.ag2(7, chr(8194) || chr(8199) || chr(8239))$$,       '4: espacios de ancho (U+2002, U+2007, U+202F)', '22023', 'Escribe el nombre de la tienda o déjalo sin indicar.');
select pruebas.falla_msg2($$select pruebas.ag2(7, chr(5760) || chr(8287))$$,                    '4: U+1680 y U+205F', '22023', 'Escribe el nombre de la tienda o déjalo sin indicar.');
select pruebas.igual(pruebas.n2(), 5, '4: ninguno dejó renglón (siguen los 5 de la sección 2)');
-- El mismo caso por editar y por marcar: no se puede dejar la tienda en blanco con un invisible o un espacio duro.
select pruebas.falla_msg2($$select public.ali_editar_item_simple(pruebas.ci(2), p_comercio => chr(160))$$, '4: editar con espacio duro', '22023', 'Escribe el nombre de la tienda o déjalo sin indicar.');
select pruebas.falla_msg2($$select public.ali_editar_item_simple(pruebas.ci(2), p_comercio => chr(8296))$$, '4: editar con U+2066', '22023', 'La tienda no lleva caracteres de control ni invisibles.');
select pruebas.falla_msg2($$select public.ali_marcar_item_simple(pruebas.ci(3), p_comercio => chr(12288))$$, '4: marcar con espacio ideográfico', '22023', 'Escribe el nombre de la tienda o déjalo sin indicar.');
select pruebas.falla_msg2($$select public.ali_marcar_item_simple(pruebas.ci(3), p_comercio => 'A' || chr(65039))$$, '4: marcar con selector de variación', '22023', 'La tienda no lleva caracteres de control ni invisibles.');
select pruebas.igual(pruebas.col2(2), 'Súper Ñandú', '4: lo guardado no cambió tras los intentos');
-- Un espacio duro DENTRO de un nombre con letras es legítimo (se conserva).
select pruebas.igual(pruebas.ag2(8, 'Casa' || chr(160) || 'Ley') ->> 'comercio', 'Casa' || chr(160) || 'Ley', '4: un espacio duro entre letras pasa');

-- CHECK de la tabla: solo espacios no ASCII o solo invisibles.
select pruebas.como_postgres();
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, comercio, agregado_por)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', date_trunc('week', now())::date, 'X', 1000, chr(160), pruebas.id_persona('ana@ejemplo.test'))$$,
  '5: CHECK, solo U+00A0', '23514');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, comercio, agregado_por)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', date_trunc('week', now())::date, 'X', 1000, chr(12288) || chr(12288), pruebas.id_persona('ana@ejemplo.test'))$$,
  '5: CHECK, solo espacios ideográficos', '23514');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, comercio, agregado_por)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', date_trunc('week', now())::date, 'X', 1000, chr(8194) || ' ' || chr(8239), pruebas.id_persona('ana@ejemplo.test'))$$,
  '5: CHECK, solo espacios de ancho', '23514');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, comercio, agregado_por)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', date_trunc('week', now())::date, 'X', 1000, chr(173), pruebas.id_persona('ana@ejemplo.test'))$$,
  '5: CHECK, solo un guion suave', '23514');
select pruebas.ok(pruebas.afecta($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, comercio, agregado_por)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', date_trunc('week', now())::date, 'X', 1000, 'Casa' || chr(160) || 'Ley', pruebas.id_persona('ana@ejemplo.test'))$$) = 1,
  '5: CHECK, un espacio duro entre letras es válido');
select pruebas.ok(pruebas.afecta($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, comercio, agregado_por)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', date_trunc('week', now())::date, 'X', 1000, null, pruebas.id_persona('ana@ejemplo.test'))$$) = 1,
  '5: CHECK, sin tienda (nulo) sigue siendo válido');

rollback;
