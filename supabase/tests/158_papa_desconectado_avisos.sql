-- Papá desconectado en el SERVIDOR: la bandera `hogar_conexion_papa` cubre TODOS los avisos de Papá, no solo los dos de la conciliación
-- (migración 20261173000000_correcciones_revision_fase8.sql; M-2 de docs/revisiones/fase-8-finanzas-alimentacion-pdf.md; D32, D36).
-- «De Papá»: libros representados (Finanzas), todo Cuidados, y en Alimentación la compra de Papá y la reposición de suplemento.
-- Sin fila de la bandera = desconectado. Todas las cifras, fechas y nombres son INVENTADOS.
begin;

-- ------------------------------------------------------------------- ayudantes (se deshacen con el rollback)
-- Cuántos avisos tiene un libro (cualquier estado) y cuántos siguen sin salir.
create function pg_temp.n_libro(p_libro uuid) returns integer language sql as $$
  select count(*)::int from public.avisos a where a.libro_id = p_libro $$;
create function pg_temp.sin_salir_libro(p_libro uuid) returns integer language sql as $$
  select count(*)::int from public.avisos a where a.libro_id = p_libro and a.estado in ('pendiente', 'agrupada', 'pospuesta') $$;
create function pg_temp.n_tipo(p_tipo text) returns integer language sql as $$
  select count(*)::int from public.avisos a where a.tipo = p_tipo $$;

select pruebas.como_postgres();
-- El libro de Papá (representado, albacea Ana, suplente Alex), el personal de Ana y el compartido de la casa.
-- Una deuda de préstamo y otra de tarjeta en el libro de Papá, con sus ocurrencias de pago y un ingreso esperado.
insert into public.fin_cuentas (id, hogar_id, libro_id, nombre, tipo, limite_centavos) values
  ('f6a00000-0000-4000-8000-000000000001', 'b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000002', 'Préstamo de Papá (prueba)', 'prestamo', null),
  ('f6a00000-0000-4000-8000-000000000002', 'b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000002', 'Tarjeta de Papá (prueba)', 'tarjeta', 500000);
insert into public.fin_deudas (id, hogar_id, libro_id, nombre, tipo, cuenta_pasivo_id, abono_centavos, frecuencia, forma, dias_mes, minimo_centavos, tasa_anual_pb) values
  ('f6b00000-0000-4000-8000-000000000001', 'b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000002', 'Préstamo de Papá', 'con_costo',
   'f6a00000-0000-4000-8000-000000000001', 100000, 'mensual', 'mensual', '{15}', 100000, 2400),
  ('f6b00000-0000-4000-8000-000000000002', 'b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000002', 'Tarjeta de Papá', 'con_costo',
   'f6a00000-0000-4000-8000-000000000002', 100000, 'mensual', 'mensual', '{15}', 100000, 4500);
insert into public.fin_ingresos (id, hogar_id, libro_id, persona_id, nombre) values
  ('f6d00000-0000-4000-8000-000000000001', 'b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000002',
   'e0000000-0000-4000-8000-000000000001', 'Pensión de Papá (prueba)');
insert into public.fin_ocurrencias (id, hogar_id, libro_id, origen, origen_id, fecha_programada, fecha_ajustada, monto_esperado) values
  -- Papá: un pago próximo, una tarjeta próxima, un pago vencido y un ingreso retrasado.
  ('f6c00000-0000-4000-8000-000000000001', 'b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000002', 'deuda', 'f6b00000-0000-4000-8000-000000000001', '2026-12-15', '2026-12-15', 120000),
  ('f6c00000-0000-4000-8000-000000000002', 'b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000002', 'deuda', 'f6b00000-0000-4000-8000-000000000002', '2026-12-15', '2026-12-15', 80000),
  ('f6c00000-0000-4000-8000-000000000003', 'b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000002', 'deuda', 'f6b00000-0000-4000-8000-000000000001', '2026-12-04', '2026-12-04', 120000),
  ('f6c00000-0000-4000-8000-000000000004', 'b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000002', 'ingreso', 'f6d00000-0000-4000-8000-000000000001', '2026-12-03', '2026-12-03', 900000),
  -- Control: el pago de Ana (libro personal), que no es de Papá.
  ('f6c00000-0000-4000-8000-000000000005', 'b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'), 'deuda', 'e5000000-0000-4000-8000-000000000002', '2026-12-15', '2026-12-15', 50000);

-- ================================================================= 1. Estructura
select pruebas.igual((select count(*)::int from public.hogar_conexion_papa), 0, '1: (control) sin fila en ningún hogar: Papá desconectado');
select pruebas.ok(
  not has_function_privilege('authenticated', 'public.avisos_insertar(uuid, uuid, text, text, uuid, text, uuid, text, timestamptz, uuid, timestamptz)', 'EXECUTE')
  and not has_function_privilege('anon', 'public.avisos_insertar(uuid, uuid, text, text, uuid, text, uuid, text, timestamptz, uuid, timestamptz)', 'EXECUTE')
  and not has_function_privilege('service_role', 'public.avisos_insertar(uuid, uuid, text, text, uuid, text, uuid, text, timestamptz, uuid, timestamptz)', 'EXECUTE')
  and not has_function_privilege('authenticated', 'public.fin_avisos_destinatarios(uuid, text, uuid)', 'EXECUTE')
  and not has_function_privilege('anon', 'public.fin_avisos_destinatarios(uuid, text, uuid)', 'EXECUTE')
  and not has_function_privilege('service_role', 'public.fin_avisos_destinatarios(uuid, text, uuid)', 'EXECUTE')
  and not has_function_privilege('authenticated', 'public.ali_destinatarios_albacea(uuid)', 'EXECUTE')
  and not has_function_privilege('anon', 'public.ali_destinatarios_albacea(uuid)', 'EXECUTE')
  and not has_function_privilege('authenticated', 'public.hogar_conexion_papa_cancelar_avisos()', 'EXECUTE'),
  '1: lo redefinido sigue siendo interno: nadie lo llama desde la API (privilegios intactos tras create or replace; service_role de ali_destinatarios_albacea conserva el privilegio de la 20261128, que no se cambia aquí)');
select pruebas.ok(
  (select bool_and(p.prosecdef and p.proconfig::text like '%search_path=%') from pg_proc p
    where p.oid in ('public.avisos_insertar(uuid, uuid, text, text, uuid, text, uuid, text, timestamptz, uuid, timestamptz)'::regprocedure,
                    'public.fin_avisos_destinatarios(uuid, text, uuid)'::regprocedure, 'public.ali_destinatarios_albacea(uuid)'::regprocedure,
                    'public.hogar_conexion_papa_cancelar_avisos()'::regprocedure, 'public.avisos_son_de_papa(text, text, uuid)'::regprocedure)),
  '1: todas son SECURITY DEFINER con search_path fijo');

-- Atacantes: ninguna cuenta de la API llama las funciones internas (tampoco como oráculo de la bandera).
select pruebas.como('alex@ejemplo.test');
select pruebas.falla($$select * from public.fin_avisos_destinatarios('f1000000-0000-4000-8000-000000000002', 'pago_proximo')$$, '1 (ataque): la pareja no calcula destinatarios', '42501');
select pruebas.falla($$select public.avisos_son_de_papa('cuidados', 'recordatorio_toma', null)$$, '1 (ataque): ni consulta qué es «de Papá»', '42501');
select pruebas.falla($$select * from public.ali_destinatarios_albacea('b0000000-0000-4000-8000-000000000001')$$, '1 (ataque): ni el albacea de Alimentación', '42501');
select pruebas.como('carla@ejemplo.test');
select pruebas.falla($$select * from public.fin_avisos_destinatarios('f1000000-0000-4000-8000-000000000002', 'pago_proximo')$$, '1 (ataque): la familiar tampoco', '42501');
select pruebas.como('casa@ejemplo.test');
select pruebas.falla($$select * from public.ali_destinatarios_albacea('b0000000-0000-4000-8000-000000000001')$$, '1 (ataque): ni la tablet de la casa', '42501');
select pruebas.como_anon();
select pruebas.falla($$select * from public.fin_avisos_destinatarios('f1000000-0000-4000-8000-000000000002', 'pago_proximo')$$, '1 (ataque): ni anon', '42501');
select pruebas.como_servicio();
select pruebas.falla($$select * from public.fin_avisos_destinatarios('f1000000-0000-4000-8000-000000000002', 'pago_proximo')$$, '1 (ataque): ni service_role', '42501');
select pruebas.como_postgres();

-- ================================================================= 2. Destinatarios (sin la bandera)
select pruebas.igual((select count(*)::int from public.fin_avisos_destinatarios('f1000000-0000-4000-8000-000000000002', 'pago_proximo')), 0,
  '2: el libro de Papá no tiene destinatarios de pago próximo con Papá desconectado (antes: la albacea)');
select pruebas.igual((select count(*)::int from public.fin_avisos_destinatarios('f1000000-0000-4000-8000-000000000002', 'limite_tarjeta')), 0, '2: ni de límite de tarjeta');
select pruebas.igual((select count(*)::int from public.fin_avisos_destinatarios('f1000000-0000-4000-8000-000000000002', 'pago_vencido')), 0, '2: ni de pago vencido');
select pruebas.igual((select count(*)::int from public.fin_avisos_destinatarios('f1000000-0000-4000-8000-000000000002', 'ingreso_retrasado')), 0, '2: ni de ingreso retrasado');
select pruebas.igual((select count(*)::int from public.fin_avisos_destinatarios('f1000000-0000-4000-8000-000000000002', 'partida_80', pruebas.id_persona('ana@ejemplo.test'))), 0,
  '2: ni de quien registró (partida al 80 %), aunque se pase el actor');
select pruebas.igual((select count(*)::int from public.fin_avisos_destinatarios('f1000000-0000-4000-8000-000000000002', 'fuga_por_reconocer', pruebas.id_persona('alex@ejemplo.test'))), 0,
  '2: ni el actor de una fuga por reconocer');
select pruebas.igual((select count(*)::int from public.ali_destinatarios_albacea('b0000000-0000-4000-8000-000000000001')), 0,
  '2: el albacea de Alimentación tampoco existe con Papá desconectado');
-- Los demás libros siguen igual.
select pruebas.igual((select count(*)::int from public.fin_avisos_destinatarios(pruebas.libro_personal('ana@ejemplo.test'), 'pago_proximo')), 1, '2: el libro personal de Ana sigue avisándole');
select pruebas.igual((select count(*)::int from public.fin_avisos_destinatarios('f1000000-0000-4000-8000-000000000001', 'pago_proximo')), 2, '2: el compartido de la casa sigue avisando a sus dos miembros');

-- ================================================================= 3. La puerta de los avisos: avisos_insertar
-- Ana es destinataria de todo (albacea, dueña); se prueba con claves únicas. false = no hubo aviso.
create function pg_temp.insertar(p_modulo text, p_tipo text, p_libro uuid, p_objeto text, p_clave text) returns boolean language sql as $$
  select public.avisos_insertar('b0000000-0000-4000-8000-000000000001', pruebas.id_persona('ana@ejemplo.test'), p_modulo, p_tipo, p_libro, p_objeto,
                                case when p_objeto is null then null else gen_random_uuid() end, p_clave, '2026-12-05 12:00-06', null, '2026-12-05 10:00-06') $$;
select pruebas.ok(not pg_temp.insertar('finanzas', 'pago_proximo', 'f1000000-0000-4000-8000-000000000002', 'ocurrencia', 'p158:fin'),
  '3: un aviso de dinero del libro de Papá no entra (devuelve false)');
select pruebas.ok(not pg_temp.insertar('finanzas', 'limite_tarjeta', 'f1000000-0000-4000-8000-000000000002', 'ocurrencia', 'p158:tar'), '3: ni el de la tarjeta');
select pruebas.ok(not pg_temp.insertar('finanzas', 'salida_libro_representado', 'f1000000-0000-4000-8000-000000000002', 'libro', 'p158:sal'), '3: ni la salida del libro de Papá');
select pruebas.ok(not pg_temp.insertar('finanzas', 'solicitud_vista', 'f1000000-0000-4000-8000-000000000002', 'solicitud_vista', 'p158:vis'), '3: ni la solicitud de vista de Papá');
select pruebas.ok(not pg_temp.insertar('cuidados', 'recordatorio_toma', null, 'toma', 'p158:toma'), '3: ni un recordatorio de toma (Cuidados)');
select pruebas.ok(not pg_temp.insertar('cuidados', 'cambio_urgente_cuidados', null, 'cambio_urgente', 'p158:urg'), '3: ni un cambio urgente (Cuidados)');
select pruebas.ok(not pg_temp.insertar('alimentacion', 'compra_papa_albacea', null, 'solicitud_pago', 'p158:compra'), '3: ni la compra de Papá (Alimentación)');
select pruebas.ok(not pg_temp.insertar('alimentacion', 'reposicion_suplemento', null, 'reposicion', 'p158:repo'), '3: ni la reposición de un suplemento');
select pruebas.igual((select count(*)::int from public.avisos a where a.clave like 'p158:%'), 0, '3: y no queda ni una fila');
-- Lo que NO es de Papá sigue entrando.
select pruebas.ok(pg_temp.insertar('finanzas', 'pago_proximo', pruebas.libro_personal('ana@ejemplo.test'), 'ocurrencia', 'p158:ok1'), '3: (control) el aviso del libro personal de Ana entra');
select pruebas.ok(pg_temp.insertar('finanzas', 'pago_proximo', 'f1000000-0000-4000-8000-000000000001', 'ocurrencia', 'p158:ok2'), '3: (control) el del libro compartido de la casa entra');
select pruebas.ok(pg_temp.insertar('alimentacion', 'votacion_abierta', null, 'votacion', 'p158:ok3'), '3: (control) la votación del plan familiar no es de Papá y entra');
select pruebas.ok(pg_temp.insertar('sistema', 'base_80', null, null, 'p158:ok4'), '3: (control) un aviso del sistema entra');
select pruebas.igual((select count(*)::int from public.avisos a where a.clave like 'p158:ok%'), 4, '3: los cuatro de control están');
-- La bandera de OTRO hogar no enciende este.
insert into public.hogar_conexion_papa (hogar_id, conectado) values ('b0000000-0000-4000-8000-000000000002', true);
select pruebas.ok(not pg_temp.insertar('finanzas', 'pago_proximo', 'f1000000-0000-4000-8000-000000000002', 'ocurrencia', 'p158:otro'),
  '3 (ataque): que otro hogar tenga la bandera encendida no deja pasar los avisos de Papá de este');
delete from public.hogar_conexion_papa where hogar_id = 'b0000000-0000-4000-8000-000000000002';

-- ================================================================= 4. Los generadores, con Papá desconectado
-- 4a. avisos_generar_vencimientos (cada hora): pago próximo, límite de tarjeta, pago vencido e ingreso retrasado de Papá.
select pruebas.igual(public.avisos_generar_vencimientos('2026-12-05 10:00-06'), 2,
  '4a: la corrida del 5/dic solo crea los dos avisos del pago de Ana (3 y 1 días antes); NINGUNO del libro de Papá');
select pruebas.igual(pg_temp.n_libro('f1000000-0000-4000-8000-000000000002'), 0, '4a: del libro de Papá no hay ni un aviso (ni próximo, ni tarjeta, ni vencido, ni ingreso)');
select pruebas.igual((select count(*)::int from public.avisos a where a.objeto_id = 'f6c00000-0000-4000-8000-000000000005'), 2, '4a: (control) los de Ana sí');
-- 4b. Cuidados: recordatorio de toma (cada 5 minutos) y cambio urgente.
select pruebas.como_servicio();
select pruebas.igual(public.cui_generar_tomas('b0000000-0000-4000-8000-000000000001', '2026-11-09', 2), 6, '4b: preparación: tomas del lunes y el martes');
select pruebas.como_postgres();
update public.membresias set desde = '2026-01-01 00:00+00' where desde > '2026-01-01 00:00+00';
select pruebas.como_servicio();
select pruebas.igual(public.cui_avisar_tomas_proximas(15, '2026-11-09 13:50-06'), 0, '4b: la toma de las 14:00 está en ventana, pero Papá desconectado: no crea el recordatorio');
select pruebas.como_postgres();
select pruebas.igual(pg_temp.n_tipo('recordatorio_toma'), 0, '4b: no hay recordatorios de toma');
select pruebas.como('ana@ejemplo.test');
insert into public.cui_turnos (hogar_id, persona_id, dia_semana, inicio_min, fin_min, tipo)
  select 'b0000000-0000-4000-8000-000000000001', pruebas.id_persona('diana@ejemplo.test'),
         extract(isodow from now() at time zone 'America/Mexico_City')::int, 0, 1440, 'cuidadora';
select pruebas.igual(public.cui_crear_cambio_urgente('b0000000-0000-4000-8000-000000000001', 'Cambio de prueba (ejemplo)',
  'a5400000-0000-4000-8000-0000000000c1'), 'a5400000-0000-4000-8000-0000000000c1'::uuid, '4b: el dueño manda un cambio urgente (el cambio se guarda: no se borra ni se bloquea nada)');
select pruebas.como_postgres();
select pruebas.igual((select count(*)::int from public.cui_cambios_urgentes where id = 'a5400000-0000-4000-8000-0000000000c1'), 1, '4b: el cambio urgente queda guardado');
select pruebas.igual(pg_temp.n_tipo('cambio_urgente_cuidados'), 0, '4b: pero no avisa a la cuidadora de turno con Papá desconectado');
-- 4c. Alimentación: compra de Papá, reposición de suplemento y (control) votación del plan familiar.
insert into public.ali_ingredientes (id, hogar_id, nombre, unidad, pasillo, precio_base_centavos)
values ('a7100000-0000-4000-8000-0000000000f1', 'b0000000-0000-4000-8000-000000000001', 'Leche Zeta', 'l', 'Lácteos', 2500);
insert into public.ali_tiendas (id, hogar_id, nombre) values ('a7500000-0000-4000-8000-000000000001', 'b0000000-0000-4000-8000-000000000001', 'Tienda de prueba');
insert into public.ali_compras (id, hogar_id, cuenta, ingrediente_id, cantidad, solicitada_por) values
  ('a7300000-0000-4000-8000-0000000000f1', 'b0000000-0000-4000-8000-000000000001', 'papa', 'a7100000-0000-4000-8000-0000000000f1', 4, pruebas.id_persona('ana@ejemplo.test'));
select pruebas.como('alex@ejemplo.test');
select pruebas.igual((select public.ali_marcar_comprada('a7300000-0000-4000-8000-0000000000f1', 1050, p_tienda => 'a7500000-0000-4000-8000-000000000001')) ->> 'estado_pago', 'solicitud',
  '4c: la pareja marca la compra de Papá: la solicitud de pago se crea (no se bloquea nada)');
select pruebas.como_postgres();
select pruebas.igual((select count(*)::int from public.ali_solicitudes_pago), 1, '4c: la solicitud existe');
select pruebas.igual(pg_temp.n_tipo('compra_papa_albacea'), 0, '4c: pero la albacea no recibe aviso de compra de Papá con Papá desconectado');
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(public.ali_programar_toma('a3000000-0000-4000-8000-000000000001', now() - interval '3 hours') is not null, '4c: la dueña programa una toma de suplemento');
select pruebas.como('diana@ejemplo.test');
select pruebas.igual(public.ali_revisar_tomas('b0000000-0000-4000-8000-000000000001'), 1, '4c: pasa el plazo sin confirmar: se abre la reposición');
select pruebas.como_postgres();
select pruebas.igual((select count(*)::int from public.ali_reposiciones_suplemento), 1, '4c: la reposición existe');
select pruebas.igual(pg_temp.n_tipo('reposicion_suplemento'), 0, '4c: pero no hay aviso de reposición con Papá desconectado');
select pruebas.como('carla@ejemplo.test');
select pruebas.ok(public.ali_proponer_menu('b0000000-0000-4000-8000-000000000001', 'Cena Zeta', array['a1000000-0000-4000-8000-000000000001']::uuid[]) is not null,
  '4c: (control) Carla propone un menú del plan familiar');
select pruebas.como_postgres();
select pruebas.igual((select count(*)::int from public.avisos a where a.tipo = 'votacion_abierta' and a.clave not like 'p158:%'), 2, '4c: (control) la votación del plan familiar sí avisa (a la dueña y a la pareja): no es de Papá');
-- 4d. fin_emitir_aviso (la app pide un aviso crítico de deuda en el libro de Papá).
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(public.fin_emitir_aviso('f1000000-0000-4000-8000-000000000002', 'deuda_se_volvio_mala', 'deuda',
  'f6b00000-0000-4000-8000-000000000001', 'deuda:f6b00000-0000-4000-8000-000000000001:rojo'), 0,
  '4d: pedir el aviso de deuda mala del libro de Papá no avisa a nadie (antes: la albacea)');
select pruebas.igual(public.fin_emitir_aviso(pruebas.libro_personal('ana@ejemplo.test'), 'deuda_se_volvio_mala', 'deuda',
  'e5000000-0000-4000-8000-000000000001', 'deuda:e5000000-0000-4000-8000-000000000001:rojo'), 1, '4d: (control) el de su libro personal sí');
select pruebas.como_postgres();

-- ================================================================= 5. Reconectar: lo que ocurre después vuelve
select pruebas.conectar_papa(true);
select pruebas.igual((select count(*)::int from public.fin_avisos_destinatarios('f1000000-0000-4000-8000-000000000002', 'pago_proximo')), 1,
  '5: con la bandera encendida el libro de Papá vuelve a tener destinatario: su albacea');
select pruebas.igual((select string_agg(split_part(u.email, '@', 1), ',') from public.fin_avisos_destinatarios('f1000000-0000-4000-8000-000000000002', 'pago_proximo') d
                        join public.personas p on p.id = d join auth.users u on u.id = p.usuario_id), 'ana', '5: es Ana, la albacea (no el suplente mientras haya albacea)');
select pruebas.igual((select count(*)::int from public.ali_destinatarios_albacea('b0000000-0000-4000-8000-000000000001')), 1, '5: y el albacea de Alimentación');
select pruebas.igual((select count(*)::int from public.fin_avisos_destinatarios('f1000000-0000-4000-8000-000000000002', 'fuga_por_reconocer', pruebas.id_persona('alex@ejemplo.test'))), 2,
  '5: una fuga por reconocer avisa a la albacea y al actor');
select pruebas.ok(pg_temp.insertar('finanzas', 'pago_proximo', 'f1000000-0000-4000-8000-000000000002', 'ocurrencia', 'p158:on1')
  and pg_temp.insertar('cuidados', 'recordatorio_toma', null, 'toma', 'p158:on2')
  and pg_temp.insertar('alimentacion', 'compra_papa_albacea', null, 'solicitud_pago', 'p158:on3')
  and pg_temp.insertar('alimentacion', 'reposicion_suplemento', null, 'reposicion', 'p158:on4'), '5: con la bandera encendida los avisos de Papá entran');
-- 5a. vencimientos: ahora sí se crean los de Papá (7: 2 + 2 + 2 + 1) solo para la albacea; los de Ana no se duplican.
select pruebas.igual(public.avisos_generar_vencimientos('2026-12-05 10:00-06'), 7, '5a: reconectada, la siguiente corrida crea los 7 avisos de Papá (próximo y tarjeta: 2 y 2; vencido: 2; ingreso: 1)');
select pruebas.igual(pg_temp.n_libro('f1000000-0000-4000-8000-000000000002') - 1, 7, '5a: (el otro es el que se insertó a mano arriba)');
select pruebas.igual((select count(distinct a.persona_id)::int from public.avisos a where a.libro_id = 'f1000000-0000-4000-8000-000000000002'), 1, '5a: todos son de una sola persona, la albacea');
select pruebas.ok((select bool_and(a.persona_id = pruebas.id_persona('ana@ejemplo.test')) from public.avisos a where a.libro_id = 'f1000000-0000-4000-8000-000000000002'), '5a: Ana');
-- 5b. cuidados: la toma que no avisó mientras estaba desconectada avisa ahora.
select pruebas.como_servicio();
select pruebas.igual(public.cui_avisar_tomas_proximas(15, '2026-11-09 13:50-06'), 1, '5b: reconectada, la toma de las 14:00 crea su recordatorio (a la cuidadora de turno)');
select pruebas.como_postgres();
delete from public.avisos where clave like 'p158:on%';

-- ================================================================= 6. Apagar: se cancelan TODOS los avisos de Papá que no salieron
update public.avisos set estado = 'enviada', enviada_en = '2026-12-05 10:01-06'
 where id = (select a.id from public.avisos a where a.libro_id = 'f1000000-0000-4000-8000-000000000002' order by a.clave limit 1);
select pruebas.igual(pg_temp.sin_salir_libro('f1000000-0000-4000-8000-000000000002'), 6, '6: (antes) seis avisos de Papá sin salir y uno ya enviado');
select pruebas.igual((select count(*)::int from public.avisos a where a.tipo = 'recordatorio_toma' and a.estado in ('pendiente', 'agrupada', 'pospuesta')), 1,
  '6: (antes) el recordatorio de toma sin salir');
select pruebas.conectar_papa(false);
select pruebas.igual(pg_temp.sin_salir_libro('f1000000-0000-4000-8000-000000000002'), 0, '6: al apagar, los avisos del libro de Papá que no salieron quedan cancelados');
select pruebas.igual(pg_temp.n_libro('f1000000-0000-4000-8000-000000000002'), 7, '6: no se borró ninguna fila');
select pruebas.igual((select count(*)::int from public.avisos a where a.libro_id = 'f1000000-0000-4000-8000-000000000002' and a.estado = 'enviada'), 1, '6: el ya enviado se conserva');
select pruebas.igual((select count(*)::int from public.avisos a where a.tipo = 'recordatorio_toma' and a.estado = 'cancelada'), 1, '6: el recordatorio de toma (Cuidados) también se canceló');
select pruebas.igual((select count(*)::int from public.avisos a where a.tipo = 'cambio_urgente_cuidados' and a.estado in ('pendiente', 'agrupada', 'pospuesta')), 0, '6: y no queda ningún cambio urgente por salir');
select pruebas.igual((select count(*)::int from public.avisos a where a.tipo = 'votacion_abierta' and a.estado = 'pendiente' and a.clave not like 'p158:%'), 2,
  '6: (control) los avisos que no son de Papá (votación del plan familiar) no se tocan');
select pruebas.igual((select count(*)::int from public.avisos a where a.objeto_id = 'f6c00000-0000-4000-8000-000000000005' and a.estado in ('pendiente', 'agrupada')), 2,
  '6: (control) ni los del pago de Ana');
-- Apagada otra vez, la corrida no crea nada nuevo y lo cancelado no revive al reconectar.
select pruebas.igual(public.avisos_generar_vencimientos('2026-12-05 11:00-06'), 0, '6: apagada, la siguiente corrida no crea nada');
select pruebas.igual(pg_temp.n_libro('f1000000-0000-4000-8000-000000000002'), 7, '6: sigue habiendo 7 (ni uno más)');
select pruebas.conectar_papa(true);
select pruebas.igual(public.avisos_generar_vencimientos('2026-12-05 11:00-06'), 0,
  '6: reconectada de nuevo, lo cancelado NO revive (la clave del aviso ya existe; no se rehace)');
select pruebas.igual(pg_temp.sin_salir_libro('f1000000-0000-4000-8000-000000000002'), 0, '6: siguen cancelados');
-- Pero un pago nuevo (otra fecha) sí avisa.
insert into public.fin_ocurrencias (id, hogar_id, libro_id, origen, origen_id, fecha_programada, fecha_ajustada, monto_esperado)
values ('f6c00000-0000-4000-8000-000000000006', 'b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000002', 'deuda',
        'f6b00000-0000-4000-8000-000000000001', '2026-12-16', '2026-12-16', 120000);
select pruebas.igual(public.avisos_generar_vencimientos('2026-12-05 11:00-06'), 2, '6: un pago nuevo de Papá (16/dic) avisa con la bandera encendida: 3 y 1 días antes');
select pruebas.igual(pg_temp.sin_salir_libro('f1000000-0000-4000-8000-000000000002'), 2, '6: y esos dos están por salir');

-- ================================================================= 7. Sin fila (la fila borrada por el administrador de la base) = apagada
delete from public.hogar_conexion_papa where hogar_id = 'b0000000-0000-4000-8000-000000000001';
insert into public.fin_ocurrencias (id, hogar_id, libro_id, origen, origen_id, fecha_programada, fecha_ajustada, monto_esperado)
values ('f6c00000-0000-4000-8000-000000000007', 'b0000000-0000-4000-8000-000000000001', 'f1000000-0000-4000-8000-000000000002', 'deuda',
        'f6b00000-0000-4000-8000-000000000001', '2026-12-17', '2026-12-17', 120000);
select pruebas.igual(public.avisos_generar_vencimientos('2026-12-05 12:00-06'), 0, '7: sin fila de la bandera el generador no crea nada de Papá');
select pruebas.igual((select count(*)::int from public.fin_avisos_destinatarios('f1000000-0000-4000-8000-000000000002', 'pago_proximo')), 0, '7: ni hay destinatarios');

rollback;
