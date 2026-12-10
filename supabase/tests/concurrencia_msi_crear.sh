#!/usr/bin/env bash
# =============================================================================
# GRAVITY · Prueba de CONCURRENCIA de fin_msi_crear (migración 20261171): sin cuenta ni deuda huérfanas
# =============================================================================
# El problema que cierra la función: antes la app creaba la cuenta pasivo y la deuda y DESPUÉS la ficha del MSI; si entre un paso y
# otro otro equipo consumía el límite de la tarjeta, la ficha saltaba con FN001 y la cuenta y la deuda quedaban huérfanas.
#
# Escenario A: dos dispositivos crean a la vez, con fin_msi_crear, un MSI de $6,000.00 con la misma tarjeta ($10,000.00 disponibles).
#              Entra uno solo, completo (cuenta, deuda, ficha y apertura). El otro espera, se rechaza con FN001 y NO deja nada.
# Escenario B: otro equipo registra una compra de $6,000.00 con la tarjeta (tarjeta nueva) y, mientras esa transacción sigue abierta,
#              llega la creación de un MSI de $6,000.00: espera, ve la compra y se rechaza con FN001 SIN dejar cuenta ni deuda
#              (el flujo viejo las habría dejado creadas).
# Escenario C: la cola reenvía el MISMO MSI (mismos ids) desde dos sesiones a la vez: no se duplica nada y las dos terminan bien
#              (la que llega segunda recibe ya_estaba = true).
#
# No cabe en tests/NN_*.sql (cada archivo corre en UNA sesión con begin/rollback), por eso es un script aparte que `correr.sh` NO
# ejecuta. Prepara su propia base desechable, como `concurrencia_msi_tarjeta.sh`.
#
# Uso:   supabase/tests/concurrencia_msi_crear.sh
# Variables: GRAVITY_PG_URL, PG_BIN (ver pg_local.sh). Sale con 0 si todo se cumple; 1 si no.
# Todo es inventado; la base se borra al terminar.
# =============================================================================
set -euo pipefail

DIR_PRUEBAS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DIR_SUPABASE="$(cd "$DIR_PRUEBAS/.." && pwd)"
# shellcheck source=supabase/tests/pg_local.sh
source "$DIR_PRUEBAS/pg_local.sh"

BD="gravity_concurrencia_msi_crear_$$"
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
LIBRO="$(pg_local_psql "$BD" -At -c "select pruebas.libro_personal('ana@ejemplo.test')")"
APERT="$(pg_local_psql "$BD" -At -c "select pruebas.cuenta_sistema(pruebas.libro_personal('ana@ejemplo.test'), 'apertura')")"
# Tres tarjetas (A, B y C, con límite de $10,000.00 y su deuda de clase tarjeta). Ids: cuenta faa0…t, deuda fab0…t.
pg_local_psql "$BD" -o /dev/null -c "
  do \$\$
  declare t int;
  begin
    foreach t in array array[1, 2, 3] loop
      insert into public.fin_cuentas (id, hogar_id, libro_id, nombre, tipo, limite_centavos)
      values (('faa00000-0000-4000-8000-' || lpad(t::text, 12, '0'))::uuid, '$HOGAR', '$LIBRO', 'Tarjeta de la prueba ' || t, 'tarjeta', 1000000);
      insert into public.fin_deudas (id, hogar_id, libro_id, nombre, tipo, clase, cuenta_pasivo_id, abono_centavos, frecuencia, tasa_anual_pb)
      values (('fab00000-0000-4000-8000-' || lpad(t::text, 12, '0'))::uuid, '$HOGAR', '$LIBRO', 'Deuda tarjeta ' || t, 'con_costo', 'tarjeta',
              ('faa00000-0000-4000-8000-' || lpad(t::text, 12, '0'))::uuid, 1000, 'mensual', 4500);
    end loop;
  end
  \$\$"

# Crea el MSI :n con la tarjeta :tarjeta con fin_msi_crear (como Ana) y retiene la transacción :demora segundos antes de confirmar.
cat >"$TMP/crear.sql" <<'SQL'
begin;
select pruebas.como('ana@ejemplo.test');
select public.fin_msi_crear(
  jsonb_build_object('id', ('fac00000-0000-4000-8000-' || lpad(:'n', 12, '0'))::uuid, 'hogar_id', :'hogar'::uuid, 'libro_id', :'libro'::uuid,
                     'nombre', 'MSI de la prueba ' || :'n', 'tipo', 'prestamo'),
  jsonb_build_object('id', ('fad00000-0000-4000-8000-' || lpad(:'n', 12, '0'))::uuid, 'hogar_id', :'hogar'::uuid, 'libro_id', :'libro'::uuid,
                     'nombre', 'MSI ' || :'n', 'tipo', 'msi', 'clase', 'msi',
                     'cuenta_pasivo_id', ('fac00000-0000-4000-8000-' || lpad(:'n', 12, '0'))::uuid,
                     'abono_centavos', 50000, 'frecuencia', 'mensual', 'tasa_anual_pb', 0, 'monto_original_centavos', 600000),
  jsonb_build_object('id', ('fae00000-0000-4000-8000-' || lpad(:'n', 12, '0'))::uuid, 'hogar_id', :'hogar'::uuid, 'libro_id', :'libro'::uuid,
                     'deuda_id', ('fad00000-0000-4000-8000-' || lpad(:'n', 12, '0'))::uuid,
                     'cuenta_pasivo_id', ('fac00000-0000-4000-8000-' || lpad(:'n', 12, '0'))::uuid,
                     'tarjeta_deuda_id', ('fab00000-0000-4000-8000-' || lpad(:'tarjeta', 12, '0'))::uuid,
                     'comercio', 'Tienda de la prueba', 'fecha_compra', '2026-12-09', 'monto_total_centavos', 600000, 'mensualidades', 12,
                     'activo', true, 'via', 'manual', 'pagadas_al_crear', 0),
  jsonb_build_object('id', ('faf00000-0000-4000-8000-' || lpad(:'n', 12, '0'))::uuid, 'hogar_id', :'hogar'::uuid, 'tipo', 'apertura',
                     'fecha', '2026-12-09', 'registrado_en', '2026-12-09T12:00:00-06:00',
                     'cuenta_origen_id', ('fac00000-0000-4000-8000-' || lpad(:'n', 12, '0'))::uuid, 'cuenta_destino_id', :'apert'::uuid,
                     'monto_centavos', 600000, 'realizado_por', public.persona_actual(), 'registrado_por', public.persona_actual(),
                     'via', 'manual', 'estado_inicial', 'confirmado'));
select pg_sleep(:demora);
commit;
SQL

# Una compra de $6,000.00 con la tarjeta :tarjeta, que retiene la transacción :demora segundos antes de confirmar.
cat >"$TMP/compra.sql" <<'SQL'
begin;
select pruebas.como('ana@ejemplo.test');
insert into public.fin_movimientos (hogar_id, tipo, fecha, registrado_en, cuenta_origen_id, cuenta_destino_id, monto_centavos)
values (:'hogar'::uuid, 'gasto', '2026-12-09', '2026-12-09 12:00-06',
        ('faa00000-0000-4000-8000-' || lpad(:'tarjeta', 12, '0'))::uuid, 'c2000000-0000-4000-8000-000000000001', 600000);
select pg_sleep(:demora);
commit;
SQL

correr() { # correr <archivo.sql> <demora> <salida> [n] [tarjeta]
  pg_local_psql "$BD" -o /dev/null -v VERBOSITY=verbose -v demora="$2" -v n="${4:-0}" -v tarjeta="${5:-1}" \
    -v hogar="$HOGAR" -v libro="$LIBRO" -v apert="$APERT" -f "$TMP/$1" >"$3" 2>&1 \
    && echo 0 >"$3.estado" || echo 1 >"$3.estado"
}
piezas() { # piezas <n>: «cuentas deudas fichas aperturas» del MSI n
  pg_local_psql "$BD" -At -c "select (select count(*) from public.fin_cuentas where id = ('fac00000-0000-4000-8000-' || lpad('$1', 12, '0'))::uuid)
    || ' ' || (select count(*) from public.fin_deudas where id = ('fad00000-0000-4000-8000-' || lpad('$1', 12, '0'))::uuid)
    || ' ' || (select count(*) from public.fin_msi where id = ('fae00000-0000-4000-8000-' || lpad('$1', 12, '0'))::uuid)
    || ' ' || (select count(*) from public.fin_movimientos where id = ('faf00000-0000-4000-8000-' || lpad('$1', 12, '0'))::uuid)"
}

FALLOS=0

echo "Escenario A: dos fin_msi_crear de \$6,000.00 a la vez con \$10,000.00 disponibles..."
INICIO=$(date +%s)
correr crear.sql 3 "$TMP/a1.txt" 11 1 &     # el primero entra y retiene su transacción 3 segundos
sleep 1
correr crear.sql 0 "$TMP/a2.txt" 12 1 &     # el segundo llega con el primero abierto: ya creó su cuenta y su deuda y espera en la ficha
wait
FIN=$(date +%s)
P1="$(piezas 11)"; P2="$(piezas 12)"
E1="$(cat "$TMP/a1.txt.estado")"; E2="$(cat "$TMP/a2.txt.estado")"
echo "  primero: estado $E1, piezas [$P1] · segundo: estado $E2, piezas [$P2] · duración: $((FIN - INICIO)) s"
if [[ "$E1" == "0" && "$E2" == "1" && "$P1" == "1 1 1 1" && "$P2" == "0 0 0 0" ]] && grep -q 'FN001' "$TMP/a2.txt" \
   && grep -q 'limite_tarjeta_excedido' "$TMP/a2.txt" && [[ $((FIN - INICIO)) -ge 3 ]]; then
  echo "  OK · entró uno solo, completo; el otro (que esperó) se rechazó con FN001 sin dejar cuenta, deuda, ficha ni apertura."
else
  echo "  FALLA · se esperaba un MSI completo, el otro rechazado con FN001 tras esperar y SIN restos."
  echo "--- primero"; cat "$TMP/a1.txt"; echo "--- segundo"; cat "$TMP/a2.txt"
  FALLOS=1
fi

echo "Escenario B: una compra de \$6,000.00 retiene la tarjeta y llega fin_msi_crear de \$6,000.00..."
INICIO=$(date +%s)
correr compra.sql 3 "$TMP/b1.txt" 0 2 &     # la compra entra primero y retiene su transacción 3 segundos
sleep 1
correr crear.sql 0 "$TMP/b2.txt" 21 2 &     # el MSI llega con la compra abierta: debe esperar, ver la compra y rechazarse sin restos
wait
FIN=$(date +%s)
P="$(piezas 21)"
N_COMPRAS="$(pg_local_psql "$BD" -At -c "select count(*) from public.fin_movimientos where cuenta_origen_id = 'faa00000-0000-4000-8000-000000000002'")"
E1="$(cat "$TMP/b1.txt.estado")"; E2="$(cat "$TMP/b2.txt.estado")"
echo "  compra: estado $E1, compras: $N_COMPRAS · MSI: estado $E2, piezas [$P] · duración: $((FIN - INICIO)) s"
if [[ "$E1" == "0" && "$E2" == "1" && "$N_COMPRAS" == "1" && "$P" == "0 0 0 0" ]] && grep -q 'FN001' "$TMP/b2.txt" \
   && grep -q 'limite_tarjeta_excedido' "$TMP/b2.txt" && [[ $((FIN - INICIO)) -ge 3 ]]; then
  echo "  OK · la compra entró y el MSI (que esperó) se rechazó con FN001 sin dejar cuenta ni deuda huérfanas."
else
  echo "  FALLA · se esperaba la compra aceptada y el MSI rechazado con FN001 SIN restos."
  echo "--- compra"; cat "$TMP/b1.txt"; echo "--- MSI"; cat "$TMP/b2.txt"
  FALLOS=1
fi

echo "Escenario C: el mismo MSI (mismos ids) enviado a la vez desde dos sesiones..."
correr crear.sql 3 "$TMP/c1.txt" 31 3 &
sleep 1
correr crear.sql 0 "$TMP/c2.txt" 31 3 &
wait
P="$(piezas 31)"
E1="$(cat "$TMP/c1.txt.estado")"; E2="$(cat "$TMP/c2.txt.estado")"
echo "  primera: estado $E1 · segunda: estado $E2 · piezas [$P]"
if [[ "$E1" == "0" && "$E2" == "0" && "$P" == "1 1 1 1" ]]; then
  echo "  OK · una sola cuenta, deuda, ficha y apertura; las dos llamadas terminaron bien."
else
  echo "  FALLA · se esperaba una sola copia de cada pieza y las dos llamadas sin error."
  echo "--- primera"; cat "$TMP/c1.txt"; echo "--- segunda"; cat "$TMP/c2.txt"
  FALLOS=1
fi

if [[ "$FALLOS" == "0" ]]; then
  echo "Resultado: TODO PASA · FN001 deshace todo (sin huérfanos) y el reenvío no duplica."
  exit 0
fi
echo "Resultado: FALLA"
exit 1
