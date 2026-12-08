-- Modo pareja o equipo (Fase 8, bicicleta; migración 20261157): la SALIDA PLANEADA compartida con la pareja.
-- hab_bici_salida_compartida (persona_id, fecha) -> inicio, duracion_prevista_min (30 a 720), pareja_persona_id.
-- Solo día, hora y duración prevista; nunca ruta, lugar, distancia, desnivel, bicicleta ni contacto. La escribe solo su
-- dueña y solo con el consentimiento vigente de las dos; la leen ella y su pareja y nadie más.
-- Cuentas: ana (dueño), alex (coadministrador: la pareja), carla (familiar), marta (cuenta maestra), diana (cuidadora),
-- casa (Hogar), elena (otro hogar).
begin;

create function pruebas.mensaje(p_sql text) returns text
language plpgsql
as $$
declare
  v text;
begin
  begin
    execute p_sql;
  exception when others then
    get stacked diagnostics v = message_text;
  end;
  return coalesce(v, '(sin error)');
end
$$;
-- Filas que ve quien consulta.
create function pruebas.compartidas() returns integer
language sql stable
as $$ select count(*)::int from public.hab_bici_salida_compartida $$;
-- Sube la salida planeada como la cola de la app: upsert por (persona_id, fecha), sin mandar persona, hogar ni pareja.
create function pruebas.sube(p_fecha date, p_inicio time, p_min integer, p_mod timestamptz default now()) returns integer
language plpgsql
as $$
declare
  v_n integer;
begin
  insert into public.hab_bici_salida_compartida (fecha, inicio, duracion_prevista_min, modificado_en)
  values (p_fecha, p_inicio, p_min, p_mod)
  on conflict (persona_id, fecha) do update set inicio = excluded.inicio, duracion_prevista_min = excluded.duracion_prevista_min,
    modificado_en = excluded.modificado_en;
  get diagnostics v_n = row_count;
  return v_n;
end
$$;
grant execute on function pruebas.mensaje(text), pruebas.compartidas(), pruebas.sube(date, time, integer, timestamptz) to authenticated, anon, service_role;

-- ---------------------------------------------------------------- el esquema: solo día, hora, duración prevista y la pareja
select pruebas.como_postgres();
select pruebas.igual((select string_agg(column_name, ',' order by column_name collate "C") from information_schema.columns
  where table_schema = 'public' and table_name = 'hab_bici_salida_compartida'),
  'actualizado_en,duracion_prevista_min,fecha,hogar_id,inicio,modificado_en,pareja_persona_id,persona_id',
  'Columnas exactas: cualquier columna nueva rompe esta prueba y obliga a revisarla (ninguna de ruta, lugar, distancia, desnivel, bicicleta ni contacto)');
select pruebas.igual(
  (select coalesce(string_agg(c.column_name, ', ' order by c.column_name), '')
     from information_schema.columns c
    where c.table_schema = 'public' and c.table_name in ('hab_bici_salida_compartida', 'hab_pareja_consentimientos')
      and c.column_name ~* ('(^|_)(lat|lon|lng|alt|geo|gps|ruta|rutas|route|mapa|punto|puntos|bici|bicicleta|distancia|desnivel|km|metros|sitio|lugar)(_|$)'
                            || '|latitud|longitud|coordenad|traza|trazo|waypoint|ubicac|domicil|direccion|calle|colonia|contact|telefon|celular|whatsapp|sms|emergen|nombre|mensaje|nota')),
  '', 'Ninguna columna de las dos tablas de la pareja habla de ruta, lugar, distancia, desnivel, bicicleta, contacto, teléfono ni texto libre');
select pruebas.igual(
  (select string_agg(f.conrelid::regclass::text || '->' || f.confrelid::regclass::text, ', ' order by f.confrelid::regclass::text)
     from pg_constraint f where f.contype = 'f' and f.conrelid = 'public.hab_bici_salida_compartida'::regclass),
  'hab_bici_salida_compartida->hogares, hab_bici_salida_compartida->personas, hab_bici_salida_compartida->personas',
  'Solo apunta a hogares y personas: no enlaza con salidas, bicicletas, bloques ni rutas');
select pruebas.igual((select pg_get_constraintdef(k.oid) from pg_constraint k
  where k.contype = 'p' and k.conrelid = 'public.hab_bici_salida_compartida'::regclass), 'PRIMARY KEY (persona_id, fecha)',
  'La llave es (persona_id, fecha): una salida planeada por persona y día, sin id que se pueda calcular ni sondear');
select pruebas.igual((select relrowsecurity from pg_class where oid = 'public.hab_bici_salida_compartida'::regclass), true, 'RLS activa');
select pruebas.igual(
  (select string_agg(t.tgname, ',' order by t.tgname) from pg_trigger t
    where t.tgrelid = 'public.hab_bici_salida_compartida'::regclass and not t.tgisinternal),
  'hab_a_propio,hab_b_pareja,hab_z_cuota', 'Triggers: persona y hogar del servidor con último gana, pareja del vínculo vigente y cuota');
select pruebas.igual(
  (select string_agg(a.attname, ',' order by a.attname collate "C")
     from pg_attribute a where a.attrelid = 'public.hab_bici_salida_compartida'::regclass and a.attnum > 0 and not a.attisdropped
      and has_column_privilege('authenticated', a.attrelid, a.attnum, 'INSERT')),
  'duracion_prevista_min,fecha,inicio,modificado_en',
  'La app solo puede mandar fecha, inicio, duración prevista y modificado_en (persona, hogar y pareja los pone el servidor)');
select pruebas.igual(
  (select string_agg(a.attname, ',' order by a.attname collate "C")
     from pg_attribute a where a.attrelid = 'public.hab_bici_salida_compartida'::regclass and a.attnum > 0 and not a.attisdropped
      and has_column_privilege('authenticated', a.attrelid, a.attnum, 'UPDATE')),
  'duracion_prevista_min,fecha,inicio,modificado_en', '… y lo mismo al actualizar');
select pruebas.ok(not has_table_privilege('anon', 'public.hab_bici_salida_compartida', 'select')
  and not has_table_privilege('service_role', 'public.hab_bici_salida_compartida', 'insert')
  and not has_table_privilege('service_role', 'public.hab_bici_salida_compartida', 'update')
  and not has_table_privilege('service_role', 'public.hab_bici_salida_compartida', 'delete')
  and has_table_privilege('service_role', 'public.hab_bici_salida_compartida', 'select'),
  'anon nada; service_role solo lee');
select pruebas.ok(exists (select 1 from pg_constraint k where k.conrelid = 'public.hab_bici_salida_compartida'::regclass and k.contype = 'c'
    and pg_get_constraintdef(k.oid) like '%duracion_prevista_min >= 30%' and pg_get_constraintdef(k.oid) like '%duracion_prevista_min <= 720%'),
  'La duración prevista va de 30 a 720 minutos (restricción de la tabla)');
select pruebas.ok(exists (select 1 from pg_constraint k where k.conrelid = 'public.hab_bici_salida_compartida'::regclass and k.contype = 'c'
    and pg_get_constraintdef(k.oid) like '%pareja_persona_id <> persona_id%'), 'Nadie comparte con sí misma (restricción de la tabla)');

-- ---------------------------------------------------------------- sin consentimiento no se lee ni se escribe
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.compartidas(), 0, 'Sin vínculo no hay nada que leer');
select pruebas.falla($$select pruebas.sube('2026-12-12', '08:00', 240)$$, 'Sin consentimiento de nadie, Ana no escribe (55000)', '55000');
select pruebas.falla($$insert into public.hab_bici_salida_compartida (fecha, inicio, duracion_prevista_min, modificado_en) values ('2026-12-12', '08:00', 240, now())$$,
  'ni con un INSERT simple', '55000');
select pruebas.igual(pruebas.afecta($$update public.hab_bici_salida_compartida set inicio = '09:00'$$), 0, 'ni actualiza (0 filas)');
select pruebas.igual(pruebas.afecta($$delete from public.hab_bici_salida_compartida$$), 0, 'ni borra');

-- ---------------------------------------------------------------- el consentimiento de UNA sola parte no basta
select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('alex@ejemplo.test'));
select pruebas.falla($$select pruebas.sube('2026-12-12', '08:00', 240)$$, 'Ana concedió, Alex no: Ana no escribe todavía', '55000');
select pruebas.como('alex@ejemplo.test');
select pruebas.falla($$select pruebas.sube('2026-12-12', '08:00', 240)$$, 'Alex tampoco (no ha concedido, aunque Ana sí)', '55000');
select pruebas.igual(pruebas.compartidas(), 0, 'y no hay nada que leer');
select pruebas.como_postgres();
select pruebas.falla($$insert into public.hab_bici_salida_compartida (persona_id, hogar_id, fecha, inicio, duracion_prevista_min, pareja_persona_id, modificado_en)
  values (pruebas.id_persona('ana@ejemplo.test'), 'b0000000-0000-4000-8000-000000000001', '2026-12-12', '08:00', 240, pruebas.id_persona('alex@ejemplo.test'), now())$$,
  'Ni siquiera el servidor guarda una fila sin vínculo vigente (el trigger lo exige siempre)', '55000');

-- ---------------------------------------------------------------- las dos aceptan: la dueña escribe, ella y su pareja leen
select pruebas.como('alex@ejemplo.test');
select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('ana@ejemplo.test'));
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.sube('2026-12-12', '08:00', 240), 1, 'Con el sí de las dos, Ana comparte su salida del sábado (08:00, 240 min)');
select pruebas.igual(pruebas.compartidas(), 1, 'Ana la lee');
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.compartidas(), 1, 'Alex, su pareja, la lee');
select pruebas.igual((select inicio::text || '/' || duracion_prevista_min::text || '/' || fecha::text from public.hab_bici_salida_compartida),
  '08:00:00/240/2026-12-12', '… con día, hora y duración prevista');
select pruebas.igual((select persona_id from public.hab_bici_salida_compartida), pruebas.id_persona('ana@ejemplo.test'), '… y sabe que es de Ana');
select pruebas.como_postgres();
select pruebas.igual((select pareja_persona_id::text || '/' || hogar_id::text from public.hab_bici_salida_compartida where persona_id = pruebas.id_persona('ana@ejemplo.test')),
  pruebas.id_persona('alex@ejemplo.test')::text || '/b0000000-0000-4000-8000-000000000001', 'El servidor puso la pareja (Alex) y el hogar');
select pruebas.como('alex@ejemplo.test');
-- Alex tiene su propia salida el mismo día: no choca con la de Ana (llave por persona) y no revela nada.
select pruebas.igual(pruebas.sube('2026-12-12', '07:30', 180), 1, 'Alex comparte la suya el mismo día sin chocar con la de Ana (sin 23505)');
select pruebas.igual(pruebas.compartidas(), 2, 'Alex ve las dos (la suya y la de su pareja)');
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.compartidas(), 2, 'Ana también');
select pruebas.igual(pruebas.sube('2026-12-19', '08:00', 300), 1, 'Otra semana, otro día');
select pruebas.igual(pruebas.compartidas(), 3, '… y se agrega');

-- ---------------------------------------------------------------- la pareja lee pero NO escribe lo de la dueña
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.afecta($$update public.hab_bici_salida_compartida set inicio = '05:00', modificado_en = now() + interval '1 minute'
  where persona_id = pruebas.id_persona('ana@ejemplo.test')$$), 0, 'Alex no cambia la salida de Ana (0 filas)');
select pruebas.igual(pruebas.afecta($$delete from public.hab_bici_salida_compartida where persona_id = pruebas.id_persona('ana@ejemplo.test')$$), 0,
  '… ni la borra');
select pruebas.igual(pruebas.afecta($$delete from public.hab_bici_salida_compartida$$), 1, 'Un DELETE sin filtro solo alcanza lo suyo (1 fila)');
select pruebas.falla($$insert into public.hab_bici_salida_compartida (persona_id, fecha, inicio, duracion_prevista_min, modificado_en)
  values (pruebas.id_persona('ana@ejemplo.test'), '2026-12-26', '08:00', 240, now())$$, 'Alex no manda persona_id para escribir por Ana (sin permiso de columna)', '42501');
select pruebas.falla($$insert into public.hab_bici_salida_compartida (pareja_persona_id, fecha, inicio, duracion_prevista_min, modificado_en)
  values (pruebas.id_persona('carla@ejemplo.test'), '2026-12-26', '08:00', 240, now())$$, 'ni elige con quién se comparte (pareja_persona_id no se manda)', '42501');
select pruebas.falla($$insert into public.hab_bici_salida_compartida (hogar_id, fecha, inicio, duracion_prevista_min, modificado_en)
  values ('b0000000-0000-4000-8000-000000000002', '2026-12-26', '08:00', 240, now())$$, 'ni el hogar', '42501');
select pruebas.falla($$update public.hab_bici_salida_compartida set persona_id = pruebas.id_persona('ana@ejemplo.test')$$, 'ni cambia de dueña lo suyo', '42501');
select pruebas.falla($$update public.hab_bici_salida_compartida set pareja_persona_id = pruebas.id_persona('carla@ejemplo.test')$$, 'ni cambia su pareja', '42501');
select pruebas.igual(pruebas.sube('2026-12-12', '07:30', 180), 1, 'Alex vuelve a subir la suya (para los demás casos)');
select pruebas.como_postgres();
select pruebas.igual((select inicio::text || '/' || duracion_prevista_min::text from public.hab_bici_salida_compartida
  where persona_id = pruebas.id_persona('ana@ejemplo.test') and fecha = '2026-12-12'), '08:00:00/240', 'La salida de Ana sigue intacta');
-- Un servidor que pusiera otra pareja: el trigger la corrige a la del vínculo vigente.
insert into public.hab_bici_salida_compartida (persona_id, hogar_id, fecha, inicio, duracion_prevista_min, pareja_persona_id, modificado_en)
  values (pruebas.id_persona('ana@ejemplo.test'), 'b0000000-0000-4000-8000-000000000001', '2027-01-02', '08:00', 240, pruebas.id_persona('carla@ejemplo.test'), now());
select pruebas.igual((select pareja_persona_id from public.hab_bici_salida_compartida where fecha = '2027-01-02'), pruebas.id_persona('alex@ejemplo.test'),
  'Si alguien escribiera otra pareja (carla), el trigger pone la del vínculo vigente (alex)');
delete from public.hab_bici_salida_compartida where fecha = '2027-01-02';

-- ---------------------------------------------------------------- nadie más: otra persona del hogar, maestra, cuidadora, Hogar, otro hogar, anon
select pruebas.como('carla@ejemplo.test');
select pruebas.igual(pruebas.compartidas(), 0, 'Carla (otra persona del hogar) no lee ninguna');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_bici_salida_compartida where persona_id = pruebas.id_persona('ana@ejemplo.test')$$), 0, '… ni filtrando por Ana');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_bici_salida_compartida where pareja_persona_id = pruebas.id_persona('alex@ejemplo.test')$$), 0, '… ni por la pareja de Alex');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_bici_salida_compartida where fecha = '2026-12-12'$$), 0, '… ni por día');
select pruebas.falla($$select pruebas.sube('2026-12-12', '08:00', 240)$$, 'Carla no escribe sin vínculo (55000)', '55000');
select pruebas.igual(pruebas.afecta($$update public.hab_bici_salida_compartida set inicio = '05:00'$$), 0, '… ni actualiza lo de otros');
select pruebas.igual(pruebas.afecta($$delete from public.hab_bici_salida_compartida$$), 0, '… ni borra lo de otros');
-- El error de quien no tiene vínculo es el mismo exista o no la salida de otra persona ese día: no se sondea.
select pruebas.igual(pruebas.mensaje($$select pruebas.sube('2026-12-12', '08:00', 240)$$), pruebas.mensaje($$select pruebas.sube('2031-05-05', '08:00', 240)$$),
  'Carla recibe el mismo mensaje con un día donde Ana tiene salida que con uno donde no: no hay forma de sondear');
select pruebas.como('marta@ejemplo.test');
select pruebas.igual(pruebas.compartidas(), 0, 'La cuenta maestra no lee nada');
select pruebas.falla($$select pruebas.sube('2026-12-12', '08:00', 240)$$, 'ni escribe', '42501');
select pruebas.igual(pruebas.afecta($$delete from public.hab_bici_salida_compartida$$), 0, 'ni borra');
select pruebas.como('diana@ejemplo.test');
select pruebas.igual(pruebas.compartidas(), 0, 'La cuidadora no lee nada');
select pruebas.falla($$select pruebas.sube('2026-12-12', '08:00', 240)$$, 'ni escribe', '42501');
select pruebas.como('casa@ejemplo.test');
select pruebas.igual(pruebas.compartidas(), 0, 'La cuenta Hogar (tablet pública) no lee nada');
select pruebas.falla($$select pruebas.sube('2026-12-12', '08:00', 240)$$, 'ni escribe', '42501');
select pruebas.como('elena@ejemplo.test');
select pruebas.igual(pruebas.compartidas(), 0, 'Otro hogar: no lee nada');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_bici_salida_compartida where hogar_id = 'b0000000-0000-4000-8000-000000000001'$$), 0, '… ni por hogar');
select pruebas.falla($$select pruebas.sube('2026-12-12', '08:00', 240)$$, 'ni escribe sin vínculo en su hogar (55000)', '55000');
select pruebas.como('nuevo@ejemplo.test');
select pruebas.igual(pruebas.compartidas(), 0, 'Quien no tiene hogar tampoco lee');
select pruebas.falla($$select pruebas.sube('2026-12-12', '08:00', 240)$$, 'ni escribe', '42501');
select pruebas.como_anon();
select pruebas.falla($$select * from public.hab_bici_salida_compartida$$, 'Sin sesión no se lee', '42501');
select pruebas.falla($$insert into public.hab_bici_salida_compartida (fecha, inicio, duracion_prevista_min, modificado_en) values ('2026-12-12', '08:00', 240, now())$$,
  'ni se escribe', '42501');
select pruebas.falla($$delete from public.hab_bici_salida_compartida$$, 'ni se borra', '42501');
select pruebas.como_servicio();
select pruebas.ok(pruebas.compartidas() >= 0, 'service_role solo lee (respaldo y mantenimiento)');
select pruebas.falla($$insert into public.hab_bici_salida_compartida (persona_id, hogar_id, fecha, inicio, duracion_prevista_min, pareja_persona_id, modificado_en)
  values (pruebas.id_persona('ana@ejemplo.test'), 'b0000000-0000-4000-8000-000000000001', '2026-12-26', '08:00', 240, pruebas.id_persona('alex@ejemplo.test'), now())$$,
  'service_role no escribe directo', '42501');
select pruebas.falla($$delete from public.hab_bici_salida_compartida$$, 'ni borra directo', '42501');

-- ---------------------------------------------------------------- el dueño del hogar que NO es la pareja no lee lo de otras dos personas
-- (Ana es dueña del hogar: aquí la pareja es Carla y Alex, y Ana no lee lo suyo con ellos porque no es parte)
select pruebas.como('ana@ejemplo.test');
select public.hab_pareja_revocar('bici_salida');
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.compartidas(), 0, 'Al revocar Ana, Alex ya no lee nada (y lo que había se borró)');
select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('carla@ejemplo.test'));
select pruebas.como('carla@ejemplo.test');
select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('alex@ejemplo.test'));
select pruebas.igual(pruebas.sube('2026-12-12', '09:00', 120), 1, 'Carla y Alex son pareja: Carla comparte su salida');
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.compartidas(), 1, 'Alex la lee');
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.compartidas(), 0, 'Ana, dueña del hogar, NO lee lo de Carla y Alex (no es parte del vínculo)');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_bici_salida_compartida where persona_id = pruebas.id_persona('carla@ejemplo.test')$$), 0, '… ni filtrando por Carla');
select pruebas.falla($$select pruebas.sube('2026-12-12', '08:00', 240)$$, 'y no escribe', '55000');
select pruebas.como('marta@ejemplo.test');
select pruebas.igual(pruebas.compartidas(), 0, 'La cuenta maestra tampoco lee lo de Carla y Alex');
-- Ana vuelve con Alex: Alex ya no está con Carla (conceder a otra persona cierra el vínculo anterior).
select pruebas.como('carla@ejemplo.test');
select public.hab_pareja_revocar('bici_salida');
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.compartidas(), 0, 'Al revocar Carla, se cierra y se borra lo compartido');

-- ---------------------------------------------------------------- forma de los datos
select pruebas.como('ana@ejemplo.test');
select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('alex@ejemplo.test'));
select pruebas.como('alex@ejemplo.test');
select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('ana@ejemplo.test'));
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$select pruebas.sube('2026-12-12', '08:00', 29)$$, '29 minutos es menos que el mínimo de 30 (23514)', '23514');
select pruebas.falla($$select pruebas.sube('2026-12-12', '08:00', 721)$$, '721 es más que el máximo de 720 (23514)', '23514');
select pruebas.falla($$select pruebas.sube('2026-12-12', '08:00', 0)$$, 'ni 0', '23514');
select pruebas.falla($$select pruebas.sube('2026-12-12', '08:00', -30)$$, 'ni negativos', '23514');
select pruebas.igual(pruebas.sube('2026-12-12', '08:00', 30), 1, '30 minutos entra');
select pruebas.igual(pruebas.sube('2026-12-13', '08:00', 720), 1, '720 minutos entra');
select pruebas.falla($$insert into public.hab_bici_salida_compartida (fecha, inicio, duracion_prevista_min, modificado_en) values ('2026-12-14', null, 240, now())$$,
  'La hora de inicio es obligatoria (23502)', '23502');
select pruebas.falla($$insert into public.hab_bici_salida_compartida (fecha, inicio, duracion_prevista_min, modificado_en) values ('2026-12-14', '08:00', null, now())$$,
  'La duración prevista es obligatoria (23502)', '23502');
select pruebas.falla($$insert into public.hab_bici_salida_compartida (fecha, inicio, duracion_prevista_min, modificado_en) values (null, '08:00', 240, now())$$,
  'El día es obligatorio (23502)', '23502');
select pruebas.falla($$insert into public.hab_bici_salida_compartida (fecha, inicio, duracion_prevista_min, modificado_en) values ('2026-12-14', '08:00', 240, null)$$,
  'modificado_en es obligatorio (23502)', '23502');
-- Lo que no existe no se puede mandar: ni ruta, ni lugar, ni distancia, ni desnivel, ni bicicleta, ni contacto.
select pruebas.falla($$insert into public.hab_bici_salida_compartida (fecha, inicio, duracion_prevista_min, ruta, modificado_en) values ('2026-12-14', '08:00', 240, 'Camino (ejemplo)', now())$$,
  'Una ruta no tiene columna (42703)', '42703');
select pruebas.falla($$insert into public.hab_bici_salida_compartida (fecha, inicio, duracion_prevista_min, lugar, modificado_en) values ('2026-12-14', '08:00', 240, 'Parque (ejemplo)', now())$$,
  'ni un lugar', '42703');
select pruebas.falla($$insert into public.hab_bici_salida_compartida (fecha, inicio, duracion_prevista_min, latitud, longitud, modificado_en) values ('2026-12-14', '08:00', 240, 19.4, -99.1, now())$$,
  'ni coordenadas', '42703');
select pruebas.falla($$insert into public.hab_bici_salida_compartida (fecha, inicio, duracion_prevista_min, distancia_m, modificado_en) values ('2026-12-14', '08:00', 240, 60000, now())$$,
  'ni distancia', '42703');
select pruebas.falla($$insert into public.hab_bici_salida_compartida (fecha, inicio, duracion_prevista_min, desnivel_m, modificado_en) values ('2026-12-14', '08:00', 240, 500, now())$$,
  'ni desnivel', '42703');
select pruebas.falla($$insert into public.hab_bici_salida_compartida (fecha, inicio, duracion_prevista_min, bicicleta_id, modificado_en) values ('2026-12-14', '08:00', 240, gen_random_uuid(), now())$$,
  'ni bicicleta', '42703');
select pruebas.falla($$insert into public.hab_bici_salida_compartida (fecha, inicio, duracion_prevista_min, contacto, telefono, modificado_en) values ('2026-12-14', '08:00', 240, 'Mamá', '5555555555', now())$$,
  'ni contacto ni teléfono', '42703');
select pruebas.falla($$insert into public.hab_bici_salida_compartida (fecha, inicio, duracion_prevista_min, salida_id, modificado_en) values ('2026-12-14', '08:00', 240, gen_random_uuid(), now())$$,
  'ni el id de una salida (no enlaza con hab_bici_salidas)', '42703');
-- Cambiar de día mueve la fila; chocar con otro día propio da 23505 (solo con lo propio: nunca se ve lo ajeno).
select pruebas.igual(pruebas.afecta($$update public.hab_bici_salida_compartida set fecha = '2026-12-20', modificado_en = now() + interval '1 minute' where fecha = '2026-12-13'$$), 1,
  'Mover la salida de día se puede');
select pruebas.falla($$update public.hab_bici_salida_compartida set fecha = '2026-12-12', modificado_en = now() + interval '2 minutes' where fecha = '2026-12-20'$$,
  'Mover una salida a un día propio que ya tiene otra da 23505', '23505');

-- ---------------------------------------------------------------- idempotencia y último gana (la cola, dos equipos)
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.sube('2026-12-27', '08:00', 240, now() - interval '60 minutes'), 1, 'Se sube la salida');
select pruebas.igual(pruebas.sube('2026-12-27', '08:00', 240, now() - interval '60 minutes'), 1, 'Subirla otra vez (reintento) no falla…');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_bici_salida_compartida where persona_id = pruebas.id_persona('alex@ejemplo.test') and fecha = '2026-12-27'$$), 1, '… ni duplica');
select pruebas.igual(pruebas.afecta($$insert into public.hab_bici_salida_compartida (fecha, inicio, duracion_prevista_min, modificado_en)
  values ('2026-12-27', '10:00', 60, now()) on conflict do nothing$$), 0, 'Con ON CONFLICT DO NOTHING tampoco: 0 filas, sin error');
select pruebas.falla($$insert into public.hab_bici_salida_compartida (fecha, inicio, duracion_prevista_min, modificado_en) values ('2026-12-27', '08:00', 240, now())$$,
  'Un INSERT simple con el mismo día da 23505 (solo con lo propio)', '23505');
select pruebas.igual(pruebas.sube('2026-12-27', '09:00', 200, now() - interval '50 minutes'), 1, 'Otro contenido con modificado_en más nuevo: gana');
select pruebas.igual((select inicio::text from public.hab_bici_salida_compartida where fecha = '2026-12-27' and persona_id = pruebas.id_persona('alex@ejemplo.test')), '09:00:00', '… y queda el nuevo');
select pruebas.igual(pruebas.sube('2026-12-27', '06:00', 100, now() - interval '70 minutes'), 0, 'Otro contenido con modificado_en más viejo: se ignora (0 filas, sin error)');
select pruebas.igual((select inicio::text from public.hab_bici_salida_compartida where fecha = '2026-12-27' and persona_id = pruebas.id_persona('alex@ejemplo.test')), '09:00:00', '… y se queda el más reciente');
select pruebas.igual(pruebas.sube('2026-12-28', '08:00', 240, now() - interval '50 minutes'), 1, 'Dos equipos: B sube primero (hace 50 min)…');
select pruebas.igual(pruebas.sube('2026-12-28', '07:00', 100, now() - interval '55 minutes'), 0, '… y después llega A (hace 55 min): se ignora');
select pruebas.igual((select duracion_prevista_min from public.hab_bici_salida_compartida where fecha = '2026-12-28' and persona_id = pruebas.id_persona('alex@ejemplo.test')), 240::smallint,
  'Gana el más reciente (el de B)');
select pruebas.igual(pruebas.sube('2026-12-27', '09:30', 200, now() + interval '3 days'), 1, 'Un modificado_en del futuro lejano entra…');
select pruebas.ok((select modificado_en <= now() + interval '5 minutes' from public.hab_bici_salida_compartida where fecha = '2026-12-27' and persona_id = pruebas.id_persona('alex@ejemplo.test')),
  '… ajustado a la hora del servidor');
select pruebas.falla($$insert into public.hab_bici_salida_compartida (fecha, inicio, duracion_prevista_min, modificado_en)
  values ('2026-12-27', '08:00', 240, now()) on conflict (fecha) do update set inicio = excluded.inicio$$,
  'Un on_conflict=fecha solo no tiene llave única que lo respalde (42P10): la cola debe usar persona_id,fecha', '42P10');
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_bici_salida_compartida where fecha = '2026-12-27' and persona_id = pruebas.id_persona('alex@ejemplo.test')$$), 1,
  'Ana, su pareja, lee la versión ganadora');

-- ---------------------------------------------------------------- sin bitácora (como el resto de hab_*)
select pruebas.como_postgres();
select pruebas.igual((select count(*)::int from public.bitacora where lower(tabla) like 'hab\_bici\_salida\_compartida%' or lower(tabla) like 'hab\_pareja\_%'), 0,
  'Escribir en las dos tablas no deja ninguna entrada en la bitácora');
select pruebas.igual((select count(*)::int from pg_trigger g
   where g.tgrelid in ('public.hab_bici_salida_compartida'::regclass, 'public.hab_pareja_consentimientos'::regclass)
     and not g.tgisinternal and g.tgfoid = 'public.registrar_cambio_en_bitacora()'::regprocedure), 0, 'Ninguna tiene el trigger de bitácora');
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$insert into public.bitacora (hogar_id, accion, tabla) values ('b0000000-0000-4000-8000-000000000001', 'x', 'hab_bici_salida_compartida')$$,
  'Una entrada de bitácora con esa tabla es rechazada', '42501');
select pruebas.falla($$insert into public.bitacora (hogar_id, accion, tabla) values ('b0000000-0000-4000-8000-000000000001', 'x', 'hab_pareja_consentimientos')$$,
  '… y con la del consentimiento', '42501');

-- ---------------------------------------------------------------- el vínculo se corta: baja y cambio de rol (los datos quedan, sin acceso)
select pruebas.como_postgres();
select pruebas.igual(pruebas.cuenta($$select * from public.hab_bici_salida_compartida where persona_id = pruebas.id_persona('alex@ejemplo.test')$$) >= 2, true, 'Alex tiene varias salidas compartidas');
update public.membresias set activa = false, hasta = now() where persona_id = pruebas.id_persona('alex@ejemplo.test');
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.compartidas(), 0, 'Si Alex se da de baja, Ana ya no lee nada de Alex ni lo suyo compartido');
select pruebas.falla($$select pruebas.sube('2026-12-30', '08:00', 240)$$, 'y no escribe: ya no hay vínculo vigente (55000)', '55000');
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.compartidas(), 0, 'Alex, de baja, no lee nada');
select pruebas.falla($$select pruebas.sube('2026-12-30', '08:00', 240)$$, 'ni escribe (42501)', '42501');
select pruebas.igual(pruebas.afecta($$delete from public.hab_bici_salida_compartida$$), 0, 'ni borra');
select pruebas.como_postgres();
select pruebas.ok((select count(*)::int from public.hab_bici_salida_compartida where persona_id = pruebas.id_persona('alex@ejemplo.test')) >= 2,
  'Sus filas se conservan sin acceso hasta que se borren a los 90 días (D21)');
update public.membresias set activa = true, hasta = null where persona_id = pruebas.id_persona('alex@ejemplo.test');
update public.membresias set rol = 'cuidador' where persona_id = pruebas.id_persona('alex@ejemplo.test');
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.compartidas(), 0, 'Si Alex pasa a cuidador (sin Hábitos), Ana tampoco lee nada');
select pruebas.falla($$select pruebas.sube('2026-12-30', '08:00', 240)$$, '… ni escribe', '55000');
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.compartidas(), 0, 'y Alex, ya cuidador, no lee nada');

-- ---------------------------------------------------------------- defensa en profundidad: la regla (RLS) vale aunque falte el trigger
select pruebas.como_postgres();
alter table public.hab_bici_salida_compartida disable trigger hab_b_pareja;
select pruebas.como('carla@ejemplo.test');
select pruebas.falla($$insert into public.hab_bici_salida_compartida (fecha, inicio, duracion_prevista_min, modificado_en) values ('2026-12-12', '08:00', 240, now())$$,
  'Aunque el trigger de la pareja no estuviera, sin vínculo la regla de la tabla rechaza la escritura (42501)', '42501');
select pruebas.como('elena@ejemplo.test');
select pruebas.falla($$insert into public.hab_bici_salida_compartida (fecha, inicio, duracion_prevista_min, modificado_en) values ('2026-12-12', '08:00', 240, now())$$,
  '… también en otro hogar', '42501');
select pruebas.como_postgres();
alter table public.hab_bici_salida_compartida enable trigger hab_b_pareja;

rollback;
