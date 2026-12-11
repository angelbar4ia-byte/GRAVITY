-- =============================================================================
-- GRAVITY · Alimentación · La tienda de la lista de compras rechaza más invisibles y los nombres «en blanco» (hallazgo A-B1, bajo)
-- (docs/revisiones/fase-8-registro-voz-alimentacion-ci.md, A-B1; D3, D5, D6)
-- =============================================================================
-- Contexto. 20261175 rechazó en `comercio` los caracteres de control y los invisibles de formato más comunes (U+200B–200F, U+2028–202E,
-- U+2060–2064, U+FEFF). La revisión de calidad encontró que seguían pasando, tanto por el CHECK `ali_lista_simple_comercio_valido` como por
-- `ali8s_normalizar_comercio`, estos otros:
--   · U+2066 a U+2069  aislamientos de dirección (LRI, RLI, FSI, PDI; el mismo ataque de dirección que U+202E)
--   · U+00AD           guion suave
--   · U+3164           relleno hangul
--   · U+115F           relleno hangul de inicio (choseong)
--   · U+180E           separador de vocales mongol
--   · U+FE0F           selector de variación 16 (emoji)
-- y que una tienda compuesta SOLO de espacios no ASCII (por ejemplo U+00A0 o U+3000) era válida: el recorte de la función y del CHECK solo
-- conoce el espacio ASCII, así que un nombre «en blanco» se guardaba y se mostraba como una tienda vacía.
--
-- Qué hace (hacia adelante; no edita ninguna migración anterior):
--   1. Limpia lo ya guardado: quita de `comercio` esos invisibles (la tienda conserva el resto del texto) y deja nulo el que quede vacío o
--      en blanco, para que el CHECK nuevo se pueda validar sobre las filas existentes. Un renglón comprado no se puede editar por la guardia
--      (`ali8s_b_guardia`); por eso, solo dentro de esta transacción, se apaga la guardia y `ali7_a_propio` durante esa limpieza y se
--      vuelven a encender. No toca nombre, cantidad, precio, unidad, fecha ni quién lo compró.
--   2. Reemplaza el CHECK: control + todos los invisibles de arriba y de 20261175 NO se permiten en ninguna posición, y el nombre debe tener
--      al menos un carácter que no sea espacio (ASCII, U+00A0, U+1680, U+2000–200A, U+202F, U+205F, U+3000).
--   3. Reemplaza `ali8s_normalizar_comercio` con las mismas reglas (mismo mensaje de invisibles; un nombre en blanco da el mismo 22023 que uno
--      vacío: «Escribe el nombre de la tienda o déjalo sin indicar.»).
-- Las tres funciones de escritura (agregar, editar y marcar) llaman a ese validador y no cambian. No cambia ningún privilegio ni firma.
-- Migración nueva. Sin secretos ni datos reales.
-- =============================================================================

-- 1. Limpiar lo ya guardado ----------------------------------------------------------------------------------------------
alter table public.ali_lista_simple disable trigger ali8s_b_guardia;
alter table public.ali_lista_simple disable trigger ali7_a_propio;

update public.ali_lista_simple
   set comercio = nullif(
         regexp_replace(
           regexp_replace(comercio, '[­ᅟ᠎⁦-⁩ㅤ️]', '', 'g'),
           '^[    -   　]+|[    -   　]+$', '', 'g'),
         '')
 where comercio ~ '[­ᅟ᠎⁦-⁩ㅤ️]'
    or comercio ~ '^[    -   　]+$';

alter table public.ali_lista_simple enable trigger ali8s_b_guardia;
alter table public.ali_lista_simple enable trigger ali7_a_propio;

-- 2. El CHECK ------------------------------------------------------------------------------------------------------------
alter table public.ali_lista_simple drop constraint ali_lista_simple_comercio_valido;
alter table public.ali_lista_simple
  add constraint ali_lista_simple_comercio_valido check (
    comercio is null
    or (char_length(comercio) between 1 and 60 and comercio = btrim(comercio)
        and comercio !~ '[[:cntrl:]­ᅟ᠎​-‏ -‮⁠-⁤⁦-⁩ㅤ️﻿]'
        and comercio !~ '^[    -   　]+$'));

-- 3. El validador --------------------------------------------------------------------------------------------------------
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
  if v_c ~ '[[:cntrl:]­ᅟ᠎​-‏ -‮⁠-⁤⁦-⁩ㅤ️﻿]' then
    raise exception using errcode = '22023', message = 'La tienda no lleva caracteres de control ni invisibles.';
  end if;
  -- Solo espacios que el recorte ASCII no conoce (U+00A0, U+3000...): un nombre en blanco es lo mismo que vacío.
  if v_c ~ '^[    -   　]+$' then
    raise exception using errcode = '22023', message = 'Escribe el nombre de la tienda o déjalo sin indicar.';
  end if;
  return v_c;
end
$$;
comment on function public.ali8s_normalizar_comercio(text) is
  'Comercio de un renglón: nulo se queda nulo; recorta y junta espacios; 1 a 60 caracteres; sin control ni invisibles (U+00AD, U+115F, U+180E, U+200B-200F, '
  'U+2028-202E, U+2060-2064, U+2066-2069, U+3164, U+FE0F, U+FEFF); un nombre solo de espacios (incluidos U+00A0 y U+3000) es 22023. Interna.';
