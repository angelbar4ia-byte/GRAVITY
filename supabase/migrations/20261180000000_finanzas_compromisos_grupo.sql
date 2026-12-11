-- =============================================================================
-- GRAVITY · Finanzas · Sección «Presupuesto» (etapa 2, servidor A): el GRUPO del compromiso
-- (docs/specs/fase-8-finanzas-presupuesto-seccion.md, 3.1 y 8.1; decisión del dueño del 12/dic/2026; D3, D5, D19)
-- =============================================================================
-- Qué hace (hacia adelante; no edita ninguna migración anterior):
--   1. Dominio `public.fin_grupo_compromiso` con CINCO valores (decisión del dueño, que prevalece sobre los cuatro de la
--      especificación): vivienda, servicios, suscripcion, seguro, otro. Mismo estilo que `fin_prioridad` y `fin_frecuencia`
--      (agregar un valor después es un `alter domain`, sin reescribir la tabla).
--   2. `fin_compromisos.grupo not null default 'otro'`. Los compromisos que ya existen quedan en `otro` por la propia omisión:
--      NO se adivina un grupo por nombre ni por categoría al migrar (regla de oro: no inventar datos). La app solo SUGIERE.
--   3. Privilegio por columna: `grupo` entra a `insert` y `update` de `authenticated` (quien administra el libro, por la
--      misma política de `fin_compromisos`). No es columna fija. Es ortogonal a `tipo` (fija/reserva).
--
-- Dispositivo: ni la política RLS ni el privilegio de columna distinguen el dispositivo (D4 cambió: el teléfono también crea y
-- edita conceptos de presupuesto, decisión del dueño del 12/dic/2026). Lo decide el rol y el permiso del libro (`fin_puede`).
-- La tablet pública de la casa y la cuidadora no tienen Finanzas y no pueden (prueba 165).
-- Una cola sin conexión que reenvíe un INSERT viejo (sin `grupo`) sigue valiendo: el campo toma `otro`.
-- Sin secretos ni datos reales.
-- =============================================================================

create domain public.fin_grupo_compromiso as text
  check (value in ('vivienda', 'servicios', 'suscripcion', 'seguro', 'otro'));
comment on domain public.fin_grupo_compromiso is
  'Grupo del compromiso para mostrar y sumar (vivienda, servicios, suscripción, seguro u otro). Ortogonal a tipo '
  '(fija o reserva): no cambia ningún total de la cascada.';

alter table public.fin_compromisos
  add column grupo public.fin_grupo_compromiso not null default 'otro';
comment on column public.fin_compromisos.grupo is
  'Grupo de presentación. Los compromisos anteriores a la migración 20261180 quedan en otro (no se adivina). '
  'Lo cambia quien administra el libro.';

grant insert (grupo), update (grupo) on public.fin_compromisos to authenticated;
