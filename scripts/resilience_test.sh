#!/usr/bin/env bash
# Persistence and failure/recovery test. Run on the EC2 instance, in the repo folder, after deploy_ec2.sh.
#   1. Persistence: an item survives a container restart and a full down/up (containers recreated, volume kept).
#   2. Failure/recovery: stopping the db makes /health return 503 and the API return 500;
#      starting it again brings everything back with the data intact.
# Output is shown on screen and saved to evidence/.
#
# Usage:
#   bash scripts/resilience_test.sh                    # on EC2 (docker needs sudo)
#   API_PORT=8080 bash scripts/resilience_test.sh      # on EC2 when the API uses port 8080
#   DOCKER=docker bash scripts/resilience_test.sh      # locally with Docker Desktop
set -uo pipefail

DOCKER="${DOCKER:-sudo docker}"
# Port: from the environment, else from .env (written by deploy_ec2.sh), else 80.
API_PORT="${API_PORT:-$(sed -n 's/^API_PORT=//p' .env 2>/dev/null)}"
API_PORT="${API_PORT:-80}"
API="http://localhost:$API_PORT"
mkdir -p evidence
OUT="evidence/resilience_$(date -u +%Y%m%dT%H%M%SZ).txt"
PASS=0
FAIL=0

# check <expected status> <method> <path> [json body]
check() {
  local expected="$1" method="$2" path="$3" body="${4:-}"
  local args=(-s -o /tmp/body.$$ -w '%{http_code}' -X "$method" "$API$path")
  [ -n "$body" ] && args+=(-H "Content-Type: application/json" -d "$body")
  STATUS=$(curl "${args[@]}")
  BODY=$(cat /tmp/body.$$ 2>/dev/null)
  local result="PASS"
  if [ "$STATUS" = "$expected" ]; then PASS=$((PASS + 1)); else result="FAIL"; FAIL=$((FAIL + 1)); fi
  echo "\$ curl -X $method $path -> HTTP $STATUS (expected $expected) $result"
  echo "${BODY:0:300}"
  echo
}

wait_healthy() {
  for _ in $(seq 1 60); do
    [ "$(curl -s -o /dev/null -w '%{http_code}' "$API/health")" = "200" ] && return 0
    sleep 2
  done
  echo "api did not become healthy"
}

run() { echo "\$ $*"; "$@" 2>&1 | tail -n 5; echo; }

{
  echo "Resilience test: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo

  echo "== Setup: create a test item =="
  check 201 POST /items '{"name":"Persistence check","folder":"Test","quantity":7,"unit":"pcs","reorderLevel":2}'
  ITEM_ID=$(printf '%s' "$BODY" | sed -n 's/.*"itemId": *"\([^"]*\)".*/\1/p')
  [ -n "$ITEM_ID" ] || ITEM_ID="missing-item-id"

  echo "== Persistence 1: restart both containers =="
  run $DOCKER compose restart
  wait_healthy
  check 200 GET "/items/$ITEM_ID"

  echo "== Persistence 2: remove and recreate the containers (volume kept) =="
  run $DOCKER compose down
  run $DOCKER compose up -d
  wait_healthy
  check 200 GET "/items/$ITEM_ID"

  echo "== Failure: stop the database =="
  run $DOCKER compose stop db
  check 503 GET /health
  check 500 GET "/items/$ITEM_ID"

  echo "== Recovery: start the database again =="
  run $DOCKER compose start db
  wait_healthy
  check 200 GET /health
  check 200 GET "/items/$ITEM_ID"

  echo "== Cleanup: delete the test item =="
  check 204 DELETE "/items/$ITEM_ID"

  echo "Result: $PASS passed, $FAIL failed"
} | tee "$OUT"

rm -f /tmp/body.$$
echo "Saved to $OUT"
grep -q "Result: .* 0 failed" "$OUT"
