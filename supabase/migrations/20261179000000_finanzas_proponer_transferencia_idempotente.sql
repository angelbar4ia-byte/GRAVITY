-- =============================================================================
-- GRAVITY · Finanzas · Proponer una transferencia: idempotente por id incluso en reenvíos tardíos y simultáneos
-- =============================================================================
-- Decisión del dueño: una propuesta hecha por voz sin señal se guarda en la cola sin conexión y se envía al volver la red, sin duplicarse.
-- La función ya devolvía el mismo id al reenviar lo mismo (20261132/20261133), pero con dos huecos para una cola que reenvía tarde:
--   1. La revisión de idempotencia iba DESPUÉS de las demás revisiones: si entre el envío y el reenvío la cuenta de origen se archivó o la
--      subcuenta se desactivó, el reenvío de una propuesta YA guardada fallaba con 22023 en vez de devolver el mismo id.
--   2. Dos reenvíos simultáneos del mismo id (dos sesiones, o un reintento mientras el primero sigue abierto) podían chocar con la llave
--      primaria: el segundo recibía 23505 aunque el contenido fuera idéntico.
-- Ahora: candado por id (advisory, de transacción) y búsqueda de la fila justo después de comprobar que la cuenta es tuya, ANTES de lo demás. Mismo id y mismo contenido y misma
-- persona = mismo resultado, sin importar el estado actual (pendiente, confirmada, rechazada, cancelada). Mismo id con otro contenido, o de
-- otra persona = 23505 sin revelar nada de la fila. Misma firma, mismos permisos: solo reemplaza la función. Sin cambios de contrato.
-- Nota para la app: enviar SIEMPRE p_fecha (si se omite, vale la fecha del servidor y un reenvío al día siguiente sería «otro contenido»).
-- =============================================================================

create or replace function public.fin_proponer_transferencia(
  p_id uuid, p_cuenta_origen uuid, p_destino_persona uuid, p_monto_centavos bigint,
  p_fecha date default current_date, p_nota text default null, p_subcuenta uuid default null)
returns uuid
language plpgsql security definer
set search_path = ''
as $$
declare
  v_yo      uuid := public.persona_actual();
  v_cuenta  public.fin_cuentas%rowtype;
  v_libro   public.fin_libros%rowtype;
  v_rol     text;
  v_rol_d   text;
  v_ruta    text;
  v_ldest   uuid;
  v_previa  public.fin_transferencias%rowtype;
  r         record;
begin
  if v_yo is null then
    raise exception using errcode = '42501', message = 'Sin sesión.';
  end if;
  if p_id is null or p_cuenta_origen is null or p_monto_centavos is null or p_monto_centavos <= 0 then
    raise exception using errcode = '22023', message = 'La transferencia lleva identificador, cuenta y un monto mayor a cero (centavos).';
  end if;
  if p_nota is not null and char_length(p_nota) > 200 then
    raise exception using errcode = '22023', message = 'La nota no pasa de 200 caracteres.';
  end if;
  select * into v_cuenta from public.fin_cuentas c where c.id = p_cuenta_origen;
  if not found or v_cuenta.libro_id is null then
    raise exception using errcode = '42501', message = 'Sin permiso sobre esa cuenta.';
  end if;
  select * into v_libro from public.fin_libros l where l.id = v_cuenta.libro_id;
  if v_libro.tipo <> 'personal' or v_libro.titular_id is distinct from v_yo
     or not public.fin_puede(v_libro.id, 'escribir') then
    raise exception using errcode = '42501',
      message = 'Solo propones transferencias desde tu propio libro personal.';
  end if;
  -- Idempotencia por p_id (cola sin conexión). Va ANTES de las demás revisiones: un reenvío tardío (la propuesta ya se confirmó,
  -- se rechazó o se canceló; la cuenta se archivó; la subcuenta se desactivó) devuelve el mismo id en vez de fallar por algo que
  -- cambió después. Un candado por id serializa dos reenvíos simultáneos: el segundo ve la fila del primero (sin 23505 por la llave).
  perform pg_advisory_xact_lock(hashtextextended('fin_proponer_transferencia:' || p_id::text, 0));
  select * into v_previa from public.fin_transferencias t where t.id = p_id;
  if found then
    if v_previa.persona_origen_id = v_yo and v_previa.cuenta_origen_id = p_cuenta_origen
       and v_previa.persona_destino_id is not distinct from p_destino_persona
       and v_previa.subcuenta_id is not distinct from p_subcuenta
       and v_previa.monto_centavos = p_monto_centavos and v_previa.fecha = p_fecha
       and v_previa.nota is not distinct from p_nota then
      return p_id;
    end if;
    raise exception using errcode = '23505', message = 'Ya existe una transferencia con ese identificador y otro contenido.';
  end if;
  if v_cuenta.clase <> 'activo' or v_cuenta.estado <> 'activa' then
    raise exception using errcode = '22023', message = 'La cuenta de origen es una cuenta de dinero activa.';
  end if;

  v_rol := public.fin_rol_de(v_libro.hogar_id, v_yo);
  if p_destino_persona is null then
    v_ldest := public.fin_casa_libro(v_libro.hogar_id);
    if v_ldest is null then
      raise exception using errcode = '22023', message = 'La casa aún no tiene su cuenta general configurada.';
    end if;
    v_ruta := case v_rol when 'dueno' then 'dueno_a_casa' when 'coadministrador' then 'pareja_a_casa' end;
  else
    v_rol_d := public.fin_rol_de(v_libro.hogar_id, p_destino_persona);
    if p_destino_persona <> v_yo and v_rol = 'coadministrador' and v_rol_d = 'dueno' then
      v_ruta := 'pareja_a_dueno';
      v_ldest := (select l.id from public.fin_libros l
                  where l.hogar_id = v_libro.hogar_id and l.tipo = 'personal' and l.titular_id = p_destino_persona);
    end if;
  end if;
  if v_ruta is null or v_ldest is null then
    raise exception using errcode = '22023',
      message = 'Esa ruta no está permitida: solo pareja a dueño, dueño a casa y pareja a casa.';
  end if;

  -- La subcuenta: obligatoria a la casa, nula a una persona.
  if v_ruta = 'pareja_a_dueno' then
    if p_subcuenta is not null then
      raise exception using errcode = '22023', message = 'Una transferencia a una persona no lleva subcuenta.';
    end if;
  elsif p_subcuenta is null or not exists (
      select 1 from public.fin_casa_subcuentas s
      where s.id = p_subcuenta and s.hogar_id = v_libro.hogar_id and s.libro_id = v_ldest and s.activa) then
    raise exception using errcode = '22023',
      message = 'Elige una subcuenta activa de la casa del hogar para esa transferencia.';
  end if;

  insert into public.fin_transferencias (id, hogar_id, ruta, persona_origen_id, persona_destino_id,
    libro_origen_id, libro_destino_id, cuenta_origen_id, monto_centavos, fecha, nota, propuesta_por, subcuenta_id)
  values (p_id, v_libro.hogar_id, v_ruta, v_yo, p_destino_persona, v_libro.id, v_ldest, p_cuenta_origen,
          p_monto_centavos, p_fecha, p_nota, v_yo, p_subcuenta);

  -- Aviso al receptor (sin monto ni nota): la persona destino o, si recibe la casa, el otro adulto con Finanzas.
  for r in
    select d.persona_id
      from public.ali_destinatarios_cuentas(v_libro.hogar_id, false) d
     where d.persona_id <> v_yo
       and public.fin_destinatario_valido(v_libro.hogar_id, d.persona_id)
       and (p_destino_persona is null or d.persona_id = p_destino_persona)
  loop
    perform public.avisos_insertar(v_libro.hogar_id, r.persona_id, 'finanzas', 'transferencia_pendiente', v_ldest,
                                   'transferencia', p_id, 'transferencia:' || p_id::text, now(), v_yo, now());
  end loop;
  return p_id;
end
$$;

comment on function public.fin_proponer_transferencia(uuid, uuid, uuid, bigint, date, text, uuid) is
  'Propone una transferencia desde tu libro personal: a la persona dueña (si eres la pareja; p_subcuenta nulo) o, '
  'con p_destino_persona nulo, a una SUBCUENTA activa de la casa (p_subcuenta obligatoria; 22023 si falta o no es de '
  'la casa). Queda pendiente: sin confirmación no hay movimiento. Avisa al receptor (transferencia_pendiente, sin monto). '
  'Idempotente por p_id (20261179): mismo id, misma persona y mismo contenido devuelve el id aunque la propuesta ya se haya '
  'respondido; otro contenido u otra persona, 23505. Enviar siempre p_fecha.';
