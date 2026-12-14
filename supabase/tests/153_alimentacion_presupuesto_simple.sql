-- Alimentación · Presupuesto de comida simple (20261168 y 20261169): monto semanal (del hogar o por persona) y lista de compras con
-- precios. Especificación: docs/specs/fase-8-alimentacion-presupuesto-simple.md; D3, D5, D6, D19, D28, D32, D35, D36.
-- Cuentas del seed: Ana dueña, Alex pareja, Carla familiar, Diana cuidadora, Casa («Hogar», la tablet pública), Marta maestra, Elena de otro hogar.
-- Los montos son inventados. Todo se calcula relativo a la semana de hoy (no hay fechas fijas), salvo lo que se prueba contra la función interna.
begin;
create function pruebas.lunes(p_desplaza integer default 0) returns date language sql stable
as $$ select date_trunc('week', (now() at time zone 'America/Mexico_City'))::date + p_desplaza $$;
create function pruebas.r(p_campo text, p_semana date default null, p_persona uuid default null, p_hogar uuid default 'b0000000-0000-4000-8000-000000000001')
returns text language sql
as $$ select public.ali_resumen_presupuesto_simple(p_hogar, p_semana, p_persona) ->> p_campo $$;
create function pruebas.e(p_semana date default null, p_persona uuid default null, p_hogar uuid default 'b0000000-0000-4000-8000-000000000001')
returns text language sql
as $$ select public.ali_estado_presupuesto_simple(p_hogar, p_semana, p_persona) $$;

grant execute on function pruebas.lunes(integer), pruebas.r(text, date, uuid, uuid), pruebas.e(date, uuid, uuid) to anon, authenticated, service_role;

-- ---------------------------------------------------------------- estructura (como postgres)
select pruebas.como_postgres();
select pruebas.ok((select bool_and(c.relrowsecurity) from pg_class c where c.relnamespace = 'public'::regnamespace
                    and c.relname in ('ali_presupuesto_semanal', 'ali_lista_simple')), 'Las dos tablas nuevas tienen RLS');
select pruebas.ok(not exists (select 1 from pg_trigger t where not t.tgisinternal and t.tgfoid = 'public.registrar_cambio_en_bitacora()'::regprocedure
  and t.tgrelid in ('public.ali_presupuesto_semanal'::regclass, 'public.ali_lista_simple'::regclass)), 'Sin bitácora (D20: nada de dinero en la bitácora ni en avisos)');
select pruebas.igual(
  (select coalesce(string_agg(r.rol || ':' || t.tabla || ':' || p.priv, ', '), '')
     from unnest(array['ali_presupuesto_semanal', 'ali_lista_simple']) as t(tabla),
          unnest(array['anon', 'authenticated', 'service_role']) as r(rol),
          unnest(array['INSERT', 'UPDATE', 'DELETE', 'TRUNCATE']) as p(priv)
    where (p.priv in ('INSERT', 'UPDATE') and has_any_column_privilege(r.rol, 'public.' || t.tabla, p.priv))
       or (p.priv in ('DELETE', 'TRUNCATE') and has_table_privilege(r.rol, 'public.' || t.tabla, p.priv))),
  '', 'Nadie de la API escribe directo: ni INSERT, UPDATE, DELETE ni TRUNCATE (ni de una columna)');
select pruebas.ok(not has_table_privilege('anon', 'public.ali_lista_simple', 'select') and not has_table_privilege('anon', 'public.ali_presupuesto_semanal', 'select')
  and has_table_privilege('authenticated', 'public.ali_lista_simple', 'select') and has_table_privilege('service_role', 'public.ali_presupuesto_semanal', 'select'),
  'anon no lee; authenticated y service_role solo leen');
select pruebas.igual(
  (select coalesce(string_agg(p.proname || ':' || r.rol, ', ' order by p.proname, r.rol), '')
     from pg_proc p join pg_namespace n on n.oid = p.pronamespace, unnest(array['anon', 'service_role']) as r(rol)
    where n.nspname = 'public' and (p.proname like 'ali\_%\_simple' or p.proname in ('ali_fijar_monto_semanal', 'ali_resumen_presupuesto_simple',
          'ali_estado_presupuesto_simple', 'ali_simple_calcular', 'ali_papa_conectado', 'ali_cuenta_de_persona', 'ali_puede_simple'))
      and has_function_privilege(r.rol, p.oid, 'execute')),
  '', 'anon y service_role no ejecutan ninguna función del presupuesto simple');
select pruebas.igual(
  (select count(*)::int from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'execute')
      and p.proname in ('ali_fijar_monto_semanal', 'ali_agregar_item_simple', 'ali_editar_item_simple', 'ali_borrar_item_simple', 'ali_marcar_item_simple',
                        'ali_regresar_item_simple', 'ali_vincular_lote_simple', 'ali_resumen_presupuesto_simple', 'ali_estado_presupuesto_simple')),
  9, 'authenticated ejecuta las nueve funciones del presupuesto simple');
select pruebas.igual(
  (select coalesce(string_agg(p.proname, ', ' order by p.proname), '')
     from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and has_function_privilege('authenticated', p.oid, 'execute')
      and p.proname in ('ali_simple_calcular', 'ali_papa_conectado', 'ali_cuenta_de_persona', 'ali8s_validar_item', 'ali8s_validar_momento', 'ali8s_hoy',
                        'ali8s_validar_lectura', 'ali8s_monto_guardia', 'ali8s_lista_guardia', 'ali8s_cuota_filas')),
  '', 'Los ayudantes y el cálculo interno no se ejecutan desde la API');
select pruebas.ok(not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname = 'ali_agregar_item_simple' and (p.proargnames::text ~ 'agregado_por|persona')),
  'El cliente no puede elegir quién agrega: agregar_item no recibe a la persona');
select pruebas.igual(
  (select string_agg(column_name, ',' order by ordinal_position) from information_schema.columns
    where table_schema = 'public' and table_name = 'ali_lista_simple'),
  'id,hogar_id,semana,nombre,cantidad_milesimas,precio_unitario_centavos,total_centavos,agregado_por,agregado_en,comprado,comprado_en,comprado_por,movimiento_id,actualizado_por,actualizado_en,comercio,unidad',
  'ali_lista_simple tiene exactamente estas columnas (las dos últimas, comercio y unidad, vienen de la 20261175)');
select pruebas.igual(
  (select coalesce(string_agg(table_name || '.' || column_name, ', '), '') from information_schema.columns
    where table_schema = 'public' and table_name in ('ali_lista_simple', 'ali_presupuesto_semanal') and data_type = 'text' and column_name not in ('nombre', 'comercio', 'unidad')),
  '', 'Sin texto libre largo: solo el nombre (1 a 80), la tienda (1 a 60, 20261175) y la unidad (conjunto cerrado)');
select pruebas.ok((select pg_get_expr(adbin, adrelid) ilike '%persona_actual()%' from pg_attrdef d join pg_attribute a on a.attrelid = d.adrelid and a.attnum = d.adnum
   where d.adrelid = 'public.ali_lista_simple'::regclass and a.attname = 'agregado_por'), 'agregado_por sale de persona_actual() por omisión');

-- Fixtures como postgres: ingredientes y compras del menú, tienda, bandera de Papá apagada (por omisión) y libro de la casa.
select pruebas.como_postgres();
insert into public.ali_ingredientes (id, hogar_id, nombre, unidad, pasillo, precio_base_centavos) values
  ('a8100000-0000-4000-8000-000000000001', 'b0000000-0000-4000-8000-000000000001', 'Aguacate PS', 'kg', 'Frutas', 4000),
  ('a8100000-0000-4000-8000-000000000002', 'b0000000-0000-4000-8000-000000000001', 'Chile PS', 'kg', 'Verduras', 1000),
  ('a8100000-0000-4000-8000-000000000003', 'b0000000-0000-4000-8000-000000000001', 'Limón PS', 'kg', 'Verduras', 500),
  ('a8100000-0000-4000-8000-000000000004', 'b0000000-0000-4000-8000-000000000001', 'Sal PS', 'kg', 'Despensa', 2000);
update public.ali_ingredientes set precio_real_centavos = 5000, precio_real_en = now() where id = 'a8100000-0000-4000-8000-000000000002';
insert into public.ali_tiendas (id, hogar_id, nombre) values ('a8200000-0000-4000-8000-000000000001', 'b0000000-0000-4000-8000-000000000001', 'Tienda PS');
select set_config('ps.gasto', public.ali7_cuenta_gasto_por_omision('b0000000-0000-4000-8000-000000000001')::text, true);
select pruebas.ok(current_setting('ps.gasto') <> '', 'Hay cuenta de gasto de Alimentación para el movimiento del lote');

-- ---------------------------------------------------------------- el monto: dueña, pareja, validaciones
select pruebas.como('ana@ejemplo.test');
select pruebas.ok((public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 150000) ->> 'monto_centavos') = '150000',
  'La dueña fija el monto semanal del hogar ($1,500.00)');
select pruebas.ok((select persona_id is null and umbral_cerca_pb = 1000 and actualizado_por = pruebas.id_persona('ana@ejemplo.test') from public.ali_presupuesto_semanal),
  'Del hogar (persona nula), con «Ya casi» al 10 % y quién lo fijó puesto por el servidor');
select pruebas.ok((public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 150000) ->> 'monto_centavos') = '150000'
  and (select count(*) from public.ali_presupuesto_semanal) = 1, 'Fijarlo otra vez la misma semana lo reemplaza (no duplica)');
select pruebas.falla($$select public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes() + 1, 150000)$$,
  'La semana empieza en lunes', '22023');
select pruebas.falla($$select public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 0)$$, 'Monto cero', '22023');
select pruebas.falla($$select public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), -5)$$, 'Monto negativo', '22023');
select pruebas.falla($$select public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 100000001)$$, 'Monto de más de $1,000,000.00', '22023');
select pruebas.falla($$select public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), null)$$, 'Monto nulo', '22023');
select pruebas.falla($$select public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', null, 1000)$$, 'Semana nula', '22023');
select pruebas.falla($$select public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 1000, null, 5001)$$, 'Umbral fuera de rango', '22023');
select pruebas.falla($$select public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(3000), 1000)$$, 'Semana a más de tres años', '22023');
select pruebas.falla($$insert into public.ali_presupuesto_semanal (hogar_id, semana, monto_centavos) values ('b0000000-0000-4000-8000-000000000001', pruebas.lunes(7), 1000)$$,
  'La dueña no inserta directo en el monto', '42501');
select pruebas.falla($$update public.ali_presupuesto_semanal set monto_centavos = 1$$, 'ni lo edita directo', '42501');
select pruebas.falla($$delete from public.ali_presupuesto_semanal$$, 'ni lo borra directo', '42501');
select pruebas.falla($$truncate public.ali_presupuesto_semanal$$, 'ni lo vacía', '42501');

-- Monto propio (por persona): cada quien el suyo.
select pruebas.ok((public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 40000, pruebas.id_persona('ana@ejemplo.test')) ->> 'persona_id')
  = pruebas.id_persona('ana@ejemplo.test')::text, 'La dueña fija su monto propio');
select pruebas.falla($$select public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 40000, pruebas.id_persona('alex@ejemplo.test'))$$,
  'La dueña NO fija el monto de otra persona (la pareja)', '42501');
select pruebas.falla($$select public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 40000, pruebas.id_persona('carla@ejemplo.test'))$$,
  '… ni el de la familiar', '42501');
select pruebas.igual(pruebas.cuenta($$select * from public.ali_presupuesto_semanal$$), 2, 'La dueña lee el del hogar y el suyo');

select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.ali_presupuesto_semanal$$), 1, 'La pareja lee el del hogar y NO el de la dueña');
select pruebas.ok((select persona_id is null from public.ali_presupuesto_semanal), '… es el del hogar');
select pruebas.ok((public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 30000, pruebas.id_persona('alex@ejemplo.test')) ->> 'monto_centavos') = '30000',
  'La pareja fija su monto propio');
select pruebas.igual(pruebas.cuenta($$select * from public.ali_presupuesto_semanal$$), 2, 'y ahora lee dos (hogar y el suyo)');
select pruebas.falla($$select public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 1000, pruebas.id_persona('ana@ejemplo.test'))$$,
  'La pareja NO fija el monto de la dueña', '42501');
select pruebas.ok((public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 150000) ->> 'monto_centavos') = '150000',
  'La pareja también fija el monto del hogar (coadministrador)');

-- ---------------------------------------------------------------- agregar productos (criterios 1, 2 y 13)
select pruebas.como('ana@ejemplo.test');
select pruebas.ok((public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', 'a8000000-0000-4000-8000-000000000001', 'Leche', 2000, 2850) ->> 'total_centavos') = '5700',
  'Leche: 2 × $28.50 = 5700');
select pruebas.ok((public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', 'a8000000-0000-4000-8000-000000000002', 'Jitomate', 750, 3200) ->> 'total_centavos') = '2400',
  'Jitomate: 0.750 × $32.00 = 2400');
select pruebas.ok((public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', 'a8000000-0000-4000-8000-000000000003', 'Pollo', 1250, 8990) ->> 'total_centavos') = '11238',
  'Pollo: 1.250 × $89.90 = 11237.5, sube a 11238 (R1, medios lejos de cero)');
select pruebas.ok((public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', 'a8000000-0000-4000-8000-000000000007', 'Cilantro', 333, 1000) ->> 'total_centavos') = '333',
  'Cilantro: 0.333 × $10.00 = 333');
select pruebas.ok(public.ali_borrar_item_simple('a8000000-0000-4000-8000-000000000007'), 'El cilantro de prueba se quita (pendiente)');
select pruebas.ok((select agregado_por = pruebas.id_persona('ana@ejemplo.test') and not comprado and semana = pruebas.lunes() and movimiento_id is null
                     from public.ali_lista_simple where id = 'a8000000-0000-4000-8000-000000000001'),
  'Queda pendiente, en la semana de hoy y con quién lo agregó puesto por el servidor');
select pruebas.ok((public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', 'a8000000-0000-4000-8000-000000000008', '   Pan   de   caja ', 1000) ->> 'nombre') = 'Pan de caja',
  'El nombre se recorta y junta los espacios repetidos');
select pruebas.ok((select total_centavos is null from public.ali_lista_simple where id = 'a8000000-0000-4000-8000-000000000008'), 'Sin precio no hay total (no suma)');
select pruebas.ok(public.ali_borrar_item_simple('a8000000-0000-4000-8000-000000000008'), 'y se quita');
-- Validación (criterio 13)
select pruebas.falla($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', gen_random_uuid(), '', 1000)$$, 'Nombre vacío', '22023');
select pruebas.falla($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', gen_random_uuid(), '   ', 1000)$$, 'Nombre solo de espacios', '22023');
select pruebas.falla($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', gen_random_uuid(), null, 1000)$$, 'Nombre nulo', '22023');
select pruebas.falla($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', gen_random_uuid(), repeat('a', 81), 1000)$$, 'Nombre de 81 caracteres', '22023');
select pruebas.ok((public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', 'a8000000-0000-4000-8000-000000000009', repeat('b', 80), 1000) ->> 'nombre') = repeat('b', 80),
  'Nombre de 80 caracteres: sí');
select pruebas.ok(public.ali_borrar_item_simple('a8000000-0000-4000-8000-000000000009'), '(se quita)');
select pruebas.falla($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', gen_random_uuid(), 'Mal' || chr(7) || 'nombre', 1000)$$, 'Nombre con carácter de control', '22023');
select pruebas.falla($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', gen_random_uuid(), 'Algo', 0)$$, 'Cantidad 0', '22023');
select pruebas.falla($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', gen_random_uuid(), 'Algo', -1)$$, 'Cantidad negativa', '22023');
select pruebas.falla($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', gen_random_uuid(), 'Algo', 10000000)$$, 'Cantidad mayor que 9,999.999', '22023');
select pruebas.falla($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', gen_random_uuid(), 'Algo', null)$$, 'Cantidad nula', '22023');
select pruebas.falla($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', gen_random_uuid(), 'Algo', 1000, 0)$$, 'Precio 0', '22023');
select pruebas.falla($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', gen_random_uuid(), 'Algo', 1000, -1)$$, 'Precio negativo', '22023');
select pruebas.falla($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', gen_random_uuid(), 'Algo', 1000, 10000001)$$, 'Precio mayor que $100,000.00', '22023');
select pruebas.falla($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', gen_random_uuid(), 'Algo', 1000, null, pruebas.lunes() + 2)$$, 'Una semana que no es lunes', '22023');
select pruebas.falla($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', gen_random_uuid(), 'Algo', 1000, null, pruebas.lunes(700))$$, 'Una semana a casi dos años', '22023');
select pruebas.falla($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', null, 'Algo', 1000)$$, 'Sin id', '22023');
select pruebas.falla($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', gen_random_uuid(), 'Algo', 1000, null, null, now() + interval '2 days')$$, 'Agregado «en el futuro»', '22023');
select pruebas.falla($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', gen_random_uuid(), 'Algo', 1000, null, null, now() - interval '91 days')$$, 'Agregado hace más de 90 días', '22023');
-- Idempotencia por id (cola sin conexión)
select pruebas.ok((public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', 'a8000000-0000-4000-8000-000000000001', 'Leche', 2000, 2850) ->> 'ya_estaba') = 'true'
  and (select count(*) from public.ali_lista_simple where id = 'a8000000-0000-4000-8000-000000000001') = 1,
  'Reintentar el mismo producto con el mismo id no lo duplica (ya_estaba)');
select pruebas.ok((public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', 'a8000000-0000-4000-8000-000000000001', 'Otro nombre', 5, 1) ->> 'nombre') = 'Leche',
  '… y devuelve el renglón original (no lo pisa)');

select pruebas.como('alex@ejemplo.test');
select pruebas.falla($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', 'a8000000-0000-4000-8000-000000000001', 'Robo', 1000)$$,
  'Otra persona no reutiliza el id de un producto ajeno', '23505');
select pruebas.ok((public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', 'a8000000-0000-4000-8000-000000000004', 'Tortillas', 1000, 2400) ->> 'total_centavos') = '2400',
  'La pareja agrega tortillas (2400)');
select pruebas.ok((public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', 'a8000000-0000-4000-8000-000000000005', 'Arroz', 2500, 2540) ->> 'total_centavos') = '6350',
  'y arroz (2.5 × $25.40 = 6350)');
select pruebas.ok((select agregado_por = pruebas.id_persona('alex@ejemplo.test') from public.ali_lista_simple where id = 'a8000000-0000-4000-8000-000000000004'),
  'Cada renglón lleva quién lo agregó (atribución; el gasto es del hogar)');

-- ---------------------------------------------------------------- criterio 2: lo que queda
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.r('comprometido_centavos'), '28088', 'Criterio 2: comprometido 28088');
select pruebas.igual(pruebas.r('restante_centavos'), '121912', 'Criterio 2: restante 121912');
select pruebas.igual(pruebas.r('estado'), 'dentro', 'Criterio 2: estado dentro');
select pruebas.igual(pruebas.r('gastado_centavos') || '/' || pruebas.r('por_comprar_centavos') || '/' || pruebas.r('productos') || '/' || pruebas.r('comprados'),
  '0/28088/5/0', 'Nada gastado todavía: por comprar 28088 en 5 productos');
select pruebas.igual(pruebas.r('menu_gastado_centavos') || '/' || pruebas.r('menu_por_comprar_centavos'), '0/0', 'Sin menú todavía: el presupuesto funciona sin receta');
select pruebas.igual(pruebas.e(), 'dentro', 'El indicador coincide');
select pruebas.igual(pruebas.cuenta($$select * from public.ali_lista_simple$$), 5, 'La dueña ve los cinco renglones con sus precios');

-- ---------------------------------------------------------------- marcar comprado (criterio 3), regresar (criterio 14)
select pruebas.ok((public.ali_marcar_item_simple('a8000000-0000-4000-8000-000000000001', 3000) ->> 'total_centavos') = '6000', 'Leche comprada a $30.00 la pieza: 6000');
select pruebas.igual(pruebas.r('gastado_centavos') || '/' || pruebas.r('por_comprar_centavos') || '/' || pruebas.r('comprometido_centavos') || '/' || pruebas.r('restante_centavos'),
  '6000/22388/28388/121612', 'Criterio 3: gastado 6000, por comprar 22388, comprometido 28388, restante 121612');
select pruebas.ok((select comprado and comprado_por = pruebas.id_persona('ana@ejemplo.test') and comprado_en is not null from public.ali_lista_simple where id = 'a8000000-0000-4000-8000-000000000001'),
  'Queda quién y cuándo compró');
select pruebas.ok((public.ali_marcar_item_simple('a8000000-0000-4000-8000-000000000001', 3000) ->> 'ya_estaba') = 'true', 'Reintentar la misma compra es idempotente');
select pruebas.falla($$select public.ali_marcar_item_simple('a8000000-0000-4000-8000-000000000001', 3100)$$, 'Otra compra del mismo producto con otros datos: ya está comprado', '22023');
select pruebas.falla($$select public.ali_editar_item_simple('a8000000-0000-4000-8000-000000000001', 'Leche entera')$$, 'Un comprado no se edita', '22023');
select pruebas.falla($$select public.ali_borrar_item_simple('a8000000-0000-4000-8000-000000000001')$$, 'ni se quita', '22023');
select pruebas.falla($$update public.ali_lista_simple set nombre = 'x'$$, 'ni por escritura directa', '42501');
select pruebas.ok((public.ali_regresar_item_simple('a8000000-0000-4000-8000-000000000001') ->> 'comprado') = 'false', 'Un comprado sin movimiento vuelve a pendiente');
select pruebas.igual(pruebas.r('por_comprar_centavos') || '/' || pruebas.r('gastado_centavos'), '28388/0', 'Criterio 14: su costo (6000, con el precio del ticket) regresa a «por comprar»');
select pruebas.ok((select comprado_en is null and comprado_por is null from public.ali_lista_simple where id = 'a8000000-0000-4000-8000-000000000001'), 'y se borra quién y cuándo compró');
select pruebas.ok((public.ali_regresar_item_simple('a8000000-0000-4000-8000-000000000001') ->> 'ya_estaba') = 'true', 'Regresar un pendiente es idempotente');
select pruebas.falla($$select public.ali_marcar_item_simple('a8000000-0000-4000-8000-000000000001', 3000, null, now() + interval '3 days')$$, 'Comprado «en el futuro»', '22023');
select pruebas.falla($$select public.ali_marcar_item_simple('a8000000-0000-4000-8000-000000000001', 3000, null, now() - interval '100 days')$$, 'Comprado hace más de 90 días', '22023');
select pruebas.falla($$select public.ali_marcar_item_simple('a8000000-0000-4000-8000-000000000001', 0)$$, 'Precio 0 al marcar', '22023');
select pruebas.falla($$select public.ali_marcar_item_simple('a8000000-0000-4000-8000-000000000001', null, 0)$$, 'Cantidad 0 al marcar', '22023');
select pruebas.ok((public.ali_marcar_item_simple('a8000000-0000-4000-8000-000000000001', 3000, 2000) ->> 'total_centavos') = '6000', 'La leche vuelve a comprarse (corrigiendo precio y cantidad del ticket)');
select pruebas.ok((public.ali_editar_item_simple('a8000000-0000-4000-8000-000000000002', null, 1000, 3000) ->> 'total_centavos') = '3000', 'Editar un pendiente: jitomate 1 × $30.00 = 3000');
select pruebas.ok((public.ali_editar_item_simple('a8000000-0000-4000-8000-000000000002', null, 750, 3200) ->> 'total_centavos') = '2400', '(vuelve a 2400)');
select pruebas.ok((public.ali_editar_item_simple('a8000000-0000-4000-8000-000000000002', null, null, null, true) ->> 'total_centavos') is null, 'Quitar el precio deja el renglón sin precio');
select pruebas.igual(pruebas.r('por_comprar_centavos') || '/' || pruebas.r('sin_precio'), '19988/1', 'Sin precio no suma: por comprar 22388 − 2400 = 19988, y el resumen cuenta 1 sin precio');
select pruebas.falla($$select public.ali_editar_item_simple('a8000000-0000-4000-8000-000000000002', null, null, 100, true)$$, 'Precio nuevo y quitar precio a la vez', '22023');
select pruebas.ok((public.ali_editar_item_simple('a8000000-0000-4000-8000-000000000002', null, null, 3200) ->> 'total_centavos') = '2400', 'Se le vuelve a poner precio (2400)');
select pruebas.igual(pruebas.r('comprometido_centavos'), '28388', 'Comprometido otra vez 28388 (leche comprada)');

-- ---------------------------------------------------------------- familiar: desconectado (hoy) y conectado (cuando Papá se reconecte)
select pruebas.como('carla@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.ali_lista_simple$$) + pruebas.cuenta($$select * from public.ali_presupuesto_semanal$$), 0,
  'Papá desconectado (D32): la familiar no ve ni la lista ni el monto');
select pruebas.falla($$select pruebas.e()$$, 'ni el indicador', '42501');
select pruebas.falla($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', 'a8000000-0000-4000-8000-000000000010', 'Pan', 1000)$$, 'ni agrega', '42501');
select pruebas.como_postgres();
insert into public.hogar_conexion_papa (hogar_id, conectado) values ('b0000000-0000-4000-8000-000000000001', true);
select pruebas.como('carla@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.ali_lista_simple$$), 5, 'Papá conectado: la familiar ve la lista CON precios');
select pruebas.ok((select bool_and(precio_unitario_centavos is not null) from public.ali_lista_simple where nombre <> 'Pan'), '… los precios de los renglones sí');
select pruebas.igual(pruebas.cuenta($$select * from public.ali_presupuesto_semanal$$), 0, 'pero NO el monto (ni el del hogar ni los de las personas)');
select pruebas.igual(pruebas.e(), 'dentro', 'El indicador «Cabe» (dentro) sin cifras');
select pruebas.falla($$select pruebas.r('estado')$$, 'Pedir el resumen con cifras: no', '42501');
select pruebas.falla($$select pruebas.e(null, pruebas.id_persona('ana@ejemplo.test'))$$, 'Pedir el indicador de otra persona: no', '42501');
select pruebas.falla($$select pruebas.e(null, pruebas.id_persona('carla@ejemplo.test'))$$, 'ni el suyo (no tiene monto propio)', '42501');
select pruebas.ok(pg_typeof(public.ali_estado_presupuesto_simple('b0000000-0000-4000-8000-000000000001')) = 'text'::regtype
  and public.ali_estado_presupuesto_simple('b0000000-0000-4000-8000-000000000001') in ('sin_monto', 'dentro', 'cerca', 'pasado'),
  'El indicador es solo una palabra de cuatro posibles (no devuelve cifras)');
select pruebas.ok((public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', 'a8000000-0000-4000-8000-000000000010', 'Pan', 1000) ->> 'agregado_por') = pruebas.id_persona('carla@ejemplo.test')::text,
  'La familiar agrega un producto (sin precio): el gasto es del hogar');
select pruebas.ok((public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', 'a8000000-0000-4000-8000-000000000011', 'Pan dulce', 1000, 1500) ->> 'total_centavos') = '1500',
  'y otro con precio');
select pruebas.ok((public.ali_editar_item_simple('a8000000-0000-4000-8000-000000000010', 'Pan blanco') ->> 'nombre') = 'Pan blanco', 'Edita lo suyo');
select pruebas.falla($$select public.ali_editar_item_simple('a8000000-0000-4000-8000-000000000004', 'Tortillas de maíz')$$, 'No edita lo de otra persona', '42501');
select pruebas.falla($$select public.ali_borrar_item_simple('a8000000-0000-4000-8000-000000000004')$$, 'ni lo borra', '42501');
select pruebas.falla($$select public.ali_marcar_item_simple('a8000000-0000-4000-8000-000000000011', 1500)$$, 'No marca comprado (pide a dueño o pareja)', '42501');
select pruebas.falla($$select public.ali_regresar_item_simple('a8000000-0000-4000-8000-000000000001')$$, 'ni regresa un comprado', '42501');
select pruebas.falla($$select public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 999999)$$, 'ni fija el monto', '42501');
select pruebas.falla($$select public.ali_vincular_lote_simple('b0000000-0000-4000-8000-000000000001', gen_random_uuid(), array['a8000000-0000-4000-8000-000000000001']::uuid[])$$, 'ni liga con Finanzas', '42501');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas) values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 'Directo', 1000)$$,
  'ni inserta directo', '42501');
select pruebas.ok(public.ali_borrar_item_simple('a8000000-0000-4000-8000-000000000011'), 'Quita un producto suyo pendiente');

select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.r('sin_precio'), '1', 'La dueña ve 1 producto sin precio (el pan de la familiar)');
select pruebas.igual(pruebas.r('comprometido_centavos'), '28388', 'El pan sin precio no suma');
select pruebas.ok((public.ali_editar_item_simple('a8000000-0000-4000-8000-000000000010', null, null, 2200) ->> 'total_centavos') = '2200', 'La dueña edita cualquier pendiente (le pone precio al pan: 2200)');
select pruebas.ok(public.ali_borrar_item_simple('a8000000-0000-4000-8000-000000000010'), 'y puede quitar el de otra persona');

-- ---------------------------------------------------------------- umbrales (criterio 5) y sobregiro (criterio 4)
-- Comprometido: 28388.
select pruebas.ok((public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 28388) ->> 'monto_centavos') = '28388', 'Monto igual a lo comprometido');
select pruebas.igual(pruebas.r('restante_centavos') || '/' || pruebas.r('estado'), '0/cerca', 'Restante 0: «Ya casi»');
select pruebas.ok((public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 28387) ->> 'monto_centavos') = '28387', 'Un centavo menos');
select pruebas.igual(pruebas.r('restante_centavos') || '/' || pruebas.r('estado') || '/' || pruebas.r('sobregiro_centavos'), '-1/pasado/1', 'Restante −1: pasado (sobregiro 1)');
select pruebas.ok((public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 31542) ->> 'monto_centavos') = '31542', 'Monto en el borde del 10 %');
select pruebas.igual(pruebas.r('restante_centavos') || '/' || pruebas.r('estado'), '3154/cerca', 'Restante 3154 de 31542 (≤ 10 %): cerca');
select pruebas.ok((public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 31543) ->> 'monto_centavos') = '31543', 'Un centavo más de monto');
select pruebas.igual(pruebas.r('restante_centavos') || '/' || pruebas.r('estado'), '3155/dentro', 'Restante 3155 de 31543 (> 10 %): dentro');
select pruebas.ok((public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 31543, null, 2000) ->> 'umbral_cerca_pb') = '2000', 'El umbral se edita (20 %)');
select pruebas.igual(pruebas.r('estado'), 'cerca', 'Con 20 % el mismo restante es «Ya casi»');
select pruebas.ok((public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 31543) ->> 'umbral_cerca_pb') = '2000', 'Fijar el monto de nuevo sin umbral conserva el que había');
select pruebas.ok((public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 20000, null, 1000) ->> 'monto_centavos') = '20000', 'Criterio 4: monto bajo');
select pruebas.igual(pruebas.r('restante_centavos') || '/' || pruebas.r('sobregiro_centavos') || '/' || pruebas.r('estado'), '-8388/8388/pasado', 'Sobregiro 8388, estado pasado');
select pruebas.ok((public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', 'a8000000-0000-4000-8000-000000000012', 'Galletas', 1000, 3500) ->> 'total_centavos') = '3500',
  'Pasado del monto SIGUE permitido agregar (es una guía, no un tope)');
select pruebas.ok((public.ali_marcar_item_simple('a8000000-0000-4000-8000-000000000012', 3500) ->> 'comprado') = 'true', '… y marcar comprado');
select pruebas.ok(public.ali_regresar_item_simple('a8000000-0000-4000-8000-000000000012') is not null and public.ali_borrar_item_simple('a8000000-0000-4000-8000-000000000012'), '(se deshace)');
select pruebas.como('carla@ejemplo.test');
select pruebas.igual(pruebas.e(), 'pasado', 'La familiar ve «Se pasó» sin saber cuánto');
select pruebas.como('ana@ejemplo.test');
select pruebas.ok((public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 150000) ->> 'monto_centavos') = '150000', 'Se restaura el monto de $1,500.00');

-- ---------------------------------------------------------------- monto heredado (criterio 7) y umbral heredado
select pruebas.ok((public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(7), 160000) ->> 'monto_centavos') = '160000', 'Se fija $1,600.00 la semana que viene');
select pruebas.igual(pruebas.r('monto_centavos', pruebas.lunes(7)) || '/' || pruebas.r('monto_centavos', pruebas.lunes(14)) || '/' || pruebas.r('monto_centavos', pruebas.lunes()),
  '160000/160000/150000', 'Criterio 7: la siguiente y la de dos semanas usan 160000; la de hoy sigue en 150000');
select pruebas.ok((public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(-14), 130000, null, 500) ->> 'monto_centavos') = '130000', 'Un monto en una semana anterior');
select pruebas.igual(pruebas.r('monto_centavos', pruebas.lunes(-7)), '130000', 'La semana pasada lo hereda');
select pruebas.igual(pruebas.r('monto_centavos', pruebas.lunes(-21)), null, 'Una semana anterior a toda fijación no tiene monto');
select pruebas.igual(pruebas.e(pruebas.lunes(-21)), 'sin_monto', 'y su estado es sin_monto');
select pruebas.ok((public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', 'a8000000-0000-4000-8000-000000000024', 'Azúcar', 1000, 2000, null,
  ((pruebas.lunes(-17))::timestamp + interval '12 hours') at time zone 'America/Mexico_City') ->> 'semana') = pruebas.lunes(-21)::text, 'Un producto de hace tres semanas, de una semana sin monto');
select pruebas.ok((public.ali_marcar_item_simple('a8000000-0000-4000-8000-000000000024', null, null,
  ((pruebas.lunes(-16))::timestamp + interval '12 hours') at time zone 'America/Mexico_City') ->> 'comprado') = 'true', 'y comprado esa semana');
select pruebas.igual(pruebas.r('gastado_centavos', pruebas.lunes(-21)) || '/' || coalesce(pruebas.r('restante_centavos', pruebas.lunes(-21)), 'nulo') || '/' || pruebas.r('estado', pruebas.lunes(-21)),
  '2000/nulo/sin_monto', 'Criterio 6: sin monto, los totales de la lista se calculan igual y no hay «cuánto queda»');
select pruebas.igual(pruebas.r('umbral_cerca_pb', pruebas.lunes(-7)) || '/' || pruebas.r('umbral_cerca_pb', pruebas.lunes()), '500/1000',
  'Cada semana usa el umbral del monto que hereda');
select pruebas.ok((public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(21), 170000) ->> 'umbral_cerca_pb') = '1000',
  'Un monto nuevo hereda el umbral del último anterior (el de 160000: 1000)');

-- ---------------------------------------------------------------- semanas: arrastre, compra tardía, frontera (criterios 8 a 10 y 18)
select pruebas.ok((public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', 'a8000000-0000-4000-8000-000000000020', 'Aceite', 1000, 5000, pruebas.lunes(-7)) ->> 'semana')
  = pruebas.lunes(-7)::text, 'Un pendiente agregado la semana pasada');
select pruebas.igual(pruebas.r('por_comprar_centavos'), '27388', 'Criterio 8: cuenta en la semana de hoy (22388 por comprar + 5000 del aceite) …');
select pruebas.igual(pruebas.r('productos', pruebas.lunes(-7)), '0', '… y NO en la semana pasada (no se cuenta dos veces)');
select pruebas.ok((public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', 'a8000000-0000-4000-8000-000000000021', 'Sal', 1000, 1000, null,
  ((pruebas.lunes(-10))::timestamp + interval '12 hours') at time zone 'America/Mexico_City') ->> 'semana') = pruebas.lunes(-14)::text,
  'Un producto agregado hace diez días cae por omisión en la semana de esa fecha');
select pruebas.ok((public.ali_marcar_item_simple('a8000000-0000-4000-8000-000000000021', null, null,
  (pruebas.lunes()::timestamp - interval '1 minute') at time zone 'America/Mexico_City') ->> 'comprado') = 'true',
  'Se compra el domingo a las 23:59 (hora local)');
select pruebas.igual(pruebas.r('gastado_centavos', pruebas.lunes(-7)) || '/' || pruebas.r('productos', pruebas.lunes(-7)), '1000/1',
  'Criterio 10: cuenta en la semana que terminó');
select pruebas.igual(pruebas.r('gastado_centavos'), '6000', 'y NO en la de hoy (sigue el gastado de la leche: 6000)');
select pruebas.ok((public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', 'a8000000-0000-4000-8000-000000000022', 'Cebolla', 1000, 800, pruebas.lunes(),
  ((pruebas.lunes(-3))::timestamp + interval '12 hours') at time zone 'America/Mexico_City') ->> 'total_centavos') = '800', 'Otro producto');
select pruebas.ok((public.ali_marcar_item_simple('a8000000-0000-4000-8000-000000000022', null, null,
  pruebas.lunes()::timestamp at time zone 'America/Mexico_City') ->> 'comprado') = 'true', 'Comprado el lunes a las 00:00 (hora local)');
select pruebas.igual(pruebas.r('gastado_centavos'), '6800', 'Criterio 10: cuenta en la semana nueva');
select pruebas.igual(pruebas.r('gastado_centavos', pruebas.lunes(-7)), '1000', '… y la anterior no cambia');
select pruebas.ok((public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', 'a8000000-0000-4000-8000-000000000023', 'Huevo', 1000, 4000, null,
  ((pruebas.lunes(-5))::timestamp + interval '12 hours') at time zone 'America/Mexico_City') ->> 'semana') = pruebas.lunes(-7)::text, 'Un producto agregado la semana pasada');
select pruebas.ok((public.ali_marcar_item_simple('a8000000-0000-4000-8000-000000000023', 4000) ->> 'comprado') = 'true', 'y comprado hoy');
select pruebas.igual(pruebas.r('gastado_centavos'), '10800', 'Criterio 9: cuenta como gastado en la semana de hoy …');
select pruebas.igual(pruebas.r('gastado_centavos', pruebas.lunes(-7)), '1000', '… y no en la semana en que se agregó');
select pruebas.igual(pruebas.r('gastado_centavos') || '/' || pruebas.r('gastado_centavos', pruebas.lunes(-7)), '10800/1000',
  'Criterio 18: las semanas se calculan por separado');
select pruebas.falla($$select public.ali_marcar_item_simple('a8000000-0000-4000-8000-000000000020', 5000, null, now() - interval '60 days')$$,
  'No se compra un producto antes de haberlo agregado', '22023');
select pruebas.ok((public.ali_marcar_item_simple('a8000000-0000-4000-8000-000000000020', 5000) ->> 'comprado') = 'true', 'El aceite arrastrado se compra hoy');
select pruebas.igual(pruebas.r('gastado_centavos') || '/' || pruebas.r('por_comprar_centavos'), '15800/22388', 'y pasa de «por comprar» a gastado (10800 + 5000; por comprar vuelve a 22388)');

-- ---------------------------------------------------------------- por persona (llaves por persona)
select pruebas.igual(pruebas.r('monto_centavos', null, pruebas.id_persona('ana@ejemplo.test')), '40000', 'La dueña lee su resumen propio (monto 40000)');
select pruebas.ok(pruebas.r('productos', null, pruebas.id_persona('ana@ejemplo.test'))::int > 0
  and pruebas.r('productos', null, pruebas.id_persona('ana@ejemplo.test'))::int < pruebas.r('productos')::int,
  'Lleva solo lo que ELLA agregó (menos que el hogar)');
select pruebas.igual(pruebas.e(null, pruebas.id_persona('ana@ejemplo.test')), 'dentro', 'Su indicador propio');
select pruebas.falla($$select pruebas.r('estado', null, pruebas.id_persona('alex@ejemplo.test'))$$, 'La dueña NO ve el resumen propio de la pareja', '42501');
select pruebas.falla($$select pruebas.e(null, pruebas.id_persona('alex@ejemplo.test'))$$, 'ni su indicador', '42501');
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.r('monto_centavos', null, pruebas.id_persona('alex@ejemplo.test')) || '/' || pruebas.r('comprometido_centavos', null, pruebas.id_persona('alex@ejemplo.test')),
  '30000/8750', 'La pareja: monto 30000 y lo suyo (tortillas 2400 + arroz 6350 = 8750)');
select pruebas.falla($$select pruebas.r('estado', null, pruebas.id_persona('ana@ejemplo.test'))$$, 'La pareja NO ve el resumen propio de la dueña', '42501');
select pruebas.como('marta@ejemplo.test');
select pruebas.ok(pruebas.r('monto_centavos', null, pruebas.id_persona('ana@ejemplo.test')) = '40000' and pruebas.r('monto_centavos', null, pruebas.id_persona('alex@ejemplo.test')) = '30000',
  'La maestra lee el de cada persona (solo lectura)');
select pruebas.igual((pruebas.r('comprometido_centavos', null, pruebas.id_persona('ana@ejemplo.test')))::bigint + (pruebas.r('comprometido_centavos', null, pruebas.id_persona('alex@ejemplo.test')))::bigint,
  (pruebas.r('comprometido_centavos'))::bigint, 'Criterio 11: lo que agregó cada persona suma lo mismo que el comprometido del hogar (no se reparte el gasto)');

-- ---------------------------------------------------------------- el menú por ingrediente también resta (D36), sin contar doble
select pruebas.como_postgres();
insert into public.ali_ajustes (hogar_id, libro_casa_id) values ('b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001');
insert into public.ali_compras (id, hogar_id, cuenta, ingrediente_id, cantidad, solicitada_por) values
  ('a8300000-0000-4000-8000-000000000001', 'b0000000-0000-4000-8000-000000000001', 'casa',   'a8100000-0000-4000-8000-000000000001', 2,   pruebas.id_persona('ana@ejemplo.test')),
  ('a8300000-0000-4000-8000-000000000002', 'b0000000-0000-4000-8000-000000000001', 'dueno',  'a8100000-0000-4000-8000-000000000002', 1.5, pruebas.id_persona('ana@ejemplo.test')),
  ('a8300000-0000-4000-8000-000000000003', 'b0000000-0000-4000-8000-000000000001', 'pareja', 'a8100000-0000-4000-8000-000000000003', 1,   pruebas.id_persona('alex@ejemplo.test')),
  ('a8300000-0000-4000-8000-000000000004', 'b0000000-0000-4000-8000-000000000001', 'papa',   'a8100000-0000-4000-8000-000000000001', 10,  pruebas.id_persona('ana@ejemplo.test')),
  ('a8300000-0000-4000-8000-000000000005', 'b0000000-0000-4000-8000-000000000001', 'casa',   'a8100000-0000-4000-8000-000000000004', 1,   pruebas.id_persona('ana@ejemplo.test'));
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.r('menu_por_comprar_centavos') || '/' || pruebas.r('menu_gastado_centavos'), '18000/0',
  'Menú pendiente: casa 2 × 40.00 (8000) + dueño 1.5 × 50.00 real (7500) + pareja 1 × 5.00 (500) + casa 1 × 20.00 (2000); la lista de Papá no cuenta');
select pruebas.igual(pruebas.r('menu_con_precio_supuesto'), '3', 'Tres usan un precio base supuesto (se cuentan aparte)');
select pruebas.igual((pruebas.r('comprometido_centavos'))::bigint,
  (pruebas.r('gastado_centavos'))::bigint + (pruebas.r('por_comprar_centavos'))::bigint + 18000, 'El comprometido suma la lista simple Y el menú (mismo monto)');
select pruebas.igual(pruebas.r('menu_por_comprar_centavos', null, pruebas.id_persona('ana@ejemplo.test')), '7500', 'Por persona: la dueña solo cuenta su lista del menú');
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.r('menu_por_comprar_centavos', null, pruebas.id_persona('alex@ejemplo.test')), '500', 'La pareja solo cuenta la suya (500)');
create temp table ps_antes as select (public.ali_resumen_presupuesto_simple('b0000000-0000-4000-8000-000000000001') ->> 'comprometido_centavos')::bigint as comprometido;
grant select on ps_antes to authenticated;
select pruebas.ok((public.ali_marcar_comprada('a8300000-0000-4000-8000-000000000003', 3000, 'c4000000-0000-4000-8000-000000000002', p_tienda => 'a8200000-0000-4000-8000-000000000001') ->> 'estado_pago') = 'movimiento',
  'La pareja compra su ingrediente del menú (3000) con el flujo de siempre');
select pruebas.igual(pruebas.r('menu_gastado_centavos') || '/' || pruebas.r('menu_por_comprar_centavos'), '3000/17500', 'Pasa de «por comprar» (500) a gastado (3000): una sola vez');
select pruebas.igual((pruebas.r('comprometido_centavos'))::bigint, (select comprometido from ps_antes) + 2500, 'El comprometido sube solo la diferencia (3000 − 500), no 3000');
select pruebas.ok((public.ali_marcar_comprada('a8300000-0000-4000-8000-000000000005', 9000, 'c5000000-0000-4000-8000-000000000002', p_tienda => 'a8200000-0000-4000-8000-000000000001') ->> 'estado_pago') = 'movimiento',
  'La compra de la casa sale del libro compartido');
select pruebas.igual(pruebas.r('menu_gastado_centavos') || '/' || pruebas.r('menu_por_comprar_centavos') || '/' || pruebas.r('menu_con_precio_supuesto'), '12000/15500/1',
  'Menú: gastado 3000 + 9000; por comprar 8000 + 7500; queda un precio supuesto');
select pruebas.igual((pruebas.r('comprometido_centavos'))::bigint, (select comprometido from ps_antes) + 2500 + 7000, 'Y de nuevo solo la diferencia (9000 − 2000)');
select pruebas.como('carla@ejemplo.test');
select pruebas.igual(pruebas.e(), 'dentro', 'El indicador de la familiar incluye el menú (sigue dentro con 150000)');
select pruebas.como('ana@ejemplo.test');
select pruebas.ok((public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), (pruebas.r('comprometido_centavos'))::bigint - 1) ->> 'monto_centavos') is not null, 'Monto un centavo menos que lo comprometido (lista + menú)');
select pruebas.igual(pruebas.e(), 'pasado', 'El indicador cuenta también el menú');
select pruebas.como('carla@ejemplo.test');
select pruebas.igual(pruebas.e(), 'pasado', 'La familiar ve «Se pasó» por lista + menú');
select pruebas.como('ana@ejemplo.test');
select pruebas.ok((public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 150000) ->> 'monto_centavos') = '150000', 'Se restaura el monto');

-- ---------------------------------------------------------------- vincular el lote con el movimiento de Finanzas (opción B; criterio 17)
select pruebas.como_postgres();
-- Antes: tortillas compradas por Alex. Con leche (6000) son 8400.
select pruebas.como('alex@ejemplo.test');
select pruebas.ok((public.ali_marcar_item_simple('a8000000-0000-4000-8000-000000000004', 2400) ->> 'comprado') = 'true', 'La pareja marca las tortillas compradas (2400)');
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(pruebas.registrar('gasto', 'c5000000-0000-4000-8000-000000000002', current_setting('ps.gasto')::uuid, 8400,
                                    p_id => 'a8400000-0000-4000-8000-000000000001') is not null, 'Ana registra el gasto de 8400 en el libro de la casa (lo hace la app)');
select pruebas.ok(pruebas.registrar('gasto', 'c5000000-0000-4000-8000-000000000002', current_setting('ps.gasto')::uuid, 8399,
                                    p_id => 'a8400000-0000-4000-8000-000000000002') is not null, 'y otro de 8399 (para el caso de que no cuadre)');
select pruebas.ok(pruebas.registrar('gasto', 'c3000000-0000-4000-8000-000000000001', current_setting('ps.gasto')::uuid, 8400,
                                    p_id => 'a8400000-0000-4000-8000-000000000003') is not null, 'y uno de 8400 en el libro PERSONAL de Ana');
select pruebas.falla($$select public.ali_vincular_lote_simple('b0000000-0000-4000-8000-000000000001', 'a8400000-0000-4000-8000-000000000002',
  array['a8000000-0000-4000-8000-000000000001', 'a8000000-0000-4000-8000-000000000004']::uuid[])$$,
  'La suma (8400) debe ser EXACTAMENTE el monto del movimiento (8399)', '22023');
select pruebas.falla($$select public.ali_vincular_lote_simple('b0000000-0000-4000-8000-000000000001', 'a8400000-0000-4000-8000-000000000003',
  array['a8000000-0000-4000-8000-000000000001', 'a8000000-0000-4000-8000-000000000004']::uuid[])$$,
  'El movimiento debe ser del libro compartido de la casa (no del personal)', '22023');
select pruebas.falla($$select public.ali_vincular_lote_simple('b0000000-0000-4000-8000-000000000001', 'a8400000-0000-4000-8000-000000000001',
  array['a8000000-0000-4000-8000-000000000001', 'a8000000-0000-4000-8000-000000000005']::uuid[])$$,
  'Un producto pendiente no entra al lote', '22023');
select pruebas.falla($$select public.ali_vincular_lote_simple('b0000000-0000-4000-8000-000000000001', 'a8400000-0000-4000-8000-000000000001',
  array['a8000000-0000-4000-8000-000000000001', 'a8000000-0000-4000-8000-000000000001']::uuid[])$$, 'Productos repetidos', '22023');
select pruebas.falla($$select public.ali_vincular_lote_simple('b0000000-0000-4000-8000-000000000001', 'a8400000-0000-4000-8000-000000000001', array[]::uuid[])$$, 'Lote vacío', '22023');
select pruebas.falla($$select public.ali_vincular_lote_simple('b0000000-0000-4000-8000-000000000001', 'a8400000-0000-4000-8000-000000000001',
  array['a8000000-0000-4000-8000-000000000001', gen_random_uuid()]::uuid[])$$, 'Un producto que no existe', 'P0002');
select pruebas.falla($$select public.ali_vincular_lote_simple('b0000000-0000-4000-8000-000000000001', gen_random_uuid(),
  array['a8000000-0000-4000-8000-000000000001']::uuid[])$$, 'Un movimiento que no existe', 'P0002');
select pruebas.falla($$select public.ali_vincular_lote_simple('b0000000-0000-4000-8000-000000000001', (select movimiento_id from public.ali_compras where id = 'a8300000-0000-4000-8000-000000000005'),
  array['a8000000-0000-4000-8000-000000000001']::uuid[])$$, 'El movimiento de una compra del menú ya respalda otras compras', '22023');
select pruebas.como('carla@ejemplo.test');
select pruebas.falla($$select public.ali_vincular_lote_simple('b0000000-0000-4000-8000-000000000001', 'a8400000-0000-4000-8000-000000000001',
  array['a8000000-0000-4000-8000-000000000001', 'a8000000-0000-4000-8000-000000000004']::uuid[])$$, 'La familiar no liga', '42501');
select pruebas.como('marta@ejemplo.test');
select pruebas.falla($$select public.ali_vincular_lote_simple('b0000000-0000-4000-8000-000000000001', 'a8400000-0000-4000-8000-000000000001',
  array['a8000000-0000-4000-8000-000000000001', 'a8000000-0000-4000-8000-000000000004']::uuid[])$$, 'La maestra no liga (solo lectura)', '42501');
select pruebas.como('elena@ejemplo.test');
select pruebas.falla($$select public.ali_vincular_lote_simple('b0000000-0000-4000-8000-000000000001', 'a8400000-0000-4000-8000-000000000001',
  array['a8000000-0000-4000-8000-000000000001', 'a8000000-0000-4000-8000-000000000004']::uuid[])$$, 'Otro hogar no liga', '42501');
select pruebas.como('ana@ejemplo.test');
select pruebas.ok((public.ali_vincular_lote_simple('b0000000-0000-4000-8000-000000000001', 'a8400000-0000-4000-8000-000000000001',
  array['a8000000-0000-4000-8000-000000000001', 'a8000000-0000-4000-8000-000000000004']::uuid[]) ->> 'productos') = '2', 'Criterio 17: el lote de 8400 (2 productos) se liga al movimiento');
select pruebas.ok((public.ali_vincular_lote_simple('b0000000-0000-4000-8000-000000000001', 'a8400000-0000-4000-8000-000000000001',
  array['a8000000-0000-4000-8000-000000000001', 'a8000000-0000-4000-8000-000000000004']::uuid[]) ->> 'ya_estaba') = 'true', 'Repetirlo es idempotente');
select pruebas.igual((select count(*)::int from public.ali_lista_simple where movimiento_id = 'a8400000-0000-4000-8000-000000000001'), 2, 'Los dos quedan con su movimiento');
select pruebas.falla($$select public.ali_regresar_item_simple('a8000000-0000-4000-8000-000000000001')$$, 'Con movimiento ya no se regresa (se anula en Finanzas)', '22023');
select pruebas.falla($$select public.ali_editar_item_simple('a8000000-0000-4000-8000-000000000001', 'x')$$, 'ni se edita', '22023');
select pruebas.falla($$select public.ali_marcar_item_simple('a8000000-0000-4000-8000-000000000001', 1)$$, 'ni se vuelve a marcar con otros datos', '22023');
select pruebas.falla($$select public.ali_borrar_item_simple('a8000000-0000-4000-8000-000000000001')$$, 'ni se borra', '22023');
select pruebas.falla($$select public.ali_vincular_lote_simple('b0000000-0000-4000-8000-000000000001', 'a8400000-0000-4000-8000-000000000001', array['a8000000-0000-4000-8000-000000000001']::uuid[])$$,
  'El movimiento ya respalda más productos que el lote que se manda', '22023');
select pruebas.falla($$select public.ali_vincular_lote_simple('b0000000-0000-4000-8000-000000000001', 'a8400000-0000-4000-8000-000000000002', array['a8000000-0000-4000-8000-000000000001']::uuid[])$$,
  'Un producto ya ligado no se pasa a otro movimiento', '22023');
-- Movimiento anulado
select pruebas.ok(pruebas.registrar('anulacion', current_setting('ps.gasto')::uuid, 'c5000000-0000-4000-8000-000000000002', 8399,
                                    p_motivo => 'Error de captura (prueba)', p_anula => 'a8400000-0000-4000-8000-000000000002') is not null, 'Se anula el movimiento de 8399');
select pruebas.como('alex@ejemplo.test');
select pruebas.ok((public.ali_marcar_item_simple('a8000000-0000-4000-8000-000000000005') ->> 'comprado') = 'true', 'La pareja compra el arroz (6350)');
select pruebas.ok(pruebas.registrar('gasto', 'c5000000-0000-4000-8000-000000000002', current_setting('ps.gasto')::uuid, 6350,
                                    p_id => 'a8400000-0000-4000-8000-000000000004') is not null, 'La pareja (miembro del libro) registra el gasto de 6350');
select pruebas.ok((public.ali_vincular_lote_simple('b0000000-0000-4000-8000-000000000001', 'a8400000-0000-4000-8000-000000000004', array['a8000000-0000-4000-8000-000000000005']::uuid[]) ->> 'productos') = '1',
  'La pareja también liga (dueño y pareja)');
select pruebas.como('ana@ejemplo.test');
select pruebas.ok((public.ali_marcar_item_simple('a8000000-0000-4000-8000-000000000002') ->> 'comprado') = 'true', 'Se compra el jitomate');
select pruebas.falla($$select public.ali_vincular_lote_simple('b0000000-0000-4000-8000-000000000001', 'a8400000-0000-4000-8000-000000000002', array['a8000000-0000-4000-8000-000000000002']::uuid[])$$,
  'Un movimiento anulado no respalda compras', '22023');
select pruebas.ok(pruebas.registrar('gasto', 'c5000000-0000-4000-8000-000000000002', current_setting('ps.gasto')::uuid, 2400,
                                    p_id => 'a8400000-0000-4000-8000-000000000005') is not null, 'Se registra otro gasto de 2400');
select pruebas.ok(pruebas.registrar('anulacion', current_setting('ps.gasto')::uuid, 'c5000000-0000-4000-8000-000000000002', 2400,
                                    p_motivo => 'Error de captura (prueba)', p_anula => 'a8400000-0000-4000-8000-000000000005') is not null, 'y se anula');
select pruebas.falla($$select public.ali_vincular_lote_simple('b0000000-0000-4000-8000-000000000001', 'a8400000-0000-4000-8000-000000000005', array['a8000000-0000-4000-8000-000000000002']::uuid[])$$,
  'Un movimiento anulado (con el monto exacto) no respalda compras', '22023');
select pruebas.como_postgres();

-- Sin libro de la casa: no se liga (probado en otro hogar sin ajustes)
select pruebas.como('elena@ejemplo.test');
select pruebas.ok((public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000002', pruebas.lunes(), 50000) ->> 'monto_centavos') = '50000', 'Elena (dueña de otro hogar) fija el monto de SU hogar');
select pruebas.ok((public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000002', 'a8000000-0000-4000-8000-000000000030', 'Frijol', 1000, 3000) ->> 'total_centavos') = '3000', 'y agrega a SU lista');
select pruebas.ok((public.ali_marcar_item_simple('a8000000-0000-4000-8000-000000000030', 3000) ->> 'comprado') = 'true', 'y la marca');
select pruebas.falla($$select public.ali_vincular_lote_simple('b0000000-0000-4000-8000-000000000002', gen_random_uuid(), array['a8000000-0000-4000-8000-000000000030']::uuid[])$$,
  'Sin libro de la casa elegido por el dueño, no se liga', '22023');
select pruebas.igual(pruebas.r('comprometido_centavos', null, null, 'b0000000-0000-4000-8000-000000000002'), '3000', 'Su resumen solo cuenta lo suyo');

-- ---------------------------------------------------------------- ataques: cada cuenta, celda por celda de la sección 5
-- Maestra: lee todo, no escribe nada.
select pruebas.como('marta@ejemplo.test');
select pruebas.ok(pruebas.cuenta($$select * from public.ali_lista_simple$$) > 5, 'La maestra lee la lista (con precios)');
select pruebas.igual(pruebas.cuenta($$select * from public.ali_presupuesto_semanal where persona_id is null$$) > 0, true, 'y el monto del hogar');
select pruebas.ok(pruebas.r('estado') is not null and pruebas.e() is not null, 'y el resumen y el indicador (solo lectura)');
select pruebas.falla($$select public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 1000)$$, 'La maestra no fija montos', '42501');
select pruebas.falla($$select public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 1000, pruebas.id_persona('marta@ejemplo.test'))$$, 'ni el propio', '42501');
select pruebas.falla($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', gen_random_uuid(), 'Algo', 1000)$$, 'ni agrega', '42501');
select pruebas.falla($$select public.ali_editar_item_simple('a8000000-0000-4000-8000-000000000005', 'x')$$, 'ni edita', '42501');
select pruebas.falla($$select public.ali_borrar_item_simple('a8000000-0000-4000-8000-000000000020')$$, 'ni borra', '42501');
select pruebas.falla($$select public.ali_marcar_item_simple('a8000000-0000-4000-8000-000000000020', 1)$$, 'ni marca', '42501');
select pruebas.falla($$select public.ali_regresar_item_simple('a8000000-0000-4000-8000-000000000002')$$, 'ni regresa', '42501');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, agregado_por) values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 'Directo', 1000, pruebas.id_persona('marta@ejemplo.test'))$$,
  'ni inserta directo', '42501');
select pruebas.falla($$update public.ali_lista_simple set nombre = 'x'$$, 'ni edita directo', '42501');
select pruebas.falla($$delete from public.ali_lista_simple$$, 'ni borra directo', '42501');

-- Cuidadora: nada.
select pruebas.como('diana@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.ali_lista_simple$$) + pruebas.cuenta($$select * from public.ali_presupuesto_semanal$$), 0, 'La cuidadora no ve la lista ni el monto');
select pruebas.falla($$select pruebas.r('estado')$$, 'ni el resumen', '42501');
select pruebas.falla($$select pruebas.e()$$, 'ni el indicador', '42501');
select pruebas.falla($$select public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 1000)$$, 'ni fija', '42501');
select pruebas.falla($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', gen_random_uuid(), 'Algo', 1000)$$, 'ni agrega', '42501');
select pruebas.falla($$select public.ali_editar_item_simple('a8000000-0000-4000-8000-000000000005', 'x')$$, 'ni edita (no sabe que existe)', 'P0002');
select pruebas.igual(public.ali_borrar_item_simple('a8000000-0000-4000-8000-000000000020'), false, 'ni borra (no sabe que existe)');
select pruebas.falla($$select public.ali_marcar_item_simple('a8000000-0000-4000-8000-000000000020', 1)$$, 'ni marca', 'P0002');
select pruebas.falla($$select public.ali_regresar_item_simple('a8000000-0000-4000-8000-000000000002')$$, 'ni regresa', 'P0002');
select pruebas.falla($$select public.ali_vincular_lote_simple('b0000000-0000-4000-8000-000000000001', gen_random_uuid(), array['a8000000-0000-4000-8000-000000000020']::uuid[])$$, 'ni liga', '42501');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, agregado_por) values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 'Directo', 1000, pruebas.id_persona('diana@ejemplo.test'))$$,
  'ni inserta directo', '42501');

-- Casa («Hogar», la tablet pública): nada, tampoco escribe.
select pruebas.como('casa@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.ali_lista_simple$$) + pruebas.cuenta($$select * from public.ali_presupuesto_semanal$$), 0, 'Casa (tablet pública) no ve la lista ni el monto');
select pruebas.falla($$select pruebas.r('estado')$$, 'ni el resumen', '42501');
select pruebas.falla($$select pruebas.e()$$, 'ni el indicador', '42501');
select pruebas.falla($$select public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 1000)$$, 'ni fija', '42501');
select pruebas.falla($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', gen_random_uuid(), 'Algo', 1000)$$, 'ni agrega (esta tanda: la tablet no agrega)', '42501');
select pruebas.falla($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', gen_random_uuid(), 'Algo', 1000, null, null, null)$$, 'ni con el nombre y el PIN de otra persona (la sesión sigue siendo de Casa)', '42501');
select pruebas.falla($$select public.ali_editar_item_simple('a8000000-0000-4000-8000-000000000005', 'x')$$, 'ni edita', 'P0002');
select pruebas.igual(public.ali_borrar_item_simple('a8000000-0000-4000-8000-000000000020'), false, 'ni borra');
select pruebas.falla($$select public.ali_marcar_item_simple('a8000000-0000-4000-8000-000000000020', 1)$$, 'ni marca', 'P0002');
select pruebas.falla($$select public.ali_regresar_item_simple('a8000000-0000-4000-8000-000000000002')$$, 'ni regresa', 'P0002');
select pruebas.falla($$select public.ali_vincular_lote_simple('b0000000-0000-4000-8000-000000000001', gen_random_uuid(), array['a8000000-0000-4000-8000-000000000020']::uuid[])$$, 'ni liga', '42501');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, agregado_por) values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 'Directo', 1000, pruebas.id_persona('casa@ejemplo.test'))$$,
  'ni inserta directo', '42501');
select pruebas.falla($$insert into public.ali_presupuesto_semanal (hogar_id, semana, monto_centavos) values ('b0000000-0000-4000-8000-000000000001', pruebas.lunes(14), 5)$$, 'ni inserta un monto', '42501');

-- Otro hogar (Elena): nada del hogar de Ana, ni lo suyo mezcla.
select pruebas.como('elena@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.ali_lista_simple$$), 1, 'Elena solo ve su renglón');
select pruebas.igual(pruebas.cuenta($$select * from public.ali_presupuesto_semanal$$), 1, 'y su monto');
select pruebas.falla($$select pruebas.r('estado', null, null, 'b0000000-0000-4000-8000-000000000001')$$, 'No pide el resumen del hogar de Ana', '42501');
select pruebas.falla($$select pruebas.e(null, null, 'b0000000-0000-4000-8000-000000000001')$$, 'ni el indicador', '42501');
select pruebas.falla($$select public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 1)$$, 'ni fija el monto del hogar de Ana', '42501');
select pruebas.falla($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', gen_random_uuid(), 'Intruso', 1000)$$, 'ni agrega en el hogar de Ana', '42501');
select pruebas.falla($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000002', 'a8000000-0000-4000-8000-000000000005', 'Robo', 1000)$$, 'ni reutiliza el id de un producto del hogar de Ana', '23505');
select pruebas.falla($$select public.ali_editar_item_simple('a8000000-0000-4000-8000-000000000005', 'x')$$, 'ni edita lo de Ana (no sabe que existe)', 'P0002');
select pruebas.igual(public.ali_borrar_item_simple('a8000000-0000-4000-8000-000000000020'), false, 'ni lo borra');
select pruebas.falla($$select public.ali_marcar_item_simple('a8000000-0000-4000-8000-000000000020', 1)$$, 'ni lo marca', 'P0002');
select pruebas.falla($$select public.ali_regresar_item_simple('a8000000-0000-4000-8000-000000000004')$$, 'ni lo regresa', 'P0002');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, agregado_por) values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 'Directo', 1000, pruebas.id_persona('elena@ejemplo.test'))$$,
  'ni inserta directo en el hogar de Ana', '42501');
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(not exists (select 1 from public.ali_lista_simple where nombre = 'Frijol'), 'Y lo de Elena no aparece en la lista de Ana');

-- Anónimo: nada.
select pruebas.como_anon();
select pruebas.falla($$select * from public.ali_lista_simple$$, 'Sin sesión no se lee la lista', '42501');
select pruebas.falla($$select * from public.ali_presupuesto_semanal$$, 'ni el monto', '42501');
select pruebas.falla($$select public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 1000)$$, 'ni fija', '42501');
select pruebas.falla($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', gen_random_uuid(), 'Algo', 1000)$$, 'ni agrega', '42501');
select pruebas.falla($$select public.ali_resumen_presupuesto_simple('b0000000-0000-4000-8000-000000000001')$$, 'ni el resumen', '42501');
select pruebas.falla($$select public.ali_estado_presupuesto_simple('b0000000-0000-4000-8000-000000000001')$$, 'ni el indicador', '42501');
select pruebas.falla($$select public.ali_marcar_item_simple('a8000000-0000-4000-8000-000000000020', 1)$$, 'ni marca', '42501');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, agregado_por) values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 'Directo', 1000, pruebas.id_persona('ana@ejemplo.test'))$$,
  'ni inserta directo (aunque ponga el id de Ana)', '42501');
-- Un JWT con un sub falso (anon con sub de otra persona) tampoco entra.
select pruebas.como_anon(pruebas.id_usuario('ana@ejemplo.test'));
select pruebas.falla($$select * from public.ali_lista_simple$$, 'anon con el sub de Ana en el JWT tampoco lee', '42501');
select pruebas.falla($$select public.ali_estado_presupuesto_simple('b0000000-0000-4000-8000-000000000001')$$, 'ni el indicador', '42501');

-- service_role: solo lee (la escritura es por las RPC con sesión de persona).
select pruebas.como_servicio();
select pruebas.ok(pruebas.cuenta($$select * from public.ali_lista_simple$$) > 5, 'service_role lee (para respaldos y soporte)');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, agregado_por) values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 'Directo', 1000, pruebas.id_persona('ana@ejemplo.test'))$$,
  'pero no escribe directo', '42501');
select pruebas.falla($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', gen_random_uuid(), 'Algo', 1000)$$, 'ni ejecuta las RPC', '42501');

-- ---------------------------------------------------------------- guardias y restricciones (como postgres, saltando RLS y privilegios)
select pruebas.como_postgres();
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, agregado_por) values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', pruebas.lunes() + 1, 'X', 1000, pruebas.id_persona('ana@ejemplo.test'))$$,
  'Restricción: la semana es lunes', '23514');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, agregado_por) values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', pruebas.lunes(), ' X', 1000, pruebas.id_persona('ana@ejemplo.test'))$$,
  'Restricción: el nombre va recortado', '23514');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, agregado_por) values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', pruebas.lunes(), '', 1000, pruebas.id_persona('ana@ejemplo.test'))$$,
  'Restricción: el nombre no es vacío', '23514');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, agregado_por) values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', pruebas.lunes(), repeat('a', 81), 1000, pruebas.id_persona('ana@ejemplo.test'))$$,
  'Restricción: el nombre no pasa de 80', '23514');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, agregado_por) values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 'A' || chr(9) || 'B', 1000, pruebas.id_persona('ana@ejemplo.test'))$$,
  'Restricción: sin caracteres de control', '23514');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, agregado_por) values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 'X', 0, pruebas.id_persona('ana@ejemplo.test'))$$,
  'Restricción: cantidad mayor que cero', '23514');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, agregado_por) values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 'X', 10000000, pruebas.id_persona('ana@ejemplo.test'))$$,
  'Restricción: cantidad de hasta 9,999.999', '23514');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, precio_unitario_centavos, agregado_por) values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 'X', 1000, 0, pruebas.id_persona('ana@ejemplo.test'))$$,
  'Restricción: precio mayor que cero', '23514');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, precio_unitario_centavos, agregado_por) values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 'X', 1000, 10000001, pruebas.id_persona('ana@ejemplo.test'))$$,
  'Restricción: precio de hasta $100,000.00', '23514');
select pruebas.falla($$update public.ali_lista_simple set comprado = true where id = 'a8000000-0000-4000-8000-000000000003'$$,
  'Restricción: «comprado» exige quién y cuándo', '23514');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, agregado_por, comprado_en) values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 'X', 1000, pruebas.id_persona('ana@ejemplo.test'), now())$$,
  'Restricción: quién y cuándo sin «comprado»', '23514');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, agregado_por) values ('a8000000-0000-4000-8000-000000000020', 'b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 'Otra vez', 1000, pruebas.id_persona('ana@ejemplo.test'))$$,
  'Restricción: el id no se repite', '23505');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, agregado_por, comprado, comprado_en, comprado_por) values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 'X', 1000, pruebas.id_persona('ana@ejemplo.test'), true, now(), pruebas.id_persona('ana@ejemplo.test'))$$,
  'Guardia: un producto nuevo no entra ya comprado', '42501');
select pruebas.falla($$update public.ali_lista_simple set agregado_por = pruebas.id_persona('alex@ejemplo.test') where id = 'a8000000-0000-4000-8000-000000000020'$$, 'Guardia: quién agregó no cambia', '42501');
select pruebas.falla($$update public.ali_lista_simple set semana = pruebas.lunes() where id = 'a8000000-0000-4000-8000-000000000020'$$, 'Guardia: la semana no cambia', '42501');
select pruebas.falla($$update public.ali_lista_simple set agregado_en = now() - interval '1 hour' where id = 'a8000000-0000-4000-8000-000000000020'$$, 'Guardia: cuándo se agregó no cambia', '42501');
select pruebas.falla($$update public.ali_lista_simple set hogar_id = 'b0000000-0000-4000-8000-000000000002' where id = 'a8000000-0000-4000-8000-000000000020'$$, 'Guardia: el hogar no cambia', '42501');
select pruebas.falla($$update public.ali_lista_simple set nombre = 'Cambiado' where id = 'a8000000-0000-4000-8000-000000000020'$$, 'Guardia: un comprado no se edita ni para postgres', '42501');
select pruebas.falla($$delete from public.ali_lista_simple where id = 'a8000000-0000-4000-8000-000000000020'$$, 'Guardia: un comprado no se borra', '42501');
select pruebas.falla($$delete from public.ali_lista_simple where id = 'a8000000-0000-4000-8000-000000000001'$$, 'Guardia: uno con movimiento tampoco', '42501');
select pruebas.falla($$update public.ali_lista_simple set comprado = false, comprado_en = null, comprado_por = null where id = 'a8000000-0000-4000-8000-000000000001'$$,
  'Guardia: con movimiento no se regresa ni saltando las RPC', '42501');
select pruebas.falla($$update public.ali_lista_simple set movimiento_id = 'a8400000-0000-4000-8000-000000000002' where id = 'a8000000-0000-4000-8000-000000000001'$$,
  'Guardia: con movimiento no se cambia a otro', '42501');
select pruebas.ok((select count(*) = 0 from public.ali_lista_simple where movimiento_id is not null and not comprado), 'Ningún pendiente lleva movimiento');
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, agregado_por, movimiento_id) values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 'X', 1000, pruebas.id_persona('ana@ejemplo.test'), 'a8400000-0000-4000-8000-000000000001')$$,
  'Un producto nuevo no entra con movimiento', '42501');
select pruebas.falla($$insert into public.ali_presupuesto_semanal (hogar_id, semana, monto_centavos) values ('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 1000)$$, 'Restricción: un monto del hogar por semana', '23505');
select pruebas.falla($$insert into public.ali_presupuesto_semanal (hogar_id, persona_id, semana, monto_centavos) values ('b0000000-0000-4000-8000-000000000001', pruebas.id_persona('ana@ejemplo.test'), pruebas.lunes(), 1000)$$, 'Restricción: un monto por persona y semana', '23505');
select pruebas.falla($$insert into public.ali_presupuesto_semanal (hogar_id, semana, monto_centavos) values ('b0000000-0000-4000-8000-000000000001', pruebas.lunes(50) + 1, 1000)$$, 'Restricción: semana en lunes', '23514');
select pruebas.falla($$insert into public.ali_presupuesto_semanal (hogar_id, semana, monto_centavos) values ('b0000000-0000-4000-8000-000000000001', pruebas.lunes(50), 0)$$, 'Restricción: monto mayor que cero', '23514');
select pruebas.falla($$insert into public.ali_presupuesto_semanal (hogar_id, semana, monto_centavos) values ('b0000000-0000-4000-8000-000000000001', pruebas.lunes(50), 100000001)$$, 'Restricción: monto de hasta $1,000,000.00', '23514');
select pruebas.falla($$insert into public.ali_presupuesto_semanal (hogar_id, semana, monto_centavos, umbral_cerca_pb) values ('b0000000-0000-4000-8000-000000000001', pruebas.lunes(50), 1000, 5001)$$, 'Restricción: umbral de 0 a 5000', '23514');
select pruebas.falla($$insert into public.ali_presupuesto_semanal (hogar_id, persona_id, semana, monto_centavos) values ('b0000000-0000-4000-8000-000000000001', pruebas.id_persona('carla@ejemplo.test'), pruebas.lunes(50), 1000)$$,
  'Guardia: monto propio solo de dueño o pareja (la familiar no)', '22023');
select pruebas.falla($$insert into public.ali_presupuesto_semanal (hogar_id, persona_id, semana, monto_centavos) values ('b0000000-0000-4000-8000-000000000001', pruebas.id_persona('marta@ejemplo.test'), pruebas.lunes(50), 1000)$$,
  '… ni la maestra', '22023');
select pruebas.falla($$insert into public.ali_presupuesto_semanal (hogar_id, persona_id, semana, monto_centavos) values ('b0000000-0000-4000-8000-000000000001', pruebas.id_persona('elena@ejemplo.test'), pruebas.lunes(50), 1000)$$,
  '… ni una persona de otro hogar', '22023');
select pruebas.falla($$update public.ali_presupuesto_semanal set semana = pruebas.lunes(1) where persona_id is null and semana = pruebas.lunes()$$, 'Guardia: la semana de un monto no cambia', '42501');
select pruebas.falla($$update public.ali_presupuesto_semanal set persona_id = null where persona_id = pruebas.id_persona('ana@ejemplo.test')$$, 'Guardia: un monto propio no pasa a ser del hogar', '42501');
select pruebas.falla($$update public.ali_presupuesto_semanal set hogar_id = 'b0000000-0000-4000-8000-000000000002' where persona_id is null and semana = pruebas.lunes()$$, 'Guardia: el hogar de un monto no cambia', '42501');

-- ---------------------------------------------------------------- defensa en profundidad: la cuota de filas
select pruebas.falla($$insert into public.ali_lista_simple (id, hogar_id, semana, nombre, cantidad_milesimas, agregado_por)
  select gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 'Masivo', 1000, pruebas.id_persona('ana@ejemplo.test') from generate_series(1, 20001)$$,
  'Cuota: 20,000 renglones por hogar', '54000');
select pruebas.falla($$insert into public.ali_presupuesto_semanal (hogar_id, semana, monto_centavos)
  select 'b0000000-0000-4000-8000-000000000001', pruebas.lunes(7 * (20 + g)), 1000 from generate_series(1, 601) g$$, 'Cuota: 600 montos por hogar', '54000');

-- ---------------------------------------------------------------- el resumen coincide con el cálculo interno y con el dominio
select pruebas.ok(public.ali_simple_calcular('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), null, (now() at time zone 'America/Mexico_City')::date) ->> 'estado' in ('dentro', 'cerca', 'pasado'),
  'La función interna calcula igual que el resumen (solo se llama como dueño de la tabla)');
-- Arrastre con un «hoy» futuro: dos semanas después, lo pendiente de ahora cuenta en la semana de entonces, no en esta.
select pruebas.ok((public.ali_simple_calcular('b0000000-0000-4000-8000-000000000001', pruebas.lunes(14), null, pruebas.lunes(14) + 2) ->> 'productos')::int
  = (select count(*) from public.ali_lista_simple where not comprado and hogar_id = 'b0000000-0000-4000-8000-000000000001'), 'Hoy dentro de dos semanas: todo lo pendiente se arrastra a esa semana');
select pruebas.ok((public.ali_simple_calcular('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), null, pruebas.lunes(14) + 2) ->> 'productos')::int
  = (select count(*) from public.ali_lista_simple where hogar_id = 'b0000000-0000-4000-8000-000000000001' and comprado and comprado_en >= pruebas.lunes()::timestamp at time zone 'America/Mexico_City'
       and comprado_en < pruebas.lunes(7)::timestamp at time zone 'America/Mexico_City'), 'y esta semana ya solo muestra lo comprado en ella');

-- ---------------------------------------------------------------- persona dada de baja: conserva sus renglones, pierde el acceso
select pruebas.como_postgres();
select pruebas.ok((select count(*) from public.ali_lista_simple where agregado_por = pruebas.id_persona('alex@ejemplo.test')) = 2, 'Alex agregó dos productos');
update public.membresias set activa = false, hasta = now() where persona_id = pruebas.id_persona('alex@ejemplo.test');
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.ali_lista_simple$$) + pruebas.cuenta($$select * from public.ali_presupuesto_semanal$$), 0, 'Dada de baja, la pareja ya no ve la lista ni su monto');
select pruebas.falla($$select pruebas.r('estado')$$, 'ni el resumen', '42501');
select pruebas.falla($$select pruebas.e()$$, 'ni el indicador', '42501');
select pruebas.falla($$select public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 1000)$$, 'ni fija el monto', '42501');
select pruebas.falla($$select public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 1000, pruebas.id_persona('alex@ejemplo.test'))$$, 'ni el propio', '42501');
select pruebas.falla($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', gen_random_uuid(), 'Algo', 1000)$$, 'ni agrega', '42501');
select pruebas.falla($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', 'a8000000-0000-4000-8000-000000000004', 'Tortillas', 1000, 2400)$$, 'ni «reintenta» uno que ya había agregado', '42501');
select pruebas.falla($$select public.ali_editar_item_simple('a8000000-0000-4000-8000-000000000004', 'x')$$, 'ni edita lo suyo de antes', 'P0002');
select pruebas.igual(public.ali_borrar_item_simple('a8000000-0000-4000-8000-000000000004'), false, 'ni lo borra');
select pruebas.falla($$select public.ali_marcar_item_simple('a8000000-0000-4000-8000-000000000020', 1)$$, 'ni marca', 'P0002');
select pruebas.como('ana@ejemplo.test');
select pruebas.ok((select count(*) = 2 from public.ali_lista_simple where agregado_por = pruebas.id_persona('alex@ejemplo.test')), 'Sus renglones se conservan con su nombre (nadie hereda el gasto)');
select pruebas.ok((pruebas.r('comprometido_centavos'))::bigint > 0, 'y siguen sumando en el presupuesto del hogar');
select pruebas.falla($$select pruebas.r('estado', null, pruebas.id_persona('alex@ejemplo.test'))$$, 'La dueña sigue sin ver el monto propio de la pareja dada de baja', '42501');
select pruebas.como('marta@ejemplo.test');
select pruebas.ok(pruebas.r('monto_centavos', null, pruebas.id_persona('alex@ejemplo.test')) = '30000', 'La maestra sí lo lee (solo lectura)');
select pruebas.como_postgres();
update public.membresias set activa = false, hasta = now() where persona_id = pruebas.id_persona('carla@ejemplo.test');
select pruebas.como('carla@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.ali_lista_simple$$), 0, 'La familiar dada de baja (con Papá conectado) no ve nada');
select pruebas.falla($$select pruebas.e()$$, 'ni el indicador', '42501');
select pruebas.falla($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', gen_random_uuid(), 'Algo', 1000)$$, 'ni agrega', '42501');

-- ---------------------------------------------------------------- Papá se vuelve a desconectar: la familiar (activa) deja de ver y agregar
select pruebas.como_postgres();
update public.membresias set activa = true, hasta = null where persona_id = pruebas.id_persona('carla@ejemplo.test');
select pruebas.como('carla@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.ali_lista_simple$$) > 0, true, 'Reactivada y con Papá conectado, la familiar vuelve a ver la lista');
select pruebas.como_postgres();
update public.hogar_conexion_papa set conectado = false where hogar_id = 'b0000000-0000-4000-8000-000000000001';
select pruebas.como('carla@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.ali_lista_simple$$), 0, 'Con Papá otra vez desconectado: la familiar no ve la lista');
select pruebas.falla($$select pruebas.e()$$, 'ni el indicador', '42501');
select pruebas.falla($$select public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', gen_random_uuid(), 'Algo', 1000)$$, 'ni agrega', '42501');
select pruebas.como('ana@ejemplo.test');
select pruebas.ok((pruebas.r('estado')) is not null, 'La dueña no depende de la bandera: sigue viendo todo');
rollback;
