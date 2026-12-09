-- =============================================================================
-- GRAVITY · Finanzas · Fase 8: conciliar el libro con el estado de cuenta (vínculos y cortes conciliados)
-- (docs/specs/fase-8-finanzas-conciliacion-estado-cuenta.md, 4.2, 5.1, 6 y 7, y su «Estado de construcción de E1 a E3 y
--  peticiones»; D3, D5, D6, D19, D36)
-- =============================================================================
-- Qué hace (hacia adelante):
--
-- 1. `fin_vinculos_estado_cuenta` (SOLO AGREGAR): qué pasó con un movimiento de la tarjeta frente a un corte (conciliado, en
--    espera, fuera, resuelto) y cómo. El vínculo vigente de un movimiento frente a un corte es el más reciente (registrado_en,
--    luego id). SIN importes, SIN comercios, SIN nombre de archivo y SIN texto del PDF (R19): el importe y la fecha ya están en el
--    movimiento del libro. La única columna de texto libre es `nota` (opcional, hasta 120 caracteres, solo con revisado_ok o
--    error_anulado: es lo que pide la spec, 5.1) y la bitácora NO la copia.
-- 2. `fin_cortes_conciliados` (SOLO AGREGAR): el resumen de cada conciliación de un corte, SIN cifras de dinero: cuántos movimientos
--    se compararon y cuántas líneas del estado no estaban capturadas. Lo necesita el servidor para saber desde cuándo corre la
--    ventana del aviso, para la regla de «no parece confiable» y para el aviso de la línea que el banco cobró y no capturaste.
-- 3. RLS por libro, como el resto de Finanzas (D19), con la regla de la spec (sección 7):
--      leer     fin_puede(libro, 'leer') y NO la vista temporal de Papá (D24, el familiar «no tiene acceso a la función»). Entra
--               quien lee el libro: titular, miembro, albacea; el lector de un compartido público adulto con Finanzas (ve sin
--               acciones); la cuenta maestra solo con una consulta vigente (I2). La pareja NO lee el libro personal de la dueña ni
--               al revés; familiar, cuidador, Casa y anon no leen nada.
--      agregar  registrado_por = la persona que escribe y fin_puede(libro, 'escribir'): titular, miembro o albacea (el suplente solo
--               sin albacea vigente), con el libro activo. La cuenta maestra que no es la dueña NO escribe (solo lectura), ni
--               familiar, cuidador o Casa.
--      Nadie edita ni borra (disparadores de solo agregar; sin privilegios de UPDATE ni DELETE ni TRUNCATE).
--    El libro de Papá sigue las mismas reglas por libro (albacea); que el módulo esté «conectado» (D32) es un interruptor local
--    de la app: el servidor no lo conoce y los datos se conservan.
-- 4. IDEMPOTENCIA por id (la cola sin conexión): fin_una_vez('estricto'): el mismo id con el mismo contenido no inserta nada y no
--    falla; el mismo id con otro contenido da 23505. Un vínculo depende del movimiento y del estado de cuenta por llave foránea o
--    por disparador: si todavía no subieron, el error es 23503 (la cola lo reintenta) y nunca queda un vínculo sin movimiento.
-- 5. Los disparadores comprueban antes del permiso (así quien no escribe en el libro recibe siempre el mismo 42501 y no averigua nada
--    de tarjetas ajenas) y después: que la deuda sea una tarjeta, que el corte tenga estado de cuenta y que el movimiento sea de la
--    cuenta de ESA tarjeta.
-- 6. Realtime: un mensaje sin datos por libro al insertar (como las demás tablas de Finanzas).
--
-- Esta función NUNCA crea ajustes ni mueve dinero. No confundir con `fin_conciliaciones` (la conciliación de SALDO de la Fase 1).
-- Sin secretos ni datos reales.
-- =============================================================================

-- 1. Vínculos ------------------------------------------------------------------------------------------------------------
create table public.fin_vinculos_estado_cuenta (
  id             uuid primary key default gen_random_uuid(),
  hogar_id       uuid not null references public.hogares (id),
  libro_id       uuid not null,
  deuda_id       uuid not null,
  fecha_corte    date not null,
  movimiento_id  uuid not null,
  resultado      text not null check (resultado in ('conciliado', 'en_espera', 'fuera', 'resuelto')),
  como           text not null check (como in ('exacto', 'tolerancia', 'debil', 'manual', 'desde_estado_cuenta',
                                               'marcado_por_persona', 'ya_aparecio', 'error_anulado', 'revisado_ok',
                                               'sin_pareja')),
  nota           text,
  registrado_por uuid not null default public.persona_actual() references public.personas (id),
  registrado_en  timestamptz not null,
  recibido_en    timestamptz not null default now(),
  constraint fin_vinculos_ec_nota_largo check (nota is null or char_length(nota) between 1 and 120),
  constraint fin_vinculos_ec_nota_solo check (nota is null or como in ('revisado_ok', 'error_anulado')),
  constraint fin_vinculos_ec_libro_fk foreign key (hogar_id, libro_id) references public.fin_libros (hogar_id, id),
  constraint fin_vinculos_ec_deuda_fk foreign key (libro_id, deuda_id) references public.fin_deudas (libro_id, id),
  constraint fin_vinculos_ec_movimiento_fk foreign key (hogar_id, movimiento_id) references public.fin_movimientos (hogar_id, id)
);
create index fin_vinculos_ec_corte_idx on public.fin_vinculos_estado_cuenta (deuda_id, fecha_corte, movimiento_id,
                                                                            registrado_en desc, id desc);
create index fin_vinculos_ec_movimiento_idx on public.fin_vinculos_estado_cuenta (movimiento_id);
comment on table public.fin_vinculos_estado_cuenta is
  'Qué pasó con un movimiento de una tarjeta frente a un corte de su estado de cuenta (conciliado, en_espera, fuera, resuelto). SOLO '
  'AGREGAR: el vigente es el más reciente por (registrado_en, id). Sin importes, comercios, texto del PDF ni nombre de archivo: el '
  'importe y la fecha están en el movimiento. fecha_corte es el corte, no el id del registro del estado (una rectificación no deja '
  'vínculos huérfanos). Función de laptop; nunca crea ajustes.';
comment on column public.fin_vinculos_estado_cuenta.nota is
  'Opcional, hasta 120 caracteres, solo con revisado_ok o error_anulado. Texto de la persona: no se manda a ningún aviso y la bitácora no la copia.';

-- 2. Resumen por corte ---------------------------------------------------------------------------------------------------
create table public.fin_cortes_conciliados (
  id                  uuid primary key default gen_random_uuid(),
  hogar_id            uuid not null references public.hogares (id),
  libro_id            uuid not null,
  deuda_id            uuid not null,
  fecha_corte         date not null,
  via                 text not null check (via in ('manual', 'pdf')),
  comparables         integer not null check (comparables between 0 and 10000),
  lineas_sin_capturar integer not null default 0 check (lineas_sin_capturar between 0 and 10000),
  registrado_por      uuid not null default public.persona_actual() references public.personas (id),
  registrado_en       timestamptz not null,
  recibido_en         timestamptz not null default now(),
  constraint fin_cortes_conciliados_sin_lineas check (via = 'pdf' or lineas_sin_capturar = 0),
  constraint fin_cortes_conciliados_libro_fk foreign key (hogar_id, libro_id) references public.fin_libros (hogar_id, id),
  constraint fin_cortes_conciliados_deuda_fk foreign key (libro_id, deuda_id) references public.fin_deudas (libro_id, id)
);
create index fin_cortes_conciliados_corte_idx on public.fin_cortes_conciliados (deuda_id, fecha_corte, registrado_en desc, id desc);
comment on table public.fin_cortes_conciliados is
  'Resumen SIN cifras de dinero de cada conciliación de un corte: cuántos movimientos se compararon y cuántas líneas del estado no '
  'estaban capturadas (solo con el lector de PDF). SOLO AGREGAR: el vigente de un corte es el más reciente. Alimenta la ventana del '
  'aviso, la regla de «no parece confiable» (6 o más comparables y más de la mitad fuera: no se avisa) y el aviso de la línea sin capturar.';

-- 3. Disparadores --------------------------------------------------------------------------------------------------------
-- Idempotencia (antes que todo), como el resto de las tablas solo-agregar de Finanzas.
create trigger fin_a_una_vez before insert on public.fin_vinculos_estado_cuenta
  for each row execute function public.fin_una_vez('estricto', 'recibido_en');
create trigger fin_a_una_vez before insert on public.fin_cortes_conciliados
  for each row execute function public.fin_una_vez('estricto', 'recibido_en');

-- Validaciones. Primero el permiso (quien no escribe en el libro recibe el mismo 42501 que daría la política, sin averiguar nada
-- de tarjetas ajenas); sin sesión de persona (service_role, el dueño de la tabla) se valida igual.
create function public.fin_vinculos_estado_cuenta_validar()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
declare
  v_pasivo uuid;
begin
  if public.persona_actual() is not null and not public.fin_puede(new.libro_id, 'escribir') then
    raise exception using errcode = '42501',
      message = 'new row violates row-level security policy for table "fin_vinculos_estado_cuenta"';
  end if;
  select d.cuenta_pasivo_id into v_pasivo
    from public.fin_deudas d where d.libro_id = new.libro_id and d.id = new.deuda_id and d.clase = 'tarjeta';
  if not found then
    if exists (select 1 from public.fin_deudas d where d.libro_id = new.libro_id and d.id = new.deuda_id) then
      raise exception using errcode = '22023', message = 'El vínculo es de una deuda de clase tarjeta.';
    end if;
    return new;   -- la llave foránea dice 23503
  end if;
  if not exists (select 1 from public.fin_estados_cuenta e
                  where e.libro_id = new.libro_id and e.deuda_id = new.deuda_id and e.fecha_corte = new.fecha_corte) then
    raise exception using errcode = '23503', message = 'Ese corte no tiene estado de cuenta.';
  end if;
  if not exists (select 1 from public.fin_movimientos m where m.hogar_id = new.hogar_id and m.id = new.movimiento_id) then
    return new;   -- la llave foránea dice 23503 y la cola lo reintenta
  end if;
  if not exists (select 1 from public.fin_movimientos m
                  where m.hogar_id = new.hogar_id and m.id = new.movimiento_id
                    and (m.cuenta_origen_id = v_pasivo or m.cuenta_destino_id = v_pasivo)) then
    raise exception using errcode = '23514', message = 'El movimiento no es de la cuenta de esta tarjeta.';
  end if;
  return new;
end
$$;
comment on function public.fin_vinculos_estado_cuenta_validar() is
  'Antes de agregar un vínculo: permiso de escribir en el libro (mismo 42501 que la política), deuda de clase tarjeta, corte con estado '
  'de cuenta (23503 si no) y movimiento de la cuenta de ESA tarjeta (23514). Interna del disparador.';

create function public.fin_cortes_conciliados_validar()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
begin
  if public.persona_actual() is not null and not public.fin_puede(new.libro_id, 'escribir') then
    raise exception using errcode = '42501',
      message = 'new row violates row-level security policy for table "fin_cortes_conciliados"';
  end if;
  if exists (select 1 from public.fin_deudas d where d.libro_id = new.libro_id and d.id = new.deuda_id and d.clase <> 'tarjeta') then
    raise exception using errcode = '22023', message = 'El corte conciliado es de una deuda de clase tarjeta.';
  end if;
  if exists (select 1 from public.fin_deudas d where d.libro_id = new.libro_id and d.id = new.deuda_id)
     and not exists (select 1 from public.fin_estados_cuenta e
                      where e.libro_id = new.libro_id and e.deuda_id = new.deuda_id and e.fecha_corte = new.fecha_corte) then
    raise exception using errcode = '23503', message = 'Ese corte no tiene estado de cuenta.';
  end if;
  return new;
end
$$;
comment on function public.fin_cortes_conciliados_validar() is
  'Antes de agregar el resumen de un corte: permiso de escribir (mismo 42501 que la política), deuda de clase tarjeta y corte con '
  'estado de cuenta (23503 si no). Interna del disparador.';

create trigger fin_b_validar before insert on public.fin_vinculos_estado_cuenta
  for each row execute function public.fin_vinculos_estado_cuenta_validar();
create trigger fin_b_validar before insert on public.fin_cortes_conciliados
  for each row execute function public.fin_cortes_conciliados_validar();

-- Solo agregar: ni UPDATE, ni DELETE, ni TRUNCATE para nadie (tampoco el dueño de la tabla); bitácora sin la nota; RLS.
do $$
declare
  v_tabla text;
begin
  foreach v_tabla in array array['fin_vinculos_estado_cuenta', 'fin_cortes_conciliados'] loop
    execute format('create trigger fin_solo_agregar before update or delete on public.%I
                      for each row execute function public.impedir_cambios_solo_agregar()', v_tabla);
    execute format('create trigger fin_sin_truncate before truncate on public.%I
                      for each statement execute function public.impedir_cambios_solo_agregar()', v_tabla);
    execute format('alter table public.%I enable row level security', v_tabla);
    execute format('create trigger fin_realtime_ins after insert on public.%I referencing new table as nuevas
                      for each statement execute function public.fin_realtime_avisar(''libro_id'')', v_tabla);
  end loop;
end
$$;
create trigger fin_z_bitacora after insert or update or delete on public.fin_vinculos_estado_cuenta
  for each row execute function public.registrar_cambio_en_bitacora('hogar_id', 'nota');
create trigger fin_z_bitacora after insert or update or delete on public.fin_cortes_conciliados
  for each row execute function public.registrar_cambio_en_bitacora('hogar_id');

-- 4. Reglas por registro (RLS) -------------------------------------------------------------------------------------------
do $$
declare
  v_tabla text;
begin
  foreach v_tabla in array array['fin_vinculos_estado_cuenta', 'fin_cortes_conciliados'] loop
    execute format($f$create policy %1$s_leer on public.%1$I for select to authenticated
                        using (public.fin_puede(libro_id, 'leer') and not public.fin_vista_vigente_libro(libro_id))$f$, v_tabla);
    execute format($f$create policy %1$s_agregar on public.%1$I for insert to authenticated
                        with check (registrado_por = (select public.persona_actual())
                                    and public.fin_puede(libro_id, 'escribir'))$f$, v_tabla);
  end loop;
end
$$;

-- 5. Privilegios (por columna; convención 12) ----------------------------------------------------------------------------
revoke all on table public.fin_vinculos_estado_cuenta, public.fin_cortes_conciliados
  from public, anon, authenticated, service_role;
grant select on public.fin_vinculos_estado_cuenta, public.fin_cortes_conciliados to authenticated, service_role;
grant insert (id, hogar_id, libro_id, deuda_id, fecha_corte, movimiento_id, resultado, como, nota, registrado_por, registrado_en)
  on public.fin_vinculos_estado_cuenta to authenticated;
grant insert (id, hogar_id, libro_id, deuda_id, fecha_corte, via, comparables, lineas_sin_capturar, registrado_por, registrado_en)
  on public.fin_cortes_conciliados to authenticated;

revoke execute on function public.fin_vinculos_estado_cuenta_validar(), public.fin_cortes_conciliados_validar()
  from public, anon, authenticated, service_role;
