#!/usr/bin/env bash
# =============================================================================
# GRAVITY · Prueba de CONCURRENCIA de fin_proponer_transferencia (migración 20261179): la cola sin conexión no duplica
# =============================================================================
# Escenario A: la cola reenvía el MISMO id y contenido desde dos sesiones a la vez (la primera retiene su transacción 3 s): las dos
#              terminan bien con el mismo id, queda UNA fila y la segunda espera (sin 23505 por la llave primaria).
# Escenario B: dos sesiones mandan el MISMO id con montos distintos a la vez: entra una; la otra se rechaza con 23505 y no deja nada.
# Escenario C: el id de Alex lo reenvía Ana (tercera persona, con la cuenta de Alex): 42501, la fila no cambia.
#
# No cabe en tests/NN_*.sql (cada archivo corre en UNA sesión), por eso es un script aparte que `correr.sh` NO ejecuta.
# Uso:   supabase/tests/concurrencia_proponer_transferencia.sh   (variables GRAVITY_PG_URL, PG_BIN; ver pg_local.sh)
# Sale con 0 si todo se cumple; 1 si no. Todo es inventado; la base se borra al terminar.
# =============================================================================
set -euo pipefail

DIR_PRUEBAS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DIR_SUPABASE="$(cd "$DIR_PRUEBAS/.." && pwd)"
# shellcheck source=supabase/tests/pg_local.sh
source "$DIR_PRUEBAS/pg_local.sh"

BD="gravity_concurrencia_proponer_transferencia_$$"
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
CUENTA='c4000000-0000-4000-8000-000000000001'        # banco de Alex (pareja)
ID_A='a1790000-0000-4000-8000-00000000000a'
ID_B='a1790000-0000-4000-8000-00000000000b'
ID_C='a1790000-0000-4000-8000-00000000000c'

sql() { pg_local_psql "$BD" -At -c "$1"; }
ANA="$(sql "select pruebas.id_persona('ana@ejemplo.test')")"

cat >"$TMP/proponer.sql" <<'SQL'
begin;
select pruebas.como(:'quien');
select 'resultado: ' || (public.fin_proponer_transferencia(:'id'::uuid, :'cuenta'::uuid, :'destino'::uuid, :monto, '2026-11-10', 'Para el seguro'))::text;
select pg_sleep(:demora);
commit;
SQL

correr() { # correr <demora> <salida> <quien> <id> <cuenta> <destino> <monto>
  pg_local_psql "$BD" -At -v VERBOSITY=verbose -v demora="$1" -v quien="$3" -v id="$4" -v cuenta="$5" -v destino="$6" -v monto="$7" \
    -f "$TMP/proponer.sql" >"$2" 2>&1 \
    && echo 0 >"$2.estado" || echo 1 >"$2.estado"
}
FALLOS=0
fallo() { echo "  FALLA · $1"; shift; for f in "$@"; do echo "--- $f"; cat "$f"; done; FALLOS=1; }

echo "Escenario A: el mismo envío llega dos veces a la vez..."
INICIO=$(date +%s)
correr 3 "$TMP/a1.txt" alex@ejemplo.test "$ID_A" "$CUENTA" "$ANA" 50000 &
sleep 1
correr 0 "$TMP/a2.txt" alex@ejemplo.test "$ID_A" "$CUENTA" "$ANA" 50000 &
wait
FIN=$(date +%s)
E1="$(cat "$TMP/a1.txt.estado")"; E2="$(cat "$TMP/a2.txt.estado")"
N="$(sql "select count(*) from public.fin_transferencias where id = '$ID_A'")"
echo "  primera: estado $E1 · segunda: estado $E2 · filas: $N · duración: $((FIN - INICIO)) s"
if [[ "$E1" == "0" && "$E2" == "0" && "$N" == "1" && $((FIN - INICIO)) -ge 3 ]] \
   && grep -q "resultado: $ID_A" "$TMP/a1.txt" && grep -q "resultado: $ID_A" "$TMP/a2.txt"; then
  echo "  OK · una sola fila; la segunda esperó y devolvió el mismo id."
else
  fallo "se esperaba una fila, las dos sin error con el mismo id y que la segunda esperara." "$TMP/a1.txt" "$TMP/a2.txt"
fi

echo "Escenario B: el mismo id con montos distintos a la vez..."
INICIO=$(date +%s)
correr 3 "$TMP/b1.txt" alex@ejemplo.test "$ID_B" "$CUENTA" "$ANA" 50000 &
sleep 1
correr 0 "$TMP/b2.txt" alex@ejemplo.test "$ID_B" "$CUENTA" "$ANA" 70000 &
wait
FIN=$(date +%s)
E1="$(cat "$TMP/b1.txt.estado")"; E2="$(cat "$TMP/b2.txt.estado")"
M="$(sql "select string_agg(monto_centavos::text, ',') from public.fin_transferencias where id = '$ID_B'")"
echo "  primera: estado $E1 · segunda: estado $E2 · monto guardado: $M · duración: $((FIN - INICIO)) s"
if [[ "$E1" == "0" && "$E2" == "1" && "$M" == "50000" ]] && grep -q "23505" "$TMP/b2.txt"; then
  echo "  OK · entró la primera; la segunda se rechazó con 23505 y no cambió nada."
else
  fallo "se esperaba que la primera entrara y la segunda saliera con 23505." "$TMP/b1.txt" "$TMP/b2.txt"
fi

echo "Escenario C: una tercera persona reusa el id de Alex..."
correr 0 "$TMP/c0.txt" alex@ejemplo.test "$ID_C" "$CUENTA" "$ANA" 50000
correr 0 "$TMP/c1.txt" ana@ejemplo.test "$ID_C" "$CUENTA" "$ANA" 50000
E1="$(cat "$TMP/c1.txt.estado")"
P="$(sql "select persona_origen_id = pruebas.id_persona('alex@ejemplo.test') from public.fin_transferencias where id = '$ID_C'")"
echo "  Ana: estado $E1 · la fila sigue siendo de Alex: $P"
if [[ "$E1" == "1" && "$P" == "t" ]] && grep -q "42501" "$TMP/c1.txt"; then
  echo "  OK · rechazada; la fila no cambió de dueño."
else
  fallo "se esperaba rechazo y la fila intacta." "$TMP/c1.txt"
fi

if [[ "$FALLOS" == "0" ]]; then
  echo "Resultado: TODO PASA · reenvíos simultáneos del mismo id no duplican ni chocan con la llave; otro contenido o persona se rechaza."
  exit 0
fi
echo "Resultado: FALLA"
exit 1
