# HHF Prometheus 3.17.0
Independent HHF packaging with official Prometheus and promtool release binaries, nonroot scratch. Config /prometheus/etc/default.yml, persistent TSDB /prometheus/var, port 9090 internal. Default self-scrape targets localhost:9090. Optional PROMETHEUS_CONFIG writes bounded temp config into /prometheus/run; mount writable tmpfs there. Build `docker build -f arch.dockerfile -t hhf-prometheus:local .`. Run read-only, data volume and tmpfs /tmp. Native amd64 test passed promtool validation, actual query, historical data restart and environment config. Keep behind private network or authenticated proxy. External alertmanager/remote-write not tested.

## Preview status

Source-only recipe. **No container image release is authorized.** The two native acceptance jobs are secretless and create local test images only. Passing those tests is not a release: exact-digest security scanning, complete corresponding-source/license and notice review, signing, and destination collision checks are separate gates. See the central [HHF Image Factory](https://github.com/hhftechnology/hhf-image-factory).
