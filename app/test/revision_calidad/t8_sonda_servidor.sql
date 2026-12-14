-- T8 · Sonda del servidor con ojos de atacante: migración 20261178 (tienda) y 20261179 (proponer transferencia).
-- NO es una prueba del repositorio de supabase/: es una sonda de calidad. Cómo correrla (sin tocar supabase/):
--   bash app/test/revision_calidad/correr_sonda_t8.sh
-- Cada afirmación imprime «ok - …»; la que falla lanza «HALLAZGO …» y detiene la sonda (el runner dice el estado).
-- Los ayudantes (pruebas.como, pruebas.falla, pruebas.igual…) son los de supabase/tests/01_utilidades.sql.
begin;

-- CONTROL 20261178: lo que la migración dice cubrir se rechaza con 22023.
select pruebas.falla($$select public.ali8s_normalizar_comercio('Tienda' || chr(8294))$$,
  'T8-0 control: U+2066 (aislamiento de dirección) se rechaza', '22023');
select pruebas.falla($$select public.ali8s_normalizar_comercio('Tienda' || chr(173))$$,
  'T8-0 control: U+00AD (guion suave) se rechaza', '22023');
select pruebas.falla($$select public.ali8s_normalizar_comercio(chr(160))$$,
  'T8-0 control: solo U+00A0 se rechaza como nombre en blanco', '22023');

-- HALLAZGO A-B3 (bajo): invisibles que siguen pasando por ali8s_normalizar_comercio y por el CHECK de la tabla.
select pruebas.falla($$select public.ali8s_normalizar_comercio(chr(10240))$$,
  'HALLAZGO A-B3: una tienda de solo U+2800 (braille en blanco) debería rechazarse', '22023');
select pruebas.falla($$select public.ali8s_normalizar_comercio('Tienda' || chr(1564))$$,
  'HALLAZGO A-B3: U+061C (marca de letra árabe) debería rechazarse', '22023');
select pruebas.falla($$select public.ali8s_normalizar_comercio('Tie' || chr(847) || 'nda')$$,
  'HALLAZGO A-B3: U+034F (unión de grafemas) debería rechazarse', '22023');
select pruebas.falla($$select public.ali8s_normalizar_comercio('Tienda' || chr(917569))$$,
  'HALLAZGO A-B3: U+E0041 (carácter de etiqueta) debería rechazarse', '22023');
rollback;
