#!/bin/sh
set -eu
image="${1:?candidate image required}"
[ "$(docker image inspect --format '{{.Config.User}}' "$image")" = "1000:1000" ]
id=''
volume=''
cleanup(){ [ -z "$id" ] || docker rm -f -v "$id" >/dev/null 2>&1 || true; [ -z "$volume" ] || docker volume rm "$volume" >/dev/null 2>&1 || true; }
trap cleanup EXIT INT TERM
wait_http(){ n=0;until docker exec "$id" /usr/local/bin/http-probe "$@" >/dev/null 2>&1;do n=$((n+1));[ "$n" -lt 35 ]||{ docker logs "$id" >&2;exit 1;};sleep 1;done; }
new_volume(){ v="hhf-f3-app-$$-$(date +%s)";if docker volume inspect "$v" >/dev/null 2>&1;then exit 1;fi;volume=$(docker volume create "$v"); }
helper='golang@sha256:d545147393d9f53226bb60624f0f53a6173493c9d3eb456ec800e15b9152036e'
new_volume
docker run --rm --network none --entrypoint /usr/local/bin/promtool "$image" check config /prometheus/etc/default.yml
docker run --rm --network none "$image" --version | grep -F '3.17.0'
id=$(docker run -d --network none --read-only --security-opt no-new-privileges --cap-drop ALL --tmpfs /tmp:mode=1777 --tmpfs /prometheus/run:uid=1000,gid=1000,mode=0700 -v "$volume:/prometheus/var" "$image")
wait_http http://127.0.0.1:9090/-/ready
wait_http 'http://127.0.0.1:9090/api/v1/query?query=up' '"1"]'
epoch=$(date +%s)
docker stop "$id" >/dev/null
docker start "$id" >/dev/null
wait_http http://127.0.0.1:9090/-/ready
wait_http "http://127.0.0.1:9090/api/v1/query?query=up&time=$epoch" '"1"]'
docker rm -f -v "$id" >/dev/null;id=''
export PROMETHEUS_CONFIG='global:
  scrape_interval: 2s
scrape_configs:
  - job_name: env_fixture
    static_configs:
      - targets: ["localhost:9090"]'
id=$(docker run -d --network none --read-only --security-opt no-new-privileges --cap-drop ALL --tmpfs /tmp:mode=1777 --tmpfs /prometheus/run:uid=1000,gid=1000,mode=0700 -e PROMETHEUS_CONFIG "$image")
wait_http 'http://127.0.0.1:9090/api/v1/status/config' 'env_fixture'
echo 'PASS Prometheus version/config, actual scrape query, persisted historical data on restart, env config.'
