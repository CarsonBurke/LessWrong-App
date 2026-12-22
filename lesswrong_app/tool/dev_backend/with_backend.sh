#!/usr/bin/env bash
# Runs a command against a LessWrong of your own, and stops it afterwards.
#
#     tool/dev_backend/with_backend.sh ~/ForumMagnum \
#       flutter run --dart-define=LW_BASE_URL=http://10.0.2.2:3456
#
# Takes a checkout of https://github.com/ForumMagnum/ForumMagnum with its
# dependencies installed, and Docker for the database. The site has two
# accounts: alice, an administrator, whose password is correct-horse-1, and
# bob, with correct-horse-2. The database is kept in the container
# lw-app-test-pg until you remove it.
set -euo pipefail

if (($# < 2)); then
  sed -n '2,13s/^# \{0,1\}//p' "$0"
  exit 64
fi
site=$(realpath "$1")
shift
log=${LW_BACKEND_LOG:-$(mktemp -t lw-backend.XXXXXX)}
url=http://localhost:3456
container=lw-app-test-pg

sql() { docker exec "$container" psql -U postgres -qtAc "$1"; }

if curl -s -o /dev/null -m 5 "$url"; then
  echo "Something else is already at $url" >&2
  exit 1
fi
if docker container inspect "$container" >/dev/null 2>&1; then
  docker start "$container" >/dev/null
else
  docker run -d --name "$container" -e POSTGRES_PASSWORD=password \
    -p 127.0.0.1:5433:5432 \
    -v "$site/schema/accepted_schema.sql:/docker-entrypoint-initdb.d/00.sql:ro" \
    -v "$site/playwright/fixtures.sql:/docker-entrypoint-initdb.d/01.sql:ro" \
    ankane/pgvector >/dev/null
fi

cd "$site"
# In a process group of its own, for the workers to go with it.
PORT=3456 ENV_NAME=test FORUM_TYPE=LessWrong E2E=true NEXT_TELEMETRY_DISABLED=1 \
  PG_URL=postgres://postgres:password@localhost:5433/postgres \
  setsid npx --no next dev --turbopack >"$log" 2>&1 &
server=$!
trap 'kill -- -"$server" 2>/dev/null || true' EXIT
cd - >/dev/null

ask() {
  curl -sf -m "${2:-60}" "$url/graphql" -H 'Content-Type: application/json' -d "$1"
}

echo "Starting the site, which takes a minute. Its log is in $log" >&2
for ((i = 0; ; i++)); do
  ask '{"query":"{ __typename }"}' >/dev/null 2>&1 &&
    kill -0 "$server" 2>/dev/null && break
  if ((i == 120)) || ! kill -0 "$server" 2>/dev/null; then
    tail -20 "$log" >&2
    exit 1
  fi
  sleep 1
done

sign_up() {
  [[ -n $(sql "select 1 from \"Users\" where slug = '$1'") ]] && return
  ask "{\"query\":\"mutation { signup(username: \\\"$1\\\", email: \\\"$1@example.com\\\", password: \\\"$2\\\") { token } }\"}" >/dev/null
  # Enough karma for everything, and old enough for the annual review.
  sql "update \"Users\" set karma = 1000, \"createdAt\" = '2020-01-01',
    \"acceptedTos\" = true, \"reviewedByUserId\" = 'firstAccount'
    where slug = '$1'"
}
sign_up alice correct-horse-1
sql "update \"Users\" set \"isAdmin\" = true where slug = 'alice'"
sign_up bob correct-horse-2

"$@"
