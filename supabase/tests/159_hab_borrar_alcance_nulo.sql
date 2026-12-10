-- hab_borrar_mis_datos(null): un alcance nulo es «alcance no válido» (22023), no borra nada y no deja constancia
-- (migración 20261173000000_correcciones_revision_fase8.sql; continuación de D36 «hab_borrar_mis_datos(null) se corrige en la próxima migración»).
-- Antes, `null not in (...)` no era verdadero: la función no rechazaba el alcance y dejaba constancia de un borrado que no ocurrió.
begin;

-- Mensaje de un error (o 'sin error').
create function pruebas.mensaje_159(p_sql text) returns text language plpgsql as $$
begin
  execute p_sql;
  return 'sin error';
exception when others then
  return sqlstate || ' ' || sqlerrm;
end
$$;
grant execute on function pruebas.mensaje_159(text) to authenticated;

select pruebas.como('ana@ejemplo.test');
insert into public.hab_ent_perfil (modificado_en) values (now());
select pruebas.como('alex@ejemplo.test');
insert into public.hab_ent_perfil (modificado_en) values (now());
select pruebas.como_postgres();

create function pg_temp.estado_de(p_correo text) returns text language sql as $$
  select (select count(*) from public.hab_objetivos where persona_id = pruebas.id_persona(p_correo))::text || '/'
      || (select count(*) from public.hab_sobres where persona_id = pruebas.id_persona(p_correo))::text || '/'
      || (select count(*) from public.hab_modos where persona_id = pruebas.id_persona(p_correo))::text || '/'
      || (select count(*) from public.hab_ent_perfil where persona_id = pruebas.id_persona(p_correo))::text || '/'
      || (select count(*) from public.hab_ajustes where persona_id = pruebas.id_persona(p_correo))::text $$;
create function pg_temp.constancias() returns integer language sql as $$
  select count(*)::int from public.bitacora where accion = 'habitos.borrar_datos' $$;

select pruebas.igual((select pg_temp.estado_de('ana@ejemplo.test')) <> '0/0/0/0/0', true, 'Ana tiene datos de Hábitos para proteger');
create temp table antes as select pg_temp.estado_de('ana@ejemplo.test') as ana, pg_temp.estado_de('alex@ejemplo.test') as alex, pg_temp.constancias() as consts;
grant select on antes to public;

-- ---------------------------------------------------------------- 1. alcance nulo
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$select public.hab_borrar_mis_datos(null)$$, '1: alcance nulo: error estable', '22023');
select pruebas.igual(pruebas.mensaje_159($$select public.hab_borrar_mis_datos(null)$$), '22023 alcance no válido', '1: con el mensaje «alcance no válido»');
select pruebas.falla($$select public.hab_borrar_mis_datos(null::text)$$, '1: también con el tipo explícito', '22023');
select pruebas.como_postgres();
select pruebas.igual(pg_temp.estado_de('ana@ejemplo.test'), (select ana from antes), '1: no se borró NADA de Ana (objetivos, sobres, modos, entrenamiento, ajustes)');
select pruebas.igual(pg_temp.estado_de('alex@ejemplo.test'), (select alex from antes), '1: ni de Alex');
select pruebas.igual(pg_temp.constancias(), (select consts from antes), '1: y no deja constancia de un borrado que no ocurrió');

-- ---------------------------------------------------------------- 2. lo que no cambia
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.mensaje_159($$select public.hab_borrar_mis_datos('molestias')$$), '22023 El alcance es sensibles, diario, entrenamiento, bicicleta, musica o todo.',
  '2: un alcance desconocido conserva su mensaje');
select pruebas.falla($$select public.hab_borrar_mis_datos('')$$, '2: el texto vacío tampoco es un alcance', '22023');
select pruebas.falla($$select public.hab_borrar_mis_datos('TODO')$$, '2: ni «TODO» en mayúsculas (los alcances son exactos)', '22023');
select pruebas.como_postgres();
select pruebas.igual(pg_temp.estado_de('ana@ejemplo.test'), (select ana from antes), '2: y siguen sin borrar nada');
select pruebas.igual(pg_temp.constancias(), (select consts from antes), '2: ni dejar constancia');
select pruebas.como('ana@ejemplo.test');
select public.hab_borrar_mis_datos('entrenamiento');
select pruebas.como_postgres();
select pruebas.igual((select count(*)::int from public.hab_ent_perfil where persona_id = pruebas.id_persona('ana@ejemplo.test')), 0, '2: (control) un alcance válido sigue borrando lo suyo');
select pruebas.igual((select count(*)::int from public.hab_ent_perfil where persona_id = pruebas.id_persona('alex@ejemplo.test')), 1, '2: … y no lo de la pareja');
select pruebas.igual(pg_temp.constancias(), (select consts from antes) + 1, '2: y deja su constancia');
select pruebas.como('ana@ejemplo.test');
select public.hab_borrar_mis_datos('todo');
select pruebas.como_postgres();
select pruebas.igual((select count(*)::int from public.hab_objetivos where persona_id = pruebas.id_persona('ana@ejemplo.test')), 0, '2: (control) «todo» sigue borrando todo lo suyo');
select pruebas.igual(pg_temp.estado_de('alex@ejemplo.test'), (select alex from antes), '2: y nada de Alex');

-- ---------------------------------------------------------------- 3. quien no tiene Hábitos recibe el error de permisos (el alcance nulo no es un oráculo)
select pruebas.como('marta@ejemplo.test');
select pruebas.falla($$select public.hab_borrar_mis_datos(null)$$, '3 (ataque): la cuenta maestra con alcance nulo: sin permiso', '42501');
select pruebas.como('diana@ejemplo.test');
select pruebas.falla($$select public.hab_borrar_mis_datos(null)$$, '3 (ataque): la cuidadora: sin permiso', '42501');
select pruebas.como('casa@ejemplo.test');
select pruebas.falla($$select public.hab_borrar_mis_datos(null)$$, '3 (ataque): la tablet de la casa: sin permiso', '42501');
select pruebas.como('elena@ejemplo.test');
select pruebas.falla($$select public.hab_borrar_mis_datos(null)$$, '3 (ataque): otro hogar con alcance nulo no borra ni lo de Alex', '22023');
select pruebas.como('nuevo@ejemplo.test');
select pruebas.falla($$select public.hab_borrar_mis_datos(null)$$, '3 (ataque): quien no tiene hogar: sin permiso', '42501');
select pruebas.como_anon();
select pruebas.falla($$select public.hab_borrar_mis_datos(null)$$, '3 (ataque): anon: sin permiso', '42501');
select pruebas.como_servicio();
select pruebas.falla($$select public.hab_borrar_mis_datos(null)$$, '3 (ataque): service_role no es una persona: sin permiso', '42501');
select pruebas.como_postgres();
select pruebas.igual(pg_temp.estado_de('alex@ejemplo.test'), (select alex from antes), '3: nada de lo anterior tocó lo de Alex');

rollback;
