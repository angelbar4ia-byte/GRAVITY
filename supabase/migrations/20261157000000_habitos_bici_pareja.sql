-- =============================================================================
-- GRAVITY · Fase 8 · Hábitos · Bicicleta: modo pareja o equipo (la salida planeada, y solo eso)
-- =============================================================================
-- Decisión del dueño del 25/nov/2026, confirmada el 8/dic/2026 (docs/specs/fase-8-habitos-bicicleta.md, sección 16,
-- punto 1; 7.4 «Pareja y consentimiento»; 18, propuesta B5): si sale en bicicleta con su pareja, la SALIDA PLANEADA
-- (día, hora y duración prevista) se comparte SOLO en modo pareja o equipo; si sale solo, se queda para él. NUNCA se
-- comparte ruta, ubicación, distancia, desnivel, bicicleta ni contacto. El consentimiento es explícito, de cada
-- persona y revocable.
--
-- ACTUALIZA LA REGLA 109 DE LA FASE 3 (docs/specs/fase-3-habitos.md). Hasta hoy la regla 109 decía: «Pareja: no se
-- comparte nada» (el dueño no ve lo de la pareja ni al revés; Hábitos es personal, D13 y D21). Desde esta migración
-- hay UNA excepción, estrecha, explícita y revocable:
--   · Solo la salida planeada de la bicicleta (tabla hab_bici_salida_compartida: fecha, hora de inicio, duración
--     prevista), y solo entre DOS personas del mismo hogar que AMBAS lo aceptaron (hab_pareja_consentimientos).
--   · Todo lo demás de Hábitos sigue siendo personal: las salidas hechas (hab_bici_salidas), las bicicletas, el
--     perfil, el odómetro, el gimnasio, lo espiritual, lo sensible, la música. Un permiso nuevo requeriría una
--     migración nueva con su propio permiso en hab_pareja_consentimientos.
--   · Siguen fuera de toda lectura: la cuenta maestra, el cuidador, Hogar (casa), el dueño del hogar si no es la
--     pareja, otro hogar, anon y quien se dio de baja.
-- La regla 109 de la especificación debe leerse con este comentario y el README (sección «Modo pareja o equipo»).
--
-- Cómo modela el repositorio la pareja. NO existe una relación de pareja entre personas: «Pareja» es el rol
-- coadministrador (D5) y solo describe permisos, no un vínculo con una persona concreta. Cuidados tiene
-- cui_consentimientos (hogar, persona, concedido), pero es de otro módulo y otra autoridad (cuidados.* por
-- persona bajo cuidado). La especificación de inglés (fase-8-habitos-pareja-y-correccion.md, 3.4 y 8.3) pide un
-- consentimiento «con tabla propia, como hecho con fecha». Aquí se crea la mínima:
--
--   hab_pareja_consentimientos (persona_id, permiso) -> con_persona_id, concedido_en, revocado_en
--     Una fila por persona y permiso: «yo le concedo a ESTA persona». Hay vínculo vigente solo si LAS DOS filas se
--     apuntan una a la otra, ninguna está revocada y las dos personas siguen con Hábitos en el mismo hogar
--     (hab_pareja_de). Una persona tiene a lo más una pareja por permiso. Lo concede cada quien por separado
--     (hab_pareja_conceder); el consentimiento de una sola parte no abre nada. Cualquiera lo cierra con
--     hab_pareja_revocar o rechazando la oferta (hab_pareja_rechazar): el vínculo termina para las dos (las dos
--     filas quedan revocadas) y SE BORRA lo compartido de las dos. Volver a compartir exige que las dos acepten otra
--     vez. El permiso hoy es uno solo, «bici_salida»; el campo existe para que el modo pareja de inglés (P-A, P-B,
--     P-C) o el devocional usen la misma tabla con una migración nueva, sin tocar esta.
--
--   hab_bici_salida_compartida (persona_id, fecha) -> inicio, duracion_prevista_min, pareja_persona_id
--     La salida planeada que UNA persona le muestra a su pareja. Solo esas columnas (más hogar y las horas del
--     servidor). Escribe solo la dueña de la fila y solo con vínculo vigente; la lee ella y su pareja y nadie más.
--     El servidor pone persona_id, hogar_id y pareja_persona_id (la app no los manda). Si el vínculo se cierra, se
--     borra. La baja con borrado a los 90 días (D21) y «Mis datos» (alcances bicicleta y todo) también la borran.
--
-- Qué NO cambia: la regla de que todo lo de Hábitos es de UNA persona (RLS persona_id = persona_actual()). Esta
-- tabla es la única de hab_* cuya lectura incluye a otra persona, y solo a la pareja con consentimiento de ambos.
--
-- Migración nueva (hacia adelante): no edita ninguna anterior. Redefine hab_borrar_datos_de, hab_borrar_mis_datos
-- (solo su comentario), hab_cuota_filas y hab_limpiar conservando todo lo anterior. PostgreSQL 15 o superior.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Tablas
-- -----------------------------------------------------------------------------
create table public.hab_pareja_consentimientos (
  persona_id     uuid not null references public.personas (id),
  permiso        text not null check (permiso in ('bici_salida')),
  hogar_id       uuid not null references public.hogares (id),
  con_persona_id uuid not null references public.personas (id),
  concedido_en   timestamptz not null default now(),
  revocado_en    timestamptz,
  primary key (persona_id, permiso),
  constraint hab_pareja_consentimientos_otra_persona check (con_persona_id <> persona_id),
  constraint hab_pareja_consentimientos_revocacion check (revocado_en is null or revocado_en >= concedido_en)
);
comment on table public.hab_pareja_consentimientos is
  'Consentimiento de cada persona a compartir UN permiso con UNA pareja (hoy solo bici_salida: la salida planeada). '
  'Una fila por persona y permiso: concedido_en y revocado_en como hechos con fecha. Hay vínculo vigente solo si las '
  'dos filas se apuntan, ninguna está revocada y las dos personas tienen Hábitos en el mismo hogar (hab_pareja_de). '
  'Solo se escribe con hab_pareja_conceder, hab_pareja_revocar y hab_pareja_rechazar; cada quien lee solo la suya.';
create index hab_pareja_consentimientos_con_idx on public.hab_pareja_consentimientos (con_persona_id, permiso);

-- La salida planeada que se comparte con la pareja. Clave natural (persona, día): una por día. SIN ruta, lugar,
-- distancia, desnivel, bicicleta ni contacto: ninguna llave a hab_bici_salidas, hab_bici_bicicletas ni hab_bloques.
create table public.hab_bici_salida_compartida (
  persona_id            uuid not null references public.personas (id),
  hogar_id              uuid not null references public.hogares (id),
  fecha                 date not null,
  inicio                time not null,
  duracion_prevista_min smallint not null check (duracion_prevista_min between 30 and 720),
  pareja_persona_id     uuid not null references public.personas (id),
  modificado_en         timestamptz not null,
  actualizado_en        timestamptz not null default now(),
  primary key (persona_id, fecha),
  constraint hab_bici_salida_compartida_otra_persona check (pareja_persona_id <> persona_id)
);
comment on table public.hab_bici_salida_compartida is
  'Salida planeada en bicicleta que una persona comparte con su pareja (modo pareja o equipo): día, hora de inicio y '
  'duración prevista. NADA de ruta, lugar, distancia, desnivel, bicicleta ni contacto. La escribe solo su dueña, con '
  'vínculo vigente (hab_pareja_consentimientos de las dos); la leen ella y su pareja. pareja_persona_id lo pone el '
  'servidor. Se borra al cerrar el vínculo, con «Mis datos» y a los 30 días de pasada la fecha.';
create index hab_bici_salida_compartida_pareja_idx on public.hab_bici_salida_compartida (pareja_persona_id, fecha);

-- -----------------------------------------------------------------------------
-- 2. Quién es la pareja vigente (ayudantes; ninguno recibe una persona ajena desde la API)
-- -----------------------------------------------------------------------------
-- Interno (sin EXECUTE para la API): la pareja VIGENTE de una persona para un permiso, o nulo. Vigente = las dos filas
-- se apuntan, ninguna revocada, mismo hogar y las dos con Hábitos en él (rol con Hábitos, membresía vigente, no cuenta
-- maestra sin ser dueña).
create function public.hab_pareja_de(p_persona_id uuid, p_permiso text)
returns uuid
language sql stable security definer
set search_path = ''
as $$
  select a.con_persona_id
    from public.hab_pareja_consentimientos a
    join public.hab_pareja_consentimientos b
      on b.persona_id = a.con_persona_id and b.permiso = a.permiso and b.con_persona_id = a.persona_id
   where a.persona_id = p_persona_id and a.permiso = p_permiso
     and a.revocado_en is null and b.revocado_en is null
     and a.hogar_id = b.hogar_id
     and public.hab_miembro_activo(a.hogar_id, a.persona_id)
     and public.hab_miembro_activo(a.hogar_id, b.persona_id)
$$;
comment on function public.hab_pareja_de(uuid, text) is
  'Interno. Pareja vigente de una persona para un permiso (las dos lo aceptaron, ninguna revocó, las dos con Hábitos en el '
  'mismo hogar) o nulo. La API no lo ejecuta: preguntar por una persona ajena sería un sondeo.';

-- Para la API y las reglas (RLS): la pareja vigente de QUIEN HACE LA CONSULTA. No acepta persona: solo contesta por la
-- propia sesión, así que no sirve para sondear a nadie.
create function public.hab_pareja_actual(p_permiso text)
returns uuid
language sql stable security definer
set search_path = ''
as $$
  select public.hab_pareja_de(public.persona_actual(), p_permiso)
$$;
comment on function public.hab_pareja_actual(text) is
  'La pareja vigente (las dos aceptaron y siguen con Hábitos) de quien consulta para ese permiso, o nulo. Solo contesta por la sesión.';

-- Interno: cierra el vínculo entre dos personas para un permiso. Revoca las dos filas (las que estén vigentes) y BORRA lo
-- compartido de ambas. Si el vínculo no existía, no hace nada (idempotente). Los llamantes (revocar, rechazar, cambiar
-- de pareja) solo lo usan con la propia sesión como una de las dos.
create function public.hab_pareja_cerrar(p_a uuid, p_b uuid, p_permiso text)
returns void
language plpgsql volatile security definer
set search_path = ''
as $$
begin
  update public.hab_pareja_consentimientos c set revocado_en = greatest(now(), c.concedido_en)
   where c.permiso = p_permiso and c.revocado_en is null
     and ((c.persona_id = p_a and c.con_persona_id = p_b) or (c.persona_id = p_b and c.con_persona_id = p_a));
  if p_permiso = 'bici_salida' then
    delete from public.hab_bici_salida_compartida s
     where (s.persona_id = p_a and s.pareja_persona_id = p_b) or (s.persona_id = p_b and s.pareja_persona_id = p_a);
  end if;
end
$$;
comment on function public.hab_pareja_cerrar(uuid, uuid, text) is
  'Interno. Cierra el vínculo: revoca las dos filas y borra lo compartido de las dos personas. Idempotente.';

-- -----------------------------------------------------------------------------
-- 3. Reglas (RLS) y triggers
-- -----------------------------------------------------------------------------
alter table public.hab_pareja_consentimientos enable row level security;
-- Cada quien lee SOLO su fila. Las ofertas de otros llegan por hab_pareja_estado. Nadie escribe directo: no hay política
-- ni privilegio de escritura (lo hacen las funciones de la sección 4).
create policy hab_pareja_consentimientos_leer on public.hab_pareja_consentimientos for select to authenticated
  using (persona_id = (select public.persona_actual()) and public.hab_activa(hogar_id));

alter table public.hab_bici_salida_compartida enable row level security;
-- hab_propio (20261105) pone persona, hogar y actualizado_en y aplica el último gana.
create trigger hab_a_propio before insert or update on public.hab_bici_salida_compartida
  for each row execute function public.hab_propio();

-- Pone la pareja (la persona NO la manda) y exige el vínculo vigente. SECURITY DEFINER para llamar a hab_pareja_de sin
-- darle EXECUTE a la API. 55000 = «falta el consentimiento de los dos»: no es un problema de permisos de rol (42501),
-- así que la app puede decir «activa el modo pareja» en lugar de «sin permiso».
create function public.hab_bici_salida_compartida_pareja()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
begin
  new.pareja_persona_id := public.hab_pareja_de(new.persona_id, 'bici_salida');
  if new.pareja_persona_id is null then
    raise exception using errcode = '55000',
      message = 'Falta el consentimiento de los dos para compartir tu salida con tu pareja.',
      hint = 'Cada quien lo acepta por separado y cualquiera lo puede retirar.';
  end if;
  return new;
end
$$;
comment on function public.hab_bici_salida_compartida_pareja() is
  'Trigger de hab_bici_salida_compartida: pone pareja_persona_id con el vínculo vigente; sin él, 55000.';
create trigger hab_b_pareja before insert or update on public.hab_bici_salida_compartida
  for each row execute function public.hab_bici_salida_compartida_pareja();

-- Lectura: la dueña de la fila y su pareja vigente, y solo con el vínculo vigente. Una fila cuyo vínculo ya no existe
-- (la pareja se dio de baja, cambió de rol o de pareja) no la ve nadie.
create policy hab_bici_salida_compartida_leer on public.hab_bici_salida_compartida for select to authenticated
  using (public.hab_activa(hogar_id)
         and ((persona_id = (select public.persona_actual())
               and pareja_persona_id = (select public.hab_pareja_actual('bici_salida')))
           or (persona_id = (select public.hab_pareja_actual('bici_salida'))
               and pareja_persona_id = (select public.persona_actual()))));
-- Escritura: solo la dueña de la fila y solo con vínculo vigente (pareja_persona_id ya la puso el trigger).
create policy hab_bici_salida_compartida_agregar on public.hab_bici_salida_compartida for insert to authenticated
  with check (persona_id = (select public.persona_actual()) and public.hab_activa(hogar_id)
              and pareja_persona_id = (select public.hab_pareja_actual('bici_salida')));
create policy hab_bici_salida_compartida_editar on public.hab_bici_salida_compartida for update to authenticated
  using (persona_id = (select public.persona_actual()) and public.hab_activa(hogar_id)
         and pareja_persona_id = (select public.hab_pareja_actual('bici_salida')))
  with check (persona_id = (select public.persona_actual()) and public.hab_activa(hogar_id)
              and pareja_persona_id = (select public.hab_pareja_actual('bici_salida')));
-- Borrar: solo la dueña, siempre (retirar lo suyo no depende del vínculo).
create policy hab_bici_salida_compartida_borrar on public.hab_bici_salida_compartida for delete to authenticated
  using (persona_id = (select public.persona_actual()) and public.hab_activa(hogar_id));

create trigger hab_z_cuota after insert on public.hab_bici_salida_compartida referencing new table as nuevas
  for each statement execute function public.hab_cuota_filas();

-- -----------------------------------------------------------------------------
-- 4. Funciones para la app: conceder, revocar, rechazar, estado y candidatas
-- -----------------------------------------------------------------------------
-- 22023 para cualquier pareja que no sea válida (misma persona, otro hogar, sin Hábitos, inexistente): el mismo mensaje
-- no deja distinguir un caso de otro (no se sondea a quien no es del hogar).
create function public.hab_pareja_conceder(p_permiso text, p_con_persona uuid)
returns void
language plpgsql volatile security definer
set search_path = ''
as $$
declare
  v_yo    uuid := public.persona_actual();
  v_hogar uuid := public.hab_exigir_activa();
  v_ant   public.hab_pareja_consentimientos;
begin
  if p_permiso is distinct from 'bici_salida' then
    raise exception using errcode = '22023', message = 'El permiso es bici_salida.';
  end if;
  if p_con_persona is null or p_con_persona = v_yo or not public.hab_miembro_activo(v_hogar, p_con_persona) then
    raise exception using errcode = '22023', message = 'Esa persona no puede ser tu pareja en Hábitos.';
  end if;
  select * into v_ant from public.hab_pareja_consentimientos c where c.persona_id = v_yo and c.permiso = p_permiso;
  if found and v_ant.revocado_en is null and v_ant.con_persona_id = p_con_persona and v_ant.hogar_id = v_hogar then
    return;  -- ya lo había concedido a esa persona: no cambia nada (idempotente)
  end if;
  -- Cambiar de pareja cierra el vínculo anterior (las dos filas) y lo compartido; un consentimiento nuevo siempre parte
  -- de cero: no quedan filas mías de un vínculo anterior ni «oferta vieja» de la otra persona que se active sola.
  if found and v_ant.revocado_en is null then
    perform public.hab_pareja_cerrar(v_yo, v_ant.con_persona_id, p_permiso);
  end if;
  delete from public.hab_bici_salida_compartida where persona_id = v_yo;
  insert into public.hab_pareja_consentimientos as c (persona_id, permiso, hogar_id, con_persona_id, concedido_en, revocado_en)
  values (v_yo, p_permiso, v_hogar, p_con_persona, now(), null)
  on conflict (persona_id, permiso) do update
    set hogar_id = excluded.hogar_id, con_persona_id = excluded.con_persona_id,
        concedido_en = excluded.concedido_en, revocado_en = null;
  perform public.hab_nota('habitos.pareja_conceder');
end
$$;
comment on function public.hab_pareja_conceder(text, uuid) is
  'Concedo mi permiso a una persona del hogar con Hábitos. Solo abre algo cuando ella también me lo concede. Repetir lo '
  'mismo no hace nada; conceder a otra persona cierra el vínculo anterior. 22023: permiso o pareja inválidos; 42501: sin Hábitos.';

-- Retiro mi consentimiento: el vínculo se acaba para las dos y se borra lo compartido de las dos. Sin consentimiento, no hace nada.
create function public.hab_pareja_revocar(p_permiso text)
returns void
language plpgsql volatile security definer
set search_path = ''
as $$
declare
  v_yo  uuid := public.persona_actual();
  v_con uuid;
begin
  perform public.hab_exigir_activa();
  if p_permiso is distinct from 'bici_salida' then
    raise exception using errcode = '22023', message = 'El permiso es bici_salida.';
  end if;
  select c.con_persona_id into v_con from public.hab_pareja_consentimientos c
   where c.persona_id = v_yo and c.permiso = p_permiso;
  if v_con is not null then
    perform public.hab_pareja_cerrar(v_yo, v_con, p_permiso);
  end if;
  delete from public.hab_bici_salida_compartida where persona_id = v_yo;   -- por si quedara algo suelto
  perform public.hab_nota('habitos.pareja_revocar');
end
$$;
comment on function public.hab_pareja_revocar(text) is
  'Retiro mi consentimiento: el vínculo se cierra para las dos personas y se borra lo compartido de las dos. Idempotente.';

-- Rechazo la oferta de otra persona (ella me concedió y yo no quiero): se cierra y se borra lo compartido. No hace nada si no había oferta.
create function public.hab_pareja_rechazar(p_permiso text, p_de_persona uuid)
returns void
language plpgsql volatile security definer
set search_path = ''
as $$
declare
  v_yo uuid := public.persona_actual();
begin
  perform public.hab_exigir_activa();
  if p_permiso is distinct from 'bici_salida' then
    raise exception using errcode = '22023', message = 'El permiso es bici_salida.';
  end if;
  if p_de_persona is not null and p_de_persona <> v_yo then
    perform public.hab_pareja_cerrar(v_yo, p_de_persona, p_permiso);
  end if;
  perform public.hab_nota('habitos.pareja_revocar');
end
$$;
comment on function public.hab_pareja_rechazar(text, uuid) is
  'Rechazo la oferta de otra persona (o corto el vínculo con ella): se cierra para las dos y se borra lo compartido. No sondea: sin oferta, no hace nada.';

-- Estado para las pantallas: lo mío y lo que me ofrecieron, nunca lo de un tercero.
--   vigente: las dos aceptaron y siguen con Hábitos.   pareja: quién es, solo si vigente.
--   mi_concesion: a quién se lo concedí (vigente o esperando que acepte).   ofertas: quienes me lo concedieron y aún no es mi pareja.
create function public.hab_pareja_estado(p_permiso text default 'bici_salida')
returns jsonb
language plpgsql stable security definer
set search_path = ''
as $$
declare
  v_yo      uuid := public.persona_actual();
  v_hogar   uuid := public.hab_exigir_activa();
  v_mia     public.hab_pareja_consentimientos;
  v_pareja  uuid;
  v_ofertas jsonb;
begin
  if p_permiso is distinct from 'bici_salida' then
    raise exception using errcode = '22023', message = 'El permiso es bici_salida.';
  end if;
  select * into v_mia from public.hab_pareja_consentimientos c where c.persona_id = v_yo and c.permiso = p_permiso;
  v_pareja := public.hab_pareja_de(v_yo, p_permiso);
  select coalesce(jsonb_agg(jsonb_build_object('persona_id', c.persona_id, 'nombre', p.nombre_visible, 'desde', c.concedido_en)
                            order by c.concedido_en, c.persona_id), '[]'::jsonb)
    into v_ofertas
    from public.hab_pareja_consentimientos c
    join public.personas p on p.id = c.persona_id
   where c.permiso = p_permiso and c.con_persona_id = v_yo and c.revocado_en is null and c.hogar_id = v_hogar
     and public.hab_miembro_activo(v_hogar, c.persona_id)
     and c.persona_id is distinct from v_pareja;
  return jsonb_build_object(
    'permiso', p_permiso,
    'vigente', v_pareja is not null,
    'pareja', case when v_pareja is null then null
                   else (select jsonb_build_object('persona_id', p.id, 'nombre', p.nombre_visible) from public.personas p where p.id = v_pareja) end,
    'mi_concesion', case when v_mia.persona_id is null or v_mia.revocado_en is not null then null
                         else (select jsonb_build_object('persona_id', p.id, 'nombre', p.nombre_visible, 'desde', v_mia.concedido_en)
                                 from public.personas p where p.id = v_mia.con_persona_id) end,
    'ofertas', v_ofertas);
end
$$;
comment on function public.hab_pareja_estado(text) is
  'Mi estado del permiso: vigente, pareja (si vigente), mi_concesion (a quién se lo concedí, vigente o esperando) y ofertas '
  '(quienes me lo concedieron y aún no son mi pareja). Solo lo mío: nada de terceros.';

-- Quiénes pueden ser mi pareja: las demás personas del hogar con Hábitos (nada de cuenta maestra, cuidador ni Hogar).
create function public.hab_pareja_candidatas()
returns table (persona_id uuid, nombre text)
language plpgsql stable security definer
set search_path = ''
as $$
declare
  v_yo    uuid := public.persona_actual();
  v_hogar uuid := public.hab_exigir_activa();
begin
  return query
    select m.persona_id, p.nombre_visible
      from public.membresias m
      join public.personas p on p.id = m.persona_id
     where m.hogar_id = v_hogar and m.persona_id <> v_yo and public.hab_miembro_activo(v_hogar, m.persona_id)
     group by m.persona_id, p.nombre_visible
     order by p.nombre_visible, m.persona_id;
end
$$;
comment on function public.hab_pareja_candidatas() is
  'Las demás personas del hogar con Hábitos (candidatas a pareja): persona y nombre visible. No incluye a la cuenta maestra, el cuidador ni Hogar.';

-- -----------------------------------------------------------------------------
-- 5. Cuota de filas: la salida compartida, 400 por persona (una por día; se limpia sola a los 30 días)
-- -----------------------------------------------------------------------------
-- Una tabla sin tope falla CERRADO. Se conservan todos los topes anteriores.
create or replace function public.hab_cuota_filas()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
declare
  v_persona uuid;
  v_tope    integer := case tg_table_name
    when 'hab_objetivos' then 2000 when 'hab_bloques' then 5000 when 'hab_registros' then 20000
    when 'hab_pausas' then 500 when 'hab_planes_lectura' then 100 when 'hab_plan_dias' then 40000
    when 'hab_lecturas' then 20000 when 'hab_marcas_biblia' then 20000 when 'hab_revisiones' then 600
    when 'hab_ent_sesiones' then 3000 when 'hab_ent_series' then 60000 when 'hab_ent_inventario' then 200
    when 'hab_ent_bandas' then 50 when 'hab_ent_plan_dias' then 7 when 'hab_ent_perfil' then 1
    when 'hab_bici_salidas' then 1500 when 'hab_bici_mantenimientos' then 2000 when 'hab_bici_bicicletas' then 20
    when 'hab_bici_perfil' then 1 when 'hab_musica_listas' then 100
    when 'hab_bici_salida_compartida' then 400 end;
  v_n       bigint;
begin
  if v_tope is null then
    raise exception using errcode = '55000',
      message = format('La tabla %s no tiene tope de filas en hab_cuota_filas.', tg_table_name);
  end if;
  for v_persona in select distinct n.persona_id from nuevas n loop
    execute format('select count(*) from public.%I where persona_id = $1', tg_table_name) into v_n using v_persona;
    if v_n > v_tope then
      raise exception using errcode = '54000',
        message = format('Se llegó al tope de %s filas en %s.', v_tope, tg_table_name),
        hint = 'Archiva o borra lo que ya no uses.';
    end if;
  end loop;
  return null;
end
$$;

-- -----------------------------------------------------------------------------
-- 6. Borrar mis datos y la baja (D21)
-- -----------------------------------------------------------------------------
-- Alcance bicicleta: borra además lo que ESA persona compartió (hab_bici_salida_compartida); su consentimiento no se
-- toca (es un permiso, se retira con hab_pareja_revocar). Alcance todo: borra también los consentimientos (los suyos y
-- los que otras personas le concedieron a ella) y lo que otros compartieron CON ella (ya no hay vínculo). La baja a los
-- 90 días (hab_limpiar) llama a todo. La música, el gimnasio y lo demás: igual que en 20261155.
create or replace function public.hab_borrar_datos_de(p_persona_id uuid, p_alcance text)
returns void
language plpgsql security definer
set search_path = ''
as $$
begin
  if p_alcance in ('sensibles', 'todo') then
    delete from public.hab_sobres where persona_id = p_persona_id and tipo = 'habitos_sensibles';
  end if;
  if p_alcance in ('diario', 'todo') then
    delete from public.hab_sobres where persona_id = p_persona_id and tipo = 'diario_oracion';
  end if;
  if p_alcance in ('entrenamiento', 'todo') then
    delete from public.hab_ent_series where persona_id = p_persona_id;
    delete from public.hab_ent_sesiones where persona_id = p_persona_id;
    delete from public.hab_ent_plan_dias where persona_id = p_persona_id;
    delete from public.hab_ent_bandas where persona_id = p_persona_id;
    delete from public.hab_ent_inventario where persona_id = p_persona_id;
    delete from public.hab_ent_perfil where persona_id = p_persona_id;
  end if;
  if p_alcance in ('bicicleta', 'todo') then
    delete from public.hab_bici_salida_compartida where persona_id = p_persona_id;
    delete from public.hab_bici_mantenimientos where persona_id = p_persona_id;
    delete from public.hab_bici_salidas where persona_id = p_persona_id;
    delete from public.hab_bici_perfil where persona_id = p_persona_id;
    delete from public.hab_bici_bicicletas where persona_id = p_persona_id;
  end if;
  if p_alcance = 'todo' then
    -- Lo que otra persona compartió con esta ya no tiene vínculo; los consentimientos (suyos y de quienes se lo
    -- concedieron) se van con ella.
    delete from public.hab_bici_salida_compartida where pareja_persona_id = p_persona_id;
    delete from public.hab_pareja_consentimientos where persona_id = p_persona_id or con_persona_id = p_persona_id;
    -- La música será un módulo propio (decisión del 25/nov/2026): solo «todo» la borra, ni «bicicleta» ni
    -- «entrenamiento» la tocan.
    delete from public.hab_musica_listas where persona_id = p_persona_id;
    delete from public.hab_llaves where persona_id = p_persona_id;
    delete from public.hab_registros where persona_id = p_persona_id;
    delete from public.hab_lecturas where persona_id = p_persona_id;
    delete from public.hab_marcas_biblia where persona_id = p_persona_id;
    delete from public.hab_revisiones where persona_id = p_persona_id;
    delete from public.hab_pausas where persona_id = p_persona_id;
    delete from public.hab_plan_dias where persona_id = p_persona_id;
    delete from public.hab_planes_lectura where persona_id = p_persona_id;
    delete from public.hab_bloques where persona_id = p_persona_id;
    delete from public.hab_objetivos where persona_id = p_persona_id;
    update public.hab_modos set modo = 'solo_telefono', cambiado_en = now() where persona_id = p_persona_id;
  end if;
  if p_alcance not in ('entrenamiento', 'bicicleta') then
    update public.hab_ajustes set epoca_nube = epoca_nube + 1 where persona_id = p_persona_id;
  end if;
end
$$;

comment on function public.hab_borrar_mis_datos(text) is
  'Borrado físico de lo propio: sensibles, diario, entrenamiento (las seis tablas hab_ent_*), bicicleta (las cuatro tablas '
  'hab_bici_* y la salida compartida con la pareja, hab_bici_salida_compartida; NO los enlaces de música ni el consentimiento '
  'de pareja) o todo (también la llave, las tablas en claro, los enlaces de música, los consentimientos de pareja y lo que '
  'otros compartieron conmigo; deja hab_ajustes). Deja una constancia sin contenido. No es un libro contable: se puede borrar.';

-- La limpieza nocturna: igual que en 20261107 (tumbas de sobres a los 30 días; todo lo de quien lleva 90 días de baja) y,
-- además, retira las salidas compartidas con más de 30 días de pasadas (el dato solo sirve para ponerse de acuerdo
-- sobre un día; no se acumula). No cambia lo que devuelve.
create or replace function public.hab_limpiar(p_ahora timestamptz default now())
returns integer
language plpgsql volatile security definer
set search_path = ''
as $$
declare
  v_persona uuid;
  v_n integer := 0;
  v_tumbas integer;
begin
  delete from public.hab_sobres s where s.eliminado and s.actualizado_en < p_ahora - interval '30 days';
  get diagnostics v_tumbas = row_count;
  delete from public.hab_bici_salida_compartida s where s.fecha < (p_ahora at time zone 'UTC')::date - 30;
  for v_persona in
    select x.persona_id from (
      select persona_id from public.hab_ajustes union select persona_id from public.hab_sobres union select persona_id from public.hab_llaves
    ) x
    where not exists (select 1 from public.membresias m where m.persona_id = x.persona_id and m.activa
                        and m.desde <= p_ahora and (m.hasta is null or m.hasta > p_ahora))
      -- F3-5: 90 días desde la fecha de baja (desactivada_en) en todos los casos; sin membresía alguna cuenta desde hoy.
      and coalesce((select max(coalesce(m.desactivada_en, m.hasta, m.desde)) from public.membresias m where m.persona_id = x.persona_id),
                   '-infinity'::timestamptz) < p_ahora - interval '90 days'
  loop
    perform public.hab_borrar_datos_de(v_persona, 'todo');
    delete from public.hab_modos where persona_id = v_persona;
    delete from public.hab_ajustes where persona_id = v_persona;
    v_n := v_n + 1;
  end loop;
  return v_tumbas + v_n;
end
$$;

-- -----------------------------------------------------------------------------
-- 7. Privilegios (por columna; lo que pone el servidor no se manda)
-- -----------------------------------------------------------------------------
revoke all on table public.hab_pareja_consentimientos, public.hab_bici_salida_compartida
  from public, anon, authenticated, service_role;
-- El consentimiento se lee (su propia fila) pero solo lo escriben las funciones de la sección 4.
grant select on public.hab_pareja_consentimientos to authenticated, service_role;
grant select, delete on public.hab_bici_salida_compartida to authenticated;
grant select on public.hab_bici_salida_compartida to service_role;
-- persona_id, hogar_id, pareja_persona_id y actualizado_en los pone el servidor: sin permiso de columna.
grant insert (fecha, inicio, duracion_prevista_min, modificado_en),
      update (fecha, inicio, duracion_prevista_min, modificado_en)
  on public.hab_bici_salida_compartida to authenticated;

-- Funciones: los ayudantes y el trigger no se ejecutan desde la API. hab_pareja_actual (sin persona ajena) la usan las
-- reglas de la tabla y la app; las seis de la sección 4 las ejecuta solo quien tiene sesión (y adentro exigen Hábitos).
revoke execute on function
  public.hab_pareja_de(uuid, text), public.hab_pareja_cerrar(uuid, uuid, text), public.hab_bici_salida_compartida_pareja(),
  public.hab_pareja_actual(text), public.hab_pareja_conceder(text, uuid), public.hab_pareja_revocar(text),
  public.hab_pareja_rechazar(text, uuid), public.hab_pareja_estado(text), public.hab_pareja_candidatas(),
  public.hab_borrar_datos_de(uuid, text), public.hab_limpiar(timestamptz), public.hab_cuota_filas()
  from public, anon, authenticated, service_role;
grant execute on function
  public.hab_pareja_actual(text), public.hab_pareja_conceder(text, uuid), public.hab_pareja_revocar(text),
  public.hab_pareja_rechazar(text, uuid), public.hab_pareja_estado(text), public.hab_pareja_candidatas()
  to authenticated;
