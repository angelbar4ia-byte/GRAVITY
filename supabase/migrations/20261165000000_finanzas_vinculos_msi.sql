-- =============================================================================
-- GRAVITY · Finanzas · Fase 8: los vínculos de la conciliación también pueden ser de una compra a meses (MSI)
-- (docs/specs/fase-8-finanzas-conciliacion-estado-cuenta.md, 13.3, 13.5 y 13.7; D36 «cierre»: las compras a meses (MSI) entran en la
--  conciliación; P-C11 un corte más de espera, P-C13 «otro saldo restante» solo en «Revisar» (aprobadas el 10/dic/2026); D3, D5, D19)
-- =============================================================================
-- Qué hace (hacia adelante; no edita ninguna migración anterior):
--
-- 1. `fin_vinculos_estado_cuenta` deja de depender SOLO de un movimiento (spec 13.5). La spec propone `objeto_tipo` + `objeto_id` con un
--    disparador que valide el libro «porque no hay llave foránea única para dos tablas». Aquí se hace con MENOS superficie y con
--    llaves foráneas reales: dos columnas excluyentes, sin columna de tipo.
--      msi_id        el `fin_msi.id` cuando el vínculo es de una compra a meses. Llave foránea (libro_id, msi_id) -> fin_msi (mismo libro
--                    por construcción). La app de hoy no la manda y no cambia.
--      movimiento_id pasa a admitir nulo, pero SOLO cuando va `msi_id` (check: exactamente uno de los dos).
--    El «tipo de objeto» de la spec es simplemente cuál de los dos ids viene (`msi_id is not null` = compra a meses). La app que siga la
--    spec al pie de la letra (`objeto_tipo`/`objeto_id`) debe traducirlo: ver la petición en supabase/README.md. (No se añaden `objeto_tipo`
--    ni `objeto_id`: una columna generada vale NULL dentro de los disparadores BEFORE y rompería la idempotencia por id de `fin_una_vez`; y
--    una columna de texto más no aporta nada que `msi_id` no diga.)
-- 2. `como` admite `difiere` (P-C13): la compra a meses sale en el estado pero con OTRO saldo restante. Solo vale con
--    `resultado = 'conciliado'` y `msi_id` puesto (check): así un «otro saldo» NUNCA puede ser `fuera`, y por construcción no
--    avisa al teléfono; solo se ve en «Revisar».
-- 3. El disparador de validación comprueba, para un MSI (msi_id puesto): el permiso de escribir (antes que nada, mismo 42501 que la política, sin oráculo),
--    que la deuda sea una tarjeta y el corte tenga estado de cuenta (como con los movimientos), que el MSI exista en el libro (si no
--    todavía, 23503 y la cola reintenta; nunca queda un vínculo sin MSI) y que esté ligado a ESTA tarjeta (`tarjeta_deuda_id`, 23514).
-- 4. Lo que NO hace esta migración: no decide cuándo un MSI alerta. Eso lo hace el generador de avisos (20261166), que ignora un `fuera` de MSI
--    mientras el MSI sea del periodo del corte (P-C11) o esté dado de baja.
--
-- Sin importes, comercios ni texto en el vínculo (R19 del lector): la columna `nota` sigue acotada y fuera de la bitácora.
-- Sin secretos ni datos reales.
-- =============================================================================

-- 1. Columna y reglas ---------------------------------------------------------------------------------------------------
alter table public.fin_vinculos_estado_cuenta add column msi_id uuid;
alter table public.fin_vinculos_estado_cuenta alter column movimiento_id drop not null;

alter table public.fin_vinculos_estado_cuenta
  add constraint fin_vinculos_ec_objeto check ((movimiento_id is null) <> (msi_id is null)),
  add constraint fin_vinculos_ec_msi_fk foreign key (libro_id, msi_id) references public.fin_msi (libro_id, id);

alter table public.fin_vinculos_estado_cuenta drop constraint fin_vinculos_estado_cuenta_como_check;
alter table public.fin_vinculos_estado_cuenta
  add constraint fin_vinculos_estado_cuenta_como_check check (como in (
    'exacto', 'tolerancia', 'debil', 'manual', 'desde_estado_cuenta', 'marcado_por_persona', 'ya_aparecio', 'error_anulado',
    'revisado_ok', 'sin_pareja', 'difiere')),
  add constraint fin_vinculos_ec_difiere check (como <> 'difiere' or (msi_id is not null and resultado = 'conciliado'));

create index fin_vinculos_ec_msi_idx on public.fin_vinculos_estado_cuenta (deuda_id, fecha_corte, msi_id, registrado_en desc, id desc)
  where msi_id is not null;

comment on column public.fin_vinculos_estado_cuenta.msi_id is
  'La compra a meses (fin_msi) del vínculo (spec 13: se compara como un todo con su fila del estado); del mismo libro y ligada a esta tarjeta. '
  'Nulo cuando el vínculo es de un movimiento. Exactamente uno de msi_id y movimiento_id.';
comment on column public.fin_vinculos_estado_cuenta.movimiento_id is
  'El movimiento del libro del vínculo; nulo cuando el vínculo es de una compra a meses (msi_id). Exactamente uno de los dos.';
comment on column public.fin_vinculos_estado_cuenta.como is
  'Cómo se llegó al resultado. difiere (P-C13): el MSI sale en el estado con otro saldo restante; solo con conciliado y msi_id, nunca alerta.';

-- 2. Validación ----------------------------------------------------------------------------------------------------------
-- Mismo cuerpo que 20261161 con la rama del MSI. Primero el permiso; sin sesión de persona (service_role, el dueño de la tabla) se
-- valida igual.
create or replace function public.fin_vinculos_estado_cuenta_validar()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
declare
  v_pasivo uuid;
  v_msi    public.fin_msi%rowtype;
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

  if new.msi_id is not null then
    select * into v_msi from public.fin_msi s where s.libro_id = new.libro_id and s.id = new.msi_id;
    if not found then
      return new;   -- la llave foránea dice 23503 y la cola lo reintenta
    end if;
    if v_msi.tarjeta_deuda_id is distinct from new.deuda_id then
      raise exception using errcode = '23514', message = 'La compra a meses no es de esta tarjeta.';
    end if;
    return new;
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
  'de cuenta (23503 si no) y, según vaya movimiento_id o msi_id, movimiento de la cuenta de ESA tarjeta (23514) o compra a meses ligada a ESA tarjeta '
  '(23514; si todavía no existe, 23503 y la cola reintenta). Interna del disparador.';

-- 3. Privilegios (convención 12: las columnas nuevas se agregan a la lista de INSERT) -------------------------------------------
grant insert (msi_id) on public.fin_vinculos_estado_cuenta to authenticated;

revoke execute on function public.fin_vinculos_estado_cuenta_validar() from public, anon, authenticated, service_role;
