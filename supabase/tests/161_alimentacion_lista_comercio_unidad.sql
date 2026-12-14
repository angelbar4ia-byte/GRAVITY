-- Alimentación · Lista de compras simple con tienda (comercio) y unidad opcionales (20261175).
-- Decisión del dueño (11/dic/2026): preguntas 18-A y 18-B de docs/specs/fase-8-alimentacion-presupuesto-simple.md; D3, D5, D6, D20, D32.
-- Cuentas del seed: Ana dueña, Alex pareja (miembro del libro de la casa), Carla familiar, Diana cuidadora, Casa («Hogar», tablet pública),
-- Marta maestra (cuenta maestra), Elena dueña de OTRO hogar, «nuevo» sin hogar. Libro de la casa f100…01 (cuentas c5…01 banco y c5…02 efectivo).
-- Todo inventado; las tiendas son de ejemplo. Cada archivo corre en begin/rollback.
begin;

-- ------------------------------------------------------------------- ayudantes (se deshacen con el rollback)
create function pruebas.pi(p_n int) returns uuid language sql immutable
as $$ select ('a9500000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid $$;      -- renglón n
create function pruebas.pm(p_n int) returns uuid language sql immutable
as $$ select ('a9600000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid $$;      -- movimiento n

-- Agrega como el rol actual (hogar de Ana por omisión). Devuelve la respuesta de la función.
create function pruebas.ag(p_n int, p_nombre text, p_comercio text default null, p_unidad text default null,
                           p_precio bigint default null, p_hogar uuid default 'b0000000-0000-4000-8000-000000000001')
returns jsonb language sql
as $$ select public.ali_agregar_item_simple(p_hogar, pruebas.pi(p_n), p_nombre, 1000, p_precio, null, null, p_comercio, p_unidad) $$;

-- Lee una columna del renglón SIN depender de la RLS (como dueño de la función): el estado real guardado.
create function pruebas.col(p_n int, p_col text) returns text language sql security definer set search_path = ''
as $$ select to_jsonb(i) ->> p_col from public.ali_lista_simple i where i.id = pruebas.pi(p_n) $$;
create function pruebas.n_filas() returns integer language sql security definer set search_path = ''
as $$ select count(*)::int from public.ali_lista_simple $$;
create function pruebas.n_gastos() returns integer language sql security definer set search_path = ''
as $$ select count(*)::int from public.fin_movimientos where tipo = 'gasto' $$;

-- Cierra el lote con la función (hogar 1, cuenta c5…02).
create function pruebas.rl(p_mov uuid, p_ids uuid[], p_esperado bigint default null)
returns jsonb language sql
as $$ select public.ali_registrar_lote_simple('b0000000-0000-4000-8000-000000000001', p_mov, 'c5000000-0000-4000-8000-000000000002', p_ids, null, null, p_esperado) $$;

-- Exige error con ese código Y ese mensaje exacto (el contrato estable que traduce la app).
create function pruebas.falla_msg(p_sql text, p_desc text, p_estado text, p_mensaje text) returns void
language plpgsql
as $$
declare
  v_estado text; v_mensaje text;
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

-- ---------------------------------------------------------------- estructura y privilegios (como postgres)
select pruebas.como_postgres();
select pruebas.igual(
  (select string_agg(column_name || ':' || data_type || ':' || is_nullable, ',' order by ordinal_position) from information_schema.columns
    where table_schema = 'public' and table_name = 'ali_lista_simple' and column_name in ('comercio', 'unidad')),
  'comercio:text:YES,unidad:text:YES', 'comercio y unidad son texto y opcionales (aceptan nulo)');
select pruebas.ok((select count(*) = 2 from pg_constraint where conrelid = 'public.ali_lista_simple'::regclass and contype = 'c'
                    and conname in ('ali_lista_simple_comercio_valido', 'ali_lista_simple_unidad_valida') and convalidated),
  'Las dos reglas (CHECK) existen y están validadas');
select pruebas.igual((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace
                       and p.proname in ('ali_agregar_item_simple', 'ali_editar_item_simple', 'ali_marcar_item_simple')), 3,
  'Una sola firma de cada función (la anterior se quitó: sin sobrecargas)');
select pruebas.igual(
  (select p.proargnames::text from pg_proc p where p.oid = 'public.ali_agregar_item_simple(uuid, uuid, text, integer, bigint, date, timestamptz, text, text)'::regprocedure),
  '{p_hogar_id,p_id,p_nombre,p_cantidad_milesimas,p_precio_unitario_centavos,p_semana,p_agregado_en,p_comercio,p_unidad}',
  'ali_agregar_item_simple: los parámetros nuevos van AL FINAL (el contrato de la cola)');
select pruebas.igual(
  (select p.proargnames::text from pg_proc p where p.oid = 'public.ali_editar_item_simple(uuid, text, integer, bigint, boolean, text, text, boolean, boolean)'::regprocedure),
  '{p_id,p_nombre,p_cantidad_milesimas,p_precio_unitario_centavos,p_quitar_precio,p_comercio,p_unidad,p_quitar_comercio,p_quitar_unidad}',
  'ali_editar_item_simple: igual');
select pruebas.igual(
  (select p.proargnames::text from pg_proc p where p.oid = 'public.ali_marcar_item_simple(uuid, bigint, integer, timestamptz, text, text, boolean, boolean)'::regprocedure),
  '{p_id,p_precio_unitario_centavos,p_cantidad_milesimas,p_comprado_en,p_comercio,p_unidad,p_quitar_comercio,p_quitar_unidad}',
  'ali_marcar_item_simple: igual');
select pruebas.ok(not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace
    and p.proname in ('ali_agregar_item_simple', 'ali_editar_item_simple', 'ali_marcar_item_simple')
    and (not p.prosecdef or not (p.proconfig @> array['search_path=""'])
         or not has_function_privilege('authenticated', p.oid, 'execute')
         or has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('service_role', p.oid, 'execute')
         or exists (select 1 from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a where a.grantee = 0))),
  'Las tres: SECURITY DEFINER con search_path vacío; authenticated sí; anon, service_role y PUBLIC no');
select pruebas.ok(not has_function_privilege('authenticated', 'public.ali8s_normalizar_comercio(text)', 'execute')
  and not has_function_privilege('authenticated', 'public.ali8s_normalizar_unidad(text)', 'execute')
  and not has_function_privilege('anon', 'public.ali8s_normalizar_comercio(text)', 'execute')
  and not has_function_privilege('service_role', 'public.ali8s_normalizar_unidad(text)', 'execute')
  and not exists (select 1 from pg_proc p, aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
                   where p.oid in ('public.ali8s_normalizar_comercio(text)'::regprocedure, 'public.ali8s_normalizar_unidad(text)'::regprocedure) and a.grantee = 0),
  'Los dos validadores son internos: nadie los ejecuta desde la API');
select pruebas.igual(
  (select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'execute')
      and p.proname in ('ali_fijar_monto_semanal', 'ali_agregar_item_simple', 'ali_editar_item_simple', 'ali_borrar_item_simple', 'ali_marcar_item_simple',
                        'ali_regresar_item_simple', 'ali_vincular_lote_simple', 'ali_resumen_presupuesto_simple', 'ali_estado_presupuesto_simple',
                        'ali_quitar_monto_semanal', 'ali_registrar_lote_simple')),
  11, 'authenticated sigue ejecutando las mismas once funciones del presupuesto simple (ninguna nueva en la API)');
select pruebas.ok(not (select p.prosecdef from pg_proc p where p.oid = 'public.ali_registrar_lote_simple(uuid, uuid, uuid, uuid[], text, date, bigint)'::regprocedure)
  and (select p.proargnames::text from pg_proc p where p.oid = 'public.ali_registrar_lote_simple(uuid, uuid, uuid, uuid[], text, date, bigint)'::regprocedure)
      = '{p_hogar_id,p_movimiento_id,p_cuenta_origen_id,p_ids,p_nota,p_fecha,p_monto_esperado}',
  'ali_registrar_lote_simple no cambió (misma firma, SECURITY INVOKER)');
select pruebas.ok(exists (select 1 from pg_proc p where p.oid = 'public.ali_vincular_lote_simple(uuid, uuid, uuid[])'::regprocedure and p.prosecdef)
  and exists (select 1 from pg_proc p where p.oid = 'public.ali_regresar_item_simple(uuid)'::regprocedure and p.prosecdef),
  'ali_vincular_lote_simple y ali_regresar_item_simple no cambiaron');
-- RLS y privilegios: los mismos de siempre.
select pruebas.ok((select relrowsecurity from pg_class where oid = 'public.ali_lista_simple'::regclass), 'ali_lista_simple sigue con RLS');
select pruebas.igual((select string_agg(policyname || ':' || cmd, ',') from pg_policies where schemaname = 'public' and tablename = 'ali_lista_simple'),
  'ali_lista_simple_leer:SELECT', 'y con la única regla de lectura (nadie escribe directo)');
select pruebas.igual(
  (select coalesce(string_agg(r.rol || ':' || p.priv, ', '), '')
     from unnest(array['anon', 'authenticated', 'service_role']) as r(rol),
          unnest(array['INSERT', 'UPDATE', 'DELETE', 'TRUNCATE']) as p(priv)
    where (p.priv in ('INSERT', 'UPDATE') and has_any_column_privilege(r.rol, 'public.ali_lista_simple', p.priv))
       or (p.priv in ('DELETE', 'TRUNCATE') and has_table_privilege(r.rol, 'public.ali_lista_simple', p.priv))),
  '', 'Nadie de la API escribe directo, tampoco las columnas nuevas');
select pruebas.ok(not has_table_privilege('anon', 'public.ali_lista_simple', 'select') and not has_column_privilege('anon', 'public.ali_lista_simple', 'comercio', 'select'),
  'anon no lee la tabla ni la columna comercio');
-- D3, D6, D20: la tienda y la unidad no se llevan a ningún otro lado.
select pruebas.ok(not exists (select 1 from pg_trigger t where not t.tgisinternal and t.tgfoid = 'public.registrar_cambio_en_bitacora()'::regprocedure
  and t.tgrelid = 'public.ali_lista_simple'::regclass), 'Sin bitácora sobre la lista (la tienda no se registra en ningún historial)');
select pruebas.igual(
  (select coalesce(string_agg(p.proname, ', ' order by p.proname), '') from pg_proc p
    where p.pronamespace = 'public'::regnamespace and p.prosrc ~* 'ali_lista_simple' and p.prosrc ~* 'comercio'),
  'ali_agregar_item_simple, ali_editar_item_simple, ali_marcar_item_simple',
  'Solo las tres funciones de escritura nombran la tabla y el comercio juntos (ninguna función de Finanzas, avisos, voz o IA lo lee)');
select pruebas.ok((select p.prosrc ~ 'new\.comercio is distinct from old\.comercio' and p.prosrc ~ 'new\.unidad is distinct from old\.unidad'
                     from pg_proc p where p.oid = 'public.ali8s_lista_guardia()'::regprocedure),
  'La guardia de la tabla vigila el comercio y la unidad');
select pruebas.ok(not exists (select 1 from pg_depend d join pg_rewrite r on r.oid = d.objid join pg_class v on v.oid = r.ev_class
                               where d.refobjid = 'public.ali_lista_simple'::regclass and v.relkind in ('v', 'm')),
  'Ninguna vista ni vista materializada se apoya en la lista (nada la republica)');
select pruebas.ok(not exists (select 1 from pg_publication_tables where schemaname = 'public' and tablename = 'ali_lista_simple'),
  'La lista no está en ninguna publicación de Realtime');

-- ---------------------------------------------------------------- fixtures (como postgres)
select pruebas.nuevo_adulto('paty@ejemplo.test', 'Paty de la prueba');   -- pareja que no es miembro del libro de la casa (no se usa para escribir el libro)
select set_config('ps.gasto', public.ali7_cuenta_gasto_por_omision('b0000000-0000-4000-8000-000000000001')::text, true);
insert into public.ali_ajustes (hogar_id, libro_casa_id) values ('b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001');
-- Una fila «de antes» de la migración: sin tienda ni unidad (insertada directo, como la dejó la 20261168).
insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, precio_unitario_centavos, agregado_por)
values (pruebas.pi(90), 'b0000000-0000-4000-8000-000000000001', date_trunc('week', (now() at time zone 'America/Mexico_City'))::date, 'Fila vieja', 1000, 1500,
        pruebas.id_persona('ana@ejemplo.test'));
select pruebas.igual(pruebas.col(90, 'comercio') is null and pruebas.col(90, 'unidad') is null, true, 'Una fila anterior queda con tienda y unidad nulas');
-- Las reglas también valen para quien salta las funciones (CHECK de la tabla).
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, comercio, agregado_por)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', date_trunc('week', now())::date, 'X', 1000, repeat('a', 61), pruebas.id_persona('ana@ejemplo.test'))$$,
  'CHECK de la tabla: tienda de 61 caracteres', '23514');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, comercio, agregado_por)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', date_trunc('week', now())::date, 'X', 1000, '', pruebas.id_persona('ana@ejemplo.test'))$$,
  'CHECK de la tabla: tienda vacía', '23514');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, comercio, agregado_por)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', date_trunc('week', now())::date, 'X', 1000, ' con espacio', pruebas.id_persona('ana@ejemplo.test'))$$,
  'CHECK de la tabla: tienda sin recortar', '23514');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, comercio, agregado_por)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', date_trunc('week', now())::date, 'X', 1000, 'Tienda' || chr(7), pruebas.id_persona('ana@ejemplo.test'))$$,
  'CHECK de la tabla: tienda con carácter de control', '23514');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, comercio, agregado_por)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', date_trunc('week', now())::date, 'X', 1000, 'Tienda' || chr(8238) || 'X', pruebas.id_persona('ana@ejemplo.test'))$$,
  'CHECK de la tabla: tienda con marca invisible de dirección (U+202E)', '23514');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, unidad, agregado_por)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', date_trunc('week', now())::date, 'X', 1000, 'libra', pruebas.id_persona('ana@ejemplo.test'))$$,
  'CHECK de la tabla: unidad fuera del conjunto', '23514');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, unidad, agregado_por)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', date_trunc('week', now())::date, 'X', 1000, 'KG', pruebas.id_persona('ana@ejemplo.test'))$$,
  'CHECK de la tabla: la unidad se guarda en minúsculas (KG no)', '23514');
select pruebas.igual(pruebas.n_filas(), 1, 'Los intentos directos no dejaron filas (solo la fila vieja)');

-- ---------------------------------------------------------------- retrocompatibilidad: llamar como antes (sin los campos nuevos)
select pruebas.como('ana@ejemplo.test');
select pruebas.ok((public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', pruebas.pi(1), 'Leche', 2000, 2850) ->> 'total_centavos') = '5700',
  'Agregar con la llamada de antes (5 argumentos) sigue funcionando');
select pruebas.ok((select (r ->> 'comercio') is null and (r ->> 'unidad') is null and r ? 'comercio' and r ? 'unidad'
                     from (select public.ali_agregar_item_simple(p_hogar_id => 'b0000000-0000-4000-8000-000000000001', p_id => pruebas.pi(2),
                              p_nombre => 'Pan', p_cantidad_milesimas => 1000) as r) q),
  'Agregar con el cuerpo de antes (por nombre): trae comercio y unidad nulos en la respuesta');
select pruebas.ok(pruebas.col(1, 'comercio') is null and pruebas.col(1, 'unidad') is null, 'y lo guardado queda sin tienda ni unidad');
select pruebas.ok((public.ali_marcar_item_simple(pruebas.pi(1)) ->> 'ya_estaba') = 'false', 'Marcar con la llamada de antes (solo el id)');
select pruebas.ok(pruebas.col(1, 'comprado') = 'true' and pruebas.col(1, 'comercio') is null, 'queda comprado sin tienda');
select pruebas.ok((public.ali_marcar_item_simple(pruebas.pi(1)) ->> 'ya_estaba') = 'true', 'Repetirlo es idempotente como antes');
select pruebas.ok((public.ali_regresar_item_simple(pruebas.pi(1)) ->> 'ya_estaba') = 'false' and pruebas.col(1, 'comprado') = 'false', 'Regresar a pendiente sigue igual');
select pruebas.ok((public.ali_editar_item_simple(pruebas.pi(1), 'Leche entera', 2000, 3000, false) ->> 'precio_unitario_centavos') = '3000',
  'Editar con la llamada de antes (5 argumentos) sigue funcionando');
select pruebas.ok((public.ali_editar_item_simple(pruebas.pi(1), p_quitar_precio => true) ->> 'precio_unitario_centavos') is null, 'y quitar el precio por nombre');
-- Las filas de antes se pueden editar, marcar y regresar.
select pruebas.ok((public.ali_editar_item_simple(pruebas.pi(90), 'Fila vieja editada') ->> 'nombre') = 'Fila vieja editada', 'La fila vieja se edita');
select pruebas.ok((public.ali_marcar_item_simple(pruebas.pi(90)) ->> 'comprado') = 'true' and pruebas.col(90, 'comercio') is null, 'se marca, sin tienda');
select pruebas.ok((public.ali_regresar_item_simple(pruebas.pi(90)) ->> 'comprado') = 'false', 'y se regresa');
select pruebas.igual((select count(*)::int from public.ali_lista_simple where comercio is null and unidad is null), 3, 'Las tres filas siguen legibles con los dos campos nulos');
-- El resumen del presupuesto no cambia por tener los campos.
select pruebas.ok((public.ali_resumen_presupuesto_simple('b0000000-0000-4000-8000-000000000001') ->> 'estado') is not null, 'El resumen del presupuesto sigue respondiendo');
select pruebas.igual((select string_agg(k, ',' order by k) from jsonb_object_keys(public.ali_resumen_presupuesto_simple('b0000000-0000-4000-8000-000000000001')) k) !~ 'comercio|unidad',
  true, 'y no lleva la tienda ni la unidad');

-- ---------------------------------------------------------------- caso feliz: agregar, editar, marcar con tienda y unidad
select pruebas.ok((select (r ->> 'comercio') = 'Súper Uno' and (r ->> 'unidad') = 'kg' and (r ->> 'ya_estaba') = 'false'
                     from (select pruebas.ag(10, 'Jitomate', 'Súper Uno', 'kg', 3200) as r) q), 'Ana agrega con tienda y unidad: la respuesta las trae');
select pruebas.ok(pruebas.col(10, 'comercio') = 'Súper Uno' and pruebas.col(10, 'unidad') = 'kg', 'y quedan guardadas');
select pruebas.ok((pruebas.ag(11, 'Pollo', '  Mercado   de la   Esquina ', ' KG ', 8990) ->> 'comercio') = 'Mercado de la Esquina'
  and pruebas.col(11, 'unidad') = 'kg', 'La tienda se recorta y junta espacios; la unidad va en minúsculas y recortada');
select pruebas.ok((pruebas.ag(12, 'Huevo', 'Tienda' || chr(9) || 'Dos', 'docena') ->> 'comercio') = 'Tienda Dos', 'Un tabulador entre palabras queda como espacio (igual que en el nombre)');
select pruebas.ok((pruebas.ag(13, 'Solo tienda', 'Tienda de ñandú y niños') ->> 'unidad') is null and pruebas.col(13, 'comercio') = 'Tienda de ñandú y niños',
  'Se puede poner solo la tienda (con acentos y ñ), sin unidad');
select pruebas.ok((pruebas.ag(14, 'Solo unidad', null, 'pieza') ->> 'comercio') is null and pruebas.col(14, 'unidad') = 'pieza', 'o solo la unidad');
select pruebas.ok(pruebas.col(14, 'comercio') is null, 'y la tienda queda nula');
select pruebas.ok((pruebas.ag(15, 'Tope', repeat('ñ', 60), 'ml') ->> 'comercio') = repeat('ñ', 60), 'Una tienda de EXACTAMENTE 60 caracteres pasa');
select pruebas.como_postgres();
select pruebas.igual(
  (select count(*)::int from unnest(array['kg', 'g', 'l', 'ml', 'pieza', 'paquete', 'caja', 'botella', 'lata', 'docena']) u
    where (public.ali8s_normalizar_unidad(u)) = u), 10, 'Las diez unidades del conjunto se aceptan tal cual');
select pruebas.como('ana@ejemplo.test');
-- Editar
select pruebas.ok((public.ali_editar_item_simple(pruebas.pi(10), p_comercio => 'Súper Dos') ->> 'comercio') = 'Súper Dos' and pruebas.col(10, 'unidad') = 'kg',
  'Editar la tienda conserva la unidad (nulo = no cambia)');
select pruebas.ok((public.ali_editar_item_simple(pruebas.pi(10), p_unidad => 'g') ->> 'unidad') = 'g' and pruebas.col(10, 'comercio') = 'Súper Dos',
  'Editar la unidad conserva la tienda');
select pruebas.ok(pruebas.col(10, 'nombre') = 'Jitomate' and pruebas.col(10, 'precio_unitario_centavos') = '3200' and pruebas.col(10, 'cantidad_milesimas') = '1000',
  'y no tocó el nombre, el precio ni la cantidad');
select pruebas.ok(((public.ali_editar_item_simple(pruebas.pi(10), p_quitar_comercio => true)) ->> 'comercio') is null and pruebas.col(10, 'unidad') = 'g',
  'p_quitar_comercio vacía la tienda y deja la unidad');
select pruebas.ok(((public.ali_editar_item_simple(pruebas.pi(10), p_quitar_unidad => true)) ->> 'unidad') is null, 'p_quitar_unidad vacía la unidad');
select pruebas.ok(public.ali_editar_item_simple(pruebas.pi(10), p_comercio => 'Súper Tres', p_unidad => 'kg') ->> 'comercio' = 'Súper Tres' and pruebas.col(10, 'unidad') = 'kg',
  'Se ponen las dos a la vez');
select pruebas.ok(((public.ali_editar_item_simple(pruebas.pi(10), p_quitar_comercio => true, p_unidad => 'l')) ->> 'comercio') is null and pruebas.col(10, 'unidad') = 'l',
  'Quitar la tienda y cambiar la unidad en la misma llamada');
select pruebas.ok(pruebas.col(10, 'comercio') is null, 'y la tienda sigue vacía');
select pruebas.ok((public.ali_editar_item_simple(pruebas.pi(10), p_nombre => 'Jitomate bola') ->> 'unidad') = 'l', 'Editar solo el nombre conserva la unidad');
-- Marcar con la tienda (se conoce al comprar) y los datos del ticket
select pruebas.ok((select (r ->> 'comercio') = 'Bodega Norte' and (r ->> 'unidad') = 'kg' and (r ->> 'precio_unitario_centavos') = '3100'
                          and (r ->> 'cantidad_milesimas') = '1500' and (r ->> 'comprado') = 'true' and (r ->> 'ya_estaba') = 'false' and (r ->> 'total_centavos') = '4650'
                     from (select public.ali_marcar_item_simple(pruebas.pi(10), 3100, 1500, null, 'Bodega  Norte', 'kg') as r) q),
  'Marcar comprado con precio y cantidad reales, tienda y unidad: todo queda en el renglón');
select pruebas.ok(pruebas.col(10, 'comercio') = 'Bodega Norte' and pruebas.col(10, 'unidad') = 'kg', 'y guardado');
select pruebas.ok((public.ali_marcar_item_simple(pruebas.pi(11)) ->> 'comercio') = 'Mercado de la Esquina', 'Marcar sin decir tienda conserva la que traía el renglón');
select pruebas.ok(((public.ali_marcar_item_simple(pruebas.pi(12), p_quitar_comercio => true)) ->> 'comercio') is null, 'Al marcar se puede vaciar la tienda con p_quitar_comercio');
select pruebas.ok(pruebas.col(12, 'unidad') = 'docena', 'y la unidad se conserva');
select pruebas.ok(((public.ali_marcar_item_simple(pruebas.pi(13), p_quitar_unidad => true, p_comercio => 'Otra tienda')) ->> 'comercio') = 'Otra tienda', 'Al marcar: cambia la tienda y quita la unidad a la vez');
-- Regresar a pendiente conserva tienda y unidad (y permite corregirlas)
select pruebas.ok((public.ali_regresar_item_simple(pruebas.pi(10)) ->> 'comprado') = 'false' and pruebas.col(10, 'comercio') = 'Bodega Norte' and pruebas.col(10, 'unidad') = 'kg',
  'Regresar a pendiente conserva la tienda y la unidad');
select pruebas.ok((public.ali_editar_item_simple(pruebas.pi(10), p_comercio => 'Bodega Sur') ->> 'comercio') = 'Bodega Sur', 'y como pendiente se corrigen');
select pruebas.ok((public.ali_marcar_item_simple(pruebas.pi(10), p_comprado_en => null) ->> 'comercio') = 'Bodega Sur', 'y se vuelve a comprar con la corregida');

-- ---------------------------------------------------------------- valores inválidos (nada se guarda; 22023 con mensaje exacto)
select pruebas.igual(pruebas.n_filas(), 1 + 2 + 6 + 0, 'Antes de los inválidos: la fila vieja, 2 de retrocompatibilidad y 6 del caso feliz');
select pruebas.falla_msg($$select pruebas.ag(20, 'X', repeat('a', 61))$$, 'agregar: tienda de 61 caracteres', '22023', 'La tienda es de hasta 60 caracteres.');
select pruebas.falla_msg($$select pruebas.ag(20, 'X', repeat('ñ', 200))$$, 'agregar: tienda de 200 caracteres', '22023', 'La tienda es de hasta 60 caracteres.');
select pruebas.falla_msg($$select pruebas.ag(20, 'X', '')$$, 'agregar: tienda vacía', '22023', 'Escribe el nombre de la tienda o déjalo sin indicar.');
select pruebas.falla_msg($$select pruebas.ag(20, 'X', '   ')$$, 'agregar: tienda de solo espacios', '22023', 'Escribe el nombre de la tienda o déjalo sin indicar.');
select pruebas.falla_msg($$select pruebas.ag(20, 'X', 'Tienda' || chr(7))$$, 'agregar: tienda con campana (control)', '22023', 'La tienda no lleva caracteres de control ni invisibles.');
select pruebas.falla_msg($$select pruebas.ag(20, 'X', 'Tien' || chr(27) || 'da')$$, 'agregar: tienda con ESC (control)', '22023', 'La tienda no lleva caracteres de control ni invisibles.');
select pruebas.falla_msg($$select pruebas.ag(20, 'X', 'Tienda' || chr(127))$$, 'agregar: tienda con DEL (control)', '22023', 'La tienda no lleva caracteres de control ni invisibles.');
select pruebas.falla_msg($$select pruebas.ag(20, 'X', 'Tien' || chr(8203) || 'da')$$, 'agregar: tienda con espacio de ancho cero (U+200B)', '22023', 'La tienda no lleva caracteres de control ni invisibles.');
select pruebas.falla_msg($$select pruebas.ag(20, 'X', 'Tienda' || chr(8238))$$, 'agregar: tienda con inversión de dirección (U+202E)', '22023', 'La tienda no lleva caracteres de control ni invisibles.');
select pruebas.falla_msg($$select pruebas.ag(20, 'X', chr(65279) || 'Tienda')$$, 'agregar: tienda con marca BOM (U+FEFF)', '22023', 'La tienda no lleva caracteres de control ni invisibles.');
select pruebas.falla_msg($$select pruebas.ag(20, 'X', null, 'libra')$$, 'agregar: unidad fuera del conjunto', '22023', 'La unidad debe ser kg, g, l, ml, pieza, paquete, caja, botella, lata, docena, manojo, bolsa o rollo.');
select pruebas.falla_msg($$select pruebas.ag(20, 'X', null, 'kilo')$$, 'agregar: «kilo» no es un código (la app manda kg)', '22023', 'La unidad debe ser kg, g, l, ml, pieza, paquete, caja, botella, lata, docena, manojo, bolsa o rollo.');
select pruebas.falla_msg($$select pruebas.ag(20, 'X', null, '')$$, 'agregar: unidad vacía', '22023', 'La unidad debe ser kg, g, l, ml, pieza, paquete, caja, botella, lata, docena, manojo, bolsa o rollo.');
select pruebas.falla_msg($$select pruebas.ag(20, 'X', null, 'kg; drop table x')$$, 'agregar: unidad con texto de ataque', '22023', 'La unidad debe ser kg, g, l, ml, pieza, paquete, caja, botella, lata, docena, manojo, bolsa o rollo.');
select pruebas.falla_msg($$select pruebas.ag(20, 'X', null, 'kgs')$$, 'agregar: unidad casi válida', '22023', 'La unidad debe ser kg, g, l, ml, pieza, paquete, caja, botella, lata, docena, manojo, bolsa o rollo.');
select pruebas.igual(pruebas.n_filas(), 9, 'Ningún intento inválido dejó una fila');
-- editar
select pruebas.falla_msg($$select public.ali_editar_item_simple(pruebas.pi(14), p_comercio => repeat('a', 61))$$, 'editar: tienda de 61', '22023', 'La tienda es de hasta 60 caracteres.');
select pruebas.falla_msg($$select public.ali_editar_item_simple(pruebas.pi(14), p_comercio => '')$$, 'editar: tienda vacía (para vaciarla se usa p_quitar_comercio)', '22023', 'Escribe el nombre de la tienda o déjalo sin indicar.');
select pruebas.falla_msg($$select public.ali_editar_item_simple(pruebas.pi(14), p_comercio => 'A' || chr(1) || 'B')$$, 'editar: tienda con control', '22023', 'La tienda no lleva caracteres de control ni invisibles.');
select pruebas.falla_msg($$select public.ali_editar_item_simple(pruebas.pi(14), p_unidad => 'tonelada')$$, 'editar: unidad fuera del conjunto', '22023', 'La unidad debe ser kg, g, l, ml, pieza, paquete, caja, botella, lata, docena, manojo, bolsa o rollo.');
select pruebas.falla_msg($$select public.ali_editar_item_simple(pruebas.pi(14), p_comercio => 'X', p_quitar_comercio => true)$$, 'editar: poner y quitar la tienda a la vez', '22023', 'Indica la tienda o la unidad, o quítalas; no las dos cosas.');
select pruebas.falla_msg($$select public.ali_editar_item_simple(pruebas.pi(14), p_unidad => 'kg', p_quitar_unidad => true)$$, 'editar: poner y quitar la unidad a la vez', '22023', 'Indica la tienda o la unidad, o quítalas; no las dos cosas.');
select pruebas.ok(pruebas.col(14, 'unidad') = 'pieza' and pruebas.col(14, 'comercio') is null, 'Tras los rechazos de editar, el renglón quedó como estaba');
-- marcar
select pruebas.falla_msg($$select public.ali_marcar_item_simple(pruebas.pi(14), p_comercio => repeat('a', 61))$$, 'marcar: tienda de 61', '22023', 'La tienda es de hasta 60 caracteres.');
select pruebas.falla_msg($$select public.ali_marcar_item_simple(pruebas.pi(14), p_comercio => ' ')$$, 'marcar: tienda vacía', '22023', 'Escribe el nombre de la tienda o déjalo sin indicar.');
select pruebas.falla_msg($$select public.ali_marcar_item_simple(pruebas.pi(14), p_comercio => 'T' || chr(8206))$$, 'marcar: tienda con marca de dirección (U+200E)', '22023', 'La tienda no lleva caracteres de control ni invisibles.');
select pruebas.falla_msg($$select public.ali_marcar_item_simple(pruebas.pi(14), p_unidad => 'litros')$$, 'marcar: unidad fuera del conjunto', '22023', 'La unidad debe ser kg, g, l, ml, pieza, paquete, caja, botella, lata, docena, manojo, bolsa o rollo.');
select pruebas.falla_msg($$select public.ali_marcar_item_simple(pruebas.pi(14), p_unidad => 'kg', p_quitar_unidad => true)$$, 'marcar: poner y quitar la unidad', '22023', 'Indica la tienda o la unidad, o quítalas; no las dos cosas.');
select pruebas.ok(pruebas.col(14, 'comprado') = 'false' and pruebas.col(14, 'unidad') = 'pieza' and pruebas.col(14, 'comercio') is null,
  'Tras los rechazos de marcar, el renglón sigue pendiente y sin cambios');
-- Los mensajes de error no llevan lo que se escribió (ni cifras): son fijos.
select pruebas.ok((select bool_and(p.prosrc !~ 'raise exception[^;]*(format\(|\|\|)') from pg_proc p
                    where p.proname in ('ali8s_normalizar_comercio', 'ali8s_normalizar_unidad', 'ali_agregar_item_simple', 'ali_editar_item_simple', 'ali_marcar_item_simple')
                      and p.pronamespace = 'public'::regnamespace),
  'Ningún mensaje de error se arma con lo que escribió la persona (ni format ni concatenación)');

-- ---------------------------------------------------------------- un comprado no cambia de tienda ni de unidad
select pruebas.ok(pruebas.col(10, 'comprado') = 'true', 'El renglón 10 está comprado');
select pruebas.falla_msg($$select public.ali_editar_item_simple(pruebas.pi(10), p_comercio => 'Otra')$$, 'editar un comprado (tienda): no', '22023', 'Un producto comprado no se edita: regrésalo a pendiente primero.');
select pruebas.falla_msg($$select public.ali_marcar_item_simple(pruebas.pi(10), p_comercio => 'Otra')$$, 'marcar otra vez con OTRA tienda: conflicto', '22023', 'El producto ya está comprado.');
select pruebas.falla_msg($$select public.ali_marcar_item_simple(pruebas.pi(10), p_unidad => 'g')$$, 'marcar otra vez con OTRA unidad: conflicto', '22023', 'El producto ya está comprado.');
select pruebas.falla_msg($$select public.ali_marcar_item_simple(pruebas.pi(10), p_quitar_comercio => true)$$, 'marcar otra vez vaciando la tienda: conflicto', '22023', 'El producto ya está comprado.');
select pruebas.ok(pruebas.col(10, 'comercio') = 'Bodega Sur' and pruebas.col(10, 'unidad') = 'kg', 'y no cambió nada');
select pruebas.como_postgres();
select pruebas.falla($$update public.ali_lista_simple set comercio = 'Otra' where id = 'a9500000-0000-4000-8000-000000000010'$$, 'La guardia: un comprado no cambia de tienda ni por escritura directa de postgres', '42501');
select pruebas.falla($$update public.ali_lista_simple set unidad = 'g' where id = 'a9500000-0000-4000-8000-000000000010'$$, 'ni de unidad', '42501');
select pruebas.falla($$update public.ali_lista_simple set comercio = null where id = 'a9500000-0000-4000-8000-000000000010'$$, 'ni vaciando la tienda', '42501');
select pruebas.ok(pruebas.afecta($$update public.ali_lista_simple set comercio = 'Pendiente nueva' where id = 'a9500000-0000-4000-8000-000000000014'$$) = 1,
  'Un pendiente sí cambia de tienda (la guardia solo cierra a los comprados)');
update public.ali_lista_simple set comercio = null where id = 'a9500000-0000-4000-8000-000000000014';

-- ---------------------------------------------------------------- idempotencia (la cola reintenta)
select pruebas.como('ana@ejemplo.test');
select pruebas.ok((public.ali_marcar_item_simple(pruebas.pi(10), 3100, 1500, null, 'Bodega Sur', 'kg') ->> 'ya_estaba') = 'true',
  'Reintentar el mismo «marcar» (mismos datos, tienda y unidad) devuelve ya_estaba = true');
select pruebas.ok((public.ali_marcar_item_simple(pruebas.pi(10), 3100, 1500) ->> 'ya_estaba') = 'true',
  'y también sin repetir la tienda y la unidad (nulo = las del renglón)');
select pruebas.falla_msg($$select public.ali_marcar_item_simple(pruebas.pi(10), 3100, 1500, null, 'bodega sur')$$, 'La tienda con otras mayúsculas ya es OTRA tienda: conflicto (el servidor no adivina)', '22023', 'El producto ya está comprado.');
select pruebas.ok(pruebas.col(10, 'comercio') = 'Bodega Sur', 'y la guardada no cambió');
select pruebas.ok((pruebas.ag(10, 'Reintento', 'Otra tienda', 'g') ->> 'ya_estaba') = 'true' and pruebas.col(10, 'comercio') = 'Bodega Sur' and pruebas.col(10, 'nombre') = 'Jitomate bola',
  'Reintentar «agregar» con el mismo id devuelve el renglón y NO lo pisa con la tienda nueva');
select pruebas.igual(pruebas.n_filas(), 9, 'y no duplica filas');
-- Cierre de la compra (el cierre no toca ni propaga la tienda): lote de los renglones 10 y 11.
select pruebas.ok(pruebas.col(11, 'comprado') = 'true' and pruebas.col(10, 'comprado') = 'true', 'Los renglones 10 y 11 están comprados y sin movimiento');
create temp table ps_antes as select pruebas.n_gastos() as gastos;
grant select on ps_antes to authenticated;
select set_config('ps.total', ((select sum(total_centavos) from public.ali_lista_simple where id in (pruebas.pi(10), pruebas.pi(11))))::text, true);
select set_config('ps.r1', pruebas.rl(pruebas.pm(1), array[pruebas.pi(10), pruebas.pi(11)], current_setting('ps.total')::bigint)::text, true);
select pruebas.ok((current_setting('ps.r1')::jsonb ->> 'ya_estaba') = 'false' and (current_setting('ps.r1')::jsonb ->> 'productos') = '2', 'Ana cierra la compra de 2 productos con tienda y unidad');
select pruebas.igual(pruebas.n_gastos(), (select gastos from ps_antes) + 1, 'Se creó UN gasto');
select set_config('ps.r2', pruebas.rl(pruebas.pm(1), array[pruebas.pi(10), pruebas.pi(11)], current_setting('ps.total')::bigint)::text, true);
select pruebas.ok((current_setting('ps.r2')::jsonb ->> 'ya_estaba') = 'true', 'Repetir el cierre (misma cola) da ya_estaba = true');
select pruebas.igual(pruebas.n_gastos(), (select gastos from ps_antes) + 1, 'y NO duplica el gasto');
select pruebas.ok(pruebas.col(10, 'comercio') = 'Bodega Sur' and pruebas.col(10, 'unidad') = 'kg' and pruebas.col(11, 'comercio') = 'Mercado de la Esquina' and pruebas.col(11, 'unidad') = 'kg',
  'Tras el cierre, cada renglón conserva su tienda y su unidad');
select pruebas.ok(pruebas.col(10, 'movimiento_id') = pruebas.pm(1)::text, 'y quedó ligado al movimiento');
select pruebas.como_postgres();
select pruebas.ok(not exists (select 1 from public.fin_movimientos m where to_jsonb(m)::text ~* 'Bodega|Mercado de la Esquina|Súper (Uno|Dos|Tres)'),
  'El movimiento de Finanzas NO lleva la tienda (ni en la nota ni en ningún campo)');
select pruebas.ok(not exists (select 1 from public.bitacora b where b.detalle::text ~* 'Bodega|Mercado de la Esquina|Súper (Uno|Dos|Tres|de Alex)|Panader|Tienda de Alex|Tienda de Elena')
  and not exists (select 1 from public.bitacora b where b.tabla = 'ali_lista_simple'),
  'La bitácora NO guarda ninguna tienda');
select pruebas.como('ana@ejemplo.test');
select pruebas.falla_msg($$select public.ali_marcar_item_simple(pruebas.pi(10), 3100, 1500, null, 'Otra')$$, 'Ligado a Finanzas: tampoco cambia de tienda por «marcar»', '22023', 'El producto ya está comprado.');
select pruebas.falla($$select public.ali_regresar_item_simple('a9500000-0000-4000-8000-000000000010')$$, 'ni se regresa a pendiente para corregirla', '22023');
-- Anulación en Finanzas: el renglón se desliga y conserva su tienda y su unidad.
select pruebas.ok(pruebas.registrar('anulacion', current_setting('ps.gasto')::uuid, 'c5000000-0000-4000-8000-000000000002',
  current_setting('ps.total')::bigint, p_motivo => 'Se capturó mal (prueba)', p_anula => pruebas.pm(1)) is not null, 'Se anula el movimiento en Finanzas');
select pruebas.ok(pruebas.col(10, 'movimiento_id') is null and pruebas.col(10, 'comprado') = 'true', 'El renglón queda desligado y comprado');
select pruebas.ok(pruebas.col(10, 'comercio') = 'Bodega Sur' and pruebas.col(10, 'unidad') = 'kg' and pruebas.col(11, 'comercio') = 'Mercado de la Esquina',
  'y conserva su tienda y su unidad (la guardia del desligado las respeta)');
select pruebas.como_postgres();
select pruebas.falla($$update public.ali_lista_simple set comercio = 'Cambio a mano' where id = 'a9500000-0000-4000-8000-000000000010'$$, 'Desligado y comprado: la tienda sigue cerrada', '42501');
-- Defensa en profundidad de la guardia: un renglón ligado a un movimiento ANULADO (sin que el disparador de desligado haya corrido) solo puede
-- soltar el movimiento; soltarlo Y cambiar la tienda o la unidad se rechaza.
select pruebas.como('ana@ejemplo.test');
select pruebas.ok((pruebas.ag(16, 'Para anular', 'Tienda Z', 'kg', 1000) ->> 'comercio') = 'Tienda Z', 'Un producto más, con tienda y unidad');
select pruebas.ok((public.ali_marcar_item_simple(pruebas.pi(16)) ->> 'comprado') = 'true', 'comprado');
select pruebas.ok((pruebas.rl(pruebas.pm(2), array[pruebas.pi(16)], 1000) ->> 'productos') = '1', 'y cerrado en su propio movimiento (1000)');
select pruebas.como_postgres();
alter table public.fin_movimientos disable trigger ali8s_z_desligar;
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(pruebas.registrar('anulacion', current_setting('ps.gasto')::uuid, 'c5000000-0000-4000-8000-000000000002', 1000,
  p_motivo => 'Se capturó mal (prueba)', p_anula => pruebas.pm(2)) is not null, 'Se anula ese movimiento sin que el disparador desligue');
select pruebas.como_postgres();
select pruebas.ok(pruebas.col(16, 'movimiento_id') = pruebas.pm(2)::text, 'El renglón sigue ligado al movimiento anulado');
select pruebas.falla($$update public.ali_lista_simple set movimiento_id = null, comercio = 'Otra tienda' where id = pruebas.pi(16)$$, 'Soltar el movimiento Y cambiar la tienda: rechazado', '42501');
select pruebas.falla($$update public.ali_lista_simple set movimiento_id = null, unidad = 'g' where id = pruebas.pi(16)$$, 'Soltar el movimiento Y cambiar la unidad: rechazado', '42501');
select pruebas.falla($$update public.ali_lista_simple set movimiento_id = null, comercio = null where id = pruebas.pi(16)$$, 'Soltar el movimiento Y vaciar la tienda: rechazado', '42501');
select pruebas.ok(pruebas.afecta($$update public.ali_lista_simple set movimiento_id = null where id = pruebas.pi(16)$$) = 1, 'Solo soltar el movimiento anulado sí se permite');
select pruebas.ok(pruebas.col(16, 'comercio') = 'Tienda Z' and pruebas.col(16, 'unidad') = 'kg', 'y conserva su tienda y su unidad');
alter table public.fin_movimientos enable trigger ali8s_z_desligar;
select pruebas.falla($$update public.ali_lista_simple set comercio = 'Otra tienda' where id = pruebas.pi(11)$$, 'Un comprado desligado no cambia de tienda', '42501');

-- ---------------------------------------------------------------- rol por rol
-- Los renglones visibles para cada cuenta son los mismos de siempre; la tienda se ve donde se veía el precio.
select pruebas.como_postgres();
select pruebas.conectar_papa(true);
select set_config('ps.todos', pruebas.n_filas()::text, true);
select pruebas.como('alex@ejemplo.test');
select pruebas.ok((public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', pruebas.pi(30), 'Aceite de Alex', 1000, 5500, null, null, 'Súper de Alex', 'l') ->> 'comercio') = 'Súper de Alex',
  'La pareja agrega con tienda y unidad');
select pruebas.como('alex@ejemplo.test');
select pruebas.falla_msg($$select public.ali_editar_item_simple(pruebas.pi(10), p_comercio => 'Otra')$$, 'La pareja no edita un comprado de la dueña', '22023', 'Un producto comprado no se edita: regrésalo a pendiente primero.');
select pruebas.ok((public.ali_editar_item_simple(pruebas.pi(14), p_comercio => 'Tienda de Alex', p_unidad => 'caja') ->> 'comercio') = 'Tienda de Alex', 'La pareja edita la tienda y la unidad de un pendiente de la dueña');
select pruebas.ok((public.ali_marcar_item_simple(pruebas.pi(14), 4500, 2000, null, 'Tienda de Alex', 'caja') ->> 'comprado') = 'true', 'La pareja marca comprado con tienda y unidad');
select pruebas.igual(pruebas.cuenta($$select * from public.ali_lista_simple where comercio is not null$$) > 0, true, 'La pareja lee las tiendas');
select pruebas.igual(pruebas.cuenta($$select * from public.ali_lista_simple$$), pruebas.n_filas(), 'y ve las mismas filas que la dueña (toda la lista del hogar)');

select pruebas.como('carla@ejemplo.test');   -- familiar con Papá conectado: agrega y edita lo suyo; no marca
select pruebas.ok((public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', pruebas.pi(31), 'Pan de Carla', 1000, 2000, null, null, 'Panadería de Carla', 'pieza') ->> 'unidad') = 'pieza',
  'La familiar (con Papá conectado) agrega con tienda y unidad');
select pruebas.ok((public.ali_editar_item_simple(pruebas.pi(31), p_comercio => 'Panadería Dos') ->> 'comercio') = 'Panadería Dos', 'y edita la tienda de lo que agregó');
select pruebas.falla($$select public.ali_editar_item_simple('a9500000-0000-4000-8000-000000000014', p_comercio => 'No')$$, 'pero no la de lo que agregó otra persona', '42501');
select pruebas.falla($$select public.ali_editar_item_simple('a9500000-0000-4000-8000-000000000011', p_comercio => 'No')$$, 'ni de un comprado ajeno (la regla de rol va antes)', '42501');
select pruebas.falla($$select public.ali_marcar_item_simple('a9500000-0000-4000-8000-000000000031', 1, 1000, null, 'Tienda')$$, 'La familiar no marca comprado (ni siquiera lo suyo)', '42501');
select pruebas.ok(pruebas.cuenta($$select * from public.ali_lista_simple$$) = pruebas.n_filas(), 'Con Papá conectado la familiar ve lo mismo que antes (la lista del hogar)');
select pruebas.como_postgres();
select pruebas.conectar_papa(false);
select pruebas.como('carla@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.ali_lista_simple$$), 0, 'Con Papá DESCONECTADO la familiar no ve ni una fila (ni tienda ni unidad)');
select pruebas.falla($$select pruebas.ag(32, 'Algo', 'Tienda', 'kg')$$, 'ni agrega con tienda', '42501');
select pruebas.falla($$select public.ali_editar_item_simple('a9500000-0000-4000-8000-000000000031', p_comercio => 'Tienda')$$, 'ni edita lo suyo de antes', 'P0002');
select pruebas.falla($$select public.ali_marcar_item_simple('a9500000-0000-4000-8000-000000000031', p_comercio => 'Tienda')$$, 'ni marca', 'P0002');

select pruebas.como('diana@ejemplo.test');   -- cuidadora
select pruebas.igual(pruebas.cuenta($$select * from public.ali_lista_simple$$), 0, 'La cuidadora no ve filas (ni tienda ni unidad)');
select pruebas.falla($$select pruebas.ag(33, 'Algo', 'Tienda', 'kg')$$, 'ni agrega', '42501');
select pruebas.falla($$select public.ali_editar_item_simple('a9500000-0000-4000-8000-000000000010', p_comercio => 'Tienda')$$, 'ni edita', 'P0002');
select pruebas.falla($$select public.ali_marcar_item_simple('a9500000-0000-4000-8000-000000000010', p_comercio => 'Tienda')$$, 'ni marca', 'P0002');
select pruebas.como('casa@ejemplo.test');    -- tablet de la casa
select pruebas.igual(pruebas.cuenta($$select * from public.ali_lista_simple$$), 0, 'La cuenta Casa no ve filas');
select pruebas.falla($$select pruebas.ag(34, 'Algo', 'Tienda', 'kg')$$, 'ni agrega', '42501');
select pruebas.falla($$select public.ali_marcar_item_simple('a9500000-0000-4000-8000-000000000010', p_comercio => 'Tienda')$$, 'ni marca', 'P0002');
select pruebas.como('marta@ejemplo.test');   -- cuenta maestra: lee, no escribe
select pruebas.igual(pruebas.cuenta($$select * from public.ali_lista_simple$$), pruebas.n_filas(), 'La cuenta maestra lee la lista completa (como siempre)');
select pruebas.igual(pruebas.cuenta($$select comercio, unidad from public.ali_lista_simple where comercio is not null$$) > 0, true, 'y con ella la tienda y la unidad');
select pruebas.falla($$select pruebas.ag(35, 'Algo', 'Tienda', 'kg')$$, 'pero no agrega', '42501');
select pruebas.falla($$select public.ali_editar_item_simple('a9500000-0000-4000-8000-000000000014', p_comercio => 'Tienda')$$, 'ni edita', '42501');
select pruebas.falla($$select public.ali_marcar_item_simple('a9500000-0000-4000-8000-000000000014', p_comercio => 'Tienda')$$, 'ni marca', '42501');
select pruebas.como('elena@ejemplo.test');   -- dueña de OTRO hogar
select pruebas.igual(pruebas.cuenta($$select * from public.ali_lista_simple where hogar_id = 'b0000000-0000-4000-8000-000000000001'$$), 0, 'Elena no ve nada del hogar de Ana (ni tiendas)');
select pruebas.falla($$select pruebas.ag(36, 'Algo', 'Tienda', 'kg')$$, 'ni agrega en el hogar de Ana', '42501');
select pruebas.falla($$select public.ali_editar_item_simple('a9500000-0000-4000-8000-000000000014', p_comercio => 'Tienda')$$, 'ni edita un renglón de Ana', 'P0002');
select pruebas.falla($$select public.ali_marcar_item_simple('a9500000-0000-4000-8000-000000000014', p_comercio => 'Tienda')$$, 'ni marca uno de Ana', 'P0002');
select pruebas.ok((pruebas.ag(37, 'Frijol de Elena', 'Tienda de Elena', 'kg', 3000, 'b0000000-0000-4000-8000-000000000002') ->> 'comercio') = 'Tienda de Elena',
  'En SU hogar Elena sí agrega con tienda y unidad');
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.ali_lista_simple where comercio = 'Tienda de Elena'$$), 0, 'y Ana no ve esa tienda');
select pruebas.como('nuevo@ejemplo.test');  -- sin hogar
select pruebas.igual(pruebas.cuenta($$select * from public.ali_lista_simple$$), 0, 'Quien no tiene hogar no ve nada');
select pruebas.falla($$select pruebas.ag(38, 'Algo', 'Tienda', 'kg')$$, 'ni agrega', '42501');
select pruebas.como_anon();
select pruebas.falla($$select pruebas.ag(39, 'Algo', 'Tienda', 'kg')$$, 'anon no ejecuta agregar (permiso denegado)', '42501');
select pruebas.falla($$select public.ali_marcar_item_simple('a9500000-0000-4000-8000-000000000010', p_comercio => 'Tienda')$$, 'anon no ejecuta marcar', '42501');
select pruebas.falla($$select public.ali_editar_item_simple('a9500000-0000-4000-8000-000000000010', p_comercio => 'Tienda')$$, 'anon no ejecuta editar', '42501');
select pruebas.falla($$select comercio from public.ali_lista_simple$$, 'anon no lee la columna', '42501');
select pruebas.como_servicio();
select pruebas.falla($$select pruebas.ag(39, 'Algo', 'Tienda', 'kg')$$, 'service_role no ejecuta agregar', '42501');
select pruebas.falla($$select public.ali_marcar_item_simple('a9500000-0000-4000-8000-000000000010', p_comercio => 'Tienda')$$, 'ni marcar', '42501');
select pruebas.falla($$update public.ali_lista_simple set comercio = 'x'$$, 'ni escribe la tabla directo', '42501');
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$update public.ali_lista_simple set comercio = 'x' where id = 'a9500000-0000-4000-8000-000000000014'$$, 'La dueña tampoco escribe la columna directo (solo por las funciones)', '42501');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, comercio)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', date_trunc('week', now())::date, 'X', 1000, 'Tienda')$$, 'ni inserta directo con tienda', '42501');

-- Persona dada de baja: conserva lo que agregó (con su tienda), pierde el acceso.
select pruebas.como_postgres();
update public.membresias set activa = false, hasta = now() where persona_id = pruebas.id_persona('alex@ejemplo.test');
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.ali_lista_simple$$), 0, 'La pareja dada de baja no ve filas ni tiendas');
select pruebas.falla($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', gen_random_uuid(), 'Algo', 1000, null, null, null, 'Tienda', 'kg')$$, 'ni agrega con tienda', '42501');
select pruebas.falla($$select public.ali_editar_item_simple('a9500000-0000-4000-8000-000000000030', p_comercio => 'Tienda')$$, 'ni edita lo suyo de antes', 'P0002');
select pruebas.falla($$select public.ali_marcar_item_simple('a9500000-0000-4000-8000-000000000030', 1, 1000, null, 'Tienda')$$, 'ni marca', 'P0002');
select pruebas.falla($$select pruebas.ag(30, 'Aceite de Alex', 'Otra tienda')$$, 'ni «reintenta» el que agregó (el reintento también exige acceso)', '42501');
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(pruebas.col(30, 'comercio') = 'Súper de Alex' and pruebas.col(30, 'unidad') = 'l' and pruebas.cuenta($$select * from public.ali_lista_simple where id = 'a9500000-0000-4000-8000-000000000030'$$) = 1,
  'Lo que agregó se conserva con su tienda y la dueña lo sigue viendo');

-- ---------------------------------------------------------------- 20261176: manojo, bolsa y rollo (trece unidades)
select pruebas.como_postgres();
select pruebas.igual(
  (select count(*)::int from unnest(array['kg', 'g', 'l', 'ml', 'pieza', 'paquete', 'caja', 'botella', 'lata', 'docena', 'manojo', 'bolsa', 'rollo']) u
    where (public.ali8s_normalizar_unidad(u)) = u), 13, 'Las trece unidades del conjunto se aceptan tal cual');
select pruebas.ok((select pg_get_constraintdef(c.oid) ~ 'manojo' and pg_get_constraintdef(c.oid) ~ 'bolsa' and pg_get_constraintdef(c.oid) ~ 'rollo' and c.convalidated
                     from pg_constraint c where c.conname = 'ali_lista_simple_unidad_valida' and c.conrelid = 'public.ali_lista_simple'::regclass),
  'El CHECK de la tabla nombra manojo, bolsa y rollo y sigue validado');
select pruebas.ok((select p.prosrc ~ 'manojo' and p.prosrc ~ 'bolsa' and p.prosrc ~ 'rollo' from pg_proc p
                    where p.oid = 'public.ali8s_normalizar_unidad(text)'::regprocedure), 'El validador nombra manojo, bolsa y rollo');
select pruebas.igual(public.ali8s_normalizar_unidad(' MANOJO '), 'manojo', 'El validador recorta y pasa a minúsculas: " MANOJO " es manojo');
select pruebas.igual(public.ali8s_normalizar_unidad('Bolsa'), 'bolsa', 'Bolsa es bolsa');
select pruebas.falla_msg($$select public.ali8s_normalizar_unidad(chr(9) || 'ROLLO')$$, 'Un tabulador alrededor no se recorta (el validador solo quita espacios): se rechaza', '22023', 'La unidad debe ser kg, g, l, ml, pieza, paquete, caja, botella, lata, docena, manojo, bolsa o rollo.');
select pruebas.ok(not has_function_privilege('authenticated', 'public.ali8s_normalizar_unidad(text)', 'execute')
  and not has_function_privilege('anon', 'public.ali8s_normalizar_unidad(text)', 'execute')
  and not has_function_privilege('service_role', 'public.ali8s_normalizar_unidad(text)', 'execute'), 'El validador sigue interno tras reemplazarse');
select pruebas.como('ana@ejemplo.test');
-- Agregar, editar y marcar con las tres nuevas
select pruebas.ok((pruebas.ag(40, 'Cilantro', null, 'manojo') ->> 'unidad') = 'manojo' and pruebas.col(40, 'unidad') = 'manojo', 'Agregar con manojo: queda guardado');
select pruebas.ok((pruebas.ag(41, 'Arroz', null, ' Bolsa ') ->> 'unidad') = 'bolsa' and pruebas.col(41, 'unidad') = 'bolsa', 'Agregar con " Bolsa ": se guarda como bolsa');
select pruebas.ok((pruebas.ag(42, 'Papel', null, 'ROLLO') ->> 'unidad') = 'rollo' and pruebas.col(42, 'unidad') = 'rollo', 'Agregar con ROLLO: se guarda como rollo');
select pruebas.ok((public.ali_editar_item_simple(pruebas.pi(40), p_unidad => 'bolsa') ->> 'unidad') = 'bolsa', 'Editar: manojo pasa a bolsa');
select pruebas.ok((public.ali_editar_item_simple(pruebas.pi(40), p_unidad => 'Rollo') ->> 'unidad') = 'rollo', 'Editar: bolsa pasa a rollo (mayúscula inicial)');
select pruebas.ok((public.ali_editar_item_simple(pruebas.pi(40), p_unidad => 'manojo') ->> 'unidad') = 'manojo', 'Editar: rollo pasa a manojo');
select pruebas.ok((public.ali_marcar_item_simple(pruebas.pi(41), 2500, 1000, null, 'Mercado', 'rollo') ->> 'unidad') = 'rollo' and pruebas.col(41, 'unidad') = 'rollo',
  'Marcar comprado con la unidad real del ticket (rollo)');
select pruebas.ok((public.ali_marcar_item_simple(pruebas.pi(42), 1800, 1000, null, null, ' BOLSA ') ->> 'unidad') = 'bolsa' and pruebas.col(42, 'unidad') = 'bolsa',
  'Marcar con " BOLSA ": queda bolsa');
select pruebas.ok((public.ali_marcar_item_simple(pruebas.pi(42), 1800, 1000, null, null, 'bolsa') ->> 'ya_estaba') = 'true', 'El reintento del marcar con bolsa es idempotente');
select pruebas.falla_msg($$select public.ali_marcar_item_simple('a9500000-0000-4000-8000-000000000042', p_unidad => 'manojo')$$,
  'marcar otra vez con OTRA unidad nueva: conflicto', '22023', 'El producto ya está comprado.');
select pruebas.ok(pruebas.col(42, 'unidad') = 'bolsa', 'y el comprado no cambió de unidad');
select pruebas.ok(pruebas.cuenta($$select * from public.ali_lista_simple where unidad in ('manojo', 'bolsa', 'rollo')$$) = 3, 'La dueña lee las tres filas con unidades nuevas');
-- Variantes fuera del conjunto: mismo código y mismo mensaje fijo (agregar, editar y marcar), sin eco de lo escrito
select pruebas.falla_msg($$select pruebas.ag(43, 'X', null, 'manojos')$$, 'agregar: «manojos» (plural) se rechaza', '22023', 'La unidad debe ser kg, g, l, ml, pieza, paquete, caja, botella, lata, docena, manojo, bolsa o rollo.');
select pruebas.falla_msg($$select pruebas.ag(43, 'X', null, 'Rollo!')$$, 'agregar: «Rollo!» se rechaza', '22023', 'La unidad debe ser kg, g, l, ml, pieza, paquete, caja, botella, lata, docena, manojo, bolsa o rollo.');
select pruebas.falla_msg($$select pruebas.ag(43, 'X', null, 'bolsas')$$, 'agregar: «bolsas» se rechaza', '22023', 'La unidad debe ser kg, g, l, ml, pieza, paquete, caja, botella, lata, docena, manojo, bolsa o rollo.');
select pruebas.falla_msg($$select pruebas.ag(43, 'X', null, 'rollos')$$, 'agregar: «rollos» se rechaza', '22023', 'La unidad debe ser kg, g, l, ml, pieza, paquete, caja, botella, lata, docena, manojo, bolsa o rollo.');
select pruebas.falla_msg($$select pruebas.ag(43, 'X', null, 'man ojo')$$, 'agregar: «man ojo» (espacio en medio) se rechaza', '22023', 'La unidad debe ser kg, g, l, ml, pieza, paquete, caja, botella, lata, docena, manojo, bolsa o rollo.');
select pruebas.falla_msg($$select pruebas.ag(43, 'X', null, 'bolsa;')$$, 'agregar: «bolsa;» se rechaza', '22023', 'La unidad debe ser kg, g, l, ml, pieza, paquete, caja, botella, lata, docena, manojo, bolsa o rollo.');
select pruebas.falla_msg($$select pruebas.ag(43, 'X', null, 'manojo' || chr(8203))$$, 'agregar: «manojo» con espacio de ancho cero se rechaza', '22023', 'La unidad debe ser kg, g, l, ml, pieza, paquete, caja, botella, lata, docena, manojo, bolsa o rollo.');
select pruebas.falla_msg($$select public.ali_editar_item_simple(pruebas.pi(40), p_unidad => 'manojos')$$, 'editar: «manojos» se rechaza', '22023', 'La unidad debe ser kg, g, l, ml, pieza, paquete, caja, botella, lata, docena, manojo, bolsa o rollo.');
select pruebas.falla_msg($$select public.ali_editar_item_simple(pruebas.pi(40), p_unidad => 'Rollo!')$$, 'editar: «Rollo!» se rechaza', '22023', 'La unidad debe ser kg, g, l, ml, pieza, paquete, caja, botella, lata, docena, manojo, bolsa o rollo.');
select pruebas.falla_msg($$select public.ali_marcar_item_simple(pruebas.pi(40), p_unidad => 'bolsas')$$, 'marcar: «bolsas» se rechaza', '22023', 'La unidad debe ser kg, g, l, ml, pieza, paquete, caja, botella, lata, docena, manojo, bolsa o rollo.');
select pruebas.falla_msg($$select public.ali_marcar_item_simple(pruebas.pi(40), p_unidad => 'Rollo!')$$, 'marcar: «Rollo!» se rechaza', '22023', 'La unidad debe ser kg, g, l, ml, pieza, paquete, caja, botella, lata, docena, manojo, bolsa o rollo.');
select pruebas.ok(pruebas.col(40, 'unidad') = 'manojo' and pruebas.col(40, 'comprado') = 'false' and pruebas.col(43, 'id') is null, 'Tras los rechazos nada cambió y no quedó el renglón 43');
-- La regla de la tabla (escritura directa de postgres): las tres pasan; las variantes no
select pruebas.como_postgres();
with i as (
  insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, unidad, agregado_por)
  select gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', date_trunc('week', now())::date, 'Directo ' || u, 1000, u, pruebas.id_persona('ana@ejemplo.test')
    from unnest(array['manojo', 'bolsa', 'rollo']) u returning 1)
select pruebas.ok((select count(*) = 3 from i), 'CHECK de la tabla: manojo, bolsa y rollo entran por escritura directa');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, unidad, agregado_por)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', date_trunc('week', now())::date, 'X', 1000, 'manojos', pruebas.id_persona('ana@ejemplo.test'))$$,
  'CHECK de la tabla: «manojos» no entra', '23514');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, unidad, agregado_por)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', date_trunc('week', now())::date, 'X', 1000, 'Rollo', pruebas.id_persona('ana@ejemplo.test'))$$,
  'CHECK de la tabla: «Rollo» con mayúscula no entra (el servidor guarda en minúsculas)', '23514');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, unidad, agregado_por)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', date_trunc('week', now())::date, 'X', 1000, 'bolsa ', pruebas.id_persona('ana@ejemplo.test'))$$,
  'CHECK de la tabla: «bolsa » con espacio no entra', '23514');
select pruebas.como('ana@ejemplo.test');

rollback;
