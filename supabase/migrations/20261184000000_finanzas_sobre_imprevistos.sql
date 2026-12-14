-- =============================================================================
-- GRAVITY · Finanzas · Sección «Presupuesto» (etapa 2, servidor A): el rol IMPREVISTOS de un sobre variable
-- (docs/specs/fase-8-finanzas-presupuesto-seccion.md, 3.4 y 4.4; decisión del dueño del 12/dic/2026; D5, D19)
-- =============================================================================
-- Qué hace (hacia adelante; no edita ninguna migración anterior):
--   La partida «Imprevistos» es un sobre variable normal con un ROL; no hay tabla nueva.
--   1. `fin_sobres.rol text not null default 'normal' check (rol in ('normal', 'imprevistos'))`. Los sobres que ya existen quedan
--      `normal`.
--   2. UN solo sobre de imprevistos ACTIVO por libro (índice único parcial): un segundo da 23505. Dar de baja (`activo = false`) el
--      de imprevistos permite crear otro.
--   3. El rol exige `modo_arrastre = 'al_remanente'` (lo no gastado vuelve al remanente; con deuda, a deuda): `check` 23514.
--   4. `rol` entra a `insert` y `update` de `authenticated`; lo cambia solo quien administra el libro (la política de `fin_sobres`
--      no cambia). Nada distingue el dispositivo (D4 cambió el 12/dic/2026).
--
-- El monto inicial (5 % del ingreso semanal por decisión del dueño, en lugar del 2 % de la especificación), la categoría «Imprevistos»
-- (la app la crea con confirmación) y la exclusión de los recortes son de la app y del dominio: el servidor no los calcula.
-- Sin secretos ni datos reales.
-- =============================================================================

alter table public.fin_sobres add column rol text not null default 'normal';
alter table public.fin_sobres add constraint fin_sobres_rol check (rol in ('normal', 'imprevistos'));
alter table public.fin_sobres add constraint fin_sobres_imprevistos_arrastre
  check (rol = 'normal' or modo_arrastre = 'al_remanente');
create unique index fin_sobres_imprevistos_uno on public.fin_sobres (libro_id) where rol = 'imprevistos' and activo;
comment on column public.fin_sobres.rol is
  'normal (por omisión) o imprevistos: el colchón del libro. Uno solo activo por libro; su arrastre es siempre al_remanente.';

grant insert (rol), update (rol) on public.fin_sobres to authenticated;
