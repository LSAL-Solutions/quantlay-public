#!/bin/sh
# The database's roles and schema: roles.sql first (roles, their logins, Realtime's schemas), then each numbered
# migration not yet applied, in order, each in one transaction with its record in meta.migrations. PostgREST
# reloads its schema last. The SQL is this script's folder, or $1. The connection is libpq's environment (PGHOST,
# PGUSER, PGPASSWORD, PGDATABASE).
set -eu
sql=${1:-$(dirname "$0")}
export PGOPTIONS="-c client_min_messages=warning"  # not the notices of what already exists
until pg_isready -q; do echo "waiting for the database"; sleep 2; done
psql -X -q -v ON_ERROR_STOP=1 -f "$sql/roles.sql"
psql -X -q -v ON_ERROR_STOP=1 -c "create schema if not exists meta" \
  -c "create table if not exists meta.migrations (version text primary key, applied_at timestamptz not null default now())"
for f in "$sql"/[0-9]*.sql; do
  version=$(basename "$f" .sql)
  # its own assignment, so a failed query stops the run (set -e) rather than reading as "not applied"
  applied=$(echo "select count(*) from meta.migrations where version = :'version'" |
            psql -X -tA -v ON_ERROR_STOP=1 -v version="$version")
  if [ "$applied" != "0" ]; then
    continue
  fi
  psql -X -q -v ON_ERROR_STOP=1 -1 -f "$f" -c "insert into meta.migrations (version) values ('$version')"
  echo "applied $version"
done
psql -X -q -c "notify pgrst, 'reload schema'"
echo "the database is up to date"
