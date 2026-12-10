#!/usr/bin/env bash
# =============================================================================
# GRAVITY · Prueba de CONCURRENCIA de ali_registrar_lote_simple (migración 20261172): sin gasto huérfano
# =============================================================================
# El problema que cierra la función: antes la app registraba el gasto de la compra en Finanzas y DESPUÉS ligaba el lote por separado; si
# entre un paso y otro otro equipo cambiaba un precio, el vínculo se rechazaba y quedaba un gasto sin ligar.
#
# Escenario A: dos cierres a la vez sobre los MISMOS productos, con movimientos distintos. Gana uno solo: el otro espera, ve los productos
#              ya ligados y se rechaza con AL004. Queda UN gasto y los productos ligados a él; el perdedor no deja gasto.
# Escenario B: la cola reenvía el MISMO cierre (mismo id de movimiento) desde dos sesiones a la vez: no se duplica nada y las dos terminan
#              bien (la segunda recibe ya_estaba = true).
# Escenario C: mientras llega el cierre (con el total que la persona confirmó), otro equipo regresa un producto, le cambia el precio y lo
#              vuelve a marcar, y su transacción sigue abierta: el cierre espera, ve el precio nuevo y se rechaza con AL001 SIN dejar gasto
#              (el flujo viejo lo habría dejado sin ligar). Después, con el total nuevo y el MISMO id, el cierre entra.
# Escenario D: otra compra con la tarjeta de la casa ocupa el límite y, con su transacción abierta, llega el cierre de un lote con esa
#              tarjeta: espera, ve la compra y se rechaza con FN001 SIN dejar gasto ni vínculo.
#
# No cabe en tests/NN_*.sql (cada archivo corre en UNA sesión con begin/rollback), por eso es un script aparte que `correr.sh` NO ejecuta.
# Prepara su propia base desechable, como `concurrencia_msi_crear.sh`.
#
# Uso:   supabase/tests/concurrencia_registrar_lote.sh
# Variables: GRAVITY_PG_URL, PG_BIN (ver pg_local.sh). Sale con 0 si todo se cumple; 1 si no.
# Todo es inventado; la base se borra al terminar.
# =============================================================================
set -euo pipefail

DIR_PRUEBAS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DIR_SUPABASE="$(cd "$DIR_PRUEBAS/.." && pwd)"
# shellcheck source=supabase/tests/pg_local.sh
source "$DIR_PRUEBAS/pg_local.sh"

BD="gravity_concurrencia_registrar_lote_$$"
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
CAJA='c5000000-0000-4000-8000-000000000002'          # caja chica de la casa (efectivo)
TARJETA='a9200000-0000-4000-8000-000000000001'       # tarjeta de la casa, límite $100.00
GASTO='c2000000-0000-4000-8000-000000000001'         # cuenta de gasto de Alimentación del seed
mov() { printf 'a9100000-0000-4000-8000-%012d' "$1"; }
item() { printf 'a9000000-0000-4000-8000-%012d' "$1"; }

# Libro de la casa elegido, la tarjeta de la casa con límite y los productos (comprados): 1 y 2 (A: $50.00), 3 (B: $15.00),
# 4 y 5 (C: $10.00 + $5.00), 6 (D: $60.00 con tarjeta). Los pone la dueña con las funciones de siempre.
pg_local_psql "$BD" -o /dev/null -c "
  insert into public.ali_ajustes (hogar_id, libro_casa_id) values ('$HOGAR', 'f1000000-0000-4000-8000-000000000001');
  insert into public.fin_cuentas (id, hogar_id, libro_id, nombre, tipo, limite_centavos)
  values ('$TARJETA', '$HOGAR', 'f1000000-0000-4000-8000-000000000001', 'Tarjeta de la casa (prueba)', 'tarjeta', 1000000);"
pg_local_psql "$BD" -o /dev/null -c "
  begin;
  select pruebas.como('ana@ejemplo.test');
  select public.ali_agregar_item_simple('$HOGAR', ('a9000000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid, 'Producto ' || n, 1000, p)
    from (values (1, 3000), (2, 2000), (3, 1500), (4, 1000), (5, 500), (6, 600000)) as t(n, p);
  select public.ali_marcar_item_simple(('a9000000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid) from generate_series(1, 6) n;
  commit;"

# Cierra el lote (ids separados por comas) con el movimiento y la cuenta dados, como Ana, y retiene la transacción :demora segundos.
cat >"$TMP/cierre.sql" <<'SQL'
begin;
select pruebas.como('ana@ejemplo.test');
select 'resultado: ' || (public.ali_registrar_lote_simple(:'hogar'::uuid, :'mov'::uuid, :'cuenta'::uuid, string_to_array(:'ids', ',')::uuid[], null, null,
                                                           nullif(:'esperado', '')::bigint))::text;
select pg_sleep(:demora);
commit;
SQL

# Otro equipo (Alex) regresa el producto :ids, le pone el precio :precio y lo vuelve a marcar; retiene su transacción :demora segundos.
cat >"$TMP/cambio.sql" <<'SQL'
begin;
select pruebas.como('alex@ejemplo.test');
select public.ali_regresar_item_simple(:'ids'::uuid);
select public.ali_editar_item_simple(:'ids'::uuid, null, null, :precio::bigint);
select public.ali_marcar_item_simple(:'ids'::uuid);
select pg_sleep(:demora);
commit;
SQL

# Una compra directa de $600.00 con la tarjeta de la casa (la que ocupa el límite), que retiene su transacción :demora segundos.
cat >"$TMP/compra.sql" <<'SQL'
begin;
select pruebas.como('ana@ejemplo.test');
insert into public.fin_movimientos (hogar_id, tipo, fecha, registrado_en, cuenta_origen_id, cuenta_destino_id, monto_centavos)
values (:'hogar'::uuid, 'gasto', '2026-12-09', '2026-12-09 12:00-06', :'cuenta'::uuid, :'gasto'::uuid, 600000);
select pg_sleep(:demora);
commit;
SQL

correr() { # correr <archivo.sql> <demora> <salida> [mov] [cuenta] [ids] [esperado] [precio]
  pg_local_psql "$BD" -At -v VERBOSITY=verbose -v demora="$2" -v hogar="$HOGAR" -v gasto="$GASTO" \
    -v mov="${4:-$(mov 0)}" -v cuenta="${5:-$CAJA}" -v ids="${6:-$(item 1)}" -v esperado="${7:-}" -v precio="${8:-0}" \
    -f "$TMP/$1" >"$3" 2>&1 \
    && echo 0 >"$3.estado" || echo 1 >"$3.estado"
}
sql() { pg_local_psql "$BD" -At -c "$1"; }
gastos_de() { sql "select count(*) from public.fin_movimientos where id = '$1'"; }       # 0 o 1
ligados_a() { sql "select count(*) from public.ali_lista_simple where movimiento_id = '$1'"; }

FALLOS=0
fallo() { echo "  FALLA · $1"; shift; for f in "$@"; do echo "--- $f"; cat "$f"; done; FALLOS=1; }

echo "Escenario A: dos cierres a la vez sobre los mismos productos (\$50.00), con movimientos distintos..."
INICIO=$(date +%s)
correr cierre.sql 3 "$TMP/a1.txt" "$(mov 1)" "$CAJA" "$(item 1),$(item 2)" 5000 &     # el primero entra y retiene su transacción 3 segundos
sleep 1
correr cierre.sql 0 "$TMP/a2.txt" "$(mov 2)" "$CAJA" "$(item 1),$(item 2)" 5000 &     # el segundo llega con el primero abierto: inserta su gasto y espera en el vínculo
wait
FIN=$(date +%s)
E1="$(cat "$TMP/a1.txt.estado")"; E2="$(cat "$TMP/a2.txt.estado")"
G1="$(gastos_de "$(mov 1)")"; G2="$(gastos_de "$(mov 2)")"; L1="$(ligados_a "$(mov 1)")"; L2="$(ligados_a "$(mov 2)")"
echo "  primero: estado $E1, gasto $G1, ligados $L1 · segundo: estado $E2, gasto $G2, ligados $L2 · duración: $((FIN - INICIO)) s"
if [[ "$E1" == "0" && "$E2" == "1" && "$G1" == "1" && "$G2" == "0" && "$L1" == "2" && "$L2" == "0" ]] \
   && grep -q 'AL004' "$TMP/a2.txt" && grep -q 'lote_ya_ligado' "$TMP/a2.txt" && [[ $((FIN - INICIO)) -ge 3 ]]; then
  echo "  OK · ganó uno solo (un gasto, dos productos ligados); el otro, que esperó, se rechazó con AL004 sin dejar gasto."
else
  fallo "se esperaba un gasto con sus dos productos y el otro cierre rechazado con AL004 tras esperar, SIN gasto huérfano." "$TMP/a1.txt" "$TMP/a2.txt"
fi

echo "Escenario B: el mismo cierre (mismo id de movimiento) enviado a la vez desde dos sesiones..."
correr cierre.sql 3 "$TMP/b1.txt" "$(mov 3)" "$CAJA" "$(item 3)" 1500 &
sleep 1
correr cierre.sql 0 "$TMP/b2.txt" "$(mov 3)" "$CAJA" "$(item 3)" 1500 &
wait
E1="$(cat "$TMP/b1.txt.estado")"; E2="$(cat "$TMP/b2.txt.estado")"
G="$(gastos_de "$(mov 3)")"; L="$(ligados_a "$(mov 3)")"
echo "  primera: estado $E1 · segunda: estado $E2 · gastos con ese id: $G · ligados: $L"
if [[ "$E1" == "0" && "$E2" == "0" && "$G" == "1" && "$L" == "1" ]] && grep -q '"ya_estaba": false' "$TMP/b1.txt" && grep -q '"ya_estaba": true' "$TMP/b2.txt"; then
  echo "  OK · un solo gasto y un solo vínculo; las dos llamadas terminaron bien (la segunda con ya_estaba = true)."
else
  fallo "se esperaba un solo gasto, un solo vínculo y las dos llamadas sin error (ya_estaba false y true)." "$TMP/b1.txt" "$TMP/b2.txt"
fi

echo "Escenario C: otro equipo cambia un precio mientras llega el cierre que la persona confirmó en \$15.00..."
INICIO=$(date +%s)
correr cambio.sql 3 "$TMP/c1.txt" "$(mov 0)" "$CAJA" "$(item 4)" "" 1200 &                 # regresa el 4, lo cambia a $12.00, lo marca y retiene su transacción
sleep 1
correr cierre.sql 0 "$TMP/c2.txt" "$(mov 4)" "$CAJA" "$(item 4),$(item 5)" 1500 &          # el cierre ve $10.00 + $5.00 = $15.00 y espera el candado del producto 4
wait
FIN=$(date +%s)
E1="$(cat "$TMP/c1.txt.estado")"; E2="$(cat "$TMP/c2.txt.estado")"
G="$(gastos_de "$(mov 4)")"; L="$(ligados_a "$(mov 4)")"
echo "  cambio de precio: estado $E1 · cierre: estado $E2, gasto $G, ligados $L · duración: $((FIN - INICIO)) s"
if [[ "$E1" == "0" && "$E2" == "1" && "$G" == "0" && "$L" == "0" ]] && grep -q 'AL001' "$TMP/c2.txt" && grep -q 'lote_monto_cambio' "$TMP/c2.txt" \
   && [[ $((FIN - INICIO)) -ge 3 ]]; then
  echo "  OK · el cierre (que esperó) se rechazó con AL001 y NO dejó gasto sin ligar."
else
  fallo "se esperaba el cambio de precio aceptado y el cierre rechazado con AL001 SIN gasto huérfano." "$TMP/c1.txt" "$TMP/c2.txt"
fi
correr cierre.sql 0 "$TMP/c3.txt" "$(mov 4)" "$CAJA" "$(item 4),$(item 5)" 1700
E3="$(cat "$TMP/c3.txt.estado")"; G="$(gastos_de "$(mov 4)")"; L="$(ligados_a "$(mov 4)")"
echo "  reintento con el total nuevo (\$17.00) y el mismo id: estado $E3, gasto $G, ligados $L"
if [[ "$E3" == "0" && "$G" == "1" && "$L" == "2" ]]; then
  echo "  OK · con el total nuevo confirmado entra, con el mismo id de movimiento."
else
  fallo "se esperaba que el reintento con el total nuevo entrara." "$TMP/c3.txt"
fi

echo "Escenario D: una compra con la tarjeta de la casa ocupa el límite (\$6,000.00 de \$10,000.00) y llega el cierre de un lote de \$6,000.00..."
INICIO=$(date +%s)
correr compra.sql 3 "$TMP/d1.txt" "$(mov 0)" "$TARJETA" &         # la compra entra primero y retiene su transacción 3 segundos
sleep 1
correr cierre.sql 0 "$TMP/d2.txt" "$(mov 5)" "$TARJETA" "$(item 6)" 600000 &   # el cierre espera, ve la compra y se rechaza con FN001
wait
FIN=$(date +%s)
E1="$(cat "$TMP/d1.txt.estado")"; E2="$(cat "$TMP/d2.txt.estado")"
G="$(gastos_de "$(mov 5)")"; L="$(ligados_a "$(mov 5)")"
N_COMPRAS="$(sql "select count(*) from public.fin_movimientos where cuenta_origen_id = '$TARJETA'")"
echo "  compra: estado $E1, compras con la tarjeta: $N_COMPRAS · cierre: estado $E2, gasto $G, ligados $L · duración: $((FIN - INICIO)) s"
if [[ "$E1" == "0" && "$E2" == "1" && "$N_COMPRAS" == "1" && "$G" == "0" && "$L" == "0" ]] && grep -q 'FN001' "$TMP/d2.txt" \
   && grep -q 'limite_tarjeta_excedido' "$TMP/d2.txt" && [[ $((FIN - INICIO)) -ge 3 ]]; then
  echo "  OK · la compra entró y el cierre (que esperó) se rechazó con FN001 sin dejar gasto ni vínculo."
else
  fallo "se esperaba la compra aceptada y el cierre rechazado con FN001 SIN gasto ni vínculo." "$TMP/d1.txt" "$TMP/d2.txt"
fi

if [[ "$FALLOS" == "0" ]]; then
  echo "Resultado: TODO PASA · solo gana un cierre, el perdedor no deja gasto huérfano y el reenvío no duplica."
  exit 0
fi
echo "Resultado: FALLA"
exit 1
