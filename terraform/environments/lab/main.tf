provider "google" {
  project = var.project_id
  region  = var.region
  zone    = var.zone
}

locals {
  required_services = toset([
    "compute.googleapis.com",
    "container.googleapis.com",
    "iam.googleapis.com",
  ])

  node_sa_roles = toset([
    "roles/logging.logWriter",
    "roles/monitoring.metricWriter",
    "roles/monitoring.viewer",
    "roles/artifactregistry.reader",
  ])
}

resource "google_project_service" "enabled" {
  for_each           = local.required_services
  project            = var.project_id
  service            = each.value
  disable_on_destroy = false
}

resource "google_compute_network" "lab_vpc" {
  name                    = "${var.cluster_name}-vpc"
  auto_create_subnetworks = false

  depends_on = [google_project_service.enabled]
}

resource "google_compute_subnetwork" "lab_subnet" {
  name          = "${var.cluster_name}-subnet"
  region        = var.region
  network       = google_compute_network.lab_vpc.id
  ip_cidr_range = "10.10.0.0/20"

  secondary_ip_range {
    range_name    = "pods"
    ip_cidr_range = "10.20.0.0/16"
  }

  secondary_ip_range {
    range_name    = "services"
    ip_cidr_range = "10.30.0.0/20"
  }
}

resource "google_service_account" "gke_nodes" {
  account_id   = "gke-lab-nodes"
  display_name = "GKE Least-Privilege Node Service Account"

  depends_on = [google_project_service.enabled]
}

resource "google_project_iam_member" "gke_node_roles" {
  for_each = local.node_sa_roles
  project  = var.project_id
  role     = each.value
  member   = "serviceAccount:${google_service_account.gke_nodes.email}"
}

resource "google_container_cluster" "lab" {
  name     = var.cluster_name
  location = var.zone

  # Ephemeral lab: allow clean teardown via `terraform destroy`.
  deletion_protection = false

  network    = google_compute_network.lab_vpc.name
  subnetwork = google_compute_subnetwork.lab_subnet.name

  # Remove the default pool immediately so workloads only land on managed heterogeneous pools.
  remove_default_node_pool = true
  initial_node_count       = 1

  ip_allocation_policy {
    cluster_secondary_range_name  = "pods"
    services_secondary_range_name = "services"
  }

  workload_identity_config {
    workload_pool = "${var.project_id}.svc.id.goog"
  }

  logging_config {
    enable_components = ["SYSTEM_COMPONENTS", "WORKLOADS"]
  }

  monitoring_config {
    enable_components = ["SYSTEM_COMPONENTS"]
  }

  depends_on = [google_project_service.enabled]
}

# General-purpose pool for web workloads (Nginx), ArgoCD, and system components.
resource "google_container_node_pool" "web_pool" {
  name       = "web-pool"
  location   = var.zone
  cluster    = google_container_cluster.lab.id
  node_count = var.web_node_count

  node_config {
    machine_type    = var.web_machine_type
    spot            = var.use_spot
    disk_size_gb    = var.disk_size_gb
    disk_type       = var.disk_type
    service_account = google_service_account.gke_nodes.email
    oauth_scopes    = ["https://www.googleapis.com/auth/cloud-platform"]

    labels = {
      workload = "web"
      pool     = "web-pool"
    }

    metadata = {
      disable-legacy-endpoints = "true"
    }
  }
}

# Isolated pool for AI inference (Ollama) and Kueue-managed batch Jobs.
resource "google_container_node_pool" "ai_inference_pool" {
  name       = "ai-inference-pool"
  location   = var.zone
  cluster    = google_container_cluster.lab.id
  node_count = var.ai_node_count

  node_config {
    machine_type    = var.ai_machine_type
    spot            = var.use_spot
    disk_size_gb    = var.disk_size_gb
    disk_type       = var.disk_type
    service_account = google_service_account.gke_nodes.email
    oauth_scopes    = ["https://www.googleapis.com/auth/cloud-platform"]

    labels = {
      workload                            = "ai"
      pool                                = "ai-inference-pool"
      "lab.kueue.x-k8s.io/topology-block" = "block-1"
      "lab.kueue.x-k8s.io/topology-rack"  = "rack-1"
    }

    taint {
      key    = "workload"
      value  = "ai"
      effect = "NO_SCHEDULE"
    }

    metadata = {
      disable-legacy-endpoints = "true"
    }
  }
}
