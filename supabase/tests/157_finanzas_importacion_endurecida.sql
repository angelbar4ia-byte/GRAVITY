-- La vía «importacion» ya no salta el límite de la tarjeta por su sola palabra, y lo que decide el límite de un MSI no se cambia después
-- (migración 20261173000000_correcciones_revision_fase8.sql; M-1 de docs/revisiones/fase-8-finanzas-alimentacion-pdf.md; D35, D36).
-- Todas las cifras (centavos), tarjetas y fechas son INVENTADAS; ninguna sale de un estado de cuenta real.
begin;

-- ------------------------------------------------------------------- ayudantes (se deshacen con el rollback)
-- Un gasto como el rol actual (con RLS y triggers). Como postgres no hay sesión: se pone a Ana como quien lo registra.
create function pruebas.gasto(
  p_origen uuid, p_destino uuid, p_monto bigint, p_via text default 'manual', p_fecha date default '2026-12-05',
  p_id uuid default gen_random_uuid(), p_categoria uuid default null)
returns uuid
language sql
as $$
  insert into public.fin_movimientos (id, hogar_id, tipo, fecha, registrado_en, cuenta_origen_id, cuenta_destino_id, monto_centavos,
                                      categoria_id, via, estado_inicial, realizado_por, registrado_por)
  values (p_id, 'b0000000-0000-4000-8000-000000000001', 'gasto', p_fecha, '2026-12-09 12:00-06', p_origen, p_destino, p_monto,
          p_categoria, p_via, 'confirmado',
          coalesce(public.persona_actual(), pruebas.id_persona('ana@ejemplo.test')),
          coalesce(public.persona_actual(), pruebas.id_persona('ana@ejemplo.test')))
  returning id
$$;
grant execute on function pruebas.gasto(uuid, uuid, bigint, text, date, uuid, uuid) to anon, authenticated, service_role;

create function pruebas.apertura(p_cuenta uuid, p_libro uuid, p_monto bigint)
returns uuid
language sql
as $$
  insert into public.fin_movimientos (id, hogar_id, tipo, fecha, registrado_en, cuenta_origen_id, cuenta_destino_id, monto_centavos,
                                      via, estado_inicial, realizado_por, registrado_por)
  values (gen_random_uuid(), 'b0000000-0000-4000-8000-000000000001', 'apertura', '2026-12-01', '2026-12-01 12:00-06', p_cuenta,
          pruebas.cuenta_sistema(p_libro, 'apertura'), p_monto, 'manual', 'confirmado',
          pruebas.id_persona('ana@ejemplo.test'), pruebas.id_persona('ana@ejemplo.test'))
  returning id
$$;

-- Una tarjeta (cuenta tipo tarjeta con límite) y su deuda de clase tarjeta, con saldo inicial opcional. Como postgres.
-- Cuenta f7a0…n, deuda f7b0…n.
create function pruebas.f_tarjeta(p_n int, p_libro uuid, p_limite bigint, p_saldo bigint default 0)
returns uuid
language plpgsql
as $$
declare
  v_id uuid := ('f7a00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid;
begin
  insert into public.fin_cuentas (id, hogar_id, libro_id, nombre, tipo, limite_centavos)
  values (v_id, 'b0000000-0000-4000-8000-000000000001', p_libro, 'Tarjeta de prueba ' || p_n, 'tarjeta', p_limite);
  insert into public.fin_deudas (id, hogar_id, libro_id, nombre, tipo, clase, cuenta_pasivo_id, abono_centavos, frecuencia, tasa_anual_pb)
  values (('f7b00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid, 'b0000000-0000-4000-8000-000000000001',
          p_libro, 'Deuda de la tarjeta ' || p_n, 'con_costo', 'tarjeta', v_id, 1000, 'mensual', 4500);
  if p_saldo > 0 then
    perform pruebas.apertura(v_id, p_libro, p_saldo);
  end if;
  return v_id;
end
$$;

-- Un estado de cuenta de la tarjeta n con su corte, como el rol actual (con RLS y triggers). Id f7e0…(n*100+k).
create function pruebas.estado(p_n int, p_k int, p_libro uuid, p_corte date, p_via text default 'pdf')
returns uuid
language sql
as $$
  insert into public.fin_estados_cuenta (id, hogar_id, libro_id, deuda_id, fecha_corte, fecha_limite_pago, saldo_al_corte_centavos,
      pago_minimo_centavos, pago_sin_intereses_centavos, registrado_en, via, registrado_por)
  values (('f7e00000-0000-4000-8000-' || lpad((p_n * 100 + p_k)::text, 12, '0'))::uuid, 'b0000000-0000-4000-8000-000000000001',
          p_libro, ('f7b00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid, p_corte, p_corte + 20, 1000000, 50000, 1000000,
          '2026-12-06 09:00-06', p_via, coalesce(public.persona_actual(), pruebas.id_persona('ana@ejemplo.test')))
  returning id
$$;
grant execute on function pruebas.estado(int, int, uuid, date, text) to anon, authenticated, service_role;

-- La cuenta pasivo y la deuda de un MSI que se va a crear (todavía sin su fila en fin_msi). Como postgres. Cuenta f7a0…n, deuda f7c0…n.
create function pruebas.msi_previo(p_n int, p_libro uuid)
returns void
language plpgsql
as $$
declare
  v_cuenta uuid := ('f7a00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid;
begin
  insert into public.fin_cuentas (id, hogar_id, libro_id, nombre, tipo) values
    (v_cuenta, 'b0000000-0000-4000-8000-000000000001', p_libro, 'MSI de prueba ' || p_n, 'prestamo');
  insert into public.fin_deudas (id, hogar_id, libro_id, nombre, tipo, clase, cuenta_pasivo_id, abono_centavos, frecuencia, tasa_anual_pb)
  values (('f7c00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid, 'b0000000-0000-4000-8000-000000000001', p_libro, 'MSI ' || p_n,
          'msi', 'msi', v_cuenta, 50000, 'mensual', 0);
end
$$;

-- La ficha del MSI n (id f7d0…n) ligada a la tarjeta p_tarjeta_n (o sin ligar).
create function pruebas.msi(
  p_n int, p_libro uuid, p_tarjeta_n int, p_total bigint, p_via text default 'manual', p_pagadas smallint default 0,
  p_activo boolean default true)
returns uuid
language sql
as $$
  insert into public.fin_msi (id, hogar_id, libro_id, deuda_id, tarjeta_deuda_id, cuenta_pasivo_id, fecha_compra, monto_total_centavos,
                              mensualidades, activo, via, pagadas_al_crear)
  values (('f7d00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid, 'b0000000-0000-4000-8000-000000000001', p_libro,
          ('f7c00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid,
          case when p_tarjeta_n is not null then ('f7b00000-0000-4000-8000-' || lpad(p_tarjeta_n::text, 12, '0'))::uuid end,
          ('f7a00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid, '2026-12-05', p_total, 12, p_activo, p_via, p_pagadas)
  returning id
$$;
grant execute on function pruebas.msi(int, uuid, int, bigint, text, smallint, boolean) to anon, authenticated, service_role;

create function pruebas.id_msi(p_n int) returns uuid language sql immutable
as $$ select ('f7d00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid $$;
grant execute on function pruebas.id_msi(int) to anon, authenticated, service_role;

select pruebas.como_postgres();

-- ================================================================= Escenario
-- LP = libro personal de Ana; LC = libro de la casa (compartido: Ana y Alex).
-- T1  (LP) límite 1,000,000, saldo 900,000 → disponible 100,000.
select pruebas.f_tarjeta(1, pruebas.libro_personal('ana@ejemplo.test'), 1000000, 900000);
-- T2  (LP) otra igual, con un estado de cuenta leído del PDF del corte 5/dic
select pruebas.f_tarjeta(2, pruebas.libro_personal('ana@ejemplo.test'), 1000000, 900000);
-- T3  (LC) tarjeta de la casa: límite 500,000, saldo 450,000 → disponible 50,000 (Alex escribe aquí)
select pruebas.f_tarjeta(3, 'f1000000-0000-4000-8000-000000000001', 500000, 450000);
-- T4  (LP) para el estado fabricado a mano (límite conocido)
select pruebas.f_tarjeta(4, pruebas.libro_personal('ana@ejemplo.test'), 1000000, 900000);
-- T5  (LP) sin ningún estado: el cargo del banco a gasto financiero pasa por su excepción de siempre
select pruebas.f_tarjeta(5, pruebas.libro_personal('ana@ejemplo.test'), 1000000, 1000000);

-- ================================================================= 1. Estructura
select pruebas.ok(
  (select p.prosecdef and p.proconfig::text like '%search_path=%' from pg_proc p where p.oid = 'public.fin_gasto_importado_vinculado(uuid, uuid, date)'::regprocedure)
  and (select p.prosecdef and p.proconfig::text like '%search_path=%' from pg_proc p where p.oid = 'public.fin_msi_limite_actualizar()'::regprocedure)
  and (select p.prosecdef and p.proconfig::text like '%search_path=%' from pg_proc p where p.oid = 'public.avisos_son_de_papa(text, text, uuid)'::regprocedure),
  '1: las funciones nuevas son SECURITY DEFINER con search_path fijo');
select pruebas.ok(
  not has_function_privilege('authenticated', 'public.fin_gasto_importado_vinculado(uuid, uuid, date)', 'EXECUTE')
  and not has_function_privilege('anon', 'public.fin_gasto_importado_vinculado(uuid, uuid, date)', 'EXECUTE')
  and not has_function_privilege('service_role', 'public.fin_gasto_importado_vinculado(uuid, uuid, date)', 'EXECUTE')
  and not has_function_privilege('authenticated', 'public.fin_msi_limite_actualizar()', 'EXECUTE')
  and not has_function_privilege('anon', 'public.fin_msi_limite_actualizar()', 'EXECUTE')
  and not has_function_privilege('service_role', 'public.fin_msi_limite_actualizar()', 'EXECUTE')
  and not has_function_privilege('authenticated', 'public.avisos_son_de_papa(text, text, uuid)', 'EXECUTE')
  and not has_function_privilege('anon', 'public.avisos_son_de_papa(text, text, uuid)', 'EXECUTE')
  and not has_function_privilege('service_role', 'public.avisos_son_de_papa(text, text, uuid)', 'EXECUTE'),
  '1: ninguna de las funciones nuevas se puede llamar desde la API (no sirven de oráculo)');
select pruebas.ok(
  exists (select 1 from pg_trigger t where t.tgrelid = 'public.fin_msi'::regclass and t.tgname = 'fin_d_limite_tarjeta_act'
          and (t.tgtype & 2) = 2 and (t.tgtype & 16) = 16 and (t.tgtype & 1) = 1 and not (t.tgtype & 4 = 4)),
  '1: fin_d_limite_tarjeta_act es un disparador BEFORE UPDATE por fila sobre fin_msi');



-- ================================================================= 2. Movimientos: «importacion» sin vínculo ya no salta el límite
-- Ana (dueña) en su libro personal. T1 tiene 100,000 disponibles.
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(pruebas.gasto('f7a00000-0000-4000-8000-000000000001', 'c2000000-0000-4000-8000-000000000001', 100000) is not null,
  '2: (control) una compra manual de 100,000 (justo lo disponible) entra');
select pruebas.falla($$select pruebas.gasto('f7a00000-0000-4000-8000-000000000001', 'c2000000-0000-4000-8000-000000000001', 1)$$,
  '2: (control) y ya no cabe ni un centavo', 'FN001');
select pruebas.falla($$select pruebas.gasto('f7a00000-0000-4000-8000-000000000001', 'c2000000-0000-4000-8000-000000000001', 200000,
                                            p_via => 'importacion')$$,
  '2: un gasto marcado «importacion» SIN estado de cuenta se revisa contra el límite y se rechaza (FN001)', 'FN001');
-- Un estado «manual» del mismo corte no es el vínculo: solo vale el que leyó el lector de PDF (via pdf).
select pruebas.ok(pruebas.estado(1, 1, pruebas.libro_personal('ana@ejemplo.test'), '2026-12-05', 'manual') is not null,
  '2: (control) Ana captura un estado de cuenta a mano del corte 5/dic');
select pruebas.falla($$select pruebas.gasto('f7a00000-0000-4000-8000-000000000001', 'c2000000-0000-4000-8000-000000000001', 200000,
                                            p_via => 'importacion', p_fecha => '2026-12-05')$$,
  '2: «importacion» con un estado capturado a mano (via manual) del mismo corte: no es vínculo, FN001', 'FN001');
-- El corte tiene que ser el de la fecha del movimiento.
select pruebas.ok(pruebas.estado(1, 2, pruebas.libro_personal('ana@ejemplo.test'), '2026-12-04', 'pdf') is not null,
  '2: (control) hay un estado leído del PDF, pero del corte 4/dic');
select pruebas.falla($$select pruebas.gasto('f7a00000-0000-4000-8000-000000000001', 'c2000000-0000-4000-8000-000000000001', 200000,
                                            p_via => 'importacion', p_fecha => '2026-12-05')$$,
  '2: «importacion» con fecha 5/dic y el estado del 4/dic: otro corte, FN001', 'FN001');
-- Y de la MISMA tarjeta: el estado de T2 no sirve para un gasto de T1.
select pruebas.ok(pruebas.estado(2, 1, pruebas.libro_personal('ana@ejemplo.test'), '2026-12-05', 'pdf') is not null,
  '2: (control) la tarjeta T2 tiene un estado leído del PDF del corte 5/dic');
select pruebas.falla($$select pruebas.gasto('f7a00000-0000-4000-8000-000000000001', 'c2000000-0000-4000-8000-000000000001', 200000,
                                            p_via => 'importacion', p_fecha => '2026-12-05')$$,
  '2: el estado de T2 no sirve de vínculo para un gasto de T1: FN001', 'FN001');
-- Con el vínculo real (estado del PDF, esa tarjeta, ese corte) sí pasa, también por encima del límite.
select pruebas.ok(pruebas.gasto('f7a00000-0000-4000-8000-000000000002', 'c2000000-0000-4000-8000-000000000001', 5000000,
                                p_via => 'importacion', p_fecha => '2026-12-05') is not null,
  '2: con su estado leído del PDF (T2, corte 5/dic) lo importado pasa aunque rebase el límite (historia real, D35)');
select pruebas.falla($$select pruebas.gasto('f7a00000-0000-4000-8000-000000000002', 'c2000000-0000-4000-8000-000000000001', 1,
                                            p_via => 'manual', p_fecha => '2026-12-05')$$,
  '2: lo MISMO marcado «manual» sí se bloquea (T2 quedó sobregirada): lo que se exime es la vía con vínculo', 'FN001');
select pruebas.falla($$select pruebas.gasto('f7a00000-0000-4000-8000-000000000002', 'c2000000-0000-4000-8000-000000000001', 1,
                                            p_via => 'importacion', p_fecha => '2026-12-06')$$,
  '2: «importacion» de otro día (6/dic) sin su corte: FN001', 'FN001');
-- Los cargos del banco del lector (gasto financiero) pasan por su excepción de siempre, con o sin estado.
select pruebas.como_postgres();
select pruebas.estado(5, 1, pruebas.libro_personal('ana@ejemplo.test'), '2026-12-05', 'pdf');
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(pruebas.gasto('f7a00000-0000-4000-8000-000000000005', 'c2000000-0000-4000-8000-000000000012', 12345,
                                p_via => 'importacion', p_fecha => '2026-12-05') is not null,
  '2: el cargo del banco del PDF (intereses, destino gasto financiero) con su estado entra con la tarjeta llena');
select pruebas.ok(pruebas.gasto('f7a00000-0000-4000-8000-000000000005', 'c2000000-0000-4000-8000-000000000012', 6789,
                                p_via => 'importacion', p_fecha => '2026-12-07') is not null,
  '2: y un cargo del banco sin vínculo sigue pasando por la excepción de los cargos del banco (el destino es gasto financiero)');
select pruebas.falla($$select pruebas.gasto('f7a00000-0000-4000-8000-000000000005', 'c2000000-0000-4000-8000-000000000001', 1,
                                            p_via => 'importacion', p_fecha => '2026-12-07')$$,
  '2: pero el mismo «importacion» a una compra común (Alimentación) con la tarjeta llena y sin estado de ese día: FN001', 'FN001');
-- Límite conocido (README): el servidor no puede saber que el PDF es de verdad. Quien escribe en el libro puede capturar ADEMÁS un estado
-- «pdf» de esa tarjeta y ese corte; queda a la vista y en la bitácora, pero el gasto pasa. Se documenta con esta afirmación.
select pruebas.como_postgres();
select pruebas.igual((select count(*)::int from public.fin_estados_cuenta e where e.deuda_id = 'f7b00000-0000-4000-8000-000000000004'), 0,
  '2: (T4) todavía no tiene estados de cuenta');
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$select pruebas.gasto('f7a00000-0000-4000-8000-000000000004', 'c2000000-0000-4000-8000-000000000001', 500000,
                                            p_via => 'importacion', p_fecha => '2026-12-05')$$,
  '2: (T4) sin estado, el gasto «importado» de 500,000 no cabe y se rechaza', 'FN001');
select pruebas.ok(pruebas.estado(4, 1, pruebas.libro_personal('ana@ejemplo.test'), '2026-12-05', 'pdf') is not null
  and pruebas.gasto('f7a00000-0000-4000-8000-000000000004', 'c2000000-0000-4000-8000-000000000001', 500000,
                    p_via => 'importacion', p_fecha => '2026-12-05') is not null,
  '2: LÍMITE CONOCIDO (README): con un estado «pdf» fabricado de esa tarjeta y ese corte el gasto pasa; el costo ya no es una sola columna');
select pruebas.como_postgres();
select pruebas.ok((select e.via = 'pdf' and e.registrado_por = pruebas.id_persona('ana@ejemplo.test') from public.fin_estados_cuenta e
                    where e.deuda_id = 'f7b00000-0000-4000-8000-000000000004'),
  '2: y ese estado queda a la vista, solo agregar, con quién lo registró');
select pruebas.ok(exists (select 1 from public.bitacora b where b.tabla = 'fin_estados_cuenta' and b.accion = 'insertar'
                           and b.persona_id = pruebas.id_persona('ana@ejemplo.test')),
  '2: y en la bitácora');

-- Mensaje sin cifras: el rechazo de lo «importado» es el mismo FN001 de una compra.
select pruebas.como('ana@ejemplo.test');
do $$
declare
  v_msg text; v_hint text; v_estado text;
begin
  begin
    perform pruebas.gasto('f7a00000-0000-4000-8000-000000000001', 'c2000000-0000-4000-8000-000000000001', 987654321, p_via => 'importacion');
  exception when others then
    get stacked diagnostics v_msg = message_text, v_hint = pg_exception_hint, v_estado = returned_sqlstate;
  end;
  perform pruebas.igual(v_estado, 'FN001', '2: el estado del rechazo de lo «importado» es FN001');
  perform pruebas.igual(v_msg, 'limite_tarjeta_excedido', '2: el mensaje es solo la clave');
  perform pruebas.ok(v_msg !~ '[0-9$]' and v_hint !~ '[0-9$]', '2: ni el mensaje ni el hint llevan dígitos ni «$»');
end
$$;

-- ================================================================= 3. Atacantes sobre un libro compartido (T3: 50,000 disponibles en la casa)
select pruebas.como('alex@ejemplo.test');
select pruebas.ok(pruebas.gasto('f7a00000-0000-4000-8000-000000000003', 'c2000000-0000-4000-8000-000000000001', 50000) is not null,
  '3: (control) Alex, miembro del libro de la casa, compra 50,000 (justo lo disponible)');
select pruebas.falla($$select pruebas.gasto('f7a00000-0000-4000-8000-000000000003', 'c2000000-0000-4000-8000-000000000001', 1)$$,
  '3: (control) y ya no cabe más', 'FN001');
select pruebas.falla($$select pruebas.gasto('f7a00000-0000-4000-8000-000000000003', 'c2000000-0000-4000-8000-000000000001', 200000,
                                            p_via => 'importacion')$$,
  '3 (ataque): Alex marca su compra como «importacion» sin estado: se rechaza igual (FN001)', 'FN001');
select pruebas.como('carla@ejemplo.test');
select pruebas.falla($$select pruebas.gasto('f7a00000-0000-4000-8000-000000000003', 'c2000000-0000-4000-8000-000000000001', 200000,
                                            p_via => 'importacion')$$,
  '3 (ataque): la familiar no escribe en el libro (RLS)', '42501');
select pruebas.como('diana@ejemplo.test');
select pruebas.falla($$select pruebas.gasto('f7a00000-0000-4000-8000-000000000003', 'c2000000-0000-4000-8000-000000000001', 200000,
                                            p_via => 'importacion')$$,
  '3 (ataque): la cuidadora no escribe en el libro (RLS)', '42501');
select pruebas.como('casa@ejemplo.test');
select pruebas.falla($$select pruebas.gasto('f7a00000-0000-4000-8000-000000000003', 'c2000000-0000-4000-8000-000000000001', 200000,
                                            p_via => 'importacion')$$,
  '3 (ataque): la tablet de la casa no escribe en el libro (RLS)', '42501');
select pruebas.como('marta@ejemplo.test');
select pruebas.falla($$select pruebas.gasto('f7a00000-0000-4000-8000-000000000003', 'c2000000-0000-4000-8000-000000000001', 200000,
                                            p_via => 'importacion')$$,
  '3 (ataque): la cuenta maestra es de solo lectura (RLS)', '42501');
select pruebas.como('elena@ejemplo.test');
select pruebas.falla($$select pruebas.gasto('f7a00000-0000-4000-8000-000000000003', 'c2000000-0000-4000-8000-000000000001', 200000,
                                            p_via => 'importacion')$$,
  '3 (ataque): la dueña de otro hogar no escribe en este', '42501');
select pruebas.como('nuevo@ejemplo.test');
select pruebas.falla($$select pruebas.gasto('f7a00000-0000-4000-8000-000000000003', 'c2000000-0000-4000-8000-000000000001', 200000,
                                            p_via => 'importacion')$$,
  '3 (ataque): quien no tiene hogar tampoco', '42501');
select pruebas.como_anon();
select pruebas.falla($$select pruebas.gasto('f7a00000-0000-4000-8000-000000000003', 'c2000000-0000-4000-8000-000000000001', 200000,
                                            p_via => 'importacion')$$,
  '3 (ataque): anon no tiene privilegio sobre la tabla', '42501');
-- service_role y el dueño de la tabla: la regla corre igual (ningún camino de escritura la salta).
select pruebas.como_servicio();
select pruebas.falla($$select pruebas.gasto('f7a00000-0000-4000-8000-000000000003', 'c2000000-0000-4000-8000-000000000001', 200000,
                                            p_via => 'importacion')$$,
  '3: service_role también: sin estado, «importacion» se revisa (FN001)', 'FN001');
select pruebas.como_postgres();
select pruebas.falla($$select pruebas.gasto('f7a00000-0000-4000-8000-000000000003', 'c2000000-0000-4000-8000-000000000001', 200000,
                                            p_via => 'importacion')$$,
  '3: y el dueño de la tabla también', 'FN001');
-- Una persona dada de baja (Alex): ya no escribe en el libro.
update public.membresias set activa = false, hasta = now() where persona_id = pruebas.id_persona('alex@ejemplo.test');
select pruebas.como('alex@ejemplo.test');
select pruebas.falla($$select pruebas.gasto('f7a00000-0000-4000-8000-000000000003', 'c2000000-0000-4000-8000-000000000001', 200000,
                                            p_via => 'importacion')$$,
  '3 (ataque): Alex, dado de baja del hogar, no escribe en el libro de la casa', '42501');
select pruebas.como_postgres();
-- Se le devuelve el acceso para las pruebas de MSI de abajo.
update public.membresias set activa = true, hasta = null where persona_id = pruebas.id_persona('alex@ejemplo.test');

-- ================================================================= 4. MSI: lo que decide el límite no se cambia después
-- T6 límite 1,000,000 sin saldo; T7, T8, T9 y T11 con 500,000 de saldo (disponible 500,000); T10 vacía; T12 sin límite; T13 (casa) 400,000.
select pruebas.f_tarjeta(6, pruebas.libro_personal('ana@ejemplo.test'), 1000000, 0);
select pruebas.f_tarjeta(7, pruebas.libro_personal('ana@ejemplo.test'), 1000000, 500000);
select pruebas.f_tarjeta(8, pruebas.libro_personal('ana@ejemplo.test'), 1000000, 500000);
select pruebas.f_tarjeta(9, pruebas.libro_personal('ana@ejemplo.test'), 1000000, 500000);
select pruebas.f_tarjeta(10, pruebas.libro_personal('ana@ejemplo.test'), 1000000, 0);
select pruebas.f_tarjeta(11, pruebas.libro_personal('ana@ejemplo.test'), 1000000, 500000);
select pruebas.f_tarjeta(12, pruebas.libro_personal('ana@ejemplo.test'), null, 500000);
select pruebas.f_tarjeta(13, 'f1000000-0000-4000-8000-000000000001', 500000, 100000);
select pruebas.msi_previo(n, pruebas.libro_personal('ana@ejemplo.test')) from unnest(array[301, 302, 303, 304, 305, 306, 307, 308, 309, 310]) n;
select pruebas.msi_previo(n, 'f1000000-0000-4000-8000-000000000001') from unnest(array[311, 312]) n;

select pruebas.como('ana@ejemplo.test');
select pruebas.ok(pruebas.msi(301, pruebas.libro_personal('ana@ejemplo.test'), 6, 300000) is not null,
  '4: (control) un MSI nuevo de 300,000 cabe en T6 (1,000,000 disponibles)');
select pruebas.falla($$update public.fin_msi set monto_total_centavos = 5000000 where id = pruebas.id_msi(301)$$,
  '4 (ataque): subir el total después de crearlo se rechaza (42501)', '42501');
select pruebas.falla($$update public.fin_msi set via = 'importacion' where id = pruebas.id_msi(301)$$,
  '4 (ataque): marcarlo «importacion» después de crearlo se rechaza', '42501');
select pruebas.falla($$update public.fin_msi set pagadas_al_crear = 1 where id = pruebas.id_msi(301)$$,
  '4 (ataque): decir después que ya tenía mensualidades pagadas se rechaza', '42501');
select pruebas.falla($$update public.fin_msi set monto_total_centavos = 5000000, via = 'importacion', pagadas_al_crear = 3 where id = pruebas.id_msi(301)$$,
  '4 (ataque): ni las tres a la vez', '42501');
select pruebas.como_servicio();
select pruebas.falla($$update public.fin_msi set monto_total_centavos = 5000000 where id = pruebas.id_msi(301)$$,
  '4: service_role tampoco puede subir el total', '42501');
select pruebas.como_postgres();
select pruebas.falla($$update public.fin_msi set via = 'importacion' where id = pruebas.id_msi(301)$$,
  '4: ni el dueño de la tabla puede cambiar la vía', '42501');
select pruebas.ok((select s.monto_total_centavos = 300000 and s.via = 'manual' and s.pagadas_al_crear = 0 from public.fin_msi s where s.id = pruebas.id_msi(301)),
  '4: tras los ataques la ficha sigue como se creó');
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.fin_msi set comercio = 'Tienda de ejemplo', descripcion = 'Refrigerador de ejemplo' where id = pruebas.id_msi(301)$$), 1,
  '4: el comercio y la descripción sí se pueden corregir');
select pruebas.igual(pruebas.afecta($$update public.fin_msi set via = via, pagadas_al_crear = pagadas_al_crear, monto_total_centavos = monto_total_centavos,
    tarjeta_deuda_id = tarjeta_deuda_id, activo = activo, mensualidades = mensualidades, fecha_compra = fecha_compra where id = pruebas.id_msi(301)$$), 1,
  '4: reenviar la fila completa con los mismos valores (como hace la app al guardar) pasa');

-- Reactivar: se revisa como un MSI nuevo contra T7 (500,000 disponibles).
select pruebas.ok(pruebas.msi(302, pruebas.libro_personal('ana@ejemplo.test'), 7, 900000, p_activo => false) is not null,
  '4: un MSI inactivo de 900,000 se crea (los inactivos no ocupan límite)');
select pruebas.falla($$update public.fin_msi set activo = true where id = pruebas.id_msi(302)$$,
  '4 (ataque): reactivarlo con 900,000 en una tarjeta con 500,000 disponibles se rechaza (FN001)', 'FN001');
select pruebas.ok(pruebas.msi(303, pruebas.libro_personal('ana@ejemplo.test'), 7, 400000, p_activo => false) is not null,
  '4: otro inactivo de 400,000');
select pruebas.igual(pruebas.afecta($$update public.fin_msi set activo = true where id = pruebas.id_msi(303)$$), 1,
  '4: reactivar el de 400,000 cabe y pasa');
select pruebas.falla($$update public.fin_msi set activo = true where id = pruebas.id_msi(302)$$,
  '4: y el de 900,000 sigue sin caber (el reactivado ya ocupa lo suyo)', 'FN001');
-- Con apertura: lo que ocupa es su saldo restante confirmado.
select pruebas.como_postgres();
select pruebas.ok(pruebas.msi(304, pruebas.libro_personal('ana@ejemplo.test'), 8, 100000, p_activo => false) is not null,
  '4: un MSI inactivo declarado de 100,000 pero con una apertura de 900,000 en su cuenta');
select pruebas.apertura('f7a00000-0000-4000-8000-000000000304', pruebas.libro_personal('ana@ejemplo.test'), 900000);
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$update public.fin_msi set activo = true where id = pruebas.id_msi(304)$$,
  '4 (ataque): lo que ocupa es la apertura real (900,000 > 500,000), no lo declarado: FN001', 'FN001');
-- Ligar después a una tarjeta.
select pruebas.como_postgres();
select pruebas.ok(pruebas.msi(305, pruebas.libro_personal('ana@ejemplo.test'), null, 900000) is not null, '4: un MSI de 900,000 sin tarjeta ligada se crea');
select pruebas.ok(pruebas.msi(306, pruebas.libro_personal('ana@ejemplo.test'), null, 400000) is not null, '4: otro de 400,000 sin ligar');
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$update public.fin_msi set tarjeta_deuda_id = 'f7b00000-0000-4000-8000-000000000009' where id = pruebas.id_msi(305)$$,
  '4 (ataque): ligar el de 900,000 a T9 (500,000 disponibles) se rechaza (FN001)', 'FN001');
select pruebas.igual(pruebas.afecta($$update public.fin_msi set tarjeta_deuda_id = 'f7b00000-0000-4000-8000-000000000009' where id = pruebas.id_msi(306)$$), 1,
  '4: ligar el de 400,000 a T9 cabe y pasa');
-- Moverlo de una tarjeta a otra.
select pruebas.como_postgres();
select pruebas.ok(pruebas.msi(307, pruebas.libro_personal('ana@ejemplo.test'), 10, 900000) is not null, '4: un MSI de 900,000 en T10 (vacía) entra');
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$update public.fin_msi set tarjeta_deuda_id = 'f7b00000-0000-4000-8000-000000000011' where id = pruebas.id_msi(307)$$,
  '4 (ataque): moverlo a T11 (500,000 disponibles) se rechaza (FN001)', 'FN001');
select pruebas.igual(pruebas.afecta($$update public.fin_msi set tarjeta_deuda_id = 'f7b00000-0000-4000-8000-000000000012' where id = pruebas.id_msi(307)$$), 1,
  '4: ligarlo a una tarjeta sin límite capturado pasa (no hay contra qué comparar)');
select pruebas.igual(pruebas.afecta($$update public.fin_msi set tarjeta_deuda_id = null where id = pruebas.id_msi(307)$$), 1,
  '4: desligarlo de la tarjeta nunca ocupa límite: pasa');
-- Lo importado o en curso es historia: igual que al crear, no se revisa al reactivar o ligar.
select pruebas.como_postgres();
select pruebas.ok(pruebas.msi(308, pruebas.libro_personal('ana@ejemplo.test'), 11, 9000000, 'importacion', p_activo => false) is not null,
  '4: un MSI importado (historia) inactivo de 9,000,000');
select pruebas.ok(pruebas.msi(309, pruebas.libro_personal('ana@ejemplo.test'), 11, 9000000, 'manual', 3::smallint, p_activo => false) is not null,
  '4: un MSI en curso (3 pagadas) inactivo de 9,000,000');
select pruebas.ok(pruebas.msi(310, pruebas.libro_personal('ana@ejemplo.test'), null, 9000000, 'importacion') is not null,
  '4: un MSI importado sin ligar de 9,000,000');
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.fin_msi set activo = true where id = pruebas.id_msi(308)$$), 1,
  '4: reactivar el importado pasa (historia, como al crear)');
select pruebas.igual(pruebas.afecta($$update public.fin_msi set activo = true where id = pruebas.id_msi(309)$$), 1,
  '4: reactivar el que ya tenía pagadas pasa');
select pruebas.igual(pruebas.afecta($$update public.fin_msi set tarjeta_deuda_id = 'f7b00000-0000-4000-8000-000000000011' where id = pruebas.id_msi(310)$$), 1,
  '4: ligar el importado pasa');
-- El mensaje no lleva cifras.
do $$
declare
  v_msg text; v_hint text; v_estado text;
begin
  begin
    update public.fin_msi set activo = true where id = pruebas.id_msi(302);
  exception when others then
    get stacked diagnostics v_msg = message_text, v_hint = pg_exception_hint, v_estado = returned_sqlstate;
  end;
  perform pruebas.igual(v_estado, 'FN001', '4: el rechazo al reactivar es FN001, el mismo de las compras');
  perform pruebas.igual(v_msg, 'limite_tarjeta_excedido', '4: con el mismo mensaje');
  perform pruebas.ok(v_msg !~ '[0-9$]' and v_hint !~ '[0-9$]', '4: sin dígitos ni «$» en el mensaje ni en el hint');
end
$$;

-- Ataques de otros roles sobre el MSI de Ana: la política de UPDATE no les deja tocar ninguna fila (ni ven un rechazo del límite).
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.fin_msi set activo = true where id = pruebas.id_msi(302)$$), 0, '4 (ataque): la pareja no toca el MSI personal de Ana (0 filas)');
select pruebas.como('carla@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.fin_msi set activo = true where id = pruebas.id_msi(302)$$), 0, '4 (ataque): la familiar tampoco');
select pruebas.como('diana@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.fin_msi set activo = true where id = pruebas.id_msi(302)$$), 0, '4 (ataque): ni la cuidadora');
select pruebas.como('casa@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.fin_msi set activo = true where id = pruebas.id_msi(302)$$), 0, '4 (ataque): ni la tablet de la casa');
select pruebas.como('marta@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.fin_msi set activo = true where id = pruebas.id_msi(302)$$), 0, '4 (ataque): ni la cuenta maestra');
select pruebas.como('elena@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.fin_msi set activo = true where id = pruebas.id_msi(302)$$), 0, '4 (ataque): ni la dueña de otro hogar');
select pruebas.como('nuevo@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.fin_msi set activo = true where id = pruebas.id_msi(302)$$), 0, '4 (ataque): ni quien no tiene hogar');
select pruebas.como_anon();
select pruebas.falla($$update public.fin_msi set activo = true where id = pruebas.id_msi(302)$$, '4 (ataque): anon no tiene privilegio', '42501');
select pruebas.como_postgres();
select pruebas.ok(not (select s.activo from public.fin_msi s where s.id = pruebas.id_msi(302)), '4: el MSI de 900,000 sigue inactivo tras todos los ataques');

-- Un libro compartido: Alex (miembro, administra) sí intenta, y el límite y la inmutabilidad lo detienen. T13 tiene 400,000 disponibles.
select pruebas.como('alex@ejemplo.test');
select pruebas.ok(pruebas.msi(311, 'f1000000-0000-4000-8000-000000000001', 13, 300000) is not null,
  '4: (control) Alex crea en la casa un MSI de 300,000 (caben 400,000)');
select pruebas.falla($$update public.fin_msi set monto_total_centavos = 4000000 where id = pruebas.id_msi(311)$$,
  '4 (ataque): Alex, que administra el libro, no sube el total después (42501)', '42501');
select pruebas.ok(pruebas.msi(312, 'f1000000-0000-4000-8000-000000000001', 13, 900000, p_activo => false) is not null,
  '4: Alex crea uno inactivo de 900,000 (no ocupa límite)');
select pruebas.falla($$update public.fin_msi set activo = true where id = pruebas.id_msi(312)$$,
  '4 (ataque): y no lo reactiva: lo disponible quedó en 100,000 (FN001)', 'FN001');
select pruebas.como('marta@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.fin_msi set activo = true where id = pruebas.id_msi(312)$$), 0, '4 (ataque): la cuenta maestra (solo lectura) no toca el MSI de la casa');
select pruebas.como('carla@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.fin_msi set activo = true where id = pruebas.id_msi(312)$$), 0, '4 (ataque): la familiar no toca el MSI de la casa');
select pruebas.como_postgres();
update public.membresias set activa = false, hasta = now() where persona_id = pruebas.id_persona('alex@ejemplo.test');
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.fin_msi set comercio = 'Otra tienda' where id = pruebas.id_msi(311)$$), 0,
  '4 (ataque): Alex dado de baja ya no toca el MSI de la casa (0 filas)');
select pruebas.como_postgres();

-- ================================================================= 5. Filas ya existentes: nada se rompe
-- Una ficha «importacion» ya guardada (como las que hay hoy en la base) se sigue pudiendo corregir en lo que no decide el límite.
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.fin_msi set descripcion = 'Corregida' where id = pruebas.id_msi(310)$$), 1,
  '5: un MSI importado ya guardado sigue aceptando correcciones de descripción');
select pruebas.igual(pruebas.afecta($$update public.fin_msi set activo = false where id = pruebas.id_msi(310)$$), 1,
  '5: y se puede desactivar (la baja sin apertura no se toca)');
select pruebas.como_postgres();
select pruebas.ok(exists (select 1 from public.fin_movimientos m where m.via = 'importacion' and m.cuenta_origen_id = 'f7a00000-0000-4000-8000-000000000002'),
  '5: los movimientos «importacion» ya guardados siguen ahí, sin tocarse (el disparador solo mira el INSERT)');

rollback;
