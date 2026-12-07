#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

echo "==> [1/3] Resetting local frontend manifests to 'broken' state (missing JWT_AUTH_TOKEN)..."
python3 - <<'PY'
import pathlib, re

# Match any "- name: JWT_AUTH_TOKEN" env entry (whether value: or valueFrom:)
pattern = re.compile(
    r"\n[ \t]*-[ \t]*name:[ \t]*[\"']?JWT_AUTH_TOKEN[\"']?[ \t]*\n"
    r"(?:[ \t]+(?:value|valueFrom|secretKeyRef|configMapKeyRef|name|key|optional):.*\n)+",
    re.MULTILINE,
)

for rel in [
    "kubernetes-manifests/frontend.yaml",
    "kustomize/base/frontend.yaml",
]:
    p = pathlib.Path(rel)
    if p.exists():
        p.write_text(pattern.sub("\n", p.read_text()))

rel_manifest = pathlib.Path("release/kubernetes-manifests.yaml")
if rel_manifest.exists():
    docs = rel_manifest.read_text().split("\n---\n")
    new_docs = []
    for d in docs:
        if "name: frontend\n" in d and "kind: Deployment" in d:
            d = pattern.sub("\n", d)
        new_docs.append(d)
    rel_manifest.write_text("\n---\n".join(new_docs))
PY

echo "==> [2/3] Syncing manifests to Cloud Shell..."
gcloud cloud-shell scp \
  localhost:kubernetes-manifests/frontend.yaml \
  localhost:kubernetes-manifests/checkoutservice.yaml \
  cloudshell:~/online-boutique-demo/kubernetes-manifests/

echo "==> [3/3] Removing JWT_AUTH_TOKEN from live frontend Deployment in GKE via Cloud Shell..."
gcloud cloud-shell ssh --authorize-session --command="
  set -e
  if ! kubectl get secret checkout-jwt-secret >/dev/null 2>&1; then
    RANDOM_JWT_TOKEN=\"eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.\$(openssl rand -hex 32)\"
    kubectl create secret generic checkout-jwt-secret --from-literal=\"JWT_AUTH_TOKEN=\${RANDOM_JWT_TOKEN}\"
  fi
  kubectl apply -f ~/online-boutique-demo/kubernetes-manifests/frontend.yaml -f ~/online-boutique-demo/kubernetes-manifests/checkoutservice.yaml
  # Explicitly remove JWT_AUTH_TOKEN in case it was injected via kubectl set env / patch / edit
  kubectl set env deployment/frontend JWT_AUTH_TOKEN- >/dev/null 2>&1 || true
  kubectl rollout status deployment/frontend --timeout=90s
  kubectl rollout status deployment/checkoutservice --timeout=90s
  echo 'Active frontend env vars:' \$(kubectl get deploy frontend -o jsonpath='{.spec.template.spec.containers[0].env[*].name}')
  FRONTEND_IP=\$(kubectl get svc frontend-external -o jsonpath='{.status.loadBalancer.ingress[0].ip}')
  echo ''
  echo 'Demo reset complete! Storefront is in the BROKEN state (Place Order -> HTTP 500 Unauthenticated).'
  echo \"Storefront URL: http://\${FRONTEND_IP}\"
"
