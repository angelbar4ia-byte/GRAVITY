-- «Dar de baja el MSI» (P-C12): contraasiento de la apertura con motivo, solo quien administra el libro
-- (migración 20261167000000_finanzas_msi_dar_de_baja.sql; D19, D20, D36; docs/specs/fase-8-finanzas-conciliacion-estado-cuenta.md, 6.4, 13.7, CE39).
-- Todas las fechas, cifras y tarjetas son INVENTADAS.
begin;

-- ------------------------------------------------------------------- ayudantes (se deshacen con el rollback)
-- Un movimiento como el rol actual; en el libro de Papá va en su nombre y con motivo.
create function pruebas.mov(p_tipo text, p_origen uuid, p_destino uuid, p_monto bigint, p_id uuid default gen_random_uuid(),
                            p_anula uuid default null)
returns uuid
language sql
as $$
  insert into public.fin_movimientos (id, hogar_id, tipo, fecha, registrado_en, cuenta_origen_id, cuenta_destino_id,
                                      monto_centavos, via, estado_inicial, realizado_por, registrado_por, en_nombre_de, motivo, anula_a)
  values (p_id, 'b0000000-0000-4000-8000-000000000001', p_tipo, '2027-01-05', '2027-01-05 12:00-06', p_origen, p_destino,
          p_monto, 'manual', 'confirmado',
          coalesce(public.persona_actual(), pruebas.id_persona('ana@ejemplo.test')),
          coalesce(public.persona_actual(), pruebas.id_persona('ana@ejemplo.test')),
          case when (select c.libro_id from public.fin_cuentas c where c.id = coalesce(p_origen, p_destino)) = 'f1000000-0000-4000-8000-000000000002'
               then 'e0000000-0000-4000-8000-000000000001'::uuid end,
          case when p_anula is not null then 'Se capturó de más (ejemplo)'
               when (select c.libro_id from public.fin_cuentas c where c.id = coalesce(p_origen, p_destino)) = 'f1000000-0000-4000-8000-000000000002'
               then 'Movimiento de Papá (ejemplo)' end,
          p_anula)
  returning id
$$;
grant execute on function pruebas.mov(text, uuid, uuid, bigint, uuid, uuid) to anon, authenticated, service_role;

-- Una compra a meses con su cuenta pasivo, su deuda de clase msi, su ficha (historia: «importacion») y, si p_apertura, su apertura
-- por p_saldo. Ids: cuenta f9e0…m, deuda f9f0…m, ficha f9d0…m, apertura f9c0…m. p_tarjeta es la deuda de la tarjeta (o nula).
create function pruebas.t152_msi(p_m int, p_libro uuid, p_tarjeta uuid default null, p_saldo bigint default 600000, p_apertura boolean default true)
returns uuid
language plpgsql
as $$
declare
  v_cuenta uuid := ('f9e00000-0000-4000-8000-' || lpad(p_m::text, 12, '0'))::uuid;
  v_deuda  uuid := ('f9f00000-0000-4000-8000-' || lpad(p_m::text, 12, '0'))::uuid;
  v_msi    uuid := ('f9d00000-0000-4000-8000-' || lpad(p_m::text, 12, '0'))::uuid;
begin
  insert into public.fin_cuentas (id, hogar_id, libro_id, nombre, tipo)
  values (v_cuenta, 'b0000000-0000-4000-8000-000000000001', p_libro, 'MSI de prueba ' || p_m, 'prestamo');
  insert into public.fin_deudas (id, hogar_id, libro_id, nombre, tipo, clase, cuenta_pasivo_id, abono_centavos, frecuencia, tasa_anual_pb)
  values (v_deuda, 'b0000000-0000-4000-8000-000000000001', p_libro, 'MSI ' || p_m, 'msi', 'msi', v_cuenta, 50000, 'mensual', 0);
  insert into public.fin_msi (id, hogar_id, libro_id, deuda_id, tarjeta_deuda_id, cuenta_pasivo_id, fecha_compra,
                              monto_total_centavos, mensualidades, activo, via)
  values (v_msi, 'b0000000-0000-4000-8000-000000000001', p_libro, v_deuda, p_tarjeta, v_cuenta, '2026-11-10', p_saldo, 12, true, 'importacion');
  if p_apertura then
    perform pruebas.mov('apertura', v_cuenta, pruebas.cuenta_sistema(p_libro, 'apertura'), p_saldo,
                        ('f9c00000-0000-4000-8000-' || lpad(p_m::text, 12, '0'))::uuid);
  end if;
  return v_msi;
end
$$;

create function pruebas.t152_msi_id(p_m int) returns uuid language sql immutable
as $$ select ('f9d00000-0000-4000-8000-' || lpad(p_m::text, 12, '0'))::uuid $$;
create function pruebas.t152_anul_id(p_m int) returns uuid language sql immutable
as $$ select ('f9a10000-0000-4000-8000-' || lpad(p_m::text, 12, '0'))::uuid $$;
-- Saldo adeudado de la cuenta del MSI (lo confirmado): origen suma, destino resta. Como postgres, sin RLS.
create function pruebas.t152_saldo(p_m int) returns bigint
language sql stable security definer set search_path = ''
as $$
  select coalesce(sum(case when m.cuenta_origen_id = c then m.monto_centavos else -m.monto_centavos end), 0)::bigint
    from public.fin_movimientos m, (select ('f9e00000-0000-4000-8000-' || lpad(p_m::text, 12, '0'))::uuid as c) x
   where (m.cuenta_origen_id = x.c or m.cuenta_destino_id = x.c) and m.estado_inicial = 'confirmado'
$$;
create function pruebas.t152_n_movs() returns integer
language sql stable security definer set search_path = ''
as $$ select count(*)::int from public.fin_movimientos $$;
create function pruebas.t152_msi_activo(p_m int) returns boolean
language sql stable security definer set search_path = ''
as $$ select s.activo from public.fin_msi s where s.id = ('f9d00000-0000-4000-8000-' || lpad(p_m::text, 12, '0'))::uuid $$;
create function pruebas.t152_deuda_activa(p_m int) returns boolean
language sql stable security definer set search_path = ''
as $$ select d.activa from public.fin_deudas d where d.id = ('f9f00000-0000-4000-8000-' || lpad(p_m::text, 12, '0'))::uuid $$;
-- El mensaje de un error (para comparar que dos rutas distintas dan EXACTAMENTE el mismo).
create function pruebas.t152_error(p_sql text) returns text
language plpgsql
as $$
declare v_estado text; v_mensaje text;
begin
  begin
    execute p_sql;
  exception when others then
    get stacked diagnostics v_estado = returned_sqlstate, v_mensaje = message_text;
    return v_estado || ' ' || v_mensaje;
  end;
  return 'sin error';
end
$$;
grant execute on function pruebas.t152_msi_id(int), pruebas.t152_anul_id(int), pruebas.t152_saldo(int), pruebas.t152_n_movs(),
  pruebas.t152_msi_activo(int), pruebas.t152_deuda_activa(int), pruebas.t152_error(text) to anon, authenticated, service_role;

-- Escenarios (como postgres). Libro de Ana (personal): MSI 1 (feliz), 2 (ataques y motivos), 3 (con un pago), 4 (guardia), 5 (sin apertura),
-- 6 (idempotencia con otro id). Libro de la casa (compartido): 7. Libro de Papá (representado): 8. Libro de Alex: 9 (se archivará).
select pruebas.como_postgres();
select pruebas.t152_msi(m, pruebas.libro_personal('ana@ejemplo.test')) from generate_series(1, 4) m;
select pruebas.t152_msi(5, pruebas.libro_personal('ana@ejemplo.test'), null, 600000, false);
select pruebas.t152_msi(6, pruebas.libro_personal('ana@ejemplo.test'));
select pruebas.t152_msi(7, 'f1000000-0000-4000-8000-000000000001');
select pruebas.t152_msi(8, 'f1000000-0000-4000-8000-000000000002');
select pruebas.t152_msi(9, pruebas.libro_personal('alex@ejemplo.test'));

-- ================================================================= 1. Estructura
select pruebas.ok((select p.prosecdef and p.provolatile = 'v' and p.proconfig @> array['search_path=""']
                     from pg_proc p where p.oid = 'public.fin_msi_dar_de_baja(uuid, text, uuid)'::regprocedure),
  '1: la función es SECURITY DEFINER con search_path vacío');
select pruebas.ok(has_function_privilege('authenticated', 'public.fin_msi_dar_de_baja(uuid, text, uuid)', 'EXECUTE')
  and not has_function_privilege('anon', 'public.fin_msi_dar_de_baja(uuid, text, uuid)', 'EXECUTE')
  and not has_function_privilege('service_role', 'public.fin_msi_dar_de_baja(uuid, text, uuid)', 'EXECUTE')
  and not has_function_privilege('public', 'public.fin_msi_dar_de_baja(uuid, text, uuid)', 'EXECUTE'),
  '1: solo authenticated la ejecuta (ni anon, ni service_role, ni PUBLIC)');
select pruebas.ok(exists (select 1 from pg_trigger t where t.tgrelid = 'public.fin_msi'::regclass and t.tgname = 'fin_c_baja' and not t.tgisinternal)
  and not has_function_privilege('authenticated', 'public.fin_msi_baja_proteger()', 'EXECUTE'),
  '1: el disparador fin_c_baja de fin_msi existe y su función no se llama desde la API');
select pruebas.ok(pruebas.t152_saldo(1) = 600000 and pruebas.t152_msi_activo(1) and pruebas.t152_deuda_activa(1),
  '1: (control) el MSI 1 empieza activo, con su apertura y con saldo');

-- ================================================================= 2. Quien no administra el libro: nada, y el MISMO error que un MSI que no existe (sin oráculo)
create table pruebas.t152_msg (quien text, msg text);
grant all on pruebas.t152_msg to public;
select pruebas.como('alex@ejemplo.test');
select pruebas.falla($$select public.fin_msi_dar_de_baja(pruebas.t152_msi_id(2), 'Registrado por error (ejemplo)', pruebas.t152_anul_id(2))$$,
  '2 (ataque): la pareja no da de baja un MSI del libro personal de Ana (D19)', '42501');
insert into pruebas.t152_msg select 'alex-ajeno', pruebas.t152_error($$select public.fin_msi_dar_de_baja(pruebas.t152_msi_id(2), 'Registrado por error (ejemplo)', pruebas.t152_anul_id(2))$$);
insert into pruebas.t152_msg select 'alex-inexistente', pruebas.t152_error($$select public.fin_msi_dar_de_baja('f9d00000-0000-4000-8000-0000000fffff', 'Registrado por error (ejemplo)', pruebas.t152_anul_id(2))$$);
select pruebas.como('carla@ejemplo.test');
select pruebas.falla($$select public.fin_msi_dar_de_baja(pruebas.t152_msi_id(7), 'Registrado por error (ejemplo)', pruebas.t152_anul_id(7))$$, '2 (ataque): la familiar no', '42501');
select pruebas.como('diana@ejemplo.test');
select pruebas.falla($$select public.fin_msi_dar_de_baja(pruebas.t152_msi_id(7), 'Registrado por error (ejemplo)', pruebas.t152_anul_id(7))$$, '2 (ataque): la cuidadora no', '42501');
select pruebas.como('casa@ejemplo.test');
select pruebas.falla($$select public.fin_msi_dar_de_baja(pruebas.t152_msi_id(7), 'Registrado por error (ejemplo)', pruebas.t152_anul_id(7))$$, '2 (ataque): Casa no', '42501');
select pruebas.como('marta@ejemplo.test');
select pruebas.falla($$select public.fin_msi_dar_de_baja(pruebas.t152_msi_id(7), 'Registrado por error (ejemplo)', pruebas.t152_anul_id(7))$$, '2 (ataque): la cuenta maestra (solo lectura) no', '42501');
select pruebas.falla($$select public.fin_msi_dar_de_baja(pruebas.t152_msi_id(2), 'Registrado por error (ejemplo)', pruebas.t152_anul_id(2))$$, '2 (ataque): ni en el libro personal de Ana', '42501');
select pruebas.como('elena@ejemplo.test');
select pruebas.falla($$select public.fin_msi_dar_de_baja(pruebas.t152_msi_id(2), 'Registrado por error (ejemplo)', pruebas.t152_anul_id(2))$$, '2 (ataque): la dueña de otro hogar no', '42501');
insert into pruebas.t152_msg select 'elena-ajeno', pruebas.t152_error($$select public.fin_msi_dar_de_baja(pruebas.t152_msi_id(2), 'Registrado por error (ejemplo)', pruebas.t152_anul_id(2))$$);
select pruebas.como('nuevo@ejemplo.test');
select pruebas.falla($$select public.fin_msi_dar_de_baja(pruebas.t152_msi_id(2), 'Registrado por error (ejemplo)', pruebas.t152_anul_id(2))$$, '2 (ataque): alguien sin hogar no', '42501');
select pruebas.como_anon();
select pruebas.falla($$select public.fin_msi_dar_de_baja(pruebas.t152_msi_id(2), 'Registrado por error (ejemplo)', pruebas.t152_anul_id(2))$$, '2 (ataque): anon no', '42501');
select pruebas.como_servicio();
select pruebas.falla($$select public.fin_msi_dar_de_baja(pruebas.t152_msi_id(2), 'Registrado por error (ejemplo)', pruebas.t152_anul_id(2))$$, '2 (ataque): service_role no (sin sesión de persona)', '42501');
select pruebas.como('ana@ejemplo.test');
insert into pruebas.t152_msg select 'ana-inexistente', pruebas.t152_error($$select public.fin_msi_dar_de_baja('f9d00000-0000-4000-8000-0000000fffff', 'Registrado por error (ejemplo)', pruebas.t152_anul_id(2))$$);
select pruebas.como_postgres();
select pruebas.ok((select count(distinct msg) from pruebas.t152_msg) = 1 and (select min(msg) from pruebas.t152_msg) like '42501 %',
  '2: ajeno, inexistente, de otro hogar o sin permiso dan EXACTAMENTE el mismo error 42501 (sin oráculo: no se averigua qué MSI existen)');
select pruebas.ok(pruebas.t152_msi_activo(2) and pruebas.t152_deuda_activa(2) and pruebas.t152_saldo(2) = 600000
  and pruebas.t152_n_movs() = (select count(*)::int from public.fin_movimientos),
  '2: tras todos los intentos nada cambió (el MSI 2 sigue activo y con su saldo)');
select pruebas.igual((select count(*)::int from public.fin_movimientos m where m.tipo = 'anulacion'), 0, '2: ni se creó un solo contraasiento');

-- ================================================================= 3. El motivo
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$select public.fin_msi_dar_de_baja(pruebas.t152_msi_id(2), '', pruebas.t152_anul_id(2))$$, '3: sin motivo no se da de baja', '23514');
select pruebas.falla($$select public.fin_msi_dar_de_baja(pruebas.t152_msi_id(2), null, pruebas.t152_anul_id(2))$$, '3: motivo nulo, tampoco', '23514');
select pruebas.falla($$select public.fin_msi_dar_de_baja(pruebas.t152_msi_id(2), '   ', pruebas.t152_anul_id(2))$$, '3: solo espacios, tampoco', '23514');
select pruebas.falla($$select public.fin_msi_dar_de_baja(pruebas.t152_msi_id(2), 'ab', pruebas.t152_anul_id(2))$$, '3 (CE39): con 2 caracteres visibles se rechaza', '23514');
select pruebas.falla($$select public.fin_msi_dar_de_baja(pruebas.t152_msi_id(2), E'a​b\t ', pruebas.t152_anul_id(2))$$, '3: los invisibles no cuentan', '23514');
select pruebas.falla($$select public.fin_msi_dar_de_baja(pruebas.t152_msi_id(2), '...', pruebas.t152_anul_id(2))$$, '3: la puntuación sola no es un motivo', '23514');
select pruebas.falla($$select public.fin_msi_dar_de_baja(pruebas.t152_msi_id(2), repeat('abcde fghij ', 17), pruebas.t152_anul_id(2))$$,
  '3: un motivo de más de 200 caracteres se rechaza (22023)', '22023');
select pruebas.falla($$select public.fin_msi_dar_de_baja(pruebas.t152_msi_id(2), 'Registrado por error (ejemplo)', null)$$, '3: sin id de contraasiento, 22023', '22023');
select pruebas.como_postgres();
select pruebas.ok(pruebas.t152_msi_activo(2) and pruebas.t152_deuda_activa(2) and pruebas.t152_saldo(2) = 600000
  and (select count(*) from public.fin_movimientos m where m.tipo = 'anulacion') = 0, '3: ningún intento fallido cambió nada');

-- ================================================================= 4. La baja feliz (MSI 1): contraasiento con motivo, MSI y deuda inactivos, nada se borra
create table pruebas.t152_antes as select (select count(*) from public.fin_movimientos) as movs, (select count(*) from public.fin_msi) as msis,
                                       (select count(*) from public.fin_cuentas) as cuentas, (select count(*) from public.fin_deudas) as deudas;
select pruebas.como('ana@ejemplo.test');
select pruebas.ok((public.fin_msi_dar_de_baja(pruebas.t152_msi_id(1), '  Registrado por error (ejemplo)  ', pruebas.t152_anul_id(1))) =
  jsonb_build_object('msi_id', pruebas.t152_msi_id(1), 'anulacion_id', pruebas.t152_anul_id(1), 'ya_estaba', false),
  '4: Ana, titular de su libro, da de baja el MSI y la respuesta trae msi_id, anulacion_id y ya_estaba = false (sin cifras)');
select pruebas.como_postgres();
select pruebas.ok(
  (select m.tipo = 'anulacion' and m.anula_a = 'f9c00000-0000-4000-8000-000000000001' and m.monto_centavos = 600000
          and m.cuenta_origen_id = a.cuenta_destino_id and m.cuenta_destino_id = a.cuenta_origen_id
          and m.motivo = 'Registrado por error (ejemplo)' and m.fecha = a.fecha and m.estado_inicial = 'confirmado'
          and m.registrado_por = pruebas.id_persona('ana@ejemplo.test') and m.en_nombre_de is null and m.via = 'manual'
     from public.fin_movimientos m join public.fin_movimientos a on a.id = m.anula_a where m.id = pruebas.t152_anul_id(1)),
  '4: el contraasiento anula la apertura: mismo monto, origen y destino invertidos, la fecha de la apertura y el motivo (sin espacios sobrantes)');
select pruebas.ok(exists (select 1 from public.fin_movimientos where id = 'f9c00000-0000-4000-8000-000000000001' and tipo = 'apertura' and monto_centavos = 600000),
  '4: la apertura sigue intacta en el libro (solo agregar: no se borró ni se editó)');
select pruebas.ok(pruebas.t152_saldo(1) = 0, '4: el saldo de la cuenta del MSI queda en cero');
select pruebas.ok(pruebas.t152_msi_activo(1) = false and pruebas.t152_deuda_activa(1) = false, '4: el MSI y su deuda quedan inactivos');
select pruebas.ok(
  (select a.movs + 1 = (select count(*) from public.fin_movimientos) and a.msis = (select count(*) from public.fin_msi)
          and a.cuentas = (select count(*) from public.fin_cuentas) and a.deudas = (select count(*) from public.fin_deudas) from pruebas.t152_antes a),
  '4: se agregó exactamente UN movimiento y no se borró ninguna cuenta, deuda ni ficha');
select pruebas.ok(
  (select count(*) = 1 and bool_and(b.persona_id = pruebas.id_persona('ana@ejemplo.test') and b.registro_id = pruebas.t152_msi_id(1)::text
                                    and b.detalle::text !~* '(error|ejemplo|600000)')
     from public.bitacora b where b.accion = 'finanzas.msi_baja' and b.tabla = 'fin_msi'),
  '4: queda en la bitácora quién y qué MSI, SIN el motivo ni cifras (D20)');
select pruebas.ok(exists (select 1 from public.bitacora b where b.tabla = 'fin_msi' and b.accion = 'actualizar' and b.registro_id = pruebas.t152_msi_id(1)::text),
  '4: el cambio de «activo» del MSI también queda en la bitácora de siempre');

-- Idempotencia.
select pruebas.como('ana@ejemplo.test');
select pruebas.ok((public.fin_msi_dar_de_baja(pruebas.t152_msi_id(1), 'Registrado por error (ejemplo)', pruebas.t152_anul_id(1))) =
  jsonb_build_object('msi_id', pruebas.t152_msi_id(1), 'anulacion_id', pruebas.t152_anul_id(1), 'ya_estaba', true),
  '4: repetir con el mismo id (cola, doble clic) responde «ya estaba» con el mismo contraasiento y no duplica');
select pruebas.ok((public.fin_msi_dar_de_baja(pruebas.t152_msi_id(1), 'Otro motivo cualquiera', gen_random_uuid()))->>'ya_estaba' = 'true'
  and (public.fin_msi_dar_de_baja(pruebas.t152_msi_id(1), 'Otro motivo cualquiera', gen_random_uuid())) -> 'anulacion_id' = 'null'::jsonb,
  '4: con otro id y otro motivo, un MSI ya dado de baja responde «ya estaba» y no agrega nada');
select pruebas.falla($$select public.fin_msi_dar_de_baja(pruebas.t152_msi_id(6), 'Registrado por error (ejemplo)', pruebas.t152_anul_id(1))$$,
  '4: el mismo id de contraasiento para OTRO MSI es 23505', '23505');
select pruebas.falla($$select public.fin_msi_dar_de_baja(pruebas.t152_msi_id(6), 'Registrado por error (ejemplo)', 'f9c00000-0000-4000-8000-000000000006')$$,
  '4: ni el id de un movimiento que no es un contraasiento de este MSI', '23505');
select pruebas.como_postgres();
select pruebas.igual((select count(*)::int from public.fin_movimientos m where m.tipo = 'anulacion'), 1, '4: sigue habiendo UN solo contraasiento');
select pruebas.ok(pruebas.t152_msi_activo(6) and pruebas.t152_saldo(6) = 600000, '4: y el MSI 6 no cambió');

-- ================================================================= 5. Sin caminos a medias (disparador de fin_msi)
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$update public.fin_msi set activo = false where id = pruebas.t152_msi_id(4)$$,
  '5: desactivar un MSI con su apertura VIVA se rechaza: la baja lleva su contraasiento (23514)', '23514');
select pruebas.ok((select s.activo from public.fin_msi s where s.id = pruebas.t152_msi_id(4)), '5: y el MSI sigue activo');
select pruebas.falla($$update public.fin_msi set activo = true where id = pruebas.t152_msi_id(1)$$,
  '5: un MSI dado de baja no se reactiva (23514)', '23514');
select pruebas.ok(pruebas.afecta($$update public.fin_msi set descripcion = 'Compra de ejemplo' where id = pruebas.t152_msi_id(4)$$) = 1,
  '5: (control) editar otra columna del MSI sigue igual');
select pruebas.ok(pruebas.afecta($$update public.fin_msi set activo = false where id = pruebas.t152_msi_id(5)$$) = 1
  and pruebas.afecta($$update public.fin_msi set activo = true where id = pruebas.t152_msi_id(5)$$) = 1,
  '5: (control) un MSI sin apertura (historia) se desactiva y reactiva como siempre: la regla es de la apertura, no del MSI');
select pruebas.como_postgres();
select pruebas.falla($$update public.fin_msi set activo = false where id = pruebas.t152_msi_id(4)$$, '5: tampoco el dueño de la tabla', '23514');
select pruebas.falla($$update public.fin_msi set activo = true where id = pruebas.t152_msi_id(1)$$, '5: ni reactivar como el dueño de la tabla', '23514');
select pruebas.como_servicio();
select pruebas.falla($$update public.fin_msi set activo = false where id = pruebas.t152_msi_id(4)$$, '5: ni service_role', '23514');
select pruebas.como_postgres();

-- ================================================================= 6. Con pagos vivos no se da de baja: se anulan antes, cada uno con su motivo
select pruebas.como_postgres();
select pruebas.mov('pago_deuda',
  (select c.id from public.fin_cuentas c where c.libro_id = pruebas.libro_personal('ana@ejemplo.test') and c.clase = 'activo' and c.estado = 'activa' order by c.id limit 1),
  'f9e00000-0000-4000-8000-000000000003', 50000, 'f9c00000-0000-4000-8000-000000000303');
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$select public.fin_msi_dar_de_baja(pruebas.t152_msi_id(3), 'Registrado por error (ejemplo)', pruebas.t152_anul_id(3))$$,
  '6: un MSI con una mensualidad pagada no se da de baja (22023): se anula el pago primero', '22023');
select pruebas.como_postgres();
select pruebas.ok(pruebas.t152_msi_activo(3) and pruebas.t152_deuda_activa(3) and pruebas.t152_saldo(3) = 550000
  and not exists (select 1 from public.fin_movimientos m where m.anula_a = 'f9c00000-0000-4000-8000-000000000003'),
  '6: el rechazo no tocó nada (ni el MSI, ni su saldo, ni la apertura)');
-- Anular el pago (con motivo) y volver a intentar.
select pruebas.como('ana@ejemplo.test');
select pruebas.mov('anulacion', 'f9e00000-0000-4000-8000-000000000003',
  (select m.cuenta_origen_id from public.fin_movimientos m where m.id = 'f9c00000-0000-4000-8000-000000000303'), 50000,
  'f9c00000-0000-4000-8000-000000030399', 'f9c00000-0000-4000-8000-000000000303');
select pruebas.ok((public.fin_msi_dar_de_baja(pruebas.t152_msi_id(3), 'Registrado por error (ejemplo)', pruebas.t152_anul_id(3)))->>'ya_estaba' = 'false',
  '6: con el pago ya anulado, la baja procede');
select pruebas.como_postgres();
select pruebas.ok(pruebas.t152_saldo(3) = 0 and pruebas.t152_msi_activo(3) = false, '6: saldo en cero y MSI inactivo');

-- ================================================================= 7. Libros compartido, de Papá y archivado
-- Compartido: quien lo administra es cualquier miembro (Alex, no solo Ana).
select pruebas.como('alex@ejemplo.test');
select pruebas.ok((public.fin_msi_dar_de_baja(pruebas.t152_msi_id(7), 'Registrado por error (ejemplo)', pruebas.t152_anul_id(7)))->>'ya_estaba' = 'false',
  '7: Alex, miembro del compartido, da de baja un MSI de la casa (administra el libro)');
select pruebas.como_postgres();
select pruebas.ok((select m.registrado_por = pruebas.id_persona('alex@ejemplo.test') from public.fin_movimientos m where m.id = pruebas.t152_anul_id(7)),
  '7: el contraasiento queda a nombre de quien lo hizo');
-- Papá: la suplente no mientras haya albacea; la albacea sí, en su nombre y con motivo.
select pruebas.como('alex@ejemplo.test');
select pruebas.falla($$select public.fin_msi_dar_de_baja(pruebas.t152_msi_id(8), 'Registrado por error (ejemplo)', pruebas.t152_anul_id(8))$$,
  '7 (ataque): el suplente no administra el libro de Papá mientras haya albacea', '42501');
select pruebas.como('ana@ejemplo.test');
select pruebas.ok((public.fin_msi_dar_de_baja(pruebas.t152_msi_id(8), 'Registrado por error (ejemplo)', pruebas.t152_anul_id(8)))->>'ya_estaba' = 'false',
  '7: Ana, albacea, da de baja un MSI del libro de Papá');
select pruebas.como_postgres();
select pruebas.ok((select m.en_nombre_de = 'e0000000-0000-4000-8000-000000000001' and m.motivo = 'Registrado por error (ejemplo)'
                     from public.fin_movimientos m where m.id = pruebas.t152_anul_id(8)),
  '7: el contraasiento va en nombre de Papá y con motivo (las reglas del libro representado)');
-- Un libro archivado no admite movimientos nuevos.
update public.fin_libros set activo = false where id = pruebas.libro_personal('alex@ejemplo.test');
select pruebas.como('alex@ejemplo.test');
select pruebas.falla($$select public.fin_msi_dar_de_baja(pruebas.t152_msi_id(9), 'Registrado por error (ejemplo)', pruebas.t152_anul_id(9))$$,
  '7: en un libro archivado no se da de baja (55000)', '55000');
select pruebas.como_postgres();
select pruebas.ok(pruebas.t152_msi_activo(9) and pruebas.t152_saldo(9) = 600000, '7: y no cambió nada');

-- ================================================================= 8. Efectos fuera de la baja: el límite de la tarjeta y la conciliación
-- Límite: una tarjeta de $20,000.00 con un MSI de $6,000.00 ligado y activo (historia con su apertura).
select pruebas.como_postgres();
insert into public.fin_cuentas (id, hogar_id, libro_id, nombre, tipo, limite_centavos)
  values ('f9a00000-0000-4000-8000-000000000020', 'b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'), 'Tarjeta de prueba 20', 'tarjeta', 2000000);
insert into public.fin_deudas (id, hogar_id, libro_id, nombre, tipo, clase, cuenta_pasivo_id, abono_centavos, frecuencia, tasa_anual_pb)
  values ('f9b00000-0000-4000-8000-000000000020', 'b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
          'Deuda de la tarjeta 20', 'con_costo', 'tarjeta', 'f9a00000-0000-4000-8000-000000000020', 1000, 'mensual', 4500);
select pruebas.t152_msi(20, pruebas.libro_personal('ana@ejemplo.test'), 'f9b00000-0000-4000-8000-000000000020');
select pruebas.igual(public.fin_limite_tarjeta_disponible('f9a00000-0000-4000-8000-000000000020'), 1400000::bigint,
  '8: (control) con el MSI activo la tarjeta tiene $14,000.00 disponibles de $20,000.00');
select pruebas.como('ana@ejemplo.test');
select public.fin_msi_dar_de_baja(pruebas.t152_msi_id(20), 'Registrado por error (ejemplo)', pruebas.t152_anul_id(20));
select pruebas.como_postgres();
select pruebas.igual(public.fin_limite_tarjeta_disponible('f9a00000-0000-4000-8000-000000000020'), 2000000::bigint,
  '8: dar de baja el MSI devuelve su saldo al disponible de la tarjeta (el MSI ya no ocupa límite)');

-- Conciliación: un MSI fuera (de un periodo anterior) avisa; al darlo de baja el aviso que no salió se cancela.
select pruebas.como_postgres();
insert into public.fin_cuentas (id, hogar_id, libro_id, nombre, tipo, limite_centavos)
  values ('f9a00000-0000-4000-8000-000000000021', 'b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'), 'Tarjeta de prueba 21', 'tarjeta', 2000000);
insert into public.fin_deudas (id, hogar_id, libro_id, nombre, tipo, clase, cuenta_pasivo_id, abono_centavos, frecuencia, tasa_anual_pb)
  values ('f9b00000-0000-4000-8000-000000000021', 'b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'),
          'Deuda de la tarjeta 21', 'con_costo', 'tarjeta', 'f9a00000-0000-4000-8000-000000000021', 1000, 'mensual', 4500);
insert into public.fin_estados_cuenta (id, hogar_id, libro_id, deuda_id, fecha_corte, fecha_limite_pago, saldo_al_corte_centavos,
    pago_minimo_centavos, pago_sin_intereses_centavos, registrado_en, registrado_por)
  select ('f9100000-0000-4000-8000-0000000002' || lpad(i::text, 2, '0'))::uuid, 'b0000000-0000-4000-8000-000000000001',
         pruebas.libro_personal('ana@ejemplo.test'), 'f9b00000-0000-4000-8000-000000000021', c, c + 20, 123400, 5000, 123400,
         (c + 1)::timestamptz + interval '15 hours', pruebas.id_persona('ana@ejemplo.test')
    from (values (1, '2026-12-14'::date), (2, '2027-01-14')) v(i, c);
select pruebas.t152_msi(21, pruebas.libro_personal('ana@ejemplo.test'), 'f9b00000-0000-4000-8000-000000000021');
insert into public.fin_vinculos_estado_cuenta (hogar_id, libro_id, deuda_id, fecha_corte, msi_id, resultado, como, registrado_por, registrado_en)
  values ('b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'), 'f9b00000-0000-4000-8000-000000000021', '2027-01-14',
          pruebas.t152_msi_id(21), 'fuera', 'marcado_por_persona', pruebas.id_persona('ana@ejemplo.test'), '2027-01-16 10:00-06');
insert into public.fin_cortes_conciliados (hogar_id, libro_id, deuda_id, fecha_corte, via, comparables, lineas_sin_capturar, registrado_por, registrado_en)
  values ('b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'), 'f9b00000-0000-4000-8000-000000000021', '2027-01-14',
          'manual', 3, 0, pruebas.id_persona('ana@ejemplo.test'), '2027-01-16 10:00-06');
select pruebas.igual(public.avisos_generar_conciliacion_ec('2027-01-20 12:00-06'), 1, '8: el MSI fuera de un periodo anterior genera su aviso');
select pruebas.igual((select count(*)::int from public.avisos a where a.objeto_id = 'f9b00000-0000-4000-8000-000000000021' and a.estado in ('pendiente', 'agrupada')), 1,
  '8: sin salir');
select pruebas.como('ana@ejemplo.test');
select public.fin_msi_dar_de_baja(pruebas.t152_msi_id(21), 'Registrado por error (ejemplo)', pruebas.t152_anul_id(21));
select pruebas.como_postgres();
select pruebas.igual(public.avisos_generar_conciliacion_ec('2027-01-21 12:00-06'), 0, '8: la corrida siguiente no crea nada');
select pruebas.igual((select count(*)::int from public.avisos a where a.objeto_id = 'f9b00000-0000-4000-8000-000000000021' and a.estado = 'cancelada'), 1,
  '8 (caso 33): al dar de baja el MSI su alerta se cierra: el aviso que no había salido se cancela (y no se borra)');

rollback;
