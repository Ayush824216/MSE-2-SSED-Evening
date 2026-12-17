#!/usr/bin/env bash
set -euo pipefail

BASE_URL="${BASE_URL:-http://localhost:3000}"
EMAIL="persistence-${GITHUB_RUN_ID:-local}-$(date +%s)@example.com"
PASSWORD="student123"

echo "Registering a temporary user..."
register_code=$(curl -sS -o /tmp/register.json -w '%{http_code}' \
  -H 'Content-Type: application/json' \
  -d "{\"name\":\"Persistence Test\",\"email\":\"$EMAIL\",\"password\":\"$PASSWORD\"}" \
  "$BASE_URL/api/auth/register")
if [[ "$register_code" != "201" ]]; then
  cat /tmp/register.json
  echo "Registration failed: HTTP $register_code"
  exit 1
fi

login_code=$(curl -sS -o /tmp/login.json -w '%{http_code}' \
  -H 'Content-Type: application/json' \
  -d "{\"email\":\"$EMAIL\",\"password\":\"$PASSWORD\"}" \
  "$BASE_URL/api/auth/login")
[[ "$login_code" == "200" ]] || { cat /tmp/login.json; exit 1; }

TOKEN=$(jq -r '.token' /tmp/login.json)
[[ -n "$TOKEN" && "$TOKEN" != "null" ]] || { echo "No login token"; exit 1; }

task_code=$(curl -sS -o /tmp/task.json -w '%{http_code}' \
  -H "Authorization: Bearer $TOKEN" \
  -H 'Content-Type: application/json' \
  -d '{"title":"Persistence verification task","description":"Must survive PostgreSQL recreation"}' \
  "$BASE_URL/api/tasks")
[[ "$task_code" == "201" ]] || { cat /tmp/task.json; exit 1; }

TASK_ID=$(jq -r '.task.id' /tmp/task.json)
echo "Created task $TASK_ID. Recreating PostgreSQL container while retaining named volume..."

docker compose up -d --wait --force-recreate postgres

for attempt in $(seq 1 40); do
  if docker compose exec -T postgres pg_isready -U taskflow_user -d taskflow >/dev/null 2>&1; then
    break
  fi
  sleep 2
done

# Allow the backend's PostgreSQL connection pool to reconnect.
sleep 3

curl -fsS -H "Authorization: Bearer $TOKEN" "$BASE_URL/api/tasks" > /tmp/tasks-after-restart.json

if jq -e --arg id "$TASK_ID" '.tasks[] | select((.id|tostring) == $id)' /tmp/tasks-after-restart.json >/dev/null; then
  echo "PASS: task $TASK_ID survived PostgreSQL container recreation."
else
  cat /tmp/tasks-after-restart.json
  echo "FAIL: task was not found after PostgreSQL recreation."
  exit 1
fi
