#!/usr/bin/env bash
# STATUS: Reconstructed from docker/original/tomcat-lab-commands.sh.
# Same steps as the lab, without the interactive shell, plus a check that Tomcat answers.
#   - The image is pinned (the lab used "tomcat", i.e. latest).
#   - The default apps are copied with `docker exec` instead of an interactive session.
#   - The script waits for HTTP 200 on the published port, then stops and removes the
#     container (use --keep to leave it running).
set -euo pipefail

IMAGE="${IMAGE:-tomcat:10.1-jre17}"
NAME="${NAME:-tomcat01}"
PORT="${PORT:-3355}"
HOST="${HOST:-127.0.0.1}"
KEEP=false
[[ "${1:-}" == "--keep" ]] && KEEP=true

cleanup() { if [[ "$KEEP" == false ]]; then docker rm -f "$NAME" >/dev/null 2>&1 || true; fi; }
trap cleanup EXIT

docker image inspect "$IMAGE" >/dev/null 2>&1 || docker pull -q "$IMAGE"   # pull only when missing
docker rm -f "$NAME" >/dev/null 2>&1 || true
docker run -d -p "${HOST}:${PORT}:8080" --name "$NAME" "$IMAGE" >/dev/null
docker exec "$NAME" sh -c 'cp -r webapps.dist/* webapps/'

for _ in $(seq 1 30); do
  code=$(curl -s -o /dev/null -w '%{http_code}' "http://${HOST}:${PORT}/" || true)
  [[ "$code" == "200" ]] && break
  sleep 2
done
if [[ "$code" != "200" ]]; then
  echo "FAIL: Tomcat did not answer 200 on http://${HOST}:${PORT}/ (last code: $code)" >&2
  docker logs --tail 30 "$NAME" >&2
  exit 1
fi
title=$(curl -s "http://${HOST}:${PORT}/" | grep -o '<title>[^<]*</title>' || true)
echo "OK: http://${HOST}:${PORT}/ returned 200 ${title}"
docker container ls --filter "name=^${NAME}$" --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}'
