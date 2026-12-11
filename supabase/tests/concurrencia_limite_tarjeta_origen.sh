#!/usr/bin/env bash
# =============================================================================
# GRAVITY · Prueba de CONCURRENCIA del límite de tarjeta para retiros y transferencias (migración 20261177)
# =============================================================================
# Dos dispositivos sacan a la vez dinero de la MISMA tarjeta, cada uno por $6,000.00, y la tarjeta tiene $10,000.00 disponibles. Solo
# una salida debe entrar: la otra espera (pg_advisory_xact_lock por tarjeta, el mismo candado de los gastos) a que la primera termine, la
# ve y se rechaza con FN001. Se prueban dos parejas:
#   1. una transferencia (retiro) contra un gasto;
#   2. dos transferencias.
#
# Hoy `fin_a_validar` exige activo -> activo en una transferencia, así que un retiro desde una tarjeta ya se rechaza antes con 22023.
# Para ejercitar el disparador del límite (la segunda capa) este script apaga `fin_a_validar` EN SU BASE DESECHABLE y escribe como
# postgres con los libros puestos a mano. No cabe en tests/NN_*.sql (cada archivo corre en UNA sesión con begin/rollback), por eso es
# un script aparte que `correr.sh` NO ejecuta.
#
# Uso:   supabase/tests/concurrencia_limite_tarjeta_origen.sh
# Variables: GRAVITY_PG_URL, PG_BIN (ver pg_local.sh). Sale con 0 si en cada pareja entró una sola salida; 1 si no.
# Todo es inventado; la base se borra al terminar.
# =============================================================================
set -euo pipefail

DIR_PRUEBAS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DIR_SUPABASE="$(cd "$DIR_PRUEBAS/.." && pwd)"
# shellcheck source=supabase/tests/pg_local.sh
source "$DIR_PRUEBAS/pg_local.sh"

BD="gravity_concurrencia_origen_$$"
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
EFECTIVO='f9b00000-0000-4000-8000-0000000000e1'
T1='f9b00000-0000-4000-8000-000000000001'
T2='f9b00000-0000-4000-8000-000000000002'
pg_local_psql "$BD" -o /dev/null -c "
  alter table public.fin_movimientos disable trigger fin_a_validar;
  insert into public.fin_cuentas (id, hogar_id, libro_id, nombre, tipo) values
    ('$EFECTIVO', '$HOGAR', pruebas.libro_personal('ana@ejemplo.test'), 'Efectivo de la prueba de concurrencia', 'efectivo');
  insert into public.fin_cuentas (id, hogar_id, libro_id, nombre, tipo, limite_centavos) values
    ('$T1', '$HOGAR', pruebas.libro_personal('ana@ejemplo.test'), 'Tarjeta 1 de la prueba de concurrencia', 'tarjeta', 1000000),
    ('$T2', '$HOGAR', pruebas.libro_personal('ana@ejemplo.test'), 'Tarjeta 2 de la prueba de concurrencia', 'tarjeta', 1000000)"

# :tipo y :destino cambian por sesión; :demora = segundos que retiene su transacción abierta antes de confirmar.
cat >"$TMP/sesion.sql" <<'SQL'
begin;
insert into public.fin_movimientos (hogar_id, tipo, fecha, registrado_en, cuenta_origen_id, cuenta_destino_id, libro_origen_id,
                                    libro_destino_id, monto_centavos, realizado_por, registrado_por)
select 'b0000000-0000-4000-8000-000000000001', :'tipo', '2026-12-09', '2026-12-09 12:00-06', :'tarjeta', :'destino', o.libro_id, d.libro_id, 600000,
       pruebas.id_persona('ana@ejemplo.test'), pruebas.id_persona('ana@ejemplo.test')
  from public.fin_cuentas o, public.fin_cuentas d where o.id = :'tarjeta' and d.id = :'destino';
select pg_sleep(:demora);
commit;
SQL

correr() { # correr <demora> <salida> <tarjeta> <tipo> <destino>
  pg_local_psql "$BD" -o /dev/null -v VERBOSITY=verbose -v demora="$1" -v tarjeta="$3" -v tipo="$4" -v destino="$5" -f "$TMP/sesion.sql" >"$2" 2>&1 \
    && echo 0 >"$2.estado" || echo 1 >"$2.estado"
}

fallo=0
pareja() { # pareja <nombre> <tarjeta> <tipo de A> <destino de A> <tipo de B> <destino de B>
  local nombre="$1" tarjeta="$2"
  rm -f "$TMP"/a.txt* "$TMP"/b.txt*
  echo "$nombre: dos salidas de \$6,000.00 a la vez con \$10,000.00 disponibles..."
  local inicio fin
  inicio=$(date +%s)
  correr 3 "$TMP/a.txt" "$tarjeta" "$3" "$4" &     # A entra primero y retiene su transacción 3 segundos
  sleep 1
  correr 0 "$TMP/b.txt" "$tarjeta" "$5" "$6" &     # B llega con A todavía abierta: debe esperar a A y ver su salida
  wait
  fin=$(date +%s)
  local n total est_a est_b
  n="$(pg_local_psql "$BD" -At -c "select count(*) from public.fin_movimientos where cuenta_origen_id = '$tarjeta'")"
  total="$(pg_local_psql "$BD" -At -c "select coalesce(sum(monto_centavos), 0) from public.fin_movimientos where cuenta_origen_id = '$tarjeta'")"
  est_a="$(cat "$TMP/a.txt.estado")"; est_b="$(cat "$TMP/b.txt.estado")"
  echo "  A: estado $est_a · B: estado $est_b · salidas que entraron: $n · suma: $total centavos · duración: $((fin - inicio)) s"
  if [[ "$n" == "1" && "$total" == "600000" && "$est_a" == "0" && "$est_b" == "1" ]] \
     && grep -q 'FN001' "$TMP/b.txt" && grep -q 'limite_tarjeta_excedido' "$TMP/b.txt" && [[ $((fin - inicio)) -ge 3 ]]; then
    echo "  OK · entró solo una y la otra (que esperó) se rechazó con FN001."
  else
    echo "  FALLA · se esperaba una sola salida aceptada (A), B rechazada con FN001 y B esperando a A."
    echo "  --- A"; cat "$TMP/a.txt"; echo "  --- B"; cat "$TMP/b.txt"
    fallo=1
  fi
}

# 1. Un retiro (A) contra un gasto (B).     2. Dos retiros.
pareja "Retiro contra gasto" "$T1" transferencia "$EFECTIVO" gasto 'c2000000-0000-4000-8000-000000000001'
pareja "Retiro contra retiro" "$T2" transferencia "$EFECTIVO" transferencia "$EFECTIVO"

if [[ "$fallo" == "0" ]]; then
  echo "Resultado: TODO PASA · en cada pareja entró una sola salida de la tarjeta."
  exit 0
fi
echo "Resultado: FALLA"
exit 1
