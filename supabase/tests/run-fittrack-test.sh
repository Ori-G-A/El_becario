#!/usr/bin/env bash
# Corre la prueba de registrar_entrenamiento en un Postgres desechable.
# Uso: supabase/tests/run-fittrack-test.sh [migración]   (por defecto la 18)
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
mig="${1:-$here/../18_fittrack_por_dia.sql}"
bin="$(ls -d /usr/lib/postgresql/*/bin | sort -V | tail -1)"
data="$(mktemp -d)"; sock="$(mktemp -d)"
trap '"$bin/pg_ctl" -D "$data" -m immediate stop >/dev/null 2>&1 || true; rm -rf "$data" "$sock"' EXIT
"$bin/initdb" -D "$data" -U postgres -A trust >/dev/null
"$bin/pg_ctl" -D "$data" -o "-k $sock -c listen_addresses=''" -w start >/dev/null
psql=(psql -h "$sock" -U postgres -d postgres -q -v ON_ERROR_STOP=1)
"${psql[@]}" -f "$here/fittrack_stub.sql"
# La 15 crea la tabla de claves y la función original; la 18 la reemplaza.
sed -n '/^create table if not exists clave_integracion/,/^alter table clave_integracion/p' \
  "$here/../15_fittrack.sql" | "${psql[@]}"
"${psql[@]}" -f "$mig"
"${psql[@]}" -f "$here/fittrack_por_dia.test.sql"
