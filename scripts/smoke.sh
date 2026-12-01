#!/usr/bin/env bash
# Smoke test: confirma que a solução responde GET /health e aceita um POST /orders simples.
# Uso: scripts/smoke.sh [URL_BASE]   (padrão: http://localhost:8080)
# Código de saída: 0 = passou, 1 = falhou.
set -u

BASE_URL="${1:-${BASE_URL:-http://localhost:8080}}"
BASE_URL="${BASE_URL%/}"
API_KEY="ak_test_a_rw_01"
IDEM_KEY="smoke-$(date +%s)-$$-${RANDOM}"
BODY='{"client_id":"c-smoke","symbol":"PETR4","side":"BUY","quantity":100}'

fail() { echo "FALHOU: $1" >&2; exit 1; }

command -v curl >/dev/null 2>&1 || fail "curl não encontrado"

echo "Smoke test contra ${BASE_URL}"

# 1. GET /health -> 200, sem API key
code=$(curl -sS -o /dev/null -w '%{http_code}' --max-time 10 "${BASE_URL}/health") \
  || fail "GET /health: sem resposta em ${BASE_URL}"
[ "$code" = "200" ] || fail "GET /health: esperado 200, recebido ${code}"
echo "OK    GET /health -> 200"

# 2. POST /orders -> 202 com id
resp=$(curl -sS -w '\n%{http_code}' --max-time 15 -X POST "${BASE_URL}/orders" \
  -H "X-Api-Key: ${API_KEY}" \
  -H "Idempotency-Key: ${IDEM_KEY}" \
  -H "Content-Type: application/json" \
  -d "${BODY}") || fail "POST /orders: sem resposta"
code="${resp##*$'\n'}"
payload="${resp%$'\n'*}"
[ "$code" = "202" ] || fail "POST /orders: esperado 202, recebido ${code} (corpo: ${payload})"

# Extrai "id" sem depender de jq.
id=$(printf '%s' "$payload" | sed -n 's/.*"id"[[:space:]]*:[[:space:]]*"\([^"]\{1,\}\)".*/\1/p')
[ -n "$id" ] || fail "POST /orders: resposta 202 sem campo \"id\" (corpo: ${payload})"
echo "OK    POST /orders -> 202 (id=${id})"

echo "Smoke test passou."
exit 0
