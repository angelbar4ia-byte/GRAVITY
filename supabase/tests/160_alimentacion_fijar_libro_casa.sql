-- La pareja también fija el libro de la casa y el cierre usa el único libro compartido
-- (migración 20261174000000_alimentacion_fijar_libro_casa.sql: ali_fijar_libro_casa, ali_libro_casa_unico y ali_registrar_lote_simple).
-- Cuentas del seed: Ana dueña, Alex pareja (miembro del libro de la casa), Carla familiar, Diana cuidadora, Casa («Hogar», tablet pública),
-- Marta maestra (cuenta maestra), Elena dueña de OTRO hogar, «nuevo» sin hogar. Paty (pareja que NO es miembro del libro de la casa) se crea aquí.
-- Libro de la casa f100…01 (compartido, Ana y Alex), Papá f100…02 (representado). Cifras en centavos, todo inventado.
begin;

-- ------------------------------------------------------------------- ayudantes (se deshacen con el rollback)
create function pruebas.pi(p_n int) returns uuid language sql immutable
as $$ select ('a9000000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid $$;      -- renglón n
create function pruebas.pm(p_n int) returns uuid language sql immutable
as $$ select ('a9100000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid $$;      -- movimiento n

-- Fija el libro con la función (hogar 1 por omisión).
create function pruebas.fl(p_libro uuid, p_hogar uuid default 'b0000000-0000-4000-8000-000000000001')
returns jsonb language sql
as $$ select public.ali_fijar_libro_casa(p_hogar, p_libro) $$;

-- Cierra el lote con la función (hogar 1, cuenta c5…02 por omisión).
create function pruebas.rl(p_mov uuid, p_ids uuid[], p_cuenta uuid default 'c5000000-0000-4000-8000-000000000002',
                           p_esperado bigint default null)
returns jsonb language sql
as $$ select public.ali_registrar_lote_simple('b0000000-0000-4000-8000-000000000001', p_mov, p_cuenta, p_ids, null, null, p_esperado) $$;

-- Como postgres, sin depender de la RLS: el libro guardado (nulo si no hay fila), cuántas filas hay y quién lo guardó.
create function pruebas.libro_guardado(p_hogar uuid default 'b0000000-0000-4000-8000-000000000001')
returns uuid language sql security definer set search_path = ''
as $$ select libro_casa_id from public.ali_ajustes where hogar_id = p_hogar $$;
create function pruebas.filas_ajustes() returns integer language sql security definer set search_path = ''
as $$ select count(*)::int from public.ali_ajustes $$;
create function pruebas.guardado_por(p_hogar uuid default 'b0000000-0000-4000-8000-000000000001')
returns uuid language sql security definer set search_path = ''
as $$ select actualizado_por from public.ali_ajustes where hogar_id = p_hogar $$;
create function pruebas.guardado_en(p_hogar uuid default 'b0000000-0000-4000-8000-000000000001')
returns timestamptz language sql security definer set search_path = ''
as $$ select actualizado_en from public.ali_ajustes where hogar_id = p_hogar $$;
create function pruebas.restos(p_mov uuid) returns integer language sql security definer set search_path = ''
as $$ select (select count(*) from public.fin_movimientos where id = p_mov)::int
          + (select count(*) from public.ali_lista_simple where movimiento_id = p_mov)::int $$;
create function pruebas.n_gastos() returns integer language sql security definer set search_path = ''
as $$ select count(*)::int from public.fin_movimientos where tipo = 'gasto' $$;
create function pruebas.n_ligados() returns integer language sql security definer set search_path = ''
as $$ select count(*)::int from public.ali_lista_simple where movimiento_id is not null $$;

-- Exige error con ese código Y esa clave en el mensaje (el contrato estable que traduce la app).
create function pruebas.falla_clave(p_sql text, p_desc text, p_estado text, p_clave text) returns void
language plpgsql
as $$
declare
  v_estado text; v_mensaje text; v_hint text;
begin
  begin
    execute p_sql;
  exception when others then
    get stacked diagnostics v_estado = returned_sqlstate, v_mensaje = message_text, v_hint = pg_exception_hint;
  end;
  if v_estado is null then
    raise exception 'FALLA: % (se esperaba un error y no lo hubo)', p_desc;
  end if;
  if v_estado <> p_estado or v_mensaje <> p_clave then
    raise exception 'FALLA: % (error % "%"; se esperaba % "%")', p_desc, v_estado, v_mensaje, p_estado, p_clave;
  end if;
  if v_hint ~ '[0-9]|\$' then
    raise exception 'FALLA: % (la ayuda del error lleva cifras o dinero: %)', p_desc, v_hint;
  end if;
  raise notice 'ok - % [% %]', p_desc, v_estado, v_mensaje;
end
$$;

grant execute on all functions in schema pruebas to anon, authenticated, service_role;

-- ---------------------------------------------------------------- estructura y privilegios (como postgres)
select pruebas.como_postgres();
select pruebas.ok(has_function_privilege('authenticated', 'public.ali_fijar_libro_casa(uuid, uuid)', 'execute')
  and not has_function_privilege('anon', 'public.ali_fijar_libro_casa(uuid, uuid)', 'execute')
  and not has_function_privilege('service_role', 'public.ali_fijar_libro_casa(uuid, uuid)', 'execute'),
  'ali_fijar_libro_casa: authenticated sí; anon y service_role no');
select pruebas.ok(not exists (select 1 from pg_proc p, aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
                               where p.oid = 'public.ali_fijar_libro_casa(uuid, uuid)'::regprocedure and a.grantee = 0),
  'y tampoco está concedida a PUBLIC');
select pruebas.ok(has_function_privilege('authenticated', 'public.ali_libro_casa_unico(uuid)', 'execute')
  and not has_function_privilege('anon', 'public.ali_libro_casa_unico(uuid)', 'execute')
  and not has_function_privilege('service_role', 'public.ali_libro_casa_unico(uuid)', 'execute')
  and not exists (select 1 from pg_proc p, aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
                   where p.oid = 'public.ali_libro_casa_unico(uuid)'::regprocedure and a.grantee = 0),
  'ali_libro_casa_unico (auxiliar): authenticated sí; anon, service_role y PUBLIC no');
select pruebas.ok((select p.prosecdef and p.proconfig @> array['search_path=""'] from pg_proc p where p.oid = 'public.ali_fijar_libro_casa(uuid, uuid)'::regprocedure),
  'ali_fijar_libro_casa es SECURITY DEFINER con search_path vacío');
select pruebas.ok((select p.prosecdef and p.proconfig @> array['search_path=""'] from pg_proc p where p.oid = 'public.ali_libro_casa_unico(uuid)'::regprocedure),
  'ali_libro_casa_unico es SECURITY DEFINER con search_path vacío');
select pruebas.igual(
  (select p.proargnames::text from pg_proc p where p.oid = 'public.ali_fijar_libro_casa(uuid, uuid)'::regprocedure),
  '{p_hogar_id,p_libro_id}', 'Los nombres de los parámetros son el contrato (la cola manda el cuerpo tal cual)');
select pruebas.ok(not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname in ('ali_fijar_libro_casa', 'ali_libro_casa_unico', 'ali_registrar_lote_simple')
      and p.oid not in ('public.ali_fijar_libro_casa(uuid, uuid)'::regprocedure, 'public.ali_libro_casa_unico(uuid)'::regprocedure,
                        'public.ali_registrar_lote_simple(uuid, uuid, uuid, uuid[], text, date, bigint)'::regprocedure)),
  'Una sola firma de cada función (sin sobrecargas; ali_registrar_lote_simple conserva la suya)');
select pruebas.ok(not (select p.prosecdef from pg_proc p where p.oid = 'public.ali_registrar_lote_simple(uuid, uuid, uuid, uuid[], text, date, bigint)'::regprocedure)
  and has_function_privilege('authenticated', 'public.ali_registrar_lote_simple(uuid, uuid, uuid, uuid[], text, date, bigint)', 'execute')
  and not has_function_privilege('anon', 'public.ali_registrar_lote_simple(uuid, uuid, uuid, uuid[], text, date, bigint)', 'execute')
  and not has_function_privilege('service_role', 'public.ali_registrar_lote_simple(uuid, uuid, uuid, uuid[], text, date, bigint)', 'execute'),
  'ali_registrar_lote_simple sigue siendo SECURITY INVOKER, con authenticated sí y anon y service_role no');
select pruebas.igual(
  (select p.proargnames::text from pg_proc p where p.oid = 'public.ali_registrar_lote_simple(uuid, uuid, uuid, uuid[], text, date, bigint)'::regprocedure),
  '{p_hogar_id,p_movimiento_id,p_cuenta_origen_id,p_ids,p_nota,p_fecha,p_monto_esperado}', 'y los mismos nombres de parámetros');
select pruebas.ok(exists (select 1 from pg_proc p where p.oid = 'public.ali_vincular_lote_simple(uuid, uuid, uuid[])'::regprocedure and p.prosecdef)
  and has_function_privilege('authenticated', 'public.ali_vincular_lote_simple(uuid, uuid, uuid[])', 'execute'),
  'ali_vincular_lote_simple no cambió');
select pruebas.ok((select p.prosrc !~ 'raise exception[^;]*(format\(|\|\|)' from pg_proc p
                    where p.oid = 'public.ali_fijar_libro_casa(uuid, uuid)'::regprocedure),
  'Ningún mensaje de error de ali_fijar_libro_casa se arma con datos (ni format ni concatenación)');
-- La escritura directa a ali_ajustes NO se amplió: la política sigue siendo la de Fase 7 (solo el dueño).
select pruebas.igual((select count(*)::int from pg_policies where schemaname = 'public' and tablename = 'ali_ajustes'), 3,
  'ali_ajustes conserva sus tres políticas (leer, agregar, editar): no se agregó ninguna ni se tocó la de escritura');
select pruebas.ok(not has_table_privilege('service_role', 'public.ali_ajustes', 'insert') and not has_table_privilege('anon', 'public.ali_ajustes', 'select'),
  'ali_ajustes: sin privilegios para service_role (escritura) ni anon (lectura)');

-- ---------------------------------------------------------------- fixtures (como postgres)
select pruebas.igual(pruebas.filas_ajustes(), 0, 'Arranque: el seed no trae ajustes de Alimentación (nadie ha elegido el libro)');
select pruebas.igual((select count(*)::int from public.fin_libros where hogar_id = 'b0000000-0000-4000-8000-000000000001' and tipo = 'compartido' and activo), 1,
  'El hogar de Ana tiene UN solo libro compartido activo (el de la casa) y uno de Papá (representado)');
-- Paty: otra pareja del hogar que NO es miembro del libro de la casa.
select pruebas.nuevo_adulto('paty@ejemplo.test', 'Paty de la prueba');
-- Un segundo libro compartido del hogar de Ana (activo), uno inactivo, y un libro compartido del hogar de Elena.
insert into public.fin_libros (id, hogar_id, nombre, tipo) values
  ('a9300000-0000-4000-8000-000000000001', 'b0000000-0000-4000-8000-000000000001', 'Otro compartido (prueba)', 'compartido'),
  ('a9300000-0000-4000-8000-000000000002', 'b0000000-0000-4000-8000-000000000002', 'Compartido de Elena (prueba)', 'compartido');
insert into public.fin_libros (id, hogar_id, nombre, tipo, activo) values
  ('a9300000-0000-4000-8000-000000000003', 'b0000000-0000-4000-8000-000000000001', 'Compartido inactivo (prueba)', 'compartido', false);
select set_config('ps.otro', 'a9300000-0000-4000-8000-000000000001', true);
select set_config('ps.elena', 'a9300000-0000-4000-8000-000000000002', true);
select set_config('ps.inactivo', 'a9300000-0000-4000-8000-000000000003', true);
select set_config('ps.casa', 'f1000000-0000-4000-8000-000000000001', true);
select set_config('ps.papa', 'f1000000-0000-4000-8000-000000000002', true);
select set_config('ps.personal_ana', pruebas.libro_personal('ana@ejemplo.test')::text, true);
select set_config('ps.personal_alex', pruebas.libro_personal('alex@ejemplo.test')::text, true);
select set_config('ps.personal_elena', pruebas.libro_personal('elena@ejemplo.test')::text, true);
-- Con el segundo libro hay DOS compartidos activos: el «único» no existe todavía. Se desactiva para la sección del libro único.
update public.fin_libros set activo = false where id = 'a9300000-0000-4000-8000-000000000001';
select pruebas.igual((select count(*)::int from public.fin_libros where hogar_id = 'b0000000-0000-4000-8000-000000000001' and tipo = 'compartido' and activo), 1,
  'Con el segundo libro desactivado vuelve a haber UN solo compartido activo en el hogar de Ana');

-- ---------------------------------------------------------------- ali_libro_casa_unico: quién contesta
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(public.ali_libro_casa_unico('b0000000-0000-4000-8000-000000000001'), current_setting('ps.casa')::uuid, 'La dueña ve cuál es el único libro compartido');
select pruebas.igual(public.ali_libro_casa_unico('b0000000-0000-4000-8000-000000000002'), null::uuid, 'pero no el de otro hogar (nulo)');
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(public.ali_libro_casa_unico('b0000000-0000-4000-8000-000000000001'), current_setting('ps.casa')::uuid, 'La pareja también');
select pruebas.como('paty@ejemplo.test');
select pruebas.igual(public.ali_libro_casa_unico('b0000000-0000-4000-8000-000000000001'), current_setting('ps.casa')::uuid,
  'Una pareja que no es miembro del libro también lo resuelve (cuenta todos los del hogar, no solo los que ve)');
select pruebas.igual((select count(*)::int from public.fin_libros where id = current_setting('ps.casa')::uuid), 0, 'aunque la RLS no le deja ver ese libro');
select pruebas.como('carla@ejemplo.test');
select pruebas.igual(public.ali_libro_casa_unico('b0000000-0000-4000-8000-000000000001'), null::uuid, 'La familiar no lo resuelve (nulo)');
select pruebas.como('diana@ejemplo.test');
select pruebas.igual(public.ali_libro_casa_unico('b0000000-0000-4000-8000-000000000001'), null::uuid, 'La cuidadora tampoco');
select pruebas.como('casa@ejemplo.test');
select pruebas.igual(public.ali_libro_casa_unico('b0000000-0000-4000-8000-000000000001'), null::uuid, 'ni la cuenta Casa');
select pruebas.como('marta@ejemplo.test');
select pruebas.igual(public.ali_libro_casa_unico('b0000000-0000-4000-8000-000000000001'), null::uuid, 'ni la cuenta maestra');
select pruebas.como('elena@ejemplo.test');
select pruebas.igual(public.ali_libro_casa_unico('b0000000-0000-4000-8000-000000000001'), null::uuid, 'ni Elena (otro hogar) sobre el hogar de Ana');
select pruebas.igual(public.ali_libro_casa_unico('b0000000-0000-4000-8000-000000000002'), current_setting('ps.elena')::uuid, 'pero sí sobre el suyo');
select pruebas.como('nuevo@ejemplo.test');
select pruebas.igual(public.ali_libro_casa_unico('b0000000-0000-4000-8000-000000000001'), null::uuid, 'ni quien no tiene hogar');
select pruebas.como_anon();
select pruebas.falla($$select public.ali_libro_casa_unico('b0000000-0000-4000-8000-000000000001')$$, 'anon no ejecuta el auxiliar', '42501');
select pruebas.como_servicio();
select pruebas.falla($$select public.ali_libro_casa_unico('b0000000-0000-4000-8000-000000000001')$$, 'service_role tampoco', '42501');

-- ---------------------------------------------------------------- la dueña fija el libro
select pruebas.como('ana@ejemplo.test');
select pruebas.ok((pruebas.fl(current_setting('ps.casa')::uuid) ->> 'ya_estaba') = 'false', 'Ana (dueña) fija el libro de la casa');
select pruebas.ok((pruebas.fl(current_setting('ps.casa')::uuid) ->> 'ya_estaba') = 'true', 'Repetirlo da ya_estaba = true');
select pruebas.como_postgres();
select pruebas.igual(pruebas.libro_guardado(), current_setting('ps.casa')::uuid, 'Quedó guardado');
select pruebas.igual(pruebas.guardado_por(), pruebas.id_persona('ana@ejemplo.test'), 'con Ana como quien lo guardó');
select pruebas.igual(pruebas.filas_ajustes(), 1, 'y es una sola fila');
select set_config('ps.t0', pruebas.guardado_en()::text, true);
select pg_sleep(0.05);
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(((pruebas.fl(current_setting('ps.casa')::uuid)) ->> 'libro_casa_id')::uuid = current_setting('ps.casa')::uuid, 'El resultado trae el libro');
select pruebas.como_postgres();
select pruebas.ok(pruebas.guardado_en()::text = current_setting('ps.t0'), 'Repetir lo mismo NO escribe nada (idempotente: no se mueve actualizado_en)');
delete from public.ali_ajustes;

-- ---------------------------------------------------------------- la pareja fija el libro (lo que antes no podía)
select pruebas.como('alex@ejemplo.test');
select pruebas.ok((pruebas.fl(current_setting('ps.casa')::uuid) ->> 'ya_estaba') = 'false', 'Alex (pareja) fija el libro de la casa');
select pruebas.ok((pruebas.fl(current_setting('ps.casa')::uuid) ->> 'ya_estaba') = 'true', 'Repetirlo da ya_estaba = true');
select pruebas.como_postgres();
select pruebas.igual(pruebas.libro_guardado(), current_setting('ps.casa')::uuid, 'Quedó guardado');
select pruebas.igual(pruebas.guardado_por(), pruebas.id_persona('alex@ejemplo.test'), 'con Alex como quien lo guardó');
select pruebas.igual(pruebas.filas_ajustes(), 1, 'y es una sola fila');
-- La pareja no puede escribir ali_ajustes DIRECTO (la política de Fase 7 no cambió): solo por la función.
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.ali_ajustes set libro_casa_id = libro_casa_id where hogar_id = 'b0000000-0000-4000-8000-000000000001'$$), 0,
  'La escritura DIRECTA de la pareja sigue sin pasar (0 filas): la política de Fase 7 es la misma');
select pruebas.como_postgres();
delete from public.ali_ajustes;
select pruebas.como('alex@ejemplo.test');
select pruebas.falla($$insert into public.ali_ajustes (hogar_id, libro_casa_id) values ('b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001')$$,
  'y el INSERT directo de la pareja tampoco (solo el dueño escribe directo)', '42501');
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.afecta($$insert into public.ali_ajustes (hogar_id, libro_casa_id) values ('b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001')$$), 1,
  'mientras que el dueño sí escribe directo, como siempre');
-- Cambiar el libro ya elegido (la pareja y el dueño pueden; hay un segundo libro compartido activo).
select pruebas.como_postgres();
update public.fin_libros set activo = true where id = current_setting('ps.otro')::uuid;
select pruebas.como('alex@ejemplo.test');
select pruebas.ok((pruebas.fl(current_setting('ps.otro')::uuid) ->> 'ya_estaba') = 'false', 'Alex cambia el libro ya elegido por otro compartido del hogar');
select pruebas.como_postgres();
select pruebas.igual(pruebas.libro_guardado(), current_setting('ps.otro')::uuid, 'Quedó el nuevo');
select pruebas.como('ana@ejemplo.test');
select pruebas.ok((pruebas.fl(current_setting('ps.casa')::uuid) ->> 'ya_estaba') = 'false', 'y Ana lo vuelve a cambiar');
select pruebas.como_postgres();
select pruebas.igual(pruebas.libro_guardado(), current_setting('ps.casa')::uuid, 'Quedó el de la casa');
select pruebas.igual(pruebas.guardado_por(), pruebas.id_persona('ana@ejemplo.test'), 'con Ana como quien lo guardó');
select pruebas.igual(pruebas.filas_ajustes(), 1, 'siempre una sola fila');

-- Paty (pareja que no es miembro del libro) también lo fija: el libro de la casa es del hogar, no de ella.
select pruebas.como_postgres();
delete from public.ali_ajustes;
select pruebas.como('paty@ejemplo.test');
select pruebas.ok((pruebas.fl(current_setting('ps.casa')::uuid) ->> 'ya_estaba') = 'false', 'Paty (pareja que no es miembro del libro) lo fija por la función');
select pruebas.como_postgres();
select pruebas.igual(pruebas.libro_guardado(), current_setting('ps.casa')::uuid, 'Quedó guardado');
select pruebas.igual(pruebas.guardado_por(), pruebas.id_persona('paty@ejemplo.test'), 'con Paty como quien lo guardó');
delete from public.ali_ajustes;

-- ---------------------------------------------------------------- libros que NO valen (22023) y nada cambia
select pruebas.como_postgres();
insert into public.ali_ajustes (hogar_id, libro_casa_id) values ('b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001');
select pruebas.como('alex@ejemplo.test');
select pruebas.falla($$select pruebas.fl(current_setting('ps.personal_alex')::uuid)$$, 'Su libro PERSONAL no vale', '22023');
select pruebas.falla($$select pruebas.fl(current_setting('ps.personal_ana')::uuid)$$, 'ni el personal de la dueña', '22023');
select pruebas.falla($$select pruebas.fl(current_setting('ps.papa')::uuid)$$, 'ni el libro representado de Papá', '22023');
select pruebas.falla($$select pruebas.fl(current_setting('ps.elena')::uuid)$$, 'ni un libro compartido de OTRO hogar', '22023');
select pruebas.falla($$select pruebas.fl(current_setting('ps.personal_elena')::uuid)$$, 'ni el personal de otro hogar', '22023');
select pruebas.falla($$select pruebas.fl(current_setting('ps.inactivo')::uuid)$$, 'ni un compartido inactivo', '22023');
select pruebas.falla($$select pruebas.fl(gen_random_uuid())$$, 'ni un id inventado', '22023');
select pruebas.falla($$select pruebas.fl(null)$$, 'ni nulo (por aquí no se quita el libro)', '22023');
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$select pruebas.fl(current_setting('ps.personal_ana')::uuid)$$, 'La dueña tampoco puede con un libro personal', '22023');
select pruebas.falla($$select pruebas.fl(current_setting('ps.papa')::uuid)$$, 'ni con el de Papá', '22023');
select pruebas.falla_clave($$select pruebas.fl(current_setting('ps.elena')::uuid)$$, 'El mensaje es fijo, sin ids ni nombres', '22023',
  'El libro de la casa debe ser un libro compartido activo del hogar.');
select pruebas.falla($$select pruebas.fl(current_setting('ps.casa')::uuid, null)$$, 'Sin hogar: 42501', '42501');
select pruebas.como_postgres();
select pruebas.igual(pruebas.libro_guardado(), current_setting('ps.casa')::uuid, 'Ningún rechazo cambió el libro guardado');
select pruebas.igual(pruebas.filas_ajustes(), 1, 'ni agregó filas');
delete from public.ali_ajustes;

-- ---------------------------------------------------------------- otro hogar: aislamiento en los dos sentidos
select pruebas.como('elena@ejemplo.test');
select pruebas.falla($$select pruebas.fl(current_setting('ps.casa')::uuid)$$, 'Elena no fija el libro del hogar de Ana', '42501');
select pruebas.falla($$select pruebas.fl(current_setting('ps.elena')::uuid)$$, 'ni con un libro de SU hogar sobre el hogar de Ana', '42501');
select pruebas.falla($$select pruebas.fl(current_setting('ps.casa')::uuid, 'b0000000-0000-4000-8000-000000000002')$$,
  'Con SU hogar, el libro de la casa de Ana no vale (es de otro hogar)', '22023');
select pruebas.ok((pruebas.fl(current_setting('ps.elena')::uuid, 'b0000000-0000-4000-8000-000000000002') ->> 'ya_estaba') = 'false', 'Elena fija el libro compartido de SU hogar');
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$select pruebas.fl(current_setting('ps.elena')::uuid, 'b0000000-0000-4000-8000-000000000002')$$, 'Ana no fija el libro del hogar de Elena', '42501');
select pruebas.como_postgres();
select pruebas.igual(pruebas.libro_guardado('b0000000-0000-4000-8000-000000000002'), current_setting('ps.elena')::uuid, 'El libro de Elena quedó en su hogar');
select pruebas.igual(pruebas.libro_guardado(), null::uuid, 'y el hogar de Ana sigue sin libro');
delete from public.ali_ajustes;

-- ---------------------------------------------------------------- ataques: cada cuenta, con el estado antes y después
select pruebas.como_postgres();
update public.fin_libros set activo = false where id = current_setting('ps.otro')::uuid;
insert into public.ali_ajustes (hogar_id, libro_casa_id) values ('b0000000-0000-4000-8000-000000000002', current_setting('ps.elena')::uuid);
select set_config('ps.t1', pruebas.guardado_en('b0000000-0000-4000-8000-000000000002')::text, true);
-- hogar de Ana SIN libro elegido: nadie de los que siguen puede dejarlo fijado
select pruebas.como('carla@ejemplo.test');
select pruebas.falla($$select pruebas.fl(current_setting('ps.casa')::uuid)$$, 'La familiar (Papá desconectado) no fija el libro', '42501');
select pruebas.como_postgres();
insert into public.hogar_conexion_papa (hogar_id, conectado) values ('b0000000-0000-4000-8000-000000000001', true);
select pruebas.como('carla@ejemplo.test');
select pruebas.falla($$select pruebas.fl(current_setting('ps.casa')::uuid)$$, 'La familiar con Papá conectado tampoco', '42501');
select pruebas.como_postgres();
update public.hogar_conexion_papa set conectado = false where hogar_id = 'b0000000-0000-4000-8000-000000000001';
select pruebas.como('casa@ejemplo.test');
select pruebas.falla($$select pruebas.fl(current_setting('ps.casa')::uuid)$$, 'La cuenta Casa (tablet pública) no fija el libro', '42501');
select pruebas.como('diana@ejemplo.test');
select pruebas.falla($$select pruebas.fl(current_setting('ps.casa')::uuid)$$, 'La cuidadora no fija el libro', '42501');
select pruebas.como('marta@ejemplo.test');
select pruebas.falla($$select pruebas.fl(current_setting('ps.casa')::uuid)$$, 'La cuenta maestra no fija el libro (solo lectura)', '42501');
select pruebas.como('nuevo@ejemplo.test');
select pruebas.falla($$select pruebas.fl(current_setting('ps.casa')::uuid)$$, 'Quien no tiene hogar no fija el libro', '42501');
select pruebas.como_anon();
select pruebas.falla($$select pruebas.fl(current_setting('ps.casa')::uuid)$$, 'anon no ejecuta la función', '42501');
select pruebas.como_anon(pruebas.id_usuario('ana@ejemplo.test'));
select pruebas.falla($$select pruebas.fl(current_setting('ps.casa')::uuid)$$, 'anon con el sub de Ana tampoco', '42501');
select pruebas.como_servicio();
select pruebas.falla($$select pruebas.fl(current_setting('ps.casa')::uuid)$$, 'service_role no ejecuta la función', '42501');
select pruebas.como_postgres();
select set_config('role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '', true);
select set_config('request.jwt.claims', json_build_object('role', 'authenticated')::text, true);
select pruebas.falla($$select pruebas.fl(current_setting('ps.casa')::uuid)$$, 'authenticated sin persona (sin sub): 42501', '42501');
-- Dada de baja: la pareja (Alex) sale del hogar
select pruebas.como_postgres();
update public.membresias set activa = false, hasta = now() where persona_id = pruebas.id_persona('alex@ejemplo.test');
select pruebas.como('alex@ejemplo.test');
select pruebas.falla($$select pruebas.fl(current_setting('ps.casa')::uuid)$$, 'La pareja dada de baja no fija el libro', '42501');
select pruebas.como_postgres();
update public.membresias set activa = true, hasta = null where persona_id = pruebas.id_persona('alex@ejemplo.test');
select pruebas.igual(pruebas.libro_guardado(), null::uuid, 'Ningún ataque dejó un libro fijado en el hogar de Ana');
select pruebas.igual(pruebas.filas_ajustes(), 1, 'ni una fila nueva (solo la de Elena que se puso de fixture)');
select pruebas.ok(pruebas.guardado_en('b0000000-0000-4000-8000-000000000002')::text = current_setting('ps.t1'), 'y la fila de Elena no se movió');
delete from public.ali_ajustes;

-- ---------------------------------------------------------------- el cierre de la compra (ali_registrar_lote_simple)
select pruebas.como_postgres();
select set_config('ps.hoy', ((now() at time zone 'America/Mexico_City')::date)::text, true);
select pruebas.como('ana@ejemplo.test');
select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', pruebas.pi(n), nm, 1000, p)
  from (values (1, 'Leche', 2850), (2, 'Jitomate', 3200), (3, 'Pollo', 8990), (4, 'Tortillas', 2400), (5, 'Arroz', 6350),
               (6, 'Frijol', 1500), (7, 'Pan', 1200), (8, 'Huevo', 4100), (9, 'Queso', 5200), (10, 'Café', 7000)) as t(n, nm, p);
select public.ali_marcar_item_simple(pruebas.pi(n)) from generate_series(1, 10) n;
select pruebas.igual((select count(*)::int from public.ali_lista_simple where comprado and movimiento_id is null), 10, 'Hay 10 productos comprados y libres');
select pruebas.igual(pruebas.filas_ajustes(), 0, 'y nadie ha elegido el libro de la casa');

-- 1. Con UN solo compartido activo y ninguno guardado, la dueña cierra y el libro se guarda
select pruebas.ok((pruebas.rl(pruebas.pm(1), array[pruebas.pi(1), pruebas.pi(2)], p_esperado => 6050) ->> 'ya_estaba') = 'false',
  'Ana cierra el lote 1 (6050) sin libro elegido: usa el único compartido');
select pruebas.como_postgres();
select pruebas.igual((select libro_origen_id from public.fin_movimientos where id = pruebas.pm(1)), current_setting('ps.casa')::uuid, 'El gasto quedó en el libro de la casa');
select pruebas.igual(pruebas.libro_guardado(), current_setting('ps.casa')::uuid, 'y el libro quedó GUARDADO en los ajustes (misma transacción)');
select pruebas.igual(pruebas.guardado_por(), pruebas.id_persona('ana@ejemplo.test'), 'por quien cerró la compra');
select pruebas.igual((select count(*)::int from public.ali_lista_simple where movimiento_id = pruebas.pm(1)), 2, 'Los dos productos quedaron ligados');
-- Reenvío: ya_estaba, sin tocar nada
select pruebas.como('ana@ejemplo.test');
select pruebas.ok((pruebas.rl(pruebas.pm(1), array[pruebas.pi(1), pruebas.pi(2)]) ->> 'ya_estaba') = 'true', 'Reenviar el mismo cierre da ya_estaba = true');
-- 2. La pareja cierra con la dueña sin haber elegido
select pruebas.como_postgres();
delete from public.ali_ajustes;
select pruebas.como('alex@ejemplo.test');
select pruebas.ok((pruebas.rl(pruebas.pm(2), array[pruebas.pi(3)]) ->> 'ya_estaba') = 'false', 'Alex (pareja) cierra el lote 2 sin libro elegido: también usa el único compartido');
select pruebas.como_postgres();
select pruebas.igual(pruebas.libro_guardado(), current_setting('ps.casa')::uuid, 'y lo guarda');
select pruebas.igual(pruebas.guardado_por(), pruebas.id_persona('alex@ejemplo.test'), 'a nombre de Alex');
delete from public.ali_ajustes;

-- 3. Pareja que NO escribe en el único libro: 42501 (no AL007) y nada se guarda
select pruebas.como('paty@ejemplo.test');
select pruebas.falla($$select pruebas.rl(pruebas.pm(3), array[pruebas.pi(4)])$$, 'Paty (pareja no miembro del libro único) no cierra: 42501, no AL007', '42501');
select pruebas.como_postgres();
select pruebas.igual(pruebas.restos(pruebas.pm(3)), 0, 'Sin restos del movimiento');
select pruebas.igual(pruebas.filas_ajustes(), 0, 'y el libro NO se guardó (nadie quedó con un libro que no puede escribir)');

-- 4. Un fallo del cierre deshace también el libro guardado
select pruebas.como('ana@ejemplo.test');
select pruebas.falla_clave($$select pruebas.rl(pruebas.pm(4), array[pruebas.pi(4)], p_esperado => 1)$$, 'Un total confirmado que ya no coincide: AL001', 'AL001', 'lote_monto_cambio');
select pruebas.falla_clave($$select pruebas.rl(pruebas.pm(4), array[pruebas.pi(4)], 'c6000000-0000-4000-8000-000000000001')$$, 'Una cuenta de pago que no es de la casa: AL008', 'AL008', 'lote_cuenta_invalida');
select pruebas.como_postgres();
select pruebas.igual(pruebas.restos(pruebas.pm(4)), 0, 'Sin restos del movimiento');
select pruebas.igual(pruebas.filas_ajustes(), 0, 'y el libro tampoco quedó guardado (todo se deshace)');

-- 5. VARIOS compartidos activos y ninguno guardado: AL007; después de elegir con la función, cierra
update public.fin_libros set activo = true where id = current_setting('ps.otro')::uuid;
select pruebas.como('ana@ejemplo.test');
select pruebas.falla_clave($$select pruebas.rl(pruebas.pm(5), array[pruebas.pi(5)])$$, 'Dos compartidos y ninguno elegido: AL007 (la dueña)', 'AL007', 'lote_libro_casa_sin_elegir');
select pruebas.como('alex@ejemplo.test');
select pruebas.falla_clave($$select pruebas.rl(pruebas.pm(5), array[pruebas.pi(5)])$$, 'Dos compartidos y ninguno elegido: AL007 (la pareja)', 'AL007', 'lote_libro_casa_sin_elegir');
select pruebas.como('paty@ejemplo.test');
select pruebas.falla_clave($$select pruebas.rl(pruebas.pm(5), array[pruebas.pi(5)])$$, 'Dos compartidos y ninguno elegido: AL007 (la pareja que no es miembro)', 'AL007', 'lote_libro_casa_sin_elegir');
select pruebas.como_postgres();
select pruebas.igual(pruebas.restos(pruebas.pm(5)), 0, 'Sin restos');
select pruebas.igual(pruebas.filas_ajustes(), 0, 'y nada se guardó (con varios no se adivina)');
select pruebas.como('alex@ejemplo.test');
select pruebas.ok((pruebas.fl(current_setting('ps.casa')::uuid) ->> 'ya_estaba') = 'false', 'Alex elige el libro de la casa con la función nueva (lo que antes no podía)');
select pruebas.ok((pruebas.rl(pruebas.pm(5), array[pruebas.pi(5)]) ->> 'ya_estaba') = 'false', 'y ahora el cierre entra (6350)');
select pruebas.como('ana@ejemplo.test');
select pruebas.ok((pruebas.rl(pruebas.pm(6), array[pruebas.pi(6)]) ->> 'ya_estaba') = 'false', 'Ana cierra otro lote con el libro que eligió Alex');
select pruebas.como_postgres();
select pruebas.igual((select libro_origen_id from public.fin_movimientos where id = pruebas.pm(5)), current_setting('ps.casa')::uuid, 'El gasto fue al libro elegido, no al otro compartido');

-- 6. El libro guardado manda sobre el «único»: un segundo compartido después no rompe el cierre ni cambia el destino
select pruebas.como('ana@ejemplo.test');
select pruebas.ok((pruebas.rl(pruebas.pm(7), array[pruebas.pi(7)]) ->> 'ya_estaba') = 'false', 'Con el libro ya guardado y dos compartidos activos, el cierre entra');
select pruebas.como_postgres();
select pruebas.igual((select libro_origen_id from public.fin_movimientos where id = pruebas.pm(7)), current_setting('ps.casa')::uuid, 'y va al libro guardado');
select pruebas.igual(pruebas.libro_guardado(), current_setting('ps.casa')::uuid, 'que no cambia');

-- 7. CERO compartidos activos y ninguno guardado: AL007 (y el libro de otro hogar nunca cuenta)
delete from public.ali_ajustes;
update public.fin_libros set activo = false where id in (current_setting('ps.otro')::uuid, current_setting('ps.casa')::uuid);
select pruebas.como('ana@ejemplo.test');
select pruebas.falla_clave($$select pruebas.rl(pruebas.pm(8), array[pruebas.pi(8)])$$, 'Ningún compartido activo: AL007', 'AL007', 'lote_libro_casa_sin_elegir');
select pruebas.igual(public.ali_libro_casa_unico('b0000000-0000-4000-8000-000000000001'), null::uuid, 'y el auxiliar da nulo (no usa el libro compartido de otro hogar)');
select pruebas.como_postgres();
update public.fin_libros set activo = true where id = current_setting('ps.casa')::uuid;
select pruebas.igual(pruebas.restos(pruebas.pm(8)), 0, 'Sin restos');

-- 8. Los que no cierran compras siguen sin poder, con el libro por elegir (el permiso va antes que el libro)
select pruebas.como('diana@ejemplo.test');
select pruebas.falla($$select pruebas.rl(pruebas.pm(9), array[pruebas.pi(9)])$$, 'La cuidadora no cierra compras', '42501');
select pruebas.como('casa@ejemplo.test');
select pruebas.falla($$select pruebas.rl(pruebas.pm(9), array[pruebas.pi(9)])$$, 'La cuenta Casa no cierra compras', '42501');
select pruebas.como('marta@ejemplo.test');
select pruebas.falla($$select pruebas.rl(pruebas.pm(9), array[pruebas.pi(9)])$$, 'La cuenta maestra no cierra compras', '42501');
select pruebas.como('carla@ejemplo.test');
select pruebas.falla($$select pruebas.rl(pruebas.pm(9), array[pruebas.pi(9)])$$, 'La familiar no cierra compras', '42501');
select pruebas.como('elena@ejemplo.test');
select pruebas.falla($$select pruebas.rl(pruebas.pm(9), array[pruebas.pi(9)])$$, 'Elena (otro hogar) no cierra compras de este hogar', '42501');
select pruebas.como_anon();
select pruebas.falla($$select pruebas.rl(pruebas.pm(9), array[pruebas.pi(9)])$$, 'anon no ejecuta la función', '42501');
select pruebas.como_postgres();
select pruebas.igual(pruebas.restos(pruebas.pm(9)), 0, 'Sin restos');
select pruebas.igual(pruebas.filas_ajustes(), 0, 'y ninguno de ellos guardó un libro');

-- 9. Un hogar sin ningún compartido (el de Elena tiene uno, así que se desactiva): AL007 también para su dueña
update public.fin_libros set activo = false where id = current_setting('ps.elena')::uuid;
select pruebas.como('elena@ejemplo.test');
select pruebas.falla_clave($$select public.ali_registrar_lote_simple('b0000000-0000-4000-8000-000000000002', pruebas.pm(10), gen_random_uuid(), array[pruebas.pi(10)])$$,
  'Elena, en un hogar sin compartidos activos: AL007', 'AL007', 'lote_libro_casa_sin_elegir');

-- ---------------------------------------------------------------- sin datos en los mensajes
select pruebas.como_postgres();
select pruebas.ok((select p.prosrc !~ 'message\s*=\s*format\(' and p.prosrc !~ 'message\s*=\s*[^,]*\|\|' from pg_proc p
                    where p.oid = 'public.ali_registrar_lote_simple(uuid, uuid, uuid, uuid[], text, date, bigint)'::regprocedure),
  'Ningún mensaje de error de ali_registrar_lote_simple se arma con datos (ni format ni concatenación)');
rollback;
