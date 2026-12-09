-- =============================================================================
-- GRAVITY · Finanzas · Fase 8: avisos de la conciliación con el estado de cuenta
-- (docs/specs/fase-8-finanzas-conciliacion-estado-cuenta.md, 6.2, 6.3 y 6.5; D36 «Conciliación (P-C4 a P-C8)» y «cierre»; D3, D6, D19, D20)
-- =============================================================================
-- Qué hace (hacia adelante):
--
-- 1. Dos tipos nuevos en el catálogo CERRADO de avisos, de severidad IMPORTANTE (nunca crítica) y que el SERVIDOR genera (la app no los
--    emite: no entran en `avisos_tipo_emitible`):
--      movimiento_fuera_de_estado   «Revisa tu tarjeta: hay movimientos que registraste y no salen en el estado de cuenta.»
--      linea_sin_capturar           «Revisa tu tarjeta: el banco cobró algo que no tienes capturado.»          (P-C3)
--    Los avisos no tienen columnas de monto, de nombre ni de texto (D3, D20): el texto vive en el catálogo de la app. Aquí
--    `fin_conciliacion_aviso_titulo` y `fin_conciliacion_aviso_frase` dejan el contrato verificable en el servidor: el título del push
--    es discreto («Revisa tu tarjeta», «Revisa los cobros de tu tarjeta»: hasta 40 caracteres, sin dígitos ni «$»), la frase completa se
--    ve al abrir el aviso; ninguna lleva cifras, comercios ni el nombre de la tarjeta. El aviso apunta a la deuda (objeto 'deuda').
-- 2. `fin_personas_que_escriben(libro)`: QUIÉNES reciben el aviso (D36, P-C6: TODOS los que escriben en el libro, no solo quien
--    registró el movimiento). Es la regla de `fin_puede(libro, 'escribir')` evaluada por persona (la función de la regla mira la
--    sesión, y aquí no hay sesión): libro activo; titular, miembro o albacea vigente (el suplente solo sin albacea vigente); con un
--    rol que escribe Finanzas; sin la cuenta maestra que no es la dueña (solo lectura). NUNCA recibe: un lector (el que ve un compartido
--    público sin ser miembro), la pareja en el libro personal de la dueña, la cuenta maestra, el familiar, el cuidador, Casa ni quien
--    ya no escribe en ese libro.
-- 3. `avisos_generar_conciliacion_ec(p_ahora)` (cada hora, como `avisos_generar_vencimientos`): para el corte vigente de cada tarjeta
--    CONCILIADO (fin_cortes_conciliados), con `corte < hoy < fecha límite de pago`:
--      · aviso `:1`: movimientos que siguen `fuera` sin resolver (vigente de cada movimiento frente al corte, ni anulado) y/o líneas del
--        estado sin capturar; solo si se concilió ANTES de la fecha límite;
--      · recordatorio `:2` a `límite − 3 días`, solo si sigue abierto y se concilió antes de esa fecha;
--      · desde la fecha límite, NINGÚN aviso más (queda la insignia en la app);
--      · «no parece confiable» (6 o más comparables y más de la mitad con vínculo `fuera` alguna vez): no avisa;
--      · UN aviso por tarjeta, corte y tipo, aunque haya varios movimientos: clave `fuera_ec:<deuda>:<corte>:<n>` y
--        `falta_ec:<deuda>:<corte>:<n>`, única por persona (idempotente); se respetan las horas silenciosas, el tope diario de tres
--        avisos no críticos y la exclusión de la tablet pública (lo hace el envío) de `avisos_insertar`;
--      · lo que ya no aplica (se resolvió todo, ya no es confiable, pasó la fecha límite) cancela los avisos todavía no enviados.
--    El servidor SOLO lee ids, resultados, fechas y contadores: no lee importes ni textos de comercios para avisar.
-- 4. Las dos clases se pueden silenciar desde las preferencias (suena menos; sigue en la bandeja).
-- 5. pg_cron (si existe): `avisos-conciliacion-ec` cada hora, en el minuto 10.
--
-- Sin cifras, comercios ni nombres de tarjeta en ningún aviso. Sin secretos ni datos reales.
-- =============================================================================

-- 1. Catálogo cerrado ----------------------------------------------------------------------------------------------------
alter table public.avisos drop constraint avisos_tipo_check;
alter table public.avisos add constraint avisos_tipo_check check (tipo in (
  'pago_proximo', 'limite_tarjeta', 'pago_vencido', 'protegido_riesgo', 'flujo_negativo',
  'abono_bajo_minimo', 'partida_100', 'partida_80', 'ingreso_retrasado', 'fondo_bajo', 'uso_limite',
  'aportacion_pendiente', 'conciliacion_pendiente', 'salida_libro_representado',
  'retiro_bolsa_compartida', 'resumen_lunes', 'recordatorio_cierre', 'base_80', 'base_90',
  'solicitud_vista', 'cambio_urgente_cuidados', 'recordatorio_toma',
  'compra_papa_albacea', 'votacion_abierta', 'votacion_empate', 'reposicion_suplemento',
  'transferencia_pendiente',
  'fuga_por_reconocer', 'fuga_revision_mensual', 'deuda_en_vigilancia', 'deuda_se_volvio_mala',
  'ingreso_por_repartir', 'ingreso_anulado_con_reparto',
  'movimiento_fuera_de_estado', 'linea_sin_capturar'));

-- Severidad: igual que la versión de 20261147 más los dos tipos nuevos, IMPORTANTES (nunca críticos).
create or replace function public.avisos_severidad(p_tipo text)
returns text
language sql immutable
set search_path = ''
as $$
  select case
    when p_tipo in ('pago_proximo', 'limite_tarjeta', 'pago_vencido', 'protegido_riesgo', 'flujo_negativo',
                    'abono_bajo_minimo', 'base_90', 'solicitud_vista', 'cambio_urgente_cuidados',
                    'deuda_se_volvio_mala') then 'critica'
    when p_tipo in ('partida_100', 'ingreso_retrasado', 'fondo_bajo', 'salida_libro_representado', 'base_80',
                    'recordatorio_toma', 'compra_papa_albacea', 'reposicion_suplemento', 'transferencia_pendiente',
                    'fuga_por_reconocer', 'deuda_en_vigilancia',
                    'movimiento_fuera_de_estado', 'linea_sin_capturar')
      then 'importante'
    else 'informativa' end
$$;

-- Texto del aviso (D20): título discreto para el push (hasta 40 caracteres, sin dígitos, sin «$», sin nombres) y la frase completa que se
-- ve al abrirlo. La app tiene su propio catálogo; esto deja el contrato verificable en el servidor. Nulo para cualquier otro tipo.
create function public.fin_conciliacion_aviso_titulo(p_tipo text)
returns text
language sql immutable
set search_path = ''
as $$
  select case p_tipo
    when 'movimiento_fuera_de_estado' then 'Revisa tu tarjeta'
    when 'linea_sin_capturar'         then 'Revisa los cobros de tu tarjeta'
  end
$$;
create function public.fin_conciliacion_aviso_frase(p_tipo text)
returns text
language sql immutable
set search_path = ''
as $$
  select case p_tipo
    when 'movimiento_fuera_de_estado'
      then 'Revisa tu tarjeta: hay movimientos que registraste y no salen en el estado de cuenta.'
    when 'linea_sin_capturar'
      then 'Revisa tu tarjeta: el banco cobró algo que no tienes capturado.'
  end
$$;
comment on function public.fin_conciliacion_aviso_titulo(text) is
  'Título genérico (D20, D36) del push de la conciliación: «Revisa tu tarjeta» y «Revisa los cobros de tu tarjeta». Sin cifras, comercios ni nombre de tarjeta.';
comment on function public.fin_conciliacion_aviso_frase(text) is
  'Frase fija completa (spec de conciliación, 6.3, y P-C3) que se ve al abrir el aviso. Sin importes, comercios ni nombre de tarjeta.';

-- Preferencias: las dos clases nuevas se pueden silenciar (suena menos, sigue en la bandeja). Igual que la versión de 20261151 más los tipos.
create or replace function public.avisos_actualizar_preferencias(
  p_zona_horaria text default null, p_silencio_desde time default null, p_silencio_hasta time default null,
  p_criticas_en_silencio boolean default null, p_tope_no_criticas integer default null,
  p_hora_vencimientos time default null, p_resumen_lunes time default null,
  p_recordatorio_cierre_dia integer default null, p_recordatorio_cierre_hora time default null,
  p_tipos_silenciados text[] default null, p_pulsera_texto_corto boolean default null)
returns void
language plpgsql volatile security definer
set search_path = ''
as $$
declare
  v_persona uuid := public.persona_actual();
begin
  if not exists (select 1 from public.avisos_preferencias p where p.persona_id = v_persona) then
    raise exception using errcode = '42501', message = 'Esta cuenta no tiene preferencias de avisos de dinero.';
  end if;
  if p_zona_horaria is not null and not exists (select 1 from pg_catalog.pg_timezone_names z where z.name = p_zona_horaria) then
    raise exception using errcode = '22023', message = 'Zona horaria desconocida.';
  end if;
  if p_tope_no_criticas is not null and p_tope_no_criticas not between 0 and 10 then
    raise exception using errcode = '22023', message = 'El tope va de 0 a 10.';
  end if;
  if p_recordatorio_cierre_dia is not null and p_recordatorio_cierre_dia not between 1 and 7 then
    raise exception using errcode = '22023', message = 'El día del recordatorio va de 1 (lunes) a 7 (domingo).';
  end if;
  if p_tipos_silenciados is not null and exists (
      select 1 from unnest(p_tipos_silenciados) t
       where t is null or t not in ('pago_proximo', 'limite_tarjeta', 'pago_vencido', 'protegido_riesgo', 'flujo_negativo',
             'abono_bajo_minimo', 'partida_100', 'partida_80', 'ingreso_retrasado', 'fondo_bajo', 'uso_limite',
             'aportacion_pendiente', 'conciliacion_pendiente', 'salida_libro_representado', 'retiro_bolsa_compartida',
             'resumen_lunes', 'recordatorio_cierre',
             'hab_bloque', 'hab_lectura', 'hab_momento', 'hab_reservado', 'hab_revision_pre', 'hab_revision', 'hab_cierre_dia',
             'fuga_por_reconocer', 'fuga_revision_mensual', 'deuda_en_vigilancia', 'deuda_se_volvio_mala',
             'ingreso_por_repartir', 'ingreso_anulado_con_reparto',
             'movimiento_fuera_de_estado', 'linea_sin_capturar')) then
    raise exception using errcode = '22023', message = 'Tipo de aviso desconocido.';
  end if;
  if coalesce(p_silencio_desde, (select q.silencio_desde from public.avisos_preferencias q where q.persona_id = v_persona))
     = coalesce(p_silencio_hasta, (select q.silencio_hasta from public.avisos_preferencias q where q.persona_id = v_persona)) then
    raise exception using errcode = '22023', message = 'Las horas silenciosas no pueden empezar y terminar a la misma hora.';
  end if;
  update public.avisos_preferencias p
     set zona_horaria = coalesce(p_zona_horaria, p.zona_horaria),
         silencio_desde = coalesce(p_silencio_desde, p.silencio_desde),
         silencio_hasta = coalesce(p_silencio_hasta, p.silencio_hasta),
         criticas_en_silencio = coalesce(p_criticas_en_silencio, p.criticas_en_silencio),
         tope_no_criticas = coalesce(p_tope_no_criticas, p.tope_no_criticas),
         hora_vencimientos = coalesce(p_hora_vencimientos, p.hora_vencimientos),
         resumen_lunes = coalesce(p_resumen_lunes, p.resumen_lunes),
         recordatorio_cierre_dia = coalesce(p_recordatorio_cierre_dia, p.recordatorio_cierre_dia),
         recordatorio_cierre_hora = coalesce(p_recordatorio_cierre_hora, p.recordatorio_cierre_hora),
         tipos_silenciados = coalesce(p_tipos_silenciados, p.tipos_silenciados),
         pulsera_texto_corto = coalesce(p_pulsera_texto_corto, p.pulsera_texto_corto)
   where p.persona_id = v_persona;
end
$$;

-- 2. Quiénes escriben en un libro ----------------------------------------------------------------------------------------
-- La regla de fin_puede(libro, 'escribir') por persona. Interna: la API no la ejecuta.
create function public.fin_personas_que_escriben(p_libro_id uuid, p_ahora timestamptz default now())
returns setof uuid
language sql stable security definer
set search_path = ''
as $$
  select distinct m.persona_id
  from public.fin_libros l
  join public.fin_libro_miembros m
    on m.libro_id = l.id and m.desde <= p_ahora and (m.hasta is null or m.hasta > p_ahora)
  where l.id = p_libro_id
    and l.activo                                                         -- un libro archivado es de solo lectura
    and public.fin_destinatario_valido(l.hogar_id, m.persona_id)         -- adulto con Finanzas y no la maestra que no es dueña
    and exists (select 1                                                 -- con un rol que ESCRIBE Finanzas
                  from public.membresias ms
                  join public.permisos_rol pr on pr.rol = ms.rol and pr.modulo = 'finanzas' and pr.accion = 'escribir'
                 where ms.hogar_id = l.hogar_id and ms.persona_id = m.persona_id and ms.activa
                   and ms.desde <= now() and (ms.hasta is null or ms.hasta > now())
                   and pr.alcance in ('propio', 'total'))
    and (m.papel in ('titular', 'miembro', 'albacea')
         or (m.papel = 'albacea_suplente'                                -- el suplente solo sin albacea vigente
             and not exists (select 1 from public.fin_libro_miembros a
                              where a.libro_id = l.id and a.papel = 'albacea'
                                and a.desde <= p_ahora and (a.hasta is null or a.hasta > p_ahora)
                                and public.fin_adulto_con_finanzas(l.hogar_id, a.persona_id))))
$$;
comment on function public.fin_personas_que_escriben(uuid, timestamptz) is
  'Las personas que escriben hoy en un libro: la regla de fin_puede(libro, escribir) evaluada por persona (sin sesión). Destinatarios de los '
  'avisos de la conciliación (D36: todos los que escriben, no solo quien registró). Interna.';

-- 3. El generador --------------------------------------------------------------------------------------------------------
create function public.avisos_generar_conciliacion_ec(p_ahora timestamptz default now())
returns integer
language plpgsql volatile security definer
set search_path = ''
as $$
declare
  r          record;
  v_pers     uuid;
  v_pref     public.avisos_preferencias%rowtype;
  v_zona     text;
  v_hoy      date := (p_ahora at time zone 'America/Mexico_City')::date;
  v_creados  integer := 0;
  v_fuera    integer;
  v_alguna   integer;
  v_vigentes text[] := '{}';
  v_tipo     text;
  v_prefijo  text;
  v_abiertos integer;
  v_aviso_2  date;
  v_n        integer;
  v_ts       timestamptz;
begin
  for r in
    select c.hogar_id, c.libro_id, c.deuda_id, c.fecha_corte, e.fecha_limite_pago,
           c.comparables, c.lineas_sin_capturar,
           (c.registrado_en at time zone 'America/Mexico_City')::date as conciliado_el
      from (select distinct on (x.deuda_id, x.fecha_corte) x.*
              from public.fin_cortes_conciliados x
             order by x.deuda_id, x.fecha_corte, x.registrado_en desc, x.id desc) c
      join (select distinct on (y.deuda_id, y.fecha_corte) y.*
              from public.fin_estados_cuenta y
             order by y.deuda_id, y.fecha_corte, y.registrado_en desc, y.id desc) e
        on e.deuda_id = c.deuda_id and e.fecha_corte = c.fecha_corte
      join public.fin_libros l on l.id = c.libro_id and l.activo
      join public.fin_deudas d on d.libro_id = c.libro_id and d.id = c.deuda_id and d.activa and d.clase = 'tarjeta'
     where c.fecha_corte < v_hoy and v_hoy < e.fecha_limite_pago       -- después del corte y antes de la fecha límite
       and c.registrado_en is not null
     order by c.deuda_id, c.fecha_corte
  loop
    -- Se concilió antes de la fecha límite (si no, solo hay insignia en la app).
    if not (r.conciliado_el < r.fecha_limite_pago) then
      continue;
    end if;

    -- «No parece confiable»: 6 o más comparables y más de la mitad con un vínculo `fuera` alguna vez → no se avisa nada.
    select count(distinct v.movimiento_id) into v_alguna
      from public.fin_vinculos_estado_cuenta v
     where v.deuda_id = r.deuda_id and v.fecha_corte = r.fecha_corte and v.resultado = 'fuera';
    if r.comparables >= 6 and v_alguna * 2 > r.comparables then
      continue;
    end if;

    -- Movimientos que siguen `fuera` sin resolver: el vínculo vigente de cada uno es `fuera` y no está anulado.
    select count(*) into v_fuera
      from (select distinct on (v.movimiento_id) v.movimiento_id, v.resultado
              from public.fin_vinculos_estado_cuenta v
             where v.deuda_id = r.deuda_id and v.fecha_corte = r.fecha_corte
             order by v.movimiento_id, v.registrado_en desc, v.id desc) q
     where q.resultado = 'fuera'
       and not exists (select 1 from public.fin_movimientos a where a.anula_a = q.movimiento_id);

    v_aviso_2 := r.fecha_limite_pago - 3;

    foreach v_tipo in array array['movimiento_fuera_de_estado', 'linea_sin_capturar'] loop
      v_abiertos := case v_tipo when 'movimiento_fuera_de_estado' then v_fuera else r.lineas_sin_capturar end;
      v_prefijo  := case v_tipo when 'movimiento_fuera_de_estado' then 'fuera_ec' else 'falta_ec' end;
      if v_abiertos <= 0 then
        continue;
      end if;
      v_vigentes := v_vigentes || (v_prefijo || ':' || r.deuda_id::text || ':' || r.fecha_corte::text);

      for v_pers in select * from public.fin_personas_que_escriben(r.libro_id, p_ahora) loop
        -- Aviso `:1`: sale desde que se concilia (las horas silenciosas y el tope diario los pone avisos_insertar).
        if public.avisos_insertar(r.hogar_id, v_pers, 'finanzas', v_tipo, r.libro_id, 'deuda', r.deuda_id,
             v_prefijo || ':' || r.deuda_id::text || ':' || r.fecha_corte::text || ':1', p_ahora, null, p_ahora) then
          v_creados := v_creados + 1;
        end if;
        -- Recordatorio `:2` a límite − 3 días (a la hora de vencimientos de la persona), solo si se concilió antes de esa fecha.
        if v_hoy >= v_aviso_2 and r.conciliado_el < v_aviso_2 then
          select * into v_pref from public.avisos_preferencias p where p.persona_id = v_pers;
          v_zona := coalesce(v_pref.zona_horaria, 'America/Mexico_City');
          v_ts := (v_aviso_2 + coalesce(v_pref.hora_vencimientos, time '09:00')) at time zone v_zona;
          if public.avisos_insertar(r.hogar_id, v_pers, 'finanzas', v_tipo, r.libro_id, 'deuda', r.deuda_id,
               v_prefijo || ':' || r.deuda_id::text || ':' || r.fecha_corte::text || ':2', v_ts, null, p_ahora) then
            v_creados := v_creados + 1;
          end if;
        end if;
      end loop;
    end loop;
  end loop;

  -- Lo que ya no aplica (se resolvió todo, dejó de ser confiable, pasó la fecha límite o el estado cambió): se cancelan los avisos
  -- de la conciliación que todavía no salieron.
  update public.avisos a set estado = 'cancelada'
   where a.tipo in ('movimiento_fuera_de_estado', 'linea_sin_capturar')
     and a.estado in ('pendiente', 'agrupada', 'pospuesta')
     and (split_part(a.clave, ':', 1) || ':' || split_part(a.clave, ':', 2) || ':' || split_part(a.clave, ':', 3)) <> all (v_vigentes);
  get diagnostics v_n = row_count;
  return v_creados;
end
$$;
comment on function public.avisos_generar_conciliacion_ec(timestamptz) is
  'Cada hora (pg_cron). Por cada corte conciliado entre el corte y la fecha límite de pago: UN aviso por tarjeta, corte y tipo '
  '(movimiento_fuera_de_estado: movimientos que siguen fuera; linea_sin_capturar: líneas del banco sin capturar) a TODOS los que escriben '
  'en el libro, y un recordatorio a límite − 3 días; ninguno desde la fecha límite ni si «no parece confiable». Sin cifras, comercios ni '
  'nombre de tarjeta. Idempotente por clave (fuera_ec / falta_ec : deuda : corte : n). p_ahora es solo para pruebas.';

-- 4. Tarea programada ----------------------------------------------------------------------------------------------------
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('avisos-conciliacion-ec', '10 * * * *', 'select public.avisos_generar_conciliacion_ec()');
  end if;
end
$$;

-- 5. Privilegios ---------------------------------------------------------------------------------------------------------
revoke execute on function
  public.fin_personas_que_escriben(uuid, timestamptz), public.avisos_generar_conciliacion_ec(timestamptz),
  public.fin_conciliacion_aviso_titulo(text), public.fin_conciliacion_aviso_frase(text)
  from public, anon, authenticated, service_role;
