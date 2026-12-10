-- Modo pareja o equipo (Fase 8, bicicleta; migración 20261157): el CONSENTIMIENTO bilateral y revocable.
-- Decisión del dueño (25/nov/2026, confirmada el 8/dic/2026): la salida planeada se comparte solo en modo pareja o
-- equipo, con consentimiento explícito de cada persona y revocable. Aquí se prueba solo el consentimiento
-- (hab_pareja_consentimientos y sus funciones); la tabla compartida está en 140 y 141.
-- Cuentas: ana (dueño), alex (coadministrador: la pareja), carla (familiar), marta (cuenta maestra), diana (cuidadora),
-- casa (Hogar), elena (otro hogar), nuevo (sin hogar).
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
-- Lo que ve quien consulta: vigente, a quién se lo concedí, cuántas ofertas y quién es la pareja (texto para comparar).
create function pruebas.estado_de_mi() returns text
language sql stable
as $$
  select concat_ws('/',
    case when (public.hab_pareja_estado() ->> 'vigente')::boolean then 'vigente' else 'no vigente' end,
    'pareja=' || coalesce(public.hab_pareja_estado() #>> '{pareja,persona_id}', 'nadie'),
    'concesion=' || coalesce(public.hab_pareja_estado() #>> '{mi_concesion,persona_id}', 'nadie'),
    'ofertas=' || jsonb_array_length(public.hab_pareja_estado() -> 'ofertas'))
$$;
create function pruebas.p(p_correo text) returns text
language sql stable
as $$ select pruebas.id_persona(p_correo)::text $$;
grant execute on function pruebas.mensaje(text), pruebas.estado_de_mi(), pruebas.p(text) to authenticated, anon, service_role;

-- ---------------------------------------------------------------- al principio, nada
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.estado_de_mi(), 'no vigente/pareja=nadie/concesion=nadie/ofertas=0', 'Ana empieza sin pareja, sin oferta y sin concesión');
select pruebas.ok(public.hab_pareja_actual('bici_salida') is null, 'hab_pareja_actual no devuelve a nadie');
select pruebas.igual((public.hab_pareja_estado() ->> 'permiso'), 'bici_salida', 'El estado dice de qué permiso habla');
select pruebas.igual((select string_agg(nombre, ',' order by nombre) from public.hab_pareja_candidatas()), 'Alex Ejemplo,Carla Ejemplo',
  'Las candidatas de Ana: Alex y Carla (no la cuenta maestra, ni la cuidadora, ni Hogar, ni otro hogar, ni ella)');
select pruebas.como('alex@ejemplo.test');
select pruebas.igual((select string_agg(nombre, ',' order by nombre) from public.hab_pareja_candidatas()), 'Ana Ejemplo,Carla Ejemplo', 'Las de Alex: Ana y Carla');
select pruebas.como('elena@ejemplo.test');
select pruebas.igual((select count(*)::int from public.hab_pareja_candidatas()), 0, 'Elena (otro hogar) no tiene candidatas: no ve a nadie del hogar de Ana');

-- ---------------------------------------------------------------- el consentimiento de UNA sola parte no abre nada
select pruebas.como('ana@ejemplo.test');
select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('alex@ejemplo.test'));
select pruebas.igual(pruebas.estado_de_mi(), 'no vigente/pareja=nadie/concesion=' || pruebas.p('alex@ejemplo.test') || '/ofertas=0',
  'Ana concede a Alex: queda esperando (no vigente), con su concesión visible');
select pruebas.ok(public.hab_pareja_actual('bici_salida') is null, 'Con una sola parte no hay pareja vigente');
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.estado_de_mi(), 'no vigente/pareja=nadie/concesion=nadie/ofertas=1', 'Alex ve la oferta de Ana (una) y sigue sin vínculo');
select pruebas.igual(public.hab_pareja_estado() #>> '{ofertas,0,persona_id}', pruebas.p('ana@ejemplo.test'), '… y es la de Ana');
select pruebas.igual(public.hab_pareja_estado() #>> '{ofertas,0,nombre}', 'Ana Ejemplo', '… con su nombre');
select pruebas.ok(public.hab_pareja_actual('bici_salida') is null, 'Alex todavía no tiene pareja vigente');
select pruebas.como('carla@ejemplo.test');
select pruebas.igual(pruebas.estado_de_mi(), 'no vigente/pareja=nadie/concesion=nadie/ofertas=0', 'Carla no se entera de nada de lo de Ana y Alex');
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_pareja_consentimientos$$), 1, 'Ana lee su fila del consentimiento');
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_pareja_consentimientos$$), 0, 'Alex NO lee la fila de Ana (la oferta le llega por hab_pareja_estado)');
select pruebas.como('carla@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_pareja_consentimientos$$), 0, 'ni Carla');

-- ---------------------------------------------------------------- las dos partes: vínculo vigente
select pruebas.como('alex@ejemplo.test');
select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('ana@ejemplo.test'));
select pruebas.igual(pruebas.estado_de_mi(), 'vigente/pareja=' || pruebas.p('ana@ejemplo.test') || '/concesion=' || pruebas.p('ana@ejemplo.test') || '/ofertas=0',
  'Alex concede a Ana: vínculo vigente (su pareja es Ana y la oferta ya no es una oferta pendiente)');
select pruebas.igual(public.hab_pareja_actual('bici_salida'), pruebas.id_persona('ana@ejemplo.test'), 'hab_pareja_actual de Alex: Ana');
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.estado_de_mi(), 'vigente/pareja=' || pruebas.p('alex@ejemplo.test') || '/concesion=' || pruebas.p('alex@ejemplo.test') || '/ofertas=0',
  'Del lado de Ana también: vigente con Alex');
select pruebas.igual(public.hab_pareja_actual('bici_salida'), pruebas.id_persona('alex@ejemplo.test'), 'hab_pareja_actual de Ana: Alex');
select pruebas.igual(public.hab_pareja_estado() #>> '{pareja,nombre}', 'Alex Ejemplo', 'El estado trae el nombre de la pareja');
select pruebas.como('carla@ejemplo.test');
select pruebas.ok(public.hab_pareja_actual('bici_salida') is null, 'Carla no es pareja de nadie: hab_pareja_actual solo contesta por la sesión');
select pruebas.ok(position(pruebas.p('ana@ejemplo.test') in public.hab_pareja_estado()::text) = 0
  and position(pruebas.p('alex@ejemplo.test') in public.hab_pareja_estado()::text) = 0,
  'El estado de Carla no menciona a Ana ni a Alex (nada de terceros)');
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_pareja_consentimientos$$), 1, 'Cada quien sigue leyendo solo su fila');

-- ---------------------------------------------------------------- repetir lo mismo no cambia nada
select pruebas.como_postgres();
update public.hab_pareja_consentimientos set concedido_en = now() - interval '2 days' where persona_id = pruebas.id_persona('ana@ejemplo.test');
select pruebas.como('ana@ejemplo.test');
select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('alex@ejemplo.test'));
select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('alex@ejemplo.test'));
select pruebas.como_postgres();
select pruebas.ok((select concedido_en < now() - interval '1 day' from public.hab_pareja_consentimientos where persona_id = pruebas.id_persona('ana@ejemplo.test')),
  'Conceder lo mismo otra vez no cambia la fecha (idempotente)');
select pruebas.igual((select count(*)::int from public.hab_pareja_consentimientos), 2, 'Son dos filas: una por persona y permiso');

-- ---------------------------------------------------------------- nadie escribe la tabla directo
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$insert into public.hab_pareja_consentimientos (persona_id, permiso, hogar_id, con_persona_id)
  values (pruebas.id_persona('ana@ejemplo.test'), 'bici_salida', 'b0000000-0000-4000-8000-000000000001', pruebas.id_persona('carla@ejemplo.test'))$$,
  'Ana no inserta su consentimiento directo (solo por hab_pareja_conceder)', '42501');
select pruebas.falla($$update public.hab_pareja_consentimientos set con_persona_id = pruebas.id_persona('carla@ejemplo.test')$$,
  'ni lo cambia de pareja directo', '42501');
select pruebas.falla($$update public.hab_pareja_consentimientos set revocado_en = null$$, 'ni reactiva una revocación', '42501');
select pruebas.falla($$delete from public.hab_pareja_consentimientos$$, 'ni lo borra directo', '42501');
select pruebas.como_anon();
select pruebas.falla($$select * from public.hab_pareja_consentimientos$$, 'anon no lo lee', '42501');
select pruebas.como_servicio();
select pruebas.ok(pruebas.cuenta($$select * from public.hab_pareja_consentimientos$$) >= 0, 'service_role solo lee (respaldo y mantenimiento)');
select pruebas.falla($$insert into public.hab_pareja_consentimientos (persona_id, permiso, hogar_id, con_persona_id)
  values (pruebas.id_persona('carla@ejemplo.test'), 'bici_salida', 'b0000000-0000-4000-8000-000000000001', pruebas.id_persona('alex@ejemplo.test'))$$,
  'service_role no escribe directo', '42501');
select pruebas.falla($$delete from public.hab_pareja_consentimientos$$, 'ni borra directo', '42501');

-- ---------------------------------------------------------------- parejas que no valen: todas dan 22023 y el mismo mensaje
select pruebas.como('ana@ejemplo.test');
select pruebas.falla($$select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('ana@ejemplo.test'))$$, 'No se concede a una misma', '22023');
select pruebas.falla($$select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('marta@ejemplo.test'))$$, 'ni a la cuenta maestra (no tiene Hábitos)', '22023');
select pruebas.falla($$select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('diana@ejemplo.test'))$$, 'ni a la cuidadora', '22023');
select pruebas.falla($$select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('casa@ejemplo.test'))$$, 'ni a Hogar', '22023');
select pruebas.falla($$select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('elena@ejemplo.test'))$$, 'ni a alguien de otro hogar', '22023');
select pruebas.falla($$select public.hab_pareja_conceder('bici_salida', 'e0000000-0000-4000-8000-000000000001')$$, 'ni a una persona sin cuenta (Papá)', '22023');
select pruebas.falla($$select public.hab_pareja_conceder('bici_salida', gen_random_uuid())$$, 'ni a un id que no existe', '22023');
select pruebas.falla($$select public.hab_pareja_conceder('bici_salida', null)$$, 'ni a nulo', '22023');
select pruebas.falla($$select public.hab_pareja_conceder('ingles', pruebas.id_persona('carla@ejemplo.test'))$$, 'ni un permiso que no existe', '22023');
select pruebas.falla($$select public.hab_pareja_revocar('ingles')$$, 'revocar un permiso que no existe también falla', '22023');
select pruebas.falla($$select public.hab_pareja_rechazar('ingles', pruebas.id_persona('carla@ejemplo.test'))$$, 'rechazar también', '22023');
select pruebas.falla($$select public.hab_pareja_estado('ingles')$$, 'y el estado', '22023');
select pruebas.igual(
  pruebas.mensaje($$select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('elena@ejemplo.test'))$$),
  pruebas.mensaje($$select public.hab_pareja_conceder('bici_salida', gen_random_uuid())$$),
  'El mensaje es el mismo para alguien de otro hogar que para un id inventado: no se sondea quién existe');
select pruebas.igual(pruebas.mensaje($$select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('marta@ejemplo.test'))$$),
  pruebas.mensaje($$select public.hab_pareja_conceder('bici_salida', gen_random_uuid())$$), '… ni quién tiene Hábitos y quién no');
select pruebas.igual(pruebas.estado_de_mi(), 'vigente/pareja=' || pruebas.p('alex@ejemplo.test') || '/concesion=' || pruebas.p('alex@ejemplo.test') || '/ofertas=0',
  'Ninguno de los intentos fallidos tocó el vínculo de Ana con Alex');

-- ---------------------------------------------------------------- quien no tiene Hábitos no hace nada (y anon, menos)
select pruebas.como('marta@ejemplo.test');
select pruebas.falla($$select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('ana@ejemplo.test'))$$, 'La cuenta maestra no concede', '42501');
select pruebas.falla($$select public.hab_pareja_revocar('bici_salida')$$, 'ni revoca', '42501');
select pruebas.falla($$select public.hab_pareja_rechazar('bici_salida', pruebas.id_persona('ana@ejemplo.test'))$$, 'ni rechaza', '42501');
select pruebas.falla($$select public.hab_pareja_estado()$$, 'ni ve el estado', '42501');
select pruebas.falla($$select * from public.hab_pareja_candidatas()$$, 'ni las candidatas', '42501');
select pruebas.ok(public.hab_pareja_actual('bici_salida') is null, 'y hab_pareja_actual no le dice nada');
select pruebas.como('diana@ejemplo.test');
select pruebas.falla($$select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('ana@ejemplo.test'))$$, 'La cuidadora no concede', '42501');
select pruebas.falla($$select public.hab_pareja_estado()$$, 'ni ve el estado', '42501');
select pruebas.como('casa@ejemplo.test');
select pruebas.falla($$select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('ana@ejemplo.test'))$$, 'Hogar (tablet pública) no concede', '42501');
select pruebas.falla($$select * from public.hab_pareja_candidatas()$$, 'ni ve candidatas', '42501');
select pruebas.como('nuevo@ejemplo.test');
select pruebas.falla($$select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('ana@ejemplo.test'))$$, 'Quien aún no tiene hogar tampoco', '42501');
select pruebas.como_anon();
select pruebas.falla($$select public.hab_pareja_conceder('bici_salida', gen_random_uuid())$$, 'anon no ejecuta conceder', '42501');
select pruebas.falla($$select public.hab_pareja_revocar('bici_salida')$$, '… ni revocar', '42501');
select pruebas.falla($$select public.hab_pareja_rechazar('bici_salida', gen_random_uuid())$$, '… ni rechazar', '42501');
select pruebas.falla($$select public.hab_pareja_estado()$$, '… ni el estado', '42501');
select pruebas.falla($$select * from public.hab_pareja_candidatas()$$, '… ni las candidatas', '42501');
select pruebas.falla($$select public.hab_pareja_actual('bici_salida')$$, '… ni hab_pareja_actual', '42501');
-- Los ayudantes con persona ajena no están en la API: serían un sondeo.
select pruebas.como('carla@ejemplo.test');
select pruebas.falla($$select public.hab_pareja_de(pruebas.id_persona('ana@ejemplo.test'), 'bici_salida')$$,
  'Carla no puede preguntar por la pareja de Ana (hab_pareja_de no se ejecuta desde la API)', '42501');
select pruebas.falla($$select public.hab_pareja_cerrar(pruebas.id_persona('ana@ejemplo.test'), pruebas.id_persona('alex@ejemplo.test'), 'bici_salida')$$,
  'ni puede cerrar el vínculo de otras dos personas', '42501');
select pruebas.falla($$select public.hab_bici_salida_compartida_pareja()$$, 'ni llamar al trigger', '42501');
select pruebas.como_postgres();
select pruebas.ok(not has_function_privilege('authenticated', 'public.hab_pareja_de(uuid, text)', 'execute')
  and not has_function_privilege('service_role', 'public.hab_pareja_de(uuid, text)', 'execute')
  and not has_function_privilege('authenticated', 'public.hab_pareja_cerrar(uuid, uuid, text)', 'execute')
  and has_function_privilege('authenticated', 'public.hab_pareja_conceder(text, uuid)', 'execute')
  and has_function_privilege('authenticated', 'public.hab_pareja_actual(text)', 'execute')
  and not has_function_privilege('anon', 'public.hab_pareja_actual(text)', 'execute')
  and not has_function_privilege('anon', 'public.hab_pareja_conceder(text, uuid)', 'execute'),
  'Privilegios de las funciones: los ayudantes no, las seis de la app solo authenticated');
select pruebas.ok(
  (select bool_and(p.prosecdef and exists (select 1 from unnest(p.proconfig) c where c like 'search_path=%'))
     from pg_proc p where p.oid in ('public.hab_pareja_de(uuid, text)'::regprocedure, 'public.hab_pareja_actual(text)'::regprocedure,
       'public.hab_pareja_cerrar(uuid, uuid, text)'::regprocedure, 'public.hab_pareja_conceder(text, uuid)'::regprocedure,
       'public.hab_pareja_revocar(text)'::regprocedure, 'public.hab_pareja_rechazar(text, uuid)'::regprocedure,
       'public.hab_pareja_estado(text)'::regprocedure, 'public.hab_pareja_candidatas()'::regprocedure,
       'public.hab_bici_salida_compartida_pareja()'::regprocedure)),
  'Todas son SECURITY DEFINER con search_path fijo');

-- ---------------------------------------------------------------- rechazar una oferta (y rechazar sin oferta no dice nada)
select pruebas.como('carla@ejemplo.test');
select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('ana@ejemplo.test'));
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.estado_de_mi(), 'vigente/pareja=' || pruebas.p('alex@ejemplo.test') || '/concesion=' || pruebas.p('alex@ejemplo.test') || '/ofertas=1',
  'Carla le ofrece a Ana: Ana ve una oferta y su vínculo con Alex sigue vigente');
select public.hab_pareja_rechazar('bici_salida', pruebas.id_persona('carla@ejemplo.test'));
select pruebas.igual(pruebas.estado_de_mi(), 'vigente/pareja=' || pruebas.p('alex@ejemplo.test') || '/concesion=' || pruebas.p('alex@ejemplo.test') || '/ofertas=0',
  'Ana rechaza la oferta de Carla: ya no hay oferta y el vínculo con Alex sigue');
select pruebas.como('carla@ejemplo.test');
select pruebas.igual(pruebas.estado_de_mi(), 'no vigente/pareja=nadie/concesion=nadie/ofertas=0', 'Carla ve su concesión cerrada');
select pruebas.como('alex@ejemplo.test');
select public.hab_pareja_rechazar('bici_salida', pruebas.id_persona('carla@ejemplo.test'));
select public.hab_pareja_rechazar('bici_salida', pruebas.id_persona('elena@ejemplo.test'));
select public.hab_pareja_rechazar('bici_salida', gen_random_uuid());
select public.hab_pareja_rechazar('bici_salida', null);
select public.hab_pareja_rechazar('bici_salida', pruebas.id_persona('alex@ejemplo.test'));
select pruebas.igual(pruebas.estado_de_mi(), 'vigente/pareja=' || pruebas.p('ana@ejemplo.test') || '/concesion=' || pruebas.p('ana@ejemplo.test') || '/ofertas=0',
  'Rechazar a quien no ofreció nada (otro hogar, un id, nulo o uno mismo) no da error ni toca el vínculo de Alex');

-- ---------------------------------------------------------------- cambiar de pareja cierra el vínculo anterior
select pruebas.como('ana@ejemplo.test');
select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('carla@ejemplo.test'));
select pruebas.igual(pruebas.estado_de_mi(), 'no vigente/pareja=nadie/concesion=' || pruebas.p('carla@ejemplo.test') || '/ofertas=0',
  'Ana concede a Carla: el vínculo con Alex se cierra y el nuevo espera a Carla');
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.estado_de_mi(), 'no vigente/pareja=nadie/concesion=nadie/ofertas=0',
  'Alex queda sin vínculo, con su concesión revocada y sin oferta pendiente (la de Ana ya apunta a Carla)');
select pruebas.como('carla@ejemplo.test');
select pruebas.igual(pruebas.estado_de_mi(), 'no vigente/pareja=nadie/concesion=nadie/ofertas=1', 'Carla recibe la oferta de Ana');
select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('ana@ejemplo.test'));
select pruebas.igual(pruebas.estado_de_mi(), 'vigente/pareja=' || pruebas.p('ana@ejemplo.test') || '/concesion=' || pruebas.p('ana@ejemplo.test') || '/ofertas=0',
  'Carla acepta: Ana y Carla son pareja vigente');
select pruebas.como('alex@ejemplo.test');
select pruebas.ok(public.hab_pareja_actual('bici_salida') is null, 'Alex ya no es pareja de Ana');
-- Una oferta vieja no se reactiva sola: Alex vuelve a conceder a Ana, pero Ana ya no le concedió a él.
select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('ana@ejemplo.test'));
select pruebas.igual(pruebas.estado_de_mi(), 'no vigente/pareja=nadie/concesion=' || pruebas.p('ana@ejemplo.test') || '/ofertas=0',
  'Alex vuelve a concederle a Ana, pero no hay vínculo: Ana ya está con Carla');
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.estado_de_mi(), 'vigente/pareja=' || pruebas.p('carla@ejemplo.test') || '/concesion=' || pruebas.p('carla@ejemplo.test') || '/ofertas=1',
  'Ana sigue con Carla y ve la oferta de Alex como pendiente');

-- ---------------------------------------------------------------- revocar: cualquiera lo cierra para las dos; volver exige otro sí de las dos
select pruebas.como('carla@ejemplo.test');
select public.hab_pareja_revocar('bici_salida');
select pruebas.igual(pruebas.estado_de_mi(), 'no vigente/pareja=nadie/concesion=nadie/ofertas=0', 'Carla revoca: queda sin vínculo');
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.estado_de_mi(), 'no vigente/pareja=nadie/concesion=nadie/ofertas=1',
  'Ana también (se cierra para las dos); le queda la oferta pendiente de Alex');
select pruebas.ok(public.hab_pareja_actual('bici_salida') is null, 'hab_pareja_actual de Ana: nadie');
select public.hab_pareja_revocar('bici_salida');
select public.hab_pareja_revocar('bici_salida');
select pruebas.como('alex@ejemplo.test');
select public.hab_pareja_revocar('bici_salida');
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.estado_de_mi(), 'no vigente/pareja=nadie/concesion=nadie/ofertas=0',
  'Revocar dos veces, o sin consentimiento, no da error (idempotente); y al revocar Alex se cerró también su oferta pendiente');
-- Una persona que revoca no deja reactivar lo viejo: para volver, las dos conceden otra vez.
select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('carla@ejemplo.test'));
select pruebas.igual(pruebas.estado_de_mi(), 'no vigente/pareja=nadie/concesion=' || pruebas.p('carla@ejemplo.test') || '/ofertas=0',
  'Ana concede a Carla otra vez: sigue sin vínculo hasta que Carla vuelva a aceptar (su sí anterior ya se cerró)');
select pruebas.como('carla@ejemplo.test');
select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('ana@ejemplo.test'));
select pruebas.igual(pruebas.estado_de_mi(), 'vigente/pareja=' || pruebas.p('ana@ejemplo.test') || '/concesion=' || pruebas.p('ana@ejemplo.test') || '/ofertas=0',
  'Con el sí de las dos otra vez, vuelve a ser vigente');

-- ---------------------------------------------------------------- la baja y el cambio de rol cortan el vínculo (sin avisar)
select pruebas.como_postgres();
update public.membresias set activa = false, hasta = now() where persona_id = pruebas.id_persona('carla@ejemplo.test');
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(pruebas.estado_de_mi(), 'no vigente/pareja=nadie/concesion=' || pruebas.p('carla@ejemplo.test') || '/ofertas=0',
  'Si Carla se da de baja, Ana ya no tiene pareja vigente (su concesión queda esperando)');
select pruebas.ok(public.hab_pareja_actual('bici_salida') is null, 'hab_pareja_actual de Ana: nadie');
select pruebas.como('carla@ejemplo.test');
select pruebas.falla($$select public.hab_pareja_estado()$$, 'Carla, de baja, ya no usa nada', '42501');
select pruebas.ok(public.hab_pareja_actual('bici_salida') is null, 'y hab_pareja_actual no le dice nada');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_pareja_consentimientos$$), 0, '… ni lee su consentimiento');
select pruebas.como_postgres();
update public.membresias set activa = true, hasta = null where persona_id = pruebas.id_persona('carla@ejemplo.test');
update public.membresias set rol = 'cuidador' where persona_id = pruebas.id_persona('carla@ejemplo.test');
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(public.hab_pareja_actual('bici_salida') is null, 'Si Carla pasa a cuidadora (sin Hábitos), Ana no tiene pareja vigente');
select pruebas.como('carla@ejemplo.test');
select pruebas.falla($$select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('ana@ejemplo.test'))$$, 'y Carla ya no puede conceder', '42501');
select pruebas.como_postgres();
update public.membresias set rol = 'familiar' where persona_id = pruebas.id_persona('carla@ejemplo.test');
select pruebas.como('ana@ejemplo.test');
select pruebas.igual(public.hab_pareja_actual('bici_salida'), pruebas.id_persona('carla@ejemplo.test'),
  'Si Carla vuelve a tener Hábitos en el hogar y nadie retiró el consentimiento, el vínculo (que nunca se revocó) sigue siendo vigente');
select public.hab_pareja_revocar('bici_salida');

-- ---------------------------------------------------------------- otro hogar: su propio mundo
select pruebas.como('elena@ejemplo.test');
select pruebas.falla($$select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('ana@ejemplo.test'))$$, 'Elena no concede a nadie de otro hogar', '22023');
select pruebas.igual(pruebas.estado_de_mi(), 'no vigente/pareja=nadie/concesion=nadie/ofertas=0', 'Su estado es el vacío de siempre');
select pruebas.igual(pruebas.cuenta($$select * from public.hab_pareja_consentimientos$$), 0, 'y no ve ningún consentimiento ajeno');

-- ---------------------------------------------------------------- forma de la tabla (se prueba como postgres: sin las reglas)
select pruebas.como_postgres();
select pruebas.falla($$insert into public.hab_pareja_consentimientos (persona_id, permiso, hogar_id, con_persona_id)
  values (pruebas.id_persona('ana@ejemplo.test'), 'bici_salida', 'b0000000-0000-4000-8000-000000000001', pruebas.id_persona('ana@ejemplo.test'))$$,
  'Nadie se concede a sí mismo (23514)', '23514');
select pruebas.falla($$insert into public.hab_pareja_consentimientos (persona_id, permiso, hogar_id, con_persona_id)
  values (pruebas.id_persona('alex@ejemplo.test'), 'ingles', 'b0000000-0000-4000-8000-000000000001', pruebas.id_persona('ana@ejemplo.test'))$$,
  'El permiso es del catálogo (23514)', '23514');
select pruebas.falla($$update public.hab_pareja_consentimientos set revocado_en = concedido_en - interval '1 second'
  where persona_id = pruebas.id_persona('ana@ejemplo.test')$$, 'Una revocación no es anterior a la concesión (23514)', '23514');
select pruebas.falla($$insert into public.hab_pareja_consentimientos (persona_id, permiso, hogar_id, con_persona_id)
  values (pruebas.id_persona('ana@ejemplo.test'), 'bici_salida', 'b0000000-0000-4000-8000-000000000001', pruebas.id_persona('carla@ejemplo.test'))$$,
  'Una persona tiene una sola fila por permiso (23505)', '23505');
select pruebas.igual((select string_agg(column_name, ',' order by column_name collate "C") from information_schema.columns
  where table_schema = 'public' and table_name = 'hab_pareja_consentimientos'),
  'con_persona_id,concedido_en,hogar_id,permiso,persona_id,revocado_en', 'hab_pareja_consentimientos: solo quién, a quién, qué permiso y las dos fechas');

-- ---------------------------------------------------------------- las dos filas deben ser del mismo hogar
select pruebas.como('ana@ejemplo.test');
select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('alex@ejemplo.test'));
select pruebas.como('alex@ejemplo.test');
select public.hab_pareja_conceder('bici_salida', pruebas.id_persona('ana@ejemplo.test'));
select pruebas.ok(public.hab_pareja_actual('bici_salida') is not null, 'Ana y Alex vuelven a ser pareja vigente (control)');
select pruebas.como_postgres();
insert into public.membresias (hogar_id, persona_id, rol)
  select 'b0000000-0000-4000-8000-000000000002', pruebas.id_persona(c), 'coadministrador' from unnest(array['ana@ejemplo.test', 'alex@ejemplo.test']) c;
update public.hab_pareja_consentimientos set hogar_id = 'b0000000-0000-4000-8000-000000000002' where persona_id = pruebas.id_persona('alex@ejemplo.test');
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(public.hab_pareja_actual('bici_salida') is null,
  'Si las dos filas dicen hogares distintos (aunque las dos personas estén en ambos), no hay vínculo vigente');
select pruebas.como_postgres();
update public.hab_pareja_consentimientos set hogar_id = 'b0000000-0000-4000-8000-000000000001' where persona_id = pruebas.id_persona('alex@ejemplo.test');
select pruebas.como('ana@ejemplo.test');
select public.hab_pareja_revocar('bici_salida');

-- ---------------------------------------------------------------- constancias sin contenido, solo para quien las hizo
select pruebas.igual((select count(*)::int from public.bitacora where accion in ('habitos.pareja_conceder', 'habitos.pareja_revocar')
  and persona_id = pruebas.id_persona('ana@ejemplo.test')), 2, 'Ana dejó sus constancias (conceder y revocar; una por acción y minuto)');
select pruebas.igual((select count(*)::int from public.bitacora where accion like 'habitos.pareja%' and (detalle::text <> '{}' or tabla is not null or registro_id is not null)),
  0, 'Ninguna constancia lleva contenido: ni tabla, ni registro, ni detalle (no dicen con quién)');
select pruebas.como('ana@ejemplo.test');
select pruebas.ok(pruebas.cuenta($$select * from public.bitacora where accion like 'habitos.pareja%'$$) >= 1, 'Ana ve las suyas');
select pruebas.como('alex@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.bitacora where accion like 'habitos.pareja%' and persona_id = pruebas.id_persona('ana@ejemplo.test')$$), 0,
  'Alex no ve las de Ana');
select pruebas.como('marta@ejemplo.test');
select pruebas.igual(pruebas.cuenta($$select * from public.bitacora where accion like 'habitos.%'$$), 0, 'La cuenta maestra no ve ninguna entrada habitos.*');

rollback;
