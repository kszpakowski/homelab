#!/usr/bin/env bash
# Read from a hidden terminal prompt or a password manager's stdout.
set +x
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."
dest=victoria-metrics-k8s-stack/homelab-slack.yaml
context=$(kubectl config current-context)
if [[ "$context" != admin@talos-proxmox-cluster ]]; then
  echo 'Unexpected kube context. Verify the target cluster first.' >&2
  exit 1
fi
temp=$(mktemp -d)
trap 'unset url; rm -rf "$temp"' EXIT
kubeseal --context "$context" --controller-namespace kube-system \
  --controller-name sealed-secrets-controller --fetch-cert > "$temp/public.pem"
if [[ -t 0 ]]; then
  IFS= read -rs -p 'Slack incoming webhook for #homelab: ' url
  echo >&2
else
  IFS= read -r url || [[ -n "$url" ]]
fi
if ! [[ "$url" =~ ^https://hooks\.slack\.com/services/T[A-Z0-9]+/B[A-Z0-9]+/[a-zA-Z0-9_-]{16,}$ ]]; then
  echo 'Invalid Slack webhook URL.' >&2
  exit 1
fi
printf '%s' "$url" | kubectl create secret generic homelab-slack \
  -n vm-stack --from-file=url=/dev/stdin --dry-run=client -o json |
  kubeseal --cert "$temp/public.pem" --scope strict --format yaml > "$temp/sealed.yaml"
unset url
yq -e '.kind == "SealedSecret" and .metadata.name == "homelab-slack" and
  .metadata.namespace == "vm-stack" and (.spec.encryptedData.url | length > 100)
  and .data == null and .stringData == null' "$temp/sealed.yaml" >/dev/null
mv "$temp/sealed.yaml" "$dest"
echo "Review and commit $dest"
