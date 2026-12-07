# Copyright 2022 Google LLC
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#      http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

# Generate a random JWT token suffix when var.jwt_auth_token is not explicitly set
resource "random_id" "jwt_secret" {
  byte_length = 32
}

# Provision the checkout-jwt-secret Kubernetes Secret required by frontend and checkoutservice
resource "kubernetes_secret_v1" "checkout_jwt_secret" {
  metadata {
    name      = "checkout-jwt-secret"
    namespace = var.namespace
  }

  data = {
    JWT_AUTH_TOKEN = var.jwt_auth_token != "" ? var.jwt_auth_token : "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.${random_id.jwt_secret.hex}"
  }

  type = "Opaque"

  depends_on = [
    google_container_cluster.my_cluster
  ]
}

# Get credentials for cluster
module "gcloud" {
  source  = "terraform-google-modules/gcloud/google"
  version = "~> 4.0"

  platform              = "linux"
  additional_components = ["kubectl", "beta"]

  create_cmd_entrypoint = "gcloud"
  # Module does not support explicit dependency
  # Enforce implicit dependency through use of local variable
  create_cmd_body = "container clusters get-credentials ${local.cluster_name} --region=${var.region} --project=${var.gcp_project_id}"
}

# Apply YAML kubernetes-manifest configurations via Kustomize
resource "null_resource" "apply_deployment" {
  triggers = {
    manifest_path = var.filepath_manifest
    namespace     = var.namespace
    jwt_secret_id = kubernetes_secret_v1.checkout_jwt_secret.id
  }

  provisioner "local-exec" {
    interpreter = ["bash", "-exc"]
    command     = "kubectl apply -k ${var.filepath_manifest} -n ${var.namespace}"
  }

  depends_on = [
    module.gcloud,
    kubernetes_secret_v1.checkout_jwt_secret
  ]
}

# Wait condition for all Pods to be ready before finishing
resource "null_resource" "wait_conditions" {
  triggers = {
    apply_deployment_id = null_resource.apply_deployment.id
  }

  provisioner "local-exec" {
    interpreter = ["bash", "-exc"]
    command     = <<-EOT
    kubectl wait --for=condition=AVAILABLE apiservice/v1beta1.metrics.k8s.io --timeout=180s
    kubectl wait --for=condition=ready pods --all -n ${var.namespace} --timeout=280s
    EOT
  }

  depends_on = [
    resource.null_resource.apply_deployment
  ]
}

# Read the external LoadBalancer Service for Online Boutique frontend
data "kubernetes_service_v1" "frontend_external" {
  metadata {
    name      = "frontend-external"
    namespace = var.namespace
  }

  depends_on = [
    null_resource.wait_conditions
  ]
}
