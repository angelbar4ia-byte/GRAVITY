-- Cerrar la compra del presupuesto simple en UNA transacción: ali_registrar_lote_simple (migración 20261172000000_alimentacion_registrar_lote_simple.sql)
-- Cuentas del seed: Ana dueña, Alex pareja (miembro del libro de la casa), Carla familiar, Diana cuidadora, Casa («Hogar», tablet pública),
-- Marta maestra, Elena de otro hogar. Libro de la casa f100…01 (cuentas c5…01 banco y c5…02 efectivo). Cifras en centavos, todo inventado.
begin;

-- ------------------------------------------------------------------- ayudantes (se deshacen con el rollback)
create function pruebas.pi(p_n int) returns uuid language sql immutable
as $$ select ('a9000000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid $$;      -- renglón n
create function pruebas.pm(p_n int) returns uuid language sql immutable
as $$ select ('a9100000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid $$;      -- movimiento n

-- Cierra el lote con la función (hogar 1, cuenta c5…02 por omisión).
create function pruebas.rl(p_mov uuid, p_ids uuid[], p_cuenta uuid default 'c5000000-0000-4000-8000-000000000002',
                           p_nota text default null, p_fecha date default null, p_esperado bigint default null)
returns jsonb language sql
as $$ select public.ali_registrar_lote_simple('b0000000-0000-4000-8000-000000000001', p_mov, p_cuenta, p_ids, p_nota, p_fecha, p_esperado) $$;

-- Como postgres, sin depender de la RLS: ¿hay restos de ese movimiento? (movimiento o renglón ligado a él)
create function pruebas.restos(p_mov uuid) returns integer language sql security definer set search_path = ''
as $$ select (select count(*) from public.fin_movimientos where id = p_mov)::int
          + (select count(*) from public.ali_lista_simple where movimiento_id = p_mov)::int $$;
-- Cuántos movimientos de gasto hay en total (para comprobar que repetir no duplica).
create function pruebas.n_gastos() returns integer language sql security definer set search_path = ''
as $$ select count(*)::int from public.fin_movimientos where tipo = 'gasto' $$;
-- Cuántos renglones tienen movimiento.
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

grant execute on function pruebas.pi(int), pruebas.pm(int),
  pruebas.rl(uuid, uuid[], uuid, text, date, bigint), pruebas.restos(uuid), pruebas.n_gastos(), pruebas.n_ligados(),
  pruebas.falla_clave(text, text, text, text) to anon, authenticated, service_role;

-- ---------------------------------------------------------------- estructura y privilegios (como postgres)
select pruebas.como_postgres();
select pruebas.ok(has_function_privilege('authenticated', 'public.ali_registrar_lote_simple(uuid, uuid, uuid, uuid[], text, date, bigint)', 'execute')
  and not has_function_privilege('anon', 'public.ali_registrar_lote_simple(uuid, uuid, uuid, uuid[], text, date, bigint)', 'execute')
  and not has_function_privilege('service_role', 'public.ali_registrar_lote_simple(uuid, uuid, uuid, uuid[], text, date, bigint)', 'execute'),
  'ali_registrar_lote_simple: authenticated sí; anon y service_role no');
select pruebas.ok(not (select p.prosecdef from pg_proc p where p.oid = 'public.ali_registrar_lote_simple(uuid, uuid, uuid, uuid[], text, date, bigint)'::regprocedure),
  'Es SECURITY INVOKER: el gasto lo inserta quien llama, con su RLS y sus disparadores');
select pruebas.ok((select p.proconfig @> array['search_path=""'] from pg_proc p where p.oid = 'public.ali_registrar_lote_simple(uuid, uuid, uuid, uuid[], text, date, bigint)'::regprocedure),
  'Con search_path vacío');
select pruebas.igual(
  (select p.proargnames::text from pg_proc p where p.oid = 'public.ali_registrar_lote_simple(uuid, uuid, uuid, uuid[], text, date, bigint)'::regprocedure),
  '{p_hogar_id,p_movimiento_id,p_cuenta_origen_id,p_ids,p_nota,p_fecha,p_monto_esperado}',
  'Los nombres de los parámetros son el contrato (la cola manda el cuerpo tal cual); el cliente no elige quién registra ni el importe');
select pruebas.ok(not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname = 'ali_registrar_lote_simple' and p.oid <> 'public.ali_registrar_lote_simple(uuid, uuid, uuid, uuid[], text, date, bigint)'::regprocedure),
  'Una sola firma (sin sobrecargas)');
select pruebas.igual(
  (select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'execute')
      and p.proname in ('ali_fijar_monto_semanal', 'ali_agregar_item_simple', 'ali_editar_item_simple', 'ali_borrar_item_simple', 'ali_marcar_item_simple',
                        'ali_regresar_item_simple', 'ali_vincular_lote_simple', 'ali_resumen_presupuesto_simple', 'ali_estado_presupuesto_simple',
                        'ali_quitar_monto_semanal', 'ali_registrar_lote_simple')),
  11, 'authenticated ejecuta once funciones del presupuesto simple (la nueva es la undécima)');
select pruebas.ok(exists (select 1 from pg_proc p where p.oid = 'public.ali_vincular_lote_simple(uuid, uuid, uuid[])'::regprocedure and p.prosecdef)
  and has_function_privilege('authenticated', 'public.ali_vincular_lote_simple(uuid, uuid, uuid[])', 'execute'),
  'ali_vincular_lote_simple no cambió: sigue concedida y es la que liga (security definer)');

-- Fixtures como postgres: libro de la casa elegido, una tarjeta de la casa con límite y, como el seed no trae gasto de Alimentación en este hogar... sí trae.
insert into public.ali_ajustes (hogar_id, libro_casa_id) values ('b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001');
select set_config('ps.gasto', public.ali7_cuenta_gasto_por_omision('b0000000-0000-4000-8000-000000000001')::text, true);
select set_config('ps.hoy', ((now() at time zone 'America/Mexico_City')::date)::text, true);
insert into public.fin_cuentas (id, hogar_id, libro_id, nombre, tipo, limite_centavos)
values ('a9200000-0000-4000-8000-000000000001', 'b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001',
        'Tarjeta de la casa (prueba)', 'tarjeta', 10000);
select pruebas.ok(current_setting('ps.gasto') <> '', 'Hay cuenta de gasto de Alimentación');

-- Un adulto más (coadministrador = pareja para Alimentación) que NO es miembro del libro de la casa.
select pruebas.nuevo_adulto('paty@ejemplo.test', 'Paty de la prueba');
select pruebas.como('paty@ejemplo.test');
select pruebas.ok(public.ali_puede_simple('b0000000-0000-4000-8000-000000000001', 'marcar'), 'Paty es pareja para Alimentación (puede marcar)');
select pruebas.ok(not public.fin_puede('f1000000-0000-4000-8000-000000000001', 'escribir'), 'pero NO escribe en el libro de la casa (no es miembro)');

-- ---------------------------------------------------------------- los productos (los pone la dueña; como en la pantalla)
select pruebas.como('ana@ejemplo.test');
select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', pruebas.pi(n), nm, q, p)
  from (values (1, 'Leche', 2000, 2850), (2, 'Jitomate', 750, 3200), (3, 'Pollo', 1250, 8990), (4, 'Tortillas', 1000, 2400),
               (5, 'Arroz', 1000, 6350), (6, 'Pendiente', 1000, 1000), (7, 'Sin precio', 1000, null), (8, 'Casi nada', 1, 1),
               (9, 'Cambia de precio', 1000, 1000), (10, 'Compañero', 1000, 500), (11, 'Quedará sin precio', 1000, 700),
               (12, 'Para tarjeta A', 1000, 6000), (13, 'Para tarjeta B', 1000, 5000), (14, 'Atómico', 1000, 900),
               (15, 'Atómico dos', 1000, 800), (16, 'Con nota', 1000, 1500), (17, 'Con fecha', 1000, 1600), (18, 'Cuenta mala', 1000, 1700),
               (19, 'Sin libro de ejemplo', 1000, 1800), (20, 'Congelada', 1000, 1900), (21, 'Categoría', 1000, 2000), (22, 'Baja', 1000, 2100),
               (23, 'Casa', 1000, 2200), (24, 'Familiar', 1000, 2300)) as t(n, nm, q, p);
select public.ali_marcar_item_simple(pruebas.pi(n))
  from generate_series(1, 5) n;
select public.ali_marcar_item_simple(pruebas.pi(n))
  from unnest(array[7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24]) n;
select pruebas.igual((select count(*)::int from public.ali_lista_simple where comprado and movimiento_id is null), 23, 'Hay 23 productos comprados y libres (el 6 sigue pendiente)');
select pruebas.igual((select sum(total_centavos)::bigint from public.ali_lista_simple where id in (pruebas.pi(1), pruebas.pi(2))), 8100::bigint, 'El lote 1 (leche y jitomate) suma 8100');
select pruebas.ok((select total_centavos = 0 from public.ali_lista_simple where id = pruebas.pi(8)), 'El «casi nada» (0.001 × $0.01) redondea a total cero');
select pruebas.ok((select total_centavos is null and comprado from public.ali_lista_simple where id = pruebas.pi(7)), 'El «sin precio» está comprado y sin total');
-- Otro hogar: Elena con su propio producto y sin libro de la casa elegido.
select pruebas.como('elena@ejemplo.test');
select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000002', pruebas.pi(30), 'Frijol de Elena', 1000, 3000);
select public.ali_marcar_item_simple(pruebas.pi(30));

-- ---------------------------------------------------------------- camino feliz: la dueña cierra el lote 1 (8100) de una vez
select pruebas.como('ana@ejemplo.test');
create temp table ps_antes as select pruebas.n_gastos() as gastos, pruebas.n_ligados() as ligados;
grant select on ps_antes to authenticated;
select set_config('ps.r1', public.ali_registrar_lote_simple('b0000000-0000-4000-8000-000000000001', pruebas.pm(1), 'c5000000-0000-4000-8000-000000000002',
  array[pruebas.pi(1), pruebas.pi(2)], null, null, 8100)::text, true);
select pruebas.ok((current_setting('ps.r1')::jsonb ->> 'ya_estaba') = 'false' and (current_setting('ps.r1')::jsonb ->> 'productos') = '2'
  and (current_setting('ps.r1')::jsonb ->> 'monto_centavos') = '8100' and (current_setting('ps.r1')::jsonb ->> 'movimiento_id') = pruebas.pm(1)::text,
  'Ana cierra el lote de 2 productos: {movimiento_id, productos = 2, monto = 8100, ya_estaba = false}');
select pruebas.igual((select string_agg(k, ',' order by k) from jsonb_object_keys(current_setting('ps.r1')::jsonb) k), 'monto_centavos,movimiento_id,productos,ya_estaba',
  'El resultado tiene exactamente esas cuatro claves');
select pruebas.igual(pruebas.n_gastos(), (select gastos from ps_antes) + 1, 'Se creó UN solo gasto');
select pruebas.igual(pruebas.n_ligados(), (select ligados from ps_antes) + 2, 'y los dos productos quedaron ligados');
select pruebas.ok((select m.tipo = 'gasto' and m.monto_centavos = 8100 and m.libro_origen_id = 'f1000000-0000-4000-8000-000000000001' and m.libro_destino_id is null
                          and m.cuenta_origen_id = 'c5000000-0000-4000-8000-000000000002' and m.cuenta_destino_id = current_setting('ps.gasto')::uuid
                          and m.via = 'manual' and m.estado_inicial = 'confirmado' and m.anula_a is null
                     from public.fin_movimientos m where m.id = pruebas.pm(1)),
  'El movimiento es un gasto confirmado de $81.00, del libro de la casa, de la cuenta elegida a la cuenta de gasto de Alimentación');
select pruebas.ok((select m.categoria_id = (select k.id from public.fin_categorias k where k.hogar_id = m.hogar_id and k.nivel = 1 and k.es_del_sistema and k.nombre = 'Alimentación')
                          and m.nota = 'Compra de la lista (2 productos)' and m.fecha = current_setting('ps.hoy')::date
                          and m.realizado_por = pruebas.id_persona('ana@ejemplo.test') and m.registrado_por = pruebas.id_persona('ana@ejemplo.test')
                          and m.en_nombre_de is null and m.motivo is null
                     from public.fin_movimientos m where m.id = pruebas.pm(1)),
  'Categoría Alimentación del sistema, nota «Compra de la lista (2 productos)», fecha de hoy y quién lo hizo puesto por el servidor (Ana)');
select pruebas.igual((select count(*)::int from public.ali_lista_simple where movimiento_id = pruebas.pm(1)), 2, 'Dos renglones respaldados por ese movimiento');
select pruebas.ok((select bool_and(i.comprado and i.precio_unitario_centavos is not null) from public.ali_lista_simple i where i.movimiento_id = pruebas.pm(1)),
  'Siguen comprados y con su precio');

-- Idempotencia: repetir no duplica el gasto ni el vínculo y devuelve el mismo resultado
select set_config('ps.r2', public.ali_registrar_lote_simple('b0000000-0000-4000-8000-000000000001', pruebas.pm(1), 'c5000000-0000-4000-8000-000000000002',
  array[pruebas.pi(1), pruebas.pi(2)], null, null, 8100)::text, true);
select pruebas.ok((current_setting('ps.r2')::jsonb - 'ya_estaba') = (current_setting('ps.r1')::jsonb - 'ya_estaba') and (current_setting('ps.r2')::jsonb ->> 'ya_estaba') = 'true',
  'Repetir con los mismos datos: el mismo resultado, con ya_estaba = true');
select pruebas.igual(pruebas.n_gastos(), (select gastos from ps_antes) + 1, 'No hay otro gasto');
select pruebas.igual(pruebas.n_ligados(), (select ligados from ps_antes) + 2, 'ni otro vínculo');
select pruebas.ok((pruebas.rl(pruebas.pm(1), array[pruebas.pi(2), pruebas.pi(1)]) ->> 'ya_estaba') = 'true',
  'El orden de los productos no importa; sin importe esperado también es ya_estaba');
select pruebas.ok((pruebas.rl(pruebas.pm(1), array[pruebas.pi(1), pruebas.pi(2)], p_nota => 'Otra nota', p_fecha => (current_setting('ps.hoy')::date - 3)) ->> 'ya_estaba') = 'true',
  'Con otra nota o fecha en el reintento: sigue siendo ya_estaba (manda lo registrado la primera vez)');
select pruebas.ok((select nota = 'Compra de la lista (2 productos)' and fecha = current_setting('ps.hoy')::date from public.fin_movimientos where id = pruebas.pm(1)), 'y el movimiento no cambió');
select pruebas.falla_clave($$select pruebas.rl(pruebas.pm(1), array[pruebas.pi(1), pruebas.pi(2)], 'c5000000-0000-4000-8000-000000000001')$$,
  'Mismo id con otra cuenta de pago: el id ya es de otro contenido', 'AL006', 'lote_movimiento_otro');
select pruebas.falla_clave($$select pruebas.rl(pruebas.pm(1), array[pruebas.pi(1)])$$,
  'Mismo id con un subconjunto del lote (otro importe)', 'AL006', 'lote_movimiento_otro');
select pruebas.falla_clave($$select pruebas.rl(pruebas.pm(1), array[pruebas.pi(1), pruebas.pi(2), pruebas.pi(3)])$$,
  'Mismo id con un lote más grande (otro importe)', 'AL006', 'lote_movimiento_otro');
select pruebas.falla_clave($$select pruebas.rl(pruebas.pm(1), array[pruebas.pi(1), pruebas.pi(2)], p_esperado => 8101)$$,
  'Reintento con otro importe esperado: AL001 (no se afirma lo que la persona no confirmó)', 'AL001', 'lote_monto_cambio');
select pruebas.igual(pruebas.n_gastos(), (select gastos from ps_antes) + 1, 'Lo rechazado no dejó nada nuevo');

-- Un movimiento que ya existe pero NO es el gasto de esta compra
select pruebas.ok(pruebas.registrar('gasto', 'c5000000-0000-4000-8000-000000000002', current_setting('ps.gasto')::uuid, 2400, p_id => pruebas.pm(40)) is not null,
  'Ana registra aparte un gasto de 2400 (el flujo viejo, a mano)');
select pruebas.falla_clave($$select pruebas.rl(pruebas.pm(40), array[pruebas.pi(3)])$$,
  'Ese gasto (2400) no es el de un lote de 11238: AL006', 'AL006', 'lote_movimiento_otro');
select pruebas.falla_clave($$select pruebas.rl(pruebas.pm(40), array[pruebas.pi(4)], 'c5000000-0000-4000-8000-000000000001')$$,
  'Ni con otra cuenta de pago: AL006', 'AL006', 'lote_movimiento_otro');

-- El flujo viejo: el gasto ya estaba registrado y el vínculo quedó pendiente (mismo id, misma cuenta, mismo importe): solo se liga
select pruebas.ok((pruebas.rl(pruebas.pm(40), array[pruebas.pi(4)]) ->> 'ya_estaba') = 'false', 'El gasto de 2400 que ya existía se LIGA al lote de las tortillas (ya_estaba = false)');
select pruebas.igual(pruebas.n_gastos(), (select gastos from ps_antes) + 2, 'sin insertar otro gasto (solo el de Ana a mano y el del lote 1)');
select pruebas.ok((select movimiento_id = pruebas.pm(40) from public.ali_lista_simple where id = pruebas.pi(4)), 'y las tortillas quedan ligadas a él');
select pruebas.ok((pruebas.rl(pruebas.pm(40), array[pruebas.pi(4)]) ->> 'ya_estaba') = 'true', 'Repetirlo: ya_estaba = true');

-- La pareja (Alex, miembro del libro) también cierra; nota y fecha propias
select pruebas.como('alex@ejemplo.test');
select pruebas.ok((pruebas.rl(pruebas.pm(2), array[pruebas.pi(5)], 'c5000000-0000-4000-8000-000000000001', 'Súper del sábado', current_setting('ps.hoy')::date - 2, 6350) ->> 'monto_centavos') = '6350',
  'La pareja cierra el lote del arroz (6350) con otra cuenta, nota y fecha propias');
select pruebas.ok((select nota = 'Súper del sábado' and fecha = current_setting('ps.hoy')::date - 2 and cuenta_origen_id = 'c5000000-0000-4000-8000-000000000001'
                          and registrado_por = pruebas.id_persona('alex@ejemplo.test') and realizado_por = pruebas.id_persona('alex@ejemplo.test')
                     from public.fin_movimientos where id = pruebas.pm(2)), 'Quedó con su nota, su fecha, su cuenta y Alex como quien lo registró');
select pruebas.ok((pruebas.rl(pruebas.pm(2), array[pruebas.pi(5)], 'c5000000-0000-4000-8000-000000000001', null, null, 6350) ->> 'ya_estaba') = 'true', 'La pareja repite: ya_estaba');

-- ---------------------------------------------------------------- validaciones del lote (cada una sin dejar restos)
select pruebas.como('ana@ejemplo.test');
select pruebas.falla_clave($$select pruebas.rl(pruebas.pm(3), array[pruebas.pi(3), gen_random_uuid()])$$, 'Un producto que no existe', 'AL005', 'lote_renglon_inexistente');
select pruebas.falla_clave($$select pruebas.rl(pruebas.pm(3), array[pruebas.pi(30)])$$, 'Un producto de OTRO hogar (el de Elena) no existe para este hogar', 'AL005', 'lote_renglon_inexistente');
select pruebas.falla_clave($$select pruebas.rl(pruebas.pm(3), array[pruebas.pi(3), pruebas.pi(6)])$$, 'Un producto pendiente (sin comprar)', 'AL003', 'lote_no_comprado');
select pruebas.falla_clave($$select pruebas.rl(pruebas.pm(3), array[pruebas.pi(3), pruebas.pi(7)])$$, 'Un producto comprado sin precio', 'AL002', 'lote_sin_precio');
select pruebas.falla_clave($$select pruebas.rl(pruebas.pm(3), array[pruebas.pi(3), pruebas.pi(1)])$$, 'Un producto ya ligado a otro movimiento', 'AL004', 'lote_ya_ligado');
select pruebas.falla($$select pruebas.rl(pruebas.pm(3), array[pruebas.pi(8)])$$, 'Importe cero (el «casi nada» redondea a 0): no se registra un gasto de cero', '22023');
select pruebas.ok((pruebas.rl(pruebas.pm(3), array[pruebas.pi(8), pruebas.pi(3)]) ->> 'monto_centavos') = '11238', 'Un renglón de total cero dentro de un lote con importe sí cuenta (11238)');
select pruebas.igual(pruebas.n_gastos(), (select gastos from ps_antes) + 4, 'Los rechazos no dejaron gastos (solo los cuatro buenos: lote 1, el a mano, la pareja y el del pollo)');
select pruebas.igual(pruebas.restos(pruebas.pm(4)), 0, 'ni restos del movimiento 4');
-- Forma de los datos
select pruebas.falla($$select pruebas.rl(pruebas.pm(5), array[]::uuid[])$$, 'Lote vacío', '22023');
select pruebas.falla($$select pruebas.rl(pruebas.pm(5), null)$$, 'Lote nulo', '22023');
select pruebas.falla($$select pruebas.rl(pruebas.pm(5), array[pruebas.pi(9), pruebas.pi(9)])$$, 'Productos repetidos', '22023');
select pruebas.falla($$select pruebas.rl(pruebas.pm(5), array[pruebas.pi(9), null]::uuid[])$$, 'Un elemento nulo en el lote', '22023');
select pruebas.falla($$select pruebas.rl(pruebas.pm(5), (select array_agg(gen_random_uuid()) from generate_series(1, 201)))$$, 'Más de 200 productos', '22023');
select pruebas.falla($$select pruebas.rl(null, array[pruebas.pi(9)])$$, 'Sin id de movimiento', '22023');
select pruebas.falla($$select public.ali_registrar_lote_simple('b0000000-0000-4000-8000-000000000001', pruebas.pm(5), null, array[pruebas.pi(9)])$$, 'Sin cuenta de pago', '22023');
select pruebas.falla($$select pruebas.rl(pruebas.pm(5), array[pruebas.pi(9)], p_esperado => 0)$$, 'Importe esperado cero', '22023');
select pruebas.falla($$select pruebas.rl(pruebas.pm(5), array[pruebas.pi(9)], p_esperado => -5)$$, 'Importe esperado negativo', '22023');
select pruebas.falla($$select pruebas.rl(pruebas.pm(5), array[pruebas.pi(9)], p_fecha => current_setting('ps.hoy')::date - 91)$$, 'Fecha de hace más de 90 días', '22023');
select pruebas.falla($$select pruebas.rl(pruebas.pm(5), array[pruebas.pi(9)], p_fecha => current_setting('ps.hoy')::date + 2)$$, 'Fecha de dentro de dos días', '22023');
select pruebas.falla($$select pruebas.rl(pruebas.pm(5), array[pruebas.pi(9)], p_nota => repeat('n', 201))$$, 'Nota de 201 caracteres', '22023');
select pruebas.falla($$select pruebas.rl(pruebas.pm(5), array[pruebas.pi(9)], p_nota => 'mala' || chr(7) || 'nota')$$, 'Nota con carácter de control', '22023');
select pruebas.igual(pruebas.restos(pruebas.pm(5)), 0, 'Ninguna de esas dejó restos');
select pruebas.ok((pruebas.rl(pruebas.pm(6), array[pruebas.pi(16)], p_nota => '   Súper   con   espacios   ', p_fecha => current_setting('ps.hoy')::date + 1) ->> 'ya_estaba') = 'false',
  'Nota con espacios de más y fecha de mañana (el tope): se acepta');
select pruebas.ok((select nota = 'Súper con espacios' and fecha = current_setting('ps.hoy')::date + 1 from public.fin_movimientos where id = pruebas.pm(6)), 'La nota se recorta y junta los espacios');
select pruebas.ok((pruebas.rl(pruebas.pm(7), array[pruebas.pi(17)], p_nota => repeat('n', 200), p_fecha => current_setting('ps.hoy')::date - 90) ->> 'ya_estaba') = 'false',
  'Nota de 200 y fecha de hace 90 días (los topes): se acepta');
select pruebas.ok((select nota = repeat('n', 200) from public.fin_movimientos where id = pruebas.pm(7)), 'con su nota de 200');
select pruebas.ok((pruebas.rl(pruebas.pm(8), array[pruebas.pi(19)], p_nota => '   ') ->> 'ya_estaba') = 'false', 'Nota vacía (solo espacios): usa la de por omisión');
select pruebas.ok((select nota = 'Compra de la lista (1 producto)' from public.fin_movimientos where id = pruebas.pm(8)), 'en singular: «Compra de la lista (1 producto)»');

-- ---------------------------------------------------------------- precio cambiado y precio quitado por otro equipo (criterio del hueco 14.2)
select pruebas.como('ana@ejemplo.test');
-- Ana ve el lote de 9 y 10 = 1000 + 500 = 1500 y lo confirma
select pruebas.como('alex@ejemplo.test');
select pruebas.ok((public.ali_regresar_item_simple(pruebas.pi(9)) ->> 'comprado') = 'false', 'Otro equipo (Alex) regresa el producto 9 a pendiente...');
select pruebas.ok((public.ali_editar_item_simple(pruebas.pi(9), null, null, 1200) ->> 'precio_unitario_centavos') = '1200', '...le cambia el precio a $12.00...');
select pruebas.ok((public.ali_marcar_item_simple(pruebas.pi(9)) ->> 'total_centavos') = '1200', '...y lo vuelve a marcar comprado (ahora 1200)');
select pruebas.como('ana@ejemplo.test');
select pruebas.falla_clave($$select pruebas.rl(pruebas.pm(9), array[pruebas.pi(9), pruebas.pi(10)], p_esperado => 1500)$$,
  'Ana había confirmado 1500 y el lote ahora suma 1700: AL001, sin dejar nada', 'AL001', 'lote_monto_cambio');
select pruebas.igual(pruebas.restos(pruebas.pm(9)), 0, 'No quedó gasto (ni sin ligar) ni vínculo');
select pruebas.ok((pruebas.rl(pruebas.pm(9), array[pruebas.pi(9), pruebas.pi(10)], p_esperado => 1700) ->> 'monto_centavos') = '1700',
  'Con el total nuevo confirmado (1700) se cierra con el MISMO id de movimiento (el rechazo no lo gastó)');
-- Se quita el precio de un comprado: queda sin precio
select pruebas.como('alex@ejemplo.test');
select public.ali_regresar_item_simple(pruebas.pi(11));
select pruebas.ok((public.ali_editar_item_simple(pruebas.pi(11), null, null, null, true) ->> 'precio_unitario_centavos') is null, 'Alex le quita el precio al producto 11...');
select public.ali_marcar_item_simple(pruebas.pi(11));
select pruebas.como('ana@ejemplo.test');
select pruebas.falla_clave($$select pruebas.rl(pruebas.pm(10), array[pruebas.pi(11)], p_esperado => 700)$$, '...y el cierre que esperaba 700 se rechaza: sin precio', 'AL002', 'lote_sin_precio');
select pruebas.igual(pruebas.restos(pruebas.pm(10)), 0, 'sin dejar nada');
-- Se regresa a pendiente un producto del lote
select pruebas.como('alex@ejemplo.test');
select public.ali_regresar_item_simple(pruebas.pi(10 + 4));       -- el 14
select pruebas.como('ana@ejemplo.test');
select pruebas.falla_clave($$select pruebas.rl(pruebas.pm(11), array[pruebas.pi(14), pruebas.pi(15)])$$, 'Un producto regresado a pendiente: AL003', 'AL003', 'lote_no_comprado');
select public.ali_marcar_item_simple(pruebas.pi(14));

-- ---------------------------------------------------------------- atomicidad: si falla el vínculo (o el gasto), no queda el otro
select pruebas.como_postgres();
-- (a) Una carrera simulada: justo DESPUÉS de insertar el gasto, otro equipo sube un precio del lote (el disparador lo hace en esa misma
--     instrucción). El vínculo ve otra suma y se rechaza: el gasto ya insertado debe deshacerse.
alter table public.ali_lista_simple disable trigger ali8s_b_guardia;
create function pruebas.t_sube_precio() returns trigger language plpgsql security definer set search_path = ''
as $$ begin update public.ali_lista_simple set precio_unitario_centavos = precio_unitario_centavos + 100 where id = 'a9000000-0000-4000-8000-000000000014'; return null; end $$;
create trigger pruebas_t_carrera after insert on public.fin_movimientos for each row when (new.id = 'a9100000-0000-4000-8000-000000000012') execute function pruebas.t_sube_precio();
select pruebas.como('ana@ejemplo.test');
select pruebas.falla_clave($$select pruebas.rl(pruebas.pm(12), array[pruebas.pi(14), pruebas.pi(15)])$$,
  'El precio cambió justo entre el gasto y el vínculo: AL001', 'AL001', 'lote_monto_cambio');
select pruebas.igual(pruebas.restos(pruebas.pm(12)), 0, 'ATÓMICO: no quedó el gasto (ni vínculo): se deshizo todo');
select pruebas.ok((select precio_unitario_centavos = 900 and movimiento_id is null from public.ali_lista_simple where id = pruebas.pi(14)), 'y la subida de precio simulada también se deshizo (misma transacción)');
select pruebas.como_postgres();
drop trigger pruebas_t_carrera on public.fin_movimientos;
alter table public.ali_lista_simple enable trigger ali8s_b_guardia;
-- (b) El vínculo falla por una causa inesperada (un disparador que revienta al ligar): el error se propaga y el gasto se deshace.
create function pruebas.t_revienta() returns trigger language plpgsql
as $$ begin if new.movimiento_id is not null then raise exception using errcode = 'XX999', message = 'falla simulada al ligar'; end if; return new; end $$;
create trigger pruebas_t_revienta before update on public.ali_lista_simple for each row execute function pruebas.t_revienta();
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$select pruebas.rl(pruebas.pm(13), array[pruebas.pi(14), pruebas.pi(15)])$$, 'Falla el vínculo por una causa inesperada: el error se propaga', 'XX999');
select pruebas.igual(pruebas.restos(pruebas.pm(13)), 0, 'ATÓMICO: no quedó el gasto sin ligar');
select pruebas.como_postgres();
drop trigger pruebas_t_revienta on public.ali_lista_simple;
select pruebas.como('ana@ejemplo.test');
select pruebas.ok((pruebas.rl(pruebas.pm(13), array[pruebas.pi(14), pruebas.pi(15)]) ->> 'monto_centavos') = '1700', 'Sin la falla simulada, el mismo id de movimiento cierra bien (1700): el rechazo no lo gastó');

-- ---------------------------------------------------------------- tarjeta: el límite (FN001) manda y no deja restos
select pruebas.como('ana@ejemplo.test');
select pruebas.ok((pruebas.rl(pruebas.pm(14), array[pruebas.pi(12)], 'a9200000-0000-4000-8000-000000000001') ->> 'monto_centavos') = '6000',
  'Con la tarjeta de la casa (límite $100.00): un lote de $60.00 cabe');
select pruebas.falla_clave($$select pruebas.rl(pruebas.pm(15), array[pruebas.pi(13)], 'a9200000-0000-4000-8000-000000000001')$$,
  'Otro lote de $50.00 con la misma tarjeta excede lo disponible ($40.00): FN001', 'FN001', 'limite_tarjeta_excedido');
select pruebas.igual(pruebas.restos(pruebas.pm(15)), 0, 'Sin gasto y sin vínculo');
select pruebas.ok((pruebas.rl(pruebas.pm(15), array[pruebas.pi(13)], 'c5000000-0000-4000-8000-000000000002') ->> 'ya_estaba') = 'false',
  'El mismo lote y el mismo id con una cuenta que no es tarjeta sí se cierra');

-- ---------------------------------------------------------------- cuenta de pago, libro y categoría
select pruebas.falla_clave($$select pruebas.rl(pruebas.pm(16), array[pruebas.pi(18)], 'c3000000-0000-4000-8000-000000000001')$$,
  'Una cuenta del libro PERSONAL de Ana no es del libro de la casa', 'AL008', 'lote_cuenta_invalida');
select pruebas.falla_clave($$select pruebas.rl(pruebas.pm(16), array[pruebas.pi(18)], gen_random_uuid())$$, 'Una cuenta que no existe', 'AL008', 'lote_cuenta_invalida');
select pruebas.falla_clave($$select pruebas.rl(pruebas.pm(16), array[pruebas.pi(18)], 'c6000000-0000-4000-8000-000000000001')$$, 'Una cuenta del libro de Papá', 'AL008', 'lote_cuenta_invalida');
select pruebas.falla_clave($$select pruebas.rl(pruebas.pm(16), array[pruebas.pi(18)], current_setting('ps.gasto')::uuid)$$,
  'La cuenta de gasto no es de pago (la acepta el libro de la casa pero no el tipo de movimiento)', 'AL008', 'lote_cuenta_invalida');
select pruebas.igual(pruebas.restos(pruebas.pm(16)), 0, 'Sin restos');
select pruebas.como_postgres();
update public.fin_cuentas set estado = 'congelada' where id = 'c5000000-0000-4000-8000-000000000001';
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$select pruebas.rl(pruebas.pm(17), array[pruebas.pi(20)], 'c5000000-0000-4000-8000-000000000001')$$, 'Una cuenta congelada no admite el gasto (lo dice el libro)', '55000');
select pruebas.igual(pruebas.restos(pruebas.pm(17)), 0, 'Sin restos');
select pruebas.como_postgres();
update public.fin_cuentas set estado = 'activa' where id = 'c5000000-0000-4000-8000-000000000001';
-- Sin categoría de Alimentación del sistema
update public.fin_categorias set es_del_sistema = false where hogar_id = 'b0000000-0000-4000-8000-000000000001' and nivel = 1 and nombre = 'Alimentación';
select pruebas.como('ana@ejemplo.test');
select pruebas.falla_clave($$select pruebas.rl(pruebas.pm(18), array[pruebas.pi(21)])$$, 'Sin la categoría Alimentación del sistema', 'AL009', 'lote_categoria_faltante');
select pruebas.igual(pruebas.restos(pruebas.pm(18)), 0, 'Sin restos');
select pruebas.como_postgres();
update public.fin_categorias set es_del_sistema = true where hogar_id = 'b0000000-0000-4000-8000-000000000001' and nivel = 1 and nombre = 'Alimentación';
-- Un hogar sin libro de la casa elegido
select pruebas.como('elena@ejemplo.test');
select pruebas.falla_clave($$select public.ali_registrar_lote_simple('b0000000-0000-4000-8000-000000000002', pruebas.pm(19), gen_random_uuid(), array[pruebas.pi(30)])$$,
  'Elena (dueña de otro hogar) sin libro de la casa elegido', 'AL007', 'lote_libro_casa_sin_elegir');

-- ---------------------------------------------------------------- ataques: cada cuenta, con el estado antes y después
select pruebas.como_postgres();
create temp table ps_ataque as select pruebas.n_gastos() as gastos, pruebas.n_ligados() as ligados;
grant select on ps_ataque to authenticated;
-- Otro hogar: Elena pide cerrar un lote del hogar de Ana
select pruebas.como('elena@ejemplo.test');
select pruebas.falla($$select pruebas.rl(pruebas.pm(20), array[pruebas.pi(22)])$$, 'Elena (otro hogar) no cierra compras de este hogar', '42501');
select pruebas.falla($$select public.ali_registrar_lote_simple('b0000000-0000-4000-8000-000000000002', pruebas.pm(20), 'c5000000-0000-4000-8000-000000000002', array[pruebas.pi(22)])$$,
  'ni usando SU hogar con productos y cuenta del hogar ajeno (no hay libro de la casa en el suyo)', 'AL007');
-- Casa (la tablet pública)
select pruebas.como('casa@ejemplo.test');
select pruebas.falla($$select pruebas.rl(pruebas.pm(20), array[pruebas.pi(23)])$$, 'La cuenta Casa (tablet) no cierra compras', '42501');
-- Cuidadora
select pruebas.como('diana@ejemplo.test');
select pruebas.falla($$select pruebas.rl(pruebas.pm(20), array[pruebas.pi(23)])$$, 'La cuidadora no cierra compras', '42501');
-- Maestra (solo lectura)
select pruebas.como('marta@ejemplo.test');
select pruebas.falla($$select pruebas.rl(pruebas.pm(20), array[pruebas.pi(23)])$$, 'La cuenta maestra no cierra compras (solo lectura)', '42501');
-- Familiar: con Papá desconectado y conectado
select pruebas.como('carla@ejemplo.test');
select pruebas.falla($$select pruebas.rl(pruebas.pm(20), array[pruebas.pi(24)])$$, 'La familiar (Papá desconectado) no cierra compras', '42501');
select pruebas.como_postgres();
insert into public.hogar_conexion_papa (hogar_id, conectado) values ('b0000000-0000-4000-8000-000000000001', true);
select pruebas.como('carla@ejemplo.test');
select pruebas.falla($$select pruebas.rl(pruebas.pm(20), array[pruebas.pi(24)])$$, 'La familiar con Papá conectado ve la lista, pero tampoco cierra compras', '42501');
select pruebas.como_postgres();
update public.hogar_conexion_papa set conectado = false where hogar_id = 'b0000000-0000-4000-8000-000000000001';
-- Pareja sin permiso de escribir en el libro de la casa
select pruebas.como('paty@ejemplo.test');
select pruebas.falla($$select pruebas.rl(pruebas.pm(20), array[pruebas.pi(22)])$$, 'Una pareja que NO escribe en el libro de la casa no cierra compras (aunque sí marca)', '42501');
-- Anónimo (con y sin sub falso) y service_role: ni siquiera ejecutan la función
select pruebas.como_anon();
select pruebas.falla($$select pruebas.rl(pruebas.pm(20), array[pruebas.pi(22)])$$, 'anon no ejecuta la función', '42501');
select pruebas.como_anon(pruebas.id_usuario('ana@ejemplo.test'));
select pruebas.falla($$select pruebas.rl(pruebas.pm(20), array[pruebas.pi(22)])$$, 'anon con el sub de Ana tampoco', '42501');
select pruebas.como_servicio();
select pruebas.falla($$select pruebas.rl(pruebas.pm(20), array[pruebas.pi(22)])$$, 'service_role no ejecuta la función', '42501');
-- Sin sesión pero con el rol authenticated (JWT sin sub)
select pruebas.como_postgres();
select set_config('role', 'authenticated', true);
select set_config('request.jwt.claim.sub', '', true);
select set_config('request.jwt.claims', json_build_object('role', 'authenticated')::text, true);
select pruebas.falla($$select pruebas.rl(pruebas.pm(20), array[pruebas.pi(22)])$$, 'authenticated sin persona (sin sub): 42501', '42501');
-- Dada de baja: la pareja (Alex) sale del hogar
select pruebas.como_postgres();
update public.membresias set activa = false, hasta = now() where persona_id = pruebas.id_persona('alex@ejemplo.test');
select pruebas.como('alex@ejemplo.test');
select pruebas.falla($$select pruebas.rl(pruebas.pm(20), array[pruebas.pi(22)])$$, 'La pareja dada de baja no cierra compras', '42501');
select pruebas.como_postgres();
update public.membresias set activa = true, hasta = null where persona_id = pruebas.id_persona('alex@ejemplo.test');
select pruebas.igual(pruebas.n_gastos(), (select gastos from ps_ataque), 'Ningún ataque dejó un gasto nuevo');
select pruebas.igual(pruebas.n_ligados(), (select ligados from ps_ataque), 'ni un vínculo nuevo');
select pruebas.igual(pruebas.restos(pruebas.pm(20)), 0, 'ni restos del movimiento atacado');

-- ---------------------------------------------------------------- el libro sigue siendo solo-agregar y lo ligado no se toca
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$update public.fin_movimientos set monto_centavos = 1 where id = pruebas.pm(1)$$, 'El gasto registrado no se edita (solo agregar)', '42501');
select pruebas.falla($$delete from public.fin_movimientos where id = pruebas.pm(1)$$, 'ni se borra', '42501');
select pruebas.falla($$select public.ali_regresar_item_simple(pruebas.pi(1))$$, 'El producto ligado no se regresa a pendiente', '22023');
select pruebas.falla($$select public.ali_editar_item_simple(pruebas.pi(1), 'x')$$, 'ni se edita', '22023');
-- Anular el gasto desliga (20261170) y deja cerrar la compra otra vez con OTRO movimiento
select pruebas.ok(pruebas.registrar('anulacion', current_setting('ps.gasto')::uuid, 'c5000000-0000-4000-8000-000000000002', 8100,
                                    p_motivo => 'Error de captura (prueba)', p_anula => pruebas.pm(1)) is not null, 'Se anula el gasto del lote 1');
select pruebas.ok((select bool_and(movimiento_id is null and comprado) from public.ali_lista_simple where id in (pruebas.pi(1), pruebas.pi(2))), 'Sus productos quedan desligados y siguen comprados');
select pruebas.falla_clave($$select pruebas.rl(pruebas.pm(1), array[pruebas.pi(1), pruebas.pi(2)])$$, 'Con el id del gasto anulado no se cierra: AL006', 'AL006', 'lote_movimiento_otro');
select pruebas.ok((pruebas.rl(pruebas.pm(50), array[pruebas.pi(1), pruebas.pi(2)], p_esperado => 8100) ->> 'ya_estaba') = 'false', 'Con un movimiento nuevo sí se cierra otra vez (8100)');
select pruebas.igual((select count(*)::int from public.ali_lista_simple where movimiento_id = pruebas.pm(50)), 2, 'y los dos productos quedan ligados al nuevo');

-- ---------------------------------------------------------------- sin datos en los mensajes
select pruebas.como_postgres();
select pruebas.ok((select p.prosrc !~ 'message\s*=\s*format\(' and p.prosrc !~ 'message\s*=\s*[^,]*\|\|' from pg_proc p
                    where p.oid = 'public.ali_registrar_lote_simple(uuid, uuid, uuid, uuid[], text, date, bigint)'::regprocedure),
  'Ningún mensaje de error se arma con datos (ni format ni concatenación): son frases fijas y claves');
rollback;
