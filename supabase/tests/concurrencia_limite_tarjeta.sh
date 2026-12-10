#!/usr/bin/env bash
# =============================================================================
# GRAVITY · Prueba de CONCURRENCIA del límite de tarjeta (migración 20261159)
# =============================================================================
# Dos dispositivos compran a la vez con la misma tarjeta, cada uno por $6,000.00, y la tarjeta tiene $10,000.00
# disponibles. Solo una compra debe entrar: la otra espera (pg_advisory_xact_lock por tarjeta) a que la primera
# termine, la ve y se rechaza con FN001. Sin el candado, entrarían las dos.
#
# No cabe en tests/NN_*.sql (cada archivo corre en UNA sesión con begin/rollback), por eso es un script aparte
# que `correr.sh` NO ejecuta. Prepara su propia base desechable, como `correr.sh`.
#
# Uso:   supabase/tests/concurrencia_limite_tarjeta.sh
# Variables: GRAVITY_PG_URL, PG_BIN (ver pg_local.sh). Sale con 0 si solo entró una compra; 1 si no.
# Todo es inventado; la base se borra al terminar.
# =============================================================================
set -euo pipefail

DIR_PRUEBAS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DIR_SUPABASE="$(cd "$DIR_PRUEBAS/.." && pwd)"
# shellcheck source=supabase/tests/pg_local.sh
source "$DIR_PRUEBAS/pg_local.sh"

BD="gravity_concurrencia_$$"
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

TARJETA='f9a00000-0000-4000-8000-000000000001'
pg_local_psql "$BD" -o /dev/null -c "
  insert into public.fin_cuentas (id, hogar_id, libro_id, nombre, tipo, limite_centavos)
  values ('$TARJETA', 'b0000000-0000-4000-8000-000000000001',
          pruebas.libro_personal('ana@ejemplo.test'), 'Tarjeta de la prueba de concurrencia', 'tarjeta', 1000000)"

cat >"$TMP/sesion.sql" <<'SQL'
-- :demora = segundos que la sesión retiene su transacción abierta antes de confirmar
begin;
select pruebas.como('ana@ejemplo.test');
insert into public.fin_movimientos (hogar_id, tipo, fecha, registrado_en, cuenta_origen_id, cuenta_destino_id, monto_centavos)
values ('b0000000-0000-4000-8000-000000000001', 'gasto', '2026-12-09', '2026-12-09 12:00-06',
        :'tarjeta', 'c2000000-0000-4000-8000-000000000001', 600000);
select pg_sleep(:demora);
commit;
SQL

correr() { # correr <demora> <salida>
  pg_local_psql "$BD" -o /dev/null -v VERBOSITY=verbose -v demora="$1" -v tarjeta="$TARJETA" -f "$TMP/sesion.sql" >"$2" 2>&1 \
    && echo 0 >"$2.estado" || echo 1 >"$2.estado"
}

echo "Dos compras de \$6,000.00 a la vez con \$10,000.00 disponibles..."
INICIO=$(date +%s)
correr 3 "$TMP/a.txt" &          # A entra primero y retiene su transacción 3 segundos
sleep 1
correr 0 "$TMP/b.txt" &          # B llega con A todavía abierta: debe esperar a A y ver su compra
wait
FIN=$(date +%s)

COMPRAS="$(pg_local_psql "$BD" -At -c "select count(*) from public.fin_movimientos where cuenta_origen_id = '$TARJETA'")"
TOTAL="$(pg_local_psql "$BD" -At -c "select coalesce(sum(monto_centavos), 0) from public.fin_movimientos where cuenta_origen_id = '$TARJETA'")"
EST_A="$(cat "$TMP/a.txt.estado")"; EST_B="$(cat "$TMP/b.txt.estado")"

echo "  A: estado $EST_A · B: estado $EST_B · compras que entraron: $COMPRAS · suma: $TOTAL centavos · duración: $((FIN - INICIO)) s"
if [[ "$COMPRAS" == "1" && "$TOTAL" == "600000" && "$EST_A" == "0" && "$EST_B" == "1" ]] \
   && grep -q 'FN001' "$TMP/b.txt" && grep -q 'limite_tarjeta_excedido' "$TMP/b.txt" && [[ $((FIN - INICIO)) -ge 3 ]]; then
  echo "Resultado: TODO PASA · entró solo una compra y la otra (que esperó) se rechazó con FN001."
  exit 0
fi
echo "Resultado: FALLA · se esperaba una sola compra aceptada (A), B rechazada con FN001 y B esperando a A."
echo "--- A"; cat "$TMP/a.txt"; echo "--- B"; cat "$TMP/b.txt"
exit 1
