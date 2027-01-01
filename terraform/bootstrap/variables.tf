variable "project_id" {
  description = "Dedicated GCP project ID for ephemeral-ai-k8s-lab."
  type        = string
}

variable "region" {
  description = "Default GCP region for the remote state bucket."
  type        = string
  default     = "us-central1"
}

variable "state_bucket_name" {
  description = "Globally unique GCS bucket name for Terraform state. Defaults to '<project_id>-tfstate'."
  type        = string
  default     = ""
}
