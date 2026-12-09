-- Conciliar compras a meses (MSI) con el estado de cuenta: vínculos de MSI y avisos del servidor
-- (migraciones 20261165000000_finanzas_vinculos_msi.sql y 20261166000000_finanzas_conciliacion_avisos_papa_msi.sql;
--  D36 «cierre» y «Servidor de la conciliación»; P-C11 un corte más de espera y P-C13 «otro saldo restante» solo en «Revisar»;
--  docs/specs/fase-8-finanzas-conciliacion-estado-cuenta.md, 13.3, 13.5, 13.7, CE30, CE31, CE37, CE38).
-- Todas las fechas, cifras y tarjetas son INVENTADAS. Estados con corte 14/dic/2026 y 14/ene/2027 (fecha límite 03/feb/2027), México UTC-6.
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
          null, null)
  returning id
$$;
grant execute on function pruebas.mov(text, uuid, uuid, bigint, uuid) to anon, authenticated, service_role;

-- Una tarjeta (cuenta, deuda de clase tarjeta) con un estado de cuenta por cada corte de p_cortes (fecha límite = corte + 20 días).
-- Ids: cuenta f9a0…n, deuda f9b0…n. Como postgres. Devuelve la deuda.
create function pruebas.t151_tarjeta(p_n int, p_libro uuid, p_cortes date[])
returns uuid
language plpgsql
as $$
declare
  v_cuenta uuid := ('f9a00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid;
  v_deuda  uuid := ('f9b00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid;
  c        date;
  i        int := 0;
begin
  insert into public.fin_cuentas (id, hogar_id, libro_id, nombre, tipo, limite_centavos)
  values (v_cuenta, 'b0000000-0000-4000-8000-000000000001', p_libro, 'Tarjeta de prueba ' || p_n, 'tarjeta', 2000000);
  insert into public.fin_deudas (id, hogar_id, libro_id, nombre, tipo, clase, cuenta_pasivo_id, abono_centavos, frecuencia, tasa_anual_pb)
  values (v_deuda, 'b0000000-0000-4000-8000-000000000001', p_libro, 'Deuda de la tarjeta ' || p_n, 'con_costo', 'tarjeta', v_cuenta,
          1000, 'mensual', 4500);
  foreach c in array p_cortes loop
    i := i + 1;
    insert into public.fin_estados_cuenta (id, hogar_id, libro_id, deuda_id, fecha_corte, fecha_limite_pago, saldo_al_corte_centavos,
        pago_minimo_centavos, pago_sin_intereses_centavos, registrado_en, registrado_por)
    values (('f9100000-0000-4000-8000-' || lpad((p_n * 10 + i)::text, 12, '0'))::uuid, 'b0000000-0000-4000-8000-000000000001', p_libro,
            v_deuda, c, c + 20, 123400, 5000, 123400, (c + 1)::timestamptz + interval '15 hours', pruebas.id_persona('ana@ejemplo.test'));
  end loop;
  return v_deuda;
end
$$;

-- Una compra a meses ligada a la tarjeta p_n (cuenta pasivo, deuda de clase msi y ficha). Ids: cuenta f9e0…m, deuda f9f0…m, ficha f9d0…m.
-- «importacion» y sin apertura: es historia, no pasa por el límite. Como postgres. Devuelve la ficha.
create function pruebas.t151_msi(p_m int, p_tarjeta int, p_fecha date, p_activo boolean default true, p_ligada boolean default true)
returns uuid
language plpgsql
as $$
declare
  v_libro  uuid := (select d.libro_id from public.fin_deudas d where d.id = ('f9b00000-0000-4000-8000-' || lpad(p_tarjeta::text, 12, '0'))::uuid);
  v_cuenta uuid := ('f9e00000-0000-4000-8000-' || lpad(p_m::text, 12, '0'))::uuid;
  v_deuda  uuid := ('f9f00000-0000-4000-8000-' || lpad(p_m::text, 12, '0'))::uuid;
  v_msi    uuid := ('f9d00000-0000-4000-8000-' || lpad(p_m::text, 12, '0'))::uuid;
begin
  insert into public.fin_cuentas (id, hogar_id, libro_id, nombre, tipo)
  values (v_cuenta, 'b0000000-0000-4000-8000-000000000001', v_libro, 'MSI de prueba ' || p_m, 'prestamo');
  insert into public.fin_deudas (id, hogar_id, libro_id, nombre, tipo, clase, cuenta_pasivo_id, abono_centavos, frecuencia, tasa_anual_pb)
  values (v_deuda, 'b0000000-0000-4000-8000-000000000001', v_libro, 'MSI ' || p_m, 'msi', 'msi', v_cuenta, 50000, 'mensual', 0);
  insert into public.fin_msi (id, hogar_id, libro_id, deuda_id, tarjeta_deuda_id, cuenta_pasivo_id, fecha_compra,
                              monto_total_centavos, mensualidades, activo, via)
  values (v_msi, 'b0000000-0000-4000-8000-000000000001', v_libro, v_deuda,
          case when p_ligada then ('f9b00000-0000-4000-8000-' || lpad(p_tarjeta::text, 12, '0'))::uuid end,
          v_cuenta, p_fecha, 720000, 12, p_activo, 'importacion');
  return v_msi;
end
$$;

-- Un gasto con la tarjeta p_n. Id f9c0…(n*100+i). Como postgres. Devuelve el movimiento.
create function pruebas.t151_gasto(p_n int, p_i int) returns uuid
language sql
as $$ select pruebas.mov('gasto', ('f9a00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid, 'c2000000-0000-4000-8000-000000000001',
                         1000 + p_i, ('f9c00000-0000-4000-8000-' || lpad((p_n * 100 + p_i)::text, 12, '0'))::uuid) $$;

-- El libro de la tarjeta p_n (leído sin RLS: así un intento de otra persona llega al insert y es la política quien lo niega).
create function pruebas.t151_libro(p_n int) returns uuid
language sql stable security definer set search_path = ''
as $$ select d.libro_id from public.fin_deudas d where d.id = ('f9b00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid $$;
grant execute on function pruebas.t151_libro(int) to anon, authenticated, service_role;

-- Un vínculo de un MSI (p_msi = número del MSI) o de un movimiento (p_gasto = i del gasto de la tarjeta) frente a un corte, como el rol actual.
create function pruebas.t151_vinc(p_n int, p_msi int, p_gasto int, p_resultado text, p_como text,
                                  p_corte date default '2027-01-14', p_en timestamptz default '2027-01-16 10:00-06',
                                  p_id uuid default gen_random_uuid())
returns uuid
language sql
as $$
  insert into public.fin_vinculos_estado_cuenta (id, hogar_id, libro_id, deuda_id, fecha_corte, movimiento_id, msi_id, resultado, como,
                                                 registrado_por, registrado_en)
  values (p_id, 'b0000000-0000-4000-8000-000000000001', pruebas.t151_libro(p_n),
          ('f9b00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid, p_corte,
          case when p_gasto is not null then ('f9c00000-0000-4000-8000-' || lpad((p_n * 100 + p_gasto)::text, 12, '0'))::uuid end,
          case when p_msi is not null then ('f9d00000-0000-4000-8000-' || lpad(p_msi::text, 12, '0'))::uuid end,
          p_resultado, p_como, coalesce(public.persona_actual(), pruebas.id_persona('ana@ejemplo.test')), p_en)
  returning id
$$;
grant execute on function pruebas.t151_vinc(int, int, int, text, text, date, timestamptz, uuid) to anon, authenticated, service_role;

-- El resumen de una conciliación (como postgres).
create function pruebas.t151_conciliar(p_n int, p_comparables int, p_corte date default '2027-01-14', p_en timestamptz default '2027-01-16 10:00-06')
returns void
language sql
as $$
  insert into public.fin_cortes_conciliados (hogar_id, libro_id, deuda_id, fecha_corte, via, comparables, lineas_sin_capturar, registrado_por, registrado_en)
  select 'b0000000-0000-4000-8000-000000000001', d.libro_id, d.id, p_corte, 'manual', p_comparables, 0,
         pruebas.id_persona('ana@ejemplo.test'), p_en
    from public.fin_deudas d where d.id = ('f9b00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid
$$;

create function pruebas.clave(p_prefijo text, p_n int, p_orden int, p_corte date default '2027-01-14') returns text
language sql immutable
as $$ select p_prefijo || ':f9b00000-0000-4000-8000-' || lpad(p_n::text, 12, '0') || ':' || p_corte::text || ':' || p_orden $$;

-- Avisos de la conciliación de una tarjeta (cualquier estado) y los que siguen sin salir; a quién llegó.
create function pruebas.avisos_de(p_n int) returns integer
language sql stable
as $$ select count(*)::int from public.avisos a where a.objeto_id = ('f9b00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid
                                                and a.tipo in ('movimiento_fuera_de_estado', 'linea_sin_capturar') $$;
create function pruebas.avisos_sin_salir(p_n int) returns integer
language sql stable
as $$ select count(*)::int from public.avisos a where a.objeto_id = ('f9b00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid
                                                and a.tipo in ('movimiento_fuera_de_estado', 'linea_sin_capturar')
                                                and a.estado in ('pendiente', 'agrupada', 'pospuesta') $$;
create function pruebas.a_quien_de(p_n int) returns text
language sql stable
as $$
  select coalesce(string_agg(split_part(u.email, '@', 1), ',' order by u.email), '')
    from public.avisos a join public.personas p on p.id = a.persona_id join auth.users u on u.id = p.usuario_id
   where a.objeto_id = ('f9b00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid
     and a.tipo in ('movimiento_fuera_de_estado', 'linea_sin_capturar') and a.clave like '%:1'
$$;

-- ------------------------------------------------------------------- escenarios (todos como postgres, conciliados el 16/ene)
select pruebas.como_postgres();
-- Tarjetas 1 a 12 en el libro personal de Ana (estados 14/dic/2026 y 14/ene/2027, salvo las indicadas); la 13 en el compartido.
select pruebas.t151_tarjeta(n, pruebas.libro_personal('ana@ejemplo.test'), array['2026-12-14'::date, '2027-01-14']) from generate_series(1, 5) n;
select pruebas.t151_tarjeta(6, pruebas.libro_personal('ana@ejemplo.test'), array['2026-12-14'::date, '2027-01-14', '2027-02-14']);
select pruebas.t151_tarjeta(7, pruebas.libro_personal('ana@ejemplo.test'), array['2027-01-14'::date]);              -- sin corte anterior
select pruebas.t151_tarjeta(n, pruebas.libro_personal('ana@ejemplo.test'), array['2026-12-14'::date, '2027-01-14']) from generate_series(8, 12) n;
select pruebas.t151_tarjeta(13, 'f1000000-0000-4000-8000-000000000001', array['2026-12-14'::date, '2027-01-14']);
select pruebas.t151_tarjeta(14, pruebas.libro_personal('ana@ejemplo.test'), array['2026-12-14'::date, '2027-01-14']);   -- para las reglas del vínculo

-- 1  P-C11: MSI del periodo (13/ene, > corte anterior) que un cliente marcó «fuera»
select pruebas.t151_msi(11, 1, '2027-01-13');
select pruebas.t151_vinc(1, 11, null, 'fuera', 'marcado_por_persona');
select pruebas.t151_conciliar(1, 4);
-- 2  MSI de un periodo anterior (10/nov), activo y sin fila en el estado: fuera de verdad
select pruebas.t151_msi(21, 2, '2026-11-10');
select pruebas.t151_vinc(2, 21, null, 'fuera', 'marcado_por_persona');
select pruebas.t151_conciliar(2, 4);
-- 3  P-C13: sale en el estado con otro saldo restante: conciliado «difiere»
select pruebas.t151_msi(31, 3, '2026-11-20');
select pruebas.t151_vinc(3, 31, null, 'conciliado', 'difiere');
select pruebas.t151_conciliar(3, 4);
-- 4  frontera: compra del 14/dic (= corte anterior) fuera → alerta;  5  compra del 15/dic (primer día del periodo) → no alerta
select pruebas.t151_msi(41, 4, '2026-12-14');
select pruebas.t151_vinc(4, 41, null, 'fuera', 'marcado_por_persona');
select pruebas.t151_conciliar(4, 4);
select pruebas.t151_msi(51, 5, '2026-12-15');
select pruebas.t151_vinc(5, 51, null, 'fuera', 'marcado_por_persona');
select pruebas.t151_conciliar(5, 4);
-- 6  un corte más: comprada el 13/ene; contra el corte 14/ene «fuera» no alerta; contra el 14/feb (que tampoco la trae) sí
select pruebas.t151_msi(61, 6, '2027-01-13');
select pruebas.t151_vinc(6, 61, null, 'fuera', 'marcado_por_persona');
select pruebas.t151_conciliar(6, 4);
select pruebas.t151_vinc(6, 61, null, 'fuera', 'marcado_por_persona', '2027-02-14', '2027-02-16 10:00-06');
select pruebas.t151_conciliar(6, 4, '2027-02-14', '2027-02-16 10:00-06');
-- 7  sin corte anterior capturado: periodo desconocido, no se concilia ni alerta
select pruebas.t151_msi(71, 7, '2026-11-10');
select pruebas.t151_vinc(7, 71, null, 'fuera', 'marcado_por_persona');
select pruebas.t151_conciliar(7, 4);
-- 8  alerta que luego se cierra al dar de baja (desactivar) el MSI
select pruebas.t151_msi(81, 8, '2026-11-10');
select pruebas.t151_vinc(8, 81, null, 'fuera', 'marcado_por_persona');
select pruebas.t151_conciliar(8, 4);
-- 9  un movimiento fuera Y un MSI fuera: UN solo aviso
select pruebas.t151_msi(91, 9, '2026-11-10');
select pruebas.t151_gasto(9, 1);
select pruebas.t151_vinc(9, 91, null, 'fuera', 'marcado_por_persona');
select pruebas.t151_vinc(9, null, 1, 'fuera', 'marcado_por_persona');
select pruebas.t151_conciliar(9, 4);
-- 10 tope de confiabilidad con 6 comparables: 3 movimientos (2 fuera) y 3 MSI (2 fuera de verdad) → 4 fuera > la mitad: no avisa
select pruebas.t151_gasto(10, i) from generate_series(1, 3) i;
select pruebas.t151_vinc(10, null, i, case when i <= 2 then 'fuera' else 'conciliado' end, case when i <= 2 then 'marcado_por_persona' else 'exacto' end)
  from generate_series(1, 3) i;
select pruebas.t151_msi(100 + i, 10, '2026-11-10') from generate_series(1, 3) i;
select pruebas.t151_vinc(10, 100 + i, null, case when i <= 2 then 'fuera' else 'conciliado' end, case when i <= 2 then 'marcado_por_persona' else 'exacto' end)
  from generate_series(1, 3) i;
select pruebas.t151_conciliar(10, 6);
-- 11 con 5 comparables (3 movimientos y 2 MSI) el tope no aplica: avisa aunque 4 estén fuera
select pruebas.t151_gasto(11, i) from generate_series(1, 3) i;
select pruebas.t151_vinc(11, null, i, case when i <= 2 then 'fuera' else 'conciliado' end, case when i <= 2 then 'marcado_por_persona' else 'exacto' end)
  from generate_series(1, 3) i;
select pruebas.t151_msi(110 + i, 11, '2026-11-10') from generate_series(1, 2) i;
select pruebas.t151_vinc(11, 110 + i, null, 'fuera', 'marcado_por_persona') from generate_series(1, 2) i;
select pruebas.t151_conciliar(11, 5);
-- 12 el tope cuenta solo los «fuera» de MSI que de verdad debían salir: 6 comparables, 3 movimientos fuera y 2 MSI del periodo marcados «fuera»
--    por error (no valen): 3 de 6 no pasa de la mitad → sí avisa (con los 2 inválidos serían 5 de 6)
select pruebas.t151_gasto(12, i) from generate_series(1, 4) i;
select pruebas.t151_vinc(12, null, i, case when i <= 3 then 'fuera' else 'conciliado' end, case when i <= 3 then 'marcado_por_persona' else 'exacto' end)
  from generate_series(1, 4) i;
select pruebas.t151_msi(120 + i, 12, '2027-01-12') from generate_series(1, 2) i;
select pruebas.t151_vinc(12, 120 + i, null, 'fuera', 'marcado_por_persona') from generate_series(1, 2) i;
select pruebas.t151_conciliar(12, 6);
-- 13 libro compartido: un MSI fuera de verdad
select pruebas.t151_msi(131, 13, '2026-11-10');
select pruebas.t151_vinc(13, 131, null, 'fuera', 'marcado_por_persona');
select pruebas.t151_conciliar(13, 4);
select pruebas.t151_msi(132, 13, '2026-11-10');          -- otro MSI de la casa (para probar quién escribe sin tocar la alerta de arriba)
-- 14 sin conciliar: sus MSI sirven para probar las reglas del vínculo
select pruebas.t151_msi(141, 14, '2026-11-10');
select pruebas.t151_msi(190, 14, '2026-11-10', true, false);   -- un MSI sin tarjeta ligada

-- ================================================================= 1. Estructura
select pruebas.ok(
  (select a.attnotnull from pg_attribute a where a.attrelid = 'public.fin_vinculos_estado_cuenta'::regclass and a.attname = 'movimiento_id') = false
  and (select a.attnotnull from pg_attribute a where a.attrelid = 'public.fin_vinculos_estado_cuenta'::regclass and a.attname = 'msi_id') = false,
  '1: movimiento_id y msi_id admiten nulo (uno u otro; lo exige un check)');
select pruebas.ok(
  exists (select 1 from pg_constraint c where c.conrelid = 'public.fin_vinculos_estado_cuenta'::regclass and c.conname = 'fin_vinculos_ec_objeto')
  and exists (select 1 from pg_constraint c where c.conrelid = 'public.fin_vinculos_estado_cuenta'::regclass and c.conname = 'fin_vinculos_ec_msi_fk' and c.contype = 'f')
  and exists (select 1 from pg_constraint c where c.conrelid = 'public.fin_vinculos_estado_cuenta'::regclass and c.conname = 'fin_vinculos_ec_difiere'),
  '1: el check «uno solo de los dos ids», la llave foránea al MSI (mismo libro) y el check de «difiere» existen');
select pruebas.ok(has_column_privilege('authenticated', 'public.fin_vinculos_estado_cuenta', 'msi_id', 'INSERT')
  and not has_column_privilege('authenticated', 'public.fin_vinculos_estado_cuenta', 'msi_id', 'UPDATE')
  and not has_table_privilege('authenticated', 'public.fin_vinculos_estado_cuenta', 'UPDATE')
  and not has_table_privilege('authenticated', 'public.fin_vinculos_estado_cuenta', 'DELETE'),
  '1: la columna nueva se inserta pero nunca se actualiza ni se borra (solo agregar)');
select pruebas.ok(
  (select array_agg(a.attname::text order by a.attname) from pg_attribute a
    where a.attrelid = 'public.fin_vinculos_estado_cuenta'::regclass and a.attnum > 0 and not a.attisdropped and a.atttypid = 'text'::regtype)
  = array['como', 'nota', 'resultado'],
  '1: el vínculo de un MSI sigue sin columnas de texto libre, importes ni comercios (solo la nota acotada)');
select pruebas.ok(not has_function_privilege('authenticated', 'public.fin_vinculos_estado_cuenta_validar()', 'EXECUTE'),
  '1: la función del disparador no se llama desde la API');

-- ================================================================= 2. Reglas del vínculo de un MSI
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(pruebas.t151_vinc(14, 141, null, 'en_espera', 'marcado_por_persona', '2027-01-14', '2027-01-17 10:00-06') is not null,
  '2: Ana, que escribe en su libro, agrega el vínculo de un MSI ligado a su tarjeta');
select pruebas.falla($$insert into public.fin_vinculos_estado_cuenta (hogar_id, libro_id, deuda_id, fecha_corte, movimiento_id, msi_id, resultado, como, registrado_en)
  values ('b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'), 'f9b00000-0000-4000-8000-000000000014', '2027-01-14',
          'f9c00000-0000-4000-8000-000000000001', 'f9d00000-0000-4000-8000-000000000141', 'conciliado', 'exacto', now())$$,
  '2: un vínculo no puede ser de un movimiento y de un MSI a la vez', '23514');
select pruebas.falla($$insert into public.fin_vinculos_estado_cuenta (hogar_id, libro_id, deuda_id, fecha_corte, resultado, como, registrado_en)
  values ('b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'), 'f9b00000-0000-4000-8000-000000000014', '2027-01-14',
          'conciliado', 'exacto', now())$$, '2: ni de ninguno de los dos', '23514');
select pruebas.falla($$select pruebas.t151_vinc(14, 21, null, 'en_espera', 'manual')$$,
  '2: un MSI ligado a OTRA tarjeta no entra en el vínculo de esta', '23514');
select pruebas.falla($$select pruebas.t151_vinc(14, 190, null, 'en_espera', 'manual')$$, '2: ni un MSI sin tarjeta ligada', '23514');
select pruebas.falla($$select pruebas.t151_vinc(14, 999, null, 'en_espera', 'manual')$$,
  '2: un MSI que todavía no subió es 23503 (la cola reintenta; nunca queda un vínculo sin MSI)', '23503');
select pruebas.como_postgres();
-- Un MSI de OTRO libro (el de Alex) no se vincula a la tarjeta de Ana: llave foránea por libro.
select pruebas.t151_tarjeta(20, pruebas.libro_personal('alex@ejemplo.test'), array['2027-01-14'::date]);
select pruebas.t151_msi(201, 20, '2026-11-10');
select pruebas.falla($$insert into public.fin_vinculos_estado_cuenta (hogar_id, libro_id, deuda_id, fecha_corte, msi_id, resultado, como, registrado_por, registrado_en)
  values ('b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'), 'f9b00000-0000-4000-8000-000000000014', '2027-01-14',
          'f9d00000-0000-4000-8000-000000000201', 'conciliado', 'exacto', pruebas.id_persona('ana@ejemplo.test'), now())$$,
  '2: un MSI de otro libro no se puede vincular (23503)', '23503');

-- «difiere» (P-C13): solo conciliado y solo de un MSI.
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(pruebas.t151_vinc(14, 141, null, 'conciliado', 'difiere', '2027-01-14', '2027-01-18 10:00-06') is not null,
  '2 (P-C13): un MSI «conciliado, difiere» se guarda');
select pruebas.falla($$select pruebas.t151_vinc(14, 141, null, 'fuera', 'difiere')$$, '2 (P-C13): «otro saldo» nunca puede ser «fuera»', '23514');
select pruebas.falla($$select pruebas.t151_vinc(14, 141, null, 'en_espera', 'difiere')$$, '2 (P-C13): ni «en espera»', '23514');
select pruebas.falla($$select pruebas.t151_vinc(14, 141, null, 'resuelto', 'difiere')$$, '2 (P-C13): ni «resuelto»', '23514');
select pruebas.como_postgres();
select pruebas.t151_gasto(14, 1);
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$select pruebas.t151_vinc(14, null, 1, 'conciliado', 'difiere')$$, '2 (P-C13): y «difiere» solo vale para una compra a meses, no para un movimiento', '23514');
select pruebas.falla($$select pruebas.t151_vinc(14, 141, null, 'conciliado', 'inventado')$$, '2: un «cómo» fuera de la lista cerrada se rechaza', '23514');
-- Idempotencia por id (la cola).
select pruebas.ok(pruebas.t151_vinc(14, 141, null, 'conciliado', 'exacto', '2027-01-14', '2027-01-19 10:00-06', 'f9900000-0000-4000-8000-000000000001') is not null,
  '2: un vínculo de MSI con id fijo');
select pruebas.igual(pruebas.afecta($$insert into public.fin_vinculos_estado_cuenta (id, hogar_id, libro_id, deuda_id, fecha_corte, msi_id, resultado, como, registrado_por, registrado_en)
  select v.id, v.hogar_id, v.libro_id, v.deuda_id, v.fecha_corte, v.msi_id, v.resultado, v.como, v.registrado_por, v.registrado_en
    from public.fin_vinculos_estado_cuenta v where v.id = 'f9900000-0000-4000-8000-000000000001'$$), 0,
  '2: reenviar el mismo vínculo de MSI (mismo id y contenido) no inserta nada ni falla');
select pruebas.falla($$insert into public.fin_vinculos_estado_cuenta (id, hogar_id, libro_id, deuda_id, fecha_corte, msi_id, resultado, como, registrado_por, registrado_en)
  select v.id, v.hogar_id, v.libro_id, v.deuda_id, v.fecha_corte, v.msi_id, 'fuera', 'marcado_por_persona', v.registrado_por, v.registrado_en
    from public.fin_vinculos_estado_cuenta v where v.id = 'f9900000-0000-4000-8000-000000000001'$$,
  '2: el mismo id con otro contenido es 23505', '23505');
-- Solo agregar.
select pruebas.falla($$update public.fin_vinculos_estado_cuenta set resultado = 'resuelto' where id = 'f9900000-0000-4000-8000-000000000001'$$,
  '2: nadie edita un vínculo de MSI', '42501');
select pruebas.falla($$delete from public.fin_vinculos_estado_cuenta where id = 'f9900000-0000-4000-8000-000000000001'$$, '2: ni lo borra', '42501');
select pruebas.como_postgres();
select pruebas.falla($$update public.fin_vinculos_estado_cuenta set resultado = 'resuelto' where id = 'f9900000-0000-4000-8000-000000000001'$$,
  '2: ni el dueño de la tabla', '42501');
select pruebas.falla($$delete from public.fin_vinculos_estado_cuenta where msi_id is not null$$, '2: ni borrar los de MSI', '42501');

-- ================================================================= 3. Permisos por libro (D19) del vínculo de un MSI
select pruebas.como('alex@ejemplo.test');
select pruebas.falla($$select pruebas.t151_vinc(14, 141, null, 'en_espera', 'manual', '2027-01-14', '2027-01-20 10:00-06')$$,
  '3 (ataque): la pareja no escribe en el libro personal de Ana (D19)', '42501');
select pruebas.igual(pruebas.cuenta('select 1 from public.fin_vinculos_estado_cuenta where msi_id is not null and libro_id = pruebas.libro_personal(''ana@ejemplo.test'')'), 0,
  '3 (ataque): ni lee los vínculos de MSI de ese libro');
select pruebas.ok(pruebas.cuenta('select 1 from public.fin_vinculos_estado_cuenta where msi_id is not null and libro_id = ''f1000000-0000-4000-8000-000000000001''') = 1,
  '3: sí lee los del compartido donde es miembro (el de la tarjeta 13)');
select pruebas.ok(pruebas.t151_vinc(13, 132, null, 'en_espera', 'manual', '2027-01-14', '2027-01-20 10:00-06') is not null,
  '3: Alex escribe en el compartido (todos los que escriben)');
select pruebas.como('carla@ejemplo.test');
select pruebas.falla($$select pruebas.t151_vinc(13, 131, null, 'en_espera', 'manual', '2027-01-14', '2027-01-21 10:00-06')$$, '3 (ataque): la familiar no escribe', '42501');
select pruebas.igual(pruebas.cuenta('select 1 from public.fin_vinculos_estado_cuenta where msi_id is not null'), 0, '3 (ataque): ni lee');
select pruebas.como('diana@ejemplo.test');
select pruebas.falla($$select pruebas.t151_vinc(13, 131, null, 'en_espera', 'manual', '2027-01-14', '2027-01-21 10:00-06')$$, '3 (ataque): la cuidadora no escribe', '42501');
select pruebas.como('casa@ejemplo.test');
select pruebas.falla($$select pruebas.t151_vinc(13, 131, null, 'en_espera', 'manual', '2027-01-14', '2027-01-21 10:00-06')$$, '3 (ataque): Casa no escribe', '42501');
select pruebas.como('marta@ejemplo.test');
select pruebas.falla($$select pruebas.t151_vinc(13, 131, null, 'en_espera', 'manual', '2027-01-14', '2027-01-21 10:00-06')$$, '3 (ataque): la cuenta maestra no escribe', '42501');
select pruebas.como('elena@ejemplo.test');
select pruebas.falla($$select pruebas.t151_vinc(13, 131, null, 'en_espera', 'manual', '2027-01-14', '2027-01-21 10:00-06')$$, '3 (ataque): otro hogar no escribe', '42501');
select pruebas.igual(pruebas.cuenta('select 1 from public.fin_vinculos_estado_cuenta where msi_id is not null'), 0, '3 (ataque): ni lee');
select pruebas.como_anon();
select pruebas.falla($$select pruebas.t151_vinc(13, 131, null, 'en_espera', 'manual', '2027-01-14', '2027-01-21 10:00-06')$$, '3 (ataque): anon no escribe', '42501');
select pruebas.como_postgres();

-- ================================================================= 4. Los avisos del servidor con MSI (P-C11, P-C13, CE37, CE38)
select pruebas.igual(public.avisos_generar_conciliacion_ec('2027-01-20 12:00-06'), 1 + 1 + 1 + 1 + 1 + 1 + 2,
  '4: la corrida del 20/ene crea un aviso para las tarjetas 2, 4, 8, 9, 11 y 12 (Ana) y dos para la 13 (compartido: Ana y Alex)');
select pruebas.igual(pruebas.avisos_de(1), 0,
  '4 (P-C11): un MSI del periodo marcado «fuera» NO avisa: todavía puede salir en el estado siguiente (un corte más de espera)');
select pruebas.igual(pruebas.avisos_de(2), 1, '4: un MSI de un periodo anterior, activo y sin fila en el estado, SÍ avisa (a Ana)');
select pruebas.igual(pruebas.avisos_de(3), 0, '4 (P-C13): un MSI «conciliado, difiere» (otro saldo restante) NO avisa: solo se ve en «Revisar»');
select pruebas.igual(pruebas.avisos_de(4), 1, '4 (CE31): la compra del 14/dic (= corte anterior) sin fila SÍ avisa (frontera inclusiva)');
select pruebas.igual(pruebas.avisos_de(5), 0, '4 (CE31): la del 15/dic (primer día del periodo) NO avisa');
select pruebas.igual(pruebas.avisos_de(7), 0, '4: sin corte anterior capturado el periodo es desconocido: no avisa');
select pruebas.igual(pruebas.avisos_de(9), 1, '4 (CE37): un movimiento fuera y un MSI fuera son UN solo aviso por tarjeta y corte (no dos)');
select pruebas.igual(pruebas.a_quien_de(9), 'ana', '4: y es para Ana');
select pruebas.igual(pruebas.avisos_de(10), 0, '4 (CE38): 3 movimientos y 3 MSI son 6 comparables; con 4 fuera no parece confiable: no se avisa');
select pruebas.igual(pruebas.avisos_de(11), 1, '4 (CE38): con 3 movimientos y 2 MSI (5 comparables) el tope no aplica: avisa');
select pruebas.igual(pruebas.avisos_de(12), 1,
  '4: el tope cuenta solo los «fuera» de MSI que de verdad debían salir (3 de 6, no 5 de 6): avisa');
select pruebas.igual(pruebas.a_quien_de(13), 'alex,ana', '4: en un libro compartido, un MSI fuera avisa a todos los que escriben');
select pruebas.igual(pruebas.a_quien_de(2), 'ana', '4: en el libro personal, solo a su titular');
select pruebas.ok(
  (select bool_and(a.tipo = 'movimiento_fuera_de_estado' and a.severidad = 'importante' and a.objeto_tipo = 'deuda'
                   and a.clave ~ '^fuera_ec:[0-9a-f-]{36}:2027-01-14:1$')
     from public.avisos a where a.tipo in ('movimiento_fuera_de_estado', 'linea_sin_capturar')),
  '4: los avisos de MSI son los mismos de siempre (misma clave, tipo e importancia): sin cifras, comercios ni nombre de tarjeta');
select pruebas.igual(public.avisos_generar_conciliacion_ec('2027-01-20 12:00-06'), 0, '4: repetir la corrida no duplica nada');

-- 8: dar de baja (desactivar) el MSI cierra su alerta: lo que no salió se cancela
select pruebas.ok(pruebas.avisos_sin_salir(8) = 1, '4: (control) la tarjeta 8 tiene su aviso sin salir');
update public.fin_msi set activo = false where id = 'f9d00000-0000-4000-8000-000000000081';
select pruebas.igual(public.avisos_generar_conciliacion_ec('2027-01-21 12:00-06'), 0, '4: la corrida del 21/ene no crea nada');
select pruebas.igual(pruebas.avisos_sin_salir(8), 0, '4 (caso 33): dar de baja el MSI cierra su alerta (el aviso que no había salido se cancela)');
select pruebas.igual(pruebas.avisos_de(8), 1, '4: sin borrar nada (el aviso sigue existiendo, cancelado)');

-- Un «fuera» de MSI que el servidor no reconoce también se cancela si dejó de valer: corregir la fecha de compra no es posible (se
-- reemplaza el estado), pero un vínculo posterior «conciliado» (ya apareció) del mismo MSI cierra la alerta.
select pruebas.ok(pruebas.avisos_sin_salir(2) = 1, '4: (control) la tarjeta 2 tiene su aviso sin salir');
select pruebas.t151_vinc(2, 21, null, 'conciliado', 'ya_aparecio', '2027-01-14', '2027-01-22 10:00-06');
select pruebas.igual(public.avisos_generar_conciliacion_ec('2027-01-22 12:00-06'), 0, '4: la corrida del 22/ene no crea nada');
select pruebas.igual(pruebas.avisos_sin_salir(2), 0, '4: el vínculo más reciente del MSI («ya apareció») cierra la alerta');

-- ================================================================= 5. Desde la fecha límite no se avisa; nada se borra
select pruebas.igual(public.avisos_generar_conciliacion_ec('2027-02-03 12:00-06'), 0, '5: desde la fecha límite (03/feb) no se crea nada del corte 14/ene');
select pruebas.igual((select count(*)::int from public.avisos a where a.tipo in ('movimiento_fuera_de_estado', 'linea_sin_capturar')
                        and a.estado in ('pendiente', 'agrupada', 'pospuesta')), 0, '5: y lo que no había salido se cancela');
select pruebas.ok((select count(*) from public.avisos a where a.tipo in ('movimiento_fuera_de_estado', 'linea_sin_capturar')) >= 8,
  '5: ningún aviso se borró');

-- ================================================================= 6. Un corte más de espera (P-C11). Contra el corte 14/ene no hubo aviso (arriba); contra el 14/feb, sí.
select pruebas.igual(public.avisos_generar_conciliacion_ec('2027-02-20 12:00-06'), 1,
  '4 (P-C11): con el estado siguiente (14/feb) que tampoco trae el MSI, ahora sí avisa (una sola vez, a Ana)');
select pruebas.igual((select count(*)::int from public.avisos a where a.clave = pruebas.clave('fuera_ec', 6, 1, '2027-02-14')), 1,
  '4: con la clave del corte 14/feb');
select pruebas.igual((select count(*)::int from public.avisos a where a.clave = pruebas.clave('fuera_ec', 6, 1, '2027-01-14')), 0,
  '4: y ninguno con la del corte 14/ene');


rollback;
