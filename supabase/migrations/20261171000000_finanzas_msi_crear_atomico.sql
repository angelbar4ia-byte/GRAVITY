-- =============================================================================
-- GRAVITY · Finanzas · Crear una compra a meses (MSI) en UNA sola transacción
-- (petición de plataforma aprobada por el dueño; D35, D36 «cierre»; D3, D5, D19; migraciones 20261159 y 20261163)
-- =============================================================================
-- Contexto. Una compra a meses nace de cuatro piezas: la cuenta pasivo propia (`fin_cuentas`, tipo prestamo), su deuda de clase msi
-- (`fin_deudas`), la ficha (`fin_msi`, con `via` y `pagadas_al_crear`) y el movimiento de apertura de la cuenta. Hoy la app las sube
-- por separado: prueba primero la ficha sola y, si la llave foránea falla, crea la cuenta y la deuda y repite la ficha. Entre un paso y
-- otro otro equipo puede consumir el límite de la tarjeta: la ficha salta con FN001 (`fin_d_limite_tarjeta`, 20261163) y la cuenta y la
-- deuda ya creadas quedan huérfanas.
--
-- Qué hace (hacia adelante; no edita ninguna migración anterior):
--
-- `fin_msi_crear(p_cuenta jsonb, p_deuda jsonb, p_msi jsonb, p_apertura jsonb default null) -> jsonb`, concedida solo a `authenticated`.
--   · Recibe las cuatro filas exactamente como la app ya las arma para PostgREST (las mismas claves de columna) y las inserta en este
--     orden dentro de la MISMA llamada (una transacción): cuenta, deuda, ficha y apertura. El orden es el de la cola (la ficha antes de
--     los movimientos) y deja que el disparador del límite (FN001) corra con la cuenta y la deuda ya puestas: si rechaza, la excepción
--     deshace TODO. No quedan restos.
--   · SECURITY INVOKER: cada inserción es del que llama, así que valen EXACTAMENTE los mismos permisos, las mismas políticas RLS, los
--     mismos privilegios por columna y los mismos disparadores que hoy para crear cada pieza por separado (administrar el libro para
--     la cuenta, la deuda y la ficha; escribir en el libro para la apertura; fin_msi_validar; el límite de la tarjeta, que sigue
--     mandando; la apertura sin pasar por el bloqueo del límite, como define 20261163). No hay privilegios nuevos ni se salta nada.
--     Los códigos de error son los de siempre: 42501 sin permiso, 23505 id repetido con otro contenido, 23514 una restricción de la
--     fila, FN001 límite, 22023 el resto.
--   · Cada fila solo puede traer columnas que EXISTAN y que quien llama pueda INSERTAR (`has_column_privilege`, sin repetir listas:
--     si mañana cambia un grant, esta función lo sigue). Una clave que no es columna da 22023; una columna sin privilegio, 42501.
--   · Los ids los pone el cliente (cola sin conexión). Idempotente por id: si la ficha ya existe con la misma cuenta, deuda, libro,
--     fecha, total y mensualidades, devuelve `ya_estaba = true` sin tocar nada (aunque después se haya dado de baja); con otro
--     contenido, 23505. Si cuenta, deuda o apertura ya existieran idénticas sin ficha (restos del flujo anterior), se reutilizan: los
--     disparadores `fin_a_una_vez` las dejan pasar sin duplicar. Dos llamadas simultáneas con los mismos ids no duplican nada.
--   · Coherencia mínima entre las piezas antes de insertar (22023): mismo hogar, misma cuenta pasivo en la deuda y en la ficha, misma
--     deuda en la ficha, mismo libro, y la apertura (si se manda) es de tipo apertura y toca la cuenta nueva.
--   · Resultado: `{ya_estaba, msi_id, cuenta_id, deuda_id, apertura_id}`.
--
-- Dinero en centavos. Sin secretos ni datos reales. Sin bitácora nueva (las tablas ya registran lo suyo por sus disparadores).
-- =============================================================================

create function public.fin_msi_crear(
  p_cuenta   jsonb,
  p_deuda    jsonb,
  p_msi      jsonb,
  p_apertura jsonb default null)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  c_uuid    constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
  v_tablas  constant text[] := array['fin_cuentas', 'fin_deudas', 'fin_msi', 'fin_movimientos'];
  v_filas   jsonb[];
  v_fila    jsonb;
  v_tabla   text;
  v_clave   text;
  v_cols    text;
  v_n       integer;
  v_cuenta  uuid;
  v_deuda   uuid;
  v_msi     uuid;
  v_apertura uuid;
  v_hogar   uuid;
  v_libro   uuid;
  v_ya      boolean := false;
  v_ex      public.fin_msi%rowtype;
begin
  if public.persona_actual() is null then
    raise exception using errcode = '42501', message = 'Se necesita una sesión.';
  end if;
  if jsonb_typeof(p_cuenta) is distinct from 'object' or jsonb_typeof(p_deuda) is distinct from 'object'
     or jsonb_typeof(p_msi) is distinct from 'object'
     or (p_apertura is not null and jsonb_typeof(p_apertura) not in ('object', 'null')) then
    raise exception using errcode = '22023', message = 'La cuenta, la deuda y la ficha del MSI son objetos.';
  end if;
  if jsonb_typeof(p_apertura) = 'null' then
    p_apertura := null;
  end if;

  -- 1. Los ids (los pone el cliente) y la coherencia entre las piezas. Nada se escribe todavía.
  if coalesce(p_cuenta ->> 'id', '') !~ c_uuid or coalesce(p_deuda ->> 'id', '') !~ c_uuid or coalesce(p_msi ->> 'id', '') !~ c_uuid
     or coalesce(p_msi ->> 'deuda_id', '') !~ c_uuid or coalesce(p_msi ->> 'cuenta_pasivo_id', '') !~ c_uuid
     or coalesce(p_deuda ->> 'cuenta_pasivo_id', '') !~ c_uuid or coalesce(p_msi ->> 'libro_id', '') !~ c_uuid
     or coalesce(p_cuenta ->> 'hogar_id', '') !~ c_uuid or coalesce(p_deuda ->> 'hogar_id', '') !~ c_uuid
     or coalesce(p_msi ->> 'hogar_id', '') !~ c_uuid then
    raise exception using errcode = '22023', message = 'Faltan ids válidos en la cuenta, la deuda o la ficha del MSI.';
  end if;
  v_cuenta := (p_cuenta ->> 'id')::uuid;
  v_deuda  := (p_deuda ->> 'id')::uuid;
  v_msi    := (p_msi ->> 'id')::uuid;
  v_hogar  := (p_msi ->> 'hogar_id')::uuid;
  v_libro  := (p_msi ->> 'libro_id')::uuid;
  if (p_cuenta ->> 'hogar_id')::uuid <> v_hogar or (p_deuda ->> 'hogar_id')::uuid <> v_hogar then
    raise exception using errcode = '22023', message = 'Las piezas de un MSI son del mismo hogar.';
  end if;
  if coalesce(p_cuenta ->> 'libro_id', '') !~ c_uuid or coalesce(p_deuda ->> 'libro_id', '') !~ c_uuid
     or (p_cuenta ->> 'libro_id')::uuid <> v_libro or (p_deuda ->> 'libro_id')::uuid <> v_libro then
    raise exception using errcode = '22023', message = 'Las piezas de un MSI son del mismo libro.';
  end if;
  if (p_msi ->> 'cuenta_pasivo_id')::uuid <> v_cuenta or (p_deuda ->> 'cuenta_pasivo_id')::uuid <> v_cuenta
     or (p_msi ->> 'deuda_id')::uuid <> v_deuda then
    raise exception using errcode = '22023', message = 'La ficha y la deuda del MSI usan la cuenta y la deuda de esta compra.';
  end if;
  if p_apertura is not null then
    if coalesce(p_apertura ->> 'id', '') !~ c_uuid or coalesce(p_apertura ->> 'hogar_id', '') !~ c_uuid
       or (p_apertura ->> 'hogar_id')::uuid <> v_hogar then
      raise exception using errcode = '22023', message = 'La apertura del MSI es del mismo hogar y lleva su id.';
    end if;
    if p_apertura ->> 'tipo' is distinct from 'apertura'
       or coalesce(p_apertura ->> 'cuenta_origen_id', '') <> v_cuenta::text and coalesce(p_apertura ->> 'cuenta_destino_id', '') <> v_cuenta::text then
      raise exception using errcode = '22023', message = 'La apertura del MSI es un movimiento de apertura de su cuenta.';
    end if;
    v_apertura := (p_apertura ->> 'id')::uuid;
  end if;

  -- 2. Reenvío de la cola: la ficha ya existe. Mismo contenido: ya estaba; otro contenido: 23505.
  select * into v_ex from public.fin_msi s where s.id = v_msi;
  if found then
    if v_ex.libro_id = v_libro and v_ex.deuda_id = v_deuda and v_ex.cuenta_pasivo_id = v_cuenta
       and v_ex.monto_total_centavos is not distinct from (p_msi ->> 'monto_total_centavos')::bigint
       and v_ex.mensualidades is not distinct from (p_msi ->> 'mensualidades')::smallint
       and v_ex.fecha_compra is not distinct from (p_msi ->> 'fecha_compra')::date then
      return jsonb_build_object('ya_estaba', true, 'msi_id', v_msi, 'cuenta_id', v_cuenta, 'deuda_id', v_deuda, 'apertura_id', v_apertura);
    end if;
    raise exception using errcode = '23505', message = 'Ya existe una compra a meses con ese id y otro contenido.',
      hint = 'No se edita: una compra a meses se corrige dándola de baja.';
  end if;

  -- 3. Cuenta, deuda, ficha y apertura, en ese orden y con los privilegios de quien llama (una excepción deshace todo).
  v_filas := array[p_cuenta, p_deuda, p_msi, p_apertura];
  for i in 1 .. 4 loop
    v_fila := v_filas[i];
    continue when v_fila is null;
    v_tabla := v_tablas[i];
    v_cols := null;
    for v_clave in select k from jsonb_object_keys(v_fila) k loop
      if not exists (select 1 from pg_catalog.pg_attribute a
                      where a.attrelid = ('public.' || v_tabla)::regclass and a.attname = v_clave
                        and a.attnum > 0 and not a.attisdropped and a.attgenerated = '') then
        raise exception using errcode = '22023', message = format('El campo %s no existe en %s.', v_clave, v_tabla);
      end if;
      if not pg_catalog.has_column_privilege(('public.' || v_tabla)::regclass, v_clave, 'insert') then
        raise exception using errcode = '42501', message = format('permission denied for column %s of table %s', v_clave, v_tabla);
      end if;
      v_cols := concat_ws(', ', v_cols, format('%I', v_clave));
    end loop;
    execute format('insert into public.%I (%s) select %s from pg_catalog.jsonb_populate_record(null::public.%I, $1)',
                   v_tabla, v_cols, v_cols, v_tabla)
      using v_fila;
    get diagnostics v_n = row_count;
    if v_tabla = 'fin_msi' and v_n = 0 then
      v_ya := true;   -- dos llamadas a la vez con los mismos ids: la otra ya la dejó (fin_a_una_vez)
    end if;
  end loop;

  return jsonb_build_object('ya_estaba', v_ya, 'msi_id', v_msi, 'cuenta_id', v_cuenta, 'deuda_id', v_deuda, 'apertura_id', v_apertura);
end
$$;
comment on function public.fin_msi_crear(jsonb, jsonb, jsonb, jsonb) is
  'Crea en UNA transacción la cuenta pasivo, la deuda (clase msi), la ficha de fin_msi (con via y pagadas_al_crear) y, si se manda, el '
  'movimiento de apertura. SECURITY INVOKER: mismos permisos, RLS, privilegios por columna y disparadores que insertar cada pieza (el límite de '
  'la tarjeta, FN001, sigue mandando y deshace todo: sin cuenta ni deuda huérfanas). Los ids los pone el cliente; idempotente por id '
  '(ya_estaba = true). Errores: 42501, 22023, 23505, 23514, FN001. Ver la cabecera de 20261171.';

revoke all on function public.fin_msi_crear(jsonb, jsonb, jsonb, jsonb) from public, anon, authenticated, service_role;
grant execute on function public.fin_msi_crear(jsonb, jsonb, jsonb, jsonb) to authenticated;
