#!/usr/bin/env bash
# =============================================================================
# GRAVITY · Prueba de CONCURRENCIA de los pagos grandes (migración 20261183): crear, pagar, deshacer y dar de baja a la vez
# =============================================================================
# Escenario A: la cola reenvía fin_prevision_crear con el MISMO id y contenido desde dos sesiones: las dos terminan bien con el mismo sobre,
#              queda UN gasto y UN sobre, y la segunda espera (candado por id).
# Escenario B: el mismo id con montos distintos a la vez: entra uno; el otro 23505 y no deja nada.
# Escenario C: el MISMO pago (sobre + movimiento) llega dos veces a la vez: las dos bien, el mismo ciclo siguiente, DOS sobres en total.
# Escenario D: DOS movimientos distintos quieren pagar el mismo sobre a la vez: gana uno; el otro 55000 (ya pagado con otro movimiento).
# Escenario E: el MISMO movimiento quiere pagar DOS sobres a la vez: gana uno; el otro 23505 (el movimiento ya pagó otro sobre).
# Escenario F: deshacer el pago y volver a pagar a la vez: se serializan; queda pagado con el segundo movimiento y el ciclo 2 abierto
#              (el mismo id), sin un tercero.
# Escenario G: pagar y dar de baja el gasto a la vez: se serializan; queda el ciclo 1 pagado, el 2 cancelado y el gasto inactivo.
#
# No cabe en tests/NN_*.sql (cada archivo corre en UNA sesión), por eso es un script aparte que `correr.sh` NO ejecuta.
# Uso:   supabase/tests/concurrencia_prevision.sh   (variables GRAVITY_PG_URL, PG_BIN; ver pg_local.sh)
# Sale con 0 si todo se cumple; 1 si no. Todo es inventado; la base se borra al terminar.
# =============================================================================
set -euo pipefail

DIR_PRUEBAS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DIR_SUPABASE="$(cd "$DIR_PRUEBAS/.." && pwd)"
# shellcheck source=supabase/tests/pg_local.sh
source "$DIR_PRUEBAS/pg_local.sh"

BD="gravity_concurrencia_prevision_$$"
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

LIBRO='f1000000-0000-4000-8000-000000000001'
sql() { pg_local_psql "$BD" -At -c "$1"; }
sobre() { echo "md5('sobre_prevision:$1:$2')::uuid"; }

crear() { echo "public.fin_prevision_crear('$1', '$LIBRO', 'Gasto $2 (ejemplo)', 'c2000000-0000-4000-8000-000000000010', $3, '2027-03-27', 'c1000000-0000-4000-8000-000000000019', 12::smallint)"; }
mov() { echo "insert into public.fin_movimientos (id, hogar_id, tipo, fecha, registrado_en, cuenta_origen_id, cuenta_destino_id, monto_centavos, categoria_id)
  values ('$1', 'b0000000-0000-4000-8000-000000000001', 'gasto', '2027-03-20', '2027-03-20 12:00:00-06', 'c5000000-0000-4000-8000-000000000001', 'c2000000-0000-4000-8000-000000000010', $2, 'c1000000-0000-4000-8000-000000000019');"; }

# Fixtures (cada gasto con un nombre propio; cuatro movimientos de la categoría)
G_C='a1830000-0000-4000-8000-00000000000c'; G_D='a1830000-0000-4000-8000-00000000000d'
G_E1='a1830000-0000-4000-8000-0000000000e1'; G_E2='a1830000-0000-4000-8000-0000000000e2'
G_F='a1830000-0000-4000-8000-00000000000f'; G_G='a1830000-0000-4000-8000-000000000010'
cat >"$TMP/prep.sql" <<SQL
begin;
select pruebas.como('ana@ejemplo.test');
select $(crear "$G_C" C 100000);
select $(crear "$G_D" D 100000);
select $(crear "$G_E1" E1 100000);
select $(crear "$G_E2" E2 100000);
select $(crear "$G_F" F 100000);
select $(crear "$G_G" G 100000);
$(for i in 1 2 3 4 5 6 7 8 9; do mov "d1830000-0000-4000-8000-00000000000$i" 100000; done)
commit;
SQL
pg_local_psql "$BD" -o /dev/null -f "$TMP/prep.sql"

cat >"$TMP/sesion.sql" <<'SQL'
begin;
select pruebas.como(:'quien');
select 'resultado: ' || coalesce((:stmt)::text, 'nulo');
select pg_sleep(:demora);
commit;
SQL
correr() { # correr <demora> <salida> <quien> <sentencia>
  pg_local_psql "$BD" -At -v VERBOSITY=verbose -v demora="$1" -v quien="$3" -v stmt="$4" -f "$TMP/sesion.sql" >"$2" 2>&1 \
    && echo 0 >"$2.estado" || echo 1 >"$2.estado"
}
FALLOS=0
fallo() { echo "  FALLA · $1"; shift; for f in "$@"; do echo "--- $f"; cat "$f"; done; FALLOS=1; }
est() { cat "$TMP/$1.estado"; }

echo "Escenario A: el mismo crear llega dos veces a la vez..."
A='a1830000-0000-4000-8000-00000000000a'
INICIO=$(date +%s)
correr 3 "$TMP/a1" ana@ejemplo.test "$(crear "$A" A 100000)" &
sleep 1
correr 0 "$TMP/a2" ana@ejemplo.test "$(crear "$A" A 100000)" &
wait
FIN=$(date +%s)
N="$(sql "select count(*) from public.fin_gastos_previsibles where id = '$A'")"; S="$(sql "select count(*) from public.fin_sobres_prevision where gasto_id = '$A'")"
echo "  estados $(est a1)/$(est a2) · gastos: $N · sobres: $S · duración: $((FIN - INICIO)) s"
if [[ "$(est a1)" == 0 && "$(est a2)" == 0 && "$N" == 1 && "$S" == 1 && $((FIN - INICIO)) -ge 3 ]] \
   && [[ "$(grep -h resultado "$TMP/a1" "$TMP/a2" | sort -u | wc -l)" == 1 ]]; then
  echo "  OK · un gasto, un sobre, el mismo resultado en las dos; la segunda esperó."
else fallo "se esperaba un solo gasto y sobre, las dos sin error con el mismo resultado." "$TMP/a1" "$TMP/a2"; fi

echo "Escenario B: el mismo id con montos distintos a la vez..."
B='a1830000-0000-4000-8000-00000000000b'
correr 3 "$TMP/b1" ana@ejemplo.test "$(crear "$B" B 100000)" &
sleep 1
correr 0 "$TMP/b2" ana@ejemplo.test "$(crear "$B" B 200000)" &
wait
M="$(sql "select string_agg(monto_estimado_centavos::text, ',') from public.fin_gastos_previsibles where id = '$B'")"
echo "  estados $(est b1)/$(est b2) · monto guardado: $M"
if [[ "$(est b1)" == 0 && "$(est b2)" == 1 && "$M" == "100000" ]] && grep -q 23505 "$TMP/b2"; then
  echo "  OK · entró la primera; la segunda 23505 y nada cambió."
else fallo "se esperaba que entrara la primera y la segunda saliera con 23505." "$TMP/b1" "$TMP/b2"; fi

echo "Escenario C: el mismo pago llega dos veces a la vez..."
SC="$(sobre "$G_C" 1)"
correr 3 "$TMP/c1" alex@ejemplo.test "public.fin_prevision_vincular_pago($SC, 'd1830000-0000-4000-8000-000000000001')" &
sleep 1
correr 0 "$TMP/c2" ana@ejemplo.test "public.fin_prevision_vincular_pago($SC, 'd1830000-0000-4000-8000-000000000001')" &
wait
N="$(sql "select count(*) from public.fin_sobres_prevision where gasto_id = '$G_C'")"
P="$(sql "select count(*) from public.fin_sobres_prevision where gasto_id = '$G_C' and estado = 'pagado'")"
echo "  estados $(est c1)/$(est c2) · sobres: $N · pagados: $P"
if [[ "$(est c1)" == 0 && "$(est c2)" == 0 && "$N" == 2 && "$P" == 1 ]] \
   && [[ "$(grep -h resultado "$TMP/c1" "$TMP/c2" | sort -u | wc -l)" == 1 ]]; then
  echo "  OK · un solo pago, un solo ciclo siguiente, la misma respuesta."
else fallo "se esperaban dos sobres (uno pagado) y las dos sesiones bien." "$TMP/c1" "$TMP/c2"; fi

echo "Escenario D: dos movimientos distintos quieren pagar el mismo sobre..."
SD="$(sobre "$G_D" 1)"
correr 3 "$TMP/d1" ana@ejemplo.test "public.fin_prevision_vincular_pago($SD, 'd1830000-0000-4000-8000-000000000002')" &
sleep 1
correr 0 "$TMP/d2" alex@ejemplo.test "public.fin_prevision_vincular_pago($SD, 'd1830000-0000-4000-8000-000000000003')" &
wait
M="$(sql "select pago_movimiento_id from public.fin_sobres_prevision where id = $SD")"
echo "  estados $(est d1)/$(est d2) · pagó: $M"
if [[ "$(est d1)" == 0 && "$(est d2)" == 1 && "$M" == "d1830000-0000-4000-8000-000000000002" ]] && grep -q 55000 "$TMP/d2"; then
  echo "  OK · ganó el primero; el segundo 55000 y el sobre conserva su pago."
else fallo "se esperaba que ganara el primero y el segundo saliera con 55000." "$TMP/d1" "$TMP/d2"; fi

echo "Escenario E: el mismo movimiento quiere pagar dos sobres..."
SE1="$(sobre "$G_E1" 1)"; SE2="$(sobre "$G_E2" 1)"
correr 3 "$TMP/e1" ana@ejemplo.test "public.fin_prevision_vincular_pago($SE1, 'd1830000-0000-4000-8000-000000000004')" &
sleep 1
correr 0 "$TMP/e2" ana@ejemplo.test "public.fin_prevision_vincular_pago($SE2, 'd1830000-0000-4000-8000-000000000004')" &
wait
P="$(sql "select count(*) from public.fin_sobres_prevision where pago_movimiento_id = 'd1830000-0000-4000-8000-000000000004'")"
echo "  estados $(est e1)/$(est e2) · sobres pagados con ese movimiento: $P"
if [[ "$(est e1)" == 0 && "$(est e2)" == 1 && "$P" == 1 ]] && grep -q 23505 "$TMP/e2"; then
  echo "  OK · un movimiento paga un solo sobre; el otro 23505."
else fallo "se esperaba un solo sobre pagado y 23505 en el segundo." "$TMP/e1" "$TMP/e2"; fi

echo "Escenario F: deshacer el pago y volver a pagar a la vez..."
SF="$(sobre "$G_F" 1)"; SF2="$(sobre "$G_F" 2)"
cat >"$TMP/f_prep.sql" <<SQL
begin;
select pruebas.como('ana@ejemplo.test');
select public.fin_prevision_vincular_pago($SF, 'd1830000-0000-4000-8000-000000000005');
select pruebas.registrar('anulacion', 'c2000000-0000-4000-8000-000000000010', 'c5000000-0000-4000-8000-000000000001', 100000,
  '2027-03-20', 'Anulado (ejemplo)', 'd1830000-0000-4000-8000-000000000005');
commit;
SQL
pg_local_psql "$BD" -o /dev/null -f "$TMP/f_prep.sql"
correr 3 "$TMP/f1" ana@ejemplo.test "public.fin_prevision_deshacer_pago($SF)" &
sleep 1
correr 0 "$TMP/f2" alex@ejemplo.test "public.fin_prevision_vincular_pago($SF, 'd1830000-0000-4000-8000-000000000006')" &
wait
ESTADO="$(sql "select estado || ':' || pago_movimiento_id from public.fin_sobres_prevision where id = $SF")"
C2="$(sql "select estado from public.fin_sobres_prevision where id = $SF2")"
N="$(sql "select count(*) from public.fin_sobres_prevision where gasto_id = '$G_F'")"
echo "  estados $(est f1)/$(est f2) · ciclo 1: $ESTADO · ciclo 2: $C2 · sobres: $N"
if [[ "$(est f1)" == 0 && "$(est f2)" == 0 && "$ESTADO" == "pagado:d1830000-0000-4000-8000-000000000006" && "$C2" == "apartando" && "$N" == 2 ]]; then
  echo "  OK · se serializaron: primero se deshizo, luego se pagó con el segundo movimiento y el ciclo 2 (el mismo id) quedó abierto."
else fallo "se esperaba pagado con el segundo movimiento, ciclo 2 abierto y solo dos sobres." "$TMP/f1" "$TMP/f2"; fi

echo "Escenario G: pagar y dar de baja el gasto a la vez..."
SG="$(sobre "$G_G" 1)"; SG2="$(sobre "$G_G" 2)"
correr 3 "$TMP/g1" ana@ejemplo.test "public.fin_prevision_vincular_pago($SG, 'd1830000-0000-4000-8000-000000000007')" &
sleep 1
correr 0 "$TMP/g2" ana@ejemplo.test "public.fin_prevision_dar_de_baja('$G_G')" &
wait
X="$(sql "select (select estado from public.fin_sobres_prevision where id = $SG) || ',' || (select estado from public.fin_sobres_prevision where id = $SG2) || ',' || (select activo::text from public.fin_gastos_previsibles where id = '$G_G')")"
echo "  estados $(est g1)/$(est g2) · ciclo 1, ciclo 2, activo: $X"
if [[ "$(est g1)" == 0 && "$(est g2)" == 0 && "$X" == "pagado,cancelado,false" ]]; then
  echo "  OK · quedó pagado el 1, cancelado el 2 y el gasto inactivo (sin un sobre abierto de un gasto de baja)."
else fallo "se esperaba pagado, cancelado y gasto inactivo." "$TMP/g1" "$TMP/g2"; fi

if [[ "$FALLOS" == "0" ]]; then
  echo "Resultado: TODO PASA · crear, pagar, deshacer y dar de baja se serializan; no hay doble pago ni sobres huérfanos."
  exit 0
fi
echo "Resultado: FALLA"
exit 1
