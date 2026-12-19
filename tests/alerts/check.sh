#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
yq '.spec' victoria-metrics-k8s-stack/homelab-alerts.yaml > "$work/rules.yaml"
cp tests/alerts/cases.yaml "$work/"
yq '.spec.sources[0].helm.valuesObject.alertmanager.config' apps/victoria-metrics-k8s-stack.yaml > "$work/alertmanager.yaml"
chmod 755 "$work"
chmod 644 "$work"/*.yaml
docker run --rm --network none -v "$work:/test:ro" -w /test --entrypoint /bin/promtool \
  prom/prometheus:v3.5.0 test rules cases.yaml

amtool() {
  docker run --rm --network none -v "$work:/test:ro" --entrypoint /bin/amtool \
    prom/alertmanager:v0.28.1 "$@"
}
test_route() {
  local expected=$1
  shift
  amtool config routes test --config.file=/test/alertmanager.yaml --verify.receivers="$expected" "$@"
}
amtool check-config /test/alertmanager.yaml
test_route homelab-slack alertgroup=homelab severity=critical alertname=ContainerStartFailure namespace=demo
test_route homelab-slack alertgroup=homelab severity=warning alertname=NodeMemoryLow
test_route homelab-slack alertname=KubeJobFailed severity=warning
test_route blackhole alertname=Watchdog severity=none
test_route blackhole alertname=TargetDown severity=warning
test_route blackhole alertgroup=homelab severity=info alertname=Debug
