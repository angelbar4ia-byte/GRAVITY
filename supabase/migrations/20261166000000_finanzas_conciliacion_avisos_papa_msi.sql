-- =============================================================================
-- GRAVITY · Finanzas · Fase 8: el generador de avisos de la conciliación respeta «Papá desconectado» y las reglas de los MSI
-- (D32; D36 «Servidor de la conciliación»; docs/specs/fase-8-finanzas-conciliacion-estado-cuenta.md, 6, 13.3 y 13.7, P-C11 y P-C13; D3, D6, D19, D20)
-- =============================================================================
-- Reemplaza `avisos_generar_conciliacion_ec(timestamptz)` (create or replace; misma firma, mismo valor de retorno, mismas claves
-- `fuera_ec:<deuda>:<corte>:<n>` y `falta_ec:<deuda>:<corte>:<n>`, mismas ventanas, mismos destinatarios, mismo tope diario, mismas horas
-- silenciosas). Dos reglas nuevas y nada más:
--
-- 1. PAPÁ DESCONECTADO (D32/D36). Un libro REPRESENTADO (el de Papá) solo genera estos avisos si el hogar tiene la bandera
--    `hogar_conexion_papa.conectado = true` (migración 20261164; sin fila = desconectado, por omisión). Con la bandera apagada el corte
--    se salta por completo: no se crea ni `:1` ni `:2`, y lo que había pendiente de ese libro se CANCELA en la misma corrida (la cancelación
--    final cancela todo lo pendiente cuya clave ya no está vigente); además apagar la bandera cancela al instante (disparador de
--    20261164). No se borra ninguna fila ni se toca un aviso ya enviado o leído. Los libros personales y compartidos no cambian.
-- 2. MSI (P-C11, P-C13; spec 13.3 y 13.7). El vínculo vigente de cada OBJETO (movimiento o compra a meses) frente a un corte es el más
--    reciente. Un MSI cuenta como «fuera» (alerta) SOLO si, además de que su vínculo vigente sea `fuera`:
--      · está ACTIVO (dar de baja un MSI cierra su alerta, caso 33);
--      · su fecha de compra es ANTERIOR O IGUAL al corte previo de esa tarjeta (`fecha_compra <= corte anterior`): una compra del periodo
--        de este estado (o de después del corte) todavía puede aparecer en el siguiente → «en espera», un corte más (P-C11, R-M1). Con el
--        estado siguiente, esa misma compra ya es de un periodo anterior y sí alerta (13.3, regla 3);
--      · la tarjeta tiene un corte anterior capturado: sin él el periodo es desconocido y no se concilia (caso 1) → no alerta.
--    Un MSI que sale con otro saldo restante es `conciliado` con `como = 'difiere'` (no puede ser `fuera`: check de 20261165) → nunca
--    alerta (P-C13). Un `fuera` de MSI que no cumple lo anterior (un cliente alterado o un error de la app) se IGNORA aquí: el servidor es
--    quien decide si avisa. Los MSI cuentan como comparables en «no parece confiable» (13.7) solo con un `fuera` válido.
--    Los movimientos siguen igual que antes (un movimiento anulado no alerta).
--
-- El servidor SOLO lee ids, resultados, fechas y contadores: no lee importes ni textos de comercios para avisar. Sin cifras, comercios ni
-- nombre de tarjeta en ningún aviso. Sin secretos ni datos reales.
-- =============================================================================

create or replace function public.avisos_generar_conciliacion_ec(p_ahora timestamptz default now())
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
  v_ant      date;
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
       -- Papá desconectado (D32, D36): el libro representado solo avisa con la bandera del hogar encendida (sin fila = apagada).
       and (l.tipo <> 'representado'
            or coalesce((select h.conectado from public.hogar_conexion_papa h where h.hogar_id = c.hogar_id), false))
     order by c.deuda_id, c.fecha_corte
  loop
    -- Se concilió antes de la fecha límite (si no, solo hay insignia en la app).
    if not (r.conciliado_el < r.fecha_limite_pago) then
      continue;
    end if;

    -- El corte previo capturado de esta tarjeta: de él depende cuándo una compra a meses ya «debía» salir (P-C11). Nulo = periodo
    -- desconocido.
    select max(y.fecha_corte) into v_ant
      from public.fin_estados_cuenta y
     where y.deuda_id = r.deuda_id and y.fecha_corte < r.fecha_corte;

    -- «No parece confiable»: 6 o más comparables y más de la mitad con un vínculo `fuera` alguna vez → no se avisa nada. Cuenta
    -- movimientos y compras a meses (cada uno es uno); un `fuera` de MSI vale solo si ya debía salir (P-C11).
    select count(*) into v_alguna
      from (select distinct coalesce(v.movimiento_id, v.msi_id) as objeto
              from public.fin_vinculos_estado_cuenta v
             where v.deuda_id = r.deuda_id and v.fecha_corte = r.fecha_corte and v.resultado = 'fuera'
               and (v.msi_id is null
                    or (v_ant is not null
                        and exists (select 1 from public.fin_msi s
                                     where s.libro_id = v.libro_id and s.id = v.msi_id and s.fecha_compra <= v_ant)))) q;
    if r.comparables >= 6 and v_alguna * 2 > r.comparables then
      continue;
    end if;

    -- Objetos que siguen `fuera` sin resolver: el vínculo vigente de cada uno es `fuera` y, si es un movimiento, no está anulado; si es
    -- una compra a meses, sigue activa y ya debía salir (fecha de compra <= corte anterior de la tarjeta).
    select count(*) into v_fuera
      from (select distinct on (coalesce(v.movimiento_id, v.msi_id))
                   v.movimiento_id, v.msi_id, v.libro_id, v.resultado
              from public.fin_vinculos_estado_cuenta v
             where v.deuda_id = r.deuda_id and v.fecha_corte = r.fecha_corte
             order by coalesce(v.movimiento_id, v.msi_id), v.registrado_en desc, v.id desc) q
     where q.resultado = 'fuera'
       and ((q.msi_id is null
             and not exists (select 1 from public.fin_movimientos a where a.anula_a = q.movimiento_id))
            or (q.msi_id is not null and v_ant is not null
                and exists (select 1 from public.fin_msi s
                             where s.libro_id = q.libro_id and s.id = q.msi_id and s.activo and s.fecha_compra <= v_ant)));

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

  -- Lo que ya no aplica (se resolvió todo, dejó de ser confiable, pasó la fecha límite, el estado cambió o el libro de Papá se
  -- desconectó): se cancelan los avisos de la conciliación que todavía no salieron. No se borra nada.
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
  '(movimiento_fuera_de_estado: movimientos y compras a meses que siguen fuera; linea_sin_capturar: líneas del banco sin capturar) a TODOS '
  'los que escriben en el libro, y un recordatorio a límite − 3 días; ninguno desde la fecha límite ni si «no parece confiable». El libro '
  'representado (Papá) NO genera nada mientras la bandera hogar_conexion_papa esté apagada (D32, D36). Una compra a meses solo alerta si '
  'está activa y es de un periodo anterior al corte (P-C11); «difiere» nunca alerta (P-C13). Sin cifras, comercios ni nombre de tarjeta. '
  'Idempotente por clave (fuera_ec / falta_ec : deuda : corte : n). p_ahora es solo para pruebas.';

revoke execute on function public.avisos_generar_conciliacion_ec(timestamptz) from public, anon, authenticated, service_role;
