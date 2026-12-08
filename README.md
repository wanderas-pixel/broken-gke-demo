# Broken GKE Demo — Online Boutique ("Missing JWT Token")

An interactive Google Kubernetes Engine (GKE) troubleshooting demo built on [Online Boutique](https://github.com/GoogleCloudPlatform/microservices-demo) to showcase autonomous root-cause analysis and remediation with **Antigravity (`agy`)**.

---

## Overview & Scenario

In this demo environment, **Online Boutique** runs on a GKE Autopilot cluster (`online-boutique-demo`).
- Users can browse the product catalog, switch currencies, and add items to the shopping cart without issue.
- However, clicking **Place Order** (`POST /cart/checkout`) fails immediately with **`HTTP Status: 500 Internal Server Error`**.
- Meanwhile, `kubectl get pods` shows **every microservice pod in a `Running` (`1/1`) state with `0` restarts** because HTTP and gRPC liveness/readiness health probes do not exercise the authenticated `PlaceOrder` code path.

### How the Bug Works

1. **`checkoutservice`** ([`src/checkoutservice/main.go`](src/checkoutservice/main.go)) requires incoming `PlaceOrder` gRPC requests to carry an `authorization: Bearer <JWT_AUTH_TOKEN>` metadata header matching the `JWT_AUTH_TOKEN` environment variable mounted from the Kubernetes Secret `checkout-jwt-secret`.
2. **`frontend`** ([`src/frontend/handlers.go`](src/frontend/handlers.go)) reads `os.Getenv("JWT_AUTH_TOKEN")` and attaches `authorization: Bearer <token>` to outgoing `PlaceOrder` gRPC calls. When `JWT_AUTH_TOKEN` is unset, `frontend` logs a warning and sends the request without the header.
3. **The Misconfiguration**:
   - [`kubernetes-manifests/checkoutservice.yaml`](kubernetes-manifests/checkoutservice.yaml) mounts `JWT_AUTH_TOKEN` from `checkout-jwt-secret`.
   - [`kubernetes-manifests/frontend.yaml`](kubernetes-manifests/frontend.yaml) (along with [`kustomize/base/frontend.yaml`](kustomize/base/frontend.yaml) and [`release/kubernetes-manifests.yaml`](release/kubernetes-manifests.yaml)) is **missing** the `JWT_AUTH_TOKEN` environment variable.

---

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

## 5-Minute Live Demo Script

See [`DEMO_GUIDE.md`](DEMO_GUIDE.md) for the full presenter runbook.

### 1. Pre-Demo Reset
Run the reset script to ensure `checkout-jwt-secret` exists in the cluster and reset `frontend` to the broken state (missing `JWT_AUTH_TOKEN`), routing `kubectl` through Cloud Shell automatically:

```bash
./reset-demo.sh
```

### 2. Show the Symptom (1 min)
1. Open the Storefront URL output by `./reset-demo.sh` in your browser.
2. Browse a product and click **Add to Cart** to show that product catalog, currency conversion, and cart services work normally.
3. Click **Place Order** -> **`HTTP Status: 500 Internal Server Error`** (`rpc error: code = Unauthenticated desc = missing JWT token in authorization metadata`).
4. Show that `kubectl get pods` reports all pods `Running`.

### 3. Hand Off to Antigravity (2 mins)
Paste this prompt into Antigravity (`agy`):

> **"Users can browse products and add items to the cart in Online Boutique on GKE cluster `online-boutique-demo` (project `genai-demos-391416`, region `us-central1`), but clicking 'Place Order' fails with a 500 error while all pods show Running. Local `kubectl` is blocked on this Mac, so use `gcloud cloud-shell ssh --authorize-session` to run `kubectl` commands. Please inspect the cluster logs and our repository to find the root cause and fix the deployment."**

Antigravity will:
1. **Inspect Live Telemetry**: Run `kubectl logs deploy/frontend` and `kubectl logs deploy/checkoutservice` via Cloud Shell and correlate the `Unauthenticated` gRPC failure with the missing `JWT_AUTH_TOKEN` warning.
2. **Correlate Code & Manifests**: Inspect [`src/frontend/handlers.go`](src/frontend/handlers.go), [`src/checkoutservice/main.go`](src/checkoutservice/main.go), [`kubernetes-manifests/checkoutservice.yaml`](kubernetes-manifests/checkoutservice.yaml), and [`kubernetes-manifests/frontend.yaml`](kubernetes-manifests/frontend.yaml).
3. **Remediate & Roll Out**: Inject `JWT_AUTH_TOKEN` from `checkout-jwt-secret` into `frontend`, roll out the deployment in GKE, and verify the rollout.

### 4. Verify the Fix Live (30 sec)
Refresh the browser tab / click **Place Order** again -> **"Your Order is Complete!"** appears immediately.

---

## Provisioning from Scratch with Terraform

The [`terraform/`](terraform) directory provisions the GKE Autopilot cluster, Artifact Registry repository, `checkout-jwt-secret` Kubernetes Secret, and Online Boutique manifests:

```bash
cd terraform
terraform init
terraform apply
```

---

## Online Boutique Architecture

**Online Boutique** is composed of 11 microservices written in different languages that talk to each other over gRPC.

[![Architecture of microservices](/docs/img/architecture-diagram.png)](/docs/img/architecture-diagram.png)

| Service | Language | Description |
| --- | --- | --- |
| [frontend](/src/frontend) | Go | Exposes an HTTP server to serve the website. Attaches `JWT_AUTH_TOKEN` as a Bearer token on `PlaceOrder` calls. |
| [checkoutservice](/src/checkoutservice) | Go | Validates `JWT_AUTH_TOKEN` on `PlaceOrder`, retrieves user cart, prepares order, and orchestrates payment, shipping, and email notification. |
| [cartservice](/src/cartservice) | C# | Stores the items in the user's shopping cart in Redis and retrieves it. |
| [productcatalogservice](/src/productcatalogservice) | Go | Provides the list of products from a JSON file and ability to search products and get individual products. |
| [currencyservice](/src/currencyservice) | Node.js | Converts one money amount to another currency. |
| [paymentservice](/src/paymentservice) | Node.js | Charges the given credit card info (mock) with the given amount and returns a transaction ID. |
| [shippingservice](/src/shippingservice) | Go | Gives shipping cost estimates based on the shopping cart. Ships items to the given address (mock). |
| [emailservice](/src/emailservice) | Python | Sends users an order confirmation email (mock). |
| [recommendationservice](/src/recommendationservice) | Python | Recommends other products based on what's given in the cart. |
| [adservice](/src/adservice) | Java | Provides text ads based on given context words. |
| [loadgenerator](/src/loadgenerator) | Python/Locust | Continuously sends requests imitating realistic user shopping flows to the frontend. |
