#!/usr/bin/env bash
set -euo pipefail
docker compose up -d --wait --wait-timeout 150
docker compose ps
docker inspect --format '{{json .NetworkSettings.Networks}}' "$(docker compose ps -q backend)"
docker compose exec -T backend node -e "for(const host of ['postgres','redis'])require('node:dns').lookup(host,(err,ip)=>{if(err) throw err; console.log(host,ip)})"
curl -fsS http://127.0.0.1:8080/ | grep -o '<title>TaskFlow</title>'
curl -fsS http://127.0.0.1:3000/health | jq -e '.status=="ok"'
export BASE_URL=http://127.0.0.1:8080
(cd tests && NODE_OPTIONS=--experimental-vm-modules npm test)
bash scripts/persistence-test.sh
docker compose restart redis
docker compose up -d --wait --wait-timeout 120
curl -fsS "$BASE_URL/health" | jq -e '.postgres=="ok" and .redis=="ok"'
docker compose ps
