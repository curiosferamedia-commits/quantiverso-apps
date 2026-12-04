#!/usr/bin/env bash
# Aplica las migraciones sobre un Postgres local vacío con un stub de Supabase y pasa las pruebas de RLS.
# Uso: PGHOST=... PGPORT=... PGUSER=postgres supabase/tests/ejecutar.sh
set -euo pipefail
cd "$(dirname "$0")/.."
psql -q -c 'drop database if exists quantiverso_test' -c 'create database quantiverso_test'
for f in tests/stub_supabase.sql migrations/*.sql tests/rls.sql; do
  psql -q -v ON_ERROR_STOP=1 -d quantiverso_test -f "$f"
done
