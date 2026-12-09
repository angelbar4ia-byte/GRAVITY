-- Alimentación · Presupuesto simple, 3.ª parte (20261170): quitar un monto semanal y desligar de la lista lo que se anuló en Finanzas.
-- Cuentas del seed: Ana dueña, Alex pareja, Carla familiar, Diana cuidadora, Casa («Hogar», la tablet pública), Marta maestra, Elena de otro hogar.
-- Cifras inventadas; todo relativo a la semana de hoy.
begin;
create function pruebas.lunes(p_desplaza integer default 0) returns date language sql stable
as $$ select date_trunc('week', (now() at time zone 'America/Mexico_City'))::date + p_desplaza $$;
create function pruebas.r(p_campo text, p_semana date default null, p_persona uuid default null, p_hogar uuid default 'b0000000-0000-4000-8000-000000000001')
returns text language sql
as $$ select public.ali_resumen_presupuesto_simple(p_hogar, p_semana, p_persona) ->> p_campo $$;
grant execute on function pruebas.lunes(integer), pruebas.r(text, date, uuid, uuid) to anon, authenticated, service_role;

-- ---------------------------------------------------------------- estructura
select pruebas.como_postgres();
select pruebas.ok(has_function_privilege('authenticated', 'public.ali_quitar_monto_semanal(uuid, date, uuid)', 'execute')
  and not has_function_privilege('anon', 'public.ali_quitar_monto_semanal(uuid, date, uuid)', 'execute')
  and not has_function_privilege('service_role', 'public.ali_quitar_monto_semanal(uuid, date, uuid)', 'execute'),
  'ali_quitar_monto_semanal: authenticated sí; anon y service_role no');
select pruebas.ok(not has_function_privilege('authenticated', 'public.ali8s_desligar_anulado()', 'execute')
  and not has_function_privilege('authenticated', 'public.ali8s_lista_guardia()', 'execute')
  and not has_function_privilege('anon', 'public.ali8s_desligar_anulado()', 'execute'),
  'El disparador y la guardia no se ejecutan desde la API');
select pruebas.ok(exists (select 1 from pg_trigger t where t.tgrelid = 'public.fin_movimientos'::regclass and t.tgname = 'ali8s_z_desligar' and not t.tgisinternal),
  'Hay un disparador de desligado en fin_movimientos');
select pruebas.ok(not has_table_privilege('authenticated', 'public.ali_presupuesto_semanal', 'delete'), 'Nadie borra un monto directo: solo por la función');

-- ---------------------------------------------------------------- quitar el monto
select pruebas.como('ana@ejemplo.test');
select pruebas.ok((public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 150000) ->> 'monto_centavos') = '150000', 'Se fija $1,500.00 esta semana');
select pruebas.ok((public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(7), 160000, null, 2000) ->> 'monto_centavos') = '160000', 'y $1,600.00 (umbral 20 %) la próxima');
select pruebas.ok((public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 40000, pruebas.id_persona('ana@ejemplo.test')) ->> 'monto_centavos') = '40000', 'y su monto propio');
select pruebas.igual(pruebas.r('monto_centavos', pruebas.lunes(14)), '160000', 'Dos semanas adelante hereda 160000');
select pruebas.ok((public.ali_quitar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(7)) ->> 'quitado') = 'true', 'La dueña quita el monto de la próxima semana');
select pruebas.igual(pruebas.r('monto_centavos', pruebas.lunes(14)) || '/' || pruebas.r('monto_centavos', pruebas.lunes(7)) || '/' || pruebas.r('umbral_cerca_pb', pruebas.lunes(7)),
  '150000/150000/1000', 'Esas semanas vuelven a heredar el monto anterior (150000) y su umbral');
select pruebas.igual(pruebas.r('monto_centavos'), '150000', 'La de hoy no cambia');
select pruebas.ok((public.ali_quitar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(7)) ->> 'quitado') = 'false', 'Quitarlo otra vez es idempotente (quitado = false)');
select pruebas.ok((select count(*) = 1 from public.ali_presupuesto_semanal where persona_id is null), 'Queda una sola fila del hogar');
select pruebas.ok((public.ali_quitar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes()) ->> 'quitado') = 'true', 'Se quita también el de hoy');
select pruebas.igual(coalesce(pruebas.r('monto_centavos'), 'nulo') || '/' || pruebas.r('estado') || '/' || coalesce(pruebas.r('restante_centavos'), 'nulo'), 'nulo/sin_monto/nulo',
  'Vuelta a «sin monto»: sin restante y con estado sin_monto');
select pruebas.igual(public.ali_estado_presupuesto_simple('b0000000-0000-4000-8000-000000000001'), 'sin_monto', 'y el indicador también');
select pruebas.igual(pruebas.r('monto_centavos', null, pruebas.id_persona('ana@ejemplo.test')), '40000', 'El monto propio no se tocó');
select pruebas.ok((public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', 'a9000000-0000-4000-8000-000000000001', 'Leche', 2000, 2850) ->> 'total_centavos') = '5700', 'Sin monto la lista sigue funcionando');
select pruebas.igual(pruebas.r('comprometido_centavos'), '5700', '… y suma');
select pruebas.ok((public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 150000) ->> 'monto_centavos') = '150000', 'Se puede volver a fijar después de quitarlo');
select pruebas.ok((public.ali_quitar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), pruebas.id_persona('ana@ejemplo.test')) ->> 'quitado') = 'true', 'La dueña quita su monto propio');
select pruebas.igual(coalesce(pruebas.r('monto_centavos', null, pruebas.id_persona('ana@ejemplo.test')), 'nulo'), 'nulo', 'y su resumen propio queda sin monto');
select pruebas.igual(pruebas.r('monto_centavos'), '150000', 'El del hogar sigue');
-- Validaciones
select pruebas.falla($$select public.ali_quitar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes() + 1)$$, 'La semana a quitar empieza en lunes', '22023');
select pruebas.falla($$select public.ali_quitar_monto_semanal('b0000000-0000-4000-8000-000000000001', null)$$, 'Semana nula', '22023');
select pruebas.ok((public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(-7), 130000) ->> 'monto_centavos') = '130000', 'Se fija un monto de la semana pasada (fijar sí se permite)');
select pruebas.falla($$select public.ali_quitar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(-7))$$, 'Una semana pasada NO se quita (cambiaría lo ya visto)', '22023');
select pruebas.falla($$select public.ali_quitar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(-700))$$, 'ni una muy antigua', '22023');
select pruebas.igual(pruebas.r('monto_centavos', pruebas.lunes(-7)), '130000', 'y sigue ahí');
select pruebas.falla($$select public.ali_quitar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), pruebas.id_persona('alex@ejemplo.test'))$$,
  'La dueña NO quita el monto propio de la pareja', '42501');
select pruebas.falla($$delete from public.ali_presupuesto_semanal$$, 'ni lo borra directo', '42501');

select pruebas.como('alex@ejemplo.test');
select pruebas.ok((public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 30000, pruebas.id_persona('alex@ejemplo.test')) ->> 'monto_centavos') = '30000', 'La pareja fija su monto propio');
select pruebas.falla($$select public.ali_quitar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), pruebas.id_persona('ana@ejemplo.test'))$$,
  'La pareja NO quita el monto propio de la dueña', '42501');
select pruebas.ok((public.ali_quitar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), pruebas.id_persona('alex@ejemplo.test')) ->> 'quitado') = 'true', 'La pareja quita el suyo');
select pruebas.ok((public.ali_quitar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes()) ->> 'quitado') = 'true', 'La pareja también quita el del hogar (como fijarlo)');
select pruebas.igual(pruebas.r('monto_centavos'), '130000', 'Sin el de esta semana hereda el de la semana pasada (130000)');
select pruebas.ok((public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), 150000) ->> 'monto_centavos') = '150000', 'Se vuelve a fijar');

-- Ataques: quién NO quita
select pruebas.como_postgres();
insert into public.hogar_conexion_papa (hogar_id, conectado) values ('b0000000-0000-4000-8000-000000000001', true);
select pruebas.como('carla@ejemplo.test');
select pruebas.falla($$select public.ali_quitar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes())$$, 'La familiar (aun con Papá conectado) no quita', '42501');
select pruebas.falla($$select public.ali_quitar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), pruebas.id_persona('carla@ejemplo.test'))$$, 'ni el «propio»', '42501');
select pruebas.como('marta@ejemplo.test');
select pruebas.falla($$select public.ali_quitar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes())$$, 'La cuenta maestra no quita (solo lectura)', '42501');
select pruebas.falla($$select public.ali_quitar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), pruebas.id_persona('marta@ejemplo.test'))$$, 'ni el «propio»', '42501');
select pruebas.como('diana@ejemplo.test');
select pruebas.falla($$select public.ali_quitar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes())$$, 'La cuidadora no quita', '42501');
select pruebas.como('casa@ejemplo.test');
select pruebas.falla($$select public.ali_quitar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes())$$, 'Casa (la tablet pública) no quita', '42501');
select pruebas.como('elena@ejemplo.test');
select pruebas.falla($$select public.ali_quitar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes())$$, 'Otro hogar no quita el monto de Ana', '42501');
select pruebas.falla($$select public.ali_quitar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes(), pruebas.id_persona('elena@ejemplo.test'))$$, 'ni con su propia persona', '42501');
select pruebas.ok((public.ali_fijar_monto_semanal('b0000000-0000-4000-8000-000000000002', pruebas.lunes(), 50000) ->> 'monto_centavos') = '50000', 'Elena fija el de su hogar');
select pruebas.ok((public.ali_quitar_monto_semanal('b0000000-0000-4000-8000-000000000002', pruebas.lunes()) ->> 'quitado') = 'true', 'y lo quita');
select pruebas.como_anon();
select pruebas.falla($$select public.ali_quitar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes())$$, 'anon no quita', '42501');
select pruebas.como_anon(pruebas.id_usuario('ana@ejemplo.test'));
select pruebas.falla($$select public.ali_quitar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes())$$, 'ni con un sub falso de Ana', '42501');
select pruebas.como_servicio();
select pruebas.falla($$select public.ali_quitar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes())$$, 'service_role no ejecuta la función', '42501');
select pruebas.como_postgres();
select pruebas.ok((select count(*) = 1 from public.ali_presupuesto_semanal where hogar_id = 'b0000000-0000-4000-8000-000000000001' and persona_id is null and semana = pruebas.lunes()),
  'Después de los ataques el monto de Ana sigue intacto');
update public.membresias set activa = false, hasta = now() where persona_id = pruebas.id_persona('alex@ejemplo.test');
select pruebas.como('alex@ejemplo.test');
select pruebas.falla($$select public.ali_quitar_monto_semanal('b0000000-0000-4000-8000-000000000001', pruebas.lunes())$$, 'La pareja dada de baja no quita', '42501');
select pruebas.como_postgres();
update public.membresias set activa = true, hasta = null where persona_id = pruebas.id_persona('alex@ejemplo.test');

-- ---------------------------------------------------------------- desligar lo anulado
insert into public.ali_ajustes (hogar_id, libro_casa_id) values ('b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000001');
select set_config('ps.gasto', public.ali7_cuenta_gasto_por_omision('b0000000-0000-4000-8000-000000000001')::text, true);
select pruebas.como('ana@ejemplo.test');
select pruebas.ok((public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', 'a9000000-0000-4000-8000-000000000002', 'Pan', 1000, 1500) ->> 'total_centavos') = '1500', 'Pan 1500');
select pruebas.ok((public.ali_agregar_item_simple('b0000000-0000-4000-8000-000000000001', 'a9000000-0000-4000-8000-000000000003', 'Huevo', 1000, 4000) ->> 'total_centavos') = '4000', 'Huevo 4000');
select pruebas.ok((public.ali_marcar_item_simple('a9000000-0000-4000-8000-000000000001', 2850) ->> 'comprado') = 'true', 'Se compra la leche (5700)');
select pruebas.ok((public.ali_marcar_item_simple('a9000000-0000-4000-8000-000000000002') ->> 'comprado') = 'true', 'el pan (1500)');
select pruebas.ok((public.ali_marcar_item_simple('a9000000-0000-4000-8000-000000000003') ->> 'comprado') = 'true', 'y el huevo (4000)');
select pruebas.ok(pruebas.registrar('gasto', 'c5000000-0000-4000-8000-000000000002', current_setting('ps.gasto')::uuid, 7200, p_id => 'a9400000-0000-4000-8000-000000000001') is not null,
  'La app registra el gasto de 7200 en el libro de la casa (leche + pan)');
select pruebas.ok(pruebas.registrar('gasto', 'c5000000-0000-4000-8000-000000000002', current_setting('ps.gasto')::uuid, 4000, p_id => 'a9400000-0000-4000-8000-000000000002') is not null,
  'y otro de 4000 (el huevo)');
select pruebas.ok((public.ali_vincular_lote_simple('b0000000-0000-4000-8000-000000000001', 'a9400000-0000-4000-8000-000000000001',
  array['a9000000-0000-4000-8000-000000000001', 'a9000000-0000-4000-8000-000000000002']::uuid[]) ->> 'productos') = '2', 'Se ligan leche y pan al primero');
select pruebas.ok((public.ali_vincular_lote_simple('b0000000-0000-4000-8000-000000000001', 'a9400000-0000-4000-8000-000000000002',
  array['a9000000-0000-4000-8000-000000000003']::uuid[]) ->> 'productos') = '1', 'y el huevo al segundo');
select pruebas.igual((select count(*)::int from public.ali_lista_simple where movimiento_id is not null), 3, 'Tres renglones ligados');
select pruebas.igual(pruebas.r('gastado_centavos'), '11200', 'Gastado 11200');
-- Antes de anular nada se puede saltar la guardia
select pruebas.como_postgres();
select pruebas.falla($$update public.ali_lista_simple set movimiento_id = null where id = 'a9000000-0000-4000-8000-000000000001'$$,
  'Guardia: sin anulación un movimiento no se suelta, ni siendo postgres', '42501');
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$update public.ali_lista_simple set movimiento_id = null where id = 'a9000000-0000-4000-8000-000000000001'$$, 'ni la dueña por escritura directa', '42501');
select pruebas.falla($$select public.ali_regresar_item_simple('a9000000-0000-4000-8000-000000000001')$$, 'ni regresando a pendiente', '22023');

-- Anular el primero
select pruebas.ok(pruebas.registrar('anulacion', current_setting('ps.gasto')::uuid, 'c5000000-0000-4000-8000-000000000002', 7200,
  p_motivo => 'Se capturó mal el monto (prueba)', p_anula => 'a9400000-0000-4000-8000-000000000001') is not null, 'Se ANULA en Finanzas el movimiento de 7200');
select pruebas.igual((select count(*)::int from public.ali_lista_simple where movimiento_id = 'a9400000-0000-4000-8000-000000000001'), 0, 'Leche y pan quedan desligados solos');
select pruebas.igual((select count(*)::int from public.ali_lista_simple where movimiento_id = 'a9400000-0000-4000-8000-000000000002'), 1, 'El huevo (otro movimiento) sigue ligado');
select pruebas.ok((select bool_and(comprado and comprado_en is not null and comprado_por = pruebas.id_persona('ana@ejemplo.test') and total_centavos is not null)
                     from public.ali_lista_simple where id in ('a9000000-0000-4000-8000-000000000001', 'a9000000-0000-4000-8000-000000000002')),
  'Siguen comprados, con su precio, su fecha y quién compró (campos de compra coherentes)');
select pruebas.igual(pruebas.r('gastado_centavos'), '11200', 'El gastado de la semana no cambió: la compra ocurrió');
select pruebas.ok((select count(*) = 1 from public.fin_movimientos where anula_a = 'a9400000-0000-4000-8000-000000000001'), 'El libro conserva la anulación (solo-agregar: nada se borró)');
select pruebas.ok((select count(*) = 1 from public.fin_movimientos where id = 'a9400000-0000-4000-8000-000000000001'), 'y el movimiento original');
-- Ahora se puede cerrar la compra otra vez con otro movimiento
select pruebas.falla($$select public.ali_vincular_lote_simple('b0000000-0000-4000-8000-000000000001', 'a9400000-0000-4000-8000-000000000001',
  array['a9000000-0000-4000-8000-000000000001', 'a9000000-0000-4000-8000-000000000002']::uuid[])$$, 'No se vuelve a ligar al movimiento anulado', '22023');
select pruebas.ok(pruebas.registrar('gasto', 'c5000000-0000-4000-8000-000000000002', current_setting('ps.gasto')::uuid, 7200, p_id => 'a9400000-0000-4000-8000-000000000003') is not null,
  'La app registra el movimiento correcto de 7200');
select pruebas.ok((public.ali_vincular_lote_simple('b0000000-0000-4000-8000-000000000001', 'a9400000-0000-4000-8000-000000000003',
  array['a9000000-0000-4000-8000-000000000001', 'a9000000-0000-4000-8000-000000000002']::uuid[]) ->> 'ya_estaba') = 'false', 'Se cierra la compra otra vez con el movimiento nuevo');
select pruebas.igual((select count(*)::int from public.ali_lista_simple where movimiento_id = 'a9400000-0000-4000-8000-000000000003'), 2, 'Quedan ligados al nuevo');
-- Con el nuevo movimiento vuelve a regir la guardia
select pruebas.falla($$select public.ali_regresar_item_simple('a9000000-0000-4000-8000-000000000001')$$, 'Ligado al nuevo: no se regresa', '22023');
select pruebas.como_postgres();
select pruebas.falla($$update public.ali_lista_simple set movimiento_id = null where id = 'a9000000-0000-4000-8000-000000000001'$$, 'ni se suelta a mano (el nuevo no está anulado)', '42501');
-- Defensa en profundidad: aunque el movimiento esté anulado, solo se suelta; nada más cambia
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(pruebas.registrar('anulacion', current_setting('ps.gasto')::uuid, 'c5000000-0000-4000-8000-000000000002', 4000,
  p_motivo => 'Se capturó mal (prueba)', p_anula => 'a9400000-0000-4000-8000-000000000002') is not null, 'Se anula el movimiento del huevo');
select pruebas.ok((select movimiento_id is null and comprado from public.ali_lista_simple where id = 'a9000000-0000-4000-8000-000000000003'), 'El huevo queda desligado');
select pruebas.como_postgres();
-- Un renglón ligado a un movimiento anulado que se intente CAMBIAR además de soltar se rechaza (se prepara con el trigger apagado)
alter table public.fin_movimientos disable trigger ali8s_z_desligar;
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(pruebas.registrar('anulacion', current_setting('ps.gasto')::uuid, 'c5000000-0000-4000-8000-000000000002', 7200,
  p_motivo => 'Otra vez (prueba)', p_anula => 'a9400000-0000-4000-8000-000000000003') is not null, 'Se anula el tercer movimiento con el disparador apagado');
select pruebas.como_postgres();
alter table public.fin_movimientos enable trigger ali8s_z_desligar;
select pruebas.igual((select count(*)::int from public.ali_lista_simple where movimiento_id = 'a9400000-0000-4000-8000-000000000003'), 2, 'Quedaron ligados a un movimiento anulado (caso de datos viejos)');
select pruebas.falla($$update public.ali_lista_simple set movimiento_id = null, nombre = 'Cambiado' where id = 'a9000000-0000-4000-8000-000000000001'$$,
  'Guardia: soltar y a la vez cambiar el nombre, no', '42501');
select pruebas.falla($$update public.ali_lista_simple set movimiento_id = null, precio_unitario_centavos = 1 where id = 'a9000000-0000-4000-8000-000000000001'$$, 'ni el precio', '42501');
select pruebas.falla($$update public.ali_lista_simple set movimiento_id = null, comprado = false, comprado_en = null, comprado_por = null where id = 'a9000000-0000-4000-8000-000000000001'$$,
  'ni soltar y regresar a pendiente de un golpe', '42501');
select pruebas.falla($$update public.ali_lista_simple set movimiento_id = null, comprado_en = now() - interval '1 day' where id = 'a9000000-0000-4000-8000-000000000001'$$, 'ni cambiar cuándo se compró', '42501');
select pruebas.falla($$update public.ali_lista_simple set movimiento_id = 'a9400000-0000-4000-8000-000000000001' where id = 'a9000000-0000-4000-8000-000000000001'$$,
  'ni pasarlo a otro movimiento (aunque sea anulado)', '42501');
update public.ali_lista_simple set movimiento_id = null where id = 'a9000000-0000-4000-8000-000000000001';
select pruebas.ok((select movimiento_id is null and comprado from public.ali_lista_simple where id = 'a9000000-0000-4000-8000-000000000001'),
  'Solo soltar un movimiento que SÍ está anulado sí pasa');

-- Otros movimientos no tocan la lista
select pruebas.como_postgres();
update public.ali_lista_simple set movimiento_id = null where id = 'a9000000-0000-4000-8000-000000000002';
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(pruebas.registrar('gasto', 'c5000000-0000-4000-8000-000000000002', current_setting('ps.gasto')::uuid, 1500, p_id => 'a9400000-0000-4000-8000-000000000004') is not null, 'Otro gasto de la casa');
select pruebas.ok((public.ali_vincular_lote_simple('b0000000-0000-4000-8000-000000000001', 'a9400000-0000-4000-8000-000000000004', array['a9000000-0000-4000-8000-000000000002']::uuid[]) ->> 'productos') = '1', 'Se liga el pan a ese');
select pruebas.ok(pruebas.registrar('gasto', 'c5000000-0000-4000-8000-000000000002', current_setting('ps.gasto')::uuid, 777, p_id => 'a9400000-0000-4000-8000-000000000005') is not null, 'Un gasto cualquiera que no es de la lista');
select pruebas.ok(pruebas.registrar('anulacion', current_setting('ps.gasto')::uuid, 'c5000000-0000-4000-8000-000000000002', 777,
  p_motivo => 'Sin relación (prueba)', p_anula => 'a9400000-0000-4000-8000-000000000005') is not null, 'y se anula');
select pruebas.igual((select movimiento_id::text from public.ali_lista_simple where id = 'a9000000-0000-4000-8000-000000000002'), 'a9400000-0000-4000-8000-000000000004',
  'Anular un movimiento ajeno a la lista no desliga nada');
-- Anular lo ligado por otra persona del hogar (la pareja es miembro del libro) también desliga
select pruebas.como('alex@ejemplo.test');
select pruebas.ok(pruebas.registrar('anulacion', current_setting('ps.gasto')::uuid, 'c5000000-0000-4000-8000-000000000002', 1500,
  p_motivo => 'Lo anula la pareja (prueba)', p_anula => 'a9400000-0000-4000-8000-000000000004') is not null, 'La pareja anula ese movimiento');
select pruebas.igual((select count(*)::int from public.ali_lista_simple where movimiento_id is not null), 0, 'Ya no queda ningún renglón ligado');
select pruebas.como('ana@ejemplo.test');
select pruebas.ok((public.ali_regresar_item_simple('a9000000-0000-4000-8000-000000000002') ->> 'comprado') = 'false', 'Un desligado se puede regresar a pendiente (sin movimiento)');
-- Aislamiento entre hogares
select pruebas.como('elena@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.ali_lista_simple$$), 0, 'Elena no ve nada de la lista de Ana');
select pruebas.falla($$select public.ali_vincular_lote_simple('b0000000-0000-4000-8000-000000000001', 'a9400000-0000-4000-8000-000000000003', array['a9000000-0000-4000-8000-000000000001']::uuid[])$$,
  'ni liga con un movimiento anulado de Ana', '42501');
select pruebas.como('carla@ejemplo.test');
select pruebas.falla($$select public.ali_vincular_lote_simple('b0000000-0000-4000-8000-000000000001', 'a9400000-0000-4000-8000-000000000003', array['a9000000-0000-4000-8000-000000000001']::uuid[])$$,
  'La familiar tampoco liga', '42501');
select pruebas.como('marta@ejemplo.test');
select pruebas.falla($$select public.ali_vincular_lote_simple('b0000000-0000-4000-8000-000000000001', 'a9400000-0000-4000-8000-000000000003', array['a9000000-0000-4000-8000-000000000001']::uuid[])$$,
  'ni la maestra', '42501');
rollback;
