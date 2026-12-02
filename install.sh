#!/usr/bin/env bash
# Installe / met à jour kagent (CRDs puis chart) dans le namespace kagent.
# Prérequis : contexte kubectl sur le bon cluster, Secrets créés (voir README).
set -euo pipefail

NS=kagent
VERSION="${KAGENT_VERSION:-1.0.1}"
CHARTS=oci://ghcr.io/kagent-dev/kagent/helm
DIR="$(cd "$(dirname "$0")" && pwd)"

echo "Cluster : $(kubectl config current-context) / namespace $NS / kagent $VERSION"
read -rp "Continuer ? [y/N] " ok
[[ "$ok" == "y" ]] || exit 1

for s in kagent-llm-gateway kagent-postgres-owner kagent-postgres-readwrite; do
  kubectl -n "$NS" get secret "$s" >/dev/null 2>&1 || { echo "Secret manquant : $NS/$s (voir README)"; exit 1; }
done

helm upgrade --install kagent-crds "$CHARTS/kagent-crds" \
  --namespace "$NS" --create-namespace --version "$VERSION" --wait

helm upgrade --install kagent "$CHARTS/kagent" \
  --namespace "$NS" --version "$VERSION" -f "$DIR/values.yaml" --wait --timeout 10m

kubectl -n "$NS" get pods
echo "UI : kubectl -n $NS port-forward svc/kagent-ui 8080:8080  ->  http://localhost:8080"
