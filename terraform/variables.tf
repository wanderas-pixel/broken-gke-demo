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

variable "gcp_project_id" {
  type        = string
  description = "The GCP project ID to apply this config to"
  default     = "genai-demos-391416"
}

variable "name" {
  type        = string
  description = "Name given to the new GKE cluster"
  default     = "online-boutique-demo"
}

variable "region" {
  type        = string
  description = "Region of the new GKE cluster"
  default     = "us-central1"
}

variable "network" {
  type        = string
  description = "VPC network in which to deploy the GKE Autopilot cluster"
  default     = "genai-prod"
}

variable "subnetwork" {
  type        = string
  description = "Optional VPC subnetwork for the GKE Autopilot cluster (defaults to var.network if empty)"
  default     = ""
}

variable "namespace" {
  type        = string
  description = "Kubernetes Namespace in which the Online Boutique resources are to be deployed"
  default     = "default"
}

variable "filepath_manifest" {
  type        = string
  description = "Path to Online Boutique's Kubernetes resources, written using Kustomize"
  default     = "../kustomize/"
}

variable "memorystore" {
  type        = bool
  description = "If true, Online Boutique's in-cluster Redis cache will be replaced with a Google Cloud Memorystore Redis cache"
  default     = false
}

variable "artifact_registry_repo" {
  type        = string
  description = "Artifact Registry repository ID for custom Online Boutique container images"
  default     = "online-boutique"
}

variable "jwt_auth_token" {
  type        = string
  description = "Optional static JWT token for checkout-jwt-secret; if empty, a random token is generated"
  default     = ""
  sensitive   = true
}
