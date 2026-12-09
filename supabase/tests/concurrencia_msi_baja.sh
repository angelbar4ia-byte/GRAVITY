#!/usr/bin/env bash
# =============================================================================
# GRAVITY · Prueba de CONCURRENCIA de «Dar de baja el MSI» (migración 20261167)
# =============================================================================
# Escenario A: dos dispositivos dan de baja el MISMO MSI a la vez (con ids de contraasiento distintos). Debe quedar UN solo contraasiento:
#              la segunda espera (candado por MSI), ve que ya está dado de baja y responde «ya estaba» sin error.
# Escenario B: un dispositivo registra el pago de una mensualidad a la cuenta del MSI y, a la vez, otro lo da de baja. La baja bloquea la
#              cuenta del MSI (FOR UPDATE choca con el FOR KEY SHARE de la llave foránea del pago): espera a que el pago termine, lo ve y
#              se RECHAZA (22023) sin anular nada. Sin ese candado, la baja pasaría y dejaría un pago vivo contra una apertura anulada.
#
# No cabe en tests/NN_*.sql (cada archivo corre en UNA sesión con begin/rollback), por eso es un script aparte que `correr.sh` NO ejecuta.
# Prepara su propia base desechable, como `correr.sh` y `concurrencia_msi_tarjeta.sh`.
#
# Uso:   supabase/tests/concurrencia_msi_baja.sh
# Variables: GRAVITY_PG_URL, PG_BIN (ver pg_local.sh). Sale con 0 si cada escenario dio lo esperado; 1 si no.
# Todo es inventado; la base se borra al terminar.
# =============================================================================
set -euo pipefail

DIR_PRUEBAS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DIR_SUPABASE="$(cd "$DIR_PRUEBAS/.." && pwd)"
# shellcheck source=supabase/tests/pg_local.sh
source "$DIR_PRUEBAS/pg_local.sh"

BD="gravity_concurrencia_baja_$$"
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
# Dos MSI (1 y 2) en el libro de Ana, cada uno con su cuenta pasivo, su deuda, su ficha (historia) y su apertura de $6,000.00.
pg_local_psql "$BD" -o /dev/null -c "
  do \$\$
  declare
    v_libro uuid := pruebas.libro_personal('ana@ejemplo.test');
    m int;
  begin
    foreach m in array array[1, 2] loop
      insert into public.fin_cuentas (id, hogar_id, libro_id, nombre, tipo)
      values (('f9e00000-0000-4000-8000-' || lpad(m::text, 12, '0'))::uuid, '$HOGAR', v_libro, 'MSI de la prueba ' || m, 'prestamo');
      insert into public.fin_deudas (id, hogar_id, libro_id, nombre, tipo, clase, cuenta_pasivo_id, abono_centavos, frecuencia, tasa_anual_pb)
      values (('f9f00000-0000-4000-8000-' || lpad(m::text, 12, '0'))::uuid, '$HOGAR', v_libro, 'MSI ' || m, 'msi', 'msi',
              ('f9e00000-0000-4000-8000-' || lpad(m::text, 12, '0'))::uuid, 50000, 'mensual', 0);
      insert into public.fin_msi (id, hogar_id, libro_id, deuda_id, cuenta_pasivo_id, fecha_compra, monto_total_centavos, mensualidades, activo, via)
      values (('f9d00000-0000-4000-8000-' || lpad(m::text, 12, '0'))::uuid, '$HOGAR', v_libro,
              ('f9f00000-0000-4000-8000-' || lpad(m::text, 12, '0'))::uuid,
              ('f9e00000-0000-4000-8000-' || lpad(m::text, 12, '0'))::uuid, '2026-11-10', 600000, 12, true, 'importacion');
      insert into public.fin_movimientos (id, hogar_id, tipo, fecha, registrado_en, cuenta_origen_id, cuenta_destino_id, monto_centavos,
                                          realizado_por, registrado_por)
      values (('f9c00000-0000-4000-8000-' || lpad(m::text, 12, '0'))::uuid, '$HOGAR', 'apertura', '2027-01-05', '2027-01-05 12:00-06',
              ('f9e00000-0000-4000-8000-' || lpad(m::text, 12, '0'))::uuid, pruebas.cuenta_sistema(v_libro, 'apertura'), 600000,
              pruebas.id_persona('ana@ejemplo.test'), pruebas.id_persona('ana@ejemplo.test'));
    end loop;
  end
  \$\$"
CUENTA_ACTIVA="$(pg_local_psql "$BD" -At -c "select c.id from public.fin_cuentas c where c.libro_id = pruebas.libro_personal('ana@ejemplo.test') and c.clase = 'activo' and c.estado = 'activa' order by c.id limit 1")"

cat >"$TMP/baja.sql" <<'SQL'
-- :demora = segundos que la sesión retiene su transacción abierta tras la baja; :m = número del MSI; :anul = id del contraasiento
begin;
select pruebas.como('ana@ejemplo.test');
select public.fin_msi_dar_de_baja(('f9d00000-0000-4000-8000-' || lpad(:'m', 12, '0'))::uuid, 'Registrado por error (ejemplo)', :'anul'::uuid) ->> 'ya_estaba' as ya_estaba;
select pg_sleep(:demora);
commit;
SQL

cat >"$TMP/pago.sql" <<'SQL'
-- :demora = segundos que la sesión retiene su transacción abierta tras el pago; :m = número del MSI; :origen = cuenta activa de Ana
begin;
select pruebas.como('ana@ejemplo.test');
insert into public.fin_movimientos (hogar_id, tipo, fecha, registrado_en, cuenta_origen_id, cuenta_destino_id, monto_centavos)
values ('b0000000-0000-4000-8000-000000000001', 'pago_deuda', '2027-01-06', '2027-01-06 12:00-06', :'origen'::uuid,
        ('f9e00000-0000-4000-8000-' || lpad(:'m', 12, '0'))::uuid, 50000);
select pg_sleep(:demora);
commit;
SQL

correr() { # correr <archivo.sql> <demora> <salida> <m> [anul|origen]
  local extra=()
  case "$1" in
    baja.sql) extra=(-v "anul=${5:-}") ;;
    pago.sql) extra=(-v "origen=${5:-}") ;;
  esac
  pg_local_psql "$BD" -At -v ON_ERROR_STOP=1 -v VERBOSITY=verbose -v demora="$2" -v m="$4" "${extra[@]}" -f "$TMP/$1" >"$3" 2>&1 \
    && echo 0 >"$3.estado" || echo 1 >"$3.estado"
}

FALLOS=0

echo "Escenario A: dos bajas del mismo MSI a la vez..."
INICIO=$(date +%s)
correr baja.sql 3 "$TMP/a1.txt" 1 'f9a10000-0000-4000-8000-0000000000a1' &    # la primera da de baja y retiene su transacción 3 segundos
sleep 1
correr baja.sql 0 "$TMP/a2.txt" 1 'f9a10000-0000-4000-8000-0000000000a2' &    # la segunda llega con la primera abierta: espera y ve que ya está
wait
FIN=$(date +%s)
N_ANUL="$(pg_local_psql "$BD" -At -c "select count(*) from public.fin_movimientos where tipo = 'anulacion' and anula_a = 'f9c00000-0000-4000-8000-000000000001'")"
E1="$(cat "$TMP/a1.txt.estado")"; E2="$(cat "$TMP/a2.txt.estado")"
echo "  primera: estado $E1 · segunda: estado $E2 · contraasientos: $N_ANUL · duración: $((FIN - INICIO)) s"
if [[ "$N_ANUL" == "1" && "$E1" == "0" && "$E2" == "0" ]] && grep -qx 'false' "$TMP/a1.txt" && grep -qx 'true' "$TMP/a2.txt" && [[ $((FIN - INICIO)) -ge 3 ]]; then
  echo "  OK · quedó UN contraasiento; la segunda esperó y respondió «ya estaba»."
else
  echo "  FALLA · se esperaba un solo contraasiento, la primera con ya_estaba = false y la segunda (que esperó) con true."
  echo "--- primera"; cat "$TMP/a1.txt"; echo "--- segunda"; cat "$TMP/a2.txt"
  FALLOS=1
fi

echo "Escenario B: un pago a la cuenta del MSI y su baja a la vez..."
INICIO=$(date +%s)
correr pago.sql 3 "$TMP/b1.txt" 2 "$CUENTA_ACTIVA" &                          # el pago entra primero y retiene su transacción 3 segundos
sleep 1
correr baja.sql 0 "$TMP/b2.txt" 2 'f9a10000-0000-4000-8000-0000000000b2' &    # la baja llega con el pago abierto: debe esperar, verlo y rechazarse
wait
FIN=$(date +%s)
N_ANUL="$(pg_local_psql "$BD" -At -c "select count(*) from public.fin_movimientos where tipo = 'anulacion' and anula_a = 'f9c00000-0000-4000-8000-000000000002'")"
N_PAGOS="$(pg_local_psql "$BD" -At -c "select count(*) from public.fin_movimientos where tipo = 'pago_deuda' and cuenta_destino_id = 'f9e00000-0000-4000-8000-000000000002'")"
ACTIVO="$(pg_local_psql "$BD" -At -c "select activo from public.fin_msi where id = 'f9d00000-0000-4000-8000-000000000002'")"
E1="$(cat "$TMP/b1.txt.estado")"; E2="$(cat "$TMP/b2.txt.estado")"
echo "  pago: estado $E1 · baja: estado $E2 · pagos: $N_PAGOS · contraasientos: $N_ANUL · MSI activo: $ACTIVO · duración: $((FIN - INICIO)) s"
if [[ "$N_PAGOS" == "1" && "$N_ANUL" == "0" && "$ACTIVO" == "t" && "$E1" == "0" && "$E2" == "1" ]] && grep -q '22023' "$TMP/b2.txt" \
   && [[ $((FIN - INICIO)) -ge 3 ]]; then
  echo "  OK · la baja esperó al pago, lo vio y se rechazó (22023): no quedó un pago vivo contra una apertura anulada."
else
  echo "  FALLA · se esperaba el pago aceptado, la baja rechazada con 22023 tras esperar y el MSI activo."
  echo "--- pago"; cat "$TMP/b1.txt"; echo "--- baja"; cat "$TMP/b2.txt"
  FALLOS=1
fi

if [[ "$FALLOS" == "0" ]]; then
  echo "Resultado: TODO PASA · una sola baja por MSI y ningún pago vivo con la apertura anulada."
  exit 0
fi
echo "Resultado: FALLA"
exit 1
