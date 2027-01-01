output "state_bucket_name" {
  description = "GCS bucket name storing Terraform remote state."
  value       = google_storage_bucket.tfstate.name
}

output "next_step_backend_hcl" {
  description = "Snippet to put in terraform/environments/lab/backend.hcl."
  value       = <<-EOT
    bucket = "${google_storage_bucket.tfstate.name}"
    prefix = "environments/lab"
  EOT
}
