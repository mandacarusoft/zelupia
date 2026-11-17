#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
cli=.tools/supabase
network=zelupia-local
case "${1:-}" in
  start)
    systemctl start docker
    if ! docker network inspect "$network" >/dev/null 2>&1; then
      docker network create -o com.docker.network.bridge.host_binding_ipv4=127.0.0.1 "$network" >/dev/null
    fi
    "$cli" start --network-id "$network" 2>&1 | python3 scripts/runtime-env.py sanitize
    echo 'Supabase local iniciado. Studio: http://127.0.0.1:54323'
    ;;
  stop) "$cli" stop ;;
  status) docker ps --filter name=supabase_ --format '{{.Names}}: {{.Status}} | {{.Ports}}' ;;
  types)
    mkdir -p src/types
    "$cli" gen types typescript --schema public > .tools/database.types.tmp
    test -s .tools/database.types.tmp
    cp .tools/database.types.tmp src/types/database.ts
    ;;
  test) "$cli" test db --network-id "$network" ;;
  migrate) "$cli" migration up ;;
  seed) docker exec -i supabase_db_zelupia psql -U postgres -d postgres -v ON_ERROR_STOP=1 -1 < supabase/seed.sql ;;
  env) "$cli" status -o json | python3 scripts/runtime-env.py env ;;
  inspect) docker exec supabase_db_zelupia psql -U postgres -d postgres -c 'select version();' ;;
  *) echo 'Ação local inválida' >&2; exit 1 ;;
esac
