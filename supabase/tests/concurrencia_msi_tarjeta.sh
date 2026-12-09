#!/usr/bin/env bash
# =============================================================================
# GRAVITY · Prueba de CONCURRENCIA de la creación de un MSI contra una tarjeta (migración 20261163)
# =============================================================================
# Escenario A: dos dispositivos crean a la vez un MSI de $6,000.00 con la misma tarjeta, que tiene $10,000.00 disponibles.
#              Solo uno debe entrar: el otro espera (pg_advisory_xact_lock por tarjeta, el MISMO de las compras), ve al primero y
#              se rechaza con FN001.
# Escenario B: un dispositivo crea un MSI de $6,000.00 y, a la vez, otro registra una compra de $6,000.00 con la misma tarjeta (tarjeta
#              nueva, también con $10,000.00). Solo debe entrar uno: el que llega segundo espera, ve lo declarado por el primero (un MSI
#              nuevo todavía sin apertura cuenta por su total) y se rechaza con FN001.
# Sin el candado compartido, entrarían los dos en cada escenario.
#
# No cabe en tests/NN_*.sql (cada archivo corre en UNA sesión con begin/rollback), por eso es un script aparte que `correr.sh` NO
# ejecuta. Prepara su propia base desechable, como `correr.sh` y `concurrencia_limite_tarjeta.sh`.
#
# Uso:   supabase/tests/concurrencia_msi_tarjeta.sh
# Variables: GRAVITY_PG_URL, PG_BIN (ver pg_local.sh). Sale con 0 si en cada escenario entró solo uno; 1 si no.
# Todo es inventado; la base se borra al terminar.
# =============================================================================
set -euo pipefail

DIR_PRUEBAS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DIR_SUPABASE="$(cd "$DIR_PRUEBAS/.." && pwd)"
# shellcheck source=supabase/tests/pg_local.sh
source "$DIR_PRUEBAS/pg_local.sh"

BD="gravity_concurrencia_msi_$$"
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
# Dos tarjetas (A y B, con límite de $10,000.00 y su deuda de clase tarjeta) y, por cada MSI de la prueba, su cuenta pasivo y su deuda.
pg_local_psql "$BD" -o /dev/null -c "
  do \$\$
  declare
    v_libro uuid := pruebas.libro_personal('ana@ejemplo.test');
    t int;
    m int;
  begin
    foreach t in array array[1, 2] loop
      insert into public.fin_cuentas (id, hogar_id, libro_id, nombre, tipo, limite_centavos)
      values (('f9a00000-0000-4000-8000-' || lpad(t::text, 12, '0'))::uuid, '$HOGAR', v_libro, 'Tarjeta de la prueba ' || t, 'tarjeta', 1000000);
      insert into public.fin_deudas (id, hogar_id, libro_id, nombre, tipo, clase, cuenta_pasivo_id, abono_centavos, frecuencia, tasa_anual_pb)
      values (('f9b00000-0000-4000-8000-' || lpad(t::text, 12, '0'))::uuid, '$HOGAR', v_libro, 'Deuda tarjeta ' || t, 'con_costo', 'tarjeta',
              ('f9a00000-0000-4000-8000-' || lpad(t::text, 12, '0'))::uuid, 1000, 'mensual', 4500);
    end loop;
    foreach m in array array[11, 12, 21] loop
      insert into public.fin_cuentas (id, hogar_id, libro_id, nombre, tipo)
      values (('f9a00000-0000-4000-8000-' || lpad(m::text, 12, '0'))::uuid, '$HOGAR', v_libro, 'MSI de la prueba ' || m, 'prestamo');
      insert into public.fin_deudas (id, hogar_id, libro_id, nombre, tipo, clase, cuenta_pasivo_id, abono_centavos, frecuencia, tasa_anual_pb)
      values (('f9c00000-0000-4000-8000-' || lpad(m::text, 12, '0'))::uuid, '$HOGAR', v_libro, 'MSI ' || m, 'msi', 'msi',
              ('f9a00000-0000-4000-8000-' || lpad(m::text, 12, '0'))::uuid, 50000, 'mensual', 0);
    end loop;
  end
  \$\$"

cat >"$TMP/msi.sql" <<'SQL'
-- :demora = segundos que la sesión retiene su transacción abierta antes de confirmar; :n = número del MSI; :tarjeta = número de la tarjeta
begin;
select pruebas.como('ana@ejemplo.test');
insert into public.fin_msi (id, hogar_id, libro_id, deuda_id, tarjeta_deuda_id, cuenta_pasivo_id, fecha_compra, monto_total_centavos,
                            mensualidades, activo, via, pagadas_al_crear)
values (('f9d00000-0000-4000-8000-' || lpad(:'n', 12, '0'))::uuid, 'b0000000-0000-4000-8000-000000000001',
        pruebas.libro_personal('ana@ejemplo.test'),
        ('f9c00000-0000-4000-8000-' || lpad(:'n', 12, '0'))::uuid,
        ('f9b00000-0000-4000-8000-' || lpad(:'tarjeta', 12, '0'))::uuid,
        ('f9a00000-0000-4000-8000-' || lpad(:'n', 12, '0'))::uuid, '2026-12-09', 600000, 12, true, 'manual', 0);
select pg_sleep(:demora);
commit;
SQL

cat >"$TMP/compra.sql" <<'SQL'
-- :demora = segundos que la sesión retiene su transacción abierta antes de confirmar; :tarjeta = número de la tarjeta
begin;
select pruebas.como('ana@ejemplo.test');
insert into public.fin_movimientos (hogar_id, tipo, fecha, registrado_en, cuenta_origen_id, cuenta_destino_id, monto_centavos)
values ('b0000000-0000-4000-8000-000000000001', 'gasto', '2026-12-09', '2026-12-09 12:00-06',
        ('f9a00000-0000-4000-8000-' || lpad(:'tarjeta', 12, '0'))::uuid, 'c2000000-0000-4000-8000-000000000001', 600000);
select pg_sleep(:demora);
commit;
SQL

correr() { # correr <archivo.sql> <demora> <salida> [n] [tarjeta]
  pg_local_psql "$BD" -o /dev/null -v VERBOSITY=verbose -v demora="$2" -v n="${4:-0}" -v tarjeta="${5:-1}" -f "$TMP/$1" >"$3" 2>&1 \
    && echo 0 >"$3.estado" || echo 1 >"$3.estado"
}

FALLOS=0

echo "Escenario A: dos MSI de \$6,000.00 a la vez con \$10,000.00 disponibles..."
INICIO=$(date +%s)
correr msi.sql 3 "$TMP/a1.txt" 11 1 &     # el primero entra y retiene su transacción 3 segundos
sleep 1
correr msi.sql 0 "$TMP/a2.txt" 12 1 &     # el segundo llega con el primero todavía abierto: debe esperar y verlo
wait
FIN=$(date +%s)
N_MSI="$(pg_local_psql "$BD" -At -c "select count(*) from public.fin_msi where tarjeta_deuda_id = 'f9b00000-0000-4000-8000-000000000001'")"
E1="$(cat "$TMP/a1.txt.estado")"; E2="$(cat "$TMP/a2.txt.estado")"
echo "  primero: estado $E1 · segundo: estado $E2 · MSI que entraron: $N_MSI · duración: $((FIN - INICIO)) s"
if [[ "$N_MSI" == "1" && "$E1" == "0" && "$E2" == "1" ]] && grep -q 'FN001' "$TMP/a2.txt" \
   && grep -q 'limite_tarjeta_excedido' "$TMP/a2.txt" && [[ $((FIN - INICIO)) -ge 3 ]]; then
  echo "  OK · entró solo un MSI y el otro (que esperó) se rechazó con FN001."
else
  echo "  FALLA · se esperaba un solo MSI aceptado, el otro rechazado con FN001 tras esperar."
  echo "--- primero"; cat "$TMP/a1.txt"; echo "--- segundo"; cat "$TMP/a2.txt"
  FALLOS=1
fi

echo "Escenario B: un MSI y una compra de \$6,000.00 a la vez con la otra tarjeta (\$10,000.00 disponibles)..."
INICIO=$(date +%s)
correr msi.sql 3 "$TMP/b1.txt" 21 2 &       # el MSI entra primero y retiene su transacción 3 segundos
sleep 1
correr compra.sql 0 "$TMP/b2.txt" 0 2 &     # la compra llega con el MSI todavía abierto: debe esperar y ver lo que declara
wait
FIN=$(date +%s)
N_MSI="$(pg_local_psql "$BD" -At -c "select count(*) from public.fin_msi where tarjeta_deuda_id = 'f9b00000-0000-4000-8000-000000000002'")"
N_COMPRAS="$(pg_local_psql "$BD" -At -c "select count(*) from public.fin_movimientos where cuenta_origen_id = 'f9a00000-0000-4000-8000-000000000002'")"
E1="$(cat "$TMP/b1.txt.estado")"; E2="$(cat "$TMP/b2.txt.estado")"
echo "  MSI: estado $E1 · compra: estado $E2 · MSI: $N_MSI · compras: $N_COMPRAS · duración: $((FIN - INICIO)) s"
if [[ "$N_MSI" == "1" && "$N_COMPRAS" == "0" && "$E1" == "0" && "$E2" == "1" ]] && grep -q 'FN001' "$TMP/b2.txt" \
   && grep -q 'limite_tarjeta_excedido' "$TMP/b2.txt" && [[ $((FIN - INICIO)) -ge 3 ]]; then
  echo "  OK · entró solo el MSI y la compra (que esperó) se rechazó con FN001."
else
  echo "  FALLA · se esperaba el MSI aceptado y la compra rechazada con FN001 tras esperar."
  echo "--- MSI"; cat "$TMP/b1.txt"; echo "--- compra"; cat "$TMP/b2.txt"
  FALLOS=1
fi

if [[ "$FALLOS" == "0" ]]; then
  echo "Resultado: TODO PASA · en los dos escenarios entró solo uno."
  exit 0
fi
echo "Resultado: FALLA"
exit 1
