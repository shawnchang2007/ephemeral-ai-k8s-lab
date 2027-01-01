variable "project_id" {
  description = "Dedicated GCP project ID for ephemeral-ai-k8s-lab."
  type        = string
}

variable "region" {
  description = "GCP region for the VPC subnet."
  type        = string
  default     = "us-central1"
}

variable "zone" {
  description = "Single GCP zone for GKE (Zonal cluster stays within the $74.40/mo free management fee credit)."
  type        = string
  default     = "us-central1-a"
}

variable "cluster_name" {
  description = "Name of the ephemeral GKE cluster."
  type        = string
  default     = "ephemeral-ai-k8s-lab"
}

variable "web_machine_type" {
  description = "Machine type for the general web-pool nodes."
  type        = string
  default     = "e2-standard-2"
}

variable "web_node_count" {
  description = "Number of nodes in web-pool."
  type        = number
  default     = 1
}

variable "ai_machine_type" {
  description = "Machine type for the simulated ai-inference-pool nodes."
  type        = string
  default     = "e2-standard-2"
}

variable "ai_node_count" {
  description = "Number of nodes in ai-inference-pool."
  type        = number
  default     = 2
}

variable "use_spot" {
  description = "Use Spot VMs for node pools to reduce lab compute costs by 60%-90%."
  type        = bool
  default     = true
}

variable "disk_size_gb" {
  description = "Boot disk size in GB for each node (reduced from 100GB default for FinOps)."
  type        = number
  default     = 30
}

variable "disk_type" {
  description = "Boot disk type for each node."
  type        = string
  default     = "pd-standard"
}
