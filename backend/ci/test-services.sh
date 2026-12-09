#!/usr/bin/env bash
# What the backend's tests need on a runner without Docker: a throwaway Postgres 17 on localhost, psql (the migrations'
# runner, db/migrate.sh), and PostgREST at the cluster's pinned version. Each is the upstream build, pinned by version
# and checksum, unpacked under $RUNNER_TEMP; it goes with the job. The settings that point the tests at them (and make
# them required) go to $GITHUB_ENV.
set -euo pipefail

PG_VERSION=17.11.0             # io.zonky.test.postgres embedded binaries (Maven Central)
PG_SHA256=8b042e0ea418b1927d95399207950da0734d27fe01e29503ade3bdc464ad4c2b
POSTGREST=v14.17               # as apps/quantlay-backend pins it
POSTGREST_SHA256=e9a5671caff9cea25ea002c906638ac1cefbb612a3a1cbf3ecfbe92072fef871
PG_PORT="${PG_PORT:-55432}"

[ "$(uname -m)" = aarch64 ] || { echo "these pins are the linux arm64 builds; this runner is $(uname -m)" >&2; exit 1; }
root="${RUNNER_TEMP:-$(mktemp -d)}/backend-services"
mkdir -p "$root" && cd "$root"

curl -fsSLo pg.jar "https://repo1.maven.org/maven2/io/zonky/test/postgres/embedded-postgres-binaries-linux-arm64v8/$PG_VERSION/embedded-postgres-binaries-linux-arm64v8-$PG_VERSION.jar"
echo "$PG_SHA256  pg.jar" | sha256sum -c -
python3 -c "import zipfile; z = zipfile.ZipFile('pg.jar'); n = next(x for x in z.namelist() if x.endswith('.txz')); open('pg.txz', 'wb').write(z.read(n))"
mkdir -p pg && tar -xJf pg.txz -C pg
pg/bin/initdb -D pg-data -U postgres -A trust -E UTF8 --no-locale > /dev/null
# wal_level=logical as the cluster's database runs it (Supabase Realtime reads its broadcasts from the WAL)
pg/bin/pg_ctl -D pg-data -o "-p $PG_PORT -c listen_addresses=127.0.0.1 -c unix_socket_directories='' -c wal_level=logical" \
  -l pg.log -w start

# psql (the migrations use \getenv, \if and \gexec: psql 15 and up) and a venv for the tests: the runner's Ubuntu
missing=()
command -v psql > /dev/null || missing+=(postgresql-client)
python3 -c "import ensurepip, venv" 2> /dev/null || missing+=(python3-venv)
if [ ${#missing[@]} -gt 0 ]; then sudo apt-get update -qq && sudo apt-get install -y -qq "${missing[@]}" > /dev/null; fi

curl -fsSLo postgrest.tar.xz "https://github.com/PostgREST/postgrest/releases/download/$POSTGREST/postgrest-$POSTGREST-ubuntu-aarch64.tar.xz"
echo "$POSTGREST_SHA256  postgrest.tar.xz" | sha256sum -c -
tar -xJf postgrest.tar.xz

{
  echo "BACKEND_TEST_DATABASE_URL=postgresql://postgres@127.0.0.1:$PG_PORT/postgres"
  echo "BACKEND_TEST_POSTGREST_BIN=$root/postgrest"
} >> "${GITHUB_ENV:-/dev/stdout}"
