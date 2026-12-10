-- =============================================================================
-- GRAVITY · Correcciones de la revisión de calidad de la Fase 8 (docs/revisiones/fase-8-finanzas-alimentacion-pdf.md)
-- (M-1 la vía «importacion» y el límite de tarjeta; M-2 la bandera de Papá en TODOS los avisos; una decisión del dueño del 11/dic/2026:
--  `hab_borrar_mis_datos(null)`; D3, D5, D19, D20, D32, D35, D36)
-- =============================================================================
-- Migración nueva, hacia adelante: NO edita ninguna anterior (todo lo que redefine va con `create or replace`, mismo cuerpo salvo lo que
-- dice cada sección). Sin dinero en ningún mensaje de error. Sin secretos ni datos reales.
--
-- ───────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
-- 1. M-1 · MOVIMIENTOS: `via = 'importacion'` ya no salta el límite por su sola palabra
-- ───────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
-- Antes (20261159 y 20261163): el disparador del límite dejaba pasar todo gasto con `via = 'importacion'`; la columna la escribe quien
-- escribe en el libro, así que cualquiera podía marcar su compra como «importada» y saltarse el límite.
-- Ahora: la vía solo vale si hay un VÍNCULO REAL con un estado de cuenta leído del PDF (D36: «un vínculo real entre movimiento e
-- importación»): existe un registro de `fin_estados_cuenta` con `via = 'pdf'` de la deuda de clase tarjeta cuya cuenta pasivo es la tarjeta
-- del gasto y con `fecha_corte` igual a la fecha del movimiento (así guarda la app los cargos del banco del PDF: fecha = corte, destino
-- gasto financiero). Sin ese vínculo el gasto se trata como una compra cualquiera: se revisa contra el límite (FN001) y, si es un cargo
-- del banco de verdad, pasa por la excepción de siempre (destino de gasto financiero o categoría de comisión/interés/anualidad).
--   · No cambia ningún error nuevo: un «importado» sin vínculo se rechaza con el mismo FN001 de una compra que no cabe, o pasa si cabe.
--   · Lo que el servidor NO puede saber es si de verdad se leyó un PDF: un estado `via = 'pdf'` lo escribe quien escribe en el libro.
--     Lo que sí cambia es el costo: para saltarse el límite hay que fabricar, además, un estado de cuenta de ESA tarjeta y ESE corte
--     (visible en su ficha, solo agregar, en la bitácora con su autor) y gastar justo en la fecha de ese corte. Ya no basta una columna.
--     Una frontera dura exigiría que solo una función del servidor escribiera esas filas; eso pide cambiar el lector de PDF de la app
--     (pendiente anotado en supabase/README.md).
--   · Filas ya guardadas: NO se tocan. Todo es BEFORE INSERT: los movimientos históricos con `via = 'importacion'` siguen como están, y
--     las lecturas (conciliación, fugas, límite disponible) no cambian. El libro es solo agregar.
--
-- ───────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
-- 2. M-1 · MSI: lo que decide el límite no se puede cambiar después, y reactivar revisa
-- ───────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
-- El UPDATE de `fin_msi` seguía concedido (20261163) y el disparador solo miraba el INSERT: se creaba la compra a meses chica o «importada»
-- y después se cambiaba `via`, `pagadas_al_crear` o `monto_total_centavos`; o se creaba inactiva y se reactivaba; o se ligaba después a
-- una tarjeta. Ahora un disparador BEFORE UPDATE (`fin_d_limite_tarjeta_act`):
--   · `via`, `pagadas_al_crear` y `monto_total_centavos` NO se cambian (42501, mismo código que las columnas fijas). Una compra a meses
--     no se edita: se da de baja (`fin_msi_dar_de_baja`) y se registra de nuevo. Un UPDATE que repite los mismos valores (la app reenvía la
--     fila completa) pasa; también el de comercio y descripción.
--   · Si el UPDATE LIGA el MSI a una tarjeta distinta de la que tenía o lo REACTIVA (activo false -> true), se revisa como un MSI nuevo contra
--     lo disponible de esa tarjeta con la misma fórmula (`fin_limite_tarjeta_disponible`) y el mismo candado: lo que ocupa (su saldo restante
--     confirmado si ya tiene apertura; su total declarado si todavía no) debe caber; si no, FN001 sin cifras. Las MISMAS excepciones que
--     al crear: sin tarjeta, tarjeta sin límite, inactivo, importado (`via`) o en curso (`pagadas_al_crear` > 0).
--   · No comprueba permisos: la política de UPDATE (administrar el libro) filtra las filas ANTES de que corra el disparador, así que quien no
--     administra el libro recibe 0 filas y nunca llega a ver un rechazo del límite (sin oráculo).
--   · Lo que el servidor NO cierra aquí (queda escrito en el README): que alguien declare «importacion» o «mensualidades ya pagadas» al
--     CREAR el MSI (el servidor no puede verificar contra el banco que sea historia) o que inflé la apertura de la cuenta del MSI más allá de
--     su total. Es la misma limitación del punto anterior: la frontera dura requiere una función de importación del servidor.
--   · Filas ya guardadas: no se tocan (solo actúa en un UPDATE nuevo y solo sobre lo que ese UPDATE cambia).
--
-- ───────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
-- 3. M-2 · La bandera de Papá (`hogar_conexion_papa`) en TODOS los avisos
-- ───────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
-- D32 y D36: con Papá desconectado (sin fila = desconectado) el servidor no genera nada de Papá. La bandera solo la leían dos avisos de la
-- conciliación (20261166) y el filtro de lectura de Alimentación (20261168). Ahora la leen, en tres capas:
--   a) `avisos_insertar` (la ÚNICA puerta por la que entra un aviso: la usan todos los generadores y disparadores, también los futuros):
--      no inserta, y devuelve false, un aviso «de Papá» con la bandera apagada. «De Papá» es (`avisos_son_de_papa`): el módulo
--      `cuidados` completo; los tipos `compra_papa_albacea` y `reposicion_suplemento` de Alimentación; y cualquier aviso cuyo libro es de
--      tipo `representado` (pago_proximo, pago_vencido, limite_tarjeta, ingreso_retrasado, conciliación, solicitud_vista,
--      salida_libro_representado, transferencia_pendiente, etc.). Los avisos de votación del plan familiar NO son de Papá y no cambian.
--   b) Los DESTINATARIOS: `fin_avisos_destinatarios` no devuelve a nadie del libro representado y `ali_destinatarios_albacea` tampoco, con
--      la bandera apagada (así los generadores ni siquiera calculan a quién avisar).
--   c) Al APAGAR la bandera (20261164 solo cancelaba los dos avisos de la conciliación) se cancelan TODOS los avisos de Papá que todavía no
--      salieron (pendiente, agrupada, pospuesta). No se borra ninguna fila y no se tocan los ya enviados.
-- Al ENCENDERLA no se rehace nada: cada generador vuelve a crear lo que siga vigente en su siguiente corrida (cada hora, o cada 5 minutos
-- los recordatorios de toma), y los avisos de lo que ocurra después salen normal. Lo que se canceló al apagar no regresa (la clave del aviso
-- ya existe: `on conflict (persona, clave) do nothing`).
-- No cambia ninguna firma ni privilegio (todas siguen internas). `avisos_generar_vencimientos` y los generadores de Cuidados y Alimentación
-- no se reescriben: pasan por las capas a) y b).
--
-- ───────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
-- 4. `hab_borrar_mis_datos(null)` (decisión del dueño, 11/dic/2026)
-- ───────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
-- Con un alcance nulo la comparación `null not in (...)` no es verdadera: la función no rechazaba nada, no borraba nada y dejaba una
-- constancia de que se habían borrado datos. Ahora un alcance nulo da 22023 con el mensaje «alcance no válido» (sin borrar nada y sin
-- constancia). El mensaje de un alcance distinto de los conocidos no cambia.
-- =============================================================================

-- ═══════════════════════════════════════════ 1. Movimientos: el vínculo real ═══════════════════════════════════════════
-- ¿Hay un estado de cuenta leído del PDF de ESA tarjeta y de ESE corte? Interna: la API no la ejecuta.
create function public.fin_gasto_importado_vinculado(p_hogar uuid, p_tarjeta uuid, p_fecha date)
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select exists (
    select 1
      from public.fin_estados_cuenta e
      join public.fin_deudas d on d.libro_id = e.libro_id and d.id = e.deuda_id
     where e.hogar_id = p_hogar and e.via = 'pdf' and e.fecha_corte = p_fecha
       and d.clase = 'tarjeta' and d.cuenta_pasivo_id = p_tarjeta)
$$;
comment on function public.fin_gasto_importado_vinculado(uuid, uuid, date) is
  'Verdadero si la tarjeta (su cuenta pasivo) tiene un estado de cuenta con via = pdf cuyo corte es la fecha dada: el vínculo real que '
  'exige un gasto con via = importacion para no revisarse contra el límite (20261173, M-1). Interna: la API no la ejecuta.';

-- El mismo cuerpo de 20261163; solo cambia el paso 1 (la excepción de la importación exige el vínculo).
create or replace function public.fin_limite_tarjeta_validar()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
declare
  v_tarjeta    public.fin_cuentas%rowtype;
  v_destino    public.fin_cuentas%rowtype;
  v_disponible bigint;
begin
  -- 1. Solo es compra con tarjeta un GASTO sin anulación. Todo lo demás pasa sin tocarse. Un gasto con via = importacion pasa solo si
  --    tiene su estado de cuenta leído del PDF (vínculo real, 20261173): sin él es una compra más y se revisa.
  if new.tipo <> 'gasto' or new.anula_a is not null then
    return new;
  end if;
  if new.via = 'importacion'
     and public.fin_gasto_importado_vinculado(new.hogar_id, new.cuenta_origen_id, new.fecha) then
    return new;
  end if;

  -- 2. De una tarjeta con límite capturado (sin límite no se bloquea). Las cuentas ya las validó fin_a_validar.
  select * into v_tarjeta from public.fin_cuentas c where c.hogar_id = new.hogar_id and c.id = new.cuenta_origen_id;
  if not found or v_tarjeta.tipo <> 'tarjeta' or coalesce(v_tarjeta.limite_centavos, 0) <= 0 then
    return new;
  end if;

  -- 3. Los cargos del banco (intereses, comisiones, anualidad, IVA) no son compras: destino en una cuenta de gasto financiero,
  --    o categoría (la del movimiento o, si no trae, la de la cuenta de destino) del tipo comisión, interés o anualidad.
  select * into v_destino from public.fin_cuentas c where c.hogar_id = new.hogar_id and c.id = new.cuenta_destino_id;
  if not found then
    return new;
  end if;
  if v_destino.tipo = 'gasto_financiero'
     or public.fin_categoria_es_cargo_del_banco(new.hogar_id, coalesce(new.categoria_id, v_destino.categoria_id)) then
    return new;
  end if;

  -- 4. Un id que ya existe no se reevalúa contra sí mismo (reenvío de la cola); lo descarta ON CONFLICT o la llave.
  if exists (select 1 from public.fin_movimientos m where m.id = new.id) then
    return new;
  end if;

  -- 5. Serializar por tarjeta: dos compras simultáneas no pasan las dos (cada una espera a que la otra termine y la ve).
  perform pg_advisory_xact_lock(hashtextextended('fin_limite_tarjeta:' || v_tarjeta.id::text, 0));
  select c.limite_centavos into v_tarjeta.limite_centavos from public.fin_cuentas c where c.id = v_tarjeta.id;
  if coalesce(v_tarjeta.limite_centavos, 0) <= 0 then
    return new;
  end if;

  -- 6. Lo disponible puede ser negativo (sobregiro): entonces toda compra se bloquea. Un monto igual al disponible cabe.
  v_disponible := public.fin_limite_tarjeta_disponible(v_tarjeta.id);
  if new.monto_centavos > v_disponible then
    raise exception using
      errcode = 'FN001',
      message = 'limite_tarjeta_excedido',
      hint    = 'Esta compra supera lo disponible de la tarjeta. Registra un abono primero.';
  end if;
  return new;
end
$$;
comment on function public.fin_limite_tarjeta_validar() is
  'Tarjeta al límite en el servidor (D35, D36 P-L5): rechaza con FN001 una compra con tarjeta que excede lo disponible '
  '(fin_limite_tarjeta_disponible: límite − saldo − pendientes − saldo restante de los MSI). Sin cifras en el error. Un gasto con '
  'via = importacion solo se exime con su estado de cuenta leído del PDF (fin_gasto_importado_vinculado, 20261173). Ver 20261159 y 20261163.';

-- ═══════════════════════════════════════════ 2. MSI: UPDATE ═══════════════════════════════════════════
create function public.fin_msi_limite_actualizar()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
declare
  v_deuda     public.fin_deudas%rowtype;
  v_tarjeta   public.fin_cuentas%rowtype;
  v_ocupa     bigint;
  v_hay_movs  boolean;
begin
  -- 1. Lo que decide si el límite se revisa o no se cambia después de crear la compra a meses.
  if new.via is distinct from old.via
     or new.pagadas_al_crear is distinct from old.pagadas_al_crear
     or new.monto_total_centavos is distinct from old.monto_total_centavos then
    raise exception using errcode = '42501',
      message = 'La vía, las mensualidades pagadas y el total de una compra a meses no se cambian: se da de baja y se registra de nuevo.';
  end if;

  -- 2. Solo se revisa si el UPDATE la LIGA a otra tarjeta o la REACTIVA. Cualquier otro cambio (comercio, descripción, fecha, baja) pasa.
  if not (new.tarjeta_deuda_id is distinct from old.tarjeta_deuda_id or (new.activo and not old.activo)) then
    return new;
  end if;

  -- 3. Mismas excepciones que al crear: sin tarjeta ligada, inactivo, importado (via) o en curso (pagadas) pasan sin tocarse.
  if new.tarjeta_deuda_id is null or not new.activo or new.via <> 'manual' or new.pagadas_al_crear > 0 then
    return new;
  end if;

  -- 4. La tarjeta: su deuda de clase tarjeta y la cuenta de crédito con límite capturado (sin límite no se bloquea).
  select * into v_deuda from public.fin_deudas d where d.libro_id = new.libro_id and d.id = new.tarjeta_deuda_id and d.clase = 'tarjeta';
  if not found or v_deuda.cuenta_pasivo_id is null then
    return new;
  end if;
  select * into v_tarjeta from public.fin_cuentas c where c.hogar_id = new.hogar_id and c.id = v_deuda.cuenta_pasivo_id;
  if not found or v_tarjeta.tipo <> 'tarjeta' or coalesce(v_tarjeta.limite_centavos, 0) <= 0 then
    return new;
  end if;

  -- 5. Serializar por tarjeta con el MISMO candado que las compras y los MSI nuevos.
  perform pg_advisory_xact_lock(hashtextextended('fin_limite_tarjeta:' || v_tarjeta.id::text, 0));
  select c.limite_centavos into v_tarjeta.limite_centavos from public.fin_cuentas c where c.id = v_tarjeta.id;
  if coalesce(v_tarjeta.limite_centavos, 0) <= 0 then
    return new;
  end if;

  -- 6. Lo que ocupa: su saldo restante confirmado (positivo) si ya tiene movimientos confirmados en su cuenta, y su total declarado si
  --    todavía no tiene ninguno (igual que cuenta la fórmula del disponible). Hoy el MSI no cuenta para la tarjeta de destino (sigue
  --    ligado a la anterior o inactivo), así que el disponible es el que queda sin él.
  select exists (select 1 from public.fin_movimientos m
                  where (m.cuenta_origen_id = new.cuenta_pasivo_id or m.cuenta_destino_id = new.cuenta_pasivo_id)
                    and m.estado_inicial = 'confirmado')
    into v_hay_movs;
  if v_hay_movs then
    select greatest(coalesce(sum(case when m.cuenta_origen_id = new.cuenta_pasivo_id then m.monto_centavos
                                      else -m.monto_centavos end), 0), 0)
      into v_ocupa
      from public.fin_movimientos m
     where (m.cuenta_origen_id = new.cuenta_pasivo_id or m.cuenta_destino_id = new.cuenta_pasivo_id)
       and m.estado_inicial = 'confirmado';
  else
    v_ocupa := new.monto_total_centavos;
  end if;
  if v_ocupa > public.fin_limite_tarjeta_disponible(v_tarjeta.id) then
    raise exception using
      errcode = 'FN001',
      message = 'limite_tarjeta_excedido',
      hint    = 'Esta compra supera lo disponible de la tarjeta. Registra un abono primero.';
  end if;
  return new;
end
$$;
comment on function public.fin_msi_limite_actualizar() is
  'Tarjeta al límite en el servidor para el UPDATE de un MSI (20261173, M-1): vía, pagadas_al_crear y monto_total no se cambian (42501); ligarlo a '
  'otra tarjeta o reactivarlo se revisa como un MSI nuevo (FN001 sin cifras) con las mismas excepciones que al crear. Interna del disparador.';

-- Corre después de fin_a_columnas_fijas, fin_b_validar y fin_c_baja (que ya rechaza reactivar uno dado de baja).
create trigger fin_d_limite_tarjeta_act before update on public.fin_msi
  for each row execute function public.fin_msi_limite_actualizar();

-- ═══════════════════════════════════════════ 3. Papá desconectado: todos los avisos ═══════════════════════════════════════════
-- ¿Es un aviso «de Papá»? (módulo de Cuidados completo; compra de Papá y reposición de suplemento de Alimentación; o cualquier aviso de
-- un libro representado). Interna.
create function public.avisos_son_de_papa(p_modulo text, p_tipo text, p_libro_id uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select p_modulo = 'cuidados'
      or p_tipo in ('compra_papa_albacea', 'reposicion_suplemento')
      or (p_libro_id is not null
          and exists (select 1 from public.fin_libros l where l.id = p_libro_id and l.tipo = 'representado'))
$$;
comment on function public.avisos_son_de_papa(text, text, uuid) is
  'Verdadero si un aviso es «de Papá» (D32, D36): módulo cuidados, tipos compra_papa_albacea y reposicion_suplemento, o libro representado. '
  'Con la bandera hogar_conexion_papa apagada ninguno se genera. Interna: la API no la ejecuta.';

-- avisos_insertar: el mismo cuerpo de 20261124 con una sola línea más: un aviso de Papá no entra con Papá desconectado.
create or replace function public.avisos_insertar(
  p_hogar_id uuid, p_persona_id uuid, p_modulo text, p_tipo text, p_libro_id uuid,
  p_objeto_tipo text, p_objeto_id uuid, p_clave text, p_programado timestamptz,
  p_emisor uuid default null, p_ahora timestamptz default now())
returns boolean
language plpgsql volatile security definer
set search_path = ''
as $$
declare
  v_pref   public.avisos_preferencias%rowtype;
  v_zona   text;
  v_sev    text := public.avisos_severidad(p_tipo);
  v_envio  timestamptz;
  v_estado text := 'pendiente';
  v_dia    date;
  v_n      integer;
  v_fijo   boolean := p_tipo in ('resumen_lunes', 'recordatorio_cierre', 'recordatorio_toma');
  v_id     uuid := md5('aviso:' || p_persona_id::text || ':' || p_clave)::uuid;
  v_filas  integer;
begin
  -- Papá desconectado (D32, D36): ningún aviso de Papá se inserta (sin fila de la bandera = desconectado). No es un error: no hay aviso.
  if public.avisos_son_de_papa(p_modulo, p_tipo, p_libro_id) and not public.ali_papa_conectado(p_hogar_id) then
    return false;
  end if;
  select * into v_pref from public.avisos_preferencias p where p.persona_id = p_persona_id;
  v_zona  := coalesce(v_pref.zona_horaria, 'America/Mexico_City');
  v_envio := public.avisos_ajustar_envio(p_persona_id, v_sev, greatest(p_programado, p_ahora));
  -- Un tipo silenciado no suena, pero sigue a la vista en la bandeja.
  if p_tipo = any (coalesce(v_pref.tipos_silenciados, '{}')) then
    v_estado := 'agrupada';
  elsif v_sev <> 'critica' and not v_fijo then
    v_dia := (v_envio at time zone v_zona)::date;
    select count(*) into v_n from public.avisos a
     where a.persona_id = p_persona_id and a.severidad <> 'critica' and a.estado <> 'cancelada'
       and a.tipo not in ('resumen_lunes', 'recordatorio_cierre')
       and (a.enviar_en at time zone v_zona)::date = v_dia;
    if v_n >= coalesce(v_pref.tope_no_criticas, 3) then
      v_estado := 'agrupada';
    end if;
  end if;
  insert into public.avisos (id, hogar_id, persona_id, modulo, tipo, severidad, clave, libro_id, objeto_tipo,
                             objeto_id, programado_para, enviar_en, estado, emitido_por, creado_en)
  values (v_id, p_hogar_id, p_persona_id, p_modulo, p_tipo, v_sev, p_clave, p_libro_id, p_objeto_tipo,
          p_objeto_id, p_programado, v_envio, v_estado, p_emisor, p_ahora)
  on conflict (persona_id, clave) do nothing;
  get diagnostics v_filas = row_count;
  return v_filas > 0;
end
$$;
comment on function public.avisos_insertar(uuid, uuid, text, text, uuid, text, uuid, text, timestamptz, uuid, timestamptz) is
  'Interna. Inserta un aviso de forma idempotente por (persona, clave), aplicando el silencio y el tope diario (no al resumen, al cierre ni al '
  'recordatorio de toma). Con Papá desconectado (hogar_conexion_papa) no inserta ningún aviso de Papá y devuelve false (20261173, M-2).';

-- fin_avisos_destinatarios: el mismo cuerpo de 20261146; con Papá desconectado el libro representado no tiene destinatarios.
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
comment on function public.fin_avisos_destinatarios(uuid, text, uuid) is
  'Destinatarios de un aviso de dinero (regla 41). Nadie elige destinatarios desde la app. Nunca la cuenta maestra '
  'que no es la dueña, ni familiar, cuidador o Casa. Un libro representado (Papá) no tiene destinatarios con Papá desconectado (20261173).';

-- ali_destinatarios_albacea: el mismo cuerpo de 20261128; con Papá desconectado no devuelve a nadie.
create or replace function public.ali_destinatarios_albacea(p_hogar_id uuid)
returns table (persona_id uuid)
language sql stable security definer
set search_path = ''
as $$
  with l as (select public.ali_libro_papa(p_hogar_id) as id),
  vig as (
    select m.persona_id, m.papel
      from public.fin_libro_miembros m join l on m.libro_id = l.id
     where public.ali_papa_conectado(p_hogar_id)
       and m.papel in ('albacea', 'albacea_suplente') and m.desde <= now() and (m.hasta is null or m.hasta > now())
       and public.fin_destinatario_valido(p_hogar_id, m.persona_id))
  select v.persona_id from vig v where v.papel = 'albacea'
  union
  select v.persona_id from vig v where v.papel = 'albacea_suplente' and not exists (select 1 from vig a where a.papel = 'albacea')
$$;
comment on function public.ali_destinatarios_albacea(uuid) is
  'Interna. Albacea vigente del libro de Papá (el suplente solo sin albacea vigente), sin la cuenta maestra que no es dueña. Nadie con Papá '
  'desconectado (hogar_conexion_papa, 20261173).';

-- Al apagar la bandera se cancelan TODOS los avisos de Papá que todavía no salieron (antes: solo los dos de la conciliación).
create or replace function public.hogar_conexion_papa_cancelar_avisos()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
begin
  if new.conectado then
    return null;
  end if;
  update public.avisos a
     set estado = 'cancelada'
   where a.hogar_id = new.hogar_id
     and a.estado in ('pendiente', 'agrupada', 'pospuesta')
     and public.avisos_son_de_papa(a.modulo, a.tipo, a.libro_id);
  return null;
end
$$;
comment on function public.hogar_conexion_papa_cancelar_avisos() is
  'Después de apagar la bandera de Papá: cancela todos los avisos de Papá del hogar que aún no salieron (pendiente, agrupada, pospuesta): libros '
  'representados, Cuidados, compra de Papá y reposición de suplemento. No borra nada y no toca los ya enviados. Interna.';

-- ═══════════════════════════════════════════ 4. hab_borrar_mis_datos(null) ═══════════════════════════════════════════
-- El mismo cuerpo de 20261158; solo se agrega el rechazo del alcance nulo (antes `null not in (...)` no era verdadero y seguía de largo).
create or replace function public.hab_borrar_mis_datos(p_alcance text)
returns void
language plpgsql volatile security definer
set search_path = ''
as $$
begin
  perform public.hab_exigir_activa();
  if p_alcance is null then
    raise exception using errcode = '22023', message = 'alcance no válido';
  end if;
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
  'otros compartieron conmigo; deja hab_ajustes). Deja una constancia sin contenido. Un alcance nulo da 22023 «alcance no válido» y '
  'no borra nada ni deja constancia (20261173). No es un libro contable: se puede borrar.';

-- ═══════════════════════════════════════════ Privilegios ═══════════════════════════════════════════
-- Todo lo nuevo es interno (la API no lo ejecuta). Las funciones redefinidas con `create or replace` conservan los suyos.
revoke execute on function
  public.fin_gasto_importado_vinculado(uuid, uuid, date),
  public.fin_msi_limite_actualizar(),
  public.avisos_son_de_papa(text, text, uuid)
  from public, anon, authenticated, service_role;
