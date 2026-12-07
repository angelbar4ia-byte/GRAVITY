#!/usr/bin/env bash
# B7 · Corre la sonda SQL de la bicicleta con la misma base desechable que supabase/tests/correr.sh,
# SIN agregar nada a supabase/ (la sonda vive en app/test/revision_calidad/b7_sonda_servidor.sql).
set -euo pipefail
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RAIZ="$(cd "$AQUI/../../.." && pwd)"
DIR_PRUEBAS="$RAIZ/supabase/tests"
DIR_SUPABASE="$RAIZ/supabase"
# shellcheck source=/dev/null
source "$DIR_PRUEBAS/pg_local.sh"
BD="gravity_sonda_$$"
pg_local_iniciar
pg_local_crear_bd "$BD"
pg_local_psql "$BD" -o /dev/null -f "$DIR_PRUEBAS/00_emulacion_supabase.sql"
for m in "$DIR_SUPABASE"/migrations/*.sql; do pg_local_psql "$BD" -o /dev/null --single-transaction -f "$m"; done
pg_local_psql "$BD" -o /dev/null --single-transaction -f "$DIR_SUPABASE/seed.sql"
pg_local_psql "$BD" -o /dev/null -f "$DIR_PRUEBAS/01_utilidades.sql"
salida="$(pg_local_psql "$BD" -o /dev/null -v VERBOSITY=terse -f "$AQUI/b7_sonda_servidor.sql" 2>&1)" && estado=0 || estado=$?
grep 'NOTICE:  ok - ' <<<"$salida" | sed 's/.*NOTICE:  ok - /  ok - /' || true
grep -v 'NOTICE:  ok - ' <<<"$salida" | sed 's/^/  /' || true
echo "afirmaciones: $(grep -c 'NOTICE:  ok - ' <<<"$salida" || true) · estado: $estado"
exit "$estado"
