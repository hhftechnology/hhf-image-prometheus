# Independently packaged, exact official release artifact; MIT provenance in PROVENANCE.md and LICENSE.
ARG GO_IMAGE=golang@sha256:d545147393d9f53226bb60624f0f53a6173493c9d3eb456ec800e15b9152036e
FROM ${GO_IMAGE} AS common
USER 0
FROM common AS fetch-amd64
ADD --checksum=sha256:9a73a05033c76ccec9dba2285eabdd897d347186908fa79417356f915fdb9427 https://github.com/prometheus/prometheus/releases/download/v3.17.0/prometheus-3.17.0.linux-amd64.tar.gz /tmp/app
FROM common AS fetch-arm64
ADD --checksum=sha256:149efa3659ecb9b656f49ed1c3f6527e5d069730a0f7f54e072afa8f2377ae04 https://github.com/prometheus/prometheus/releases/download/v3.17.0/prometheus-3.17.0.linux-arm64.tar.gz /tmp/app
FROM fetch-${TARGETARCH} AS assemble
RUN --network=none set -eux; mkdir -p /out/usr/local/bin /out/usr/share/licenses/app /out/etc/ssl/certs /out/tmp /tmp/unpack; chmod 1777 /out/tmp; tar -xzf /tmp/app --strip-components=1 -C /tmp/unpack; cp /tmp/unpack/prometheus /tmp/unpack/promtool /out/usr/local/bin/; cp /tmp/unpack/LICENSE /tmp/unpack/NOTICE /out/usr/share/licenses/app/; mkdir -p /out/prometheus/etc /out/prometheus/var; cp /etc/ssl/certs/ca-certificates.crt /out/etc/ssl/certs/; printf 'root:x:0:0:root:/root:/sbin/nologin\napp:x:1000:1000:App:/app:/sbin/nologin\n' > /out/etc/passwd; printf 'root:x:0:\napp:x:1000:\n' > /out/etc/group; mkdir -p /out/app; chown -R 1000:1000 /out/app /out/prometheus/etc /out/prometheus/var
COPY build/health.go /tmp/health.go
RUN --network=none CGO_ENABLED=0 GOTOOLCHAIN=local go build -trimpath -ldflags='-s -w' -o /out/usr/local/bin/http-probe /tmp/health.go
COPY build/entrypoint.go /tmp/entrypoint.go
RUN --network=none CGO_ENABLED=0 GOTOOLCHAIN=local go build -trimpath -ldflags='-s -w' -o /out/usr/local/bin/entrypoint /tmp/entrypoint.go
FROM scratch
LABEL org.opencontainers.image.title="HHF prometheus" org.opencontainers.image.version="3.17.0" org.opencontainers.image.licenses="Apache-2.0 AND MIT"
ENV HOME=/app
COPY --from=assemble /out/ /
COPY licenses/upstream /usr/share/licenses/app/upstream-LICENSE
COPY LICENSE /usr/share/licenses/hhf-recipe/LICENSE
COPY --from=common /usr/local/go/LICENSE /usr/share/licenses/hhf-runtime/GO-LICENSE
COPY --from=common /usr/local/go/PATENTS /usr/share/licenses/hhf-runtime/GO-PATENTS
COPY --from=common /usr/share/doc/ca-certificates/copyright /usr/share/licenses/hhf-runtime/CA-CERTIFICATES-COPYRIGHT
USER 1000:1000
COPY --chown=1000:1000 rootfs/prometheus/etc/default.yml /prometheus/etc/default.yml
WORKDIR /prometheus
VOLUME ["/prometheus/etc","/prometheus/var"]
EXPOSE 9090
HEALTHCHECK --interval=5s --timeout=2s --start-period=15s CMD ["/usr/local/bin/http-probe","http://127.0.0.1:9090/-/ready"]
ENTRYPOINT ["/usr/local/bin/entrypoint"]
