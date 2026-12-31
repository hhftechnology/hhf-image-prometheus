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
# Prometheus timestamps have millisecond precision. Freeze the evaluation
# timestamp returned by the server and the original sample timestamp; a
# whole-second wall clock may be earlier than the first successful scrape.
historical_sample(){
  docker run --rm --network "container:$id" --read-only --security-opt no-new-privileges --cap-drop ALL "$helper" python3 -c '
import json, sys, urllib.parse, urllib.request
from decimal import Decimal
metric = '"'"'up{job="prometheus",instance="localhost:9090"}'"'"'
def one_sample(query, at=None):
    params = {"query":query}
    if at is not None:
        params["time"] = at
    url = "http://127.0.0.1:9090/api/v1/query?" + urllib.parse.urlencode(params)
    with urllib.request.urlopen(url, timeout=5) as response:
        payload = json.load(response, parse_float=Decimal)
    assert payload["status"] == "success"
    assert payload["data"]["resultType"] == "vector"
    results = payload["data"]["result"]
    assert len(results) == 1, "expected exactly one historical sample"
    row = results[0]
    assert row["metric"]["job"] == "prometheus" and row["metric"]["instance"] == "localhost:9090"
    return row["value"]
assert len(sys.argv) in (1, 3), "invalid persistence check arguments"
if len(sys.argv) == 1:
    current = one_sample(metric)
    assert current[1] == "1"
    at = str(current[0])
else:
    at = sys.argv[1]
value = one_sample(metric, at)
source = one_sample("timestamp(" + metric + ")", at)
assert Decimal(str(value[0])) == Decimal(at) and value[1] == "1"
assert Decimal(str(source[0])) == Decimal(at)
source_time = Decimal(source[1])
assert source_time.is_finite() and 0 < source_time <= Decimal(at)
if len(sys.argv) == 3:
    assert source_time == Decimal(sys.argv[2]), "historical source sample changed"
print(at, source[1])
' "$@"
}
snapshot=$(historical_sample)
epoch=${snapshot% *}
source_time=${snapshot#* }
docker stop "$id" >/dev/null
docker start "$id" >/dev/null
wait_http http://127.0.0.1:9090/-/ready
historical_sample "$epoch" "$source_time" >/dev/null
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
