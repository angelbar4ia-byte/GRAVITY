#!/usr/bin/env bash
# =============================================================================
# GRAVITY · Prueba de CONCURRENCIA de ali_fijar_libro_casa y del guardado del libro al cerrar la compra (migración 20261174)
# =============================================================================
# Escenario A: la dueña y la pareja fijan a la vez el MISMO libro. Terminan bien las dos, queda UNA fila, una dice ya_estaba = false y la otra
#              ya_estaba = true (el candado por hogar las serializa: la segunda espera, ve lo de la primera).
# Escenario B: la dueña y la pareja fijan a la vez libros DISTINTOS. Terminan bien las dos (sin violar la llave de la tabla), queda UNA fila y
#              el libro guardado es el de la que entró después (la segunda espera a la primera).
# Escenario C: sin libro elegido y con un solo compartido, la dueña y la pareja cierran a la vez DOS compras distintas. Terminan bien las dos
#              (dos gastos, cada producto ligado a su gasto) y hay UNA fila de ajustes con el libro de la casa.
#
# No cabe en tests/NN_*.sql (cada archivo corre en UNA sesión con begin/rollback), por eso es un script aparte que `correr.sh` NO ejecuta.
# Prepara su propia base desechable, como `concurrencia_registrar_lote.sh`.
#
# Uso:   supabase/tests/concurrencia_fijar_libro.sh
# Variables: GRAVITY_PG_URL, PG_BIN (ver pg_local.sh). Sale con 0 si todo se cumple; 1 si no.
# Todo es inventado; la base se borra al terminar.
# =============================================================================
set -euo pipefail

DIR_PRUEBAS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DIR_SUPABASE="$(cd "$DIR_PRUEBAS/.." && pwd)"
# shellcheck source=supabase/tests/pg_local.sh
source "$DIR_PRUEBAS/pg_local.sh"

BD="gravity_concurrencia_fijar_libro_$$"
TMP="$(mktemp -d)"

pg_local_iniciar
trap 'rm -rf "$TMP"; pg_local_detener' EXIT   # después de iniciar: pg_local_iniciar pone su propio trap
pg_local_crear_bd "$BD"
echo "Preparando la base (emulación, migraciones, seed y ayudantes)..."
pg_local_psql "$BD" -o /dev/null -f "$DIR_PRUEBAS/00_emulacion_supabase.sql"
for m in "$DIR_SUPABASE"/migrations/*.sql; do
  pg_local_psql "$BD" -o /dev/null --single-transaction -f "$m" 2>/dev/null
done
pg_local_psql "$BD" -o /dev/null --single-transaction -f "$DIR_SUPABASE/seed.sql"
pg_local_psql "$BD" -o /dev/null -f "$DIR_PRUEBAS/01_utilidades.sql"

HOGAR='b0000000-0000-4000-8000-000000000001'
CASA='f1000000-0000-4000-8000-000000000001'          # libro compartido de la casa (seed)
OTRO='a9300000-0000-4000-8000-000000000001'          # segundo compartido (se crea aquí)
CAJA='c5000000-0000-4000-8000-000000000002'          # caja chica de la casa (efectivo)
mov() { printf 'a9100000-0000-4000-8000-%012d' "$1"; }
item() { printf 'a9000000-0000-4000-8000-%012d' "$1"; }

sql() { pg_local_psql "$BD" -At -c "$1"; }
reiniciar() { sql "delete from public.ali_ajustes" >/dev/null; }

# Productos comprados (los pone la dueña con las funciones de siempre): 1 ($30.00) y 2 ($20.00).
pg_local_psql "$BD" -o /dev/null -c "
  begin;
  select pruebas.como('ana@ejemplo.test');
  select public.ali_agregar_item_simple('$HOGAR', ('a9000000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid, 'Producto ' || n, 1000, p)
    from (values (1, 3000), (2, 2000)) as t(n, p);
  select public.ali_marcar_item_simple(('a9000000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid) from generate_series(1, 2) n;
  commit;"

# Fija el libro :libro como :quien y retiene la transacción :demora segundos.
cat >"$TMP/fijar.sql" <<'SQL'
begin;
select pruebas.como(:'quien');
select 'resultado: ' || (public.ali_fijar_libro_casa(:'hogar'::uuid, :'libro'::uuid))::text;
select pg_sleep(:demora);
commit;
SQL

# Cierra el lote :ids con el movimiento :mov como :quien y retiene la transacción :demora segundos.
cat >"$TMP/cierre.sql" <<'SQL'
begin;
select pruebas.como(:'quien');
select 'resultado: ' || (public.ali_registrar_lote_simple(:'hogar'::uuid, :'mov'::uuid, :'cuenta'::uuid, string_to_array(:'ids', ',')::uuid[]))::text;
select pg_sleep(:demora);
commit;
SQL

correr() { # correr <archivo.sql> <demora> <salida> <quien> [libro] [mov] [ids]
  pg_local_psql "$BD" -At -v VERBOSITY=verbose -v demora="$2" -v hogar="$HOGAR" -v cuenta="$CAJA" -v quien="$4" \
    -v libro="${5:-$CASA}" -v mov="${6:-$(mov 0)}" -v ids="${7:-$(item 1)}" \
    -f "$TMP/$1" >"$3" 2>&1 \
    && echo 0 >"$3.estado" || echo 1 >"$3.estado"
}

FALLOS=0
fallo() { echo "  FALLA · $1"; shift; for f in "$@"; do echo "--- $f"; cat "$f"; done; FALLOS=1; }

# Un segundo libro compartido activo del hogar (para el escenario B).
sql "insert into public.fin_libros (id, hogar_id, nombre, tipo) values ('$OTRO', '$HOGAR', 'Otro compartido (prueba)', 'compartido')" >/dev/null

echo "Escenario A: la dueña y la pareja fijan a la vez el MISMO libro..."
reiniciar
INICIO=$(date +%s)
correr fijar.sql 3 "$TMP/a1.txt" ana@ejemplo.test "$CASA" &
sleep 1
correr fijar.sql 0 "$TMP/a2.txt" alex@ejemplo.test "$CASA" &
wait
FIN=$(date +%s)
E1="$(cat "$TMP/a1.txt.estado")"; E2="$(cat "$TMP/a2.txt.estado")"
N="$(sql "select count(*) from public.ali_ajustes")"; L="$(sql "select libro_casa_id from public.ali_ajustes")"
echo "  dueña: estado $E1 · pareja: estado $E2 · filas: $N · libro: $L · duración: $((FIN - INICIO)) s"
if [[ "$E1" == "0" && "$E2" == "0" && "$N" == "1" && "$L" == "$CASA" && $((FIN - INICIO)) -ge 3 ]] \
   && grep -q '"ya_estaba": false' "$TMP/a1.txt" && grep -q '"ya_estaba": true' "$TMP/a2.txt"; then
  echo "  OK · una sola fila; la que llegó con la otra abierta esperó y vio lo de la primera (ya_estaba = true)."
else
  fallo "se esperaba una fila, las dos sin error, ya_estaba false y true y que la segunda esperara." "$TMP/a1.txt" "$TMP/a2.txt"
fi

echo "Escenario B: la dueña y la pareja fijan a la vez libros DISTINTOS..."
reiniciar
INICIO=$(date +%s)
correr fijar.sql 3 "$TMP/b1.txt" ana@ejemplo.test "$CASA" &
sleep 1
correr fijar.sql 0 "$TMP/b2.txt" alex@ejemplo.test "$OTRO" &
wait
FIN=$(date +%s)
E1="$(cat "$TMP/b1.txt.estado")"; E2="$(cat "$TMP/b2.txt.estado")"
N="$(sql "select count(*) from public.ali_ajustes")"; L="$(sql "select libro_casa_id from public.ali_ajustes")"
echo "  dueña: estado $E1 · pareja: estado $E2 · filas: $N · libro: $L · duración: $((FIN - INICIO)) s"
if [[ "$E1" == "0" && "$E2" == "0" && "$N" == "1" && "$L" == "$OTRO" && $((FIN - INICIO)) -ge 3 ]] \
   && grep -q '"ya_estaba": false' "$TMP/b1.txt" && grep -q '"ya_estaba": false' "$TMP/b2.txt"; then
  echo "  OK · una sola fila, sin error de llave; quedó el libro de la que entró después."
else
  fallo "se esperaba una fila, las dos sin error y el libro de la segunda." "$TMP/b1.txt" "$TMP/b2.txt"
fi

echo "Escenario C: sin libro elegido (y un solo compartido), dos cierres distintos a la vez..."
reiniciar
sql "update public.fin_libros set activo = false where id = '$OTRO'" >/dev/null
INICIO=$(date +%s)
correr cierre.sql 3 "$TMP/c1.txt" ana@ejemplo.test "$CASA" "$(mov 1)" "$(item 1)" &
sleep 1
correr cierre.sql 0 "$TMP/c2.txt" alex@ejemplo.test "$CASA" "$(mov 2)" "$(item 2)" &
wait
FIN=$(date +%s)
E1="$(cat "$TMP/c1.txt.estado")"; E2="$(cat "$TMP/c2.txt.estado")"
N="$(sql "select count(*) from public.ali_ajustes")"; L="$(sql "select libro_casa_id from public.ali_ajustes")"
G="$(sql "select count(*) from public.fin_movimientos where id in ('$(mov 1)', '$(mov 2)')")"
V1="$(sql "select count(*) from public.ali_lista_simple where movimiento_id = '$(mov 1)' and id = '$(item 1)'")"
V2="$(sql "select count(*) from public.ali_lista_simple where movimiento_id = '$(mov 2)' and id = '$(item 2)'")"
echo "  dueña: estado $E1 · pareja: estado $E2 · filas de ajustes: $N · libro: $L · gastos: $G · ligados: $V1/$V2 · duración: $((FIN - INICIO)) s"
if [[ "$E1" == "0" && "$E2" == "0" && "$N" == "1" && "$L" == "$CASA" && "$G" == "2" && "$V1" == "1" && "$V2" == "1" ]]; then
  echo "  OK · dos gastos, cada producto ligado al suyo, una sola fila de ajustes con el libro de la casa."
else
  fallo "se esperaban dos cierres sin error, dos gastos y una fila de ajustes con el libro de la casa." "$TMP/c1.txt" "$TMP/c2.txt"
fi

if [[ "$FALLOS" == "0" ]]; then
  echo "Resultado: TODO PASA · fijar el libro a la vez no rompe la llave, el reenvío no duplica y dos cierres sin libro elegido conviven."
  exit 0
fi
echo "Resultado: FALLA"
exit 1
