output "cluster_name" {
  description = "Name of the GKE cluster."
  value       = google_container_cluster.lab.name
}

output "cluster_zone" {
  description = "Zone where the GKE cluster is running."
  value       = google_container_cluster.lab.location
}

output "cluster_endpoint" {
  description = "Public control plane endpoint of the GKE cluster."
  value       = google_container_cluster.lab.endpoint
  sensitive   = true
}

output "node_service_account_email" {
  description = "Email of the least-privilege service account attached to GKE nodes."
  value       = google_service_account.gke_nodes.email
}

output "get_credentials_command" {
  description = "Run this command to connect kubectl to the newly created cluster."
  value       = "gcloud container clusters get-credentials ${google_container_cluster.lab.name} --zone ${google_container_cluster.lab.location} --project ${var.project_id}"
}
