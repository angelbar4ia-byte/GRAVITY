-- =============================================================================
-- GRAVITY · Alimentación · La tienda de la lista de compras rechaza los invisibles sin glifo y los nombres sin nada visible (hallazgo A-B3, bajo)
-- (docs/revisiones/fase-8-registro-voz-alimentacion-ci.md, A-B3; D3, D5, D6)
-- =============================================================================
-- Contexto. 20261178 cerró una lista de invisibles, pero una tienda hecha solo de otros caracteres sin glifo (U+2800 braille en blanco,
-- U+061C, U+034F, U+180B a U+180F, U+206A a U+206F, U+FE00 a U+FE0F, caracteres de etiqueta U+E0001 y U+E0020 a U+E007F, U+FFF9 a U+FFFB...)
-- seguía siendo válida y se mostraba como una tienda vacía.
--
-- Lista adoptada (la misma que debe usar el dominio Dart), por rangos de código:
--   INVISIBLES (no se permiten en ninguna posición de la tienda):
--     U+00AD, U+034F, U+061C, U+115F, U+1160, U+17B4-17B5, U+180B-180F, U+200B-200F, U+2028-202E, U+2060-206F, U+2800, U+3164,
--     U+FE00-FE0F, U+FEFF, U+FFA0, U+FFF9-FFFB, U+1BCA0-1BCA3, U+1D173-1D17A, U+E0001, U+E0020-E007F, U+E0100-E01EF
--     (más los caracteres de control, que ya se rechazaban).
--   ESPACIOS (se recortan y no cuentan como visibles): U+0020, U+00A0, U+1680, U+2000-200A, U+202F, U+205F, U+3000.
--   MARCAS COMBINANTES (no cuentan como visibles por sí solas): U+0300-036F, U+1AB0-1AFF, U+1DC0-1DFF, U+20D0-20FF, U+FE20-FE2F.
--   VISIBLE = cualquier otro carácter (letra, número, símbolo, emoji sin selector, otros alfabetos). La tienda debe tener al menos uno.
--   Siguen siendo válidos: acentos y ñ (precompuestos o con marca combinante tras una letra), emoji sin selector, otros alfabetos y el
--   espacio duro ENTRE letras (se conserva tal cual).
--
-- Qué hace (hacia adelante; no edita ninguna migración anterior):
--   1. Limpia lo ya guardado: quita de `comercio` los invisibles, recorta los espacios de los extremos y deja nulo el que quede vacío o sin
--      carácter visible, para que el CHECK nuevo se pueda validar. Un renglón comprado no se puede editar por la guardia (`ali8s_b_guardia`);
--      por eso, solo dentro de esta transacción, se apaga la guardia y `ali7_a_propio` durante la limpieza y se vuelven a encender.
--      No toca nombre, cantidad, precio, unidad, fecha ni quién lo compró.
--   2. Reemplaza el CHECK `ali_lista_simple_comercio_valido`.
--   3. Reemplaza `ali8s_normalizar_comercio` con las mismas reglas (mismos mensajes que 20261178).
--   4. Reemplaza `ali8s_validar_item`: el nombre del producto, hecho solo de espacios no ASCII, invisibles o marcas, da el mismo 22023 que
--      uno vacío («Escribe el nombre del producto.»). El nombre NO rechaza invisibles en medio (un emoji con U+200D sigue valiendo); solo
--      exige un carácter visible. No cambia el CHECK de `nombre` (no hay forma honesta de «limpiar» un nombre ya guardado).
-- No cambia ningún privilegio ni firma. Migración nueva. Sin secretos ni datos reales.
-- =============================================================================

-- 1. Limpiar lo ya guardado ----------------------------------------------------------------------------------------------
alter table public.ali_lista_simple disable trigger ali8s_b_guardia;
alter table public.ali_lista_simple disable trigger ali7_a_propio;

update public.ali_lista_simple
   set comercio = nullif(
         regexp_replace(
           regexp_replace(comercio, '[­͏؜ᅟᅠ឴឵᠋-᠏​-‏ -‮⁠-⁯⠀ㅤ︀-️﻿ﾠ￹-￻\U0001BCA0-\U0001BCA3\U0001D173-\U0001D17A\U000E0001\U000E0020-\U000E007F\U000E0100-\U000E01EF]', '', 'g'),
           '^[    -   　]+|[    -   　]+$', '', 'g'),
         '')
 where comercio ~ '[­͏؜ᅟᅠ឴឵᠋-᠏​-‏ -‮⁠-⁯⠀ㅤ︀-️﻿ﾠ￹-￻\U0001BCA0-\U0001BCA3\U0001D173-\U0001D17A\U000E0001\U000E0020-\U000E007F\U000E0100-\U000E01EF]'
    or comercio ~ '^[    -   　]|[    -   　]$';

update public.ali_lista_simple
   set comercio = null
 where comercio is not null
   and comercio !~ '[^    -   　̀-ͯ᪰-᫿᷀-᷿⃐-⃿︠-︯­͏؜ᅟᅠ឴឵᠋-᠏​-‏ -‮⁠-⁯⠀ㅤ︀-️﻿ﾠ￹-￻\U0001BCA0-\U0001BCA3\U0001D173-\U0001D17A\U000E0001\U000E0020-\U000E007F\U000E0100-\U000E01EF[:cntrl:]]';

alter table public.ali_lista_simple enable trigger ali8s_b_guardia;
alter table public.ali_lista_simple enable trigger ali7_a_propio;

-- 2. El CHECK ------------------------------------------------------------------------------------------------------------
alter table public.ali_lista_simple drop constraint ali_lista_simple_comercio_valido;
alter table public.ali_lista_simple
  add constraint ali_lista_simple_comercio_valido check (
    comercio is null
    or (char_length(comercio) between 1 and 60 and comercio = btrim(comercio)
        and comercio !~ '[[:cntrl:]­͏؜ᅟᅠ឴឵᠋-᠏​-‏ -‮⁠-⁯⠀ㅤ︀-️﻿ﾠ￹-￻\U0001BCA0-\U0001BCA3\U0001D173-\U0001D17A\U000E0001\U000E0020-\U000E007F\U000E0100-\U000E01EF]'
        and comercio ~ '[^    -   　̀-ͯ᪰-᫿᷀-᷿⃐-⃿︠-︯]'));

-- 3. El validador de la tienda -------------------------------------------------------------------------------------------
create or replace function public.ali8s_normalizar_comercio(p_comercio text)
returns text
language plpgsql immutable
set search_path = ''
as $$
declare
  v_c text;
begin
  if p_comercio is null then
    return null;
  end if;
  v_c := btrim(regexp_replace(p_comercio, '[[:space:]]+', ' ', 'g'));
  if char_length(v_c) = 0 then
    raise exception using errcode = '22023', message = 'Escribe el nombre de la tienda o déjalo sin indicar.';
  end if;
  if char_length(v_c) > 60 then
    raise exception using errcode = '22023', message = 'La tienda es de hasta 60 caracteres.';
  end if;
  if v_c ~ '[[:cntrl:]­͏؜ᅟᅠ឴឵᠋-᠏​-‏ -‮⁠-⁯⠀ㅤ︀-️﻿ﾠ￹-￻\U0001BCA0-\U0001BCA3\U0001D173-\U0001D17A\U000E0001\U000E0020-\U000E007F\U000E0100-\U000E01EF]' then
    raise exception using errcode = '22023', message = 'La tienda no lleva caracteres de control ni invisibles.';
  end if;
  -- Sin ningún carácter visible (solo espacios no ASCII o marcas combinantes): lo mismo que vacío.
  if v_c !~ '[^    -   　̀-ͯ᪰-᫿᷀-᷿⃐-⃿︠-︯]' then
    raise exception using errcode = '22023', message = 'Escribe el nombre de la tienda o déjalo sin indicar.';
  end if;
  return v_c;
end
$$;
comment on function public.ali8s_normalizar_comercio(text) is
  'Comercio de un renglón: nulo se queda nulo; recorta y junta espacios; 1 a 60 caracteres; sin control ni invisibles sin glifo (ver 20261186); '
  'debe tener al menos un carácter visible (si no, 22023 como vacío). Interna.';

-- 4. El nombre del producto ----------------------------------------------------------------------------------------------
create or replace function public.ali8s_validar_item(p_nombre text, p_cantidad integer, p_precio bigint)
returns text
language plpgsql immutable
set search_path = ''
as $$
declare
  v_nombre text := btrim(regexp_replace(coalesce(p_nombre, ''), '[[:space:]]+', ' ', 'g'));
begin
  if char_length(v_nombre) = 0 or v_nombre !~ '[^    -   　̀-ͯ᪰-᫿᷀-᷿⃐-⃿︠-︯­͏؜ᅟᅠ឴឵᠋-᠏​-‏ -‮⁠-⁯⠀ㅤ︀-️﻿ﾠ￹-￻\U0001BCA0-\U0001BCA3\U0001D173-\U0001D17A\U000E0001\U000E0020-\U000E007F\U000E0100-\U000E01EF[:cntrl:]]' then
    raise exception using errcode = '22023', message = 'Escribe el nombre del producto.';
  end if;
  if char_length(v_nombre) > 80 then
    raise exception using errcode = '22023', message = 'El nombre del producto es de hasta 80 caracteres.';
  end if;
  if v_nombre ~ '[[:cntrl:]]' then
    raise exception using errcode = '22023', message = 'El nombre del producto no lleva caracteres de control.';
  end if;
  if p_cantidad is null or p_cantidad < 1 or p_cantidad > 9999999 then
    raise exception using errcode = '22023', message = 'La cantidad es mayor que cero y de hasta 9,999.999.';
  end if;
  if p_precio is not null and (p_precio < 1 or p_precio > 10000000) then
    raise exception using errcode = '22023', message = 'El precio va en centavos, mayor que cero y de hasta $100,000.00. Sin precio, déjalo vacío.';
  end if;
  return v_nombre;
end
$$;
comment on function public.ali8s_validar_item(text, integer, bigint) is
  'Valida nombre (1 a 80, sin control, con al menos un carácter visible), cantidad (1 a 9999999 milésimas) y precio (nulo o 1 a 10000000 centavos). Interna.';
