-- Modo pareja o equipo (Fase 8, bicicleta; migración 20261157): lo compartido se BORRA al revocar, en «Mis datos»
-- (alcances bicicleta y todo), al cambiar de pareja y con la baja a los 90 días (D21); se limpia solo a los 30 días de
-- pasada la fecha; cuota de 400 filas por persona; guardias (toda tabla hab_* está en hab_borrar_datos_de, todo tope en
-- hab_cuota_filas). La música no se toca con el alcance bicicleta.
begin;

-- Filas compartidas de una persona y consentimientos vigentes (se corre como postgres: sin las reglas).
create function pruebas.comp_de(p_correo text) returns integer
language sql stable
as $$ select count(*)::int from public.hab_bici_salida_compartida where persona_id = pruebas.id_persona(p_correo) $$;
create function pruebas.cons_de(p_correo text) returns integer
language sql stable
as $$ select count(*)::int from public.hab_pareja_consentimientos where persona_id = pruebas.id_persona(p_correo) $$;
create function pruebas.cons_activos() returns integer
language sql stable
as $$ select count(*)::int from public.hab_pareja_consentimientos where revocado_en is null $$;
create function pruebas.sube(p_fecha date, p_inicio time, p_min integer) returns integer
language plpgsql
as $$
declare
  v_n integer;
begin
  insert into public.hab_bici_salida_compartida (fecha, inicio, duracion_prevista_min, modificado_en)
  values (p_fecha, p_inicio, p_min, now())
  on conflict (persona_id, fecha) do update set inicio = excluded.inicio, duracion_prevista_min = excluded.duracion_prevista_min,
    modificado_en = excluded.modificado_en;
  get diagnostics v_n = row_count;
  return v_n;
end
$$;
-- Deja a Ana y Alex como pareja vigente y una salida compartida de cada uno (y música y bicicleta de Ana).
create function pruebas.armar(p_base date default '2026-12-12') returns void
language plpgsql
as $$
begin
  perform pruebas.como('ana@ejemplo.test');
  perform public.hab_pareja_conceder('bici_salida', pruebas.id_persona('alex@ejemplo.test'));
  perform pruebas.como('alex@ejemplo.test');
  perform public.hab_pareja_conceder('bici_salida', pruebas.id_persona('ana@ejemplo.test'));
  perform pruebas.como('ana@ejemplo.test');
  perform pruebas.sube(p_base, '08:00', 240);
  perform pruebas.sube(p_base + 7, '08:00', 240);
  perform pruebas.como('alex@ejemplo.test');
  perform pruebas.sube(p_base, '07:30', 180);
  perform pruebas.como_postgres();
end
$$;
grant execute on function pruebas.sube(date, time, integer) to authenticated;

select pruebas.como_postgres();
select pruebas.armar();
select pruebas.igual(pruebas.comp_de('ana@ejemplo.test'), 2, 'Ana comparte dos salidas…');
select pruebas.igual(pruebas.comp_de('alex@ejemplo.test'), 1, '… y Alex una');
select pruebas.igual(pruebas.cons_activos(), 2, 'Hay dos consentimientos vigentes');
-- La bicicleta y la música de Ana: el alcance bicicleta borra las salidas compartidas pero NO la música ni el consentimiento.
select pruebas.como('ana@ejemplo.test');
insert into public.hab_bici_bicicletas (id, nombre, modificado_en) values ('f8500000-0000-4000-8000-000000000001', 'Mi bici (ejemplo)', now());
insert into public.hab_musica_listas (id, nombre, actividad, app, enlace, orden, modificado_en)
  values ('f8800000-0000-4000-8000-000000000001', 'Lista (ejemplo)', 'bicicleta', 'otra', 'https://open.spotify.com/lista/1', 1, now());
insert into public.hab_ent_perfil (modificado_en) values (now());   -- entrenamiento: no debe tocarse

-- ---------------------------------------------------------------- los demás alcances no tocan lo compartido
select public.hab_borrar_mis_datos('sensibles');
select public.hab_borrar_mis_datos('diario');
select public.hab_borrar_mis_datos('entrenamiento');
select pruebas.como_postgres();
select pruebas.igual(pruebas.comp_de('ana@ejemplo.test'), 2, 'sensibles, diario y entrenamiento no borran lo compartido…');
select pruebas.igual(pruebas.cons_activos(), 2, '… ni el consentimiento');

-- ---------------------------------------------------------------- alcance bicicleta: borra lo que Ana compartió, no su consentimiento ni la música
select pruebas.como('ana@ejemplo.test');
select public.hab_borrar_mis_datos('bicicleta');
select pruebas.como_postgres();
select pruebas.igual(pruebas.comp_de('ana@ejemplo.test'), 0, 'hab_borrar_mis_datos(bicicleta) borra lo que Ana compartió');
select pruebas.igual(pruebas.comp_de('alex@ejemplo.test'), 1, '… y no toca lo que compartió Alex');
select pruebas.igual(pruebas.cons_activos(), 2, 'El consentimiento queda (es un permiso: se retira con hab_pareja_revocar)');
select pruebas.igual((select count(*)::int from public.hab_bici_bicicletas where persona_id = pruebas.id_persona('ana@ejemplo.test')), 0, 'Se fueron también sus bicicletas');
select pruebas.igual((select count(*)::int from public.hab_musica_listas where persona_id = pruebas.id_persona('ana@ejemplo.test')), 1, 'La música sigue (módulo propio)');
select pruebas.igual((select count(*)::int from public.hab_ent_perfil where persona_id = pruebas.id_persona('ana@ejemplo.test')), 0, 'El entrenamiento ya lo había borrado el alcance entrenamiento (control)');
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_bici_salida_compartida$$), 1, 'Ana, con el vínculo vigente, aún ve la salida de Alex');
select pruebas.igual(pruebas.sube('2027-01-09', '08:00', 240), 1, 'y puede volver a compartir (el vínculo sigue)');

-- ---------------------------------------------------------------- revocar: se acaba para las dos y se borra todo lo compartido
select pruebas.como_postgres();
select pruebas.igual(pruebas.comp_de('ana@ejemplo.test') + pruebas.comp_de('alex@ejemplo.test'), 2, 'Antes de revocar: una de cada uno');
select pruebas.como('alex@ejemplo.test');
select public.hab_pareja_revocar('bici_salida');
select pruebas.como_postgres();
select pruebas.igual(pruebas.comp_de('ana@ejemplo.test') + pruebas.comp_de('alex@ejemplo.test'), 0, 'Alex revoca: se borra lo compartido de LAS DOS personas');
select pruebas.igual(pruebas.cons_activos(), 0, '… y los dos consentimientos quedan revocados');
select pruebas.igual((select count(*)::int from public.hab_pareja_consentimientos where revocado_en is not null), 2, '… con la fecha de revocación (se conservan como hechos)');
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$select pruebas.sube('2027-01-16', '08:00', 240)$$, 'Ana ya no puede compartir (55000)', '55000');

-- ---------------------------------------------------------------- cambiar de pareja: lo compartido con la anterior se borra
select pruebas.como_postgres();
select pruebas.armar();
select pruebas.igual(pruebas.comp_de('ana@ejemplo.test') + pruebas.comp_de('alex@ejemplo.test'), 3, 'De nuevo pareja vigente con tres salidas compartidas');
select pruebas.como('ana@ejemplo.test');
select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('carla@ejemplo.test'));
select pruebas.como_postgres();
select pruebas.igual(pruebas.comp_de('ana@ejemplo.test') + pruebas.comp_de('alex@ejemplo.test'), 0, 'Ana concede a Carla: lo que compartía con Alex se borra (de los dos)');
select pruebas.igual(pruebas.cons_activos(), 1, '… y solo queda activo lo de Ana hacia Carla');
select pruebas.como('ana@ejemplo.test');
select public.hab_pareja_revocar('bici_salida');

-- ---------------------------------------------------------------- rechazar la oferta también borra
select pruebas.como_postgres();
select pruebas.armar();
select pruebas.como('alex@ejemplo.test');
select public.hab_pareja_rechazar('bici_salida', pruebas.id_persona('ana@ejemplo.test'));
select pruebas.como_postgres();
select pruebas.igual(pruebas.comp_de('ana@ejemplo.test') + pruebas.comp_de('alex@ejemplo.test') + pruebas.cons_activos(), 0,
  'Alex rechaza a Ana: se cierra para las dos y se borra lo compartido');

-- ---------------------------------------------------------------- alcance todo: Ana se va con todo lo suyo y lo que otros compartieron con ella
select pruebas.armar();
select pruebas.como('carla@ejemplo.test');
select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('ana@ejemplo.test'));   -- una oferta pendiente de Carla a Ana
select pruebas.como('ana@ejemplo.test');
select public.hab_borrar_mis_datos('todo');
select pruebas.como_postgres();
select pruebas.igual(pruebas.comp_de('ana@ejemplo.test'), 0, 'hab_borrar_mis_datos(todo) borra lo que Ana compartió…');
select pruebas.igual(pruebas.comp_de('alex@ejemplo.test'), 0, '… y lo que Alex había compartido con ella (ya no hay vínculo)');
select pruebas.igual(pruebas.cons_de('ana@ejemplo.test'), 0, '… su consentimiento');
select pruebas.igual((select count(*)::int from public.hab_pareja_consentimientos where con_persona_id = pruebas.id_persona('ana@ejemplo.test')), 0,
  '… y los que otros le habían concedido a ella (el de Alex y la oferta de Carla)');
select pruebas.igual((select count(*)::int from public.hab_musica_listas where persona_id = pruebas.id_persona('ana@ejemplo.test')), 0, 'Todo es todo: también la música');
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(public.hab_pareja_estado() ->> 'vigente', 'false', 'Alex queda sin vínculo');
select pruebas.como_postgres();

-- ---------------------------------------------------------------- quien no tiene Hábitos no borra; nadie llama la función interna por otro
select pruebas.como('marta@ejemplo.test');
select pruebas.falla($$select public.hab_borrar_mis_datos('bicicleta')$$, 'La cuenta maestra no borra', '42501');
select pruebas.como('alex@ejemplo.test');
select pruebas.falla($$select public.hab_borrar_datos_de(pruebas.id_persona('ana@ejemplo.test'), 'bicicleta')$$, 'Nadie llama la función interna con la persona de otro', '42501');
select pruebas.como_postgres();

-- ---------------------------------------------------------------- la baja: se conserva sin acceso y se borra a los 90 días, con el vínculo
-- (fechas de 2099: la limpieza diaria de 30 días no debe retirarlas antes de tiempo en esta prueba)
select pruebas.armar('2099-12-12');
select pruebas.como('carla@ejemplo.test');
select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('alex@ejemplo.test'));
select pruebas.como_postgres();
select pruebas.igual(pruebas.comp_de('ana@ejemplo.test') + pruebas.comp_de('alex@ejemplo.test'), 3, 'Ana y Alex: tres salidas compartidas (Ana volvió a armar)');
update public.membresias set activa = false, hasta = now() where persona_id = pruebas.id_persona('alex@ejemplo.test');
select pruebas.igual(pruebas.comp_de('alex@ejemplo.test'), 1, 'Quien se da de baja conserva lo suyo sin acceso…');
select pruebas.igual(public.hab_limpiar(now() + interval '89 days'), 0, 'A los 89 días no se limpia nada');
select pruebas.igual(pruebas.comp_de('alex@ejemplo.test') + pruebas.comp_de('ana@ejemplo.test'), 3, '… sigue todo ahí');
select pruebas.ok(public.hab_limpiar(now() + interval '91 days') >= 1, 'A los 91 días se limpia a Alex');
select pruebas.igual(pruebas.comp_de('alex@ejemplo.test'), 0, '… lo que Alex compartió se borra');
select pruebas.igual(pruebas.comp_de('ana@ejemplo.test'), 0, '… y lo que Ana había compartido con él (ya no hay vínculo)');
select pruebas.igual(pruebas.cons_de('alex@ejemplo.test'), 0, '… y su consentimiento');
select pruebas.igual((select count(*)::int from public.hab_pareja_consentimientos where con_persona_id = pruebas.id_persona('alex@ejemplo.test')), 0,
  '… y los que otros le habían concedido (el de Ana y el de Carla)');

-- ---------------------------------------------------------------- limpieza diaria: lo compartido de hace más de 30 días se retira
select pruebas.como_postgres();
update public.membresias set activa = true, hasta = null where persona_id = pruebas.id_persona('alex@ejemplo.test');
delete from public.hab_bici_salida_compartida;
select pruebas.armar((now() at time zone 'UTC')::date + 10);
insert into public.hab_bici_salida_compartida (persona_id, hogar_id, fecha, inicio, duracion_prevista_min, pareja_persona_id, modificado_en)
select pruebas.id_persona('ana@ejemplo.test'), 'b0000000-0000-4000-8000-000000000001', d, '08:00', 240, pruebas.id_persona('alex@ejemplo.test'), now()
  from unnest(array[(now() at time zone 'UTC')::date - 60, (now() at time zone 'UTC')::date - 31, (now() at time zone 'UTC')::date - 29,
                    (now() at time zone 'UTC')::date, (now() at time zone 'UTC')::date + 7]) d;
select pruebas.igual(pruebas.comp_de('ana@ejemplo.test'), 7, 'Ana: las 2 de siempre y 5 de prueba (hace 60, 31 y 29 días, hoy y dentro de una semana)');
select pruebas.igual(public.hab_limpiar(now()), 0, 'La limpieza no cuenta las salidas compartidas retiradas en lo que devuelve');
select pruebas.igual((select count(*)::int from public.hab_bici_salida_compartida where persona_id = pruebas.id_persona('ana@ejemplo.test')
  and fecha < (now() at time zone 'UTC')::date - 30), 0, 'Se retiraron las de hace más de 30 días (60 y 31)');
select pruebas.igual(pruebas.comp_de('ana@ejemplo.test'), 5, '… y quedan las de hace 29 días, hoy, la próxima semana y las dos de siempre');
select pruebas.igual(pruebas.cons_activos(), 2, 'El vínculo no se toca');

-- ---------------------------------------------------------------- cuota: 400 filas por persona, 54000 al pasarla
select pruebas.como_postgres();
delete from public.hab_bici_salida_compartida;
insert into public.hab_bici_salida_compartida (persona_id, hogar_id, fecha, inicio, duracion_prevista_min, pareja_persona_id, modificado_en)
select pruebas.id_persona('ana@ejemplo.test'), 'b0000000-0000-4000-8000-000000000001', date '2026-01-01' + g, '08:00', 240,
       pruebas.id_persona('alex@ejemplo.test'), now()
  from generate_series(1, 400) g;
select pruebas.igual(pruebas.comp_de('ana@ejemplo.test'), 400, 'Ana llega a 400 (el tope exacto entra)');
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$select pruebas.sube('2031-01-01', '08:00', 240)$$, 'La salida 401 se rechaza (54000)', '54000');
do $$
declare
  v_mensaje text;
begin
  begin
    perform pruebas.sube('2031-01-02', '08:00', 240);
  exception when others then
    get stacked diagnostics v_mensaje = message_text;
  end;
  perform pruebas.ok(v_mensaje like 'Se llegó al tope de 400 filas en hab_bici_salida_compartida%', '… con el mensaje y el tope de la tabla');
end
$$;
select pruebas.igual(pruebas.sube('2026-01-02', '09:00', 100), 1, 'Cambiar una con la cuota llena sí se puede (solo cuentan las filas nuevas)');
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.sube('2031-01-01', '08:00', 240), 1, 'El tope es por persona: Alex comparte la suya');
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.afecta($$delete from public.hab_bici_salida_compartida where fecha between '2026-01-02' and '2026-01-04'$$), 3, 'Borrar libera espacio…');
select pruebas.igual(pruebas.afecta($$insert into public.hab_bici_salida_compartida (fecha, inicio, duracion_prevista_min, modificado_en)
  select date '2031-02-01' + g, '08:00', 240, now() from generate_series(1, 3) g$$), 3, '… y se puede compartir otra vez');
select pruebas.falla($$insert into public.hab_bici_salida_compartida (fecha, inicio, duracion_prevista_min, modificado_en)
  select date '2032-02-01' + g, '08:00', 240, now() from generate_series(1, 2) g$$, '… pero dos en una sola sentencia pasan del tope otra vez', '54000');

-- ---------------------------------------------------------------- conceder parte de cero: no hereda filas sueltas de un vínculo anterior
-- (se simula una incoherencia: consentimientos revocados a mano, sin borrar lo compartido)
select pruebas.como_postgres();
delete from public.hab_bici_salida_compartida;
select pruebas.armar();
update public.hab_pareja_consentimientos set revocado_en = now();
select pruebas.igual(pruebas.comp_de('ana@ejemplo.test') + pruebas.comp_de('alex@ejemplo.test'), 3, 'Quedaron tres filas sueltas, sin vínculo (incoherencia simulada)');
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_bici_salida_compartida$$), 0, 'Nadie las lee: sin vínculo vigente no se ve nada');
select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('alex@ejemplo.test'));
select pruebas.como_postgres();
select pruebas.igual(pruebas.comp_de('ana@ejemplo.test'), 0, 'Ana vuelve a conceder: sus filas sueltas se borran (parte de cero)');
select pruebas.como('alex@ejemplo.test');
select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('ana@ejemplo.test'));
select pruebas.como_postgres();
select pruebas.igual(pruebas.comp_de('alex@ejemplo.test'), 0, '… y las de Alex cuando él concede');
select pruebas.igual(pruebas.cons_activos(), 2, 'Y el vínculo nuevo es vigente');

-- ---------------------------------------------------------------- guardias (H-10): una tabla ausente de la lista falla la prueba
select pruebas.como_postgres();
select pruebas.igual(
  (select coalesce(string_agg(c.relname, ', ' order by c.relname), '')
     from pg_class c
    where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and c.relname like 'hab\_%'
      and position('public.' || c.relname in pg_get_functiondef('public.hab_borrar_datos_de(uuid, text)'::regprocedure)) = 0),
  '', 'Toda tabla hab_* (también el consentimiento y la salida compartida) aparece en hab_borrar_datos_de');
select pruebas.ok(
  (select position('delete from public.hab_bici_salida_compartida where persona_id' in
            substr(f.def, position('''bicicleta'', ''todo''' in f.def), position('if p_alcance = ''todo''' in f.def) - position('''bicicleta'', ''todo''' in f.def))) > 0
     from (select pg_get_functiondef('public.hab_borrar_datos_de(uuid, text)'::regprocedure) as def) f),
  'La salida compartida está en el bloque del alcance bicicleta');
select pruebas.igual(
  (select position('hab_pareja_consentimientos' in substr(f.def, position('''bicicleta'', ''todo''' in f.def), position('if p_alcance = ''todo''' in f.def) - position('''bicicleta'', ''todo''' in f.def)))
     from (select pg_get_functiondef('public.hab_borrar_datos_de(uuid, text)'::regprocedure) as def) f),
  0, 'El consentimiento NO está en el bloque del alcance bicicleta (solo en todo)');
select pruebas.ok(
  (select position('delete from public.hab_pareja_consentimientos where persona_id' in substr(f.def, position('if p_alcance = ''todo''' in f.def))) > 0
      and position('delete from public.hab_bici_salida_compartida where pareja_persona_id' in substr(f.def, position('if p_alcance = ''todo''' in f.def))) > 0
     from (select pg_get_functiondef('public.hab_borrar_datos_de(uuid, text)'::regprocedure) as def) f),
  'El consentimiento y lo compartido CON la persona están en el bloque de todo');
select pruebas.ok(pg_get_functiondef('public.hab_borrar_datos_de(uuid, text)'::regprocedure) like '%hab_musica_listas%'
  and pg_get_functiondef('public.hab_borrar_datos_de(uuid, text)'::regprocedure) like '%hab_ent_perfil%'
  and pg_get_functiondef('public.hab_borrar_datos_de(uuid, text)'::regprocedure) like '%''diario_oracion''%',
  'Los borrados anteriores (música, gimnasio, sobres) siguen en la función');
select pruebas.igual(
  (select coalesce(string_agg(c.relname, ', ' order by c.relname), '')
     from pg_class c
    where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and c.relname = 'hab_bici_salida_compartida'
      and (not exists (select 1 from pg_trigger g where g.tgrelid = c.oid and not g.tgisinternal and g.tgname = 'hab_z_cuota'
                         and g.tgfoid = 'public.hab_cuota_filas()'::regprocedure)
        or position('when ''' || c.relname || ''' then 400' in pg_get_functiondef('public.hab_cuota_filas()'::regprocedure)) = 0)),
  '', 'La salida compartida tiene su trigger de cuota y su tope (400) en hab_cuota_filas');
select pruebas.igual(
  (select coalesce(string_agg(c.relname, ', ' order by c.relname), '')
     from pg_class c
    where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and (c.relname like 'hab\_bici\_%' or c.relname like 'hab\_musica\_%' or c.relname like 'hab\_ent\_%')
      and position('when ''' || c.relname || ''' then' in pg_get_functiondef('public.hab_cuota_filas()'::regprocedure)) = 0),
  '', 'Los topes anteriores (gimnasio, bicicleta y música) se conservan');
-- hab_pareja_consentimientos no necesita cuota: la llave primaria (persona_id, permiso) la limita a una fila por permiso.
select pruebas.igual((select pg_get_constraintdef(k.oid) from pg_constraint k
  where k.contype = 'p' and k.conrelid = 'public.hab_pareja_consentimientos'::regclass), 'PRIMARY KEY (persona_id, permiso)',
  'El consentimiento: una fila por persona y permiso (tope estructural)');
select pruebas.ok(pg_get_functiondef('public.hab_limpiar(timestamptz)'::regprocedure) like '%hab_sobres%'
  and pg_get_functiondef('public.hab_limpiar(timestamptz)'::regprocedure) like '%interval ''90 days''%',
  'hab_limpiar conserva la baja a los 90 días y las tumbas de sobres');

rollback;
