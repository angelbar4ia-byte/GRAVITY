-- =============================================================================
-- Presupuesto · corrige H-R1 de la revisión de cierre (docs/revisiones/fase-8-finanzas-presupuesto-cierre.md)
-- =============================================================================
-- fin_prevision_apartados(p_libro): el saldo apartado de TODOS los sobres abiertos (estado 'apartando') de un libro en una sola
-- llamada, en lugar de una llamada a fin_prevision_apartado por sobre en cada recarga. No duplica la fórmula: llama por dentro a
-- fin_prevision_apartado, así que cada valor es idéntico al de esa función.
-- Seguridad: igual que fin_prevision_apartado, security invoker (la RLS de quien llama decide qué filas ve) con search_path fijo;
-- además exige fin_puede(libro, 'leer') al inicio: quien no lee el libro, un libro inexistente o de otro hogar reciben 42501 con
-- el mismo mensaje (no se revela si el libro existe). Un libro nulo es 22023. Los mensajes no llevan cifras ni nombres.
-- Concedida solo a authenticated (revoke a public, anon y service_role). No escribe nada, no toca la bitácora ni los avisos.
-- Sin secretos ni datos reales.
-- =============================================================================

create function public.fin_prevision_apartados(p_libro uuid)
returns table (sobre_id uuid, apartado_centavos bigint)
language plpgsql stable
set search_path = ''
as $$
begin
  if p_libro is null then
    raise exception using errcode = '22023', message = 'Falta el libro.';
  end if;
  if not public.fin_puede(p_libro, 'leer') then
    raise exception using errcode = '42501', message = 'Sin permiso para ver los sobres de ese libro.';
  end if;
  return query
    select s.id, public.fin_prevision_apartado(s.id)
      from public.fin_sobres_prevision s
     where s.libro_id = p_libro and s.estado = 'apartando'
     order by s.vencimiento, s.id;
end
$$;
comment on function public.fin_prevision_apartados(uuid) is
  'Saldo apartado calculado de todos los sobres abiertos (apartando) de un libro, en una llamada: (sobre_id, apartado_centavos), igual a '
  'fin_prevision_apartado por sobre. Leer el libro; 42501 sin permiso o libro ajeno; 22023 si falta el libro. Security invoker.';

revoke execute on function public.fin_prevision_apartados(uuid) from public, anon, authenticated, service_role;
grant execute on function public.fin_prevision_apartados(uuid) to authenticated;
