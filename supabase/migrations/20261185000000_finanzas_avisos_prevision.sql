-- =============================================================================
-- GRAVITY · Finanzas · Sección «Presupuesto» (etapa 2, servidor A): los AVISOS de pagos grandes (D20)
-- (docs/specs/fase-8-finanzas-presupuesto-seccion.md, 6 y 8.1; decisión del dueño del 12/dic/2026; D3, D6, D20, D32)
-- =============================================================================
-- Qué hace (hacia adelante; no edita ninguna migración anterior):
--   1. Catálogo CERRADO: dos tipos nuevos, `sobre_no_alcanza` y `sobre_vence` (restricción `avisos_tipo_check`), los dos IMPORTANTES
--      (nunca críticos), silenciables en las preferencias. Sin cifras, sin «$» y sin nombres de gasto ni de cuenta: objeto `libro`,
--      clave solo con ids y fecha.
--        sobre_no_alcanza  clave `sobre_no_alcanza:<libro>-<sobre>:<lunes>`  lo EMITE la app con `fin_emitir_aviso` (el cálculo
--                          de «no alcanza» es del dominio): entra a `avisos_tipo_emitible`.
--        sobre_vence       clave `sobre_vence:<libro>-<sobre>:<fecha del aviso>`  lo GENERA el servidor (`avisos_generar_prevision`,
--                          cada hora) 4 semanas (28 días) y 1 semana (7 días) antes del vencimiento AJUSTADO a día hábil.
--   2. Destinatarios (decisión del dueño): TODOS los que escriben en el libro (`fin_personas_que_escriben`), no solo quien administra:
--      rama nueva en `fin_avisos_destinatarios`. Nunca la maestra que no es dueña, ni familiar, cuidador o Casa. Con Papá
--      DESCONECTADO el libro representado no tiene destinatarios (misma regla que ya existía) y `avisos_insertar` no inserta nada.
--   3. `fin_prevision_aviso_titulo` y `fin_prevision_aviso_frase`: el texto fijo de cada aviso (título de hasta 40 caracteres, sin dígitos,
--      sin «$»), para que el contrato sea verificable en el servidor como el de la conciliación.
--   4. `fin_prevision_vencimiento_ajustado(hogar, fecha, regla)`: la fecha de un pago ajustada con los días inhábiles del hogar.
--   5. `avisos_generar_prevision(p_ahora)` y su tarea de pg_cron (`avisos-prevision`, cada hora al minuto 20): idempotente por clave,
--      respeta el silencio y el tope diario (los pone `avisos_insertar`), cancela los avisos pendientes de una fecha que cambió o de un
--      sobre que ya no está abierto, y no avisa de lo vencido.
--   Se redefinen con el mismo cuerpo anterior más lo nuevo: `avisos_severidad` (20261162), `avisos_tipo_emitible` (20261151),
--   `fin_avisos_destinatarios` (20261173) y `avisos_actualizar_preferencias` (20261162).
-- La frase fija de cada aviso vive también en la app (catalogo_avisos.dart, plataforma): por Firebase solo viaja {v, id}.
-- Sin secretos ni datos reales.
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
  'movimiento_fuera_de_estado', 'linea_sin_capturar',
  'sobre_no_alcanza', 'sobre_vence'));

-- Severidad: IMPORTANTE (nunca crítica), como la conciliación.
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
                    'movimiento_fuera_de_estado', 'linea_sin_capturar',
                    'sobre_no_alcanza', 'sobre_vence')
      then 'importante'
    else 'informativa' end
$$;

-- Lo que la app puede emitir: sobre_no_alcanza (lo calcula el dominio en el dispositivo).
create or replace function public.avisos_tipo_emitible(p_tipo text)
returns boolean
language sql immutable
set search_path = ''
as $$
  select p_tipo in ('protegido_riesgo', 'flujo_negativo', 'abono_bajo_minimo', 'partida_100', 'partida_80',
                    'fondo_bajo', 'uso_limite', 'aportacion_pendiente', 'conciliacion_pendiente',
                    'fuga_por_reconocer', 'fuga_revision_mensual', 'deuda_en_vigilancia', 'deuda_se_volvio_mala',
                    'ingreso_por_repartir', 'ingreso_anulado_con_reparto',
                    'sobre_no_alcanza')
$$;

-- Destinatarios: todos los que escriben en el libro.
create or replace function public.fin_avisos_destinatarios(p_libro_id uuid, p_tipo text, p_actor uuid default null)
returns setof uuid
language plpgsql stable security definer
set search_path = ''
as $$
declare
  v_libro public.fin_libros%rowtype;
begin
  select * into v_libro from public.fin_libros l where l.id = p_libro_id;
  if not found then
    return;
  end if;
  -- Papá desconectado (D32, D36): el libro representado no avisa a nadie (sin fila de la bandera = desconectado).
  if v_libro.tipo = 'representado' and not public.ali_papa_conectado(v_libro.hogar_id) then
    return;
  end if;
  -- Pagos grandes (decisión del dueño, 12/dic/2026): a TODOS los que escriben en el libro, no solo a quien administra.
  if p_tipo in ('sobre_no_alcanza', 'sobre_vence') then
    return query select * from public.fin_personas_que_escriben(p_libro_id);
    return;
  end if;
  -- Quien registró (partida al 80 %, y al 100 % junto con el titular).
  if p_tipo = 'partida_80' or (p_tipo = 'partida_100' and v_libro.tipo = 'compartido') then
    if p_actor is not null and public.fin_destinatario_valido(v_libro.hogar_id, p_actor) then
      return next p_actor;
    end if;
    return;
  end if;
  return query
  with candidatos as (
    select v_libro.titular_id as persona_id where v_libro.tipo = 'personal'
    union
    select m.persona_id from public.fin_libro_miembros m
     where v_libro.tipo = 'compartido' and m.libro_id = p_libro_id and m.desde <= now()
       and (m.hasta is null or m.hasta > now())
    union
    select m.persona_id from public.fin_libro_miembros m
     where v_libro.tipo = 'representado' and m.libro_id = p_libro_id and m.papel = 'albacea'
       and m.desde <= now() and (m.hasta is null or m.hasta > now())
       and public.fin_destinatario_valido(v_libro.hogar_id, m.persona_id)
    union
    select m.persona_id from public.fin_libro_miembros m
     where v_libro.tipo = 'representado' and m.libro_id = p_libro_id and m.papel = 'albacea_suplente'
       and m.desde <= now() and (m.hasta is null or m.hasta > now())
       and public.fin_destinatario_valido(v_libro.hogar_id, m.persona_id)
       and not exists (select 1 from public.fin_libro_miembros a
                        where a.libro_id = p_libro_id and a.papel = 'albacea' and a.desde <= now()
                          and (a.hasta is null or a.hasta > now())
                          and public.fin_destinatario_valido(v_libro.hogar_id, a.persona_id))
  )
  select c.persona_id from candidatos c
   where c.persona_id is not null and public.fin_destinatario_valido(v_libro.hogar_id, c.persona_id)
  union
  select p_actor where p_tipo in ('partida_100', 'fuga_por_reconocer') and p_actor is not null
                   and public.fin_destinatario_valido(v_libro.hogar_id, p_actor);
end
$$;

-- Preferencias: los dos tipos nuevos se pueden silenciar (suenan menos, siguen en la bandeja).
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
             'movimiento_fuera_de_estado', 'linea_sin_capturar',
             'sobre_no_alcanza', 'sobre_vence')) then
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

-- 2. Textos fijos --------------------------------------------------------------------------------------------------------
create function public.fin_prevision_aviso_titulo(p_tipo text)
returns text
language sql immutable
set search_path = ''
as $$
  select case p_tipo
    when 'sobre_no_alcanza' then 'Revisa tus pagos grandes'
    when 'sobre_vence'      then 'Se acerca un pago grande'
  end
$$;
create function public.fin_prevision_aviso_frase(p_tipo text)
returns text
language sql immutable
set search_path = ''
as $$
  select case p_tipo
    when 'sobre_no_alcanza' then 'Un pago grande necesita más ahorro cada semana.'
    when 'sobre_vence'      then 'Un pago grande vence pronto. Revisa si el sobre alcanza.'
  end
$$;
comment on function public.fin_prevision_aviso_titulo(text) is
  'Título genérico (D20) del push de un pago grande: hasta 40 caracteres, sin dígitos, sin «$», sin nombres de gasto ni de cuenta.';
comment on function public.fin_prevision_aviso_frase(text) is
  'Frase fija completa que se ve al abrir el aviso de un pago grande. Sin importes ni nombres.';

-- 3. La fecha ajustada a día hábil ---------------------------------------------------------------------------------------
-- sin_cambio: la misma fecha; siguiente_dia_habil y dia_habil_anterior: si cae en sábado, domingo o día inhábil ACTIVO del hogar
-- se mueve al día hábil siguiente o al anterior. Mismo criterio que fin_siguiente_dia_habil (20261102).
create function public.fin_prevision_vencimiento_ajustado(p_hogar_id uuid, p_fecha date, p_regla text)
returns date
language plpgsql stable security definer
set search_path = ''
as $$
declare
  v_d   date := p_fecha;
  v_paso integer := case p_regla when 'dia_habil_anterior' then -1 else 1 end;
begin
  if p_fecha is null or p_regla is null or p_regla = 'sin_cambio' then
    return p_fecha;
  end if;
  while extract(isodow from v_d) in (6, 7)
        or exists (select 1 from public.fin_dias_inhabiles i where i.hogar_id = p_hogar_id and i.fecha = v_d and i.activo) loop
    v_d := v_d + v_paso;
  end loop;
  return v_d;
end
$$;
comment on function public.fin_prevision_vencimiento_ajustado(uuid, date, text) is
  'La fecha de un pago ajustada con la regla del gasto (siguiente día hábil, día hábil anterior o sin cambio) y los días inhábiles activos '
  'del hogar. Interna: la API no la ejecuta.';

-- 4. El generador de «se acerca un pago grande» ----------------------------------------------------------------------------
create function public.avisos_generar_prevision(p_ahora timestamptz default now())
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
  v_venc     date;
  v_dias     integer;
  v_fecha    date;
  v_clave    text;
  v_ts       timestamptz;
  v_creados  integer := 0;
  v_vigentes text[] := '{}';
begin
  for r in
    select s.id as sobre_id, s.hogar_id, s.libro_id, s.vencimiento, g.regla_inhabil
      from public.fin_sobres_prevision s
      join public.fin_gastos_previsibles g on g.id = s.gasto_id and g.activo
      join public.fin_libros l on l.id = s.libro_id and l.activo
     where s.estado = 'apartando'
       and s.vencimiento between v_hoy - 10 and v_hoy + 45
     order by s.libro_id, s.id
  loop
    v_venc := public.fin_prevision_vencimiento_ajustado(r.hogar_id, r.vencimiento, r.regla_inhabil);
    if v_venc < v_hoy then
      continue;                                -- lo vencido sin pagar no genera más avisos: se ve en «Lo que falta»
    end if;
    foreach v_dias in array array[28, 7] loop
      v_fecha := v_venc - v_dias;
      v_clave := 'sobre_vence:' || r.libro_id::text || '-' || r.sobre_id::text || ':' || v_fecha::text;
      v_vigentes := v_vigentes || v_clave;
      for v_pers in select * from public.fin_personas_que_escriben(r.libro_id, p_ahora) loop
        select * into v_pref from public.avisos_preferencias p where p.persona_id = v_pers;
        v_zona := coalesce(v_pref.zona_horaria, 'America/Mexico_City');
        v_ts := (v_fecha + coalesce(v_pref.hora_vencimientos, time '09:00')) at time zone v_zona;
        -- Solo los avisos que aún no pasaron: lo atrasado no se recupera.
        if v_ts > p_ahora
           and public.avisos_insertar(r.hogar_id, v_pers, 'finanzas', 'sobre_vence', r.libro_id, 'libro', r.libro_id,
                                      v_clave, v_ts, null, p_ahora) then
          v_creados := v_creados + 1;
        end if;
      end loop;
    end loop;
  end loop;

  -- Lo que ya no aplica (la fecha cambió, el sobre se pagó o se canceló, el gasto se dio de baja, el libro se archivó) y todavía
  -- no salió, se cancela.
  update public.avisos a set estado = 'cancelada'
   where a.tipo = 'sobre_vence' and a.estado in ('pendiente', 'agrupada', 'pospuesta') and a.clave <> all (v_vigentes);
  return v_creados;
end
$$;
comment on function public.avisos_generar_prevision(timestamptz) is
  'Cada hora (pg_cron). Por cada sobre de pagos grandes ABIERTO de un gasto activo: un aviso sobre_vence 28 y 7 días antes de su vencimiento '
  'ajustado a día hábil, a TODOS los que escriben en el libro, a la hora de vencimientos de cada quien; solo los que aún no pasaron; nada '
  'de lo ya vencido. Sin cifras ni nombres. Idempotente por clave (sobre_vence:<libro>-<sobre>:<fecha>). Cancela los pendientes que ya no '
  'aplican. Con Papá desconectado no inserta nada de su libro. p_ahora es solo para pruebas.';

-- 5. Tarea programada ----------------------------------------------------------------------------------------------------
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('avisos-prevision', '20 * * * *', 'select public.avisos_generar_prevision()');
  end if;
end
$$;

-- 6. Privilegios ---------------------------------------------------------------------------------------------------------
revoke execute on function
  public.fin_prevision_aviso_titulo(text), public.fin_prevision_aviso_frase(text),
  public.fin_prevision_vencimiento_ajustado(uuid, date, text), public.avisos_generar_prevision(timestamptz)
  from public, anon, authenticated, service_role;
