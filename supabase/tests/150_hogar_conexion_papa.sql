-- Papá desconectado en el SERVIDOR: la bandera `hogar_conexion_papa` y el generador de avisos de la conciliación
-- (migraciones 20261164000000_hogar_conexion_papa.sql y 20261166000000_finanzas_conciliacion_avisos_papa_msi.sql;
--  D32, D36 «Servidor de la conciliación»; D5, D19).
-- Todas las fechas, cifras y tarjetas son INVENTADAS. Corte 14/ene/2027, fecha límite de pago 03/feb/2027 (México, UTC-6).
begin;

-- ------------------------------------------------------------------- ayudantes (se deshacen con el rollback)
create function pruebas.mov(p_tipo text, p_origen uuid, p_destino uuid, p_monto bigint, p_id uuid default gen_random_uuid())
returns uuid
language sql
as $$
  insert into public.fin_movimientos (id, hogar_id, tipo, fecha, registrado_en, cuenta_origen_id, cuenta_destino_id,
                                      monto_centavos, via, estado_inicial, realizado_por, registrado_por, en_nombre_de, motivo)
  values (p_id, 'b0000000-0000-4000-8000-000000000001', p_tipo, '2027-01-05', '2027-01-05 12:00-06', p_origen, p_destino,
          p_monto, 'manual', 'confirmado',
          coalesce(public.persona_actual(), pruebas.id_persona('ana@ejemplo.test')),
          coalesce(public.persona_actual(), pruebas.id_persona('ana@ejemplo.test')),
          case when (select c.libro_id from public.fin_cuentas c where c.id = p_origen) = 'f1000000-0000-4000-8000-000000000002'
               then 'e0000000-0000-4000-8000-000000000001'::uuid end,
          case when (select c.libro_id from public.fin_cuentas c where c.id = p_origen) = 'f1000000-0000-4000-8000-000000000002'
               then 'Gasto de Papá (ejemplo)' end)
  returning id
$$;

-- Una tarjeta conciliada con UN movimiento fuera (cuenta, deuda de clase tarjeta, estado del corte 14/ene, gasto, vínculo y resumen).
-- Ids: cuenta f9a0…n, deuda f9b0…n, gasto f9c0…n. Como postgres. Devuelve la deuda.
create function pruebas.t150_tarjeta(p_n int, p_libro uuid, p_hogar uuid default 'b0000000-0000-4000-8000-000000000001')
returns uuid
language plpgsql
as $$
declare
  v_cuenta uuid := ('f9a00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid;
  v_deuda  uuid := ('f9b00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid;
  v_mov    uuid := ('f9c00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid;
begin
  insert into public.fin_cuentas (id, hogar_id, libro_id, nombre, tipo, limite_centavos)
  values (v_cuenta, p_hogar, p_libro, 'Tarjeta de prueba ' || p_n, 'tarjeta', 2000000);
  insert into public.fin_deudas (id, hogar_id, libro_id, nombre, tipo, clase, cuenta_pasivo_id, abono_centavos, frecuencia, tasa_anual_pb)
  values (v_deuda, p_hogar, p_libro, 'Deuda de la tarjeta ' || p_n, 'con_costo', 'tarjeta', v_cuenta, 1000, 'mensual', 4500);
  insert into public.fin_estados_cuenta (id, hogar_id, libro_id, deuda_id, fecha_corte, fecha_limite_pago, saldo_al_corte_centavos,
      pago_minimo_centavos, pago_sin_intereses_centavos, registrado_en, registrado_por)
  values (('f9100000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid, p_hogar, p_libro, v_deuda,
          '2027-01-14', '2027-02-03', 123400, 5000, 123400, '2027-01-15 09:00-06', pruebas.id_persona('ana@ejemplo.test'));
  perform pruebas.mov('gasto', v_cuenta, 'c2000000-0000-4000-8000-000000000001', 1001, v_mov);
  insert into public.fin_vinculos_estado_cuenta (hogar_id, libro_id, deuda_id, fecha_corte, movimiento_id, resultado, como,
                                                 registrado_por, registrado_en)
  values (p_hogar, p_libro, v_deuda, '2027-01-14', v_mov, 'fuera', 'marcado_por_persona',
          pruebas.id_persona('ana@ejemplo.test'), '2027-01-16 10:00-06');
  insert into public.fin_cortes_conciliados (hogar_id, libro_id, deuda_id, fecha_corte, via, comparables, lineas_sin_capturar,
                                             registrado_por, registrado_en)
  values (p_hogar, p_libro, v_deuda, '2027-01-14', 'manual', 3, 0, pruebas.id_persona('ana@ejemplo.test'), '2027-01-16 10:00-06');
  return v_deuda;
end
$$;

-- La clave de un aviso de la conciliación.
create function pruebas.clave(p_prefijo text, p_n int, p_orden int, p_corte date default '2027-01-14') returns text
language sql immutable
as $$ select p_prefijo || ':f9b00000-0000-4000-8000-' || lpad(p_n::text, 12, '0') || ':' || p_corte::text || ':' || p_orden $$;

-- Cuántos avisos de la conciliación tiene una tarjeta (todas las personas y estados) y cuántos siguen sin salir.
create function pruebas.avisos_de(p_n int) returns integer
language sql stable
as $$ select count(*)::int from public.avisos a where a.objeto_id = ('f9b00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid
                                                and a.tipo in ('movimiento_fuera_de_estado', 'linea_sin_capturar') $$;
create function pruebas.avisos_sin_salir(p_n int) returns integer
language sql stable
as $$ select count(*)::int from public.avisos a where a.objeto_id = ('f9b00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid
                                                and a.tipo in ('movimiento_fuera_de_estado', 'linea_sin_capturar')
                                                and a.estado in ('pendiente', 'agrupada', 'pospuesta') $$;

grant execute on function pruebas.mov(text, uuid, uuid, bigint, uuid) to anon, authenticated, service_role;

-- Escenarios (una tarjeta cada uno; todas conciliadas el 16/ene con un movimiento fuera):
--  1  libro de Ana (personal)      2  libro de la casa (compartido)      3  libro de Papá (representado, albacea Ana)
--  4  libro de Papá (otro caso: se resuelve el avisos ya enviado)
select pruebas.como_postgres();
select pruebas.t150_tarjeta(1, pruebas.libro_personal('ana@ejemplo.test'));
select pruebas.t150_tarjeta(2, 'f1000000-0000-4000-8000-000000000001');
select pruebas.t150_tarjeta(3, 'f1000000-0000-4000-8000-000000000002');
select pruebas.t150_tarjeta(4, 'f1000000-0000-4000-8000-000000000002');

-- ================================================================= 1. Estructura
select pruebas.ok((select c.relrowsecurity from pg_class c where c.oid = 'public.hogar_conexion_papa'::regclass), '1: la tabla tiene RLS activada');
select pruebas.igual((select count(*)::int from public.hogar_conexion_papa), 0,
  '1: por omisión no hay fila en ningún hogar (sin fila = Papá desconectado)');
select pruebas.ok(
  (select a.attname::text from pg_attribute a where a.attrelid = 'public.hogar_conexion_papa'::regclass and a.attname = 'conectado') is not null
  and (select pg_get_expr(d.adbin, d.adrelid) from pg_attrdef d join pg_attribute a on a.attrelid = d.adrelid and a.attnum = d.adnum
        where d.adrelid = 'public.hogar_conexion_papa'::regclass and a.attname = 'conectado') = 'false',
  '1: la columna «conectado» está APAGADA por omisión');
select pruebas.ok(
  (select count(*) from pg_trigger t where t.tgrelid = 'public.hogar_conexion_papa'::regclass and not t.tgisinternal
      and t.tgname in ('a_estampar', 'z_bitacora', 'z_cancelar_avisos')) = 3,
  '1: tiene sus tres disparadores (estampar quién y cuándo, bitácora y cancelar avisos)');
select pruebas.ok(
  has_table_privilege('authenticated', 'public.hogar_conexion_papa', 'SELECT')
  and has_column_privilege('authenticated', 'public.hogar_conexion_papa', 'hogar_id', 'INSERT')
  and has_column_privilege('authenticated', 'public.hogar_conexion_papa', 'conectado', 'INSERT')
  and has_column_privilege('authenticated', 'public.hogar_conexion_papa', 'conectado', 'UPDATE')
  and not has_column_privilege('authenticated', 'public.hogar_conexion_papa', 'hogar_id', 'UPDATE')
  and not has_column_privilege('authenticated', 'public.hogar_conexion_papa', 'cambiado_por', 'INSERT')
  and not has_column_privilege('authenticated', 'public.hogar_conexion_papa', 'cambiado_por', 'UPDATE')
  and not has_column_privilege('authenticated', 'public.hogar_conexion_papa', 'cambiado_en', 'INSERT')
  and not has_column_privilege('authenticated', 'public.hogar_conexion_papa', 'cambiado_en', 'UPDATE'),
  '1: authenticated lee, inserta hogar_id y conectado y cambia solo «conectado» (quién y cuándo los pone el servidor)');
select pruebas.ok(
  not has_table_privilege('authenticated', 'public.hogar_conexion_papa', 'DELETE')
  and not has_table_privilege('authenticated', 'public.hogar_conexion_papa', 'TRUNCATE')
  and not has_table_privilege('service_role', 'public.hogar_conexion_papa', 'DELETE')
  and not has_table_privilege('service_role', 'public.hogar_conexion_papa', 'INSERT')
  and not has_table_privilege('service_role', 'public.hogar_conexion_papa', 'UPDATE')
  and not has_table_privilege('anon', 'public.hogar_conexion_papa', 'SELECT')
  and not has_table_privilege('anon', 'public.hogar_conexion_papa', 'INSERT'),
  '1: nadie borra ni vacía la bandera; service_role solo lee; anon no ve nada');
select pruebas.ok(
  not has_function_privilege('authenticated', 'public.hogar_conexion_papa_estampar()', 'EXECUTE')
  and not has_function_privilege('authenticated', 'public.hogar_conexion_papa_cancelar_avisos()', 'EXECUTE')
  and not has_function_privilege('anon', 'public.hogar_conexion_papa_cancelar_avisos()', 'EXECUTE'),
  '1: las funciones internas del disparador no se llaman desde la API');

-- ================================================================= 2. Papá desconectado (sin fila): el servidor NO genera sus avisos
select pruebas.igual(public.avisos_generar_conciliacion_ec('2027-01-20 12:00-06'), 1 + 2 + 0,
  '2 (D36): sin bandera, la corrida del 20/ene crea el aviso de Ana (libro personal) y los dos de la casa (Ana y Alex), NINGUNO del libro de Papá');
select pruebas.igual(pruebas.avisos_de(3) + pruebas.avisos_de(4), 0, '2: del libro de Papá no se crea ni un aviso (ni «:1» ni nadie)');
select pruebas.ok(pruebas.avisos_de(1) = 1 and pruebas.avisos_de(2) = 2,
  '2: los libros personal y compartido siguen igual (el interruptor es solo de Papá)');
select pruebas.igual(public.avisos_generar_conciliacion_ec('2027-02-02 23:30-06'), 3,
  '2: el recordatorio del 2/feb tampoco existe para Papá: solo los de los otros libros (Ana, y los dos de la casa)');
select pruebas.igual(pruebas.avisos_de(3) + pruebas.avisos_de(4), 0, '2: nada de Papá en el recordatorio');
select pruebas.igual((select count(*)::int from public.fin_vinculos_estado_cuenta where libro_id = 'f1000000-0000-4000-8000-000000000002'), 2,
  '2: los vínculos y cortes de Papá se conservan (no se borra nada; solo se deja de avisar)');

-- ================================================================= 2b. (M-5, revisión de la Fase 8) Nadie más que la dueña CREA la bandera
-- Todavía no hay fila: el INSERT de cualquier otra persona del hogar debe rechazarlo la RLS (42501), con la bandera encendida o apagada.
-- Si la política de INSERT dejara pasar a cualquier miembro, la pareja o la familiar podrían reconectar a Papá sin la dueña.
select pruebas.como('alex@ejemplo.test');
select pruebas.falla($$insert into public.hogar_conexion_papa (hogar_id, conectado) values ('b0000000-0000-4000-8000-000000000001', true)$$,
  '2b (ataque): el coadministrador (pareja) no crea la bandera encendida en su hogar', '42501');
select pruebas.falla($$insert into public.hogar_conexion_papa (hogar_id, conectado) values ('b0000000-0000-4000-8000-000000000001', false)$$,
  '2b (ataque): ni apagada', '42501');
select pruebas.como('carla@ejemplo.test');
select pruebas.falla($$insert into public.hogar_conexion_papa (hogar_id, conectado) values ('b0000000-0000-4000-8000-000000000001', true)$$,
  '2b (ataque): la familiar no la crea', '42501');
select pruebas.como('diana@ejemplo.test');
select pruebas.falla($$insert into public.hogar_conexion_papa (hogar_id, conectado) values ('b0000000-0000-4000-8000-000000000001', true)$$,
  '2b (ataque): la cuidadora no la crea', '42501');
select pruebas.como('casa@ejemplo.test');
select pruebas.falla($$insert into public.hogar_conexion_papa (hogar_id, conectado) values ('b0000000-0000-4000-8000-000000000001', true)$$,
  '2b (ataque): la cuenta de la casa (tablet) no la crea', '42501');
select pruebas.como('marta@ejemplo.test');
select pruebas.falla($$insert into public.hogar_conexion_papa (hogar_id, conectado) values ('b0000000-0000-4000-8000-000000000001', true)$$,
  '2b (ataque): la cuenta maestra tampoco', '42501');
select pruebas.como('elena@ejemplo.test');
select pruebas.falla($$insert into public.hogar_conexion_papa (hogar_id, conectado) values ('b0000000-0000-4000-8000-000000000001', true)$$,
  '2b (ataque): la dueña de OTRO hogar no la crea en este', '42501');
select pruebas.como('nuevo@ejemplo.test');
select pruebas.falla($$insert into public.hogar_conexion_papa (hogar_id, conectado) values ('b0000000-0000-4000-8000-000000000001', true)$$,
  '2b (ataque): quien no es de ningún hogar no la crea', '42501');
select pruebas.como_anon();
select pruebas.falla($$insert into public.hogar_conexion_papa (hogar_id, conectado) values ('b0000000-0000-4000-8000-000000000001', true)$$,
  '2b (ataque): anon no la crea', '42501');
select pruebas.como_servicio();
select pruebas.falla($$insert into public.hogar_conexion_papa (hogar_id, conectado) values ('b0000000-0000-4000-8000-000000000001', true)$$,
  '2b (ataque): service_role no la crea (sin privilegio de INSERT)', '42501');
select pruebas.como_postgres();
select pruebas.igual((select count(*)::int from public.hogar_conexion_papa), 0,
  '2b: tras todos los intentos sigue sin haber fila (Papá desconectado) y el generador no cambió');

-- ================================================================= 3. Permisos de la bandera (RLS)
-- El dueño la enciende (su hogar), y solo ella.
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.cuenta('select 1 from public.hogar_conexion_papa'), 0, '3: Ana ve que no hay fila (desconectado)');
insert into public.hogar_conexion_papa (hogar_id, conectado) values ('b0000000-0000-4000-8000-000000000001', true);
select pruebas.ok((select h.conectado and h.cambiado_por = pruebas.id_persona('ana@ejemplo.test') and h.cambiado_en is not null
                     from public.hogar_conexion_papa h), '3: Ana, la dueña, la enciende y queda quién y cuándo (lo puso el servidor)');
select pruebas.como_postgres();
select pruebas.igual((select count(*)::int from public.bitacora b where b.tabla = 'hogar_conexion_papa' and b.accion = 'insertar'
                        and b.hogar_id = 'b0000000-0000-4000-8000-000000000001' and b.persona_id = pruebas.id_persona('ana@ejemplo.test')), 1,
  '3: el alta queda en la bitácora con quién la hizo');
-- Lo ven todos los miembros del hogar; no el de otro hogar ni anon.
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.cuenta('select 1 from public.hogar_conexion_papa'), 1, '3: Alex (coadministrador) la lee');
select pruebas.como('carla@ejemplo.test');
select pruebas.igual(pruebas.cuenta('select 1 from public.hogar_conexion_papa'), 1, '3: la familiar la lee (para sincronizar su interruptor)');
select pruebas.como('diana@ejemplo.test');
select pruebas.igual(pruebas.cuenta('select 1 from public.hogar_conexion_papa'), 1, '3: la cuidadora la lee');
select pruebas.como('casa@ejemplo.test');
select pruebas.igual(pruebas.cuenta('select 1 from public.hogar_conexion_papa'), 1, '3: la cuenta de la casa la lee');
select pruebas.como('marta@ejemplo.test');
select pruebas.igual(pruebas.cuenta('select 1 from public.hogar_conexion_papa'), 1, '3: la cuenta maestra la lee');
select pruebas.como('elena@ejemplo.test');
select pruebas.igual(pruebas.cuenta('select 1 from public.hogar_conexion_papa'), 0, '3: la dueña de otro hogar no ve la bandera de este');
select pruebas.como('nuevo@ejemplo.test');
select pruebas.igual(pruebas.cuenta('select 1 from public.hogar_conexion_papa'), 0, '3: alguien sin hogar no ve nada');
select pruebas.como_anon();
select pruebas.falla('select * from public.hogar_conexion_papa', '3: anon no lee la bandera', '42501');
select pruebas.como_servicio();
select pruebas.igual(pruebas.cuenta('select 1 from public.hogar_conexion_papa'), 1, '3: service_role la lee (el generador y las funciones de servidor)');
select pruebas.falla($$update public.hogar_conexion_papa set conectado = false$$, '3: service_role no la cambia (no tiene privilegio)', '42501');
select pruebas.como_postgres();

-- Ataques: nadie más que el dueño la cambia, ni la crea en otro hogar.
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.hogar_conexion_papa set conectado = false$$), 0,
  '3 (ataque): el coadministrador no la apaga (RLS: 0 filas)');
select pruebas.como('carla@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.hogar_conexion_papa set conectado = false$$), 0, '3 (ataque): la familiar tampoco');
select pruebas.como('diana@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.hogar_conexion_papa set conectado = false$$), 0, '3 (ataque): ni la cuidadora');
select pruebas.como('casa@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.hogar_conexion_papa set conectado = false$$), 0, '3 (ataque): ni la cuenta de la casa');
select pruebas.como('marta@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.hogar_conexion_papa set conectado = false$$), 0, '3 (ataque): ni la cuenta maestra');
select pruebas.como('elena@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.hogar_conexion_papa set conectado = false$$), 0, '3 (ataque): ni la dueña de otro hogar');
select pruebas.falla($$insert into public.hogar_conexion_papa (hogar_id, conectado) values ('b0000000-0000-4000-8000-000000000001', false)$$,
  '3 (ataque): la dueña de otro hogar no crea otra en este (llave repetida o RLS)');
select pruebas.como('nuevo@ejemplo.test');
select pruebas.falla($$insert into public.hogar_conexion_papa (hogar_id, conectado) values ('b0000000-0000-4000-8000-000000000002', true)$$,
  '3 (ataque): quien no tiene hogar no crea una', '42501');
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$insert into public.hogar_conexion_papa (hogar_id, conectado) values ('b0000000-0000-4000-8000-000000000002', true)$$,
  '3 (ataque): Ana no la crea en el hogar vecino (no es su dueña)', '42501');
select pruebas.falla($$update public.hogar_conexion_papa set hogar_id = 'b0000000-0000-4000-8000-000000000002'$$,
  '3 (ataque): nadie cambia a qué hogar pertenece (sin privilegio de columna)', '42501');
select pruebas.falla($$update public.hogar_conexion_papa set cambiado_por = null$$, '3 (ataque): ni quién la cambió', '42501');
select pruebas.falla($$update public.hogar_conexion_papa set cambiado_en = '2020-01-01'$$, '3 (ataque): ni cuándo', '42501');
select pruebas.falla($$delete from public.hogar_conexion_papa$$, '3 (ataque): ni la dueña la borra (se apaga, no se borra)', '42501');
select pruebas.falla($$truncate public.hogar_conexion_papa$$, '3 (ataque): ni la vacía', '42501');
select pruebas.como_anon();
select pruebas.falla($$insert into public.hogar_conexion_papa (hogar_id, conectado) values ('b0000000-0000-4000-8000-000000000001', true)$$,
  '3 (ataque): anon no inserta', '42501');
select pruebas.como_postgres();
select pruebas.ok((select h.conectado from public.hogar_conexion_papa h where h.hogar_id = 'b0000000-0000-4000-8000-000000000001'),
  '3: tras todos los ataques la bandera sigue encendida');

-- Elena enciende la de SU hogar: no afecta al de Ana.
select pruebas.como('elena@ejemplo.test');
insert into public.hogar_conexion_papa (hogar_id, conectado) values ('b0000000-0000-4000-8000-000000000002', true);
select pruebas.igual(pruebas.cuenta('select 1 from public.hogar_conexion_papa'), 1, '3: Elena ve solo la de su hogar');
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.cuenta('select 1 from public.hogar_conexion_papa'), 1, '3: Ana ve solo la suya');
select pruebas.como_postgres();

-- ================================================================= 4. Encendida: el libro de Papá vuelve a avisar (solo a la albacea)
select pruebas.igual(public.avisos_generar_conciliacion_ec('2027-01-20 12:00-06'), 2,
  '4: con la bandera encendida la corrida del 20/ene crea los avisos de Papá: dos tarjetas, uno para su albacea (Ana) cada una');
select pruebas.ok(pruebas.avisos_de(3) = 1 and pruebas.avisos_de(4) = 1, '4: un aviso por tarjeta de Papá');
select pruebas.igual(
  (select string_agg(split_part(u.email, '@', 1), ',' order by u.email) from public.avisos a
     join public.personas p on p.id = a.persona_id join auth.users u on u.id = p.usuario_id
    where a.objeto_id = 'f9b00000-0000-4000-8000-000000000003'), 'ana',
  '4: solo a la albacea (el suplente no, mientras haya albacea; D17)');
select pruebas.igual(public.avisos_generar_conciliacion_ec('2027-01-20 12:00-06'), 0, '4: repetir la corrida no duplica nada');
select pruebas.igual(pruebas.avisos_sin_salir(3) + pruebas.avisos_sin_salir(4), 2, '4: los avisos de Papá están sin salir');

-- ================================================================= 5. Apagarla cancela AL INSTANTE lo que no salió (sin esperar al generador)
-- Uno de los avisos de Papá ya salió: ese no se toca.
update public.avisos set estado = 'enviada', enviada_en = '2027-01-20 12:01-06' where objeto_id = 'f9b00000-0000-4000-8000-000000000004';
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.hogar_conexion_papa set conectado = false$$), 0, '5 (ataque): Alex no la apaga');
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.hogar_conexion_papa set conectado = false$$), 1, '5: Ana, la dueña, la apaga');
select pruebas.como_postgres();
select pruebas.igual((select a.estado from public.avisos a where a.objeto_id = 'f9b00000-0000-4000-8000-000000000003'), 'cancelada',
  '5: el aviso de Papá que no había salido se canceló al apagar la bandera, sin esperar la corrida del generador');
select pruebas.igual((select a.estado from public.avisos a where a.objeto_id = 'f9b00000-0000-4000-8000-000000000004'), 'enviada',
  '5: el que ya salió se conserva tal cual');
select pruebas.ok(pruebas.avisos_sin_salir(1) + pruebas.avisos_sin_salir(2) >= 3,
  '5: los avisos de los libros personal y compartido no se tocan');
select pruebas.igual(pruebas.avisos_de(3) + pruebas.avisos_de(4), 2, '5: no se borró ninguna fila (los dos avisos de Papá siguen existiendo)');
select pruebas.igual(public.avisos_generar_conciliacion_ec('2027-01-21 12:00-06'), 0, '5: apagada otra vez, la siguiente corrida no crea nada de Papá');
select pruebas.igual(pruebas.avisos_sin_salir(3) + pruebas.avisos_sin_salir(4), 0, '5: y no deja pendiente ninguno');
select pruebas.ok((select h.conectado = false and h.cambiado_por = pruebas.id_persona('ana@ejemplo.test') from public.hogar_conexion_papa h
                    where h.hogar_id = 'b0000000-0000-4000-8000-000000000001'), '5: queda apagada y quién la cambió');
select pruebas.igual((select count(*)::int from public.bitacora b where b.tabla = 'hogar_conexion_papa' and b.accion = 'actualizar'
                        and b.hogar_id = 'b0000000-0000-4000-8000-000000000001' and b.persona_id = pruebas.id_persona('ana@ejemplo.test')), 1,
  '5: apagarla queda en la bitácora (es el historial de la bandera)');
-- Un UPDATE sin cambio de valor no deja rastro ni cambia «cuándo».
create table pruebas.t150_cuando as select h.cambiado_en from public.hogar_conexion_papa h where h.hogar_id = 'b0000000-0000-4000-8000-000000000001';
select pg_sleep(0.05);
select pruebas.como('ana@ejemplo.test');
update public.hogar_conexion_papa set conectado = false;
select pruebas.como_postgres();
select pruebas.igual((select h.cambiado_en from public.hogar_conexion_papa h where h.hogar_id = 'b0000000-0000-4000-8000-000000000001'),
  (select c.cambiado_en from pruebas.t150_cuando c), '5: apagarla otra vez no cambia «cuándo»');
select pruebas.igual((select count(*)::int from public.bitacora b where b.tabla = 'hogar_conexion_papa' and b.accion = 'actualizar'
                        and b.hogar_id = 'b0000000-0000-4000-8000-000000000001'), 1, '5: ni deja otro rastro');

-- ================================================================= 6. Sin fila (o fila borrada por el administrador de la base) = apagada: el generador también cancela
-- Se vuelve a encender y a generar; luego se «quita» la fila como postgres (la API no puede) y la corrida cancela lo pendiente.
select pruebas.como('ana@ejemplo.test');
update public.hogar_conexion_papa set conectado = true;
select pruebas.como_postgres();
select pruebas.igual(public.avisos_generar_conciliacion_ec('2027-01-22 12:00-06'), 0,
  '6: reencendida, la corrida no duplica (las claves ya existían; las canceladas no reviven)');
select pruebas.igual(pruebas.avisos_sin_salir(3), 0, '6: un aviso cancelado no vuelve a salir por reencender (idempotente por clave); el recordatorio sí llegará a su fecha');
select pruebas.igual(public.avisos_generar_conciliacion_ec('2027-02-02 12:00-06'), 2 + 0,
  '6: el recordatorio del 2/feb (límite − 3) de Papá sí se crea con la bandera encendida: dos tarjetas, para su albacea');
select pruebas.igual(pruebas.avisos_sin_salir(3) + pruebas.avisos_sin_salir(4), 2, '6: están sin salir');
delete from public.hogar_conexion_papa where hogar_id = 'b0000000-0000-4000-8000-000000000001';
select pruebas.igual(public.avisos_generar_conciliacion_ec('2027-02-02 12:30-06'), 0, '6: sin fila el generador no crea nada de Papá');
select pruebas.igual(pruebas.avisos_sin_salir(3) + pruebas.avisos_sin_salir(4), 0,
  '6: y cancela lo pendiente de Papá en la misma corrida (no hace falta que alguien apague la bandera)');
select pruebas.igual(pruebas.avisos_de(3) + pruebas.avisos_de(4), 4, '6: nunca se borraron los avisos (2 de la primera corrida y 2 recordatorios)');

-- ================================================================= 7. La bandera de otro hogar no enciende este
-- (La fila del hogar vecino sigue encendida; el libro de Papá de ESTE hogar no depende de ella.)
select pruebas.ok((select h.conectado from public.hogar_conexion_papa h where h.hogar_id = 'b0000000-0000-4000-8000-000000000002'),
  '7: (control) el hogar vecino la tiene encendida');
select pruebas.igual(public.avisos_generar_conciliacion_ec('2027-02-02 13:00-06'), 0,
  '7: eso no hace que el libro de Papá de este hogar avise');
select pruebas.igual(pruebas.avisos_sin_salir(3) + pruebas.avisos_sin_salir(4), 0, '7: sigue sin avisos de Papá');

rollback;
