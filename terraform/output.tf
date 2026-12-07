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

output "cluster_location" {
  description = "Location of the cluster"
  value       = resource.google_container_cluster.my_cluster.location
}

output "cluster_name" {
  description = "Name of the cluster"
  value       = resource.google_container_cluster.my_cluster.name
}

output "artifact_registry_repository" {
  description = "Artifact Registry repository URL for Online Boutique images"
  value       = "${var.region}-docker.pkg.dev/${var.gcp_project_id}/${google_artifact_registry_repository.online_boutique.repository_id}"
}

output "frontend_external_ip" {
  description = "External LoadBalancer IP address for the Online Boutique frontend"
  value       = try(data.kubernetes_service_v1.frontend_external.status[0].load_balancer[0].ingress[0].ip, "")
}

output "storefront_url" {
  description = "HTTP URL for the Online Boutique storefront"
  value       = try("http://${data.kubernetes_service_v1.frontend_external.status[0].load_balancer[0].ingress[0].ip}", "")
}
