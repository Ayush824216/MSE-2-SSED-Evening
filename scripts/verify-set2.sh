#!/usr/bin/env bash
set -euo pipefail
docker compose ps
docker network inspect "$(docker inspect -f '{{range $k,$v := .NetworkSettings.Networks}}{{$k}}{{end}}' "$(docker compose ps -q backend)")" --format '{{.Name}} {{.Driver}} {{range .Containers}}{{.Name}} {{end}}'
curl -fsS http://localhost:8080/ >/dev/null
health() {
  curl -fsS --retry 15 --retry-all-errors --retry-delay 2 http://localhost:8080/health | jq -e '.postgres=="ok" and .redis=="ok" and .status=="ok"'
}
health
docker compose exec -T backend node -e 'for(const [name,port] of [["postgres",5432],["redis",6379]]){const s=require("net").connect(port,name,()=>{console.log(name,s.remoteAddress,port,"connected");s.end()});s.setTimeout(5000,()=>process.exit(1))}'
bash scripts/persistence-test.sh
docker compose restart redis
docker compose up -d --wait --wait-timeout 150
health
docker compose ps
