-- =============================================================================
-- GRAVITY · Finanzas · Sección «Presupuesto» (etapa 2, servidor A): la previsión entra al PLAN y a las OCURRENCIAS
-- (docs/specs/fase-8-finanzas-presupuesto-seccion.md, 3.3 y 8.1; decisión del dueño del 12/dic/2026: la ocurrencia del sobre es
-- SOLO el vencimiento; D5, D19)
-- =============================================================================
-- Qué hace (hacia adelante; no edita ninguna migración anterior):
--   1. `fin_partidas_semana.origen` admite `'prevision'` (la aportación semanal de un sobre de pagos grandes). Es un compromiso del
--      presupuesto desde el primer día, aun con deuda (5.6 ter, punto 2): por eso `tipo = 'reserva'` es obligatorio para ese origen
--      (nueva restricción `fin_partidas_prevision_reserva`). `origen_id` es el id del sobre (`fin_sobres_prevision.id`).
--   2. `fin_ocurrencias.origen` admite `'prevision'`: UNA fila por sobre, en su fecha de vencimiento (ajustada a día hábil, la
--      calcula la app), con `monto_esperado = objetivo`. NO una por cada aportación semanal (serían 52 por sobre y por año sin
--      información nueva). Esto difiere de 5.6 ter, punto 8, y lo decidió el dueño.
--   3. `fin_plan_de_semana_validar` y `fin_ocurrencias_validar` (mismo cuerpo que en 20261021 más una rama): el sobre de la
--      partida o de la ocurrencia debe existir EN ESE LIBRO (23503), igual que ya pasa con compromisos, sobres variables, ingresos
--      y deudas. En una semana cerrada ni la partida ni la ocurrencia cambian (55000), por las reglas que ya existían.
--   Todo lo demás (compromisos, sobres variables, ingresos, deudas) funciona exactamente igual.
-- Sin cambios de privilegios: las columnas de partidas y ocurrencias ya eran las mismas. Sin secretos ni datos reales.
-- =============================================================================

-- 1. Partidas ------------------------------------------------------------------------------------------------------------
alter table public.fin_partidas_semana drop constraint fin_partidas_semana_origen_check;
alter table public.fin_partidas_semana
  add constraint fin_partidas_semana_origen_check check (origen in ('compromiso', 'sobre', 'prevision'));
alter table public.fin_partidas_semana
  add constraint fin_partidas_prevision_reserva check (origen <> 'prevision' or tipo = 'reserva');
create index fin_partidas_semana_origen_idx on public.fin_partidas_semana (libro_id, origen, origen_id);

-- 2. Ocurrencias ---------------------------------------------------------------------------------------------------------
alter table public.fin_ocurrencias drop constraint fin_ocurrencias_origen_check;
alter table public.fin_ocurrencias
  add constraint fin_ocurrencias_origen_check check (origen in ('ingreso', 'compromiso', 'deuda', 'prevision'));

-- 3. Validadores: el mismo cuerpo de 20261021 más la rama de 'prevision' ---------------------------------------------------
create or replace function public.fin_plan_de_semana_validar()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_libro  uuid;
  v_estado text;
  v_tipo   text;
begin
  select s.libro_id, s.estado into v_libro, v_estado
  from public.fin_semanas s where s.hogar_id = new.hogar_id and s.id = new.semana_id;
  if found then
    if new.libro_id is null then
      new.libro_id := v_libro;
    elsif new.libro_id <> v_libro then
      raise exception using errcode = '22023', message = 'Va en el libro de su semana.';
    end if;
    if v_estado = 'cerrada' then
      raise exception using errcode = '55000',
        message = 'La semana está cerrada: el plan ya no cambia (se corrige con anulación y contraasiento).';
    end if;
  end if;
  if tg_table_name = 'fin_partidas_semana' then
    if new.origen = 'compromiso' and not exists (
        select 1 from public.fin_compromisos c where c.libro_id = new.libro_id and c.id = new.origen_id) then
      raise exception using errcode = '23503', message = 'El compromiso de la partida no existe en ese libro.';
    end if;
    if new.origen = 'sobre' and not exists (
        select 1 from public.fin_sobres s where s.libro_id = new.libro_id and s.id = new.origen_id) then
      raise exception using errcode = '23503', message = 'El sobre de la partida no existe en ese libro.';
    end if;
    if new.origen = 'prevision' and not exists (
        select 1 from public.fin_sobres_prevision s where s.libro_id = new.libro_id and s.id = new.origen_id) then
      raise exception using errcode = '23503', message = 'El sobre de pagos grandes de la partida no existe en ese libro.';
    end if;
    if new.cuenta_gasto_id is not null then
      select c.tipo into v_tipo from public.fin_cuentas c where c.hogar_id = new.hogar_id and c.id = new.cuenta_gasto_id;
      if found and v_tipo not in ('de_gasto', 'gasto_financiero') then
        raise exception using errcode = '22023', message = 'La cuenta de una partida es una cuenta de gasto del hogar.';
      end if;
    end if;
  end if;
  return new;
end
$$;

create or replace function public.fin_ocurrencias_validar()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if (new.origen = 'ingreso' and not exists (select 1 from public.fin_ingresos x where x.libro_id = new.libro_id and x.id = new.origen_id))
     or (new.origen = 'compromiso' and not exists (select 1 from public.fin_compromisos x where x.libro_id = new.libro_id and x.id = new.origen_id))
     or (new.origen = 'deuda' and not exists (select 1 from public.fin_deudas x where x.libro_id = new.libro_id and x.id = new.origen_id))
     or (new.origen = 'prevision' and not exists (select 1 from public.fin_sobres_prevision x where x.libro_id = new.libro_id and x.id = new.origen_id)) then
    raise exception using errcode = '23503', message = 'El origen de la ocurrencia no existe en ese libro.';
  end if;
  if new.movimiento_id is not null and exists (
      select 1 from public.fin_movimientos m
      where m.id = new.movimiento_id
        and new.libro_id is distinct from m.libro_origen_id and new.libro_id is distinct from m.libro_destino_id) then
    raise exception using errcode = '22023', message = 'El movimiento de una ocurrencia toca su libro.';
  end if;
  if (tg_op = 'INSERT'
      or new.fecha_programada is distinct from old.fecha_programada
      or new.fecha_ajustada is distinct from old.fecha_ajustada
      or new.monto_esperado is distinct from old.monto_esperado)
     and exists (select 1 from public.fin_semanas s
                 where s.libro_id = new.libro_id and s.estado = 'cerrada'
                   and (s.semana_inicio = public.fin_lunes(new.fecha_ajustada)
                        or (tg_op = 'UPDATE' and s.semana_inicio = public.fin_lunes(old.fecha_ajustada)))) then
    raise exception using errcode = '55000',
      message = 'La semana de esa ocurrencia está cerrada: su fecha y su monto ya no cambian.';
  end if;
  return new;
end
$$;
