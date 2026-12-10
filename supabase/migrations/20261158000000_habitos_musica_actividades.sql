-- =============================================================================
-- GRAVITY · Fase 8 · Hábitos · Música (M-backend): una lista para varias actividades, diez actividades y alcance de borrado «musica»
-- =============================================================================
-- Especificación: docs/specs/fase-8-musica.md (4.1, 4.4, 5.2, PM-02, PM-08, CA-M-11 a CA-M-14) y las decisiones del dueño
-- del 8/dic/2026 (al final de esa especificación y en D31): la música es un módulo propio DENTRO de Hábitos; una lista
-- sirve a varias actividades «como una playlist de Spotify» (UNA fila, no copias); las diez actividades son las del dueño.
--
-- Migración nueva, solo hacia adelante: NO edita ninguna anterior. Redefine hab_borrar_datos_de y hab_borrar_mis_datos
-- conservando todo lo anterior (20261157 y 20261155). PostgreSQL 15 o superior.
--
-- 1. LAS DIEZ ACTIVIDADES (spec 4.1). Ids exactos: bicicleta, fuerza (gimnasio · fuerza A, B y C), regenerativo
--    (gimnasio · regenerativo), traslado, cocinar, leer (la Biblia Y los libros), devocional (el id de «orar o
--    devocional»: se conserva), trabajar, descansar (descanso y calma) y otra (personalizadas). Las cinco de antes
--    conservan su id: ninguna fila existente se invalida.
--
-- 2. UNA LISTA, VARIAS ACTIVIDADES. Columna nueva `actividades text[]`: de 1 a 10 ids, sin repetir, cada uno de los diez
--    permitidos, un solo nivel y con el primer elemento en la posición 1. La PRIMERA es la actividad PRINCIPAL: la que
--    usa la sugerencia «la lista de menor orden de la actividad» cuando hay empate de actividades y la que la app
--    muestra si solo sabe de una. Las demás son actividades adicionales de la MISMA fila (no hay copias).
--
-- 3. COMPATIBILIDAD CON LA APP ACTUAL: `actividad` SE CONSERVA como columna normal (no generada) y es siempre la
--    actividad principal: `actividad = actividades[1]` (restricción hab_musica_listas_actividad_principal). Una columna
--    GENERADA habría roto a la app actual, que sigue mandando `actividad` en cada alta y cada upsert (un INSERT o UPDATE
--    que nombra una columna generada da 428C9). Un trigger (hab_b_actividades, BEFORE INSERT OR UPDATE, después de
--    hab_a_propio) las mantiene sin contradicción:
--      · INSERT solo con `actividad` (app actual)         → actividades := {actividad}.
--      · INSERT solo con `actividades` (app nueva)        → actividad := actividades[1].
--      · INSERT con las dos y actividad <> actividades[1] → 23514 (contradicción), no se adivina.
--      · UPDATE que cambia solo `actividades`             → actividad := actividades[1].
--      · UPDATE que cambia solo `actividad` (app actual, p. ej. upsert con merge-duplicates que solo lista las columnas
--        que manda) → actividades := {actividad}: quien solo conoce una actividad dice «esta lista es para X» y así
--        queda; las demás actividades se retiran (la app actual nunca las vio).
--      · UPDATE que cambia las dos                        → deben coincidir (actividad = actividades[1]) o 23514.
--    Cuando la app nueva ya no mande `actividad`, una migración posterior puede retirarla (decisión pendiente, ver el
--    informe); mientras tanto no estorba y las dos no pueden contradecirse.
--
-- 4. FILAS VIEJAS: actividades := {actividad} para toda fila existente (se espera la tabla vacía o casi vacía en la nube).
--    El UPDATE sube `actualizado_en` (lo hace hab_propio): las apps que ya bajaron la fila la volverán a bajar y verán la
--    columna nueva.
--
-- 5. `orden` NO CAMBIA (spec 4.4: «sin tocar el servidor»): sigue de 1 a 20, un solo valor por fila. La app asigna el
--    siguiente de la actividad PRINCIPAL; una lista que sirve a más actividades lleva el mismo número en todas, y el
--    empate lo decide el nombre (como ya hacía la app). El tope de 20 listas POR actividad es regla de la app («Ya tienes
--    20 listas para esto; quita una.»); el servidor mantiene el tope de 100 listas por persona (hab_cuota_filas, intacta:
--    como una lista ya no se copia por cada actividad, 100 sobran). La restricción de los 27 anfitriones
--    (hab_musica_listas_enlace_servicio, 20261156) y la de https (hab_musica_listas_enlace_check) siguen intactas.
--
-- 6. ALCANCE DE BORRADO «musica» (PM-08): hab_borrar_mis_datos('musica') borra SOLO hab_musica_listas de esa persona (no
--    sobres, no modos, no la llave, no epoca_nube, no la bicicleta ni el gimnasio ni lo compartido con la pareja).
--    `bicicleta` y `entrenamiento` siguen sin tocar la música; `todo` sí (como antes). Mensaje de alcance desconocido
--    (22023): «El alcance es sensibles, diario, entrenamiento, bicicleta, musica o todo.»
--    Para no tocar las guardias de las pruebas 132 y 141 (que parten la función en el bloque `bicicleta` y el bloque
--    `todo`), el alcance `musica` es su propio bloque, ANTES del de bicicleta; el borrado de `todo` queda donde estaba.
--
-- Sin tabla nueva y sin historial: nada de lo que se escucha, cuándo, cuenta ni token (spec 5.3, PM-04).
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Las diez actividades en `actividad`
-- -----------------------------------------------------------------------------
-- La restricción original es la de columna, con el nombre automático de Postgres.
alter table public.hab_musica_listas drop constraint hab_musica_listas_actividad_check;
alter table public.hab_musica_listas
  add constraint hab_musica_listas_actividad_check check (actividad in (
    'bicicleta', 'fuerza', 'regenerativo', 'traslado', 'devocional',
    'cocinar', 'leer', 'trabajar', 'descansar', 'otra'));

-- -----------------------------------------------------------------------------
-- 2. `actividades`: una lista para varias actividades
-- -----------------------------------------------------------------------------
alter table public.hab_musica_listas add column actividades text[];

-- Filas viejas (antes de crear el trigger y las restricciones).
update public.hab_musica_listas set actividades = array[actividad] where actividades is null;

alter table public.hab_musica_listas alter column actividades set not null;

-- Las restricciones van escritas dentro del CHECK, sin función aparte: así `authenticated` no necesita un EXECUTE nuevo
-- (la base revoca por omisión el EXECUTE de las funciones) ni hay un segundo sitio donde la lista pueda quedar
-- desactualizada. Los ids deben ser los mismos que los del dominio (paquetes/habitos_dominio, `ActividadMusica`).
alter table public.hab_musica_listas
  -- Un solo nivel y que el primer elemento esté en la posición 1 (si no, actividades[1] sería otro elemento o nulo).
  add constraint hab_musica_listas_actividades_forma check (
    array_ndims(actividades) = 1 and array_lower(actividades, 1) = 1),
  -- De 1 a 10 elementos.
  add constraint hab_musica_listas_actividades_cantidad check (cardinality(actividades) between 1 and 10),
  -- Cada elemento es uno de los diez ids (un elemento nulo no está contenido: se rechaza).
  add constraint hab_musica_listas_actividades_validas check (actividades <@ array[
    'bicicleta', 'fuerza', 'regenerativo', 'traslado', 'devocional',
    'cocinar', 'leer', 'trabajar', 'descansar', 'otra']::text[]),
  -- Sin repetir: con todos los elementos dentro de los diez ids, no hay repetidos si y solo si el número de elementos es
  -- igual al número de ids distintos presentes.
  add constraint hab_musica_listas_actividades_sin_repetir check (
    cardinality(actividades) = (
        ('bicicleta' = any (actividades))::int + ('fuerza' = any (actividades))::int
      + ('regenerativo' = any (actividades))::int + ('traslado' = any (actividades))::int
      + ('devocional' = any (actividades))::int + ('cocinar' = any (actividades))::int
      + ('leer' = any (actividades))::int + ('trabajar' = any (actividades))::int
      + ('descansar' = any (actividades))::int + ('otra' = any (actividades))::int)),
  -- La actividad principal (la columna que sigue mandando la app actual) es la primera de la lista.
  add constraint hab_musica_listas_actividad_principal check (actividad = actividades[1]);

comment on column public.hab_musica_listas.actividades is
  'Actividades a las que sirve esta lista (una sola fila, sin copias): de 1 a 10 ids sin repetir, de bicicleta, fuerza, '
  'regenerativo, traslado, devocional (orar), cocinar, leer (Biblia y libros), trabajar, descansar y otra. La PRIMERA es '
  'la actividad principal y es igual a la columna actividad (restricción hab_musica_listas_actividad_principal; el '
  'trigger hab_b_actividades las mantiene sin contradicción).';
comment on column public.hab_musica_listas.actividad is
  'Actividad principal de la lista = actividades[1] (diez ids). Se conserva por compatibilidad con la app que solo '
  'conoce una actividad; el trigger hab_b_actividades la mantiene igual a la primera de actividades.';
comment on column public.hab_musica_listas.orden is
  'Posición de la lista (1 a 20), un solo valor por fila: la app asigna el siguiente de la actividad principal. La '
  'sugerida de una actividad es, entre las listas cuyas actividades la incluyen, la de menor orden (empate: el nombre).';
comment on table public.hab_musica_listas is
  'Enlaces https a listas de música de la persona (servicios permitidos), cada una para una o varias actividades '
  '(actividades; la primera es la principal). Módulo Música de Hábitos, compartida con el gimnasio y la bicicleta. Solo '
  'el enlace: nada de lo que suena, cuándo, cuentas ni tokens.';

-- -----------------------------------------------------------------------------
-- 3. Trigger: `actividad` y `actividades` nunca se contradicen
-- -----------------------------------------------------------------------------
-- Corre después de hab_a_propio (orden alfabético de los triggers BEFORE): un UPDATE más viejo (último gana) ya se
-- descartó allí y este no llega a ver la fila.
create function public.hab_musica_actividades()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  -- Vacía, de más de un nivel, con otro límite inferior o con un nulo como primera: no hay «primera» actividad que copiar a
  -- `actividad` y el NOT NULL (23502) daría un error engañoso. Lo demás (ids, repetidos, más de 10) lo dicen las
  -- restricciones (23514).
  if new.actividades is not null
     and (array_ndims(new.actividades) is distinct from 1 or array_lower(new.actividades, 1) is distinct from 1
          or new.actividades[1] is null) then
    raise exception using errcode = '23514',
      message = 'Una lista de música necesita de 1 a 10 actividades válidas, en una sola lista.';
  end if;

  if tg_op = 'INSERT' then
    if new.actividades is null then
      -- App actual: solo conoce una actividad. Si tampoco hay `actividad`, lo dice el NOT NULL (23502).
      if new.actividad is not null then
        new.actividades := array[new.actividad];
      end if;
    elsif new.actividad is null then
      new.actividad := new.actividades[1];
    elsif new.actividad is distinct from new.actividades[1] then
      raise exception using errcode = '23514',
        message = 'La actividad principal de la lista debe ser la primera de sus actividades.';
    end if;
    return new;
  end if;

  -- UPDATE
  if new.actividades is distinct from old.actividades then
    -- Cambió `actividades` (la app nueva): `actividad` la sigue; si la app también mandó otra `actividad`, debe coincidir.
    if new.actividad is distinct from old.actividad and new.actividad is distinct from new.actividades[1] then
      raise exception using errcode = '23514',
        message = 'La actividad principal de la lista debe ser la primera de sus actividades.';
    end if;
    new.actividad := new.actividades[1];
  elsif new.actividad is distinct from old.actividad and new.actividad is not null then
    -- La app actual cambió solo `actividad`: la lista pasa a ser de esa única actividad.
    new.actividades := array[new.actividad];
  end if;
  return new;
end
$$;
comment on function public.hab_musica_actividades() is
  'Trigger de hab_musica_listas: mantiene actividad (principal) = actividades[1] aunque la app solo mande una de las dos; '
  'si las dos se contradicen, 23514.';

create trigger hab_b_actividades before insert or update on public.hab_musica_listas
  for each row execute function public.hab_musica_actividades();

-- Los triggers no necesitan EXECUTE de quien escribe; en public, authenticated lo recibe por omisión (quedaría como RPC).
revoke execute on function public.hab_musica_actividades() from public, anon, authenticated, service_role;

-- -----------------------------------------------------------------------------
-- 4. Privilegios por columna: la app nueva escribe `actividades`; `actividad` se conserva para la app actual
-- -----------------------------------------------------------------------------
grant insert (actividades), update (actividades) on public.hab_musica_listas to authenticated;

-- -----------------------------------------------------------------------------
-- 5. Borrar mis datos: alcance nuevo «musica» (solo hab_musica_listas)
-- -----------------------------------------------------------------------------
-- Igual que en 20261157 (hab_borrar_datos_de) y 20261155 (hab_borrar_mis_datos) con tres cambios: el bloque `musica`, la
-- exclusión de `musica` en la época de la nube (no hay nada cifrado que reiniciar) y el mensaje del alcance.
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
  if p_alcance = 'musica' then
    -- Solo las listas de música (PM-08). El borrado de `todo` está más abajo, en su bloque.
    delete from public.hab_musica_listas where persona_id = p_persona_id;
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
    -- La música es un módulo propio (decisión del 25/nov/2026): `todo` y `musica` la borran; ni «bicicleta» ni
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
  if p_alcance not in ('entrenamiento', 'bicicleta', 'musica') then
    update public.hab_ajustes set epoca_nube = epoca_nube + 1 where persona_id = p_persona_id;
  end if;
end
$$;

create or replace function public.hab_borrar_mis_datos(p_alcance text)
returns void
language plpgsql volatile security definer
set search_path = ''
as $$
begin
  perform public.hab_exigir_activa();
  if p_alcance not in ('sensibles', 'diario', 'entrenamiento', 'bicicleta', 'musica', 'todo') then
    raise exception using errcode = '22023', message = 'El alcance es sensibles, diario, entrenamiento, bicicleta, musica o todo.';
  end if;
  perform public.hab_borrar_datos_de(public.persona_actual(), p_alcance);
  perform public.hab_nota('habitos.borrar_datos');
end
$$;
comment on function public.hab_borrar_mis_datos(text) is
  'Borrado físico de lo propio: sensibles, diario, entrenamiento (las seis tablas hab_ent_*), bicicleta (las cuatro tablas '
  'hab_bici_* y la salida compartida con la pareja, hab_bici_salida_compartida; NO los enlaces de música ni el consentimiento '
  'de pareja), musica (solo las listas de música, hab_musica_listas; no toca sobres, modos ni la época de la nube ni nada '
  'más) o todo (también la llave, las tablas en claro, los enlaces de música, los consentimientos de pareja y lo que '
  'otros compartieron conmigo; deja hab_ajustes). Deja una constancia sin contenido. No es un libro contable: se puede borrar.';
