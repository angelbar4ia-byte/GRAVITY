-- Avisos de la conciliación con el estado de cuenta: «movimiento_fuera_de_estado» y «linea_sin_capturar»
-- (migración 20261162000000_finanzas_conciliacion_avisos.sql; D3, D20, D36; docs/specs/fase-8-finanzas-conciliacion-estado-cuenta.md, 6 y 7, CE17 a CE19).
-- Todas las fechas, cifras y tarjetas son INVENTADAS. Corte 14/ene/2027, fecha límite de pago 03/feb/2027 (México, UTC-6).
begin;

-- ------------------------------------------------------------------- ayudantes (se deshacen con el rollback)
-- Un movimiento (como postgres: Ana figura como quien lo registra; el libro de Papá lleva todo en su nombre y con motivo).
create function pruebas.mov(
  p_tipo text, p_origen uuid, p_destino uuid, p_monto bigint, p_id uuid default gen_random_uuid(), p_anula uuid default null)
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
               then 'Gasto de Papá (ejemplo)' end,
          p_anula)
  returning id
$$;

-- Una tarjeta conciliada: cuenta, deuda de clase tarjeta, estado de cuenta (límite de pago = corte + 20 días), p_movs gastos con la
-- tarjeta (los primeros p_fuera con vínculo «fuera»; el resto «conciliado») y, si p_conciliado no es nulo, el resumen del corte.
-- Ids: cuenta f9a0…n, deuda f9b0…n, estado f910…n, movimientos f9c0…(n*100+i). Como postgres. Devuelve la deuda.
create function pruebas.t148_tarjeta(
  p_n int, p_libro uuid, p_conciliado timestamptz, p_via text, p_comparables int, p_sin int, p_movs int, p_fuera int,
  p_corte date default '2027-01-14')
returns uuid
language plpgsql
as $$
declare
  v_cuenta uuid := ('f9a00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid;
  v_deuda  uuid := ('f9b00000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid;
  v_mov    uuid;
  i        int;
begin
  insert into public.fin_cuentas (id, hogar_id, libro_id, nombre, tipo, limite_centavos)
  values (v_cuenta, 'b0000000-0000-4000-8000-000000000001', p_libro, 'Tarjeta de prueba ' || p_n, 'tarjeta', 2000000);
  insert into public.fin_deudas (id, hogar_id, libro_id, nombre, tipo, clase, cuenta_pasivo_id, abono_centavos, frecuencia, tasa_anual_pb)
  values (v_deuda, 'b0000000-0000-4000-8000-000000000001', p_libro, 'Deuda de la tarjeta ' || p_n, 'con_costo', 'tarjeta', v_cuenta,
          1000, 'mensual', 4500);
  insert into public.fin_estados_cuenta (id, hogar_id, libro_id, deuda_id, fecha_corte, fecha_limite_pago, saldo_al_corte_centavos,
      pago_minimo_centavos, pago_sin_intereses_centavos, registrado_en, registrado_por)
  values (('f9100000-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid, 'b0000000-0000-4000-8000-000000000001', p_libro, v_deuda,
          p_corte, p_corte + 20, 123400, 5000, 123400, p_corte + 1, pruebas.id_persona('ana@ejemplo.test'));
  for i in 1..p_movs loop
    v_mov := pruebas.mov('gasto', v_cuenta, 'c2000000-0000-4000-8000-000000000001', 1000 + i,
                         ('f9c00000-0000-4000-8000-' || lpad((p_n * 100 + i)::text, 12, '0'))::uuid);
    insert into public.fin_vinculos_estado_cuenta (hogar_id, libro_id, deuda_id, fecha_corte, movimiento_id, resultado, como,
                                                   registrado_por, registrado_en)
    values ('b0000000-0000-4000-8000-000000000001', p_libro, v_deuda, p_corte, v_mov,
            case when i <= p_fuera then 'fuera' else 'conciliado' end,
            case when i <= p_fuera then 'marcado_por_persona' else 'exacto' end,
            pruebas.id_persona('ana@ejemplo.test'), coalesce(p_conciliado, '2027-01-16 10:00-06'));
  end loop;
  if p_conciliado is not null then
    insert into public.fin_cortes_conciliados (hogar_id, libro_id, deuda_id, fecha_corte, via, comparables, lineas_sin_capturar,
                                               registrado_por, registrado_en)
    values ('b0000000-0000-4000-8000-000000000001', p_libro, v_deuda, p_corte, p_via, p_comparables, p_sin,
            pruebas.id_persona('ana@ejemplo.test'), p_conciliado);
  end if;
  return v_deuda;
end
$$;

-- La clave de un aviso de la conciliación.
create function pruebas.clave(p_prefijo text, p_n int, p_orden int, p_corte date default '2027-01-14') returns text
language sql immutable
as $$ select p_prefijo || ':f9b00000-0000-4000-8000-' || lpad(p_n::text, 12, '0') || ':' || p_corte::text || ':' || p_orden $$;

-- A quién le llegó un aviso (correos separados por coma, en orden).
create function pruebas.a_quien(p_clave text) returns text
language sql stable
as $$
  select coalesce(string_agg(split_part(u.email, '@', 1), ',' order by u.email), '')
    from public.avisos a
    join public.personas p on p.id = a.persona_id
    join auth.users u on u.id = p.usuario_id
   where a.clave = p_clave
$$;
create function pruebas.estado_de(p_clave text, p_correo text) returns text
language sql stable
as $$ select a.estado from public.avisos a where a.clave = p_clave and a.persona_id = pruebas.id_persona(p_correo) $$;

grant execute on function pruebas.mov(text, uuid, uuid, bigint, uuid, uuid) to anon, authenticated, service_role;

select pruebas.como_postgres();
select pruebas.ok((select count(*) from public.avisos where tipo in ('movimiento_fuera_de_estado', 'linea_sin_capturar')) = 0,
  '0: el escenario parte sin avisos de la conciliación');

-- Escenarios (una tarjeta cada uno; el corte es el 14/ene/2027 y la fecha límite el 03/feb/2027).
--  A  libro de Ana, a mano, 1 movimiento fuera                          B  libro de Ana, PDF, 2 líneas sin capturar
--  C  libro de la casa (compartido), 1 fuera                            D  libro de Papá (representado), 1 fuera
--  E  libro de Ana, PDF, 1 fuera y 1 línea sin capturar                 F  libro de Ana, conciliado el 02/feb (un día antes de la fecha límite)
--  G  «no parece confiable»: 6 comparables y 4 fuera                    H  6 comparables y 3 fuera (justo la mitad: sí se avisa)
--  I  fuera y luego resuelto                                           J  fuera y anulado antes
--  K  sin resumen del corte (nunca se concilió)                         L  deuda inactiva
--  O  fuera (se resolverá después del primer aviso)                     P  fuera (se anulará después del primer aviso)
select pruebas.t148_tarjeta(1, pruebas.libro_personal('ana@ejemplo.test'), '2027-01-16 10:00-06', 'manual', 5, 0, 3, 1);
select pruebas.t148_tarjeta(2, pruebas.libro_personal('ana@ejemplo.test'), '2027-01-16 10:00-06', 'pdf', 5, 2, 3, 0);
select pruebas.t148_tarjeta(3, 'f1000000-0000-4000-8000-000000000001', '2027-01-16 10:00-06', 'manual', 5, 0, 3, 1);
select pruebas.t148_tarjeta(4, 'f1000000-0000-4000-8000-000000000002', '2027-01-16 10:00-06', 'manual', 5, 0, 3, 1);
select pruebas.t148_tarjeta(5, pruebas.libro_personal('ana@ejemplo.test'), '2027-01-16 10:00-06', 'pdf', 5, 1, 3, 1);
select pruebas.t148_tarjeta(6, pruebas.libro_personal('ana@ejemplo.test'), '2027-02-02 10:00-06', 'manual', 5, 0, 3, 1);
select pruebas.t148_tarjeta(7, pruebas.libro_personal('ana@ejemplo.test'), '2027-01-16 10:00-06', 'manual', 6, 0, 6, 4);
select pruebas.t148_tarjeta(8, pruebas.libro_personal('ana@ejemplo.test'), '2027-01-16 10:00-06', 'manual', 6, 0, 6, 3);
select pruebas.t148_tarjeta(9, pruebas.libro_personal('ana@ejemplo.test'), '2027-01-16 10:00-06', 'manual', 5, 0, 3, 1);
insert into public.fin_vinculos_estado_cuenta (hogar_id, libro_id, deuda_id, fecha_corte, movimiento_id, resultado, como, registrado_por, registrado_en)
  values ('b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'), 'f9b00000-0000-4000-8000-000000000009', '2027-01-14',
          'f9c00000-0000-4000-8000-000000000901', 'resuelto', 'revisado_ok', pruebas.id_persona('ana@ejemplo.test'), '2027-01-17 10:00-06');
select pruebas.t148_tarjeta(10, pruebas.libro_personal('ana@ejemplo.test'), '2027-01-16 10:00-06', 'manual', 5, 0, 3, 1);
select pruebas.mov('anulacion', 'c2000000-0000-4000-8000-000000000001', 'f9a00000-0000-4000-8000-000000000010', 1001,
                   p_anula => 'f9c00000-0000-4000-8000-000000001001');
select pruebas.t148_tarjeta(11, pruebas.libro_personal('ana@ejemplo.test'), null, 'manual', 0, 0, 3, 1);
select pruebas.t148_tarjeta(12, pruebas.libro_personal('ana@ejemplo.test'), '2027-01-16 10:00-06', 'manual', 5, 0, 3, 1);
update public.fin_deudas set activa = false where id = 'f9b00000-0000-4000-8000-000000000012';
select pruebas.t148_tarjeta(13, pruebas.libro_personal('ana@ejemplo.test'), '2027-01-16 10:00-06', 'manual', 5, 0, 3, 1);   -- O
select pruebas.t148_tarjeta(14, pruebas.libro_personal('ana@ejemplo.test'), '2027-01-16 10:00-06', 'manual', 5, 0, 3, 1);   -- P
-- Papá CONECTADO en el servidor (20261164): este archivo prueba el generador con el libro de Papá activo (escenario D); que con la bandera
-- apagada no genere nada lo prueba 150_hogar_conexion_papa.sql. (Es solo preparación del escenario: ninguna afirmación cambia.)
insert into public.hogar_conexion_papa (hogar_id, conectado) values ('b0000000-0000-4000-8000-000000000001', true);

-- ================================================================= 1. Los tipos nuevos
select pruebas.igual(public.avisos_severidad('movimiento_fuera_de_estado'), 'importante', '1: «movimiento fuera de estado» es importante');
select pruebas.igual(public.avisos_severidad('linea_sin_capturar'), 'importante', '1: «línea sin capturar» es importante (no crítica: no suena en silencio)');
select pruebas.ok(not public.avisos_tipo_emitible('movimiento_fuera_de_estado') and not public.avisos_tipo_emitible('linea_sin_capturar'),
  '1: la app no los emite: solo los genera el servidor');
select pruebas.ok(public.avisos_tipo_emitible('fondo_bajo') is not null, '1: (control: la lista de emitibles sigue siendo función)');
select pruebas.ok(
  not has_function_privilege('authenticated', 'public.avisos_generar_conciliacion_ec(timestamptz)', 'EXECUTE')
  and not has_function_privilege('anon', 'public.avisos_generar_conciliacion_ec(timestamptz)', 'EXECUTE')
  and not has_function_privilege('service_role', 'public.avisos_generar_conciliacion_ec(timestamptz)', 'EXECUTE')
  and not has_function_privilege('authenticated', 'public.fin_personas_que_escriben(uuid, timestamptz)', 'EXECUTE')
  and not has_function_privilege('anon', 'public.fin_personas_que_escriben(uuid, timestamptz)', 'EXECUTE'),
  '1: ni el generador ni la lista de quien escribe se llaman desde la API (solo el programador del servidor)');
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$select public.fin_emitir_aviso(pruebas.libro_personal('ana@ejemplo.test'), 'movimiento_fuera_de_estado', 'deuda',
    'f9b00000-0000-4000-8000-000000000001', 'x1')$$, '1: Ana no puede emitir el aviso a mano (22023)', '22023');
select pruebas.falla($$select public.fin_emitir_aviso(pruebas.libro_personal('ana@ejemplo.test'), 'linea_sin_capturar', 'deuda',
    'f9b00000-0000-4000-8000-000000000001', 'x2')$$, '1: ni el otro tipo', '22023');
select pruebas.falla($$select public.avisos_generar_conciliacion_ec()$$, '1: ni llamar al generador', '42501');
select pruebas.como_postgres();
-- Texto fijo: sin cifras, sin comercios, sin nombre de tarjeta y de longitud discreta.
select pruebas.ok(
  public.fin_conciliacion_aviso_titulo('movimiento_fuera_de_estado') = 'Revisa tu tarjeta'
  and public.fin_conciliacion_aviso_titulo('linea_sin_capturar') = 'Revisa los cobros de tu tarjeta'
  and public.fin_conciliacion_aviso_titulo('fondo_bajo') is null,
  '1: los títulos son «Revisa tu tarjeta» y «Revisa los cobros de tu tarjeta» (y nulo para cualquier otro tipo)');
select pruebas.ok(
  (select bool_and(char_length(t) <= 40 and t !~ '[0-9$]')
     from (select public.fin_conciliacion_aviso_titulo(x) t from unnest(array['movimiento_fuera_de_estado', 'linea_sin_capturar']) x) q),
  '1: los títulos del push caben en 40 caracteres y no llevan dígitos ni «$»');
select pruebas.ok(
  public.fin_conciliacion_aviso_frase('movimiento_fuera_de_estado') = 'Revisa tu tarjeta: hay movimientos que registraste y no salen en el estado de cuenta.'
  and public.fin_conciliacion_aviso_frase('linea_sin_capturar') = 'Revisa tu tarjeta: el banco cobró algo que no tienes capturado.'
  and public.fin_conciliacion_aviso_frase('fondo_bajo') is null,
  '1: las frases fijas son las de la spec');
select pruebas.ok(
  (select bool_and(f !~ '[0-9$]' and f !~* '(banco de|ejemplo|prueba|oxxo|amazon)')
     from (select public.fin_conciliacion_aviso_frase(x) f from unnest(array['movimiento_fuera_de_estado', 'linea_sin_capturar']) x) q),
  '1: las frases no llevan cifras, comercios ni nombre de tarjeta');
select pruebas.ok(
  not exists (select 1 from pg_attribute a where a.attrelid = 'public.avisos'::regclass and a.attnum > 0 and not a.attisdropped
                and (a.attname ~ '(monto|importe|centavos|comercio|nombre|texto|titulo|frase)')),
  '1: la tabla de avisos no tiene columnas de monto, nombre ni texto: el texto sale del catálogo de la app');

-- ================================================================= 2. Quién escribe (equivalencia con fin_puede)
create table pruebas.t148_eq (libro uuid, persona text, escribe boolean);
do $$
declare
  l record;
  e text;
  v boolean;
begin
  for l in select id from public.fin_libros loop
    foreach e in array array['ana@ejemplo.test', 'alex@ejemplo.test', 'carla@ejemplo.test', 'diana@ejemplo.test', 'casa@ejemplo.test',
                             'marta@ejemplo.test', 'elena@ejemplo.test'] loop
      perform pruebas.como(e);
      v := public.fin_puede(l.id, 'escribir');
      perform pruebas.como_postgres();
      insert into pruebas.t148_eq values (l.id, e, v);
    end loop;
  end loop;
end
$$;
select pruebas.ok((select count(*) from pruebas.t148_eq where escribe) > 0, '2: (control) hay quien escribe en algún libro');
select pruebas.ok(
  not exists (
    select 1 from pruebas.t148_eq q
     where q.escribe is distinct from exists (select 1 from public.fin_personas_que_escriben(q.libro) p
                                               where p = pruebas.id_persona(q.persona))),
  '2: fin_personas_que_escriben coincide con fin_puede(libro, escribir) para cada persona y cada libro');
select pruebas.igual((select string_agg(split_part(q.persona, '@', 1), ',' order by q.persona) from pruebas.t148_eq q
                       where q.libro = 'f1000000-0000-4000-8000-000000000001' and q.escribe), 'alex,ana',
  '2: en el libro de la casa escriben Ana y Alex');
select pruebas.igual((select string_agg(split_part(q.persona, '@', 1), ',' order by q.persona) from pruebas.t148_eq q
                       where q.libro = 'f1000000-0000-4000-8000-000000000002' and q.escribe), 'ana',
  '2: en el de Papá solo la albacea (la suplente no, mientras haya albacea)');
select pruebas.igual((select string_agg(split_part(q.persona, '@', 1), ',' order by q.persona) from pruebas.t148_eq q
                       where q.libro = pruebas.libro_personal('ana@ejemplo.test') and q.escribe), 'ana',
  '2: en el personal de Ana, solo Ana (la pareja no)');
select pruebas.ok(
  not exists (select 1 from pruebas.t148_eq q where q.escribe and split_part(q.persona, '@', 1) in ('carla', 'diana', 'casa', 'marta')),
  '2: familiar, cuidadora, Casa y la cuenta maestra no escriben en ningún libro');
drop table pruebas.t148_eq;

-- ================================================================= 3. Antes del corte y primera corrida
select pruebas.igual(public.avisos_generar_conciliacion_ec('2027-01-10 12:00-06'), 0,
  '3 (CE17): antes del corte no se avisa nada (aunque ya haya resúmenes registrados)');
select pruebas.igual(public.avisos_generar_conciliacion_ec('2027-01-14 12:00-06'), 0,
  '3: el mismo día del corte tampoco (el aviso es después del corte)');
-- Corrida 1: 20/ene/2027, entre el corte y la fecha límite.
select pruebas.igual(public.avisos_generar_conciliacion_ec('2027-01-20 12:00-06'), 11,
  '3: la corrida del 20/ene crea 11 avisos (10 para Ana, 1 para Alex)');
select pruebas.igual(public.avisos_generar_conciliacion_ec('2027-01-20 12:00-06'), 0, '3: correr la generación otra vez no duplica nada (idempotente por clave)');
select pruebas.igual((select count(*)::int from public.avisos where tipo in ('movimiento_fuera_de_estado', 'linea_sin_capturar')), 11,
  '3: hay 11 avisos de la conciliación');
-- Quién recibe cada uno.
select pruebas.igual(pruebas.a_quien(pruebas.clave('fuera_ec', 1, 1)), 'ana', '3 (A): el movimiento fuera, a Ana (libro personal)');
select pruebas.igual(pruebas.a_quien(pruebas.clave('falta_ec', 1, 1)), '', '3 (A): sin líneas sin capturar no hay aviso de línea');
select pruebas.igual(pruebas.a_quien(pruebas.clave('falta_ec', 2, 1)), 'ana', '3 (B): la línea sin capturar, a Ana');
select pruebas.igual(pruebas.a_quien(pruebas.clave('fuera_ec', 2, 1)), '', '3 (B): sin movimientos fuera no hay aviso de fuera');
select pruebas.igual(pruebas.a_quien(pruebas.clave('fuera_ec', 3, 1)), 'alex,ana', '3 (C, D36): en el libro compartido le llega a TODOS los que escriben, no solo a quien registró');
select pruebas.igual(pruebas.a_quien(pruebas.clave('fuera_ec', 4, 1)), 'ana', '3 (D): en el libro de Papá, a la albacea (no a la suplente)');
select pruebas.igual(pruebas.a_quien(pruebas.clave('fuera_ec', 5, 1)) || '|' || pruebas.a_quien(pruebas.clave('falta_ec', 5, 1)), 'ana|ana',
  '3 (E): con las dos cosas abiertas salen los dos avisos (uno por tipo)');
select pruebas.igual(pruebas.a_quien(pruebas.clave('fuera_ec', 6, 1)), 'ana', '3 (F): conciliado un día antes de la fecha límite: sí sale el aviso');
select pruebas.igual(pruebas.a_quien(pruebas.clave('fuera_ec', 7, 1)), '', '3 (G, CE19): 6 comparables y 4 fuera (más de la mitad) no parece confiable: no se avisa');
select pruebas.igual(pruebas.a_quien(pruebas.clave('fuera_ec', 8, 1)), 'ana', '3 (H): 6 comparables y 3 fuera (justo la mitad) sí se avisa');
select pruebas.igual(pruebas.a_quien(pruebas.clave('fuera_ec', 9, 1)), '', '3 (I): lo que ya se resolvió no avisa');
select pruebas.igual(pruebas.a_quien(pruebas.clave('fuera_ec', 10, 1)), '', '3 (J): lo que ya se anuló no avisa');
select pruebas.igual(pruebas.a_quien(pruebas.clave('fuera_ec', 11, 1)), '', '3 (K): un corte sin resumen (nunca conciliado) no avisa');
select pruebas.igual(pruebas.a_quien(pruebas.clave('fuera_ec', 12, 1)), '', '3 (L): una deuda inactiva no avisa');
select pruebas.igual(pruebas.a_quien(pruebas.clave('fuera_ec', 13, 1)) || '|' || pruebas.a_quien(pruebas.clave('fuera_ec', 14, 1)), 'ana|ana',
  '3 (O y P): salen mientras sigan abiertos');
-- Nunca a quien no escribe.
select pruebas.igual(
  (select count(*)::int from public.avisos a join public.personas p on p.id = a.persona_id join auth.users u on u.id = p.usuario_id
    where a.tipo in ('movimiento_fuera_de_estado', 'linea_sin_capturar')
      and split_part(u.email, '@', 1) in ('carla', 'diana', 'casa', 'marta', 'elena', 'nuevo')), 0,
  '3: ningún aviso llega a la familiar, la cuidadora, Casa, la cuenta maestra ni a otro hogar');
select pruebas.igual(
  (select count(*)::int from public.avisos a where a.persona_id = pruebas.id_persona('alex@ejemplo.test')
      and a.tipo in ('movimiento_fuera_de_estado', 'linea_sin_capturar') and a.libro_id <> 'f1000000-0000-4000-8000-000000000001'), 0,
  '3: la pareja no recibe avisos de los libros donde no escribe (el personal de Ana ni el de Papá)');
-- Forma del aviso: sin cifras ni nombres en la clave y con objeto = la deuda.
select pruebas.ok(
  (select bool_and(a.clave ~ '^(fuera_ec|falta_ec):[0-9a-f-]{36}:2027-01-14:[12]$' and a.modulo = 'finanzas' and a.objeto_tipo = 'deuda'
                   and a.severidad = 'importante' and a.libro_id is not null)
     from public.avisos a where a.tipo in ('movimiento_fuera_de_estado', 'linea_sin_capturar')),
  '3: las claves son fuera_ec/falta_ec:deuda:corte:n, el objeto es la deuda, importante y con libro');
select pruebas.ok(
  (select bool_and((a.tipo = 'movimiento_fuera_de_estado') = (a.clave like 'fuera_ec:%')) from public.avisos a
    where a.tipo in ('movimiento_fuera_de_estado', 'linea_sin_capturar')),
  '3: fuera_ec es del tipo movimiento_fuera_de_estado y falta_ec de linea_sin_capturar');
-- El aviso :1 sale desde que se concilia (a la hora de la corrida) y respeta el tope diario de no críticas (3).
select pruebas.igual((select min(a.enviar_en) from public.avisos a where a.clave = pruebas.clave('fuera_ec', 1, 1)), '2027-01-20 12:00-06'::timestamptz,
  '3: el aviso :1 sale a la hora de la corrida (sin esperar)');
select pruebas.igual(
  (select count(*)::int from public.avisos a where a.persona_id = pruebas.id_persona('ana@ejemplo.test') and a.estado = 'pendiente'
      and a.tipo in ('movimiento_fuera_de_estado', 'linea_sin_capturar')), 3,
  '3: el tope diario de 3 avisos no críticos se respeta (Ana tiene 10 ese día: 3 salen y el resto va a la bandeja)');
select pruebas.igual(
  (select count(*)::int from public.avisos a where a.persona_id = pruebas.id_persona('ana@ejemplo.test') and a.estado = 'agrupada'
      and a.tipo in ('movimiento_fuera_de_estado', 'linea_sin_capturar')), 7, '3: los otros 7 quedan agrupados (siguen a la vista)');
select pruebas.igual(pruebas.estado_de(pruebas.clave('fuera_ec', 3, 1), 'alex@ejemplo.test'), 'pendiente',
  '3: el aviso de Alex sale (su tope es aparte)');

-- ================================================================= 4. Resolver o anular cancela el aviso que no salió
insert into public.fin_vinculos_estado_cuenta (hogar_id, libro_id, deuda_id, fecha_corte, movimiento_id, resultado, como, registrado_por, registrado_en)
  values ('b0000000-0000-4000-8000-000000000001', pruebas.libro_personal('ana@ejemplo.test'), 'f9b00000-0000-4000-8000-000000000013', '2027-01-14',
          'f9c00000-0000-4000-8000-000000001301', 'resuelto', 'revisado_ok', pruebas.id_persona('ana@ejemplo.test'), '2027-01-21 10:00-06');
select pruebas.mov('anulacion', 'c2000000-0000-4000-8000-000000000001', 'f9a00000-0000-4000-8000-000000000014', 1001,
                   p_anula => 'f9c00000-0000-4000-8000-000000001401');
select pruebas.igual(public.avisos_generar_conciliacion_ec('2027-01-21 12:00-06'), 0, '4: la corrida del 21/ene no crea nada nuevo');
select pruebas.igual(pruebas.estado_de(pruebas.clave('fuera_ec', 13, 1), 'ana@ejemplo.test'), 'cancelada',
  '4 (CE18): resolver el movimiento cancela el aviso que no había salido');
select pruebas.igual(pruebas.estado_de(pruebas.clave('fuera_ec', 14, 1), 'ana@ejemplo.test'), 'cancelada',
  '4: anular el movimiento también');
select pruebas.ok(pruebas.estado_de(pruebas.clave('fuera_ec', 1, 1), 'ana@ejemplo.test') in ('pendiente', 'agrupada')
  and pruebas.estado_de(pruebas.clave('fuera_ec', 3, 1), 'alex@ejemplo.test') = 'pendiente',
  '4: los demás siguen vigentes');

-- ================================================================= 5. Recordatorio a límite − 3 días (31/ene), con horas silenciosas
-- Corrida del 2/feb a las 23:30 (hora de México): ya pasó el 31/ene y falta un día para la fecha límite.
select pruebas.igual(public.avisos_generar_conciliacion_ec('2027-02-02 23:30-06'), 8,
  '5 (CE18): el recordatorio sale para lo que se concilió antes del 31/ene y sigue abierto (A, B, C×2, D, E×2, H)');
select pruebas.igual(pruebas.a_quien(pruebas.clave('fuera_ec', 1, 2)), 'ana', '5: el recordatorio de A, a Ana');
select pruebas.igual(pruebas.a_quien(pruebas.clave('fuera_ec', 3, 2)), 'alex,ana', '5: el de la casa, a los dos');
select pruebas.igual(pruebas.a_quien(pruebas.clave('fuera_ec', 4, 2)), 'ana', '5: el de Papá, a la albacea');
select pruebas.igual(pruebas.a_quien(pruebas.clave('falta_ec', 2, 2)) || '|' || pruebas.a_quien(pruebas.clave('fuera_ec', 5, 2)) || '|' || pruebas.a_quien(pruebas.clave('falta_ec', 5, 2)),
  'ana|ana|ana', '5: y los dos tipos de E y la línea de B');
select pruebas.igual(pruebas.a_quien(pruebas.clave('fuera_ec', 6, 2)), '',
  '5 (F): lo que se concilió el 2/feb (después del 31/ene) no lleva recordatorio: ya hubo el aviso del día');
select pruebas.igual(pruebas.a_quien(pruebas.clave('fuera_ec', 13, 2)) || pruebas.a_quien(pruebas.clave('fuera_ec', 14, 2)), '',
  '5: lo resuelto o anulado no tiene recordatorio');
select pruebas.igual(pruebas.a_quien(pruebas.clave('fuera_ec', 7, 2)), '', '5: lo que no parece confiable, tampoco');
select pruebas.igual((select min(a.enviar_en) from public.avisos a where a.clave = pruebas.clave('fuera_ec', 1, 2) and a.persona_id = pruebas.id_persona('ana@ejemplo.test')),
  '2027-02-03 07:00-06'::timestamptz, '5: a las 23:30 cae en horas silenciosas: sale a las 7:00 del día siguiente');
select pruebas.igual(public.avisos_generar_conciliacion_ec('2027-02-02 23:30-06'), 0, '5: repetir la corrida no duplica los recordatorios');
select pruebas.igual(public.avisos_generar_conciliacion_ec('2027-02-02 23:45-06'), 0, '5: ni otra hora del mismo día');

-- ================================================================= 6. Desde la fecha límite no se avisa y se cancela lo que no salió
update public.avisos set estado = 'enviada', enviada_en = '2027-01-20 12:00-06'
 where clave = pruebas.clave('fuera_ec', 1, 1) and persona_id = pruebas.id_persona('ana@ejemplo.test');
select pruebas.igual(public.avisos_generar_conciliacion_ec('2027-02-03 12:00-06'), 0, '6 (CE17): el día de la fecha límite no se crea nada');
select pruebas.igual(public.avisos_generar_conciliacion_ec('2027-02-10 12:00-06'), 0, '6: ni después');
select pruebas.igual((select count(*)::int from public.avisos a where a.tipo in ('movimiento_fuera_de_estado', 'linea_sin_capturar')
                        and a.estado in ('pendiente', 'agrupada', 'pospuesta')), 0,
  '6: desde la fecha límite se cancela todo lo que no había salido');
select pruebas.igual(pruebas.estado_de(pruebas.clave('fuera_ec', 1, 1), 'ana@ejemplo.test'), 'enviada', '6: lo que ya se envió se conserva tal cual');
select pruebas.igual((select count(*)::int from public.avisos a where a.tipo in ('movimiento_fuera_de_estado', 'linea_sin_capturar')), 19,
  '6: nunca se borran avisos (11 de la corrida 1 y 8 recordatorios)');

-- ================================================================= 7. Silenciar el tipo: no suena, sigue en la bandeja
select pruebas.como('ana@ejemplo.test');
select public.avisos_actualizar_preferencias(p_tipos_silenciados => array['movimiento_fuera_de_estado', 'linea_sin_capturar']);
select pruebas.ok((select 'movimiento_fuera_de_estado' = any (p.tipos_silenciados) and 'linea_sin_capturar' = any (p.tipos_silenciados)
                     from public.avisos_preferencias p where p.persona_id = pruebas.id_persona('ana@ejemplo.test')),
  '7: los dos tipos se pueden silenciar');
select pruebas.falla($$select public.avisos_actualizar_preferencias(p_tipos_silenciados => array['movimiento_fuera_de_estado', 'otro_aviso'])$$,
  '7: un tipo desconocido sigue rechazado', '22023');
select pruebas.como_postgres();
-- Otro corte (14/mar/2027, fecha límite 03/abr) en el libro de la casa, conciliado el 16/mar con un movimiento fuera.
select pruebas.t148_tarjeta(15, 'f1000000-0000-4000-8000-000000000001', '2027-03-16 10:00-06', 'manual', 5, 0, 3, 1, '2027-03-14');
select pruebas.igual(public.avisos_generar_conciliacion_ec('2027-03-20 12:00-06'), 2, '7: la corrida del 20/mar crea el aviso para Ana y para Alex');
select pruebas.igual(pruebas.estado_de(pruebas.clave('fuera_ec', 15, 1, '2027-03-14'), 'ana@ejemplo.test'), 'agrupada',
  '7: a Ana, que lo silenció, le queda en la bandeja sin sonar');
select pruebas.igual(pruebas.estado_de(pruebas.clave('fuera_ec', 15, 1, '2027-03-14'), 'alex@ejemplo.test'), 'pendiente',
  '7: a Alex le suena (su preferencia es aparte)');

-- ================================================================= 8. Cada quien lee solo sus avisos
select pruebas.como('carla@ejemplo.test');
select pruebas.igual((select count(*)::int from public.avisos where tipo in ('movimiento_fuera_de_estado', 'linea_sin_capturar')), 0,
  '8: la familiar no ve ningún aviso de la conciliación');
select pruebas.como('alex@ejemplo.test');
select pruebas.ok((select bool_and(a.persona_id = pruebas.id_persona('alex@ejemplo.test')) and count(*) > 0 from public.avisos a
                    where a.tipo in ('movimiento_fuera_de_estado', 'linea_sin_capturar')),
  '8: Alex ve solo los suyos (los de la casa), no los del libro de Ana');
select pruebas.como_anon();
select pruebas.falla($$select count(*) from public.avisos$$, '8: anon no lee avisos', '42501');

rollback;
