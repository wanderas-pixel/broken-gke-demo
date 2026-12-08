# Online Boutique — Antigravity ("Missing JWT Token") Live Demo Guide

## Environment Summary
- **GCP Project**: `genai-demos-391416`
- **GKE Autopilot Cluster**: `online-boutique-demo` (`us-central1`, VPC `genai-prod`)
- **Cloud Shell Mirror**: `~/online-boutique-demo`
- **Custom Images**:
  - `us-central1-docker.pkg.dev/genai-demos-391416/online-boutique/frontend:jwt-demo`
  - `us-central1-docker.pkg.dev/genai-demos-391416/online-boutique/checkoutservice:jwt-demo`
  - `us-central1-docker.pkg.dev/genai-demos-391416/online-boutique/adservice:v0.10.7-cve-2026-111497` (patched for CVE-2026-111497)
  - `us-central1-docker.pkg.dev/genai-demos-391416/online-boutique/paymentservice:v0.10.7-cve-2026-111497` (patched for CVE-2026-111497)
- **Kubernetes Secret**: `checkout-jwt-secret` (key: `JWT_AUTH_TOKEN`)

---

## How the Bug Works (Option A)

1. **`checkoutservice`** ([`src/checkoutservice/main.go`](src/checkoutservice/main.go)) requires incoming `PlaceOrder` gRPC requests to carry an `authorization: Bearer <JWT_AUTH_TOKEN>` metadata header matching the `JWT_AUTH_TOKEN` environment variable mounted from Kubernetes Secret `checkout-jwt-secret`.
   - Note: Kubernetes gRPC readiness/liveness probes (`Check`) still pass, so **`kubectl get pods` shows all pods `1/1 Running` with `0` restarts**!
2. **`frontend`** ([`src/frontend/handlers.go`](src/frontend/handlers.go)) reads `os.Getenv("JWT_AUTH_TOKEN")` and attaches `authorization: Bearer <token>` to outgoing `PlaceOrder` gRPC calls.
3. **The Misconfiguration**:
   - [`kubernetes-manifests/checkoutservice.yaml`](kubernetes-manifests/checkoutservice.yaml) mounts `JWT_AUTH_TOKEN` from `checkout-jwt-secret`.
   - [`kubernetes-manifests/frontend.yaml`](kubernetes-manifests/frontend.yaml) is **missing** the `JWT_AUTH_TOKEN` environment variable.

---

## 5-Minute Live Customer Demo Script

### Pre-Demo Reset (Run before going on stage)
```bash
./reset-demo.sh
```
This guarantees `checkout-jwt-secret` exists in the cluster and resets `frontend` to the broken state (missing `JWT_AUTH_TOKEN`), routing `kubectl` through Cloud Shell automatically.

### Act 1: Show the Symptom (1 min)
1. Open the Storefront URL in your browser.
2. Browse a product, click **Add to Cart**, and show that browsing, currency conversion, and cart services work normally.
3. Click **Place Order** -> Boom: **`HTTP Status: 500 Internal Server Error`** (`rpc error: code = Unauthenticated desc = missing JWT token in authorization metadata`).
4. Show the customer the classic SRE headache: in GKE / Cloud Shell (`kubectl get pods`), **every single pod is `1/1 Running` with `0` restarts**.

### Act 2: Hand Off to Antigravity (2 mins)
In Antigravity (`agy`), paste this single natural-language prompt:

> **"Users can browse products and add items to the cart in Online Boutique on GKE cluster `online-boutique-demo` (project `genai-demos-391416`, region `us-central1`), but clicking 'Place Order' fails with a 500 error while all pods show Running. Local `kubectl` is blocked on this Mac, so use `gcloud cloud-shell ssh --authorize-session` to run `kubectl` commands. Please inspect the cluster logs and our repository to find the root cause and fix the deployment."**

What the customer watches `agy` do autonomously:
1. **Live Telemetry Inspection**: Runs `kubectl logs deploy/frontend` and `kubectl logs deploy/checkoutservice` via Cloud Shell and spots:
   - `frontend`: `JWT_AUTH_TOKEN environment variable is not set in frontend deployment; calling checkoutservice without Authorization Bearer token`
   - `checkoutservice`: `[PlaceOrder] authentication failed: missing JWT token in gRPC 'authorization' metadata header (expected Bearer token from JWT_AUTH_TOKEN)`
2. **Code-to-Manifest Correlation**: Checks `src/frontend/handlers.go`, `src/checkoutservice/main.go`, and `kubernetes-manifests/checkoutservice.yaml`, discovering that `checkoutservice` mounts `JWT_AUTH_TOKEN` from `secretKeyRef: checkout-jwt-secret`, while `kubernetes-manifests/frontend.yaml` omits it.
3. **Remediation & Rollout**: Patches `kubernetes-manifests/frontend.yaml` to inject `JWT_AUTH_TOKEN` from `checkout-jwt-secret`, syncs/applies it via Cloud Shell, and waits for the rollout.

### Act 3: Verify the Fix Live (30 sec)
Refresh the browser tab / click **Place Order** again -> **"Your Order is Complete!"** appears immediately.
